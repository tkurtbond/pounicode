# pounicode's news

What changed in each release, newest first.

## 0.1.0 (unreleased)

The first release. It is tested with poc 0.21.0, and a library works
only with the poc that built it. An interface may still change before
1.0.0, and this file will say when one does.

Unicode for Oberon-2 programs, from the Unicode 18.0.0 character
database, under both size models, `-O2` and `-OC`:

- `Utf8`: runes, and encoding and decoding UTF-8.
- `Unicode`: character properties and simple case mapping.
- `Utf8Strings`: full case mapping and folding, caseless comparison,
  searching, trimming, fields, positions, and repairing invalid UTF-8.
- `Utf8Files`: runes on `Files` riders, `In`, `Out` and `Err`, byte
  order marks, and conversions from and to Latin-1 and UTF-16.
