#!/usr/bin/env python3
"""Fails on a module whose table has a field and a function of the same name: whichever is set
last wins, and the other's users get the wrong thing. 0.10.0-beta saved a function as a
settings key that way (FirstPaint.setting, the key, then the menu entry's function), which
KOReader can't read back. Settings keys go in *_key fields. Called by scripts/lint.sh.

Looks at each `local M = {` table: its fields (the constructor's own keys, `M.x = <not a
function>`, and `self.x = ...` in the module's methods) against its functions (`function
M.x`, `function M:x`, `M.x = function`).

    scripts/lint-names.py file.lua... (folders are searched for *.lua)
"""
import os
import re
import sys


def lua_files(paths):
    for p in paths:
        if os.path.isdir(p):
            for root, _dirs, files in os.walk(p):
                for f in sorted(files):
                    if f.endswith(".lua"):
                        yield os.path.join(root, f)
        else:
            yield p


def check(path):
    with open(path, encoding="utf-8") as f:
        lines = f.read().split("\n")
    problems = []
    tables = set()
    fields = {}  # (table, name) -> line
    functions = {}
    for i, line in enumerate(lines):
        m = re.match(r"local (\w+) = (?:\w+:extend)?\{\s*$", line) or re.match(
            r"local (\w+) = \w+:extend\s*\{\s*$", line
        )
        if m:
            name = m.group(1)
            tables.add(name)
            # The constructor's own keys, one level in, up to its closing brace
            for j in range(i + 1, len(lines)):
                if lines[j].startswith("}"):
                    break
                k = re.match(r"    (\w+) = (.*)", lines[j])
                if k:
                    target = functions if k.group(2).startswith("function") else fields
                    target.setdefault((name, k.group(1)), j + 1)
    for i, line in enumerate(lines):
        m = re.match(r"function (\w+)[.:](\w+)\s*\(", line)
        if m and m.group(1) in tables:
            functions.setdefault((m.group(1), m.group(2)), i + 1)
            continue
        m = re.match(r"(\w+)\.(\w+) = (.*)", line)
        if m and m.group(1) in tables:
            target = functions if m.group(3).startswith("function") else fields
            target.setdefault((m.group(1), m.group(2)), i + 1)
    # self.x = ... inside the module's methods, for its methods
    owner = None
    for i, line in enumerate(lines):
        m = re.match(r"function (\w+):\w+\s*\(", line)
        if m:
            owner = m.group(1) if m.group(1) in tables else None
        elif re.match(r"\S", line):
            owner = None if not line.startswith("end") else owner
        if owner:
            for s in re.finditer(r"\bself\.(\w+) = (\S*)", line):
                if not s.group(2).startswith("function"):
                    fields.setdefault((owner, s.group(1)), i + 1)
    for key, fline in sorted(fields.items(), key=lambda kv: kv[1]):
        if key in functions:
            problems.append(
                f"{path}:{fline}: {key[0]}.{key[1]} is a field here and a function at "
                f"line {functions[key]}"
            )
    return problems


def main():
    problems = []
    for path in lua_files(sys.argv[1:]):
        problems += check(path)
    for p in problems:
        print(p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
