MODULE LineRunes;
(* An example: reads each line of sample.txt, turns it into runes, and
   turns the runes back into UTF-8. make check runs it in examples/ and
   compares its output with LineRunes.expected. *)

  IMPORT Files, Out, Utf8, Utf8Files;

  CONST
    maxLine = 256;   (* bytes in a line, with its 0X *)

  VAR
    file: Files.File;
    r: Files.Rider;
    line, back: ARRAY maxLine OF CHAR;
    runes: ARRAY maxLine OF Utf8.Rune;   (* never more runes than bytes *)
    n, k: LONGINT;
    whole: BOOLEAN;

BEGIN
  file := Files.Old("sample.txt");
  IF file = NIL THEN Out.String("no sample.txt"); Out.Ln; HALT(1) END;
  Files.Set(r, file, 0);
  WHILE Utf8Files.ReadLine(r, line, whole) DO
    Utf8.ToRunes(line, runes, n);   (* invalid bytes become Utf8.error *)
    Out.String(line); Out.String(": "); Out.Int(n, 0); Out.String(" runes");
    FOR k := 0 TO n - 1 DO Out.Char(" "); Out.HexDigits(runes[k], 1) END;
    IF ~whole THEN Out.String(", cut") END;
    Out.Ln;

    (* FALSE only for a rune that is not Utf8.ValidRune, or no room *)
    IF Utf8.FromRunes(runes, n, back) THEN Out.String("  back: ")
    ELSE Out.String("  back, not all of it: ")
    END;
    Out.String(back); Out.Ln
  END;
  Files.Close(file)
END LineRunes.
