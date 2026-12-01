#!/usr/bin/env python3
# 待确认：Draft 恢复后的完整安装验收；正式发布后清理研究资产。
# 风险：固定版本与来源、禁止替换或解压到已存在目录；禁止路径穿越。
# 验证：远端资产 ID、大小和 SHA-256、归档完整性及实际编译文件。
"""Recover byte-identical research inputs from the authorized version draft."""

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import stat
import subprocess
import tempfile
import zipfile

REPOSITORY = "Grinch27/samba"
RELEASE_ID = 464396287
ASSETS = {
    "compiled": (816219598, "research-samba-win7-compiled-inputs-run-45965674410.zip",
                 30397705, "86142ca73847f20b4f7670f8d518b6a18346ea36ad80e50edc44fe585b68437a"),
    "offline": (816219716, "research-samba-offline-repository-candidate-run-46593820425.zip",
                57511364, "eced17c3953e024bb7e3b8a5e6bf14cf30772657f29a046a6054c9eadd6fd083"),
}


def restore(kind: str, destination: Path) -> None:
    if os.environ.get("GITHUB_REPOSITORY") != REPOSITORY:
        raise RuntimeError("Unexpected repository")
    asset_id, name, size, expected = ASSETS[kind]
    release = json.loads(subprocess.check_output(
        ["gh", "api", f"repos/{REPOSITORY}/releases/{RELEASE_ID}"]))
    if not (release["draft"] and release["tag_name"] == release["name"] == "4.25.1"):
        raise RuntimeError("Not the authorized version draft")
    matches = [a for a in release["assets"] if a["id"] == asset_id]
    if len(matches) != 1 or any(matches[0].get(k) != v for k, v in {
        "name": name, "size": size, "digest": "sha256:" + expected,
        "state": "uploaded",
    }.items()):
        raise RuntimeError("Unexpected asset metadata")
    with tempfile.TemporaryDirectory() as temporary:
        archive = Path(temporary) / name
        with archive.open("wb") as output:
            subprocess.run(["gh", "api", "-H", "Accept: application/octet-stream",
                            f"repos/{REPOSITORY}/releases/assets/{asset_id}"],
                           stdout=output, check=True)
        with archive.open("rb") as source:
            actual = hashlib.file_digest(source, "sha256").hexdigest()
        if archive.stat().st_size != size or actual != expected:
            raise RuntimeError("Draft archive digest mismatch")
        destination.mkdir(parents=True, exist_ok=False)
        with zipfile.ZipFile(archive) as bundle:
            seen = set()
            for item in bundle.infolist():
                path = PurePosixPath(item.filename)
                if (path.is_absolute() or not path.parts or ".." in path.parts
                        or "\\" in item.filename or ":" in item.filename
                        or stat.S_ISLNK(item.external_attr >> 16)
                        or str(path).casefold() in seen):
                    raise RuntimeError(f"Unsafe or duplicate ZIP entry: {item.filename}")
                seen.add(str(path).casefold())
            bundle.extractall(destination)
    if kind == "compiled":
        manifest = json.loads((destination / "manifest.json").read_text(encoding="utf-8"))
        if manifest["samba_version"] != "4.25.1":
            raise RuntimeError("Unexpected compiled version")
    else:
        if not (destination / "repository/x86_64/setup.ini").is_file():
            raise RuntimeError("Missing native Setup repository")
        if not (destination / "runtime-lock.json").is_file():
            raise RuntimeError("Missing runtime lock")
    print(f"Verified draft recovery PASS: {kind}, asset {asset_id}, SHA-256 {expected}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=ASSETS)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    restore(args.kind, args.destination)
