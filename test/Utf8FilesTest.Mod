MODULE Utf8FilesTest;
(* Tests of Utf8Files. The files are written in the current directory,
   build/<model>/ under make check, and deleted at the end. Strings are
   written as test/Escapes.Mod has them. The expected output was
   checked by hand, and the conversions against CPython's latin-1 and
   utf-16-le codecs. ErrRune's output, on standard error, is compared
   with Utf8FilesTest.errors. *)

  IMPORT SYSTEM, Files, Out, Err, Utf8, Utf8Files, Escapes;

  CONST
    name = "Utf8FilesTest.tmp";

  TYPE
    Text = ARRAY 64 OF CHAR;

  VAR
    file: Files.File;

  (* A new file holding t's bytes, and a rider at its start *)
  PROCEDURE Fill(t: ARRAY OF CHAR; VAR r: Files.Rider);
    VAR s: Text; i: LONGINT;
  BEGIN
    Escapes.Make(t, s);
    file := Files.New(name);
    Files.Set(r, file, 0);
    i := 0;
    WHILE s[i] # 0X DO Files.Write(r, s[i]); INC(i) END;
    Files.Set(r, file, 0)
  END Fill;

  PROCEDURE ShowRune(x: Utf8.Rune);
  BEGIN
    IF x = Utf8.none THEN Out.String("none") ELSE Escapes.Hex(x, 4) END
  END ShowRune;

  (* Each rune of the file, with its position *)
  PROCEDURE ReadAll(VAR r: Files.Rider);
    VAR x: Utf8.Rune;
  BEGIN
    REPEAT
      Out.Char(" "); Out.Int(Files.Pos(r), 0); Out.Char(":");
      Utf8Files.ReadRune(r, x); ShowRune(x)
    UNTIL x = Utf8.none;
    Out.String(" eof "); Escapes.Bool(r.eof); Out.Ln
  END ReadAll;

  PROCEDURE Read(t: ARRAY OF CHAR);
    VAR r: Files.Rider;
  BEGIN
    Fill(t, r); Out.String("read "); Out.String(t); Out.Ln; ReadAll(r)
  END Read;

  PROCEDURE Riders;
    VAR r: Files.Rider; x: Utf8.Rune; k: INTEGER;
  BEGIN
    file := Files.New(name);
    Files.Set(r, file, 0);
    Utf8Files.WriteRune(r, 61H);
    Utf8Files.WriteRune(r, 0E9H);
    Utf8Files.WriteRune(r, 4E16H);
    Utf8Files.WriteRune(r, 1F600H);
    Utf8Files.WriteRune(r, 0D800H);
    Utf8Files.WriteRune(r, 110000H);
    Utf8Files.WriteRune(r, Utf8.none);
    Files.Write(r, 0FFX); Files.Write(r, 0E2X); Files.Write(r, 82X);
    Files.Write(r, "x"); Files.Write(r, 0F0X); Files.Write(r, 9FX); Files.Write(r, 98X);
    Out.String("written "); Out.Int(Files.Length(file), 0); Out.Ln;

    Files.Set(r, file, 0); ReadAll(r);

    Out.String("unread"); Out.Ln;
    Files.Set(r, file, Files.Length(file));
    FOR k := 0 TO 12 DO Utf8Files.UnreadRune(r); Out.Char(" "); Out.Int(Files.Pos(r), 0) END;
    Out.Ln;

    Files.Set(r, file, 3);
    Utf8Files.ReadRune(r, x); Out.String("read again "); ShowRune(x);
    Utf8Files.UnreadRune(r); Out.Char(" "); Out.Int(Files.Pos(r), 0);
    Utf8Files.ReadRune(r, x); Out.Char(" "); ShowRune(x); Out.Char(" "); Out.Int(Files.Pos(r), 0);
    Out.Ln;
    Files.Set(r, file, 7);
    Out.String("from inside a rune");
    Utf8Files.ReadRune(r, x); Out.Char(" "); ShowRune(x); Out.Char(" "); Out.Int(Files.Pos(r), 0);
    Out.Ln;

    Read("{E0}{80}A");
    Read("{E0}{A0}");
    Read("{F4}{90}{80}{80}");
    Read("{ED}{9F}{BF}{ED}{A0}{80}");
    Read("{C2}");
    Read("");

    (* a 0X is a rune, not the end *)
    file := Files.New(name);
    Files.Set(r, file, 0);
    Files.Write(r, 0X); Utf8Files.WriteRune(r, Utf8.maxRune);
    Out.String("read {00}<10FFFF>"); Out.Ln;
    Files.Set(r, file, 0); ReadAll(r)
  END Riders;

  (* Each line ReadLine gives for t, into line *)
  PROCEDURE ReadLines(t: ARRAY OF CHAR; VAR line: ARRAY OF CHAR);
    VAR r: Files.Rider; whole: BOOLEAN;
  BEGIN
    Fill(t, r);
    Out.String("lines "); Out.Int(LEN(line), 0); Out.Char(" "); Out.String(t); Out.Ln;
    WHILE Utf8Files.ReadLine(r, line, whole) DO
      Out.Char(" "); Escapes.Show(line);
      IF ~whole THEN Out.String(" cut") END
    END;
    Out.String(" end "); Escapes.Show(line); Out.Char(" "); Escapes.Bool(whole); Out.Ln
  END ReadLines;

  PROCEDURE Lines;
    VAR line: Text; short: ARRAY 5 OF CHAR; r: Files.Rider; whole: BOOLEAN;
  BEGIN
    (* a 0X is kept, and ends the line as a string *)
    file := Files.New(name);
    Files.Set(r, file, 0);
    Files.Write(r, "a"); Files.Write(r, 0X); Files.Write(r, "b"); Files.Write(r, 0AX);
    Files.Write(r, "c");
    Files.Set(r, file, 0);
    Out.String("lines a{00}b{0A}c"); Out.Ln;
    IF Utf8Files.ReadLine(r, line, whole) THEN
      Out.Char(" "); Escapes.Show(line); Out.String(" then "); Out.Char(line[2])
    END;
    WHILE Utf8Files.ReadLine(r, line, whole) DO Out.Char(" "); Escapes.Show(line) END;
    Out.Ln;

    ReadLines("", line);
    ReadLines("ab{0A}{0A}c", line);
    ReadLines("ab{0A}", line);
    ReadLines("a{0D}{0A}b{0D}c{0D}", line);
    ReadLines("{0D}{0A}{0D}", line);
    ReadLines("caf<00E9>{E2}{82}{0A}<1F600>", line);
    ReadLines("abcdefgh{0A}", short);
    ReadLines("abcdefghi", short);
    ReadLines("abc<4E16>x", short);
    ReadLines("ab<1F600><1F600>", short);
    ReadLines("abcd{0D}{0A}e", short);
    ReadLines("abcd{0D}x", short);
    ReadLines("abc{E2}{82}x", short);
    ReadLines("abc{F0}{9F}{98}", short)
  END Lines;

  PROCEDURE Bom(t: ARRAY OF CHAR);
    VAR r: Files.Rider; x: Utf8.Rune;
  BEGIN
    Fill(t, r);
    Out.String("bom "); Out.String(t); Out.Char(" "); Escapes.Bool(Utf8Files.SkipBom(r));
    Out.Char(" "); Out.Int(Files.Pos(r), 0); Out.Char(" ");
    Utf8Files.ReadRune(r, x); ShowRune(x); Out.Ln
  END Bom;

  PROCEDURE Boms;
  BEGIN
    Bom("{EF}{BB}{BF}h");
    Bom("{EF}{BB}{BF}");
    Bom("hi");
    Bom("{EF}{BB}");
    Bom("")
  END Boms;

  PROCEDURE Output;
  BEGIN
    Out.String("out [");
    Utf8Files.OutRune(41H); Utf8Files.OutRune(0E9H); Utf8Files.OutRune(4E16H);
    Utf8Files.OutRune(1F600H); Utf8Files.OutRune(-5);
    Out.String("]"); Out.Ln;
    Err.String("err [");
    Utf8Files.ErrRune(41H); Utf8Files.ErrRune(0E9H); Utf8Files.ErrRune(4E16H);
    Utf8Files.ErrRune(1F600H); Utf8Files.ErrRune(-5); Utf8Files.ErrRune(0D800H);
    Err.String("]"); Err.Ln
  END Output;

  PROCEDURE FromLatin1(t: ARRAY OF CHAR; VAR d: ARRAY OF CHAR);
    VAR s: Text; ok: BOOLEAN;
  BEGIN
    Escapes.Make(t, s); ok := Utf8Files.Latin1ToUtf8(s, d);
    Out.String("from latin-1 "); Escapes.Show(s); Out.String(" -> "); Escapes.Show(d);
    Out.Char(" "); Escapes.Bool(ok); Out.Char(" "); Out.Int(Utf8Files.Latin1ToUtf8Length(s), 0);
    Out.Ln
  END FromLatin1;

  PROCEDURE ToLatin1(t: ARRAY OF CHAR; VAR d: ARRAY OF CHAR);
    VAR s: Text; ok: BOOLEAN; lost: LONGINT;
  BEGIN
    Escapes.Make(t, s); ok := Utf8Files.Utf8ToLatin1(s, d, lost);
    Out.String("to latin-1 "); Escapes.Show(s); Out.String(" -> "); Escapes.Show(d);
    Out.Char(" "); Escapes.Bool(ok); Out.String(" lost "); Out.Int(lost, 0); Out.Ln
  END ToLatin1;

  PROCEDURE ShowUnits(u: ARRAY OF Utf8Files.Unit; n: LONGINT);
    VAR k: LONGINT;
  BEGIN
    FOR k := 0 TO n - 1 DO Out.Char(" "); Escapes.Hex(SYSTEM.VAL(LONGINT, u[k]), 4) END
  END ShowUnits;

  PROCEDURE ToUtf16(t: ARRAY OF CHAR; VAR u: ARRAY OF Utf8Files.Unit);
    VAR s: Text; ok: BOOLEAN; n, lost: LONGINT;
  BEGIN
    Escapes.Make(t, s); ok := Utf8Files.Utf8ToUtf16(s, u, n, lost);
    Out.String("to utf-16 "); Escapes.Show(s); Out.String(" ->"); ShowUnits(u, n);
    Out.Char(" "); Escapes.Bool(ok); Out.String(" n "); Out.Int(n, 0);
    Out.String(" lost "); Out.Int(lost, 0);
    Out.String(" length "); Out.Int(Utf8Files.Utf8ToUtf16Length(s), 0);
    Out.String(" end "); Escapes.Bool(u[n] = 0); Out.Ln
  END ToUtf16;

  PROCEDURE FromUtf16(u-: ARRAY OF Utf8Files.Unit; n: LONGINT; VAR d: ARRAY OF CHAR);
    VAR ok: BOOLEAN; lost: LONGINT;
  BEGIN
    ok := Utf8Files.Utf16ToUtf8(u, n, d, lost);
    Out.String("from utf-16"); ShowUnits(u, n); Out.String(" -> "); Escapes.Show(d);
    Out.Char(" "); Escapes.Bool(ok); Out.String(" lost "); Out.Int(lost, 0);
    Out.String(" length "); Out.Int(Utf8Files.Utf16ToUtf8Length(u, n), 0); Out.Ln
  END FromUtf16;

  PROCEDURE Conversions;
    TYPE Units = ARRAY 7 OF Utf8Files.Unit;
    CONST
      pairs = Units{68H, 0D83DH, 0DE00H, 0DC00H, 0D800H, 69H, 0D800H};
      zero = Units{41H, 0, 42H, 0, 0, 0, 0};
    VAR d: Text; small: ARRAY 4 OF CHAR; u: ARRAY 16 OF Utf8Files.Unit;
      four: ARRAY 4 OF Utf8Files.Unit; units: Units;
  BEGIN
    FromLatin1("caf{E9} {FF}{A0}{01}", d);
    FromLatin1("", d);
    FromLatin1("{E9}{E9}", small);
    ToLatin1("caf<00E9> <4E16>{FF}<00FF>", d);
    ToLatin1("{E2}{82}x", d);
    ToLatin1("abcd", small);
    ToUtf16("a<00E9><4E16><1F600>{FF}<FFFF><10FFFF>", u);
    ToUtf16("", u);
    ToUtf16("a<00E9><4E16><1F600>", four);
    ToUtf16("a<1F600>", four);
    units := pairs; FromUtf16(units, 7, d);
    FromUtf16(units, 2, d);
    FromUtf16(units, 0, d);
    units := zero; FromUtf16(units, 3, d);
    units := pairs; FromUtf16(units, 3, small)
  END Conversions;

  PROCEDURE Cleanup;
    VAR res: INTEGER;
  BEGIN
    Files.Delete(name, res)
  END Cleanup;

BEGIN
  Riders;
  Lines;
  Boms;
  Output;
  Conversions;
  Cleanup
END Utf8FilesTest.
