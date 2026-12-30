#!/usr/bin/env python3
"""Offline JSON-RPC build backend that records the compiler it was really given.

The compiler version is read from conda-meta inside the prefixes Pixi installed, never from the
project model, and is packed into share/<name>/built-with.json of the artifact. Every build is also
appended to $RECORD_LOG.
"""
import bz2, glob, hashlib, io, json, os, sys, tarfile, time

model, config = {}, {}


def deps(kind):
    t = ((model.get("targets") or {}).get("defaultTarget") or {}).get(kind) or {}
    return dict(t)


def named(d, variant):
    out = []
    for name, spec in d.items():
        spec = json.loads(json.dumps(spec))
        if name in variant and "binary" in spec:
            spec["binary"]["version"] = f"{variant[name]}.*"
        out.append({"name": name, **spec})
    return out


def outputs(p):
    cfg = p.get("variantConfiguration") or {}
    keys = [k for k in cfg if any(
        k in deps(x) and (deps(x)[k].get("binary") or {}).get("version") == "*"
        for x in ("buildDependencies", "hostDependencies"))]
    combos = [{}]
    for k in keys:
        combos = [{**c, k: v} for c in combos for v in cfg[k]]
    res = []
    sub = "noarch" if config.get("noarch") else p["hostPlatform"]
    for v in combos:
        build = "h" + hashlib.sha256(json.dumps(v, sort_keys=True).encode()).hexdigest()[:7] + "_0"
        run = named(deps("runDependencies"), {})   # like rattler-build: a variant narrows build and host only
        pin = config.get("pin")
        if pin:
            run = [r for r in run if r["name"] != "compiler"]
            run.append({"name": "compiler", "pinCompatible": {"exact": True} if pin == "exact"
                        else {"lowerBound": "x.x.x", "upperBound": "x"}})
        empty = {"weak": [], "strong": [], "noarch": [], "weakConstrains": [], "strongConstrains": []}
        res.append({
            "metadata": {"name": model["name"], "version": model.get("version") or "0.1.0", "build": build,
                         "buildNumber": 0, "subdir": sub, "noarch": "generic" if sub == "noarch" else None, "license": None,
                         "licenseFamily": None, "purls": None, "pythonSitePackagesPath": None, "variant": v},
            "buildDependencies": {"depends": named(deps("buildDependencies"), v), "constraints": []},
            "hostDependencies": {"depends": named(deps("hostDependencies"), v), "constraints": []},
            "runDependencies": {"depends": run, "constraints": []},
            "ignoreRunExports": {"byName": [], "fromPackage": []},
            "runExports": empty, "inputGlobs": None})
    return {"outputs": res, "inputGlobs": ["**/*.src", "pixi.toml"]}


def build(p):
    o = p["output"]
    name, version, bstr = o["name"], o["version"], o["build"]
    rec = {}
    for kind, key in (("build", "buildPrefix"), ("host", "hostPrefix")):
        for f in sorted(glob.glob(os.path.join((p.get(key) or {}).get("prefix") or "/nonexistent", "share", "*", "*"))):
            rec[f"{kind}:{f.split(os.sep)[-2]}"] = json.loads(open(f).read())
    if os.environ.get("RECORD_LOG"):
        with open(os.environ["RECORD_LOG"], "a") as f:
            f.write(json.dumps({"package": name, "built": rec, "run_depends": [
                f'{d["spec"].get("name")} {d["spec"].get("version")}' if isinstance(d["spec"], dict) else d["spec"]
                for d in p.get("runDependencies") or []]}) + "\n")
    def match(d):
        s = d["spec"]
        if isinstance(s, str):
            return s
        r = f'{s["name"]} {s.get("version") or "*"}'
        return r + (f' {s["build"]}' if s.get("build") else "")
    files = {f"share/{name}/built-with.json": json.dumps(rec, sort_keys=True).encode()}
    idx = {"name": name, "version": version, "build": bstr, "build_number": 0, "subdir": o["subdir"],
           **({"noarch": "generic"} if o["subdir"] == "noarch" else {}), "depends": [match(d) for d in p.get("runDependencies") or []],
           "constrains": [match(d) for d in p.get("runConstraints") or []]}
    paths = {"paths_version": 1, "paths": [
        {"_path": k, "path_type": "hardlink", "sha256": hashlib.sha256(v).hexdigest(), "size_in_bytes": len(v)}
        for k, v in files.items()]}
    files["info/index.json"] = json.dumps(idx).encode()
    files["info/paths.json"] = json.dumps(paths).encode()
    out = os.path.join(p.get("outputDirectory") or p["workDirectory"], f"{name}-{version}-{bstr}.tar.bz2")
    write_tar(out, files)
    return {"output_file": out, "input_globs": ["**/*.src", "pixi.toml"], "name": name, "version": version,
            "build": bstr, "subdir": o["subdir"]}


def write_tar(path, files):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with tarfile.open(path, "w:bz2") as t:
        for k, v in files.items():
            i = tarfile.TarInfo(k)
            i.size, i.mtime, i.mode = len(v), 1700000000, 0o644
            t.addfile(i, io.BytesIO(v))


def main():
    global model, config
    for line in sys.stdin:
        r = json.loads(line)
        m, p = r["method"], r.get("params") or {}
        if m == "negotiateCapabilities":
            res = {"capabilities": {"providesCondaOutputs": True, "providesCondaBuildV1": True}}
        elif m == "initialize":
            model, config = p["projectModel"], p.get("configuration") or {}
            res = {}
        elif m == "conda/outputs":
            res = outputs(p)
        elif m == "conda/build_v1":
            res = build(p)
        else:
            print(json.dumps({"jsonrpc": "2.0", "id": r["id"], "error": {"code": -32601, "message": m}}), flush=True)
            continue
        print(json.dumps({"jsonrpc": "2.0", "id": r["id"], "result": res}), flush=True)


if __name__ == "__main__":
    main()
