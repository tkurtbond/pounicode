MODULE FullCaseTest;
(* Tests of Utf8Strings' context-free full mappings over every code
   point: UpperRunes, LowerRunes, TitleRunes and FoldRunes. The expected
   output is written by tools/full-case-expected.py from the UCD (make
   data), apart from the generator: each rune whose mapping is not
   itself, with the runes of each mapping that is not, then that runes
   outside 0..10FFFF map to themselves. *)

  IMPORT Utf8, Utf8Strings, Out, Escapes;

  TYPE
    Mapping = PROCEDURE (r: Utf8.Rune; VAR m: ARRAY OF Utf8.Rune): INTEGER;
    Runes = ARRAY Utf8Strings.longestMapping OF Utf8.Rune;

  VAR
    mappings: ARRAY 4 OF Mapping;

  (* Whether r maps to itself alone *)
  PROCEDURE Same(n: INTEGER; m: Runes; r: Utf8.Rune): BOOLEAN;
  BEGIN
    RETURN (n = 1) & (m[0] = r)
  END Same;

  PROCEDURE Field(name: CHAR; n: INTEGER; m: Runes);
    VAR k: INTEGER;
  BEGIN
    Out.Char(" "); Out.Char(name); Out.Char(":");
    FOR k := 0 TO n - 1 DO
      IF k > 0 THEN Out.Char("+") END;
      IF m[k] >= 0 THEN Escapes.Hex(m[k], 4) ELSE Out.Int(m[k], 0) END
    END
  END Field;

  (* Shows r's mappings that are not r alone, after the rune in hex; or,
     for a rune outside 0..10FFFF, its value in decimal, then "same" if
     every mapping gives it back alone *)
  PROCEDURE Show(r: Utf8.Rune; outside: BOOLEAN);
    VAR names: ARRAY 5 OF CHAR; m: ARRAY 4 OF Runes; n: ARRAY 4 OF INTEGER;
      kind: INTEGER; differs: BOOLEAN;
  BEGIN
    names := "ultf"; differs := FALSE;
    FOR kind := 0 TO 3 DO
      n[kind] := mappings[kind](r, m[kind]);
      IF ~Same(n[kind], m[kind], r) THEN differs := TRUE END
    END;
    IF outside THEN
      Out.String("outside "); Out.Int(r, 0);
      IF ~differs THEN Out.String(" same") END
    ELSIF differs THEN
      Escapes.Hex(r, 4)
    END;
    IF differs OR outside THEN
      FOR kind := 0 TO 3 DO
        IF ~Same(n[kind], m[kind], r) THEN Field(names[kind], n[kind], m[kind]) END
      END;
      Out.Ln
    END
  END Show;

  PROCEDURE Run;
    VAR r: Utf8.Rune;
  BEGIN
    Out.String("full"); Out.Ln;
    FOR r := 0 TO Utf8.maxRune DO Show(r, FALSE) END;
    Show(-1, TRUE); Show(Utf8.maxRune + 1, TRUE); Show(7FFFFFFFH, TRUE)
  END Run;

BEGIN
  mappings[0] := Utf8Strings.UpperRunes;
  mappings[1] := Utf8Strings.LowerRunes;
  mappings[2] := Utf8Strings.TitleRunes;
  mappings[3] := Utf8Strings.FoldRunes;
  Run
END FullCaseTest.
