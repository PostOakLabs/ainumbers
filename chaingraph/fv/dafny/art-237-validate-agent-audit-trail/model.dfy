// Dafny twin of art-237-validate-agent-audit-trail: compute(pp).output_payload.
// Strings are sequences of UTF-16 code units (int), exactly as the kernel sees them.

datatype JVal = JStr(units: seq<int>) | JBool(b: bool) | JOther

// The eight properties the kernel reads from pp. Anything that is not a string or a boolean (absent, null, number, array, object) is JOther.
datatype Input = Input(agent: JVal, action: JVal, outcome: JVal, trust: JVal, prev: JVal, ecdsa: JVal, detail: JVal, recId: JVal)

datatype Output = Output(
  full: bool, result: seq<int>, agent: seq<int>, action: seq<int>, outcome: seq<int>, trust: seq<int>,
  prev: seq<int>, chainPos: seq<int>, chainValid: bool, ecdsa: bool, requiredOk: bool, score: int,
  errors: seq<seq<int>>, warnings: seq<seq<int>>, detailPresent: bool, detail: seq<int>,
  recPresent: bool, recId: seq<int>, note: seq<int>, basis: seq<int>, table: seq<int>)

function U(s: string): seq<int>
{
  seq(|s|, i requires 0 <= i < |s| => s[i] as int)
}

function Actions(): seq<seq<int>>
{
  [U("READ"), U("WRITE"), U("EXECUTE"), U("QUERY"), U("TRANSFORM"), U("AUTHORIZE"), U("AUTHENTICATE"), U("NOTIFY"), U("ROUTE"), U("OTHER")]
}

function Outcomes(): seq<seq<int>>
{
  [U("SUCCESS"), U("FAILURE"), U("PARTIAL"), U("PENDING"), U("CANCELLED")]
}

function TrustLevels(): seq<seq<int>>
{
  [U("UNTRUSTED"), U("BASIC"), U("ELEVATED"), U("HIGH"), U("VERIFIED")]
}

// ECMAScript WhiteSpace and LineTerminator, as removed by String.prototype.trim
predicate IsWs(c: int)
{
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

function {:tailrecursion true} Lead(s: seq<int>, i: int): (r: int)
  requires 0 <= i <= |s|
  ensures i <= r <= |s|
  ensures forall k :: i <= k < r ==> IsWs(s[k])
  ensures r < |s| ==> !IsWs(s[r])
  decreases |s| - i
{
  if i < |s| && IsWs(s[i]) then Lead(s, i + 1) else i
}

function {:tailrecursion true} Tail(s: seq<int>, lo: int, j: int): (r: int)
  requires 0 <= lo <= j <= |s|
  ensures lo <= r <= j
  ensures forall k :: r <= k < j ==> IsWs(s[k])
  ensures lo < r ==> !IsWs(s[r - 1])
  decreases j - lo
{
  if lo < j && IsWs(s[j - 1]) then Tail(s, lo, j - 1) else j
}

function Trim(s: seq<int>): (t: seq<int>)
  ensures |t| > 0 <==> exists i :: 0 <= i < |s| && !IsWs(s[i])
{
  var a := Lead(s, 0);
  var b := Tail(s, a, |s|);
  assert a < |s| ==> a < b;
  s[a..b]
}

function StrOf(v: JVal): seq<int>
{
  if v.JStr? then v.units else []
}

function Strip(v: JVal): seq<int>
{
  Trim(StrOf(v))
}

function Clip(t: seq<int>, max: nat): seq<int>
{
  if |t| <= max then t else t[..max] + U("[TRUNCATED]")
}

predicate IsHighSur(c: int) { 55296 <= c <= 56319 }

predicate IsLowSur(c: int) { 56320 <= c <= 57343 }

function Enc(cp: int): seq<int>
{
  if cp < 65536 then [cp] else [55296 + (cp - 65536) / 1024, 56320 + (cp - 65536) % 1024]
}

function Map0(cp: int): seq<int>
{
  if 97 <= cp <= 122 then Enc(cp - 32)
  else if cp == 181 then Enc(cp + 743)
  else if cp == 223 then [83, 83]
  else if 224 <= cp <= 246 then Enc(cp - 32)
  else if 248 <= cp <= 254 then Enc(cp - 32)
  else if cp == 255 then Enc(cp + 121)
  else if 257 <= cp <= 303 && (cp - 257) % 2 == 0 then Enc(cp - 1)
  else if cp == 305 then Enc(cp - 232)
  else if 307 <= cp <= 311 && (cp - 307) % 2 == 0 then Enc(cp - 1)
  else if 314 <= cp <= 328 && (cp - 314) % 2 == 0 then Enc(cp - 1)
  else if cp == 329 then [700, 78]
  else if 331 <= cp <= 375 && (cp - 331) % 2 == 0 then Enc(cp - 1)
  else if 378 <= cp <= 382 && (cp - 378) % 2 == 0 then Enc(cp - 1)
  else if cp == 383 then Enc(cp - 300)
  else if cp == 384 then Enc(cp + 195)
  else if 387 <= cp <= 389 && (cp - 387) % 2 == 0 then Enc(cp - 1)
  else if cp == 392 then Enc(cp - 1)
  else if cp == 396 then Enc(cp - 1)
  else if cp == 402 then Enc(cp - 1)
  else if cp == 405 then Enc(cp + 97)
  else if cp == 409 then Enc(cp - 1)
  else if cp == 410 then Enc(cp + 163)
  else if cp == 411 then Enc(cp + 42561)
  else if cp == 414 then Enc(cp + 130)
  else if 417 <= cp <= 421 && (cp - 417) % 2 == 0 then Enc(cp - 1)
  else if cp == 424 then Enc(cp - 1)
  else if cp == 429 then Enc(cp - 1)
  else if cp == 432 then Enc(cp - 1)
  else if 436 <= cp <= 438 && (cp - 436) % 2 == 0 then Enc(cp - 1)
  else if cp == 441 then Enc(cp - 1)
  else if cp == 445 then Enc(cp - 1)
  else if cp == 447 then Enc(cp + 56)
  else if cp == 453 then Enc(cp - 1)
  else if cp == 454 then Enc(cp - 2)
  else if cp == 456 then Enc(cp - 1)
  else if cp == 457 then Enc(cp - 2)
  else if cp == 459 then Enc(cp - 1)
  else if cp == 460 then Enc(cp - 2)
  else if 462 <= cp <= 476 && (cp - 462) % 2 == 0 then Enc(cp - 1)
  else if cp == 477 then Enc(cp - 79)
  else Enc(cp)
}

function Map1(cp: int): seq<int>
{
  if 479 <= cp <= 495 && (cp - 479) % 2 == 0 then Enc(cp - 1)
  else if cp == 496 then [74, 780]
  else if cp == 498 then Enc(cp - 1)
  else if cp == 499 then Enc(cp - 2)
  else if cp == 501 then Enc(cp - 1)
  else if 505 <= cp <= 543 && (cp - 505) % 2 == 0 then Enc(cp - 1)
  else if 547 <= cp <= 563 && (cp - 547) % 2 == 0 then Enc(cp - 1)
  else if cp == 572 then Enc(cp - 1)
  else if 575 <= cp <= 576 then Enc(cp + 10815)
  else if cp == 578 then Enc(cp - 1)
  else if 583 <= cp <= 591 && (cp - 583) % 2 == 0 then Enc(cp - 1)
  else if cp == 592 then Enc(cp + 10783)
  else if cp == 593 then Enc(cp + 10780)
  else if cp == 594 then Enc(cp + 10782)
  else if cp == 595 then Enc(cp - 210)
  else if cp == 596 then Enc(cp - 206)
  else if 598 <= cp <= 599 then Enc(cp - 205)
  else if cp == 601 then Enc(cp - 202)
  else if cp == 603 then Enc(cp - 203)
  else if cp == 604 then Enc(cp + 42319)
  else if cp == 608 then Enc(cp - 205)
  else if cp == 609 then Enc(cp + 42315)
  else if cp == 611 then Enc(cp - 207)
  else if cp == 612 then Enc(cp + 42343)
  else if cp == 613 then Enc(cp + 42280)
  else if cp == 614 then Enc(cp + 42308)
  else if cp == 616 then Enc(cp - 209)
  else if cp == 617 then Enc(cp - 211)
  else if cp == 618 then Enc(cp + 42308)
  else if cp == 619 then Enc(cp + 10743)
  else if cp == 620 then Enc(cp + 42305)
  else if cp == 623 then Enc(cp - 211)
  else if cp == 625 then Enc(cp + 10749)
  else if cp == 626 then Enc(cp - 213)
  else if cp == 629 then Enc(cp - 214)
  else if cp == 637 then Enc(cp + 10727)
  else if cp == 640 then Enc(cp - 218)
  else if cp == 642 then Enc(cp + 42307)
  else if cp == 643 then Enc(cp - 218)
  else if cp == 647 then Enc(cp + 42282)
  else Enc(cp)
}

function Map2(cp: int): seq<int>
{
  if cp == 648 then Enc(cp - 218)
  else if cp == 649 then Enc(cp - 69)
  else if 650 <= cp <= 651 then Enc(cp - 217)
  else if cp == 652 then Enc(cp - 71)
  else if cp == 658 then Enc(cp - 219)
  else if cp == 669 then Enc(cp + 42261)
  else if cp == 670 then Enc(cp + 42258)
  else if cp == 837 then Enc(cp + 84)
  else if 881 <= cp <= 883 && (cp - 881) % 2 == 0 then Enc(cp - 1)
  else if cp == 887 then Enc(cp - 1)
  else if 891 <= cp <= 893 then Enc(cp + 130)
  else if cp == 912 then [921, 776, 769]
  else if cp == 940 then Enc(cp - 38)
  else if 941 <= cp <= 943 then Enc(cp - 37)
  else if cp == 944 then [933, 776, 769]
  else if 945 <= cp <= 961 then Enc(cp - 32)
  else if cp == 962 then Enc(cp - 31)
  else if 963 <= cp <= 971 then Enc(cp - 32)
  else if cp == 972 then Enc(cp - 64)
  else if 973 <= cp <= 974 then Enc(cp - 63)
  else if cp == 976 then Enc(cp - 62)
  else if cp == 977 then Enc(cp - 57)
  else if cp == 981 then Enc(cp - 47)
  else if cp == 982 then Enc(cp - 54)
  else if cp == 983 then Enc(cp - 8)
  else if 985 <= cp <= 1007 && (cp - 985) % 2 == 0 then Enc(cp - 1)
  else if cp == 1008 then Enc(cp - 86)
  else if cp == 1009 then Enc(cp - 80)
  else if cp == 1010 then Enc(cp + 7)
  else if cp == 1011 then Enc(cp - 116)
  else if cp == 1013 then Enc(cp - 96)
  else if cp == 1016 then Enc(cp - 1)
  else if cp == 1019 then Enc(cp - 1)
  else if 1072 <= cp <= 1103 then Enc(cp - 32)
  else if 1104 <= cp <= 1119 then Enc(cp - 80)
  else if 1121 <= cp <= 1153 && (cp - 1121) % 2 == 0 then Enc(cp - 1)
  else if 1163 <= cp <= 1215 && (cp - 1163) % 2 == 0 then Enc(cp - 1)
  else if 1218 <= cp <= 1230 && (cp - 1218) % 2 == 0 then Enc(cp - 1)
  else if cp == 1231 then Enc(cp - 15)
  else if 1233 <= cp <= 1327 && (cp - 1233) % 2 == 0 then Enc(cp - 1)
  else Enc(cp)
}

function Map3(cp: int): seq<int>
{
  if 1377 <= cp <= 1414 then Enc(cp - 48)
  else if cp == 1415 then [1333, 1362]
  else if 4304 <= cp <= 4346 then Enc(cp + 3008)
  else if 4349 <= cp <= 4351 then Enc(cp + 3008)
  else if 5112 <= cp <= 5117 then Enc(cp - 8)
  else if cp == 7296 then Enc(cp - 6254)
  else if cp == 7297 then Enc(cp - 6253)
  else if cp == 7298 then Enc(cp - 6244)
  else if 7299 <= cp <= 7300 then Enc(cp - 6242)
  else if cp == 7301 then Enc(cp - 6243)
  else if cp == 7302 then Enc(cp - 6236)
  else if cp == 7303 then Enc(cp - 6181)
  else if cp == 7304 then Enc(cp + 35266)
  else if cp == 7306 then Enc(cp - 1)
  else if cp == 7545 then Enc(cp + 35332)
  else if cp == 7549 then Enc(cp + 3814)
  else if cp == 7566 then Enc(cp + 35384)
  else if 7681 <= cp <= 7829 && (cp - 7681) % 2 == 0 then Enc(cp - 1)
  else if cp == 7830 then [72, 817]
  else if cp == 7831 then [84, 776]
  else if cp == 7832 then [87, 778]
  else if cp == 7833 then [89, 778]
  else if cp == 7834 then [65, 702]
  else if cp == 7835 then Enc(cp - 59)
  else if 7841 <= cp <= 7935 && (cp - 7841) % 2 == 0 then Enc(cp - 1)
  else if 7936 <= cp <= 7943 then Enc(cp + 8)
  else if 7952 <= cp <= 7957 then Enc(cp + 8)
  else if 7968 <= cp <= 7975 then Enc(cp + 8)
  else if 7984 <= cp <= 7991 then Enc(cp + 8)
  else if 8000 <= cp <= 8005 then Enc(cp + 8)
  else if cp == 8016 then [933, 787]
  else if 8017 <= cp <= 8023 && (cp - 8017) % 2 == 0 then Enc(cp + 8)
  else if cp == 8018 then [933, 787, 768]
  else if cp == 8020 then [933, 787, 769]
  else if cp == 8022 then [933, 787, 834]
  else if 8032 <= cp <= 8039 then Enc(cp + 8)
  else if 8048 <= cp <= 8049 then Enc(cp + 74)
  else if 8050 <= cp <= 8053 then Enc(cp + 86)
  else if 8054 <= cp <= 8055 then Enc(cp + 100)
  else if 8056 <= cp <= 8057 then Enc(cp + 128)
  else Enc(cp)
}

function Map4(cp: int): seq<int>
{
  if 8058 <= cp <= 8059 then Enc(cp + 112)
  else if 8060 <= cp <= 8061 then Enc(cp + 126)
  else if cp == 8064 then [7944, 921]
  else if cp == 8065 then [7945, 921]
  else if cp == 8066 then [7946, 921]
  else if cp == 8067 then [7947, 921]
  else if cp == 8068 then [7948, 921]
  else if cp == 8069 then [7949, 921]
  else if cp == 8070 then [7950, 921]
  else if cp == 8071 then [7951, 921]
  else if cp == 8072 then [7944, 921]
  else if cp == 8073 then [7945, 921]
  else if cp == 8074 then [7946, 921]
  else if cp == 8075 then [7947, 921]
  else if cp == 8076 then [7948, 921]
  else if cp == 8077 then [7949, 921]
  else if cp == 8078 then [7950, 921]
  else if cp == 8079 then [7951, 921]
  else if cp == 8080 then [7976, 921]
  else if cp == 8081 then [7977, 921]
  else if cp == 8082 then [7978, 921]
  else if cp == 8083 then [7979, 921]
  else if cp == 8084 then [7980, 921]
  else if cp == 8085 then [7981, 921]
  else if cp == 8086 then [7982, 921]
  else if cp == 8087 then [7983, 921]
  else if cp == 8088 then [7976, 921]
  else if cp == 8089 then [7977, 921]
  else if cp == 8090 then [7978, 921]
  else if cp == 8091 then [7979, 921]
  else if cp == 8092 then [7980, 921]
  else if cp == 8093 then [7981, 921]
  else if cp == 8094 then [7982, 921]
  else if cp == 8095 then [7983, 921]
  else if cp == 8096 then [8040, 921]
  else if cp == 8097 then [8041, 921]
  else if cp == 8098 then [8042, 921]
  else if cp == 8099 then [8043, 921]
  else if cp == 8100 then [8044, 921]
  else if cp == 8101 then [8045, 921]
  else Enc(cp)
}

function Map5(cp: int): seq<int>
{
  if cp == 8102 then [8046, 921]
  else if cp == 8103 then [8047, 921]
  else if cp == 8104 then [8040, 921]
  else if cp == 8105 then [8041, 921]
  else if cp == 8106 then [8042, 921]
  else if cp == 8107 then [8043, 921]
  else if cp == 8108 then [8044, 921]
  else if cp == 8109 then [8045, 921]
  else if cp == 8110 then [8046, 921]
  else if cp == 8111 then [8047, 921]
  else if 8112 <= cp <= 8113 then Enc(cp + 8)
  else if cp == 8114 then [8122, 921]
  else if cp == 8115 then [913, 921]
  else if cp == 8116 then [902, 921]
  else if cp == 8118 then [913, 834]
  else if cp == 8119 then [913, 834, 921]
  else if cp == 8124 then [913, 921]
  else if cp == 8126 then Enc(cp - 7205)
  else if cp == 8130 then [8138, 921]
  else if cp == 8131 then [919, 921]
  else if cp == 8132 then [905, 921]
  else if cp == 8134 then [919, 834]
  else if cp == 8135 then [919, 834, 921]
  else if cp == 8140 then [919, 921]
  else if 8144 <= cp <= 8145 then Enc(cp + 8)
  else if cp == 8146 then [921, 776, 768]
  else if cp == 8147 then [921, 776, 769]
  else if cp == 8150 then [921, 834]
  else if cp == 8151 then [921, 776, 834]
  else if 8160 <= cp <= 8161 then Enc(cp + 8)
  else if cp == 8162 then [933, 776, 768]
  else if cp == 8163 then [933, 776, 769]
  else if cp == 8164 then [929, 787]
  else if cp == 8165 then Enc(cp + 7)
  else if cp == 8166 then [933, 834]
  else if cp == 8167 then [933, 776, 834]
  else if cp == 8178 then [8186, 921]
  else if cp == 8179 then [937, 921]
  else if cp == 8180 then [911, 921]
  else if cp == 8182 then [937, 834]
  else Enc(cp)
}

function Map6(cp: int): seq<int>
{
  if cp == 8183 then [937, 834, 921]
  else if cp == 8188 then [937, 921]
  else if cp == 8526 then Enc(cp - 28)
  else if 8560 <= cp <= 8575 then Enc(cp - 16)
  else if cp == 8580 then Enc(cp - 1)
  else if 9424 <= cp <= 9449 then Enc(cp - 26)
  else if 11312 <= cp <= 11359 then Enc(cp - 48)
  else if cp == 11361 then Enc(cp - 1)
  else if cp == 11365 then Enc(cp - 10795)
  else if cp == 11366 then Enc(cp - 10792)
  else if 11368 <= cp <= 11372 && (cp - 11368) % 2 == 0 then Enc(cp - 1)
  else if cp == 11379 then Enc(cp - 1)
  else if cp == 11382 then Enc(cp - 1)
  else if 11393 <= cp <= 11491 && (cp - 11393) % 2 == 0 then Enc(cp - 1)
  else if 11500 <= cp <= 11502 && (cp - 11500) % 2 == 0 then Enc(cp - 1)
  else if cp == 11507 then Enc(cp - 1)
  else if 11520 <= cp <= 11557 then Enc(cp - 7264)
  else if cp == 11559 then Enc(cp - 7264)
  else if cp == 11565 then Enc(cp - 7264)
  else if 42561 <= cp <= 42605 && (cp - 42561) % 2 == 0 then Enc(cp - 1)
  else if 42625 <= cp <= 42651 && (cp - 42625) % 2 == 0 then Enc(cp - 1)
  else if 42787 <= cp <= 42799 && (cp - 42787) % 2 == 0 then Enc(cp - 1)
  else if 42803 <= cp <= 42863 && (cp - 42803) % 2 == 0 then Enc(cp - 1)
  else if 42874 <= cp <= 42876 && (cp - 42874) % 2 == 0 then Enc(cp - 1)
  else if 42879 <= cp <= 42887 && (cp - 42879) % 2 == 0 then Enc(cp - 1)
  else if cp == 42892 then Enc(cp - 1)
  else if 42897 <= cp <= 42899 && (cp - 42897) % 2 == 0 then Enc(cp - 1)
  else if cp == 42900 then Enc(cp + 48)
  else if 42903 <= cp <= 42921 && (cp - 42903) % 2 == 0 then Enc(cp - 1)
  else if 42933 <= cp <= 42947 && (cp - 42933) % 2 == 0 then Enc(cp - 1)
  else if 42952 <= cp <= 42954 && (cp - 42952) % 2 == 0 then Enc(cp - 1)
  else if 42957 <= cp <= 42971 && (cp - 42957) % 2 == 0 then Enc(cp - 1)
  else if cp == 42998 then Enc(cp - 1)
  else if cp == 43859 then Enc(cp - 928)
  else if 43888 <= cp <= 43967 then Enc(cp - 38864)
  else if cp == 64256 then [70, 70]
  else if cp == 64257 then [70, 73]
  else if cp == 64258 then [70, 76]
  else if cp == 64259 then [70, 70, 73]
  else if cp == 64260 then [70, 70, 76]
  else Enc(cp)
}

function Map7(cp: int): seq<int>
{
  if cp == 64261 then [83, 84]
  else if cp == 64262 then [83, 84]
  else if cp == 64275 then [1348, 1350]
  else if cp == 64276 then [1348, 1333]
  else if cp == 64277 then [1348, 1339]
  else if cp == 64278 then [1358, 1350]
  else if cp == 64279 then [1348, 1341]
  else if 65345 <= cp <= 65370 then Enc(cp - 32)
  else if 66600 <= cp <= 66639 then Enc(cp - 40)
  else if 66776 <= cp <= 66811 then Enc(cp - 40)
  else if 66967 <= cp <= 66977 then Enc(cp - 39)
  else if 66979 <= cp <= 66993 then Enc(cp - 39)
  else if 66995 <= cp <= 67001 then Enc(cp - 39)
  else if 67003 <= cp <= 67004 then Enc(cp - 39)
  else if 68800 <= cp <= 68850 then Enc(cp - 64)
  else if 68976 <= cp <= 68997 then Enc(cp - 32)
  else if 71872 <= cp <= 71903 then Enc(cp - 32)
  else if 93792 <= cp <= 93823 then Enc(cp - 32)
  else if 93883 <= cp <= 93907 then Enc(cp - 27)
  else if 125218 <= cp <= 125251 then Enc(cp - 34)
  else Enc(cp)
}

// UTF-16 units of the upper case of one code point (ECMAScript toUpperCase, Unicode tables of Node v24.15.0)
function MapCp(cp: int): seq<int>
{
  if cp < 479 then Map0(cp)
  else if cp < 648 then Map1(cp)
  else if cp < 1377 then Map2(cp)
  else if cp < 8058 then Map3(cp)
  else if cp < 8102 then Map4(cp)
  else if cp < 8183 then Map5(cp)
  else if cp < 64261 then Map6(cp)
  else Map7(cp)
}

// Units contributed by position i: a surrogate pair is mapped at its high half.
function Piece(s: seq<int>, i: int): seq<int>
  requires 0 <= i < |s|
{
  var c := s[i];
  if IsHighSur(c) && i + 1 < |s| && IsLowSur(s[i + 1]) then MapCp(65536 + (c - 55296) * 1024 + (s[i + 1] - 56320))
  else if IsLowSur(c) && i > 0 && IsHighSur(s[i - 1]) then []
  else if IsHighSur(c) || IsLowSur(c) then [c]
  else MapCp(c)
}

// Divide and conquer so that long strings do not recurse deeply.
function Up(s: seq<int>, lo: int, hi: int): seq<int>
  requires 0 <= lo <= hi <= |s|
  decreases hi - lo
{
  if hi == lo then []
  else if hi - lo == 1 then Piece(s, lo)
  else var mid := lo + (hi - lo) / 2; Up(s, lo, mid) + Up(s, mid, hi)
}

function Upper(s: seq<int>): seq<int>
{
  Up(s, 0, |s|)
}

predicate IsHexLower(c: int)
{
  48 <= c <= 57 || 97 <= c <= 102
}

method HexCheck(s: seq<int>) returns (ok: bool)
  ensures ok <==> |s| == 64 && forall i :: 0 <= i < |s| ==> IsHexLower(s[i])
{
  if |s| != 64 { return false; }
  var i := 0;
  while i < 64
    invariant 0 <= i <= 64
    invariant forall k :: 0 <= k < i ==> IsHexLower(s[k])
  {
    if !IsHexLower(s[i]) { return false; }
    i := i + 1;
  }
  return true;
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.full <==> exists i :: 0 <= i < |StrOf(inp.agent)| && !IsWs(StrOf(inp.agent)[i])
  ensures o.agent == Clip(Strip(inp.agent), 256)
  ensures o.action == (if o.full then Upper(Strip(inp.action)) else [])
  ensures o.outcome == (if o.full then Upper(Strip(inp.outcome)) else [])
  ensures o.trust == (if o.full then Upper(Strip(inp.trust)) else [])
  ensures o.prev == (if o.full then Clip(Strip(inp.prev), 128) else [])
  ensures o.chainPos == (if !o.full then U("unknown") else if |o.prev| == 0 then U("first") else U("chained"))
  ensures o.ecdsa <==> o.full && (inp.ecdsa == JBool(true) || inp.ecdsa == JStr(U("true")))
  ensures o.full ==> (o.chainValid <==> |o.prev| == 0 || (|o.prev| == 64 && forall i :: 0 <= i < |o.prev| ==> IsHexLower(o.prev[i])))
  ensures o.full ==> o.score == 25 * (1 + (if |o.action| > 0 then 1 else 0) + (if |o.outcome| > 0 then 1 else 0) + (if |o.trust| > 0 then 1 else 0))
  ensures !o.full ==> o.score == 0
  ensures o.requiredOk <==> |o.errors| == 0
  ensures o.full ==> o.errors == (if |o.action| == 0 then [U("action_class missing")] else if o.action !in Actions() then [U("action_class invalid: ") + o.action] else []) + (if |o.outcome| == 0 then [U("outcome missing")] else if o.outcome !in Outcomes() then [U("outcome invalid: ") + o.outcome] else []) + (if |o.trust| == 0 then [U("trust_level missing")] else []) + (if o.chainValid then [] else [U("sha256_prev_record is not a valid SHA-256 hex string (64 lowercase hex chars or empty)")])
  ensures !o.full ==> o.errors == [U("agent_identity is required")]
  ensures o.warnings == (if o.full && |o.trust| > 0 && o.trust !in TrustLevels() then [U("trust_level unrecognised: ") + o.trust] else []) + (if o.full && !o.ecdsa then [U("ecdsa_signature absent \U{2014} AAT recommends optional ECDSA signature")] else [])
  ensures o.full ==> (o.result == U("CONFORMANT") <==> o.requiredOk)
  ensures o.full && !o.requiredOk ==> o.result == (if o.score >= 75 then U("PARTIAL") else U("NON_CONFORMANT"))
  ensures !o.full ==> o.result == U("EMPTY_INPUT")
  ensures o.detail == (if o.full then Clip(Strip(inp.detail), 512) else [])
  ensures o.detailPresent <==> |o.detail| > 0
  ensures o.recId == (if o.full then Clip(Strip(inp.recId), 128) else [])
  ensures o.recPresent <==> |o.recId| > 0
  ensures o.note == (if o.full then U("Aligned with IETF draft-sharif-agent-audit-trail-00 (I-D expires Sept 2026). Not a certified standard conformance check \U{2014} no conformance authority exists for this draft.") else U("Aligned with IETF draft-sharif-agent-audit-trail-00 (expires Sept 2026). Not a certified standard conformance check."))
  ensures o.basis == (if o.full then U("IETF draft-sharif-agent-audit-trail-00; RFC 8785 (JSON Canonicalisation Scheme); EU AI Act (Reg. 2024/1689) Art 12(2)") else U("IETF draft-sharif-agent-audit-trail-00; RFC 8785 JCS; EU AI Act Art 12"))
  ensures o.table == U("AAT-DRAFT-SHARIF-00-2026")
{
  var agent := Clip(Strip(inp.agent), 256);
  var table := U("AAT-DRAFT-SHARIF-00-2026");
  if |agent| == 0 {
    o := Output(false, U("EMPTY_INPUT"), [], [], [], [], [], U("unknown"), false, false, false, 0,
      [U("agent_identity is required")], [], false, [], false, [],
      U("Aligned with IETF draft-sharif-agent-audit-trail-00 (expires Sept 2026). Not a certified standard conformance check."),
      U("IETF draft-sharif-agent-audit-trail-00; RFC 8785 JCS; EU AI Act Art 12"), table);
    return;
  }
  var action := Upper(Strip(inp.action));
  var outcome := Upper(Strip(inp.outcome));
  var trust := Upper(Strip(inp.trust));
  var prev := Clip(Strip(inp.prev), 128);
  var ecdsa := inp.ecdsa == JBool(true) || inp.ecdsa == JStr(U("true"));
  var detail := Clip(Strip(inp.detail), 512);
  var recId := Clip(Strip(inp.recId), 128);

  var errors: seq<seq<int>> := [];
  var warnings: seq<seq<int>> := [];
  if |action| == 0 {
    errors := errors + [U("action_class missing")];
  } else if action !in Actions() {
    errors := errors + [U("action_class invalid: ") + action];
  }
  if |outcome| == 0 {
    errors := errors + [U("outcome missing")];
  } else if outcome !in Outcomes() {
    errors := errors + [U("outcome invalid: ") + outcome];
  }
  if |trust| == 0 {
    errors := errors + [U("trust_level missing")];
  } else if trust !in TrustLevels() {
    warnings := warnings + [U("trust_level unrecognised: ") + trust];
  }
  var isHex := HexCheck(prev);
  var chainValid := |prev| == 0 || isHex;
  if !chainValid {
    errors := errors + [U("sha256_prev_record is not a valid SHA-256 hex string (64 lowercase hex chars or empty)")];
  }
  var chainPos := if |prev| > 0 then U("chained") else U("first");
  if !ecdsa {
    warnings := warnings + [U("ecdsa_signature absent \U{2014} AAT recommends optional ECDSA signature")];
  }
  var present := 1;
  if |action| > 0 { present := present + 1; }
  if |outcome| > 0 { present := present + 1; }
  if |trust| > 0 { present := present + 1; }
  // Math.round(present / 4 * 100) is exact for present in 1..4
  var score := present * 100 / 4;
  var requiredOk := |errors| == 0;
  var result := if |errors| == 0 then U("CONFORMANT") else if score >= 75 then U("PARTIAL") else U("NON_CONFORMANT");
  assert |U("CONFORMANT")| == 10 && |U("PARTIAL")| == 7 && |U("NON_CONFORMANT")| == 14;
  o := Output(true, result, agent, action, outcome, trust, prev, chainPos, chainValid, ecdsa, requiredOk, score,
    errors, warnings, |detail| > 0, detail, |recId| > 0, recId,
    U("Aligned with IETF draft-sharif-agent-audit-trail-00 (I-D expires Sept 2026). Not a certified standard conformance check \U{2014} no conformance authority exists for this draft."),
    U("IETF draft-sharif-agent-audit-trail-00; RFC 8785 (JSON Canonicalisation Scheme); EU AI Act (Reg. 2024/1689) Art 12(2)"), table);
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.full <==> exists i :: 0 <= i < |StrOf(inp.agent)| && !IsWs(StrOf(inp.agent)[i]);
  assert o.agent == Clip(Strip(inp.agent), 256);
  assert o.action == (if o.full then Upper(Strip(inp.action)) else []);
  assert o.outcome == (if o.full then Upper(Strip(inp.outcome)) else []);
  assert o.trust == (if o.full then Upper(Strip(inp.trust)) else []);
  assert o.prev == (if o.full then Clip(Strip(inp.prev), 128) else []);
  assert o.chainPos == (if !o.full then U("unknown") else if |o.prev| == 0 then U("first") else U("chained"));
  assert o.ecdsa <==> o.full && (inp.ecdsa == JBool(true) || inp.ecdsa == JStr(U("true")));
  assert o.full ==> (o.chainValid <==> |o.prev| == 0 || (|o.prev| == 64 && forall i :: 0 <= i < |o.prev| ==> IsHexLower(o.prev[i])));
  assert o.full ==> o.score == 25 * (1 + (if |o.action| > 0 then 1 else 0) + (if |o.outcome| > 0 then 1 else 0) + (if |o.trust| > 0 then 1 else 0));
  assert !o.full ==> o.score == 0;
  assert o.requiredOk <==> |o.errors| == 0;
  assert o.full ==> o.errors == (if |o.action| == 0 then [U("action_class missing")] else if o.action !in Actions() then [U("action_class invalid: ") + o.action] else []) + (if |o.outcome| == 0 then [U("outcome missing")] else if o.outcome !in Outcomes() then [U("outcome invalid: ") + o.outcome] else []) + (if |o.trust| == 0 then [U("trust_level missing")] else []) + (if o.chainValid then [] else [U("sha256_prev_record is not a valid SHA-256 hex string (64 lowercase hex chars or empty)")]);
  assert !o.full ==> o.errors == [U("agent_identity is required")];
  assert o.warnings == (if o.full && |o.trust| > 0 && o.trust !in TrustLevels() then [U("trust_level unrecognised: ") + o.trust] else []) + (if o.full && !o.ecdsa then [U("ecdsa_signature absent \U{2014} AAT recommends optional ECDSA signature")] else []);
  assert o.full ==> (o.result == U("CONFORMANT") <==> o.requiredOk);
  assert o.full && !o.requiredOk ==> o.result == (if o.score >= 75 then U("PARTIAL") else U("NON_CONFORMANT"));
  assert !o.full ==> o.result == U("EMPTY_INPUT");
  assert o.detail == (if o.full then Clip(Strip(inp.detail), 512) else []);
  assert o.detailPresent <==> |o.detail| > 0;
  assert o.recId == (if o.full then Clip(Strip(inp.recId), 128) else []);
  assert o.recPresent <==> |o.recId| > 0;
  assert o.note == (if o.full then U("Aligned with IETF draft-sharif-agent-audit-trail-00 (I-D expires Sept 2026). Not a certified standard conformance check \U{2014} no conformance authority exists for this draft.") else U("Aligned with IETF draft-sharif-agent-audit-trail-00 (expires Sept 2026). Not a certified standard conformance check."));
  assert o.basis == (if o.full then U("IETF draft-sharif-agent-audit-trail-00; RFC 8785 (JSON Canonicalisation Scheme); EU AI Act (Reg. 2024/1689) Art 12(2)") else U("IETF draft-sharif-agent-audit-trail-00; RFC 8785 JCS; EU AI Act Art 12"));
  assert o.table == U("AAT-DRAFT-SHARIF-00-2026");
  assert o.full && o.result == U("CONFORMANT") ==> |o.errors| == 0 && o.score == 100 by {
    if o.full && o.result == U("CONFORMANT") {
      assert o.requiredOk;
      assert |o.action| > 0 && |o.outcome| > 0 && |o.trust| > 0;
    }
  }
  assert !o.full ==> o.result != U("CONFORMANT") by {
    assert |U("EMPTY_INPUT")| == 11 && |U("CONFORMANT")| == 10;
  }
}

// Witness: JavaScript trim removes no-break space and BOM, not zero width space (U+200B).
lemma WitnessTrim()
  ensures Trim([160, 97, 65279]) == [97]
  ensures Trim([8203]) == [8203]
  ensures Trim([32, 9, 10]) == []
{
  var s := [160, 97, 65279];
  assert Lead(s, 0) == 1;
  assert Tail(s, 1, 3) == 2;
  var w := [32, 9, 10];
  assert forall i :: 0 <= i < |w| ==> IsWs(w[i]);
}

// Witness: non-ASCII letters can upper-case into an accepted keyword, long s (383) to S and dotless i (305) to I.
lemma WitnessUpper()
  ensures Upper([383]) == [83]
  ensures Upper([305]) == [73]
  ensures Upper([223]) == [83, 83]
  ensures Upper([97, 122]) == [65, 90]
{
  var t := [97, 122];
  assert Up(t, 0, 1) == [65];
  assert Up(t, 1, 2) == [90];
}

// Witness: truncation appends the 11 unit marker, so an over-long field exceeds its limit.
lemma WitnessClip()
  ensures |Clip([1, 2, 3], 2)| == 13
  ensures Clip([1, 2], 2) == [1, 2]
{
}

// Witness: the edges of the accepted vocabularies and of the hex alphabet.
lemma WitnessVocabulary()
  ensures |Actions()| == 10 && U("READ") in Actions() && U("OTHER") in Actions()
  ensures |Outcomes()| == 5 && U("SUCCESS") in Outcomes() && U("CANCELLED") in Outcomes()
  ensures |TrustLevels()| == 5 && U("UNTRUSTED") in TrustLevels() && U("VERIFIED") in TrustLevels()
  ensures IsHexLower(48) && IsHexLower(57) && IsHexLower(97) && IsHexLower(102)
  ensures !IsHexLower(47) && !IsHexLower(58) && !IsHexLower(96) && !IsHexLower(103) && !IsHexLower(65)
{
  assert Actions()[0] == U("READ") && Actions()[9] == U("OTHER");
  assert Outcomes()[0] == U("SUCCESS") && Outcomes()[4] == U("CANCELLED");
  assert TrustLevels()[0] == U("UNTRUSTED") && TrustLevels()[4] == U("VERIFIED");
}
