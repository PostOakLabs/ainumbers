// Target: art-168-eudr-country-benchmark-risk-scorer
//
// Model of compute(pp) over exact reals/ints: inspection_rate_pct is a real. NO float
// types anywhere. The model receives the RAW country_code, tagged by the driver: undefined,
// a string as its UTF-16 code units, or any other value. The default '', the type test, trim,
// toUpperCase and the empty-to-null rule are all modelled here. A JavaScript string is held
// as one Dafny char per UTF-16 code unit (surrogate units are stored at U+F0000..U+F07FF), so
// |cc| equals the JavaScript .length. The kernel performs no rounding. Clause ids S1-S8 are
// AGREED, S9 is CANDIDATE (pass B only).

datatype JsValue = JUndefined | JString(units: seq<int>) | JOther

datatype JCountry = JNull | JStr(units: seq<int>)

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
function Simple0(cp: int): int
{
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
}

function Simple1(cp: int): int
{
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
}

function Simple2(cp: int): int
{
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
}

function Simple3(cp: int): int
{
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
}

function Simple4(cp: int): int
{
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
}

function Simple5(cp: int): int
{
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
}

function Simple6(cp: int): int
{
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
}

function Simple7(cp: int): int
{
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
}

function Simple8(cp: int): int
{
  if 68800 <= cp <= 68850 then cp - 64 else
  if 68976 <= cp <= 68997 then cp - 32 else
  if 71872 <= cp <= 71903 then cp - 32 else
  if 93792 <= cp <= 93823 then cp - 32 else
  if 93883 <= cp <= 93907 then cp - 27 else
  if 125218 <= cp <= 125251 then cp - 34 else
  cp
}

function SimpleUpper(cp: int): int
{
  if cp <= 424 then Simple0(cp) else
  if cp <= 591 then Simple1(cp) else
  if cp <= 629 then Simple2(cp) else
  if cp <= 976 then Simple3(cp) else
  if cp <= 7296 then Simple4(cp) else
  if cp <= 8055 then Simple5(cp) else
  if cp <= 11559 then Simple6(cp) else
  if cp <= 67004 then Simple7(cp) else
  Simple8(cp)
}

function Multi0(cp: int): seq<int>
{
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
}

function Multi1(cp: int): seq<int>
{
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
}

function Multi2(cp: int): seq<int>
{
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
}

function Multi3(cp: int): seq<int>
{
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
}

function MultiUpper(cp: int): seq<int>
{
  if cp <= 8074 then Multi0(cp) else
  if cp <= 8100 then Multi1(cp) else
  if cp <= 8150 then Multi2(cp) else
  Multi3(cp)
}

function Encode(cp: int): seq<int>
{
  if cp < 65536 then [cp] else [55296 + (cp - 65536) / 1024, 56320 + (cp - 65536) % 1024]
}

function UpperCodePoint(cp: int): seq<int>
{
  var m := MultiUpper(cp);
  if |m| != 0 then m else Encode(SimpleUpper(cp))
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

function UnitChar(u: int): char
{
  if 0 <= u < 55296 || 57344 <= u < 65536 then u as char
  else if 55296 <= u < 57344 then (u - 55296 + 983040) as char
  else '?'
}

function UnitOf(c: char): int
{
  if 983040 <= c as int < 985088 then c as int - 983040 + 55296 else c as int
}

function Chars(u: seq<int>): seq<char>
{
  seq(|u|, i requires 0 <= i < |u| => UnitChar(u[i]))
}

function Units(s: seq<char>): seq<int>
{
  seq(|s|, i requires 0 <= i < |s| => UnitOf(s[i]))
}

function Norm(input: JsValue): seq<char>
{
  if input.JString? then Chars(UpperFrom(Trim(input.units), 0, [])) else ""
}

lemma UnitRoundTrip(u: int)
  requires 0 <= u < 65536
  ensures UnitOf(UnitChar(u)) == u
{
}

function IsLowCC(cc: seq<char>): bool
{
  cc == "AT" || cc == "BE" || cc == "BG" || cc == "CY" || cc == "CZ" ||
  cc == "DE" || cc == "DK" || cc == "EE" || cc == "ES" || cc == "FI" ||
  cc == "FR" || cc == "GR" || cc == "HR" || cc == "HU" || cc == "IE" ||
  cc == "IT" || cc == "LT" || cc == "LU" || cc == "LV" || cc == "MT" ||
  cc == "NL" || cc == "PL" || cc == "PT" || cc == "RO" || cc == "SE" ||
  cc == "SI" || cc == "SK" || cc == "IS" || cc == "LI" || cc == "NO" ||
  cc == "CH" || cc == "GB"
}

function IsHighCC(cc: seq<char>): bool
{
  cc == "CD" || cc == "MG" || cc == "MM" || cc == "LA" || cc == "KH"
}

function RateOf(risk: seq<char>): real
{
  if risk == "low" then 1.0
  else if risk == "standard" then 3.0
  else if risk == "high" then 9.0
  else 0.0
}

function DDOF(risk: seq<char>): seq<char>
{
  if risk == "low" then LOW_DD()
  else if risk == "standard" then STD_DD()
  else if risk == "high" then HIGH_DD()
  else UNKNOWN_DD()
}

function LOW_DD(): seq<char>
{
  "simplified — Art. 13 EUDR (risk assessment; no mitigation measures if negligible deforestation risk)"
}

function STD_DD(): seq<char>
{
  "full — Arts. 8-12 EUDR (supply-chain information, risk assessment, mitigation measures)"
}

function HIGH_DD(): seq<char>
{
  "enhanced — Art. 14 EUDR (full due diligence + additional consultation with competent authorities)"
}

function UNKNOWN_DD(): seq<char>
{
  "full (default until country classified by Commission delegated act)"
}

function DELEGATED_ACT_NOTE(): seq<char>
{
  "Country benchmark list subject to Commission delegated act under EUDR Art. 29 — verify against published classification before filing."
}

lemma LowHighDisjoint(cc: seq<char>)
  ensures !(IsLowCC(cc) && IsHighCC(cc))
{
}

lemma RateOfNonnegative(risk: seq<char>)
  ensures RateOf(risk) >= 0.0
{
}

method TwinCompute(input: JsValue)
  returns (risk: seq<char>, rate: real, dd: seq<char>, country: seq<char>, note: seq<char>, cc: seq<char>, countryOut: JCountry)
  // SPEC S1
  ensures (|cc| == 0 || |cc| != 2) ==> risk == "unknown"
  // SPEC S2
  ensures (|cc| == 2 && IsLowCC(cc)) ==> risk == "low"
  // SPEC S3
  ensures (|cc| == 2 && IsHighCC(cc)) ==> risk == "high"
  // SPEC S4
  ensures (|cc| == 2 && !IsLowCC(cc) && !IsHighCC(cc)) ==> risk == "standard"
  // SPEC S5
  ensures rate == (if risk == "low" then 1.0 else if risk == "standard" then 3.0 else if risk == "high" then 9.0 else 0.0)
  // SPEC S6
  ensures dd == (if risk == "low" then LOW_DD() else if risk == "standard" then STD_DD() else if risk == "high" then HIGH_DD() else UNKNOWN_DD())
  // SPEC S7
  ensures country == (if |cc| == 0 then "" else cc)
  // SPEC S8
  ensures note == DELEGATED_ACT_NOTE()
  // CANDIDATE S9
  ensures risk == "unknown" ==> rate == 0.0
  // SPEC S10
  ensures cc == Norm(input)
  // SPEC S11
  ensures countryOut == (if |cc| == 0 then JNull else JStr(Units(country)))
{
  cc := Norm(input);
  if (|cc| == 0 || |cc| != 2) {
    risk := "unknown";
  } else if (IsLowCC(cc)) {
    risk := "low";
  } else if (IsHighCC(cc)) {
    risk := "high";
  } else {
    risk := "standard";
  }
  rate := RateOf(risk);
  dd := DDOF(risk);
  country := if |cc| == 0 then "" else cc;
  note := DELEGATED_ACT_NOTE();
  countryOut := if |cc| == 0 then JNull else JStr(Units(country));
}

method TwinComputeFull(input: JsValue)
  returns (risk: seq<char>, rate: real, dd: seq<char>, country: seq<char>, note: seq<char>, cc: seq<char>, countryOut: JCountry)
{
  risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
}

method AssertSpec(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert (|cc| == 0 || |cc| != 2) ==> risk == "unknown";
  assert (|cc| == 2 && IsLowCC(cc)) ==> risk == "low";
  assert (|cc| == 2 && IsHighCC(cc)) ==> risk == "high";
  assert (|cc| == 2 && !IsLowCC(cc) && !IsHighCC(cc)) ==> risk == "standard";
  assert rate == (if risk == "low" then 1.0 else if risk == "standard" then 3.0 else if risk == "high" then 9.0 else 0.0);
  assert dd == (if risk == "low" then LOW_DD() else if risk == "standard" then STD_DD() else if risk == "high" then HIGH_DD() else UNKNOWN_DD());
  assert country == (if |cc| == 0 then "" else cc);
  assert note == DELEGATED_ACT_NOTE();
  assert risk == "unknown" ==> rate == 0.0;
  assert cc == Norm(input);
  assert countryOut == (if |cc| == 0 then JNull else JStr(Units(country)));
}

method CheckS1(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert (|cc| == 0 || |cc| != 2) ==> risk == "unknown";
}

method CheckS2(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert (|cc| == 2 && IsLowCC(cc)) ==> risk == "low";
}

method CheckS3(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert (|cc| == 2 && IsHighCC(cc)) ==> risk == "high";
}

method CheckS4(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert (|cc| == 2 && !IsLowCC(cc) && !IsHighCC(cc)) ==> risk == "standard";
}

method CheckS5(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert rate == (if risk == "low" then 1.0 else if risk == "standard" then 3.0 else if risk == "high" then 9.0 else 0.0);
}

method CheckS6(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert dd == (if risk == "low" then LOW_DD() else if risk == "standard" then STD_DD() else if risk == "high" then HIGH_DD() else UNKNOWN_DD());
}

method CheckS7(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert country == (if |cc| == 0 then "" else cc);
}

method CheckS8(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert note == DELEGATED_ACT_NOTE();
}

method CheckS9(input: JsValue)
{
  var risk, rate, dd, country, note, cc, countryOut := TwinCompute(input);
  assert risk == "unknown" ==> rate == 0.0;
}
