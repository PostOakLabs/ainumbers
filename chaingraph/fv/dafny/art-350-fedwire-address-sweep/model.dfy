// Model of compute() for art-350-fedwire-address-sweep (output_payload only).
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)
datatype Rec = Rec(index: int, network: seq<int>, stype: seq<int>, compliant: bool, errors: int, codes: seq<seq<int>>)
datatype Out = Out(total: int, ccount: int, ncount: int, pct: real, byRule: seq<(seq<int>, int)>, worst: seq<Rec>, truncated: bool, perrRows: seq<int>, perrMsg: seq<int>, risk: real, texts: seq<seq<int>>, recs: seq<J>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---------------- text primitives ----------------
predicate IsWS(c: int) { c in {9, 10, 11, 12, 13, 32, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279} }
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWS(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWS(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

// Unicode lower-case mapping used by toLowerCase, as data: (first, last, step, shift) runs, checked against JavaScript for every code point.
const LOWER_RUNS: seq<(int, int, int, int)> := [(192, 214, 1, 32), (216, 222, 1, 32), (256, 302, 2, 1), (306, 310, 2, 1), (313, 327, 2, 1), (330, 374, 2, 1), (376, 376, 1, -121), (377, 381, 2, 1), (385, 385, 1, 210), (386, 388, 2, 1), (390, 390, 1, 206), (391, 391, 1, 1), (393, 394, 1, 205), (395, 395, 1, 1), (398, 398, 1, 79), (399, 399, 1, 202), (400, 400, 1, 203), (401, 401, 1, 1), (403, 403, 1, 205), (404, 404, 1, 207), (406, 406, 1, 211), (407, 407, 1, 209), (408, 408, 1, 1), (412, 412, 1, 211), (413, 413, 1, 213), (415, 415, 1, 214), (416, 420, 2, 1), (422, 422, 1, 218), (423, 423, 1, 1), (425, 425, 1, 218), (428, 428, 1, 1), (430, 430, 1, 218), (431, 431, 1, 1), (433, 434, 1, 217), (435, 437, 2, 1), (439, 439, 1, 219), (440, 440, 1, 1), (444, 444, 1, 1), (452, 452, 1, 2), (453, 453, 1, 1), (455, 455, 1, 2), (456, 456, 1, 1), (458, 458, 1, 2), (459, 475, 2, 1), (478, 494, 2, 1), (497, 497, 1, 2), (498, 500, 2, 1), (502, 502, 1, -97), (503, 503, 1, -56), (504, 542, 2, 1), (544, 544, 1, -130), (546, 562, 2, 1), (570, 570, 1, 10795), (571, 571, 1, 1), (573, 573, 1, -163), (574, 574, 1, 10792), (577, 577, 1, 1), (579, 579, 1, -195), (580, 580, 1, 69), (581, 581, 1, 71), (582, 590, 2, 1), (880, 882, 2, 1), (886, 886, 1, 1), (895, 895, 1, 116), (902, 902, 1, 38), (904, 906, 1, 37), (908, 908, 1, 64), (910, 911, 1, 63), (913, 929, 1, 32), (931, 939, 1, 32), (975, 975, 1, 8), (984, 1006, 2, 1), (1012, 1012, 1, -60), (1015, 1015, 1, 1), (1017, 1017, 1, -7), (1018, 1018, 1, 1), (1021, 1023, 1, -130), (1024, 1039, 1, 80), (1040, 1071, 1, 32), (1120, 1152, 2, 1), (1162, 1214, 2, 1), (1216, 1216, 1, 15), (1217, 1229, 2, 1), (1232, 1326, 2, 1), (1329, 1366, 1, 48), (4256, 4293, 1, 7264), (4295, 4295, 1, 7264), (4301, 4301, 1, 7264), (5024, 5103, 1, 38864), (5104, 5109, 1, 8), (7305, 7305, 1, 1), (7312, 7354, 1, -3008), (7357, 7359, 1, -3008), (7680, 7828, 2, 1), (7838, 7838, 1, -7615), (7840, 7934, 2, 1), (7944, 7951, 1, -8), (7960, 7965, 1, -8), (7976, 7983, 1, -8), (7992, 7999, 1, -8), (8008, 8013, 1, -8), (8025, 8031, 2, -8), (8040, 8047, 1, -8), (8072, 8079, 1, -8), (8088, 8095, 1, -8), (8104, 8111, 1, -8), (8120, 8121, 1, -8), (8122, 8123, 1, -74), (8124, 8124, 1, -9), (8136, 8139, 1, -86), (8140, 8140, 1, -9), (8152, 8153, 1, -8), (8154, 8155, 1, -100), (8168, 8169, 1, -8), (8170, 8171, 1, -112), (8172, 8172, 1, -7), (8184, 8185, 1, -128), (8186, 8187, 1, -126), (8188, 8188, 1, -9), (8486, 8486, 1, -7517), (8490, 8490, 1, -8383), (8491, 8491, 1, -8262), (8498, 8498, 1, 28), (8544, 8559, 1, 16), (8579, 8579, 1, 1), (9398, 9423, 1, 26), (11264, 11311, 1, 48), (11360, 11360, 1, 1), (11362, 11362, 1, -10743), (11363, 11363, 1, -3814), (11364, 11364, 1, -10727), (11367, 11371, 2, 1), (11373, 11373, 1, -10780), (11374, 11374, 1, -10749), (11375, 11375, 1, -10783), (11376, 11376, 1, -10782), (11378, 11378, 1, 1), (11381, 11381, 1, 1), (11390, 11391, 1, -10815), (11392, 11490, 2, 1), (11499, 11501, 2, 1), (11506, 11506, 1, 1), (42560, 42604, 2, 1), (42624, 42650, 2, 1), (42786, 42798, 2, 1), (42802, 42862, 2, 1), (42873, 42875, 2, 1), (42877, 42877, 1, -35332), (42878, 42886, 2, 1), (42891, 42891, 1, 1), (42893, 42893, 1, -42280), (42896, 42898, 2, 1), (42902, 42920, 2, 1), (42922, 42922, 1, -42308), (42923, 42923, 1, -42319), (42924, 42924, 1, -42315), (42925, 42925, 1, -42305), (42926, 42926, 1, -42308), (42928, 42928, 1, -42258), (42929, 42929, 1, -42282), (42930, 42930, 1, -42261), (42931, 42931, 1, 928), (42932, 42946, 2, 1), (42948, 42948, 1, -48), (42949, 42949, 1, -42307), (42950, 42950, 1, -35384), (42951, 42953, 2, 1), (42955, 42955, 1, -42343), (42956, 42970, 2, 1), (42972, 42972, 1, -42561), (42997, 42997, 1, 1), (65313, 65338, 1, 32), (66560, 66599, 1, 40), (66736, 66771, 1, 40), (66928, 66938, 1, 39), (66940, 66954, 1, 39), (66956, 66962, 1, 39), (66964, 66965, 1, 39), (68736, 68786, 1, 64), (68944, 68965, 1, 32), (71840, 71871, 1, 32), (93760, 93791, 1, 32), (93856, 93880, 1, 27), (125184, 125217, 1, 34)]
function LowerRun(cp: int, t: seq<(int, int, int, int)>): seq<int> decreases |t|
{ if |t| == 0 then [cp] else if t[0].0 <= cp <= t[0].1 && t[0].2 > 0 && (cp - t[0].0) % t[0].2 == 0 then [cp + t[0].3] else LowerRun(cp, t[1..]) }
function LowerCpT(cp: int, t: seq<(int, int, int, int)>): seq<int>
{ if cp < 65 then [cp] else if cp <= 90 then [cp + 32] else if cp < 192 then [cp] else if cp == 304 then [105, 775] else LowerRun(cp, t) }
function LowerCp(cp: int): seq<int> { LowerCpT(cp, LOWER_RUNS) }
function Utf16(cp: int): seq<int> { if cp < 0x10000 then [cp] else [0xD800 + (cp - 0x10000) / 1024, 0xDC00 + (cp - 0x10000) % 1024] }
// String.prototype.toLowerCase on code units: surrogate pairs are one code point, lone surrogates stay.
function Lower(s: seq<int>): seq<int> { LowerT(s, LOWER_RUNS) }
function LowerT(s: seq<int>, t: seq<(int, int, int, int)>): seq<int> decreases |s|
{
  if |s| == 0 then []
  else if |s| >= 2 && 0xD800 <= s[0] <= 0xDBFF && 0xDC00 <= s[1] <= 0xDFFF then
    var cp := (s[0] - 0xD800) * 1024 + (s[1] - 0xDC00) + 0x10000;
    Flat(LowerCpT(cp, t)) + LowerT(s[2..], t)
  else if 0xD800 <= s[0] <= 0xDFFF then [s[0]] + LowerT(s[1..], t)
  else Flat(LowerCpT(s[0], t)) + LowerT(s[1..], t)
}
function Flat(cps: seq<int>): seq<int> decreases |cps| { if |cps| == 0 then [] else Utf16(cps[0]) + Flat(cps[1..]) }

// The upper case of one code point when it is made only of A-Z (checked against Node for every code point).
function UpAZ(cp: int): Opt<seq<int>>
{
  if 65 <= cp <= 90 then Some([cp]) else if 97 <= cp <= 122 then Some([cp - 32])
  else if cp == 0xDF then Some([83, 83]) else if cp == 0x131 then Some([73]) else if cp == 0x17F then Some([83])
  else if cp == 0xFB00 then Some([70, 70]) else if cp == 0xFB01 then Some([70, 73]) else if cp == 0xFB02 then Some([70, 76])
  else if cp == 0xFB03 then Some([70, 70, 73]) else if cp == 0xFB04 then Some([70, 70, 76]) else if cp == 0xFB05 then Some([83, 84]) else if cp == 0xFB06 then Some([83, 84])
  else None
}
// Length of toUpperCase(s) when it is made only of A-Z, or None.
function UpAZLen(s: seq<int>): Opt<int> decreases |s|
{
  if |s| == 0 then Some(0)
  else if 0xD800 <= s[0] <= 0xDFFF then None
  else match (UpAZ(s[0]), UpAZLen(s[1..])) { case (Some(a), Some(n)) => Some(|a| + n) case _ => None }
}

predicate Contains(s: seq<int>, t: seq<int>) decreases |s| { |t| <= |s| && (s[..|t|] == t || Contains(s[1..], t)) }

// ---------------- JSON access ----------------
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function Field(v: J, k: seq<int>): Opt<J> { if v.JObj? then Get(v.o, k) else None }
function SafeStr(j: Opt<J>): seq<int> { if j.Some? && j.v.JStr? then Trim(j.v.s) else [] }
function SafeArr(j: Opt<J>): seq<J> { if j.Some? && j.v.JArr? then j.v.a else if j.Some? && j.v.JStr? && |j.v.s| > 0 then [j.v] else [] }
function Str(j: J): seq<int> { if j.JStr? then Trim(j.s) else [] }

// ---------------- per-record lint ----------------
datatype Lint = Lint(network: seq<int>, stype: seq<int>, compliant: bool, errors: int, codes: seq<seq<int>>)

function Dups(lines: seq<J>, svs: seq<seq<int>>): seq<seq<int>> decreases |lines|
{ if |lines| == 0 then [] else DupsOne(Lower(Str(lines[0])), svs) + Dups(lines[1..], svs) }
function DupsOne(l: seq<int>, svs: seq<seq<int>>): seq<seq<int>> decreases |svs|
{ if |svs| == 0 then [] else (if Contains(l, Lower(svs[0])) then [U("SILENT_FAIL_DUPLICATION")] else []) + DupsOne(l, svs[1..]) }
function LongLines(lines: seq<J>): seq<seq<int>> decreases |lines|
{ if |lines| == 0 then [] else (if |Str(lines[0])| > 70 then [U("ADR_LINE_TOO_LONG")] else []) + LongLines(lines[1..]) }
function Long3(vs: seq<seq<int>>): seq<seq<int>> decreases |vs| { if |vs| == 0 then [] else (if |vs[0]| >= 3 then [vs[0]] else []) + Long3(vs[1..]) }
function CountErr(codes: seq<seq<int>>): int decreases |codes|
{ if |codes| == 0 then 0 else (if codes[0] in {U("UNSTRUCTURED_ADDRESS"), U("HYBRID_NOT_YET_SUPPORTED")} then 0 else 1) + CountErr(codes[1..]) }

function LintRec(r: J): Lint
{
  var netL := Lower(SafeStr(Field(r, U("network"))));
  var network := if netL == U("fedwire") || netL == U("chips") then netL else U("fedwire");
  var strt := SafeStr(Field(r, U("street_name")));
  var bldg := SafeStr(Field(r, U("building_number")));
  var pst := SafeStr(Field(r, U("post_code")));
  var twn := SafeStr(Field(r, U("town_name")));
  var ctryT := SafeStr(Field(r, U("country")));
  var sub := SafeStr(Field(r, U("country_subdivision")));
  var lines := SafeArr(Field(r, U("address_lines")));
  var hasCtry := UpAZLen(ctryT) == Some(2);
  var sfc := (if |strt| > 0 then 1 else 0) + (if |bldg| > 0 then 1 else 0) + (if |pst| > 0 then 1 else 0) + (if |sub| > 0 then 1 else 0);
  var hasAdr := |lines| > 0;
  var st := if !hasAdr && sfc >= 1 && hasCtry then U("FULLY_STRUCTURED")
    else if |twn| > 0 && hasCtry && |lines| <= 2 then U("HYBRID")
    else if hasAdr && sfc == 0 && |twn| == 0 then U("UNSTRUCTURED")
    else if !hasAdr && !hasCtry && sfc == 0 && |twn| == 0 then U("EMPTY")
    else U("MIXED_INVALID");
  var c1 := if st == U("UNSTRUCTURED") then [U("UNSTRUCTURED_ADDRESS")] else if st == U("MIXED_INVALID") then [U("INVALID_MIX")] else if st == U("EMPTY") then [U("EMPTY_ADDRESS")]
    else if st == U("HYBRID") then [U("HYBRID_NOT_YET_SUPPORTED")] + LongLines(lines) else [];
  var c2 := if hasAdr && (|strt| > 0 || |bldg| > 0 || |twn| > 0 || |pst| > 0) then Dups(lines, Long3([strt, bldg, twn, pst])) else [];
  var c3 := if |ctryT| > 0 && !hasCtry then [U("INVALID_COUNTRY")] else [];
  var codes := c1 + c2 + c3;
  var e := CountErr(codes);
  Lint(network, st, e == 0 && st == U("FULLY_STRUCTURED"), e, codes)
}

// ---------------- CSV ----------------
function SplitNL(s: seq<int>): seq<seq<int>> decreases |s|
{ if |s| == 0 then [[]] else var r := SplitNL(s[1..]); if s[0] == 10 then [[]] + r else [[s[0]] + r[0]] + r[1..] }
function NonBlank(ls: seq<seq<int>>): seq<seq<int>> decreases |ls| { if |ls| == 0 then [] else (if |Trim(ls[0])| > 0 then [ls[0]] else []) + NonBlank(ls[1..]) }
// parseCsvLine: a quote toggles quoting and is dropped; a comma outside quotes ends a field.
function CsvFrom(l: seq<int>, i: nat, inQ: bool, cur: seq<int>, acc: seq<seq<int>>): seq<seq<int>> requires i <= |l| decreases |l| - i
{
  if i == |l| then acc + [cur]
  else if l[i] == 34 then CsvFrom(l, i + 1, !inQ, cur, acc)
  else if l[i] == 44 && !inQ then CsvFrom(l, i + 1, inQ, [], acc + [cur])
  else CsvFrom(l, i + 1, inQ, cur + [l[i]], acc)
}
function StripCR(f: seq<int>): seq<int> { if |f| > 0 && f[|f| - 1] == 13 then f[..|f| - 1] else f }
function CsvLine(l: seq<int>): seq<seq<int>> { var p := CsvFrom(l, 0, false, [], []); seq(|p|, i requires 0 <= i < |p| => StripCR(p[i])) }

const HEADER: seq<seq<int>> := [U("network"), U("street_name"), U("building_number"), U("post_code"), U("town_name"), U("country"), U("country_subdivision"), U("address_lines")]

function SplitBar(s: seq<int>): seq<seq<int>> decreases |s|
{ if |s| == 0 then [[]] else var r := SplitBar(s[1..]); if s[0] == 124 then [[]] + r else [[s[0]] + r[0]] + r[1..] }
function NonEmptyTrimmed(ps: seq<seq<int>>): seq<J> decreases |ps| { if |ps| == 0 then [] else (if |Trim(ps[0])| > 0 then [JStr(Trim(ps[0]))] else []) + NonEmptyTrimmed(ps[1..]) }
// rec[col] = val: replaces the value of an existing key in place, or adds the key at the end.
function SetKey(o: seq<(seq<int>, J)>, k: seq<int>, v: J): seq<(seq<int>, J)> decreases |o|
{ if |o| == 0 then [(k, v)] else if o[0].0 == k then [(k, v)] + o[1..] else [o[0]] + SetKey(o[1..], k, v) }
function BuildRec(cols: seq<seq<int>>, parts: seq<seq<int>>, idx: nat, o: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |cols| - idx
{
  if idx >= |cols| then o
  else
    var val := if idx < |parts| then Trim(parts[idx]) else [];
    var col := cols[idx];
    var o2 := if |val| == 0 then o else if col == U("address_lines") then SetKey(o, col, JArr(NonEmptyTrimmed(SplitBar(val)))) else if col in HEADER then SetKey(o, col, JStr(val)) else o;
    BuildRec(cols, parts, idx + 1, o2)
}
function ParseRows(lines: seq<seq<int>>, i: nat, cols: seq<seq<int>>, recs: seq<J>, errs: seq<int>): (seq<J>, seq<int>) requires i <= |lines| decreases |lines| - i
{
  if i == |lines| then (recs, errs)
  else
    var parts := CsvLine(lines[i]);
    if |parts| == 1 && |Trim(parts[0])| == 0 then ParseRows(lines, i + 1, cols, recs, errs)
    else
      var o := BuildRec(cols, parts, 0, []);
      if |o| == 0 then ParseRows(lines, i + 1, cols, recs, errs + [i + 1]) else ParseRows(lines, i + 1, cols, recs + [JObj(o)], errs)
}
function ParseCsv(content: seq<int>): (seq<J>, seq<int>)
{
  var lines := NonBlank(SplitNL(Trim(content)));
  if |lines| == 0 then ([], [])
  else
    var hp := CsvLine(lines[0]);
    var header := seq(|hp|, i requires 0 <= i < |hp| => Lower(Trim(hp[i])));
    var hasHeader := exists i | 0 <= i < |HEADER| :: HEADER[i] in header;
    ParseRows(lines, if hasHeader then 1 else 0, if hasHeader then header else HEADER, [], [])
}

// ---------------- roll-up ----------------
function PerRecord(recs: seq<J>, i: nat): seq<Rec> decreases |recs| - i
{ if i >= |recs| then [] else var l := LintRec(recs[i]); [Rec(i, l.network, l.stype, l.compliant, l.errors, l.codes)] + PerRecord(recs, i + 1) }
function NonCompliant(rs: seq<Rec>): seq<Rec> decreases |rs| { if |rs| == 0 then [] else (if rs[0].compliant then [] else [rs[0]]) + NonCompliant(rs[1..]) }
predicate Before(a: Rec, b: Rec) { a.errors > b.errors || (a.errors == b.errors && a.index < b.index) }
function Insert(r: Rec, s: seq<Rec>): seq<Rec> decreases |s| { if |s| == 0 then [r] else if Before(r, s[0]) then [r] + s else [s[0]] + Insert(r, s[1..]) }
function Sort(s: seq<Rec>): seq<Rec> decreases |s| { if |s| == 0 then [] else Insert(s[0], Sort(s[1..])) }
function CountIn(cs: seq<seq<int>>, c: seq<int>): int decreases |cs| { if |cs| == 0 then 0 else (if cs[0] == c then 1 else 0) + CountIn(cs[1..], c) }
function CountCode(rs: seq<Rec>, c: seq<int>): int decreases |rs| { if |rs| == 0 then 0 else CountIn(rs[0].codes, c) + CountCode(rs[1..], c) }
const CODES: seq<seq<int>> := [U("ADR_LINE_TOO_LONG"), U("EMPTY_ADDRESS"), U("HYBRID_NOT_YET_SUPPORTED"), U("INVALID_COUNTRY"), U("INVALID_MIX"), U("SILENT_FAIL_DUPLICATION"), U("UNSTRUCTURED_ADDRESS")]
function ByRule(rs: seq<Rec>, cs: seq<seq<int>>): seq<(seq<int>, int)> decreases |cs|
{ if |cs| == 0 then [] else (if CountCode(rs, cs[0]) > 0 then [(cs[0], CountCode(rs, cs[0]))] else []) + ByRule(rs, cs[1..]) }
// +x.toFixed(2) for x >= 0: half up to two places.
function Round2(x: real): real { ((x * 100.0 + 0.5).Floor as real) / 100.0 }
function Min(a: real, b: real): real { if a <= b then a else b }
function CountTrue(rs: seq<Rec>): int decreases |rs| { if |rs| == 0 then 0 else (if rs[0].compliant then 1 else 0) + CountTrue(rs[1..]) }

const TEXTS: seq<seq<int>> := [U("Fedwire accepts unstructured and fully-structured addresses today; hybrid becomes supported with the November 2027 release (FRFS, 2026-08-27); exact date TBA; CHIPS undated (aligned-to-Fedwire cycle, TBC)"), U("sweep_fedwire_addresses batch-sweeps a payment file (CSV or pre-parsed records) through the same rules as lint_fedwire_structured_address (art-349), per record, and rolls the results into a rejection-risk report. For a single-message lint use lint_fedwire_structured_address (art-349) directly."), U("All fields operate on STRUCTURAL address components only. No real party PII enters this kernel -- use synthetic or anonymised payment-file data."), U("FEDWIRE-CHIPS-STRUCTURED-ADDRESS-FRFS-2026-08-27-V2"), U("Federal Reserve Financial Services announcement of 27 August 2026: Fedwire Funds Service November 2026 release rescheduled to the November 2027 release, exact date to be announced (unstructured and fully-structured addresses accepted until then); The Clearing House CHIPS ISO 20022 address rules (aligned to Fedwire; CHIPS cycle undated, TBC)"), U("Federal Reserve Financial Services announcement of 27 August 2026 (Fedwire Funds Service November 2026 release rescheduled to the November 2027 release; unstructured and fully-structured addresses accepted until then, hybrid from the November 2027 release); The Clearing House CHIPS ISO 20022 implementation (aligned to Fedwire address rules; CHIPS cycle undated, TBC)")]
const PERR_MSG: seq<int> := U("No recognised fields on this row.")

function Records(pp: Opt<J>): (seq<J>, seq<int>)
{
  var p := if pp.Some? then pp.v else JNull;
  var fc := Field(p, U("file_content"));
  var content := if fc.Some? && fc.v.JStr? then fc.v.s else [];
  var inl := Field(p, U("records"));
  if inl.Some? && inl.v.JArr? then (inl.v.a, []) else ParseCsv(content)
}

opaque function Assemble(recs: seq<J>, perrs: seq<int>): Out
{
  var per := PerRecord(recs, 0);
  var total := |recs|;
  var cc := CountTrue(per);
  var nc := NonCompliant(per);
  var sorted := Sort(nc);
  var pct := if total > 0 then Round2((cc as real) * 100.0 / (total as real)) else 100.0;
  var pe := if |perrs| < 10 then |perrs| as real else 10.0;
  var risk := if total > 0 then Min(100.0, Round2((100.0 - pct) + pe)) else if |perrs| > 0 then 100.0 else 0.0;
  Out(total, cc, total - cc, pct, ByRule(per, CODES), if |sorted| > 50 then sorted[..50] else sorted, |nc| > 50, perrs, PERR_MSG, risk, TEXTS, recs)
}

function Compute(pp: Opt<J>): Out { Assemble(Records(pp).0, Records(pp).1) }

// ---------------- specification helpers ----------------
predicate SInline(pp: Opt<J>) { match pp case Some(JObj(o)) => (exists k | 0 <= k < |o| :: o[k].0 == U("records")) && FirstRecords(o).JArr? case _ => false }
function FirstRecords(o: seq<(seq<int>, J)>): J decreases |o| { if |o| == 0 then JNull else if o[0].0 == U("records") then o[0].1 else FirstRecords(o[1..]) }
function SRiskBase(pct: real, perrs: int): real { 100.0 - pct + (if perrs < 10 then perrs as real else 10.0) }

// ---------------- lemmas ----------------
lemma CountTrueL(rs: seq<Rec>)
  ensures 0 <= CountTrue(rs) <= |rs| && |NonCompliant(rs)| == |rs| - CountTrue(rs)
  ensures forall r | r in NonCompliant(rs) :: r in rs && !r.compliant
{ if |rs| > 0 { CountTrueL(rs[1..]); } }

lemma NCOrder(per: seq<Rec>, i: nat)
  requires forall k | 0 <= k < |per| :: per[k].index == i + k
  ensures forall a, b | 0 <= a < b < |NonCompliant(per)| :: NonCompliant(per)[a].index < NonCompliant(per)[b].index
  ensures forall x | x in NonCompliant(per) :: i <= x.index
  decreases |per|
{
  if |per| > 0 {
    NCOrder(per[1..], i + 1);
    CountTrueL(per[1..]);
    forall x | x in NonCompliant(per[1..]) ensures i < x.index { }
  }
}

lemma InsertL(r: Rec, s: seq<Rec>)
  ensures multiset(Insert(r, s)) == multiset(s) + multiset{r}
  ensures (forall i, j | 0 <= i < j < |s| :: Before(s[i], s[j])) && (forall x | x in s :: x.index != r.index) ==> forall i, j | 0 <= i < j < |Insert(r, s)| :: Before(Insert(r, s)[i], Insert(r, s)[j])
  decreases |s|
{
  if |s| > 0 && !Before(r, s[0]) {
    InsertL(r, s[1..]);
    assert s == [s[0]] + s[1..];
    if (forall i, j | 0 <= i < j < |s| :: Before(s[i], s[j])) && (forall x | x in s :: x.index != r.index) {
      var t := Insert(r, s[1..]);
      assert forall x | x in t :: x in multiset(s[1..]) + multiset{r} by { forall x | x in t ensures x in multiset(s[1..]) + multiset{r} { assert x in multiset(t); } }
      forall x | x in t ensures Before(s[0], x) {
        assert x in multiset(s[1..]) + multiset{r};
        if x == r { assert r.index != s[0].index; } else { assert x in s[1..]; var k :| 0 <= k < |s[1..]| && s[1..][k] == x; assert s[k + 1] == x; }
      }
    }
  }
}

lemma SortL(s: seq<Rec>)
  requires forall i, j | 0 <= i < j < |s| :: s[i].index != s[j].index
  ensures multiset(Sort(s)) == multiset(s)
  ensures forall i, j | 0 <= i < j < |Sort(s)| :: Before(Sort(s)[i], Sort(s)[j])
  decreases |s|
{
  if |s| > 0 {
    SortL(s[1..]);
    assert s == [s[0]] + s[1..];
    forall x | x in Sort(s[1..]) ensures x.index != s[0].index { assert x in multiset(s[1..]); var k :| 0 <= k < |s[1..]| && s[1..][k] == x; assert s[k + 1] == x; }
    InsertL(s[0], Sort(s[1..]));
  }
}

lemma CountErrL(cs: seq<seq<int>>) ensures 0 <= CountErr(cs) <= |cs| { if |cs| > 0 { CountErrL(cs[1..]); } }

lemma LintL(r: J)
  ensures var l := LintRec(r); (l.network == U("fedwire") || l.network == U("chips")) && (l.compliant <==> l.errors == 0 && l.stype == U("FULLY_STRUCTURED")) && (l.stype != U("FULLY_STRUCTURED") ==> |l.codes| > 0) && 0 <= l.errors <= |l.codes|
{ CountErrL(LintRec(r).codes); }

lemma PerRecordL(recs: seq<J>, i: nat)
  ensures |PerRecord(recs, i)| == if i >= |recs| then 0 else |recs| - i
  ensures forall k | 0 <= k < |PerRecord(recs, i)| :: PerRecord(recs, i)[k].index == i + k
  ensures forall x | x in PerRecord(recs, i) :: i <= x.index < |recs| && LintRec(recs[x.index]) == Lint(x.network, x.stype, x.compliant, x.errors, x.codes)
  ensures forall x | x in PerRecord(recs, i) :: (x.network == U("fedwire") || x.network == U("chips")) && (x.compliant <==> x.errors == 0 && x.stype == U("FULLY_STRUCTURED")) && (x.stype != U("FULLY_STRUCTURED") ==> |x.codes| > 0) && 0 <= x.errors <= |x.codes| && i <= x.index < |recs|
  decreases |recs| - i
{ if i < |recs| { PerRecordL(recs, i + 1); LintL(recs[i]); } }

lemma ByRuleL(rs: seq<Rec>, cs: seq<seq<int>>)
  ensures forall k | 0 <= k < |ByRule(rs, cs)| :: ByRule(rs, cs)[k].0 in cs && ByRule(rs, cs)[k].1 > 0
  decreases |cs|
{ if |cs| > 0 { ByRuleL(rs, cs[1..]); } }

lemma Round2L(x: real)
  ensures var p := Round2(x); (p * 100.0).Floor as real == p * 100.0 && x - 0.005 < p <= x + 0.005
{}

lemma FloorIs(r: real, n: int) requires n as real <= r < n as real + 1.0 ensures r.Floor == n {}
lemma Round2Id(x: real)
  requires (x * 100.0).Floor as real == x * 100.0
  ensures Round2(x) == x
{
  var m := (x * 100.0).Floor;
  FloorIs(x * 100.0 + 0.5, m);
}

lemma GetRecords(o: seq<(seq<int>, J)>)
  ensures Get(o, U("records")) == (if exists k | 0 <= k < |o| :: o[k].0 == U("records") then Some(FirstRecords(o)) else None)
  decreases |o|
{ if |o| > 0 { GetRecords(o[1..]); if o[0].0 != U("records") { assert forall k | 1 <= k < |o| :: o[k] == o[1..][k - 1]; } } }

lemma AssembleCounts(recs: seq<J>, perrs: seq<int>)
  ensures var o := Assemble(recs, perrs); o.ncount == o.total - o.ccount && 0 <= o.ccount <= o.total && o.texts == TEXTS && o.perrMsg == PERR_MSG
  ensures var o := Assemble(recs, perrs); o.total == 0 ==> o.pct == 100.0 && o.risk == (if |o.perrRows| > 0 then 100.0 else 0.0)
{ reveal Assemble(); var per := PerRecord(recs, 0); PerRecordL(recs, 0); CountTrueL(per); }

lemma AssembleRates(recs: seq<J>, perrs: seq<int>)
  ensures var o := Assemble(recs, perrs); o.total > 0 ==> (o.pct * 100.0).Floor as real == o.pct * 100.0 && 100.0 * (o.ccount as real) / (o.total as real) - 0.005 < o.pct <= 100.0 * (o.ccount as real) / (o.total as real) + 0.005
  ensures var o := Assemble(recs, perrs); o.total > 0 ==> o.risk == (if SRiskBase(o.pct, |o.perrRows|) <= 100.0 then SRiskBase(o.pct, |o.perrRows|) else 100.0)
{
  reveal Assemble();
  var per := PerRecord(recs, 0);
  var total := |recs|;
  var cc := CountTrue(per);
  if total > 0 {
    var x := (cc as real) * 100.0 / (total as real);
    Round2L(x);
    var pct := Round2(x);
    var b := SRiskBase(pct, |perrs|);
    var n := (pct * 100.0).Floor;
    var m := 10000 - n + 100 * (if |perrs| < 10 then |perrs| else 10);
    assert b * 100.0 == m as real;
    Round2Id(b);
  }
}

lemma AssembleWorst(recs: seq<J>, perrs: seq<int>)
  ensures var o := Assemble(recs, perrs); (o.truncated <==> o.ncount > 50) && |o.worst| == (if o.ncount > 50 then 50 else o.ncount)
  ensures var o := Assemble(recs, perrs); forall i, j | 0 <= i < j < |o.worst| :: o.worst[i].errors > o.worst[j].errors || (o.worst[i].errors == o.worst[j].errors && o.worst[i].index < o.worst[j].index)
  ensures var o := Assemble(recs, perrs); forall r | r in o.worst :: !r.compliant && 0 <= r.index < o.total && |r.codes| > 0 && 0 <= r.errors <= |r.codes| && (r.network == U("fedwire") || r.network == U("chips")) && (r.errors == 0 ==> r.stype != U("FULLY_STRUCTURED"))
  ensures var o := Assemble(recs, perrs); forall i | 0 <= i < |o.byRule| :: o.byRule[i].0 in CODES && o.byRule[i].1 > 0
{
  reveal Assemble();
  var per := PerRecord(recs, 0);
  PerRecordL(recs, 0);
  CountTrueL(per);
  var nc := NonCompliant(per);
  NCOrder(per, 0);
  SortL(nc);
  var sorted := Sort(nc);
  forall x | x in sorted ensures x in nc { assert x in multiset(nc); }
  ByRuleL(per, CODES);
}

lemma AssembleL(recs: seq<J>, perrs: seq<int>)
  ensures var o := Assemble(recs, perrs); o.ncount == o.total - o.ccount && 0 <= o.ccount <= o.total && o.texts == TEXTS && o.perrMsg == PERR_MSG
  ensures var o := Assemble(recs, perrs); o.total == 0 ==> o.pct == 100.0 && o.risk == (if |o.perrRows| > 0 then 100.0 else 0.0)
  ensures var o := Assemble(recs, perrs); o.total > 0 ==> (o.pct * 100.0).Floor as real == o.pct * 100.0 && 100.0 * (o.ccount as real) / (o.total as real) - 0.005 < o.pct <= 100.0 * (o.ccount as real) / (o.total as real) + 0.005
  ensures var o := Assemble(recs, perrs); o.total > 0 ==> o.risk == (if SRiskBase(o.pct, |o.perrRows|) <= 100.0 then SRiskBase(o.pct, |o.perrRows|) else 100.0)
  ensures var o := Assemble(recs, perrs); (o.truncated <==> o.ncount > 50) && |o.worst| == (if o.ncount > 50 then 50 else o.ncount)
  ensures var o := Assemble(recs, perrs); forall i, j | 0 <= i < j < |o.worst| :: o.worst[i].errors > o.worst[j].errors || (o.worst[i].errors == o.worst[j].errors && o.worst[i].index < o.worst[j].index)
  ensures var o := Assemble(recs, perrs); forall r | r in o.worst :: !r.compliant && 0 <= r.index < o.total && |r.codes| > 0 && 0 <= r.errors <= |r.codes| && (r.network == U("fedwire") || r.network == U("chips")) && (r.errors == 0 ==> r.stype != U("FULLY_STRUCTURED"))
  ensures var o := Assemble(recs, perrs); forall i | 0 <= i < |o.byRule| :: o.byRule[i].0 in CODES && o.byRule[i].1 > 0
{ AssembleCounts(recs, perrs); AssembleRates(recs, perrs); AssembleWorst(recs, perrs); }

lemma Props(pp: Opt<J>)
  ensures var o := Compute(pp); o.ncount == o.total - o.ccount && 0 <= o.ccount <= o.total && o.texts == TEXTS && o.perrMsg == PERR_MSG
  ensures var o := Compute(pp); o.total == 0 ==> o.pct == 100.0 && o.risk == (if |o.perrRows| > 0 then 100.0 else 0.0)
  ensures var o := Compute(pp); o.total > 0 ==> (o.pct * 100.0).Floor as real == o.pct * 100.0 && 100.0 * (o.ccount as real) / (o.total as real) - 0.005 < o.pct <= 100.0 * (o.ccount as real) / (o.total as real) + 0.005
  ensures var o := Compute(pp); o.total > 0 ==> o.risk == (if SRiskBase(o.pct, |o.perrRows|) <= 100.0 then SRiskBase(o.pct, |o.perrRows|) else 100.0)
  ensures var o := Compute(pp); (o.truncated <==> o.ncount > 50) && |o.worst| == (if o.ncount > 50 then 50 else o.ncount)
  ensures var o := Compute(pp); forall i, j | 0 <= i < j < |o.worst| :: o.worst[i].errors > o.worst[j].errors || (o.worst[i].errors == o.worst[j].errors && o.worst[i].index < o.worst[j].index)
  ensures var o := Compute(pp); forall r | r in o.worst :: !r.compliant && 0 <= r.index < o.total && |r.codes| > 0 && 0 <= r.errors <= |r.codes| && (r.network == U("fedwire") || r.network == U("chips")) && (r.errors == 0 ==> r.stype != U("FULLY_STRUCTURED"))
  ensures var o := Compute(pp); forall i | 0 <= i < |o.byRule| :: o.byRule[i].0 in CODES && o.byRule[i].1 > 0
  ensures var o := Compute(pp); SInline(pp) ==> o.perrRows == [] && o.recs == FirstRecords(pp.v.o).a
{
  var r := Records(pp);
  AssembleL(r.0, r.1);
  if pp.Some? && pp.v.JObj? { GetRecords(pp.v.o); reveal Assemble(); }
}

// ---------------- per-record specification ----------------
function Net(x: J): seq<int> { SafeStr(Field(x, U("network"))) }
function Street(x: J): seq<int> { SafeStr(Field(x, U("street_name"))) }
function Bldg(x: J): seq<int> { SafeStr(Field(x, U("building_number"))) }
function Post(x: J): seq<int> { SafeStr(Field(x, U("post_code"))) }
function Town(x: J): seq<int> { SafeStr(Field(x, U("town_name"))) }
function Sub(x: J): seq<int> { SafeStr(Field(x, U("country_subdivision"))) }
function Ctry(x: J): seq<int> { SafeStr(Field(x, U("country"))) }
function Lines(x: J): seq<J> { SafeArr(Field(x, U("address_lines"))) }
predicate AsciiCC(s: seq<int>) { |s| == 2 && forall i | 0 <= i < 2 :: 65 <= s[i] <= 90 || 97 <= s[i] <= 122 }

lemma CountInCat(a: seq<seq<int>>, b: seq<seq<int>>, c: seq<int>)
  ensures CountIn(a + b, c) == CountIn(a, c) + CountIn(b, c)
  decreases |a|
{ if |a| > 0 { assert (a + b)[0] == a[0]; assert (a + b)[1..] == a[1..] + b; CountInCat(a[1..], b, c); } else { assert a + b == b; } }
lemma CountInNone(a: seq<seq<int>>, c: seq<int>)
  requires forall y | y in a :: y != c
  ensures CountIn(a, c) == 0
  decreases |a|
{ if |a| > 0 { assert a[0] in a; assert forall y | y in a[1..] :: y in a; CountInNone(a[1..], c); } }
lemma CountInLe(a: seq<seq<int>>, c: seq<int>)
  ensures 0 <= CountIn(a, c) <= |a|
  decreases |a|
{ if |a| > 0 { CountInLe(a[1..], c); } }
lemma CountErrSplit(a: seq<seq<int>>)
  ensures CountErr(a) + CountIn(a, U("UNSTRUCTURED_ADDRESS")) + CountIn(a, U("HYBRID_NOT_YET_SUPPORTED")) == |a|
  decreases |a|
{ if |a| > 0 { CountErrSplit(a[1..]); assert U("UNSTRUCTURED_ADDRESS") != U("HYBRID_NOT_YET_SUPPORTED") by { assert U("UNSTRUCTURED_ADDRESS")[0] != U("HYBRID_NOT_YET_SUPPORTED")[0]; } } }
lemma LongLinesL(ls: seq<J>)
  ensures forall c | c in LongLines(ls) :: c == U("ADR_LINE_TOO_LONG")
  ensures CountIn(LongLines(ls), U("ADR_LINE_TOO_LONG")) == |ls| <==> forall i | 0 <= i < |ls| :: |Str(ls[i])| > 70
  ensures CountIn(LongLines(ls), U("ADR_LINE_TOO_LONG")) == 0 <==> forall i | 0 <= i < |ls| :: |Str(ls[i])| <= 70
  ensures CountIn(LongLines(ls), U("ADR_LINE_TOO_LONG")) <= |ls|
  decreases |ls|
{
  if |ls| > 0 {
    LongLinesL(ls[1..]); assert forall i | 1 <= i < |ls| :: ls[i] == ls[1..][i - 1];
    var h: seq<seq<int>> := if |Str(ls[0])| > 70 then [U("ADR_LINE_TOO_LONG")] else [];
    assert LongLines(ls) == h + LongLines(ls[1..]);
    CountInCat(h, LongLines(ls[1..]), U("ADR_LINE_TOO_LONG")); CountInLe(LongLines(ls[1..]), U("ADR_LINE_TOO_LONG"));
  }
}
lemma DupsOneL(l: seq<int>, svs: seq<seq<int>>)
  ensures forall c | c in DupsOne(l, svs) :: c == U("SILENT_FAIL_DUPLICATION")
  ensures |DupsOne(l, svs)| <= |svs|
  ensures (exists k | 0 <= k < |svs| :: Contains(l, Lower(svs[k]))) ==> |DupsOne(l, svs)| > 0
  decreases |svs|
{ if |svs| > 0 { DupsOneL(l, svs[1..]); if !Contains(l, Lower(svs[0])) { assert forall k | 1 <= k < |svs| :: svs[k] == svs[1..][k - 1]; } } }
lemma DupsL(ls: seq<J>, svs: seq<seq<int>>)
  requires |svs| <= 4
  ensures forall c | c in Dups(ls, svs) :: c == U("SILENT_FAIL_DUPLICATION")
  ensures |Dups(ls, svs)| <= 4 * |ls|
  ensures (exists i, k | 0 <= i < |ls| && 0 <= k < |svs| :: Contains(Lower(Str(ls[i])), Lower(svs[k]))) ==> |Dups(ls, svs)| > 0
  decreases |ls|
{
  if |ls| > 0 {
    DupsL(ls[1..], svs); DupsOneL(Lower(Str(ls[0])), svs);
    if exists i, k | 0 <= i < |ls| && 0 <= k < |svs| :: Contains(Lower(Str(ls[i])), Lower(svs[k])) {
      var i, k :| 0 <= i < |ls| && 0 <= k < |svs| && Contains(Lower(Str(ls[i])), Lower(svs[k]));
      if i > 0 { assert ls[1..][i - 1] == ls[i]; }
    }
  }
}
lemma ContainsSelf(s: seq<int>) ensures Contains(s, s) { assert s[..|s|] == s; }
lemma Long3L(vs: seq<seq<int>>, v: seq<int>)
  ensures |Long3(vs)| <= |vs|
  ensures v in vs && |v| >= 3 ==> v in Long3(vs)
  decreases |vs|
{ if |vs| > 0 { Long3L(vs[1..], v); } }
lemma DigitNoCC(s: seq<int>)
  requires exists i | 0 <= i < |s| :: 48 <= s[i] <= 57
  ensures UpAZLen(s) == None
  decreases |s|
{ if !(48 <= s[0] <= 57) { var i :| 0 <= i < |s| && 48 <= s[i] <= 57; assert s[1..][i - 1] == s[i]; DigitNoCC(s[1..]); } }
lemma AsciiCCL(s: seq<int>) requires AsciiCC(s) ensures UpAZLen(s) == Some(2) { assert UpAZ(s[0]).Some? && |UpAZ(s[0]).v| == 1; assert UpAZ(s[1]).Some? && |UpAZ(s[1]).v| == 1; assert s[1..][0] == s[1] && s[1..][1..] == []; assert UpAZLen(s[1..]) == Some(1); }
lemma LowerAscii()
  ensures Lower([]) == [] && Lower(U("CHIPS")) == U("chips")
{
  assert U("CHIPS") == [67, 72, 73, 80, 83] && U("chips") == [99, 104, 105, 112, 115];
  var s := [67, 72, 73, 80, 83]; var t := LOWER_RUNS;
  assert Flat([115]) == [115] && Flat([112]) == [112] && Flat([105]) == [105] && Flat([104]) == [104] && Flat([99]) == [99];
  assert LowerT(s[4..], t) == [115] by { assert LowerT(s[4..], t) == Flat(LowerCpT(83, t)) + LowerT([], t); }
  assert LowerT(s[3..], t) == [112, 115] by { assert LowerT(s[3..], t) == Flat(LowerCpT(80, t)) + LowerT(s[4..], t); }
  assert LowerT(s[2..], t) == [105, 112, 115] by { assert LowerT(s[2..], t) == Flat(LowerCpT(73, t)) + LowerT(s[3..], t); }
  assert LowerT(s[1..], t) == [104, 105, 112, 115] by { assert LowerT(s[1..], t) == Flat(LowerCpT(72, t)) + LowerT(s[2..], t); }
  assert LowerT(s, t) == [99, 104, 105, 112, 115] by { assert LowerT(s, t) == Flat(LowerCpT(67, t)) + LowerT(s[1..], t); }
}

lemma LintQ(x: J, r: Rec)
  requires LintRec(x) == Lint(r.network, r.stype, r.compliant, r.errors, r.codes)
  ensures (Net(x) == [] ==> r.network == U("fedwire")) && (Net(x) == U("CHIPS") ==> r.network == U("chips"))
  ensures r.stype in {U("FULLY_STRUCTURED"), U("HYBRID"), U("UNSTRUCTURED"), U("EMPTY"), U("MIXED_INVALID")} && (r.stype == U("FULLY_STRUCTURED") ==> r.codes == [])
  ensures r.stype != U("FULLY_STRUCTURED") ==> |r.codes| > 0 && r.codes[0] == (if r.stype == U("UNSTRUCTURED") then U("UNSTRUCTURED_ADDRESS") else if r.stype == U("MIXED_INVALID") then U("INVALID_MIX") else if r.stype == U("EMPTY") then U("EMPTY_ADDRESS") else U("HYBRID_NOT_YET_SUPPORTED"))
  ensures 0 <= r.errors && r.errors + CountIn(r.codes, U("UNSTRUCTURED_ADDRESS")) + CountIn(r.codes, U("HYBRID_NOT_YET_SUPPORTED")) == |r.codes|
  ensures forall c | c in r.codes :: c in CODES
  ensures r.stype == U("UNSTRUCTURED") <==> |Lines(x)| > 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == []
  ensures |Lines(x)| == 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == [] && Ctry(x) == [] ==> r.codes == [U("EMPTY_ADDRESS")]
  ensures r.stype == U("HYBRID") ==> Town(x) != [] && |Lines(x)| <= 2 && Ctry(x) != []
  ensures Town(x) != [] && AsciiCC(Ctry(x)) && |Lines(x)| <= 2 && (|Lines(x)| > 0 || (Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [])) ==> r.stype == U("HYBRID")
  ensures |Lines(x)| > 2 && (Town(x) != [] || Street(x) != [] || Bldg(x) != [] || Post(x) != [] || Sub(x) != []) ==> r.stype == U("MIXED_INVALID")
  ensures r.stype != U("HYBRID") ==> U("ADR_LINE_TOO_LONG") !in r.codes
  ensures r.stype == U("HYBRID") ==> (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == |Lines(x)| <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| > 70) && (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == 0 <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| <= 70)
  ensures CountIn(r.codes, U("SILENT_FAIL_DUPLICATION")) <= 4 * |Lines(x)|
  ensures (exists i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| >= 3 && Str(Lines(x)[i]) in [Street(x), Bldg(x), Town(x), Post(x)]) ==> U("SILENT_FAIL_DUPLICATION") in r.codes
  ensures (Ctry(x) == [] || AsciiCC(Ctry(x))) ==> U("INVALID_COUNTRY") !in r.codes
  ensures (exists i | 0 <= i < |Ctry(x)| :: 48 <= Ctry(x)[i] <= 57) ==> U("INVALID_COUNTRY") in r.codes
{
  var l := LintRec(x);
  LowerAscii();
  var lines := Lines(x);
  var svs := Long3([Street(x), Bldg(x), Town(x), Post(x)]);
  Long3L([Street(x), Bldg(x), Town(x), Post(x)], []);
  LongLinesL(lines); DupsL(lines, svs);
  var hasCtry := UpAZLen(Ctry(x)) == Some(2);
  if AsciiCC(Ctry(x)) { AsciiCCL(Ctry(x)); }
  if exists i | 0 <= i < |Ctry(x)| :: 48 <= Ctry(x)[i] <= 57 { DigitNoCC(Ctry(x)); }
  var c1 := if l.stype == U("UNSTRUCTURED") then [U("UNSTRUCTURED_ADDRESS")] else if l.stype == U("MIXED_INVALID") then [U("INVALID_MIX")] else if l.stype == U("EMPTY") then [U("EMPTY_ADDRESS")]
    else if l.stype == U("HYBRID") then [U("HYBRID_NOT_YET_SUPPORTED")] + LongLines(lines) else [];
  var c2 := if |lines| > 0 && (|Street(x)| > 0 || |Bldg(x)| > 0 || |Town(x)| > 0 || |Post(x)| > 0) then Dups(lines, svs) else [];
  var c3 := if |Ctry(x)| > 0 && !hasCtry then [U("INVALID_COUNTRY")] else [];
  assert l.codes == c1 + c2 + c3;
  CountErrSplit(l.codes); CountErrL(l.codes);
  var A := U("ADR_LINE_TOO_LONG"); var S := U("SILENT_FAIL_DUPLICATION");
  assert A != S && A != U("HYBRID_NOT_YET_SUPPORTED") && A != U("INVALID_COUNTRY") && S != U("INVALID_COUNTRY") && S != U("UNSTRUCTURED_ADDRESS") && S != U("INVALID_MIX") && S != U("EMPTY_ADDRESS") && S != U("HYBRID_NOT_YET_SUPPORTED") && A != U("UNSTRUCTURED_ADDRESS") && A != U("INVALID_MIX") && A != U("EMPTY_ADDRESS") by {
    assert A[0] == 65 && S[0] == 83 && U("HYBRID_NOT_YET_SUPPORTED")[0] == 72 && U("INVALID_COUNTRY")[0] == 73 && U("UNSTRUCTURED_ADDRESS")[0] == 85 && U("INVALID_MIX")[0] == 73 && U("EMPTY_ADDRESS")[0] == 69;
  }
  CountInCat(c1, c2, S); CountInCat(c1 + c2, c3, S); CountInNone(c1, S); CountInNone(c3, S); CountInLe(c2, S);
  CountInCat(c1, c2, A); CountInCat(c1 + c2, c3, A); CountInNone(c2, A); CountInNone(c3, A);
  if l.stype == U("HYBRID") { CountInCat([U("HYBRID_NOT_YET_SUPPORTED")], LongLines(lines), A); }
  if exists i | 0 <= i < |lines| :: |Str(lines[i])| >= 3 && Str(lines[i]) in [Street(x), Bldg(x), Town(x), Post(x)] {
    var i :| 0 <= i < |lines| && |Str(lines[i])| >= 3 && Str(lines[i]) in [Street(x), Bldg(x), Town(x), Post(x)];
    var v := Str(lines[i]);
    Long3L([Street(x), Bldg(x), Town(x), Post(x)], v);
    var k :| 0 <= k < |svs| && svs[k] == v;
    ContainsSelf(Lower(v));
    assert |c2| > 0;
    assert c2[0] in c2;
  }
}

lemma Lift(pp: Opt<J>)
  ensures var o := Compute(pp); o.recs == Records(pp).0 && o.total == |o.recs| && forall r | r in o.worst :: 0 <= r.index < |o.recs| && LintRec(o.recs[r.index]) == Lint(r.network, r.stype, r.compliant, r.errors, r.codes)
{
  var recs := Records(pp).0;
  reveal Assemble();
  var per := PerRecord(recs, 0);
  PerRecordL(recs, 0);
  var nc := NonCompliant(per);
  CountTrueL(per);
  NCOrder(per, 0);
  SortL(nc);
  forall x | x in Sort(nc) ensures x in per { assert x in multiset(nc); assert x in nc; }
}

lemma WorstQ(o: Out)
  requires forall r | r in o.worst :: 0 <= r.index < |o.recs| && LintRec(o.recs[r.index]) == Lint(r.network, r.stype, r.compliant, r.errors, r.codes)
  requires forall r | r in o.worst :: !r.compliant
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (Net(x) == [] ==> r.network == U("fedwire")) && (Net(x) == U("CHIPS") ==> r.network == U("chips"))
  ensures forall r | r in o.worst :: r.stype in {U("HYBRID"), U("UNSTRUCTURED"), U("EMPTY"), U("MIXED_INVALID")}
  ensures forall r | r in o.worst :: |r.codes| > 0 && r.codes[0] == (if r.stype == U("UNSTRUCTURED") then U("UNSTRUCTURED_ADDRESS") else if r.stype == U("MIXED_INVALID") then U("INVALID_MIX") else if r.stype == U("EMPTY") then U("EMPTY_ADDRESS") else U("HYBRID_NOT_YET_SUPPORTED"))
  ensures forall r | r in o.worst :: 0 <= r.errors && r.errors + CountIn(r.codes, U("UNSTRUCTURED_ADDRESS")) + CountIn(r.codes, U("HYBRID_NOT_YET_SUPPORTED")) == |r.codes|
  ensures forall r | r in o.worst :: forall c | c in r.codes :: c in CODES
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("UNSTRUCTURED") <==> |Lines(x)| > 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == []
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; |Lines(x)| == 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == [] && Ctry(x) == [] ==> r.codes == [U("EMPTY_ADDRESS")]
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("HYBRID") ==> Town(x) != [] && |Lines(x)| <= 2 && Ctry(x) != []
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; Town(x) != [] && AsciiCC(Ctry(x)) && |Lines(x)| <= 2 && (|Lines(x)| > 0 || (Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [])) ==> r.stype == U("HYBRID")
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; |Lines(x)| > 2 && (Town(x) != [] || Street(x) != [] || Bldg(x) != [] || Post(x) != [] || Sub(x) != []) ==> r.stype == U("MIXED_INVALID")
  ensures forall r | r in o.worst :: r.stype != U("HYBRID") ==> U("ADR_LINE_TOO_LONG") !in r.codes
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("HYBRID") ==> (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == |Lines(x)| <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| > 70) && (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == 0 <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| <= 70)
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; CountIn(r.codes, U("SILENT_FAIL_DUPLICATION")) <= 4 * |Lines(x)|
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (exists i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| >= 3 && Str(Lines(x)[i]) in [Street(x), Bldg(x), Town(x), Post(x)]) ==> U("SILENT_FAIL_DUPLICATION") in r.codes
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (Ctry(x) == [] || AsciiCC(Ctry(x))) ==> U("INVALID_COUNTRY") !in r.codes
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (exists i | 0 <= i < |Ctry(x)| :: 48 <= Ctry(x)[i] <= 57) ==> U("INVALID_COUNTRY") in r.codes
{
  forall r | r in o.worst ensures var x := o.recs[r.index]; (Net(x) == [] ==> r.network == U("fedwire")) && (Net(x) == U("CHIPS") ==> r.network == U("chips")) { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures r.stype in {U("HYBRID"), U("UNSTRUCTURED"), U("EMPTY"), U("MIXED_INVALID")} { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures |r.codes| > 0 && r.codes[0] == (if r.stype == U("UNSTRUCTURED") then U("UNSTRUCTURED_ADDRESS") else if r.stype == U("MIXED_INVALID") then U("INVALID_MIX") else if r.stype == U("EMPTY") then U("EMPTY_ADDRESS") else U("HYBRID_NOT_YET_SUPPORTED")) { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures 0 <= r.errors && r.errors + CountIn(r.codes, U("UNSTRUCTURED_ADDRESS")) + CountIn(r.codes, U("HYBRID_NOT_YET_SUPPORTED")) == |r.codes| { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures forall c | c in r.codes :: c in CODES { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; r.stype == U("UNSTRUCTURED") <==> |Lines(x)| > 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == [] { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; |Lines(x)| == 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == [] && Ctry(x) == [] ==> r.codes == [U("EMPTY_ADDRESS")] { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; r.stype == U("HYBRID") ==> Town(x) != [] && |Lines(x)| <= 2 && Ctry(x) != [] { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; Town(x) != [] && AsciiCC(Ctry(x)) && |Lines(x)| <= 2 && (|Lines(x)| > 0 || (Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [])) ==> r.stype == U("HYBRID") { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; |Lines(x)| > 2 && (Town(x) != [] || Street(x) != [] || Bldg(x) != [] || Post(x) != [] || Sub(x) != []) ==> r.stype == U("MIXED_INVALID") { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures r.stype != U("HYBRID") ==> U("ADR_LINE_TOO_LONG") !in r.codes { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; r.stype == U("HYBRID") ==> (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == |Lines(x)| <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| > 70) && (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == 0 <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| <= 70) { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; CountIn(r.codes, U("SILENT_FAIL_DUPLICATION")) <= 4 * |Lines(x)| { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; (exists i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| >= 3 && Str(Lines(x)[i]) in [Street(x), Bldg(x), Town(x), Post(x)]) ==> U("SILENT_FAIL_DUPLICATION") in r.codes { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; (Ctry(x) == [] || AsciiCC(Ctry(x))) ==> U("INVALID_COUNTRY") !in r.codes { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
  forall r | r in o.worst ensures var x := o.recs[r.index]; (exists i | 0 <= i < |Ctry(x)| :: 48 <= Ctry(x)[i] <= 57) ==> U("INVALID_COUNTRY") in r.codes { LintQ(o.recs[r.index], r); LintL(o.recs[r.index]); }
}

// ---------------- by_rule specification ----------------
function SType(x: J): seq<int>
{
  var sfc := (if |Street(x)| > 0 then 1 else 0) + (if |Bldg(x)| > 0 then 1 else 0) + (if |Post(x)| > 0 then 1 else 0) + (if |Sub(x)| > 0 then 1 else 0);
  var cc := UpAZLen(Ctry(x)) == Some(2);
  if |Lines(x)| == 0 && sfc >= 1 && cc then U("FULLY_STRUCTURED")
  else if |Town(x)| > 0 && cc && |Lines(x)| <= 2 then U("HYBRID")
  else if |Lines(x)| > 0 && sfc == 0 && |Town(x)| == 0 then U("UNSTRUCTURED")
  else if |Lines(x)| == 0 && !cc && sfc == 0 && |Town(x)| == 0 then U("EMPTY")
  else U("MIXED_INVALID")
}
// Number of address lines longer than 70 units after trimming.
function NLong(ls: seq<J>): int decreases |ls| { if |ls| == 0 then 0 else (if |Str(ls[0])| > 70 then 1 else 0) + NLong(ls[1..]) }
// Number of values of 3 or more units whose lower case is inside the lower-cased line.
function NDupLine(l: seq<int>, vs: seq<seq<int>>): int decreases |vs| { if |vs| == 0 then 0 else (if |vs[0]| >= 3 && Contains(l, Lower(vs[0])) then 1 else 0) + NDupLine(l, vs[1..]) }
function NDup(ls: seq<J>, vs: seq<seq<int>>): int decreases |ls| { if |ls| == 0 then 0 else NDupLine(Lower(Str(ls[0])), vs) + NDup(ls[1..], vs) }
// How many times one record carries code c.
function SCodeCount(x: J, c: seq<int>): int
{
  var st := SType(x);
  if c == U("ADR_LINE_TOO_LONG") then (if st == U("HYBRID") then NLong(Lines(x)) else 0)
  else if c == U("EMPTY_ADDRESS") then (if st == U("EMPTY") then 1 else 0)
  else if c == U("HYBRID_NOT_YET_SUPPORTED") then (if st == U("HYBRID") then 1 else 0)
  else if c == U("INVALID_COUNTRY") then (if |Ctry(x)| > 0 && UpAZLen(Ctry(x)) != Some(2) then 1 else 0)
  else if c == U("INVALID_MIX") then (if st == U("MIXED_INVALID") then 1 else 0)
  else if c == U("SILENT_FAIL_DUPLICATION") then NDup(Lines(x), [Street(x), Bldg(x), Town(x), Post(x)])
  else if c == U("UNSTRUCTURED_ADDRESS") then (if st == U("UNSTRUCTURED") then 1 else 0)
  else 0
}
function SCount(recs: seq<J>, c: seq<int>): int decreases |recs| { if |recs| == 0 then 0 else SCodeCount(recs[0], c) + SCount(recs[1..], c) }
function Positive(s: seq<(seq<int>, int)>): seq<(seq<int>, int)> decreases |s| { if |s| == 0 then [] else (if s[0].1 > 0 then [s[0]] else []) + Positive(s[1..]) }

lemma CodeLens()
  ensures |U("ADR_LINE_TOO_LONG")| == 17 && |U("EMPTY_ADDRESS")| == 13 && |U("HYBRID_NOT_YET_SUPPORTED")| == 24 && |U("INVALID_COUNTRY")| == 15 && |U("INVALID_MIX")| == 11 && |U("SILENT_FAIL_DUPLICATION")| == 23 && |U("UNSTRUCTURED_ADDRESS")| == 20
  ensures |U("FULLY_STRUCTURED")| == 16 && |U("HYBRID")| == 6 && |U("UNSTRUCTURED")| == 12 && |U("EMPTY")| == 5 && |U("MIXED_INVALID")| == 13
{}
lemma CountInAll(a: seq<seq<int>>, d: seq<int>, c: seq<int>)
  requires forall y | y in a :: y == d
  ensures CountIn(a, c) == if c == d then |a| else 0
  decreases |a|
{ if |a| > 0 { assert a[0] in a; assert forall y | y in a[1..] :: y in a; CountInAll(a[1..], d, c); } }
lemma NLongL(ls: seq<J>) ensures |LongLines(ls)| == NLong(ls) decreases |ls| { if |ls| > 0 { NLongL(ls[1..]); } }
lemma DupsOneCat(l: seq<int>, a: seq<seq<int>>, b: seq<seq<int>>)
  ensures |DupsOne(l, a + b)| == |DupsOne(l, a)| + |DupsOne(l, b)|
  decreases |a|
{ if |a| > 0 { assert (a + b)[0] == a[0]; assert (a + b)[1..] == a[1..] + b; DupsOneCat(l, a[1..], b); } else { assert a + b == b; } }
lemma NDupLineL(l: seq<int>, vs: seq<seq<int>>)
  ensures |DupsOne(l, Long3(vs))| == NDupLine(l, vs)
  decreases |vs|
{
  if |vs| > 0 {
    NDupLineL(l, vs[1..]);
    var h: seq<seq<int>> := if |vs[0]| >= 3 then [vs[0]] else [];
    assert Long3(vs) == h + Long3(vs[1..]);
    DupsOneCat(l, h, Long3(vs[1..]));
    if |vs[0]| >= 3 { assert DupsOne(l, h) == (if Contains(l, Lower(vs[0])) then [U("SILENT_FAIL_DUPLICATION")] else []) + DupsOne(l, h[1..]); assert h[1..] == []; }
  }
}
lemma NDupL(ls: seq<J>, vs: seq<seq<int>>)
  ensures |Dups(ls, Long3(vs))| == NDup(ls, vs)
  decreases |ls|
{ if |ls| > 0 { NDupL(ls[1..], vs); NDupLineL(Lower(Str(ls[0])), vs); } }
lemma NDupLineZero(l: seq<int>, vs: seq<seq<int>>)
  requires forall j | 0 <= j < |vs| :: |vs[j]| < 3
  ensures NDupLine(l, vs) == 0
  decreases |vs|
{ if |vs| > 0 { assert forall j | 0 <= j < |vs[1..]| :: vs[1..][j] == vs[j + 1]; NDupLineZero(l, vs[1..]); } }
lemma NDupZero(ls: seq<J>, vs: seq<seq<int>>)
  requires forall j | 0 <= j < |vs| :: |vs[j]| < 3
  ensures NDup(ls, vs) == 0
  decreases |ls|
{ if |ls| > 0 { NDupLineZero(Lower(Str(ls[0])), vs); NDupZero(ls[1..], vs); } }

lemma LintCount(x: J, c: seq<int>)
  requires c in CODES
  ensures CountIn(LintRec(x).codes, c) == SCodeCount(x, c)
{
  CodeLens();
  var l := LintRec(x);
  var lines := Lines(x);
  var V := [Street(x), Bldg(x), Town(x), Post(x)];
  var svs := Long3(V);
  Long3L(V, []);
  LongLinesL(lines); DupsL(lines, svs); NLongL(lines); NDupL(lines, V);
  var hasCtry := UpAZLen(Ctry(x)) == Some(2);
  assert l.stype == SType(x);
  var c1 := if l.stype == U("UNSTRUCTURED") then [U("UNSTRUCTURED_ADDRESS")] else if l.stype == U("MIXED_INVALID") then [U("INVALID_MIX")] else if l.stype == U("EMPTY") then [U("EMPTY_ADDRESS")]
    else if l.stype == U("HYBRID") then [U("HYBRID_NOT_YET_SUPPORTED")] + LongLines(lines) else [];
  var guard := |lines| > 0 && (|Street(x)| > 0 || |Bldg(x)| > 0 || |Town(x)| > 0 || |Post(x)| > 0);
  var c2 := if guard then Dups(lines, svs) else [];
  var c3 := if |Ctry(x)| > 0 && !hasCtry then [U("INVALID_COUNTRY")] else [];
  assert l.codes == c1 + c2 + c3;
  CountInCat(c1, c2, c); CountInCat(c1 + c2, c3, c);
  CountInAll(c2, U("SILENT_FAIL_DUPLICATION"), c);
  if !guard {
    if |lines| > 0 { NDupZero(lines, V); }
  }
  if l.stype == U("HYBRID") {
    CountInCat([U("HYBRID_NOT_YET_SUPPORTED")], LongLines(lines), c);
    CountInAll(LongLines(lines), U("ADR_LINE_TOO_LONG"), c);
  }
}
lemma PerRecordCount(recs: seq<J>, i: nat, c: seq<int>)
  requires i <= |recs| && c in CODES
  ensures CountCode(PerRecord(recs, i), c) == SCount(recs[i..], c)
  decreases |recs| - i
{
  if i < |recs| {
    PerRecordCount(recs, i + 1, c); LintCount(recs[i], c);
    assert recs[i..][1..] == recs[i + 1..];
  }
}
lemma ByRuleEq(per: seq<Rec>, recs: seq<J>, cs: seq<seq<int>>, s: seq<(seq<int>, int)>)
  requires forall c | c in cs :: CountCode(per, c) == SCount(recs, c)
  requires |s| == |cs| && forall k | 0 <= k < |cs| :: s[k] == (cs[k], SCount(recs, cs[k]))
  ensures ByRule(per, cs) == Positive(s)
  decreases |cs|
{
  if |cs| > 0 {
    assert forall c | c in cs[1..] :: c in cs;
    ByRuleEq(per, recs, cs[1..], s[1..]);
  }
}
lemma ByRuleSpec(pp: Opt<J>, o: Out)
  requires o == Compute(pp)
  ensures o.byRule == Positive(seq(|CODES|, k requires 0 <= k < |CODES| => (CODES[k], SCount(o.recs, CODES[k]))))
{
  var recs := Records(pp).0;
  reveal Assemble();
  var per := PerRecord(recs, 0);
  forall c | c in CODES ensures CountCode(per, c) == SCount(recs, c) { PerRecordCount(recs, 0, c); assert recs[0..] == recs; }
  assert o.recs == recs && o.byRule == ByRule(per, CODES);
  var s := seq(|CODES|, k requires 0 <= k < |CODES| => (CODES[k], SCount(o.recs, CODES[k])));
  ByRuleEq(per, recs, CODES, s);
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.ncount == o.total - o.ccount
  ensures 0 <= o.ccount <= o.total
  ensures o.texts == TEXTS && o.perrMsg == PERR_MSG
  ensures o.total == 0 ==> o.pct == 100.0 && o.risk == (if |o.perrRows| > 0 then 100.0 else 0.0)
  ensures o.total > 0 ==> (o.pct * 100.0).Floor as real == o.pct * 100.0 && 100.0 * (o.ccount as real) / (o.total as real) - 0.005 < o.pct <= 100.0 * (o.ccount as real) / (o.total as real) + 0.005
  ensures o.total > 0 ==> o.risk == (if SRiskBase(o.pct, |o.perrRows|) <= 100.0 then SRiskBase(o.pct, |o.perrRows|) else 100.0)
  ensures o.truncated <==> o.ncount > 50
  ensures |o.worst| == (if o.ncount > 50 then 50 else o.ncount)
  ensures forall i, j | 0 <= i < j < |o.worst| :: o.worst[i].errors > o.worst[j].errors || (o.worst[i].errors == o.worst[j].errors && o.worst[i].index < o.worst[j].index)
  ensures o.total == |o.recs|
  ensures forall r | r in o.worst :: !r.compliant && 0 <= r.index < o.total
  ensures forall r | r in o.worst :: r.network == U("fedwire") || r.network == U("chips")
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (Net(x) == [] ==> r.network == U("fedwire")) && (Net(x) == U("CHIPS") ==> r.network == U("chips"))
  ensures forall r | r in o.worst :: r.stype in {U("HYBRID"), U("UNSTRUCTURED"), U("EMPTY"), U("MIXED_INVALID")}
  ensures forall r | r in o.worst :: |r.codes| > 0 && r.codes[0] == (if r.stype == U("UNSTRUCTURED") then U("UNSTRUCTURED_ADDRESS") else if r.stype == U("MIXED_INVALID") then U("INVALID_MIX") else if r.stype == U("EMPTY") then U("EMPTY_ADDRESS") else U("HYBRID_NOT_YET_SUPPORTED"))
  ensures forall r | r in o.worst :: 0 <= r.errors && r.errors + CountIn(r.codes, U("UNSTRUCTURED_ADDRESS")) + CountIn(r.codes, U("HYBRID_NOT_YET_SUPPORTED")) == |r.codes|
  ensures forall r | r in o.worst :: forall c | c in r.codes :: c in CODES
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("UNSTRUCTURED") <==> |Lines(x)| > 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == []
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; |Lines(x)| == 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == [] && Ctry(x) == [] ==> r.codes == [U("EMPTY_ADDRESS")]
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("HYBRID") ==> Town(x) != [] && |Lines(x)| <= 2 && Ctry(x) != []
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; Town(x) != [] && AsciiCC(Ctry(x)) && |Lines(x)| <= 2 && (|Lines(x)| > 0 || (Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [])) ==> r.stype == U("HYBRID")
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; |Lines(x)| > 2 && (Town(x) != [] || Street(x) != [] || Bldg(x) != [] || Post(x) != [] || Sub(x) != []) ==> r.stype == U("MIXED_INVALID")
  ensures forall r | r in o.worst :: r.stype != U("HYBRID") ==> U("ADR_LINE_TOO_LONG") !in r.codes
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("HYBRID") ==> (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == |Lines(x)| <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| > 70) && (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == 0 <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| <= 70)
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; CountIn(r.codes, U("SILENT_FAIL_DUPLICATION")) <= 4 * |Lines(x)|
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (exists i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| >= 3 && Str(Lines(x)[i]) in [Street(x), Bldg(x), Town(x), Post(x)]) ==> U("SILENT_FAIL_DUPLICATION") in r.codes
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (Ctry(x) == [] || AsciiCC(Ctry(x))) ==> U("INVALID_COUNTRY") !in r.codes
  ensures forall r | r in o.worst :: var x := o.recs[r.index]; (exists i | 0 <= i < |Ctry(x)| :: 48 <= Ctry(x)[i] <= 57) ==> U("INVALID_COUNTRY") in r.codes
  ensures o.byRule == Positive(seq(|CODES|, k requires 0 <= k < |CODES| => (CODES[k], SCount(o.recs, CODES[k]))))
  ensures SInline(pp) ==> o.perrRows == [] && o.recs == FirstRecords(pp.v.o).a
{
  o := Compute(pp);
  Props(pp);
  Lift(pp);
  WorstQ(o);
  ByRuleSpec(pp, o);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{
  var o := TwinCompute(pp);
  assert o.ncount == o.total - o.ccount;
  assert 0 <= o.ccount <= o.total;
  assert o.texts == TEXTS && o.perrMsg == PERR_MSG;
  assert o.total == 0 ==> o.pct == 100.0 && o.risk == (if |o.perrRows| > 0 then 100.0 else 0.0);
  assert o.total > 0 ==> (o.pct * 100.0).Floor as real == o.pct * 100.0 && 100.0 * (o.ccount as real) / (o.total as real) - 0.005 < o.pct <= 100.0 * (o.ccount as real) / (o.total as real) + 0.005;
  assert o.total > 0 ==> o.risk == (if SRiskBase(o.pct, |o.perrRows|) <= 100.0 then SRiskBase(o.pct, |o.perrRows|) else 100.0);
  assert o.truncated <==> o.ncount > 50;
  assert |o.worst| == (if o.ncount > 50 then 50 else o.ncount);
  assert forall i, j | 0 <= i < j < |o.worst| :: o.worst[i].errors > o.worst[j].errors || (o.worst[i].errors == o.worst[j].errors && o.worst[i].index < o.worst[j].index);
  assert o.total == |o.recs|;
  assert forall r | r in o.worst :: !r.compliant && 0 <= r.index < o.total;
  assert forall r | r in o.worst :: r.network == U("fedwire") || r.network == U("chips");
  assert forall r | r in o.worst :: var x := o.recs[r.index]; (Net(x) == [] ==> r.network == U("fedwire")) && (Net(x) == U("CHIPS") ==> r.network == U("chips"));
  assert forall r | r in o.worst :: r.stype in {U("HYBRID"), U("UNSTRUCTURED"), U("EMPTY"), U("MIXED_INVALID")};
  assert forall r | r in o.worst :: |r.codes| > 0 && r.codes[0] == (if r.stype == U("UNSTRUCTURED") then U("UNSTRUCTURED_ADDRESS") else if r.stype == U("MIXED_INVALID") then U("INVALID_MIX") else if r.stype == U("EMPTY") then U("EMPTY_ADDRESS") else U("HYBRID_NOT_YET_SUPPORTED"));
  assert forall r | r in o.worst :: 0 <= r.errors && r.errors + CountIn(r.codes, U("UNSTRUCTURED_ADDRESS")) + CountIn(r.codes, U("HYBRID_NOT_YET_SUPPORTED")) == |r.codes|;
  assert forall r | r in o.worst :: forall c | c in r.codes :: c in CODES;
  assert forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("UNSTRUCTURED") <==> |Lines(x)| > 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == [];
  assert forall r | r in o.worst :: var x := o.recs[r.index]; |Lines(x)| == 0 && Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [] && Town(x) == [] && Ctry(x) == [] ==> r.codes == [U("EMPTY_ADDRESS")];
  assert forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("HYBRID") ==> Town(x) != [] && |Lines(x)| <= 2 && Ctry(x) != [];
  assert forall r | r in o.worst :: var x := o.recs[r.index]; Town(x) != [] && AsciiCC(Ctry(x)) && |Lines(x)| <= 2 && (|Lines(x)| > 0 || (Street(x) == [] && Bldg(x) == [] && Post(x) == [] && Sub(x) == [])) ==> r.stype == U("HYBRID");
  assert forall r | r in o.worst :: var x := o.recs[r.index]; |Lines(x)| > 2 && (Town(x) != [] || Street(x) != [] || Bldg(x) != [] || Post(x) != [] || Sub(x) != []) ==> r.stype == U("MIXED_INVALID");
  assert forall r | r in o.worst :: r.stype != U("HYBRID") ==> U("ADR_LINE_TOO_LONG") !in r.codes;
  assert forall r | r in o.worst :: var x := o.recs[r.index]; r.stype == U("HYBRID") ==> (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == |Lines(x)| <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| > 70) && (CountIn(r.codes, U("ADR_LINE_TOO_LONG")) == 0 <==> forall i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| <= 70);
  assert forall r | r in o.worst :: var x := o.recs[r.index]; CountIn(r.codes, U("SILENT_FAIL_DUPLICATION")) <= 4 * |Lines(x)|;
  assert forall r | r in o.worst :: var x := o.recs[r.index]; (exists i | 0 <= i < |Lines(x)| :: |Str(Lines(x)[i])| >= 3 && Str(Lines(x)[i]) in [Street(x), Bldg(x), Town(x), Post(x)]) ==> U("SILENT_FAIL_DUPLICATION") in r.codes;
  assert forall r | r in o.worst :: var x := o.recs[r.index]; (Ctry(x) == [] || AsciiCC(Ctry(x))) ==> U("INVALID_COUNTRY") !in r.codes;
  assert forall r | r in o.worst :: var x := o.recs[r.index]; (exists i | 0 <= i < |Ctry(x)| :: 48 <= Ctry(x)[i] <= 57) ==> U("INVALID_COUNTRY") in r.codes;
  assert o.byRule == Positive(seq(|CODES|, k requires 0 <= k < |CODES| => (CODES[k], SCount(o.recs, CODES[k]))));
  assert SInline(pp) ==> o.perrRows == [] && o.recs == FirstRecords(pp.v.o).a;
}

// ---------------- witness lemmas ----------------
// toFixed(2) rounds a tie up: 1 of 32 compliant is 3.13 percent; 1 of 3 is 33.33.
lemma WitnessRounding()
  ensures Round2(100.0 / 32.0) == 3.13 && Round2(100.0 / 3.0) == 33.33
{ FloorIs(100.0 / 32.0 * 100.0 + 0.5, 313); FloorIs(100.0 / 3.0 * 100.0 + 0.5, 3333); }

// One empty record: EMPTY_ADDRESS, nothing compliant, risk 100; no records and no parse errors: risk 0.
lemma WitnessEmpty()
  ensures var o := Assemble([JObj([])], []); o.ccount == 0 && o.risk == 100.0 && |o.worst| == 1 && o.worst[0].codes == [U("EMPTY_ADDRESS")] && o.byRule == [(U("EMPTY_ADDRESS"), 1)]
  ensures var o := Assemble([], []); o.total == 0 && o.risk == 0.0 && o.pct == 100.0
{
  reveal Assemble();
  var l := LintRec(JObj([]));
  assert UpAZLen([]) == Some(0);
  assert Lower([]) == [] && Trim([]) == [] by { assert TrimL([]) == [] && TrimR([]) == []; }
  assert U("EMPTY") == [69, 77, 80, 84, 89] && U("FULLY_STRUCTURED")[0] == 70 && U("HYBRID")[0] == 72 && U("UNSTRUCTURED")[0] == 85;
  assert U("EMPTY_ADDRESS")[0] == 69 && U("UNSTRUCTURED_ADDRESS")[0] == 85 && U("HYBRID_NOT_YET_SUPPORTED")[0] == 72;
  assert CountErr([U("EMPTY_ADDRESS")]) == 1;
  assert l.stype == U("EMPTY") && l.codes == [U("EMPTY_ADDRESS")] && l.errors == 1 && !l.compliant;
  var per := PerRecord([JObj([])], 0);
  assert per == [Rec(0, l.network, l.stype, l.compliant, l.errors, l.codes)];
  assert CountTrue(per) == 0;
  assert NonCompliant(per) == per;
  assert Sort(per) == per;
  FloorIs(100.0 * 100.0 + 0.5, 10000);
  assert CountIn([U("EMPTY_ADDRESS")], U("EMPTY_ADDRESS")) == 1;
  assert CountCode(per, U("EMPTY_ADDRESS")) == 1;
  forall c | c in CODES && c != U("EMPTY_ADDRESS") ensures CountCode(per, c) == 0 { assert CountIn([U("EMPTY_ADDRESS")], c) == 0; }
  assert ByRule(per, CODES[6..]) == [];
  assert ByRule(per, CODES[1..]) == [(U("EMPTY_ADDRESS"), 1)] + ByRule(per, CODES[2..]);
}
