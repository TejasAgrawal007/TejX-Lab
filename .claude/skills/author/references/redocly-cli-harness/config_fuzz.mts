// Random redocly.yaml files with `extends`, `apis` and version sections: every tree against the reference, or against the pin
// when no value is a list.
//
//   [ONE=1] node config_fuzz.mts <reference tree> <seed> <count> <tree> ...      about 10 configs a second
//
// "out" counts different results and "prob" different problems. Every difference is saved in $OUT/config-<seed>.json. ONE=1
// keeps to one decorator in each config; without it, two lists can meet, which the accepted prompt rules out.
import * as fs from 'node:fs';
import * as os from 'node:os';
import * as path from 'node:path';
const [refRoot, seedArg, count, ...roots] = process.argv.slice(2);
const load = (r: string) => import(r + '/packages/core/lib/index.js');
const ref = await load(refRoot);
const cands = await Promise.all(roots.map(load));
let st = Number(seedArg) >>> 0;
const rnd = (n: number) => {
  st = (st + 0x6d2b79f5) >>> 0;
  let t = Math.imul(st ^ (st >>> 15), 1 | st);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) % n;
};
const pick = <T,>(a: T[]) => a[rnd(a.length)];
const chance = (p: number) => rnd(100) < p;
const E: any = {
  'filter-out': () => ({ property: pick(['x-a', 'x-b', 'x-c']), value: true }),
  'info-override': () => pick([{ title: 'T' + rnd(9) }, { version: 'v' + rnd(9) }]),
  'remove-x-internal': () => ({ internalFlagProperty: pick(['x-a', 'x-b', 'x-c']) }),
  'remove-unused-components': () => ({}),
  'operation-description-override': () => ({
    operationIds: { op0: pick(['d.md', 'e.md', 'missing.md']) },
  }),
};
const one = (id: string) => ({
  ...E[id](),
  ...(chance(25) && { severity: pick(['off', 'warn', 'error', 'on']) }),
});
const val = (id: string) => {
  const r = rnd(10);
  return r < 5
    ? Array.from({ length: rnd(4) }, () => one(id))
    : r < 7
      ? one(id)
      : r < 9
        ? pick(['on', 'off', 'warn', 'error'])
        : 'off';
};
const section = (ids: string[]) =>
  Object.fromEntries(ids.filter(() => chance(70)).map((id) => [id, val(id)]));
const sections = (ids: string[], p: number) => ({
  ...(chance(p) && { decorators: section(ids) }),
  ...(chance(p / 2) && { oas3_1Decorators: section(ids) }),
  ...(chance(15) && { oas3_0Decorators: section(ids) }),
});
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'cfg-'));
const mk = (f: any) => ({ get: { operationId: 'op' + rnd(3), responses: {}, ...f } });
fs.writeFileSync(
  dir + '/openapi.yaml',
  JSON.stringify({
    openapi: '3.1.0',
    info: { title: 'C', version: '1' },
    paths: {
      '/0': { get: { operationId: 'op0', responses: {} } },
      '/a': mk({ 'x-a': true }),
      '/b': mk({ 'x-b': true }),
      '/c': mk({ 'x-c': true }),
      '/ab': mk({ 'x-a': true, 'x-b': true }),
    },
    components: {
      schemas: {
        U: { properties: { v: { $ref: '#/components/schemas/V' } } },
        V: { type: 'string' },
      },
    },
  })
);
fs.writeFileSync(dir + '/d.md', 'D');
fs.writeFileSync(dir + '/e.md', 'E');
const ids = Object.keys(E);
const bad: any = {};
const ex: any = {};
roots.forEach((r) => (bad[path.basename(r)] = { out: 0, prob: 0 }));
for (let i = 0; i < Number(count); i++) {
  const use = [pick(ids), ...(process.env.ONE !== '1' && chance(40) ? [pick(ids)] : [])];
  const base2 = sections(use, 60),
    base = { ...(chance(40) && { extends: ['base2.yaml'] }), ...sections(use, 80) };
  const main = {
    ...(chance(65) && { extends: chance(25) ? ['base.yaml', 'base2.yaml'] : ['base.yaml'] }),
    ...sections(use, 75),
    ...(chance(60) && { apis: { m: { root: 'openapi.yaml', ...sections(use, 90) } } }),
  };
  fs.writeFileSync(dir + '/base2.yaml', JSON.stringify(base2));
  fs.writeFileSync(dir + '/base.yaml', JSON.stringify(base));
  fs.writeFileSync(dir + '/redocly.yaml', JSON.stringify(main));
  const skip = chance(12) ? [pick(use)] : [];
  const go = async (c: any) => {
    try {
      let cfg = await c.loadConfig({ configPath: dir + '/redocly.yaml' });
      if ((main as any).apis) cfg = cfg.forAlias('m');
      if (skip.length) cfg.skipDecorators(skip);
      const r = await c.bundle({ ref: dir + '/openapi.yaml', config: cfg });
      return {
        out: JSON.stringify(r.bundle.parsed),
        prob: JSON.stringify(
          r.problems.map((p: any) => [p.ruleId, p.severity, p.message.replaceAll(dir, '')]).sort()
        ),
      };
    } catch (e: any) {
      return { out: 'ERR ' + e.message.slice(0, 90), prob: '' };
    }
  };
  const a = await go(ref);
  for (let k = 0; k < cands.length; k++) {
    const n = path.basename(roots[k]);
    const b = await go(cands[k]);
    for (const f of ['out', 'prob'] as const)
      if (a[f] !== b[f]) {
        bad[n][f]++;
        (ex[n] ??= []).push({
          i,
          f,
          main,
          base,
          base2,
          skip,
          ref: a[f].slice(0, 500),
          got: b[f].slice(0, 500),
        });
      }
  }
}
fs.writeFileSync(
  `${process.env.OUT ?? os.tmpdir()}/config-${seedArg}.json`,
  JSON.stringify(ex, null, 1)
);
console.log(seedArg, count, JSON.stringify(bad));
