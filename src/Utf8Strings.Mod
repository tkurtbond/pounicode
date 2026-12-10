MODULE Utf8Strings;
(* Whole UTF-8 strings (docs/developer/unicode-library.md, section 5.4):
   full case mapping, comparison without case, searching, trimming,
   positions counted in runes, and repair.

   src/Utf8Strings.Mod is generated: tools/unicode-tables.py writes it
   from tools/Utf8Strings.Mod.in and the Unicode Character Database.
   Edit the template, not src/Utf8Strings.Mod, and run make tables.

   A string ends at its first 0X or at the end of its array. A procedure
   that writes a result to d replaces what d held and ends it with a 0X;
   it returns FALSE when the result and the 0X do not fit, and d then
   holds the runes that do. Each has a companion, ...Length, that gives
   the bytes the result needs, not counting the 0X. The source and the
   destination must be different arrays.

   Case mapping uses SpecialCasing.txt as well as the simple mappings, so
   a rune can become several (U+00DF to SS) or none. Its conditions are
   tested against the source string: final sigma for every language, and
   the turkish, azeri and lithuanian rules for those languages. Bytes
   that are not UTF-8 pass through unchanged.

   UpperRunes, LowerRunes, TitleRunes and FoldRunes map one rune alone,
   with no condition tested, so text in pieces can be mapped a piece at
   a time.

   ASSERT numbers:
     20  a position or a count below 0
     21  the source and the destination are the same array
     22  an array for a rune's mapping shorter than longestMapping *)

  IMPORT SYSTEM, Utf8, Unicode;

  CONST
    version = "18.0.0";  (* of the tables *)

    upper = 0;
    lower = 1;
    title = 2;
    fold = 3;

    (* conditions; Not_X is -X *)
    finalSigma = 1;
    afterSoftDotted = 2;
    moreAbove = 3;
    beforeDot = 4;
    afterI = 5;
    longestSpecial = 3;  (* runes *)

    (* The most runes UpperRunes, LowerRunes, TitleRunes and FoldRunes
       give for one *)
    longestMapping* = longestSpecial;

    (* What NextFolded gives at the end of a string. A byte of invalid
       input gives ORD(byte) - 256, from -128 to -1. *)
    endOfText = -1000;

  TYPE
    Mapping = ARRAY longestSpecial OF Utf8.Rune;

    (* rune maps to mapping[0..length-1] for kind, in language (0: in
       every language), when condition holds (0: always) *)
    Special = RECORD
      rune: Utf8.Rune;
      kind, language, condition, length: INTEGER;
      mapping: Mapping
    END;
    Specials = ARRAY 281 OF Special;
    CaseIgnorable = ARRAY 936 OF Utf8.Rune;
    SoftDotted = ARRAY 72 OF Utf8.Rune;
    CombiningRuns = ARRAY 630 OF Utf8.Rune;

    (* A string's full case folding, a rune at a time *)
    Folder = RECORD
      i, end: LONGINT;          (* the next byte, and the string's end *)
      runes: Mapping;           (* runes[k..n-1] are still to come *)
      k, n: INTEGER;
      byte, bytesEnd: LONGINT   (* invalid bytes still to come *)
    END;

  CONST
    (* specials is sorted by rune and kind, with a language's entries
       before the general ones. The other tables are as Unicode's: the
       start and end + 1 of each range, or lo * 256 + value for each run. *)
  specials = Specials{
    Special{rune := 49H, kind := 1, language := 3, condition := 3, length := 2, mapping := Mapping{69H, 307H, 0H}},
    Special{rune := 49H, kind := 1, language := 1, condition := -4, length := 1, mapping := Mapping{131H, 0H, 0H}},
    Special{rune := 49H, kind := 1, language := 2, condition := -4, length := 1, mapping := Mapping{131H, 0H, 0H}},
    Special{rune := 49H, kind := 3, language := 1, condition := 0, length := 1, mapping := Mapping{131H, 0H, 0H}},
    Special{rune := 49H, kind := 3, language := 2, condition := 0, length := 1, mapping := Mapping{131H, 0H, 0H}},
    Special{rune := 4AH, kind := 1, language := 3, condition := 3, length := 2, mapping := Mapping{6AH, 307H, 0H}},
    Special{rune := 69H, kind := 0, language := 1, condition := 0, length := 1, mapping := Mapping{130H, 0H, 0H}},
    Special{rune := 69H, kind := 0, language := 2, condition := 0, length := 1, mapping := Mapping{130H, 0H, 0H}},
    Special{rune := 69H, kind := 2, language := 1, condition := 0, length := 1, mapping := Mapping{130H, 0H, 0H}},
    Special{rune := 69H, kind := 2, language := 2, condition := 0, length := 1, mapping := Mapping{130H, 0H, 0H}},
    Special{rune := 0CCH, kind := 1, language := 3, condition := 0, length := 3, mapping := Mapping{69H, 307H, 300H}},
    Special{rune := 0CDH, kind := 1, language := 3, condition := 0, length := 3, mapping := Mapping{69H, 307H, 301H}},
    Special{rune := 0DFH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 53H, 0H}},
    Special{rune := 0DFH, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 73H, 0H}},
    Special{rune := 0DFH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{73H, 73H, 0H}},
    Special{rune := 128H, kind := 1, language := 3, condition := 0, length := 3, mapping := Mapping{69H, 307H, 303H}},
    Special{rune := 12EH, kind := 1, language := 3, condition := 3, length := 2, mapping := Mapping{12FH, 307H, 0H}},
    Special{rune := 130H, kind := 1, language := 1, condition := 0, length := 1, mapping := Mapping{69H, 0H, 0H}},
    Special{rune := 130H, kind := 1, language := 2, condition := 0, length := 1, mapping := Mapping{69H, 0H, 0H}},
    Special{rune := 130H, kind := 1, language := 0, condition := 0, length := 2, mapping := Mapping{69H, 307H, 0H}},
    Special{rune := 130H, kind := 3, language := 1, condition := 0, length := 1, mapping := Mapping{69H, 0H, 0H}},
    Special{rune := 130H, kind := 3, language := 2, condition := 0, length := 1, mapping := Mapping{69H, 0H, 0H}},
    Special{rune := 130H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{69H, 307H, 0H}},
    Special{rune := 149H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{2BCH, 4EH, 0H}},
    Special{rune := 149H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{2BCH, 4EH, 0H}},
    Special{rune := 149H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{2BCH, 6EH, 0H}},
    Special{rune := 1F0H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{4AH, 30CH, 0H}},
    Special{rune := 1F0H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{4AH, 30CH, 0H}},
    Special{rune := 1F0H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{6AH, 30CH, 0H}},
    Special{rune := 307H, kind := 0, language := 3, condition := 2, length := 0, mapping := Mapping{0H, 0H, 0H}},
    Special{rune := 307H, kind := 1, language := 1, condition := 5, length := 0, mapping := Mapping{0H, 0H, 0H}},
    Special{rune := 307H, kind := 1, language := 2, condition := 5, length := 0, mapping := Mapping{0H, 0H, 0H}},
    Special{rune := 307H, kind := 2, language := 3, condition := 2, length := 0, mapping := Mapping{0H, 0H, 0H}},
    Special{rune := 390H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 301H}},
    Special{rune := 390H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 301H}},
    Special{rune := 390H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3B9H, 308H, 301H}},
    Special{rune := 3A3H, kind := 1, language := 0, condition := 1, length := 1, mapping := Mapping{3C2H, 0H, 0H}},
    Special{rune := 3B0H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 301H}},
    Special{rune := 3B0H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 301H}},
    Special{rune := 3B0H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C5H, 308H, 301H}},
    Special{rune := 587H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{535H, 552H, 0H}},
    Special{rune := 587H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{535H, 582H, 0H}},
    Special{rune := 587H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{565H, 582H, 0H}},
    Special{rune := 1E96H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{48H, 331H, 0H}},
    Special{rune := 1E96H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{48H, 331H, 0H}},
    Special{rune := 1E96H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{68H, 331H, 0H}},
    Special{rune := 1E97H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{54H, 308H, 0H}},
    Special{rune := 1E97H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{54H, 308H, 0H}},
    Special{rune := 1E97H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{74H, 308H, 0H}},
    Special{rune := 1E98H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{57H, 30AH, 0H}},
    Special{rune := 1E98H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{57H, 30AH, 0H}},
    Special{rune := 1E98H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{77H, 30AH, 0H}},
    Special{rune := 1E99H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{59H, 30AH, 0H}},
    Special{rune := 1E99H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{59H, 30AH, 0H}},
    Special{rune := 1E99H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{79H, 30AH, 0H}},
    Special{rune := 1E9AH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{41H, 2BEH, 0H}},
    Special{rune := 1E9AH, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{41H, 2BEH, 0H}},
    Special{rune := 1E9AH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{61H, 2BEH, 0H}},
    Special{rune := 1E9EH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{73H, 73H, 0H}},
    Special{rune := 1F50H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{3A5H, 313H, 0H}},
    Special{rune := 1F50H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{3A5H, 313H, 0H}},
    Special{rune := 1F50H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3C5H, 313H, 0H}},
    Special{rune := 1F52H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 313H, 300H}},
    Special{rune := 1F52H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 313H, 300H}},
    Special{rune := 1F52H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C5H, 313H, 300H}},
    Special{rune := 1F54H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 313H, 301H}},
    Special{rune := 1F54H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 313H, 301H}},
    Special{rune := 1F54H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C5H, 313H, 301H}},
    Special{rune := 1F56H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 313H, 342H}},
    Special{rune := 1F56H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 313H, 342H}},
    Special{rune := 1F56H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C5H, 313H, 342H}},
    Special{rune := 1F80H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F08H, 399H, 0H}},
    Special{rune := 1F80H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F00H, 3B9H, 0H}},
    Special{rune := 1F81H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F09H, 399H, 0H}},
    Special{rune := 1F81H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F01H, 3B9H, 0H}},
    Special{rune := 1F82H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0AH, 399H, 0H}},
    Special{rune := 1F82H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F02H, 3B9H, 0H}},
    Special{rune := 1F83H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0BH, 399H, 0H}},
    Special{rune := 1F83H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F03H, 3B9H, 0H}},
    Special{rune := 1F84H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0CH, 399H, 0H}},
    Special{rune := 1F84H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F04H, 3B9H, 0H}},
    Special{rune := 1F85H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0DH, 399H, 0H}},
    Special{rune := 1F85H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F05H, 3B9H, 0H}},
    Special{rune := 1F86H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0EH, 399H, 0H}},
    Special{rune := 1F86H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F06H, 3B9H, 0H}},
    Special{rune := 1F87H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0FH, 399H, 0H}},
    Special{rune := 1F87H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F07H, 3B9H, 0H}},
    Special{rune := 1F88H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F08H, 399H, 0H}},
    Special{rune := 1F88H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F00H, 3B9H, 0H}},
    Special{rune := 1F89H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F09H, 399H, 0H}},
    Special{rune := 1F89H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F01H, 3B9H, 0H}},
    Special{rune := 1F8AH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0AH, 399H, 0H}},
    Special{rune := 1F8AH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F02H, 3B9H, 0H}},
    Special{rune := 1F8BH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0BH, 399H, 0H}},
    Special{rune := 1F8BH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F03H, 3B9H, 0H}},
    Special{rune := 1F8CH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0CH, 399H, 0H}},
    Special{rune := 1F8CH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F04H, 3B9H, 0H}},
    Special{rune := 1F8DH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0DH, 399H, 0H}},
    Special{rune := 1F8DH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F05H, 3B9H, 0H}},
    Special{rune := 1F8EH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0EH, 399H, 0H}},
    Special{rune := 1F8EH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F06H, 3B9H, 0H}},
    Special{rune := 1F8FH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F0FH, 399H, 0H}},
    Special{rune := 1F8FH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F07H, 3B9H, 0H}},
    Special{rune := 1F90H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F28H, 399H, 0H}},
    Special{rune := 1F90H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F20H, 3B9H, 0H}},
    Special{rune := 1F91H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F29H, 399H, 0H}},
    Special{rune := 1F91H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F21H, 3B9H, 0H}},
    Special{rune := 1F92H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2AH, 399H, 0H}},
    Special{rune := 1F92H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F22H, 3B9H, 0H}},
    Special{rune := 1F93H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2BH, 399H, 0H}},
    Special{rune := 1F93H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F23H, 3B9H, 0H}},
    Special{rune := 1F94H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2CH, 399H, 0H}},
    Special{rune := 1F94H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F24H, 3B9H, 0H}},
    Special{rune := 1F95H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2DH, 399H, 0H}},
    Special{rune := 1F95H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F25H, 3B9H, 0H}},
    Special{rune := 1F96H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2EH, 399H, 0H}},
    Special{rune := 1F96H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F26H, 3B9H, 0H}},
    Special{rune := 1F97H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2FH, 399H, 0H}},
    Special{rune := 1F97H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F27H, 3B9H, 0H}},
    Special{rune := 1F98H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F28H, 399H, 0H}},
    Special{rune := 1F98H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F20H, 3B9H, 0H}},
    Special{rune := 1F99H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F29H, 399H, 0H}},
    Special{rune := 1F99H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F21H, 3B9H, 0H}},
    Special{rune := 1F9AH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2AH, 399H, 0H}},
    Special{rune := 1F9AH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F22H, 3B9H, 0H}},
    Special{rune := 1F9BH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2BH, 399H, 0H}},
    Special{rune := 1F9BH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F23H, 3B9H, 0H}},
    Special{rune := 1F9CH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2CH, 399H, 0H}},
    Special{rune := 1F9CH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F24H, 3B9H, 0H}},
    Special{rune := 1F9DH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2DH, 399H, 0H}},
    Special{rune := 1F9DH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F25H, 3B9H, 0H}},
    Special{rune := 1F9EH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2EH, 399H, 0H}},
    Special{rune := 1F9EH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F26H, 3B9H, 0H}},
    Special{rune := 1F9FH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F2FH, 399H, 0H}},
    Special{rune := 1F9FH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F27H, 3B9H, 0H}},
    Special{rune := 1FA0H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F68H, 399H, 0H}},
    Special{rune := 1FA0H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F60H, 3B9H, 0H}},
    Special{rune := 1FA1H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F69H, 399H, 0H}},
    Special{rune := 1FA1H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F61H, 3B9H, 0H}},
    Special{rune := 1FA2H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6AH, 399H, 0H}},
    Special{rune := 1FA2H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F62H, 3B9H, 0H}},
    Special{rune := 1FA3H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6BH, 399H, 0H}},
    Special{rune := 1FA3H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F63H, 3B9H, 0H}},
    Special{rune := 1FA4H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6CH, 399H, 0H}},
    Special{rune := 1FA4H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F64H, 3B9H, 0H}},
    Special{rune := 1FA5H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6DH, 399H, 0H}},
    Special{rune := 1FA5H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F65H, 3B9H, 0H}},
    Special{rune := 1FA6H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6EH, 399H, 0H}},
    Special{rune := 1FA6H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F66H, 3B9H, 0H}},
    Special{rune := 1FA7H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6FH, 399H, 0H}},
    Special{rune := 1FA7H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F67H, 3B9H, 0H}},
    Special{rune := 1FA8H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F68H, 399H, 0H}},
    Special{rune := 1FA8H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F60H, 3B9H, 0H}},
    Special{rune := 1FA9H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F69H, 399H, 0H}},
    Special{rune := 1FA9H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F61H, 3B9H, 0H}},
    Special{rune := 1FAAH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6AH, 399H, 0H}},
    Special{rune := 1FAAH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F62H, 3B9H, 0H}},
    Special{rune := 1FABH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6BH, 399H, 0H}},
    Special{rune := 1FABH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F63H, 3B9H, 0H}},
    Special{rune := 1FACH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6CH, 399H, 0H}},
    Special{rune := 1FACH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F64H, 3B9H, 0H}},
    Special{rune := 1FADH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6DH, 399H, 0H}},
    Special{rune := 1FADH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F65H, 3B9H, 0H}},
    Special{rune := 1FAEH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6EH, 399H, 0H}},
    Special{rune := 1FAEH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F66H, 3B9H, 0H}},
    Special{rune := 1FAFH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1F6FH, 399H, 0H}},
    Special{rune := 1FAFH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F67H, 3B9H, 0H}},
    Special{rune := 1FB2H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1FBAH, 399H, 0H}},
    Special{rune := 1FB2H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{1FBAH, 345H, 0H}},
    Special{rune := 1FB2H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F70H, 3B9H, 0H}},
    Special{rune := 1FB3H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{391H, 399H, 0H}},
    Special{rune := 1FB3H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3B1H, 3B9H, 0H}},
    Special{rune := 1FB4H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{386H, 399H, 0H}},
    Special{rune := 1FB4H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{386H, 345H, 0H}},
    Special{rune := 1FB4H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3ACH, 3B9H, 0H}},
    Special{rune := 1FB6H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{391H, 342H, 0H}},
    Special{rune := 1FB6H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{391H, 342H, 0H}},
    Special{rune := 1FB6H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3B1H, 342H, 0H}},
    Special{rune := 1FB7H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{391H, 342H, 399H}},
    Special{rune := 1FB7H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{391H, 342H, 345H}},
    Special{rune := 1FB7H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3B1H, 342H, 3B9H}},
    Special{rune := 1FBCH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{391H, 399H, 0H}},
    Special{rune := 1FBCH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3B1H, 3B9H, 0H}},
    Special{rune := 1FC2H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1FCAH, 399H, 0H}},
    Special{rune := 1FC2H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{1FCAH, 345H, 0H}},
    Special{rune := 1FC2H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F74H, 3B9H, 0H}},
    Special{rune := 1FC3H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{397H, 399H, 0H}},
    Special{rune := 1FC3H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3B7H, 3B9H, 0H}},
    Special{rune := 1FC4H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{389H, 399H, 0H}},
    Special{rune := 1FC4H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{389H, 345H, 0H}},
    Special{rune := 1FC4H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3AEH, 3B9H, 0H}},
    Special{rune := 1FC6H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{397H, 342H, 0H}},
    Special{rune := 1FC6H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{397H, 342H, 0H}},
    Special{rune := 1FC6H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3B7H, 342H, 0H}},
    Special{rune := 1FC7H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{397H, 342H, 399H}},
    Special{rune := 1FC7H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{397H, 342H, 345H}},
    Special{rune := 1FC7H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3B7H, 342H, 3B9H}},
    Special{rune := 1FCCH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{397H, 399H, 0H}},
    Special{rune := 1FCCH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3B7H, 3B9H, 0H}},
    Special{rune := 1FD2H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 300H}},
    Special{rune := 1FD2H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 300H}},
    Special{rune := 1FD2H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3B9H, 308H, 300H}},
    Special{rune := 1FD3H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 301H}},
    Special{rune := 1FD3H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 301H}},
    Special{rune := 1FD3H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3B9H, 308H, 301H}},
    Special{rune := 1FD6H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{399H, 342H, 0H}},
    Special{rune := 1FD6H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{399H, 342H, 0H}},
    Special{rune := 1FD6H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3B9H, 342H, 0H}},
    Special{rune := 1FD7H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 342H}},
    Special{rune := 1FD7H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{399H, 308H, 342H}},
    Special{rune := 1FD7H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3B9H, 308H, 342H}},
    Special{rune := 1FE2H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 300H}},
    Special{rune := 1FE2H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 300H}},
    Special{rune := 1FE2H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C5H, 308H, 300H}},
    Special{rune := 1FE3H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 301H}},
    Special{rune := 1FE3H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 301H}},
    Special{rune := 1FE3H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C5H, 308H, 301H}},
    Special{rune := 1FE4H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{3A1H, 313H, 0H}},
    Special{rune := 1FE4H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{3A1H, 313H, 0H}},
    Special{rune := 1FE4H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3C1H, 313H, 0H}},
    Special{rune := 1FE6H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{3A5H, 342H, 0H}},
    Special{rune := 1FE6H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{3A5H, 342H, 0H}},
    Special{rune := 1FE6H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3C5H, 342H, 0H}},
    Special{rune := 1FE7H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 342H}},
    Special{rune := 1FE7H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A5H, 308H, 342H}},
    Special{rune := 1FE7H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C5H, 308H, 342H}},
    Special{rune := 1FF2H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{1FFAH, 399H, 0H}},
    Special{rune := 1FF2H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{1FFAH, 345H, 0H}},
    Special{rune := 1FF2H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{1F7CH, 3B9H, 0H}},
    Special{rune := 1FF3H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{3A9H, 399H, 0H}},
    Special{rune := 1FF3H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3C9H, 3B9H, 0H}},
    Special{rune := 1FF4H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{38FH, 399H, 0H}},
    Special{rune := 1FF4H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{38FH, 345H, 0H}},
    Special{rune := 1FF4H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3CEH, 3B9H, 0H}},
    Special{rune := 1FF6H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{3A9H, 342H, 0H}},
    Special{rune := 1FF6H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{3A9H, 342H, 0H}},
    Special{rune := 1FF6H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3C9H, 342H, 0H}},
    Special{rune := 1FF7H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{3A9H, 342H, 399H}},
    Special{rune := 1FF7H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{3A9H, 342H, 345H}},
    Special{rune := 1FF7H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{3C9H, 342H, 3B9H}},
    Special{rune := 1FFCH, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{3A9H, 399H, 0H}},
    Special{rune := 1FFCH, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{3C9H, 3B9H, 0H}},
    Special{rune := 0FB00H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{46H, 46H, 0H}},
    Special{rune := 0FB00H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{46H, 66H, 0H}},
    Special{rune := 0FB00H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{66H, 66H, 0H}},
    Special{rune := 0FB01H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{46H, 49H, 0H}},
    Special{rune := 0FB01H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{46H, 69H, 0H}},
    Special{rune := 0FB01H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{66H, 69H, 0H}},
    Special{rune := 0FB02H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{46H, 4CH, 0H}},
    Special{rune := 0FB02H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{46H, 6CH, 0H}},
    Special{rune := 0FB02H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{66H, 6CH, 0H}},
    Special{rune := 0FB03H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{46H, 46H, 49H}},
    Special{rune := 0FB03H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{46H, 66H, 69H}},
    Special{rune := 0FB03H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{66H, 66H, 69H}},
    Special{rune := 0FB04H, kind := 0, language := 0, condition := 0, length := 3, mapping := Mapping{46H, 46H, 4CH}},
    Special{rune := 0FB04H, kind := 2, language := 0, condition := 0, length := 3, mapping := Mapping{46H, 66H, 6CH}},
    Special{rune := 0FB04H, kind := 3, language := 0, condition := 0, length := 3, mapping := Mapping{66H, 66H, 6CH}},
    Special{rune := 0FB05H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 54H, 0H}},
    Special{rune := 0FB05H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 74H, 0H}},
    Special{rune := 0FB05H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{73H, 74H, 0H}},
    Special{rune := 0FB06H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 54H, 0H}},
    Special{rune := 0FB06H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 74H, 0H}},
    Special{rune := 0FB06H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{73H, 74H, 0H}},
    Special{rune := 0FB13H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 546H, 0H}},
    Special{rune := 0FB13H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 576H, 0H}},
    Special{rune := 0FB13H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{574H, 576H, 0H}},
    Special{rune := 0FB14H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 535H, 0H}},
    Special{rune := 0FB14H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 565H, 0H}},
    Special{rune := 0FB14H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{574H, 565H, 0H}},
    Special{rune := 0FB15H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 53BH, 0H}},
    Special{rune := 0FB15H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 56BH, 0H}},
    Special{rune := 0FB15H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{574H, 56BH, 0H}},
    Special{rune := 0FB16H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{54EH, 546H, 0H}},
    Special{rune := 0FB16H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{54EH, 576H, 0H}},
    Special{rune := 0FB16H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{57EH, 576H, 0H}},
    Special{rune := 0FB17H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 53DH, 0H}},
    Special{rune := 0FB17H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{544H, 56DH, 0H}},
    Special{rune := 0FB17H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{574H, 56DH, 0H}},
    Special{rune := 1DF95H, kind := 0, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 53H, 0H}},
    Special{rune := 1DF95H, kind := 2, language := 0, condition := 0, length := 2, mapping := Mapping{53H, 73H, 0H}},
    Special{rune := 1DF95H, kind := 3, language := 0, condition := 0, length := 2, mapping := Mapping{73H, 73H, 0H}}};
  caseIgnorable = CaseIgnorable{
    27H, 28H, 2EH, 2FH, 3AH, 3BH,
    5EH, 5FH, 60H, 61H, 0A8H, 0A9H,
    0ADH, 0AEH, 0AFH, 0B0H, 0B4H, 0B5H,
    0B7H, 0B9H, 2B0H, 370H, 374H, 376H,
    37AH, 37BH, 384H, 386H, 387H, 388H,
    483H, 48AH, 558H, 55AH, 55FH, 560H,
    58BH, 58DH, 591H, 5BEH, 5BFH, 5C0H,
    5C1H, 5C3H, 5C4H, 5C6H, 5C7H, 5CAH,
    5F4H, 5F5H, 600H, 606H, 610H, 61BH,
    61CH, 61DH, 640H, 641H, 64BH, 660H,
    670H, 671H, 6D6H, 6DEH, 6DFH, 6E9H,
    6EAH, 6EEH, 70FH, 710H, 711H, 712H,
    730H, 74BH, 7A6H, 7B1H, 7EBH, 7F6H,
    7FAH, 7FBH, 7FDH, 7FEH, 816H, 82EH,
    859H, 85CH, 888H, 889H, 890H, 892H,
    897H, 8A0H, 8C9H, 903H, 93AH, 93BH,
    93CH, 93DH, 941H, 949H, 94DH, 94EH,
    951H, 958H, 962H, 964H, 971H, 972H,
    981H, 982H, 9BCH, 9BDH, 9C1H, 9C5H,
    9CDH, 9CEH, 9E2H, 9E4H, 9FEH, 9FFH,
    0A01H, 0A03H, 0A3CH, 0A3DH, 0A41H, 0A43H,
    0A47H, 0A49H, 0A4BH, 0A4EH, 0A51H, 0A52H,
    0A70H, 0A72H, 0A75H, 0A76H, 0A81H, 0A83H,
    0ABCH, 0ABDH, 0AC1H, 0AC6H, 0AC7H, 0AC9H,
    0ACDH, 0ACEH, 0AE2H, 0AE4H, 0AFAH, 0B00H,
    0B01H, 0B02H, 0B3CH, 0B3DH, 0B3FH, 0B40H,
    0B41H, 0B45H, 0B4DH, 0B4EH, 0B53H, 0B57H,
    0B62H, 0B64H, 0B82H, 0B83H, 0BC0H, 0BC1H,
    0BCDH, 0BCEH, 0C00H, 0C01H, 0C04H, 0C05H,
    0C3CH, 0C3DH, 0C3EH, 0C41H, 0C46H, 0C49H,
    0C4AH, 0C4EH, 0C55H, 0C57H, 0C62H, 0C64H,
    0C81H, 0C82H, 0CBCH, 0CBDH, 0CBFH, 0CC0H,
    0CC6H, 0CC7H, 0CCCH, 0CCEH, 0CE2H, 0CE4H,
    0D00H, 0D02H, 0D3BH, 0D3DH, 0D41H, 0D45H,
    0D4DH, 0D4EH, 0D62H, 0D64H, 0D81H, 0D82H,
    0DCAH, 0DCBH, 0DD2H, 0DD5H, 0DD6H, 0DD7H,
    0E31H, 0E32H, 0E34H, 0E3BH, 0E46H, 0E4FH,
    0EB1H, 0EB2H, 0EB4H, 0EBDH, 0EC6H, 0EC7H,
    0EC8H, 0ECFH, 0F18H, 0F1AH, 0F35H, 0F36H,
    0F37H, 0F38H, 0F39H, 0F3AH, 0F71H, 0F7FH,
    0F80H, 0F85H, 0F86H, 0F88H, 0F8DH, 0F98H,
    0F99H, 0FBDH, 0FC6H, 0FC7H, 102DH, 1031H,
    1032H, 1038H, 1039H, 103BH, 103DH, 103FH,
    1058H, 105AH, 105EH, 1061H, 1071H, 1075H,
    1082H, 1083H, 1085H, 1087H, 108DH, 108EH,
    109DH, 109EH, 10FCH, 10FDH, 135DH, 1360H,
    1712H, 1715H, 1732H, 1734H, 1752H, 1754H,
    1772H, 1774H, 17B4H, 17B6H, 17B7H, 17BEH,
    17C6H, 17C7H, 17C9H, 17D4H, 17D7H, 17D8H,
    17DDH, 17DEH, 180BH, 1810H, 1843H, 1844H,
    1885H, 1887H, 18A9H, 18AAH, 1920H, 1923H,
    1927H, 1929H, 1932H, 1933H, 1939H, 193CH,
    1A17H, 1A19H, 1A1BH, 1A1CH, 1A56H, 1A57H,
    1A58H, 1A5FH, 1A60H, 1A61H, 1A62H, 1A63H,
    1A65H, 1A6DH, 1A73H, 1A7DH, 1A7FH, 1A80H,
    1AA7H, 1AA8H, 1AB0H, 1AF1H, 1B00H, 1B04H,
    1B34H, 1B35H, 1B36H, 1B3BH, 1B3CH, 1B3DH,
    1B42H, 1B43H, 1B6BH, 1B74H, 1B80H, 1B82H,
    1BA2H, 1BA6H, 1BA8H, 1BAAH, 1BABH, 1BAEH,
    1BE6H, 1BE7H, 1BE8H, 1BEAH, 1BEDH, 1BEEH,
    1BEFH, 1BF2H, 1C2CH, 1C34H, 1C36H, 1C38H,
    1C78H, 1C7EH, 1CD0H, 1CD3H, 1CD4H, 1CE1H,
    1CE2H, 1CE9H, 1CEDH, 1CEEH, 1CF4H, 1CF5H,
    1CF8H, 1CFAH, 1D2CH, 1D6BH, 1D78H, 1D79H,
    1D9BH, 1E00H, 1FBDH, 1FBEH, 1FBFH, 1FC2H,
    1FCDH, 1FD0H, 1FDDH, 1FE0H, 1FEDH, 1FF0H,
    1FFDH, 1FFFH, 200BH, 2010H, 2018H, 201AH,
    2024H, 2025H, 2027H, 2028H, 202AH, 202FH,
    2060H, 2065H, 2066H, 2070H, 2071H, 2072H,
    207FH, 2080H, 208FH, 20A0H, 20D0H, 20F1H,
    2C7CH, 2C7EH, 2CEFH, 2CF2H, 2D6FH, 2D70H,
    2D7FH, 2D80H, 2DE0H, 2E00H, 2E2FH, 2E30H,
    3005H, 3006H, 302AH, 302EH, 3031H, 3036H,
    303BH, 303CH, 3099H, 309FH, 30FCH, 30FFH,
    0A015H, 0A016H, 0A4F8H, 0A4FEH, 0A60CH, 0A60DH,
    0A66FH, 0A673H, 0A674H, 0A67EH, 0A67FH, 0A680H,
    0A69CH, 0A6A0H, 0A6F0H, 0A6F2H, 0A700H, 0A722H,
    0A770H, 0A771H, 0A788H, 0A78BH, 0A7F1H, 0A7F5H,
    0A7F8H, 0A7FAH, 0A802H, 0A803H, 0A806H, 0A807H,
    0A80BH, 0A80CH, 0A825H, 0A827H, 0A82CH, 0A82DH,
    0A8C4H, 0A8C6H, 0A8E0H, 0A8F2H, 0A8FFH, 0A900H,
    0A926H, 0A92EH, 0A947H, 0A952H, 0A980H, 0A983H,
    0A9B3H, 0A9B4H, 0A9B6H, 0A9BAH, 0A9BCH, 0A9BEH,
    0A9CFH, 0A9D0H, 0A9E5H, 0A9E7H, 0AA29H, 0AA2FH,
    0AA31H, 0AA33H, 0AA35H, 0AA37H, 0AA43H, 0AA44H,
    0AA4CH, 0AA4DH, 0AA70H, 0AA71H, 0AA7CH, 0AA7DH,
    0AAB0H, 0AAB1H, 0AAB2H, 0AAB5H, 0AAB7H, 0AAB9H,
    0AABEH, 0AAC0H, 0AAC1H, 0AAC2H, 0AADDH, 0AADEH,
    0AAECH, 0AAEEH, 0AAF3H, 0AAF5H, 0AAF6H, 0AAF7H,
    0AB5BH, 0AB60H, 0AB69H, 0AB6CH, 0ABE5H, 0ABE6H,
    0ABE8H, 0ABE9H, 0ABEDH, 0ABEEH, 0FB1EH, 0FB1FH,
    0FBB2H, 0FBC3H, 0FE00H, 0FE10H, 0FE13H, 0FE14H,
    0FE20H, 0FE30H, 0FE52H, 0FE53H, 0FE55H, 0FE56H,
    0FEFFH, 0FF00H, 0FF07H, 0FF08H, 0FF0EH, 0FF0FH,
    0FF1AH, 0FF1BH, 0FF3EH, 0FF3FH, 0FF40H, 0FF41H,
    0FF70H, 0FF71H, 0FF9EH, 0FFA0H, 0FFE3H, 0FFE4H,
    0FFF9H, 0FFFCH, 101FDH, 101FEH, 102E0H, 102E1H,
    10376H, 1037BH, 10780H, 10786H, 10787H, 107B1H,
    107B2H, 107C0H, 10A01H, 10A04H, 10A05H, 10A07H,
    10A0CH, 10A10H, 10A38H, 10A3BH, 10A3FH, 10A40H,
    10AE5H, 10AE7H, 10D24H, 10D28H, 10D4EH, 10D4FH,
    10D69H, 10D6EH, 10D6FH, 10D70H, 10EABH, 10EADH,
    10EC5H, 10EC6H, 10EC9H, 10ED0H, 10EF0H, 10F00H,
    10F46H, 10F51H, 10F82H, 10F86H, 11001H, 11002H,
    11038H, 11047H, 11070H, 11071H, 11073H, 11075H,
    1107FH, 11082H, 110B3H, 110B7H, 110B9H, 110BBH,
    110BDH, 110BEH, 110C2H, 110C3H, 110CDH, 110CEH,
    11100H, 11103H, 11127H, 1112CH, 1112DH, 11135H,
    11173H, 11174H, 11180H, 11182H, 111B6H, 111BFH,
    111C9H, 111CDH, 111CFH, 111D0H, 1122FH, 11232H,
    11234H, 11235H, 11236H, 11238H, 1123EH, 1123FH,
    11241H, 11242H, 112DFH, 112E0H, 112E3H, 112EBH,
    11300H, 11302H, 1133BH, 1133DH, 11340H, 11341H,
    11366H, 1136DH, 11370H, 11375H, 113BBH, 113C1H,
    113CEH, 113CFH, 113D0H, 113D1H, 113D2H, 113D3H,
    113E1H, 113E3H, 11438H, 11440H, 11442H, 11445H,
    11446H, 11447H, 1145EH, 1145FH, 114B3H, 114B9H,
    114BAH, 114BBH, 114BFH, 114C1H, 114C2H, 114C4H,
    115B2H, 115B6H, 115BCH, 115BEH, 115BFH, 115C1H,
    115DCH, 115DEH, 11633H, 1163BH, 1163DH, 1163EH,
    1163FH, 11641H, 116ABH, 116ACH, 116ADH, 116AEH,
    116B0H, 116B6H, 116B7H, 116B8H, 1171DH, 1171EH,
    1171FH, 11720H, 11722H, 11726H, 11727H, 1172CH,
    1182FH, 11838H, 11839H, 1183BH, 1193BH, 1193DH,
    1193EH, 1193FH, 11943H, 11944H, 119D4H, 119D8H,
    119DAH, 119DCH, 119E0H, 119E1H, 11A01H, 11A0BH,
    11A33H, 11A39H, 11A3BH, 11A3FH, 11A47H, 11A48H,
    11A51H, 11A57H, 11A59H, 11A5CH, 11A8AH, 11A97H,
    11A98H, 11A9AH, 11B60H, 11B61H, 11B62H, 11B65H,
    11B66H, 11B67H, 11C30H, 11C37H, 11C38H, 11C3EH,
    11C3FH, 11C40H, 11C92H, 11CA8H, 11CAAH, 11CB1H,
    11CB2H, 11CB4H, 11CB5H, 11CB7H, 11D31H, 11D37H,
    11D3AH, 11D3BH, 11D3CH, 11D3EH, 11D3FH, 11D46H,
    11D47H, 11D48H, 11D90H, 11D92H, 11D95H, 11D96H,
    11D97H, 11D98H, 11DD9H, 11DDAH, 11DF0H, 11DF1H,
    11EF3H, 11EF5H, 11F00H, 11F02H, 11F36H, 11F3BH,
    11F40H, 11F41H, 11F42H, 11F43H, 11F5AH, 11F5BH,
    13430H, 13441H, 13447H, 13456H, 1611EH, 1612AH,
    1612DH, 16130H, 16AF0H, 16AF5H, 16B30H, 16B37H,
    16B40H, 16B44H, 16D40H, 16D43H, 16D6BH, 16D6DH,
    16F4FH, 16F50H, 16F8FH, 16FA0H, 16FE0H, 16FE2H,
    16FE3H, 16FE5H, 16FF2H, 16FF4H, 1AFF0H, 1AFF4H,
    1AFF5H, 1AFFCH, 1AFFDH, 1AFFFH, 1BC9DH, 1BC9FH,
    1BCA0H, 1BCA4H, 1CF00H, 1CF2EH, 1CF30H, 1CF47H,
    1D127H, 1D129H, 1D167H, 1D16AH, 1D173H, 1D183H,
    1D185H, 1D18CH, 1D1AAH, 1D1AEH, 1D242H, 1D245H,
    1D25BH, 1D25DH, 1DA00H, 1DA37H, 1DA3BH, 1DA6DH,
    1DA75H, 1DA76H, 1DA84H, 1DA85H, 1DA9BH, 1DAA0H,
    1DAA1H, 1DAB0H, 1DFCDH, 1E007H, 1E008H, 1E019H,
    1E01BH, 1E022H, 1E023H, 1E025H, 1E026H, 1E02BH,
    1E030H, 1E06EH, 1E08FH, 1E090H, 1E130H, 1E13EH,
    1E2AEH, 1E2AFH, 1E2ECH, 1E2F0H, 1E4EBH, 1E4F0H,
    1E5EEH, 1E5F0H, 1E6E3H, 1E6E4H, 1E6E6H, 1E6E7H,
    1E6EEH, 1E6F0H, 1E6F5H, 1E6F6H, 1E6FFH, 1E700H,
    1E8D0H, 1E8D7H, 1E944H, 1E94CH, 1F3FBH, 1F400H,
    0E0001H, 0E0002H, 0E0020H, 0E0080H, 0E0100H, 0E01F0H};
  softDotted = SoftDotted{
    69H, 6BH, 12FH, 130H, 249H, 24AH,
    268H, 269H, 29DH, 29EH, 2B2H, 2B3H,
    3F3H, 3F4H, 456H, 457H, 458H, 459H,
    1D62H, 1D63H, 1D96H, 1D97H, 1DA4H, 1DA5H,
    1DA8H, 1DA9H, 1E2DH, 1E2EH, 1ECBH, 1ECCH,
    2071H, 2072H, 2148H, 214AH, 2C7CH, 2C7DH,
    1D422H, 1D424H, 1D456H, 1D458H, 1D48AH, 1D48CH,
    1D4BEH, 1D4C0H, 1D4F2H, 1D4F4H, 1D526H, 1D528H,
    1D55AH, 1D55CH, 1D58EH, 1D590H, 1D5C2H, 1D5C4H,
    1D5F6H, 1D5F8H, 1D62AH, 1D62CH, 1D65EH, 1D660H,
    1D692H, 1D694H, 1DF1AH, 1DF1BH, 1DF6FH, 1DF72H,
    1DFD9H, 1DFDAH, 1E04CH, 1E04EH, 1E068H, 1E069H};
  combiningRuns = CombiningRuns{
    0H, 300E6H, 315E8H, 316DCH, 31AE8H, 31BD8H,
    31CDCH, 321CAH, 323DCH, 327CAH, 329DCH, 33401H,
    339DCH, 33DE6H, 345F0H, 346E6H, 347DCH, 34AE6H,
    34DDCH, 34F00H, 350E6H, 353DCH, 357E6H, 358E8H,
    359DCH, 35BE6H, 35CE9H, 35DEAH, 35FE9H, 360EAH,
    362E9H, 363E6H, 37000H, 483E6H, 48800H, 591DCH,
    592E6H, 596DCH, 597E6H, 59ADEH, 59BDCH, 59CE6H,
    5A2DCH, 5A8E6H, 5AADCH, 5ABE6H, 5ADDEH, 5AEE4H,
    5AFE6H, 5B00AH, 5B10BH, 5B20CH, 5B30DH, 5B40EH,
    5B50FH, 5B610H, 5B711H, 5B812H, 5B913H, 5BB14H,
    5BC15H, 5BD16H, 5BE00H, 5BF17H, 5C000H, 5C118H,
    5C219H, 5C300H, 5C4E6H, 5C5DCH, 5C600H, 5C712H,
    5C80AH, 5C915H, 5CA00H, 610E6H, 6181EH, 6191FH,
    61A20H, 61B00H, 64B1BH, 64C1CH, 64D1DH, 64E1EH,
    64F1FH, 65020H, 65121H, 65222H, 653E6H, 655DCH,
    657E6H, 65CDCH, 65DE6H, 65FDCH, 66000H, 67023H,
    67100H, 6D6E6H, 6DD00H, 6DFE6H, 6E3DCH, 6E4E6H,
    6E500H, 6E7E6H, 6E900H, 6EADCH, 6EBE6H, 6EDDCH,
    6EE00H, 71124H, 71200H, 730E6H, 731DCH, 732E6H,
    734DCH, 735E6H, 737DCH, 73AE6H, 73BDCH, 73DE6H,
    73EDCH, 73FE6H, 742DCH, 743E6H, 744DCH, 745E6H,
    746DCH, 747E6H, 748DCH, 749E6H, 74B00H, 7EBE6H,
    7F2DCH, 7F3E6H, 7F400H, 7FDDCH, 7FE00H, 816E6H,
    81A00H, 81BE6H, 82400H, 825E6H, 82800H, 829E6H,
    82E00H, 859DCH, 85C00H, 897E6H, 899DCH, 89CE6H,
    8A000H, 8CAE6H, 8CFDCH, 8D4E6H, 8E200H, 8E3DCH,
    8E4E6H, 8E6DCH, 8E7E6H, 8E9DCH, 8EAE6H, 8EDDCH,
    8F01BH, 8F11CH, 8F21DH, 8F3E6H, 8F6DCH, 8F7E6H,
    8F9DCH, 8FBE6H, 90000H, 93C07H, 93D00H, 94D09H,
    94E00H, 951E6H, 952DCH, 953E6H, 95500H, 9BC07H,
    9BD00H, 9CD09H, 9CE00H, 9FEE6H, 9FF00H, 0A3C07H,
    0A3D00H, 0A4D09H, 0A4E00H, 0ABC07H, 0ABD00H, 0ACD09H,
    0ACE00H, 0B3C07H, 0B3D00H, 0B4D09H, 0B4E00H, 0BCD09H,
    0BCE00H, 0C3C07H, 0C3D00H, 0C4D09H, 0C4E00H, 0C5554H,
    0C565BH, 0C5700H, 0CBC07H, 0CBD00H, 0CCD09H, 0CCE00H,
    0D3B09H, 0D3D00H, 0D4D09H, 0D4E00H, 0DCA09H, 0DCB00H,
    0E3867H, 0E3A09H, 0E3B00H, 0E486BH, 0E4C00H, 0EB876H,
    0EBA09H, 0EBB00H, 0EC87AH, 0ECC00H, 0F18DCH, 0F1A00H,
    0F35DCH, 0F3600H, 0F37DCH, 0F3800H, 0F39D8H, 0F3A00H,
    0F7181H, 0F7282H, 0F7300H, 0F7484H, 0F7500H, 0F7A82H,
    0F7E00H, 0F8082H, 0F8100H, 0F82E6H, 0F8409H, 0F8500H,
    0F86E6H, 0F8800H, 0FC6DCH, 0FC700H, 103707H, 103800H,
    103909H, 103B00H, 108DDCH, 108E00H, 135DE6H, 136000H,
    171409H, 171600H, 173409H, 173500H, 17D209H, 17D300H,
    17DDE6H, 17DE00H, 18A9E4H, 18AA00H, 1939DEH, 193AE6H,
    193BDCH, 193C00H, 1A17E6H, 1A18DCH, 1A1900H, 1A6009H,
    1A6100H, 1A75E6H, 1A7D00H, 1A7FDCH, 1A8000H, 1AB0E6H,
    1AB5DCH, 1ABBE6H, 1ABDDCH, 1ABE00H, 1ABFDCH, 1AC1E6H,
    1AC3DCH, 1AC5E6H, 1ACADCH, 1ACBE6H, 1ADDDCH, 1ADEE6H,
    1AE6DCH, 1AE7E6H, 1AEBEAH, 1AECE6H, 1AEEDCH, 1AF0E6H,
    1AF100H, 1B3407H, 1B3500H, 1B4409H, 1B4500H, 1B6BE6H,
    1B6CDCH, 1B6DE6H, 1B7400H, 1BAA09H, 1BAC00H, 1BE607H,
    1BE700H, 1BF209H, 1BF400H, 1C3707H, 1C3800H, 1CD0E6H,
    1CD300H, 1CD401H, 1CD5DCH, 1CDAE6H, 1CDCDCH, 1CE0E6H,
    1CE100H, 1CE201H, 1CE900H, 1CEDDCH, 1CEE00H, 1CF4E6H,
    1CF500H, 1CF8E6H, 1CFA00H, 1DC0E6H, 1DC2DCH, 1DC3E6H,
    1DCADCH, 1DCBE6H, 1DCDEAH, 1DCED6H, 1DCFDCH, 1DD0CAH,
    1DD1E6H, 1DF6E8H, 1DF7E4H, 1DF9DCH, 1DFADAH, 1DFBE6H,
    1DFCE9H, 1DFDDCH, 1DFEE6H, 1DFFDCH, 1E0000H, 20D0E6H,
    20D201H, 20D4E6H, 20D801H, 20DBE6H, 20DD00H, 20E1E6H,
    20E200H, 20E501H, 20E7E6H, 20E8DCH, 20E9E6H, 20EA01H,
    20ECDCH, 20F0E6H, 20F100H, 2CEFE6H, 2CF200H, 2D7F09H,
    2D8000H, 2DE0E6H, 2E0000H, 302ADAH, 302BE4H, 302CE8H,
    302DDEH, 302EE0H, 303000H, 309908H, 309B00H, 0A66FE6H,
    0A67000H, 0A674E6H, 0A67E00H, 0A69EE6H, 0A6A000H, 0A6F0E6H,
    0A6F200H, 0A80609H, 0A80700H, 0A82C09H, 0A82D00H, 0A8C409H,
    0A8C500H, 0A8E0E6H, 0A8F200H, 0A92BDCH, 0A92E00H, 0A95309H,
    0A95400H, 0A9B307H, 0A9B400H, 0A9C009H, 0A9C100H, 0AAB0E6H,
    0AAB100H, 0AAB2E6H, 0AAB4DCH, 0AAB500H, 0AAB7E6H, 0AAB900H,
    0AABEE6H, 0AAC000H, 0AAC1E6H, 0AAC200H, 0AAF609H, 0AAF700H,
    0ABED09H, 0ABEE00H, 0FB1E1AH, 0FB1F00H, 0FE20E6H, 0FE27DCH,
    0FE2EE6H, 0FE3000H, 101FDDCH, 101FE00H, 102E0DCH, 102E100H,
    10376E6H, 1037B00H, 10A0DDCH, 10A0E00H, 10A0FE6H, 10A1000H,
    10A38E6H, 10A3901H, 10A3ADCH, 10A3B00H, 10A3F09H, 10A4000H,
    10AE5E6H, 10AE6DCH, 10AE700H, 10D24E6H, 10D2800H, 10D69E6H,
    10D6E00H, 10EABE6H, 10EAD00H, 10ECBE6H, 10ECCDCH, 10ECEE6H,
    10ED000H, 10EF0DCH, 10EF3E6H, 10EF4DCH, 10EF5E6H, 10EF6DCH,
    10EF7E6H, 10EFADCH, 10EFC00H, 10EFDDCH, 10F0000H, 10F46DCH,
    10F48E6H, 10F4BDCH, 10F4CE6H, 10F4DDCH, 10F5100H, 10F82E6H,
    10F83DCH, 10F84E6H, 10F85DCH, 10F8600H, 1104609H, 1104700H,
    1107009H, 1107100H, 1107F09H, 1108000H, 110B909H, 110BA07H,
    110BB00H, 11100E6H, 1110300H, 1113309H, 1113500H, 1117307H,
    1117400H, 111C009H, 111C100H, 111CA07H, 111CB00H, 1123509H,
    1123607H, 1123700H, 112E907H, 112EA09H, 112EB00H, 1133B07H,
    1133D00H, 1134D09H, 1134E00H, 11366E6H, 1136D00H, 11370E6H,
    1137500H, 113CE09H, 113D100H, 1144209H, 1144300H, 1144607H,
    1144700H, 1145EE6H, 1145F00H, 114C209H, 114C307H, 114C400H,
    115BF09H, 115C007H, 115C100H, 1163F09H, 1164000H, 116B609H,
    116B707H, 116B800H, 1172B09H, 1172C00H, 1183909H, 1183A07H,
    1183B00H, 1193D09H, 1193F00H, 1194307H, 1194400H, 119E009H,
    119E100H, 11A3409H, 11A3500H, 11A4709H, 11A4800H, 11A9909H,
    11A9A00H, 11C3F09H, 11C4000H, 11D4207H, 11D4300H, 11D4409H,
    11D4600H, 11D9709H, 11D9800H, 11F4109H, 11F4300H, 1612F09H,
    1613000H, 16AF001H, 16AF500H, 16B30E6H, 16B3700H, 16FF006H,
    16FF200H, 1BC9E01H, 1BC9F00H, 1D127DCH, 1D12900H, 1D165D8H,
    1D16701H, 1D16A00H, 1D16DE2H, 1D16ED8H, 1D17300H, 1D17BDCH,
    1D18300H, 1D185E6H, 1D18ADCH, 1D18C00H, 1D1AAE6H, 1D1AE00H,
    1D242E6H, 1D24500H, 1D250D8H, 1D25300H, 1D25B01H, 1D25D00H,
    1D25FD8H, 1D26000H, 1D280D8H, 1D28200H, 1E000E6H, 1E00700H,
    1E008E6H, 1E01900H, 1E01BE6H, 1E02200H, 1E023E6H, 1E02500H,
    1E026E6H, 1E02B00H, 1E08FE6H, 1E09000H, 1E130E6H, 1E13700H,
    1E2AEE6H, 1E2AF00H, 1E2ECE6H, 1E2F000H, 1E4ECE8H, 1E4EEDCH,
    1E4EFE6H, 1E4F000H, 1E5EEE6H, 1E5EFDCH, 1E5F000H, 1E6E3E6H,
    1E6E400H, 1E6E6E6H, 1E6E700H, 1E6EEE6H, 1E6F000H, 1E6F5E6H,
    1E6F600H, 1E8D0DCH, 1E8D700H, 1E944E6H, 1E94A07H, 1E94B00H};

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

  (* The value of the run that holds r *)
  PROCEDURE RunValue(runs-: ARRAY OF Utf8.Rune; r: Utf8.Rune): INTEGER;
    VAR key: Utf8.Rune; lo, hi, mid: LONGINT;
  BEGIN
    key := r * 256 + 255; lo := 0; hi := LEN(runs) - 1;
    WHILE lo < hi DO
      mid := (lo + hi + 1) DIV 2;
      IF runs[mid] <= key THEN lo := mid ELSE hi := mid - 1 END
    END;
    RETURN SHORT(runs[lo] MOD 256)
  END RunValue;

  (* r is in one of the ranges *)
  PROCEDURE InRanges(bounds-: ARRAY OF Utf8.Rune; r: Utf8.Rune): BOOLEAN;
    VAR lo, hi, mid: LONGINT;
  BEGIN
    IF (r < bounds[0]) OR (r >= bounds[LEN(bounds) - 1]) THEN RETURN FALSE END;
    lo := 0; hi := LEN(bounds) - 1;
    WHILE lo < hi DO
      mid := (lo + hi + 1) DIV 2;
      IF bounds[mid] <= r THEN lo := mid ELSE hi := mid - 1 END
    END;
    RETURN ~ODD(lo)
  END InRanges;

  (* The canonical combining class: 0 for a base character, 230 for a
     mark above *)
  PROCEDURE CombiningClass(r: Utf8.Rune): INTEGER;
  BEGIN
    IF (r < 0) OR (r > Utf8.maxRune) THEN RETURN 0 END;
    RETURN RunValue(combiningRuns, r)
  END CombiningClass;

  PROCEDURE Cased(r: Utf8.Rune): BOOLEAN;
  BEGIN
    RETURN Unicode.IsUppercase(r) OR Unicode.IsLowercase(r)
      OR (Unicode.Category(r) = Unicode.Lt)
  END Cased;

  (* The conditions of the Unicode Standard's table 3-17, for the rune
     s[i..next-1] of the string s[0..end-1] *)

  (* Before: a cased rune, then case-ignorable runes. After: not
     case-ignorable runes and then a cased rune. *)
  PROCEDURE FinalSigma(s-: ARRAY OF CHAR; i, next, end: LONGINT): BOOLEAN;
    VAR r: Utf8.Rune; ok: BOOLEAN;
  BEGIN
    (* a rune can be both cased and case-ignorable, so cased is tested
       first: it ends the search *)
    LOOP
      IF i = 0 THEN RETURN FALSE END;
      ok := Utf8.DecodeLast(s, i, r);
      IF Cased(r) THEN EXIT END;
      IF ~InRanges(caseIgnorable, r) THEN RETURN FALSE END
    END;
    i := next;
    WHILE i < end DO
      ok := Utf8.Decode(s, i, r);
      IF Cased(r) THEN RETURN FALSE END;
      IF ~InRanges(caseIgnorable, r) THEN RETURN TRUE END
    END;
    RETURN TRUE
  END FinalSigma;

  (* Before: a rune that after says (Soft_Dotted, or I), then no rune of
     combining class 0 or 230 *)
  PROCEDURE After(s-: ARRAY OF CHAR; i: LONGINT; condition: INTEGER): BOOLEAN;
    VAR r: Utf8.Rune; c: INTEGER; ok: BOOLEAN;
  BEGIN
    WHILE i > 0 DO
      ok := Utf8.DecodeLast(s, i, r);
      IF (condition = afterSoftDotted) & InRanges(softDotted, r)
        OR (condition = afterI) & (r = 49H) THEN
        RETURN TRUE
      END;
      c := CombiningClass(r);
      IF (c = 0) OR (c = 230) THEN RETURN FALSE END
    END;
    RETURN FALSE
  END After;

  (* After: runes of combining class neither 0 nor 230, then (More_Above)
     a rune of class 230 or (Before_Dot) U+0307 *)
  PROCEDURE Before(s-: ARRAY OF CHAR; i, end: LONGINT; condition: INTEGER): BOOLEAN;
    VAR r: Utf8.Rune; c: INTEGER; ok: BOOLEAN;
  BEGIN
    WHILE i < end DO
      ok := Utf8.Decode(s, i, r);
      c := CombiningClass(r);
      IF (condition = beforeDot) & (r = 307H) THEN RETURN TRUE END;
      IF c = 230 THEN RETURN condition = moreAbove END;
      IF c = 0 THEN RETURN FALSE END
    END;
    RETURN FALSE
  END Before;

  PROCEDURE Holds(condition: INTEGER; s-: ARRAY OF CHAR; i, next, end: LONGINT): BOOLEAN;
    VAR result: BOOLEAN;
  BEGIN
    CASE ABS(condition) OF
      0: RETURN TRUE
    | finalSigma: result := FinalSigma(s, i, next, end)
    | afterSoftDotted, afterI: result := After(s, i, ABS(condition))
    | moreAbove, beforeDot: result := Before(s, next, end, ABS(condition))
    END;
    RETURN result = (condition > 0)
  END Holds;

  (* The full mapping of kind for the rune r at s[i..next-1], if
     SpecialCasing.txt or CaseFolding.txt gives one: m[0..n-1] *)
  PROCEDURE FindSpecial(kind, language: INTEGER; r: Utf8.Rune;
    s-: ARRAY OF CHAR; i, next, end: LONGINT; VAR m: Mapping; VAR n: INTEGER): BOOLEAN;
    VAR lo, hi, mid: LONGINT;
  BEGIN
    IF (r < specials[0].rune) OR (r > specials[LEN(specials) - 1].rune) THEN RETURN FALSE END;
    lo := 0; hi := LEN(specials);
    WHILE lo < hi DO
      mid := (lo + hi) DIV 2;
      IF specials[mid].rune < r THEN lo := mid + 1 ELSE hi := mid END
    END;
    WHILE (lo < LEN(specials)) & (specials[lo].rune = r) DO
      IF (specials[lo].kind = kind)
        & ((specials[lo].language = 0) OR (specials[lo].language = language))
        & Holds(specials[lo].condition, s, i, next, end) THEN
        m := specials[lo].mapping; n := specials[lo].length;
        RETURN TRUE
      END;
      INC(lo)
    END;
    RETURN FALSE
  END FindSpecial;

  PROCEDURE Simple(kind: INTEGER; r: Utf8.Rune): Utf8.Rune;
    VAR result: Utf8.Rune;
  BEGIN
    CASE kind OF
      upper: result := Unicode.ToUpper(r)
    | lower: result := Unicode.ToLower(r)
    | title: result := Unicode.ToTitle(r)
    | fold: result := Unicode.Fold(r)
    END;
    RETURN result
  END Simple;

  (* A rune of a word, for ToTitle *)
  PROCEDURE InWord(r: Utf8.Rune): BOOLEAN;
  BEGIN
    RETURN Unicode.IsLetter(r) OR Unicode.IsMark(r) OR Unicode.IsNumber(r)
      OR (r = 27H) OR (r = 2019H) OR Cased(r)
  END InWord;

  (* Add r to the result: size counts its bytes, and if write, it goes to
     d[o] while it and a 0X fit *)
  PROCEDURE Put(r: Utf8.Rune; write: BOOLEAN; VAR d: ARRAY OF CHAR;
    VAR o, size: LONGINT; VAR fits: BOOLEAN);
    VAR n: INTEGER;
  BEGIN
    n := Utf8.Size(r); INC(size, n);
    IF write & fits THEN
      IF o + n < LEN(d) THEN fits := Utf8.Encode(r, d, o) ELSE fits := FALSE END
    END
  END Put;

  (* Bytes s[a..b-1] to the result, as Put *)
  PROCEDURE PutBytes(s-: ARRAY OF CHAR; a, b: LONGINT; write: BOOLEAN;
    VAR d: ARRAY OF CHAR; VAR o, size: LONGINT; VAR fits: BOOLEAN);
  BEGIN
    INC(size, b - a);
    IF write & fits THEN
      IF o + b - a < LEN(d) THEN
        WHILE a < b DO d[o] := s[a]; INC(o); INC(a) END
      ELSE
        fits := FALSE
      END
    END
  END PutBytes;

  (* End the result in d with a 0X *)
  PROCEDURE Finish(write: BOOLEAN; VAR d: ARRAY OF CHAR; o, size: LONGINT; VAR fits: BOOLEAN);
  BEGIN
    IF write THEN
      IF LEN(d) > 0 THEN d[o] := 0X ELSE fits := size = 0 END
    END
  END Finish;

  (* Map s by kind into d if write; title maps the first cased rune of
     each word to title case and the rest of s to lower case. The result
     is the bytes it needs. NextFolded must give what this gives for
     fold. *)
  PROCEDURE MapCase(s-: ARRAY OF CHAR; kind, language: INTEGER; write: BOOLEAN;
    VAR d: ARRAY OF CHAR; VAR fits: BOOLEAN): LONGINT;
    VAR i, start, end, o, size: LONGINT; r: Utf8.Rune; m: Mapping;
      k, n, j: INTEGER; inWord, titled: BOOLEAN;
  BEGIN
    i := 0; end := Length(s); o := 0; size := 0; fits := TRUE;
    inWord := FALSE; titled := FALSE;
    WHILE i < end DO
      start := i;
      IF Utf8.Decode(s, i, r) THEN
        k := kind;
        IF kind = title THEN
          k := lower;
          IF ~InWord(r) THEN inWord := FALSE
          ELSE
            IF ~inWord THEN inWord := TRUE; titled := FALSE END;
            IF ~titled & Cased(r) THEN k := title; titled := TRUE END
          END
        END;
        IF FindSpecial(k, language, r, s, start, i, end, m, n) THEN
          FOR j := 0 TO n - 1 DO Put(m[j], write, d, o, size, fits) END
        ELSE
          Put(Simple(k, r), write, d, o, size, fits)
        END
      ELSE
        inWord := FALSE;
        PutBytes(s, start, i, write, d, o, size, fits)
      END
    END;
    Finish(write, d, o, size, fits);
    RETURN size
  END MapCase;

  (* s in upper case, in language: one of Unicode's language constants *)
  PROCEDURE ToUpper*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR; language: INTEGER): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    ASSERT(~Same(s, d), 21);
    size := MapCase(s, upper, language, TRUE, d, fits);
    RETURN fits
  END ToUpper;

  PROCEDURE UpperLength*(s-: ARRAY OF CHAR; language: INTEGER): LONGINT;
    VAR none: ARRAY 1 OF CHAR; fits: BOOLEAN;
  BEGIN
    RETURN MapCase(s, upper, language, FALSE, none, fits)
  END UpperLength;

  PROCEDURE ToLower*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR; language: INTEGER): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    ASSERT(~Same(s, d), 21);
    size := MapCase(s, lower, language, TRUE, d, fits);
    RETURN fits
  END ToLower;

  PROCEDURE LowerLength*(s-: ARRAY OF CHAR; language: INTEGER): LONGINT;
    VAR none: ARRAY 1 OF CHAR; fits: BOOLEAN;
  BEGIN
    RETURN MapCase(s, lower, language, FALSE, none, fits)
  END LowerLength;

  (* The first cased rune of each word in title case, and the rest in lower
     case. A word is a run of letters, marks, numbers, cased runes (such
     as U+24B6, circled A) and the apostrophes ' and U+2019: a simple
     rule, not the word boundaries of UAX #29. *)
  PROCEDURE ToTitle*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR; language: INTEGER): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    ASSERT(~Same(s, d), 21);
    size := MapCase(s, title, language, TRUE, d, fits);
    RETURN fits
  END ToTitle;

  PROCEDURE TitleLength*(s-: ARRAY OF CHAR; language: INTEGER): LONGINT;
    VAR none: ARRAY 1 OF CHAR; fits: BOOLEAN;
  BEGIN
    RETURN MapCase(s, title, language, FALSE, none, fits)
  END TitleLength;

  (* s's full case folding, as EqualFold compares it: U+00DF to ss *)
  PROCEDURE Fold*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR; language: INTEGER): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    ASSERT(~Same(s, d), 21);
    size := MapCase(s, fold, language, TRUE, d, fits);
    RETURN fits
  END Fold;

  PROCEDURE FoldLength*(s-: ARRAY OF CHAR; language: INTEGER): LONGINT;
    VAR none: ARRAY 1 OF CHAR; fits: BOOLEAN;
  BEGIN
    RETURN MapCase(s, fold, language, FALSE, none, fits)
  END FoldLength;

  PROCEDURE StartFolding(s-: ARRAY OF CHAR; VAR f: Folder);
  BEGIN
    f.i := 0; f.end := Length(s); f.k := 0; f.n := 0; f.byte := 0; f.bytesEnd := 0
  END StartFolding;

  (* The next rune of s's full case folding, the next byte of invalid
     input as ORD(byte) - 256, or endOfText *)
  PROCEDURE NextFolded(s-: ARRAY OF CHAR; language: INTEGER; VAR f: Folder): Utf8.Rune;
    VAR start: LONGINT; r: Utf8.Rune;
  BEGIN
    LOOP
      IF f.k < f.n THEN INC(f.k); RETURN f.runes[f.k - 1] END;
      IF f.byte < f.bytesEnd THEN INC(f.byte); RETURN ORD(s[f.byte - 1]) - 256 END;
      IF f.i >= f.end THEN RETURN endOfText END;
      start := f.i; f.k := 0;
      IF Utf8.Decode(s, f.i, r) THEN
        IF ~FindSpecial(fold, language, r, s, start, f.i, f.end, f.runes, f.n) THEN
          f.runes[0] := Unicode.Fold(r); f.n := 1
        END
      ELSE
        f.n := 0; f.byte := start; f.bytesEnd := f.i
      END
    END
  END NextFolded;

  (* Compare a and b by their full case foldings, in language, rune by
     rune: -1, 0 or 1 as a is before, equal to or after b. Invalid bytes
     come before every rune, and are equal only to the same bytes. *)
  PROCEDURE CompareFold*(a-, b-: ARRAY OF CHAR; language: INTEGER): INTEGER;
    VAR fa, fb: Folder; x, y: Utf8.Rune;
  BEGIN
    StartFolding(a, fa); StartFolding(b, fb);
    LOOP
      x := NextFolded(a, language, fa); y := NextFolded(b, language, fb);
      IF x < y THEN RETURN -1
      ELSIF x > y THEN RETURN 1
      ELSIF x = endOfText THEN RETURN 0
      END
    END
  END CompareFold;

  (* a and b are the same apart from case: "STRASSE" and "straße" *)
  PROCEDURE EqualFold*(a-, b-: ARRAY OF CHAR; language: INTEGER): BOOLEAN;
  BEGIN
    RETURN CompareFold(a, b, language) = 0
  END EqualFold;

  (* r's full mapping by kind, into m, as a count of runes:
     SpecialCasing.txt's unconditional, language-free entries (and
     CaseFolding.txt's F for fold), or else the simple mapping. No
     condition is tested, final sigma included, so the mapping of a rune
     never depends on the text around it. *)
  PROCEDURE Unconditional(kind: INTEGER; r: Utf8.Rune; VAR m: ARRAY OF Utf8.Rune): INTEGER;
    VAR lo, hi, mid: LONGINT; k: INTEGER;
  BEGIN
    ASSERT(LEN(m) >= longestMapping, 22);
    IF (r >= specials[0].rune) & (r <= specials[LEN(specials) - 1].rune) THEN
      lo := 0; hi := LEN(specials);
      WHILE lo < hi DO
        mid := (lo + hi) DIV 2;
        IF specials[mid].rune < r THEN lo := mid + 1 ELSE hi := mid END
      END;
      WHILE (lo < LEN(specials)) & (specials[lo].rune = r) DO
        IF (specials[lo].kind = kind) & (specials[lo].language = 0)
          & (specials[lo].condition = 0) THEN
          FOR k := 0 TO specials[lo].length - 1 DO m[k] := specials[lo].mapping[k] END;
          RETURN specials[lo].length
        END;
        INC(lo)
      END
    END;
    m[0] := Simple(kind, r);
    RETURN 1
  END Unconditional;

  (* r in upper case, a rune at a time: into m[0..n-1], where n is the
     result, at most longestMapping. Unlike ToUpper, no rule looks at
     the text around r, and no language's rule applies, so a caller can
     map text in pieces: U+00DF gives S S. This is the mapping of
     Haskell's Data.Text.toUpper. *)
  PROCEDURE UpperRunes*(r: Utf8.Rune; VAR m: ARRAY OF Utf8.Rune): INTEGER;
  BEGIN
    RETURN Unconditional(upper, r, m)
  END UpperRunes;

  (* r in lower case, as UpperRunes: U+0130 gives i U+0307, and U+03A3
     gives U+03C3 wherever it is, never the final sigma U+03C2 that
     ToLower gives at the end of a word *)
  PROCEDURE LowerRunes*(r: Utf8.Rune; VAR m: ARRAY OF Utf8.Rune): INTEGER;
  BEGIN
    RETURN Unconditional(lower, r, m)
  END LowerRunes;

  (* r in title case, as UpperRunes: U+00DF gives S s *)
  PROCEDURE TitleRunes*(r: Utf8.Rune; VAR m: ARRAY OF Utf8.Rune): INTEGER;
  BEGIN
    RETURN Unconditional(title, r, m)
  END TitleRunes;

  (* r's full case folding, as UpperRunes, without the Turkic foldings:
     what Fold gives for noLanguage, a rune at a time *)
  PROCEDURE FoldRunes*(r: Utf8.Rune; VAR m: ARRAY OF Utf8.Rune): INTEGER;
  BEGIN
    RETURN Unconditional(fold, r, m)
  END FoldRunes;

  (* The byte index of the first r in s, or -1. Utf8.error finds invalid
     input as well, which decodes to it. *)
  PROCEDURE IndexRune*(s-: ARRAY OF CHAR; r: Utf8.Rune): LONGINT;
    VAR i, start, end: LONGINT; x: Utf8.Rune; ok: BOOLEAN;
  BEGIN
    i := 0; end := Length(s);
    WHILE i < end DO
      start := i; ok := Utf8.Decode(s, i, x);
      IF x = r THEN RETURN start END
    END;
    RETURN -1
  END IndexRune;

  (* The byte index of the last r in s, or -1 *)
  PROCEDURE LastIndexRune*(s-: ARRAY OF CHAR; r: Utf8.Rune): LONGINT;
    VAR i: LONGINT; x: Utf8.Rune; ok: BOOLEAN;
  BEGIN
    i := Length(s);
    WHILE i > 0 DO
      ok := Utf8.DecodeLast(s, i, x);
      IF x = r THEN RETURN i END
    END;
    RETURN -1
  END LastIndexRune;

  PROCEDURE ContainsRune*(s-: ARRAY OF CHAR; r: Utf8.Rune): BOOLEAN;
  BEGIN
    RETURN IndexRune(s, r) >= 0
  END ContainsRune;

  (* The byte index of the first pattern in s, or -1; 0 if pattern is
     empty. A byte search: in valid UTF-8, a valid pattern can match only
     where a rune starts. *)
  PROCEDURE Index*(s-, pattern-: ARRAY OF CHAR): LONGINT;
    VAR i, k, n, m: LONGINT;
  BEGIN
    n := Length(s); m := Length(pattern);
    FOR i := 0 TO n - m DO
      k := 0;
      WHILE (k < m) & (s[i + k] = pattern[k]) DO INC(k) END;
      IF k = m THEN RETURN i END
    END;
    RETURN -1
  END Index;

  (* The rune at s[i] is Unicode.IsSpace, and next is after it *)
  PROCEDURE SpaceAt(s-: ARRAY OF CHAR; i: LONGINT; VAR next: LONGINT): BOOLEAN;
    VAR r: Utf8.Rune;
  BEGIN
    next := i;
    RETURN Utf8.Decode(s, next, r) & Unicode.IsSpace(r)
  END SpaceAt;

  (* Remove the runes at the start and end of s that are
     Unicode.IsSpace *)
  PROCEDURE TrimSpace*(VAR s: ARRAY OF CHAR);
    VAR a, b, j, k, end: LONGINT; r: Utf8.Rune;
  BEGIN
    end := Length(s); a := 0;
    WHILE (a < end) & SpaceAt(s, a, j) DO a := j END;
    b := end;
    LOOP
      IF b <= a THEN EXIT END;
      j := b;
      IF ~Utf8.DecodeLast(s, j, r) OR ~Unicode.IsSpace(r) THEN EXIT END;
      b := j
    END;
    IF (a = 0) & (b = end) THEN RETURN END;
    FOR k := 0 TO b - a - 1 DO s[k] := s[a + k] END;
    s[b - a] := 0X
  END TrimSpace;

  (* The next field of s at or after byte i: a run of runes that are not
     Unicode.IsSpace, from byte start to end - 1. i moves past it. FALSE
     if there are no more. *)
  PROCEDURE NextField*(s-: ARRAY OF CHAR; VAR i, start, end: LONGINT): BOOLEAN;
    VAR length, j: LONGINT; r: Utf8.Rune; ok: BOOLEAN;
  BEGIN
    ASSERT(i >= 0, 20);
    length := Length(s);
    WHILE (i < length) & SpaceAt(s, i, j) DO i := j END;
    IF i >= length THEN RETURN FALSE END;
    start := i;
    WHILE (i < length) & ~SpaceAt(s, i, j) DO ok := Utf8.Decode(s, i, r) END;
    end := i;
    RETURN TRUE
  END NextField;

  (* The byte index n runes after byte i, or the end of s if there are
     fewer *)
  PROCEDURE Skip(s-: ARRAY OF CHAR; i, end, n: LONGINT): LONGINT;
    VAR r: Utf8.Rune; ok: BOOLEAN;
  BEGIN
    WHILE (n > 0) & (i < end) DO ok := Utf8.Decode(s, i, r); DEC(n) END;
    RETURN i
  END Skip;

  (* Runes pos..pos+n-1 of s, or as many of them as there are, to d.
     Runes are counted as Utf8.Count counts them. *)
  PROCEDURE Extract*(s-: ARRAY OF CHAR; pos, n: LONGINT; VAR d: ARRAY OF CHAR): BOOLEAN;
    VAR a, b, i, end, o, size: LONGINT; r: Utf8.Rune; fits, ok: BOOLEAN;
  BEGIN
    ASSERT((pos >= 0) & (n >= 0), 20);
    ASSERT(~Same(s, d), 21);
    end := Length(s);
    a := Skip(s, 0, end, pos); b := Skip(s, a, end, n);
    o := 0; size := 0; fits := TRUE;
    WHILE a < b DO
      i := a; ok := Utf8.Decode(s, i, r);
      PutBytes(s, a, i, TRUE, d, o, size, fits);
      a := i
    END;
    Finish(TRUE, d, o, size, fits);
    RETURN fits
  END Extract;

  (* Remove runes pos..pos+n-1 from s, or as many of them as there are *)
  PROCEDURE Delete*(VAR s: ARRAY OF CHAR; pos, n: LONGINT);
    VAR a, b, end: LONGINT;
  BEGIN
    ASSERT((pos >= 0) & (n >= 0), 20);
    end := Length(s);
    a := Skip(s, 0, end, pos); b := Skip(s, a, end, n);
    IF a = b THEN RETURN END;
    WHILE b < end DO s[a] := s[b]; INC(a); INC(b) END;
    s[a] := 0X
  END Delete;

  (* Insert source into s before rune pos of s, or at its end if s has
     fewer runes. FALSE, with s unchanged, if the result and a 0X do not
     fit. *)
  PROCEDURE Insert*(source-: ARRAY OF CHAR; pos: LONGINT; VAR s: ARRAY OF CHAR): BOOLEAN;
    VAR a, k, m, end: LONGINT;
  BEGIN
    ASSERT(pos >= 0, 20);
    ASSERT(~Same(source, s), 21);
    end := Length(s); m := Length(source);
    IF end + m >= LEN(s) THEN RETURN FALSE END;
    a := Skip(s, 0, end, pos);
    s[end + m] := 0X;
    FOR k := end - 1 TO a BY -1 DO s[k + m] := s[k] END;
    FOR k := 0 TO m - 1 DO s[a + k] := source[k] END;
    RETURN TRUE
  END Insert;

  (* Map s to d, each maximal invalid subpart becoming Utf8.error *)
  PROCEDURE Repair(s-: ARRAY OF CHAR; write: BOOLEAN; VAR d: ARRAY OF CHAR; VAR fits: BOOLEAN): LONGINT;
    VAR i, start, end, o, size: LONGINT; r: Utf8.Rune;
  BEGIN
    i := 0; end := Length(s); o := 0; size := 0; fits := TRUE;
    WHILE i < end DO
      start := i;
      IF Utf8.Decode(s, i, r) THEN PutBytes(s, start, i, write, d, o, size, fits)
      ELSE Put(Utf8.error, write, d, o, size, fits)
      END
    END;
    Finish(write, d, o, size, fits);
    RETURN size
  END Repair;

  (* s with each maximal invalid subpart replaced by U+FFFD, so that d is
     valid UTF-8 *)
  PROCEDURE ToValid*(s-: ARRAY OF CHAR; VAR d: ARRAY OF CHAR): BOOLEAN;
    VAR size: LONGINT; fits: BOOLEAN;
  BEGIN
    ASSERT(~Same(s, d), 21);
    size := Repair(s, TRUE, d, fits);
    RETURN fits
  END ToValid;

  PROCEDURE ValidLength*(s-: ARRAY OF CHAR): LONGINT;
    VAR none: ARRAY 1 OF CHAR; fits: BOOLEAN;
  BEGIN
    RETURN Repair(s, FALSE, none, fits)
  END ValidLength;

END Utf8Strings.
