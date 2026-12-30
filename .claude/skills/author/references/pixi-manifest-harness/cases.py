#!/usr/bin/env python3
"""Cases for probe.rs.   cases.py edits|orders|sequences|large FILE        cases.py check OUT/NAME...

edits      643 files with one edit: every way to write an environment, a list and a feature, times what is taken away
orders     401 random graphs of `extends`. `check` compares the order in each environment with a model written here
sequences  2,500 random manifests, each with one to four edits in a row
large      chains, lists and environments with 2,000 to 20,000 names, to run with SINGLE=1 TIME=1

For another key, change the text that mentions `extends` and keep the shapes. A case without the new key also runs on the
pin, and that answer is the judge for everything the task does not ask for.
"""
import itertools
import json
import random
import re
import sys

HEAD = '[workspace]\nname = "p"\nchannels = ["conda-forge"]\nplatforms = ["linux-64", "osx-arm64"]\n\n'
cases = []


def add(name, text, edits="", file="pixi.toml"):
    cases.append((name, file, (HEAD if file == "pixi.toml" else "") + text, edits))


def project(extras="", groups="", pixi="", environments='dev = ["x"]'):
    text = '[project]\nname = "p"\nversion = "1"\nrequires-python = ">=3.11"\ndependencies = []\n\n'
    text += f"[project.optional-dependencies]\n{extras}\n" if extras else ""
    text += f"[dependency-groups]\n{groups}\n" if groups else ""
    return text + f'[tool.pixi.workspace]\nchannels = ["conda-forge"]\nplatforms = ["linux-64"]\n\n{pixi}\n[tool.pixi.environments]\n{environments}\n'


def edits():
    base = '[feature.x]\nextends = ["a"]\n\n[feature.a]\n\n[feature.b]\n\n'
    # What else the environment holds when its only feature, or one of two, is deleted.
    keys = {"nodef": "no-default-feature = true", "sg": 'solve-group = "g"', "tasks0": "tasks = {}", "tasks1": 'tasks = { t = "echo" }',
            "target0": "target = {}", "target1": 'target = { linux-64 = { tasks = { t = "echo" } } }', "deps0": "dependencies = {}",
            "deps1": 'dependencies = { zlib = "*" }', "act1": 'activation = { env = { A = "1" } }', "chan0": "channels = []", "plat": 'platforms = ["linux-64"]'}
    for held in [()] + [(key,) for key in keys] + [("nodef", key) for key in keys if key != "nodef"]:
        name, rest = "+".join(held) or "only", [keys[key] for key in held]
        for size, names in (("one", '["b"]'), ("two", '["b", "x"]')):
            entry = [f"features = {names}"] + rest
            add(f"env/inline/{size}/{name}", base + "[environments]\ndev = { " + ", ".join(entry) + " }\n", "rmfeature b")
            add(f"env/table/{size}/{name}", base + "[environments.dev]\n" + "\n".join(entry) + "\n", "rmfeature b")
            add(f"env/dotted/{size}/{name}", base + "[environments]\n" + "".join(f"dev.{line}\n" for line in entry), "rmfeature b")
    # Every way to write a list, in an environment, in a table and in the new key.
    lists = {"one": '[\n    "b", # note b\n    # tail\n]', "oneline": '["b", # note\n]', "first": '[\n    # why b\n    "b",\n    # why x\n    "x", # x!\n]',
             "last": '[\n    # why x\n    "x",\n    # why b\n    "b", # b!\n]', "single": "['b', 'x']", "tight": '["b","x"]', "padded": '[ "b", "x" ]',
             "trailing": '["b", "x",]', "shared": '[\n  "b", "x",\n]', "lead": '[\n    "x"\n  , "b"\n]', "nocomma": '[\n    "x",\n    "b"\n]',
             "block": '[ # list\n    "x", # keep\n\n    # block\n    "b",\n    # end\n]', "tabs": '[\n\t"b",\n\t"x",\n]', "alone": '[\n    "b"\n]'}
    for name, text in lists.items():
        other = text.replace('"x"', '"a"').replace("'x'", "'a'")
        add(f"list/plain/{name}", base + f'[environments]\n# above\ndev = {text} # after\none = ["x"]\n', "rmfeature b")
        for key in ("nodef", "sg", "tasks1", "deps1"):
            add(f"list/table/{name}/{key}", base + f"# head\n[environments.dev]\n# above\nfeatures = {text} # after\n{keys[key]}\n", "rmfeature b")
            add(f"list/inline/{name}/{key}", base + f"[environments]\n# above\ndev = {{ features = {text}, {keys[key]} }} # after\n", "rmfeature b")
        tail = '\n[environments]\ndev = ["x"]\n'
        add(f"list/key/{name}", f"[feature.a]\n\n[feature.x]\n# above\nextends = {other} # after\n\n[feature.b]\n{tail}", "rmfeature b")
        add(f"list/keydotted/{name}", f"[feature]\na.channels = []\n# above\nx.extends = {other} # after\nb.channels = []\n{tail}", "rmfeature b")
        add(f"list/keyinline/{name}", f"[feature]\na = {{}}\n# above\nx = {{ extends = {other} }} # after\nb = {{}}\n{tail}", "rmfeature b")
    # The last entry, or one of two, of a feature that something names or nothing names.
    entries = {"task": ("tasks", 't = "echo"', 'lint = "echo"', "rmtask b t"), "dep": ("dependencies", 'zlib = "*"', 'xz = "*"', "rmdep b zlib"),
               "pypi": ("pypi-dependencies", 'ruff = "*"', 'black = "*"', "rmpypi b ruff"), "env": ("activation.env", 'A = "1"', 'B = "1"', "rmenv b A")}
    named = {"none": ("", '["a"]'), "key": ('[feature.x]\nextends = ["b"]\n\n', '["x"]'), "env": ("", '["b"]'), "unused": ('[feature.x]\nextends = ["b"]\n\n', '["a"]')}
    for (entry, (table, one, two, edit)), (by, (extending, names)), left in itertools.product(entries.items(), named.items(), (False, True)):
        more, joined = f"{two}\n" if left else "", f"{one}, {two}" if left else one
        for shape, text in {"table": f"[feature.b.{table}]\n{one}\n{more}\n", "comments": f"# about b\n[feature.b.{table}]\n# about it\n{one} # tail\n{more}\n",
                            "header": f"# about b\n[feature.b]\n\n[feature.b.{table}]\n{one}\n{more}\n", "inline": f"[feature.b]\n{table} = {{ {joined} }}\n\n",
                            "dotted": f"[feature.b]\n{table}.{one}\n" + (f"{table}.{two}\n" if left else "") + "\n",
                            "root": f"[feature]\nb.{table}.{one}\n" + (f"b.{table}.{two}\n" if left else "") + "\n", "whole": f"[feature]\nb = {{ {table} = {{ {joined} }} }}\n\n"}.items():
            add(f"entry/{entry}/{by}/{'one of two' if left else 'last'}/{shape}", text + extending + f"[feature.a]\n\n[environments]\ndev = {names}\n", edit)
    # Two edits on one loaded manifest, a platform given twice, and names that need quotes.
    for by, names in (("used", '["x"]'), ("unused", "[]")):
        extending = f'[feature.x]\nextends = ["b"]\n\n[environments]\ndev = {names}\n'
        for name, (table, one, _, edit) in entries.items():
            if name != "env":
                add(f"twice/{name}/{by}", f'[feature.b.{table}]\n{one}\n\n[feature.b.activation.env]\nV = "1"\n\n{extending}', f"{edit};rmenv b V")
        add(f"platform/{by}", f'[feature.b.target.linux-64.dependencies]\nzlib = "*"\n\n{extending}', "rmdepon b zlib linux-64 linux-64")
    for name in ("py3.11", "my-feat", "my_feat", "Test", "311"):
        key = f'"{name}"' if "." in name else name
        add(f"name/{name}", f'[feature.x]\nextends = ["{name}", "a"]\n\n[feature.a]\n\n[feature.{key}.tasks]\nt = "echo"\n\n[environments]\ndev = ["x", "{name}"]\n', f"rmfeature {name}")
    # Files that must not load, and those that must.
    for name, (names, listed) in {"twice in the key": ('x.extends = ["a", "a"]\na = {}', '["x"]'), "twice": ("x = {}", '["x", "x"]'), "itself": ('x.extends = ["x"]', '["x"]'),
                                  "itself unused": ('x.extends = ["x"]\na = {}', '["a"]'), "unknown": ('x.extends = ["nope"]', '["x"]'), "default": ('x.extends = ["default"]', '["x"]'),
                                  "loop": ('x.extends = ["y"]\ny.extends = ["x"]', '["x"]'), "empty": ("x.extends = []", '["x"]'), "string": ('x.extends = "a"\na = {}', '["x"]'),
                                  "diamond": ('x.extends = ["a", "b"]\na.extends = ["c"]\nb.extends = ["c"]\nc = {}', '["x"]')}.items():
        add(f"load/{name}", f"[feature]\n{names}\n\n[environments]\ndev = {listed}\n")
    # pyproject.toml: a feature can be an extra or a dependency group, with or without a table of its own.
    using, not_using = '[tool.pixi.feature.x]\nextends = ["test"]\n', "[tool.pixi.feature.x]\nchannels = []\n"
    for where in ("extras", "groups"):
        includes = (lambda name: f'"p[{name}]"') if where == "extras" else (lambda name: f'{{ include-group = "{name}" }}')
        for (by, (pixi, names)), (beside, more) in itertools.product(
                {"none": (not_using, '["x"]'), "key": (using, '["x"]'), "env": (not_using, '["x", "test"]')}.items(),
                {"alone": "", "other": 'other = ["black"]\n', "included": f"all = [{includes('test')}]\n", "table": None}.items()):
            pixi_ = pixi + ('\n[tool.pixi.feature.test.dependencies]\nq = "*"\n' if more is None else "")
            for what, (text, edit) in {"last": ('["ruff"]', "rmpypi test ruff"), "one of two": ('["ruff", "mypy"]', "rmpypi test ruff"),
                                       "comments": ('[\n    "ruff", # r\n    # tail\n]', "rmpypi test ruff"), "feature": ('["ruff"]', "rmfeature test")}.items():
                add(f"python/{where}/{by}/{beside}/{what}", project(**{where: f"# about test\ntest = {text} # after\n{more or ''}"}, pixi=pixi_, environments=f"dev = {names}"), edit, "pyproject.toml")


def order(graph, listed):
    out = []
    for name in listed:
        if name not in out:
            stack = [name]
            while stack:
                top = stack.pop()
                if top not in out:
                    out.append(top)
                    stack += reversed(graph[top])
    return out


def orders():
    random.seed(5406)
    graphs = [({"x": ["a", "c"], "a": ["c", "d"], "c": [], "d": []}, ["x"])]
    for _ in range(400):
        names, graph = [f"f{i}" for i in range(random.randint(3, 9))], {}
        for i, name in enumerate(names):
            later = names[i + 1:]
            graph[name] = random.sample(later, random.randint(0, min(4, len(later))))
        graph = dict(random.sample(list(graph.items()), len(graph)))
        graphs.append((graph, random.sample(names, random.randint(1, min(3, len(names))))))
    for number, (graph, listed) in enumerate(graphs):
        text = "[feature]\n" + "".join(f"{name}.extends = {json.dumps(names)}\n" for name, names in graph.items())
        add(f"{number} " + " ".join(order(graph, listed)), text + f"\n[environments]\ndev = {json.dumps(listed)}\n")


def sequences():
    random.seed(77)
    for number in range(2500):
        python = number >= 1500
        prefix, names, body, possible, native = "tool.pixi." if python else "", "abcdef"[:random.randint(3, 6)], [], [], {}
        for name in random.sample(names, len(names)):
            later = [other for other in names if other > name]
            extended, style, parts = random.sample(later, random.randint(0, min(2, len(later)))), random.choice(["table", "table", "header", "dotted"]), []
            for table, line, edit in (("tasks", f't{name} = "echo"', f"rmtask {name} t{name}"), ("dependencies", f'd{name} = "*"', f"rmdep {name} d{name}"),
                                      ("activation.env", f'V{name} = "1"', f"rmenv {name} V{name}"), ("pypi-dependencies", f'p{name} = "*"', f"rmpypi {name} p{name}")):
                if random.random() < .35:
                    parts.append((table, line)), possible.append(edit)
            if python and random.random() < .4:
                native[name] = f'"n{name}"'
                possible.append(f"rmpypi {name} n{name}")
            if extended or not parts and name not in native or style == "header":
                dotted = "".join(f"{table}.{line}\n" for table, line in parts) if style == "dotted" else ""
                body.append(f"[{prefix}feature.{name}]\n" + (f"extends = {json.dumps(extended)}\n" if extended else "") + dotted)
                parts = [] if style == "dotted" else parts
            body += [f"[{prefix}feature.{name}.{table}]\n{line}\n" for table, line in parts]
        environments = "".join(f"e{i} = {json.dumps(random.sample(names, random.randint(0, 2)))}\n" for i in range(2))
        possible += [f"rmfeature {name}" for name in names]
        gone, chosen = set(), []
        for edit in random.sample(possible, random.randint(1, min(4, len(possible)))):
            what, name = edit.split()[:2]
            if name not in gone:
                chosen.append(edit)
                gone |= {name} if what == "rmfeature" else set()
        if python:
            rows = [f"{name} = [{value}]\n" for name, value in native.items()]
            cut = random.randint(0, len(rows))
            add(f"py{number}", project("".join(rows[:cut]), "".join(rows[cut:]), "\n".join(body), environments), ";".join(chosen), "pyproject.toml")
        else:
            add(f"px{number}", "\n".join(body) + "\n[environments]\n" + environments, ";".join(chosen))


def large():
    for size in (2000, 5000, 10000, 20000):
        names = [f"f{i}" for i in range(size)]
        flat = "[feature]\n" + "".join(f"{name}.channels = []\n" for name in names)
        chain = "[feature]\n" + "".join(f'f{i}.extends = ["f{i + 1}"]\n' for i in range(size)) + f"f{size}.channels = []\n"
        for what, edit in (("load", ""), ("delete", "rmfeature f5")):
            add(f"environment list {size} {what}", flat + f"\n[environments]\ne = {json.dumps(names)}\n", edit)
            add(f"key list {size} {what}", flat + f'all.extends = {json.dumps(names)}\n\n[environments]\ne = ["all"]\n', edit)
            add(f"chain {size} {what}", chain + '\n[environments]\ne = ["f0"]\n', edit)
        add(f"loop {size}", chain.replace(f"f{size}.channels = []", f'f{size}.extends = ["f0"]') + '\n[environments]\ne = ["f0"]\n')


def check(path):
    wrong, total = [], 0
    for record in open(path, encoding="utf-8").read().split("\x1e"):
        fields = record.split("\x1f")
        if len(fields) > 3:
            total += 1
            found = re.search(r"^dev: (\[.*?\])", fields[3], re.M)
            if not found or json.loads(found.group(1))[:-1] != fields[0].split()[1:]:
                wrong.append(fields[0])
    print(f"{path}: {total} orders, {len(wrong)} wrong", wrong[:3])


if __name__ == "__main__":
    if sys.argv[1] == "check":
        for path in sys.argv[2:]:
            check(path)
    else:
        {"edits": edits, "orders": orders, "sequences": sequences, "large": large}[sys.argv[1]]()
        assert len({case[0] for case in cases}) == len(cases)
        with open(sys.argv[2], "w", encoding="utf-8") as file:
            file.write("\x1e".join("\x1f".join(case) for case in cases))
        print(f"{len(cases)} cases")
