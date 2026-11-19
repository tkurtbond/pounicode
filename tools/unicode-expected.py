#!/usr/bin/python3 -I
"""Write the expected output of test/UnicodeTest.Mod from the UCD.

    unicode-expected.py [UCD-DIRECTORY] > test/UnicodeTest.expected

This shares no code with tools/unicode-tables.py, and where the UCD
gives a property twice it reads the other file: the general categories
from extracted/DerivedGeneralCategory.txt (not UnicodeData.txt), East
Asian width from extracted/DerivedEastAsianWidth.txt (not
EastAsianWidth.txt), Uppercase and Lowercase from
DerivedCoreProperties.txt (not Other_Uppercase and Other_Lowercase).
"""

import os
import re
import sys

UCD = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/unicode/ucd"
TOP = 0x10FFFF

# @missing lines give long names, data lines short ones
WIDTH_SHORT = {"Neutral": "N", "Ambiguous": "A", "Halfwidth": "H",
               "Wide": "W", "Fullwidth": "F", "Narrow": "Na"}


def read(name):
    with open(os.path.join(UCD, name), encoding="utf-8") as f:
        return f.read().splitlines()


def entries(name):
    for line in read(name):
        data = line.partition("#")[0]
        if data.strip():
            yield [x.strip() for x in data.split(";")]


def span(text):
    a, _, b = text.partition("..")
    return int(a, 16), int(b or a, 16)


def property_values(name, default=None):
    """Every code point's value: @missing lines in order, then the data"""
    values = [default] * (TOP + 1)
    for line in read(name):
        m = re.match(r"# @missing: (\S+); (\S+)", line)
        if m:
            a, b = span(m.group(1))
            values[a:b + 1] = [m.group(2)] * (b - a + 1)
    for f in entries(name):
        a, b = span(f[0])
        values[a:b + 1] = [f[1]] * (b - a + 1)
    return values


def with_property(name, prop):
    result = [False] * (TOP + 1)
    for f in entries(name):
        if f[1] == prop:
            a, b = span(f[0])
            result[a:b + 1] = [True] * (b - a + 1)
    return result


def print_runs(values, show):
    start = 0
    for c in range(1, TOP + 2):
        if c > TOP or values[c] != values[start]:
            text = show(values[start])
            if text is not None:
                print("%04X..%04X %s" % (start, c - 1, text))
            start = c


def main():
    with open(os.path.join(UCD, "Scripts.txt"), encoding="utf-8") as f:
        version = re.search(r"(\d+\.\d+\.\d+)", f.readline()).group(1)
    print("version", version)

    gc = property_values("extracted/DerivedGeneralCategory.txt")
    print("category")
    print_runs(gc, lambda v: v)

    scripts = property_values("Scripts.txt")
    names = sorted(set(scripts) - {"Unknown", "Common", "Inherited"})
    names = ["Unknown", "Common", "Inherited"] + names
    print("scripts", len(names))
    for i, n in enumerate(names):
        print(i, n)
    print("script")
    print_runs(scripts, lambda v: v)

    width = property_values("extracted/DerivedEastAsianWidth.txt")
    print("width")
    print_runs([WIDTH_SHORT.get(w, w) for w in width], lambda v: v)

    for name, prop in (("PropList.txt", "White_Space"),
                       ("DerivedCoreProperties.txt", "Alphabetic"),
                       ("DerivedCoreProperties.txt", "Uppercase"),
                       ("DerivedCoreProperties.txt", "Lowercase"),
                       ("DerivedCoreProperties.txt", "ID_Start"),
                       ("DerivedCoreProperties.txt", "ID_Continue")):
        print("property", prop)
        print_runs(with_property(name, prop), lambda v: "" if v else None)

    # The predicates that follow from the category, counted
    def count(test):
        return sum(1 for c in range(TOP + 1) if test(gc[c], c))
    print("letter", count(lambda g, c: g[0] == "L"))
    print("digit", count(lambda g, c: g == "Nd"))
    print("number", count(lambda g, c: g[0] == "N"))
    print("upper", count(lambda g, c: g == "Lu"))
    print("lower", count(lambda g, c: g == "Ll"))
    print("title", count(lambda g, c: g == "Lt"))
    print("mark", count(lambda g, c: g[0] == "M"))
    print("punct", count(lambda g, c: g[0] == "P"))
    print("symbol", count(lambda g, c: g[0] == "S"))
    print("control", count(lambda g, c: g == "Cc"))
    print("graphic", count(lambda g, c: g[0] in "LMNPS" or g == "Zs"))
    print("print", count(lambda g, c: g[0] in "LMNPS" or c == 0x20))

    # Simple mappings: UnicodeData.txt's fields 12 to 14, an empty title
    # meaning the upper; CaseFolding.txt's C and S
    maps = {}
    for f in entries("UnicodeData.txt"):
        c = int(f[0], 16)
        up = int(f[12], 16) if f[12] else c
        low = int(f[13], 16) if f[13] else c
        title = int(f[14], 16) if f[14] else up
        maps[c] = [up, low, title, c]
    for f in entries("CaseFolding.txt"):
        if f[1] in ("C", "S"):
            c = int(f[0], 16)
            maps.setdefault(c, [c, c, c, c])[3] = int(f[2], 16)
    print("mappings")
    for c in sorted(maps):
        fields = ["%s:%04X" % (k, m) for k, m in zip("ultf", maps[c]) if m != c]
        if fields:
            print("%04X %s" % (c, " ".join(fields)))

    # Languages, for one rune alone. Checked by hand against
    # SpecialCasing.txt and CaseFolding.txt: turkish and azeri upper and
    # title i to U+0130, lower I to U+0131 (its condition, Not_Before_Dot,
    # holds with nothing after it) and U+0130 to i, and fold I and U+0130
    # with status T. Lithuanian's lines all need context or give more
    # than one rune.
    turkic = {(0x69, "u"): 0x130, (0x69, "t"): 0x130, (0x49, "l"): 0x131,
              (0x130, "l"): 0x69, (0x49, "f"): 0x131, (0x130, "f"): 0x69}
    print("languages")
    for language in ("none", "turkish", "azeri", "lithuanian"):
        for c in (0x49, 0x69, 0x130, 0x131, 0x4A, 0xCC, 0x307, 0x3A3):
            m = maps.get(c, [c, c, c, c])
            fields = []
            for k, v in zip("ultf", m):
                if language in ("turkish", "azeri"):
                    v = turkic.get((c, k), v)
                fields.append("%s:%04X" % (k, v))
            print(language, "%04X" % c, " ".join(fields))

    # Outside 0..10FFFF: what an unassigned code point has, and mappings
    # that leave the value alone
    for c in (-1, 0x110000, 0x7FFFFFFF):
        print("outside", c, "Cn Unknown N FALSE FALSE same")
    print("names [] []")


main()
