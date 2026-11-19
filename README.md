# pounicode

Unicode for Oberon-2 programs built with the Peaseblossom Oberon
Compiler (`poc`). As in Go and Plan 9, a `Utf8.Rune` holds one code
point and text is UTF-8 everywhere else.

- `Utf8`: runes, and encoding and decoding UTF-8.
- `Unicode`: character properties and simple case mapping (planned).
- `Utf8Strings`: string operations on UTF-8 (planned).
- `Utf8Files`: runes on `Files` riders and `Out` (planned).

The design is [docs/developer/unicode-library.md](docs/developer/unicode-library.md),
and [PLAN.md](PLAN.md) says how far the work has got.

## Building

    make            # build the library under -O2 and -OC in build/
    make check      # run the tests under both
    make install    # install in ~/.local/lib/poc (POCLIBDIR)

A program then builds with `poc -library-path ~/.local/lib/poc ...`.

pounicode is under the BSD 3-Clause license; see [LICENSE](LICENSE).
