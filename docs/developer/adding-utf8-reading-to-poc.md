# UTF-8 in poc: what it does today, what oo2c does, and what to do

Written 2026-11-19 at the user's request: research into the best way for
poc, the Peaseblossom Oberon-2 compiler (`~/Repos/Oberon/Peaseblossom`), to
handle Unicode text encoded as UTF-8, with OOC's compiler oo2c as the main
point of comparison. Nothing here changes poc, and nothing here is decided;
section 7 is a recommendation for the user to accept, change or reject.

This report is about poc reading UTF-8 source. The library the user
meant, for programs to handle Unicode with a `Rune` type and UTF-8
elsewhere, is the subject of `docs/developer/unicode-library.md`.

Sources, all read on the date above:

- poc's source at `~/Repos/Oberon/Peaseblossom` (`main`, clean), cited
  as `src/...`, `rtl/...` and `doc/...` relative to that directory.
- The installed poc, `/usr/bin/poc`: "poc 0.14.0 (a410135), target
  x86_64-redhat-linux-gnu, size model -O2", with clang 22.1.8. Every
  "poc does X" below that is not a citation of source was run with it.
- oo2c: the user's fork at `/usr/local/sw/src/tkb/oo2c`, with the
  installed oo2c 2.2.2 (`/usr/local/sw/versions/oo2c/2.2.2/bin/oo2c`).
- voc's source at `/usr/local/sw/src/lang/Oberon/vishap/compiler`, for
  its `ethUnicode` module.
- The language reports under `~/Reference/Computer/Languages/Oberon/`:
  `Oberon2.pdf` (as `Oberon2-no-layout.text`), the Oakwood Guidelines
  (`oakwood-guidelines.pdf`), the Oberon-07 report
  (`Oberon-2012/Oberon07.Report.pdf`), the Active Oberon report and the
  Component Pascal report.

The test programs were built in a scratch directory under
`/usr/local/sw/tmp`, which was deleted afterwards. Each one is quoted in
full below, so it can be run again.

## 1. Summary

- **poc already treats UTF-8 correctly as bytes.** UTF-8 in comments and
  string literals passes through unchanged: in the lexer, in `.sym` files,
  in the LLVM IR and MACRO-32 the back ends write, and on output. `CHAR`
  compares unsigned, so comparing UTF-8 strings byte by byte orders them
  by code point, which is the property UTF-8 was designed to have. A
  program that only stores, compares, concatenates and prints UTF-8 text
  works today, with no changes.
- **The gaps are at the edges**: a UTF-8 byte-order mark (BOM) at the
  start of a source file is rejected (and three invalid bytes there crash
  poc, a bug not specific to UTF-8); diagnostic columns count bytes, not
  characters; a non-ASCII letter in an identifier gives one "invalid
  character" error per byte; and the runtime has no UTF-8 decoding,
  encoding or validation. `COPY`, `In.Line`, `Strings.Extract`,
  `Strings.Delete` and friends work in bytes, and can cut a character in
  half. `CAP` and `Strings.Cap` change only `a`..`z`.
- **oo2c** (section 4) reads source exactly as poc does, as bytes, and
  gives a UTF-8 literal no meaning beyond its bytes; it calls `CHAR`
  Latin-1, which makes its `CAP` corrupt UTF-8. Its Unicode support is two
  wide types, `LONGCHAR` (16 bits, UTF-16 in practice) and `UCS4CHAR` (32),
  and a `STRING` held as Latin-1 or UTF-16. Wide constants can be written
  only in hex, wide output prints `?`, and the only UTF-8 codec is in its
  XML library, with a bug that drops a byte after a truncated sequence. It
  is a lesson in what a wide type costs, not a model to copy.
- **Recommendation** (section 7): keep `CHAR` an 8-bit byte and make UTF-8
  the convention for text, as Go, Rust, Active Oberon/A2 and most of Unix
  do, rather than add a wide character type now. Concretely: accept and
  skip a BOM; report diagnostic columns in characters; give a clear error
  for a non-ASCII identifier and keep identifiers ASCII; and add one
  portable runtime module, `Utf8`, with a strict decoder, an encoder,
  validation, code-point counting and boundary-safe truncation, plus
  conversions between UTF-8 and Latin-1 (and DEC MCS for VAX/VMS). A
  code-point character type (`LONGCHAR`, 32 bits) stays a possible later
  step, to be taken only when a program needs it.

## 2. What the reports say

- **Oberon-2** (`Oberon2.pdf`, section 3): "The representation of
  (terminal) symbols in terms of characters is defined using the ASCII
  set." Section 6.1 makes `CHAR` "the characters of the extended ASCII set
  (0X .. 0FFX)", without saying what the upper half means. `CAP(x)` is "the
  corresponding capital letter", with no definition of "letter" past ASCII.
  A string is a sequence of characters, and the grammar puts no limit on
  which ones, so bytes `80X`..`0FFX` in a string literal or comment are
  within the report. Identifiers are ASCII letters and digits.
- **Oakwood Guidelines** (1995, section 5.2): `CHAR` is `0..0FFX`, with
  "00..7FX ASCII code, 80..0FFX ISO LATIN-1 CODE preferred, but code set
  not defined". Section 3.2.1 shows `LONGCHAR ⇒ CHAR` as an example of a
  separate type-inclusion hierarchy for a new family of types (explicitly
  "NOT a proposal for general implementation"), with `LONG` and `SHORT`
  converting within the family.
- **Oberon-07** (2016): `CHAR` is "the characters of a standard character
  set", without naming it.
- **Active Oberon**: the same ASCII wording as Oberon-2 for symbols, and
  `CHAR` as "the characters of the extended ASCII set (0X ..". A2, its
  system, keeps `CHAR` 8-bit and treats strings as UTF-8 by convention
  (from memory of A2's `UTF8Strings` module, not checked against a local
  source).
- **Component Pascal**: source is ISO 8859-1. `SHORTCHAR` is Latin-1
  (`0X..0FFX`), `CHAR` is "the characters of the Unicode character set
  (0X .. 0FFFFX)", that is UCS-2, with `CHAR >= SHORTCHAR`. A string
  constant whose characters are all in `0X..0FFX` is a `Shortstring`, any
  other a `String`. `CAP` works on Latin-1 letters.

poc's own Reference Guide already takes the report's position:
`doc/reference-guide.md:48` lists `CHAR` as "`0X`..`0FFX`; no character
set is implied".

## 3. What poc does today

### 3.1 The lexer

`src/front/Lexer.Mod` reads the source as an `ARRAY OF CHAR` and looks at
one byte at a time.

- **Letters are ASCII.** `IsLetter` (`Lexer.Mod:73`) is `a`..`z` and
  `A`..`Z`; `IsExtraIdentifierChar` (`:206`) adds `_` and `$`. A byte at or
  above `80X` that starts a token goes to `ScanSymbol`, which reports
  "invalid character". So `VAR é: INTEGER;` gives one error per byte of
  `é`:

  ```
  E.Mod:1:15: error: invalid character
  E.Mod:1:15: error: expected 'END'
  E.Mod:1:16: error: invalid character
  E.Mod:1:16: error: expected an identifier
  ```

- **Comments skip any byte** except the `(*`/`*)` pairs and `0X`
  (`SkipWhiteSpaceAndComments`, `:128`), so UTF-8 in comments is fine.
- **Strings copy their bytes verbatim** (`ScanString`, `:299`): a string
  ends at its closing quote or a line feed, and every byte between goes
  into `Token.text` unchanged. Oberon has no escape sequences, so there is
  nothing to decode.
- **Columns count bytes.** `Advance` (`:111`) adds one to the column for
  every byte that is not a line feed. After `(* ééé *)` on the same line,
  an error is reported three columns to the right of where an editor shows
  it. Tested with `MODULE E; VAR x: INTEGER; BEGIN (* ééé *) x := "ab"`:
  poc says column 46, where `x` is the 43rd character (and the 46th byte).
- **A BOM is three invalid characters.** A file that starts with EF BB BF
  (as some Windows editors write UTF-8) gets "invalid character" three
  times and then **crashes poc with "NIL pointer dereference" (exit 4)**.
  The crash is not about UTF-8: any three bytes the lexer rejects before
  `MODULE` do it (`###MODULE B; END B.` and `\x01\x02\x03MODULE ...` too),
  while one or two such bytes give ordinary errors. It is a parser
  error-recovery bug to fix on its own. **Fixed in poc 0.15.0** (bug 30,
  `4af2776`): such bytes now give ordinary errors and exit 1.
- **Latin-1 source also passes through**: a string literal written as the
  bytes E9 74 E9 (`été` in Latin-1) prints those three bytes. poc never
  checks that a source file is valid UTF-8, so it cannot tell the two
  apart.

### 3.2 Types, constants and the checker

- `CHAR` is one byte, unsigned. Every comparison of `CHAR` is unsigned on
  both back ends (`src/back/vax/VaxCodeGenerator.Mod:3987`: "the compares
  are unsigned, as for every CHAR"; tested on LLVM: `0C3X > "z"` is TRUE).
  Byte-wise comparison of UTF-8 therefore orders by code point:
  `"é" > "z"` is TRUE, as it should be.
- **A one-character string is a `CHAR` only if it is one byte.** `"é"` is
  two bytes, so `c := "é"` is "assignment is not type-compatible: a string
  constant to CHAR". That is correct under the bytes model; a non-ASCII
  character constant must be written as its bytes or its code point
  (section 7).
- `LEN` of a string constant is refused ("LEN requires an array argument:
  a string constant"), as voc does; `Strings.Length` counts bytes.
- **`CAP`** changes `a`..`z` only, on both back ends
  (`src/back/llvm/LLVMCodeGenerator.Mod:5026`,
  `VaxCodeGenerator.Mod:3987`). `CAP(0E9X)` is `0E9X`. That is the only
  safe choice when `CHAR` has no character set: applying Latin-1 rules to
  UTF-8 bytes would corrupt them (`CAP` of the continuation byte `0A9X`
  must not change it).
- **Exported string constants keep their bytes** in the `.sym` file: a
  module exporting `s* = "héllo €"` and `q* = 'say "é"'`, imported by
  another, prints both unchanged.

### 3.3 The back ends

- **LLVM**: `EmitEscapedByte` (`LLVMCodeGenerator.Mod:4100`) writes every
  byte outside 32..126 as `\XX`, so a string becomes, for example,
  `c"h\C3\A9llo \E2\82\AC\00"`. Exact bytes, whatever they are.
- **VAX/VMS**: `WriteBytes` (`VaxCodeGenerator.Mod:7113`) writes runs of
  printing ASCII as `.ASCII` and every other byte as `.BYTE`, and the
  object writer copies the same bytes. Also exact.

### 3.4 The runtime (`rtl/llvm`, with `rtl/vax` alike)

Everything is byte-oriented, which is right for passing UTF-8 through and
wrong only when a program wants characters:

- `Out.String`/`Out.Char`, `Console`, `Err`, `Files` and `Texts.Write`
  write bytes. `Out.Char(0E9X)` writes a lone E9, which is not valid UTF-8;
  the program has to write `0C3X, 0A9X` itself.
- `In.Char` reads one byte. `In.Line` "cut short if line cannot hold it
  all" (`In.Mod`, comment at `Line`) can stop in the middle of a
  character, leaving the rest for the next read.
- `COPY` truncates by bytes. `COPY("héllo", a)` with `a: ARRAY 3 OF CHAR`
  leaves `h`, `0C3X`, `0X`: a lone lead byte.
- `Strings` (`rtl/llvm/Strings.Mod`) indexes by bytes:
  `Strings.Delete(b, 0, 1)` on `"€uro"` leaves `82 AC u r o`, two stray
  continuation bytes. `Strings.Cap` (`:183`) changes `a`..`z` only, so
  `"naïve"` becomes `"NAïVE"`.
- `Texts.Scan` (`Texts.Mod:607`) ends a name at the first byte that is not
  an ASCII letter, digit, `_`, `.` or `/`; a quoted string takes any byte
  from `" "` up, so UTF-8 survives inside quotes.
- `In.Name` and `In.String` stop at blanks and quotes, which never occur
  inside a UTF-8 sequence, so they are safe.

### 3.5 The test programs

```oberon
MODULE U1; (* comment with UTF-8: héllo wörld € 𝄞 *)
  IMPORT Out, Strings;
  CONST s = "héllo €";  e = "é";
  VAR a: ARRAY 32 OF CHAR; c: CHAR; i: INTEGER;
BEGIN
  Out.String(s); Out.Ln;
  Out.Int(Strings.Length(s), 0); Out.Ln;
  a := "naïve 𝄞"; Out.String(a); Out.Ln;
  FOR i := 0 TO Strings.Length(a) - 1 DO Out.Int(ORD(a[i]), 4) END; Out.Ln;
  c := 0E9X; Out.Int(ORD(CAP(c)), 0); Out.Ln;
  c := 0C3X; IF c > "z" THEN Out.String("C3X > z") ELSE Out.String("C3X < z") END; Out.Ln;
  IF "é" > "z" THEN Out.String("str gt") ELSE Out.String("str lt") END; Out.Ln;
  Out.Char(0E2X); Out.Char(82X); Out.Char(0ACX); Out.Ln
END U1.
```

`poc -build U1.Mod && ./U1`:

```
héllo €
10
naïve 𝄞
 110  97 195 175 118 101  32 240 157 132 158
233
C3X > z
str gt
€
```

`"héllo €"` is 7 characters and 10 bytes; `Strings.Length` says 10.

```oberon
MODULE U3;
  IMPORT Out, Strings;
  VAR a: ARRAY 3 OF CHAR; b: ARRAY 16 OF CHAR;
BEGIN
  COPY("héllo", a); Out.String(a); Out.Char("|"); Out.Int(ORD(a[1]), 0); Out.Ln;
  b := "€uro"; Strings.Delete(b, 0, 1); Out.String(b); Out.Ln;
  b := "naïve"; Strings.Cap(b); Out.String(b); Out.Ln
END U3.
```

`./U3 | od -An -c`:

```
   h 303   |   1   9   5  \n 202 254   u   r   o  \n   N   A 303
 257   V   E  \n
```

### 3.6 voc's `ethUnicode`, compiled by poc

voc ships ETH Oberon System 3's `ethUnicode`
(`src/library/s3/ethUnicode.Mod`, 216 lines), which poc already accepts
(`doc/research/voc-module-inventory.md:337`). It converts between UTF-8 and
code points (`UTF8toUCS`, `UCStoUTF8`, and array versions for UCS-2 and
UCS-4). Compiled by poc, it decodes valid UTF-8 correctly, but **it does
not validate**:

```oberon
MODULE U2;
  IMPORT Out, U := ethUnicode;
  VAR s: ARRAY 64 OF CHAR; p, ucs, n: LONGINT; bad: ARRAY 8 OF CHAR;
BEGIN
  s := "héllo €𝄞"; p := 0; n := 0;
  WHILE (s[p] # 0X) & U.UTF8toUCS(s, p, ucs) DO Out.HexDigits(ucs, 1); Out.Char(" "); INC(n) END;
  Out.Ln; Out.String("code points: "); Out.Int(n, 0); Out.Ln;
  bad[0] := 0C0X; bad[1] := 0AFX; bad[2] := 0X;   (* overlong "/" *)
  p := 0; IF U.UTF8toUCS(bad, p, ucs) THEN Out.String("overlong C0 AF accepted as "); Out.HexDigits(ucs, 1) END; Out.Ln;
  bad[0] := 0E9X; bad[1] := "t"; bad[2] := 0X;     (* Latin-1 e-acute, not UTF-8 *)
  p := 0; IF U.UTF8toUCS(bad, p, ucs) THEN Out.String("Latin-1 E9 74 accepted as "); Out.HexDigits(ucs, 1) END; Out.Ln;
  p := 0; IF U.UCStoUTF8(1D11EH, s, p) THEN Out.String(s) END; Out.Ln
END U2.
```

```
68 E9 6C 6C 6F 20 20AC 1D11E 
code points: 8
overlong C0 AF accepted as 2F
Latin-1 E9 74 accepted as 9D00
𝄞
```

The overlong `C0 AF` is accepted as `/` (a classic way to slip a path
separator past a filter), and Latin-1 text decodes to a nonsense code
point instead of an error. Its `UpperCh` maps the Oberon System's own
character codes, not Latin-1 or Unicode. It shows what to borrow (the
procedure shapes) and what not (the missing checks).

## 4. What oo2c does

oo2c 2.2.2, the user's fork of OOC's last upstream line. All the Unicode
work in it is upstream's, by Michael van Acken in 2003-2004 (commits
`ebd59b9a`, `3640862d`, `f300bd41`, `25d5efd9`); the fork's own commits do
not touch encodings, and its `NEWS`, `README.md`, `AGENTS.md` and
`PLAN.md` say nothing about them. Paths below are relative to
`/usr/local/sw/src/tkb/oo2c`. The experiments were run with the installed
`oo2c -M <Module>`.

### 4.1 Three character types

| Type | Size | Range | Encoding (`src/OOC/SymbolTable/Predef.Mod:33-43`) |
|---|---|---|---|
| `CHAR` | 1 | `0X..0FFX` | "ISO Latin-1" |
| `LONGCHAR` | 2 | `0X..0FFFFX` | "UCS-2" (used as UTF-16 by the library) |
| `UCS4CHAR` | 4 | `0X..10FFFFX` | "UCS-4" |

- **Inclusion**: `UCS4CHAR ⊇ LONGCHAR ⊇ CHAR` (`src/OOC/TypeRules.Mod:281-301`),
  so `l := c` and `u := l` compile and `c := l` does not, as Oakwood's
  `LONGCHAR ⇒ CHAR` suggests. `LONG` widens one step, `SHORT` narrows one
  step **without a check** (`src/OOC/IR.Mod:6500-6542`):
  `SHORT(LONGCHAR 20ACX)` is `0ACX` (172), with only the C compiler's
  `-Woverflow` warning when the argument is constant. `CHR`, `LONGCHR` and
  `UCS4CHR` convert from integers, with constant range checks
  (`IR.Mod:6544-6575`; a FIXME at `:6571` admits an off-by-one in
  `UCS4CHR`'s bound).
- **Wide constants are written in hex only.** A quoted literal is always a
  string of `CHAR`, its source bytes taken as Latin-1
  (`lib/src/Object/Boxed.Mod:599-612`, `IR.Mod:1763-1775`). A `nnX`
  constant gets the narrowest of the three types that holds it
  (`IR.Mod:2025-2035`), and a `LONGCHAR` or `UCS4CHAR` *string* exists only
  as a constant concatenation, `"Price: " + 20ACX + "5"` (a 9-element
  `LONGCHAR` string; `IR.Mod:367-386`). `c := "é"` and `l := "é"` are both
  "Expression not compatible with variable type", since `"é"` is the two
  bytes C3 A9.
- **`CAP` is Latin-1** for `CHAR` and `LONGCHAR` alike, in C
  (`lib/src/__oo2c.h:142-144`): `a`..`z` and `0E0X`..`0FEX` except
  `0F7X`, less 32. `CAP(0E9X)` is `0C9X` (é → É), but
  `CAP(LONGCHR(3B1H))` leaves Greek alpha alone. Applied to UTF-8 bytes it
  corrupts text: the lead byte of every three-byte character (`0E0X` to
  `0EFX`, which includes `€` = E2 82 AC) becomes a different lead byte
  (E2 → C2). This follows from the macro; it was not run.
- `CHAR` is `unsigned char` in the C oo2c writes (`lib/src/__typemap.h:27-29`),
  so comparison is unsigned, as in poc: `"é" > "z"` is TRUE.

### 4.2 Source files: bytes, read as Latin-1

The scanner reads bytes (`src/OOC/Scanner/InputBuffer.Mod:26-30`, whose
comment says the buffer could become `LONGCHAR` "to permit processing of
Unicode input files", which was never done). Its behavior is poc's:

- Comments skip any byte (`Scanner.Mod:535`); UTF-8 in them is fine.
- A string takes every byte up to its closing quote except control
  characters (`Scanner.Mod:432-457`; a tab is "Illegal character 09X in
  string", which poc allows). `"héllo"` is the six bytes 68 C3 A9 6C 6C 6F,
  and `Out.String` prints it unchanged.
- Identifiers are ASCII (`Scanner.Mod:347-356`). `café` gives one error,
  ``Illegal symbol `�'``, quoting only the first byte of `é`, which leaves
  the message itself invalid UTF-8.
- Nothing about a BOM (not tested).

### 4.3 `STRING`: Latin-1 or UTF-16 inside

`STRING` is `Object.String` (`Predef.Mod:283-284`; v2 notes,
`doc/from-v1-to-v2/oo2c-v2.texi:330-359`), an immutable string of code
points with two representations (`lib/src/Object.Mod:71-127`): `String8`,
an `ARRAY OF CHAR` of Latin-1, and `String16`, an `ARRAY OF LONGCHAR` of
UTF-16 with surrogate pairs. Its `length` counts storage units, so a
character above `0FFFFX` counts 2 (`NewUCS4Char(1F600X).length` is 2);
`CharAt` and `NextChar` return `UCS4CHAR` and combine pairs
(`Object.Mod:850-928`). There is **no method to or from UTF-8**.

A UTF-8 string constant assigned to a `STRING` becomes a `String8` whose
bytes are taken as Latin-1 code points: `str := "héllo"` has length 6.
Printing it with `Out.Object` still looks right, because the bytes go back
out unchanged, so the error is invisible until something counts, indexes
or converts. Printing a `String16` with `Out.Object` writes
`[TextRider.WriteObject: String16 not implemented]`
(`lib/src/TextRider.Mod:1342-1374`).

### 4.4 Codecs: UTF-8 only in the XML library

- The general **`Codec`** framework (`lib/src/Codec.Mod`) is a good design
  on paper: codecs found by name (`Codec.Get("ISO-8859-1")`, once the
  codec's module has called `Register`), streaming `Decoder`/`Encoder`
  objects that keep state across chunks (lines 35-67, 157-353), and an
  `EncodingError` exception. But it has **no UTF-8 or UTF-16 codec**, now
  or in its history: `lib/src/Codec/` holds Ascii, Latin1, UTF32, UU,
  YEnc, Deflate, zlib and Twofish, and `UTF32.Mod` still refers to the
  `Object.String32` that `ebd59b9a` removed, so it does not compile and is
  not installed. Errors are an `ASSERT` (lines 44-46 say so): encoding
  U+20AC to Latin-1 inside `TRY ... CATCH Codec.EncodingError` **aborts the
  program** with "Assertion failed, code 100" (`lib/src/Codec/Latin1.Mod:73`).
- **`XML:UnicodeCodec:UTF8`** (`lib/src/XML/UnicodeCodec/UTF8.Mod`) is the
  only UTF-8 code. It converts a buffer of bytes to a buffer of `LONGCHAR`
  (UTF-16, splitting characters above `0FFFFX` into surrogates), stops
  near the end of either buffer so the caller loops, handles a BOM through
  its factory, and replaces invalid input with U+FFFD, counting it in
  `invalidChars`. It rejects overlongs, surrogates, U+FFFE, U+FFFF and
  values from 110000H, but still accepts the old five- and six-byte forms.
  It has a bug: `61 C3 62 FF` (a truncated two-byte sequence before `b`)
  decodes to `0061 FFFD FFFD`, **losing the `b`**, because `Invalid(2)`
  (`UTF8.Mod:113`) skips two bytes after a lead byte whose continuation is
  missing.
- **I/O is bytes.** `Out`, `TextRider` and `Channel` write `CHAR`s.
  `Out0.LString` and `Out0.UString` write `?` for anything above `0FFX`
  (`lib/src/Out0.c:17-31`), and `Log.LString` too, with the comment "In the
  future, this may be changed to UTF-8 output" (`lib/src/Log.Mod:75-80`).
  `BinaryRider` writes a `String16` as numbers, with "FIXME ... use UTF8
  codec" (`lib/src/BinaryRider.Mod:312`).
- `LongStrings` is `Strings` for `ARRAY OF LONGCHAR`; there is no
  `Ucs4Strings`. `CharClass` is ASCII-only.

### 4.5 What oo2c teaches

1. **The wide types cost a lot and were never finished.** Three character
   types, three string-constant types, inclusion rules, `LONG`/`SHORT`/
   `CHR` variants, a `LongStrings` module and two `STRING`
   representations, and still: no way to write `"€"` as a wide literal,
   no UTF-8 for source, for `STRING` or for the codec registry, and wide
   characters printed as `?`. Everything a program meets at its edges,
   files, terminals and arguments, is bytes, and that edge was left
   unconnected.
2. **16 bits was the wrong width.** `LONGCHAR` was designed as UCS-2, and
   when it had to carry all of Unicode (2003) it became UTF-16, a
   variable-width encoding with surrogates, so `length` and indexing count
   units, not characters. If poc ever adds a wide type, 32 bits is the only
   width that keeps one element per code point.
3. **A Latin-1 `CAP` corrupts UTF-8.** Giving `CHAR` a character set, as
   oo2c's `Predef.Mod` does, makes `CAP` and `String8` wrong for UTF-8
   bytes. poc's choice, `CHAR` with no character set and an ASCII-only
   `CAP`, is the one that is safe for UTF-8.
4. **Worth borrowing:** the decoder's U+FFFD-and-count error policy, BOM
   handling as an option of the reader, and the streaming
   decoder/encoder shape (state kept between chunks) for `Files` readers.
   **Not worth borrowing:** errors as `ASSERT`, the codec registry's
   need for an explicit `Register`, and a decoder that skips a fixed
   number of bytes after an error.

## 5. How other languages split the work

Two models cover nearly every language:

1. **Bytes plus a convention** ("UTF-8 everywhere"): the character type
   stays 8 bits, strings are byte arrays known to hold UTF-8, and a
   library decodes code points on demand. Go (`string` is bytes,
   `rune` = int32 a code point, `unicode/utf8`), Rust (`str` is
   guaranteed-valid UTF-8, indexed by byte, `char` a 32-bit scalar value),
   C on Unix (`char *` plus a UTF-8 locale), Active Oberon/A2, and Python's
   `bytes`. What it costs: indexing is by byte, and the program decides
   where to decode. What it saves: no new types, I/O passes bytes through,
   and nothing changes for ASCII programs.
2. **A wide character type**: Java and C# (`char` is UTF-16), Component
   Pascal (`CHAR` UCS-2), Windows (`wchar_t` UTF-16), oo2c's `LONGCHAR`
   (section 4). These were mostly designed when Unicode was still 16 bits
   (before Unicode 2.0, 1996). Since code points went up to 10FFFFH,
   UTF-16 is itself a variable-width encoding (surrogate pairs), so the
   wide type no longer gives one element per character, which was its
   whole point; only a 32-bit type does, at four times the memory. Every
   I/O call still has to convert, because files and terminals are UTF-8.

The trend since about 2005 is clearly toward the first model: Go and Rust
chose it from the start, Python 3 moved its source default to UTF-8, and
Java added compact (Latin-1) strings in Java 9 to undo some of UTF-16's
cost.

## 6. Constraints particular to poc

- **Two back ends and five Unix-likes plus VAX/VMS 5.5-2.** Anything in
  the language must be implemented twice (LLVM and MACRO-32/objects) and
  checked on atla, cymoril, artos, alerik, rackhir and the SIMH VAX. A
  runtime module written in plain Oberon is written once (as `Tasks` is)
  and costs far less.
- **VAX/VMS 5.5-2 has no UTF-8.** Its 8-bit character set is DEC's
  Multinational Character Set (MCS), which VT200-series and later
  terminals display. MCS was the basis of ISO 8859-1 and agrees with
  Latin-1 in most of the upper half, but not all positions (from general
  knowledge; to be checked against a VMS 5.x or VT220/VT320 manual before
  any table is written, as `AGENTS.md`, "VAX/VMS documentation", requires).
  UTF-8 text printed on a VMS terminal shows as two or three MCS symbols
  per character. So on VMS, UTF-8 is a format for data exchanged with
  other systems, and conversion to and from MCS is what a program needs to
  show text to a user. Nothing in the compiler can change that.
- **poc compiles itself on the VAX.** Its own source must stay in the
  character set every target can read; it is ASCII today, and it should
  stay ASCII.
- **Identifiers become external names.** A module's and its exported
  procedures' names go into LLVM symbol names, `.sym` files, file names
  (`M.Mod`, `M.sym`), the VMS linker's 31-character, upper-case names, and
  MACRO-32. Non-ASCII identifiers would need a mangling scheme on both
  back ends and a file-name policy on VMS's ODS-2 (which allows only
  `A-Z 0-9 $ - _`). The report also says identifiers are ASCII.
- **`-strict`.** Non-ASCII bytes in strings and comments are within the
  report (`CHAR` covers `0X..0FFX`), so `-strict` should keep accepting
  them. A BOM is not part of the language at all; skipping it is a
  property of reading the file, not an extension.
- **Size models.** `INTEGER` is 16 bits under `-O2`; `LONGINT` is 32 bits
  under `-O2` and 64 under `-OC`. A code point (up to 10FFFFH) fits in
  `LONGINT` under both, and in `SYSTEM.INT32`/`SYSTEM.CARD32` exactly.
- **Cost to programs that do not use it.** poc's rule is that a feature
  costs nothing for programs that do not use it. A runtime module is
  linked only when imported.

## 7. Recommendation

Adopt **model 1, UTF-8 by convention, with `CHAR` remaining an 8-bit
byte**, in four parts that can be done and released separately. Parts 1-3
change what poc accepts or reports only at the edges; part 4 is a new
runtime module. None changes the language, so none needs `-strict`.

### 7.1 Lexer: the source file

1. **Skip a UTF-8 BOM** (EF BB BF) at the very start of a source file,
   silently, also under `-strict`. Python, Go (which then rejects any
   later BOM), Rust and clang all do. On VAX/VMS the same code works,
   since it only compares bytes.
2. **Fix the crash** after three invalid characters before `MODULE`
   (section 3.1), whatever is done about UTF-8.
3. **Count columns in characters**, not bytes: in `Advance`, do not add to
   the column for a byte `80X`..`0BFX` (a UTF-8 continuation byte). This
   is one comparison, makes columns match what editors show (and what an
   LSP client gets with LSP 3.17's `utf-32` position encoding) and what
   `-trap-location` reports, and changes nothing for
   ASCII or for Latin-1 files that have no bytes in that range. A tab
   still counts as one column, as now.
4. **One clear error for a non-ASCII identifier.** When a byte `80X` or
   above starts or continues something that looks like an identifier,
   report once "non-ASCII character in identifier; identifiers are ASCII"
   for the whole sequence, instead of an "invalid character" per byte and
   the cascade after it. Keep identifiers ASCII (section 6).
5. **Optionally, warn about invalid UTF-8** in strings and comments, under
   a flag (`-check-utf8`?) or always as a warning. Not an error: the report
   allows any byte, and a Latin-1 or MCS source must still compile,
   especially on VMS. Low priority.

### 7.2 Character constants beyond ASCII

A `CHAR` cannot hold `é`, so nothing changes in the type rules. For
programs that want a code point as a constant there are two cheap options,
in order of preference:

- Write it as a number: `CONST eAcute = 0E9H;` (a code point in an
  integer), and encode it with `Utf8.Encode` (7.4) when needed.
- Or as the UTF-8 string `"é"`, which is already a valid string
  constant of two bytes.

Nothing needs to be added to the compiler for either.

### 7.3 Documentation

Say in the Reference Guide what is true now and stays true: `CHAR` is a
byte, strings are byte sequences, string literals keep the source's bytes
exactly, poc reads source as bytes (UTF-8 recommended, Latin-1 accepted,
a BOM skipped), identifiers are ASCII, `CAP` and `Strings.Cap` change
`a`..`z` only, and `COPY`, `Strings` and `In.Line` count bytes and may cut
a multi-byte character (use `Utf8.Truncate`). The User's Guide gets a
short "Text in UTF-8" section with an example checked by
`tools/guide-examples`.

### 7.4 A runtime module `Utf8`

One module in plain Oberon, the same source in `rtl/llvm` and `rtl/vax`,
using only `CHAR`, `LONGINT` and `SET`/`ORD`/`CHR` (no `SYSTEM`), so it
works under both size models and both back ends with no C. A sketch of the
interface (names to be decided with the user):

```oberon
DEFINITION Utf8;
  CONST
    maxCodePoint = 10FFFFH;
    replacement  = 0FFFDH;   (* U+FFFD, for invalid input *)
    maxBytes     = 4;        (* the longest encoding *)

  (* Decode the character at s[pos]: on success cp is its code point, pos
     moves past it and the result is TRUE. On an invalid or truncated
     sequence the result is FALSE, cp is replacement and pos moves past
     the maximal invalid prefix (one byte at least), as the Unicode
     Standard's "U+FFFD Substitution of Maximal Subparts" (chapter 3,
     section 3.9) says, so a loop always ends and reports each error
     once. Rejects overlong forms, surrogates (D800H..DFFFH), values
     above 10FFFFH and stray continuation bytes. Stops at 0X or LEN(s). *)
  PROCEDURE Decode(s-: ARRAY OF CHAR; VAR pos: LONGINT; VAR cp: LONGINT): BOOLEAN;

  (* Encode cp at s[pos] and move pos past it; FALSE, s unchanged, if cp
     is not a scalar value or does not fit (a 0X is written after it when
     there is room, so s stays a string). *)
  PROCEDURE Encode(cp: LONGINT; VAR s: ARRAY OF CHAR; VAR pos: LONGINT): BOOLEAN;

  PROCEDURE Size(cp: LONGINT): INTEGER;            (* 1..4, 0 if invalid *)
  PROCEDURE Valid(s-: ARRAY OF CHAR): BOOLEAN;     (* the whole string, to 0X *)
  PROCEDURE Length(s-: ARRAY OF CHAR): LONGINT;    (* code points, to 0X *)
  PROCEDURE IsContinuation(ch: CHAR): BOOLEAN;     (* 80X..0BFX *)
  (* The start of the character holding s[pos], at most 3 bytes back *)
  PROCEDURE Start(s-: ARRAY OF CHAR; pos: LONGINT): LONGINT;
  (* COPY that never splits a character *)
  PROCEDURE Copy(src-: ARRAY OF CHAR; VAR dst: ARRAY OF CHAR);
  (* Cut s at 0X or before an incomplete character at its end *)
  PROCEDURE Truncate(VAR s: ARRAY OF CHAR);

  (* Conversions, each with a count of characters it could not convert
     (replaced by "?" toward an 8-bit set, by U+FFFD toward UTF-8) *)
  PROCEDURE FromLatin1(src-: ARRAY OF CHAR; VAR dst: ARRAY OF CHAR; VAR lost: LONGINT);
  PROCEDURE ToLatin1(src-: ARRAY OF CHAR; VAR dst: ARRAY OF CHAR; VAR lost: LONGINT);
  PROCEDURE FromMCS(src-: ARRAY OF CHAR; VAR dst: ARRAY OF CHAR; VAR lost: LONGINT);
  PROCEDURE ToMCS(src-: ARRAY OF CHAR; VAR dst: ARRAY OF CHAR; VAR lost: LONGINT);
END Utf8.
```

Notes on the design:

- **Strict decoding is the point.** voc's `ethUnicode` (section 3.6) shows
  what happens without it. The checks are a few comparisons per character
  (the table in Unicode's section 3.9, "Well-Formed UTF-8 Byte
  Sequences"), and the decoder is about 60 lines of Oberon.
- **`LONGINT` for code points** keeps the module within `Oberon2.pdf`
  (`make check-strict` style), works under `-O2` (32 bits) and `-OC` (64)
  and on the VAX. `SYSTEM.CARD32` or a future `LONGCHAR` could replace it
  later without changing the encoding logic.
- **`x-` parameters** (poc's read-only parameters) avoid copying large
  strings for `Decode`/`Valid`/`Length`; they are a poc extension, so the
  module is poc-only, as `OutStr` and `InStr` already are.
- **Not in `Utf8`:** case mapping, normalization (NFC/NFD), collation,
  grapheme clusters and display width. Each needs Unicode's data tables
  (tens to hundreds of KiB), changes with every Unicode version, and is a
  separate decision. A program that needs them today can call ICU or
  `wcwidth` through `["C"]` on LLVM. If wanted later, a generated module
  (`UnicodeData`, like `tools/sdloberon` generates VMS modules) is the
  path.
- **I/O helpers**, small and optional: `Out.CodePoint(cp)` (or
  `Utf8.Write`), and an `In`/`Files` reader that reads one whole UTF-8
  character. Neither needs to change `Out.Char`, which must stay a byte.
- **Tests**: Markus Kuhn's "UTF-8 decoder capability and stress test"
  (`UTF-8-test.txt`) is the standard decoder test file; a fixture under
  `test/conformance` that decodes it and checks the count and position of
  every U+FFFD would cover the corner cases on every host, the VAX
  included.

### 7.5 What not to do now, and when to reconsider

- **Do not change `CHAR` to 16 or 32 bits.** It would break every program
  that uses `ARRAY OF CHAR` as bytes (files, C interfaces, `SYSTEM.BYTE`
  rules), the `-O2`/`-OC` layout rules, the VMS descriptors and the
  bootstrap with voc.
- **Do not add a UTF-16 type.** It would give the cost of a wide type
  (section 5) without its benefit.
- **Reconsider a 32-bit `LONGCHAR`** (Oakwood's `LONGCHAR ⇒ CHAR`) if
  programs show they need arrays of code points with literals and
  `ARRAY OF LONGCHAR` string constants, for example an editor or a
  text-shaping library. It would be a Phase-19-style candidate with its
  own survey: type rules, string constants of `LONGCHAR` (from UTF-8
  source), `.sym` format, both back ends, `Out`/`In` procedures, and
  conversion to and from `Utf8`. oo2c (section 4) is the design to study
  for that, and its experience is the reason to make it 32 bits, not 16.

## 8. Order of work, if accepted

1. **Done** (poc 0.15.0; bug 30, `4af2776`): fix the crash after three
   invalid bytes (a bug fix; `PLAN.md`, "Ongoing bug fixing").
2. Skip a BOM; count columns in characters; one error for a non-ASCII
   identifier (one commit, with conformance tests).
3. `Utf8` in `rtl/llvm` and `rtl/vax`, with the stress-test fixture and
   the Reference Guide's generated chapter (`tools/rtl-reference`).
4. The documentation of 7.3 and a User's Guide example.
5. `FromMCS`/`ToMCS` after the MCS table is checked against a VMS 5.x or
   VT220 manual.
