#!/usr/bin/env python3
"""Random files with [vars], judged by the untouched pixi on the same file with the values written out.

  values.py PIN_BINARY OTHER_BINARY FIRST COUNT     prints every case that differs, then a summary

The written-out file replaces `{{ v }}` by a choice on `pixi.environment.name`, which the untouched pixi knows. Each case is
three commands in one folder, so cached runs are compared as well. A cached task never uses a variable in `env`: the untouched
pixi does not notice an edited `env`, so it is no judge there.
"""
import os, random, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

PIN, OTHER, FIRST, COUNT = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
VARS = ["v0", "v1", "v2", "v3"]
WORDS = ["--release", "a=b", "two words", "x.y", "UP", "--cfg=k", "0", "'q'", "$NO_COLOR-no", "a,b"]
FEATURES = ["f0", "f1", "f2"]


def make(rng):
    word = lambda: rng.choice(WORDS[:7] + WORDS[8:0:-9] if rng.random() < .1 else WORDS[:7])
    tables = {name: {v: word() for v in VARS if rng.random() < .45} for name in ["default"] + FEATURES}
    envs = {}
    for name in ["e0", "e1"]:
        features = rng.sample(FEATURES, rng.randint(1, 3))
        envs[name] = (features, rng.random() < .25)
    template = lambda: rng.choice(["{{ %s }}", "{{ %s | upper }}", "{%% if %s %%}yes{%% endif %%}"][:1 if rng.random() < .8 else 2]) % rng.choice(VARS)
    tasks, names = [], []
    for number in range(rng.randint(2, 5)):
        name = f"t{number}"
        args = [v for v in rng.sample(VARS + ["own"], rng.randint(0, 2))] if rng.random() < .4 else []
        parts = [f"echo {name} {template()} {template() if rng.random() < .5 else 'z'}"]
        if "own" in args:
            parts[0] += " {{ own }}"
        table = {"args": args, "deps": [], "env": None, "inputs": None}
        if rng.random() < .35:
            table["env"] = "m-" + template()
            parts[0] += " $MODE"
        elif rng.random() < .4:
            table["inputs"] = rng.choice(["in.txt", "{{ v0 }}.in", "in.txt"])
        for other in rng.sample(names, min(len(names), rng.randint(0, 2))):
            wanted = next(t for t in tasks if t["name"] == other)["args"]
            values = [rng.choice(["k", template(), "p-" + template()]) for _ in wanted]
            table["deps"].append((other, values, rng.choice([None, None, "e0", "e1", "default"]), rng.random() < .3))
        table.update(name=name, cmd=parts[0], home=rng.choice(["default", "default", "default"] + FEATURES), listed=rng.random() < .15)
        if table["listed"]:
            table["cmd"] = table["cmd"].replace("$MODE", "MODE")
        tasks.append(table)
        names.append(name)
    commands = []
    for _ in range(3):
        defined = sorted({v for t in tables.values() for v in t})
        replaced = {v: word() for v in defined if rng.random() < .3} if rng.random() < .5 else {}
        if rng.random() < .15:
            commands.append((replaced, rng.choice([None, "e0", "e1", "default"]), None, [template(), "end"]))
        else:
            task = rng.choice(tasks[-2:])
            commands.append((replaced, rng.choice([None, None, "e0", "e1", "default"]), task["name"], [rng.choice(["g", "h i"]) for _ in task["args"]]))
    return tables, envs, tasks, commands


def values(tables, envs, name, replaced):
    if name == "default":
        order = ["default"]
    else:
        features, alone = envs[name]
        order = features + ([] if alone else ["default"])
    found = {}
    for feature in order:
        for v, value in tables[feature].items():
            found.setdefault(v, value)
    # a replaced value counts in every environment, also in one without a value of its own
    return {**found, **replaced}


def write_out(text, tables, envs, replaced, own):
    def one(match):
        v, rest = match.group(1), match.group(2)
        if v in own or v not in VARS:
            return match.group(0)
        out = ""
        for name in ["default", "e0", "e1"]:
            value = values(tables, envs, name, replaced).get(v)
            inner = "{{ missing_%s }}" % v if value is None else "{{ %s%s }}" % (quoted(value), rest)
            out += "{%% %s pixi.environment.name == \"%s\" %%}%s" % ("if" if not out else "elif", name, inner)
        return out + "{% endif %}"
    text = re.sub(r"\{\{ (\w+)((?: \| \w+)?) \}\}", one, text)
    return text


def quoted(value):
    return '"' + value + '"'


def toml(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def manifest(case, replaced=None):
    tables, envs, tasks, _ = case
    judge = replaced is not None
    fill = lambda text, own: write_out(text, tables, envs, replaced, own) if judge else text
    lines = ["[workspace]", 'name = "a"', "channels = []", 'platforms = ["linux-64", "linux-aarch64", "osx-arm64"]', ""]
    prefix = lambda name: "" if name == "default" else f"feature.{name}."
    for name, table in tables.items():
        if name != "default" and judge:
            lines += [f"[feature.{name}.activation]", ""]
        if table and not judge:
            lines += [f"[{prefix(name)}vars]"] + [f"{v} = {toml(value)}" for v, value in table.items()] + [""]
        elif name != "default" and not judge:
            lines += [f"[feature.{name}.activation]", ""]
    for task in tasks:
        own = task["args"]
        lines.append(f"[{prefix(task['home'])}tasks.{task['name']}]")
        if task["listed"]:
            lines.append("cmd = [" + ", ".join(toml(fill(w, own)) for w in re.findall(r"\{\{.*?\}\}|\S+", task["cmd"])) + "]")
        else:
            lines.append("cmd = " + toml(fill(task["cmd"], own)))
        if own:
            lines.append("args = [" + ", ".join(toml(a) for a in own) + "]")
        if task["env"]:
            lines.append("env = { MODE = " + toml(fill(task["env"], own)) + " }")
        if task["inputs"]:
            lines.append("inputs = [" + toml(fill(task["inputs"], own)) + "]")
        if task["deps"]:
            entries = []
            for other, given, environment, named in task["deps"]:
                wanted = next(t for t in tasks if t["name"] == other)["args"]
                shown = [("{ %s = %s }" % (n, toml(fill(g, own)))) if named else toml(fill(g, own)) for n, g in zip(wanted, given)]
                entry = f"task = {toml(other)}" + (f", args = [{', '.join(shown)}]" if shown else "") + (f", environment = {toml(environment)}" if environment else "")
                entries.append("{ " + entry + " }")
            lines.append("depends-on = [" + ", ".join(entries) + "]")
        lines.append("")
    lines.append("[environments]")
    for name, (features, alone) in envs.items():
        lines.append(f"{name} = {{ features = {features}, no-default-feature = {str(alone).lower()} }}".replace("'", '"'))
    return "\n".join(lines) + "\n"


def run(binary, folder, words):
    home = os.path.join(folder, "home")
    done = subprocess.run([binary, "run", *words], cwd=folder, env={"PATH": os.environ["PATH"], "HOME": home, "PIXI_HOME": home + "/p", "NO_COLOR": "1"},
                          capture_output=True, text=True, timeout=60)
    unknown = "failed to replace argument placeholders" in done.stderr
    skipped = done.stderr.count("(cache hit)")
    return (done.returncode, done.stdout, unknown, skipped), done.stderr


def one(seed):
    case = make(random.Random(seed))
    tables, envs, tasks, commands = case
    folders = [tempfile.mkdtemp(prefix="cmp") for _ in range(2)]
    try:
        for folder in folders:
            os.mkdir(folder + "/home")
            for name in ["in.txt"] + [w + ".in" for w in WORDS if "/" not in w]:
                open(f"{folder}/{name}", "w").write(name)
        open(folders[1] + "/pixi.toml", "w").write(manifest(case))
        for number, (replaced, environment, task, given) in enumerate(commands):
            open(folders[0] + "/pixi.toml", "w").write(manifest(case, replaced))
            where = ["-e", environment] if environment else []
            flags = [w for v, value in replaced.items() for w in ("--var", f"{v}={value}")]
            if task is None:
                left = ["--templated", *where, "echo", *(write_out(w, tables, envs, replaced, []) for w in given)]
                right = ["--templated", *flags, *where, "echo", *given]
            else:
                left, right = [*where, task, *given], [*flags, *where, task, *given]
            a, first = run(PIN, folders[0], left)
            b, second = run(OTHER, folders[1], right)
            if a != b:
                return seed, number, right, a, b, manifest(case), manifest(case, replaced), first[-600:], second[-600:]
        return None if any(True for _ in commands) else seed
    finally:
        for folder in folders:
            shutil.rmtree(folder, ignore_errors=True)


if __name__ == "__main__":
    with ThreadPoolExecutor(4) as pool:
        bad = [r for r in pool.map(one, range(FIRST, FIRST + COUNT)) if r]
    for seed, number, words, a, b, *files in bad[:int(os.environ.get("SHOW", 3))]:
        print(f"--- seed {seed}, command {number}: {words}\n  pin   {a}\n  other {b}")
        if os.environ.get("FILES"):
            print(*files, sep="\n" + "=" * 20 + "\n")
    print(f"{COUNT - len(bad)} of {COUNT} equal; differ: {[b[0] for b in bad][:30]}")
