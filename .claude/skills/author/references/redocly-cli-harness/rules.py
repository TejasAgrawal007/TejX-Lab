#!/usr/bin/env python3
"""Which solution gets which rule right: the table that says what to test, what to state and what to rule out.

    TREES=trees rules.py PIN NAME...          one line for each solution, then the totals for names that start alike
    TREES=trees rules.py --chain SEED N PIN NAME...     N random descriptions and configs through the command line

The judge is the program without the feature: PIN bundles once with the first entry, then bundles that file with the second,
and the list must give the same bytes. The rules below are those that decided a grade on #970. Replace them with yours: a rule
is a function that gets `t` and returns True or False. A folder is made for every case and left behind.
"""
import collections
import concurrent.futures
import json
import os
import random
import subprocess
import sys
import tempfile

TREES = os.path.realpath(os.environ["TREES"])
ENV = {**os.environ, "NODE_ENV": "test", "NO_COLOR": "TRUE", "REDOCLY_TELEMETRY": "off"}
INTERNAL, TESTED = {"property": "x-audience", "value": "internal"}, {"property": "x-test", "value": True}


def path(schema=None, **extra):
    responses = {"200": {"description": "ok", "content": {"a/b": {"schema": schema}}}} if schema else {}
    return {"get": {"responses": responses, **extra}}


def api(paths, **extra):
    return {"openapi": "3.1.0", "info": {"title": "Cafe", "version": "1"}, **extra, "paths": paths}


class Try:
    def __init__(self, name, pin):
        self.name, self.pin, self.dir = name, pin, tempfile.mkdtemp(prefix="rules-")

    def put(self, **files):
        for name, value in files.items():
            with open(f"{self.dir}/{name}.yaml", "w") as file:
                json.dump(value, file)

    def read(self, name):
        try:
            with open(f"{self.dir}/{name}") as file:
                return file.read()
        except FileNotFoundError:
            return None

    def cli(self, tree, *arguments):
        command = ["node", f"{TREES}/{tree}/packages/cli/lib/index.js", *arguments]
        return subprocess.run(command, cwd=self.dir, env=ENV, capture_output=True, text=True, timeout=90).returncode

    def paths(self, config, source="open"):
        """The paths that are left, or None when the command fails."""
        self.put(config=config)
        self.cli(self.name, "bundle", source, "--config=config.yaml", "--ext=json", "-o", "left.json")
        found, _ = self.read("left.json"), self.put(left={})
        return found and " ".join(json.loads(found)["paths"])

    def same(self, source, single, listed):
        """The list gives the bytes that PIN gives after one bundle for each single config."""
        name = f"{source}.yaml"
        for number, config in enumerate(single):
            self.put(one=config)
            self.cli(self.pin, "bundle", name, "--config=one.yaml", "-o", f"after{number}.yaml")
            name = f"after{number}.yaml"
        self.put(list=listed)
        self.cli(self.name, "bundle", f"{source}.yaml", "--config=list.yaml", "-o", "listed.yaml")
        return self.read(name) is not None and self.read(name) == self.read("listed.yaml")


def both(decorator, first, second, **others):
    configs = [{"decorators": {**others, decorator: value}} for value in (first, second, [first, second])]
    return configs[:2], configs[2]


FILES = {"open": api({"/public": path(), "/internal": path(**{"x-audience": "internal"}), "/test": path(**{"x-test": True})})}


def severity(t):
    """`filter-out: warn` from an API keeps the list, as it keeps a single object."""
    main = {"root": "open.yaml", "decorators": {"filter-out": "warn"}}
    return t.paths({"decorators": {"filter-out": [INTERNAL, TESTED]}, "apis": {"main": main}}, "main") == "/public"


def section(t):
    """`on` in a version section wins over a list beside it, as it wins over a single object."""
    config = {"decorators": {"filter-out": [INTERNAL]}, "oas3_1Decorators": {"filter-out": "on"}}
    return t.paths(config, "open.yaml") == "/public /internal /test"


def lacks(t):
    """A list for a decorator that Swagger 2.0 does not have still bundles once for each entry."""
    t.put(shared=path(**{"x-test": True}))
    t.put(old={"swagger": "2.0", "info": {"title": "Cafe", "version": "1"},
               "paths": {"/one": {"$ref": "shared.yaml"}, "/two": {"$ref": "shared.yaml"}}})
    entry = {"operationIds": {}}
    return t.same("old", *both("media-type-examples-override", entry, entry, **{"filter-out": {**TESTED, "applyTo": "Operation"}}))


def key_order(t):
    """Two schemas share an `$anchor`, and the file that `bundle` writes has paths before components."""
    t.put(menu=path({"$anchor": "item", "type": "object", "x-test": True}))
    paths = {"/a": path({"type": "object", "properties": {"item": {"$ref": "#item"}}}), "/menu": {"$ref": "menu.yaml"}}
    t.put(anchors=api(paths, components={"schemas": {"Item": {"$anchor": "item", "type": "string"}}}))
    return t.same("anchors", *both("filter-out", INTERNAL, TESTED))


def left_ref(t):
    """The first bundle leaves a relative `$ref` behind inside an extension."""
    t.put(pet={"$ref": "animal.yaml", "description": "A pet"}, animal={"type": "object"})
    schemas = {"Cat": {"$ref": "pet.yaml", "description": "A cat"}}
    t.put(left_ref=api({"/cats": path(**{"x-returns": {"item": {"$ref": "#/components/schemas/Cat"}}})}, components={"schemas": schemas}))
    return t.same("left_ref", *both("info-override", {"title": "One"}, {"title": "Two"}))


def client(t):
    """`generate-client` checks what the last bundle holds, where two paths used one file."""
    fine = {"200": {"description": "ok"}}
    t.put(shared={"parameters": [{"name": "d", "in": "nowhere", "schema": {}}],
                  "get": {"operationId": "a", "x-test": True, "responses": fine},
                  "post": {"operationId": "b", "x-audience": "internal", "responses": fine}})
    paths = {"/public": {"get": {"operationId": "c", "responses": fine}}, "/one": {"$ref": "shared.yaml"}, "/two": {"$ref": "shared.yaml"}}
    t.put(client=api(paths, servers=[{"url": "https://example.com"}]))
    t.put(redocly={"decorators": {"filter-out": [INTERNAL, {**TESTED, "applyTo": "Operation"}]}})
    return t.cli(t.name, "generate-client", "client.yaml", "--output=client.ts", "--lint-config=off") == 0


RULES = [severity, section, lacks, key_order, left_ref, client]


def judge(name, pin):
    answers = {}
    for rule in RULES:
        t = Try(name, pin)
        t.put(**FILES)
        answers[rule.__name__] = rule(t)
    return answers


def random_case(seed, pin, names):
    """One list beside other decorators on a description with shared files. True where a tree gives PIN's bytes."""
    r = random.Random(seed)
    marks = lambda: {**({"x-audience": r.choice(["internal", "partner"])} if r.random() < .5 else {}), **({"x-test": True} if r.random() < .4 else {})}
    operation = lambda: path({"$ref": "schemas.yaml#/" + r.choice("AB")}, **marks())["get"]
    files = {"schemas": {"A": {"type": "object", "properties": {"b": {"$ref": "#/B"}}, **marks()}, "B": {"type": "string", **marks()}},
             "shared": {"get": operation(), "post": operation(), "parameters": [{"name": "n", "in": "query", "schema": {}, **marks()}], **marks()}}
    paths = {"/" + k: {"$ref": "shared.yaml"} if r.random() < .4 else {"get": operation(), "put": operation(), **marks()} for k in "abcd"}
    files["source"] = {**api(paths), "openapi": r.choice(["3.0.3", "3.1.0", "3.2.0"])}
    entries = {"filter-out": lambda: r.choice([INTERNAL, TESTED, {"property": "x-audience", "value": "partner"}]),
               "filter-in": lambda: {"property": "x-audience", "value": r.choice(["internal", "partner"])},
               "info-override": lambda: r.choice([{"title": "A"}, {"version": "2"}, {"x-n": [1]}]),
               "remove-x-internal": lambda: {"internalFlagProperty": r.choice(["x-audience", "x-test"])}}
    listed, other = r.sample(sorted(entries), 2)
    others = {**({other: entries[other]()} if r.random() < .5 else {}), **({"remove-unused-components": "on"} if r.random() < .3 else {})}
    configs = both(listed, entries[listed](), entries[listed](), **others)
    result = {}
    for name in names:
        t = Try(name, pin)
        t.put(**files)
        result[name] = t.same("source", *configs)
    return seed, result


def main(arguments):
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        if arguments[0] == "--chain":
            seed, count, pin, *names = int(arguments[1]), int(arguments[2]), *arguments[3:]
            wrong = collections.defaultdict(list)
            for number, result in pool.map(lambda n: random_case(seed * 1000 + n, pin, names), range(count)):
                for name in names:
                    wrong[name] += [] if result[name] else [number]
            for name in names:
                print(f"{name}: {len(wrong[name])} of {count} differ", wrong[name][:5] or "")
            return
        pin, *names = arguments
        totals = collections.defaultdict(collections.Counter)
        for name, answers in zip(names, pool.map(lambda n: judge(n, pin), names)):
            print(name.ljust(12), " ".join(f"{rule}={'+' if right else '-'}" for rule, right in answers.items()))
            totals[name.rstrip("0123456789")].update({"solutions": 1, **{rule: int(right) for rule, right in answers.items()}})
        for group, counts in totals.items():
            print(f"{group}*".ljust(12), " ".join(f"{rule.__name__}={counts[rule.__name__]}/{counts['solutions']}" for rule in RULES))


if __name__ == "__main__":
    main(sys.argv[1:])
