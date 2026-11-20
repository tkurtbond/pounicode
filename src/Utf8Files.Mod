MODULE Utf8Files;
(* UTF-8 input and output, and other encodings
   (docs/developer/unicode-library.md, section 5.5).

   ReadRune, UnreadRune and WriteRune move runes on a Files.Rider,
   InRune reads one from In, and OutRune and ErrRune write one to Out and
   Err; In.Char, Out.Char and Err.Char stay bytes. Invalid input reads as Utf8.error, one for each maximal
   subpart, as Utf8.Decode gives it. ReadLine reads a line of bytes,
   cutting one too long for its array where a rune ends.

   Latin-1 and UTF-16 convert whole strings. A procedure that writes to
   d replaces what d held and ends it with a 0X (a UTF-16 result with a
   0 unit); it returns FALSE when the result and its end do not fit, and
   d then holds the runes that do. What a conversion could not convert
   it replaces and counts in lost. A UTF-16 unit is a Unit, so clients
   need not import SYSTEM.

   ASSERT numbers:
     20  a count outside its array
     21  the source and the destination are the same array
     22  a line too short for a rune and its 0X *)

  IMPORT SYSTEM, Files, In, Out, Err, Utf8;

  CONST
    bomSize = 3;
    noLatin1 = "?";       (* a rune Latin-1 lacks, or invalid input *)
    surrogate = 0D800H;   (* the first surrogate, high ones before low *)
    lowSurrogate = 0DC00H;
    surrogateEnd = 0E000H;

  TYPE
    Unit* = SYSTEM.CARD16;   (* a UTF-16 code unit *)

  (* The length of s: up to its first 0X, or all of it *)
  PROCEDURE Length(s-: ARRAY OF CHAR): LONGINT;
    VAR n: LONGINT;
  BEGIN
    n := 0;
    WHILE (n < LEN(s)) & (s[n] # 0X) DO INC(n) END;
    RETURN n
  END Length;

  PROCEDURE Same(a-, b-: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN SYSTEM.ADR(a) = SYSTEM.ADR(b)
  END Same;

  (* The continuation bytes a well-formed sequence starting with lead
     has: 0 for a byte that is a rune by itself or starts none *)
  PROCEDURE Following(lead: CHAR): INTEGER;
  BEGIN
    IF (lead >= 0C2X) & (lead <= 0DFX) THEN RETURN 1
    ELSIF (lead >= 0E0X) & (lead <= 0EFX) THEN RETURN 2
    ELSIF (lead >= 0F0X) & (lead <= 0F4X) THEN RETURN 3
    ELSE RETURN 0
    END
  END Following;

  (* The rune at r, and on past it. At the end of the file x is
     Utf8.none and r.eof is set; invalid input gives Utf8.error, and r
     moves past the maximal subpart. *)
  PROCEDURE ReadRune*(VAR r: Files.Rider; VAR x: Utf8.Rune);
    VAR bytes: ARRAY Utf8.maxSize + 1 OF CHAR; ch: CHAR; start, i: LONGINT;
      n, k: INTEGER; ok: BOOLEAN;
  BEGIN
    start := Files.Pos(r);
    Files.Read(r, bytes[0]);
    IF r.eof THEN x := Utf8.none
    ELSIF bytes[0] < 80X THEN x := ORD(bytes[0])
    ELSE
      (* Read on while the bytes could continue the sequence, then decode
         them; Decode may take fewer, and r goes back to where it
         stopped. *)
      n := 1; k := Following(bytes[0]);
      LOOP
        IF k = 0 THEN EXIT END;
        Files.Read(r, ch);
        IF r.eof OR (ch < 80X) OR (ch > 0BFX) THEN EXIT END;
        bytes[n] := ch; INC(n); DEC(k)
      END;
      bytes[n] := 0X; i := 0;
      ok := Utf8.Decode(bytes, i, x);
      IF r.eof OR (Files.Pos(r) # start + i) THEN Files.Set(r, Files.Base(r), start + i) END
    END
  END ReadRune;

  (* The next rune from In, as ReadRune reads one from a rider. At the
     end of the input x is Utf8.none. Invalid input gives Utf8.error, one
     for each maximal subpart, and the byte that ends a subpart is left
     unread (In.Peek), for the next InRune, In.Char or In.Line. In.Done is
     FALSE after Utf8.none, but also after a Utf8.error that the end of
     the input cut short, so test x, not In.Done. *)
  PROCEDURE InRune*(VAR x: Utf8.Rune);
    VAR bytes: ARRAY Utf8.maxSize + 1 OF CHAR; ch: CHAR; i: LONGINT;
      n: INTEGER; ok: BOOLEAN;
  BEGIN
    In.Char(bytes[0]);
    IF ~In.Done THEN x := Utf8.none
    ELSIF bytes[0] < 80X THEN x := ORD(bytes[0])
    ELSE
      (* Take the next byte only if it continues the sequence: Decode,
         given the bytes so far and it, takes it too. *)
      n := 1;
      LOOP
        IF n > Following(bytes[0]) THEN EXIT END;
        In.Peek(ch);
        IF ~In.Done THEN EXIT END;
        bytes[n] := ch; bytes[n + 1] := 0X; i := 0;
        ok := Utf8.Decode(bytes, i, x);
        IF i <= n THEN EXIT END;
        In.Char(ch); INC(n)
      END;
      bytes[n] := 0X; i := 0;
      ok := Utf8.Decode(bytes, i, x)
    END
  END InRune;

  (* Move r back over the rune before it, the one ReadRune read last, or
     its maximal subpart of invalid input. At the start of the file r
     stays. *)
  PROCEDURE UnreadRune*(VAR r: Files.Rider);
    VAR bytes: ARRAY Utf8.maxSize OF CHAR; f: Files.File; position, i, n: LONGINT;
      x: Utf8.Rune; ok: BOOLEAN;
  BEGIN
    position := Files.Pos(r); f := Files.Base(r);
    n := Utf8.maxSize;
    IF position < n THEN n := position END;
    IF n > 0 THEN
      (* A segment is at most maxSize bytes, and Utf8.DecodeLast finds
         the last one from the bytes before it alone. *)
      Files.Set(r, f, position - n);
      Files.ReadBytes(r, bytes, n);
      i := n; ok := Utf8.DecodeLast(bytes, i, x);
      Files.Set(r, f, position - n + i)
    END
  END UnreadRune;

  (* Move r back n bytes *)
  PROCEDURE Back(VAR r: Files.Rider; n: LONGINT);
  BEGIN
    Files.Set(r, Files.Base(r), Files.Pos(r) - n)
  END Back;

  (* The next line at r in line, without its line end: 0AX, or 0DX 0AX.
     FALSE, with line empty, at the end of the file. A line too long for
     line is cut where a rune ends, whole is FALSE, and the rest of the
     line comes with the next call. Invalid input is left as it is, and
     a 0X byte is kept, though it ends line as a string. *)
  PROCEDURE ReadLine*(VAR r: Files.Rider; VAR line: ARRAY OF CHAR; VAR whole: BOOLEAN): BOOLEAN;
    VAR i, len: LONGINT; ch, next: CHAR;
  BEGIN
    (* room for a rune and the 0X, so that every call moves on *)
    ASSERT(LEN(line) > Utf8.maxSize, 22);
    whole := TRUE; i := 0;
    Files.Read(r, ch);
    IF r.eof THEN line[0] := 0X; RETURN FALSE END;
    LOOP
      IF ch = 0AX THEN EXIT END;
      IF ch = 0DX THEN
        Files.Read(r, next);
        IF ~r.eof & (next = 0AX) THEN EXIT END;
        IF ~r.eof THEN Back(r, 1) END
      END;
      IF i = LEN(line) - 1 THEN whole := FALSE; Back(r, 1); EXIT END;
      line[i] := ch; INC(i);
      Files.Read(r, ch);
      IF r.eof THEN EXIT END
    END;
    line[i] := 0X;
    IF ~whole THEN
      (* Give back the start of a rune that did not fit. Truncate drops at
         most maxSize - 1 bytes, so line keeps at least one. *)
      Utf8.Truncate(line);
      len := Length(line);
      IF len < i THEN Back(r, i - len) END
    END;
    RETURN TRUE
  END ReadLine;

  (* The bytes that encode x, or Utf8.error if x is not Utf8.ValidRune *)
  PROCEDURE Encode(x: Utf8.Rune; VAR bytes: ARRAY OF CHAR; VAR n: LONGINT);
    VAR ok: BOOLEAN;
  BEGIN
    n := 0;
    IF ~Utf8.Encode(x, bytes, n) THEN ok := Utf8.Encode(Utf8.error, bytes, n) END
  END Encode;

  (* x at r, and on past it. A rune that is not Utf8.ValidRune is written
     as Utf8.error. *)
  PROCEDURE WriteRune*(VAR r: Files.Rider; x: Utf8.Rune);
    VAR bytes: ARRAY Utf8.maxSize OF CHAR; n: LONGINT;
  BEGIN
    Encode(x, bytes, n);
    Files.WriteBytes(r, bytes, n)
  END WriteRune;

  (* x to Out, as WriteRune writes it *)
  PROCEDURE OutRune*(x: Utf8.Rune);
    VAR bytes: ARRAY Utf8.maxSize OF CHAR; n, k: LONGINT;
  BEGIN
    Encode(x, bytes, n);
    FOR k := 0 TO n - 1 DO Out.Char(bytes[k]) END
  END OutRune;

  (* x to Err, as WriteRune writes it *)
  PROCEDURE ErrRune*(x: Utf8.Rune);
    VAR bytes: ARRAY Utf8.maxSize OF CHAR; n, k: LONGINT;
  BEGIN
    Encode(x, bytes, n);
    FOR k := 0 TO n - 1 DO Err.Char(bytes[k]) END
  END ErrRune;

  (* Skip a byte order mark, EF BB BF, at r. FALSE, with r where it was,
     if there is none. *)
  PROCEDURE SkipBom*(VAR r: Files.Rider): BOOLEAN;
    VAR bytes: ARRAY bomSize OF CHAR; start: LONGINT;
  BEGIN
    start := Files.Pos(r);
    Files.ReadBytes(r, bytes, bomSize);
    IF (r.res = 0) & (bytes[0] = 0EFX) & (bytes[1] = 0BBX) & (bytes[2] = 0BFX) THEN
      RETURN TRUE
    END;
    Files.Set(r, Files.Base(r), start);
    RETURN FALSE
  END SkipBom;

  (* x to d at o if it fits with a 0X after it; size counts it anyway *)
  PROCEDURE Put(x: Utf8.Rune; write: BOOLEAN; VAR d: ARRAY OF CHAR;
    VAR o, size: LONGINT; VAR fits: BOOLEAN);
    VAR n: INTEGER;
  BEGIN
    n := Utf8.Size(x); INC(size, n);
    IF write & fits THEN
      IF o + n < LEN(d) THEN fits := Utf8.Encode(x, d, o) ELSE fits := FALSE END
    END
  END Put;

  PROCEDURE Finish(write: BOOLEAN; VAR d: ARRAY OF CHAR; o, size: LONGINT; VAR fits: BOOLEAN);
  BEGIN
    IF write THEN
      IF LEN(d) > 0 THEN d[o] := 0X ELSE fits := size = 0 END
    END
  END Finish;

  (* Latin-1 s to UTF-8 in d if write; the result is the bytes it needs *)
  PROCEDURE FromLatin1(s-: ARRAY OF CHAR; write: BOOLEAN; VAR d: ARRAY OF CHAR;
    VAR fits: BOOLEAN): LONGINT;
    VAR i, end, o, size: LONGINT;
  BEGIN
    end := Length(s); o := 0; size := 0; fits := TRUE;
    FOR i := 0 TO end - 1 DO Put(ORD(s[i]), write, d, o, size, fits) END;
    Finish(write, d, o, size, fits);
    RETURN size
  END FromLatin1;

  (* Latin-1 (ISO 8859-1) s as UTF-8 in d: each byte is the rune of its
     value, so nothing is lost *)
  PROCEDURE Latin1ToUtf8*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    ASSERT(~Same(s, d), 21);
    size := FromLatin1(s, TRUE, d, fits);
    RETURN fits
  END Latin1ToUtf8;

  PROCEDURE Latin1ToUtf8Length*(s-: ARRAY OF CHAR): LONGINT;
    VAR none: ARRAY 1 OF CHAR; fits: BOOLEAN;
  BEGIN
    RETURN FromLatin1(s, FALSE, none, fits)
  END Latin1ToUtf8Length;

  (* UTF-8 s as Latin-1 in d. A rune above U+00FF, and each maximal
     subpart of invalid input, becomes "?" and counts in lost. The result
     has Utf8.Count(s) bytes. *)
  PROCEDURE Utf8ToLatin1*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR; VAR lost: LONGINT): BOOLEAN;
    VAR i, end, o: LONGINT; x: Utf8.Rune; fits: BOOLEAN;
  BEGIN
    ASSERT(~Same(s, d), 21);
    i := 0; end := Length(s); o := 0; lost := 0; fits := TRUE;
    WHILE i < end DO
      IF ~Utf8.Decode(s, i, x) OR (x > 0FFH) THEN x := ORD(noLatin1); INC(lost) END;
      IF o + 1 < LEN(d) THEN d[o] := CHR(x); INC(o) ELSE fits := FALSE END
    END;
    IF LEN(d) > 0 THEN d[o] := 0X ELSE fits := end = 0 END;
    RETURN fits
  END Utf8ToLatin1;

  (* s to UTF-16 in u if write, as Utf8ToUtf16; the result is the units
     it needs *)
  PROCEDURE ToUtf16(s-: ARRAY OF CHAR; write: BOOLEAN; VAR u: ARRAY OF Unit;
    VAR n, lost: LONGINT; VAR fits: BOOLEAN): LONGINT;
    VAR i, end, size: LONGINT; x: Utf8.Rune; k: INTEGER;
  BEGIN
    i := 0; end := Length(s); n := 0; size := 0; lost := 0; fits := TRUE;
    WHILE i < end DO
      IF ~Utf8.Decode(s, i, x) THEN INC(lost) END;
      IF x < 10000H THEN k := 1 ELSE k := 2 END;
      INC(size, k);
      IF write & fits THEN
        IF n + k < LEN(u) THEN
          IF k = 1 THEN
            u[n] := SYSTEM.VAL(Unit, x)
          ELSE
            DEC(x, 10000H);
            u[n] := SYSTEM.VAL(Unit, surrogate + x DIV 400H);
            u[n + 1] := SYSTEM.VAL(Unit, lowSurrogate + x MOD 400H)
          END;
          INC(n, k)
        ELSE
          fits := FALSE
        END
      END
    END;
    IF write THEN
      IF LEN(u) > 0 THEN u[n] := 0 ELSE fits := size = 0 END
    END;
    RETURN size
  END ToUtf16;

  (* UTF-8 s as UTF-16 in u[0..n-1], with a 0 unit after them. A rune
     above U+FFFF becomes a surrogate pair. Each maximal subpart of
     invalid input becomes U+FFFD and counts in lost. *)
  PROCEDURE Utf8ToUtf16*(s-: ARRAY OF CHAR; VAR u: ARRAY OF Unit; VAR n, lost: LONGINT): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    size := ToUtf16(s, TRUE, u, n, lost, fits);
    RETURN fits
  END Utf8ToUtf16;

  (* The units Utf8ToUtf16 gives for s, not counting the 0 *)
  PROCEDURE Utf8ToUtf16Length*(s-: ARRAY OF CHAR): LONGINT;
    VAR none: ARRAY 1 OF Unit; n, lost: LONGINT; fits: BOOLEAN;
  BEGIN
    RETURN ToUtf16(s, FALSE, none, n, lost, fits)
  END Utf8ToUtf16Length;

  (* u[0..n-1], or up to its first 0 unit, to UTF-8 in d if write, as
     Utf16ToUtf8; the result is the bytes it needs *)
  PROCEDURE FromUtf16(u-: ARRAY OF Unit; n: LONGINT; write: BOOLEAN; VAR d: ARRAY OF CHAR;
    VAR lost: LONGINT; VAR fits: BOOLEAN): LONGINT;
    VAR i, o, size: LONGINT; x, y: Utf8.Rune;
  BEGIN
    ASSERT((n >= 0) & (n <= LEN(u)), 20);
    i := 0; o := 0; size := 0; lost := 0; fits := TRUE;
    WHILE (i < n) & (u[i] # 0) DO
      x := SYSTEM.VAL(Utf8.Rune, u[i]); INC(i);
      IF (x >= surrogate) & (x < surrogateEnd) THEN
        y := -1;
        IF (x < lowSurrogate) & (i < n) THEN y := SYSTEM.VAL(Utf8.Rune, u[i]) END;
        IF (y >= lowSurrogate) & (y < surrogateEnd) THEN
          x := 10000H + (x - surrogate) * 400H + (y - lowSurrogate); INC(i)
        ELSE
          x := Utf8.error; INC(lost)
        END
      END;
      Put(x, write, d, o, size, fits)
    END;
    Finish(write, d, o, size, fits);
    RETURN size
  END FromUtf16;

  (* UTF-16 u[0..n-1], or up to its first 0 unit, as UTF-8 in d. A
     surrogate pair becomes one rune; a surrogate without its partner
     becomes U+FFFD and counts in lost. *)
  PROCEDURE Utf16ToUtf8*(u-: ARRAY OF Unit; n: LONGINT; VAR d: ARRAY OF CHAR; VAR lost: LONGINT): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    size := FromUtf16(u, n, TRUE, d, lost, fits);
    RETURN fits
  END Utf16ToUtf8;

  PROCEDURE Utf16ToUtf8Length*(u-: ARRAY OF Unit; n: LONGINT): LONGINT;
    VAR none: ARRAY 1 OF CHAR; lost: LONGINT; fits: BOOLEAN;
  BEGIN
    RETURN FromUtf16(u, n, FALSE, none, lost, fits)
  END Utf16ToUtf8Length;

END Utf8Files.
