#!/usr/bin/env python3
"""校验源码和可选的已打包 .app，发现未覆盖的键、格式参数和可疑字面量。"""
import json
from pathlib import Path
import re
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
tables = {}
for path in sorted((root / 'Resources').glob('*.lproj/Localizable.strings')):
    table = {}
    for line in path.read_text().splitlines():
        key, value = line.removesuffix(';').split(' = ', 1)
        key, value = json.loads(key), json.loads(value)
        assert key not in table and value.strip(), (path, key)
        table[key] = value
    tables[path.parent.stem] = table
    print(path.parent.name, len(table))
assert set(tables) == {'zh-Hans', 'en', 'ja'}
base = tables['en']
for code, table in tables.items():
    assert base.keys() == table.keys(), (code, base.keys() ^ table.keys())
    for key, value in table.items():
        fmt = lambda text: re.findall(r'%(?:ld|@|%)', text)
        assert fmt(value) == fmt(base[key]), (code, key)
        if code == 'en':
            assert not re.search('[一-龥ぁ-ヿ]', value), key
        if code == 'ja':
            assert not re.search('[电键设读开过请录间钟启]', value), key
print('PASS: matching keys, no duplicates/empty values, format arguments and script checks')
used = set()
for file in (root / 'Sources').glob('*.swift'):
    for n, line in enumerate(file.read_text().splitlines(), 1):
        if line.lstrip().startswith('//'):
            continue
        for literal in re.findall(r'"([^"]*)"', line):
            if literal in base:
                used.add(literal)
            if re.search('[一-龥ぁ-ヿ]', literal):
                assert line.strip() == 'transportSortKey = rawTransport ?? "未知"' or (file.name, literal) in [('Battery.swift','接收器'),('Localization.swift','简体中文'),
                                                 ('Localization.swift','日本語')], (file, n, literal)
        for key in re.findall(r'(?:\bL|action|submenuItem)\("([^"]+)"', line):
            assert key in base, (file, n, key)
        for text in re.findall(r'(?:Text|Button|Picker|Label|Toggle|help|accessibilityLabel|hint|setting|section|permission|detail)\("([^"]*)"', line):
            assert text in ('LogiBattery', ' '), (file, n, text)
        assert line.strip() == 'window.title = "LogiBattery"' or not re.search(r'\.(title|messageText|informativeText|toolTip|body) = "[^"]+"', line), (file, n)
assert not (base.keys() - used), base.keys() - used
print('PASS: source coverage and UI literal scan')
if len(sys.argv) > 1:
    app = Path(subprocess.check_output([str(root / 'Scripts/latest-build.sh')], text=True).strip()
               if sys.argv[1] == '--latest' else sys.argv[1])
    print('检查应用', app)
    bundle = app / 'Contents/Resources'
    assert {d.stem for d in bundle.glob('*.lproj')} == set(tables)
    for code in tables:
        relative = Path(code + '.lproj/Localizable.strings')
        assert (bundle / relative).read_bytes() == (root / 'Resources' / relative).read_bytes()
        subprocess.run(['plutil', '-lint', str(bundle / relative)], check=True)
    print('PASS: packaged resources identical')
