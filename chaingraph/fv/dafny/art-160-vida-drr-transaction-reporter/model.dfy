// Target: art-160-vida-drr-transaction-reporter
//
// Model of compute(pp). The model receives the RAW transaction fields, tagged by the driver.
// Type tests, defaults, trim, toUpperCase, String()/Number() coercion, the date pattern,
// date arithmetic and the empty-to-null rules are all modelled here. A JavaScript string is
// a seq of UTF-16 code units; normalized codes are held as seq<char> (surrogate units stored
// at U+F0000..U+F07FF). JNum carries String(x) of the number ("-0" for negative zero).
// JUnknown is a non-JSON value (function, symbol, bigint, class instance): out of domain.
// Clause ids S1-S9 are AGREED in spec-reconciled.md.

datatype JVal = JUndefined | JNull | JBool(b: bool) | JNum(text: seq<int>) | JStr(units: seq<int>) | JArr(elems: seq<JVal>) | JObj | JUnknown

datatype JText = TNull | TStr(units: seq<int>)

datatype JDate = NoDeadline | Deadline(minutes: int)

// A finite JavaScript number as a decimal: sign, mantissa, power of ten. mant == 0 is a zero.
datatype Num = Num(neg: bool, mant: int, exp: int)

function IsMemberState(s: seq<char>): bool
{
     s == "AT" || s == "BE" || s == "BG" || s == "CY" || s == "CZ" || s == "DE"
  || s == "DK" || s == "EE" || s == "ES" || s == "FI" || s == "FR" || s == "GR"
  || s == "HR" || s == "HU" || s == "IE" || s == "IT" || s == "LT" || s == "LU"
  || s == "LV" || s == "MT" || s == "NL" || s == "PL" || s == "PT" || s == "RO"
  || s == "SE" || s == "SI" || s == "SK"
}

// Local exact-real round-to-cents idiom: floor(v*S+1/2)/S (S=100).
// Not applied to any output: this kernel echoes transaction_value unchanged.
function round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function deadlineMinutes(invoice_valid: bool, invoice_minutes: int): int
{
  if invoice_valid then invoice_minutes + 14400 else 0
}

// ECMAScript WhiteSpace and LineTerminator code units, as removed by String.prototype.trim
function IsJsSpace(u: int): bool
{
  (9 <= u <= 13) || u == 32 || u == 160 || u == 5760 || (8192 <= u <= 8202) ||
  u == 8232 || u == 8233 || u == 8239 || u == 8287 || u == 12288 || u == 65279
}

function SkipStart(s: seq<int>, i: nat): nat
  requires i <= |s|
  ensures i <= SkipStart(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && IsJsSpace(s[i]) then SkipStart(s, i + 1) else i
}

function SkipEnd(s: seq<int>, lo: nat, j: nat): nat
  requires lo <= j <= |s|
  ensures lo <= SkipEnd(s, lo, j) <= j
  decreases j
{
  if j > lo && IsJsSpace(s[j - 1]) then SkipEnd(s, lo, j - 1) else j
}

function Trim(s: seq<int>): seq<int>
{
  var lo := SkipStart(s, 0);
  s[lo..SkipEnd(s, lo, |s|)]
}

// JavaScript String.prototype.toUpperCase tables (Unicode 17.0), generated from node.
function SimpleUpper(cp: int): int
{
  if cp <= 424 then (
  if 97 <= cp <= 122 then cp - 32 else
  if cp == 181 then cp + 743 else
  if 224 <= cp <= 246 then cp - 32 else
  if 248 <= cp <= 254 then cp - 32 else
  if cp == 255 then cp + 121 else
  if 257 <= cp <= 303 && (cp - 257) % 2 == 0 then cp - 1 else
  if cp == 305 then cp - 232 else
  if 307 <= cp <= 311 && (cp - 307) % 2 == 0 then cp - 1 else
  if 314 <= cp <= 328 && (cp - 314) % 2 == 0 then cp - 1 else
  if 331 <= cp <= 375 && (cp - 331) % 2 == 0 then cp - 1 else
  if 378 <= cp <= 382 && (cp - 378) % 2 == 0 then cp - 1 else
  if cp == 383 then cp - 300 else
  if cp == 384 then cp + 195 else
  if 387 <= cp <= 389 && (cp - 387) % 2 == 0 then cp - 1 else
  if cp == 392 then cp - 1 else
  if cp == 396 then cp - 1 else
  if cp == 402 then cp - 1 else
  if cp == 405 then cp + 97 else
  if cp == 409 then cp - 1 else
  if cp == 410 then cp + 163 else
  if cp == 411 then cp + 42561 else
  if cp == 414 then cp + 130 else
  if 417 <= cp <= 421 && (cp - 417) % 2 == 0 then cp - 1 else
  if cp == 424 then cp - 1 else
  cp
  ) else
  if cp <= 591 then (
  if cp == 429 then cp - 1 else
  if cp == 432 then cp - 1 else
  if 436 <= cp <= 438 && (cp - 436) % 2 == 0 then cp - 1 else
  if cp == 441 then cp - 1 else
  if cp == 445 then cp - 1 else
  if cp == 447 then cp + 56 else
  if cp == 453 then cp - 1 else
  if cp == 454 then cp - 2 else
  if cp == 456 then cp - 1 else
  if cp == 457 then cp - 2 else
  if cp == 459 then cp - 1 else
  if cp == 460 then cp - 2 else
  if 462 <= cp <= 476 && (cp - 462) % 2 == 0 then cp - 1 else
  if cp == 477 then cp - 79 else
  if 479 <= cp <= 495 && (cp - 479) % 2 == 0 then cp - 1 else
  if cp == 498 then cp - 1 else
  if cp == 499 then cp - 2 else
  if cp == 501 then cp - 1 else
  if 505 <= cp <= 543 && (cp - 505) % 2 == 0 then cp - 1 else
  if 547 <= cp <= 563 && (cp - 547) % 2 == 0 then cp - 1 else
  if cp == 572 then cp - 1 else
  if 575 <= cp <= 576 then cp + 10815 else
  if cp == 578 then cp - 1 else
  if 583 <= cp <= 591 && (cp - 583) % 2 == 0 then cp - 1 else
  cp
  ) else
  if cp <= 629 then (
  if cp == 592 then cp + 10783 else
  if cp == 593 then cp + 10780 else
  if cp == 594 then cp + 10782 else
  if cp == 595 then cp - 210 else
  if cp == 596 then cp - 206 else
  if 598 <= cp <= 599 then cp - 205 else
  if cp == 601 then cp - 202 else
  if cp == 603 then cp - 203 else
  if cp == 604 then cp + 42319 else
  if cp == 608 then cp - 205 else
  if cp == 609 then cp + 42315 else
  if cp == 611 then cp - 207 else
  if cp == 612 then cp + 42343 else
  if cp == 613 then cp + 42280 else
  if cp == 614 then cp + 42308 else
  if cp == 616 then cp - 209 else
  if cp == 617 then cp - 211 else
  if cp == 618 then cp + 42308 else
  if cp == 619 then cp + 10743 else
  if cp == 620 then cp + 42305 else
  if cp == 623 then cp - 211 else
  if cp == 625 then cp + 10749 else
  if cp == 626 then cp - 213 else
  if cp == 629 then cp - 214 else
  cp
  ) else
  if cp <= 976 then (
  if cp == 637 then cp + 10727 else
  if cp == 640 then cp - 218 else
  if cp == 642 then cp + 42307 else
  if cp == 643 then cp - 218 else
  if cp == 647 then cp + 42282 else
  if cp == 648 then cp - 218 else
  if cp == 649 then cp - 69 else
  if 650 <= cp <= 651 then cp - 217 else
  if cp == 652 then cp - 71 else
  if cp == 658 then cp - 219 else
  if cp == 669 then cp + 42261 else
  if cp == 670 then cp + 42258 else
  if cp == 837 then cp + 84 else
  if 881 <= cp <= 883 && (cp - 881) % 2 == 0 then cp - 1 else
  if cp == 887 then cp - 1 else
  if 891 <= cp <= 893 then cp + 130 else
  if cp == 940 then cp - 38 else
  if 941 <= cp <= 943 then cp - 37 else
  if 945 <= cp <= 961 then cp - 32 else
  if cp == 962 then cp - 31 else
  if 963 <= cp <= 971 then cp - 32 else
  if cp == 972 then cp - 64 else
  if 973 <= cp <= 974 then cp - 63 else
  if cp == 976 then cp - 62 else
  cp
  ) else
  if cp <= 7296 then (
  if cp == 977 then cp - 57 else
  if cp == 981 then cp - 47 else
  if cp == 982 then cp - 54 else
  if cp == 983 then cp - 8 else
  if 985 <= cp <= 1007 && (cp - 985) % 2 == 0 then cp - 1 else
  if cp == 1008 then cp - 86 else
  if cp == 1009 then cp - 80 else
  if cp == 1010 then cp + 7 else
  if cp == 1011 then cp - 116 else
  if cp == 1013 then cp - 96 else
  if cp == 1016 then cp - 1 else
  if cp == 1019 then cp - 1 else
  if 1072 <= cp <= 1103 then cp - 32 else
  if 1104 <= cp <= 1119 then cp - 80 else
  if 1121 <= cp <= 1153 && (cp - 1121) % 2 == 0 then cp - 1 else
  if 1163 <= cp <= 1215 && (cp - 1163) % 2 == 0 then cp - 1 else
  if 1218 <= cp <= 1230 && (cp - 1218) % 2 == 0 then cp - 1 else
  if cp == 1231 then cp - 15 else
  if 1233 <= cp <= 1327 && (cp - 1233) % 2 == 0 then cp - 1 else
  if 1377 <= cp <= 1414 then cp - 48 else
  if 4304 <= cp <= 4346 then cp + 3008 else
  if 4349 <= cp <= 4351 then cp + 3008 else
  if 5112 <= cp <= 5117 then cp - 8 else
  if cp == 7296 then cp - 6254 else
  cp
  ) else
  if cp <= 8055 then (
  if cp == 7297 then cp - 6253 else
  if cp == 7298 then cp - 6244 else
  if 7299 <= cp <= 7300 then cp - 6242 else
  if cp == 7301 then cp - 6243 else
  if cp == 7302 then cp - 6236 else
  if cp == 7303 then cp - 6181 else
  if cp == 7304 then cp + 35266 else
  if cp == 7306 then cp - 1 else
  if cp == 7545 then cp + 35332 else
  if cp == 7549 then cp + 3814 else
  if cp == 7566 then cp + 35384 else
  if 7681 <= cp <= 7829 && (cp - 7681) % 2 == 0 then cp - 1 else
  if cp == 7835 then cp - 59 else
  if 7841 <= cp <= 7935 && (cp - 7841) % 2 == 0 then cp - 1 else
  if 7936 <= cp <= 7943 then cp + 8 else
  if 7952 <= cp <= 7957 then cp + 8 else
  if 7968 <= cp <= 7975 then cp + 8 else
  if 7984 <= cp <= 7991 then cp + 8 else
  if 8000 <= cp <= 8005 then cp + 8 else
  if 8017 <= cp <= 8023 && (cp - 8017) % 2 == 0 then cp + 8 else
  if 8032 <= cp <= 8039 then cp + 8 else
  if 8048 <= cp <= 8049 then cp + 74 else
  if 8050 <= cp <= 8053 then cp + 86 else
  if 8054 <= cp <= 8055 then cp + 100 else
  cp
  ) else
  if cp <= 11559 then (
  if 8056 <= cp <= 8057 then cp + 128 else
  if 8058 <= cp <= 8059 then cp + 112 else
  if 8060 <= cp <= 8061 then cp + 126 else
  if 8112 <= cp <= 8113 then cp + 8 else
  if cp == 8126 then cp - 7205 else
  if 8144 <= cp <= 8145 then cp + 8 else
  if 8160 <= cp <= 8161 then cp + 8 else
  if cp == 8165 then cp + 7 else
  if cp == 8526 then cp - 28 else
  if 8560 <= cp <= 8575 then cp - 16 else
  if cp == 8580 then cp - 1 else
  if 9424 <= cp <= 9449 then cp - 26 else
  if 11312 <= cp <= 11359 then cp - 48 else
  if cp == 11361 then cp - 1 else
  if cp == 11365 then cp - 10795 else
  if cp == 11366 then cp - 10792 else
  if 11368 <= cp <= 11372 && (cp - 11368) % 2 == 0 then cp - 1 else
  if cp == 11379 then cp - 1 else
  if cp == 11382 then cp - 1 else
  if 11393 <= cp <= 11491 && (cp - 11393) % 2 == 0 then cp - 1 else
  if 11500 <= cp <= 11502 && (cp - 11500) % 2 == 0 then cp - 1 else
  if cp == 11507 then cp - 1 else
  if 11520 <= cp <= 11557 then cp - 7264 else
  if cp == 11559 then cp - 7264 else
  cp
  ) else
  if cp <= 67004 then (
  if cp == 11565 then cp - 7264 else
  if 42561 <= cp <= 42605 && (cp - 42561) % 2 == 0 then cp - 1 else
  if 42625 <= cp <= 42651 && (cp - 42625) % 2 == 0 then cp - 1 else
  if 42787 <= cp <= 42799 && (cp - 42787) % 2 == 0 then cp - 1 else
  if 42803 <= cp <= 42863 && (cp - 42803) % 2 == 0 then cp - 1 else
  if 42874 <= cp <= 42876 && (cp - 42874) % 2 == 0 then cp - 1 else
  if 42879 <= cp <= 42887 && (cp - 42879) % 2 == 0 then cp - 1 else
  if cp == 42892 then cp - 1 else
  if 42897 <= cp <= 42899 && (cp - 42897) % 2 == 0 then cp - 1 else
  if cp == 42900 then cp + 48 else
  if 42903 <= cp <= 42921 && (cp - 42903) % 2 == 0 then cp - 1 else
  if 42933 <= cp <= 42947 && (cp - 42933) % 2 == 0 then cp - 1 else
  if 42952 <= cp <= 42954 && (cp - 42952) % 2 == 0 then cp - 1 else
  if 42957 <= cp <= 42971 && (cp - 42957) % 2 == 0 then cp - 1 else
  if cp == 42998 then cp - 1 else
  if cp == 43859 then cp - 928 else
  if 43888 <= cp <= 43967 then cp - 38864 else
  if 65345 <= cp <= 65370 then cp - 32 else
  if 66600 <= cp <= 66639 then cp - 40 else
  if 66776 <= cp <= 66811 then cp - 40 else
  if 66967 <= cp <= 66977 then cp - 39 else
  if 66979 <= cp <= 66993 then cp - 39 else
  if 66995 <= cp <= 67001 then cp - 39 else
  if 67003 <= cp <= 67004 then cp - 39 else
  cp
  ) else
  (
  if 68800 <= cp <= 68850 then cp - 64 else
  if 68976 <= cp <= 68997 then cp - 32 else
  if 71872 <= cp <= 71903 then cp - 32 else
  if 93792 <= cp <= 93823 then cp - 32 else
  if 93883 <= cp <= 93907 then cp - 27 else
  if 125218 <= cp <= 125251 then cp - 34 else
  cp
  )
}

function MultiUpper(cp: int): seq<int>
{
  if cp <= 8074 then (
  if cp == 223 then [83, 83] else
  if cp == 329 then [700, 78] else
  if cp == 496 then [74, 780] else
  if cp == 912 then [921, 776, 769] else
  if cp == 944 then [933, 776, 769] else
  if cp == 1415 then [1333, 1362] else
  if cp == 7830 then [72, 817] else
  if cp == 7831 then [84, 776] else
  if cp == 7832 then [87, 778] else
  if cp == 7833 then [89, 778] else
  if cp == 7834 then [65, 702] else
  if cp == 8016 then [933, 787] else
  if cp == 8018 then [933, 787, 768] else
  if cp == 8020 then [933, 787, 769] else
  if cp == 8022 then [933, 787, 834] else
  if cp == 8064 then [7944, 921] else
  if cp == 8065 then [7945, 921] else
  if cp == 8066 then [7946, 921] else
  if cp == 8067 then [7947, 921] else
  if cp == 8068 then [7948, 921] else
  if cp == 8069 then [7949, 921] else
  if cp == 8070 then [7950, 921] else
  if cp == 8071 then [7951, 921] else
  if cp == 8072 then [7944, 921] else
  if cp == 8073 then [7945, 921] else
  if cp == 8074 then [7946, 921] else
  []
  ) else
  if cp <= 8100 then (
  if cp == 8075 then [7947, 921] else
  if cp == 8076 then [7948, 921] else
  if cp == 8077 then [7949, 921] else
  if cp == 8078 then [7950, 921] else
  if cp == 8079 then [7951, 921] else
  if cp == 8080 then [7976, 921] else
  if cp == 8081 then [7977, 921] else
  if cp == 8082 then [7978, 921] else
  if cp == 8083 then [7979, 921] else
  if cp == 8084 then [7980, 921] else
  if cp == 8085 then [7981, 921] else
  if cp == 8086 then [7982, 921] else
  if cp == 8087 then [7983, 921] else
  if cp == 8088 then [7976, 921] else
  if cp == 8089 then [7977, 921] else
  if cp == 8090 then [7978, 921] else
  if cp == 8091 then [7979, 921] else
  if cp == 8092 then [7980, 921] else
  if cp == 8093 then [7981, 921] else
  if cp == 8094 then [7982, 921] else
  if cp == 8095 then [7983, 921] else
  if cp == 8096 then [8040, 921] else
  if cp == 8097 then [8041, 921] else
  if cp == 8098 then [8042, 921] else
  if cp == 8099 then [8043, 921] else
  if cp == 8100 then [8044, 921] else
  []
  ) else
  if cp <= 8150 then (
  if cp == 8101 then [8045, 921] else
  if cp == 8102 then [8046, 921] else
  if cp == 8103 then [8047, 921] else
  if cp == 8104 then [8040, 921] else
  if cp == 8105 then [8041, 921] else
  if cp == 8106 then [8042, 921] else
  if cp == 8107 then [8043, 921] else
  if cp == 8108 then [8044, 921] else
  if cp == 8109 then [8045, 921] else
  if cp == 8110 then [8046, 921] else
  if cp == 8111 then [8047, 921] else
  if cp == 8114 then [8122, 921] else
  if cp == 8115 then [913, 921] else
  if cp == 8116 then [902, 921] else
  if cp == 8118 then [913, 834] else
  if cp == 8119 then [913, 834, 921] else
  if cp == 8124 then [913, 921] else
  if cp == 8130 then [8138, 921] else
  if cp == 8131 then [919, 921] else
  if cp == 8132 then [905, 921] else
  if cp == 8134 then [919, 834] else
  if cp == 8135 then [919, 834, 921] else
  if cp == 8140 then [919, 921] else
  if cp == 8146 then [921, 776, 768] else
  if cp == 8147 then [921, 776, 769] else
  if cp == 8150 then [921, 834] else
  []
  ) else
  (
  if cp == 8151 then [921, 776, 834] else
  if cp == 8162 then [933, 776, 768] else
  if cp == 8163 then [933, 776, 769] else
  if cp == 8164 then [929, 787] else
  if cp == 8166 then [933, 834] else
  if cp == 8167 then [933, 776, 834] else
  if cp == 8178 then [8186, 921] else
  if cp == 8179 then [937, 921] else
  if cp == 8180 then [911, 921] else
  if cp == 8182 then [937, 834] else
  if cp == 8183 then [937, 834, 921] else
  if cp == 8188 then [937, 921] else
  if cp == 64256 then [70, 70] else
  if cp == 64257 then [70, 73] else
  if cp == 64258 then [70, 76] else
  if cp == 64259 then [70, 70, 73] else
  if cp == 64260 then [70, 70, 76] else
  if cp == 64261 then [83, 84] else
  if cp == 64262 then [83, 84] else
  if cp == 64275 then [1348, 1350] else
  if cp == 64276 then [1348, 1333] else
  if cp == 64277 then [1348, 1339] else
  if cp == 64278 then [1358, 1350] else
  if cp == 64279 then [1348, 1341] else
  []
  )
}

function UpperCodePoint(cp: int): seq<int>
{
  var m := MultiUpper(cp);
  if |m| != 0 then m else var u := SimpleUpper(cp); if u < 65536 then [u] else [55296 + (u - 65536) / 1024, 56320 + (u - 65536) % 1024]
}

function UpperFrom(s: seq<int>, i: nat, acc: seq<int>): seq<int>
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then acc
  else if 55296 <= s[i] < 56320 && i + 1 < |s| && 56320 <= s[i + 1] < 57344 then
    UpperFrom(s, i + 2, acc + UpperCodePoint(65536 + (s[i] - 55296) * 1024 + (s[i + 1] - 56320)))
  else
    UpperFrom(s, i + 1, acc + UpperCodePoint(s[i]))
}

function Chars(u: seq<int>): seq<char>
{
  seq(|u|, i requires 0 <= i < |u| => var x := u[i]; if 0 <= x < 55296 || 57344 <= x < 65536 then x as char else if 55296 <= x < 57344 then (x - 55296 + 983040) as char else '?')
}

function Units(s: seq<char>): seq<int>
{
  seq(|s|, i requires 0 <= i < |s| => if 983040 <= s[i] as int < 985088 then s[i] as int - 983040 + 55296 else s[i] as int)
}

function {:opaque} Norm(v: JVal): seq<char>
{
  if v.JStr? then Chars(UpperFrom(Trim(v.units), 0, [])) else ""
}

function {:opaque} SupplyText(v: JVal): seq<char>
{
  Chars(if v.JStr? then v.units else [])
}

function {:opaque} VatOk(v: JVal): bool
{
  v.JStr? && |Trim(v.units)| > 0
}

function OrNull(cc: seq<char>): JText
{
  if |cc| == 0 then TNull else TStr(Units(cc))
}

// ---- Number(x) ----
function Pow(b: nat, n: nat): int
{
  if n == 0 then 1 else b * Pow(b, n - 1)
}

function DigitRun(s: seq<int>, i: nat, radix: int): nat
  requires i <= |s|
  ensures i <= DigitRun(s, i, radix) <= |s|
  decreases |s| - i
{
  if i < |s| && (var u := s[i]; if 48 <= u <= 57 then u - 48 else if 65 <= u <= 90 then u - 55 else if 97 <= u <= 122 then u - 87 else 99) < radix then DigitRun(s, i + 1, radix) else i
}

function Value(s: seq<int>, i: nat, radix: int, acc: int): int
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then acc else Value(s, i + 1, radix, acc * radix + (var u := s[i]; if 48 <= u <= 57 then u - 48 else if 65 <= u <= 90 then u - 55 else if 97 <= u <= 122 then u - 87 else 99))
}

function DigitCount(m: int): nat
  decreases if m > 0 then m else 0
{
  if m < 10 then 1 else 1 + DigitCount(m / 10)
}

// Number(x) is kept when finite, else 0; magnitudes up to 2^-1075 round to a signed zero.
function Finish(neg: bool, m: int, e: int): Num
{
  if m == 0 then Num(neg, 0, 0)
  else if DigitCount(m) + e > 309 then Num(false, 0, 0)
  else if DigitCount(m) + e <= -324 then Num(neg, 0, 0)
  else if e >= 0 then (if m * Pow(10, e) >= (Pow(2, 1024) - Pow(2, 970)) then Num(false, 0, 0) else Num(neg, m, e))
  else if m >= (Pow(2, 1024) - Pow(2, 970)) * Pow(10, -e) then Num(false, 0, 0)
  else if m * Pow(2, 1075) <= Pow(10, -e) then Num(neg, 0, 0)
  else Num(neg, m, e)
}

function ParseExponent(s: seq<int>, i: nat, neg: bool, m: int, scale: int): Num
  requires i <= |s|
{
  if i == |s| then Finish(neg, m, scale)
  else if s[i] != 101 && s[i] != 69 then Num(false, 0, 0)
  else
    var down := i + 1 < |s| && s[i + 1] == 45;
    var j := if i + 1 < |s| && (s[i + 1] == 43 || s[i + 1] == 45) then i + 2 else i + 1;
    if j < |s| && DigitRun(s, j, 10) == |s| then Finish(neg, m, if down then scale - Value(s, j, 10, 0) else scale + Value(s, j, 10, 0))
    else Num(false, 0, 0)
}

function ParseDecimal(s: seq<int>, neg: bool): Num
{
  var a := DigitRun(s, 0, 10);
  var dot := a < |s| && s[a] == 46;
  var f := if dot then a + 1 else a;
  var b := DigitRun(s, f, 10);
  if a == 0 && b == f then Num(false, 0, 0)
  else ParseExponent(s, b, neg, Value(s[..a] + s[f..b], 0, 10, 0), -(b - f))
}

// StringToNumber; NaN and Infinity give 0, as the kernel's Number.isFinite test does.
function ParseNumber(raw: seq<int>): Num
{
  var s := Trim(raw);
  if |s| == 0 then Num(false, 0, 0)
  else if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88 || s[1] == 111 || s[1] == 79 || s[1] == 98 || s[1] == 66) then
    (var radix := if s[1] == 120 || s[1] == 88 then 16 else if s[1] == 111 || s[1] == 79 then 8 else 2;
     if |s| > 2 && DigitRun(s, 2, radix) == |s| && Value(s, 2, radix, 0) < Pow(2, 1024) - Pow(2, 970)
     then Num(false, Value(s, 2, radix, 0), 0) else Num(false, 0, 0))
  else if s[0] == 45 then ParseDecimal(s[1..], true)
  else if s[0] == 43 then ParseDecimal(s[1..], false)
  else ParseDecimal(s, false)
}

// The number of a value met inside a one-element array (it is first turned into text).
function ElementNumber(v: JVal): Num
  decreases v
{
  match v
  case JNum(t) => var n := ParseNumber(t); if n.mant == 0 then Num(false, 0, 0) else n
  case JStr(u) => ParseNumber(u)
  case JArr(a) => if |a| == 1 then ElementNumber(a[0]) else Num(false, 0, 0)
  case _ => Num(false, 0, 0)
}

function {:opaque} NumberOf(v: JVal): Num
{
  match v
  case JBool(b) => Num(false, if b then 1 else 0, 0)
  case JNum(t) => ParseNumber(t)
  case JStr(u) => ParseNumber(u)
  case JArr(a) => if |a| == 1 then ElementNumber(a[0]) else Num(false, 0, 0)
  case _ => Num(false, 0, 0)
}

predicate NonNegative(n: Num)
{
  !n.neg || n.mant == 0
}

// ---- invoice date ----
function DateText(v: JVal): seq<int>
  decreases v
{
  match v
  case JStr(u) => u
  case JArr(a) => if |a| == 1 then DateText(a[0]) else []
  case _ => []
}

predicate DatePattern(s: seq<int>)
{
  |s| == 10 && 48 <= s[0] <= 57 && 48 <= s[1] <= 57 && 48 <= s[2] <= 57 && 48 <= s[3] <= 57 && s[4] == 45 && 48 <= s[5] <= 57 && 48 <= s[6] <= 57 && s[7] == 45 && 48 <= s[8] <= 57 && 48 <= s[9] <= 57
}

// V8 accepts any day 1..31 in any month and rolls over; other values make the kernel throw.
function {:opaque} InvoiceValid(v: JVal): bool
{
  var s := DateText(v);
  DatePattern(s) && 1 <= (s[5] - 48) * 10 + s[6] - 48 <= 12 && 1 <= (s[8] - 48) * 10 + s[9] - 48 <= 31
}

function DaysFromCivil(y: int, m: int, d: int): int
{
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var doy := (153 * (if m > 2 then m - 3 else m + 9) + 2) / 5 + d - 1;
  era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
}

function {:opaque} InvoiceMinutes(v: JVal): int
{
  var s := DateText(v);
  if DatePattern(s) then DaysFromCivil((s[0] - 48) * 1000 + (s[1] - 48) * 100 + (s[2] - 48) * 10 + s[3] - 48, (s[5] - 48) * 10 + s[6] - 48, (s[8] - 48) * 10 + s[9] - 48) * 1440 else 0
}

predicate Modelled(v: JVal)
  decreases v
{
  !v.JUnknown? && (v.JArr? ==> forall i :: 0 <= i < |v.elems| ==> Modelled(v.elems[i]))
}

function {:opaque} InDomain(a: JVal, b: JVal, c: JVal, d: JVal, e: JVal, f: JVal, g: JVal): bool
{
  Modelled(a) && Modelled(b) && Modelled(c) && Modelled(d) && Modelled(e) && Modelled(f) && Modelled(g)
}

datatype Out = Out(
  drr_in_scope: bool,
  intra_eu: bool,
  is_b2b: bool,
  seller_member_state: seq<char>,
  buyer_member_state: seq<char>,
  reporting_deadline_valid: bool,
  reporting_deadline_minutes: int,
  mandatory_from: seq<char>,
  transaction_value: Num,
  data_elements_ok: bool,
  seller_out: JText,
  buyer_out: JText,
  reporting_deadline: JDate,
  in_domain: bool
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures round2(a) <= round2(b)
{
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
  var fa := (a * 100.0 + 0.5).Floor;
  var fb := (b * 100.0 + 0.5).Floor;
  assert (fa as real) <= (fb as real);
  assert (fa as real) / 100.0 <= (fb as real) / 100.0;
}

// SPEC M1: the +10-calendar-day deadline is monotone in invoice date.
lemma DeadlineMono(a: int, b: int)
  requires a <= b
  ensures deadlineMinutes(true, a) <= deadlineMinutes(true, b)
{
}

// SPEC M2: data_elements_ok is monotone in transaction_value.
lemma DataElementsMono(vA: real, vB: real, hs: bool, hb: bool)
  requires vA <= vB
  ensures (hs && hb && vA >= 0.0) ==> (hs && hb && vB >= 0.0)
{
}

method TwinCompute(seller: JVal, buyer: JVal, supply: JVal, seller_vat: JVal, buyer_vat: JVal, value: JVal, invoice: JVal)
  returns (o: Out)
  // SPEC S1
  ensures o.drr_in_scope == (o.intra_eu && o.is_b2b)
  // SPEC S2
  ensures o.intra_eu == (IsMemberState(Norm(seller)) && IsMemberState(Norm(buyer)) && Norm(seller) != Norm(buyer))
  // SPEC S3
  ensures o.is_b2b == (SupplyText(supply) == "B2B")
  // SPEC S4
  ensures o.seller_member_state == Norm(seller) && o.buyer_member_state == Norm(buyer)
  // SPEC S5
  ensures o.reporting_deadline_valid == InvoiceValid(invoice)
  // SPEC S6
  ensures o.reporting_deadline_minutes == (if InvoiceValid(invoice) then InvoiceMinutes(invoice) + 14400 else 0)
  // SPEC S7
  ensures o.transaction_value == NumberOf(value)
  // SPEC S8
  ensures o.data_elements_ok == (VatOk(seller_vat) && VatOk(buyer_vat) && NonNegative(NumberOf(value)))
  // SPEC S9
  ensures o.mandatory_from == "2030-07-01"
  // SPEC S10 (payload codes: empty becomes null)
  ensures o.seller_out == OrNull(o.seller_member_state) && o.buyer_out == OrNull(o.buyer_member_state)
  // SPEC S11 (payload deadline)
  ensures o.reporting_deadline == (if o.reporting_deadline_valid then Deadline(o.reporting_deadline_minutes) else NoDeadline)
  // SPEC S12 (out of domain)
  ensures o.in_domain == InDomain(seller, buyer, supply, seller_vat, buyer_vat, value, invoice)
{
  var s := Norm(seller);
  var b := Norm(buyer);
  var intra := IsMemberState(s) && IsMemberState(b) && s != b;
  var b2b := SupplyText(supply) == "B2B";
  var txn := NumberOf(value);
  var ok := VatOk(seller_vat) && VatOk(buyer_vat) && NonNegative(txn);
  var valid := InvoiceValid(invoice);
  var dmin := if valid then InvoiceMinutes(invoice) + 14400 else 0;
  var dl := if valid then Deadline(dmin) else NoDeadline;
  var dom := InDomain(seller, buyer, supply, seller_vat, buyer_vat, value, invoice);
  o := Out(intra && b2b, intra, b2b, s, b, valid, dmin, "2030-07-01", txn, ok, OrNull(s), OrNull(b), dl, dom);
}

method TwinComputeFull(seller: JVal, buyer: JVal, supply: JVal, seller_vat: JVal, buyer_vat: JVal, value: JVal, invoice: JVal) returns (o: Out)
{
  o := TwinCompute(seller, buyer, supply, seller_vat, buyer_vat, value, invoice);
}

method AssertSpec(seller: JVal, buyer: JVal, supply: JVal, seller_vat: JVal, buyer_vat: JVal, value: JVal, invoice: JVal)
{
  var o := TwinCompute(seller, buyer, supply, seller_vat, buyer_vat, value, invoice);
  assert o.drr_in_scope == (o.intra_eu && o.is_b2b);
  assert o.intra_eu == (IsMemberState(Norm(seller)) && IsMemberState(Norm(buyer)) && Norm(seller) != Norm(buyer));
  assert o.is_b2b == (SupplyText(supply) == "B2B");
  assert o.seller_member_state == Norm(seller) && o.buyer_member_state == Norm(buyer);
  assert o.reporting_deadline_valid == InvoiceValid(invoice);
  assert o.reporting_deadline_minutes == (if InvoiceValid(invoice) then InvoiceMinutes(invoice) + 14400 else 0);
  assert o.transaction_value == NumberOf(value);
  assert o.data_elements_ok == (VatOk(seller_vat) && VatOk(buyer_vat) && NonNegative(NumberOf(value)));
  assert o.mandatory_from == "2030-07-01";
  assert o.seller_out == OrNull(o.seller_member_state) && o.buyer_out == OrNull(o.buyer_member_state);
  assert o.reporting_deadline == (if o.reporting_deadline_valid then Deadline(o.reporting_deadline_minutes) else NoDeadline);
  assert o.in_domain == InDomain(seller, buyer, supply, seller_vat, buyer_vat, value, invoice);
}
