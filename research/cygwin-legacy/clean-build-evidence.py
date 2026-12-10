#!/usr/bin/env python3
# Pending: first hosted cold build; Win7 hardware and LAN remain untested.
# Boundary: candidate evidence only; no licence approval or release operations.
# Optimization: copy the exact tested ZIP; never repackage it or restore old runs.
# Risks: mismatched run identity, archive hash or runtime source lock; reject those.
# Verification: same-run source/functional evidence, complete and partial results.
"""Assemble one clean build's deliverables without modifying tested ZIP bytes."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import zipfile


INSTALL_CANDIDATE = 'samba-4.25.1-win7-x64-candidate.zip'
INSTALL_NAME = 'samba-4.25.1-win7-x64.zip'
SOURCE_NAME = 'samba-4.25.1-corresponding-source-review.zip'
SAMBA_COMMIT = '02e8e3f93f4af787bcb3389cbff9e22e74567eb2'
SETUP_COMMIT = '7acf6381077a05ac6f2b5c33b6d722b274ab0e24'


def digest(path: Path) -> str:
    """Return the SHA-256 digest without buffering the entire archive."""
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def verified_archive(directory: Path, filename: str) -> Path:
    """Verify a single expected SHA256SUMS record."""
    path = directory / filename
    expected = (directory / 'SHA256SUMS').read_text(encoding='utf-8').strip()
    if expected != f'{digest(path)}  {filename}':
        raise ValueError(f'Archive checksum mismatch: {path}')
    return path


def read_json(path: Path) -> dict:
    value = json.loads(path.read_text(encoding='utf-8-sig'))
    if not isinstance(value, dict):
        raise ValueError(f'Expected JSON object: {path}')
    return value


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2) + '\n', encoding='utf-8')


def evidence_for(path: Path, expected: dict, flags: tuple[str, ...]) -> dict:
    value = read_json(path)
    if any(value.get(key) != wanted for key, wanted in expected.items()):
        raise ValueError(f'Functional evidence identity mismatch: {path}')
    if any(value.get(flag) is not True for flag in flags):
        raise ValueError(f'Missing successful functional assertion: {path}')
    return value


def unique_member(archive: zipfile.ZipFile, name: str) -> bytes:
    """Read only one exact non-directory metadata member."""
    members = [member for member in archive.infolist() if member.filename == name]
    if len(members) != 1 or members[0].is_dir():
        raise ValueError(f'Missing or ambiguous ZIP member: {name}')
    return archive.read(members[0])


def collect(inputs: Path, output: Path) -> dict:
    run = os.environ['GITHUB_RUN_ID']
    attempt = os.environ['GITHUB_RUN_ATTEMPT']
    project = os.environ['GITHUB_SHA']
    if attempt != '1':
        raise ValueError('A new full workflow run is required')
    native_result = os.environ['NATIVE_RESULT']
    tcp_result = os.environ['TCP445_RESULT']
    sources_result = os.environ['SOURCES_RESULT']
    install = verified_archive(inputs / 'installation', INSTALL_CANDIDATE)
    install_hash = digest(install)
    expected = {'run_id': run, 'run_attempt': attempt,
                'project_head_sha': project, 'zip_sha256': install_hash}
    with zipfile.ZipFile(install) as archive:
        lock_bytes = unique_member(archive, 'runtime-lock.json')
    lock = json.loads(lock_bytes)
    if len(lock['packages']) != 83:
        raise ValueError('Unexpected runtime package count')
    native = None
    tcp = None
    if native_result == 'success':
        native = evidence_for(inputs / 'native/native-evidence.json', expected,
                              ('native_manager_pass', 'native_whitelist_pass'))
        if native.get('native_port_445') not in {'occupied-on-host', 'tested'}:
            raise ValueError('Invalid native TCP 445 evidence')
    if tcp_result == 'success':
        tcp = evidence_for(inputs / 'tcp445/tcp445-evidence.json', expected,
                           ('container_tcp445_dual_stack_pass', 'anonymous_denied'))
    functional = {
        **expected,
        'status': 'functional-acceptance-pass' if native and tcp else 'functional-acceptance-incomplete',
        'native_job_result': native_result,
        'tcp445_job_result': tcp_result,
        'native_manager_pass': bool(native),
        'native_whitelist_pass': bool(native),
        'container_tcp445_dual_stack_pass': bool(tcp),
        'anonymous_denied': bool(tcp),
        'native_port_445': native['native_port_445'] if native else 'not-verified',
        'win7_real_machine': 'not-tested',
        'lan_access': 'not-tested',
    }
    source_info = {'collection_status': sources_result, 'licence_status': 'PARTIAL'}
    source = None
    source_manifest = None
    setup_source_commit = None
    if sources_result == 'success':
        source = verified_archive(inputs / 'sources', SOURCE_NAME)
        with zipfile.ZipFile(source) as archive:
            source_lock = unique_member(archive, 'runtime-and-setup/runtime-lock.json')
            if source_lock != lock_bytes:
                raise ValueError('Source archive is not bound to this installation lock')
            source_manifest = json.loads(unique_member(archive, 'runtime-and-setup/SOURCE-MANIFEST.json'))
            setup_source_commit = unique_member(archive, 'runtime-and-setup/setup-source-commit.txt').decode('ascii').strip()
            if setup_source_commit != SETUP_COMMIT:
                raise ValueError('Unexpected Setup source commit')
        if (source_manifest.get('status') != 'candidate-source-correspondence-not-final-license-audit'
                or source_manifest.get('setup_sha256') != lock['setup_sha256']
                or set(source_manifest['packages']) != {entry['package'] for entry in lock['packages']}):
            raise ValueError('Runtime source mapping mismatch')
        source_info.update(filename=SOURCE_NAME, size_bytes=source.stat().st_size,
                           sha256=digest(source))
    output.mkdir(parents=True, exist_ok=False)
    shutil.copyfile(install, output / INSTALL_NAME)
    if source is not None:
        shutil.copyfile(source, output / SOURCE_NAME)
        write_json(output / 'SOURCE-MANIFEST.json', source_manifest)
    write_json(output / 'FUNCTIONAL-EVIDENCE.json', functional)
    (output / 'LICENSE-STATUS.md').write_text(
        '# Licence status: PARTIAL\n\nResearch candidate only. Final Setup linked-input '
        'correspondence and applicable licence/relinking requirements are not approved. '
        'Win7 hardware and LAN are not tested. No publication authorization.\n', encoding='utf-8')
    build = {
        'repository': os.environ['GITHUB_REPOSITORY'],
        'project_head_sha': project, 'run_id': run, 'run_attempt': attempt,
        'build_mode': 'clean',
        'samba': {'version': '4.25.1', 'source_commit': SAMBA_COMMIT},
        'cygwin': {'version': '3.4.10'},
        'setup': {'version': '2.941', 'expected_source_commit': SETUP_COMMIT,
                  'source_commit': setup_source_commit, 'sha256': lock['setup_sha256']},
        'installation': {'filename': INSTALL_NAME, 'size_bytes': install.stat().st_size,
                         'sha256': install_hash},
        'runtime_packages': {'count': len(lock['packages']), 'lock_sha256': hashlib.sha256(lock_bytes).hexdigest()},
        'functional': functional, 'corresponding_source': source_info,
        'release_eligible': False,
    }
    write_json(output / 'BUILD-EVIDENCE.json', build)
    (output / 'SHA256SUMS').write_text(
        ''.join(f'{digest(path)}  {path.name}\n' for path in sorted(output.iterdir())), encoding='utf-8')
    return build


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    result = collect(args.input, args.output)
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
