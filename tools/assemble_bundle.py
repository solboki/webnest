#!/usr/bin/env python3
"""Assemble a local WebNest + community-engine RPM kit, never install it.

The operator must obtain the engine RPMs and independently approved SHA256SUMS
from a trusted source. Hash checks do not authenticate their publisher.
"""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = '0.3.1'
ARCH = 'aarch64'
FLOORS = {
    'xulrunner-qt5-next153': '153.2.0',
    'qtmozembed-qt5-next153': '1.56.0',
    'embedlite-components-qt5-next153': '2.0.0',
    'sailfish-components-webview-qt5-next153': '1.7.0',
    'sailfish-components-webview-qt5-next153-pickers': '1.7.0',
    'sailfish-components-webview-qt5-next153-popups': '1.7.0',
}
# Snapshot at preparation on 2026-11-30; update after checking Mozilla advisories.
CURRENT_ESR = '153.8.0'
SAFE_RPM = re.compile(r'[A-Za-z0-9][A-Za-z0-9._+-]*\.rpm\Z')


def sha256(path):
    digest = hashlib.sha256()
    with path.open('rb') as src:
        for data in iter(lambda: src.read(1024 * 1024), b''):
            digest.update(data)
    return digest.hexdigest()


def approved_files(text):
    result = {}
    for line in text.splitlines():
        if not line.strip():
            continue
        match = re.fullmatch(r'([0-9A-Fa-f]{64})\s+\*?([A-Za-z0-9][A-Za-z0-9._+-]*\.rpm)', line)
        if not match or match[2] in result:
            raise ValueError('Expected unique SHA256SUMS entries with RPM basenames only')
        result[match[2]] = match[1].lower()
    if len(result) != len(FLOORS):
        raise ValueError('The approved manifest must list exactly six engine RPMs')
    return result


def numeric_version(value):
    if not re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,3}', value):
        raise ValueError('Unsupported package version: ' + value)
    parts = tuple(int(x) for x in value.split('.'))
    return parts + (0,) * (4-len(parts))


def check_metadata(rows, allow_older=False):
    expected = dict(FLOORS, **{'harbour-webnest': VERSION})
    seen = set()
    if len(rows) != len(expected):
        raise ValueError('Incomplete or unexpected RPM metadata')
    for name, version, release, arch in rows:
        if name not in expected or name in seen or arch != ARCH or not release:
            raise ValueError('Unexpected, duplicate or wrong-architecture package: ' + name)
        seen.add(name)
        if name == 'harbour-webnest' and version != VERSION:
            raise ValueError('Wrong WebNest version')
        if numeric_version(version) < numeric_version(expected[name]):
            raise ValueError('Package below compatibility floor: ' + name)
        if name == 'xulrunner-qt5-next153':
            if not version.startswith('153.'):
                raise ValueError('Expected the ESR153 community engine ABI')
            if not allow_older and numeric_version(version) < numeric_version(CURRENT_ESR):
                raise ValueError('Engine predates the recorded Mozilla security release. For private tests only, explicitly use --allow-older-engine.')
    if seen != set(expected):
        raise ValueError('Missing required runtime RPM')


def query_metadata(directory, paths):
    fmt = '%{NAME}\t%{VERSION}\t%{RELEASE}\t%{ARCH}\n'
    if shutil.which('rpm'):
        cmd = ['rpm', '-qp', '--qf', fmt] + [str(directory / p) for p in paths]
    else:
        # Reuse the pinned SDK image on macOS. No network, install, or writable
        # host mount is required just to inspect package headers.
        image = re.search(r"^IMAGE='([^']+)'$", (ROOT/'build.sh').read_text(), re.M)[1]
        cmd = ['docker', 'run', '--rm', '--platform', 'linux/arm64', '--network', 'none', '--read-only', '--cap-drop', 'ALL', '--security-opt', 'no-new-privileges', '-v', str(directory)+':/rpms:ro', '--entrypoint', '/usr/bin/rpm', image, '-qp', '--qf', fmt] + ['/rpms/'+p for p in paths]
    result = subprocess.run(cmd, check=True, stdout=subprocess.PIPE, text=True)
    rows = [tuple(line.split('\t')) for line in result.stdout.splitlines()]
    if any(len(row) != 4 for row in rows):
        raise ValueError('Unexpected RPM query output')
    return rows


def assemble(app, engine_dir, manifest, output, allow_older=False, query=query_metadata):
    approved = approved_files(manifest.read_text(encoding='utf-8'))
    if not SAFE_RPM.fullmatch(app.name) or app.name in approved:
        raise ValueError('Invalid WebNest RPM filename')
    if output.exists():
        raise ValueError('Output already exists; refusing to overwrite')
    if not output.parent.is_dir():
        raise ValueError('Output parent directory does not exist')
    with tempfile.TemporaryDirectory(prefix='webnest-bundle-', dir=output.parent) as tmp:
        stage = Path(tmp).resolve()
        names = [app.name] + sorted(approved)
        for name in names:
            source = app if name == app.name else engine_dir/name
            if source.is_symlink() or not source.is_file():
                raise ValueError('Missing or non-regular RPM: ' + name)
            shutil.copyfile(source, stage/name)
            if name in approved and sha256(stage/name) != approved[name]:
                raise ValueError('Approved checksum mismatch: ' + name)
        rows = query(stage, names)
        check_metadata(rows, allow_older)
        lines = [sha256(stage/name)+'  '+name for name in sorted(names)]
        (stage/'SHA256SUMS').write_text('\n'.join(lines)+'\n')
        (stage/'README.txt').write_text(
            'WebNest '+VERSION+' / Sailfish OS 5.2 / aarch64\n'
            'PRIVATE TEST KIT; not an audited public release.\n'
            'Contains WebNest and the six community Gecko ESR153 RPMs.\n'
            'No stock-browser replacement, repository addition or automatic installation.\n'
            'Review package origins, signatures and SHA256SUMS before installation.\n'
            'Install all RPMs in one normal PackageKit local-files transaction;\n'
            'additional Sailfish system packages may be obtained from enabled repositories.\n'
            'The package manager must enforce dependencies and signature/trust policy.\n'
            'Close all WebNest apps before upgrading. Do not uninstall first.\n'
            'Do not downgrade a newer installed engine or bypass failed dependency checks.\n'
            'See the matching WebNest source docs/DEPENDENCIES.md and SECURITY.md.\n'
            'The recorded security floor is a version check, not proof of backports,\n'
            'engine provenance or a completed security review.\n'
            + ('WARNING: older engine explicitly permitted for private testing.\n' if allow_older else '')
        )
        package = stage/'kit.zip'
        with zipfile.ZipFile(package, 'w', compression=zipfile.ZIP_STORED) as archive:
            for name in names+['SHA256SUMS','README.txt']:
                archive.write(stage/name, name)
        # Exclusive creation: never overwrite a previously generated kit.
        os.link(package, output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app', type=Path, required=True)
    parser.add_argument('--engine-dir', type=Path, required=True)
    parser.add_argument('--approved-sha256', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--allow-older-engine', action='store_true', help='Private testing only, not for publication')
    args=parser.parse_args()
    try:
        assemble(args.app, args.engine_dir, args.approved_sha256, args.output, args.allow_older_engine)
    except (ValueError, OSError, subprocess.SubprocessError) as exc:
        parser.exit(1, 'Bundle refused: '+str(exc)+'\n')
    print('Created '+str(args.output))


if __name__ == '__main__':
    main()
