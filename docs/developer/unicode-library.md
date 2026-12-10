# A Unicode library for poc programs

Written 2026-11-19 at the user's request: research into a library that
lets programs built with poc, the Peaseblossom Oberon-2 compiler
(`~/Repos/Oberon/Peaseblossom`), work with Unicode text. The model is Go's
and Plan 9's: a `Rune` type holds one Unicode code point, and text is
UTF-8 everywhere else (in `ARRAY OF CHAR`, in files, on terminals). The
library is to live in this repository, `pounicode`, in the way
`poDateTime` and `pogeminilib` are libraries built with poc.

This report is about a library, not the compiler. The earlier report,
`docs/developer/adding-utf8-reading-to-poc.md`, is about what poc itself
does with UTF-8 in source files: how it treats a byte order mark,
non-ASCII identifiers and diagnostic columns. Its sections 3.4 to 3.6
(the runtime today, test programs, voc's `ethUnicode`) and 4 (oo2c) also
apply here and are not repeated. The user answered the report's
questions on 2026-11-19; section 9 records the decisions, and the design
in section 5 follows them.

Sources, all read or run on the date above:

- **poc:** the installed `/usr/bin/poc`, version 0.14.0 (a410135),
  targeting x86_64-redhat-linux-gnu, with clang 22.1.8. I also read its
  source and documents at `~/Repos/Oberon/Peaseblossom`:
  - `doc/developer/language-extensions.md`
  - `doc/developer/record-and-array-literals.md`
  - `rtl/llvm`
- **Unicode data:** the Unicode Character Database (UCD), version 18.0.0,
  installed in `/usr/share/unicode/ucd` by Fedora's `unicode-ucd-18.0.0`
  package. Python's `unicodedata` on this machine is version 16.0.0 (see
  section 7).
- **A2 (Active Oberon):** `UTF8Strings.Mod` and `UnicodeProperties.Mod`
  in `/usr/local/sw/src/lang/Oberon/oberon-a2/source`.
- **oo2c:** `/usr/local/sw/src/tkb/oo2c`, covered in the earlier
  report.
- **poDateTime:** `~/Repos/Oberon/poDateTime`, as the model for how a
  poc library repository is laid out.
- **Go:** go1.26.8 in `/usr/lib/golang`, checked with `go doc`, its
  source, and small test programs; `golang.org/x/text` v0.39.0 in
  `~/go/pkg/mod`.
- **Plan 9:** Plan 9 from User Space in `/usr/local/plan9`: the headers
  `include/utf.h`, `include/libc.h` and `include/bio.h`, the source in
  `src/lib9/utf`, and the manual pages `rune(3)`, `isalpharune(3)`,
  `bio(3)` and `utf(7)`.
- **Rust:** rustc 1.90.0, checked with a small test program.

I built and ran the prototypes in section 6 in a scratch directory under
`/usr/local/sw/tmp`, which I deleted afterwards. The parts that matter
are quoted here.

## 1. Summary

- **Built.** The four modules of section 5 were built and tested on
  2026-11-19 (`PLAN.md`, phases 1 to 5). Section 10 says what changed
  from the design; the rest of this report is the design as written.
- **poc already has what such a library needs.**
  - `CHAR` is an unsigned byte, so UTF-8 passes through strings, files
    and `Out` unchanged.
  - `TYPE Rune* = SYSTEM.INT32` gives a 4-byte code-point type under
    both size models. Client modules can use it without
    importing `SYSTEM`, and it mixes freely with integer constants, `CASE`
    labels and `LONGINT` (tested, section 4.2).
  - Structured constants (Phase 14) can hold Unicode's tables as constant
    data.
  - Read-only (`-`) parameters let a procedure read a long string without
    copying it.
  - **LLVM only:** nothing on the VAX needs Unicode or UTF-8, so the
    library targets poc's LLVM back end alone (section 4.3).
- **A prototype works.** I generated a module from the Unicode 18 UCD
  that holds:
  - 4202 runs of the general category;
  - 348 case-mapping ranges, compressed as Go compresses them.

  Built with poc and searched by binary search, it gives the correct
  category and simple case mappings: it finds all 158,172 letters and
  all 1525 upper-case mappings. Its object file is 42 KB. One run did
  11 million category lookups, 11 million case lookups and decoded 73
  million runes in 0.45 s altogether. A strict UTF-8 decoder and encoder
  take about 60 lines of Oberon.
- **Recommendation** (section 5): four modules, each usable without the
  ones after it.
  1. **`Utf8`** has the `Rune` type and the encoding: a strict decoder,
     an encoder, validation, counting, and a copy and a truncate that
     never cut a character in half. It needs no tables.
  2. **`Unicode`** has properties and simple case mapping for single
     runes, in Go's `unicode` style, with tables generated from the UCD
     and checked in.
  3. **`Utf8Strings`** has operations on whole UTF-8 strings that need
     both: full case mapping (`ß` becomes `SS`), case-insensitive
     comparison by case folding, trimming, splitting, and replacing
     invalid sequences.
  4. **`Utf8Files`** reads and writes runes on a `Files.Rider` and `Out`,
     and converts between UTF-8 and Latin-1 and UTF-16 (for JSON's `\u`
     escapes and C interfaces).
- **Left out for now:** normalization (NFC/NFD), grapheme clusters,
  display width, collation and bidirectional text. Each is a separate
  module with its own tables, to be written when a program needs it.
  Section 5.6 says what each would cost.

## 2. The model: runes and UTF-8

Go and Plan 9 make the same split, and it suits Oberon.

- **Text is stored, passed and written as UTF-8 bytes.** For poc that
  means `ARRAY OF CHAR` and `POINTER TO ARRAY OF CHAR`.
  - Most text operations need no decoding. Copying, concatenating,
    searching for an ASCII delimiter, splitting on a byte, and comparing
    for equality or order all work on the bytes.
  - UTF-8 was designed so these work: no byte of a multi-byte character
    is below 80H, and the bytes sort in code-point order.
  - poc's `Strings`, `Files`, `Out` and `In` therefore stay as they are.
- **A rune is a code point, held in an integer.** A program decodes a
  rune only when it needs a character: to classify it, change its case,
  count characters, or move by characters instead of bytes.
- **An array of runes is the exception.** A program that edits text
  character by character can decode into an `ARRAY OF Rune`. That costs
  four bytes a character, and converting back costs something too. Go
  has `[]rune` for this, and the library should allow it, but nothing
  else in the library should depend on it.

This is model 1 of the earlier report's section 5, "bytes plus a
convention", applied to a library instead of the compiler. A wide
character type (oo2c's `LONGCHAR`, Component Pascal's 16-bit `CHAR`)
would need the compiler, and the earlier report gives the reasons
against it.

## 3. What other systems provide

### 3.1 Go

Checked against go1.26.8 (see "Sources" at the top).

- `rune` is predeclared as an alias of `int32`, and holds a code point.
  A character literal such as `'é'` is a rune constant.
- Package `unicode/utf8`:
  - Constants:
    - `RuneError` (U+FFFD), returned for invalid input;
    - `RuneSelf` (80H), below which a byte is a whole rune;
    - `MaxRune` (10FFFFH);
    - `UTFMax` (4).
  - Decoding:
    - `DecodeRune` and `DecodeRuneInString` return the rune and its
      width;
    - `DecodeLastRune` decodes the rune at the end of the input.
  - Encoding: `EncodeRune`, `AppendRune`, and `RuneLen`, which gives a
    rune's encoded size.
  - Inspecting bytes:
    - `RuneCount` counts the runes in a string;
    - `FullRune` says whether the bytes so far hold a whole rune;
    - `RuneStart` says whether a byte can start one;
    - `Valid` and `ValidRune` check a string and a rune.
  - **Invalid input is one byte at a time.** For bad input, `DecodeRune`
    returns `(RuneError, 1)`: each bad byte is its own error. Tested:
    `E2 82 41` (a three-byte sequence cut short, then `A`) gives two
    errors and `A`; a surrogate, `ED A0 80`, gives three errors.
- Package `unicode`:
  - Predicates: `IsLetter`, `IsDigit`, `IsNumber`, `IsSpace`, `IsUpper`,
    `IsLower`, `IsTitle`, `IsPunct`, `IsControl`, `IsGraphic`, `IsPrint`,
    `IsMark` and `IsSymbol`.
  - Case mapping: `ToUpper`, `ToLower` and `ToTitle`, which use simple
    one-to-one mappings. `SimpleFold` iterates over the runes that are
    equal under case folding.
  - Tables:
    - `Is(table, r)` and `In(r, tables...)` test a rune against
      `RangeTable`s;
    - there is a table for each category, each script and each property;
    - `Version` names the Unicode version: "15.0.0" in go1.26.8, three
      versions behind the UCD installed here.
  - A `RangeTable` is a sorted list of 16-bit and 32-bit ranges, each with
    a stride. It is searched linearly when it has 18 ranges or fewer, or
    when the rune is Latin-1, and by binary search otherwise
    (`linearMax` in `unicode/letter.go`).
  - Case mappings are in `CaseRanges`: ranges with three deltas, plus a
    special `UpperLower` value for ranges where upper and lower case
    alternate, such as Ā ā Ă ă.
  - `SpecialCase` handles Turkish and Azeri.
- Package `strings` works on UTF-8 bytes:
  - `strings.ToUpper` uses `unicode` one rune at a time, so it does not
    turn `ß` into `SS` (tested: `strings.ToUpper("ß")` is `"ß"`);
  - `EqualFold` compares strings by simple case folding, so
    `EqualFold("ß", "SS")` is false (tested);
  - `ToValidUTF8` replaces each *run* of invalid bytes with one
    replacement string, so it does not count errors as `DecodeRune`
    does;
  - `Fields` and `TrimSpace` use `unicode.IsSpace`.
- Package `unicode/utf16`: `EncodeRune` and `DecodeRune` for surrogate
  pairs, with `Encode`, `Decode`, `AppendRune`, `RuneLen` and
  `IsSurrogate`.
- `bufio.Reader.ReadRune` reads one rune; on invalid input it consumes
  one byte and returns U+FFFD, and at the end it returns an error, not a
  special rune.
- Full case mapping, normalization, display width, collation and
  bidirectional text are not in the standard library. They are in
  `golang.org/x/text`, a separate module: packages `cases`,
  `unicode/norm`, `width`, `collate` and `unicode/bidi`. Grapheme
  clusters are in neither; Go programs use third-party packages for
  them.

### 3.2 Plan 9

Checked against Plan 9 from User Space in `/usr/local/plan9` (see
"Sources" at the top). There the manual sections are 3 and 7, not
Plan 9's 2 and 6.

- **The `Rune` type.**
  - `include/utf.h` defines it as `typedef unsigned int Rune; /* 32
    bits */`, with `UTFmax` 4. `libc.h` repeats the constants.
  - It was first 16 bits, with `UTFmax` 3. Plan 9 from User Space's own
    `utf(7)` still says so: "a rune is a 16-bit quantity", and "Plan 9
    does not support the 4, 5, and 6 byte sequences". `rune(3)` also
    still says `UTFmax` is 3. The header is right and the manual pages
    are out of date.
  - `Runeself` and `Runesync` are 80H, `Runeerror` is U+FFFD, and
    `Runemax` is 10FFFFH.
- **Encoding and decoding** (`rune(3)`):
  - `chartorune` decodes one rune and returns the bytes it used: 1 and
    `Runeerror` for a bad byte, as Go does. Reading
    `src/lib9/utf/rune.c`: it rejects overlong forms and anything above
    `Runemax`, but it does not check for surrogates, so `ED A0 80`
    decodes to D800H;
  - `runetochar` encodes one rune;
  - `runelen` and `runenlen` give encoded sizes;
  - `fullrune` says whether the bytes so far hold a whole rune.
- **Strings of UTF-8** (also `rune(3)`):
  - `utflen` and `utfnlen` count runes;
  - `utfrune` and `utfrrune` find the first and last occurrence of a rune;
  - `utfutf` finds a substring;
  - `utfecpy` copies without cutting a character.
- **Strings of runes:** `runestrcat`, `runestrcmp` and the other `runestr*`
  functions (`runestrcat(3)`).
- **Classification** (`isalpharune(3)`):
  - `isalpharune`, `islowerrune`, `isupperrune`, `isspacerune` and
    `istitlerune`. There is no `isdigitrune` in Plan 9 from User Space.
  - `tolowerrune`, `toupperrune` and `totitlerune` map simply, one rune to
    one rune: `runetype.c` adds a delta found by binary search.
  - The tables in `src/lib9/utf/runetype.c` are dated 2002 and cover
    only the Unicode of that time. A table carried this long is the
    risk a generator from the UCD avoids.
- **Buffered I/O** (`bio(3)`): `Bgetrune` reads a rune from a buffered
  file and returns a negative value (`Beof`, -1) at the end of the
  file; `Bungetrune` backs up one rune; `Bputrune` writes one.
- **The point to take from Plan 9:** its whole system is UTF-8, and this
  small set was enough for it. Few programs need more than encoding,
  classification and simple case.

### 3.3 Rust, briefly

Checked with rustc 1.90.0 (see "Sources" at the top).

- `char` is a Unicode scalar value: any code point except the surrogates
  (tested: `char::from_u32(0xD800)` is `None`).
  `str` is UTF-8 that is guaranteed valid.
- `char::to_uppercase` returns an iterator, because a full mapping can
  give more than one character. `"ß".to_uppercase()` is `"SS"` (tested).
- `String::from_utf8_lossy` replaces invalid input using Unicode's
  "maximal subpart" rule (section 5.2), not one byte at a time. Tested:
  `E2 82 41` gives one U+FFFD and `A`, where Go gives two U+FFFD; `ED A0
  80` gives three, as in Go, because no valid sequence starts `ED A0`.

### 3.4 Oberon systems

- **A2 (Active Oberon):**
  - `Texts.Char32` is `LONGINT`.
  - `UTF8Strings.Mod` (510 lines) has `EncodeChar`, `DecodeChar`,
    `Valid`, `Length`, `OffsetOfIndex`, `Extract` and `Delete` by
    character index, `Compare`, conversions to and from arrays of
    `LONGINT`, and `Can...` tests for each operation.
  - Its decoder rejects overlong forms but accepts the five- and six-byte
    forms and surrogates, as UTF-8 was defined before 2003 (RFC 3629).
  - When it fails, it leaves the position wherever it stopped, so the
    caller has to resynchronize.
  - Its `UpperCase` changes only `a`..`z`.
  - Its properties, `UnicodeProperties.Mod`, read `UnicodeData.txt` and
    `BidiMirroring.txt` from files at run time and keep caches. A2 ships
    those files with the system. The approach is flexible, but a program
    then depends on finding the files.
- **ETH Oberon System 3's `ethUnicode`**, shipped with voc, decodes but
  does not validate (earlier report, section 3.6).
- **oo2c** has a codec for UTF-8 only in its XML library, and that codec
  has a bug. It has no property tables (earlier report, section 4).
- **BlackBox/Component Pascal** has a 16-bit `CHAR`, so it is a different
  model altogether.

No Oberon library found here has strict decoding, generated property
tables and full case mapping. This library would be the first.

## 4. What poc offers such a library

### 4.1 Bytes

As the earlier report showed (its sections 3.2 to 3.4):

- `CHAR` compares unsigned, so comparing bytes orders UTF-8 strings by
  code point.
- String literals keep their source's bytes, so `"é"` in a UTF-8 source
  file is the two bytes C3 A9.
- `Out`, `Files` and `Texts` write bytes unchanged.
- **What the runtime gets wrong for text:**
  - `COPY`, `In.Line`, `Strings.Extract` and `Strings.Delete` count bytes
    and can cut a character in half.
  - `CAP` and `Strings.Cap` change only `a`..`z`.

  The library supplies UTF-8-safe versions and leaves those modules
  alone.

### 4.2 A `Rune` type

Oberon-2 has no type of exactly 32 bits whose size does not depend on
the size model:

- `LONGINT` is 32 bits under `-O2` and 64 bits under `-OC`.
- `INTEGER` is 16 or 32 bits.

poc's `SYSTEM.INT32` is 32 bits under both models. I tested
`TYPE Rune* = SYSTEM.INT32`, exported from a module, with this client,
which does not import `SYSTEM`:

```oberon
MODULE RT;
  IMPORT Out, Runes;
  VAR r: Runes.Rune; a: ARRAY 4 OF Runes.Rune; i: INTEGER; l: LONGINT;
BEGIN
  r := ORD("A"); a[0] := r; a[1] := Runes.eAcute; a[2] := 1D11EH; a[3] := r + 1;
  FOR i := 0 TO 3 DO Out.HexDigits(a[i], 1); Out.Char(" ") END; Out.Ln;
  CASE r OF 41H: Out.String("case A") | 0E9H: Out.String("case e") ELSE END; Out.Ln;
  l := r; r := SHORT(l);
  IF Runes.Valid(0D800H) THEN Out.String("bad") ELSE Out.String("surrogate invalid") END; Out.Ln;
  Out.Int(SIZE(Runes.Rune), 0); Out.Ln
END RT.
```

- It compiles and prints the same under `-O2` and `-OC`:
  `41 E9 1D11E 42`, `case A`, `surrogate invalid`, `4`.
- What works with it:
  - integer constants and `ORD`;
  - `CASE` labels;
  - assigning it to `LONGINT`;
  - `Out.Int` and `Out.Hex`;
  - arrays of it, at 4 bytes an element.
- **Why not the alternatives:**
  - **`LONGINT`** would make every rune 8 bytes under `-OC`.
  - **The unsigned types** (`LONGCARD`, `SYSTEM.CARD32`) form a family of
    their own. Mixing them with `INTEGER` or `LONGINT` is an error, which
    would make ordinary code awkward.
  - A signed type also leaves room for a negative value meaning "end of
    input" or "no rune", as Plan 9's `Bgetrune` returns -1 (`Beof`) and
    Go's `text/scanner` uses `EOF = -1`.
- **The cost:** under `-OC`, assigning a `LONGINT` to a `Rune` needs
  `SHORT`, as for any narrower type.

**Rune constants.** Oberon has no literal for a character beyond `CHAR`:
`"é"` is a two-byte string, not a rune. A constant is written as its code
point, `CONST eAcute = 0E9H`. Plain ASCII can use `ORD("A")`, which is a
constant expression.

A rune literal written as a string (for example, `ORD` of a one-character
UTF-8 string constant giving its code point) would need the compiler. It
is the one place where the library would want compiler support. It is
not needed: the hex form is clear, and Unicode's names (`U+00E9`) are in
hex already.

### 4.3 Tables as structured constants

poc's record and array literals (Phase 14) make a constant whose
elements are all constant into a structured constant. A structured
constant can be indexed at run time, and is "a private constant global
of the module" (`language-extensions.md`, "Record and array literals").
So a generated module can hold Unicode's tables as `CONST` arrays of
records, with no file to read and no start-up cost:

```oberon
TYPE
  Run* = RECORD lo*: LONGINT; cat*: SHORTINT END;
  Runs* = ARRAY nRuns OF Run;
CONST
  runTable = Runs{
    Run{lo := 0, cat := Cc},
    Run{lo := 32, cat := Zs},
    ...};
```

- **LLVM back end:** this works under both size models. poc compiled the
  generated 4595-line, 172 KB module in well under a second. The table
  went into read-only data.
- **No VAX build:** nothing on the VAX needs Unicode or UTF-8, so the
  library is built only for the LLVM back end. That avoids a gap in
  poc's VAX back end, which refuses a variable index into a structured
  constant ("the VAX backend cannot lower this yet: this designator as
  a value"). That gap is poc's to fix, not the library's.
- **`-strict`:** structured constants are an extension, so `-strict`
  refuses them. Like `OutStr` and `InStr`, the library is poc-only
  (decided, section 9), compiled without `-strict`. A strict program
  can still import it.

### 4.4 Other facilities

- **Read-only parameters** (`s-: ARRAY OF CHAR`) pass long strings
  without copying them. They are poc's extension. A2 uses `CONST` for the
  same purpose.
- **Libraries:** `poc -library pounicode ...` builds an archive and a
  shared object. As poDateTime's `GNUmakefile` does, the library can be
  built under both size models and installed with `make install`. poc
  refuses a library built by another
  version of poc, so the library must be reinstalled after upgrading
  poc.
- **`POINTER TO ARRAY OF CHAR`** gives strings whose size is decided at
  run time. Full case mapping can make a string longer (one `ß`, two
  bytes, becomes `SS`, also two; but `ŉ`, two bytes, becomes `ʼN`, three
  bytes), so the procedures that change case can say how long their
  result needs to be (section 5.3).

## 5. Recommended design

There are four modules. Each depends only on the ones before it and on
poc's runtime, so a program pays only for what it imports. The names
follow poc's runtime: whole words, capitalized. The user accepted them.

### 5.1 `Utf8`: runes and the encoding

`Utf8` uses no tables, and is about 300 lines.

```oberon
DEFINITION Utf8;
  IMPORT SYSTEM;
  TYPE Rune = SYSTEM.INT32;
  CONST
    error   = 0FFFDH;  (* U+FFFD REPLACEMENT CHARACTER, for invalid input *)
    self    = 80H;     (* a byte below this is a whole rune *)
    maxRune = 10FFFFH;
    maxSize = 4;       (* the longest encoding, in bytes *)
    none    = -1;      (* no rune: end of input, for readers *)

  PROCEDURE ValidRune(r: Rune): BOOLEAN;     (* 0..10FFFFH, not a surrogate *)
  PROCEDURE Size(r: Rune): INTEGER;          (* 1..4; 0 if not ValidRune *)

  (* Decode the rune at s[i]. TRUE: r is the rune and i moves past it.
     FALSE: r is error and i moves past the maximal subpart (5.2), at
     least one byte, so a loop always ends. *)
  PROCEDURE Decode(s-: ARRAY OF CHAR; VAR i: LONGINT; VAR r: Rune): BOOLEAN;
  (* The rune that ends just before s[i]; i moves back to its start *)
  PROCEDURE DecodeLast(s-: ARRAY OF CHAR; VAR i: LONGINT; VAR r: Rune): BOOLEAN;
  (* Encode r at s[i] and move i past it, writing 0X after it if there
     is room. FALSE, s unchanged, if r is not valid or does not fit. *)
  PROCEDURE Encode(r: Rune; VAR s: ARRAY OF CHAR; VAR i: LONGINT): BOOLEAN;
  PROCEDURE Append(r: Rune; VAR s: ARRAY OF CHAR): BOOLEAN; (* at the 0X *)

  PROCEDURE IsStart(ch: CHAR): BOOLEAN;      (* not 80X..0BFX *)
  PROCEDURE Full(s-: ARRAY OF CHAR; i, n: LONGINT): BOOLEAN; (* s[i..i+n-1] holds a whole rune *)
  PROCEDURE Start(s-: ARRAY OF CHAR; i: LONGINT): LONGINT;   (* the start of the rune holding s[i] *)

  PROCEDURE Valid(s-: ARRAY OF CHAR): BOOLEAN;   (* to 0X or LEN(s) *)
  PROCEDURE Count(s-: ARRAY OF CHAR): LONGINT;   (* runes, each invalid subpart one *)
  PROCEDURE Offset(s-: ARRAY OF CHAR; n: LONGINT): LONGINT; (* byte index of rune n *)
  PROCEDURE Copy(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR);  (* COPY that never splits a rune *)
  PROCEDURE Truncate(VAR s: ARRAY OF CHAR);  (* drop an incomplete rune at the end *)

  (* Whole strings of runes *)
  PROCEDURE ToRunes(s-: ARRAY OF CHAR; VAR r: ARRAY OF Rune; VAR n: LONGINT);
  PROCEDURE FromRunes(r-: ARRAY OF Rune; n: LONGINT; VAR s: ARRAY OF CHAR): BOOLEAN;
END Utf8.
```

### 5.2 Decoding errors: the maximal subpart

When the input is invalid, a decoder has to decide how many bytes to
skip. Go and Plan 9 skip one byte (section 3). The Unicode Standard
(chapter 3, section 3.9, "U+FFFD Substitution of Maximal Subparts"),
the WHATWG Encoding Standard used by browsers, Rust and Python all skip
the
*maximal subpart*: the longest prefix that could have started a valid
sequence. So a truncated `E2 82` followed by `x` is one U+FFFD, not two.
I tested Go, Rust and Python 3 here on `E2 82 41`: Go gives two U+FFFD,
Rust and Python one.

I recommend the maximal subpart:

- it is the standard's recommendation;
- it is what browsers do;
- the count of errors matches what a reader of the text sees.

The prototype in section 6 does it with one range check for each
continuation byte. The well-formed ranges come from the table in
section 3.9 of the standard:

- after `E0`, the next byte must be in `A0..BF`;
- after `ED`, in `80..9F`, which excludes the surrogates;
- after `F0`, in `90..BF`;
- after `F4`, in `80..8F`;
- otherwise, in `80..BF`.

### 5.3 `Unicode`: properties and simple case

`Unicode` is generated by a script in `tools/` from the UCD, and checked
in, as poDateTime's tables are. It imports `Utf8` only for the `Rune`
type.

```oberon
DEFINITION Unicode;
  IMPORT Utf8;
  CONST
    version = "18.0.0";
    (* general categories, as small integers *)
    Lu = ...; Ll = ...; Lt = ...; Lm = ...; Lo = ...;
    Mn = ...; Mc = ...; Me = ...; Nd = ...; Nl = ...; No = ...;
    Pc = ...; ... Zs = ...; Zl = ...; Zp = ...;
    Cc = ...; Cf = ...; Cs = ...; Co = ...; Cn = ...;
    (* Scripts, generated from Scripts.txt: 177 in Unicode 18 *)
    Common = ...; Inherited = ...; Latin = ...; Greek = ...; ...
    (* East Asian width, from EastAsianWidth.txt *)
    widthN = ...; widthA = ...; widthH = ...;
    widthW = ...; widthF = ...; widthNa = ...;
    (* Languages for case mapping (section 5.4) *)
    noLanguage = 0;  (* Unicode's default mappings, as Go's ToUpper *)
    turkish = 1; azeri = 2; lithuanian = 3;

  PROCEDURE Category(r: Utf8.Rune): INTEGER;
  PROCEDURE Script(r: Utf8.Rune): INTEGER;
  PROCEDURE ScriptName(script: INTEGER; VAR name: ARRAY OF CHAR);
  PROCEDURE EastAsianWidth(r: Utf8.Rune): INTEGER;

  (* The predicates, as Go's unicode package defines them *)
  PROCEDURE IsLetter(r: Utf8.Rune): BOOLEAN;   (* L *)
  PROCEDURE IsDigit(r: Utf8.Rune): BOOLEAN;    (* Nd *)
  PROCEDURE IsNumber(r: Utf8.Rune): BOOLEAN;   (* N *)
  PROCEDURE IsSpace(r: Utf8.Rune): BOOLEAN;    (* White_Space *)
  PROCEDURE IsUpper(r: Utf8.Rune): BOOLEAN;    (* Lu, as Go *)
  PROCEDURE IsLower(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsTitle(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsMark(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsPunct(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsSymbol(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsControl(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsGraphic(r: Utf8.Rune): BOOLEAN;  (* L M N P S Zs *)
  PROCEDURE IsPrint(r: Utf8.Rune): BOOLEAN;    (* as IsGraphic, space the only Zs *)

  (* Derived properties, from DerivedCoreProperties.txt *)
  PROCEDURE IsAlphabetic(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsUppercase(r: Utf8.Rune): BOOLEAN; (* Lu and Other_Uppercase *)
  PROCEDURE IsLowercase(r: Utf8.Rune): BOOLEAN; (* Ll and Other_Lowercase *)
  PROCEDURE IsIDStart(r: Utf8.Rune): BOOLEAN;
  PROCEDURE IsIDContinue(r: Utf8.Rune): BOOLEAN;

  (* Simple, one-to-one case mapping: UnicodeData.txt's fields 12-14 *)
  PROCEDURE ToUpper(r: Utf8.Rune): Utf8.Rune;
  PROCEDURE ToLower(r: Utf8.Rune): Utf8.Rune;
  PROCEDURE ToTitle(r: Utf8.Rune): Utf8.Rune;
  PROCEDURE Fold(r: Utf8.Rune): Utf8.Rune;     (* CaseFolding.txt, status C and S *)

  (* The same with a language: noLanguage gives the results above;
     turkish and azeri map i to İ and I to ı, and fold with
     CaseFolding.txt's status T. Lithuanian's rules depend on the
     following text, so only Utf8Strings applies them. *)
  PROCEDURE ToUpperIn(r: Utf8.Rune; language: INTEGER): Utf8.Rune;
  PROCEDURE ToLowerIn(r: Utf8.Rune; language: INTEGER): Utf8.Rune;
  PROCEDURE ToTitleIn(r: Utf8.Rune; language: INTEGER): Utf8.Rune;
  PROCEDURE FoldIn(r: Utf8.Rune; language: INTEGER): Utf8.Rune;
END Unicode.
```

- **Runes below 100H:** the predicates can answer these from a 256-entry
  table before searching, so Latin-1 text never reaches the binary
  search.
- **Scripts and other properties** (all decided, section 9). Each adds a
  table:
  - 177 scripts in Unicode 18, in 1732 runs, with their names for
    `ScriptName`;
  - 775 ranges for `Alphabetic`, 695 for `ID_Start` and 814 for
    `ID_Continue`; `Uppercase` and `Lowercase` are smaller, since they
    differ from Lu and Ll in only 120 and 374 code points;
  - East Asian width: every code point has one of six values (N, A, H,
    W, F, Na), stored as runs.

  Each costs space in every program that imports `Unicode`, because a
  module's object file is linked whole. Measured (Phase 2): `Unicode.o`
  is 71 KB under both size models, against the prototype's 42 KB, and
  `src/Unicode.Mod` is 177 KB of source. The tables hold 4202 category
  runs, 1732 script runs, 608 width runs, property boundaries (10 for
  `White_Space`, 775 `Alphabetic`, 695 `ID_Start`, 814 `ID_Continue`, and
  5 and 31 for `Other_Uppercase` and `Other_Lowercase`, from which
  `Uppercase` and `Lowercase` follow with the category), 213, 195, 209
  and 219 case ranges for upper, lower, title and fold, and 12 language
  mappings.

  The generator writes the whole of `src/Unicode.Mod` from a
  hand-written template, `tools/Unicode.Mod.in`. The tables cannot be
  split into a second module, because Oberon cannot re-export
  constants: `Unicode.Latin` must be declared in `Unicode`.
- **`IsUpper` and `IsUppercase`:** `IsUpper` and `IsLower` test the
  categories Lu and Ll, as Go's do; `IsUppercase` and `IsLowercase` test
  Unicode's derived properties, which add letters such as `ª` and the
  circled letters.

### 5.4 `Utf8Strings`: whole strings

This module covers what Go's `strings` package and Plan 9's `utf*`
functions do that byte operations cannot.

- **Case mapping.**
  - **Full:** `ToUpper(s, d)`, `ToLower(s, d)` and `ToTitle(s, d)` use
    `SpecialCasing.txt` as well. That file has 120 entries, of which 104
    are unconditional. So `ß` becomes `SS` and `ŉ` becomes `ʼN`.
  - **Final sigma:** in `ToLower`, `Σ` becomes `ς` at the end of a word,
    a condition that depends only on the text around it.
  - **Language-specific rules** (decided, section 9): each procedure
    takes a `language` parameter, one of `Unicode`'s constants.
    `Unicode.noLanguage` leaves them out and gives Unicode's default
    mappings, as Go's `strings.ToUpper` does. `turkish` and `azeri`
    apply `SpecialCasing.txt`'s `tr` and `az` lines (dotted and dotless
    i, and removing U+0307 after I); `lithuanian` applies its `lt` lines
    (keeping the dot above i when an accent follows). Final sigma is not
    a language rule, so it applies for every value, `noLanguage`
    included. `EqualFold` and `CompareFold` take the parameter too, for
    Turkic folding.
  - **Result length:** each procedure has a companion that gives the
    length its result needs, so a caller can allocate a
    `POINTER TO ARRAY OF CHAR` of the right size. A result that does not
    fit makes the procedure return `FALSE`, with `d` holding the runes
    that do (a rune that expands to several may be cut short).
  - **Title case:** the first cased rune of each word goes to title
    case and the rest to lower case. A word is a run of letters, marks,
    numbers, cased runes and the apostrophes `'` and U+2019, so
    "o'neil" becomes "O'neil" (CPython gives "O'Neil"). This is a
    simple rule, not UAX #29's word boundaries.
  - **Fold:** `Fold(s, d, language)` and `FoldLength` give the full case
    folding that `EqualFold` compares, for a caller that keys a table
    by it.
  - **A rune at a time** (decided, section 9, decision 8):
    `UpperRunes(r, m)`, `LowerRunes`, `TitleRunes` and `FoldRunes`
    give one rune's full mapping into an array of at least
    `longestMapping` runes, and return how many runes it has. They use
    only the unconditional lines of `SpecialCasing.txt` and the `F`
    lines of `CaseFolding.txt`: no language's rule and no final sigma,
    so `Σ` always lowers to `σ` and `İ` to `i` U+0307. As the mapping
    never depends on the text around a rune, a caller can map text held
    in pieces, such as a rope's leaves, without carrying context across
    them. This is what Haskell's `Data.Text.toUpper` and `toLower` do,
    and so what pandoc does.
  - **Invalid input** passes through every case mapping unchanged.
  - **Tables:** `SpecialCasing.txt`'s entries, the full foldings
    (`CaseFolding.txt` status `F`, and `T` for Turkic) and the context
    the conditions need (Case_Ignorable, Soft_Dotted, the combining
    classes, Cased from `Unicode`) are private to `Utf8Strings`, which
    is generated from `tools/Utf8Strings.Mod.in` as `Unicode` is
    (section 5.3). There are 281 special entries, only those that
    differ from the simple mapping or that must override it; the
    longest mapping is 3 runes. `Utf8Strings.o` is 37 KB under `-O2`
    and 39 KB under `-OC`.
- **Comparison without case.**
  - `EqualFold(a, b)` and `CompareFold(a, b)` use full case folding, so
    `"STRASSE"` equals `"straße"`. Go's `EqualFold` does not do this,
    because it uses simple folding.
  - Ordering stays by code point of the foldings. Collation for a
    language is a separate matter (section 5.6). An invalid byte comes
    before every rune and equals only the same byte.
- **Searching:** `IndexRune`, `LastIndexRune`, `Index` (of a substring,
  which is plain byte search, because a valid UTF-8 pattern can match
  only at a character boundary),
  and `ContainsRune`.
- **Trimming and splitting:** `TrimSpace` and `NextField` use
  `Unicode.IsSpace`, so U+00A0 and U+3000 count as spaces. A procedure
  cannot return a list, so Go's `Fields` became an iterator:
  `NextField(s, i, start, end)` finds the next field at or after byte
  `i` and moves `i` past it.
- **Rune positions:** `Extract`, `Delete` and `Insert` by rune index, as
  A2's `UTF8Strings` has them. A position past the end means the end.
- **Invalid input:** `ToValid(s, d)` replaces each maximal invalid
  subpart with U+FFFD; `ValidLength` gives the size of its result.
- **Arguments:** a source and a destination must be different arrays
  (`ASSERT` 21), and positions and counts must not be negative (20).

### 5.5 `Utf8Files`: input, output and other encodings

- **Reading:** `ReadRune(VAR r: Files.Rider; VAR x: Utf8.Rune)` reads one
  whole UTF-8 character. At the end of the file `x` is `Utf8.none`, and
  `r.eof` is set; on invalid input it is `Utf8.error`, one for each
  maximal subpart, as `Utf8.Decode` gives it. A 0X byte is the rune 0.
  There is also `UnreadRune(r)`, as Plan 9 has `Bungetrune`. It keeps
  no state: it reads up to four bytes before `r` and moves back over
  the last segment, as `Utf8.DecodeLast` finds it.
  `ReadLine(VAR r; VAR line: ARRAY OF CHAR; VAR whole: BOOLEAN):
  BOOLEAN` reads a line of bytes, without its 0AX or 0DX 0AX, and
  returns `FALSE` at the end of the file. A line too long for `line` is
  cut where a rune ends, with `whole` `FALSE`, and the rest comes with
  the next call; invalid input is left as it is (section 9, decision
  7). `line` must hold more than `Utf8.maxSize` bytes, so that every
  call moves on (ASSERT 22). `InRune(VAR x: Utf8.Rune)` reads a rune
  from `In` as `ReadRune` does from a rider, with `In.Peek` (poc 0.15.0)
  deciding whether the next byte continues the sequence, so the byte
  that ends a maximal subpart is left for the next read (section 9,
  decision 6). `x` is `Utf8.none` at the end of the input; `In.Done` is
  also `FALSE` after a sequence the end cut short, so a program tests
  `x`. A reader for `Texts.Reader` would be similar, if wanted.
- **Writing:** `WriteRune(VAR r: Files.Rider; x: Utf8.Rune)`, and
  `OutRune(x)` and `ErrRune(x)` to write to `Out` and `Err`; a rune
  that is not `Utf8.ValidRune` is written as U+FFFD. `Out.Char` and
  `Err.Char` must stay bytes, so the library does not change them.
  Both modules are unbuffered in poc, so the two streams interleave in
  the order of the calls.
- **Other encodings**, each converting a whole string and counting in
  `lost` what it could not convert. Results follow `Utf8Strings`: `d`
  ends with a 0X (a UTF-16 result with a 0 unit), `FALSE` when it does
  not fit, and a `...Length` companion.
  - **Latin-1 (ISO 8859-1):** code points 0..FF, so the conversion is
    arithmetic. `Latin1ToUtf8(s, d)` loses nothing.
    `Utf8ToLatin1(s, d, lost)` writes `?` for a rune above U+00FF and
    for each maximal invalid subpart.
  - **UTF-16:** surrogate pairs, for JSON's `\uD834\uDD1E` escapes and
    for C interfaces that want it. A code unit is `Utf8Files.Unit`,
    `SYSTEM.CARD16` (C's `uint16_t`), so clients need not import
    `SYSTEM`. `Utf8ToUtf16(s, u, n, lost)` gives `n` units, with
    invalid input as U+FFFD. `Utf16ToUtf8(u, n, d, lost)` reads
    `u[0..n-1]`, or up to a 0 unit, and turns an unpaired surrogate
    into U+FFFD.
- **A BOM:** `SkipBom(r)` skips a byte order mark, EF BB BF, at `r`, and
  leaves `r` where it was if there is none.
- **Size:** `Utf8Files.o` is 13 KB under both models.

### 5.6 Not now, and what each would cost

Each of these is a module of its own, to be added when a program needs
it. Each brings tables that change with every Unicode version.

- **Normalization (NFC, NFD, NFKC, NFKD).** It needs the decomposition
  mappings, combining classes and composition exclusions: some thousands
  of entries, and Hangul syllables done by arithmetic. The tests are
  `NormalizationTest.txt`, which is in the UCD here. It matters for
  comparing text that came from different sources, and for file names
  on macOS.
- **Grapheme clusters** (UAX #29). This is what a user sees as one
  character, for example `e` with a combining accent, or an emoji flag.
  It needs the Grapheme_Cluster_Break property, a small state machine,
  and the Extended_Pictographic data. `GraphemeBreakTest.txt` is in
  `ucd/auxiliary`. An editor or a cursor needs this.
- **Display width** (East Asian Width, as `wcwidth` does). It needs 126
  ranges of wide characters (W and F), plus the zero-width ones (Mn, Me,
  Cf). A program that lines up columns on a terminal needs this. It is
  the cheapest of these five, and it might go into `Unicode` itself.
- **Collation** (UCA, UTS #10, with CLDR's rules for each language). The
  tables are large and the algorithm is complex. On the LLVM back end, a
  program can call ICU (`ucol_strcoll`) through a `["C"]` external
  instead.
- **Bidirectional text** (UAX #9). Only a program that lays out text for
  display needs it.

## 6. The prototype

### 6.1 Encoding

I compiled this module with poc and tested it on both size models:

```oberon
MODULE Utf8;  (* prototype: strict decoder and encoder *)
  CONST error* = 0FFFDH; maxRune* = 10FFFFH; utfMax* = 4;

  PROCEDURE Decode*(s-: ARRAY OF CHAR; VAR i: LONGINT; VAR r: LONGINT): BOOLEAN;
    (* r is the rune at s[i]; i moves past it. Invalid: r = error, i moves past the maximal subpart *)
    VAR n, b0, b, lo, hi, k, len: LONGINT;
  BEGIN
    len := LEN(s); b0 := ORD(s[i]);
    IF b0 < 80H THEN r := b0; INC(i); RETURN TRUE END;
    lo := 80H; hi := 0BFH;
    IF (b0 >= 0C2H) & (b0 <= 0DFH) THEN n := 1; r := b0 - 0C0H
    ELSIF (b0 >= 0E0H) & (b0 <= 0EFH) THEN n := 2; r := b0 - 0E0H;
      IF b0 = 0E0H THEN lo := 0A0H ELSIF b0 = 0EDH THEN hi := 9FH END
    ELSIF (b0 >= 0F0H) & (b0 <= 0F4H) THEN n := 3; r := b0 - 0F0H;
      IF b0 = 0F0H THEN lo := 90H ELSIF b0 = 0F4H THEN hi := 8FH END
    ELSE r := error; INC(i); RETURN FALSE
    END;
    INC(i);
    FOR k := 1 TO n DO
      IF i >= len THEN r := error; RETURN FALSE END;
      b := ORD(s[i]);
      IF (b < lo) OR (b > hi) THEN r := error; RETURN FALSE END;
      r := r * 64 + (b - 80H); INC(i); lo := 80H; hi := 0BFH
    END;
    RETURN TRUE
  END Decode;

  PROCEDURE Encode*(r: LONGINT; VAR s: ARRAY OF CHAR; VAR i: LONGINT): BOOLEAN;
    VAR n, k: LONGINT;
  BEGIN
    IF (r < 0) OR (r > maxRune) OR (r >= 0D800H) & (r <= 0DFFFH) THEN RETURN FALSE END;
    IF r < 80H THEN n := 1 ELSIF r < 800H THEN n := 2 ELSIF r < 10000H THEN n := 3 ELSE n := 4 END;
    IF i + n > LEN(s) THEN RETURN FALSE END;
    IF n = 1 THEN s[i] := CHR(r)
    ELSE
      FOR k := n - 1 TO 1 BY -1 DO s[i + k] := CHR(80H + r MOD 64); r := r DIV 64 END;
      CASE n OF 2: s[i] := CHR(0C0H + r) | 3: s[i] := CHR(0E0H + r) | 4: s[i] := CHR(0F0H + r) END
    END;
    INC(i, n); IF i < LEN(s) THEN s[i] := 0X END;
    RETURN TRUE
  END Encode;
END Utf8.
```

I tested it on the invalid bytes `C0 AF ED A0 80 E2 82 78 E9`:

- `C0 AF` is an overlong `/`;
- `ED A0 80` is a surrogate;
- `E2 82` is a truncated `€`;
- `78` is `x`;
- `E9` is a Latin-1 `é`.

It decoded 8 runes, 7 of them errors. That is the maximal-subpart count:
`C0`, `AF`, `ED`, `A0`, `80`, `E2 82`, `x`, `E9`.

### 6.2 Tables

A Python script read `UnicodeData.txt` and wrote `UTables.Mod`. The
module holds:

- `runTable`: 4202 records `{lo, cat}`, the runs of equal general
  category over 0..10FFFFH, searched by binary search;
- `caseTable`: 348 records `{lo, hi, up, low, tit}`, Go's case ranges.
  Each delta is either a number or the marker `alt`, meaning that upper
  and lower case alternate from `lo`.

It also has `Category`, `ToUpper`, `ToLower`, `ToTitle` and `IsLetter`.
A test program decoded `"Ünïcödé ǅ straße ΣΑΣ 𝔄 €5 ӽ"`, printed each
rune's category, and re-encoded the text in upper case and in lower
case:

```
ÜNÏCÖDÉ Ǆ STRAßE ΣΑΣ 𝔄 €5 Ӽ
ünïcödé ǆ straße σασ 𝔄 €5 ӽ
```

That is right for simple mapping:

- `ß` stays `ß`, and `ΣΑΣ` lowers to `σασ`, not `σας`. Both show why
  section 5.4's full mapping is needed.
- The titlecase `ǅ` maps to `Ǆ` and `ǆ`.
- `𝔄` (U+1D504, mathematical Fraktur A) has no case, so it stays.

Over every code point, ten times:

- `IsLetter` counted 158,172 letters per pass. That equals the number of
  code points in categories L* in the UCD.
- `ToUpper` changed 1525 per pass. That equals the number of simple
  upper-case mappings in the UCD.

Sizes and times on x86_64 (`-O2`, clang `-O2`):

| What | Size or time |
|---|---|
| `UTables.Mod`, generated | 4595 lines, 172 KB |
| `UTables.o` | 42 KB (text 41.7 KB) |
| `Utf8.o` | 2.6 KB |
| 11.1 M `IsLetter` + 11.1 M `ToUpper` + encoding 40 MB + decoding 73 M runes | 0.45 s altogether |

The sizes of other table layouts, computed from the UCD:

| Table | Entries | Bytes |
|---|---|---|
| Category runs, `{lo: LONGINT; cat: SHORTINT}` (padded to 8) | 4202 | about 34 KB |
| The same packed into one `LONGINT`, `lo * 256 + cat` | 4202 | about 17 KB |
| Two-stage table, blocks of 128 (`O(1)` lookup) | 267 blocks | about 52 KB |
| Case ranges, Go-style | 348 | about 7 KB |
| Case ranges, deltas only (no `alt`) | 1406 | about 28 KB |

The recommendation is the packed runs with binary search: 13 comparisons
at most, a fast path for runes below 100H, and the smallest table. The
two-stage table is faster but three times the size.

## 7. Testing and Unicode versions

- **Generate expected results from the UCD files themselves,** not from
  Python's `unicodedata`. On this machine Python has Unicode 16.0.0 and
  the UCD package has 18.0.0. A test written from Python would report
  every character added since 16 as a failure. The generator and the
  tests should read the same files, and the version should be a
  constant in `Unicode`.
- **The decoder:** Markus Kuhn's "UTF-8 decoder capability and stress
  test" and the maximal-subpart examples in section 3.9 of the Unicode
  Standard, with the position and count of each U+FFFD checked.
- **Round trips:** decode and re-encode every scalar value; check that
  every surrogate and every value above 10FFFFH is refused.
- **Properties and case:** for every code point, check against
  `UnicodeData.txt`, `SpecialCasing.txt`, `CaseFolding.txt` and
  `PropList.txt`. As built, a separate script,
  `tools/unicode-expected.py`, writes the test's whole expected output
  from the UCD files, sharing no code with the generator (section 10).
- **Later modules:** `NormalizationTest.txt` and
  `auxiliary/GraphemeBreakTest.txt`, both in the UCD here.
- **Both size models:** run each test under `-O2` and `-OC`, as
  poDateTime does.
- **Updating Unicode:** a new version means running the generator again,
  checking in the new tables, changing `version`, and running the tests.
  `make data` does the first step, as in poDateTime.

## 8. Repository layout and order of work

Lay the repository out as poDateTime is:

- `src/`: the modules.
- `tools/unicode-tables.py`: the generator, reading
  `/usr/share/unicode/ucd` or a directory named on its command line.
  As built, it fills in the templates `tools/Unicode.Mod.in` and
  `tools/Utf8Strings.Mod.in`, and `tools/unicode-expected.py` writes
  the expected output of the whole-UCD test.
- `test/`: the tests, each with its expected output,
  `test/<Test>.expected`; no `test/data` was needed.
- `GNUmakefile`: build `pounicode` under `-O2` and `-OC`, `make check`,
  `make data`, `make install`.
- `README.md`, `AGENTS.md` and `PLAN.md`, with `docs/` for design notes
  (decided, section 9), `docs/developer/` holding reports such as this
  one.

poDateTime uses `doc/`; this repository keeps `docs/` (section 9).

The order of work:

1. `Utf8`, with the decoder tests. This is useful on its own: most
   programs need only this.
2. The generator and `Unicode`: categories, predicates, simple case,
   folding, scripts, the derived properties, East Asian width, and the
   Turkic per-rune mappings.
3. `Utf8Strings`: full case mapping, `EqualFold`, trimming, splitting,
   `ToValid`.
4. `Utf8Files`: runes on `Files.Rider` and `Out`; Latin-1 and UTF-16.
5. Display width, built on `Unicode.EastAsianWidth`, if a terminal
   program wants it; normalization and grapheme clusters when a program
   needs them.

## 9. Decisions

The user answered the report's questions on 2026-11-19.

1. **Names:** accepted: `Utf8`, `Unicode`, `Utf8Strings`, `Utf8Files`
   and `Utf8.Rune`.
2. **Properties:** all of them: scripts; `Alphabetic`, `Uppercase` and
   `Lowercase`; `ID_Start` and `ID_Continue`; East Asian width
   (section 5.3).
3. **Language-specific casing:** supported with a `language` parameter,
   with a value, `Unicode.noLanguage`, that leaves the rules out as Go's
   `strings.ToUpper` does (sections 5.3 and 5.4).
4. **poc only:** the library uses structured constants and read-only
   parameters freely; there is no version for voc.
5. **`docs/`** holds the repository's documents.
6. **`ErrRune` and `InRune`** (2026-11-19, after the library was
   built): `Utf8Files` gains `ErrRune`, writing to `Err` as `OutRune`
   writes to `Out`. `InRune`, reading from `In`, waits for an `In.Peek`
   in poc, which the user has asked Peaseblossom for. `In.Char` is the
   only way to read a byte today, so an `InRune` on it would consume
   the byte that ends an invalid sequence (the `x` of `E2 'x'`); with
   `Peek` it leaves that byte for the next read, as `ReadRune` does.
   A one-byte pushback inside `Utf8Files` was rejected: it would lose
   that byte to a program that calls `In.Char` or `In.Line` next.
   `In.Peek` came with poc 0.15.0, and `InRune` was added on
   2026-11-20.
7. **`ReadLine` and examples** (2026-11-19): `Utf8Files` gains
   `ReadLine(VAR r; VAR line; VAR whole): BOOLEAN`, since every program
   reading UTF-8 lines into a fixed array would otherwise write the cut
   at a rune boundary itself. It returns `FALSE` at the end of the
   file; `whole` is `FALSE` when the line was cut, as Go's
   `bufio.Reader.ReadLine` has `isPrefix`. A 0DX just before the 0AX
   is dropped, as Go's `bufio.ScanLines` drops it. Example programs
   live in `examples/`, and `make check` runs them.
8. **A context-free full mapping** (2026-12-10): `Utf8Strings` gains
   `UpperRunes`, `LowerRunes`, `TitleRunes` and `FoldRunes`, one rune's
   full mapping with no condition applied (section 5.4). The user asked
   for it so that the Ropes library's `RopesUtf8` can map a rope leaf
   by leaf, and so that podoc can case text as pandoc does: pandoc uses
   Haskell's `Data.Text`, whose `toUpper` and `toLower` take
   `SpecialCasing.txt`'s unconditional lines and nothing else. `ToLower`
   with `noLanguage` is unchanged and still applies final sigma.

## 10. As built

Built on 2026-11-19 with poc 0.14.0 and the UCD 18.0.0, in the order of
section 8 (phases 1 to 4 of `PLAN.md`). Every module compiles, and
every test passes, under `-O2` and `-OC`.

| Module        | Source                          | Object (`-O2`) |
|---------------|---------------------------------|----------------|
| `Utf8`        | hand-written                    | 10 KB          |
| `Unicode`     | generated from a template       | 79 KB (71 KB at Phase 2) |
| `Utf8Strings` | generated from a template       | 37 KB          |
| `Utf8Files`   | hand-written                    | 13 KB          |

What changed from sections 5.3 to 5.5:

- **Generated from templates.** Oberon cannot re-export a constant, so
  `Unicode` cannot import its tables from a module of their own and
  give clients `Unicode.Latin`. The generator instead fills in a
  hand-written template, and `Utf8Strings`, whose full case mapping
  tables are private to it, is made the same way.
- **`NextField`** replaces `Fields`, since a procedure cannot return a
  list.
- **Added:** `Utf8Strings.Fold` and `FoldLength`, `ValidLength`;
  `Utf8Files.Unit` for UTF-16 code units, so clients need not import
  `SYSTEM`; `Utf8Files.ErrRune` and `InRune` (section 9, decision 6);
  `Utf8Files.ReadLine` and `examples/LineRunes.Mod` (decision 7);
  `Utf8Strings.UpperRunes`, `LowerRunes`, `TitleRunes`, `FoldRunes`
  and `longestMapping` (decision 8).
- **The tests:**
  - `Utf8Test`: the decoding traces checked against CPython, and every
    scalar value round-tripped.
  - `UnicodeTest`: every property over 0..10FFFFH, against
    `tools/unicode-expected.py`.
  - `FullCaseTest`: every rune's `UpperRunes`, `LowerRunes`,
    `TitleRunes` and `FoldRunes` over 0..10FFFFH, against
    `tools/full-case-expected.py`, which shares no code with the
    generator or with `unicode-expected.py`.
  - `Utf8StringsTest` and `Utf8FilesTest`: checked by hand, and
    against CPython where it agrees with this Unicode version.
