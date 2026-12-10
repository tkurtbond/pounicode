#!/usr/bin/python3 -I
"""Write the expected output of test/FullCaseTest.Mod from the UCD.

    full-case-expected.py [UCD-DIRECTORY] > test/FullCaseTest.expected

This shares no code with tools/unicode-tables.py or
tools/unicode-expected.py. The context-free full mappings are the simple
ones (UnicodeData.txt's fields 12 to 14, an empty title meaning the
upper; CaseFolding.txt's C and S), except where SpecialCasing.txt has a
line with no condition, which gives the lower, title and upper, and
where CaseFolding.txt has an F line, which gives the fold. A line with a
condition, a language's or a context's such as Final_Sigma, is left out,
and so is CaseFolding.txt's T.
"""

import os
import sys

UCD = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/unicode/ucd"
TOP = 0x10FFFF


def entries(name):
    with open(os.path.join(UCD, name), encoding="utf-8") as f:
        for line in f:
            data = line.partition("#")[0]
            if data.strip():
                yield [x.strip() for x in data.split(";")]


def runes(text):
    return [int(x, 16) for x in text.split()]


def main():
    maps = {}  # rune: [upper, lower, title, fold], each a list of runes

    def entry(c):
        return maps.setdefault(c, [[c], [c], [c], [c]])

    for f in entries("UnicodeData.txt"):
        c = int(f[0], 16)
        up = int(f[12], 16) if f[12] else c
        low = int(f[13], 16) if f[13] else c
        title = int(f[14], 16) if f[14] else up
        if (up, low, title) != (c, c, c):
            entry(c)[:3] = [[up], [low], [title]]
    folds = {}
    for f in entries("CaseFolding.txt"):
        folds.setdefault(int(f[0], 16), {})[f[1]] = runes(f[2])
    for c, by_status in folds.items():
        if "F" in by_status:
            entry(c)[3] = by_status["F"]
        elif "C" in by_status:
            entry(c)[3] = by_status["C"]
        elif "S" in by_status:
            entry(c)[3] = by_status["S"]
    for f in entries("SpecialCasing.txt"):
        # code; lower; title; upper; then a condition list, if any
        if len(f) > 4 and f[4]:
            continue
        m = entry(int(f[0], 16))
        m[0], m[1], m[2] = runes(f[3]), runes(f[1]), runes(f[2])

    print("full")
    for c in sorted(maps):
        fields = ["%s:%s" % (k, "+".join("%04X" % x for x in m))
                  for k, m in zip("ultf", maps[c]) if m != [c]]
        if fields:
            print("%04X %s" % (c, " ".join(fields)))
    for c in (-1, TOP + 1, 0x7FFFFFFF):
        print("outside", c, "same")


main()
