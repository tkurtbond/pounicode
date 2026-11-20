MODULE InRuneTest;
(* Tests of Utf8Files.InRune, reading InRuneTest.input as standard input
   (make check gives it): valid runes of each size, invalid input, which
   leaves the byte that ends a maximal subpart unread, and a sequence the
   input's end cuts short. After the first Utf8.error, In.Char reads the
   byte InRune left. *)

  IMPORT In, Out, Utf8, Utf8Files, Escapes;

  VAR
    x: Utf8.Rune; ch: CHAR; first: BOOLEAN;

BEGIN
  first := TRUE;
  REPEAT
    Utf8Files.InRune(x);
    IF x = Utf8.none THEN Out.String("none"); Out.Ln
    ELSE
      Escapes.Hex(x, 4);
      IF x = 0AH THEN Out.Ln ELSE Out.Char(" ") END;
      IF (x = Utf8.error) & first THEN
        first := FALSE;
        In.Char(ch); Out.String("[In.Char "); Out.Char(ch); Out.String("] ")
      END
    END
  UNTIL x = Utf8.none
END InRuneTest.
