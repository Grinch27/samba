#!/usr/bin/env python3
# 待确认：Setup 版本约束求解、Win7 实机及按需加载模块。
# 歧义：82 包候选闭包不是数学最小闭包；实际 Setup 安装是本阶段门禁。
# 后续研究：对应源码、正式身份初始化、SMB 协议验收、升级/卸载。
# 潜在优化：仅复用闭包所需的已验证归档。
# 风险：不允许静默替换版本、引入 Python、绕过依赖求解或覆盖用户配置。
# 验证重点：完整原生包、固定归档、Setup 已安装数据库及无 Python。
"""Assemble and verify an experimental Setup-managed Samba repository."""

import argparse
import hashlib
import importlib.util
import io
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import tarfile
import time


def load_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def digest(path, algorithm="sha512"):
    with path.open("rb") as source:
        return hashlib.file_digest(source, algorithm).hexdigest()


def safe_relative(name):
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or not path.parts:
        raise ValueError(f"Unsafe repository path: {name}")
    return path


def add_bytes(archive, name, data, mode=0o644):
    info = tarfile.TarInfo(name)
    info.size = len(data)
    info.mode = mode
    info.mtime = 0
    archive.addfile(info, io.BytesIO(data))


def native_package(compiled, project, repository, records):
    manifest = load_json(compiled / "manifest.json")
    version = manifest["samba_version"] + "-1"
    if not re.fullmatch(r"[0-9]+(?:\.[0-9]+)+-1", version):
        raise ValueError(f"Unexpected Samba package version: {version}")
    relative = f"x86_64/release/samba-win7/samba-win7-{version}.tar.xz"
    target = repository / relative
    target.parent.mkdir(parents=True)
    seen = set()
    with tarfile.open(target, "w:xz", preset=3) as archive:
        for entry in manifest["files"]:
            if entry["origin"] != "samba":
                continue
            path = safe_relative(entry["path"])
            if len(path.parts) != 2 or path.parts[0] != "bin":
                raise ValueError(f"Unexpected Samba build path: {path}")
            if path.name.lower() in seen:
                raise ValueError(f"Duplicate Samba package file: {path}")
            seen.add(path.name.lower())
            source = compiled / path
            if digest(source, "sha256") != entry["sha256"]:
                raise ValueError(f"Compiled Samba file mismatch: {path}")
            add_bytes(archive, "usr/bin/" + path.name, source.read_bytes(), 0o755)
        required = {"smbd.exe", "testparm.exe", "smbpasswd.exe", "smbcontrol.exe"}
        if not required <= seen:
            raise ValueError(f"Missing Samba programs: {required - seen}")
        for name in ("smb.conf", "smbusers"):
            add_bytes(archive, "etc/defaults/etc/samba/" + name,
                      (project / "deployment" / name).read_bytes())
        add_bytes(archive, "etc/postinstall/samba-win7.sh", b"""#!/bin/sh
set -eu
export PATH=/usr/bin:/bin
umask 022
install -d -m 0755 /etc/samba /smb /var/lib/samba /var/cache/samba /var/log/samba /run/samba
install -d -m 0700 /var/lib/samba/private /run/samba/ncalrpc
for name in smb.conf smbusers; do
    if [ ! -e "/etc/samba/$name" ] && [ ! -L "/etc/samba/$name" ]; then
        install -m 0644 "/etc/defaults/etc/samba/$name" "/etc/samba/$name"
    fi
done
""", 0o755)
    providers = load_json(compiled / "runtime-package-candidates.json")["packages"]
    direct = {r["package"] for r in providers}
    direct.update(("bash", "coreutils", "getent", "cygrunsrv"))
    if not direct <= {r["package"] for r in records}:
        raise ValueError("Native package dependencies missing from closure")
    return {
        "package": "samba-win7", "version": version, "archive": relative,
        "size": target.stat().st_size, "sha512": digest(target),
        "category": "Net", "origin": "local", "depends": ", ".join(sorted(direct)),
        "provides": "",
    }


def historical_downloader(project):
    path = project / "research/cygwin-legacy/verify-cache.py"
    spec = importlib.util.spec_from_file_location("fixed_historical", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def assemble(args):
    plan = load_json(args.closure)
    if plan["python_packages"]:
        raise ValueError("Runtime closure contains Python")
    records = plan["packages"]
    if len({r["package"] for r in records}) != len(records):
        raise ValueError("Duplicate selected package")
    repo = args.output / "repository"
    repo.mkdir(parents=True, exist_ok=False)
    historical = historical_downloader(args.project)
    for record in records:
        relative = safe_relative(record["archive"])
        if relative.parts[0] not in {"x86_64", "noarch"}:
            raise ValueError(f"Unexpected package architecture: {relative}")
        if record["origin"] == "historical":
            source = args.historical / "historical" / relative
            if not source.is_file():
                historical.fetch_one((str(relative), record["size"], record["sha512"]),
                                     args.historical / "historical")
        elif record["origin"] == "overlay":
            source = args.overlay / relative.name
        else:
            raise ValueError(f"Unknown package origin: {record['origin']}")
        if not source.is_file() or source.stat().st_size != record["size"]:
            raise ValueError(f"Missing or incomplete fixed archive: {source}")
        dest = repo / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, dest)
    records = records + [native_package(args.compiled, args.project, repo, records)]
    # Setup receives original dependency expressions and virtual provides,
    # not a reduced list with version constraints stripped.
    header = [f"setup-timestamp: {int(time.time())}", "arch: x86_64"]
    blocks = []
    for record in sorted(records, key=lambda item: item["package"]):
        lines = [
            "@ " + record["package"],
            'sdesc: "' + record["package"] + '"',
            "category: " + (record["category"] or "Utils"),
            "version: " + record["version"],
            f"install: {record['archive']} {record['size']} {record['sha512']}",
        ]
        if record["depends"]:
            lines.append("depends2: " + record["depends"])
        if record["provides"]:
            lines.append("provides: " + record["provides"])
        blocks.append("\n".join(lines))
    (repo / "x86_64/setup.ini").write_text("\n".join(header) + "\n\n" +
                                           "\n\n".join(blocks) + "\n", encoding="utf-8")
    shutil.copyfile(args.setup, args.output / "setup-x86_64.exe")
    lock = {"status": "research-install-candidate-not-for-release",
            "packages": records, "version_constraints": plan["version_constraints"],
            "setup_sha256": digest(args.setup, "sha256")}
    (args.output / "runtime-lock.json").write_text(json.dumps(lock, indent=2) + "\n",
                                                    encoding="utf-8")
    print(f"Setup repository: {len(records)} pinned packages including samba-win7")
    for constraint in plan["version_constraints"]:
        print("Preserved version constraint:", constraint)
    print("Archive bytes:", sum(record["size"] for record in records))


def normalized(name):
    return re.sub(r"-(?:x86_64|noarch)$", "",
                  re.sub(r"\.tar\.(?:xz|zst|gz|bz2)$", "", name))


def verify_install(args):
    expected = {r["package"]: normalized(PurePosixPath(r["archive"]).name)
                for r in load_json(args.lock)["packages"]}
    lines = (args.root / "etc/setup/installed.db").read_text(encoding="utf-8").splitlines()
    if not lines or not lines[0].startswith("INSTALLED.DB "):
        raise ValueError("Invalid Setup package database")
    actual = {}
    for line in lines[1:]:
        if line.strip():
            name, filename, *_ = line.split()
            actual[name] = normalized(PurePosixPath(filename).name)
    missing = {k: v for k, v in expected.items() if actual.get(k) != v}
    extra = sorted(actual.keys() - expected.keys())
    if missing or extra:
        raise ValueError(f"Installed package set/version mismatch: {missing}; extra={extra}")
    if any(re.match(r"^(python[0-9]*|libpython)", name) for name in actual):
        raise ValueError("Python in installed package database")
    for name in ("smbd.exe", "testparm.exe", "smbpasswd.exe", "smbcontrol.exe"):
        if not (args.root / "bin" / name).is_file():
            raise ValueError(f"Missing installed executable: {name}")
    print(f"Exact Setup package set PASS: {len(actual)} packages, no Python package")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    build = sub.add_parser("assemble")
    for name in ("closure", "historical", "overlay", "compiled", "project", "setup", "output"):
        build.add_argument("--" + name, type=Path, required=True)
    check = sub.add_parser("verify-install")
    check.add_argument("--root", type=Path, required=True)
    check.add_argument("--lock", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "assemble":
        assemble(args)
    else:
        verify_install(args)


if __name__ == "__main__":
    main()
