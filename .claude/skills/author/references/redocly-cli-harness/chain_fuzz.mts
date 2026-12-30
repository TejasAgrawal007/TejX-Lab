// One bundle with a list against one bundle for each entry, written out and read back each time, on random descriptions.
//
//   node chain_fuzz.mts <tree> <pin tree> <seed> <count>      about 20 cases a second, through the core library
//
// The pin is the judge. "bad" counts the differences, and "err" the cases that the pin itself cannot bundle. The first
// difference is saved in $OUT/chain-<seed> with its files, both results and the list. Top-level keys are shuffled. ANCHOR=1
// gives two schemas in two files the same `$anchor`, SHARED=0|1 never or always lets paths share a file, OTHER=0|1 never or always adds a neighbour.
import * as fs from 'node:fs';
import * as os from 'node:os';
import * as path from 'node:path';
const [root, oracle, seedArg, count] = process.argv.slice(2);
const mod = async (r: string) => ({ core: await import(r + '/packages/core/lib/index.js') });
const { core } = await mod(root);
const { core: pin } = await mod(oracle);
let st = Number(seedArg) >>> 0;
const rnd = (n: number) => {
  st = (st + 0x6d2b79f5) >>> 0;
  let t = Math.imul(st ^ (st >>> 15), 1 | st);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) % n;
};
const pick = <T,>(a: T[]) => a[rnd(a.length)];
const chance = (p: number) => rnd(100) < p;
const anchored = process.env.ANCHOR === '1';
const marks = () => ({
  ...(chance(25) && { 'x-audience': pick(['internal', 'partner', ['internal', 'x']]) }),
  ...(chance(25) && { 'x-test': pick([true, false]) }),
  ...(chance(12) && { 'x-internal': true }),
  ...(chance(12) && { 'x-private': true }),
});
const schemaRef = () => ({
  $ref: pick([
    '#/components/schemas/A',
    '#/components/schemas/B',
    'schemas.yaml#/C',
    'schemas.yaml#/D',
    'schemas.yaml#/E',
  ]),
});
const schema = (d = 0): any =>
  chance(35)
    ? schemaRef()
    : d > 2
      ? { type: 'string', ...marks() }
      : pick([
          () => ({
            type: 'object',
            properties: { p: schema(d + 1), q: schema(d + 1) },
            ...marks(),
          }),
          () => ({
            oneOf: [schemaRef(), schemaRef()],
            discriminator: {
              propertyName: 'k',
              mapping: { a: '#/components/schemas/A', b: '#/components/schemas/B' },
            },
            ...marks(),
          }),
          () => ({ type: 'array', items: schema(d + 1), ...marks() }),
        ])();
const param = () =>
  chance(25)
    ? { $ref: pick(['#/components/parameters/P', 'params.yaml#/Q']) }
    : { name: 'n' + rnd(9), in: 'query', schema: schema(2), ...marks() };
const op = () => ({
  ...(chance(50) && { operationId: 'op' + rnd(5) }),
  ...(chance(40) && { tags: [pick(['t', 'u'])] }),
  ...(chance(40) && { parameters: [param(), ...(chance(50) ? [param()] : [])] }),
  ...(chance(30) && { security: [{ [pick(['s1', 's2'])]: [] }] }),
  responses: {
    200: {
      description: 'ok',
      ...(chance(60) && { content: { 'application/json': { schema: schema() } } }),
    },
  },
  ...marks(),
});
const pathItem = (): any => ({
  ...(chance(35) && { parameters: [param()] }),
  ...(chance(80) && { get: op() }),
  ...(chance(50) && { post: op() }),
  ...marks(),
});
const { stringifyYaml } = pin;
const { parseYaml } = await import(oracle + '/packages/core/lib/js-yaml/index.js');
const parse = (t: string) => parseYaml(t);
const entry = (id: string) =>
  (
    ({
      'filter-out': () => ({
        ...pick([
          { property: 'x-audience', value: pick(['internal', 'partner', ['internal', 'partner']]) },
          { property: 'x-test', value: pick([true, false]) },
          { property: 'tags', value: pick(['t', ['t', 'u']]) },
        ]),
        ...(chance(35) && { applyTo: pick(['Operation', 'PathItem']) }),
        ...(chance(25) && { matchStrategy: 'all' }),
      }),
      'filter-in': () => ({
        ...pick([
          { property: 'x-audience', value: pick(['internal', 'partner']) },
          { property: 'x-test', value: true },
        ]),
        ...(chance(30) && { applyTo: 'Operation' }),
      }),
      'remove-x-internal': () =>
        pick([{}, { internalFlagProperty: 'x-private' }, { internalFlagProperty: 'x-test' }]),
      'info-override': () =>
        pick([
          { title: 'A' + rnd(9) },
          { version: '2' },
          { title: 'B', contact: { name: 'c' } },
          { 'x-k': [1, { a: 1 }] },
        ]),
    }) as any
  )[id]();
const O3 = [
    'openapi',
    'info',
    'jsonSchemaDialect',
    'servers',
    'security',
    'tags',
    'externalDocs',
    'paths',
    'webhooks',
    'x-webhooks',
    'components',
  ],
  O2 = [
    'swagger',
    'info',
    'host',
    'basePath',
    'schemes',
    'consumes',
    'produces',
    'security',
    'tags',
    'externalDocs',
    'paths',
    'definitions',
    'parameters',
    'responses',
    'securityDefinitions',
  ];
const sortTop = (d: any) => {
  const o = d.swagger ? O2 : O3;
  const e = Object.entries(d);
  return Object.fromEntries([
    ...o.filter((k) => k in d).map((k) => [k, d[k]]),
    ...e.filter(([k]) => !o.includes(k)),
  ]);
};
const shuf = (d: any) => {
  const e = Object.entries(d);
  for (let i = e.length - 1; i > 0; i--) {
    const j = rnd(i + 1);
    [e[i], e[j]] = [e[j], e[i]];
  }
  return Object.fromEntries(e);
};
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'fz-'));
const distinct = new Set<string>();
let err = 0,
  bad = 0;
const kinds: any = {};
for (let i = 0; i < Number(count); i++) {
  const old = chance(20);
  const comp = {
    schemas: {
      A: { type: 'string', ...marks() },
      B: { type: 'object', properties: { a: schemaRef() }, ...marks() },
    },
    parameters: { P: { name: 'P', in: 'query', schema: { type: 'string' }, ...marks() } },
    securitySchemes: {
      s1: { type: 'http', scheme: 'basic', ...marks() },
      s2: { type: 'http', scheme: 'bearer', ...marks() },
    },
  };
  const paths: any = {};
  for (let k = 0; k < 1 + rnd(4); k++)
    paths['/p' + k] =
      process.env.SHARED === '0'
        ? pathItem()
        : process.env.SHARED === '1'
          ? k < 2
            ? { $ref: 'path.yaml' }
            : pathItem()
          : chance(30)
            ? { $ref: pick(['path.yaml', 'path2.yaml']) }
            : pathItem();
  const shared = pathItem();
  if (anchored && !old) {
    // The same name in two files: `bundle` joins them, and the order of paths and components decides which one `#item` means.
    const answer = (schema: any) => ({
      200: { description: 'ok', content: { 'a/b': { schema } } },
    });
    Object.assign(comp.schemas.A, { $anchor: 'item' });
    shared.get = { responses: answer({ $anchor: 'item', type: 'integer', ...marks() }) };
    paths['/anchor'] = {
      get: { responses: answer({ type: 'object', properties: { i: { $ref: '#item' } } }) },
    };
    paths['/shared'] = { $ref: 'path2.yaml' };
  }
  if (old) {
    const two = (o: any): any =>
      JSON.parse(
        JSON.stringify(o)
          .replaceAll('#/components/schemas/', '#/definitions/')
          .replaceAll('#/components/parameters/', '#/parameters/')
      );
    fs.writeFileSync(
      dir + '/openapi.yaml',
      stringifyYaml(
        shuf(
          two({
            swagger: '2.0',
            info: { title: 'T', version: '1' },
            paths,
            definitions: comp.schemas,
            parameters: comp.parameters,
          })
        )
      )
    );
  } else
    fs.writeFileSync(
      dir + '/openapi.yaml',
      stringifyYaml(
        shuf({
          openapi: pick(['3.0.3', '3.1.0']),
          info: { title: 'T', version: '1', ...marks() },
          paths,
          components: comp,
        })
      )
    );
  fs.writeFileSync(dir + '/path.yaml', stringifyYaml(pathItem()));
  fs.writeFileSync(dir + '/path2.yaml', stringifyYaml(shared));
  fs.writeFileSync(
    dir + '/schemas.yaml',
    stringifyYaml({
      C: { type: 'string', ...marks() },
      D: {
        type: 'object',
        properties: {
          e: { $ref: '#/E' },
          f: schema(2).$ref ? { type: 'string', ...marks() } : { type: 'number' },
        },
        ...marks(),
      },
      E: { type: 'object', properties: { x: { type: 'string', ...marks() } }, ...marks() },
    })
  );
  fs.writeFileSync(
    dir + '/params.yaml',
    stringifyYaml({ Q: { name: 'Q', in: 'query', schema: { type: 'string' }, ...marks() } })
  );
  const id = pick(['filter-out', 'filter-out', 'filter-in', 'remove-x-internal', 'info-override']);
  const list = Array.from({ length: 2 + rnd(2) }, () => ({
    ...entry(id),
    ...(chance(10) && { severity: 'off' }),
  }));
  const removeUnused = chance(process.env.OTHER === '0' ? 0 : 20);
  const ext = pick(['yaml', 'json']);
  const other = chance(process.env.OTHER === '0' ? 0 : process.env.OTHER === '1' ? 100 : 35)
    ? pick([
        { 'remove-x-internal': 'on' },
        { 'info-override': { title: 'Z', contact: { name: 'c', 'x-test': true } } },
        { 'filter-out': { property: 'x-private', value: true } },
        { 'filter-in': { property: 'x-audience', value: 'partner' } },
      ])
    : {};
  if (Object.keys(other)[0] === id) continue;
  const run = async (c: any, file: string, cfg: any) => {
    const config = await c.createConfig({ decorators: { ...other, [id]: cfg } });
    const r: any = sortTop(
      (
        await c.bundle({
          ref: dir + '/' + file,
          config,
          removeUnusedComponents: removeUnused,
          format: ext,
        })
      ).bundle.parsed
    );
    return ext === 'json' ? JSON.stringify(r) : stringifyYaml(r, { noRefs: true, lineWidth: -1 });
  };
  let a, b;
  try {
    let f = 'openapi.yaml';
    for (const e of list) {
      if (e.severity === 'off') continue;
      a = await run(pin, f, e);
      f = 'out.' + ext;
      fs.writeFileSync(dir + '/' + f, a);
    }
    if (!a) a = await run(pin, 'openapi.yaml', 'off');
  } catch (e: any) {
    a = 'ERR ' + e.message.slice(0, 80);
  }
  try {
    b = await run(core, 'openapi.yaml', list);
  } catch (e: any) {
    b = 'ERR ' + e.message.slice(0, 80);
  }
  const norm = (t: string) => {
    if (t.startsWith('ERR')) return t;
    try {
      return JSON.stringify(parse(t));
    } catch {
      return t;
    }
  };
  if (a!.startsWith('ERR')) {
    err++;
    continue;
  }
  distinct.add(id + a!);
  if (norm(a!) !== norm(b!)) {
    bad++;
    const k = id + ' ' + ext + (Object.keys(other)[0] ? ' +' + Object.keys(other)[0] : '');
    kinds[k] = (kinds[k] ?? 0) + 1;
    if (bad <= 1) {
      fs.cpSync(dir, `${process.env.OUT ?? os.tmpdir()}/chain-${seedArg}`, { recursive: true });
      fs.writeFileSync(
        `${process.env.OUT ?? os.tmpdir()}/chain-${seedArg}/case.json`,
        JSON.stringify({ id, list, other, removeUnused })
      );
      fs.writeFileSync(`${process.env.OUT ?? os.tmpdir()}/chain-${seedArg}/seq.yaml`, a!);
      fs.writeFileSync(`${process.env.OUT ?? os.tmpdir()}/chain-${seedArg}/one.yaml`, b!);
    }
  }
}
console.log(JSON.stringify({ seed: seedArg, n: count, distinct: distinct.size, bad, err, kinds }));
