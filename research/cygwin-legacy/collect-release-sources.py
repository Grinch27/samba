#!/usr/bin/env python3
# 待确认：每个运行包的对应源码、Setup 静态链接组件及许可完整性。
# 歧义：源码收集通过不等于最终分发许可审查或 Win7 验收通过。
# 风险：只使用固定索引、签名索引及精确二进制归档哈希匹配。
# 验证：完整 runtime-lock 包集合、来源、大小、SHA-512、源码 ZIP。
"""Collect exact source archives for all selected runtime packages."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import importlib.util
import json
import lzma
from pathlib import Path, PurePosixPath
import shutil
import time
from urllib.error import URLError
from urllib.request import urlopen
import zipfile


def load_helpers():
    spec = importlib.util.spec_from_file_location(
        "prepare_release", Path(__file__).with_name("prepare-release.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def download_source(record, directory):
    base, relative, size, expected = record
    path = PurePosixPath(relative)
    allowed = path.parts and (path.parts[0] in {"x86_64", "noarch"}
                              or (base.startswith("https://mirrors.kernel.org/")
                                  and path.parts[:2] == ("src", "release")))
    if path.is_absolute() or ".." in path.parts or not allowed:
        raise ValueError("Invalid signed source path: " + relative)
    target = directory / path.name
    temporary = target.with_suffix(target.suffix + ".partial")
    for attempt in range(3):
        try:
            with urlopen(base + relative, timeout=120) as response, temporary.open("wb") as out:
                shutil.copyfileobj(response, out)
            with temporary.open("rb") as source:
                actual = hashlib.file_digest(source, "sha512").hexdigest()
            if temporary.stat().st_size != size or actual != expected:
                raise ValueError("Source checksum mismatch: " + relative)
            temporary.replace(target)
            print("Verified source: " + path.name, flush=True)
            return
        except (URLError, TimeoutError, OSError) as error:
            temporary.unlink(missing_ok=True)
            if attempt == 2:
                raise RuntimeError("Source download failed: " + relative) from error
            time.sleep(2 ** attempt)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("lock", "historical", "modern", "materials", "output"):
        parser.add_argument("--" + name, required=True, type=Path)
    args = parser.parse_args()
    helpers = load_helpers()
    historical = lzma.decompress(args.historical.read_bytes())
    if hashlib.sha256(historical).hexdigest() != helpers.INDEX_SHA256:
        raise ValueError("Historical index hash mismatch")
    indexes = {
        "historical": helpers.records(historical, helpers.HISTORICAL),
        "overlay": helpers.records(lzma.decompress(args.modern.read_bytes()), helpers.MODERN),
    }
    lock = json.loads(args.lock.read_text(encoding="utf-8"))
    records = lock["packages"]
    if len(records) != 83 or len({r["package"] for r in records}) != len(records):
        raise ValueError("Unexpected fixed runtime package set")
    args.output.mkdir(parents=True, exist_ok=False)
    sources = args.materials / "cygwin"
    sources.mkdir()
    mapping = {}
    missing = []
    unique = {}
    for package in records:
        name = package["package"]
        if name == "samba-win7":
            if package["version"] != "4.25.1-1" or package["origin"] != "local":
                raise ValueError("Unexpected local Samba package")
            mapping[name] = {"source": ["samba-upstream.tar.gz", "build-project.tar.gz"]}
            continue
        record = indexes[package["origin"]].get((package["archive"], package["sha512"]))
        if not record:
            missing.append(name + ": " + package["archive"])
            continue
        base, relative, size, digest = record
        filename = Path(relative).name
        if filename in unique and unique[filename] != record:
            raise ValueError("Conflicting source archive name: " + filename)
        unique[filename] = record
        mapping[name] = {"binary": package["archive"], "binary_sha512": package["sha512"],
                         "source": "cygwin/" + filename, "url": base + relative,
                         "size": size, "sha512": digest}
    if missing:
        raise ValueError("Missing exact source metadata:\n" + "\n".join(missing))
    if len(mapping) != len(records):
        raise ValueError("Incomplete source correspondence")
    print(f"Exact source metadata: {len(mapping)} packages, {len(unique)} unique archives", flush=True)
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(lambda item: download_source(item, sources), unique.values()))
    for name in ("samba-upstream.tar.gz", "build-project.tar.gz", "setup-source.tar.gz",
                 "setup-signature.txt", "setup-x86_64.exe.sig", "setup-sha256.txt"):
        if not (args.materials / name).is_file():
            raise ValueError("Missing required source/provenance material: " + name)
    (args.materials / "SOURCE-MANIFEST.json").write_text(
        json.dumps({"status": "candidate-source-correspondence-not-final-license-audit",
                    "packages": mapping, "setup_version": "2.941",
                    "setup_sha256": lock["setup_sha256"]}, indent=2) + "\n", encoding="utf-8")
    shutil.copyfile(args.lock, args.materials / "runtime-lock.json")
    target = args.output / "samba-4.25.1-corresponding-source-candidate.zip"
    with zipfile.ZipFile(target, "w", zipfile.ZIP_STORED, allowZip64=True) as archive:
        for path in sorted(args.materials.rglob("*")):
            if path.is_file():
                archive.write(path, path.relative_to(args.materials))
    with zipfile.ZipFile(target) as archive:
        if archive.testzip() is not None:
            raise ValueError("Source archive CRC failure")
    (args.output / "SHA256SUMS").write_text(f"{helpers.sha(target)}  {target.name}\n", encoding="utf-8")
    print("Runtime corresponding-source candidate PASS", flush=True)


if __name__ == "__main__":
    main()
