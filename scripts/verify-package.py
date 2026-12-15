#!/usr/bin/env python3
"""Verify release app contents and signatures from both downloadable formats."""
import pathlib
import plistlib
import subprocess
import sys
import tempfile


def run(*arguments):
    return subprocess.check_output(arguments, text=True, stderr=subprocess.STDOUT)


def verify(app):
    contents = app / 'Contents'
    with (contents / 'Info.plist').open('rb') as source:
        info = plistlib.load(source)
    with open('Resources/Info.plist', 'rb') as source:
        expected = plistlib.load(source)
    for key in ('CFBundleIdentifier', 'CFBundleShortVersionString', 'CFBundleVersion', 'LSMinimumSystemVersion'):
        assert info[key] == expected[key], f'Incorrect {key}'
    assert info['LSUIElement'] is True
    assert info['CFBundleIconName'] == 'AppIcon'
    assert 'SUFeedURL' not in info and 'SUPublicEDKey' not in info
    for key in ('SUEnableAutomaticChecks', 'SUAutomaticallyUpdate', 'SUAllowsAutomaticUpdates', 'SUEnableSystemProfiling'):
        assert info[key] is False, f'Unexpected update setting: {key}'
    for name in ('Assets.car', 'AppIcon.icns', 'Sparkle-LICENSE.txt', 'THIRD-PARTY.md'):
        assert (contents / 'Resources' / name).is_file(), f'Missing {name}'
    for name in ('LICENSE', 'THIRD-PARTY.md'):
        if pathlib.Path(name).is_file():
            assert (contents / 'Resources' / name).read_bytes() == pathlib.Path(name).read_bytes()
    run('codesign', '--verify', '--deep', '--strict', str(app))
    binary = contents / 'MacOS' / 'FlatWhite'
    assert run('lipo', '-archs', str(binary)).strip() == 'arm64'
    assert '@rpath/Sparkle.framework/Versions/B/Sparkle' in run('otool', '-L', str(binary))
    assert (contents / 'Frameworks' / 'Sparkle.framework' / 'Versions' / 'B' / 'Sparkle').is_file()
    signatures = 0
    for path in contents.rglob('*'):
        if not path.is_file() or path.is_symlink():
            continue
        with path.open('rb') as source:
            magic = source.read(4)
        if magic not in (b'\xcf\xfa\xed\xfe', b'\xfe\xed\xfa\xcf', b'\xca\xfe\xba\xbe', b'\xca\xfe\xba\xbf'):
            continue
        assert 'arm64' in run('lipo', '-archs', str(path)).split(), f'No arm64 slice: {path}'
        run('codesign', '--verify', '--strict', str(path))
        for line in run('otool', '-L', str(path)).splitlines():
            if ' (compatibility version ' not in line:
                continue
            dependency = line.strip().split(' (compatibility version ')[0]
            assert not dependency.startswith('/') or dependency.startswith(('/System/Library/', '/usr/lib/')), f'External dependency: {dependency}'
        signatures += 1
    print(f'Verified {app.name}: version {info["CFBundleShortVersionString"]}, build {info["CFBundleVersion"]}, {signatures} signed binaries, bundled dependencies and Liquid Glass icon')


for argument in sys.argv[1:]:
    archive = pathlib.Path(argument).resolve()
    with tempfile.TemporaryDirectory(prefix='flat-white-verify-') as directory:
        root = pathlib.Path(directory)
        if archive.suffix == '.zip':
            run('ditto', '-x', '-k', str(archive), str(root))
            verify(root / 'Flat White.app')
        elif archive.suffix == '.dmg':
            run('hdiutil', 'verify', str(archive))
            mount = root / 'mounted'
            mount.mkdir()
            subprocess.check_call(['hdiutil', 'attach', '-readonly', '-nobrowse', '-mountpoint', str(mount), str(archive)], stdout=subprocess.DEVNULL)
            try:
                assert (mount / 'Applications').is_symlink()
                assert (mount / 'Applications').readlink() == pathlib.Path('/Applications')
                verify(mount / 'Flat White.app')
            finally:
                run('hdiutil', 'detach', str(mount))
        else:
            sys.exit('Expected a DMG or ZIP release archive.')
