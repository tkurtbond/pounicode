MODULE Utf8Test;
(* Tests of Utf8. The decoding traces are the maximal-subpart examples of
   the Unicode Standard, section 3.9 (Tables 3-8 to 3-11), and the cases
   of Markus Kuhn's UTF-8 decoder stress test; each line gives the byte
   offset and value of every rune, with "!" where Decode returned FALSE.
   Their expected output was checked against CPython's UTF-8 decoder,
   which follows the same rule. The strings are exactly as long as their
   bytes, with no 0X, so a sequence cut short by the end is tested too. *)

  IMPORT Utf8, Out;

  TYPE
    Bytes = POINTER TO ARRAY OF CHAR;

  VAR
    failures: LONGINT;

  PROCEDURE Hex(x: LONGINT; width: INTEGER);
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

  PROCEDURE Bool(b: BOOLEAN);
  BEGIN
    IF b THEN Out.String("TRUE") ELSE Out.String("FALSE") END
  END Bool;

  PROCEDURE Fail(what: ARRAY OF CHAR; x: LONGINT);
  BEGIN
    INC(failures);
    IF failures <= 10 THEN Out.String("FAIL "); Out.String(what); Out.Char(" "); Hex(x, 1); Out.Ln END
  END Fail;

  PROCEDURE HexValue(ch: CHAR): INTEGER;
  BEGIN
    IF ch <= "9" THEN RETURN ORD(ch) - ORD("0") ELSE RETURN ORD(ch) - ORD("A") + 10 END
  END HexValue;

  (* The bytes written in hex in spec, as "E2 82 AC" *)
  PROCEDURE Make(spec: ARRAY OF CHAR; VAR b: Bytes);
    VAR i, n: INTEGER;
  BEGIN
    n := 0; i := 0;
    WHILE spec[i] # 0X DO
      IF spec[i] # " " THEN INC(n); INC(i) END;
      INC(i)
    END;
    NEW(b, n);
    n := 0; i := 0;
    WHILE spec[i] # 0X DO
      IF spec[i] # " " THEN
        b[n] := CHR(HexValue(spec[i]) * 16 + HexValue(spec[i + 1])); INC(n); INC(i)
      END;
      INC(i)
    END
  END Make;

  (* Decode spec forwards and print each rune; decode it backwards and
     check that DecodeLast gives the same runes at the same offsets. *)
  PROCEDURE Trace(name, spec: ARRAY OF CHAR);
    VAR
      b: Bytes; i, j, n, k: LONGINT; r: Utf8.Rune; ok: BOOLEAN;
      at: ARRAY 32 OF LONGINT; runes: ARRAY 32 OF Utf8.Rune; good: ARRAY 32 OF BOOLEAN;
  BEGIN
    Make(spec, b);
    Out.String(name); Out.String(": "); Out.String(spec); Out.Ln; Out.String("  ");
    i := 0; n := 0;
    WHILE i < LEN(b^) DO
      at[n] := i; ok := Utf8.Decode(b^, i, r); runes[n] := r; good[n] := ok;
      Out.Char(" "); Out.Int(at[n], 0); Out.Char(":"); Hex(r, 4);
      IF ~ok THEN Out.Char("!") END;
      INC(n)
    END;
    Out.Ln;
    j := LEN(b^); k := n;
    WHILE j > 0 DO
      ok := Utf8.DecodeLast(b^, j, r); DEC(k);
      IF (k < 0) OR (j # at[k]) OR (r # runes[k]) OR (ok # good[k]) THEN
        Out.String("  backwards differs at "); Out.Int(j, 0); Out.Ln; INC(failures); j := 0
      END
    END
  END Trace;

  PROCEDURE Traces;
  BEGIN
    Out.String("Unicode 3.9"); Out.Ln;
    Trace("3-8 ", "C0 AF E0 80 BF F0 81 82 41");
    Trace("3-9 ", "ED A0 80 ED BF BF ED AF 41");
    Trace("3-10", "F4 91 92 93 FF 41 80 BF 42");
    Trace("3-11", "E1 80 E2 F0 91 92 F1 BF 41");
    Trace("text", "61 F1 80 80 E1 80 C2 62 80 63 80 BF 64");
    Out.String("Kuhn"); Out.Ln;
    Trace("1    kosme", "CE BA E1 BD B9 CF 83 CE BC CE B5");
    Trace("2.1.2 first 2", "C2 80");
    Trace("2.1.3 first 3", "E0 A0 80");
    Trace("2.1.4 first 4", "F0 90 80 80");
    Trace("2.1.5 first 5", "F8 88 80 80 80");
    Trace("2.1.6 first 6", "FC 84 80 80 80 80");
    Trace("2.2.1 last 1", "7F");
    Trace("2.2.2 last 2", "DF BF");
    Trace("2.2.3 last 3", "EF BF BF");
    Trace("2.2.4 last 4", "F4 8F BF BF");
    Trace("2.2.4 beyond", "F4 90 80 80");
    Trace("2.2.4 old last", "F7 BF BF BF");
    Trace("2.3.1", "ED 9F BF");
    Trace("2.3.2", "EE 80 80");
    Trace("2.3.3", "EF BF BD");
    Trace("3.1.1", "80");
    Trace("3.1.2", "BF");
    Trace("3.1.3", "80 BF");
    Trace("3.1.4", "80 BF 80");
    Trace("3.1.5", "80 BF 80 BF");
    Trace("3.1.9", "80 81 82 83 84 85 86 87 88 89 8A 8B 8C 8D 8E 8F");
    Trace("3.2.1", "C0 20 C1 20 C2 20 DF 20");
    Trace("3.2.2", "E0 20 E1 20 EF 20");
    Trace("3.2.3", "F0 20 F4 20 F5 20 F7 20");
    Trace("3.2.4", "F8 20 FB 20");
    Trace("3.2.5", "FC 20 FD 20");
    Trace("3.3.1", "C0");
    Trace("3.3.2", "E0 80");
    Trace("3.3.3", "F0 80 80");
    Trace("3.3.6", "DF");
    Trace("3.3.7", "EF BF");
    Trace("3.3.8", "F7 BF BF");
    Trace("3.3 valid prefixes", "C2 E1 80 F1 80 80 41");
    Trace("3.4", "C0 E0 80 F0 80 80 DF EF BF F7 BF BF");
    Trace("3.5.1", "FE");
    Trace("3.5.2", "FF");
    Trace("3.5.3", "FE FE FF FF");
    Trace("4.1.1", "C0 AF");
    Trace("4.1.2", "E0 80 AF");
    Trace("4.1.3", "F0 80 80 AF");
    Trace("4.2.1", "C1 BF");
    Trace("4.2.2", "E0 9F BF");
    Trace("4.2.3", "F0 8F BF BF");
    Trace("4.3.1", "C0 80");
    Trace("4.3.2", "E0 80 80");
    Trace("4.3.3", "F0 80 80 80");
    Trace("5.1.1", "ED A0 80");
    Trace("5.1.4", "ED AF BF");
    Trace("5.1.5", "ED B0 80");
    Trace("5.1.7", "ED BF BF");
    Trace("5.2.1", "ED A0 80 ED B0 80");
    Trace("5.3.1", "EF BF BE");
    Trace("5.3.2", "EF BF BF");
    Trace("5.3.3", "EF B7 90 EF B7 AF");
    Trace("nul", "41 00 42")
  END Traces;

  (* Every scalar value encodes to Size bytes and decodes back, forwards
     and backwards *)
  PROCEDURE Scalars;
    VAR
      i, j: LONGINT; r, d: Utf8.Rune; s: ARRAY 8 OF CHAR;
      exact: ARRAY 4 OF Bytes; n, k: INTEGER; count: LONGINT;
  BEGIN
    FOR k := 0 TO 3 DO NEW(exact[k], k + 1) END;
    count := 0; r := 0;
    LOOP
      IF Utf8.ValidRune(r) THEN
        INC(count); n := Utf8.Size(r); i := 0;
        IF ~Utf8.Encode(r, s, i) OR (i # n) OR (s[n] # 0X) THEN Fail("Encode", r) END;
        i := 0;
        IF ~Utf8.Encode(r, exact[n - 1]^, i) OR (i # n) THEN Fail("Encode exact", r) END;
        i := 0;
        IF ~Utf8.Decode(s, i, d) OR (d # r) OR (i # n) THEN Fail("Decode", r) END;
        j := n;
        IF ~Utf8.DecodeLast(exact[n - 1]^, j, d) OR (d # r) OR (j # 0) THEN Fail("DecodeLast", r) END;
        IF ~Utf8.Full(exact[n - 1]^, 0, n) THEN Fail("Full", r) END;
        IF (n > 1) & Utf8.Full(exact[n - 1]^, 0, n - 1) THEN Fail("Full prefix", r) END;
        IF (r # 0) & ((Utf8.Count(s) # 1) OR ~Utf8.Valid(s)) THEN Fail("Count", r) END
      ELSIF (r < 0D800H) OR (r > 0DFFFH) THEN
        Fail("ValidRune", r)
      END;
      IF r = Utf8.maxRune THEN EXIT END;
      INC(r)
    END;
    Out.String("scalars: "); Out.Int(count, 0); Out.Ln
  END Scalars;

  (* Surrogates and values out of range are not runes *)
  PROCEDURE Refusals;
    VAR r: Utf8.Rune; i: LONGINT; s: ARRAY 8 OF CHAR; count: INTEGER;

    PROCEDURE Refuse(r: Utf8.Rune);
    BEGIN
      s := "xyz"; i := 1;
      IF Utf8.ValidRune(r) OR (Utf8.Size(r) # 0) OR Utf8.Encode(r, s, i) OR (i # 1)
        OR (s # "xyz") OR Utf8.Append(r, s) OR (s # "xyz") THEN
        Fail("refuse", r)
      END;
      INC(count)
    END Refuse;

  BEGIN
    count := 0;
    FOR r := 0D800H TO 0DFFFH DO Refuse(r) END;
    FOR r := 110000H TO 110100H DO Refuse(r) END;
    Refuse(-1); Refuse(MIN(Utf8.Rune)); Refuse(MAX(Utf8.Rune)); Refuse(200000H);
    Out.String("refused: "); Out.Int(count, 0); Out.Ln
  END Refusals;

  PROCEDURE ShowBytes(s: ARRAY OF CHAR);
    VAR i: INTEGER;
  BEGIN
    i := 0;
    WHILE (i < LEN(s)) & (s[i] # 0X) DO Out.Char(" "); Hex(ORD(s[i]), 2); INC(i) END;
    IF i < LEN(s) THEN Out.String(" 00") END;
    Out.Ln
  END ShowBytes;

  (* "aé€𝄞": runes of 1, 2, 3 and 4 bytes *)
  PROCEDURE Sample(VAR s: ARRAY OF CHAR);
    VAR b: Bytes; i: INTEGER;
  BEGIN
    Make("61 C3 A9 E2 82 AC F0 9D 84 9E", b);
    FOR i := 0 TO 9 DO s[i] := b[i] END;
    s[10] := 0X
  END Sample;

  PROCEDURE Strings;
    VAR
      s: ARRAY 16 OF CHAR; d: ARRAY 12 OF CHAR; b: Bytes;
      i, n: LONGINT; k: INTEGER; r: Utf8.Rune; ok: BOOLEAN;
      runes: ARRAY 8 OF Utf8.Rune; small: ARRAY 5 OF CHAR;
      small2: ARRAY 2 OF Utf8.Rune;

    PROCEDURE CopyInto(VAR d: ARRAY OF CHAR);
    BEGIN
      Utf8.Copy(s, d); Out.Char(" "); Out.Int(LEN(d), 0); Out.Char(":");
      i := 0; WHILE d[i] # 0X DO INC(i) END; Out.Int(i, 0)
    END CopyInto;

    PROCEDURE TruncateCase(spec: ARRAY OF CHAR);
      VAR t: ARRAY 8 OF CHAR;
    BEGIN
      Make(spec, b);
      FOR k := 0 TO SHORT(LEN(b^)) - 1 DO t[k] := b[k] END;
      t[LEN(b^)] := 0X;
      Utf8.Truncate(t); Out.String("Truncate "); Out.String(spec); Out.String(" ->"); ShowBytes(t)
    END TruncateCase;

  BEGIN
    Sample(s);
    Out.String("Count "); Out.Int(Utf8.Count(s), 0); Out.String(" Valid "); Bool(Utf8.Valid(s)); Out.Ln;
    Out.String("Offset");
    FOR k := -1 TO 5 DO Out.Char(" "); Out.Int(Utf8.Offset(s, k), 0) END;
    Out.Ln;
    Out.String("Start");
    FOR k := 0 TO 10 DO Out.Char(" "); Out.Int(Utf8.Start(s, k), 0) END;
    Out.Ln;
    Out.String("IsStart");
    FOR k := 0 TO 10 DO Out.Char(" "); IF Utf8.IsStart(s[k]) THEN Out.Char("y") ELSE Out.Char("n") END END;
    Out.Ln;
    Out.String("backwards");
    i := 10;
    WHILE i > 0 DO ok := Utf8.DecodeLast(s, i, r); Out.Char(" "); Hex(r, 4); Out.Char("@"); Out.Int(i, 0) END;
    Out.Ln;

    Make("E2 82 41 80 80 80 80 80 E2", b);
    Out.String("Start invalid");
    FOR k := 0 TO 8 DO Out.Char(" "); Out.Int(Utf8.Start(b^, k), 0) END;
    Out.Ln;
    Out.String("Count invalid "); Out.Int(Utf8.Count(b^), 0);
    Out.String(" Valid "); Bool(Utf8.Valid(b^)); Out.Ln;
    Out.String("Offset invalid");
    FOR k := 0 TO 9 DO Out.Char(" "); Out.Int(Utf8.Offset(b^, k), 0) END;
    Out.Ln;
    Out.String("DecodeLast at 2 of E2 82 41: ");
    i := 2; ok := Utf8.DecodeLast(b^, i, r); Bool(ok); Out.Char(" "); Hex(r, 4); Out.Char("@"); Out.Int(i, 0); Out.Ln;

    Out.String("Full");
    Make("E2 82 AC", b);
    FOR k := 0 TO 3 DO Out.Char(" "); Bool(Utf8.Full(b^, 0, k)) END;
    Make("E2 41", b); Out.String(" E2-41:"); Bool(Utf8.Full(b^, 0, 2));
    Make("F4 90", b); Out.String(" F4-90:"); Bool(Utf8.Full(b^, 0, 2));
    Make("F4 8F", b); Out.String(" F4-8F:"); Bool(Utf8.Full(b^, 0, 2));
    Make("80", b); Out.String(" 80:"); Bool(Utf8.Full(b^, 0, 1));
    Out.Ln;

    Out.String("Copy");
    CopyInto(d);
    FOR k := 0 TO 11 DO d[k] := "#" END;
    Utf8.Copy(s, small); Out.String(" small:"); ShowBytes(small);
    Out.String("Copy sizes");
    FOR k := 1 TO 12 DO
      NEW(b, k); Utf8.Copy(s, b^); Out.Char(" ");
      i := 0; WHILE b[i] # 0X DO INC(i) END; Out.Int(i, 0)
    END;
    Out.Ln;

    TruncateCase("61 E2 82 AC");
    TruncateCase("61 E2 82");
    TruncateCase("61 E2");
    TruncateCase("61 80");
    TruncateCase("61 F0 90 80");
    TruncateCase("61 F0 80");
    TruncateCase("61 F4 90");
    TruncateCase("E2 82");
    TruncateCase("80 80 80 80");

    Out.String("Append");
    small := "";
    r := 41H;
    WHILE Utf8.Append(r, small) DO r := r * 2 + 41H END;
    ShowBytes(small);
    small := "ab"; Out.String("Append 20AC to ab: "); Bool(Utf8.Append(20ACH, small)); ShowBytes(small);
    small := "a"; Out.String("Append 20AC to a: "); Bool(Utf8.Append(20ACH, small)); ShowBytes(small);

    Out.String("Encode at end:");
    small := "abcd"; i := 2;
    Bool(Utf8.Encode(20ACH, small, i)); Out.Char(" "); Out.Int(i, 0); ShowBytes(small);

    Utf8.ToRunes(s, runes, n);
    Out.String("ToRunes "); Out.Int(n, 0);
    FOR k := 0 TO SHORT(n) DO Out.Char(" "); Hex(runes[k], 4) END;
    Out.Ln;
    Out.String("FromRunes "); Bool(Utf8.FromRunes(runes, n, d)); ShowBytes(d);
    runes[1] := 0D800H;
    Out.String("FromRunes surrogate "); Bool(Utf8.FromRunes(runes, n, d)); ShowBytes(d);
    runes[1] := 0E9H;
    Out.String("FromRunes small "); Bool(Utf8.FromRunes(runes, n, small)); ShowBytes(small);
    Make("41 E2 82 42", b);
    Utf8.ToRunes(b^, runes, n);
    Out.String("ToRunes invalid "); Out.Int(n, 0);
    FOR k := 0 TO SHORT(n) DO Out.Char(" "); Hex(runes[k], 4) END;
    Out.Ln;
    Utf8.ToRunes(s, small2, n);
    Out.String("ToRunes small "); Out.Int(n, 0);
    FOR k := 0 TO SHORT(n) - 1 DO Out.Char(" "); Hex(small2[k], 4) END;
    Out.Ln
  END Strings;

BEGIN
  failures := 0;
  Traces;
  Scalars;
  Refusals;
  Strings;
  Out.String("failures: "); Out.Int(failures, 0); Out.Ln
END Utf8Test.
