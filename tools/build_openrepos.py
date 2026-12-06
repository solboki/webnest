#!/usr/bin/env python3
"""Build and stage an ARM64 WebNest candidate for GitHub/Harpoon or OpenRepos; never upload or install it."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
NAME = 'harbour-webnest'
VERSION = '0.3.0'
RELEASE = '1'
ARCH = 'aarch64'
SOURCE_NAME = 'webnest-0.3.0-rc1'
SPEC = 'rpm/harbour-webnest.spec'
REVIEW = 'PRIVATE RELEASE CANDIDATE: NOT APPROVED FOR PUBLIC BINARY DISTRIBUTION.\n'


def project_url(value):
    if not re.fullmatch(r'https://github\.com/[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_.-]{1,100}', value):
        raise ValueError('Use your actual HTTPS GitHub repository URL without a trailing slash or .git suffix')
    if '/YOUR-ACCOUNT/' in value or value.endswith('.git') or value.rsplit('/',1)[1] in ('.', '..'):
        raise ValueError('Use the repository web URL, not the clone URL')
    return value


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024*1024), b''):
            h.update(block)
    return h.hexdigest()


def source_files(root):
    entries = (root/'RELEASE-FILES.txt').read_text(encoding='utf-8').splitlines()
    if len(entries) != len(set(entries)) or 'RELEASE-FILES.txt' not in entries:
        raise ValueError('Invalid or duplicate release manifest')
    for entry in entries:
        rel = PurePosixPath(entry)
        if not entry or rel.is_absolute() or '..' in rel.parts or str(rel) != entry:
            raise ValueError('Invalid source manifest entry')
        path = root/entry
        if any(p.is_symlink() for p in [path, *[x for x in path.parents if x != root and root in x.parents]]) or not path.is_file():
            raise ValueError('Expected a regular, non-symlink source file: '+entry)
    return entries


def snapshot(root, stage, url):
    entries = source_files(root)
    for entry in entries:
        dest = stage/entry
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(root/entry, dest)
    spec = stage/SPEC
    text = spec.read_text(encoding='utf-8')
    text = re.sub(r'^URL:.*\n', '', text, flags=re.M)
    text = text.replace('License: MIT\n', 'License: MIT\nURL: '+project_url(url)+'\n', 1)
    spec.write_text(text, encoding='utf-8')
    return entries


def check_header(header, url):
    columns = header.strip().split('\t')
    if len(columns) != 6:
        raise ValueError('Unexpected RPM query output')
    name, version, release, arch, actual_url, license_name = columns
    if (name, version, arch, actual_url, license_name) != (NAME, VERSION, ARCH, url, 'MIT'):
        raise ValueError('Unexpected RPM name, version, architecture, URL or license')
    if not re.fullmatch(re.escape(RELEASE) + r'(?:\.[0-9]+)?', release):
        raise ValueError('Expected the revised candidate RPM release series, not an older or unrelated RPM')
    return {'name': name, 'version': version, 'release': release, 'architecture': arch, 'url': actual_url, 'license': license_name}


def check_requires(requirements, spec):
    # Exact declared compatibility floors must be present in the binary RPM.
    # This does not prove resolution or security patch completeness.
    normalized = {' '.join(line.split()) for line in requirements.splitlines()}
    needed = [' '.join(m.split()) for m in re.findall(r'^Requires:\s+([^\n]+)', spec, re.M)]
    missing = [x for x in needed if x not in normalized]
    if missing:
        raise ValueError('Missing declared RPM requirements: '+', '.join(missing))
    return needed


def query(rpm, *args):
    image = re.search(r"^IMAGE='([^']+)'$", (ROOT/'build.sh').read_text(), re.M)[1]
    if shutil.which('rpm'):
        cmd = ['rpm', *args, str(rpm)]
    else:
        cmd = ['docker','run','--rm','--platform','linux/arm64','--network','none','--read-only','--cap-drop','ALL','--security-opt','no-new-privileges','-v',str(rpm.parent)+':/rpms:ro','--entrypoint','/usr/bin/rpm',image,*args,'/rpms/'+rpm.name]
    return subprocess.run(cmd, check=True, stdout=subprocess.PIPE, text=True).stdout


def build(url, output):
    url = project_url(url)
    output = output.resolve()
    if output.exists() or not output.parent.is_dir():
        raise ValueError('Output must be a new directory under an existing parent')
    # Separate source tree: no stale RPMs, cookies, build caches, credentials,
    # Git history or unrelated files from the developer's working directory.
    with tempfile.TemporaryDirectory(prefix='.webnest-stage-', dir=ROOT) as tmp:
        temp = Path(tmp)
        stage = temp/SOURCE_NAME
        stage.mkdir()
        entries = snapshot(ROOT, stage, url)
        result = temp/'result'
        result.mkdir()
        source = result/(SOURCE_NAME+'-source.zip')
        with zipfile.ZipFile(source, 'w', compression=zipfile.ZIP_DEFLATED) as z:
            for entry in entries:
                z.write(stage/entry, SOURCE_NAME+'/'+entry)
        env = dict(os.environ, PYTHONDONTWRITEBYTECODE='1')
        subprocess.run([sys.executable,'-m','unittest','discover','-s','tests','-v'], cwd=stage, env=env, check=True)
        js_test = 'not run: node not found on build host'
        if shutil.which('node'):
            subprocess.run(['node','tests/test_external_links.js'],cwd=stage,check=True)
            js_test = 'passed'
        subprocess.run(['sh','-n','build.sh'],cwd=stage,check=True)
        subprocess.run(['sh','build.sh'],cwd=stage,check=True)
        candidates = [p for p in (stage/'RPMS').rglob('harbour-webnest-0.3.0-*.aarch64.rpm') if p.is_file() and not p.is_symlink()]
        if len(candidates) != 1:
            raise ValueError('Expected exactly one newly built application RPM; found '+str(len(candidates)))
        rpm = candidates[0]
        header = check_header(query(rpm,'-qp','--qf','%{NAME}\t%{VERSION}\t%{RELEASE}\t%{ARCH}\t%{URL}\t%{LICENSE}\n'),url)
        requirements = query(rpm,'-qpR')
        check_requires(requirements,(stage/SPEC).read_text())
        files = query(rpm,'-qpl')
        required_files = ['/usr/bin/harbour-webnest','/usr/share/applications/harbour-webnest.desktop','/usr/share/webnest-payload/Browser.qml','/usr/share/webnest-registrar/registrar.py','/etc/sailjail/permissions/harbour-webnest.profile']
        if not set(required_files).issubset(set(files.splitlines())):
            raise ValueError('Required payload missing from RPM')
        scripts = query(rpm,'-qp','--scripts')
        shutil.copy2(rpm,result/rpm.name)
        (result/'RPM-REQUIRES.txt').write_text(requirements)
        (result/'RPM-FILES.txt').write_text(files)
        (result/'RPM-SCRIPTS.txt').write_text(scripts)
        (result/'BUILD-INFO.json').write_text(json.dumps({**header,'rpm_filename':rpm.name,'source_filename':source.name,'python_tests':'passed','javascript_tests':js_test,'qml_device_validation':'not run by this script','public_release_approved':False},indent=2)+'\n')
        shutil.copy2(stage/'icons/172x172/harbour-webnest.png',result/'WebNest-icon.png')
        (result/'OPENREPOS-LISTING.md').write_text((stage/'docs/OPENREPOS-LISTING.md').read_text().replace('PROJECT_URL',url))
        (result/'GITHUB-RELEASE-NOTES.md').write_text((stage/'docs/GITHUB-RELEASE-NOTES.md').read_text().replace('PROJECT_URL',url))
        shutil.copy2(stage/'docs/HARPOON.md',result/'HARPOON.md')
        for entry in ('RELEASE-CHECKLIST.md','SECURITY.md','PRIVACY.md'):
            shutil.copy2(stage/entry,result/entry)
        (result/'READ-ME-FIRST.txt').write_text(REVIEW+'The RPM and matching source are for maintainer testing.\nSee RELEASE-CHECKLIST.md for unresolved security, dependency and lifecycle gates.\nNo upload, install, signing, or engine redistribution was performed.\n')
        (result/'SHA256SUMS').write_text(''.join(digest(p)+'  '+p.name+'\n' for p in sorted(result.iterdir()) if p.is_file()))
        # Refuse existing output, even if created while the build was running.
        output.mkdir()
        for path in result.iterdir():
            shutil.copy2(path, output/path.name)
    print('Private candidate staged: '+str(output))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project-url',required=True)
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args()
    try:
        build(args.project_url,args.output)
    except (OSError,ValueError,subprocess.SubprocessError) as exc:
        parser.exit(1,'Release staging failed: '+str(exc)+'\n')

if __name__=='__main__':
    main()
