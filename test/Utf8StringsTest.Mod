MODULE Utf8StringsTest;
(* Tests of Utf8Strings. The strings are written in ASCII: <XXXX> is the
   rune U+XXXX and {XX} the byte XX, and the output shows them the same
   way (test/Escapes.Mod). The expected output was checked by hand
   against SpecialCasing.txt and CaseFolding.txt, and its language-free
   case mappings against CPython's str.upper, lower, title and casefold.
   They differ only on "o'neil": CPython's title case starts a word
   after the apostrophe. *)

  IMPORT Utf8, Unicode, Utf8Strings, Out, Escapes;

  CONST
    upper = 0; lower = 1; title = 2; fold = 3;

  TYPE
    Text = ARRAY 64 OF CHAR;

  PROCEDURE ShowLanguage(language: INTEGER);
  BEGIN
    CASE language OF
      Unicode.noLanguage: Out.String("none")
    | Unicode.turkish: Out.String("tr")
    | Unicode.azeri: Out.String("az")
    | Unicode.lithuanian: Out.String("lt")
    END
  END ShowLanguage;

  (* kind of t in language, into d; the line gives the result, whether
     it fit, and the ...Length companion *)
  PROCEDURE MapInto(kind: INTEGER; t: ARRAY OF CHAR; language: INTEGER; VAR d: ARRAY OF CHAR);
    VAR s: Text; ok: BOOLEAN; n: LONGINT;
  BEGIN
    Escapes.Make(t, s);
    CASE kind OF
      upper: Out.String("upper "); ok := Utf8Strings.ToUpper(s, d, language);
        n := Utf8Strings.UpperLength(s, language)
    | lower: Out.String("lower "); ok := Utf8Strings.ToLower(s, d, language);
        n := Utf8Strings.LowerLength(s, language)
    | title: Out.String("title "); ok := Utf8Strings.ToTitle(s, d, language);
        n := Utf8Strings.TitleLength(s, language)
    | fold: Out.String("fold "); ok := Utf8Strings.Fold(s, d, language);
        n := Utf8Strings.FoldLength(s, language)
    END;
    ShowLanguage(language); Out.Char(" "); Escapes.Show(s); Out.String(" -> "); Escapes.Show(d);
    Out.Char(" "); Escapes.Bool(ok); Out.Char(" "); Out.Int(n, 0); Out.Ln
  END MapInto;

  PROCEDURE Map(kind: INTEGER; t: ARRAY OF CHAR; language: INTEGER);
    VAR d: Text;
  BEGIN
    MapInto(kind, t, language, d)
  END Map;

  PROCEDURE CaseMapping;
    CONST none = Unicode.noLanguage; tr = Unicode.turkish; az = Unicode.azeri;
      lt = Unicode.lithuanian;
    VAR small: ARRAY 4 OF CHAR;
  BEGIN
    Map(upper, "", none);
    Map(upper, "stra<00DF>e", none);
    Map(upper, "<FB03>", none);
    Map(upper, "<0149>", none);
    Map(upper, "<1F80>", none);
    Map(upper, "<0390>", none);
    Map(upper, "i", none);
    Map(upper, "i", tr);
    Map(upper, "i", az);
    Map(upper, "<0131>", tr);
    Map(upper, "i<0307>", lt);
    Map(upper, "i<0307>", none);
    Map(upper, "a{FF}b{E2}{82}c", none);
    MapInto(upper, "ab<00E9>", none, small);
    MapInto(upper, "<00DF><00DF>", none, small);

    Map(lower, "<03A3><039F><03A3>", none);
    Map(lower, "<03A3>", none);
    Map(lower, "A<03A3>.", none);
    Map(lower, "A<03A3>b", none);
    Map(lower, "A<03A3>'b", none);
    Map(lower, "A'<03A3>", none);
    Map(lower, "<0130>", none);
    Map(lower, "<0130>", tr);
    Map(lower, "I", tr);
    Map(lower, "I", az);
    Map(lower, "I<0307>", tr);
    Map(lower, "I<0316><0307>", tr);
    Map(lower, "I<0300><0307>", tr);
    Map(lower, "I<0307>", none);
    Map(lower, "I", lt);
    Map(lower, "I<0300>", lt);
    Map(lower, "I<0328><0300>", lt);
    Map(lower, "<00CC>", lt);
    Map(lower, "J<0301>", lt);
    Map(lower, "<012E><0301>", lt);
    Map(lower, "<00CC>", none);

    Map(title, "hello wORLD", none);
    Map(title, "o'neil mcdonald-smith", none);
    Map(title, "<01C6>ungla", none);
    Map(title, "<FB03>x <00DF>a", none);
    Map(title, "<1F80>", none);
    Map(title, "istanbul", tr);
    Map(title, "<24D0>bc", none);

    Map(fold, "Stra<00DF>e", none);
    Map(fold, "<1E9E>", none);
    Map(fold, "<03A3><03C2>", none);
    Map(fold, "I<0130>", none);
    Map(fold, "I<0130>", tr);
    Map(fold, "I<0130>", lt)
  END CaseMapping;

  (* r in hex, or a negative r in decimal *)
  PROCEDURE Hex(r: Utf8.Rune);
  BEGIN
    IF r >= 0 THEN Escapes.Hex(r, 4) ELSE Out.Int(r, 0) END
  END Hex;

  (* kind of the rune r alone, by UpperRunes and the rest *)
  PROCEDURE Runes(kind: INTEGER; r: Utf8.Rune);
    VAR m: ARRAY Utf8Strings.longestMapping OF Utf8.Rune; n, k: INTEGER;
  BEGIN
    CASE kind OF
      upper: Out.String("upper runes "); n := Utf8Strings.UpperRunes(r, m)
    | lower: Out.String("lower runes "); n := Utf8Strings.LowerRunes(r, m)
    | title: Out.String("title runes "); n := Utf8Strings.TitleRunes(r, m)
    | fold: Out.String("fold runes "); n := Utf8Strings.FoldRunes(r, m)
    END;
    Hex(r); Out.String(" ->");
    FOR k := 0 TO n - 1 DO Out.Char(" "); Hex(m[k]) END;
    Out.Ln
  END Runes;

  (* The context-free full mappings: SpecialCasing's lines with no
     condition and CaseFolding's F, never a language's rule or
     Final_Sigma *)
  PROCEDURE FullRunes;
  BEGIN
    Runes(upper, 61H); Runes(upper, 0DFH); Runes(title, 0DFH); Runes(lower, 0DFH);
    Runes(fold, 0DFH); Runes(lower, 1E9EH); Runes(fold, 1E9EH);
    Runes(upper, 0FB03H); Runes(title, 0FB03H); Runes(fold, 0FB03H);
    Runes(upper, 149H); Runes(upper, 390H); Runes(upper, 1F80H); Runes(title, 1F80H);
    Runes(lower, 130H); Runes(fold, 130H); Runes(upper, 69H); Runes(lower, 49H);
    Runes(fold, 49H); Runes(lower, 3A3H); Runes(fold, 3C2H); Runes(upper, 3C2H);
    Runes(title, 1C6H); Runes(upper, 1C5H); Runes(lower, 1C5H);
    Runes(upper, 4E16H); Runes(upper, -1); Runes(lower, 110000H)
  END FullRunes;

  PROCEDURE Compare(a, b: ARRAY OF CHAR; language: INTEGER);
    VAR s, t: Text;
  BEGIN
    Escapes.Make(a, s); Escapes.Make(b, t);
    Out.String("compare "); ShowLanguage(language); Out.Char(" ");
    Escapes.Show(s); Out.Char(" "); Escapes.Show(t); Out.Char(" ");
    Out.Int(Utf8Strings.CompareFold(s, t, language), 0); Out.Char(" ");
    Escapes.Bool(Utf8Strings.EqualFold(s, t, language)); Out.Ln
  END Compare;

  PROCEDURE Comparison;
    CONST none = Unicode.noLanguage; tr = Unicode.turkish;
  BEGIN
    Compare("STRASSE", "stra<00DF>e", none);
    Compare("<03A3>", "<03C2>", none);
    Compare("K", "<212A>", none);
    Compare("I", "i", none);
    Compare("I", "i", tr);
    Compare("I", "<0131>", tr);
    Compare("<0130>", "i", tr);
    Compare("abc", "ABC", none);
    Compare("abc", "abd", none);
    Compare("B", "a", none);
    Compare("ab", "abc", none);
    Compare("abc", "AB", none);
    Compare("<00DF>", "ss", none);
    Compare("<00DF>", "st", none);
    Compare("{FF}", "a", none);
    Compare("a{FF}", "A{FF}", none);
    Compare("a{FF}", "a{FE}", none);
    Compare("", "", none)
  END Comparison;

  PROCEDURE Searching;
    VAR s, p: Text;
  BEGIN
    Escapes.Make("a<00E9>b<00E9>c", s); Escapes.Show(s); Out.Ln;
    Out.String("IndexRune <00E9> "); Out.Int(Utf8Strings.IndexRune(s, 0E9H), 0); Out.Ln;
    Out.String("LastIndexRune <00E9> "); Out.Int(Utf8Strings.LastIndexRune(s, 0E9H), 0); Out.Ln;
    Out.String("IndexRune z "); Out.Int(Utf8Strings.IndexRune(s, ORD("z")), 0); Out.Ln;
    Out.String("LastIndexRune z "); Out.Int(Utf8Strings.LastIndexRune(s, ORD("z")), 0); Out.Ln;
    Out.String("ContainsRune b "); Escapes.Bool(Utf8Strings.ContainsRune(s, ORD("b"))); Out.Ln;
    Out.String("ContainsRune z "); Escapes.Bool(Utf8Strings.ContainsRune(s, ORD("z"))); Out.Ln;
    Escapes.Make("b<00E9>", p);
    Out.String("Index b<00E9> "); Out.Int(Utf8Strings.Index(s, p), 0); Out.Ln;
    Escapes.Make("<00E9>c", p);
    Out.String("Index <00E9>c "); Out.Int(Utf8Strings.Index(s, p), 0); Out.Ln;
    Out.String("Index empty "); Out.Int(Utf8Strings.Index(s, ""), 0); Out.Ln;
    Out.String("Index cd "); Out.Int(Utf8Strings.Index(s, "cd"), 0); Out.Ln;
    Out.String("Index in empty "); Out.Int(Utf8Strings.Index("", "a"), 0); Out.Ln;
    Escapes.Make("a{FF}b{E2}{82}", s); Escapes.Show(s); Out.Ln;
    Out.String("IndexRune error "); Out.Int(Utf8Strings.IndexRune(s, Utf8.error), 0); Out.Ln;
    Out.String("LastIndexRune error "); Out.Int(Utf8Strings.LastIndexRune(s, Utf8.error), 0); Out.Ln
  END Searching;

  PROCEDURE Trim(t: ARRAY OF CHAR);
    VAR s: Text;
  BEGIN
    Escapes.Make(t, s); Out.String("trim "); Escapes.Show(s); Out.String(" -> ");
    Utf8Strings.TrimSpace(s); Escapes.Show(s); Out.Ln
  END Trim;

  PROCEDURE Fields(t: ARRAY OF CHAR);
    VAR s: Text; i, start, end: LONGINT;
  BEGIN
    Escapes.Make(t, s); Out.String("fields "); Escapes.Show(s); Out.Ln;
    i := 0;
    WHILE Utf8Strings.NextField(s, i, start, end) DO
      Out.Char(" "); Out.Int(start, 0); Out.Char(" "); Out.Int(end, 0); Out.Char(" ");
      WHILE start < end DO Out.Char(s[start]); INC(start) END;
      Out.Ln
    END
  END Fields;

  PROCEDURE Spaces;
  BEGIN
    Trim("<3000> a b<00A0>{09}");
    Trim("   ");
    Trim("");
    Trim("x");
    Trim("{85}x{FF} ");
    Fields("  one two<3000>three  ");
    Fields("");
    Fields(" <2028> ");
    Fields("a")
  END Spaces;

  PROCEDURE ExtractInto(t: ARRAY OF CHAR; pos, n: LONGINT; VAR d: ARRAY OF CHAR);
    VAR s: Text; ok: BOOLEAN;
  BEGIN
    Escapes.Make(t, s); ok := Utf8Strings.Extract(s, pos, n, d);
    Out.String("extract "); Escapes.Show(s); Out.Char(" "); Out.Int(pos, 0); Out.Char(" "); Out.Int(n, 0);
    Out.String(" -> "); Escapes.Show(d); Out.Char(" "); Escapes.Bool(ok); Out.Ln
  END ExtractInto;

  PROCEDURE Delete(t: ARRAY OF CHAR; pos, n: LONGINT);
    VAR s: Text;
  BEGIN
    Escapes.Make(t, s); Out.String("delete "); Escapes.Show(s); Out.Char(" "); Out.Int(pos, 0); Out.Char(" ");
    Out.Int(n, 0); Out.String(" -> "); Utf8Strings.Delete(s, pos, n); Escapes.Show(s); Out.Ln
  END Delete;

  PROCEDURE InsertInto(source, t: ARRAY OF CHAR; pos: LONGINT; VAR s: ARRAY OF CHAR);
    VAR u: Text; ok: BOOLEAN;
  BEGIN
    Escapes.Make(source, u); Escapes.Make(t, s);
    Out.String("insert "); Escapes.Show(u); Out.Char(" "); Out.Int(pos, 0); Out.Char(" "); Escapes.Show(s);
    ok := Utf8Strings.Insert(u, pos, s);
    Out.String(" -> "); Escapes.Show(s); Out.Char(" "); Escapes.Bool(ok); Out.Ln
  END InsertInto;

  PROCEDURE Positions;
    VAR d: Text; small: ARRAY 4 OF CHAR; four: ARRAY 4 OF CHAR;
  BEGIN
    ExtractInto("h<00E9>llo<4E16>", 1, 3, d);
    ExtractInto("h<00E9>llo<4E16>", 4, 10, d);
    ExtractInto("h<00E9>llo<4E16>", 10, 2, d);
    ExtractInto("h<00E9>llo<4E16>", 0, 0, d);
    ExtractInto("h<00E9>llo<4E16>", 0, 3, small);
    ExtractInto("a{E2}{82}b", 1, 1, d);
    Delete("h<00E9>llo<4E16>", 1, 2);
    Delete("h<00E9>llo<4E16>", 3, 100);
    Delete("h<00E9>llo<4E16>", 6, 1);
    Delete("h<00E9>llo<4E16>", 0, 0);
    InsertInto("<4E16>", "h<00E9>llo", 1, d);
    InsertInto("!", "h<00E9>llo", 100, d);
    InsertInto("!", "", 0, d);
    InsertInto("cd", "ab", 1, four);
    InsertInto("c", "ab", 1, four)
  END Positions;

  PROCEDURE ValidInto(t: ARRAY OF CHAR; VAR d: ARRAY OF CHAR);
    VAR s: Text; ok: BOOLEAN;
  BEGIN
    Escapes.Make(t, s); ok := Utf8Strings.ToValid(s, d);
    Out.String("valid "); Escapes.Show(s); Out.String(" -> "); Escapes.Show(d); Out.Char(" "); Escapes.Bool(ok);
    Out.Char(" "); Out.Int(Utf8Strings.ValidLength(s), 0); Out.Ln
  END ValidInto;

  PROCEDURE Repair;
    VAR d: Text; small: ARRAY 5 OF CHAR;
  BEGIN
    ValidInto("a{FF}b{E2}{82}c", d);
    ValidInto("{F0}{9F}", d);
    ValidInto("{C0}{80}", d);
    ValidInto("{ED}{A0}{80}", d);
    ValidInto("<10FFFF>", d);
    ValidInto("ab{FF}", small)
  END Repair;

BEGIN
  CaseMapping;
  FullRunes;
  Comparison;
  Searching;
  Spaces;
  Positions;
  Repair
END Utf8StringsTest.
