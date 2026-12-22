# pounicode's news

What changed in each release, newest first.

## 0.1.0 (2026-12-22)

The first release. pounicode is Unicode for Oberon-2 programs built
with poc, the Peaseblossom Oberon Compiler. As in Go and Plan 9, a
`Rune` holds one code point, and text is UTF-8 everywhere else. Its
tables are made from the Unicode 18.0.0 character database.

- `Utf8`: decoding, encoding, validating and counting runes, and
  converting between UTF-8 and arrays of runes.
- `Unicode`: a rune's category, script, East Asian width and
  properties, tests such as `IsLetter` and `IsSpace`, and simple case
  mapping and folding.
- `Utf8Strings`: full case mapping and folding ("ß" to "SS"), with
  rules for Turkish and Lithuanian; caseless comparison; searching,
  trimming, splitting into fields, inserting and deleting; and
  replacing invalid UTF-8.
- `Utf8Files`: runes and whole lines read and written through `Files`,
  `In`, `Out` and `Err`; byte order marks; and conversion to and from
  Latin-1 and UTF-16.

It works under both of poc's size models, `-O2` and `-OC`, and needs
nothing but poc 0.15.0 or later. It is tested with poc 0.21.0 on Linux,
FreeBSD, NetBSD and OpenBSD.
`make install` puts it in `~/.local/lib/poc`; a library works only
with the poc that built it, so install it again after upgrading poc.
Interfaces may still change.
