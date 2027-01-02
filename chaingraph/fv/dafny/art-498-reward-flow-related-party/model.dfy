// Dafny model of compute() for art-498-reward-flow-related-party.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals (each input number is a double; the driver passes its exact value). The kernel reads
// amounts with Number() and rounds them to hundredths with Math.round(n * 100) in doubles; the model reads the
// exact value, rounds it exactly, and answers Unsupported where the double arithmetic could round to another
// hundredth (an exact value within a tiny distance of a half hundredth, or a value of 2^44 or more), where a
// sum passes 2^53, and where a text would need JavaScript's formatting of a fraction or a large number.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
predicate Falsy(v: J) { v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([]) }
// A member read with JavaScript's property access: anything other than an object has none of these members.
function Mem(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }
// row && row.key: a falsy row is the value itself.
function AndMem(row: J, key: seq<int>): Opt { if Falsy(row) then Some(row) else Mem(Some(row), key) }

const LIMIT: int := 9007199254740992
const LABEL: seq<int> := U("DECISION-SUPPORT DRAFT")
const DISCLAIMER: seq<int> := U("Drafted from the transcribed figures above for review by the reporting entity and its auditor. Not legal or accounting advice, and not a filing.")
function Cite(scheme: string, id: string, from: string, uri: string): J {
  JObj([(U("scheme"), JStr(U(scheme))), (U("id"), JStr(U(id))), (U("in_force_from"), JStr(U(from))), (U("mapped_by"), JStr(U("AINumbers AVAX-RPARTY-1"))), (U("mapped_at"), JStr(U("2026-07-31"))), (U("uri"), JStr(U(uri)))])
}
const CITATIONS: J := JObj([(U("us_gaap_related_party"), Cite("fasb-asc", "ASC 850-10-50", "2009-09-15", "https://asc.fasb.org/")),
  (U("ifrs_related_party"), Cite("ifrs-ias", "IAS 24", "2011-01-01", "https://www.ifrs.org/issued-standards/list-of-standards/ias-24-related-party-disclosures/"))])
const B44: int := 17592186044416
const B1024: int := 179769313486231590772930519078902473361797697894230657273430081157732675805500963132708477322407536021120113879871393357658789768814416622492847430639474124377767893424865485276302219601246094119453082952085005768838150682342462881473913110540827237163350510684586298239947245938479716304835356329624224137216

// ---- String(v).trim() ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
function IntStr(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntStr(n / 10) + [48 + n % 10] }
function NumStr(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

datatype SR = SOk(t: seq<int>) | SNo
// String(v); SNo where the text would need JavaScript's formatting of a number that is not an integer up to 2^53.
function Str(v: J): SR decreases v, 1 {
  match v
  case JNull => SOk(U("null"))
  case JBool(b) => SOk(if b then U("true") else U("false"))
  case JNum(r) => if r == r.Floor as real && -LIMIT <= r.Floor <= LIMIT then SOk(NumStr(r.Floor)) else SNo
  case JStr(s) => SOk(s)
  case JArr(a) => Join(a)
  case JObj(_) => SOk(U("[object Object]"))
}
function Join(a: seq<J>): SR decreases a, 0 {
  if |a| == 0 then SOk([])
  else
    var h := if a[0] == JNull then SOk([]) else Str(a[0]);
    var t := Join(a[1..]);
    if h.SNo? || t.SNo? then SNo else SOk(h.t + (if |a| > 1 then U(",") else []) + t.t)
}
// s(v): String(v == null ? '' : v).trim()
function S(x: Opt): SR { if x.None? || x.v == JNull then SOk([]) else var r := Str(x.v); if r.SOk? then SOk(Trim(r.t)) else SNo }

// ---- Number(v) ----
datatype NV = NFin(d: real) | NInf | NNaN | NNo
predicate IsDigit(c: int) { 48 <= c <= 57 }
function Digits(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsDigit(s[i]) decreases |s| ensures Digits(s) >= 0 { if |s| == 0 then 0 else assert IsDigit(s[|s| - 1]); assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; 10 * Digits(s[..|s| - 1]) + (s[|s| - 1] - 48) }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function HexVal(c: int): int { if IsDigit(c) then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
function Radix(s: seq<int>, b: nat): int requires b >= 2 && forall i :: 0 <= i < |s| ==> 0 <= HexVal(s[i]) < b decreases |s| { if |s| == 0 then 0 else b * Radix(s[..|s| - 1], b) + HexVal(s[|s| - 1]) }
function Pow10(n: nat): nat decreases n ensures Pow10(n) >= 1 { if n == 0 then 1 else 10 * Pow10(n - 1) }
function Find(s: seq<int>, c: int): int decreases |s| ensures -1 <= Find(s, c) < |s| { if |s| == 0 then -1 else if s[0] == c then 0 else var k := Find(s[1..], c); if k < 0 then -1 else k + 1 }
lemma FindRange(s: seq<int>, c: int) ensures -1 <= Find(s, c) < |s| && (Find(s, c) >= 0 ==> s[Find(s, c)] == c) decreases |s| { if |s| > 0 && s[0] != c { FindRange(s[1..], c); } }
// A StringNumericLiteral that is decimal: [+-]? (digits [. digits?] | . digits) ([eE] [+-]? digits)?
function Decimal(s: seq<int>): NV {
  var sign := if |s| > 0 && s[0] == 45 then -1 else 1;
  var b := if |s| > 0 && (s[0] == 43 || s[0] == 45) then s[1..] else b0(s);
  var ei := FindE(b);
  var mant := if ei >= 0 then b[..ei] else b;
  var ex := if ei >= 0 then b[ei + 1..] else [];
  var dot := Find(mant, 46);
  var ip := if dot >= 0 then mant[..dot] else mant;
  var fp := if dot >= 0 then mant[dot + 1..] else [];
  var esign := if |ex| > 0 && ex[0] == 45 then -1 else 1;
  var ed := if |ex| > 0 && (ex[0] == 43 || ex[0] == 45) then ex[1..] else ex;
  if b == U("Infinity") then NInf
  else if !(AllDigits(ip) && AllDigits(fp) && |ip| + |fp| > 0 && (ei < 0 || (|ed| > 0 && AllDigits(ed)))) then NNaN
  else
    var m := Digits(ip + fp);
    var e := if ei >= 0 then esign * Digits(ed) else 0;
    var p := e - |fp|;
    if m == 0 then NFin(0.0)
    else if p > 400 then NInf
    else if p < -800 then NNo
    else NFin((sign * m) as real * (if p >= 0 then Pow10(p) as real else 1.0 / Pow10(-p) as real))
}
function b0(s: seq<int>): seq<int> { s }
function FindE(b: seq<int>): int { var a := Find(b, 101); var c := Find(b, 69); if a < 0 then c else if c < 0 then a else if a < c then a else c }
function StrNum(s0: seq<int>): NV {
  var s := Trim(s0);
  if |s| == 0 then NFin(0.0)
  else if |s| > 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 16 then NFin(Radix(s[2..], 16) as real) else NNaN)
  else if |s| > 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 8 then NFin(Radix(s[2..], 8) as real) else NNaN)
  else if |s| > 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 2 then NFin(Radix(s[2..], 2) as real) else NNaN)
  else Decimal(s)
}
function Number(v: J): NV {
  match v
  case JNull => NFin(0.0)
  case JBool(b) => NFin(if b then 1.0 else 0.0)
  case JNum(r) => NFin(r)
  case JStr(s) => StrNum(s)
  case JArr(a) => var t := Join(a); if t.SNo? then NNo else StrNum(t.t)
  case JObj(_) => NNaN
}
function AbsR(x: real): real { if x < 0.0 then -x else x }
datatype MinorR = MNull | MUnits(u: int) | MNo
// minor(v): null for no value or a value that is not finite, else Math.round(n * 100).
function Minor(x: Opt): MinorR {
  if x.None? || x.v == JNull || x.v == JStr([]) then MNull
  else match Number(x.v)
    case NNaN => MNull
    case NInf => MNull
    case NNo => MNo
    case NFin(d) =>
      if AbsR(d) >= B1024 as real then MNull
      else if AbsR(d) >= B44 as real then MNo
      else
        var x100 := d * 100.0;
        var u := (x100 + 0.5).Floor;
        var h := x100.Floor as real + 0.5;
        if AbsR(x100 - h) * 35184372088832.0 <= AbsR(d) then MNo else MUnits(u)
}

// ---- maps and sets keyed by text ----
datatype Own = Own(parent: MText, member: bool)
function OGet(m: seq<(seq<int>, Own)>, k: seq<int>): Option<Own> decreases |m| { if |m| == 0 then Nothing else if m[0].0 == k then Just(m[0].1) else OGet(m[1..], k) }
function OSet(m: seq<(seq<int>, Own)>, k: seq<int>, v: Own): seq<(seq<int>, Own)> decreases |m| {
  if |m| == 0 then [(k, v)] else if m[0].0 == k then [(k, v)] + m[1..] else [m[0]] + OSet(m[1..], k, v)
}
datatype Option<T> = Nothing | Just(x: T)

datatype Gap = Gap(subject: MText, code: seq<int>)
datatype Rcp = Rcp(ref: seq<int>, entity: MText, parent: MText, units: MInt, cls: seq<int>, related: bool)

function Txt(r: seq<int>): MText { if |r| > 0 then AText(r) else NoText }

// Ownership rows in order: a row with no entity is skipped; a later row for the same entity replaces the earlier one.
datatype OwnR = OwnR(m: seq<(seq<int>, Own)>, members: seq<seq<int>>, ok: bool)
function Owners(rs: seq<J>, i: nat, acc: OwnR): OwnR requires i <= |rs| decreases |rs| - i {
  if i == |rs| then acc
  else
    var row := rs[i];
    var e := S(AndMem(row, U("entity_ref")));
    var p := S(AndMem(row, U("ultimate_parent_ref")));
    var member := !Falsy(row) && AndMem(row, U("consortium_member")) == Some(JBool(true));
    if e.SNo? || p.SNo? then Owners(rs, i + 1, OwnR(acc.m, acc.members, false))
    else if |e.t| == 0 then Owners(rs, i + 1, acc)
    else Owners(rs, i + 1, OwnR(OSet(acc.m, e.t, Own(Txt(p.t), member)), acc.members + (if member then [e.t] else []), acc.ok))
}
// The declared consortium member refs: s() of each element, keeping the non-empty ones.
datatype MemR = MemR(refs: seq<seq<int>>, ok: bool)
function MemberRefs(a: seq<J>): MemR decreases |a| {
  if |a| == 0 then MemR([], true)
  else var h := S(Some(a[0])); var t := MemberRefs(a[1..]);
    MemR((if h.SOk? && |h.t| > 0 then [h.t] else []) + t.refs, t.ok && h.SOk?)
}

datatype RcpR = RcpR(rs: seq<Rcp>, gaps: seq<Gap>, seen: seq<seq<int>>, ok: bool)
function Classify(owned: Option<Own>, isMember: bool, issuerParent: MText): (seq<int>, seq<seq<int>>) {
  if owned.Nothing? && !isMember then (U("UNRESOLVED"), [U("ENTITY_NOT_IN_OWNERSHIP_MAP")])
  else if issuerParent.AText? && owned.Just? && owned.x.parent.AText? && owned.x.parent.t == issuerParent.t then (U("SAME_ULTIMATE_PARENT"), [])
  else if isMember then (U("CO_CONSORTIUM_MEMBER"), [])
  else if owned.Just? && owned.x.parent.NoText? then (U("UNRESOLVED"), [U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")])
  else if issuerParent.NoText? then (U("UNRESOLVED"), [U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")])
  else (U("NOT_RELATED"), [])
}
function Recipients(rows: seq<J>, i: nat, own: seq<(seq<int>, Own)>, members: seq<seq<int>>, issuerParent: MText, acc: RcpR): RcpR requires i <= |rows| decreases |rows| - i {
  if i == |rows| then acc
  else
    var row := rows[i];
    var rr := S(AndMem(row, U("recipient_ref")));
    if rr.SNo? then Recipients(rows, i + 1, own, members, issuerParent, RcpR(acc.rs, acc.gaps, acc.seen, false))
    else if |rr.t| == 0 then Recipients(rows, i + 1, own, members, issuerParent, RcpR(acc.rs, acc.gaps + [Gap(NoText, U("RECIPIENT_REF_MISSING"))], acc.seen, acc.ok))
    else if rr.t in acc.seen then Recipients(rows, i + 1, own, members, issuerParent, RcpR(acc.rs, acc.gaps + [Gap(AText(rr.t), U("DUPLICATE_RECIPIENT_REF"))], acc.seen, acc.ok))
    else
      var er := S(AndMem(row, U("entity_ref")));
      var stated := if er.SOk? then Txt(er.t) else NoText;
      var key := if stated.AText? then stated.t else rr.t;
      var owned := OGet(own, key);
      var am := Minor(AndMem(row, U("reward_amount")));
      var g1 := if am.MNull? then [Gap(AText(rr.t), U("REWARD_AMOUNT_NOT_STATED"))] else if am.MUnits? && am.u < 0 then [Gap(AText(rr.t), U("REWARD_AMOUNT_NEGATIVE"))] else [];
      var c := Classify(owned, key in members, issuerParent);
      var g2 := seq(|c.1|, k requires 0 <= k < |c.1| => Gap(AText(rr.t), c.1[k]));
      var r := Rcp(rr.t, stated, if owned.Just? then owned.x.parent else NoText, if am.MUnits? then AnInt(am.u) else NoInt, c.0,
                   c.0 == U("SAME_ULTIMATE_PARENT") || c.0 == U("CO_CONSORTIUM_MEMBER"));
      Recipients(rows, i + 1, own, members, issuerParent, RcpR(acc.rs + [r], acc.gaps + g1 + g2, acc.seen + [rr.t], acc.ok && er.SOk? && !am.MNo?))
}

// Sorting by recipient_ref in UTF-16 code-unit order.
predicate Less(a: seq<int>, b: seq<int>) decreases |a| {
  if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else Less(a[1..], b[1..])
}
function Insert(x: Rcp, s: seq<Rcp>): seq<Rcp> decreases |s| { if |s| == 0 then [x] else if Less(x.ref, s[0].ref) then [x] + s else [s[0]] + Insert(x, s[1..]) }
function Sort(xs: seq<Rcp>): seq<Rcp> decreases |xs| { if |xs| == 0 then [] else Insert(xs[|xs| - 1], Sort(xs[..|xs| - 1])) }

function Fixed2(u: int): seq<int> { var a := if u < 0 then -u else u; (if u < 0 then U("-") else []) + IntStr(a / 100) + U(".") + (if a % 100 < 10 then U("0") else []) + IntStr(a % 100) }
function Flagged(rs: seq<Rcp>): seq<Rcp> decreases |rs| { if |rs| == 0 then [] else Flagged(rs[..|rs| - 1]) + (if rs[|rs| - 1].related then [rs[|rs| - 1]] else []) }
function Units(rs: seq<Rcp>): int decreases |rs| { if |rs| == 0 then 0 else Units(rs[..|rs| - 1]) + (if rs[|rs| - 1].units.AnInt? && rs[|rs| - 1].units.n >= 0 then rs[|rs| - 1].units.n else 0) }
function Unquant(rs: seq<Rcp>): int decreases |rs| { if |rs| == 0 then 0 else Unquant(rs[..|rs| - 1]) + (if rs[|rs| - 1].units.NoInt? || rs[|rs| - 1].units.n < 0 then 1 else 0) }
function Unresolved(rs: seq<Rcp>): int decreases |rs| { if |rs| == 0 then 0 else Unresolved(rs[..|rs| - 1]) + (if rs[|rs| - 1].cls == U("UNRESOLVED") then 1 else 0) }
function Named(rs: seq<Rcp>): seq<int> decreases |rs| {
  if |rs| == 0 then [] else var h := rs[0].ref + U(" (") + rs[0].cls + U(")"); if |rs| == 1 then h else h + U(", ") + Named(rs[1..])
}
function Lines(issuer: MText, period: MText, currency: MText, nflag: int, units: int, status: seq<int>, thr: int, nunres: int, nunq: int, flagged: seq<Rcp>): seq<seq<int>> {
  var unit := if currency.AText? then U(" ") + currency.t else [];
  var who := if issuer.AText? then issuer.t else U("the reporting entity");
  var when := if period.AText? then period.t else U("the reported period");
  [U("Validator reward flows for ") + when + U(" were reviewed against the group ownership structure recorded for ") + who + U(".")]
  + (if nflag == 0 then [U("No reward-manager recipient in the transcribed list was classified as a related party.")]
     else [NumStr(nflag) + U(" reward-manager recipient(s) were classified as related parties, receiving ") + Fixed2(units) + unit + U(" in aggregate for the period."),
           U("Recipients so classified: ") + Named(flagged) + U(".")])
  + (if status == U("AT_OR_ABOVE_THRESHOLD") then [U("The aggregate related-party amount is at or above the materiality threshold of ") + Fixed2(thr) + unit + U(" stated for this review.")]
     else if status == U("BELOW_THRESHOLD") then [U("The aggregate related-party amount is below the materiality threshold of ") + Fixed2(thr) + unit + U(" stated for this review.")]
     else if status == U("UNQUANTIFIED") then [U("No materiality threshold was stated for this review, so the aggregate was not measured against one.")] else [])
  + (if nunres > 0 then [NumStr(nunres) + U(" recipient(s) could not be resolved against the ownership structure and are listed in the gap list. They are not included in the amounts above.")] else [])
  + (if nunq > 0 then [NumStr(nunq) + U(" related-party recipient(s) had no usable amount transcribed and are excluded from the aggregate.")] else [])
  + [U("Prepared with reference to ASC 850-10-50 and IAS 24, as pinned in the citations above.")]
}

datatype Out =
  | Unsupported(why: seq<int>)
  | Res(ruleset: seq<int>, issuer: MText, issuerParent: MText, period: MText, asOf: MText, currency: MText,
        rcps: seq<Rcp>, nflag: int, flaggedRefs: seq<seq<int>>, flaggedUnits: int, threshold: MInt, status: seq<int>,
        nunres: int, nunq: int, gaps: seq<Gap>, lines: seq<seq<int>>)

datatype Parts = Parts(rv: SR, iss: SR, ipar: SR, per: SR, asof: SR, cur: SR, mr: MemR, ow: OwnR, thr: MinorR, rows: seq<J>)
function GetParts(pp: Opt): Parts {
  var p := if pp.None? || Falsy(pp.v) then Some(JObj([])) else pp;
  var cm := Mem(p, U("consortium_member_refs"));
  var om := Mem(p, U("ownership_map"));
  var rm := Mem(p, U("recipients"));
  Parts(S(Mem(p, U("ruleset_version"))), S(Mem(p, U("issuer_ref"))), S(Mem(p, U("issuer_ultimate_parent_ref"))), S(Mem(p, U("period_ref"))),
        S(Mem(p, U("as_of"))), S(Mem(p, U("currency"))), MemberRefs(if cm.Some? && cm.v.JArr? then cm.v.a else []),
        Owners(if om.Some? && om.v.JArr? then om.v.a else [], 0, OwnR([], [], true)), Minor(Mem(p, U("materiality_threshold"))),
        if rm.Some? && rm.v.JArr? then rm.v.a else [])
}
predicate PartsOk(q: Parts) { q.rv.SOk? && q.iss.SOk? && q.ipar.SOk? && q.per.SOk? && q.asof.SOk? && q.cur.SOk? && q.mr.ok && q.ow.ok && !q.thr.MNo? }
function Ruleset(q: Parts): seq<int> requires PartsOk(q) { if |q.rv.t| > 0 then q.rv.t else U("unversioned") }
function Stated(q: Parts): bool { q.thr.MUnits? && q.thr.u >= 0 }
function G0(q: Parts): seq<Gap> requires PartsOk(q) {
  (if Ruleset(q) == U("unversioned") then [Gap(NoText, U("RULESET_VERSION_NOT_STATED"))] else [])
  + (if Txt(q.iss.t).NoText? then [Gap(NoText, U("ISSUER_REF_MISSING"))] else [])
  + (if Txt(q.ipar.t).NoText? then [Gap(NoText, U("ISSUER_ULTIMATE_PARENT_NOT_STATED"))] else [])
  + (if Txt(q.per.t).NoText? then [Gap(NoText, U("PERIOD_REF_MISSING"))] else [])
  + (if |q.ow.m| == 0 then [Gap(NoText, U("OWNERSHIP_MAP_EMPTY"))] else [])
}
function G1(q: Parts): seq<Gap> { if !Stated(q) then [Gap(NoText, U("MATERIALITY_THRESHOLD_NOT_STATED"))] else [] }
function RR(q: Parts): RcpR requires PartsOk(q) { Recipients(q.rows, 0, q.ow.m, q.mr.refs + q.ow.members, Txt(q.ipar.t), RcpR([], [], [], true)) }
function G2(q: Parts): seq<Gap> requires PartsOk(q) { if |RR(q).rs| == 0 then [Gap(NoText, U("RECIPIENT_LIST_EMPTY"))] else [] }
function Status(fl: seq<Rcp>, stated: bool, units: int, thr: int): seq<int> {
  if |fl| == 0 then U("NOT_APPLICABLE") else if !stated then U("UNQUANTIFIED") else if units >= thr then U("AT_OR_ABOVE_THRESHOLD") else U("BELOW_THRESHOLD")
}
function ThrU(q: Parts): int { if q.thr.MUnits? then q.thr.u else 0 }

opaque function Compute(pp: Opt): Out {
  var q := GetParts(pp);
  if !PartsOk(q) then Unsupported(U("text"))
  else
    var R := RR(q);
    var rs := Sort(R.rs);
    var fl := Flagged(rs);
    var units := Units(fl);
    var status := Status(fl, Stated(q), units, ThrU(q));
    if !R.ok then Unsupported(U("text"))
    else if units > LIMIT then Unsupported(U("magnitude"))
    else
    Res(Ruleset(q), Txt(q.iss.t), Txt(q.ipar.t), Txt(q.per.t), Txt(q.asof.t), Txt(q.cur.t), rs, |fl|, seq(|fl|, k requires 0 <= k < |fl| => fl[k].ref), units,
        if Stated(q) then AnInt(q.thr.u) else NoInt, status, Unresolved(rs), Unquant(fl), G0(q) + G1(q) + R.gaps + G2(q),
        Lines(Txt(q.iss.t), Txt(q.per.t), Txt(q.cur.t), |fl|, units, status, if Stated(q) then q.thr.u else 0, Unresolved(rs), Unquant(fl), fl))
}

lemma HA(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.ruleset| > 0 && (o.ruleset == U("unversioned") <==> SGapAt(o.gaps, U("RULESET_VERSION_NOT_STATED")))
  ensures var o := Compute(pp); o.Res? ==> (o.issuer.NoText? <==> SGapAt(o.gaps, U("ISSUER_REF_MISSING"))) && (o.issuerParent.NoText? <==> SGapAt(o.gaps, U("ISSUER_ULTIMATE_PARENT_NOT_STATED"))) && (o.period.NoText? <==> SGapAt(o.gaps, U("PERIOD_REF_MISSING")))
  ensures var o := Compute(pp); o.Res? ==> (o.issuer.AText? ==> STrimmed(o.issuer.t)) && (o.issuerParent.AText? ==> STrimmed(o.issuerParent.t)) && (o.period.AText? ==> STrimmed(o.period.t)) && (o.currency.AText? ==> STrimmed(o.currency.t))
  ensures var o := Compute(pp); o.Res? ==> (o.status == U("NOT_APPLICABLE") <==> o.nflag == 0) && (o.status == U("UNQUANTIFIED") <==> o.nflag > 0 && o.threshold.NoInt?)
  ensures var o := Compute(pp); o.Res? ==> (o.status == U("AT_OR_ABOVE_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits >= o.threshold.n) && (o.status == U("BELOW_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits < o.threshold.n)
  ensures var o := Compute(pp); o.Res? ==> (o.threshold.AnInt? ==> o.threshold.n >= 0) && (o.threshold.NoInt? <==> SGapAt(o.gaps, U("MATERIALITY_THRESHOLD_NOT_STATED"))) && (|o.rcps| == 0 <==> SGapAt(o.gaps, U("RECIPIENT_LIST_EMPTY")))
{
  reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();
  ResIs(pp);
  if Compute(pp).Res? {
    var q := GetParts(pp); CodesDistinct(); PartsTrim(pp); CoreAcc(q); SortedOut(q);
    var c := U("RULESET_VERSION_NOT_STATED"); GapsAt(q, c); HeaderFacts(q, c);
    c := U("ISSUER_REF_MISSING"); GapsAt(q, c); HeaderFacts(q, c);
    c := U("ISSUER_ULTIMATE_PARENT_NOT_STATED"); GapsAt(q, c); HeaderFacts(q, c);
    c := U("PERIOD_REF_MISSING"); GapsAt(q, c); HeaderFacts(q, c);
    c := U("MATERIALITY_THRESHOLD_NOT_STATED"); GapsAt(q, c); HeaderFacts(q, c);
    c := U("RECIPIENT_LIST_EMPTY"); GapsAt(q, c); HeaderFacts(q, c);
    var fl := Flagged(Sort(RR(q).rs)); StatusFacts(fl, Stated(q), Units(fl), ThrU(q));
  }
}

lemma HB(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.nflag == |o.flaggedRefs| && o.nflag == SNRelated(o.rcps) && o.nflag <= |o.rcps| && (forall k :: 0 <= k < |o.flaggedRefs| ==> SIsRelatedRef(o.rcps, o.flaggedRefs[k]))
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].related <==> SRelatedCls(o.rcps[k].cls)) && SKnownCls(o.rcps[k].cls) && STrimmed(o.rcps[k].ref) && (o.rcps[k].entity.AText? ==> STrimmed(o.rcps[k].entity.t))
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("SAME_ULTIMATE_PARENT") ==> o.rcps[k].parent.AText? && o.issuerParent == o.rcps[k].parent
  ensures var o := Compute(pp); o.Res? ==> o.flaggedUnits == SSumRelated(o.rcps) && o.flaggedUnits >= 0
  ensures var o := Compute(pp); o.Res? ==> o.nunres == SUnres(o.rcps) && o.nunq == SUnq(o.rcps) && 0 <= o.nunq <= o.nflag && 0 <= o.nunres <= |o.rcps|
{
  reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();
  ResIs(pp);
  if Compute(pp).Res? {
    var q := GetParts(pp); RcpsOk(q); var rs := Built(q).rcps; CountsFacts(rs); var fl := Flagged(rs);
    forall k | 0 <= k < |fl| ensures SIsRelatedRef(rs, fl[k].ref) { var j :| 0 <= j < |rs| && rs[j] == fl[k]; }
  }
}

lemma HC(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> forall j, k :: 0 <= j < k < |o.rcps| ==> SLess(o.rcps[j].ref, o.rcps[k].ref)
{
  reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();
  ResIs(pp);
  if Compute(pp).Res? { SortedSpec(GetParts(pp)); }
}

lemma HD(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("UNRESOLVED") ==> SGapFor(o.gaps, o.rcps[k].ref, U("ENTITY_NOT_IN_OWNERSHIP_MAP")) || SGapFor(o.gaps, o.rcps[k].ref, U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")) || SGapFor(o.gaps, o.rcps[k].ref, U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE"))
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].units.NoInt? ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NOT_STATED"))) && (o.rcps[k].units.AnInt? && o.rcps[k].units.n < 0 ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NEGATIVE")))
{
  reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();
  ResIs(pp);
  if Compute(pp).Res? { RcpsOk(GetParts(pp)); }
}

lemma HE(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.lines| == 3 + (if o.nflag > 0 then 1 else 0) + (if o.status == U("NOT_APPLICABLE") then 0 else 1) + (if o.nunres > 0 then 1 else 0) + (if o.nunq > 0 then 1 else 0)
  ensures var o := Compute(pp); o.Res? ==> |o.lines| >= 3 && o.lines[|o.lines| - 1] == U("Prepared with reference to ASC 850-10-50 and IAS 24, as pinned in the citations above.") && (o.nflag == 0 ==> o.lines[1] == U("No reward-manager recipient in the transcribed list was classified as a related party."))
  ensures var o := Compute(pp); o.Res? ==> o.status == U("UNQUANTIFIED") ==> U("No materiality threshold was stated for this review, so the aggregate was not measured against one.") in o.lines
{
  reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();
  ResIs(pp);
  if Compute(pp).Res? {
    var q := GetParts(pp); var o := Built(q); var fl := Flagged(o.rcps); StatusFacts(fl, Stated(q), Units(fl), ThrU(q));
    LinesFacts(Txt(q.iss.t), Txt(q.per.t), Txt(q.cur.t), |fl|, Units(fl), o.status, if Stated(q) then q.thr.u else 0, Unresolved(o.rcps), Unquant(fl), fl);
  }
}

lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.ruleset| > 0 && (o.ruleset == U("unversioned") <==> SGapAt(o.gaps, U("RULESET_VERSION_NOT_STATED")))
{
  HA(pp);
}

lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> (o.issuer.NoText? <==> SGapAt(o.gaps, U("ISSUER_REF_MISSING"))) && (o.issuerParent.NoText? <==> SGapAt(o.gaps, U("ISSUER_ULTIMATE_PARENT_NOT_STATED"))) && (o.period.NoText? <==> SGapAt(o.gaps, U("PERIOD_REF_MISSING")))
{
  HA(pp);
}

lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> (o.issuer.AText? ==> STrimmed(o.issuer.t)) && (o.issuerParent.AText? ==> STrimmed(o.issuerParent.t)) && (o.period.AText? ==> STrimmed(o.period.t)) && (o.currency.AText? ==> STrimmed(o.currency.t))
{
  HA(pp);
}

lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> (o.status == U("NOT_APPLICABLE") <==> o.nflag == 0) && (o.status == U("UNQUANTIFIED") <==> o.nflag > 0 && o.threshold.NoInt?)
{
  HA(pp);
}

lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> (o.status == U("AT_OR_ABOVE_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits >= o.threshold.n) && (o.status == U("BELOW_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits < o.threshold.n)
{
  HA(pp);
}

lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> (o.threshold.AnInt? ==> o.threshold.n >= 0) && (o.threshold.NoInt? <==> SGapAt(o.gaps, U("MATERIALITY_THRESHOLD_NOT_STATED"))) && (|o.rcps| == 0 <==> SGapAt(o.gaps, U("RECIPIENT_LIST_EMPTY")))
{
  HA(pp);
}

lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.nflag == |o.flaggedRefs| && o.nflag == SNRelated(o.rcps) && o.nflag <= |o.rcps| && (forall k :: 0 <= k < |o.flaggedRefs| ==> SIsRelatedRef(o.rcps, o.flaggedRefs[k]))
{
  HB(pp);
}

lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> forall j, k :: 0 <= j < k < |o.rcps| ==> SLess(o.rcps[j].ref, o.rcps[k].ref)
{
  HC(pp);
}

lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].related <==> SRelatedCls(o.rcps[k].cls)) && SKnownCls(o.rcps[k].cls) && STrimmed(o.rcps[k].ref) && (o.rcps[k].entity.AText? ==> STrimmed(o.rcps[k].entity.t))
{
  HB(pp);
}

lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("UNRESOLVED") ==> SGapFor(o.gaps, o.rcps[k].ref, U("ENTITY_NOT_IN_OWNERSHIP_MAP")) || SGapFor(o.gaps, o.rcps[k].ref, U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")) || SGapFor(o.gaps, o.rcps[k].ref, U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE"))
{
  HD(pp);
}

lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].units.NoInt? ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NOT_STATED"))) && (o.rcps[k].units.AnInt? && o.rcps[k].units.n < 0 ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NEGATIVE")))
{
  HD(pp);
}

lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("SAME_ULTIMATE_PARENT") ==> o.rcps[k].parent.AText? && o.issuerParent == o.rcps[k].parent
{
  HB(pp);
}

lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.flaggedUnits == SSumRelated(o.rcps) && o.flaggedUnits >= 0
{
  HB(pp);
}

lemma Fact13(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.nunres == SUnres(o.rcps) && o.nunq == SUnq(o.rcps) && 0 <= o.nunq <= o.nflag && 0 <= o.nunres <= |o.rcps|
{
  HB(pp);
}

lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.lines| == 3 + (if o.nflag > 0 then 1 else 0) + (if o.status == U("NOT_APPLICABLE") then 0 else 1) + (if o.nunres > 0 then 1 else 0) + (if o.nunq > 0 then 1 else 0)
{
  HE(pp);
}

lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.lines| >= 3 && o.lines[|o.lines| - 1] == U("Prepared with reference to ASC 850-10-50 and IAS 24, as pinned in the citations above.") && (o.nflag == 0 ==> o.lines[1] == U("No reward-manager recipient in the transcribed list was classified as a related party."))
{
  HE(pp);
}

lemma Fact16(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.status == U("UNQUANTIFIED") ==> U("No materiality threshold was stated for this review, so the aggregate was not measured against one.") in o.lines
{
  HE(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Res? ==> |o.ruleset| > 0 && (o.ruleset == U("unversioned") <==> SGapAt(o.gaps, U("RULESET_VERSION_NOT_STATED")))
  ensures o.Res? ==> (o.issuer.NoText? <==> SGapAt(o.gaps, U("ISSUER_REF_MISSING"))) && (o.issuerParent.NoText? <==> SGapAt(o.gaps, U("ISSUER_ULTIMATE_PARENT_NOT_STATED"))) && (o.period.NoText? <==> SGapAt(o.gaps, U("PERIOD_REF_MISSING")))
  ensures o.Res? ==> (o.issuer.AText? ==> STrimmed(o.issuer.t)) && (o.issuerParent.AText? ==> STrimmed(o.issuerParent.t)) && (o.period.AText? ==> STrimmed(o.period.t)) && (o.currency.AText? ==> STrimmed(o.currency.t))
  ensures o.Res? ==> (o.status == U("NOT_APPLICABLE") <==> o.nflag == 0) && (o.status == U("UNQUANTIFIED") <==> o.nflag > 0 && o.threshold.NoInt?)
  ensures o.Res? ==> (o.status == U("AT_OR_ABOVE_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits >= o.threshold.n) && (o.status == U("BELOW_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits < o.threshold.n)
  ensures o.Res? ==> (o.threshold.AnInt? ==> o.threshold.n >= 0) && (o.threshold.NoInt? <==> SGapAt(o.gaps, U("MATERIALITY_THRESHOLD_NOT_STATED"))) && (|o.rcps| == 0 <==> SGapAt(o.gaps, U("RECIPIENT_LIST_EMPTY")))
  ensures o.Res? ==> o.nflag == |o.flaggedRefs| && o.nflag == SNRelated(o.rcps) && o.nflag <= |o.rcps| && (forall k :: 0 <= k < |o.flaggedRefs| ==> SIsRelatedRef(o.rcps, o.flaggedRefs[k]))
  ensures o.Res? ==> forall j, k :: 0 <= j < k < |o.rcps| ==> SLess(o.rcps[j].ref, o.rcps[k].ref)
  ensures o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].related <==> SRelatedCls(o.rcps[k].cls)) && SKnownCls(o.rcps[k].cls) && STrimmed(o.rcps[k].ref) && (o.rcps[k].entity.AText? ==> STrimmed(o.rcps[k].entity.t))
  ensures o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("UNRESOLVED") ==> SGapFor(o.gaps, o.rcps[k].ref, U("ENTITY_NOT_IN_OWNERSHIP_MAP")) || SGapFor(o.gaps, o.rcps[k].ref, U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")) || SGapFor(o.gaps, o.rcps[k].ref, U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE"))
  ensures o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].units.NoInt? ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NOT_STATED"))) && (o.rcps[k].units.AnInt? && o.rcps[k].units.n < 0 ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NEGATIVE")))
  ensures o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("SAME_ULTIMATE_PARENT") ==> o.rcps[k].parent.AText? && o.issuerParent == o.rcps[k].parent
  ensures o.Res? ==> o.flaggedUnits == SSumRelated(o.rcps) && o.flaggedUnits >= 0
  ensures o.Res? ==> o.nunres == SUnres(o.rcps) && o.nunq == SUnq(o.rcps) && 0 <= o.nunq <= o.nflag && 0 <= o.nunres <= |o.rcps|
  ensures o.Res? ==> |o.lines| == 3 + (if o.nflag > 0 then 1 else 0) + (if o.status == U("NOT_APPLICABLE") then 0 else 1) + (if o.nunres > 0 then 1 else 0) + (if o.nunq > 0 then 1 else 0)
  ensures o.Res? ==> |o.lines| >= 3 && o.lines[|o.lines| - 1] == U("Prepared with reference to ASC 850-10-50 and IAS 24, as pinned in the citations above.") && (o.nflag == 0 ==> o.lines[1] == U("No reward-manager recipient in the transcribed list was classified as a related party."))
  ensures o.Res? ==> o.status == U("UNQUANTIFIED") ==> U("No materiality threshold was stated for this review, so the aggregate was not measured against one.") in o.lines
{
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  Fact11(pp);
  Fact12(pp);
  Fact13(pp);
  Fact14(pp);
  Fact15(pp);
  Fact16(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Res? ==> |o.ruleset| > 0 && (o.ruleset == U("unversioned") <==> SGapAt(o.gaps, U("RULESET_VERSION_NOT_STATED")));
  assert o.Res? ==> (o.issuer.NoText? <==> SGapAt(o.gaps, U("ISSUER_REF_MISSING"))) && (o.issuerParent.NoText? <==> SGapAt(o.gaps, U("ISSUER_ULTIMATE_PARENT_NOT_STATED"))) && (o.period.NoText? <==> SGapAt(o.gaps, U("PERIOD_REF_MISSING")));
  assert o.Res? ==> (o.issuer.AText? ==> STrimmed(o.issuer.t)) && (o.issuerParent.AText? ==> STrimmed(o.issuerParent.t)) && (o.period.AText? ==> STrimmed(o.period.t)) && (o.currency.AText? ==> STrimmed(o.currency.t));
  assert o.Res? ==> (o.status == U("NOT_APPLICABLE") <==> o.nflag == 0) && (o.status == U("UNQUANTIFIED") <==> o.nflag > 0 && o.threshold.NoInt?);
  assert o.Res? ==> (o.status == U("AT_OR_ABOVE_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits >= o.threshold.n) && (o.status == U("BELOW_THRESHOLD") <==> o.nflag > 0 && o.threshold.AnInt? && o.flaggedUnits < o.threshold.n);
  assert o.Res? ==> (o.threshold.AnInt? ==> o.threshold.n >= 0) && (o.threshold.NoInt? <==> SGapAt(o.gaps, U("MATERIALITY_THRESHOLD_NOT_STATED"))) && (|o.rcps| == 0 <==> SGapAt(o.gaps, U("RECIPIENT_LIST_EMPTY")));
  assert o.Res? ==> o.nflag == |o.flaggedRefs| && o.nflag == SNRelated(o.rcps) && o.nflag <= |o.rcps| && (forall k :: 0 <= k < |o.flaggedRefs| ==> SIsRelatedRef(o.rcps, o.flaggedRefs[k]));
  assert o.Res? ==> forall j, k :: 0 <= j < k < |o.rcps| ==> SLess(o.rcps[j].ref, o.rcps[k].ref);
  assert o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].related <==> SRelatedCls(o.rcps[k].cls)) && SKnownCls(o.rcps[k].cls) && STrimmed(o.rcps[k].ref) && (o.rcps[k].entity.AText? ==> STrimmed(o.rcps[k].entity.t));
  assert o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("UNRESOLVED") ==> SGapFor(o.gaps, o.rcps[k].ref, U("ENTITY_NOT_IN_OWNERSHIP_MAP")) || SGapFor(o.gaps, o.rcps[k].ref, U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")) || SGapFor(o.gaps, o.rcps[k].ref, U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE"));
  assert o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> (o.rcps[k].units.NoInt? ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NOT_STATED"))) && (o.rcps[k].units.AnInt? && o.rcps[k].units.n < 0 ==> SGapFor(o.gaps, o.rcps[k].ref, U("REWARD_AMOUNT_NEGATIVE")));
  assert o.Res? ==> forall k :: 0 <= k < |o.rcps| ==> o.rcps[k].cls == U("SAME_ULTIMATE_PARENT") ==> o.rcps[k].parent.AText? && o.issuerParent == o.rcps[k].parent;
  assert o.Res? ==> o.flaggedUnits == SSumRelated(o.rcps) && o.flaggedUnits >= 0;
  assert o.Res? ==> o.nunres == SUnres(o.rcps) && o.nunq == SUnq(o.rcps) && 0 <= o.nunq <= o.nflag && 0 <= o.nunres <= |o.rcps|;
  assert o.Res? ==> |o.lines| == 3 + (if o.nflag > 0 then 1 else 0) + (if o.status == U("NOT_APPLICABLE") then 0 else 1) + (if o.nunres > 0 then 1 else 0) + (if o.nunq > 0 then 1 else 0);
  assert o.Res? ==> |o.lines| >= 3 && o.lines[|o.lines| - 1] == U("Prepared with reference to ASC 850-10-50 and IAS 24, as pinned in the citations above.") && (o.nflag == 0 ==> o.lines[1] == U("No reward-manager recipient in the transcribed list was classified as a related party."));
  assert o.Res? ==> o.status == U("UNQUANTIFIED") ==> U("No materiality threshold was stated for this review, so the aggregate was not measured against one.") in o.lines;
}

// ---- Specification helpers (separate from the model's functions) ----
// A gap with this code (and, for SGapFor, this subject).
opaque predicate SGapAt(gs: seq<Gap>, code: seq<int>) { exists k :: 0 <= k < |gs| && gs[k].code == code }
opaque predicate SGapFor(gs: seq<Gap>, subject: seq<int>, code: seq<int>) { exists k :: 0 <= k < |gs| && gs[k].subject == AText(subject) && gs[k].code == code }
// Code-unit order on texts: a proper prefix, or a smaller code unit at the first difference.
opaque predicate SLess(a: seq<int>, b: seq<int>) {
  exists k :: 0 <= k <= |a| && k <= |b| && a[..k] == b[..k] && ((k == |a| && k < |b|) || (k < |a| && k < |b| && a[k] < b[k]))
}
// A text with no white space at either end (space, tab, line breaks, no-break space and the other trimmed spaces).
opaque predicate SWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
opaque predicate STrimmed(t: seq<int>) { |t| > 0 && !SWs(t[0]) && !SWs(t[|t| - 1]) }
opaque predicate SRelatedCls(c: seq<int>) { c == U("SAME_ULTIMATE_PARENT") || c == U("CO_CONSORTIUM_MEMBER") }
opaque predicate SKnownCls(c: seq<int>) { c == U("SAME_ULTIMATE_PARENT") || c == U("CO_CONSORTIUM_MEMBER") || c == U("NOT_RELATED") || c == U("UNRESOLVED") }
// The sum of the non-negative amounts of the related recipients, the related recipients with no usable amount, and the unresolved ones.
opaque function SSumRelated(rs: seq<Rcp>): int decreases |rs| {
  if |rs| == 0 then 0 else SSumRelated(rs[..|rs| - 1]) + (if rs[|rs| - 1].related && rs[|rs| - 1].units.AnInt? && rs[|rs| - 1].units.n >= 0 then rs[|rs| - 1].units.n else 0)
}
opaque function SUnq(rs: seq<Rcp>): int decreases |rs| {
  if |rs| == 0 then 0 else SUnq(rs[..|rs| - 1]) + (if rs[|rs| - 1].related && !(rs[|rs| - 1].units.AnInt? && rs[|rs| - 1].units.n >= 0) then 1 else 0)
}
opaque function SUnres(rs: seq<Rcp>): int decreases |rs| { if |rs| == 0 then 0 else SUnres(rs[..|rs| - 1]) + (if rs[|rs| - 1].cls == U("UNRESOLVED") then 1 else 0) }
opaque function SNRelated(rs: seq<Rcp>): int decreases |rs| { if |rs| == 0 then 0 else SNRelated(rs[..|rs| - 1]) + (if rs[|rs| - 1].related then 1 else 0) }
opaque predicate SIsRelatedRef(rs: seq<Rcp>, ref: seq<int>) { exists k :: 0 <= k < |rs| && rs[k].ref == ref && rs[k].related }

// ---- Lemmas linking the specification helpers to the model ----
function Built(q: Parts): Out requires PartsOk(q) {
  var R := RR(q); var rs := Sort(R.rs); var fl := Flagged(rs); var units := Units(fl); var status := Status(fl, Stated(q), units, ThrU(q));
  Res(Ruleset(q), Txt(q.iss.t), Txt(q.ipar.t), Txt(q.per.t), Txt(q.asof.t), Txt(q.cur.t), rs, |fl|, seq(|fl|, k requires 0 <= k < |fl| => fl[k].ref), units,
      if Stated(q) then AnInt(q.thr.u) else NoInt, status, Unresolved(rs), Unquant(fl), G0(q) + G1(q) + R.gaps + G2(q),
      Lines(Txt(q.iss.t), Txt(q.per.t), Txt(q.cur.t), |fl|, units, status, if Stated(q) then q.thr.u else 0, Unresolved(rs), Unquant(fl), fl))
}
lemma ResIs(pp: Opt) ensures Compute(pp).Res? ==> PartsOk(GetParts(pp)) && RR(GetParts(pp)).ok && Compute(pp) == Built(GetParts(pp)) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  reveal Compute(); }

// ---- trimmed texts ----
lemma WsEq(c: int) ensures SWs(c) <==> IsWs(c) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  }
lemma TrimLFacts(s: seq<int>) ensures |TrimL(s)| > 0 ==> !IsWs(TrimL(s)[0]) decreases |s| { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  if |s| > 0 && IsWs(s[0]) { TrimLFacts(s[1..]); } }
lemma TrimRFacts(s: seq<int>) ensures |TrimR(s)| > 0 ==> !IsWs(TrimR(s)[|TrimR(s)| - 1]) && TrimR(s)[0] == s[0] decreases |s| { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if |s| > 0 && IsWs(s[|s| - 1]) { TrimRFacts(s[..|s| - 1]); }
}
lemma TrimFacts(s: seq<int>) ensures |Trim(s)| > 0 ==> STrimmed(Trim(s)) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  TrimLFacts(s); TrimRFacts(TrimL(s));
  if |Trim(s)| > 0 { WsEq(Trim(s)[0]); WsEq(Trim(s)[|Trim(s)| - 1]); }
}
lemma SFacts(x: Opt) ensures S(x).SOk? && |S(x).t| > 0 ==> STrimmed(S(x).t) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if x.Some? && x.v != JNull { var r := Str(x.v); if r.SOk? { TrimFacts(r.t); } }
}
lemma TxtFacts(x: Opt) ensures S(x).SOk? ==> var t := Txt(S(x).t); (t.AText? ==> STrimmed(t.t)) && (t.NoText? <==> |S(x).t| == 0) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  SFacts(x); }

// ---- the header ----
lemma GapAtSplit(a: seq<Gap>, b: seq<Gap>, c: seq<int>) ensures SGapAt(a + b, c) <==> SGapAt(a, c) || SGapAt(b, c) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if SGapAt(a + b, c) { var k :| 0 <= k < |a + b| && (a + b)[k].code == c; if k < |a| { assert a[k] == (a + b)[k]; } else { assert b[k - |a|] == (a + b)[k]; } }
  if SGapAt(a, c) { var k :| 0 <= k < |a| && a[k].code == c; assert (a + b)[k] == a[k]; }
  if SGapAt(b, c) { var k :| 0 <= k < |b| && b[k].code == c; assert (a + b)[|a| + k] == b[k]; }
}
lemma GapAtOne(g: Gap, c: seq<int>) ensures SGapAt([g], c) <==> g.code == c { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  if g.code == c { assert [g][0] == g; } }
lemma GapAtNone(c: seq<int>) ensures !SGapAt([], c) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  }
lemma HeaderFacts(q: Parts, c: seq<int>) requires PartsOk(q)
  ensures SGapAt(G0(q), c) <==> ((c == U("RULESET_VERSION_NOT_STATED") && Ruleset(q) == U("unversioned")) || (c == U("ISSUER_REF_MISSING") && Txt(q.iss.t).NoText?)
    || (c == U("ISSUER_ULTIMATE_PARENT_NOT_STATED") && Txt(q.ipar.t).NoText?) || (c == U("PERIOD_REF_MISSING") && Txt(q.per.t).NoText?) || (c == U("OWNERSHIP_MAP_EMPTY") && |q.ow.m| == 0))
  ensures SGapAt(G1(q), c) <==> c == U("MATERIALITY_THRESHOLD_NOT_STATED") && !Stated(q)
  ensures SGapAt(G2(q), c) <==> c == U("RECIPIENT_LIST_EMPTY") && |RR(q).rs| == 0
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  var a := if Ruleset(q) == U("unversioned") then [Gap(NoText, U("RULESET_VERSION_NOT_STATED"))] else [];
  var b := if Txt(q.iss.t).NoText? then [Gap(NoText, U("ISSUER_REF_MISSING"))] else [];
  var d := if Txt(q.ipar.t).NoText? then [Gap(NoText, U("ISSUER_ULTIMATE_PARENT_NOT_STATED"))] else [];
  var e := if Txt(q.per.t).NoText? then [Gap(NoText, U("PERIOD_REF_MISSING"))] else [];
  var f := if |q.ow.m| == 0 then [Gap(NoText, U("OWNERSHIP_MAP_EMPTY"))] else [];
  assert G0(q) == a + b + d + e + f;
  GapAtSplit(a + b + d + e, f, c); GapAtSplit(a + b + d, e, c); GapAtSplit(a + b, d, c); GapAtSplit(a, b, c);
  if |a| > 0 { GapAtOne(a[0], c); assert a == [a[0]]; }
  if |b| > 0 { GapAtOne(b[0], c); assert b == [b[0]]; }
  if |d| > 0 { GapAtOne(d[0], c); assert d == [d[0]]; }
  if |e| > 0 { GapAtOne(e[0], c); assert e == [e[0]]; }
  if |f| > 0 { GapAtOne(f[0], c); assert f == [f[0]]; }
  if |G1(q)| > 0 { GapAtOne(G1(q)[0], c); }
  if |G2(q)| > 0 { GapAtOne(G2(q)[0], c); }
}
lemma StatusFacts(fl: seq<Rcp>, stated: bool, units: int, thr: int)
  ensures var s := Status(fl, stated, units, thr);
    (s == U("NOT_APPLICABLE") <==> |fl| == 0) && (s == U("UNQUANTIFIED") <==> |fl| > 0 && !stated)
    && (s == U("AT_OR_ABOVE_THRESHOLD") <==> |fl| > 0 && stated && units >= thr) && (s == U("BELOW_THRESHOLD") <==> |fl| > 0 && stated && units < thr)
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  StatusDistinct(); }

// ---- recipients ----
ghost predicate RcpOk(r: Rcp, gs: seq<Gap>, parent: MText) {
  STrimmed(r.ref) && (r.entity.AText? ==> STrimmed(r.entity.t)) && (r.related <==> SRelatedCls(r.cls)) && SKnownCls(r.cls)
  && (r.cls == U("SAME_ULTIMATE_PARENT") ==> r.parent.AText? && parent == r.parent)
  && (r.cls == U("UNRESOLVED") ==> SGapFor(gs, r.ref, U("ENTITY_NOT_IN_OWNERSHIP_MAP")) || SGapFor(gs, r.ref, U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")) || SGapFor(gs, r.ref, U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")))
  && (r.units.NoInt? ==> SGapFor(gs, r.ref, U("REWARD_AMOUNT_NOT_STATED"))) && (r.units.AnInt? && r.units.n < 0 ==> SGapFor(gs, r.ref, U("REWARD_AMOUNT_NEGATIVE")))
}
ghost predicate RCode(c: seq<int>) {
  c == U("RECIPIENT_REF_MISSING") || c == U("DUPLICATE_RECIPIENT_REF") || c == U("REWARD_AMOUNT_NOT_STATED") || c == U("REWARD_AMOUNT_NEGATIVE")
  || c == U("ENTITY_NOT_IN_OWNERSHIP_MAP") || c == U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY") || c == U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
}
ghost predicate AccOk(acc: RcpR, parent: MText) {
  acc.ok ==> ((forall k :: 0 <= k < |acc.rs| ==> RcpOk(acc.rs[k], acc.gaps, parent))
  && (forall j, k :: 0 <= j < k < |acc.rs| ==> acc.rs[j].ref != acc.rs[k].ref)
  && (forall x :: x in acc.seen <==> exists j :: 0 <= j < |acc.rs| && acc.rs[j].ref == x)
  && (forall k :: 0 <= k < |acc.gaps| ==> RCode(acc.gaps[k].code)))
}
lemma GapForMono(gs: seq<Gap>, more: seq<Gap>, s: seq<int>, c: seq<int>) requires SGapFor(gs, s, c) ensures SGapFor(gs + more, s, c) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  var k :| 0 <= k < |gs| && gs[k].subject == AText(s) && gs[k].code == c; assert (gs + more)[k] == gs[k];
}
lemma GapForPre(gs: seq<Gap>, pre: seq<Gap>, s: seq<int>, c: seq<int>) requires SGapFor(gs, s, c) ensures SGapFor(pre + gs, s, c) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  var k :| 0 <= k < |gs| && gs[k].subject == AText(s) && gs[k].code == c; assert (pre + gs)[|pre| + k] == gs[k];
}
lemma RcpMono(r: Rcp, gs: seq<Gap>, more: seq<Gap>, parent: MText) requires RcpOk(r, gs, parent) ensures RcpOk(r, gs + more, parent) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  forall c | SGapFor(gs, r.ref, c) ensures SGapFor(gs + more, r.ref, c) { GapForMono(gs, more, r.ref, c); }
}
lemma RcpPre(r: Rcp, gs: seq<Gap>, pre: seq<Gap>, parent: MText) requires RcpOk(r, gs, parent) ensures RcpOk(r, pre + gs, parent) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  forall c | SGapFor(gs, r.ref, c) ensures SGapFor(pre + gs, r.ref, c) { GapForPre(gs, pre, r.ref, c); }
}
lemma ClassifyFacts(owned: Option<Own>, isMember: bool, issuerParent: MText)
  ensures var c := Classify(owned, isMember, issuerParent); SKnownCls(c.0) && (SRelatedCls(c.0) <==> c.0 == U("SAME_ULTIMATE_PARENT") || c.0 == U("CO_CONSORTIUM_MEMBER"))
  ensures var c := Classify(owned, isMember, issuerParent); c.0 == U("UNRESOLVED") ==> |c.1| == 1 && (c.1[0] == U("ENTITY_NOT_IN_OWNERSHIP_MAP") || c.1[0] == U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY") || c.1[0] == U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE"))
  ensures var c := Classify(owned, isMember, issuerParent); c.0 != U("UNRESOLVED") ==> |c.1| == 0
  ensures var c := Classify(owned, isMember, issuerParent); c.0 == U("SAME_ULTIMATE_PARENT") ==> owned.Just? && owned.x.parent.AText? && issuerParent == owned.x.parent
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  ClsDistinct(); }
lemma StepFacts(rows: seq<J>, i: nat, own: seq<(seq<int>, Own)>, members: seq<seq<int>>, issuerParent: MText, acc: RcpR)
  requires i < |rows| && AccOk(acc, issuerParent)
  ensures Recipients(rows, i, own, members, issuerParent, acc) == Recipients(rows, i + 1, own, members, issuerParent, Step(rows[i], i, own, members, issuerParent, acc))
  ensures AccOk(Step(rows[i], i, own, members, issuerParent, acc), issuerParent)
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  var row := rows[i];
  var rr := S(AndMem(row, U("recipient_ref")));
  var st := Step(row, i, own, members, issuerParent, acc);
  CodesDistinct();
  if rr.SNo? || !acc.ok { assert !st.ok; } else if |rr.t| == 0 || rr.t in acc.seen {
    var g := if |rr.t| == 0 then Gap(NoText, U("RECIPIENT_REF_MISSING")) else Gap(AText(rr.t), U("DUPLICATE_RECIPIENT_REF"));
    assert st.gaps == acc.gaps + [g];
    forall k | 0 <= k < |acc.rs| ensures RcpOk(st.rs[k], st.gaps, issuerParent) { RcpMono(acc.rs[k], acc.gaps, [g], issuerParent); }
    forall k | 0 <= k < |st.gaps| ensures RCode(st.gaps[k].code) { if k < |acc.gaps| { assert st.gaps[k] == acc.gaps[k]; } }
  } else if st.ok {
    SFacts(AndMem(row, U("recipient_ref")));
    var er := S(AndMem(row, U("entity_ref")));
    SFacts(AndMem(row, U("entity_ref")));
    var stated := if er.SOk? then Txt(er.t) else NoText;
    var key := if stated.AText? then stated.t else rr.t;
    var owned := OGet(own, key);
    var am := Minor(AndMem(row, U("reward_amount")));
    var g1 := if am.MNull? then [Gap(AText(rr.t), U("REWARD_AMOUNT_NOT_STATED"))] else if am.MUnits? && am.u < 0 then [Gap(AText(rr.t), U("REWARD_AMOUNT_NEGATIVE"))] else [];
    var c := Classify(owned, key in members, issuerParent);
    ClassifyFacts(owned, key in members, issuerParent);
    var g2 := seq(|c.1|, k requires 0 <= k < |c.1| => Gap(AText(rr.t), c.1[k]));
    var r := st.rs[|st.rs| - 1];
    assert st.gaps == acc.gaps + (g1 + g2);
    forall k | 0 <= k < |acc.rs| ensures RcpOk(st.rs[k], st.gaps, issuerParent) { assert st.rs[k] == acc.rs[k]; RcpMono(acc.rs[k], acc.gaps, g1 + g2, issuerParent); }
    if am.MNull? { assert (g1 + g2)[0] == Gap(AText(rr.t), U("REWARD_AMOUNT_NOT_STATED")); GapForPre(g1 + g2, acc.gaps, rr.t, U("REWARD_AMOUNT_NOT_STATED")); }
    else if am.MUnits? && am.u < 0 { assert (g1 + g2)[0] == Gap(AText(rr.t), U("REWARD_AMOUNT_NEGATIVE")); GapForPre(g1 + g2, acc.gaps, rr.t, U("REWARD_AMOUNT_NEGATIVE")); }
    if c.0 == U("UNRESOLVED") { assert (g1 + g2)[|g1|] == Gap(AText(rr.t), c.1[0]); GapForPre(g1 + g2, acc.gaps, rr.t, c.1[0]); }
    assert RcpOk(r, st.gaps, issuerParent);
    forall k | 0 <= k < |g1 + g2| ensures RCode((g1 + g2)[k].code) { if k >= |g1| { assert (g1 + g2)[k] == g2[k - |g1|]; } }
    forall k | 0 <= k < |st.gaps| ensures RCode(st.gaps[k].code) { if k < |acc.gaps| { assert st.gaps[k] == acc.gaps[k]; } else { assert st.gaps[k] == (g1 + g2)[k - |acc.gaps|]; } }
    forall j, k | 0 <= j < k < |st.rs| ensures st.rs[j].ref != st.rs[k].ref { if k == |st.rs| - 1 { assert st.rs[j] == acc.rs[j]; } else { assert st.rs[j] == acc.rs[j] && st.rs[k] == acc.rs[k]; } }
    forall x ensures x in st.seen <==> exists j :: 0 <= j < |st.rs| && st.rs[j].ref == x {
      if x in acc.seen { var j :| 0 <= j < |acc.rs| && acc.rs[j].ref == x; assert st.rs[j] == acc.rs[j]; }
      if exists j :: 0 <= j < |st.rs| && st.rs[j].ref == x { var j :| 0 <= j < |st.rs| && st.rs[j].ref == x; if j < |acc.rs| { assert acc.rs[j] == st.rs[j]; } }
    }
  }
}
function Step(row: J, i: nat, own: seq<(seq<int>, Own)>, members: seq<seq<int>>, issuerParent: MText, acc: RcpR): RcpR {
  var rr := S(AndMem(row, U("recipient_ref")));
  if rr.SNo? then RcpR(acc.rs, acc.gaps, acc.seen, false)
  else if |rr.t| == 0 then RcpR(acc.rs, acc.gaps + [Gap(NoText, U("RECIPIENT_REF_MISSING"))], acc.seen, acc.ok)
  else if rr.t in acc.seen then RcpR(acc.rs, acc.gaps + [Gap(AText(rr.t), U("DUPLICATE_RECIPIENT_REF"))], acc.seen, acc.ok)
  else
    var er := S(AndMem(row, U("entity_ref")));
    var stated := if er.SOk? then Txt(er.t) else NoText;
    var key := if stated.AText? then stated.t else rr.t;
    var owned := OGet(own, key);
    var am := Minor(AndMem(row, U("reward_amount")));
    var g1 := if am.MNull? then [Gap(AText(rr.t), U("REWARD_AMOUNT_NOT_STATED"))] else if am.MUnits? && am.u < 0 then [Gap(AText(rr.t), U("REWARD_AMOUNT_NEGATIVE"))] else [];
    var c := Classify(owned, key in members, issuerParent);
    var g2 := seq(|c.1|, k requires 0 <= k < |c.1| => Gap(AText(rr.t), c.1[k]));
    var r := Rcp(rr.t, stated, if owned.Just? then owned.x.parent else NoText, if am.MUnits? then AnInt(am.u) else NoInt, c.0,
                 c.0 == U("SAME_ULTIMATE_PARENT") || c.0 == U("CO_CONSORTIUM_MEMBER"));
    RcpR(acc.rs + [r], acc.gaps + g1 + g2, acc.seen + [rr.t], acc.ok && er.SOk? && !am.MNo?)
}
lemma RecipientsFacts(rows: seq<J>, i: nat, own: seq<(seq<int>, Own)>, members: seq<seq<int>>, issuerParent: MText, acc: RcpR)
  requires i <= |rows| && AccOk(acc, issuerParent)
  ensures AccOk(Recipients(rows, i, own, members, issuerParent, acc), issuerParent)
  decreases |rows| - i
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if i < |rows| { StepFacts(rows, i, own, members, issuerParent, acc); RecipientsFacts(rows, i + 1, own, members, issuerParent, Step(rows[i], i, own, members, issuerParent, acc)); }
}
// ---- sorting and counting ----
lemma LessTrans(a: seq<int>, b: seq<int>, c: seq<int>) requires Less(a, b) && Less(b, c) ensures Less(a, c) decreases |a| { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if |a| > 0 && |b| > 0 && |c| > 0 && a[0] == b[0] && b[0] == c[0] { LessTrans(a[1..], b[1..], c[1..]); }
}
lemma LessTotal(a: seq<int>, b: seq<int>) requires a != b && !Less(a, b) ensures Less(b, a) decreases |a| { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if |a| > 0 && |b| > 0 && a[0] == b[0] { assert a[1..] != b[1..] by { if a[1..] == b[1..] { assert a == [a[0]] + a[1..]; assert b == [b[0]] + b[1..]; } } LessTotal(a[1..], b[1..]); }
}
lemma LessSpec(a: seq<int>, b: seq<int>) requires Less(a, b) ensures SLess(a, b) decreases |a| { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if |a| == 0 { assert a[..0] == b[..0]; }
  else if a[0] != b[0] { assert a[..0] == b[..0]; }
  else { LessSpec(a[1..], b[1..]); var k :| 0 <= k <= |a[1..]| && k <= |b[1..]| && a[1..][..k] == b[1..][..k] && ((k == |a[1..]| && k < |b[1..]|) || (k < |a[1..]| && k < |b[1..]| && a[1..][k] < b[1..][k]));
    assert a[..k + 1] == [a[0]] + a[1..][..k]; assert b[..k + 1] == [b[0]] + b[1..][..k]; }
}
ghost predicate SortedR(s: seq<Rcp>) { forall j, k :: 0 <= j < k < |s| ==> Less(s[j].ref, s[k].ref) }
ghost predicate DistinctR(s: seq<Rcp>) { forall j, k :: 0 <= j < k < |s| ==> s[j].ref != s[k].ref }
lemma InsertR(x: Rcp, s: seq<Rcp>) requires SortedR(s) && forall k :: 0 <= k < |s| ==> s[k].ref != x.ref
  ensures SortedR(Insert(x, s)) && multiset(Insert(x, s)) == multiset(s) + multiset{x} decreases |s|
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if |s| > 0 && !Less(x.ref, s[0].ref) {
    LessTotal(x.ref, s[0].ref);
    assert SortedR(s[1..]) by { forall j, k | 0 <= j < k < |s| - 1 ensures Less(s[1..][j].ref, s[1..][k].ref) { assert Less(s[j + 1].ref, s[k + 1].ref); } }
    InsertR(x, s[1..]);
    var t := Insert(x, s[1..]);
    forall y | y in t ensures Less(s[0].ref, y.ref) {
      assert y in multiset(t); assert y in multiset(s[1..]) + multiset{x};
      if y == x { } else { assert y in s[1..]; var k :| 0 <= k < |s[1..]| && s[1..][k] == y; assert Less(s[0].ref, s[k + 1].ref); }
    }
    forall j, k | 0 <= j < k < |[s[0]] + t| ensures Less(([s[0]] + t)[j].ref, ([s[0]] + t)[k].ref) {
      if j == 0 { assert ([s[0]] + t)[k] == t[k - 1]; assert t[k - 1] in t; } else { assert ([s[0]] + t)[j] == t[j - 1] && ([s[0]] + t)[k] == t[k - 1]; }
    }
    assert s == [s[0]] + s[1..];
  } else if |s| > 0 {
    forall k | 0 <= k < |s| ensures Less(x.ref, s[k].ref) { if k > 0 { LessTrans(x.ref, s[0].ref, s[k].ref); } }
  }
}
lemma SortFacts(xs: seq<Rcp>) requires DistinctR(xs) ensures SortedR(Sort(xs)) && multiset(Sort(xs)) == multiset(xs) && |Sort(xs)| == |xs| decreases |xs| { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if |xs| > 0 {
    var p := xs[..|xs| - 1]; var x := xs[|xs| - 1];
    assert DistinctR(p) by { forall j, k | 0 <= j < k < |p| ensures p[j].ref != p[k].ref { assert xs[j] == p[j] && xs[k] == p[k]; } }
    SortFacts(p);
    forall k | 0 <= k < |Sort(p)| ensures Sort(p)[k].ref != x.ref {
      var y := Sort(p)[k]; assert y in multiset(p); assert y in p; var j :| 0 <= j < |p| && p[j] == y; assert xs[j] == y;
    }
    InsertR(x, Sort(p));
    assert xs == p + [x];
    assert |multiset(Sort(xs))| == |multiset(xs)|;
  }
}
lemma CountsFacts(rs: seq<Rcp>)
  ensures |Flagged(rs)| == SNRelated(rs) && Units(Flagged(rs)) == SSumRelated(rs) && Unquant(Flagged(rs)) == SUnq(rs) && Unresolved(rs) == SUnres(rs)
  ensures 0 <= SUnq(rs) <= SNRelated(rs) <= |rs| && 0 <= SUnres(rs) <= |rs| && SSumRelated(rs) >= 0
  ensures forall k :: 0 <= k < |Flagged(rs)| ==> Flagged(rs)[k] in rs && Flagged(rs)[k].related
  decreases |rs|
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if |rs| > 0 {
    var p := rs[..|rs| - 1]; CountsFacts(p);
    var f := Flagged(rs); var x := rs[|rs| - 1];
    if x.related { var fp := Flagged(p); assert f == fp + [x]; assert f[..|f| - 1] == fp; assert Units(f) == Units(fp) + (if x.units.AnInt? && x.units.n >= 0 then x.units.n else 0); assert Unquant(f) == Unquant(fp) + (if x.units.NoInt? || x.units.n < 0 then 1 else 0); }
    else { assert f == Flagged(p); }
    forall k | 0 <= k < |f| ensures f[k] in rs && f[k].related { if k < |Flagged(p)| { assert f[k] == Flagged(p)[k]; assert Flagged(p)[k] in p; assert p == rs[..|rs| - 1]; } else { assert f[k] == x; } }
  }
}

// ---- putting the parts together ----
lemma RGapsNo(gs: seq<Gap>, c: seq<int>) requires (forall k :: 0 <= k < |gs| ==> RCode(gs[k].code)) && !RCode(c) ensures !SGapAt(gs, c) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  if SGapAt(gs, c) { var k :| 0 <= k < |gs| && gs[k].code == c; }
}
lemma AccStart(parent: MText) ensures AccOk(RcpR([], [], [], true), parent) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef();  }
lemma CoreAcc(q: Parts) requires PartsOk(q) && RR(q).ok ensures AccOk(RR(q), Txt(q.ipar.t)) && RR(q).ok { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  AccStart(Txt(q.ipar.t)); RecipientsFacts(q.rows, 0, q.ow.m, q.mr.refs + q.ow.members, Txt(q.ipar.t), RcpR([], [], [], true));
}
lemma GapsAt(q: Parts, c: seq<int>) requires PartsOk(q) && RR(q).ok && !RCode(c)
  ensures SGapAt(Built(q).gaps, c) <==> SGapAt(G0(q), c) || SGapAt(G1(q), c) || SGapAt(G2(q), c)
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  CoreAcc(q); RGapsNo(RR(q).gaps, c);
  GapAtSplit(G0(q) + G1(q) + RR(q).gaps, G2(q), c); GapAtSplit(G0(q) + G1(q), RR(q).gaps, c); GapAtSplit(G0(q), G1(q), c);
}
lemma SortedOut(q: Parts) requires PartsOk(q) && RR(q).ok
  ensures var rs := Sort(RR(q).rs); |rs| == |RR(q).rs| && SortedR(rs) && (forall k :: 0 <= k < |rs| ==> rs[k] in RR(q).rs)
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  CoreAcc(q); var R := RR(q); SortFacts(R.rs); var rs := Sort(R.rs);
  forall k | 0 <= k < |rs| ensures rs[k] in R.rs { assert rs[k] in multiset(rs); }
}
lemma RcpsOk(q: Parts) requires PartsOk(q) && RR(q).ok
  ensures forall k :: 0 <= k < |Built(q).rcps| ==> RcpOk(Built(q).rcps[k], Built(q).gaps, Txt(q.ipar.t))
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  CoreAcc(q); SortedOut(q); var R := RR(q); var rs := Sort(R.rs);
  assert Built(q).rcps == rs && Built(q).gaps == G0(q) + G1(q) + R.gaps + G2(q);
  forall k | 0 <= k < |rs| ensures RcpOk(rs[k], Built(q).gaps, Txt(q.ipar.t)) {
    var j :| 0 <= j < |R.rs| && R.rs[j] == rs[k];
    RcpPre(rs[k], R.gaps, G0(q) + G1(q), Txt(q.ipar.t)); RcpMono(rs[k], G0(q) + G1(q) + R.gaps, G2(q), Txt(q.ipar.t));
  }
}
lemma SortedSpec(q: Parts) requires PartsOk(q) && RR(q).ok ensures forall j, k :: 0 <= j < k < |Built(q).rcps| ==> SLess(Built(q).rcps[j].ref, Built(q).rcps[k].ref) { reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  SortedOut(q); var rs := Built(q).rcps;
  forall j, k | 0 <= j < k < |rs| ensures SLess(rs[j].ref, rs[k].ref) { LessSpec(rs[j].ref, rs[k].ref); }
}
lemma PartsTrim(pp: Opt)
  ensures var q := GetParts(pp); (q.iss.SOk? && |q.iss.t| > 0 ==> STrimmed(q.iss.t)) && (q.ipar.SOk? && |q.ipar.t| > 0 ==> STrimmed(q.ipar.t))
  ensures var q := GetParts(pp); (q.per.SOk? && |q.per.t| > 0 ==> STrimmed(q.per.t)) && (q.cur.SOk? && |q.cur.t| > 0 ==> STrimmed(q.cur.t))
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  var p := if pp.None? || Falsy(pp.v) then Some(JObj([])) else pp;
  SFacts(Mem(p, U("issuer_ref"))); SFacts(Mem(p, U("issuer_ultimate_parent_ref"))); SFacts(Mem(p, U("period_ref"))); SFacts(Mem(p, U("currency")));
}
lemma LinesFacts(issuer: MText, period: MText, currency: MText, nflag: int, units: int, status: seq<int>, thr: int, nunres: int, nunq: int, flagged: seq<Rcp>)
  requires nflag >= 0
  requires status == U("NOT_APPLICABLE") || status == U("UNQUANTIFIED") || status == U("AT_OR_ABOVE_THRESHOLD") || status == U("BELOW_THRESHOLD")
  ensures var l := Lines(issuer, period, currency, nflag, units, status, thr, nunres, nunq, flagged); |l| == 3 + (if nflag > 0 then 1 else 0) + (if status == U("NOT_APPLICABLE") then 0 else 1) + (if nunres > 0 then 1 else 0) + (if nunq > 0 then 1 else 0)
  ensures var l := Lines(issuer, period, currency, nflag, units, status, thr, nunres, nunq, flagged); l[|l| - 1] == U("Prepared with reference to ASC 850-10-50 and IAS 24, as pinned in the citations above.")
  ensures var l := Lines(issuer, period, currency, nflag, units, status, thr, nunres, nunq, flagged); (nflag == 0 ==> l[1] == U("No reward-manager recipient in the transcribed list was classified as a related party."))
  ensures var l := Lines(issuer, period, currency, nflag, units, status, thr, nunres, nunq, flagged); (status == U("UNQUANTIFIED") ==> U("No materiality threshold was stated for this review, so the aggregate was not measured against one.") in l)
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  StatusDistinct();
  var l := Lines(issuer, period, currency, nflag, units, status, thr, nunres, nunq, flagged);
  if status == U("UNQUANTIFIED") { var k := if nflag == 0 then 2 else 3; assert l[k] == U("No materiality threshold was stated for this review, so the aggregate was not measured against one."); }
}

// The codes, classes and statuses are different texts: by length, or else by a code unit.
lemma CodesDistinct()
  ensures U("RULESET_VERSION_NOT_STATED") != U("ISSUER_REF_MISSING")
  ensures U("RULESET_VERSION_NOT_STATED") != U("ISSUER_ULTIMATE_PARENT_NOT_STATED")
  ensures U("RULESET_VERSION_NOT_STATED") != U("PERIOD_REF_MISSING")
  ensures U("RULESET_VERSION_NOT_STATED") != U("OWNERSHIP_MAP_EMPTY")
  ensures U("RULESET_VERSION_NOT_STATED") != U("MATERIALITY_THRESHOLD_NOT_STATED")
  ensures U("RULESET_VERSION_NOT_STATED") != U("RECIPIENT_LIST_EMPTY")
  ensures U("RULESET_VERSION_NOT_STATED") != U("RECIPIENT_REF_MISSING")
  ensures U("RULESET_VERSION_NOT_STATED") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("RULESET_VERSION_NOT_STATED") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("RULESET_VERSION_NOT_STATED") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("RULESET_VERSION_NOT_STATED") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("RULESET_VERSION_NOT_STATED") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("RULESET_VERSION_NOT_STATED") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("ISSUER_REF_MISSING") != U("ISSUER_ULTIMATE_PARENT_NOT_STATED")
  ensures U("ISSUER_REF_MISSING") != U("PERIOD_REF_MISSING")
  ensures U("ISSUER_REF_MISSING") != U("OWNERSHIP_MAP_EMPTY")
  ensures U("ISSUER_REF_MISSING") != U("MATERIALITY_THRESHOLD_NOT_STATED")
  ensures U("ISSUER_REF_MISSING") != U("RECIPIENT_LIST_EMPTY")
  ensures U("ISSUER_REF_MISSING") != U("RECIPIENT_REF_MISSING")
  ensures U("ISSUER_REF_MISSING") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("ISSUER_REF_MISSING") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("ISSUER_REF_MISSING") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("ISSUER_REF_MISSING") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("ISSUER_REF_MISSING") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("ISSUER_REF_MISSING") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("PERIOD_REF_MISSING")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("OWNERSHIP_MAP_EMPTY")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("MATERIALITY_THRESHOLD_NOT_STATED")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("RECIPIENT_LIST_EMPTY")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("RECIPIENT_REF_MISSING")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("ISSUER_ULTIMATE_PARENT_NOT_STATED") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("PERIOD_REF_MISSING") != U("OWNERSHIP_MAP_EMPTY")
  ensures U("PERIOD_REF_MISSING") != U("MATERIALITY_THRESHOLD_NOT_STATED")
  ensures U("PERIOD_REF_MISSING") != U("RECIPIENT_LIST_EMPTY")
  ensures U("PERIOD_REF_MISSING") != U("RECIPIENT_REF_MISSING")
  ensures U("PERIOD_REF_MISSING") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("PERIOD_REF_MISSING") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("PERIOD_REF_MISSING") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("PERIOD_REF_MISSING") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("PERIOD_REF_MISSING") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("PERIOD_REF_MISSING") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("MATERIALITY_THRESHOLD_NOT_STATED")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("RECIPIENT_LIST_EMPTY")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("RECIPIENT_REF_MISSING")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("OWNERSHIP_MAP_EMPTY") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("RECIPIENT_LIST_EMPTY")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("RECIPIENT_REF_MISSING")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("MATERIALITY_THRESHOLD_NOT_STATED") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("RECIPIENT_LIST_EMPTY") != U("RECIPIENT_REF_MISSING")
  ensures U("RECIPIENT_LIST_EMPTY") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("RECIPIENT_LIST_EMPTY") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("RECIPIENT_LIST_EMPTY") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("RECIPIENT_LIST_EMPTY") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("RECIPIENT_LIST_EMPTY") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("RECIPIENT_LIST_EMPTY") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("RECIPIENT_REF_MISSING") != U("DUPLICATE_RECIPIENT_REF")
  ensures U("RECIPIENT_REF_MISSING") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("RECIPIENT_REF_MISSING") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("RECIPIENT_REF_MISSING") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("RECIPIENT_REF_MISSING") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("RECIPIENT_REF_MISSING") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("DUPLICATE_RECIPIENT_REF") != U("REWARD_AMOUNT_NOT_STATED")
  ensures U("DUPLICATE_RECIPIENT_REF") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("DUPLICATE_RECIPIENT_REF") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("DUPLICATE_RECIPIENT_REF") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("DUPLICATE_RECIPIENT_REF") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("REWARD_AMOUNT_NOT_STATED") != U("REWARD_AMOUNT_NEGATIVE")
  ensures U("REWARD_AMOUNT_NOT_STATED") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("REWARD_AMOUNT_NOT_STATED") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("REWARD_AMOUNT_NOT_STATED") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("REWARD_AMOUNT_NEGATIVE") != U("ENTITY_NOT_IN_OWNERSHIP_MAP")
  ensures U("REWARD_AMOUNT_NEGATIVE") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("REWARD_AMOUNT_NEGATIVE") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("ENTITY_NOT_IN_OWNERSHIP_MAP") != U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")
  ensures U("ENTITY_NOT_IN_OWNERSHIP_MAP") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
  ensures U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY") != U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("ISSUER_REF_MISSING")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("PERIOD_REF_MISSING")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("OWNERSHIP_MAP_EMPTY")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("MATERIALITY_THRESHOLD_NOT_STATED")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("RECIPIENT_LIST_EMPTY")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("RECIPIENT_REF_MISSING")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("RULESET_VERSION_NOT_STATED")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("ISSUER_REF_MISSING")| != |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")|;
  assert U("ISSUER_REF_MISSING")[0] != U("PERIOD_REF_MISSING")[0];
  assert |U("ISSUER_REF_MISSING")| != |U("OWNERSHIP_MAP_EMPTY")|;
  assert |U("ISSUER_REF_MISSING")| != |U("MATERIALITY_THRESHOLD_NOT_STATED")|;
  assert |U("ISSUER_REF_MISSING")| != |U("RECIPIENT_LIST_EMPTY")|;
  assert |U("ISSUER_REF_MISSING")| != |U("RECIPIENT_REF_MISSING")|;
  assert |U("ISSUER_REF_MISSING")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("ISSUER_REF_MISSING")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("ISSUER_REF_MISSING")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("ISSUER_REF_MISSING")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("ISSUER_REF_MISSING")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("ISSUER_REF_MISSING")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("PERIOD_REF_MISSING")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("OWNERSHIP_MAP_EMPTY")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("MATERIALITY_THRESHOLD_NOT_STATED")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("RECIPIENT_LIST_EMPTY")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("RECIPIENT_REF_MISSING")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("ISSUER_ULTIMATE_PARENT_NOT_STATED")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("PERIOD_REF_MISSING")| != |U("OWNERSHIP_MAP_EMPTY")|;
  assert |U("PERIOD_REF_MISSING")| != |U("MATERIALITY_THRESHOLD_NOT_STATED")|;
  assert |U("PERIOD_REF_MISSING")| != |U("RECIPIENT_LIST_EMPTY")|;
  assert |U("PERIOD_REF_MISSING")| != |U("RECIPIENT_REF_MISSING")|;
  assert |U("PERIOD_REF_MISSING")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("PERIOD_REF_MISSING")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("PERIOD_REF_MISSING")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("PERIOD_REF_MISSING")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("PERIOD_REF_MISSING")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("PERIOD_REF_MISSING")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("MATERIALITY_THRESHOLD_NOT_STATED")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("RECIPIENT_LIST_EMPTY")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("RECIPIENT_REF_MISSING")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("OWNERSHIP_MAP_EMPTY")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("RECIPIENT_LIST_EMPTY")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("RECIPIENT_REF_MISSING")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("MATERIALITY_THRESHOLD_NOT_STATED")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("RECIPIENT_LIST_EMPTY")| != |U("RECIPIENT_REF_MISSING")|;
  assert |U("RECIPIENT_LIST_EMPTY")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("RECIPIENT_LIST_EMPTY")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("RECIPIENT_LIST_EMPTY")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("RECIPIENT_LIST_EMPTY")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("RECIPIENT_LIST_EMPTY")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("RECIPIENT_LIST_EMPTY")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("RECIPIENT_REF_MISSING")| != |U("DUPLICATE_RECIPIENT_REF")|;
  assert |U("RECIPIENT_REF_MISSING")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("RECIPIENT_REF_MISSING")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("RECIPIENT_REF_MISSING")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("RECIPIENT_REF_MISSING")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("RECIPIENT_REF_MISSING")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("DUPLICATE_RECIPIENT_REF")| != |U("REWARD_AMOUNT_NOT_STATED")|;
  assert |U("DUPLICATE_RECIPIENT_REF")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("DUPLICATE_RECIPIENT_REF")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("DUPLICATE_RECIPIENT_REF")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("DUPLICATE_RECIPIENT_REF")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("REWARD_AMOUNT_NOT_STATED")| != |U("REWARD_AMOUNT_NEGATIVE")|;
  assert |U("REWARD_AMOUNT_NOT_STATED")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("REWARD_AMOUNT_NOT_STATED")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("REWARD_AMOUNT_NOT_STATED")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("REWARD_AMOUNT_NEGATIVE")| != |U("ENTITY_NOT_IN_OWNERSHIP_MAP")|;
  assert |U("REWARD_AMOUNT_NEGATIVE")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("REWARD_AMOUNT_NEGATIVE")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("ENTITY_NOT_IN_OWNERSHIP_MAP")| != |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")|;
  assert |U("ENTITY_NOT_IN_OWNERSHIP_MAP")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
  assert |U("ULTIMATE_PARENT_NOT_STATED_FOR_ENTITY")| != |U("ISSUER_PARENT_UNKNOWN_CANNOT_COMPARE")|;
}
lemma ClsDistinct()
  ensures U("SAME_ULTIMATE_PARENT") != U("CO_CONSORTIUM_MEMBER")
  ensures U("SAME_ULTIMATE_PARENT") != U("NOT_RELATED")
  ensures U("SAME_ULTIMATE_PARENT") != U("UNRESOLVED")
  ensures U("CO_CONSORTIUM_MEMBER") != U("NOT_RELATED")
  ensures U("CO_CONSORTIUM_MEMBER") != U("UNRESOLVED")
  ensures U("NOT_RELATED") != U("UNRESOLVED")
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  assert U("SAME_ULTIMATE_PARENT")[0] != U("CO_CONSORTIUM_MEMBER")[0];
  assert |U("SAME_ULTIMATE_PARENT")| != |U("NOT_RELATED")|;
  assert |U("SAME_ULTIMATE_PARENT")| != |U("UNRESOLVED")|;
  assert |U("CO_CONSORTIUM_MEMBER")| != |U("NOT_RELATED")|;
  assert |U("CO_CONSORTIUM_MEMBER")| != |U("UNRESOLVED")|;
  assert |U("NOT_RELATED")| != |U("UNRESOLVED")|;
}
lemma StatusDistinct()
  ensures U("NOT_APPLICABLE") != U("UNQUANTIFIED")
  ensures U("NOT_APPLICABLE") != U("AT_OR_ABOVE_THRESHOLD")
  ensures U("NOT_APPLICABLE") != U("BELOW_THRESHOLD")
  ensures U("UNQUANTIFIED") != U("AT_OR_ABOVE_THRESHOLD")
  ensures U("UNQUANTIFIED") != U("BELOW_THRESHOLD")
  ensures U("AT_OR_ABOVE_THRESHOLD") != U("BELOW_THRESHOLD")
{ reveal SGapAt(), SGapFor(), SLess(), SWs(), STrimmed(), SRelatedCls(), SKnownCls(), SSumRelated(), SUnq(), SUnres(), SNRelated(), SIsRelatedRef(); 
  assert |U("NOT_APPLICABLE")| != |U("UNQUANTIFIED")|;
  assert |U("NOT_APPLICABLE")| != |U("AT_OR_ABOVE_THRESHOLD")|;
  assert |U("NOT_APPLICABLE")| != |U("BELOW_THRESHOLD")|;
  assert |U("UNQUANTIFIED")| != |U("AT_OR_ABOVE_THRESHOLD")|;
  assert |U("UNQUANTIFIED")| != |U("BELOW_THRESHOLD")|;
  assert |U("AT_OR_ABOVE_THRESHOLD")| != |U("BELOW_THRESHOLD")|;
}

// ---- Witnesses: concrete inputs where the model gives a known answer ----
lemma WitnessSort()
  ensures var a := Rcp(U("ab"), NoText, NoText, AnInt(5), U("NOT_RELATED"), false);
    var b := Rcp(U("a"), NoText, NoText, NoInt, U("UNRESOLVED"), false);
    var c := Rcp(U("b"), NoText, NoText, AnInt(1), U("CO_CONSORTIUM_MEMBER"), true);
    Sort([a, c, b]) == [b, a, c] && Flagged(Sort([a, c, b])) == [c]
{
  var a := Rcp(U("ab"), NoText, NoText, AnInt(5), U("NOT_RELATED"), false);
  var b := Rcp(U("a"), NoText, NoText, NoInt, U("UNRESOLVED"), false);
  var c := Rcp(U("b"), NoText, NoText, AnInt(1), U("CO_CONSORTIUM_MEMBER"), true);
  assert U("ab") == [97, 98] && U("a") == [97] && U("b") == [98];
  assert [a, c, b][..2] == [a, c] && [a, c][..1] == [a] && [a][..0] == [];
  assert Sort([a]) == [a];
  assert !Less(c.ref, a.ref); assert Insert(c, [a]) == [a] + Insert(c, []);
  assert Sort([a, c]) == [a, c];
  assert Less([97], [97, 98]) by { assert [97][1..] == [] && [97, 98][1..] == [98]; }
  assert Sort([a, c, b]) == [b, a, c];
  var s := [b, a, c]; assert s[..2] == [b, a] && s[..1] == [b] && s[..0] == [];
  assert Flagged([b]) == []; assert Flagged([b, a]) == []; assert Flagged(s) == [c];
}
lemma WitnessAmounts()
  ensures Fixed2(-1205) == U("-12.05") && Fixed2(7) == U("0.07")
  ensures var r := Rcp(U("x"), NoText, NoText, AnInt(100), U("SAME_ULTIMATE_PARENT"), true); Status([r], true, 100, 100) == U("AT_OR_ABOVE_THRESHOLD") && Status([r], true, 99, 100) == U("BELOW_THRESHOLD")
{
  assert IntStr(12) == IntStr(1) + [50]; assert IntStr(5) == [53]; assert IntStr(0) == [48]; assert IntStr(7) == [55];
  assert U("-12.05") == [45, 49, 50, 46, 48, 53]; assert U("0.07") == [48, 46, 48, 55];
}
