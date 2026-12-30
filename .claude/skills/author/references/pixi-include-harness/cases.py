"""The rows that decided pixi #3556, on any number of built programs. One letter each, about half a minute.

    python3 cases.py pin=bins/pin reference=bins/reference solver=bins/solver

ok   as it should be      XX   a fault      --   the program cannot do it (the pin has no `include`)

The first block needs the feature: a file outside the manifest whose content counts as if it were written there. For
another feature of that kind change INCLUDE and FILE. The second block uses no new key at all, so it fits every task
that touches add, remove, upgrade, channels or a pyproject.toml. The third block is what the final prompt rules out.
"""
import hashlib, io, json, os, re, shutil, subprocess, sys, tarfile, tempfile
from concurrent.futures import ThreadPoolExecutor

INCLUDE, FILE = "include = { conda-env = 'environment.yml' }\n", "environment.yml"
deps = lambda *names: "dependencies: [" + ", ".join(names) + "]\n"
VERSIONS = {"core": ["1.0", "1.5", "2.0"], "app": ["1"], "numpy": ["1", "2"], "tool": ["1", "2"], "python": ["3.10", "3.12"], "net": ["1"]}
DEPENDS = {"app": ["core"], "net": ["__cuda >=12"]}


def channel(folder):
    records = {}
    for sub in ("linux-64", "noarch"):
        os.makedirs(f"{folder}/{sub}")
    for name, versions in VERSIONS.items():
        for version in versions:  # real packages with one file in them, so that `install` works without a network
            depends, buffer, body, marker = DEPENDS.get(name, []), io.BytesIO(), version.encode(), f"share/{name}.txt"
            index = dict(name=name, version=version, build="0", build_number=0, subdir="linux-64", depends=depends)
            paths = {"paths": [{"_path": marker, "path_type": "hardlink", "sha256": hashlib.sha256(body).hexdigest(), "size_in_bytes": len(body)}], "paths_version": 1}
            with tarfile.open(fileobj=buffer, mode="w:bz2") as archive:
                for path, data in (("info/index.json", json.dumps(index).encode()), ("info/files", f"{marker}\n".encode()), ("info/paths.json", json.dumps(paths).encode()), (marker, body)):
                    entry = tarfile.TarInfo(path)
                    entry.size = len(data)
                    archive.addfile(entry, io.BytesIO(data))
            data, file = buffer.getvalue(), f"{name}-{version}-0.tar.bz2"
            open(f"{folder}/linux-64/{file}", "wb").write(data)
            records[file] = dict(index, sha256=hashlib.sha256(data).hexdigest(), md5=hashlib.md5(data).hexdigest(), size=len(data))
    for sub, packages in (("linux-64", records), ("noarch", {})):
        json.dump({"info": {"subdir": sub}, "packages": packages, "packages.conda": {}}, open(f"{folder}/{sub}/repodata.json", "w"))


class Project:
    def __init__(self, program, files):
        self.program, self.dir = program, os.path.realpath(tempfile.mkdtemp())
        shutil.copytree(CHANNEL, f"{self.dir}/one")
        self.manifest = next(iter(files))
        for path, text in files.items():
            self.write(path, text)

    def write(self, path, text):
        open(f"{self.dir}/{path}", "w").write(text.replace("{one}", f"file://{self.dir}/one"))

    def read(self, path):
        path = f"{self.dir}/{path}"
        return open(path).read().replace(f"file://{self.dir}/one", "{one}") if os.path.exists(path) else ""

    def __call__(self, *args):
        env = dict(os.environ, PIXI_HOME=f"{self.dir}/.h", PIXI_CACHE_DIR=f"{self.dir}/.c", NO_COLOR="1", CONDA_OVERRIDE_CUDA="")
        run = subprocess.run([self.program, *args], cwd=self.dir, env=env, capture_output=True, text=True, timeout=120)
        self.out = run.stdout + run.stderr
        return run.returncode == 0

    fresh = lambda self: self("lock", "--check")


W = "[workspace]\nchannels = ['{one}']\nplatforms = ['linux-64']\n"
DEV = "[feature.dev.tasks]\nhello = 'echo hello'\n[environments]\ndev = ['dev']\n"
PY = "[project]\nname = 'x'\nversion = '1'\nrequires-python = '>=3.10'\n" + W.replace("[", "[tool.pixi.", 1)
TOOL = "[tool.pixi.dependencies]\ntool = '1.*'\n"


def edited(*command, listed="", new=deps("core=2"), then=lambda p: p.fresh()):
    """The file changes, then the command runs."""
    def row(program):
        p = Project(program, {"pixi.toml": W + INCLUDE + listed, FILE: deps("core=1")})
        if not p("lock"):
            return None
        p.write(FILE, new)
        return p(*command) and then(p)
    return row


def installs(program):
    p = Project(program, {"pixi.toml": W + INCLUDE, FILE: deps("core=1")})
    if not p("install"):
        return None
    p.write(FILE, deps("core=2"))
    return p("upgrade") and p.read(".pixi/envs/default/share/core.txt") == "2.0"


def dry_run(program):
    p = Project(program, {"pixi.toml": W + INCLUDE, FILE: deps("core=1")})
    if not p("lock"):
        return None
    lock = p.read("pixi.lock")
    p.write(FILE, deps("core=2"))
    return p("upgrade", "--dry-run") and "core" in p.out and p.read("pixi.lock") == lock


def suggestion(program):
    p = Project(program, {"pixi.toml": W + INCLUDE + "[feature.gpu.dependencies]\ntool = '1.*'\n[environments]\nfull = ['gpu']\n", FILE: deps("app", "core=1")})
    if not p("lock"):
        return None
    refused = not p("remove", "app", "--feature", "gpu", "--no-install")
    return refused and "try `pixi remove" not in " ".join(w for w in p.out.split() if w.isascii())


def task_refused(program):
    text = "[workspace]\nchannels = ['{one}']\nplatforms = ['linux-64', { name = 'gpu', subdir = 'linux-64', cuda = '99' }]\n"
    text += "[feature.gpu]\nplatforms = ['gpu']\n" + INCLUDE + "[feature.gpu.tasks]\ntrain = 'echo training'\n[environments]\ngpu = ['gpu']\n"
    p = Project(program, {"pixi.toml": text, FILE: deps("net")})
    return None if not p("lock") else not p("run", "train")


def urls(p, environment):
    p("workspace", "channel", "list", "--urls")
    part = next((x for x in p.out.split("Environment: ") if x.startswith(environment + "\n")), "")
    return [line.rstrip("/") for line in part.splitlines() if line.startswith("- ")]


def once(workspace, file):
    def row(program):
        p = Project(program, {"pixi.toml": W.replace("{one}", workspace) + "[feature.gpu]\n" + INCLUDE + "[environments]\nfull = ['gpu']\n", FILE: file})
        found = urls(p, "full")
        return None if not found else len(found) == len(set(found))
    return row


def explicit(program):
    p = Project(program, {"pixi.toml": W + INCLUDE, FILE: deps("NumPy=1")})
    return None if not p("lock") else p("list", "--explicit", "--no-install") and "numpy" in p.out


def archive_url(program):
    p = Project(program, {"pixi.toml": W + INCLUDE, FILE: "dependencies: [\"core[url='file:///nowhere/core.zip']\"]\n"})
    p("task", "list")
    return None if "not expected here" in p.out else "pixi-build" in p.out


def two_spellings(program):
    p = Project(program, {"pixi.toml": W.replace("['{one}']", "['conda-forge', 'https://conda.anaconda.org/conda-forge']")})
    return p("workspace", "channel", "list") and p.out.count("\n- ") == 2


def two_spellings_beside_an_include(program):
    text = W.replace("['{one}']", "['conda-forge', 'https://conda.anaconda.org/conda-forge']") + INCLUDE
    p = Project(program, {"pixi.toml": text, FILE: deps("numpy")})
    return None if not p("workspace", "channel", "list") else p.out.count("\n- ") == 2


def implicit_python(program):
    p = Project(program, {"pyproject.toml": PY + TOOL})
    return p("lock") and p("upgrade", "python", "tool", "--no-install") and '">=2,<3"' in p.read("pyproject.toml")


def listed_python(program):
    p = Project(program, {"pyproject.toml": PY + TOOL + "python = '3.10.*'\n"})
    return p("lock") and p("upgrade", "--no-install") and "python = '3.10.*'" in p.read("pyproject.toml")


def python_guard(program):
    p = Project(program, {"pyproject.toml": PY.replace("requires", "dependencies = ['six']\nrequires") + TOOL + "python = '3.10.*'\n"})
    return not p("remove", "python", "--frozen", "--no-install") and "PyPI" in p.out


def python_removed(program):
    p = Project(program, {"pyproject.toml": PY + TOOL + "python = '3.10.*'\n"})
    return p("lock") and p("remove", "python", "--no-install") and p.fresh()


def two_platforms(program):
    text = W.replace("'linux-64'", "'linux-64', 'osx-64'") + "[target.linux-64.dependencies]\ncore = '*'\n[target.osx-64.tasks]\na = 'b'\n"
    return not Project(program, {"pixi.toml": text})("remove", "core", "--platform", "linux-64", "--platform", "osx-64", "--frozen", "--no-install")


BLOCKS = {
    "with the feature": {
        "file changed, nothing listed: upgrade, then lock --check": edited("upgrade", "--no-install"),
        "the same with -f of a feature that includes nothing": edited("upgrade", "-f", "dev", "--no-install", listed=DEV),
        "the same with --json": edited("upgrade", "--json", "--no-install"),
        "the same with everything listed excluded": edited("upgrade", "--exclude", "tool", "--no-install", listed="[dependencies]\ntool = '1.*'\n"),
        "upgrade also updates the installed environment": installs,
        "upgrade --dry-run shows the change and writes nothing": dry_run,
        "a failed remove suggests no command that fails too": suggestion,
        "a task is refused where the file's packages cannot run": task_refused,
    },
    "without the feature, judged by the pin": {
        "a channel listed by name and by URL stays listed twice": two_spellings,
        "pyproject: upgrade python tool, python only from requires-python": implicit_python,
        "pyproject: upgrade leaves a listed python alone": listed_python,
        "pyproject: remove python is refused with PyPI packages": python_guard,
        "remove on two platforms, one without a table, is refused": two_platforms,
        "pyproject: remove python, then lock --check (the pin fails)": python_removed,
    },
    "ruled out by the final prompt": {
        "URL in the workspace, URL::package in a feature's file": once("{one}", "dependencies: ['{one}::numpy']\n"),
        "conda-forge in the workspace, conda-forge::x in a feature's file": once("conda-forge", "dependencies: ['conda-forge::numpy']\n"),
        "two spellings stay two when a file brings no channel": two_spellings_beside_an_include,
        "NumPy in the file is explicit in pixi list": explicit,
        "package[url=...] without the pixi-build preview is refused": archive_url,
    },
}

if __name__ == "__main__":
    programs = dict(a.split("=", 1) for a in sys.argv[1:])
    CHANNEL = f"{tempfile.mkdtemp()}/one"
    channel(CHANNEL)
    print(" " * 66 + "  ".join(f"{name[:9]:9}" for name in programs))
    with ThreadPoolExecutor(int(os.environ.get("JOBS", 4))) as pool:
        for title, rows in BLOCKS.items():
            print(title)
            for row, check in rows.items():
                answers = pool.map(lambda path: check(os.path.abspath(path)), programs.values())
                print(f"  {row:64}" + "  ".join(f"{'--' if a is None else 'ok' if a else 'XX':9}" for a in answers))
