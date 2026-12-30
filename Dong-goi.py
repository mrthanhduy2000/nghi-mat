"""Tạo các gói độc lập sau khi đã kiểm thử. python3 Dong-goi.py [--windows THU_MUC_PHAT_HANH]"""
from pathlib import Path
import argparse, hashlib, os, plistlib, tempfile, zipfile, subprocess
base = Path(__file__).resolve().parent
from phien_ban import history_html, verify_project
from Windows.verify_release import verify_release
out = base / 'Release'
def export(name, paths, version, staging):
    root = 'NghiMat-' + name + '-' + version
    dest = staging / (root + '.zip')
    with tempfile.TemporaryDirectory(dir=out) as temp:
        target = Path(temp) / dest.name
        with zipfile.ZipFile(target, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=8) as zipout:
            for source, relative in sorted(paths, key=lambda pair: str(pair[1])):
                if not source.is_file() or source.is_symlink():
                    raise RuntimeError(str(source))
                zipout.write(source, root + '/' + relative.as_posix())
        with zipfile.ZipFile(target) as z:
            if not z.namelist() or len(set(z.namelist())) != len(z.namelist()) or z.testzip():
                raise RuntimeError('Gói phát hành chưa hợp lệ')
            for source, relative in paths:
                if z.read(root + '/' + relative.as_posix()) != source.read_bytes():
                    raise RuntimeError(str(source))
        os.replace(target, dest)
    return dest

def local(files):
    return [(name, name.relative_to(base)) for name in files]

def collect(folder, suffixes):
    for p in folder.rglob('*'):
        if any(part.startswith('.') or part in ('obj','bin','Release','NghiMat.app','sdk','Results')
               for part in p.relative_to(folder).parts):
            continue
        if p.is_file() and p.suffix.lower() in suffixes:
            yield p

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--windows', type=Path)
    args = parser.parse_args()
    rows = verify_project()
    version, build = rows[-1]['version'], rows[-1]['build']
    mac = base / 'Mac/NghiMat.app'
    installer = [base / p for p in ['HUONG-DAN-MAC.md','Cap-nhat-Nghi-Mat.command','NghiMat-Mac-LuuChayNgay.sh']]
    info = plistlib.loads((mac / 'Contents/Info.plist').read_bytes())
    if info.get('NghiMatRelease') != version or info['CFBundleShortVersionString'] != build or info['CFBundleIdentifier'] != 'vn.cagao.nghimat':
        raise RuntimeError('Cần biên dịch lại ứng dụng Mac')
    for script in (installer[1], installer[2], mac / 'Contents/MacOS/NghiMat'):
        if not os.access(script, os.X_OK):
            raise RuntimeError('Thiếu quyền chạy ' + script.name)
    for script in installer[1:]:
        subprocess.run(['bash', '-n', str(script)], check=True)
    subprocess.run(['codesign','--verify','--strict',str(mac)],check=True)
    subprocess.run([str(mac / 'Contents/MacOS/NghiMat'),'--check'],check=True,stdout=subprocess.DEVNULL)
    files = [p for p in mac.rglob('*') if p.is_file() and not p.name.startswith('.')]
    bundles = {'Mac': local(installer+files)}
    sources = installer + [base/'KE-HOACH.md',base/'Dong-goi.py', base/'phien_ban.py', base/'test_release.py',
                           base/'Windows/verify_release.py', base/'Shared/releases.html']
    sources += list(collect(base/'Shared',{'.json'}))
    sources += list(collect(base/'Mac',{'.swift','.c','.wav','.png','.sh','.py'}))
    sources.append(base/'Windows/src/.editorconfig')
    sources += [p for p in collect(base/'Windows',{'.csproj','.cs','.ico','.ps1','.manifest','.cmd','.md','.html','.png'}) if p != base/'Windows/Lich-su.html']
    test = base / 'Results' / build
    if test.is_dir():
        sources += [p for p in test.iterdir() if p.name in ['KET-QUA.md','Mac.txt','Windows.md','Installer.txt'] or (p.name.startswith('RAM') and p.suffix in {'.md','.json','.csv','.txt'})]
    bundles['Source'] = local(sources)
    if args.windows:
        folder = args.windows.resolve()
        verify_release(folder/'NghiMat.exe',build)
        bundle = ['NghiMat.exe','README.txt','Huong-dan.html'] + [p.name for p in (base/'Windows/launch').glob('*.cmd')]
        if (base/'Windows/README.md').read_bytes() != (folder/'README.txt').read_bytes():
            raise RuntimeError('Cần cập nhật lại hướng dẫn Windows')
        for name in bundle[2:]:
            original = base/'Windows' / ('launch' if name.endswith('.cmd') else '') / name
            if original.read_bytes() != (folder/name).read_bytes():
                raise RuntimeError('Tệp Windows không khớp ' + name)
        bundles['Windows-x64'] = [(folder/name, Path(name)) for name in bundle]

    # Validate all platforms and stage every requested archive before publishing any.
    out.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as temp:
        staging = Path(temp)
        history = staging / 'Lich-su.html'
        history.write_text(history_html(rows), encoding='utf-8')
        packages = []
        for name, paths in bundles.items():
            paths.append((history, Path(history.name)))
            if name == 'Source':
                paths.append((history, Path('Windows') / history.name))
            packages.append(export(name, paths, version, staging))
        for file in packages:
            dest = out / file.name
            os.replace(file, dest)
            print(dest.name, dest.stat().st_size, hashlib.sha256(dest.read_bytes()).hexdigest())
        for target in [base, base / 'Windows']:
            dest = target / history.name
            publish_history(history, dest)

def publish_history(history, dest):
    # A previous download may be hard-linked to dest. Leave that edition intact.
    if not dest.exists() or dest.read_bytes() != history.read_bytes():
        next_history = history.parent / 'history-next.html'
        next_history.write_bytes(history.read_bytes())
        os.replace(next_history, dest)


if __name__ == '__main__':
    main()
