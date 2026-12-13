#!/usr/bin/env python3
"""Package only reviewed module sources, never runtime state or device data."""
import hashlib
import argparse
import gzip
from pathlib import Path
import tarfile
import zipfile

base = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument('--output-dir', type=Path, default=base / 'dist')
release = parser.parse_args().output_dir.resolve()
release.mkdir(parents=True, exist_ok=True)
files = ('module.prop', 'skip_mount', 'mode', 'customize.sh', 'service.sh',
         'powercfg.sh', 'collect.sh', 'bugreport.sh', 'uninstall.sh')
checksums = []
for mode in ('p', 'b', 'f'):
    archive = release / f'sagit-v19-pbf-{mode}-0.1-candidate.zip'
    with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED) as out:
        for name in files + ('README.md', 'LICENSE'):
            data = (base / 'module' / name).read_bytes() if name in files else (base / name).read_bytes()
            if name == 'mode':
                data = (mode + '\n').encode()
            elif name == 'module.prop':
                data = data.decode().replace('默认 b', f'默认 {mode}').encode()
            info = zipfile.ZipInfo(name, date_time=(2026, 12, 13, 0, 0, 0))
            info.create_system = 3
            info.external_attr = (0o100755 if name.endswith('.sh') else 0o100644) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            out.writestr(info, data)
    with zipfile.ZipFile(archive) as check:
        assert check.testzip() is None
        assert set(check.namelist()) == set(files) | {'README.md', 'LICENSE'}
        assert check.read('mode') == (mode + '\n').encode()
    checksums.append(hashlib.sha256(archive.read_bytes()).hexdigest() + '  ' + archive.name + '\n')
    print(archive)
source = release / 'sagit-v19-pbf-source-0.1-candidate.tar.gz'
source_files = [Path('module') / name for name in files]
source_files += [Path(name) for name in ('README.md', 'LICENSE', 'package.py', 'tests/test_profiles.py')]
with source.open('wb') as raw:
    with gzip.GzipFile(filename='', fileobj=raw, mode='wb', mtime=0) as compressed:
        with tarfile.open(fileobj=compressed, mode='w') as bundle:
            for relative in sorted(source_files):
                path = base / relative
                info = bundle.gettarinfo(str(path), arcname='sagit-v19-pbf/' + str(relative))
                info.uid = info.gid = 0
                info.uname = info.gname = 'root'
                info.mtime = 1797076800
                info.mode = 0o755 if path.suffix == '.sh' else 0o644
                with path.open('rb') as stream:
                    bundle.addfile(info, stream)
checksums.append(hashlib.sha256(source.read_bytes()).hexdigest() + '  ' + source.name + '\n')
(release / 'PBF-TESTING.md').write_bytes((base / 'README.md').read_bytes())
checksums.append(hashlib.sha256((release / 'PBF-TESTING.md').read_bytes()).hexdigest() + '  PBF-TESTING.md\n')
(release / 'SHA256SUMS').write_text(''.join(checksums))
print((release / 'SHA256SUMS').read_text(), end='')
