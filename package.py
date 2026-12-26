"""Package the modular Swift playground with trained weights and its development files."""
import sys
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED, ZipInfo

root = Path(__file__).resolve().parent
package = root / 'MathInk.swiftpm'
src = package / 'Sources'
out = Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'dist'
if out.resolve().is_relative_to(root) and not out.resolve().is_relative_to(root / "dist"):
    raise SystemExit("Write releases into dist or outside this source tree.")
out.mkdir(exist_ok=True, parents=True)

def archive(dest, files):
    with ZipFile(dest, 'w') as z:
        folders = set()
        for name, data in files.items():
            parents = Path(name).parents
            for folder in reversed(parents):
                if str(folder) == '.' or folder in folders:
                    continue
                folders.add(folder)
                info = ZipInfo(folder.as_posix() + '/')
                info.create_system = 3
                info.external_attr = (0o40755 << 16) | 0x10
                z.writestr(info, b'')
            info = ZipInfo(name)
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            z.writestr(info, data, compress_type=ZIP_DEFLATED)
    with ZipFile(dest) as z:
        assert z.testzip() is None

files = {}
for file in sorted(root.rglob('*')):
    path = file.relative_to(root)
    if file.is_symlink() or not file.is_file():
        continue
    if set(path.parts).intersection({'.git','dist','.build','__pycache__','.swiftpm','xcuserdata','DerivedData','.DS_Store'}):
        continue
    if path.parts[0] not in {'MathInk.swiftpm','MathInk.xcodeproj','ML','Tests','Assets.xcassets','.github','README.md','TESTS.md','REPORT.md','P11-NATIVE.md','P10-GLASS.md','P15-RELEASE.md','package.py','.gitignore'}:
        continue
    if file.name in {'core','.env'} or file.suffix in {'.mobileprovision','.p12','.pem','.key','.p8'}:
        continue
    files['MathLink-Prototype18/' + path.as_posix()] = file.read_bytes()
archive(out / 'MathLink-Prototype18.zip',files)
