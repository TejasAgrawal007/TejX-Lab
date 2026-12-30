#!/usr/bin/env python3
"""Writes an offline conda channel: channel.py DIR SPEC...

SPEC is name=version[@subdir][:dep,dep][|export|export]. An export is a run export of that package. Its prefix says
which kind: none is weak, ! is strong, ~ is a weak constraint, !~ is a strong constraint.

    channel.py ch compiler=1.0.0 "compiler=2.0.0|!compiler >=2,<3|~runtime >=2" "tool=1.0.0:compiler <3"
"""
import hashlib, importlib.util, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
s = importlib.util.spec_from_file_location("backend", os.path.join(HERE, "recording-backend.py"))
backend = importlib.util.module_from_spec(s); s.loader.exec_module(backend)
KINDS = (("!~", "strong_constrains"), ("!", "strong"), ("~", "weak_constrains"), ("", "weak"))


def package(root, spec):
    spec, *exports = spec.split("|")
    name, rest = spec.split("=", 1)
    version, _, depends = rest.partition(":")
    version, _, subdir = version.partition("@")
    subdir, build = subdir or "noarch", "h_" + subdir.replace("-", "_") if subdir else "0"
    index = {"name": name, "version": version, "build": build, "build_number": 0, "subdir": subdir,
             **({"noarch": "generic"} if subdir == "noarch" else {}), "depends": [d for d in depends.split(",") if d]}
    body = json.dumps(version).encode()
    files = {f"share/{name}/version": body, "info/index.json": json.dumps(index).encode()}
    files["info/paths.json"] = json.dumps({"paths_version": 1, "paths": [{
        "_path": f"share/{name}/version", "path_type": "hardlink", "sha256": hashlib.sha256(body).hexdigest(), "size_in_bytes": len(body)}]}).encode()
    if exports:
        kinds = {}
        for e in exports:
            prefix, kind = next(k for k in KINDS if e.startswith(k[0]))
            kinds.setdefault(kind, []).append(e[len(prefix):])
        files["info/run_exports.json"] = json.dumps(kinds).encode()
    file = f"{name}-{version}-{build}.tar.bz2"
    path = os.path.join(root, subdir, file)
    backend.write_tar(path, files)
    raw = open(path, "rb").read()
    return file, {**index, "sha256": hashlib.sha256(raw).hexdigest(), "md5": hashlib.md5(raw).hexdigest(), "size": len(raw)}


def write(root, specs):
    packages = dict(package(root, s) for s in specs)
    for subdir in ("noarch", "linux-64", "osx-arm64"):
        os.makedirs(os.path.join(root, subdir), exist_ok=True)
        json.dump({"info": {"subdir": subdir}, "packages": {k: v for k, v in packages.items() if v["subdir"] == subdir},
                   "packages.conda": {}, "repodata_version": 1}, open(os.path.join(root, subdir, "repodata.json"), "w"))


if __name__ == "__main__":
    write(sys.argv[1], sys.argv[2:])
