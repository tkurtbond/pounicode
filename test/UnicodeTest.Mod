MODULE UnicodeTest;
(* Tests of Unicode over every code point. The expected output is
   written by tools/unicode-expected.py from the UCD (make data), apart
   from the generator: each property as runs of equal value, the
   predicates that follow from the category as counts, every simple
   mapping that is not the identity, and the language mappings. *)

  IMPORT Utf8, Unicode, Out;

  CONST
    categoryNames = "CnLuLlLtLmLoMnMcMeNdNlNoPcPdPsPePiPfPoSmScSkSoZsZlZpCcCfCsCo";

  TYPE
    Value = PROCEDURE (r: Utf8.Rune): INTEGER;
    Predicate = PROCEDURE (r: Utf8.Rune): BOOLEAN;
    Show = PROCEDURE (value: INTEGER);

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

  PROCEDURE ShowCategory(c: INTEGER);
    VAR names: ARRAY 61 OF CHAR;
  BEGIN
    names := categoryNames;
    Out.Char(names[2 * c]); Out.Char(names[2 * c + 1])
  END ShowCategory;

  PROCEDURE ShowScript(s: INTEGER);
    VAR name: ARRAY 32 OF CHAR;
  BEGIN
    Unicode.ScriptName(s, name); Out.String(name)
  END ShowScript;

  PROCEDURE ShowWidth(w: INTEGER);
  BEGIN
    CASE w OF
      Unicode.widthN: Out.String("N")
    | Unicode.widthA: Out.String("A")
    | Unicode.widthH: Out.String("H")
    | Unicode.widthW: Out.String("W")
    | Unicode.widthF: Out.String("F")
    | Unicode.widthNa: Out.String("Na")
    END
  END ShowWidth;

  PROCEDURE Range(lo, hi: Utf8.Rune);
  BEGIN
    Hex(lo, 4); Out.String(".."); Hex(hi, 4)
  END Range;

  (* The runs of equal value over every code point *)
  PROCEDURE Runs(value: Value; show: Show);
    VAR r, start: Utf8.Rune; v, current: INTEGER;
  BEGIN
    start := 0; current := value(0); r := 1;
    WHILE r <= Utf8.maxRune DO
      v := value(r);
      IF v # current THEN
        Range(start, r - 1); Out.Char(" "); show(current); Out.Ln;
        start := r; current := v
      END;
      INC(r)
    END;
    Range(start, Utf8.maxRune); Out.Char(" "); show(current); Out.Ln
  END Runs;

  (* The ranges where p holds *)
  PROCEDURE Ranges(p: Predicate);
    VAR r, start: Utf8.Rune; in: BOOLEAN;
  BEGIN
    in := FALSE; r := 0;
    WHILE r <= Utf8.maxRune DO
      IF p(r) # in THEN
        IF in THEN Range(start, r - 1); Out.Char(" "); Out.Ln ELSE start := r END;
        in := ~in
      END;
      INC(r)
    END;
    IF in THEN Range(start, Utf8.maxRune); Out.Char(" "); Out.Ln END
  END Ranges;

  PROCEDURE Count(name: ARRAY OF CHAR; p: Predicate);
    VAR r: Utf8.Rune; n: LONGINT;
  BEGIN
    n := 0;
    FOR r := 0 TO Utf8.maxRune DO IF p(r) THEN INC(n) END END;
    Out.String(name); Out.Char(" "); Out.Int(n, 0); Out.Ln
  END Count;

  PROCEDURE Field(key: CHAR; m: Utf8.Rune);
  BEGIN
    Out.Char(" "); Out.Char(key); Out.Char(":"); Hex(m, 4)
  END Field;

  PROCEDURE Mappings;
    VAR r, u, l, t, f: Utf8.Rune;
  BEGIN
    Out.String("mappings"); Out.Ln;
    FOR r := 0 TO Utf8.maxRune DO
      u := Unicode.ToUpper(r); l := Unicode.ToLower(r);
      t := Unicode.ToTitle(r); f := Unicode.Fold(r);
      IF (u # r) OR (l # r) OR (t # r) OR (f # r) THEN
        Hex(r, 4);
        IF u # r THEN Field("u", u) END;
        IF l # r THEN Field("l", l) END;
        IF t # r THEN Field("t", t) END;
        IF f # r THEN Field("f", f) END;
        Out.Ln
      END
    END
  END Mappings;

  PROCEDURE Languages;
    VAR language: INTEGER; k: LONGINT; r: Utf8.Rune;
    TYPE Runes = ARRAY 8 OF Utf8.Rune;
    CONST runes = Runes{49H, 69H, 130H, 131H, 4AH, 0CCH, 307H, 3A3H};
  BEGIN
    Out.String("languages"); Out.Ln;
    FOR language := Unicode.noLanguage TO Unicode.lithuanian DO
      FOR k := 0 TO LEN(runes) - 1 DO
        r := runes[k];
        CASE language OF
          Unicode.noLanguage: Out.String("none")
        | Unicode.turkish: Out.String("turkish")
        | Unicode.azeri: Out.String("azeri")
        | Unicode.lithuanian: Out.String("lithuanian")
        END;
        Out.Char(" "); Hex(r, 4);
        Field("u", Unicode.ToUpperIn(r, language));
        Field("l", Unicode.ToLowerIn(r, language));
        Field("t", Unicode.ToTitleIn(r, language));
        Field("f", Unicode.FoldIn(r, language));
        Out.Ln
      END
    END
  END Languages;

  PROCEDURE Outside;
    VAR k: LONGINT; r: Utf8.Rune; name: ARRAY 8 OF CHAR;
    TYPE Runes = ARRAY 3 OF Utf8.Rune;
    CONST runes = Runes{-1, 110000H, MAX(Utf8.Rune)};
  BEGIN
    FOR k := 0 TO LEN(runes) - 1 DO
      r := runes[k];
      Out.String("outside "); Out.Int(r, 0); Out.Char(" ");
      ShowCategory(Unicode.Category(r)); Out.Char(" ");
      ShowScript(Unicode.Script(r)); Out.Char(" ");
      ShowWidth(Unicode.EastAsianWidth(r)); Out.Char(" ");
      Bool(Unicode.IsLetter(r) OR Unicode.IsSpace(r) OR Unicode.IsUppercase(r)
        OR Unicode.IsAlphabetic(r) OR Unicode.IsIDContinue(r));
      Out.Char(" "); Bool(Unicode.IsPrint(r) OR Unicode.IsControl(r));
      IF (Unicode.ToUpper(r) = r) & (Unicode.ToLower(r) = r) & (Unicode.ToTitle(r) = r)
        & (Unicode.Fold(r) = r) & (Unicode.FoldIn(r, Unicode.turkish) = r) THEN
        Out.String(" same")
      ELSE
        Out.String(" changed")
      END;
      Out.Ln
    END;
    Out.String("names [");
    name := "x"; Unicode.ScriptName(-1, name); Out.String(name); Out.String("] [");
    name := "x"; Unicode.ScriptName(Unicode.scripts, name); Out.String(name); Out.String("]"); Out.Ln
  END Outside;

  PROCEDURE Scripts;
    VAR s: INTEGER;
  BEGIN
    Out.String("scripts "); Out.Int(Unicode.scripts, 0); Out.Ln;
    FOR s := 0 TO Unicode.scripts - 1 DO Out.Int(s, 0); Out.Char(" "); ShowScript(s); Out.Ln END
  END Scripts;

BEGIN
  Out.String("version "); Out.String(Unicode.version); Out.Ln;
  Out.String("category"); Out.Ln; Runs(Unicode.Category, ShowCategory);
  Scripts;
  Out.String("script"); Out.Ln; Runs(Unicode.Script, ShowScript);
  Out.String("width"); Out.Ln; Runs(Unicode.EastAsianWidth, ShowWidth);
  Out.String("property White_Space"); Out.Ln; Ranges(Unicode.IsSpace);
  Out.String("property Alphabetic"); Out.Ln; Ranges(Unicode.IsAlphabetic);
  Out.String("property Uppercase"); Out.Ln; Ranges(Unicode.IsUppercase);
  Out.String("property Lowercase"); Out.Ln; Ranges(Unicode.IsLowercase);
  Out.String("property ID_Start"); Out.Ln; Ranges(Unicode.IsIDStart);
  Out.String("property ID_Continue"); Out.Ln; Ranges(Unicode.IsIDContinue);
  Count("letter", Unicode.IsLetter);
  Count("digit", Unicode.IsDigit);
  Count("number", Unicode.IsNumber);
  Count("upper", Unicode.IsUpper);
  Count("lower", Unicode.IsLower);
  Count("title", Unicode.IsTitle);
  Count("mark", Unicode.IsMark);
  Count("punct", Unicode.IsPunct);
  Count("symbol", Unicode.IsSymbol);
  Count("control", Unicode.IsControl);
  Count("graphic", Unicode.IsGraphic);
  Count("print", Unicode.IsPrint);
  Mappings;
  Languages;
  Outside
END UnicodeTest.
