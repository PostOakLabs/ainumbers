// Target: art-354-mletr-jurisdiction-adoption-lookup
// Model of compute(pp).output_payload: a static citation-table lookup.
// Strings that come from the caller are UTF-16 code units (seq<int>), so lone
// surrogates are representable. Kernel literals are seq<char>. No numbers in the output.
// trim() is the ECMAScript whitespace set; toUpperCase() is the full Unicode
// mapping (tables generated from Node 24.13.0, Unicode 16.0).

datatype Status = Adopted | Aligned | NotAdopted

// The raw input value, tagged by the driver: a string, or anything else.
datatype JVal = JStr(units: seq<int>) | JOther

// An output value: null, a kernel literal, or caller text.
datatype Text = TNull | Lit(s: seq<char>) | Units(u: seq<int>)

datatype Leg = Leg(input: seq<int>, code: Text, name: Text, status: Text, statute: Text, effective_date: Text, scope: Text, citation: Text)

const DATA_VERSION: seq<char> := "MLETR-JURISDICTION-ADOPTION-2026-07-17-V1"
const TABLE_SOURCE: seq<char> := "UNCITRAL Model Law on Electronic Transferable Records (MLETR, 2017) national-adoption tracking (uncitral.org/en/texts/ecommerce/modellaw/electronic_transferable_records/status); national gazette/statute citations per jurisdiction, verified at build."
const DISAMBIGUATION: seq<char> := "lookup_mletr_jurisdiction_adoption is a static citation-table lookup -- statute, scope, and effective date per jurisdiction, plus a corridor verdict. It is NOT a legal opinion and does NOT assess a specific eBL document (use validate_mletr_record, art-53, for a document-level MLETR Art.10/11 conformance check)."

const K_UK: seq<int> := [85, 75]
const K_SG: seq<int> := [83, 71]
const K_AE: seq<int> := [65, 69]
const K_BH: seq<int> := [66, 72]
const K_FR: seq<int> := [70, 82]
const K_JP: seq<int> := [74, 80]
const K_IN: seq<int> := [73, 78]
const K_US: seq<int> := [85, 83]
const K_DE: seq<int> := [68, 69]

// ---- safeStr ----

predicate isWs(c: int)
{
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

function lead(s: seq<int>, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  ensures forall k :: i <= k < r ==> isWs(s[k])
  ensures r < |s| ==> !isWs(s[r])
  decreases |s| - i
{
  if i < |s| && isWs(s[i]) then lead(s, i + 1) else i
} by method {
  var j := i;
  while j < |s| && isWs(s[j])
    invariant i <= j <= |s|
    invariant lead(s, j) == lead(s, i)
  {
    j := j + 1;
  }
  return j;
}

function trail(s: seq<int>, a: nat, j: nat): (r: nat)
  requires a <= j <= |s|
  ensures a <= r <= j
  ensures forall k :: r <= k < j ==> isWs(s[k])
  ensures a < r ==> !isWs(s[r - 1])
  decreases j
{
  if a < j && isWs(s[j - 1]) then trail(s, a, j - 1) else j
} by method {
  var k := j;
  while a < k && isWs(s[k - 1])
    invariant a <= k <= j
    invariant trail(s, a, k) == trail(s, a, j)
  {
    k := k - 1;
  }
  return k;
}

function unitsOf(v: JVal): seq<int>
{
  if v.JStr? then v.units else []
}

function {:opaque} safeStr(v: JVal): seq<int>
{
  var s := unitsOf(v);
  var a := lead(s, 0);
  s[a..trail(s, a, |s|)]
}

// The trimmed text sits in the raw string after a run of whitespace and before another.
lemma SafeStrPrefix(v: JVal)
  ensures (|safeStr(v)| > 0 ==> !isWs(safeStr(v)[0]) && !isWs(safeStr(v)[|safeStr(v)| - 1])) && (exists a {:trigger unitsOf(v)[..a] + safeStr(v)} :: 0 <= a <= |unitsOf(v)| - |safeStr(v)| && unitsOf(v)[..a] + safeStr(v) <= unitsOf(v) && (forall k :: 0 <= k < a ==> isWs(unitsOf(v)[k])) && (forall k :: a + |safeStr(v)| <= k < |unitsOf(v)| ==> isWs(unitsOf(v)[k])))
{
  reveal safeStr();
  var s := unitsOf(v);
  var a := lead(s, 0);
  var t := safeStr(v);
  assert t == s[a..trail(s, a, |s|)];
  assert s[..a] + t <= s;
}

// ---- toUpperCase ----

// Four numbers per entry. (first, last, step, delta): single code point mappings above ASCII.
const RUNS: seq<int> := [
  181, 181, 1, 743, 224, 246, 1, -32, 248, 254, 1, -32, 255, 255, 1, 121, 257, 303, 2, -1, 307, 311, 2, -1,
  314, 328, 2, -1, 331, 375, 2, -1, 378, 382, 2, -1, 384, 384, 1, 195, 387, 389, 2, -1, 392, 392, 1, -1,
  396, 396, 1, -1, 402, 402, 1, -1, 405, 405, 1, 97, 409, 409, 1, -1, 410, 410, 1, 163, 411, 411, 1, 42561,
  414, 414, 1, 130, 417, 421, 2, -1, 424, 424, 1, -1, 429, 429, 1, -1, 432, 432, 1, -1, 436, 438, 2, -1,
  441, 441, 1, -1, 445, 445, 1, -1, 447, 447, 1, 56, 453, 453, 1, -1, 454, 454, 1, -2, 456, 456, 1, -1,
  457, 457, 1, -2, 459, 459, 1, -1, 460, 460, 1, -2, 462, 476, 2, -1, 477, 477, 1, -79, 479, 495, 2, -1,
  498, 498, 1, -1, 499, 499, 1, -2, 501, 501, 1, -1, 505, 543, 2, -1, 547, 563, 2, -1, 572, 572, 1, -1,
  575, 576, 1, 10815, 578, 578, 1, -1, 583, 591, 2, -1, 592, 592, 1, 10783, 593, 593, 1, 10780, 594, 594, 1, 10782,
  595, 595, 1, -210, 596, 596, 1, -206, 598, 599, 1, -205, 601, 601, 1, -202, 603, 603, 1, -203, 604, 604, 1, 42319,
  608, 608, 1, -205, 609, 609, 1, 42315, 611, 611, 1, -207, 612, 612, 1, 42343, 613, 613, 1, 42280, 614, 614, 1, 42308,
  616, 616, 1, -209, 617, 617, 1, -211, 618, 618, 1, 42308, 619, 619, 1, 10743, 620, 620, 1, 42305, 623, 623, 1, -211,
  625, 625, 1, 10749, 626, 626, 1, -213, 629, 629, 1, -214, 637, 637, 1, 10727, 640, 640, 1, -218, 642, 642, 1, 42307,
  643, 643, 1, -218, 647, 647, 1, 42282, 648, 648, 1, -218, 649, 649, 1, -69, 650, 651, 1, -217, 652, 652, 1, -71,
  658, 658, 1, -219, 669, 669, 1, 42261, 670, 670, 1, 42258, 837, 837, 1, 84, 881, 883, 2, -1, 887, 887, 1, -1,
  891, 893, 1, 130, 940, 940, 1, -38, 941, 943, 1, -37, 945, 961, 1, -32, 962, 962, 1, -31, 963, 971, 1, -32,
  972, 972, 1, -64, 973, 974, 1, -63, 976, 976, 1, -62, 977, 977, 1, -57, 981, 981, 1, -47, 982, 982, 1, -54,
  983, 983, 1, -8, 985, 1007, 2, -1, 1008, 1008, 1, -86, 1009, 1009, 1, -80, 1010, 1010, 1, 7, 1011, 1011, 1, -116,
  1013, 1013, 1, -96, 1016, 1016, 1, -1, 1019, 1019, 1, -1, 1072, 1103, 1, -32, 1104, 1119, 1, -80, 1121, 1153, 2, -1,
  1163, 1215, 2, -1, 1218, 1230, 2, -1, 1231, 1231, 1, -15, 1233, 1327, 2, -1, 1377, 1414, 1, -48, 4304, 4346, 1, 3008,
  4349, 4351, 1, 3008, 5112, 5117, 1, -8, 7296, 7296, 1, -6254, 7297, 7297, 1, -6253, 7298, 7298, 1, -6244, 7299, 7300, 1, -6242,
  7301, 7301, 1, -6243, 7302, 7302, 1, -6236, 7303, 7303, 1, -6181, 7304, 7304, 1, 35266, 7306, 7306, 1, -1, 7545, 7545, 1, 35332,
  7549, 7549, 1, 3814, 7566, 7566, 1, 35384, 7681, 7829, 2, -1, 7835, 7835, 1, -59, 7841, 7935, 2, -1, 7936, 7943, 1, 8,
  7952, 7957, 1, 8, 7968, 7975, 1, 8, 7984, 7991, 1, 8, 8000, 8005, 1, 8, 8017, 8023, 2, 8, 8032, 8039, 1, 8,
  8048, 8049, 1, 74, 8050, 8053, 1, 86, 8054, 8055, 1, 100, 8056, 8057, 1, 128, 8058, 8059, 1, 112, 8060, 8061, 1, 126,
  8112, 8113, 1, 8, 8126, 8126, 1, -7205, 8144, 8145, 1, 8, 8160, 8161, 1, 8, 8165, 8165, 1, 7, 8526, 8526, 1, -28,
  8560, 8575, 1, -16, 8580, 8580, 1, -1, 9424, 9449, 1, -26, 11312, 11359, 1, -48, 11361, 11361, 1, -1, 11365, 11365, 1, -10795,
  11366, 11366, 1, -10792, 11368, 11372, 2, -1, 11379, 11379, 1, -1, 11382, 11382, 1, -1, 11393, 11491, 2, -1, 11500, 11502, 2, -1,
  11507, 11507, 1, -1, 11520, 11557, 1, -7264, 11559, 11559, 1, -7264, 11565, 11565, 1, -7264, 42561, 42605, 2, -1, 42625, 42651, 2, -1,
  42787, 42799, 2, -1, 42803, 42863, 2, -1, 42874, 42876, 2, -1, 42879, 42887, 2, -1, 42892, 42892, 1, -1, 42897, 42899, 2, -1,
  42900, 42900, 1, 48, 42903, 42921, 2, -1, 42933, 42947, 2, -1, 42952, 42954, 2, -1, 42957, 42957, 1, -1, 42961, 42961, 1, -1,
  42967, 42971, 2, -1, 42998, 42998, 1, -1, 43859, 43859, 1, -928, 43888, 43967, 1, -38864, 65345, 65370, 1, -32, 66600, 66639, 1, -40,
  66776, 66811, 1, -40, 66967, 66977, 1, -39, 66979, 66993, 1, -39, 66995, 67001, 1, -39, 67003, 67004, 1, -39, 68800, 68850, 1, -64,
  68976, 68997, 1, -32, 71872, 71903, 1, -32, 93792, 93823, 1, -32, 125218, 125251, 1, -34
]

// Four numbers per entry. (code point, first, second, third or -1): mappings to more than one unit.
const MULTI: seq<int> := [
  329, 700, 78, -1, 496, 74, 780, -1, 912, 921, 776, 769, 944, 933, 776, 769, 1415, 1333, 1362, -1, 7830, 72, 817, -1,
  7831, 84, 776, -1, 7832, 87, 778, -1, 7833, 89, 778, -1, 7834, 65, 702, -1, 8016, 933, 787, -1, 8018, 933, 787, 768,
  8020, 933, 787, 769, 8022, 933, 787, 834, 8064, 7944, 921, -1, 8065, 7945, 921, -1, 8066, 7946, 921, -1, 8067, 7947, 921, -1,
  8068, 7948, 921, -1, 8069, 7949, 921, -1, 8070, 7950, 921, -1, 8071, 7951, 921, -1, 8072, 7944, 921, -1, 8073, 7945, 921, -1,
  8074, 7946, 921, -1, 8075, 7947, 921, -1, 8076, 7948, 921, -1, 8077, 7949, 921, -1, 8078, 7950, 921, -1, 8079, 7951, 921, -1,
  8080, 7976, 921, -1, 8081, 7977, 921, -1, 8082, 7978, 921, -1, 8083, 7979, 921, -1, 8084, 7980, 921, -1, 8085, 7981, 921, -1,
  8086, 7982, 921, -1, 8087, 7983, 921, -1, 8088, 7976, 921, -1, 8089, 7977, 921, -1, 8090, 7978, 921, -1, 8091, 7979, 921, -1,
  8092, 7980, 921, -1, 8093, 7981, 921, -1, 8094, 7982, 921, -1, 8095, 7983, 921, -1, 8096, 8040, 921, -1, 8097, 8041, 921, -1,
  8098, 8042, 921, -1, 8099, 8043, 921, -1, 8100, 8044, 921, -1, 8101, 8045, 921, -1, 8102, 8046, 921, -1, 8103, 8047, 921, -1,
  8104, 8040, 921, -1, 8105, 8041, 921, -1, 8106, 8042, 921, -1, 8107, 8043, 921, -1, 8108, 8044, 921, -1, 8109, 8045, 921, -1,
  8110, 8046, 921, -1, 8111, 8047, 921, -1, 8114, 8122, 921, -1, 8115, 913, 921, -1, 8116, 902, 921, -1, 8118, 913, 834, -1,
  8119, 913, 834, 921, 8124, 913, 921, -1, 8130, 8138, 921, -1, 8131, 919, 921, -1, 8132, 905, 921, -1, 8134, 919, 834, -1,
  8135, 919, 834, 921, 8140, 919, 921, -1, 8146, 921, 776, 768, 8147, 921, 776, 769, 8150, 921, 834, -1, 8151, 921, 776, 834,
  8162, 933, 776, 768, 8163, 933, 776, 769, 8164, 929, 787, -1, 8166, 933, 834, -1, 8167, 933, 776, 834, 8178, 8186, 921, -1,
  8179, 937, 921, -1, 8180, 911, 921, -1, 8182, 937, 834, -1, 8183, 937, 834, 921, 8188, 937, 921, -1, 64256, 70, 70, -1,
  64257, 70, 73, -1, 64258, 70, 76, -1, 64259, 70, 70, 73, 64260, 70, 70, 76, 64261, 83, 84, -1, 64262, 83, 84, -1,
  64275, 1348, 1350, -1, 64276, 1348, 1333, -1, 64277, 1348, 1339, -1, 64278, 1358, 1350, -1, 64279, 1348, 1341, -1
]

// The table is passed in: the compiled code rebuilds a const at every mention.
function delta(t: seq<int>, c: int, k: nat): int
  decreases |t| - k
{
  if 4 * k + 3 >= |t| then 0
  else if t[4 * k + 0] <= c <= t[4 * k + 1] && t[4 * k + 2] > 0 && (c - t[4 * k + 0]) % t[4 * k + 2] == 0 then t[4 * k + 3]
  else delta(t, c, k + 1)
}

function multiAt(t: seq<int>, c: int, k: nat): seq<int>
  decreases |t| - k
{
  if 4 * k + 3 >= |t| then []
  else if t[4 * k + 0] == c then (if t[4 * k + 3] < 0 then [t[4 * k + 1], t[4 * k + 2]] else [t[4 * k + 1], t[4 * k + 2], t[4 * k + 3]])
  else multiAt(t, c, k + 1)
}

function encode(c: int): seq<int>
{
  if c < 65536 then [c] else [55296 + (c - 65536) / 1024, 56320 + (c - 65536) % 1024]
}

function asciiUp(c: int): int
{
  if 97 <= c <= 122 then c - 32 else c
}

predicate isAscii(s: seq<int>)
{
  forall k :: 0 <= k < |s| ==> s[k] < 128
}

function {:opaque} asciiUpper(s: seq<int>): seq<int>
  ensures |asciiUpper(s)| == |s|
{
  seq(|s|, i requires 0 <= i < |s| => asciiUp(s[i]))
}

function upCp(c: int): seq<int>
{
  if c < 128 then [asciiUp(c)]
  else if c == 305 then [73]
  else if c == 383 then [83]
  else if c == 223 then [83, 83]
  else var m := multiAt(MULTI, c, 0); if m != [] then m else encode(c + delta(RUNS, c, 0))
}

predicate pairAt(s: seq<int>, i: nat)
{
  i + 1 < |s| && 55296 <= s[i] <= 56319 && 56320 <= s[i + 1] <= 57343
}

ghost function upFrom(s: seq<int>, i: nat): seq<int>
  decreases |s| - i
{
  if i >= |s| then []
  else if pairAt(s, i) then upCp(65536 + (s[i] - 55296) * 1024 + (s[i + 1] - 56320)) + upFrom(s, i + 2)
  else upCp(s[i]) + upFrom(s, i + 1)
}

function {:opaque} upper(s: seq<int>): seq<int>
{
  upFrom(s, 0)
} by method {
  reveal upper();
  var r: seq<int> := [];
  var i: nat := 0;
  while i < |s|
    invariant r + upFrom(s, i) == upFrom(s, 0)
    decreases |s| - i
  {
    if pairAt(s, i) {
      r := r + upCp(65536 + (s[i] - 55296) * 1024 + (s[i + 1] - 56320));
      i := i + 2;
    } else {
      r := r + upCp(s[i]);
      i := i + 1;
    }
  }
  return r;
}

lemma AsciiFrom(s: seq<int>, i: nat)
  requires i <= |s|
  requires forall k :: 0 <= k < |s| ==> s[k] < 128
  ensures upFrom(s, i) == asciiUpper(s)[i..]
  decreases |s| - i
{
  reveal asciiUpper();
  if i < |s| {
    AsciiFrom(s, i + 1);
    assert !pairAt(s, i);
    assert asciiUpper(s)[i..] == [asciiUp(s[i])] + asciiUpper(s)[i + 1..];
  }
}

lemma UpperFacts(s: seq<int>)
  ensures upper(s) == [] <==> s == []
  ensures isAscii(s) ==> upper(s) == asciiUpper(s)
{
  reveal upper();
  if s != [] {
    var c := if pairAt(s, 0) then 65536 + (s[0] - 55296) * 1024 + (s[1] - 56320) else s[0];
    assert |upCp(c)| > 0;
    assert |upFrom(s, 0)| > 0;
  }
  if isAscii(s) {
    AsciiFrom(s, 0);
  }
}

// ---- table ----

function {:opaque} canonCode(u: seq<int>): seq<int>
{
  if u == [85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77] || u == [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78] || u == [71, 66] || u == [69, 78, 71, 76, 65, 78, 68] then K_UK  // UNITED KINGDOM, GREAT BRITAIN, GB, ENGLAND
  else if u == [83, 73, 78, 71, 65, 80, 79, 82, 69] then K_SG  // SINGAPORE
  else if u == [85, 65, 69] || u == [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83] then K_AE  // UAE, UNITED ARAB EMIRATES
  else if u == [66, 65, 72, 82, 65, 73, 78] then K_BH  // BAHRAIN
  else if u == [70, 82, 65, 78, 67, 69] then K_FR  // FRANCE
  else if u == [74, 65, 80, 65, 78] then K_JP  // JAPAN
  else if u == [73, 78, 68, 73, 65] then K_IN  // INDIA
  else if u == [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83] || u == [85, 83, 65] || u == [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65] then K_US  // UNITED STATES, USA, UNITED STATES OF AMERICA
  else if u == [71, 69, 82, 77, 65, 78, 89] then K_DE  // GERMANY
  else u
}

function statusOf(code: seq<int>): Status
{
  if code == K_UK || code == K_SG || code == K_AE || code == K_BH || code == K_FR || code == K_JP || code == K_IN then Adopted
  else if code == K_US || code == K_DE then Aligned
  else NotAdopted
}

function statusName(s: Status): seq<char>
{
  match s
  case Adopted => "adopted"
  case Aligned => "aligned"
  case NotAdopted => "not-adopted"
}

function verdictOf(os: Status, ds: Status): seq<char>
{
  if os == Adopted && ds == Adopted then "MLETR_CORRIDOR_RECOGNIZED"
  else if (os == Adopted || os == Aligned) && (ds == Adopted || ds == Aligned) then "FUNCTIONALLY_EQUIVALENT_CHECK_LOCAL_COUNSEL"
  else "GAP_LEGACY_PAPER_LIKELY_REQUIRED"
}

function {:opaque} legOf(input: seq<int>, code: seq<int>): Leg
{
  if code == K_UK then
    Leg(input, Units(code), Lit("United Kingdom"), Lit("adopted"), Lit("Electronic Trade Documents Act 2023 (ETDA 2023)"), Lit("2023-09-20"), Lit("Possessable electronic documents incl. bills of lading, bills of exchange, promissory notes."), Lit("UK Public General Acts 2023 c.8"))
  else if code == K_SG then
    Leg(input, Units(code), Lit("Singapore"), Lit("adopted"), Lit("Electronic Transactions (Amendment) Act 2021"), Lit("2021-02-01"), Lit("Electronic transferable records -- first national MLETR adoption worldwide."), Lit("Singapore Statutes, Electronic Transactions Act Part IVA"))
  else if code == K_AE then
    Leg(input, Units(code), Lit("UAE"), Lit("adopted"), Lit("Federal Decree-Law No. 46 of 2021 on Electronic Transactions and Trust Services"), Lit("2022-01-02"), Lit("Electronic transferable records incl. eBLs."), Lit("UAE Federal Decree-Law 46/2021"))
  else if code == K_BH then
    Leg(input, Units(code), Lit("Bahrain"), Lit("adopted"), Lit("Electronic Communications and Transactions Law (Legislative Decree No. 54 of 2018), MLETR-aligned amendments"), Lit("2019-01-01"), Lit("Electronic transferable records."), Lit("Bahrain Legislative Decree 54/2018"))
  else if code == K_FR then
    Leg(input, Units(code), Lit("France"), Lit("adopted"), Lit("Decree No. 2025-811 (national transposition of the EU electronic transferable-records digitalisation framework)"), Lit("2025-08-01"), Lit("First EU Member State full MLETR-aligned transposition."), Lit("JORF Decret n. 2025-811"))
  else if code == K_JP then
    Leg(input, Units(code), Lit("Japan"), Lit("adopted"), Lit("Commercial Code Amendment Act (electronic bills of lading), FY2026"), Lit("2026-04-01"), Lit("Electronic bills of lading recognised as functional equivalent of a paper B/L."), Lit("Japan Commercial Code amendment, FY2026 Diet session"))
  else if code == K_IN then
    Leg(input, Units(code), Lit("India"), Lit("adopted"), Lit("Bills of Lading Act amendments recognising electronic bills of lading (MLETR-aligned)"), Lit("2025-01-01"), Lit("Electronic bills of lading."), Lit("India Bills of Lading (Amendment) Act"))
  else if code == K_US then
    Leg(input, Units(code), Lit("United States"), Lit("aligned"), Lit("Uniform Commercial Code Article 12 -- Controllable Electronic Records (2022 UCC Amendments), state-by-state enactment"), Lit("2023-01-01"), Lit("Controllable-electronic-records framework -- functionally aligned, not a literal MLETR enactment. Adoption is state-by-state; confirm the specific state."), Lit("Uniform Law Commission, 2022 UCC Amendments, UCC Art. 12"))
  else if code == K_DE then
    Leg(input, Units(code), Lit("Germany"), Lit("aligned"), Lit("eWpG (Electronic Securities Act)"), Lit("2021-06-10"), Lit("Electronic securities only -- no dedicated MLETR eBL statute yet; EU digitalisation package proposal pending."), Lit("German eWpG 2021"))
  else
    Leg(input, if code == [] then TNull else Units(code), if input == [] then TNull else Units(input), Lit("not-adopted"), TNull, TNull, Lit("No MLETR-aligned electronic transferable-record legislation identified as of MLETR-JURISDICTION-ADOPTION-2026-07-17-V1."), TNull)
}

datatype Out = Out(
  origin: Leg,
  origin_code: seq<int>,
  origin_status: seq<char>,
  destination: Leg,
  destination_code: seq<int>,
  destination_status: seq<char>,
  verdict: seq<char>,
  ebl_legally_effective: bool,
  data_version: seq<char>,
  table_source: seq<char>,
  disambiguation: seq<char>
)

lemma StatusNameDomain(s: Status)
  ensures statusName(s) == "adopted" || statusName(s) == "aligned" || statusName(s) == "not-adopted"
{
}

lemma VerdictDomain(s1: Status, s2: Status)
  ensures verdictOf(s1, s2) == "MLETR_CORRIDOR_RECOGNIZED" || verdictOf(s1, s2) == "FUNCTIONALLY_EQUIVALENT_CHECK_LOCAL_COUNSEL" || verdictOf(s1, s2) == "GAP_LEGACY_PAPER_LIKELY_REQUIRED"
{
}

lemma RecognizedIff(s1: Status, s2: Status)
  ensures (verdictOf(s1, s2) == "MLETR_CORRIDOR_RECOGNIZED") <==> (s1 == Adopted && s2 == Adopted)
{
}

lemma EquivalentIff(s1: Status, s2: Status)
  ensures (verdictOf(s1, s2) == "FUNCTIONALLY_EQUIVALENT_CHECK_LOCAL_COUNSEL") <==> ((s1 == Adopted || s1 == Aligned) && (s2 == Adopted || s2 == Aligned) && !(s1 == Adopted && s2 == Adopted))
{
}

lemma GapIff(s1: Status, s2: Status)
  ensures (verdictOf(s1, s2) == "GAP_LEGACY_PAPER_LIKELY_REQUIRED") <==> (s1 == NotAdopted || s2 == NotAdopted)
{
}

// How JavaScript reads strings: whitespace for trim, the letters outside ASCII
// that upper-case into ASCII, lone surrogates and surrogate pairs.
lemma JsStringWitnesses()
  ensures isWs(9) && isWs(13) && isWs(160) && isWs(8192) && isWs(8202) && isWs(65279) && !isWs(8) && !isWs(14) && !isWs(133) && !isWs(8203)
  ensures upCp(97) == [65] && upCp(122) == [90] && upCp(123) == [123]
  ensures upper([55296, 56320]) == upCp(65536)
  ensures upCp(383) == [83] && upCp(305) == [73] && upCp(223) == [83, 83]
  ensures upper([55296, 65]) == upCp(55296) + [65]
  ensures upper([55297, 56360]) == upCp(66600)
{
  reveal upper();
  var s := [55296, 65];
  assert !pairAt(s, 0) && !pairAt(s, 1);
  assert upFrom(s, 2) == [];
  assert upFrom(s, 1) == [65];
  var w := [55296, 56320];
  assert pairAt(w, 0);
  assert upFrom(w, 2) == [];
  var t := [55297, 56360];
  assert pairAt(t, 0);
  assert upFrom(t, 2) == [];
}

// The accepted long names, per code.
ghost predicate {:opaque} AliasFor(u: seq<int>, code: seq<int>)
{
  (u in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68]] ==> code == K_UK) &&
  (u in [[83, 73, 78, 71, 65, 80, 79, 82, 69]] ==> code == K_SG) &&
  (u in [[85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83]] ==> code == K_AE) &&
  (u in [[66, 65, 72, 82, 65, 73, 78]] ==> code == K_BH) &&
  (u in [[70, 82, 65, 78, 67, 69]] ==> code == K_FR) &&
  (u in [[74, 65, 80, 65, 78]] ==> code == K_JP) &&
  (u in [[73, 78, 68, 73, 65]] ==> code == K_IN) &&
  (u in [[85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65]] ==> code == K_US) &&
  (u in [[71, 69, 82, 77, 65, 78, 89]] ==> code == K_DE) &&
  (u !in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68], [83, 73, 78, 71, 65, 80, 79, 82, 69], [85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83], [66, 65, 72, 82, 65, 73, 78], [70, 82, 65, 78, 67, 69], [74, 65, 80, 65, 78], [73, 78, 68, 73, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65], [71, 69, 82, 77, 65, 78, 89]] ==> code == u)
}

// The table as the contract states it, written out apart from legOf.
ghost predicate {:opaque} RowFor(code: seq<int>, leg: Leg)
{
  leg.code == (if code == [] then TNull else Units(code)) &&
  leg.status == Lit(statusName(statusOf(code))) &&
  (code == K_UK ==> leg.name == Lit("United Kingdom") && leg.status == Lit("adopted") && leg.statute == Lit("Electronic Trade Documents Act 2023 (ETDA 2023)") && leg.effective_date == Lit("2023-09-20") && leg.scope == Lit("Possessable electronic documents incl. bills of lading, bills of exchange, promissory notes.") && leg.citation == Lit("UK Public General Acts 2023 c.8")) &&
  (code == K_SG ==> leg.name == Lit("Singapore") && leg.status == Lit("adopted") && leg.statute == Lit("Electronic Transactions (Amendment) Act 2021") && leg.effective_date == Lit("2021-02-01") && leg.scope == Lit("Electronic transferable records -- first national MLETR adoption worldwide.") && leg.citation == Lit("Singapore Statutes, Electronic Transactions Act Part IVA")) &&
  (code == K_AE ==> leg.name == Lit("UAE") && leg.status == Lit("adopted") && leg.statute == Lit("Federal Decree-Law No. 46 of 2021 on Electronic Transactions and Trust Services") && leg.effective_date == Lit("2022-01-02") && leg.scope == Lit("Electronic transferable records incl. eBLs.") && leg.citation == Lit("UAE Federal Decree-Law 46/2021")) &&
  (code == K_BH ==> leg.name == Lit("Bahrain") && leg.status == Lit("adopted") && leg.statute == Lit("Electronic Communications and Transactions Law (Legislative Decree No. 54 of 2018), MLETR-aligned amendments") && leg.effective_date == Lit("2019-01-01") && leg.scope == Lit("Electronic transferable records.") && leg.citation == Lit("Bahrain Legislative Decree 54/2018")) &&
  (code == K_FR ==> leg.name == Lit("France") && leg.status == Lit("adopted") && leg.statute == Lit("Decree No. 2025-811 (national transposition of the EU electronic transferable-records digitalisation framework)") && leg.effective_date == Lit("2025-08-01") && leg.scope == Lit("First EU Member State full MLETR-aligned transposition.") && leg.citation == Lit("JORF Decret n. 2025-811")) &&
  (code == K_JP ==> leg.name == Lit("Japan") && leg.status == Lit("adopted") && leg.statute == Lit("Commercial Code Amendment Act (electronic bills of lading), FY2026") && leg.effective_date == Lit("2026-04-01") && leg.scope == Lit("Electronic bills of lading recognised as functional equivalent of a paper B/L.") && leg.citation == Lit("Japan Commercial Code amendment, FY2026 Diet session")) &&
  (code == K_IN ==> leg.name == Lit("India") && leg.status == Lit("adopted") && leg.statute == Lit("Bills of Lading Act amendments recognising electronic bills of lading (MLETR-aligned)") && leg.effective_date == Lit("2025-01-01") && leg.scope == Lit("Electronic bills of lading.") && leg.citation == Lit("India Bills of Lading (Amendment) Act")) &&
  (code == K_US ==> leg.name == Lit("United States") && leg.status == Lit("aligned") && leg.statute == Lit("Uniform Commercial Code Article 12 -- Controllable Electronic Records (2022 UCC Amendments), state-by-state enactment") && leg.effective_date == Lit("2023-01-01") && leg.scope == Lit("Controllable-electronic-records framework -- functionally aligned, not a literal MLETR enactment. Adoption is state-by-state; confirm the specific state.") && leg.citation == Lit("Uniform Law Commission, 2022 UCC Amendments, UCC Art. 12")) &&
  (code == K_DE ==> leg.name == Lit("Germany") && leg.status == Lit("aligned") && leg.statute == Lit("eWpG (Electronic Securities Act)") && leg.effective_date == Lit("2021-06-10") && leg.scope == Lit("Electronic securities only -- no dedicated MLETR eBL statute yet; EU digitalisation package proposal pending.") && leg.citation == Lit("German eWpG 2021")) &&
  (code !in [K_UK, K_SG, K_AE, K_BH, K_FR, K_JP, K_IN, K_US, K_DE] ==> leg.name == (if leg.input == [] then TNull else Units(leg.input)) && leg.status == Lit("not-adopted") && leg.statute == TNull && leg.effective_date == TNull && leg.scope == Lit("No MLETR-aligned electronic transferable-record legislation identified as of MLETR-JURISDICTION-ADOPTION-2026-07-17-V1.") && leg.citation == TNull)
}

lemma CanonFacts(u: seq<int>)
  ensures canonCode(u) == [] <==> u == []
  ensures AliasFor(u, canonCode(u))
{
  reveal canonCode();
  reveal AliasFor();
}

lemma LegFacts(input: seq<int>, code: seq<int>)
  ensures legOf(input, code).input == input
  ensures RowFor(code, legOf(input, code))
{
  reveal legOf();
  reveal RowFor();
}

method TwinCompute(originRaw: JVal, destinationRaw: JVal) returns (o: Out)
  requires true
  // SPEC S1
  ensures o.verdict == "MLETR_CORRIDOR_RECOGNIZED" || o.verdict == "FUNCTIONALLY_EQUIVALENT_CHECK_LOCAL_COUNSEL" || o.verdict == "GAP_LEGACY_PAPER_LIKELY_REQUIRED"
  // SPEC S2
  ensures o.ebl_legally_effective == (o.verdict == "MLETR_CORRIDOR_RECOGNIZED")
  // SPEC S3
  ensures (o.verdict == "MLETR_CORRIDOR_RECOGNIZED") <==> (o.origin_status == "adopted" && o.destination_status == "adopted")
  // SPEC S4
  ensures (o.verdict == "FUNCTIONALLY_EQUIVALENT_CHECK_LOCAL_COUNSEL") <==> ((o.origin_status == "adopted" || o.origin_status == "aligned") && (o.destination_status == "adopted" || o.destination_status == "aligned") && !(o.origin_status == "adopted" && o.destination_status == "adopted"))
  // SPEC S5
  ensures (o.verdict == "GAP_LEGACY_PAPER_LIKELY_REQUIRED") <==> (o.origin_status == "not-adopted" || o.destination_status == "not-adopted")
  // SPEC S6
  ensures o.origin_status == "adopted" || o.origin_status == "aligned" || o.origin_status == "not-adopted"
  // SPEC S7
  ensures o.destination_status == "adopted" || o.destination_status == "aligned" || o.destination_status == "not-adopted"
  // SPEC S8
  ensures o.data_version == "MLETR-JURISDICTION-ADOPTION-2026-07-17-V1"
  // SPEC S9
  ensures o.origin_code == canonCode(upper(safeStr(originRaw)))
  // SPEC S10
  ensures o.destination_code == canonCode(upper(safeStr(destinationRaw)))
  // SPEC S11
  ensures o.origin_status == statusName(statusOf(o.origin_code))
  // SPEC S12
  ensures o.destination_status == statusName(statusOf(o.destination_code))
  // SPEC S13
  ensures o.table_source == "UNCITRAL Model Law on Electronic Transferable Records (MLETR, 2017) national-adoption tracking (uncitral.org/en/texts/ecommerce/modellaw/electronic_transferable_records/status); national gazette/statute citations per jurisdiction, verified at build."
  // SPEC S14
  ensures o.disambiguation == "lookup_mletr_jurisdiction_adoption is a static citation-table lookup -- statute, scope, and effective date per jurisdiction, plus a corridor verdict. It is NOT a legal opinion and does NOT assess a specific eBL document (use validate_mletr_record, art-53, for a document-level MLETR Art.10/11 conformance check)."
  // N-trim: each input is the raw string less its surrounding whitespace
  ensures (|o.origin.input| > 0 ==> !isWs(o.origin.input[0]) && !isWs(o.origin.input[|o.origin.input| - 1])) && (exists a {:trigger unitsOf(originRaw)[..a] + o.origin.input} :: 0 <= a <= |unitsOf(originRaw)| - |o.origin.input| && unitsOf(originRaw)[..a] + o.origin.input <= unitsOf(originRaw) && (forall k :: 0 <= k < a ==> isWs(unitsOf(originRaw)[k])) && (forall k :: a + |o.origin.input| <= k < |unitsOf(originRaw)| ==> isWs(unitsOf(originRaw)[k]))) && (|o.destination.input| > 0 ==> !isWs(o.destination.input[0]) && !isWs(o.destination.input[|o.destination.input| - 1])) && (exists a {:trigger unitsOf(destinationRaw)[..a] + o.destination.input} :: 0 <= a <= |unitsOf(destinationRaw)| - |o.destination.input| && unitsOf(destinationRaw)[..a] + o.destination.input <= unitsOf(destinationRaw) && (forall k :: 0 <= k < a ==> isWs(unitsOf(destinationRaw)[k])) && (forall k :: a + |o.destination.input| <= k < |unitsOf(destinationRaw)| ==> isWs(unitsOf(destinationRaw)[k])))
  // N-empty: no code exactly when the trimmed input is empty
  ensures (o.origin_code == [] <==> o.origin.input == []) && (o.destination_code == [] <==> o.destination.input == [])
  // N-ascii: an ASCII input is upper-cased letter by letter
  ensures (isAscii(o.origin.input) ==> o.origin_code == canonCode(asciiUpper(o.origin.input))) && (isAscii(o.destination.input) ==> o.destination_code == canonCode(asciiUpper(o.destination.input)))
  // N-alias: a listed name resolves to its code, any other text is its own code
  ensures (upper(o.origin.input) in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68]] ==> o.origin_code == K_UK) && (upper(o.origin.input) in [[83, 73, 78, 71, 65, 80, 79, 82, 69]] ==> o.origin_code == K_SG) && (upper(o.origin.input) in [[85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83]] ==> o.origin_code == K_AE) && (upper(o.origin.input) in [[66, 65, 72, 82, 65, 73, 78]] ==> o.origin_code == K_BH) && (upper(o.origin.input) in [[70, 82, 65, 78, 67, 69]] ==> o.origin_code == K_FR) && (upper(o.origin.input) in [[74, 65, 80, 65, 78]] ==> o.origin_code == K_JP) && (upper(o.origin.input) in [[73, 78, 68, 73, 65]] ==> o.origin_code == K_IN) && (upper(o.origin.input) in [[85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65]] ==> o.origin_code == K_US) && (upper(o.origin.input) in [[71, 69, 82, 77, 65, 78, 89]] ==> o.origin_code == K_DE) && (upper(o.origin.input) !in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68], [83, 73, 78, 71, 65, 80, 79, 82, 69], [85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83], [66, 65, 72, 82, 65, 73, 78], [70, 82, 65, 78, 67, 69], [74, 65, 80, 65, 78], [73, 78, 68, 73, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65], [71, 69, 82, 77, 65, 78, 89]] ==> o.origin_code == upper(o.origin.input)) && (upper(o.destination.input) in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68]] ==> o.destination_code == K_UK) && (upper(o.destination.input) in [[83, 73, 78, 71, 65, 80, 79, 82, 69]] ==> o.destination_code == K_SG) && (upper(o.destination.input) in [[85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83]] ==> o.destination_code == K_AE) && (upper(o.destination.input) in [[66, 65, 72, 82, 65, 73, 78]] ==> o.destination_code == K_BH) && (upper(o.destination.input) in [[70, 82, 65, 78, 67, 69]] ==> o.destination_code == K_FR) && (upper(o.destination.input) in [[74, 65, 80, 65, 78]] ==> o.destination_code == K_JP) && (upper(o.destination.input) in [[73, 78, 68, 73, 65]] ==> o.destination_code == K_IN) && (upper(o.destination.input) in [[85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65]] ==> o.destination_code == K_US) && (upper(o.destination.input) in [[71, 69, 82, 77, 65, 78, 89]] ==> o.destination_code == K_DE) && (upper(o.destination.input) !in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68], [83, 73, 78, 71, 65, 80, 79, 82, 69], [85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83], [66, 65, 72, 82, 65, 73, 78], [70, 82, 65, 78, 67, 69], [74, 65, 80, 65, 78], [73, 78, 68, 73, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65], [71, 69, 82, 77, 65, 78, 89]] ==> o.destination_code == upper(o.destination.input))
  // N-rows: each leg carries the cited table row for its code, or the not-found row
  ensures o.origin.code == (if o.origin_code == [] then TNull else Units(o.origin_code)) && o.origin.status == Lit(statusName(statusOf(o.origin_code))) && (o.origin_code == K_UK ==> o.origin.name == Lit("United Kingdom") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Electronic Trade Documents Act 2023 (ETDA 2023)") && o.origin.effective_date == Lit("2023-09-20") && o.origin.scope == Lit("Possessable electronic documents incl. bills of lading, bills of exchange, promissory notes.") && o.origin.citation == Lit("UK Public General Acts 2023 c.8")) && (o.origin_code == K_SG ==> o.origin.name == Lit("Singapore") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Electronic Transactions (Amendment) Act 2021") && o.origin.effective_date == Lit("2021-02-01") && o.origin.scope == Lit("Electronic transferable records -- first national MLETR adoption worldwide.") && o.origin.citation == Lit("Singapore Statutes, Electronic Transactions Act Part IVA")) && (o.origin_code == K_AE ==> o.origin.name == Lit("UAE") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Federal Decree-Law No. 46 of 2021 on Electronic Transactions and Trust Services") && o.origin.effective_date == Lit("2022-01-02") && o.origin.scope == Lit("Electronic transferable records incl. eBLs.") && o.origin.citation == Lit("UAE Federal Decree-Law 46/2021")) && (o.origin_code == K_BH ==> o.origin.name == Lit("Bahrain") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Electronic Communications and Transactions Law (Legislative Decree No. 54 of 2018), MLETR-aligned amendments") && o.origin.effective_date == Lit("2019-01-01") && o.origin.scope == Lit("Electronic transferable records.") && o.origin.citation == Lit("Bahrain Legislative Decree 54/2018")) && (o.origin_code == K_FR ==> o.origin.name == Lit("France") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Decree No. 2025-811 (national transposition of the EU electronic transferable-records digitalisation framework)") && o.origin.effective_date == Lit("2025-08-01") && o.origin.scope == Lit("First EU Member State full MLETR-aligned transposition.") && o.origin.citation == Lit("JORF Decret n. 2025-811")) && (o.origin_code == K_JP ==> o.origin.name == Lit("Japan") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Commercial Code Amendment Act (electronic bills of lading), FY2026") && o.origin.effective_date == Lit("2026-04-01") && o.origin.scope == Lit("Electronic bills of lading recognised as functional equivalent of a paper B/L.") && o.origin.citation == Lit("Japan Commercial Code amendment, FY2026 Diet session")) && (o.origin_code == K_IN ==> o.origin.name == Lit("India") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Bills of Lading Act amendments recognising electronic bills of lading (MLETR-aligned)") && o.origin.effective_date == Lit("2025-01-01") && o.origin.scope == Lit("Electronic bills of lading.") && o.origin.citation == Lit("India Bills of Lading (Amendment) Act")) && (o.origin_code == K_US ==> o.origin.name == Lit("United States") && o.origin.status == Lit("aligned") && o.origin.statute == Lit("Uniform Commercial Code Article 12 -- Controllable Electronic Records (2022 UCC Amendments), state-by-state enactment") && o.origin.effective_date == Lit("2023-01-01") && o.origin.scope == Lit("Controllable-electronic-records framework -- functionally aligned, not a literal MLETR enactment. Adoption is state-by-state; confirm the specific state.") && o.origin.citation == Lit("Uniform Law Commission, 2022 UCC Amendments, UCC Art. 12")) && (o.origin_code == K_DE ==> o.origin.name == Lit("Germany") && o.origin.status == Lit("aligned") && o.origin.statute == Lit("eWpG (Electronic Securities Act)") && o.origin.effective_date == Lit("2021-06-10") && o.origin.scope == Lit("Electronic securities only -- no dedicated MLETR eBL statute yet; EU digitalisation package proposal pending.") && o.origin.citation == Lit("German eWpG 2021")) && (o.origin_code !in [K_UK, K_SG, K_AE, K_BH, K_FR, K_JP, K_IN, K_US, K_DE] ==> o.origin.name == (if o.origin.input == [] then TNull else Units(o.origin.input)) && o.origin.status == Lit("not-adopted") && o.origin.statute == TNull && o.origin.effective_date == TNull && o.origin.scope == Lit("No MLETR-aligned electronic transferable-record legislation identified as of MLETR-JURISDICTION-ADOPTION-2026-07-17-V1.") && o.origin.citation == TNull) && o.destination.code == (if o.destination_code == [] then TNull else Units(o.destination_code)) && o.destination.status == Lit(statusName(statusOf(o.destination_code))) && (o.destination_code == K_UK ==> o.destination.name == Lit("United Kingdom") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Electronic Trade Documents Act 2023 (ETDA 2023)") && o.destination.effective_date == Lit("2023-09-20") && o.destination.scope == Lit("Possessable electronic documents incl. bills of lading, bills of exchange, promissory notes.") && o.destination.citation == Lit("UK Public General Acts 2023 c.8")) && (o.destination_code == K_SG ==> o.destination.name == Lit("Singapore") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Electronic Transactions (Amendment) Act 2021") && o.destination.effective_date == Lit("2021-02-01") && o.destination.scope == Lit("Electronic transferable records -- first national MLETR adoption worldwide.") && o.destination.citation == Lit("Singapore Statutes, Electronic Transactions Act Part IVA")) && (o.destination_code == K_AE ==> o.destination.name == Lit("UAE") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Federal Decree-Law No. 46 of 2021 on Electronic Transactions and Trust Services") && o.destination.effective_date == Lit("2022-01-02") && o.destination.scope == Lit("Electronic transferable records incl. eBLs.") && o.destination.citation == Lit("UAE Federal Decree-Law 46/2021")) && (o.destination_code == K_BH ==> o.destination.name == Lit("Bahrain") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Electronic Communications and Transactions Law (Legislative Decree No. 54 of 2018), MLETR-aligned amendments") && o.destination.effective_date == Lit("2019-01-01") && o.destination.scope == Lit("Electronic transferable records.") && o.destination.citation == Lit("Bahrain Legislative Decree 54/2018")) && (o.destination_code == K_FR ==> o.destination.name == Lit("France") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Decree No. 2025-811 (national transposition of the EU electronic transferable-records digitalisation framework)") && o.destination.effective_date == Lit("2025-08-01") && o.destination.scope == Lit("First EU Member State full MLETR-aligned transposition.") && o.destination.citation == Lit("JORF Decret n. 2025-811")) && (o.destination_code == K_JP ==> o.destination.name == Lit("Japan") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Commercial Code Amendment Act (electronic bills of lading), FY2026") && o.destination.effective_date == Lit("2026-04-01") && o.destination.scope == Lit("Electronic bills of lading recognised as functional equivalent of a paper B/L.") && o.destination.citation == Lit("Japan Commercial Code amendment, FY2026 Diet session")) && (o.destination_code == K_IN ==> o.destination.name == Lit("India") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Bills of Lading Act amendments recognising electronic bills of lading (MLETR-aligned)") && o.destination.effective_date == Lit("2025-01-01") && o.destination.scope == Lit("Electronic bills of lading.") && o.destination.citation == Lit("India Bills of Lading (Amendment) Act")) && (o.destination_code == K_US ==> o.destination.name == Lit("United States") && o.destination.status == Lit("aligned") && o.destination.statute == Lit("Uniform Commercial Code Article 12 -- Controllable Electronic Records (2022 UCC Amendments), state-by-state enactment") && o.destination.effective_date == Lit("2023-01-01") && o.destination.scope == Lit("Controllable-electronic-records framework -- functionally aligned, not a literal MLETR enactment. Adoption is state-by-state; confirm the specific state.") && o.destination.citation == Lit("Uniform Law Commission, 2022 UCC Amendments, UCC Art. 12")) && (o.destination_code == K_DE ==> o.destination.name == Lit("Germany") && o.destination.status == Lit("aligned") && o.destination.statute == Lit("eWpG (Electronic Securities Act)") && o.destination.effective_date == Lit("2021-06-10") && o.destination.scope == Lit("Electronic securities only -- no dedicated MLETR eBL statute yet; EU digitalisation package proposal pending.") && o.destination.citation == Lit("German eWpG 2021")) && (o.destination_code !in [K_UK, K_SG, K_AE, K_BH, K_FR, K_JP, K_IN, K_US, K_DE] ==> o.destination.name == (if o.destination.input == [] then TNull else Units(o.destination.input)) && o.destination.status == Lit("not-adopted") && o.destination.statute == TNull && o.destination.effective_date == TNull && o.destination.scope == Lit("No MLETR-aligned electronic transferable-record legislation identified as of MLETR-JURISDICTION-ADOPTION-2026-07-17-V1.") && o.destination.citation == TNull)
{
  var oi := safeStr(originRaw);
  var di := safeStr(destinationRaw);
  SafeStrPrefix(originRaw);
  SafeStrPrefix(destinationRaw);
  UpperFacts(oi);
  UpperFacts(di);
  var oc := canonCode(upper(oi));
  var dc := canonCode(upper(di));
  var os := statusOf(oc);
  var ds := statusOf(dc);
  var v := verdictOf(os, ds);
  StatusNameDomain(os);
  StatusNameDomain(ds);
  VerdictDomain(os, ds);
  RecognizedIff(os, ds);
  EquivalentIff(os, ds);
  GapIff(os, ds);
  CanonFacts(upper(oi));
  CanonFacts(upper(di));
  LegFacts(oi, oc);
  LegFacts(di, dc);
  reveal AliasFor();
  reveal RowFor();
  o := Out(legOf(oi, oc), oc, statusName(os), legOf(di, dc), dc, statusName(ds), v, v == "MLETR_CORRIDOR_RECOGNIZED", DATA_VERSION, TABLE_SOURCE, DISAMBIGUATION);
}

method TwinComputeFull(originRaw: JVal, destinationRaw: JVal) returns (o: Out)
{
  o := TwinCompute(originRaw, destinationRaw);
}

method AssertSpec(originRaw: JVal, destinationRaw: JVal)
{
  var o := TwinCompute(originRaw, destinationRaw);
  assert o.verdict == "MLETR_CORRIDOR_RECOGNIZED" || o.verdict == "FUNCTIONALLY_EQUIVALENT_CHECK_LOCAL_COUNSEL" || o.verdict == "GAP_LEGACY_PAPER_LIKELY_REQUIRED";
  assert o.ebl_legally_effective == (o.verdict == "MLETR_CORRIDOR_RECOGNIZED");
  assert (o.verdict == "MLETR_CORRIDOR_RECOGNIZED") <==> (o.origin_status == "adopted" && o.destination_status == "adopted");
  assert (o.verdict == "FUNCTIONALLY_EQUIVALENT_CHECK_LOCAL_COUNSEL") <==> ((o.origin_status == "adopted" || o.origin_status == "aligned") && (o.destination_status == "adopted" || o.destination_status == "aligned") && !(o.origin_status == "adopted" && o.destination_status == "adopted"));
  assert (o.verdict == "GAP_LEGACY_PAPER_LIKELY_REQUIRED") <==> (o.origin_status == "not-adopted" || o.destination_status == "not-adopted");
  assert o.origin_status == "adopted" || o.origin_status == "aligned" || o.origin_status == "not-adopted";
  assert o.destination_status == "adopted" || o.destination_status == "aligned" || o.destination_status == "not-adopted";
  assert o.data_version == "MLETR-JURISDICTION-ADOPTION-2026-07-17-V1";
  assert o.origin_code == canonCode(upper(safeStr(originRaw)));
  assert o.destination_code == canonCode(upper(safeStr(destinationRaw)));
  assert o.origin_status == statusName(statusOf(o.origin_code));
  assert o.destination_status == statusName(statusOf(o.destination_code));
  assert o.table_source == "UNCITRAL Model Law on Electronic Transferable Records (MLETR, 2017) national-adoption tracking (uncitral.org/en/texts/ecommerce/modellaw/electronic_transferable_records/status); national gazette/statute citations per jurisdiction, verified at build.";
  assert o.disambiguation == "lookup_mletr_jurisdiction_adoption is a static citation-table lookup -- statute, scope, and effective date per jurisdiction, plus a corridor verdict. It is NOT a legal opinion and does NOT assess a specific eBL document (use validate_mletr_record, art-53, for a document-level MLETR Art.10/11 conformance check).";
  assert (|o.origin.input| > 0 ==> !isWs(o.origin.input[0]) && !isWs(o.origin.input[|o.origin.input| - 1])) && (exists a {:trigger unitsOf(originRaw)[..a] + o.origin.input} :: 0 <= a <= |unitsOf(originRaw)| - |o.origin.input| && unitsOf(originRaw)[..a] + o.origin.input <= unitsOf(originRaw) && (forall k :: 0 <= k < a ==> isWs(unitsOf(originRaw)[k])) && (forall k :: a + |o.origin.input| <= k < |unitsOf(originRaw)| ==> isWs(unitsOf(originRaw)[k]))) && (|o.destination.input| > 0 ==> !isWs(o.destination.input[0]) && !isWs(o.destination.input[|o.destination.input| - 1])) && (exists a {:trigger unitsOf(destinationRaw)[..a] + o.destination.input} :: 0 <= a <= |unitsOf(destinationRaw)| - |o.destination.input| && unitsOf(destinationRaw)[..a] + o.destination.input <= unitsOf(destinationRaw) && (forall k :: 0 <= k < a ==> isWs(unitsOf(destinationRaw)[k])) && (forall k :: a + |o.destination.input| <= k < |unitsOf(destinationRaw)| ==> isWs(unitsOf(destinationRaw)[k])));
  assert (o.origin_code == [] <==> o.origin.input == []) && (o.destination_code == [] <==> o.destination.input == []);
  assert (isAscii(o.origin.input) ==> o.origin_code == canonCode(asciiUpper(o.origin.input))) && (isAscii(o.destination.input) ==> o.destination_code == canonCode(asciiUpper(o.destination.input)));
  assert (upper(o.origin.input) in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68]] ==> o.origin_code == K_UK) && (upper(o.origin.input) in [[83, 73, 78, 71, 65, 80, 79, 82, 69]] ==> o.origin_code == K_SG) && (upper(o.origin.input) in [[85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83]] ==> o.origin_code == K_AE) && (upper(o.origin.input) in [[66, 65, 72, 82, 65, 73, 78]] ==> o.origin_code == K_BH) && (upper(o.origin.input) in [[70, 82, 65, 78, 67, 69]] ==> o.origin_code == K_FR) && (upper(o.origin.input) in [[74, 65, 80, 65, 78]] ==> o.origin_code == K_JP) && (upper(o.origin.input) in [[73, 78, 68, 73, 65]] ==> o.origin_code == K_IN) && (upper(o.origin.input) in [[85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65]] ==> o.origin_code == K_US) && (upper(o.origin.input) in [[71, 69, 82, 77, 65, 78, 89]] ==> o.origin_code == K_DE) && (upper(o.origin.input) !in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68], [83, 73, 78, 71, 65, 80, 79, 82, 69], [85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83], [66, 65, 72, 82, 65, 73, 78], [70, 82, 65, 78, 67, 69], [74, 65, 80, 65, 78], [73, 78, 68, 73, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65], [71, 69, 82, 77, 65, 78, 89]] ==> o.origin_code == upper(o.origin.input)) && (upper(o.destination.input) in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68]] ==> o.destination_code == K_UK) && (upper(o.destination.input) in [[83, 73, 78, 71, 65, 80, 79, 82, 69]] ==> o.destination_code == K_SG) && (upper(o.destination.input) in [[85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83]] ==> o.destination_code == K_AE) && (upper(o.destination.input) in [[66, 65, 72, 82, 65, 73, 78]] ==> o.destination_code == K_BH) && (upper(o.destination.input) in [[70, 82, 65, 78, 67, 69]] ==> o.destination_code == K_FR) && (upper(o.destination.input) in [[74, 65, 80, 65, 78]] ==> o.destination_code == K_JP) && (upper(o.destination.input) in [[73, 78, 68, 73, 65]] ==> o.destination_code == K_IN) && (upper(o.destination.input) in [[85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65]] ==> o.destination_code == K_US) && (upper(o.destination.input) in [[71, 69, 82, 77, 65, 78, 89]] ==> o.destination_code == K_DE) && (upper(o.destination.input) !in [[85, 78, 73, 84, 69, 68, 32, 75, 73, 78, 71, 68, 79, 77], [71, 82, 69, 65, 84, 32, 66, 82, 73, 84, 65, 73, 78], [71, 66], [69, 78, 71, 76, 65, 78, 68], [83, 73, 78, 71, 65, 80, 79, 82, 69], [85, 65, 69], [85, 78, 73, 84, 69, 68, 32, 65, 82, 65, 66, 32, 69, 77, 73, 82, 65, 84, 69, 83], [66, 65, 72, 82, 65, 73, 78], [70, 82, 65, 78, 67, 69], [74, 65, 80, 65, 78], [73, 78, 68, 73, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83], [85, 83, 65], [85, 78, 73, 84, 69, 68, 32, 83, 84, 65, 84, 69, 83, 32, 79, 70, 32, 65, 77, 69, 82, 73, 67, 65], [71, 69, 82, 77, 65, 78, 89]] ==> o.destination_code == upper(o.destination.input));
  assert o.origin.code == (if o.origin_code == [] then TNull else Units(o.origin_code)) && o.origin.status == Lit(statusName(statusOf(o.origin_code))) && (o.origin_code == K_UK ==> o.origin.name == Lit("United Kingdom") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Electronic Trade Documents Act 2023 (ETDA 2023)") && o.origin.effective_date == Lit("2023-09-20") && o.origin.scope == Lit("Possessable electronic documents incl. bills of lading, bills of exchange, promissory notes.") && o.origin.citation == Lit("UK Public General Acts 2023 c.8")) && (o.origin_code == K_SG ==> o.origin.name == Lit("Singapore") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Electronic Transactions (Amendment) Act 2021") && o.origin.effective_date == Lit("2021-02-01") && o.origin.scope == Lit("Electronic transferable records -- first national MLETR adoption worldwide.") && o.origin.citation == Lit("Singapore Statutes, Electronic Transactions Act Part IVA")) && (o.origin_code == K_AE ==> o.origin.name == Lit("UAE") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Federal Decree-Law No. 46 of 2021 on Electronic Transactions and Trust Services") && o.origin.effective_date == Lit("2022-01-02") && o.origin.scope == Lit("Electronic transferable records incl. eBLs.") && o.origin.citation == Lit("UAE Federal Decree-Law 46/2021")) && (o.origin_code == K_BH ==> o.origin.name == Lit("Bahrain") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Electronic Communications and Transactions Law (Legislative Decree No. 54 of 2018), MLETR-aligned amendments") && o.origin.effective_date == Lit("2019-01-01") && o.origin.scope == Lit("Electronic transferable records.") && o.origin.citation == Lit("Bahrain Legislative Decree 54/2018")) && (o.origin_code == K_FR ==> o.origin.name == Lit("France") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Decree No. 2025-811 (national transposition of the EU electronic transferable-records digitalisation framework)") && o.origin.effective_date == Lit("2025-08-01") && o.origin.scope == Lit("First EU Member State full MLETR-aligned transposition.") && o.origin.citation == Lit("JORF Decret n. 2025-811")) && (o.origin_code == K_JP ==> o.origin.name == Lit("Japan") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Commercial Code Amendment Act (electronic bills of lading), FY2026") && o.origin.effective_date == Lit("2026-04-01") && o.origin.scope == Lit("Electronic bills of lading recognised as functional equivalent of a paper B/L.") && o.origin.citation == Lit("Japan Commercial Code amendment, FY2026 Diet session")) && (o.origin_code == K_IN ==> o.origin.name == Lit("India") && o.origin.status == Lit("adopted") && o.origin.statute == Lit("Bills of Lading Act amendments recognising electronic bills of lading (MLETR-aligned)") && o.origin.effective_date == Lit("2025-01-01") && o.origin.scope == Lit("Electronic bills of lading.") && o.origin.citation == Lit("India Bills of Lading (Amendment) Act")) && (o.origin_code == K_US ==> o.origin.name == Lit("United States") && o.origin.status == Lit("aligned") && o.origin.statute == Lit("Uniform Commercial Code Article 12 -- Controllable Electronic Records (2022 UCC Amendments), state-by-state enactment") && o.origin.effective_date == Lit("2023-01-01") && o.origin.scope == Lit("Controllable-electronic-records framework -- functionally aligned, not a literal MLETR enactment. Adoption is state-by-state; confirm the specific state.") && o.origin.citation == Lit("Uniform Law Commission, 2022 UCC Amendments, UCC Art. 12")) && (o.origin_code == K_DE ==> o.origin.name == Lit("Germany") && o.origin.status == Lit("aligned") && o.origin.statute == Lit("eWpG (Electronic Securities Act)") && o.origin.effective_date == Lit("2021-06-10") && o.origin.scope == Lit("Electronic securities only -- no dedicated MLETR eBL statute yet; EU digitalisation package proposal pending.") && o.origin.citation == Lit("German eWpG 2021")) && (o.origin_code !in [K_UK, K_SG, K_AE, K_BH, K_FR, K_JP, K_IN, K_US, K_DE] ==> o.origin.name == (if o.origin.input == [] then TNull else Units(o.origin.input)) && o.origin.status == Lit("not-adopted") && o.origin.statute == TNull && o.origin.effective_date == TNull && o.origin.scope == Lit("No MLETR-aligned electronic transferable-record legislation identified as of MLETR-JURISDICTION-ADOPTION-2026-07-17-V1.") && o.origin.citation == TNull) && o.destination.code == (if o.destination_code == [] then TNull else Units(o.destination_code)) && o.destination.status == Lit(statusName(statusOf(o.destination_code))) && (o.destination_code == K_UK ==> o.destination.name == Lit("United Kingdom") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Electronic Trade Documents Act 2023 (ETDA 2023)") && o.destination.effective_date == Lit("2023-09-20") && o.destination.scope == Lit("Possessable electronic documents incl. bills of lading, bills of exchange, promissory notes.") && o.destination.citation == Lit("UK Public General Acts 2023 c.8")) && (o.destination_code == K_SG ==> o.destination.name == Lit("Singapore") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Electronic Transactions (Amendment) Act 2021") && o.destination.effective_date == Lit("2021-02-01") && o.destination.scope == Lit("Electronic transferable records -- first national MLETR adoption worldwide.") && o.destination.citation == Lit("Singapore Statutes, Electronic Transactions Act Part IVA")) && (o.destination_code == K_AE ==> o.destination.name == Lit("UAE") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Federal Decree-Law No. 46 of 2021 on Electronic Transactions and Trust Services") && o.destination.effective_date == Lit("2022-01-02") && o.destination.scope == Lit("Electronic transferable records incl. eBLs.") && o.destination.citation == Lit("UAE Federal Decree-Law 46/2021")) && (o.destination_code == K_BH ==> o.destination.name == Lit("Bahrain") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Electronic Communications and Transactions Law (Legislative Decree No. 54 of 2018), MLETR-aligned amendments") && o.destination.effective_date == Lit("2019-01-01") && o.destination.scope == Lit("Electronic transferable records.") && o.destination.citation == Lit("Bahrain Legislative Decree 54/2018")) && (o.destination_code == K_FR ==> o.destination.name == Lit("France") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Decree No. 2025-811 (national transposition of the EU electronic transferable-records digitalisation framework)") && o.destination.effective_date == Lit("2025-08-01") && o.destination.scope == Lit("First EU Member State full MLETR-aligned transposition.") && o.destination.citation == Lit("JORF Decret n. 2025-811")) && (o.destination_code == K_JP ==> o.destination.name == Lit("Japan") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Commercial Code Amendment Act (electronic bills of lading), FY2026") && o.destination.effective_date == Lit("2026-04-01") && o.destination.scope == Lit("Electronic bills of lading recognised as functional equivalent of a paper B/L.") && o.destination.citation == Lit("Japan Commercial Code amendment, FY2026 Diet session")) && (o.destination_code == K_IN ==> o.destination.name == Lit("India") && o.destination.status == Lit("adopted") && o.destination.statute == Lit("Bills of Lading Act amendments recognising electronic bills of lading (MLETR-aligned)") && o.destination.effective_date == Lit("2025-01-01") && o.destination.scope == Lit("Electronic bills of lading.") && o.destination.citation == Lit("India Bills of Lading (Amendment) Act")) && (o.destination_code == K_US ==> o.destination.name == Lit("United States") && o.destination.status == Lit("aligned") && o.destination.statute == Lit("Uniform Commercial Code Article 12 -- Controllable Electronic Records (2022 UCC Amendments), state-by-state enactment") && o.destination.effective_date == Lit("2023-01-01") && o.destination.scope == Lit("Controllable-electronic-records framework -- functionally aligned, not a literal MLETR enactment. Adoption is state-by-state; confirm the specific state.") && o.destination.citation == Lit("Uniform Law Commission, 2022 UCC Amendments, UCC Art. 12")) && (o.destination_code == K_DE ==> o.destination.name == Lit("Germany") && o.destination.status == Lit("aligned") && o.destination.statute == Lit("eWpG (Electronic Securities Act)") && o.destination.effective_date == Lit("2021-06-10") && o.destination.scope == Lit("Electronic securities only -- no dedicated MLETR eBL statute yet; EU digitalisation package proposal pending.") && o.destination.citation == Lit("German eWpG 2021")) && (o.destination_code !in [K_UK, K_SG, K_AE, K_BH, K_FR, K_JP, K_IN, K_US, K_DE] ==> o.destination.name == (if o.destination.input == [] then TNull else Units(o.destination.input)) && o.destination.status == Lit("not-adopted") && o.destination.statute == TNull && o.destination.effective_date == TNull && o.destination.scope == Lit("No MLETR-aligned electronic transferable-record legislation identified as of MLETR-JURISDICTION-ADOPTION-2026-07-17-V1.") && o.destination.citation == TNull);
}
