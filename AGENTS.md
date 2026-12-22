# AGENTS.md

Notes for agents (and people) working in this repository.

## What this is

pounicode is a library of Oberon-2 modules that lets programs built
with the Peaseblossom Oberon Compiler (`poc`) work with Unicode text.
Its model is Go's and Plan 9's: a `Rune` holds one code point, and text
is UTF-8 everywhere else (in `ARRAY OF CHAR`, in files, on terminals).

The design is `docs/developer/unicode-library.md`. Read it before
writing code. Its section 5 gives the four modules, section 7 the
testing, and section 9 the user's decisions. The plan, phase by phase,
is `PLAN.md`; each phase's state is recorded there.

Do not settle an open design question silently. Raise it with the user,
then record the decision in the design's section 9.

`docs/developer/adding-utf8-reading-to-poc.md` is an earlier report on
how poc itself reads UTF-8 source. It is background, not part of the
plan.

## The compiler

- **Use the installed `poc`**: `/usr/bin/poc`, version 0.14.0 (a410135)
  as of 2026-11-19. Its libraries are in `/usr/lib/poc`. Check what the
  compiler accepts by running it, not by reading its source.
- **Peaseblossom's checkout is reference only.** Read its
  `doc/users-guide.md`, `doc/developer/language-extensions.md`, its
  runtime (`rtl/`) and its `AGENTS.md` for conventions, but never
  modify, build or commit anything there. A poc bug found here is
  reported to the user, who records it in Peaseblossom's `PLAN.md`.
- **Target:** LLVM only, `x86_64-redhat-linux-gnu` by default. Nothing
  on the VAX needs Unicode (design §4.3), so there is no VAX build.
- **Size models:** under `-O2`, the default, `INTEGER` and `LONGINT` are
  16 and 32 bits; under `-OC` they are 32 and 64. Every module must
  compile and pass its tests under both.
- **Building:** `poc -library pounicode <files>`. A library records the
  poc that built it, and another poc refuses it: rebuild and reinstall
  after upgrading poc.

## Language rules

- **`Utf8.Rune` is `SYSTEM.INT32`**, 4 bytes under both size models.
  Clients use it without importing `SYSTEM`. An `INTEGER` assigns to a
  `Rune` under both models, but a `LONGINT` does not under `-OC`, and
  `SHORT` is no portable fix: under `-O2` it makes a 16-bit `INTEGER`,
  silently truncating. Compute code points in `Rune` (or `INTEGER`)
  variables, not `LONGINT`.
- **Functions cannot return records or arrays** in poc; they come back
  through a `VAR` parameter.
- **The extensions used:** structured constants (`T{...}`) for the
  generated tables, read-only parameters (`s-: ARRAY OF CHAR`), `ASSERT`,
  and `SYSTEM.INT32`. The library is poc-only (design §9) and cannot be
  `-strict` clean.
- **Module names** must not collide with poc's runtime modules. Oberon
  has one global module namespace.
- **Strings:** output appends at the first `0X`, as `OutStr` does, and
  procedures report success as a `BOOLEAN` result, not a global `Done`.

## Generated tables

- `src/Unicode.Mod` and `src/Utf8Strings.Mod` are written by
  `tools/unicode-tables.py`, each from a hand-written template,
  `tools/<Module>.Mod.in`, and the UCD in
  `/usr/share/unicode/ucd` (Fedora's `unicode-ucd` package, 18.0.0 as
  of 2026-11-19). The generator replaces the template's `(*@CONSTANTS@*)`,
  `(*@TYPES@*)` and `(*@TABLES@*)` markers. The output is checked in;
  never edit it by hand. Change the template or the generator and run
  `make tables`. The template's `MODULE` line selects which tables the
  generator writes. (The tables cannot be a module of their own: Oberon
  cannot re-export constants such as `Unicode.Latin`.)
- The tests' expected outputs for whole-UCD checks are written by a
  separate script that reads the UCD files itself and does not share
  code with the table generator: `tools/unicode-expected.py` for
  `UnicodeTest`, `tools/full-case-expected.py` for `FullCaseTest`.
  `make data` regenerates them.
- **Use the UCD files, not Python's `unicodedata`**, which is an older
  Unicode version on this machine (16.0.0).
- Run Python with `python3 -I`.

## Style

Match Peaseblossom's `rtl/` sources:

- a two-space indent;
- full-word names;
- exported names as in the design;
- a comment at the head of each module saying what it is for and
  listing its `ASSERT` numbers;
- comments that explain why, not what the next line does.

Documentation is Markdown in `docs/` (design notes and reports in
`docs/developer/`), terse.

## Building and testing

- `make` builds the library under both size models in `build/`.
- `make check` builds each test program in `test/` on the library,
  under both models, and compares its output with
  `test/<Test>.expected` and its standard error with
  `test/<Test>.errors` (empty when there is no such file). The makefile unexports `POC_LIBRARY_PATH`, so
  an installed `pounicode` is never tested in place of this checkout.
  A test is `test/<Name>Test.Mod`; other modules in `test/`, such as
  `Escapes` (strings written in ASCII), are shared by the tests.
- `examples/` holds example programs for users. `make check` builds
  each, runs it in `examples/` (where its input files are), and
  compares its output with `examples/<Example>.expected`. Keep them
  short, and change the README when they change.
- `make install` and `make uninstall` handle `POCLIBDIR` (default
  `$(PREFIX)/lib/poc`, with `PREFIX` default `~/.local`).
- Report test results as they are. If something was not run, say so.

## Temporary files

Put scratch work in a directory of its own outside the repository, on
disk rather than a RAM-backed `/tmp`, and delete it before the work
ends. Never leave scratch files in the repository.

## Git

- Work on `main` until the user says otherwise.
- Commit at the end of each phase of `PLAN.md`, once its tests pass;
  otherwise commit only when the user asks. End commit messages with:

  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  ```

## Making a release

A release is a signed tag, `vx.y.z`, and a GitHub release with the
source tarball, `pounicode-x.y.z.tar.gz` (HEAD's tracked files and
`COMMIT`), `SHA256SUMS` (its SHA-256 sum) and `SHA256SUMS.asc` (that file
signed with gpg by the user). The version is `VERSION` in the `GNUmakefile`;
`NEWS.md` has a section for each release, `## x.y.z (yyyy-mm-dd)`,
newest first. `dist.mk` has the targets. To release:

1. Write its section in `NEWS.md`, headed `(unreleased)` until the day it
   is released, which `make dist` refuses; then `make set-version
   NEW=x.y.z` sets `VERSION` and gives the section the version and date.
2. `make check` here and on the BSD hosts.
3. Commit ("pounicode x.y.z") and push, when the user agrees.
4. `make distcheck`: it makes the tarball and tests it unpacked. The
   same commit gives the same tarball.
5. The user signs: `GPG_TTY=$(tty) make dist-sign`, then `git tag -s
   vx.y.z -m "pounicode x.y.z"` and `git push origin vx.y.z`.
6. Publish, when the user agrees: `gh release create vx.y.z
   build/dist/{pounicode-x.y.z.tar.gz,SHA256SUMS,SHA256SUMS.asc} --title
   "pounicode x.y.z" --notes-file <notes>`, the notes being `NEWS.md`'s
   section and how to verify (README.md's "Releases").
