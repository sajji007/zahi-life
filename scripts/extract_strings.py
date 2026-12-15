#!/usr/bin/env python3
"""Lists every literal passed to context.tr(...) / tr(...) in apps/mobile/lib.

Adjacent string literals are joined like Dart does. Prints JSON list.
Usage: python3 scripts/extract_strings.py [--check assets/l10n/ur.json]
"""
import json, os, re, sys

ROOT = os.path.join(os.path.dirname(__file__), '..', 'apps', 'mobile')
LIT = r"'(?:[^'\\\n]|\\.)*'"
CALL = re.compile(r"\btr\(\s*((?:" + LIT + r"\s*)+)")

def unescape(s):
    return s.replace("\\'", "'").replace('\\n', '\n').replace('\\$', '$').replace('\\\\', '\\')

def extract():
    out = []
    for d, _, files in os.walk(os.path.join(ROOT, 'lib')):
        for f in files:
            if not f.endswith('.dart') or f.endswith('.g.dart'):
                continue
            src = open(os.path.join(d, f), encoding='utf-8').read()
            for m in CALL.finditer(src):
                parts = re.findall(LIT, m.group(1))
                out.append(unescape(''.join(p[1:-1] for p in parts)))
    return sorted(set(out))

if __name__ == '__main__':
    strings = extract()
    if len(sys.argv) == 3 and sys.argv[1] == '--check':
        have = json.load(open(sys.argv[2], encoding='utf-8'))
        missing = [s for s in strings if s not in have]
        print(json.dumps(missing, ensure_ascii=False, indent=1))
        sys.exit(1 if missing else 0)
    print(json.dumps(strings, ensure_ascii=False, indent=1))
