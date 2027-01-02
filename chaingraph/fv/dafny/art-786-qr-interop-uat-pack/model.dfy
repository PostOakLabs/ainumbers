// QR payment scheme participant user-acceptance test pack generator.
// Text is a sequence of UTF-16 code units throughout, so lengths, slicing,
// ordering, hashing and escaping match the tool exactly, including astral
// characters and lone surrogates. Numbers arrive as their decimal text and
// are parsed exactly. The output value is the output payload, field for
// field, in field order.

type Txt = seq<int>

datatype Val = Missing | Null | Bool(b: bool) | Num(t: Txt) | Str(s: Txt)
             | Arr(xs: seq<Val>) | Obj(fs: seq<Entry>) | Other(kind: Txt, fs: seq<Entry>)
datatype Entry = Entry(k: Txt, v: Val)
datatype OVal = ONull | OBool(b: bool) | OInt(n: int) | OStr(s: Txt)
              | OArr(xs: seq<OVal>) | OObj(fs: seq<OEntry>)
datatype OEntry = OEntry(k: Txt, v: OVal)
datatype OptTxt = NoTxt | SomeTxt(s: Txt)
datatype MaybeVal = NoVal | SomeVal(v: Val)
datatype Err = NoErr | Err(code: Txt, detail: Txt)
datatype HRes = HOk(n: int) | HBad(reason: Txt, detail: Txt, n: int)
datatype Part = Part(code: Txt, roles: seq<Txt>)
datatype Inc = Inc(reversal: bool, refund: bool, dispute: bool, payee: bool)
datatype Case = Case(id: Txt, phase: Txt, pair: Txt, kind: Txt, verdict: Txt,
                     rule: Txt, detail: OptTxt, source: OptTxt)
datatype MatrixE = MatrixE(phase: Txt, pair: Txt, presenter: Txt, payer: Txt, caseIds: seq<Txt>)
datatype Excl = Excl(pair: Txt, reason: Txt, phase: Txt)
datatype Neg = Neg(mutation: Txt, rule: Txt, source: Txt)
datatype Tmpl = Tmpl(kind: Txt, verdict: Txt, rule: Txt, detail: Txt, source: OptTxt)
datatype KC = KC(kind: Txt, n: int, first: int)
datatype Parsed = PBad | POk(value: int, digitCount: int, fracLen: int, exp: int)

opaque function U(s: string): Txt { seq(|s|, i requires 0 <= i < |s| => s[i] as int) }

lemma ULen(s: string) ensures |U(s)| == |s| { reveal U; }
lemma UAt(s: string, i: int) requires 0 <= i < |s|
  ensures i < |U(s)| && U(s)[i] == s[i] as int { reveal U; }
lemma UInj(a: string, b: string) ensures (U(a) == U(b)) == (a == b) {
  reveal U;
  if U(a) == U(b) {
    assert |a| == |b|;
    assert forall i {:trigger a[i]} :: 0 <= i < |a| ==> a[i] == b[i] by {
      forall i | 0 <= i < |a| ensures a[i] == b[i] { assert U(a)[i] == U(b)[i]; }
    }
    assert a == b;
  }
}

// Lexicographic order over UTF-16 code units.
opaque function LexCmpAt(a: Txt, b: Txt, i: int): int decreases |a| + |b| - i {
  if i < 0 || i >= |a| then (if i < |b| then -1 else 0)
  else if i >= |b| then 1
  else if a[i] < b[i] then -1
  else if a[i] > b[i] then 1
  else LexCmpAt(a, b, i + 1)
}
opaque function LexCmp(a: Txt, b: Txt): int { LexCmpAt(a, b, 0) }
opaque function LexLe(a: Txt, b: Txt): bool { LexCmp(a, b) <= 0 }

// Equality with a literal, compared code unit by code unit.
opaque function EqUAt(t: Txt, s: string, i: int): bool decreases |t| - i {
  if i < 0 || i >= |t| then i >= |s|
  else i < |s| && t[i] == s[i] as int && EqUAt(t, s, i + 1)
}
opaque function EqU(t: Txt, s: string): bool { |t| == |s| && EqUAt(t, s, 0) }
lemma EqUAtU(s: string, i: int) requires 0 <= i <= |s| ensures EqUAt(U(s), s, i)
  decreases |s| - i
{
  reveal EqUAt; ULen(s);
  if i < |s| { UAt(s, i); EqUAtU(s, i + 1); }
}
lemma EqURefl(s: string) ensures EqU(U(s), s) {
  reveal EqU; ULen(s); EqUAtU(s, 0);
}
lemma EqUAtChar(t: Txt, s: string, j: int, i: int)
  requires 0 <= j <= i < |t| && EqUAt(t, s, j)
  ensures i < |s| && t[i] == s[i] as int
  decreases i - j
{
  reveal EqUAt;
  if j < i { EqUAtChar(t, s, j + 1, i); }
}
lemma EqUIff(t: Txt, s: string) ensures EqU(t, s) == (t == U(s)) {
  reveal EqU;
  if EqU(t, s) {
    ULen(s);
    assert forall i {:trigger t[i]} :: 0 <= i < |t| ==> t[i] == U(s)[i] by {
      forall i | 0 <= i < |t| ensures t[i] == U(s)[i] {
        UAt(s, i);
        EqUAtChar(t, s, 0, i);
      }
    }
    assert t == U(s);
  } else if t == U(s) {
    EqURefl(s);
  }
}

opaque function ContainsAt(xs: seq<Txt>, x: Txt, i: int): bool decreases |xs| - i {
  if i < 0 || i >= |xs| then false else xs[i] == x || ContainsAt(xs, x, i + 1)
}
opaque function ContainsTxt(xs: seq<Txt>, x: Txt): bool { ContainsAt(xs, x, 0) }

opaque function NatTxt(n: nat): Txt decreases n {
  if n < 10 then [48 + n] else NatTxt(n / 10) + [48 + n % 10]
}
opaque function IntTxt(n: int): Txt { if n < 0 then U("-") + NatTxt(-n) else NatTxt(n) }

opaque function LowerTxt(s: Txt): Txt decreases |s| {
  if |s| == 0 then []
  else [(if 65 <= s[0] <= 90 then s[0] + 32 else s[0])] + LowerTxt(s[1..])
}

opaque function HexN(n: int, k: nat): Txt decreases k {
  if k == 0 then []
  else HexN(n / 16, k - 1) + [(if n % 16 < 10 then 48 + n % 16 else 87 + n % 16)]
}

// JSON string escaping over UTF-16 code units, quotes included.
opaque function JsonFrom(s: Txt, i: int): Txt decreases |s| - i {
  if i < 0 || i >= |s| then []
  else
    var c := s[i];
    if c == 34 then U("\\\"") + JsonFrom(s, i + 1)
    else if c == 92 then U("\\\\") + JsonFrom(s, i + 1)
    else if c == 8 then U("\\b") + JsonFrom(s, i + 1)
    else if c == 9 then U("\\t") + JsonFrom(s, i + 1)
    else if c == 10 then U("\\n") + JsonFrom(s, i + 1)
    else if c == 12 then U("\\f") + JsonFrom(s, i + 1)
    else if c == 13 then U("\\r") + JsonFrom(s, i + 1)
    else if c < 32 then U("\\u00") + HexN(c, 2) + JsonFrom(s, i + 1)
    else if 55296 <= c <= 56319 then
      if i + 1 < |s| && 56320 <= s[i + 1] <= 57343
      then [c, s[i + 1]] + JsonFrom(s, i + 2)
      else U("\\u") + HexN(c, 4) + JsonFrom(s, i + 1)
    else if 56320 <= c <= 57343 then U("\\u") + HexN(c, 4) + JsonFrom(s, i + 1)
    else [c] + JsonFrom(s, i + 1)
}
opaque function JsonTxt(s: Txt): Txt { U("\"") + JsonFrom(s, 0) + U("\"") }
opaque function Slice40(s: Txt): Txt { if |s| <= 40 then s else s[..40] }

// Stable merge sort; the merge splits the longer side so recursion depth
// stays logarithmic on long lists.
opaque function MergeSeq<T>(a: seq<T>, b: seq<T>, le: (T, T) -> bool): seq<T> decreases |a| + |b| {
  if |a| == 0 then b
  else if |b| == 0 then a
  else if le(a[0], b[0]) then [a[0]] + MergeSeq(a[1..], b, le)
  else [b[0]] + MergeSeq(a, b[1..], le)
}
opaque function FirstGEIn<T>(xs: seq<T>, pivot: T, le: (T, T) -> bool, lo: int, hi: int): int
  requires 0 <= lo <= hi <= |xs|
  ensures lo <= FirstGEIn(xs, pivot, le, lo, hi) <= hi
  decreases hi - lo
{
  if lo >= hi then lo
  else
    var mid := (lo + hi) / 2;
    if le(pivot, xs[mid]) then FirstGEIn(xs, pivot, le, lo, mid)
    else FirstGEIn(xs, pivot, le, mid + 1, hi)
}
opaque function FirstGTIn<T>(xs: seq<T>, pivot: T, le: (T, T) -> bool, lo: int, hi: int): int
  requires 0 <= lo <= hi <= |xs|
  ensures lo <= FirstGTIn(xs, pivot, le, lo, hi) <= hi
  decreases hi - lo
{
  if lo >= hi then lo
  else
    var mid := (lo + hi) / 2;
    if le(xs[mid], pivot) then FirstGTIn(xs, pivot, le, mid + 1, hi)
    else FirstGTIn(xs, pivot, le, lo, mid)
}
opaque function MergeDC<T>(a: seq<T>, b: seq<T>, le: (T, T) -> bool): seq<T> decreases |a| + |b| {
  if |a| == 0 then b
  else if |b| == 0 then a
  else if |a| + |b| <= 16 then MergeSeq(a, b, le)
  else if |b| <= |a| then
    var mid := |a| / 2;
    var bs := FirstGEIn(b, a[mid], le, 0, |b|);
    MergeDC(a[..mid], b[..bs], le) + MergeDC(a[mid..], b[bs..], le)
  else
    var mid := |b| / 2;
    var asp := FirstGTIn(a, b[mid], le, 0, |a|);
    MergeDC(a[..asp], b[..mid], le) + MergeDC(a[asp..], b[mid..], le)
}
opaque function MergeSort<T>(xs: seq<T>, le: (T, T) -> bool): seq<T> decreases |xs| {
  if |xs| <= 1 then xs
  else MergeDC(MergeSort(xs[..|xs| / 2], le), MergeSort(xs[|xs| / 2..], le), le)
}

opaque function MapSeq<T, W>(xs: seq<T>, f: T -> W): seq<W> decreases |xs| {
  if |xs| == 0 then [] else [f(xs[0])] + MapSeq(xs[1..], f)
}
opaque function MapDC<T, W>(xs: seq<T>, f: T -> W): seq<W> decreases |xs| {
  if |xs| <= 16 then MapSeq(xs, f)
  else MapDC(xs[..|xs| / 2], f) + MapDC(xs[|xs| / 2..], f)
}

// Last occurrence wins, as when an object is rebuilt from its entries.
opaque function GetAt(fs: seq<Entry>, key: Txt, i: int): MaybeVal decreases i {
  if i < 0 || i >= |fs| then NoVal
  else if fs[i].k == key then SomeVal(fs[i].v)
  else GetAt(fs, key, i - 1)
}
opaque function Get(v: Val, key: Txt): Val {
  if v.Obj? then
    var r := GetAt(v.fs, key, |v.fs| - 1);
    if r.SomeVal? then r.v else Missing
  else Missing
}
opaque function IsGiven(v: Val): bool { v != Missing && v != Null }

// Exact decimal parsing of a number's text: value, digit count,
// fraction length and exponent, all exact integers.
opaque function ScanDigits(t: Txt, i: int, acc: int, count: int): (int, int, int)
  requires 0 <= i <= |t| && count >= 0
  ensures i <= ScanDigits(t, i, acc, count).2 <= |t|
  ensures ScanDigits(t, i, acc, count).1 >= count
  decreases |t| - i
{
  if i < 0 || i >= |t| || t[i] < 48 || t[i] > 57 then (acc, count, i)
  else ScanDigits(t, i + 1, acc * 10 + (t[i] - 48), count + 1)
}
opaque function ScanExp(t: Txt, i: int, acc: int, count: int): (int, int, int)
  requires 0 <= i <= |t| && count >= 0
  ensures i <= ScanExp(t, i, acc, count).2 <= |t|
  ensures ScanExp(t, i, acc, count).1 >= count
  decreases |t| - i
{
  if i < 0 || i >= |t| || t[i] < 48 || t[i] > 57 then (acc, count, i)
  else ScanExp(t, i + 1, if acc > 100000 then acc else acc * 10 + (t[i] - 48),
               count + 1)
}
opaque function Pow10(n: nat): int ensures Pow10(n) >= 1 decreases n {
  if n == 0 then 1 else 10 * Pow10(n - 1)
}
opaque function ParseNum(t: Txt): Parsed {
  var i0 := if |t| > 0 && (t[0] == 45 || t[0] == 43) then 1 else 0;
  var intScan := ScanDigits(t, i0, 0, 0);
  if intScan.1 == 0 then PBad
  else if intScan.2 < |t| && t[intScan.2] == 46 then
    var fracScan := ScanDigits(t, intScan.2 + 1, 0, 0);
    if fracScan.1 == 0 then PBad
    else ParseExp(t, intScan.0 * Pow10(fracScan.1) + fracScan.0,
                  intScan.1 + fracScan.1, fracScan.1, fracScan.2)
  else ParseExp(t, intScan.0, intScan.1, 0, intScan.2)
}
opaque function ParseExp(t: Txt, value: int, digitCount: int, fracLen: int, i: int): Parsed
  requires 0 <= i <= |t|
{
  if i == |t| then POk(value, digitCount, fracLen, 0)
  else if i < |t| && (t[i] == 101 || t[i] == 69) then
    var neg := i + 1 < |t| && t[i + 1] == 45;
    var j := if i + 1 < |t| && (t[i + 1] == 45 || t[i + 1] == 43) then i + 2 else i + 1;
    var expScan := ScanExp(t, j, 0, 0);
    if expScan.1 == 0 || expScan.2 != |t| then PBad
    else POk(value, digitCount, fracLen, if neg then -expScan.0 else expScan.0)
  else PBad
}

// SomeTxt(reason) when the number is not hashable: non-finite, or an integer
// outside the safe range. Text that is not a decimal number at all is
// treated as non-finite; the driver only ever passes a number's own text.
opaque function NumBad(t: Txt): OptTxt {
  if |t| == 1 && 48 <= t[0] <= 57 then NoTxt
  else if EqU(t, "NaN") || EqU(t, "Infinity") || EqU(t, "-Infinity") then SomeTxt(U("non_finite"))
  else
    var p := ParseNum(t);
    if p.PBad? then SomeTxt(U("non_finite"))
    else
      var d := p.value;
      var shift := p.exp - p.fracLen;
      if d == 0 then NoTxt
      else if shift >= 0 then
        if shift > 30 || d * Pow10(shift) > 9007199254740991
        then SomeTxt(U("unsafe_integer")) else NoTxt
      else if -shift > p.digitCount then NoTxt
      else if d % Pow10(-shift) != 0 then NoTxt
      else if d / Pow10(-shift) > 9007199254740991 then SomeTxt(U("unsafe_integer"))
      else NoTxt
}

// Hashability walk over the whole input: depth, value count, and unsafe
// numbers, in the order object keys sorted by code unit, then array order.
// The first refusal found is reported; its detail is the path suffix after
// the root, built only on the way back up from the refusing value.
opaque function EntryLe(a: Entry, b: Entry): bool { LexLe(a.k, b.k) }
opaque function SortEntries(fs: seq<Entry>): seq<Entry> { MergeSort(fs, EntryLe) }

opaque function HashWalk(v: Val, depth: int, n: int): HRes
  decreases (if depth < 505 then 505 - depth else 0), 2, 0
{
  if depth > 504 then HBad(U("REFUSED_INPUT_HASH_LIMIT"), U(": too_deep"), n)
  else if n + 1 > 199000 then HBad(U("REFUSED_INPUT_HASH_LIMIT"), U(": too_many_values"), n + 1)
  else match v
    case Num(t) =>
      var bad := NumBad(t);
      if bad.SomeTxt? then HBad(U("REFUSED_INPUT_UNSAFE_NUMBER"), U(": ") + bad.s, n + 1)
      else HOk(n + 1)
    case Arr(xs) => HashWalkSeq(xs, depth, n + 1, 0)
    case Obj(fs) => HashWalkEntries(SortEntries(fs), depth, n + 1)
    case Other(kind, fs) =>
      if EqU(kind, "object") then HashWalkEntries(SortEntries(fs), depth, n + 1)
      else HOk(n + 1)
    case _ => HOk(n + 1)
}
opaque function HashWalkSeq(xs: seq<Val>, depth: int, n: int, base: int): HRes
  requires depth <= 504
  decreases (if depth < 505 then 505 - depth else 0), 1, |xs|
{
  if |xs| == 0 then HOk(n)
  else if |xs| <= 16 then HashWalkSeqSmall(xs, depth, n, base, 0)
  else
    var mid := |xs| / 2;
    var left := HashWalkSeq(xs[..mid], depth, n, base);
    if left.HBad? then left else HashWalkSeq(xs[mid..], depth, left.n, base + mid)
}
opaque function HashWalkSeqSmall(xs: seq<Val>, depth: int, n: int, base: int, i: int): HRes
  requires depth <= 504
  decreases (if depth < 505 then 505 - depth else 0), 0, |xs| - i
{
  if i < 0 || i >= |xs| then HOk(n)
  else
    var r := HashWalk(xs[i], depth + 1, n);
    if r.HBad? then HBad(r.reason, U("[") + IntTxt(base + i) + U("]") + r.detail, r.n)
    else HashWalkSeqSmall(xs, depth, r.n, base, i + 1)
}
opaque function HashWalkEntries(fs: seq<Entry>, depth: int, n: int): HRes
  requires depth <= 504
  decreases (if depth < 505 then 505 - depth else 0), 1, |fs|
{
  if |fs| == 0 then HOk(n)
  else if |fs| <= 16 then HashWalkEntriesSmall(fs, depth, n, 0)
  else
    var mid := |fs| / 2;
    var left := HashWalkEntries(fs[..mid], depth, n);
    if left.HBad? then left else HashWalkEntries(fs[mid..], depth, left.n)
}
opaque function HashWalkEntriesSmall(fs: seq<Entry>, depth: int, n: int, i: int): HRes
  requires depth <= 504
  decreases (if depth < 505 then 505 - depth else 0), 0, |fs| - i
{
  if i < 0 || i >= |fs| then HOk(n)
  else
    var r := HashWalk(fs[i].v, depth + 1, n);
    if r.HBad? then HBad(r.reason, U(".") + fs[i].k + r.detail, r.n)
    else HashWalkEntriesSmall(fs, depth, r.n, i + 1)
}

// Scheme profiles: pinned currency (none when unpinned) and whether a
// static payload may carry an amount.
opaque function IsProfile(t: Txt): bool {
  EqU(t, "generic") || EqU(t, "fjqr") || EqU(t, "pix_brcode")
}
opaque function ProfileCurrency(t: Txt): OptTxt {
  if EqU(t, "fjqr") then SomeTxt(U("242"))
  else if EqU(t, "pix_brcode") then SomeTxt(U("986"))
  else NoTxt
}
opaque function StaticAllowed(t: Txt): bool { !EqU(t, "pix_brcode") }
opaque function IsRole(t: Txt): bool {
  EqU(t, "issuer") || EqU(t, "acquirer") || EqU(t, "wallet") || EqU(t, "aggregator")
}

opaque function ScanRoles(roles: seq<Val>, j: int, i: int, code: Txt): Err decreases |roles| - j {
  if j < 0 || j >= |roles| then NoErr
  else if !(roles[j].Str? && IsRole(roles[j].s)) then
    Err(U("ROLE_UNKNOWN"),
        U("participants[") + IntTxt(i) + U("] (") + code +
        U(") declares an unknown role at roles[") + IntTxt(j) +
        U("]; roles must be from issuer, acquirer, wallet, aggregator."))
  else ScanRoles(roles, j + 1, i, code)
}
opaque function ScanParticipants(parts: seq<Val>, i: int, seen: seq<Txt>): Err decreases |parts| - i {
  if i < 0 || i >= |parts| then NoErr
  else
    var p := parts[i];
    var codeV := Get(p, U("code"));
    if !p.Obj? || !codeV.Str? || |codeV.s| == 0 || |codeV.s| > 64 then
      Err(U("PARTICIPANT_MALFORMED"),
          U("participants[") + IntTxt(i) +
          U("] must be an object carrying a non-empty pseudonymous code string of at most 64 characters."))
    else if ContainsTxt(seen, codeV.s) then
      Err(U("PARTICIPANT_DUPLICATE"),
          U("participants[") + IntTxt(i) + U("] repeats code ") + JsonTxt(codeV.s) +
          U("; participant codes must be unique."))
    else
      var rolesV := Get(p, U("roles"));
      if !rolesV.Arr? || |rolesV.xs| == 0 || |rolesV.xs| > 4 then
        Err(U("PARTICIPANT_ROLES_MISSING"),
            U("participants[") + IntTxt(i) + U("] (") + codeV.s +
            U(") must declare between one and 4 roles from issuer, acquirer, wallet, aggregator."))
      else
        var roleErr := ScanRoles(rolesV.xs, 0, i, codeV.s);
        if roleErr.Err? then roleErr
        else ScanParticipants(parts, i + 1, seen + [codeV.s])
}

opaque function ScanLinks(xs: seq<Val>, i: int): Err decreases |xs| - i {
  if i < 0 || i >= |xs| then NoErr
  else if !(xs[i].Str? && IsProfile(xs[i].s)) then
    Err(U("PROFILE_UNKNOWN"),
        U("link_profiles[") + IntTxt(i) +
        U("] is not a known scheme profile; known: generic, fjqr, pix_brcode."))
  else ScanLinks(xs, i + 1)
}
opaque function LinkErr(v: Val): Err {
  if !IsGiven(v) then NoErr
  else if !v.Arr? || |v.xs| == 0 || |v.xs| > 3 then
    Err(U("LINK_PROFILES_MALFORMED"),
        U("link_profiles, when given, must be an array of one to 3 foreign scheme profile ids."))
  else ScanLinks(v.xs, 0)
}

opaque function IsIncludeKey(k: Txt): bool {
  EqU(k, "reversal") || EqU(k, "refund") || EqU(k, "dispute") || EqU(k, "payee_name_outcome")
}
opaque function IncludeEntryBad(e: Entry): bool { !IsIncludeKey(e.k) || !e.v.Bool? }
opaque function ScanIncludeAt(fs: seq<Entry>, i: int): Err decreases |fs| - i {
  if i < 0 || i >= |fs| then NoErr
  else if IncludeEntryBad(fs[i]) then
    Err(U("INCLUDE_MALFORMED"),
        U("include may carry only the boolean toggles reversal, refund, dispute, payee_name_outcome."))
  else ScanIncludeAt(fs, i + 1)
}
opaque function ScanInclude(fs: seq<Entry>): Err { ScanIncludeAt(fs, 0) }
opaque function IncludeErr(v: Val): Err {
  if !IsGiven(v) then NoErr
  else if !v.Obj? then
    Err(U("INCLUDE_MALFORMED"), U("include, when given, must be an object of boolean toggles."))
  else ScanInclude(v.fs)
}

opaque function ScanPhases(xs: seq<Val>, allowed: seq<Txt>): Err decreases |xs| {
  if |xs| == 0 then NoErr
  else if !(xs[0].Str? && ContainsTxt(allowed, xs[0].s)) then
    Err(U("PHASE_UNKNOWN"),
        U("phases may name only domestic and cross_border; cross_border requires link_profiles."))
  else ScanPhases(xs[1..], allowed)
}
opaque function PhasesErr(v: Val, allowed: seq<Txt>): Err {
  if !IsGiven(v) then NoErr
  else if !v.Arr? || |v.xs| > 2 then
    Err(U("PHASE_UNKNOWN"),
        U("phases, when given, must be an array naming only domestic and cross_border."))
  else ScanPhases(v.xs, allowed)
}
opaque function PhasesList(linkV: Val): seq<Txt> {
  if IsGiven(linkV) then [U("domestic"), U("cross_border")] else [U("domestic")]
}
opaque function Toggle(includeV: Val, key: Txt): bool { Get(includeV, key) == Bool(true) }
opaque function IncludeOf(includeV: Val): Inc {
  Inc(Toggle(includeV, U("reversal")), Toggle(includeV, U("refund")),
      Toggle(includeV, U("dispute")), Toggle(includeV, U("payee_name_outcome")))
}

// Extraction after validation.
opaque function RolesOf(xs: seq<Val>): seq<Txt> decreases |xs| {
  if |xs| == 0 then []
  else [(if xs[0].Str? then xs[0].s else [])] + RolesOf(xs[1..])
}
opaque function PartOf(p: Val): Part {
  var codeV := Get(p, U("code"));
  var rolesV := Get(p, U("roles"));
  Part(if codeV.Str? then codeV.s else [],
       if rolesV.Arr? then RolesOf(rolesV.xs) else [])
}
opaque function PartsOf(xs: seq<Val>): seq<Part> decreases |xs| {
  if |xs| == 0 then [] else [PartOf(xs[0])] + PartsOf(xs[1..])
}
opaque function LinksOf(v: Val): seq<Txt> {
  if v.Arr? then RolesOf(v.xs) else []
}
opaque function HasPayerRoleAt(roles: seq<Txt>, i: int): bool decreases |roles| - i {
  if i < 0 || i >= |roles| then false
  else EqU(roles[i], "issuer") || EqU(roles[i], "wallet") || HasPayerRoleAt(roles, i + 1)
}
opaque function HasPayerRole(roles: seq<Txt>): bool { HasPayerRoleAt(roles, 0) }
opaque function HasPresenterRoleAt(roles: seq<Txt>, i: int): bool decreases |roles| - i {
  if i < 0 || i >= |roles| then false
  else EqU(roles[i], "acquirer") || EqU(roles[i], "wallet") || HasPresenterRoleAt(roles, i + 1)
}
opaque function HasPresenterRole(roles: seq<Txt>): bool { HasPresenterRoleAt(roles, 0) }
opaque function PairKey(presenter: Txt, payer: Txt): Txt { presenter + U("->") + payer }

// Case-id hash over UTF-16 code units, following the tool's arithmetic
// exactly: the running hash is an integer in [0, 2^32); each step xors
// the code unit into the low bits, multiplies by the FNV prime in
// double precision (products above 2^53 round to the nearest double,
// ties to even), and reduces modulo 2^32. The rounding is reproduced
// with exact integer arithmetic.
opaque function FnvStep(h: int, c: int): int
  requires 0 <= h < 4294967296
  ensures 0 <= FnvStep(h, c) < 4294967296
{
  var lo := h % 65536;
  var hi := h / 65536;
  var xlo := ((lo as bv16) ^ ((if 0 <= c < 65536 then c else c % 65536) as bv16)) as int;
  var x := hi * 65536 + xlo;
  var s := if x >= 2147483648 then x - 4294967296 else x;
  var p := s * 16777619;
  var a := if p < 0 then -p else p;
  var step := if a < 9007199254740992 then 1
              else if a < 18014398509481984 then 2
              else if a < 36028797018963968 then 4 else 8;
  var rem := a % step;
  var base := a - rem;
  var ra := if rem * 2 < step then base
            else if rem * 2 > step then base + step
            else if base % (2 * step) == 0 then base else base + step;
  var lo := ra % 65536;
  var hi := (ra - lo) / 65536;
  var m := (hi % 65536) * 65536 + lo;
  if p < 0 && m != 0 then 4294967296 - m else m
}
opaque function Fnv(s: Txt, i: int, h: int): int
  requires 0 <= h < 4294967296
  ensures 0 <= Fnv(s, i, h) < 4294967296
  decreases |s| - i
{
  if i < 0 || i >= |s| then h else Fnv(s, i + 1, FnvStep(h, s[i]))
}
opaque function PrefixHash(phase: Txt, pair: Txt): int
  ensures 0 <= PrefixHash(phase, pair) < 4294967296
{
  Fnv(pair, 0, FnvStep(Fnv(phase, 0, 2166136261), 124))
}
opaque function CaseIdFrom(prefix: int, kind: Txt, detail: Txt): Txt
  requires 0 <= prefix < 4294967296
{
  var h := Fnv(kind, 0, FnvStep(prefix, 124));
  var h := Fnv(detail, 0, FnvStep(h, 124));
  U("UAT-") + HexN(h, 8)
}
opaque function CaseId(phase: Txt, pair: Txt, kind: Txt, detail: Txt): Txt {
  CaseIdFrom(PrefixHash(phase, pair), kind, detail)
}
opaque function MakeCase(phase: Txt, pair: Txt, kind: Txt, verdict: Txt, rule: Txt,
                  detail: Txt, source: OptTxt): Case {
  Case(CaseId(phase, pair, kind, detail), phase, pair, kind, verdict, rule,
       SomeTxt(detail), source)
}

opaque function NegRules(): seq<Neg> {
  [Neg(U("bad_crc"), U("QRUAT-CRC-01"),
       U("EMVCo MPM v1.1 s4.4: CRC-16/CCITT-FALSE over the full payload")),
   Neg(U("bad_crc_excluding_6304"), U("QRUAT-CRC-02"),
       U("EMVCo MPM v1.1 s4.4: CRC input includes the literal 6304 tag-and-length; generators that omit it produce a wrong checksum")),
   Neg(U("missing_merchant_account_template"), U("QRUAT-TLV-01"),
       U("EMVCo MPM v1.1 s4.1: at least one merchant account information template in tags 26-51 is mandatory for MPM")),
   Neg(U("malformed_tag_62"), U("QRUAT-TLV-02"),
       U("EMVCo MPM v1.1 s4.3: additional data template tag 62 carries well-formed TLV subfields")),
   Neg(U("wrong_currency"), U("QRUAT-CCY-01"),
       U("EMVCo MPM v1.1 s3.1 tag 53 + profile-pinned ISO 4217 numeric code (RBF FJQR guidelines May 2026 participation rules; BCB BR Code manual v2.0.0 Table 1)")),
   Neg(U("static_payload_with_amount"), U("QRUAT-AMT-01"),
       U("BCB BR Code manual v2.0.0 Table 1: the static BR Code does not carry transaction amount; amount belongs to the dynamic payload"))]
}
opaque function NegTemplates(profile: Txt, negs: seq<Neg>): seq<Tmpl> decreases |negs| {
  if |negs| == 0 then []
  else if EqU(negs[0].mutation, "wrong_currency") && ProfileCurrency(profile) == NoTxt then
    NegTemplates(profile, negs[1..])
  else if EqU(negs[0].mutation, "static_payload_with_amount") && StaticAllowed(profile) then
    NegTemplates(profile, negs[1..])
  else
    [Tmpl(U("negative"), U("reject"), negs[0].rule, negs[0].mutation,
          SomeTxt(negs[0].source))]
    + NegTemplates(profile, negs[1..])
}
opaque function PayeeTemplates(outcomes: seq<Txt>): seq<Tmpl> decreases |outcomes| {
  if |outcomes| == 0 then []
  else
    [Tmpl(U("payee_name_outcome"), U("pass"), U("QRUAT-VOP-01"),
          U("payee-name check outcome: ") + outcomes[0], NoTxt)]
    + PayeeTemplates(outcomes[1..])
}
// Case templates for one domestic pair, in generation order; the pair and
// phase are filled in per pair, so the texts are built once per pack.
opaque function DomesticTemplates(profile: Txt, inc: Inc, negs: seq<Neg>): seq<Tmpl> {
  [Tmpl(U("positive_static"), U("pass"), U("QRUAT-POS-01"),
        U("static payload, no amount, full field set for the profile"), NoTxt),
   Tmpl(U("positive_dynamic"), U("pass"), U("QRUAT-POS-02"),
        U("dynamic payload with amount, unique reference"), NoTxt)]
  + NegTemplates(profile, negs)
  + (if inc.reversal then
       [Tmpl(U("reversal"), U("pass"), U("QRUAT-REV-01"),
             U("full reversal of a completed domestic payment"), NoTxt)] else [])
  + (if inc.refund then
       [Tmpl(U("refund"), U("pass"), U("QRUAT-RFD-01"),
             U("partial refund against a completed domestic payment"), NoTxt)] else [])
  + (if inc.dispute then
       [Tmpl(U("dispute"), U("pass"), U("QRUAT-DSP-01"),
             U("dispute lifecycle open, evidence, resolution on a completed domestic payment"), NoTxt)] else [])
  + (if inc.payee then
       PayeeTemplates([U("match"), U("close_match"), U("no_match"), U("not_possible")])
     else [])
}
opaque function CasesFromTemplatesAt(prefix: int, phase: Txt, pair: Txt,
                              tmpls: seq<Tmpl>, i: int, acc: seq<Case>): seq<Case>
  requires 0 <= prefix < 4294967296
  decreases |tmpls| - i
{
  if i < 0 || i >= |tmpls| then acc
  else
    var t := tmpls[i];
    CasesFromTemplatesAt(prefix, phase, pair, tmpls, i + 1,
      acc + [Case(CaseIdFrom(prefix, t.kind, t.detail), phase, pair, t.kind,
                  t.verdict, t.rule, SomeTxt(t.detail), t.source)])
}
opaque function CasesFromTemplates(phase: Txt, pair: Txt, tmpls: seq<Tmpl>): seq<Case> {
  CasesFromTemplatesAt(PrefixHash(phase, pair), phase, pair, tmpls, 0, [])
}
opaque function CasesForPair(profile: Txt, pair: Txt, inc: Inc, negs: seq<Neg>): seq<Case> {
  CasesFromTemplates(U("domestic"), pair, DomesticTemplates(profile, inc, negs))
}
opaque function IdsOf(cases: seq<Case>): seq<Txt> decreases |cases| {
  if |cases| == 0 then [] else [cases[0].id] + IdsOf(cases[1..])
}

opaque function GenPayersAt(presenter: Part, payers: seq<Part>, i: int, phase: Txt,
                     tmpls: seq<Tmpl>,
                     accM: seq<MatrixE>, accC: seq<Case>, accE: seq<Excl>)
  : (seq<MatrixE>, seq<Case>, seq<Excl>) decreases |payers| - i
{
  if i < 0 || i >= |payers| then (accM, accC, accE)
  else
    var payer := payers[i];
    if presenter.code == payer.code then
      GenPayersAt(presenter, payers, i + 1, phase, tmpls, accM, accC, accE)
    else if !HasPayerRole(payer.roles) || !HasPresenterRole(presenter.roles) then
      GenPayersAt(presenter, payers, i + 1, phase, tmpls, accM, accC,
                  accE + [Excl(PairKey(presenter.code, payer.code),
                                U("role_pair_cannot_transact"), U("domestic"))])
    else
      var pair := PairKey(presenter.code, payer.code);
      var cases := CasesFromTemplates(phase, pair, tmpls);
      GenPayersAt(presenter, payers, i + 1, phase, tmpls,
                  accM + [MatrixE(phase, pair, presenter.code, payer.code,
                                  IdsOf(cases))],
                  accC + cases, accE)
}
opaque function GenPresentersAt(parts: seq<Part>, i: int, all: seq<Part>, phase: Txt,
                         tmpls: seq<Tmpl>,
                         accM: seq<MatrixE>, accC: seq<Case>, accE: seq<Excl>)
  : (seq<MatrixE>, seq<Case>, seq<Excl>) decreases |parts| - i
{
  if i < 0 || i >= |parts| then (accM, accC, accE)
  else
    var next := GenPayersAt(parts[i], all, 0, phase, tmpls, accM, accC, accE);
    GenPresentersAt(parts, i + 1, all, phase, tmpls, next.0, next.1, next.2)
}
opaque function GenPresenters(parts: seq<Part>, all: seq<Part>, profile: Txt, inc: Inc,
                       negs: seq<Neg>): (seq<MatrixE>, seq<Case>, seq<Excl>)
{
  GenPresentersAt(parts, 0, all, U("domestic"), DomesticTemplates(profile, inc, negs), [], [], [])
}
opaque function SelfExcludedAt(parts: seq<Part>, i: int, acc: seq<Excl>): seq<Excl>
  decreases |parts| - i
{
  if i < 0 || i >= |parts| then acc
  else SelfExcludedAt(parts, i + 1,
                      acc + [Excl(PairKey(parts[i].code, parts[i].code),
                                  U("self_pair"), U("domestic"))])
}
opaque function SelfExcluded(parts: seq<Part>): seq<Excl> {
  SelfExcludedAt(parts, 0, [])
}

opaque function CrossTemplates(link: Txt): seq<Tmpl> {
  [Tmpl(U("positive_dynamic"), U("pass"), U("QRUAT-POS-03"),
        U("cross-border dynamic payment from foreign scheme ") + link +
        U(" acquired domestically"), NoTxt),
   Tmpl(U("negative"), U("reject"), U("QRUAT-CRC-01"),
        U("bad_crc on a cross-border payload"),
        SomeTxt(U("EMVCo MPM v1.1 s4.4: CRC-16/CCITT-FALSE over the full payload")))]
  + (if ProfileCurrency(link).SomeTxt? then
       [Tmpl(U("negative"), U("reject"), U("QRUAT-CCY-02"),
             U("foreign currency not convertible under the link agreement"),
             SomeTxt(U("cross-border linkage phase: currency handling per the linked scheme profile")))]
     else [])
}
opaque function CrossCases(link: Txt, pair: Txt): seq<Case> {
  CasesFromTemplates(U("cross_border"), pair, CrossTemplates(link))
}
opaque function CrossPresentersAt(link: Txt, phase: Txt, tmpls: seq<Tmpl>,
                           parts: seq<Part>, i: int,
                           accM: seq<MatrixE>, accC: seq<Case>)
  : (seq<MatrixE>, seq<Case>) decreases |parts| - i
{
  if i < 0 || i >= |parts| then (accM, accC)
  else if !HasPresenterRole(parts[i].roles) then
    CrossPresentersAt(link, phase, tmpls, parts, i + 1, accM, accC)
  else
    var pair := PairKey(parts[i].code, link);
    var cases := CasesFromTemplates(phase, pair, tmpls);
    CrossPresentersAt(link, phase, tmpls, parts, i + 1,
                      accM + [MatrixE(phase, pair, parts[i].code, link,
                                      IdsOf(cases))],
                      accC + cases)
}
opaque function CrossLinksAt(links: seq<Txt>, i: int, parts: seq<Part>,
                      accM: seq<MatrixE>, accC: seq<Case>)
  : (seq<MatrixE>, seq<Case>) decreases |links| - i
{
  if i < 0 || i >= |links| then (accM, accC)
  else
    var next := CrossPresentersAt(links[i], U("cross_border"), CrossTemplates(links[i]), parts, 0, accM, accC);
    CrossLinksAt(links, i + 1, parts, next.0, next.1)
}
opaque function CrossLinks(links: seq<Txt>, parts: seq<Part>): (seq<MatrixE>, seq<Case>) {
  CrossLinksAt(links, 0, parts, [], [])
}

opaque function CaseLe(a: Case, b: Case): bool { LexLe(a.id, b.id) }
opaque function MatrixLe(a: MatrixE, b: MatrixE): bool {
  var c := LexCmp(a.phase, b.phase);
  if c != 0 then c < 0 else LexLe(a.pair, b.pair)
}
opaque function ExclLe(a: Excl, b: Excl): bool { LexLe(a.pair, b.pair) }

// Counts per phase over the sorted cases; kind order is first appearance
// in that sorted order.
opaque function IncKC(acc: seq<KC>, kind: Txt, first: int): seq<KC> decreases |acc| {
  if |acc| == 0 then [KC(kind, 1, first)]
  else if acc[0].kind == kind then
    [KC(kind, acc[0].n + 1, if first < acc[0].first then first else acc[0].first)] + acc[1..]
  else [acc[0]] + IncKC(acc[1..], kind, first)
}
opaque function CountAt(cases: seq<Case>, ph: Txt, i: int, total: int, acc: seq<KC>)
  : (int, seq<KC>) decreases |cases| - i
{
  if i < 0 || i >= |cases| then (total, acc)
  else if cases[i].phase == ph then
    CountAt(cases, ph, i + 1, total + 1, IncKC(acc, cases[i].kind, i))
  else CountAt(cases, ph, i + 1, total, acc)
}
opaque function CountCases(cases: seq<Case>, ph: Txt): (int, seq<KC>) {
  CountAt(cases, ph, 0, 0, [])
}
opaque function KCLe(a: KC, b: KC): bool { a.first <= b.first }
opaque function KCEntries(kcs: seq<KC>): seq<OEntry> decreases |kcs| {
  if |kcs| == 0 then []
  else [OEntry(kcs[0].kind, OInt(kcs[0].n))] + KCEntries(kcs[1..])
}
opaque function CountsForPhase(ph: Txt, cases: seq<Case>): OVal {
  var counted := CountCases(cases, ph);
  OObj([OEntry(U("total"), OInt(counted.0)),
        OEntry(U("by_kind"), OObj(KCEntries(MergeSort(counted.1, KCLe))))])
}
opaque function CountsEntries(phases: seq<Txt>, cases: seq<Case>): seq<OEntry> decreases |phases| {
  if |phases| == 0 then []
  else [OEntry(phases[0], CountsForPhase(phases[0], cases))]
       + CountsEntries(phases[1..], cases)
}
opaque function ExitEntries(phases: seq<Txt>): seq<OEntry> decreases |phases| {
  if |phases| == 0 then []
  else
    [OEntry(phases[0],
            OObj([OEntry(U("all_mandatory_cases_passed"), OBool(true)),
                  OEntry(U("no_open_severity_1_defect"), OBool(true)),
                  OEntry(U("description"),
                         OStr(if EqU(phases[0], "domestic") then
                                U("Domestic interoperability exit: every mandatory domestic case passes and no severity-1 defect remains open before any cross-border linkage phase begins.")
                              else
                                U("Cross-border exit: every mandatory cross-border case passes and no severity-1 defect remains open before commercial expansion.")))]))]
    + ExitEntries(phases[1..])
}

opaque function TxtOVal(t: Txt): OVal { OStr(t) }
opaque function OptOVal(o: OptTxt): OVal { if o.SomeTxt? then OStr(o.s) else ONull }
opaque function CaseOVal(c: Case): OVal {
  OObj([OEntry(U("case_id"), OStr(c.id)),
        OEntry(U("phase"), OStr(c.phase)),
        OEntry(U("pair"), OStr(c.pair)),
        OEntry(U("kind"), OStr(c.kind)),
        OEntry(U("expected_verdict"), OStr(c.verdict)),
        OEntry(U("rule_ref"), OStr(c.rule)),
        OEntry(U("detail"), OptOVal(c.detail)),
        OEntry(U("source"), OptOVal(c.source))])
}
opaque function MatrixOVal(m: MatrixE): OVal {
  OObj([OEntry(U("phase"), OStr(m.phase)),
        OEntry(U("pair"), OStr(m.pair)),
        OEntry(U("presenter"), OStr(m.presenter)),
        OEntry(U("payer"), OStr(m.payer)),
        OEntry(U("case_ids"), OArr(MapDC(m.caseIds, TxtOVal)))])
}
opaque function ExclOVal(e: Excl): OVal {
  OObj([OEntry(U("pair"), OStr(e.pair)),
        OEntry(U("reason"), OStr(e.reason)),
        OEntry(U("phase"), OStr(e.phase))])
}

opaque function RefusalOVal(code: Txt, detail: Txt): OVal {
  OObj([OEntry(U("error"), OStr(LowerTxt(code))),
        OEntry(U("detail"), OStr(detail)),
        OEntry(U("domain_errors"),
               OArr([OObj([OEntry(U("code"), OStr(code)),
                           OEntry(U("text"), OStr(detail))])])),
        OEntry(U("scheme_profile"), ONull),
        OEntry(U("phases"), OArr([])),
        OEntry(U("matrix"), OArr([])),
        OEntry(U("cases"), OArr([])),
        OEntry(U("counts"), OObj([])),
        OEntry(U("excluded_pairs"), OArr([])),
        OEntry(U("exit_criteria"), OObj([]))])
}

opaque function SuccessOVal(profile: Txt, phases: seq<Txt>, matrix: seq<MatrixE>,
                     cases: seq<Case>, excluded: seq<Excl>): OVal {
  OObj([OEntry(U("scheme_profile"), OStr(profile)),
        OEntry(U("profile_currency"), OptOVal(ProfileCurrency(profile))),
        OEntry(U("phases"), OArr(MapDC(phases, TxtOVal))),
        OEntry(U("matrix"), OArr(MapDC(matrix, MatrixOVal))),
        OEntry(U("cases"), OArr(MapDC(cases, CaseOVal))),
        OEntry(U("counts"), OObj(CountsEntries(phases, cases))),
        OEntry(U("excluded_pairs"), OArr(MapDC(excluded, ExclOVal))),
        OEntry(U("excluded_pair_count"), OInt(|excluded|)),
        OEntry(U("exit_criteria"), OObj(ExitEntries(phases))),
        OEntry(U("case_id_scheme"),
               OStr(U("UAT- + FNV-1a-32 of (phase|pair|kind|detail); stable and content-derived"))),
        OEntry(U("participant_note"),
               OStr(U("Participant codes are pseudonymous; no real participant, merchant or account data is accepted or emitted. Negative cases are described as mutations, never emitted as live QR strings.")))])
}

opaque function ProfileV(pp: Val): Val { Get(pp, U("scheme_profile")) }
opaque function ParticipantsV(pp: Val): Val { Get(pp, U("participants")) }
opaque function LinkV(pp: Val): Val { Get(pp, U("link_profiles")) }
opaque function IncludeV(pp: Val): Val { Get(pp, U("include")) }
opaque function PhasesV(pp: Val): Val { Get(pp, U("phases")) }

opaque function Eval(pp: Val): OVal {
  if !pp.Obj? then
    RefusalOVal(U("INPUT_WRONG_TYPE"), U("policy parameters must be a plain object."))
  else
    var hash := HashWalk(pp, 1, 0);
    if hash.HBad? then
      RefusalOVal(hash.reason, U("input is not hashable: pp") + hash.detail + U("."))
    else
      var profileV := ProfileV(pp);
      if !(profileV.Str? && IsProfile(profileV.s)) then
        RefusalOVal(U("PROFILE_UNKNOWN"),
                    U("scheme_profile must be one of generic, fjqr, pix_brcode; got ") +
                    (if profileV.Str? then JsonTxt(Slice40(profileV.s))
                     else U("a non-string value")) + U("."))
      else
        var partsV := ParticipantsV(pp);
        if !(partsV.Arr? && |partsV.xs| >= 2) then
          RefusalOVal(U("PARTICIPANTS_INSUFFICIENT"),
                      U("participants must be an array of at least two participants; a UAT interoperability matrix over zero or one participant is undefined. Got length ") +
                      (if partsV.Arr? then IntTxt(|partsV.xs|) else U("null")) + U("."))
        else if |partsV.xs| > 50 then
          RefusalOVal(U("PARTICIPANTS_TOO_MANY"),
                      U("participants must not exceed 50 entries; the matrix grows with N x (N-1)."))
        else
          var partErr := ScanParticipants(partsV.xs, 0, []);
          if partErr.Err? then RefusalOVal(partErr.code, partErr.detail)
          else
            var linkV := LinkV(pp);
            var linkErr := LinkErr(linkV);
            if linkErr.Err? then RefusalOVal(linkErr.code, linkErr.detail)
            else
              var includeV := IncludeV(pp);
              var includeErr := IncludeErr(includeV);
              if includeErr.Err? then RefusalOVal(includeErr.code, includeErr.detail)
              else
                var phases := PhasesList(linkV);
                var phasesErr := PhasesErr(PhasesV(pp), phases);
                if phasesErr.Err? then RefusalOVal(phasesErr.code, phasesErr.detail)
                else
                  var parts := PartsOf(if partsV.Arr? then partsV.xs else []);
                  var domestic := GenPresenters(parts, parts, if profileV.Str? then profileV.s else [], IncludeOf(includeV), NegRules());
                  var cross := if IsGiven(linkV) then CrossLinks(LinksOf(linkV), parts)
                               else ([], []);
                  SuccessOVal(profileV.s, phases,
                              MergeSort(domestic.0 + cross.0, MatrixLe),
                              MergeSort(domestic.1 + cross.1, CaseLe),
                              MergeSort(SelfExcluded(parts) + domestic.2, ExclLe))
}

// The refusal the input earns, stated independently of the generation
// below: NoErr exactly when a pack is generated. Branch order and detail
// texts restate the tool's validation order.
opaque function RefusalErr(pp: Val): Err {
  if !pp.Obj? then
    Err(U("INPUT_WRONG_TYPE"), U("policy parameters must be a plain object."))
  else
    var hash := HashWalk(pp, 1, 0);
    if hash.HBad? then
      Err(hash.reason, U("input is not hashable: pp") + hash.detail + U("."))
    else
      var profileV := ProfileV(pp);
      if !(profileV.Str? && IsProfile(profileV.s)) then
        Err(U("PROFILE_UNKNOWN"),
            U("scheme_profile must be one of generic, fjqr, pix_brcode; got ") +
            (if profileV.Str? then JsonTxt(Slice40(profileV.s))
             else U("a non-string value")) + U("."))
      else
        var partsV := ParticipantsV(pp);
        if !(partsV.Arr? && |partsV.xs| >= 2) then
          Err(U("PARTICIPANTS_INSUFFICIENT"),
              U("participants must be an array of at least two participants; a UAT interoperability matrix over zero or one participant is undefined. Got length ") +
              (if partsV.Arr? then IntTxt(|partsV.xs|) else U("null")) + U("."))
        else if |partsV.xs| > 50 then
          Err(U("PARTICIPANTS_TOO_MANY"),
              U("participants must not exceed 50 entries; the matrix grows with N x (N-1)."))
        else
          var partErr := ScanParticipants(partsV.xs, 0, []);
          if partErr.Err? then partErr
          else
            var linkErr := LinkErr(LinkV(pp));
            if linkErr.Err? then linkErr
            else
              var includeErr := IncludeErr(IncludeV(pp));
              if includeErr.Err? then includeErr
              else
                var phasesErr := PhasesErr(PhasesV(pp), PhasesList(LinkV(pp)));
                if phasesErr.Err? then phasesErr else NoErr
}

// Pack components for a successful input, named for the field properties.
opaque function SuccessPhases(pp: Val): seq<Txt> { PhasesList(LinkV(pp)) }
opaque function SuccessParts(pp: Val): seq<Part> {
  PartsOf(if ParticipantsV(pp).Arr? then ParticipantsV(pp).xs else [])
}
opaque function SuccessDomestic(pp: Val): (seq<MatrixE>, seq<Case>, seq<Excl>) {
  GenPresenters(SuccessParts(pp), SuccessParts(pp),
                if ProfileV(pp).Str? then ProfileV(pp).s else [],
                IncludeOf(IncludeV(pp)), NegRules())
}
opaque function SuccessCross(pp: Val): (seq<MatrixE>, seq<Case>) {
  if IsGiven(LinkV(pp)) then CrossLinks(LinksOf(LinkV(pp)), SuccessParts(pp))
  else ([], [])
}
opaque function SuccessMatrix(pp: Val): seq<MatrixE> {
  MergeSort(SuccessDomestic(pp).0 + SuccessCross(pp).0, MatrixLe)
}
opaque function SuccessCases(pp: Val): seq<Case> {
  MergeSort(SuccessDomestic(pp).1 + SuccessCross(pp).1, CaseLe)
}
opaque function SuccessExcluded(pp: Val): seq<Excl> {
  MergeSort(SelfExcluded(SuccessParts(pp)) + SuccessDomestic(pp).2, ExclLe)
}

method TwinCompute(pp: Val) returns (o: OVal)
  ensures o.OObj? && |o.fs| == (if RefusalErr(pp).Err? then 10 else 11)
  ensures RefusalErr(pp).Err? ==> o.fs[0] == OEntry(U("error"), OStr(LowerTxt(RefusalErr(pp).code)))
  ensures RefusalErr(pp).Err? ==> o.fs[1] == OEntry(U("detail"), OStr(RefusalErr(pp).detail))
  ensures RefusalErr(pp).Err? ==> o.fs[2] == OEntry(U("domain_errors"), OArr([OObj([OEntry(U("code"), OStr(RefusalErr(pp).code)), OEntry(U("text"), OStr(RefusalErr(pp).detail))])]))
  ensures RefusalErr(pp).Err? ==> o.fs[3] == OEntry(U("scheme_profile"), ONull)
  ensures RefusalErr(pp).Err? ==> o.fs[4] == OEntry(U("phases"), OArr([]))
  ensures RefusalErr(pp).Err? ==> o.fs[5] == OEntry(U("matrix"), OArr([]))
  ensures RefusalErr(pp).Err? ==> o.fs[6] == OEntry(U("cases"), OArr([]))
  ensures RefusalErr(pp).Err? ==> o.fs[7] == OEntry(U("counts"), OObj([]))
  ensures RefusalErr(pp).Err? ==> o.fs[8] == OEntry(U("excluded_pairs"), OArr([]))
  ensures RefusalErr(pp).Err? ==> o.fs[9] == OEntry(U("exit_criteria"), OObj([]))
  ensures !RefusalErr(pp).Err? ==> o.fs[0] == OEntry(U("scheme_profile"), OStr(if ProfileV(pp).Str? then ProfileV(pp).s else []))
  ensures !RefusalErr(pp).Err? ==> o.fs[1] == OEntry(U("profile_currency"), OptOVal(ProfileCurrency(if ProfileV(pp).Str? then ProfileV(pp).s else [])))
  ensures !RefusalErr(pp).Err? ==> o.fs[2] == OEntry(U("phases"), OArr(MapDC(SuccessPhases(pp), TxtOVal)))
  ensures !RefusalErr(pp).Err? ==> o.fs[3] == OEntry(U("matrix"), OArr(MapDC(SuccessMatrix(pp), MatrixOVal)))
  ensures !RefusalErr(pp).Err? ==> o.fs[4] == OEntry(U("cases"), OArr(MapDC(SuccessCases(pp), CaseOVal)))
  ensures !RefusalErr(pp).Err? ==> o.fs[5] == OEntry(U("counts"), OObj(CountsEntries(SuccessPhases(pp), SuccessCases(pp))))
  ensures !RefusalErr(pp).Err? ==> o.fs[6] == OEntry(U("excluded_pairs"), OArr(MapDC(SuccessExcluded(pp), ExclOVal)))
  ensures !RefusalErr(pp).Err? ==> o.fs[7] == OEntry(U("excluded_pair_count"), OInt(|SuccessExcluded(pp)|))
  ensures !RefusalErr(pp).Err? ==> o.fs[8] == OEntry(U("exit_criteria"), OObj(ExitEntries(SuccessPhases(pp))))
  ensures !RefusalErr(pp).Err? ==> o.fs[9] == OEntry(U("case_id_scheme"), OStr(U("UAT- + FNV-1a-32 of (phase|pair|kind|detail); stable and content-derived")))
  ensures !RefusalErr(pp).Err? ==> o.fs[10] == OEntry(U("participant_note"), OStr(U("Participant codes are pseudonymous; no real participant, merchant or account data is accepted or emitted. Negative cases are described as mutations, never emitted as live QR strings.")))
{
  reveal Eval, RefusalErr, RefusalOVal, SuccessOVal, SuccessPhases, SuccessParts,
         SuccessDomestic, SuccessCross, SuccessMatrix, SuccessCases, SuccessExcluded;
  o := Eval(pp);
}

// Concrete pins for the elementary helpers shared by the body and the
// field properties, so a change to a helper is caught by the verifier.
lemma PinsTextEqLex() {
  reveal EqU, EqUAt, LexCmp, LexCmpAt, LexLe, ContainsTxt, ContainsAt;
  EqURefl("generic"); EqUIff(U("nope"), "generic"); UInj("nope", "generic");
  assert EqU(U("generic"), "generic") && !EqU(U("nope"), "generic");
  assert EqU([119, 97, 108, 108, 101, 116], "wallet") && !EqU([119, 97, 108, 108, 101, 117], "wallet");
  assert LexCmp([97, 98, 99], [97, 98, 100]) == -1;
  assert LexCmp([97, 98], [97, 98, 99]) == -1;
  assert LexCmp([97, 98, 99], [97, 98, 99]) == 0;
  assert LexCmp([98], [97]) == 1;
  assert LexCmp([], []) == 0 && LexCmp([], [97]) == -1 && LexCmp([97], []) == 1;
  assert LexLe([97], [97]) && !LexLe([98], [97]);
  UInj("a", "b");
  assert ContainsAt([U("a"), U("b")], U("b"), 1);
  assert ContainsTxt([U("a"), U("b")], U("b"));
  assert ContainsAt([U("a")], U("b"), 1) == false;
  assert !ContainsTxt([U("a")], U("b"));
}

lemma PinsTextLower() {
  reveal LowerTxt;
  assert LowerTxt([]) == [];
  assert LowerTxt([69]) == [101];
  assert LowerTxt([80, 69]) == [112, 101];
  assert LowerTxt([89, 80, 69]) == [121, 112, 101];
  assert LowerTxt([84, 89, 80, 69]) == [116, 121, 112, 101];
  assert LowerTxt([95, 84, 89, 80, 69]) == [95, 116, 121, 112, 101];
  assert LowerTxt([71, 95, 84, 89, 80, 69]) == [103, 95, 116, 121, 112, 101];
  assert LowerTxt([78, 71, 95, 84, 89, 80, 69]) == [110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([79, 78, 71, 95, 84, 89, 80, 69]) == [111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([82, 79, 78, 71, 95, 84, 89, 80, 69]) == [114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([87, 82, 79, 78, 71, 95, 84, 89, 80, 69]) == [119, 114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([95, 87, 82, 79, 78, 71, 95, 84, 89, 80, 69]) == [95, 119, 114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([84, 95, 87, 82, 79, 78, 71, 95, 84, 89, 80, 69]) == [116, 95, 119, 114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([85, 84, 95, 87, 82, 79, 78, 71, 95, 84, 89, 80, 69]) == [117, 116, 95, 119, 114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([80, 85, 84, 95, 87, 82, 79, 78, 71, 95, 84, 89, 80, 69]) == [112, 117, 116, 95, 119, 114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([78, 80, 85, 84, 95, 87, 82, 79, 78, 71, 95, 84, 89, 80, 69]) == [110, 112, 117, 116, 95, 119, 114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([73, 78, 80, 85, 84, 95, 87, 82, 79, 78, 71, 95, 84, 89, 80, 69]) == [105, 110, 112, 117, 116, 95, 119, 114, 111, 110, 103, 95, 116, 121, 112, 101];
  assert LowerTxt([65, 98, 67, 57, 95]) == [97, 98, 99, 57, 95];
}

lemma PinsTextNumbers() {
  reveal NatTxt, IntTxt, HexN;
  ULen("-"); UAt("-", 0);
  assert IntTxt(0) == [48] && IntTxt(42) == [52, 50] && IntTxt(-7) == [45, 55];
  assert IntTxt(199000) == [49, 57, 57, 48, 48, 48];
  assert HexN(255, 2) == [102, 102] && HexN(0, 8) == [48, 48, 48, 48, 48, 48, 48, 48];
  assert HexN(3735928559, 8) == [100, 101, 97, 100, 98, 101, 101, 102];
}

lemma PinsTextJsonEscapes() {
  reveal JsonTxt, JsonFrom, HexN;
  ULen("\""); UAt("\"", 0);
  ULen("\\\"");
  UAt("\\\"", 0);
  UAt("\\\"", 1);
  assert U("\\\"") == [92, 34];
  ULen("\\\\");
  UAt("\\\\", 0);
  UAt("\\\\", 1);
  assert U("\\\\") == [92, 92];
  ULen("\\b");
  UAt("\\b", 0);
  UAt("\\b", 1);
  assert U("\\b") == [92, 98];
  ULen("\\t");
  UAt("\\t", 0);
  UAt("\\t", 1);
  assert U("\\t") == [92, 116];
  ULen("\\n");
  UAt("\\n", 0);
  UAt("\\n", 1);
  assert U("\\n") == [92, 110];
  ULen("\\f");
  UAt("\\f", 0);
  UAt("\\f", 1);
  assert U("\\f") == [92, 102];
  ULen("\\r");
  UAt("\\r", 0);
  UAt("\\r", 1);
  assert U("\\r") == [92, 114];
  ULen("\\u00");
  UAt("\\u00", 0);
  UAt("\\u00", 1);
  UAt("\\u00", 2);
  UAt("\\u00", 3);
  assert U("\\u00") == [92, 117, 48, 48];
  ULen("\\u");
  UAt("\\u", 0);
  UAt("\\u", 1);
  assert U("\\u") == [92, 117];
}

lemma PinsTextJson() {
  reveal U, JsonTxt, JsonFrom, HexN;
  assert JsonTxt([97, 98]) == [34, 97, 98, 34];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 10) == [];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 9) == [92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 8) == [92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 7) == [92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 6) == [92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 5) == [92, 114, 92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 4) == [92, 116, 92, 114, 92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 3) == [92, 110, 92, 116, 92, 114, 92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 2) == [92, 92, 92, 110, 92, 116, 92, 114, 92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 1) == [92, 34, 92, 92, 92, 110, 92, 116, 92, 114, 92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonFrom([97, 34, 92, 10, 9, 13, 8, 12, 1, 31], 0) == [97, 92, 34, 92, 92, 92, 110, 92, 116, 92, 114, 92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102];
  assert JsonTxt([97, 34, 92, 10, 9, 13, 8, 12, 1, 31]) == [34, 97, 92, 34, 92, 92, 92, 110, 92, 116, 92, 114, 92, 98, 92, 102, 92, 117, 48, 48, 48, 49, 92, 117, 48, 48, 49, 102, 34];
  assert JsonFrom([55296], 1) == [];
  assert JsonFrom([55296], 0) == [92, 117, 100, 56, 48, 48];
  assert JsonTxt([55296]) == [34, 92, 117, 100, 56, 48, 48, 34];
  assert JsonTxt([56320]) == [34, 92, 117, 100, 99, 48, 48, 34];
  assert JsonTxt([55357, 56832]) == [34, 55357, 56832, 34];
}

lemma PinsTextSlice() {
  reveal Slice40;
  assert Slice40([1, 2, 3]) == [1, 2, 3];
  assert Slice40([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45]) == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40];
}

lemma PinsHash() {
  reveal NumBad, ParseNum, ParseExp, ScanDigits, ScanExp, Pow10, EqU, EqUAt,
         HashWalk, HashWalkSeq, HashWalkSeqSmall, HashWalkEntries,
         HashWalkEntriesSmall, SortEntries, EntryLe, LexCmp, LexCmpAt, LexLe,
         MergeSort, MergeDC, MergeSeq, FirstGEIn, FirstGTIn, IntTxt, NatTxt;
  assert Pow10(0) == 1;
  assert Pow10(1) == 10;
  assert Pow10(2) == 100;
  assert Pow10(3) == 1000;
  assert Pow10(4) == 10000;
  assert Pow10(5) == 100000;
  assert Pow10(6) == 1000000;
  assert Pow10(7) == 10000000;
  assert Pow10(8) == 100000000;
  assert Pow10(9) == 1000000000;
  assert Pow10(10) == 10000000000;
  assert Pow10(11) == 100000000000;
  assert Pow10(12) == 1000000000000;
  assert Pow10(13) == 10000000000000;
  assert Pow10(14) == 100000000000000;
  assert Pow10(15) == 1000000000000000;
  assert Pow10(16) == 10000000000000000;
  assert Pow10(17) == 100000000000000000;
  assert Pow10(18) == 1000000000000000000;
  assert Pow10(19) == 10000000000000000000;
  assert Pow10(20) == 100000000000000000000;
  assert Pow10(21) == 1000000000000000000000;
  assert NumBad([78, 97, 78]) == SomeTxt(U("non_finite"));
  assert NumBad([73, 110, 102, 105, 110, 105, 116, 121]) == SomeTxt(U("non_finite"));
  assert NumBad([45, 73, 110, 102, 105, 110, 105, 116, 121]) == SomeTxt(U("non_finite"));
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 16, 9007199254740991, 16) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 15, 900719925474099, 15) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 14, 90071992547409, 14) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 13, 9007199254740, 13) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 12, 900719925474, 12) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 11, 90071992547, 11) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 10, 9007199254, 10) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 9, 900719925, 9) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 8, 90071992, 8) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 7, 9007199, 7) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 6, 900719, 6) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 5, 90071, 5) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 4, 9007, 4) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 3, 900, 3) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 2, 90, 2) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 1, 9, 1) == (9007199254740991, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49], 0, 0, 0) == (9007199254740991, 16, 16);
  assert ParseNum([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49]) == POk(9007199254740991, 16, 0, 0);
  assert NumBad([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 49]) == NoTxt;
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 16, 9007199254740992, 16) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 15, 900719925474099, 15) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 14, 90071992547409, 14) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 13, 9007199254740, 13) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 12, 900719925474, 12) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 11, 90071992547, 11) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 10, 9007199254, 10) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 9, 900719925, 9) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 8, 90071992, 8) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 7, 9007199, 7) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 6, 900719, 6) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 5, 90071, 5) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 4, 9007, 4) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 3, 900, 3) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 2, 90, 2) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 1, 9, 1) == (9007199254740992, 16, 16);
  assert ScanDigits([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 0, 0, 0) == (9007199254740992, 16, 16);
  assert ParseNum([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50]) == POk(9007199254740992, 16, 0, 0);
  assert NumBad([57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50]) == SomeTxt(U("unsafe_integer"));
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 17, 9007199254740992, 16) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 16, 900719925474099, 15) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 15, 90071992547409, 14) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 14, 9007199254740, 13) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 13, 900719925474, 12) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 12, 90071992547, 11) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 11, 9007199254, 10) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 10, 900719925, 9) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 9, 90071992, 8) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 8, 9007199, 7) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 7, 900719, 6) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 6, 90071, 5) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 5, 9007, 4) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 4, 900, 3) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 3, 90, 2) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 2, 9, 1) == (9007199254740992, 16, 17);
  assert ScanDigits([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50], 1, 0, 0) == (9007199254740992, 16, 17);
  assert ParseNum([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50]) == POk(9007199254740992, 16, 0, 0);
  assert NumBad([45, 57, 48, 48, 55, 49, 57, 57, 50, 53, 52, 55, 52, 48, 57, 57, 50]) == SomeTxt(U("unsafe_integer"));
  assert ParseNum([49, 46, 53]) == POk(15, 2, 1, 0);
  assert NumBad([49, 46, 53]) == NoTxt;
  assert ParseNum([45, 48]) == POk(0, 1, 0, 0);
  assert NumBad([45, 48]) == NoTxt;
  assert ParseNum([49, 101, 50]) == POk(1, 1, 0, 2);
  assert NumBad([49, 101, 50]) == NoTxt;
  assert ParseNum([49, 101, 50, 49]) == POk(1, 1, 0, 21);
  assert NumBad([49, 101, 50, 49]) == SomeTxt(U("unsafe_integer"));
  assert NumBad([48, 46, 48, 48, 48, 48, 48, 48, 49]) == NoTxt && NumBad([55]) == NoTxt;
  assert HashWalk(Num([49]), 505, 0) ==
    HBad(U("REFUSED_INPUT_HASH_LIMIT"), U(": too_deep"), 0);
  assert HashWalk(Num([49]), 504, 199000) ==
    HBad(U("REFUSED_INPUT_HASH_LIMIT"), U(": too_many_values"), 199001);
  assert HashWalk(Num([49]), 1, 198999) == HOk(199000);
  assert HashWalk(Num([78, 97, 78]), 2, 2) ==
    HBad(U("REFUSED_INPUT_UNSAFE_NUMBER"), U(": ") + U("non_finite"), 3);
  assert HashWalkSeqSmall([Num([49]), Num([78, 97, 78])], 1, 2, 0, 1) ==
    HBad(U("REFUSED_INPUT_UNSAFE_NUMBER"), U("[") + IntTxt(1) + U("]") + (U(": ") + U("non_finite")), 3);
  assert HashWalkSeqSmall([Num([49]), Num([78, 97, 78])], 1, 1, 0, 0) ==
    HBad(U("REFUSED_INPUT_UNSAFE_NUMBER"), U("[") + IntTxt(1) + U("]") + (U(": ") + U("non_finite")), 3);
  assert HashWalk(Arr([Num([49]), Num([78, 97, 78])]), 1, 0) ==
    HBad(U("REFUSED_INPUT_UNSAFE_NUMBER"), U("[") + IntTxt(1) + U("]") + (U(": ") + U("non_finite")), 3);
  assert EntryLe(Entry([122], Null), Entry([97], Null)) == false;
  assert EntryLe(Entry([97], Null), Entry([122], Null)) == true;
  assert MergeSeq([Entry([122], Num([78, 97, 78]))], [Entry([97], Num([49]))], EntryLe)
    == [Entry([97], Num([49])), Entry([122], Num([78, 97, 78]))];
  assert MergeSort([Entry([122], Num([78, 97, 78]))], EntryLe)
    == [Entry([122], Num([78, 97, 78]))];
  assert MergeSort([Entry([97], Num([49]))], EntryLe)
    == [Entry([97], Num([49]))];
  assert MergeDC([Entry([122], Num([78, 97, 78]))], [Entry([97], Num([49]))], EntryLe)
    == [Entry([97], Num([49])), Entry([122], Num([78, 97, 78]))];
  assert [Entry([122], Num([78, 97, 78])), Entry([97], Num([49]))][..1]
    == [Entry([122], Num([78, 97, 78]))];
  assert [Entry([122], Num([78, 97, 78])), Entry([97], Num([49]))][1..]
    == [Entry([97], Num([49]))];
  assert MergeSort([Entry([122], Num([78, 97, 78])), Entry([97], Num([49]))], EntryLe)
    == [Entry([97], Num([49])), Entry([122], Num([78, 97, 78]))];
  assert SortEntries([Entry([122], Num([78, 97, 78])), Entry([97], Num([49]))])
    == [Entry([97], Num([49])), Entry([122], Num([78, 97, 78]))];
  assert HashWalkEntriesSmall([Entry([97], Num([49])), Entry([122], Num([78, 97, 78]))], 1, 2, 1) ==
    HBad(U("REFUSED_INPUT_UNSAFE_NUMBER"), U(".") + [122] + (U(": ") + U("non_finite")), 3);
  assert HashWalk(Obj([Entry([122], Num([78, 97, 78])), Entry([97], Num([49]))]), 1, 0) ==
    HBad(U("REFUSED_INPUT_UNSAFE_NUMBER"), U(".") + [122] + (U(": ") + U("non_finite")), 3);
  EqURefl("object");
  assert HashWalk(Other(U("object"), [Entry([97], Num([78, 97, 78]))]), 1, 0).HBad?;
  EqUIff(U("function"), "object"); UInj("function", "object");
  assert HashWalk(Other(U("function"), []), 1, 0) == HOk(1);
  assert HashWalk(Str([120]), 1, 0) == HOk(1);
}

lemma PinsProfileScan() {
  reveal IsProfile, ProfileCurrency, StaticAllowed, IsRole, IsIncludeKey,
         HasPayerRole, HasPayerRoleAt, HasPresenterRole, HasPresenterRoleAt,
         PhasesList, Toggle, IncludeOf, IsGiven, Get, GetAt, PartsOf, PartOf,
         RolesOf, LinksOf, ScanRoles, ScanParticipants, ScanLinks, LinkErr,
         IncludeErr, IncludeEntryBad, ScanInclude, ScanIncludeAt, PhasesErr,
         ScanPhases, ContainsTxt, ContainsAt, EqU, EqUAt, JsonTxt, JsonFrom,
         HexN, IntTxt, NatTxt;
  EqURefl("generic"); EqURefl("fjqr"); EqURefl("pix_brcode");
  EqUIff(U("nope"), "generic"); EqUIff(U("nope"), "fjqr"); EqUIff(U("nope"), "pix_brcode");
  UInj("nope", "generic"); UInj("nope", "fjqr"); UInj("nope", "pix_brcode");
  assert IsProfile(U("generic")) && IsProfile(U("fjqr")) && IsProfile(U("pix_brcode"));
  assert !IsProfile(U("nope"));
  EqUIff(U("generic"), "fjqr"); EqUIff(U("generic"), "pix_brcode");
  UInj("generic", "fjqr"); UInj("generic", "pix_brcode"); UInj("fjqr", "pix_brcode");
  EqURefl("fjqr");
  assert ProfileCurrency(U("fjqr")) == SomeTxt(U("242"));
  assert ProfileCurrency(U("pix_brcode")) == SomeTxt(U("986"));
  assert ProfileCurrency(U("generic")) == NoTxt;
  assert StaticAllowed(U("generic")) && StaticAllowed(U("fjqr"));
  assert !StaticAllowed(U("pix_brcode"));
  EqURefl("issuer"); EqURefl("acquirer"); EqURefl("wallet"); EqURefl("aggregator");
  EqUIff(U("nope"), "issuer"); EqUIff(U("nope"), "acquirer");
  EqUIff(U("nope"), "wallet"); EqUIff(U("nope"), "aggregator");
  UInj("nope", "issuer"); UInj("nope", "acquirer");
  UInj("nope", "wallet"); UInj("nope", "aggregator");
  assert IsRole(U("issuer")) && IsRole(U("acquirer")) && IsRole(U("wallet"))
      && IsRole(U("aggregator")) && !IsRole(U("nope"));
  EqURefl("reversal"); EqURefl("refund"); EqURefl("dispute"); EqURefl("payee_name_outcome");
  assert IsIncludeKey(U("reversal")) && IsIncludeKey(U("payee_name_outcome"));
  EqUIff(U("nope"), "reversal"); EqUIff(U("nope"), "refund");
  EqUIff(U("nope"), "dispute"); EqUIff(U("nope"), "payee_name_outcome");
  UInj("nope", "reversal"); UInj("nope", "refund");
  UInj("nope", "dispute"); UInj("nope", "payee_name_outcome");
  assert !IsIncludeKey(U("nope"));
  EqUIff(U("aggregator"), "issuer"); EqUIff(U("aggregator"), "wallet");
  EqUIff(U("acquirer"), "issuer"); EqUIff(U("acquirer"), "wallet");
  EqUIff(U("issuer"), "acquirer"); EqUIff(U("issuer"), "wallet");
  UInj("aggregator", "issuer"); UInj("aggregator", "wallet");
  UInj("acquirer", "issuer"); UInj("acquirer", "wallet");
  UInj("issuer", "acquirer"); UInj("issuer", "wallet");
  assert HasPayerRoleAt([U("aggregator"), U("wallet")], 1);
  assert HasPayerRole([U("aggregator"), U("wallet")]);
  assert HasPayerRole([U("issuer")]);
  assert HasPayerRoleAt([U("acquirer"), U("aggregator")], 1) == false;
  assert !HasPayerRole([U("acquirer"), U("aggregator")]);
  assert HasPresenterRole([U("acquirer")]) && HasPresenterRole([U("wallet")]);
  assert HasPresenterRoleAt([U("issuer"), U("aggregator")], 1) == false;
  assert !HasPresenterRole([U("issuer"), U("aggregator")]);
  assert Get(Obj([Entry(U("a"), Bool(true)), Entry(U("a"), Bool(false))]), U("a")) == Bool(false);
  UInj("a", "b");
  assert Get(Obj([Entry(U("a"), Bool(true))]), U("b")) == Missing;
  assert Get(Null, U("a")) == Missing;
  assert IsGiven(Bool(false)) && !IsGiven(Missing) && !IsGiven(Null);
  assert PhasesList(Missing) == [U("domestic")];
  assert PhasesList(Null) == [U("domestic")];
  assert PhasesList(Arr([])) == [U("domestic"), U("cross_border")];
  UInj("reversal", "refund"); UInj("reversal", "dispute");
  UInj("reversal", "payee_name_outcome");
  assert IncludeOf(Obj([Entry(U("reversal"), Bool(true))])) == Inc(true, false, false, false);
  assert IncludeOf(Missing) == Inc(false, false, false, false);
  assert RolesOf([Str(U("issuer"))]) == [U("issuer")];
  assert [Str(U("wallet")), Str(U("issuer"))][1..] == [Str(U("issuer"))];
  assert RolesOf([Str(U("wallet")), Str(U("issuer"))]) == [U("wallet"), U("issuer")];
  assert RolesOf([Str(U("fjqr"))]) == [U("fjqr")];
  assert LinksOf(Arr([Str(U("fjqr"))])) == [U("fjqr")];
  assert LinksOf(Missing) == [];
  UInj("code", "roles");
  assert Get(Obj([Entry(U("code"), Str(U("A"))),
                     Entry(U("roles"), Arr([Str(U("wallet"))]))]), U("code"))
    == Str(U("A"));
  assert Get(Obj([Entry(U("code"), Str(U("A"))),
                     Entry(U("roles"), Arr([Str(U("wallet"))]))]), U("roles"))
    == Arr([Str(U("wallet"))]);
  assert RolesOf([Str(U("wallet"))]) == [U("wallet")];
  assert PartOf(Obj([Entry(U("code"), Str(U("A"))),
                     Entry(U("roles"), Arr([Str(U("wallet"))]))]))
    == Part(U("A"), [U("wallet")]);
  assert PartsOf([Obj([Entry(U("code"), Str(U("A"))),
                        Entry(U("roles"), Arr([Str(U("wallet"))]))])])
    == [Part(U("A"), [U("wallet")])];
  ULen("A"); ULen("B");
  assert ScanRoles([Str(U("wallet"))], 0, 0, U("A")) == NoErr;
  assert ScanRoles([Str(U("issuer"))], 0, 1, U("B")) == NoErr;
  UInj("A", "B");
  assert ContainsAt([U("A")], U("B"), 1) == false;
  assert ContainsTxt([U("A")], U("B")) == false;
  assert ContainsTxt([], U("A")) == false;
  assert Get(Obj([Entry(U("code"), Str(U("B"))),
                     Entry(U("roles"), Arr([Str(U("issuer"))]))]), U("code"))
    == Str(U("B"));
  assert Get(Obj([Entry(U("code"), Str(U("B"))),
                     Entry(U("roles"), Arr([Str(U("issuer"))]))]), U("roles"))
    == Arr([Str(U("issuer"))]);
  assert Get(Obj([Entry(U("code"), Str(U("A"))),
                     Entry(U("roles"), Arr([Str(U("wallet"))]))]), U("code"))
    == Str(U("A"));
  assert Get(Obj([Entry(U("code"), Str(U("A"))),
                     Entry(U("roles"), Arr([Str(U("wallet"))]))]), U("roles"))
    == Arr([Str(U("wallet"))]);
  assert ScanParticipants([Obj([Entry(U("code"), Str(U("A"))),
                                 Entry(U("roles"), Arr([Str(U("wallet"))]))]),
                           Obj([Entry(U("code"), Str(U("B"))),
                                 Entry(U("roles"), Arr([Str(U("issuer"))]))])], 2,
                          [U("A"), U("B")])
    == NoErr;
  assert ScanParticipants([Obj([Entry(U("code"), Str(U("A"))),
                                 Entry(U("roles"), Arr([Str(U("wallet"))]))]),
                           Obj([Entry(U("code"), Str(U("B"))),
                                 Entry(U("roles"), Arr([Str(U("issuer"))]))])], 1, [U("A")])
    == NoErr;
  assert [] + [U("A")] == [U("A")];
  assert [Obj([Entry(U("code"), Str(U("A"))),
                Entry(U("roles"), Arr([Str(U("wallet"))]))]),
          Obj([Entry(U("code"), Str(U("B"))),
                Entry(U("roles"), Arr([Str(U("issuer"))]))])][0]
    == Obj([Entry(U("code"), Str(U("A"))),
            Entry(U("roles"), Arr([Str(U("wallet"))]))]);
  assert ScanParticipants([Obj([Entry(U("code"), Str(U("A"))),
                                 Entry(U("roles"), Arr([Str(U("wallet"))]))]),
                           Obj([Entry(U("code"), Str(U("B"))),
                                 Entry(U("roles"), Arr([Str(U("issuer"))]))])], 0, [])
    == NoErr;
  assert ScanParticipants([Obj([Entry(U("code"), Str(U("A"))),
                                 Entry(U("roles"), Arr([Str(U("wallet"))]))]),
                           Obj([Entry(U("code"), Str(U("A"))),
                                 Entry(U("roles"), Arr([Str(U("wallet"))]))])], 0, [])
    == Err(U("PARTICIPANT_DUPLICATE"),
           U("participants[") + IntTxt(1) + U("] repeats code ") + JsonTxt(U("A")) +
           U("; participant codes must be unique."));
  assert ScanParticipants([Obj([Entry(U("code"), Str([])),
                                 Entry(U("roles"), Arr([Str(U("wallet"))]))])], 0, [])
    == Err(U("PARTICIPANT_MALFORMED"),
           U("participants[") + IntTxt(0) +
           U("] must be an object carrying a non-empty pseudonymous code string of at most 64 characters."));
  assert ScanParticipants([Obj([Entry(U("code"), Str(U("A"))),
                                 Entry(U("roles"), Arr([]))])], 0, [])
    == Err(U("PARTICIPANT_ROLES_MISSING"),
           U("participants[") + IntTxt(0) + U("] (") + U("A") +
           U(") must declare between one and 4 roles from issuer, acquirer, wallet, aggregator."));
  assert ScanParticipants([Obj([Entry(U("code"), Str(U("A"))),
                                 Entry(U("roles"), Arr([Str(U("nope"))]))])], 0, [])
    == Err(U("ROLE_UNKNOWN"),
           U("participants[") + IntTxt(0) + U("] (") + U("A") +
           U(") declares an unknown role at roles[") + IntTxt(0) +
           U("]; roles must be from issuer, acquirer, wallet, aggregator."));
  assert LinkErr(Missing) == NoErr && LinkErr(Null) == NoErr;
  assert ScanLinks([Str(U("fjqr"))], 0) == NoErr;
  assert LinkErr(Arr([Str(U("fjqr"))])) == NoErr;
  assert LinkErr(Arr([])) == Err(U("LINK_PROFILES_MALFORMED"),
    U("link_profiles, when given, must be an array of one to 3 foreign scheme profile ids."));
  assert LinkErr(Arr([Str(U("nope"))])) == Err(U("PROFILE_UNKNOWN"),
    U("link_profiles[") + IntTxt(0) +
    U("] is not a known scheme profile; known: generic, fjqr, pix_brcode."));
  assert IncludeErr(Missing) == NoErr;
  assert IncludeEntryBad(Entry(U("reversal"), Bool(true))) == false;
  assert ScanIncludeAt([Entry(U("reversal"), Bool(true))], 1) == NoErr;
  assert ScanInclude([Entry(U("reversal"), Bool(true))]) == NoErr;
  assert IncludeErr(Obj([Entry(U("reversal"), Bool(true))])) == NoErr;
  assert IncludeErr(Obj([Entry(U("nope"), Bool(true))])) == Err(U("INCLUDE_MALFORMED"),
    U("include may carry only the boolean toggles reversal, refund, dispute, payee_name_outcome."));
  assert IncludeErr(Obj([Entry(U("reversal"), Num([49]))])) == Err(U("INCLUDE_MALFORMED"),
    U("include may carry only the boolean toggles reversal, refund, dispute, payee_name_outcome."));
  assert IncludeErr(Arr([])) == Err(U("INCLUDE_MALFORMED"),
    U("include, when given, must be an object of boolean toggles."));
  assert PhasesErr(Missing, [U("domestic")]) == NoErr;
  assert ContainsTxt([U("domestic")], U("domestic"));
  assert ScanPhases([Str(U("domestic"))], [U("domestic")]) == NoErr;
  assert PhasesErr(Arr([Str(U("domestic"))]), [U("domestic")]) == NoErr;
  UInj("cross_border", "domestic");
  assert ContainsAt([U("domestic")], U("cross_border"), 1) == false;
  assert ContainsTxt([U("domestic")], U("cross_border")) == false;
  assert ScanPhases([Str(U("cross_border"))], [U("domestic")])
    == Err(U("PHASE_UNKNOWN"),
           U("phases may name only domestic and cross_border; cross_border requires link_profiles."));
  assert PhasesErr(Arr([Str(U("cross_border"))]), [U("domestic")])
    == Err(U("PHASE_UNKNOWN"),
           U("phases may name only domestic and cross_border; cross_border requires link_profiles."));
  assert ContainsAt([U("domestic"), U("cross_border")], U("cross_border"), 1);
  assert ContainsTxt([U("domestic"), U("cross_border")], U("cross_border"));
  assert ScanPhases([Str(U("cross_border"))], [U("domestic"), U("cross_border")]) == NoErr;
  assert [Str(U("domestic")), Str(U("cross_border"))][1..] == [Str(U("cross_border"))];
  assert ScanPhases([Str(U("domestic")), Str(U("cross_border"))],
                    [U("domestic"), U("cross_border")]) == NoErr;
  assert PhasesErr(Arr([Str(U("domestic")), Str(U("cross_border"))]),
                   [U("domestic"), U("cross_border")]) == NoErr;  assert ScanParticipants([Obj([Entry(U("code"), Str([97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97, 97])),
                                 Entry(U("roles"), Arr([Str(U("wallet"))]))])], 0, [])
    == Err(U("PARTICIPANT_MALFORMED"),
           U("participants[") + IntTxt(0) +
           U("] must be an object carrying a non-empty pseudonymous code string of at most 64 characters."));
  assert LinkErr(Arr([Str(U("generic")), Str(U("fjqr")), Str(U("pix_brcode")),
                      Str(U("generic"))]))
    == Err(U("LINK_PROFILES_MALFORMED"),
           U("link_profiles, when given, must be an array of one to 3 foreign scheme profile ids."));
  assert PhasesErr(Arr([Str(U("domestic")), Str(U("cross_border")),
                        Str(U("domestic"))]),
                   [U("domestic"), U("cross_border")])
    == Err(U("PHASE_UNKNOWN"),
           U("phases, when given, must be an array naming only domestic and cross_border."));
}


// One hash step at a time: the initial step, a step whose double
// product rounds at a tie, and a step from zero.
lemma PinsFnvStepInitial() ensures FnvStep(2166136261, 100) == 3775669364 {
  reveal FnvStep;
}
lemma PinsFnvStepTie() ensures FnvStep(901749037, 124) == 3986578052 {
  reveal FnvStep;
}
lemma PinsFnvStepZero() ensures FnvStep(0, 97) == 1627429043 {
  reveal FnvStep;
}

lemma PinsGen() {
  reveal NegRules, NegTemplates, PayeeTemplates, DomesticTemplates,
         CrossTemplates, CasesFromTemplates, CasesFromTemplatesAt, CasesForPair,
         CrossCases, PairKey, IdsOf, SelfExcluded, SelfExcludedAt,
         GenPayersAt, GenPresentersAt, GenPresenters, CrossPresentersAt,
         CrossLinksAt, CrossLinks, HasPayerRole, HasPayerRoleAt,
         HasPresenterRole, HasPresenterRoleAt, EqU, EqUAt, ProfileCurrency,
         StaticAllowed, MergeSort, MergeDC, MergeSeq, FirstGEIn, FirstGTIn,
         CaseLe, MatrixLe, ExclLe, LexCmp, LexCmpAt, LexLe, IncKC, CountAt,
         CountCases, KCLe, KCEntries, CountsForPhase, CountsEntries,
         ExitEntries, TxtOVal, OptOVal, CaseOVal, MatrixOVal, ExclOVal,
         RefusalOVal, SuccessOVal, MapSeq, MapDC, LowerTxt;
  EqURefl("generic"); EqURefl("fjqr"); EqURefl("pix_brcode");
  EqUIff(U("generic"), "fjqr"); EqUIff(U("generic"), "pix_brcode");
  UInj("generic", "fjqr"); UInj("generic", "pix_brcode"); UInj("fjqr", "pix_brcode");
  assert |NegRules()| == 6;
  assert NegRules()[0].mutation == U("bad_crc")
      && NegRules()[0].rule == U("QRUAT-CRC-01");
  ULen("EMVCo MPM v1.1 s4.4: CRC-16/CCITT-FALSE over the full payload");
  assert |NegRules()[0].source| == 61;
  assert NegRules()[4].mutation == U("wrong_currency")
      && NegRules()[4].rule == U("QRUAT-CCY-01");
  assert NegRules()[5].mutation == U("static_payload_with_amount")
      && NegRules()[5].rule == U("QRUAT-AMT-01");
  // Negative templates per profile: generic drops wrong_currency and
  // static_payload_with_amount, fjqr keeps wrong_currency, pix keeps both.
  EqURefl("wrong_currency"); EqURefl("static_payload_with_amount");
  EqURefl("bad_crc"); EqURefl("bad_crc_excluding_6304");
  EqURefl("missing_merchant_account_template"); EqURefl("malformed_tag_62");
  EqUIff(U("bad_crc"), "wrong_currency");
  EqUIff(U("bad_crc"), "static_payload_with_amount");
  EqUIff(U("bad_crc_excluding_6304"), "wrong_currency");
  EqUIff(U("bad_crc_excluding_6304"), "static_payload_with_amount");
  EqUIff(U("missing_merchant_account_template"), "wrong_currency");
  EqUIff(U("missing_merchant_account_template"), "static_payload_with_amount");
  EqUIff(U("malformed_tag_62"), "wrong_currency");
  EqUIff(U("malformed_tag_62"), "static_payload_with_amount");
  EqUIff(U("wrong_currency"), "static_payload_with_amount");
  EqUIff(U("static_payload_with_amount"), "wrong_currency");
  UInj("bad_crc", "wrong_currency"); UInj("bad_crc", "static_payload_with_amount");
  UInj("bad_crc_excluding_6304", "wrong_currency");
  UInj("bad_crc_excluding_6304", "static_payload_with_amount");
  UInj("missing_merchant_account_template", "wrong_currency");
  UInj("missing_merchant_account_template", "static_payload_with_amount");
  UInj("malformed_tag_62", "wrong_currency");
  UInj("malformed_tag_62", "static_payload_with_amount");
  UInj("wrong_currency", "static_payload_with_amount");
  UInj("static_payload_with_amount", "wrong_currency");
  assert |NegTemplates(U("generic"), NegRules()[6..])| == 0;
  assert |NegTemplates(U("generic"), NegRules()[5..])| == 0;
  assert |NegTemplates(U("generic"), NegRules()[4..])| == 0;
  assert |NegTemplates(U("generic"), NegRules()[3..])| == 1;
  assert |NegTemplates(U("generic"), NegRules()[2..])| == 2;
  assert |NegTemplates(U("generic"), NegRules()[1..])| == 3;
  assert |NegTemplates(U("generic"), NegRules())| == 4;
  assert |NegTemplates(U("fjqr"), NegRules()[5..])| == 0;
  assert |NegTemplates(U("fjqr"), NegRules()[4..])| == 1;
  assert |NegTemplates(U("fjqr"), NegRules()[3..])| == 2;
  assert |NegTemplates(U("fjqr"), NegRules()[2..])| == 3;
  assert |NegTemplates(U("fjqr"), NegRules()[1..])| == 4;
  assert |NegTemplates(U("fjqr"), NegRules())| == 5;
  assert |NegTemplates(U("pix_brcode"), NegRules()[5..])| == 1;
  assert |NegTemplates(U("pix_brcode"), NegRules()[4..])| == 2;
  assert |NegTemplates(U("pix_brcode"), NegRules()[3..])| == 3;
  assert |NegTemplates(U("pix_brcode"), NegRules()[2..])| == 4;
  assert |NegTemplates(U("pix_brcode"), NegRules()[1..])| == 5;
  assert |NegTemplates(U("pix_brcode"), NegRules())| == 6;
  assert NegTemplates(U("pix_brcode"), NegRules())[4].detail == U("wrong_currency");
  assert NegTemplates(U("pix_brcode"), NegRules())[5].detail
    == U("static_payload_with_amount");
  assert |DomesticTemplates(U("generic"), Inc(false, false, false, false), NegRules())| == 6;
  assert |PayeeTemplates([U("not_possible")])| == 1;
  assert |PayeeTemplates([U("no_match"), U("not_possible")])| == 2;
  assert |PayeeTemplates([U("close_match"), U("no_match"), U("not_possible")])| == 3;
  assert |PayeeTemplates([U("match"), U("close_match"), U("no_match"), U("not_possible")])| == 4;
  assert |DomesticTemplates(U("generic"), Inc(true, true, true, true), NegRules())| == 13;
  assert DomesticTemplates(U("generic"), Inc(false, false, false, false), NegRules())[0].kind
    == U("positive_static");
  assert DomesticTemplates(U("generic"), Inc(false, false, false, false), NegRules())[0].detail
    == U("static payload, no amount, full field set for the profile");
  assert DomesticTemplates(U("generic"), Inc(true, false, false, false), NegRules())[6].kind
    == U("reversal");
  assert |CrossTemplates(U("generic"))| == 2;
  assert |CrossTemplates(U("fjqr"))| == 3;
  assert CrossTemplates(U("fjqr"))[2].rule == U("QRUAT-CCY-02");
  assert PairKey(U("A"), U("B")) == U("A") + U("->") + U("B");
  assert SelfExcludedAt([Part(U("A"), []), Part(U("B"), [])], 2,
    [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic")),
     Excl(U("B") + U("->") + U("B"), U("self_pair"), U("domestic"))])
    == [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic")),
        Excl(U("B") + U("->") + U("B"), U("self_pair"), U("domestic"))];
  assert SelfExcludedAt([Part(U("A"), []), Part(U("B"), [])], 1,
    [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic"))])
    == [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic")),
        Excl(U("B") + U("->") + U("B"), U("self_pair"), U("domestic"))];
  assert [] + [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic"))]
    == [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic"))];
  assert SelfExcludedAt([Part(U("A"), []), Part(U("B"), [])], 0, [])
    == [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic")),
        Excl(U("B") + U("->") + U("B"), U("self_pair"), U("domestic"))];
  assert SelfExcluded([Part(U("A"), []), Part(U("B"), [])])
    == [Excl(U("A") + U("->") + U("A"), U("self_pair"), U("domestic")),
        Excl(U("B") + U("->") + U("B"), U("self_pair"), U("domestic"))];
  assert MergeSeq([1, 3], [1, 2], (a: int, b: int) => a <= b) == [1, 1, 2, 3];
  assert MergeDC([3], [1], (a: int, b: int) => a <= b) == [1, 3];
  assert [3, 1][..1] == [3] && [3, 1][1..] == [1];
  assert MergeSort([3], (a: int, b: int) => a <= b) == [3];
  assert MergeSort([1], (a: int, b: int) => a <= b) == [1];
  assert MergeSort([3, 1], (a: int, b: int) => a <= b) == [1, 3];
  assert MergeDC([2], [1], (a: int, b: int) => a <= b) == [1, 2];
  assert [2, 1][..1] == [2] && [2, 1][1..] == [1];
  assert MergeSort([2], (a: int, b: int) => a <= b) == [2];
  assert MergeSort([2, 1], (a: int, b: int) => a <= b) == [1, 2];
  assert [3, 1, 2, 1][..2] == [3, 1] && [3, 1, 2, 1][2..] == [2, 1];
  assert MergeDC([1, 3], [1, 2], (a: int, b: int) => a <= b) == [1, 1, 2, 3];
  assert MergeSort([3, 1, 2, 1], (a: int, b: int) => a <= b) == [1, 1, 2, 3];
  assert CaseLe(Case([85, 65, 84, 45, 97], [], [], [], [], [], NoTxt, NoTxt),
                Case([85, 65, 84, 45, 98], [], [], [], [], [], NoTxt, NoTxt));
  assert MatrixLe(MatrixE([99, 114, 111, 115, 115, 95, 98, 111, 114, 100, 101, 114], [90], [], [], []),
                  MatrixE([100, 111, 109, 101, 115, 116, 105, 99], [65], [], [], []));
  assert ExclLe(Excl([65, 45, 62, 65], [], []), Excl([66, 45, 62, 66], [], []));
  // Counts: first-appearance kind order over the given case order.
  assert IncKC([], U("negative"), 0) == [KC(U("negative"), 1, 0)];
  UInj("negative", "positive_static");
  assert IncKC([], U("positive_static"), 1) == [KC(U("positive_static"), 1, 1)];
  assert IncKC([KC(U("negative"), 1, 0)], U("positive_static"), 1)
    == [KC(U("negative"), 1, 0), KC(U("positive_static"), 1, 1)];
  UInj("domestic", "cross_border");
  assert IncKC([KC(U("negative"), 1, 0), KC(U("positive_static"), 1, 1)],
               U("negative"), 2)
    == [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)];
  assert CountAt([Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("positive_static"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("cross_border"), [], U("negative"), [], [], NoTxt, NoTxt)], U("domestic"), 4, 3,
                 [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)])
    == (3, [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)]);
  assert CountAt([Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("positive_static"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("cross_border"), [], U("negative"), [], [], NoTxt, NoTxt)], U("domestic"), 3, 3,
                 [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)])
    == (3, [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)]);
  assert CountAt([Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("positive_static"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("cross_border"), [], U("negative"), [], [], NoTxt, NoTxt)], U("domestic"), 2, 2,
                 [KC(U("negative"), 1, 0), KC(U("positive_static"), 1, 1)])
    == (3, [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)]);
  assert CountAt([Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("positive_static"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("cross_border"), [], U("negative"), [], [], NoTxt, NoTxt)], U("domestic"), 1, 1, [KC(U("negative"), 1, 0)])
    == (3, [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)]);
  assert CountCases([Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("positive_static"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("cross_border"), [], U("negative"), [], [], NoTxt, NoTxt)], U("domestic"))
    == (3, [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)]);
  assert KCLe(KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1));
  assert MergeSeq([KC(U("negative"), 2, 0)], [KC(U("positive_static"), 1, 1)], KCLe)
    == [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)];
  assert MergeDC([KC(U("negative"), 2, 0)], [KC(U("positive_static"), 1, 1)], KCLe)
    == [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)];
  assert MergeSort([KC(U("negative"), 2, 0)], KCLe) == [KC(U("negative"), 2, 0)];
  assert MergeSort([KC(U("positive_static"), 1, 1)], KCLe)
    == [KC(U("positive_static"), 1, 1)];
  assert MergeSort([KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)], KCLe)
    == [KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)];
  assert KCEntries([KC(U("positive_static"), 1, 1)])
    == [OEntry(U("positive_static"), OInt(1))];
  assert KCEntries([KC(U("negative"), 2, 0), KC(U("positive_static"), 1, 1)])
    == [OEntry(U("negative"), OInt(2)), OEntry(U("positive_static"), OInt(1))];
  assert CountsEntries([U("domestic")],
    [Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("positive_static"), [], [], NoTxt, NoTxt),
     Case([], U("domestic"), [], U("negative"), [], [], NoTxt, NoTxt),
     Case([], U("cross_border"), [], U("negative"), [], [], NoTxt, NoTxt)])
    == [OEntry(U("domestic"),
               OObj([OEntry(U("total"), OInt(3)),
                     OEntry(U("by_kind"),
                            OObj([OEntry(U("negative"), OInt(2)),
                                  OEntry(U("positive_static"), OInt(1))]))]))];
  EqURefl("domestic");
  assert ExitEntries([]) == [];
  assert ExitEntries([U("domestic")])
    == [OEntry(U("domestic"),
               OObj([OEntry(U("all_mandatory_cases_passed"), OBool(true)),
                     OEntry(U("no_open_severity_1_defect"), OBool(true)),
                     OEntry(U("description"),
                            OStr(U("Domestic interoperability exit: every mandatory domestic case passes and no severity-1 defect remains open before any cross-border linkage phase begins.")))]))];
  assert CaseOVal(Case(U("UAT-x"), U("domestic"), U("A->B"), U("negative"),
                       U("reject"), U("QRUAT-CRC-01"), SomeTxt(U("bad_crc")), NoTxt))
    == OObj([OEntry(U("case_id"), OStr(U("UAT-x"))),
             OEntry(U("phase"), OStr(U("domestic"))),
             OEntry(U("pair"), OStr(U("A->B"))),
             OEntry(U("kind"), OStr(U("negative"))),
             OEntry(U("expected_verdict"), OStr(U("reject"))),
             OEntry(U("rule_ref"), OStr(U("QRUAT-CRC-01"))),
             OEntry(U("detail"), OStr(U("bad_crc"))),
             OEntry(U("source"), ONull)]);
  assert MapSeq([U("UAT-x")], TxtOVal) == [OStr(U("UAT-x"))];
  assert MapDC([U("UAT-x")], TxtOVal) == [OStr(U("UAT-x"))];
  assert MatrixOVal(MatrixE(U("domestic"), U("A->B"), U("A"), U("B"), [U("UAT-x")]))
    == OObj([OEntry(U("phase"), OStr(U("domestic"))),
             OEntry(U("pair"), OStr(U("A->B"))),
             OEntry(U("presenter"), OStr(U("A"))),
             OEntry(U("payer"), OStr(U("B"))),
             OEntry(U("case_ids"), OArr([OStr(U("UAT-x"))]))]);
  assert ExclOVal(Excl(U("A->A"), U("self_pair"), U("domestic")))
    == OObj([OEntry(U("pair"), OStr(U("A->A"))),
             OEntry(U("reason"), OStr(U("self_pair"))),
             OEntry(U("phase"), OStr(U("domestic")))]);
  assert RefusalOVal(U("INPUT_WRONG_TYPE"), U("detail text"))
    == OObj([OEntry(U("error"), OStr(LowerTxt(U("INPUT_WRONG_TYPE")))),
             OEntry(U("detail"), OStr(U("detail text"))),
             OEntry(U("domain_errors"),
                    OArr([OObj([OEntry(U("code"), OStr(U("INPUT_WRONG_TYPE"))),
                                OEntry(U("text"), OStr(U("detail text")))])])),
             OEntry(U("scheme_profile"), ONull),
             OEntry(U("phases"), OArr([])),
             OEntry(U("matrix"), OArr([])),
             OEntry(U("cases"), OArr([])),
             OEntry(U("counts"), OObj([])),
             OEntry(U("excluded_pairs"), OArr([])),
             OEntry(U("exit_criteria"), OObj([]))]);
}

// A non-object input is refused with the stated code and detail, and the
// refusal fields are empty pack fields.
lemma WitnessRefusal() {
  reveal RefusalErr, Eval, RefusalOVal;
  var o := Eval(Null);
  assert RefusalErr(Null)
    == Err(U("INPUT_WRONG_TYPE"), U("policy parameters must be a plain object."));
  assert o.OObj? && |o.fs| == 10;
  assert o.fs[0] == OEntry(U("error"), OStr(LowerTxt(U("INPUT_WRONG_TYPE"))));
  assert o.fs[1] == OEntry(U("detail"),
                           OStr(U("policy parameters must be a plain object.")));
  assert o.fs[3] == OEntry(U("scheme_profile"), ONull);
  assert o.fs[6] == OEntry(U("cases"), OArr([]));
}

lemma CasesFromTemplatesAtLength(prefix: int, phase: Txt, pair: Txt,
                                 tmpls: seq<Tmpl>, i: int, acc: seq<Case>)
  requires 0 <= i <= |tmpls| && 0 <= prefix < 4294967296
  ensures |CasesFromTemplatesAt(prefix, phase, pair, tmpls, i, acc)|
          == |acc| + (|tmpls| - i)
  decreases |tmpls| - i
{
  reveal CasesFromTemplatesAt;
  if i < |tmpls| {
    CasesFromTemplatesAtLength(prefix, phase, pair, tmpls, i + 1,
      acc + [Case(CaseIdFrom(prefix, tmpls[i].kind, tmpls[i].detail), phase, pair,
                  tmpls[i].kind, tmpls[i].verdict, tmpls[i].rule,
                  SomeTxt(tmpls[i].detail), tmpls[i].source)]);
  }
}
lemma IdsOfLength(cases: seq<Case>) ensures |IdsOf(cases)| == |cases|
  decreases |cases|
{
  reveal IdsOf;
  if |cases| > 0 { IdsOfLength(cases[1..]); }
}

// A wallet presenter against an issuer payer generates one matrix entry
// with six domestic cases; the reverse pair and self pairs are excluded.
lemma WitnessSuccess() {
  reveal GenPresenters, GenPresentersAt, GenPayersAt, CasesFromTemplates,
         CasesFromTemplatesAt, DomesticTemplates, NegTemplates, NegRules,
         HasPayerRole, HasPayerRoleAt, HasPresenterRole, HasPresenterRoleAt,
         EqU, EqUAt, ProfileCurrency, StaticAllowed, PairKey, IdsOf,
         CrossLinks, CrossLinksAt, CrossPresentersAt, CrossTemplates;
  EqURefl("generic"); EqURefl("wallet"); EqURefl("issuer"); EqURefl("acquirer");
  EqUIff(U("generic"), "fjqr"); EqUIff(U("generic"), "pix_brcode");
  UInj("generic", "fjqr"); UInj("generic", "pix_brcode");
  UInj("A", "B");
  var parts := [Part(U("A"), [U("wallet")]), Part(U("B"), [U("issuer")])];
  EqURefl("wrong_currency"); EqURefl("static_payload_with_amount");
  EqURefl("bad_crc"); EqURefl("bad_crc_excluding_6304");
  EqURefl("missing_merchant_account_template"); EqURefl("malformed_tag_62");
  EqUIff(U("bad_crc"), "wrong_currency");
  EqUIff(U("bad_crc"), "static_payload_with_amount");
  EqUIff(U("bad_crc_excluding_6304"), "wrong_currency");
  EqUIff(U("bad_crc_excluding_6304"), "static_payload_with_amount");
  EqUIff(U("missing_merchant_account_template"), "wrong_currency");
  EqUIff(U("missing_merchant_account_template"), "static_payload_with_amount");
  EqUIff(U("malformed_tag_62"), "wrong_currency");
  EqUIff(U("malformed_tag_62"), "static_payload_with_amount");
  EqUIff(U("wrong_currency"), "static_payload_with_amount");
  EqUIff(U("static_payload_with_amount"), "wrong_currency");
  UInj("bad_crc", "wrong_currency"); UInj("bad_crc", "static_payload_with_amount");
  UInj("bad_crc_excluding_6304", "wrong_currency");
  UInj("bad_crc_excluding_6304", "static_payload_with_amount");
  UInj("missing_merchant_account_template", "wrong_currency");
  UInj("missing_merchant_account_template", "static_payload_with_amount");
  UInj("malformed_tag_62", "wrong_currency");
  UInj("malformed_tag_62", "static_payload_with_amount");
  UInj("wrong_currency", "static_payload_with_amount");
  UInj("static_payload_with_amount", "wrong_currency");
  assert |NegTemplates(U("generic"), NegRules()[6..])| == 0;
  assert |NegTemplates(U("generic"), NegRules()[5..])| == 0;
  assert |NegTemplates(U("generic"), NegRules()[4..])| == 0;
  assert |NegTemplates(U("generic"), NegRules()[3..])| == 1;
  assert |NegTemplates(U("generic"), NegRules()[2..])| == 2;
  assert |NegTemplates(U("generic"), NegRules()[1..])| == 3;
  assert |NegTemplates(U("generic"), NegRules())| == 4;
  var tmpls := DomesticTemplates(U("generic"), Inc(false, false, false, false),
                                 NegRules());
  assert |tmpls| == 6;
  var pair := U("A") + U("->") + U("B");
  var cases := CasesFromTemplates(U("domestic"), pair, tmpls);
  CasesFromTemplatesAtLength(PrefixHash(U("domestic"), pair), U("domestic"),
                             pair, tmpls, 0, []);
  assert |cases| == 6;
  IdsOfLength(cases);
  assert |IdsOf(cases)| == 6;
  var entry := MatrixE(U("domestic"), pair, U("A"), U("B"), IdsOf(cases));
  assert parts[0] == Part(U("A"), [U("wallet")]);
  assert parts[1] == Part(U("B"), [U("issuer")]);
  assert HasPayerRole([U("issuer")]) && HasPayerRole([U("wallet")]);
  assert HasPresenterRole([U("wallet")]);
  EqUIff(U("issuer"), "acquirer"); EqUIff(U("issuer"), "wallet");
  UInj("issuer", "acquirer"); UInj("issuer", "wallet");
  assert HasPresenterRoleAt([U("issuer")], 1) == false;
  assert HasPresenterRole([U("issuer")]) == false;
  assert [] + [Excl(U("B") + U("->") + U("A"),
                    U("role_pair_cannot_transact"), U("domestic"))]
    == [Excl(U("B") + U("->") + U("A"), U("role_pair_cannot_transact"),
             U("domestic"))];
  assert PairKey(U("A"), U("B")) == pair;
  assert PairKey(U("B"), U("A")) == U("B") + U("->") + U("A");
  assert [] + [entry] == [entry] && [] + cases == cases;
  assert GenPayersAt(parts[0], parts, 2, U("domestic"), tmpls, [entry], cases, [])
    == ([entry], cases, []);
  assert GenPayersAt(parts[0], parts, 1, U("domestic"), tmpls, [], [], [])
    == ([entry], cases, []);
  assert GenPayersAt(parts[0], parts, 0, U("domestic"), tmpls, [], [], [])
    == ([entry], cases, []);
  assert GenPayersAt(parts[1], parts, 2, U("domestic"), tmpls, [entry], cases,
                     [Excl(U("B") + U("->") + U("A"),
                           U("role_pair_cannot_transact"), U("domestic"))])
    == ([entry], cases,
        [Excl(U("B") + U("->") + U("A"), U("role_pair_cannot_transact"),
              U("domestic"))]);
  assert GenPayersAt(parts[1], parts, 1, U("domestic"), tmpls, [entry], cases, [])
    == ([entry], cases, []);
  assert GenPayersAt(parts[1], parts, 0, U("domestic"), tmpls, [entry], cases, [])
    == ([entry], cases,
        [Excl(U("B") + U("->") + U("A"), U("role_pair_cannot_transact"),
              U("domestic"))]);
  assert GenPresentersAt(parts, 1, parts, U("domestic"), tmpls, [entry], cases, [])
    == ([entry], cases,
        [Excl(U("B") + U("->") + U("A"), U("role_pair_cannot_transact"),
              U("domestic"))]);
  assert GenPresentersAt(parts, 0, parts, U("domestic"), tmpls, [], [], [])
    == ([entry], cases,
        [Excl(U("B") + U("->") + U("A"), U("role_pair_cannot_transact"),
              U("domestic"))]);
  var domestic := GenPresenters(parts, parts, U("generic"),
                                Inc(false, false, false, false), NegRules());
  assert |domestic.0| == 1;
  assert domestic.0[0].pair == U("A") + U("->") + U("B");
  assert domestic.0[0].presenter == U("A") && domestic.0[0].payer == U("B");
  assert |domestic.0[0].caseIds| == 6;
  assert |domestic.1| == 6;
  assert tmpls[0].kind == U("positive_static");
  assert tmpls[0].detail
    == U("static payload, no amount, full field set for the profile");
  assert domestic.2
    == [Excl(U("B") + U("->") + U("A"), U("role_pair_cannot_transact"),
             U("domestic"))];
  EqURefl("fjqr");
  assert ProfileCurrency(U("fjqr")) == SomeTxt(U("242"));
  var crossTmpls := CrossTemplates(U("fjqr"));
  assert |crossTmpls| == 3;
  var crossPair := U("A") + U("->") + U("fjqr");
  var crossCases := CasesFromTemplates(U("cross_border"), crossPair, crossTmpls);
  CasesFromTemplatesAtLength(PrefixHash(U("cross_border"), crossPair),
                             U("cross_border"), crossPair, crossTmpls, 0, []);
  assert |crossCases| == 3;
  IdsOfLength(crossCases);
  var crossEntry := MatrixE(U("cross_border"), crossPair, U("A"), U("fjqr"),
                            IdsOf(crossCases));
  assert CrossPresentersAt(U("fjqr"), U("cross_border"), crossTmpls, parts, 2,
                           [crossEntry], crossCases)
    == ([crossEntry], crossCases);
  assert CrossPresentersAt(U("fjqr"), U("cross_border"), crossTmpls, parts, 1,
                           [crossEntry], crossCases)
    == ([crossEntry], crossCases);
  assert PairKey(U("A"), U("fjqr")) == crossPair;
  assert [] + [crossEntry] == [crossEntry] && [] + crossCases == crossCases;
  assert CrossPresentersAt(U("fjqr"), U("cross_border"), crossTmpls, parts, 0,
                           [], [])
    == ([crossEntry], crossCases);
  assert CrossLinksAt([U("fjqr")], 1, parts, [crossEntry], crossCases)
    == ([crossEntry], crossCases);
  assert CrossLinksAt([U("fjqr")], 0, parts, [], [])
    == ([crossEntry], crossCases);
  var cross := CrossLinks([U("fjqr")], parts);
  assert |cross.0| == 1;
  assert cross.0[0].pair == U("A") + U("->") + U("fjqr");
  assert |cross.1| == 3;
}

method TwinComputeFull(pp: Val) returns (o: OVal)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Val)
{
  var o := TwinCompute(pp);
  assert o.OObj? && |o.fs| == (if RefusalErr(pp).Err? then 10 else 11);
  assert RefusalErr(pp).Err? ==> o.fs[0] == OEntry(U("error"), OStr(LowerTxt(RefusalErr(pp).code)));
  assert RefusalErr(pp).Err? ==> o.fs[1] == OEntry(U("detail"), OStr(RefusalErr(pp).detail));
  assert RefusalErr(pp).Err? ==> o.fs[2] == OEntry(U("domain_errors"), OArr([OObj([OEntry(U("code"), OStr(RefusalErr(pp).code)), OEntry(U("text"), OStr(RefusalErr(pp).detail))])]));
  assert RefusalErr(pp).Err? ==> o.fs[3] == OEntry(U("scheme_profile"), ONull);
  assert RefusalErr(pp).Err? ==> o.fs[4] == OEntry(U("phases"), OArr([]));
  assert RefusalErr(pp).Err? ==> o.fs[5] == OEntry(U("matrix"), OArr([]));
  assert RefusalErr(pp).Err? ==> o.fs[6] == OEntry(U("cases"), OArr([]));
  assert RefusalErr(pp).Err? ==> o.fs[7] == OEntry(U("counts"), OObj([]));
  assert RefusalErr(pp).Err? ==> o.fs[8] == OEntry(U("excluded_pairs"), OArr([]));
  assert RefusalErr(pp).Err? ==> o.fs[9] == OEntry(U("exit_criteria"), OObj([]));
  assert !RefusalErr(pp).Err? ==> o.fs[0] == OEntry(U("scheme_profile"), OStr(if ProfileV(pp).Str? then ProfileV(pp).s else []));
  assert !RefusalErr(pp).Err? ==> o.fs[1] == OEntry(U("profile_currency"), OptOVal(ProfileCurrency(if ProfileV(pp).Str? then ProfileV(pp).s else [])));
  assert !RefusalErr(pp).Err? ==> o.fs[2] == OEntry(U("phases"), OArr(MapDC(SuccessPhases(pp), TxtOVal)));
  assert !RefusalErr(pp).Err? ==> o.fs[3] == OEntry(U("matrix"), OArr(MapDC(SuccessMatrix(pp), MatrixOVal)));
  assert !RefusalErr(pp).Err? ==> o.fs[4] == OEntry(U("cases"), OArr(MapDC(SuccessCases(pp), CaseOVal)));
  assert !RefusalErr(pp).Err? ==> o.fs[5] == OEntry(U("counts"), OObj(CountsEntries(SuccessPhases(pp), SuccessCases(pp))));
  assert !RefusalErr(pp).Err? ==> o.fs[6] == OEntry(U("excluded_pairs"), OArr(MapDC(SuccessExcluded(pp), ExclOVal)));
  assert !RefusalErr(pp).Err? ==> o.fs[7] == OEntry(U("excluded_pair_count"), OInt(|SuccessExcluded(pp)|));
  assert !RefusalErr(pp).Err? ==> o.fs[8] == OEntry(U("exit_criteria"), OObj(ExitEntries(SuccessPhases(pp))));
  assert !RefusalErr(pp).Err? ==> o.fs[9] == OEntry(U("case_id_scheme"), OStr(U("UAT- + FNV-1a-32 of (phase|pair|kind|detail); stable and content-derived")));
  assert !RefusalErr(pp).Err? ==> o.fs[10] == OEntry(U("participant_note"), OStr(U("Participant codes are pseudonymous; no real participant, merchant or account data is accepted or emitted. Negative cases are described as mutations, never emitted as live QR strings.")));
}
