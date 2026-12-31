#!/bin/bash
set -euo pipefail
LARP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LARP_BUILD="$LARP_ROOT/build"
LARP_DERIVED_DATA="${LARP_DERIVED_DATA:-$LARP_BUILD/DerivedData301}"
mkdir -p "$LARP_BUILD"
xcodebuild -project "$LARP_ROOT/lara.xcodeproj" -scheme lara \
  -configuration Release -sdk iphoneos -derivedDataPath "$LARP_DERIVED_DATA" \
  build CODE_SIGNING_ALLOWED=NO > "$LARP_BUILD/xcodebuild.log" 2>&1 || {
  tail -80 "$LARP_BUILD/xcodebuild.log"
  exit 1
}
LARP_APP="$LARP_DERIVED_DATA/Build/Products/Release-iphoneos/Larp.app"
test -d "$LARP_APP"
python3 - "$LARP_APP" "$LARP_BUILD" <<'PY'
from pathlib import Path
import plistlib, shutil, sys, zipfile, hashlib, stat
app, build = map(Path, sys.argv[1:])
info = plistlib.loads((app / 'Info.plist').read_bytes())
assert info['CFBundleIdentifier'] == 'com.lumid.larp'
package = build / 'Package'
if package.exists(): shutil.rmtree(package)
(package / 'Payload').mkdir(parents=True)
shutil.copytree(app, package / 'Payload' / 'Larp.app', ignore=shutil.ignore_patterns('._*', '.DS_Store', '__MACOSX'))
ipa = build / 'Larp-unsigned.ipa'
if ipa.exists(): ipa.unlink()
# Write a plain ZIP without AppleDouble/resource-fork entries. Some signers
# mistake Payload/._Name.app for an application bundle.
with zipfile.ZipFile(ipa, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
    def directory(name):
        entry = zipfile.ZipInfo(name)
        entry.create_system = 3
        entry.external_attr = ((stat.S_IFDIR | 0o755) << 16) | 0x10
        archive.writestr(entry, b'')
    directory('Payload/')
    for path in sorted((package / 'Payload').rglob('*')):
        relative = path.relative_to(package).as_posix()
        if path.is_dir(): directory(relative + '/')
        else: archive.write(path, relative)
with zipfile.ZipFile(ipa) as archive:
    assert archive.testzip() is None
    names = archive.namelist()
    assert all(not any(part.startswith('._') or part in {'.DS_Store', '__MACOSX'}
                       for part in name.split('/')) for name in names)
    bundles = [name for name in names if name.startswith('Payload/') and name.endswith('.app/') and name.count('/') == 2]
    assert bundles == ['Payload/Larp.app/'], bundles
    packed_info = plistlib.loads(archive.read('Payload/Larp.app/Info.plist'))
    executable = packed_info['CFBundleExecutable']
    assert executable == 'Larp'
    executable_info = archive.getinfo('Payload/Larp.app/' + executable)
    assert (executable_info.external_attr >> 16) & stat.S_IXUSR
    assert packed_info['CFBundlePackageType'] == 'APPL'
    assert packed_info['CFBundleIdentifier'] == 'com.lumid.larp'
checksum = hashlib.sha256(ipa.read_bytes()).hexdigest()
(ipa.with_suffix('.ipa.sha256')).write_text(f'{checksum}  {ipa.name}\n')
print(f'Built {ipa}')
PY
