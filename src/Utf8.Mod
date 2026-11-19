MODULE Utf8;
(* Runes and the UTF-8 encoding (docs/developer/unicode-library.md,
   section 5.1).

   A Rune holds one Unicode code point. Text stays UTF-8 in ARRAY OF CHAR;
   these procedures decode a rune where a program needs one and encode it
   back. A string ends at its first 0X or at the end of its array.

   Invalid input decodes to error, one error for each maximal subpart
   (section 5.2, from the Unicode Standard, section 3.9): the longest
   prefix of a well-formed sequence, or one byte if there is none. So
   E2 82 followed by "x" is one error and then "x".

   ASSERT numbers:
     20  an index outside its string *)

  IMPORT SYSTEM;

  TYPE
    Rune* = SYSTEM.INT32;

  CONST
    error* = 0FFFDH;    (* U+FFFD REPLACEMENT CHARACTER, for invalid input *)
    self* = 80H;        (* a byte below this is a whole rune *)
    maxRune* = 10FFFFH;
    maxSize* = 4;       (* the longest encoding, in bytes *)
    none* = -1;         (* no rune: the end of the input, for readers *)

  (* The length of s: up to its first 0X, or all of it *)
  PROCEDURE Length(s-: ARRAY OF CHAR): LONGINT;
    VAR n: LONGINT;
  BEGIN
    n := 0;
    WHILE (n < LEN(s)) & (s[n] # 0X) DO INC(n) END;
    RETURN n
  END Length;

  PROCEDURE IsContinuation(ch: CHAR): BOOLEAN;
  BEGIN
    RETURN (ch >= 80X) & (ch <= 0BFX)
  END IsContinuation;

  (* r is a code point and not a surrogate *)
  PROCEDURE ValidRune*(r: Rune): BOOLEAN;
  BEGIN
    RETURN (r >= 0) & (r <= maxRune) & ((r < 0D800H) OR (r > 0DFFFH))
  END ValidRune;

  (* The bytes that encode r: 1..4, or 0 if r is not ValidRune *)
  PROCEDURE Size*(r: Rune): INTEGER;
  BEGIN
    IF ~ValidRune(r) THEN RETURN 0
    ELSIF r < 80H THEN RETURN 1
    ELSIF r < 800H THEN RETURN 2
    ELSIF r < 10000H THEN RETURN 3
    ELSE RETURN 4
    END
  END Size;

  (* Decode the bytes s[i..end-1] as far as one rune goes. count is the
     bytes taken: the whole encoding, or the maximal subpart. complete is
     FALSE when the bytes ran out on a prefix that more bytes could have
     finished. *)
  PROCEDURE Scan(s-: ARRAY OF CHAR; i, end: LONGINT;
    VAR r: Rune; VAR count: LONGINT; VAR complete: BOOLEAN): BOOLEAN;
    (* x is a Rune, not a LONGINT: under -O2, SHORT(LONGINT) is 16 bits *)
    VAR n, b0, b, lo, hi, k: INTEGER; x: Rune;
  BEGIN
    complete := TRUE; b0 := ORD(s[i]);
    IF b0 < 80H THEN r := b0; count := 1; RETURN TRUE END;
    lo := 80H; hi := 0BFH;
    IF (b0 >= 0C2H) & (b0 <= 0DFH) THEN n := 1; x := b0 - 0C0H
    ELSIF (b0 >= 0E0H) & (b0 <= 0EFH) THEN
      n := 2; x := b0 - 0E0H;
      IF b0 = 0E0H THEN lo := 0A0H ELSIF b0 = 0EDH THEN hi := 9FH END
    ELSIF (b0 >= 0F0H) & (b0 <= 0F4H) THEN
      n := 3; x := b0 - 0F0H;
      IF b0 = 0F0H THEN lo := 90H ELSIF b0 = 0F4H THEN hi := 8FH END
    ELSE r := error; count := 1; RETURN FALSE
    END;
    count := 1;
    FOR k := 1 TO n DO
      IF i + count >= end THEN complete := FALSE; r := error; RETURN FALSE END;
      b := ORD(s[i + count]);
      IF (b < lo) OR (b > hi) THEN r := error; RETURN FALSE END;
      x := x * 64 + (b - 80H); INC(count); lo := 80H; hi := 0BFH
    END;
    r := x;
    RETURN TRUE
  END Scan;

  (* Decode the rune at s[i]. TRUE: r is the rune and i moves past it.
     FALSE: r is error and i moves past the maximal subpart, at least one
     byte, so a loop always ends. A 0X decodes as the rune 0. *)
  PROCEDURE Decode*(s-: ARRAY OF CHAR; VAR i: LONGINT; VAR r: Rune): BOOLEAN;
    VAR count: LONGINT; complete, ok: BOOLEAN;
  BEGIN
    ASSERT((i >= 0) & (i < LEN(s)), 20);
    ok := Scan(s, i, LEN(s), r, count, complete);
    INC(i, count);
    RETURN ok
  END Decode;

  (* The start of the last segment, a rune or a maximal subpart, of
     s[0..i-1] decoded from its start. Every byte that is not a
     continuation byte starts a segment, and a segment has at most three
     continuation bytes, so decoding from the nearest such byte (or from
     s[0]) finds it. *)
  PROCEDURE SegmentBefore(s-: ARRAY OF CHAR; i: LONGINT): LONGINT;
    VAR j, count: LONGINT; r: Rune; complete, ok: BOOLEAN;
  BEGIN
    j := i - 1;
    WHILE (j > 0) & (i - j < maxSize) & IsContinuation(s[j]) DO DEC(j) END;
    IF IsContinuation(s[j]) & (j > 0) THEN
      (* four continuation bytes: s[i-1] cannot follow a lead byte *)
      RETURN i - 1
    END;
    LOOP
      ok := Scan(s, j, i, r, count, complete);
      IF j + count >= i THEN RETURN j END;
      INC(j, count)
    END
  END SegmentBefore;

  (* Decode the last rune of s[0..i-1], as if the string ended at i, and
     move i back to its start. FALSE, with r = error, if those bytes are
     invalid; i then moves back over the maximal subpart, the segment
     Decode would have given. *)
  PROCEDURE DecodeLast*(s-: ARRAY OF CHAR; VAR i: LONGINT; VAR r: Rune): BOOLEAN;
    VAR j, count: LONGINT; complete: BOOLEAN;
  BEGIN
    ASSERT((i > 0) & (i <= LEN(s)), 20);
    j := SegmentBefore(s, i);
    count := i; i := j;
    RETURN Scan(s, j, count, r, count, complete)
  END DecodeLast;

  (* Encode r at s[i] and move i past it, writing 0X after it if there is
     room. FALSE, with s and i unchanged, if r is not ValidRune or does
     not fit. *)
  PROCEDURE Encode*(r: Rune; VAR s: ARRAY OF CHAR; VAR i: LONGINT): BOOLEAN;
    VAR n, k: INTEGER; x: LONGINT;
  BEGIN
    ASSERT((i >= 0) & (i <= LEN(s)), 20);
    n := Size(r);
    IF (n = 0) OR (i + n > LEN(s)) THEN RETURN FALSE END;
    x := r;
    IF n = 1 THEN s[i] := CHR(x)
    ELSE
      FOR k := n - 1 TO 1 BY -1 DO s[i + k] := CHR(80H + x MOD 64); x := x DIV 64 END;
      CASE n OF
        2: s[i] := CHR(0C0H + x)
      | 3: s[i] := CHR(0E0H + x)
      | 4: s[i] := CHR(0F0H + x)
      END
    END;
    INC(i, n);
    IF i < LEN(s) THEN s[i] := 0X END;
    RETURN TRUE
  END Encode;

  (* Encode r at the end of s, its first 0X. FALSE, s unchanged, if r is
     not ValidRune or there is no room for it and a 0X after it. *)
  PROCEDURE Append*(r: Rune; VAR s: ARRAY OF CHAR): BOOLEAN;
    VAR i: LONGINT;
  BEGIN
    i := Length(s);
    RETURN (i + Size(r) < LEN(s)) & Encode(r, s, i)
  END Append;

  (* ch can start an encoding: it is not a continuation byte, 80X..0BFX *)
  PROCEDURE IsStart*(ch: CHAR): BOOLEAN;
  BEGIN
    RETURN ~IsContinuation(ch)
  END IsStart;

  (* s[i..i+n-1] holds enough bytes for Decode to decide: a whole rune, or
     an invalid sequence. FALSE only when more bytes might finish a rune,
     as a program reading a byte at a time needs to know. *)
  PROCEDURE Full*(s-: ARRAY OF CHAR; i, n: LONGINT): BOOLEAN;
    VAR r: Rune; count: LONGINT; complete, ok: BOOLEAN;
  BEGIN
    ASSERT((i >= 0) & (n >= 0) & (i + n <= LEN(s)), 20);
    IF n = 0 THEN RETURN FALSE END;
    ok := Scan(s, i, i + n, r, count, complete);
    RETURN complete
  END Full;

  (* The start of the rune or invalid byte that holds s[i] *)
  PROCEDURE Start*(s-: ARRAY OF CHAR; i: LONGINT): LONGINT;
    VAR j, count: LONGINT; r: Rune; complete, ok: BOOLEAN;
  BEGIN
    ASSERT((i >= 0) & (i < LEN(s)), 20);
    IF ~IsContinuation(s[i]) THEN RETURN i END;
    j := i;
    WHILE (j > 0) & (i - j < maxSize - 1) & IsContinuation(s[j]) DO DEC(j) END;
    IF ~IsContinuation(s[j]) THEN
      ok := Scan(s, j, LEN(s), r, count, complete);
      IF j + count > i THEN RETURN j END
    END;
    RETURN i
  END Start;

  (* s, to its first 0X or its end, is valid UTF-8 *)
  PROCEDURE Valid*(s-: ARRAY OF CHAR): BOOLEAN;
    VAR i, n: LONGINT; r: Rune;
  BEGIN
    i := 0; n := Length(s);
    WHILE i < n DO
      IF ~Decode(s, i, r) THEN RETURN FALSE END
    END;
    RETURN TRUE
  END Valid;

  (* The runes in s, each maximal invalid subpart counting as one *)
  PROCEDURE Count*(s-: ARRAY OF CHAR): LONGINT;
    VAR i, n, count: LONGINT; r: Rune; ok: BOOLEAN;
  BEGIN
    i := 0; n := Length(s); count := 0;
    WHILE i < n DO ok := Decode(s, i, r); INC(count) END;
    RETURN count
  END Count;

  (* The byte index of rune n of s, counting from 0 as Count does. n =
     Count(s) gives the end of s; a larger or negative n gives -1. *)
  PROCEDURE Offset*(s-: ARRAY OF CHAR; n: LONGINT): LONGINT;
    VAR i, len: LONGINT; r: Rune; ok: BOOLEAN;
  BEGIN
    IF n < 0 THEN RETURN -1 END;
    i := 0; len := Length(s);
    WHILE (n > 0) & (i < len) DO ok := Decode(s, i, r); DEC(n) END;
    IF n > 0 THEN RETURN -1 END;
    RETURN i
  END Offset;

  (* As COPY(s, d), but never splitting a rune: if s does not fit, d
     holds the runes that do, and a 0X *)
  PROCEDURE Copy*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR);
    VAR i, n, len, count: LONGINT; r: Rune; complete, ok: BOOLEAN;
  BEGIN
    IF LEN(d) = 0 THEN RETURN END;
    i := 0; len := Length(s);
    LOOP
      IF i >= len THEN EXIT END;
      ok := Scan(s, i, len, r, count, complete);
      IF i + count >= LEN(d) THEN EXIT END;
      FOR n := i TO i + count - 1 DO d[n] := s[n] END;
      INC(i, count)
    END;
    d[i] := 0X
  END Copy;

  (* Drop the bytes at the end of s that begin a rune but stop short of
     finishing it, as a buffer cut at a fixed size can leave *)
  PROCEDURE Truncate*(VAR s: ARRAY OF CHAR);
    VAR j, len: LONGINT;
  BEGIN
    len := Length(s);
    IF len = 0 THEN RETURN END;
    j := SegmentBefore(s, len);
    IF (j >= 0) & ~Full(s, j, len - j) THEN s[j] := 0X END
  END Truncate;

  (* Decode s into r. n is the runes decoded, each maximal invalid subpart
     giving one error; it stops at the end of s or when r is full, and
     puts 0 after the last rune if there is room. *)
  PROCEDURE ToRunes*(s-: ARRAY OF CHAR; VAR r: ARRAY OF Rune; VAR n: LONGINT);
    VAR i, len: LONGINT; ok: BOOLEAN;
  BEGIN
    i := 0; n := 0; len := Length(s);
    WHILE (i < len) & (n < LEN(r)) DO ok := Decode(s, i, r[n]); INC(n) END;
    IF n < LEN(r) THEN r[n] := 0 END
  END ToRunes;

  (* Encode r[0..n-1] into s, with a 0X after it. FALSE if a rune is not
     ValidRune, which is written as error, or if s is too small, when it
     holds the runes that fit. *)
  PROCEDURE FromRunes*(r-: ARRAY OF Rune; n: LONGINT; VAR s: ARRAY OF CHAR): BOOLEAN;
    VAR i, k: LONGINT; x: Rune; ok, done: BOOLEAN;
  BEGIN
    ASSERT((n >= 0) & (n <= LEN(r)), 20);
    ok := TRUE; i := 0;
    IF LEN(s) = 0 THEN RETURN n = 0 END;
    FOR k := 0 TO n - 1 DO
      x := r[k];
      IF ~ValidRune(x) THEN x := error; ok := FALSE END;
      IF i + Size(x) >= LEN(s) THEN s[i] := 0X; RETURN FALSE END;
      done := Encode(x, s, i)
    END;
    s[i] := 0X;
    RETURN ok
  END FromRunes;

END Utf8.
