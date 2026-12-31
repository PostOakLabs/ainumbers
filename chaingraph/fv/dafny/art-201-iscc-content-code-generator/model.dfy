// Model of compute() in art-201-iscc-content-code-generator (ISCC Instance, Data, Meta and composite codes).
// The hashes are parameters: B3 is BLAKE3-256 (bytes to 32 bytes) and X32 is xxHash32 with seed 0 (bytes to a 32-bit number).
// Lower is JavaScript's String.prototype.toLowerCase, also a parameter. Text is a sequence of UTF-16 code units.

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(j: J)
datatype Meta = NoMeta | Meta(code: seq<int>, hash: seq<int>)
datatype Res = Throws | Ok(instance_code: seq<int>, data_code: seq<int>, datahash: seq<int>, input_bytes: int, meta: Meta, iscc_code: seq<int>, conformance_pass: bool, flags: seq<seq<int>>)

// typeof pp.x === 'string' ? pp.x : '' (pp || {} first; anything that is not an object has no such member).
function Find(ps: seq<(seq<int>, J)>, k: seq<int>): seq<int> decreases |ps| {
  if |ps| == 0 then []
  else if ps[0].0 == k then (if ps[0].1.JStr? then ps[0].1.s else [])
  else Find(ps[1..], k)
}
opaque function Str(pp: Opt, k: seq<int>): seq<int> { if pp.Some? && pp.j.JObj? then Find(pp.j.o, k) else [] }

// _utf8Bytes, code unit by code unit (a high surrogate takes the next unit as its low half; at the end that unit is NaN).
opaque function Utf8(s: seq<int>): seq<int> decreases |s| {
  if |s| == 0 then []
  else
    var c := s[0];
    if c < 128 then [c] + Utf8(s[1..])
    else if c < 2048 then [192 + c / 64, 128 + c % 64] + Utf8(s[1..])
    else if 55296 <= c <= 56319 then
      (if |s| == 1 then [240, 128, 128, 128]
       else var cp := 65536 + (c - 55296) * 1024 + (s[1] - 56320);
         [240 + cp / 262144, 128 + cp / 4096 % 64, 128 + cp / 64 % 64, 128 + cp % 64] + Utf8(s[2..]))
    else [224 + c / 4096, 128 + c / 64 % 64, 128 + c % 64] + Utf8(s[1..])
} by method {
  // The same bytes, written into an array in one pass (the compiled twin runs this).
  reveal Utf8();
  var a := new int[4 * |s|];
  var n, i := 0, 0;
  while i < |s|
    invariant 0 <= i <= |s| && 0 <= n <= 4 * i
    invariant Utf8(s) == a[..n] + Utf8(s[i..])
    decreases |s| - i
  {
    ghost var pre := a[..n];
    var c := s[i];
    assert s[i..][1..] == s[i + 1..];
    if c < 128 {
      a[n] := c; assert a[..n + 1] == pre + [c]; n, i := n + 1, i + 1;
    } else if c < 2048 {
      a[n], a[n + 1] := 192 + c / 64, 128 + c % 64; assert a[..n + 2] == pre + [192 + c / 64, 128 + c % 64]; n, i := n + 2, i + 1;
    } else if 55296 <= c <= 56319 {
      if i + 1 == |s| {
        a[n], a[n + 1], a[n + 2], a[n + 3] := 240, 128, 128, 128; assert a[..n + 4] == pre + [240, 128, 128, 128]; n, i := n + 4, i + 1;
        assert Utf8(s[i..]) == [];
      } else {
        var cp := 65536 + (c - 55296) * 1024 + (s[i + 1] - 56320);
        assert s[i..][2..] == s[i + 2..];
        a[n], a[n + 1], a[n + 2], a[n + 3] := 240 + cp / 262144, 128 + cp / 4096 % 64, 128 + cp / 64 % 64, 128 + cp % 64;
        assert a[..n + 4] == pre + [240 + cp / 262144, 128 + cp / 4096 % 64, 128 + cp / 64 % 64, 128 + cp % 64]; n, i := n + 4, i + 2;
      }
    } else {
      a[n], a[n + 1], a[n + 2] := 224 + c / 4096, 128 + c / 64 % 64, 128 + c % 64; assert a[..n + 3] == pre + [224 + c / 4096, 128 + c / 64 % 64, 128 + c % 64]; n, i := n + 3, i + 1;
    }
  }
  assert s[i..] == [];
  return a[..n];
}

const GEAR: seq<int> := [1553318008,574654857,759734804,310648967,1393527547,1195718329,694400241,1154184075,1319583805,1298164590,122602963,989043992,1918895050,933636724,1369634190,1963341198,1565176104,1296753019,1105746212,1191982839,1195494369,29065008,1635524067,722221599,1355059059,564669751,1620421856,1100048288,1018120624,1087284781,1723604070,1415454125,737834957,1854265892,1605418437,1697446953,973791659,674750707,1669838606,320299026,1130545851,1725494449,939321396,748475270,554975894,1651665064,1695413559,671470969,992078781,1935142196,1062778243,1901125066,1935811166,1644847216,744420649,2068980838,1988851904,1263854878,1979320293,111370182,817303588,478553825,694867320,685227566,345022554,2095989693,1770739427,165413158,1322704750,46251975,710520147,700507188,2104251000,1350123687,1593227923,1756802846,1179873910,1629210470,358373501,807118919,751426983,172199468,174707988,1951167187,1328704411,2129871494,1242495143,1793093310,1721521010,306195915,1609230749,1992815783,1790818204,234528824,551692332,1930351755,110996527,378457918,638641695,743517326,368806918,1583529078,1767199029,182158924,1114175764,882553770,552467890,1366456705,934589400,1574008098,1798094820,1548210079,821697741,601807702,332526858,1693310695,136360183,1189114632,506273277,397438002,620771032,676183860,1747529440,909035644,142389739,1991534368,272707803,1905681287,1210958911,596176677,1380009185,1153270606,1150188963,1067903737,1020928348,978324723,962376754,1368724127,1133797255,1367747748,1458212849,537933020,1295159285,2104731913,1647629177,1691336604,922114202,170715530,1608833393,62657989,1140989235,381784875,928003604,449509021,1057208185,1239816707,525522922,476962140,102897870,132620570,419788154,2095057491,1240747817,1271689397,973007445,1380110056,1021668229,12064370,1186917580,1017163094,597085928,2018803520,1795688603,1722115921,2015264326,506263638,1002517905,1229603330,1376031959,763839898,1970623926,1109937345,524780807,1976131071,905940439,1313298413,772929676,1578848328,1108240025,577439381,1293318580,1512203375,371003697,308046041,320070446,1252546340,568098497,1341794814,1922466690,480833267,1060838440,969079660,1836468543,2049091118,2023431210,383830867,2112679659,231203270,1551220541,1377927987,275637462,2110145570,1700335604,738389040,1688841319,1506456297,1243730675,258043479,599084776,41093802,792486733,1897397356,28077829,1520357900,361516586,1119263216,209458355,45979201,363681532,477245280,2107748241,601938891,244572459,1689418013,1141711990,1485744349,1181066840,1950794776,410494836,1445347454,2137242950,852679640,1014566730,1999335993,1871390758,1736439305,231222289,603972436,783045542,370384393,184356284,709706295,1453549767,591603172,768512391,854125182]
const MI: int := 256
const MA: int := 8192
const CS: int := 640
const P32: int := 4294967296

// cdc_offset: the length of the next chunk of the size remaining bytes at d.
function CutLoop(g: seq<int>, d: seq<int>, i: nat, stop: nat, pat: int, mask: int): (int, int, bool) requires stop <= |d| && |g| == 256 && mask > 0 decreases stop - i {
  if i >= stop then (i, pat, false)
  else
    var p := (pat / 2 + g[d[i] % 256]) % P32;
    if p % mask == 0 then (i + 1, p, true) else CutLoop(g, d, i + 1, stop, p, mask)
}
function Cut(d: seq<int>): int {
  var size := |d|;
  var i := if MI < size then MI else size;
  var b1 := if CS < size then CS else size;
  var b2 := if MA < size then MA else size;
  var g := GEAR;
  var r1 := CutLoop(g, d, i, b1, 0, 2048);
  if r1.2 then r1.0 else (var r2 := CutLoop(g, d, if r1.0 > i then r1.0 else i, b2, r1.1, 512); r2.0)
}
function Chunks(d: seq<int>): (r: seq<seq<int>>) ensures |d| > 0 ==> |r| > 0 decreases |d| {
  if |d| == 0 then [] else (var c := Cut(d); if 0 < c <= |d| then [d[..c]] + Chunks(d[c..]) else [d])
} by method {
  // The same chunks, cut one after another in a loop (the compiled twin runs this).
  var acc: seq<seq<int>> := [];
  var pos := 0;
  while pos < |d|
    invariant 0 <= pos <= |d| && Chunks(d) == acc + Chunks(d[pos..])
    decreases |d| - pos
  {
    var rest := d[pos..];
    var c := Cut(rest);
    if 0 < c <= |rest| { assert rest[c..] == d[pos + c..]; acc, pos := acc + [rest[..c]], pos + c; }
    else { acc, pos := acc + [rest], |d|; assert Chunks(d[pos..]) == []; }
  }
  assert Chunks(d[pos..]) == [];
  return acc;
}
opaque function Features(cs: seq<seq<int>>, X32: seq<int> -> int): (r: seq<int>) ensures |r| == |cs| { seq(|cs|, i requires 0 <= i < |cs| => X32(cs[i]) % P32) }

const MPA: seq<int> := [853146490016488653,1849332765672628665,1131688930666554379,1936485333668353377,890837126813020267,1988249303247129861,1408894512544874755,2140251716176616185,1755124413189049421,1355916793659431597,546586563822844083,497603761441203021,2000709902557454173,1057597903350092207,1576204252850880253,2078784234495706739,1022616668454863635,2150082342606334489,712341150087765807,1511757510246096559,1525853819909660573,1263771796138990131,1215963627200985263,590069150281426443,130824646248385081,962725325544728503,1702561325943522847,296074222435072629,490211158716051523,1255327197241792767,699458998727907367,32930168991409845,1985097843455124585,362027841570125531,1903252144040897835,900391845076405289,547470123601853551,1689373724032359119,845594231933442371,400331968021206285,174967108345233429,876513700861085019,505848386844809885,1920468508342256199,1292611725303815789,963317239501343903,1730880032297268007,284614929850059717,1185026248283273081,2167288823816985197,1214905315086686483,1555253098157439857,1048013650291539723,1238618594841147605,1213502582686547311,286300733803129311,1250358511639043529,407534797452854371,960869149538623787,1722699901467253087,1325704236119824319,196979859428570839,1669408735473259699,781336617016068757]
const MPB: seq<int> := [1089606993368836715,726972438868274737,66204585613901025,1078410179646709132,1343470117098523467,698653121981343911,1248486536592473639,1447963007834012793,1034598851883537815,1474008409379745934,793773480906057541,980501101461882479,963941556313537655,233651787311327325,243905121737149907,570269452476776142,297633284648631084,1516796967247398557,1494795672066692649,1728741177365151059,1029197538967983408,1660732464170610344,1399769594446678069,506465470557005705,1279720146829545181,860096419955634036,411519685280832908,69539191273403207,1960489729088056217,605092075716397684,1017496016211653149,1304834535101321372,949013511180032347,1142776242221098779,576980004709031232,1071272177143100544,1494527341093835499,1073290814142727850,1285904200674942617,1277176606329477335,343788427301735585,2100915269685487331,1227711252031557450,18593166391963377,2101884148332688233,191808277534686888,2170124912729392024,918430470748151293,1831024560113812361,1951365515851067694,744352348473654499,1921518311887826722,2020165648600700886,1764930142256726985,1903893374912839788,1449378957774802122,1435825328374066345,833197549717762813,2238991044337210799,748955638857938366,1834583747494146901,222012292803592982,901238460725547841,1501611130776083278]
const M64: int := 18446744073709551616
const MP: int := 2305843009213693951
function Perm(a: int, b: int, f: int): int { (a * f + b) % M64 % MP % P32 }
function MinOf(a: int, b: int, fs: seq<int>): int requires |fs| > 0 decreases |fs| {
  if |fs| == 1 then Perm(a, b, fs[0]) else (var m := MinOf(a, b, fs[1..]); var v := Perm(a, b, fs[0]); if v <= m then v else m)
}
function Pow2(n: nat): nat { if n == 0 then 1 else 2 * Pow2(n - 1) }
// minhash_compress with 4 low bits: bit b = (mh[b % 64] >> (b / 64)) & 1, packed most significant bit first.
opaque function MinhashDigest(fs: seq<int>): seq<int> requires |fs| > 0 {
  var A, B := MPA, MPB;
  var mh := seq(64, k requires 0 <= k < 64 => MinOf(A[k], B[k], fs));
  seq(32, j requires 0 <= j < 32 => Byte(seq(8, q requires 0 <= q < 8 => var b := 8 * j + q; mh[b % 64] / (if b < 64 then 1 else if b < 128 then 2 else if b < 192 then 4 else 8) % 2)))
}
function Byte(bits: seq<int>): int requires |bits| == 8 { bits[0] * 128 + bits[1] * 64 + bits[2] * 32 + bits[3] * 16 + bits[4] * 8 + bits[5] * 4 + bits[6] * 2 + bits[7] }

const B32: seq<int> := U("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
// encodeBase32: 5 bits per letter, the last letter padded with zero bits.
// 2^(7 - i): the weight of bit i of a byte, most significant first.
function PB(i: int): int { if i == 0 then 128 else if i == 1 then 64 else if i == 2 then 32 else if i == 3 then 16 else if i == 4 then 8 else if i == 5 then 4 else if i == 6 then 2 else 1 }
function Bit(bs: seq<int>, k: nat): int requires k < 8 * |bs| { bs[k / 8] % 256 / PB(k % 8) % 2 }
opaque function Base32(bs: seq<int>): seq<int> {
  var n := (8 * |bs| + 4) / 5;
  var a := B32;
  seq(n, i requires 0 <= i < n => a[(if 5 * i < 8 * |bs| then 16 * Bit(bs, 5 * i) else 0) + (if 5 * i + 1 < 8 * |bs| then 8 * Bit(bs, 5 * i + 1) else 0)
    + (if 5 * i + 2 < 8 * |bs| then 4 * Bit(bs, 5 * i + 2) else 0) + (if 5 * i + 3 < 8 * |bs| then 2 * Bit(bs, 5 * i + 3) else 0) + (if 5 * i + 4 < 8 * |bs| then Bit(bs, 5 * i + 4) else 0)])
}
function HexByte(b: int): seq<int> { var h := U("0123456789abcdef"); [h[b % 256 / 16], h[b % 16]] }
opaque function Hex(bs: seq<int>): seq<int> decreases |bs| { if |bs| == 0 then [] else HexByte(bs[0]) + Hex(bs[1..]) }
opaque function First8(d: seq<int>): seq<int> { seq(8, i requires 0 <= i < 8 => if i < |d| then d[i] % 256 else 0) }

function Hdr(a: int, b: int, c: int, d: int): seq<int> { [a * 16 + b, c * 16 + d] }
function Concat(xs: seq<seq<int>>): seq<int> decreases |xs| { if |xs| == 0 then [] else xs[0] + Concat(xs[1..]) }
function Join(xs: seq<seq<int>>, sep: seq<int>): seq<int> decreases |xs| {
  if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + sep + Join(xs[1..], sep)
}

// The content path: _utf8Bytes, then the Instance-Code (BLAKE3) and the Data-Code (CDC chunks, xxHash32 features, minhash).
opaque function ChunksOf(bytes: seq<int>): (r: seq<seq<int>>) ensures |r| > 0 { if |bytes| == 0 then [[]] else Chunks(bytes) }
opaque function DataDigest(bytes: seq<int>, X32: seq<int> -> int): seq<int> {
  var fs := Features(ChunksOf(bytes), X32);
  if |fs| > 0 then MinhashDigest(fs) else []
}
function InstCode(bytes: seq<int>, B3: seq<int> -> seq<int>): seq<int> { U("ISCC:") + Base32(Hdr(4, 0, 0, 1) + First8(B3(bytes))) }
function DataCode(bytes: seq<int>, X32: seq<int> -> int): seq<int> { U("ISCC:") + Base32(Hdr(3, 0, 0, 1) + First8(DataDigest(bytes, X32))) }
function MultiHash(bytes: seq<int>, B3: seq<int> -> seq<int>): seq<int> { Hex([30, 32] + B3(bytes)) }

// for (const ch of s): a high surrogate followed by a low one is one character; any other unit is one character.
function CharLen(s: seq<int>): int requires |s| > 0 {
  if 55296 <= s[0] <= 56319 && |s| > 1 && 56320 <= s[1] <= 57343 then 2 else 1
}
function Chars(s: seq<int>): seq<seq<int>> decreases |s| {
  if |s| == 0 then [] else var n := CharLen(s); [s[..n]] + Chars(s[n..])
}
function CP(ch: seq<int>): int { if |ch| == 2 then 65536 + (ch[0] - 55296) * 1024 + (ch[1] - 56320) else if |ch| == 1 then ch[0] else 0 }

predicate IsCtrl(cp: int) { cp < 32 || 127 <= cp <= 159 }
predicate PySpace(cp: int) {
  cp in {9, 10, 11, 12, 13, 32, 28, 29, 30, 31, 133, 160, 8239, 8287, 12288, 8232, 8233} || 8192 <= cp <= 8202
}
predicate IsMark(cp: int) { 768 <= cp <= 879 }
predicate IsPunct(ch: seq<int>) { |ch| == 1 && ch[0] in U("!\"#%&'()*+,-./:;<=>?@[\\]^_`{|}~") }
// JavaScript's \s and trim(): WhiteSpace and LineTerminator.
predicate JsWS(u: int) {
  u in {9, 10, 11, 12, 13, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279} || 8192 <= u <= 8202
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && JsWS(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && JsWS(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

// text_clean: drop control characters except the newline set, split into lines, keep at most one blank line in a row, join, trim.
function KeepChars(cs: seq<seq<int>>): seq<seq<int>> decreases |cs| {
  if |cs| == 0 then []
  else if !IsCtrl(CP(cs[0])) || (|cs[0]| == 1 && cs[0][0] in {10, 11, 12, 13, 133, 8232, 8233}) then [cs[0]] + KeepChars(cs[1..])
  else KeepChars(cs[1..])
}
function SplitLines(s: seq<int>, cur: seq<int>): seq<seq<int>> decreases |s| {
  if |s| == 0 then [cur]
  else if s[0] == 13 && |s| > 1 && s[1] == 10 then [cur] + SplitLines(s[2..], [])
  else if s[0] in {10, 11, 12, 13, 28, 29, 30, 133, 8232, 8233} then [cur] + SplitLines(s[1..], [])
  else SplitLines(s[1..], cur + [s[0]])
}
predicate WSOnly(line: seq<int>) { var cs := Chars(line); forall i :: 0 <= i < |cs| ==> PySpace(CP(cs[i])) }
function CleanLines(ls: seq<seq<int>>, nl: int): seq<seq<int>> decreases |ls| {
  if |ls| == 0 then []
  else if WSOnly(ls[0]) then (if nl < 1 then [[]] + CleanLines(ls[1..], nl + 1) else CleanLines(ls[1..], nl))
  else [ls[0]] + CleanLines(ls[1..], 0)
}
function Clean(t: seq<int>): seq<int> { Trim(Trim(Join(CleanLines(SplitLines(Concat(KeepChars(Chars(t))), []), 0), [10]))) }
// text_remove_newlines: split(/\s+/), drop empty parts, join with one space.
function Words(s: seq<int>, cur: seq<int>): seq<seq<int>> decreases |s| {
  if |s| == 0 then (if |cur| > 0 then [cur] else [])
  else if JsWS(s[0]) then (if |cur| > 0 then [cur] else []) + Words(s[1..], [])
  else Words(s[1..], cur + [s[0]])
}
function RemoveNl(s: seq<int>): seq<int> { Join(Words(s, []), [32]) }
// _decodeUtf8 (a byte read past the end counts as 0, as undefined & 0x3f does).
function At(b: seq<int>, i: int): int { if 0 <= i < |b| then b[i] % 256 else 0 }
function Dec(b: seq<int>): seq<int> decreases |b| {
  if |b| == 0 then []
  else
    var x := b[0] % 256;
    if x < 128 then [x] + Dec(b[1..])
    else if x / 32 == 6 then [x % 32 * 64 + At(b, 1) % 64] + Dec(b[if |b| < 2 then |b| else 2..])
    else if x / 16 == 14 then [x % 16 * 4096 + At(b, 1) % 64 * 64 + At(b, 2) % 64] + Dec(b[if |b| < 3 then |b| else 3..])
    else
      var cp := x % 8 * 262144 + At(b, 1) % 64 * 4096 + At(b, 2) % 64 * 64 + At(b, 3) % 64 - 65536;
      [(55296 + cp / 1024) % 65536, 56320 + cp % 1024] + Dec(b[if |b| < 4 then |b| else 4..])
}
// text_trim: cut the UTF-8 bytes to nb, step back to the start of a character, decode, trim.
function Back(b: seq<int>, i: int): int decreases i { if 0 < i < |b| && b[i] % 256 / 64 == 2 then Back(b, i - 1) else i }
function TextTrim(t: seq<int>, nb: int): seq<int> {
  var b := Utf8(t);
  if |b| <= nb then Trim(Trim(t)) else var i := Back(b, nb); Trim(Trim(Dec(b[..if 0 <= i <= |b| then i else 0])))
}
// text_collapse: lower case, then drop spaces, control characters, combining marks and ASCII punctuation.
function KeepCollapse(cs: seq<seq<int>>): seq<seq<int>> decreases |cs| {
  if |cs| == 0 then []
  else var p := CP(cs[0]);
    if PySpace(p) || IsCtrl(p) || IsMark(p) || IsPunct(cs[0]) then KeepCollapse(cs[1..]) else [cs[0]] + KeepCollapse(cs[1..])
}
function Collapse(t: seq<int>, Lower: seq<int> -> seq<int>): seq<int> { Concat(KeepCollapse(Chars(Lower(t)))) }
// 3-character windows over the code points (one window holding everything when there are fewer than 3).
function Grams(s: seq<int>): seq<seq<int>> {
  var cs := Chars(s);
  if |cs| < 3 then [Concat(cs)] else seq(|cs| - 2, i requires 0 <= i < |cs| - 2 => Concat(cs[i..i + 3]))
}
function BitAt(d: seq<int>, k: int): int { if 0 <= k / 8 < |d| && k >= 0 then d[k / 8] % 256 / PB(k % 8) % 2 else 0 }
function BitOf(d: seq<int>, j: int, q: int): int { if 0 <= j < |d| then d[j] % 256 / PB(q) % 2 else 0 }
function Count(ds: seq<seq<int>>, j: int, q: int, i: nat): int decreases |ds| - i { if i >= |ds| then 0 else BitOf(ds[i], j, q) + Count(ds, j, q, i + 1) }
// simhash: bit k is set when at least half of the digests have it set.
function SimHash(ds: seq<seq<int>>): seq<int> requires |ds| > 0 {
  seq(|ds[0]|, j requires 0 <= j < |ds[0]| => Byte(seq(8, q requires 0 <= q < 8 => if 2 * Count(ds, j, q, 0) >= |ds| then 1 else 0)))
}
function GramHash(s: seq<int>, B3: seq<int> -> seq<int>, Lower: seq<int> -> seq<int>): seq<int> {
  var g := Grams(Collapse(s, Lower));
  SimHash(seq(|g|, i requires 0 <= i < |g| => B3(Utf8(g[i]))))
}
function Sub(d: seq<int>, a: int, b: int): seq<int> {
  var x := if a < 0 then 0 else if a > |d| then |d| else a;
  var y := if b < x then x else if b > |d| then |d| else b;
  d[x..y]
}
// soft_hash_meta_v0: the name's simhash alone, or four bytes of it and four of the description's in turn.
opaque function SoftHash(name: seq<int>, desc: seq<int>, B3: seq<int> -> seq<int>, Lower: seq<int> -> seq<int>): seq<int> {
  var n := GramHash(name, B3, Lower);
  if desc == [] then n
  else var e := GramHash(desc, B3, Lower);
    Sub(n, 0, 4) + Sub(e, 0, 4) + Sub(n, 4, 8) + Sub(e, 4, 8) + Sub(n, 8, 12) + Sub(e, 8, 12) + Sub(n, 12, 16) + Sub(e, 12, 16)
}
opaque function MetaName(t: seq<int>): seq<int> { TextTrim(RemoveNl(Clean(t)), 128) }
opaque function MetaDesc(t: seq<int>): seq<int> { TextTrim(Clean(t), 4096) }
opaque function MetaCode(name: seq<int>, desc: seq<int>, B3: seq<int> -> seq<int>, Lower: seq<int> -> seq<int>): seq<int> {
  U("ISCC:") + Base32(Hdr(0, 0, 0, 1) + First8(SoftHash(name, desc, B3, Lower)))
}
opaque function MetaHash(name: seq<int>, desc: seq<int>, B3: seq<int> -> seq<int>): seq<int> { MultiHash(Utf8(Trim(name + [32] + desc)), B3) }

// gen_iscc_code_v0 for the self-check's four fixed codes: base32 decode, read the header, sort by main type, join the first 8 bytes.
function B32Index(c: int): int { if 65 <= c <= 90 then c - 65 else if 50 <= c <= 55 then c - 24 else -1 }
function CBits(s: seq<int>): seq<int> decreases |s| {
  if |s| == 0 then [] else var x := B32Index(s[0]); [x / 16 % 2, x / 8 % 2, x / 4 % 2, x / 2 % 2, x % 2] + CBits(s[1..])
}
function BitsToBytes(b: seq<int>): seq<int> { seq(|b| / 8, j requires 0 <= j < |b| / 8 => Byte(b[8 * j..8 * j + 8])) }
function BytesToBits(b: seq<int>): seq<int> { seq(8 * |b|, k requires 0 <= k < 8 * |b| => Bit(b, k)) }
function BAt(b: seq<int>, i: int): int { if 0 <= i < |b| then b[i] else 0 }
function Num(b: seq<int>, p: int, n: nat): int decreases n { if n == 0 then 0 else 2 * Num(b, p, n - 1) + BAt(b, p + n - 1) }
// readVar: (value, bits used), or (-1, 0) for a bad varnibble.
function ReadVar(b: seq<int>, p: int): (int, int) {
  if BAt(b, p) == 0 then (Num(b, p, 4), 4)
  else if BAt(b, p + 1) == 0 then (Num(b, p + 2, 6) + 8, 8)
  else if BAt(b, p + 2) == 0 then (Num(b, p + 3, 9) + 72, 12)
  else if BAt(b, p + 3) == 0 then (Num(b, p + 4, 12) + 584, 16)
  else (-1, 0)
}
datatype Unit = Unit(mt: int, st: int, tail: seq<int>) | BadUnit
function DecodeUnit(code: seq<int>): Unit {
  var bits := BytesToBits(BitsToBytes(CBits(code)));
  var a := ReadVar(bits, 0); var b := ReadVar(bits, a.1); var c := ReadVar(bits, a.1 + b.1); var d := ReadVar(bits, a.1 + b.1 + c.1);
  var p0 := a.1 + b.1 + c.1 + d.1;
  var p := if (|bits| - p0) % 8 != 0 && BAt(bits, p0) == 0 && BAt(bits, p0 + 1) == 0 && BAt(bits, p0 + 2) == 0 && BAt(bits, p0 + 3) == 0 then p0 + 4 else p0;
  if a.0 < 0 || b.0 < 0 || c.0 < 0 || d.0 < 0 || (exists k :: 0 <= k < |code| && B32Index(code[k]) < 0) || p > |bits| then BadUnit
  else Unit(a.0, b.0, BitsToBytes(bits[p..]))
}
function Insert(u: Unit, us: seq<Unit>): seq<Unit> decreases |us| {
  if |us| == 0 then [u] else if u.Unit? && us[0].Unit? && u.mt >= us[0].mt then [us[0]] + Insert(u, us[1..]) else [u] + us
}
function SortUnits(us: seq<Unit>): seq<Unit> decreases |us| { if |us| == 0 then [] else Insert(us[|us| - 1], SortUnits(us[..|us| - 1])) }
function UnitsIndex(ts: seq<int>): int {
  if ts == [] then 0 else if ts == [2] then 1 else if ts == [1] then 2 else if ts == [1, 2] then 3
  else if ts == [0] then 4 else if ts == [0, 2] then 5 else if ts == [0, 1] then 6 else if ts == [0, 1, 2] then 7 else -1
}
function LastSt(sts: seq<int>): int decreases |sts| { if |sts| == 0 then -1 else if sts[|sts| - 1] >= 0 then sts[|sts| - 1] else LastSt(sts[..|sts| - 1]) }
function Composite(codes: seq<seq<int>>): seq<int> {
  var us := SortUnits(seq(|codes|, i requires 0 <= i < |codes| => DecodeUnit(codes[i])));
  if |us| < 2 || (exists i :: 0 <= i < |us| && us[i].BadUnit?) then []
  else
    var mts := seq(|us|, i requires 0 <= i < |us| => us[i].mt);
    var sts := seq(|us|, i requires 0 <= i < |us| => if us[i].mt == 1 || us[i].mt == 2 then us[i].st else -1);
    var last := LastSt(sts);
    var st := if last >= 0 then last else if |codes| == 2 then 5 else 6;
    var ix := UnitsIndex(mts[..|mts| - 2]);
    if mts[|mts| - 2..] != [3, 4] || (exists i, j :: 0 <= i < |sts| && 0 <= j < |sts| && sts[i] >= 0 && sts[j] >= 0 && sts[i] != sts[j]) || ix < 0 then []
    else U("ISCC:") + Base32(Hdr(5, st, 0, ix) + Concat(seq(|us|, i requires 0 <= i < |us| => Sub(us[i].tail, 0, 8))))
}

// isccSelfCheck: five fixed checks (the fourth needs Lower, the fifth needs no parameter).
opaque function SelfCheck(B3: seq<int> -> seq<int>, X32: seq<int> -> int, Lower: seq<int> -> seq<int>): bool {
  var n := MetaName(U("Die Unendliche Geschichte"));
  InstCode([], B3) == U("ISCC:IAA26E2JXH27TING")
  && MultiHash([], B3) == U("1e20af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262")
  && DataCode([255, 0], X32) == U("ISCC:GAAXL2XYM5BQIAZ3")
  && n != [] && MetaCode(n, MetaDesc([]), B3, Lower) == U("ISCC:AAAZXZ6OU74YAZIM")
  && Composite([U("AAAYPXW445FTYNJ3"), U("EAARMJLTQCUWAND2"), U("GABVVC5DMJJGYKZ4ZBYVNYABFFYXG"), U("IADWIK7A7JTUAQ2D6QARX7OBEIK3OOUAM42LOBLCZ4ZOGDLRHMDL6TQ")]) == U("ISCC:KACYPXW445FTYNJ3CYSXHAFJMA2HUWULUNRFE3BLHRSCXYH2M5AEGQY")
}
function Flags(pass: bool, title: bool): seq<seq<int>> {
  [U("ISCC_INSTANCE_CODE_GENERATED"), U("ISCC_DATA_CODE_GENERATED")] + (if pass then [U("ISCC_CONFORMANCE_PASS")] else [])
  + (if title then [U("ISCC_META_CODE_GENERATED")] else []) + [U("ISCC_COMPOSITE_GENERATED")]
}

opaque function Compute(pp: Opt, B3: seq<int> -> seq<int>, X32: seq<int> -> int, Lower: seq<int> -> seq<int>): Res {
  var bytes := Utf8(Str(pp, U("content")));
  var title := Str(pp, U("title"));
  var name := MetaName(title);
  var desc := MetaDesc(Str(pp, U("creator")));
  if |title| > 0 && name == [] then Throws
  else
    var dd := DataDigest(bytes, X32);
    var ih := B3(bytes);
    var sh := if |title| > 0 then First8(SoftHash(name, desc, B3, Lower)) else [];
    var meta := if |title| > 0 then Meta(U("ISCC:") + Base32(Hdr(0, 0, 0, 1) + sh), MetaHash(name, desc, B3)) else NoMeta;
    var head := if |title| > 0 then Hdr(5, 6, 0, 4) + sh else Hdr(5, 5, 0, 0);
    var pass := SelfCheck(B3, X32, Lower);
    Ok(U("ISCC:") + Base32(Hdr(4, 0, 0, 1) + First8(ih)), U("ISCC:") + Base32(Hdr(3, 0, 0, 1) + First8(dd)), Hex([30, 32] + ih), |bytes|, meta, U("ISCC:") + Base32(head + First8(dd) + First8(ih)), pass, Flags(pass, |title| > 0))
}

method TwinCompute(pp: Opt, B3: seq<int> -> seq<int>, X32: seq<int> -> int, Lower: seq<int> -> seq<int>) returns (r: Res)
  ensures r.Throws? <==> |Str(pp, U("title"))| > 0 && MetaName(Str(pp, U("title"))) == []
  ensures r.Ok? ==> r.instance_code == U("ISCC:") + Base32([64, 1] + First8(B3(Utf8(Str(pp, U("content"))))))
  ensures r.Ok? ==> r.datahash == Hex([30, 32] + B3(Utf8(Str(pp, U("content")))))
  ensures r.Ok? ==> r.input_bytes == |Utf8(Str(pp, U("content")))|
  ensures r.Ok? ==> r.data_code == U("ISCC:") + Base32([48, 1] + First8(MinhashDigest(Features(ChunksOf(Utf8(Str(pp, U("content")))), X32))))
  ensures r.Ok? ==> r.meta == if |Str(pp, U("title"))| > 0 then Meta(MetaCode(MetaName(Str(pp, U("title"))), MetaDesc(Str(pp, U("creator"))), B3, Lower), MetaHash(MetaName(Str(pp, U("title"))), MetaDesc(Str(pp, U("creator"))), B3)) else NoMeta
  ensures r.Ok? && |Str(pp, U("title"))| > 0 ==> r.iscc_code == U("ISCC:") + Base32([86, 4] + First8(SoftHash(MetaName(Str(pp, U("title"))), MetaDesc(Str(pp, U("creator"))), B3, Lower)) + First8(DataDigest(Utf8(Str(pp, U("content"))), X32)) + First8(B3(Utf8(Str(pp, U("content"))))))
  ensures r.Ok? && |Str(pp, U("title"))| == 0 ==> r.iscc_code == U("ISCC:") + Base32([85, 0] + First8(DataDigest(Utf8(Str(pp, U("content"))), X32)) + First8(B3(Utf8(Str(pp, U("content"))))))
  ensures r.Ok? ==> r.conformance_pass == SelfCheck(B3, X32, Lower)
  ensures r.Ok? ==> r.flags == [U("ISCC_INSTANCE_CODE_GENERATED"), U("ISCC_DATA_CODE_GENERATED")] + (if SelfCheck(B3, X32, Lower) then [U("ISCC_CONFORMANCE_PASS")] else []) + (if |Str(pp, U("title"))| > 0 then [U("ISCC_META_CODE_GENERATED")] else []) + [U("ISCC_COMPOSITE_GENERATED")]
{
  reveal Compute(), DataDigest(), MetaCode();
  r := Compute(pp, B3, X32, Lower);
}

method TwinComputeFull(pp: Opt, B3: seq<int> -> seq<int>, X32: seq<int> -> int, Lower: seq<int> -> seq<int>) returns (r: Res)
{
  r := TwinCompute(pp, B3, X32, Lower);
}

method AssertSpec(pp: Opt, B3: seq<int> -> seq<int>, X32: seq<int> -> int, Lower: seq<int> -> seq<int>)
{
  hide *;
  var r := TwinCompute(pp, B3, X32, Lower);
  var c, t, w := Str(pp, U("content")), Str(pp, U("title")), Str(pp, U("creator"));
  assert r.Throws? <==> |t| > 0 && MetaName(t) == [];
  assert r.Ok? ==> r.instance_code == U("ISCC:") + Base32([64, 1] + First8(B3(Utf8(c))));
  assert r.Ok? ==> r.datahash == Hex([30, 32] + B3(Utf8(c)));
  assert r.Ok? ==> r.input_bytes == |Utf8(c)|;
  assert r.Ok? ==> r.data_code == U("ISCC:") + Base32([48, 1] + First8(MinhashDigest(Features(ChunksOf(Utf8(c)), X32))));
  assert r.Ok? ==> r.meta == if |t| > 0 then Meta(MetaCode(MetaName(t), MetaDesc(w), B3, Lower), MetaHash(MetaName(t), MetaDesc(w), B3)) else NoMeta;
  assert r.Ok? && |t| > 0 ==> r.iscc_code == U("ISCC:") + Base32([86, 4] + First8(SoftHash(MetaName(t), MetaDesc(w), B3, Lower)) + First8(DataDigest(Utf8(c), X32)) + First8(B3(Utf8(c))));
  assert r.Ok? && |t| == 0 ==> r.iscc_code == U("ISCC:") + Base32([85, 0] + First8(DataDigest(Utf8(c), X32)) + First8(B3(Utf8(c))));
  assert r.Ok? ==> r.conformance_pass == SelfCheck(B3, X32, Lower);
  assert r.Ok? ==> r.flags == [U("ISCC_INSTANCE_CODE_GENERATED"), U("ISCC_DATA_CODE_GENERATED")] + (if SelfCheck(B3, X32, Lower) then [U("ISCC_CONFORMANCE_PASS")] else []) + (if |t| > 0 then [U("ISCC_META_CODE_GENERATED")] else []) + [U("ISCC_COMPOSITE_GENERATED")];
}

// Witness lemmas: fixed examples worked out by hand, which pin the helpers on known values.
lemma WitnessText()
  ensures Str(Some(JObj([(U("title"), JNum(1.0)), (U("content"), JStr([65]))])), U("content")) == [65]
  ensures Str(Some(JObj([(U("title"), JNum(1.0))])), U("title")) == [] && Str(Some(JArr([])), U("title")) == [] && Str(None, U("title")) == []
  ensures Utf8([97, 233, 8364, 55357, 56832, 55296]) == [97, 195, 169, 226, 130, 172, 240, 159, 152, 128, 240, 128, 128, 128]
  ensures TrimL([8192, 97, 8192]) == [97, 8192] && TrimR([97, 8192]) == [97] && TrimL([133, 97]) == [133, 97]
  ensures RemoveNl([32, 97, 10, 9, 98, 32]) == [97, 32, 98]
{
  reveal Str(), Utf8();
  assert U("title") != U("content");
}
lemma WitnessBase32()
  ensures Base32([64, 1]) == U("IAAQ") && Base32([64, 1, 222, 173]) == U("IAA55LI")
{
  reveal Base32();
}
lemma WitnessHex()
  ensures Hex([30, 32]) == U("1e20")
{
  reveal Hex();
}
lemma WitnessSimHash()
  ensures SimHash([[1], [3], [2]]) == [3] && SimHash([[1], [2]]) == [3]
{
}
lemma WitnessSort()
  ensures SortUnits([Unit(3, 0, [1]), Unit(3, 0, [2]), Unit(0, 0, [3])]) == [Unit(0, 0, [3]), Unit(3, 0, [1]), Unit(3, 0, [2])]
{
  var u0, u1, u2 := Unit(0, 0, [3]), Unit(3, 0, [1]), Unit(3, 0, [2]);
  assert [u1, u2, u0][..2] == [u1, u2] && [u1, u2][..1] == [u1] && [u1][..0] == [];
  assert SortUnits([u1]) == [u1];
  assert SortUnits([u1, u2]) == Insert(u2, [u1]) == [u1, u2];
  assert Insert(u0, [u1, u2]) == [u0, u1, u2];
}
