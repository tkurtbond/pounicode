# pounicode

This software is developed with the aid of AI.

Unicode for Oberon-2 programs built with the Peaseblossom Oberon
Compiler (`poc`). As in Go and Plan 9, a `Utf8.Rune` holds one code
point and text is UTF-8 everywhere else.

- `Utf8`: runes, and encoding and decoding UTF-8.
- `Unicode`: character properties (category, script, width, the
  `PropList` properties) and simple case mapping, from the Unicode
  18.0.0 character database.
- `Utf8Strings`: full case mapping and folding, with a language
  parameter (`Unicode.noLanguage`, Turkish, Lithuanian), a rune's full
  mapping with no context (as Haskell's `Data.Text` does), caseless
  comparison, searching, trimming, fields, positions, and repairing
  invalid UTF-8.
- `Utf8Files`: runes on `Files` riders, `In`, `Out` and `Err`, byte order
  marks, and conversions between UTF-8 and Latin-1 or UTF-16.

The design is [docs/developer/unicode-library.md](docs/developer/unicode-library.md),
and [PLAN.md](PLAN.md) says how far the work has got.

## Building

pounicode needs poc 0.15.0 or later, for `In.Peek`.

    make            # build the library under -O2 and -OC in build/
    make check      # run the tests and examples under both
    make install    # install in ~/.local/lib/poc (POCLIBDIR)

A program then builds with `poc -library-path ~/.local/lib/poc ...`.
`make uninstall` removes the library again.

## Example

    MODULE Shout;
      IMPORT Out, Utf8, Unicode, Utf8Strings, Utf8Files;
      VAR s, d: ARRAY 64 OF CHAR; i: LONGINT; r: Utf8.Rune; ok: BOOLEAN;
    BEGIN
      s := "Grüße aus Köln, Σίσυφος";
      ok := Utf8Strings.ToUpper(s, d, Unicode.noLanguage);
      Out.String(d); Out.Ln;
      Out.Int(Utf8.Count(s), 0); Out.String(" runes, ");
      Out.Int(Utf8Strings.UpperLength(s, Unicode.noLanguage), 0);
      Out.String(" bytes in upper case"); Out.Ln;
      i := 0;
      WHILE s[i] # 0X DO
        ok := Utf8.Decode(s, i, r);
        IF Unicode.IsUpper(r) THEN Utf8Files.OutRune(r) END
      END;
      Out.Ln;
      IF Utf8Strings.EqualFold("STRASSE", "straße", Unicode.noLanguage) THEN
        Out.String("equal")
      END;
      Out.Ln
    END Shout.

prints

    GRÜSSE AUS KÖLN, ΣΊΣΥΦΟΣ
    23 runes, 33 bytes in upper case
    GKΣ
    equal

under either size model. A destination too small for the result is
filled with what fits and the call returns `FALSE`; each such procedure
has a `...Length` companion giving the size needed.

Reading a file a line at a time, each line as runes and back:

    WHILE Utf8Files.ReadLine(r, line, whole) DO
      Utf8.ToRunes(line, runes, n);       (* invalid bytes become U+FFFD *)
      ...
      ok := Utf8.FromRunes(runes, n, back)
    END

`ReadLine` drops the line end (LF or CR LF), and cuts a line too long
for `line` where a rune ends, setting `whole` to `FALSE`. The whole
program is [examples/LineRunes.Mod](examples/LineRunes.Mod);
`make check` runs each example in `examples/` along with the tests.

## Releases

[NEWS.md](NEWS.md) says what is in each release. Each on GitHub has the
source, `pounicode-x.y.z.tar.gz`, its SHA-256 sum in `SHA256SUMS`, and
`SHA256SUMS.asc`, that file signed with gpg by T. Kurt Bond's key,
`2A83 B710 14EF CA1C 8F30  FB40 E4C8 24CF 66BC 045C`. To check a
download:

    gpg --verify SHA256SUMS.asc SHA256SUMS
    sha256sum -c SHA256SUMS                  # Linux, FreeBSD
    cksum -a sha256 -c SHA256SUMS            # NetBSD (silent if it matches)
    sha256 -C SHA256SUMS pounicode-x.y.z.tar.gz      # OpenBSD

The release's tag, `vx.y.z`, is signed with the same key.

## License

pounicode is under the BSD 3-Clause license; see [LICENSE](LICENSE).
