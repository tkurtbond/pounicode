MODULE Escapes;
(* Strings written in ASCII, for the tests: <XXXX> is the rune U+XXXX
   and {XX} the byte XX, in what Make reads and in what Show writes. *)

  IMPORT Utf8, Out;

  PROCEDURE Hex*(x: LONGINT; width: INTEGER);
    VAR digits: ARRAY 9 OF CHAR; n, d: INTEGER;
  BEGIN
    n := 0;
    REPEAT
      d := SHORT(x MOD 16);
      IF d < 10 THEN digits[n] := CHR(ORD("0") + d) ELSE digits[n] := CHR(ORD("A") + d - 10) END;
      x := x DIV 16; INC(n)
    UNTIL (x = 0) & (n >= width);
    WHILE n > 0 DO DEC(n); Out.Char(digits[n]) END
  END Hex;

  PROCEDURE Bool*(b: BOOLEAN);
  BEGIN
    IF b THEN Out.String("TRUE") ELSE Out.String("FALSE") END
  END Bool;

  PROCEDURE Digit(ch: CHAR): INTEGER;
  BEGIN
    IF ch <= "9" THEN RETURN ORD(ch) - ORD("0") ELSE RETURN ORD(ch) - ORD("A") + 10 END
  END Digit;

  (* t with its escapes decoded into s *)
  PROCEDURE Make*(t: ARRAY OF CHAR; VAR s: ARRAY OF CHAR);
    VAR i, o: LONGINT; r: Utf8.Rune; close: CHAR; ok: BOOLEAN;
  BEGIN
    i := 0; o := 0;
    WHILE t[i] # 0X DO
      IF (t[i] = "<") OR (t[i] = "{") THEN
        IF t[i] = "<" THEN close := ">" ELSE close := "}" END;
        r := 0; INC(i);
        WHILE t[i] # close DO r := r * 16 + Digit(t[i]); INC(i) END;
        INC(i);
        IF close = ">" THEN ok := Utf8.Encode(r, s, o) ELSE s[o] := CHR(r); INC(o) END
      ELSE
        s[o] := t[i]; INC(i); INC(o)
      END
    END;
    s[o] := 0X
  END Make;

  (* s in quotes, with escapes for what is not printable ASCII *)
  PROCEDURE Show*(s: ARRAY OF CHAR);
    VAR i, start: LONGINT; r: Utf8.Rune;
  BEGIN
    Out.Char('"'); i := 0;
    WHILE (i < LEN(s)) & (s[i] # 0X) DO
      start := i;
      IF ~Utf8.Decode(s, i, r) THEN
        WHILE start < i DO Out.Char("{"); Hex(ORD(s[start]), 2); Out.Char("}"); INC(start) END
      ELSIF (r >= 20H) & (r < 7FH) THEN Out.Char(CHR(r))
      ELSE Out.Char("<"); Hex(r, 4); Out.Char(">")
      END
    END;
    Out.Char('"')
  END Show;

END Escapes.
