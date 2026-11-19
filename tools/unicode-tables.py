#!/usr/bin/python3 -I
"""Write a generated module from its template and the UCD.

    unicode-tables.py TEMPLATE [UCD-DIRECTORY] > MODULE.Mod

The template is the module's hand-written code; its MODULE line says
which tables it gets: tools/Unicode.Mod.in makes src/Unicode.Mod, and
tools/Utf8Strings.Mod.in makes src/Utf8Strings.Mod. Three of its lines
are replaced: "(*@CONSTANTS@*)" by the generated constants,
"(*@TYPES@*)" by the tables' types and "(*@TABLES@*)" by the tables.
The UCD directory is /usr/share/unicode/ucd by default.

The tests' expected output comes from tools/unicode-expected.py, which
shares no code with this script and reads other files where the UCD has
two (extracted/DerivedGeneralCategory.txt for the categories, for one).
"""

import os
import re
import sys

MAXRUNE = 0x10FFFF

# The order of the category constants in the template: Cn is 0, so an
# unassigned code point needs no entry.
CATEGORIES = ["Cn", "Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me",
              "Nd", "Nl", "No", "Pc", "Pd", "Ps", "Pe", "Pi", "Pf", "Po",
              "Sm", "Sc", "Sk", "So", "Zs", "Zl", "Zp",
              "Cc", "Cf", "Cs", "Co"]

WIDTHS = ["N", "A", "H", "W", "F", "Na"]

# Bits of latin1Properties, as the template's constants say
LATIN1_BITS = ["White_Space", "Alphabetic", "Uppercase", "Lowercase",
               "ID_Start", "ID_Continue"]

# The names of their tables in the template
PROPERTY_NAMES = {"White_Space": "whiteSpace", "Alphabetic": "alphabetic",
                  "Other_Uppercase": "otherUppercase",
                  "Other_Lowercase": "otherLowercase",
                  "ID_Start": "idStart", "ID_Continue": "idContinue"}

LANGUAGES = {"tr": 1, "az": 2, "lt": 3}  # turkish, azeri, lithuanian
KINDS = {"upper": 0, "lower": 1, "title": 2, "fold": 3}

# SpecialCasing.txt's conditions (Unicode Standard, table 3-17), as
# Utf8Strings evaluates them; Not_X is -X. A condition not here stops the
# generator, since Utf8Strings would not know how to test it.
CONDITIONS = {"Final_Sigma": 1, "After_Soft_Dotted": 2, "More_Above": 3,
              "Before_Dot": 4, "After_I": 5}
LONGEST_SPECIAL = 3     # the most runes a full mapping gives


def fail(message):
    sys.exit("unicode-tables.py: " + message)


def lines(ucd, name):
    """The data lines of a UCD file, without comments, split at ';'."""
    with open(os.path.join(ucd, name), encoding="utf-8") as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if line:
                yield [field.strip() for field in line.split(";")]


def missing(ucd, name):
    """The @missing lines of a UCD file: (lo, hi, value)."""
    result = []
    with open(os.path.join(ucd, name), encoding="utf-8") as f:
        for line in f:
            m = re.match(r"#\s*@missing:\s*([0-9A-F]+)\.\.([0-9A-F]+)\s*;\s*(\S+)",
                         line)
            if m:
                result.append((int(m.group(1), 16), int(m.group(2), 16),
                               m.group(3)))
    return result


def code_range(field):
    if ".." in field:
        lo, hi = field.split("..")
        return int(lo, 16), int(hi, 16)
    return int(field, 16), int(field, 16)


def file_version(ucd, name):
    with open(os.path.join(ucd, name), encoding="utf-8") as f:
        m = re.match(r"#\s*\S+-(\d+\.\d+\.\d+)\.txt", f.readline())
    if not m:
        fail("no version in the first line of " + name)
    return m.group(1)


def categories(ucd):
    """The general category of every code point, from UnicodeData.txt,
    whose ranges are pairs of lines named <..., First> and <..., Last>."""
    cat = [0] * (MAXRUNE + 1)
    first = None
    for f in lines(ucd, "UnicodeData.txt"):
        code, name, value = int(f[0], 16), f[1], CATEGORIES.index(f[2])
        if name.endswith(", First>"):
            first = code
            continue
        lo = first if name.endswith(", Last>") else code
        first = None
        for c in range(lo, code + 1):
            cat[c] = value
    return cat


def enumerated(ucd, name, values, default):
    """A property with a value for every code point: the @missing
    defaults first, then the file's lines. values maps a name to its
    number."""
    table = [values[default]] * (MAXRUNE + 1)
    for lo, hi, value in missing(ucd, name):
        for c in range(lo, hi + 1):
            table[c] = values[value]
    for f in lines(ucd, name):
        lo, hi = code_range(f[0])
        for c in range(lo, hi + 1):
            table[c] = values[f[1]]
    return table


def binary(ucd, name, prop):
    """The code points with a binary property"""
    result = set()
    for f in lines(ucd, name):
        if f[1] == prop:
            lo, hi = code_range(f[0])
            result.update(range(lo, hi + 1))
    if not result:
        fail("no " + prop + " in " + name)
    return result


def runs(table):
    """Runs of equal value, packed as lo * 256 + value"""
    result = []
    for c, value in enumerate(table):
        if c == 0 or value != table[c - 1]:
            result.append(c * 256 + value)
    return result


def boundaries(codes):
    """The starts and ends (+1) of the ranges of codes, alternately"""
    result = []
    for c in sorted(codes):
        if result and result[-1] == c:
            result[-1] = c + 1
        else:
            result += [c, c + 1]
    return result


def simple_mappings(ucd):
    upper, lower, title = {}, {}, {}
    for f in lines(ucd, "UnicodeData.txt"):
        code = int(f[0], 16)
        for field, mapping in ((f[12], upper), (f[13], lower), (f[14], title)):
            if field and int(field, 16) != code:
                mapping[code] = int(field, 16)
    return upper, lower, title


def titlecase(ucd):
    """Field 14, or field 12 when 14 is empty, as UnicodeData.txt says"""
    title = {}
    for f in lines(ucd, "UnicodeData.txt"):
        code = int(f[0], 16)
        field = f[14] or f[12]
        if field and int(field, 16) != code:
            title[code] = int(field, 16)
    return title


def foldings(ucd, statuses):
    result = {}
    for f in lines(ucd, "CaseFolding.txt"):
        if f[1] in statuses:
            result[int(f[0], 16)] = int(f[2], 16)
    return result


def case_ranges(mapping):
    """The mapping as ranges (lo, hi, step, delta): every code point
    lo, lo+step, ... hi maps to itself plus delta, and no other code point
    in lo..hi is mapped. step is 1, or 2 for the alternating upper and
    lower case of Latin Extended and others."""
    codes = sorted(mapping)
    result = []
    i = 0
    while i < len(codes):
        lo = codes[i]
        delta = mapping[lo] - lo
        hi, step = lo, 1
        if mapping.get(lo + 1, None) == lo + 1 + delta:
            while mapping.get(hi + 1, None) == hi + 1 + delta:
                hi += 1
        elif (lo + 1 not in mapping
              and mapping.get(lo + 2, None) == lo + 2 + delta):
            step = 2
            while (hi + 1 not in mapping
                   and mapping.get(hi + 2, None) == hi + 2 + delta):
                hi += 2
        result.append((lo, hi, step, delta))
        i = codes.index(hi, i) + 1
    return result


def language_mappings(ucd):
    """The language-specific mappings of single runes: SpecialCasing.txt's
    lines for a language whose mapping is one code point, taken when the
    rune stands alone (no condition, or only a Not_... condition, which a
    rune with nothing after it meets), and CaseFolding.txt's status T for
    the Turkic languages. (language, kind, rune, mapping)"""
    result = []
    for f in lines(ucd, "SpecialCasing.txt"):
        code = int(f[0], 16)
        conditions = f[4].split() if len(f) > 4 and f[4] else []
        languages = [c for c in conditions if c in LANGUAGES]
        others = [c for c in conditions if c not in LANGUAGES]
        if len(languages) != 1 or any(not c.startswith("Not_") for c in others):
            continue
        for kind, field in (("lower", f[1]), ("title", f[2]), ("upper", f[3])):
            targets = field.split()
            if len(targets) == 1 and int(targets[0], 16) != code:
                result.append((LANGUAGES[languages[0]], KINDS[kind], code,
                               int(targets[0], 16)))
    for code, target in foldings(ucd, "T").items():
        for language in ("tr", "az"):
            result.append((LANGUAGES[language], KINDS["fold"], code, target))
    return sorted(set(result))


def oberon_list(items, per_line, indent="    "):
    out = []
    for i in range(0, len(items), per_line):
        chunk = ", ".join(items[i:i + per_line])
        out.append(indent + chunk + ("," if i + per_line < len(items) else ""))
    return "\n".join(out)


def hexa(n):
    """n as an Oberon hexadecimal literal"""
    s = "%X" % n
    return ("0" + s if s[0] in "ABCDEF" else s) + "H"


def int_array(name, type_name, values, per_line=6, form=hexa):
    return ("  %s = %s{\n%s};\n" %
            (name, type_name, oberon_list([form(v) for v in values], per_line)))


def range_array(name, ranges):
    items = ["Range{lo := %s, hi := %s, step := %d, delta := %d}" %
             (hexa(lo), hexa(hi), step, delta) for lo, hi, step, delta in ranges]
    return "  %s = Ranges%d{\n%s};\n" % (name, len(ranges), oberon_list(items, 1))


def unicode_module(ucd, version):
    """Unicode's constants, types and tables, and their sizes"""
    category = categories(ucd)

    script_names = sorted({f[1] for f in lines(ucd, "Scripts.txt")}
                          - {"Common", "Inherited"})
    script_names = ["Unknown", "Common", "Inherited"] + script_names
    script = enumerated(ucd, "Scripts.txt",
                        {n: i for i, n in enumerate(script_names)}, "Unknown")

    # EastAsianWidth.txt names its defaults in its header; its @missing
    # line gives only N. The W blocks are those of the header (and of
    # extracted/DerivedEastAsianWidth.txt's @missing lines); they are all
    # listed in 18.0.0, but a later version might not list them.
    width_values = {n: i for i, n in enumerate(WIDTHS)}
    width = enumerated(ucd, "EastAsianWidth.txt", width_values, "N")
    for lo, hi in ((0x3400, 0x4DBF), (0x4E00, 0x9FFF), (0xF900, 0xFAFF),
                   (0x20000, 0x2FFFD), (0x30000, 0x3FFFD)):
        for c in range(lo, hi + 1):
            if category[c] == 0 and width[c] == width_values["N"]:
                width[c] = width_values["W"]

    properties = {
        "White_Space": binary(ucd, "PropList.txt", "White_Space"),
        "Alphabetic": binary(ucd, "DerivedCoreProperties.txt", "Alphabetic"),
        "Uppercase": binary(ucd, "DerivedCoreProperties.txt", "Uppercase"),
        "Lowercase": binary(ucd, "DerivedCoreProperties.txt", "Lowercase"),
        "ID_Start": binary(ucd, "DerivedCoreProperties.txt", "ID_Start"),
        "ID_Continue": binary(ucd, "DerivedCoreProperties.txt", "ID_Continue"),
    }

    # Uppercase and Lowercase are stored as Other_Uppercase and
    # Other_Lowercase, which are much smaller, and the category
    for derived, other, cat in (("Uppercase", "Other_Uppercase", "Lu"),
                                ("Lowercase", "Other_Lowercase", "Ll")):
        properties[other] = binary(ucd, "PropList.txt", other)
        made = properties[other] | {c for c, v in enumerate(category)
                                    if v == CATEGORIES.index(cat)}
        if made != properties[derived]:
            fail("%s is not %s and %s" % (derived, cat, other))

    upper, lower, _ = simple_mappings(ucd)
    title = titlecase(ucd)
    fold = foldings(ucd, "CS")
    cases = {"upper": case_ranges(upper), "lower": case_ranges(lower),
             "title": case_ranges(title), "fold": case_ranges(fold)}
    language = language_mappings(ucd)

    # Constants
    longest = max(len(n) for n in script_names)
    constants = ['    version* = "%s";' % version,
                 "",
                 "    (* Scripts, from Scripts.txt: Unknown for unassigned code",
                 "       points, then Common and Inherited, then the rest in",
                 "       alphabetical order *)"]
    for i, n in enumerate(script_names):
        constants.append("    %s* = %d;" % (n, i))
    constants.append("    scripts* = %d;  (* the number of scripts *)" %
                     len(script_names))
    constants.append("")
    constants.append("    scriptNameLength = %d;" % (longest + 1))

    # Types and tables
    category_runs = runs(category)
    script_runs = runs(script)
    width_runs = runs(width)
    tables = []
    types = []

    def array_type(name, n, element):
        types.append("    %s = ARRAY %d OF %s;" % (name, n, element))

    array_type("CategoryRuns", len(category_runs), "Utf8.Rune")
    array_type("ScriptRuns", len(script_runs), "Utf8.Rune")
    array_type("WidthRuns", len(width_runs), "Utf8.Rune")
    array_type("Latin1Categories", 256, "SHORTINT")
    array_type("Latin1Properties", 256, "SET")
    array_type("ScriptNames", len(script_names),
               "ARRAY scriptNameLength OF CHAR")
    for n in sorted({len(r) for r in cases.values()}):
        array_type("Ranges%d" % n, n, "Range")
    array_type("LanguageMappings", len(language), "LanguageMapping")

    tables.append(int_array("categoryRuns", "CategoryRuns", category_runs))
    tables.append(int_array("scriptRuns", "ScriptRuns", script_runs))
    tables.append(int_array("widthRuns", "WidthRuns", width_runs))
    tables.append(int_array("latin1Categories", "Latin1Categories",
                            category[:256], 16, str))
    latin1 = []
    for c in range(256):
        bits = [str(b) for b, p in enumerate(LATIN1_BITS) if c in properties[p]]
        latin1.append("{" + ", ".join(bits) + "}")
    tables.append("  latin1Properties = Latin1Properties{\n%s};\n" %
                  oberon_list(latin1, 8))
    tables.append("  scriptNames = ScriptNames{\n%s};\n" %
                  oberon_list(['"%s"' % n for n in script_names], 4))
    for p in PROPERTY_NAMES:
        b = boundaries(properties[p])
        name = PROPERTY_NAMES[p]
        type_name = name[0].upper() + name[1:]
        types.append("    %s = ARRAY %d OF Utf8.Rune;" % (type_name, len(b)))
        tables.append(int_array(name, type_name, b))
    for kind in ("upper", "lower", "title", "fold"):
        tables.append(range_array(kind + "Ranges", cases[kind]))
    items = ["LanguageMapping{language := %d, kind := %d, rune := %s, mapping := %s}"
             % (l, k, hexa(r), hexa(m)) for l, k, r, m in language]
    tables.append("  languageMappings = LanguageMappings{\n%s};\n" %
                  oberon_list(items, 1))

    sizes = {"category runs": len(category_runs), "script runs": len(script_runs),
             "width runs": len(width_runs), "language mappings": len(language)}
    for p in PROPERTY_NAMES:
        sizes[p + " ranges"] = len(boundaries(properties[p])) // 2
    for kind, r in cases.items():
        sizes[kind + " ranges"] = len(r)
    return constants, types, tables, sizes



def special_entries(ucd):
    """The full mappings that differ from the simple ones:
    SpecialCasing.txt's lines and CaseFolding.txt's statuses F and T.
    (rune, kind, language, condition, mapping), with language 0 for
    every language and condition 0 for none, sorted so that the entries
    for one rune and kind come together, a language's before the
    general ones."""
    upper, lower, _ = simple_mappings(ucd)
    simple = {"upper": upper, "lower": lower, "title": titlecase(ucd),
              "fold": foldings(ucd, "CS")}
    entries = []  # (rune, kind, language, condition, mapping, order)
    for f in lines(ucd, "SpecialCasing.txt"):
        code = int(f[0], 16)
        tokens = f[4].split() if len(f) > 4 and f[4] else []
        languages = [t for t in tokens if t in LANGUAGES]
        conditions = [t for t in tokens if t not in LANGUAGES]
        if len(languages) > 1 or len(conditions) > 1:
            fail("SpecialCasing.txt: more than one condition for " + f[0])
        condition = 0
        if conditions:
            name = conditions[0]
            negated = name.startswith("Not_")
            name = name[4:] if negated else name
            if name not in CONDITIONS:
                fail("SpecialCasing.txt: an unknown condition, " + conditions[0])
            condition = -CONDITIONS[name] if negated else CONDITIONS[name]
        language = LANGUAGES[languages[0]] if languages else 0
        for kind, field in (("lower", f[1]), ("title", f[2]), ("upper", f[3])):
            mapping = [int(t, 16) for t in field.split()]
            entries.append((code, kind, language, condition, mapping))
    for f in lines(ucd, "CaseFolding.txt"):
        code = int(f[0], 16)
        mapping = [int(t, 16) for t in f[2].split()]
        if f[1] == "F":
            entries.append((code, "fold", 0, 0, mapping))
        elif f[1] == "T":
            for language in ("tr", "az"):
                entries.append((code, "fold", LANGUAGES[language], 0, mapping))
    if max(len(e[4]) for e in entries) > LONGEST_SPECIAL:
        fail("a full mapping longer than %d runes" % LONGEST_SPECIAL)

    # An entry that gives the simple mapping is needed only to stop a
    # general entry for the same rune and kind from applying
    general = {(code, kind) for code, kind, language, condition, mapping
               in entries if language == 0 and condition == 0
               and mapping != [simple[kind].get(code, code)]}
    result = []
    for order, (code, kind, language, condition, mapping) in enumerate(entries):
        plain = mapping == [simple[kind].get(code, code)]
        unconditional = language == 0 and condition == 0
        if plain and (unconditional or (code, kind) not in general):
            continue
        result.append((code, KINDS[kind], language, condition, mapping,
                       (language == 0, order)))
    result.sort(key=lambda e: (e[0], e[1], e[5]))
    return [e[:5] for e in result]


def strings_module(ucd, version):
    """Utf8Strings' constants, types and tables, and their sizes"""
    specials = special_entries(ucd)
    case_ignorable = boundaries(binary(ucd, "DerivedCoreProperties.txt",
                                       "Case_Ignorable"))
    soft_dotted = boundaries(binary(ucd, "PropList.txt", "Soft_Dotted"))
    combining = [0] * (MAXRUNE + 1)
    first = None
    for f in lines(ucd, "UnicodeData.txt"):
        code, name, value = int(f[0], 16), f[1], int(f[3])
        if name.endswith(", First>"):
            first = code
            continue
        lo = first if name.endswith(", Last>") else code
        first = None
        for c in range(lo, code + 1):
            combining[c] = value
    combining_runs = runs(combining)

    # Cased, for Final_Sigma, is Unicode's Uppercase, Lowercase and Lt
    category = categories(ucd)
    cased = (binary(ucd, "DerivedCoreProperties.txt", "Uppercase")
             | binary(ucd, "DerivedCoreProperties.txt", "Lowercase")
             | {c for c, v in enumerate(category) if v == CATEGORIES.index("Lt")})
    if cased != binary(ucd, "DerivedCoreProperties.txt", "Cased"):
        fail("Cased is not Uppercase, Lowercase and Lt")

    constants = ['    version = "%s";  (* of the tables *)' % version, ""]
    for kind, n in KINDS.items():
        constants.append("    %s = %d;" % (kind, n))
    constants.append("")
    constants.append("    (* conditions; Not_X is -X *)")
    for name, n in CONDITIONS.items():
        constants.append("    %s = %d;" % (name[0].lower() + name[1:].replace("_", ""), n))
    constants.append("    longestSpecial = %d;  (* runes *)" % LONGEST_SPECIAL)

    types = ["    Specials = ARRAY %d OF Special;" % len(specials),
             "    CaseIgnorable = ARRAY %d OF Utf8.Rune;" % len(case_ignorable),
             "    SoftDotted = ARRAY %d OF Utf8.Rune;" % len(soft_dotted),
             "    CombiningRuns = ARRAY %d OF Utf8.Rune;" % len(combining_runs)]

    items = []
    for code, kind, language, condition, mapping in specials:
        padded = mapping + [0] * (LONGEST_SPECIAL - len(mapping))
        items.append("Special{rune := %s, kind := %d, language := %d, "
                     "condition := %d, length := %d, mapping := Mapping{%s}}"
                     % (hexa(code), kind, language, condition, len(mapping),
                        ", ".join(hexa(m) for m in padded)))
    tables = ["  specials = Specials{\n%s};\n" % oberon_list(items, 1),
              int_array("caseIgnorable", "CaseIgnorable", case_ignorable),
              int_array("softDotted", "SoftDotted", soft_dotted),
              int_array("combiningRuns", "CombiningRuns", combining_runs)]

    sizes = {"special mappings": len(specials),
             "Case_Ignorable ranges": len(case_ignorable) // 2,
             "Soft_Dotted ranges": len(soft_dotted) // 2,
             "combining class runs": len(combining_runs)}
    return constants, types, tables, sizes


MODULES = {"Unicode": unicode_module, "Utf8Strings": strings_module}


def main():
    if len(sys.argv) not in (2, 3):
        fail("usage: unicode-tables.py TEMPLATE [UCD-DIRECTORY]")
    template = sys.argv[1]
    ucd = sys.argv[2] if len(sys.argv) == 3 else "/usr/share/unicode/ucd"

    with open(template, encoding="utf-8") as f:
        text = f.read()
    m = re.search(r"^MODULE\s+(\w+)\s*;", text, re.M)
    if not m or m.group(1) not in MODULES:
        fail("%s is not the template of one of %s" % (template, ", ".join(MODULES)))

    files = ["Scripts.txt", "EastAsianWidth.txt",
             "PropList.txt", "DerivedCoreProperties.txt", "CaseFolding.txt",
             "SpecialCasing.txt"]
    versions = {file_version(ucd, name) for name in files}
    if len(versions) != 1:
        fail("the UCD files have different versions: " + str(versions))
    version = versions.pop()

    constants, types, tables, sizes = MODULES[m.group(1)](ucd, version)

    for marker in ("(*@CONSTANTS@*)", "(*@TYPES@*)", "(*@TABLES@*)"):
        if text.count(marker) != 1:
            fail("the template needs one " + marker)
    text = text.replace("(*@CONSTANTS@*)", "\n".join(constants))
    text = text.replace("(*@TYPES@*)", "\n".join(types))
    text = text.replace("(*@TABLES@*)", "".join(tables).rstrip("\n"))
    sys.stdout.write(text)

    for k, v in sizes.items():
        print("%s: %d" % (k, v), file=sys.stderr)


if __name__ == "__main__":
    main()
