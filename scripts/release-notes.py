#!/usr/bin/env python3
"""Validate a release tag and extract its matching changelog section."""
import pathlib
import plistlib
import re
import sys

tag, destination = sys.argv[1:]
with open('Resources/Info.plist', 'rb') as source:
    version = plistlib.load(source)['CFBundleShortVersionString']
if not re.fullmatch(r'0\.\d+\.\d+', version) or tag != f'v{version}':
    sys.exit('Release tag must match the app version and use v0.X.X numbering.')
changelog = pathlib.Path('CHANGELOG.md').read_text()
match = re.search(rf'^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## |\Z)', changelog, re.M | re.S)
if not match or not match.group(1).strip():
    sys.exit(f'Missing changelog entry for {version}.')
output = pathlib.Path(destination)
output.parent.mkdir(parents=True, exist_ok=True)
output.write_text(match.group(1).strip() + '\n')
