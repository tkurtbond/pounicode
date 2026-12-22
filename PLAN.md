# Plan

The design is [docs/developer/unicode-library.md](docs/developer/unicode-library.md):
section 5 gives the four modules, section 7 the testing, section 8 the
layout and order of work, and section 9 the user's decisions. This plan
breaks section 8's order of work into phases. Each phase ends with its
tests passing under `-O2` and `-OC` and a commit.

One change from the design: the generator does not write `Unicode`
whole. Its code is written by hand in a template,
`tools/Unicode.Mod.in`, and the generator fills in the constants (the
version and the script constants) and the tables to make
`src/Unicode.Mod`. The tables cannot live in a module of their own,
because Oberon cannot re-export constants, and `Unicode.Latin` must be
`Unicode`'s.

## Phase 1: The repository and `Utf8`

### Phase 1.1: Repository files and the build

- `README.md`, `LICENSE` (BSD 3-Clause, as poDateTime and Peaseblossom),
  `.gitattributes` and `.gitignore`.
- `GNUmakefile`, as poDateTime's: `make` builds `pounicode` under `-O2`
  and `-OC` in `build/`; `make check` builds each `test/<Test>.Mod` on
  the library and compares its output with `test/<Test>.expected`;
  `make install`, `make uninstall`, `make clean`; the build depends on
  `poc -version`.

### Phase 1.2: The `Utf8` module

- `src/Utf8.Mod` with the interface of design §5.1: `Rune`, the
  constants, `ValidRune`, `Size`, `Decode`, `DecodeLast`, `Encode`,
  `Append`, `IsStart`, `Full`, `Start`, `Valid`, `Count`, `Offset`,
  `Copy`, `Truncate`, `ToRunes` and `FromRunes`.
- Invalid input is replaced by the maximal subpart rule (design §5.2).

### Phase 1.3: `Utf8` tests

- `test/Utf8Test.Mod`: the maximal-subpart examples of the Unicode
  Standard §3.9 (Tables 3-8 to 3-11) and the cases of Markus Kuhn's
  UTF-8 decoder stress test, each with the position and count of every
  U+FFFD; every scalar value encoded, decoded and decoded backwards;
  every surrogate and values above 10FFFFH refused; `Copy` and
  `Truncate` never splitting a character; strings that end without
  `0X`.

## Phase 2: The table generator and `Unicode`

### Phase 2.1: The generator

- `tools/unicode-tables.py` reads the UCD (`/usr/share/unicode/ucd`,
  or a directory named on its command line) and writes
  `src/Unicode.Mod` from `tools/Unicode.Mod.in`: the general category as packed runs
  (`lo * 256 + category` in a `SYSTEM.INT32`), the simple case mappings
  as Go-style case ranges, and simple case folding.
- `make tables` runs it.

### Phase 2.2: The `Unicode` module

- `src/Unicode.Mod` with design §5.3's interface: `version`, the
  category constants, `Category`, the `Is...` predicates, `ToUpper`,
  `ToLower`, `ToTitle` and `Fold`, with a fast path for runes below
  100H.

### Phase 2.3: The other properties

- `White_Space` (for `IsSpace`); `Script` and `ScriptName` (177
  scripts); `IsAlphabetic`, `IsUppercase`, `IsLowercase`, `IsIDStart`,
  `IsIDContinue`; `EastAsianWidth`.
- The generator honours the UCD's `@missing` lines for defaults
  (unassigned code points are `Unknown` script and width `N`, with the
  wide CJK blocks `W`).

### Phase 2.4: Languages

- `noLanguage`, `turkish`, `azeri`, `lithuanian`, and `ToUpperIn`,
  `ToLowerIn`, `ToTitleIn` and `FoldIn`: the per-rune Turkic mappings
  of `SpecialCasing.txt` and `CaseFolding.txt`'s status `T`.

### Phase 2.5: `Unicode` tests

- `tools/unicode-expected.py`, independent of the generator, reads the
  UCD and writes the expected output of `test/UnicodeTest.Mod`: every
  property as runs over 0..10FFFFH, and every code point whose simple
  mappings are not itself. `make data` runs it.
- `test/UnicodeTest.Mod` scans every code point and prints the same.
- Record the sizes of the tables and of `Unicode.o` in the design
  (§5.3 estimated 30 to 40 KB beyond the prototype's 42 KB).

## Phase 3: `Utf8Strings`

### Phase 3.1: Full case mapping

- The generator adds `SpecialCasing.txt`'s mappings and the full case
  foldings (status `F`) to the tables it writes.
- `ToUpper`, `ToLower` and `ToTitle` of a string, with a `language`
  parameter: unconditional mappings, final sigma for every language,
  and the `tr`, `az` and `lt` conditional mappings. `UpperLength`,
  `LowerLength` and `TitleLength` give the size of the result.
  `ToTitle` titlecases the first cased letter of each word and lowers
  the rest, with words as runs of letters, marks, numbers, cased runes
  and the apostrophes `'` and U+2019 (a simple rule, not UAX #29).
  `Fold` and `FoldLength` give the full case folding. The tables are
  private to `Utf8Strings`, generated from `tools/Utf8Strings.Mod.in`.

### Phase 3.2: Comparison without case

- `EqualFold` and `CompareFold`, with full case folding and a
  `language` parameter for Turkic folding.

### Phase 3.3: Searching, trimming, positions, repair

- `IndexRune`, `LastIndexRune`, `Index`, `ContainsRune`; `TrimSpace`,
  `NextField` (an iterator, in place of Go's `Fields`); `Extract`,
  `Delete` and `Insert` by rune index; `ToValid` and `ValidLength`.

### Phase 3.4: `Utf8Strings` tests

- `test/Utf8StringsTest.Mod`, with the expected output checked by hand
  and, for the case mappings, against `SpecialCasing.txt`.

## Phase 4: `Utf8Files`

### Phase 4.1: Runes on riders and `Out`

- `ReadRune`, `UnreadRune` and `WriteRune` on `Files.Rider`, with
  `Utf8.none` at the end of the file and `Utf8.error` for invalid
  input; `SkipBom`; `OutRune`. `UnreadRune` keeps no state: it decodes
  backwards, as `Utf8.DecodeLast` does.

### Phase 4.2: Other encodings

- Latin-1 and UTF-16 (surrogate pairs) to and from UTF-8, each
  counting what it could not convert: `Latin1ToUtf8`, `Utf8ToLatin1`,
  `Utf8ToUtf16` and `Utf16ToUtf8`, with `...Length` companions where
  the size is not plain. A UTF-16 unit is `Utf8Files.Unit`
  (`SYSTEM.CARD16`).

### Phase 4.3: `Utf8Files` tests

- `test/Utf8FilesTest.Mod`, writing and reading files under `build/`.
  `test/Escapes.Mod` holds what it shares with `Utf8StringsTest`.

## Phase 5: Installing and documenting

- Check `make install` and `make uninstall` against a scratch
  `POCLIBDIR`, and build a test program on the installed library.
- `README.md` with a short example; `docs/developer/unicode-library.md`
  brought up to date with what was built.

## Later, not scheduled

Design §5.6: display width (on `Unicode.EastAsianWidth`), normalization,
grapheme clusters, collation and bidirectional text, each a module of
its own, written when a program needs it.

## State

- 2026-11-19: plan written.
- 2026-11-19: Phase 1 done. `Utf8` passes its tests under `-O2` and
  `-OC`: 60 decoding traces (checked against CPython's decoder), all
  1,112,064 scalar values, 2,309 refusals. Phase 2 next.
- 2026-11-19: Phase 2 done. `Unicode` is generated from a template
  (see above). `UnicodeTest` matches the independent expected output
  (13,482 lines: every property over 0..10FFFFH, every simple mapping,
  the language mappings, code points outside the range) under `-O2` and
  `-OC`, in 0.2 s. `Unicode.o` is 71 KB. Phase 3 next.
- 2026-11-19: Phase 3 done. `Utf8Strings` is generated from a template
  too, with 281 special-casing entries. `Utf8StringsTest` (116 lines:
  case mapping in each language, comparison, searching, spaces,
  positions, repair) passes under `-O2` and `-OC`; its expected output
  was checked by hand and its language-free case mappings against
  CPython. `Utf8Strings.o` is 37 KB (39 KB under `-OC`). Phase 4 next.
- 2026-11-19: Phase 4 done. `Utf8FilesTest` (reading and unreading
  valid and invalid files, BOMs, `OutRune`, the conversions) passes
  under `-O2` and `-OC`; its expected output was checked by hand and
  the conversions against CPython's codecs. `Utf8Files.o` is 11 KB.
  Phase 5 next.
- 2026-11-19: Phase 5 done. `make install` into a scratch `POCLIBDIR`
  installs the library under `-O2` and `-OC` (with and without `-g`);
  a client program (the README's example) built on the installed
  library runs under both models; `make uninstall` removes only
  pounicode's files. README and design (§1, §7, §8, new §10) updated.
  `Unicode.o` is now 79 KB. All phases done.
- 2026-11-19: `Utf8Files.ErrRune` added (design §9, decision 6).
  `make check` now compares each test's standard error too, with
  `test/<Test>.errors` or nothing; `Utf8FilesTest.errors` holds
  `ErrRune`'s output. All 8 runs pass. `InRune` waits for `In.Peek` in
  poc.
- 2026-11-19: `Utf8Files.ReadLine` added (design §9, decision 7), with
  15 cases in `Utf8FilesTest`: line ends, CR LF and lone CRs, a 0X,
  invalid input, and lines cut in a 5-byte array, inside runes too.
  `examples/LineRunes.Mod` reads `examples/sample.txt` as runes and
  back; `make check` now runs examples too. All 10 runs pass.
- 2026-11-20: `Utf8Files.InRune` added (design §9, decision 6), with
  poc 0.15.0's `In.Peek`; pounicode now needs 0.15.0. `InRuneTest`
  reads `test/InRuneTest.input`: `make check` gives a test
  `test/<Test>.input` as its standard input, if there is one. All 12
  runs pass.
- 2026-12-10: `Utf8Strings.UpperRunes`, `LowerRunes`, `TitleRunes`
  and `FoldRunes` added (design §9, decision 8): one rune's full
  mapping with no condition, for RopesUtf8 and podoc. `FullCaseTest`
  checks all four over 0..10FFFFH against the new, independent
  `tools/full-case-expected.py` (3,082 lines); `Utf8StringsTest` gains
  28 hand-checked cases. Planting a bug that ignores the conditions
  (Σ lowers to ς) or the languages (Turkish i) fails both. All 14 runs
  pass.

## The first release

The user's choices (2026-12-22, `#1b #2a #3a #4a`): a first release,
0.1.0, before those of the programs that use it, with a signed source
archive, `NEWS.md` and a signed tag (AGENTS.md, "Making a release"), and
with no person's paths or host names in the tracked files.
