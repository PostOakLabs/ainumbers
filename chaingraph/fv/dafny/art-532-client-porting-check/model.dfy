// Dafny model of compute() for art-532-client-porting-check.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units. Numbers are exact reals
// (the driver passes each input double's exact value), and all arithmetic is exact.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MInt = NoInt | AnInt(n: int)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
opaque function U(t: string): seq<int> ensures |U(t)| == |t| { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// pp = pp || {}: anything that is not an object has none of the fields read (an array has no such members either).
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then Lookup(pp.v.o, key) else None }
function Arr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
// p && typeof p === 'object' ? p : {}
function Member(row: J, key: seq<int>): Opt { if row.JObj? then Lookup(row.o, key) else None }
// v ?? null
function OrNull(x: Opt): J { if x.None? then JNull else x.v }

// ---- Text ----
predicate IsWs(k: int) {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
// isNonEmptyString(v) ? v.trim() : none
function NonEmpty(x: Opt): seq<int> { if x.Some? && x.v.JStr? then Trim(x.v.s) else [] }
predicate Ascii(s: seq<int>) { forall i :: 0 <= i < |s| ==> 0 <= s[i] < 128 }
// toUpperCase, for ASCII text (other text is outside the model).
function Upper(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }

// String(v) for a value that is not a safe-integer amount; whole numbers below 10^21 in size are written in full,
// other numbers are outside the model (Unm); an object with its own toString member throws, as the kernel does.
datatype TR = TOk(t: seq<int>) | TUnm | TThrow
function Comb(a: TR, b: TR): TR { if a.TThrow? || b.TThrow? then TThrow else if a.TUnm? || b.TUnm? then TUnm else TOk(a.t + [44] + b.t) }
const E21: real := 1000000000000000000000.0
function JText(v: J): TR decreases v {
  match v
  case JNull => TOk([])
  case JBool(b) => TOk(if b then U("true") else U("false"))
  case JNum(r) => if r == r.Floor as real && -E21 < r < E21 then TOk(IntText(r.Floor)) else TUnm
  case JStr(s) => TOk(s)
  case JObj(o) => if Lookup(o, U("toString")).Some? then TThrow else TOk(U("[object Object]"))
  case JArr(a) => JoinText(a)
}
// Array.prototype.join(","): null becomes "".
function JoinText(a: seq<J>): TR decreases a {
  if |a| == 0 then TOk([])
  else if |a| == 1 then (assert a[0] in a; JText(a[0]))
  else (assert a[|a| - 1] in a; Comb(JoinText(a[..|a| - 1]), JText(a[|a| - 1])))
}

// ---- Amounts ----
const SAFE: int := 9007199254740991
predicate SafeInt(x: Opt) { x.Some? && x.v.JNum? && x.v.r == x.v.r.Floor as real && -SAFE <= x.v.r.Floor <= SAFE }
function SafeVal(x: Opt): int { if SafeInt(x) then x.v.r.Floor else 0 }
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: J)
// The rejection of an amount that is not a safe integer, or a model limit (Unm) or a throw.
datatype RR = RNone | ROne(r: Rej) | RUnm | RThrow
opaque function AmountRej(x: Opt, where: seq<int>): RR {
  if SafeInt(x) then RNone
  else if x.None? || x.v == JNull || x.v == JStr([]) then ROne(Rej(where, U("absent"), JNull))
  else if x.v.JNum? then ROne(Rej(where, U("not a safe integer number of minor units"), x.v))
  else
    var ty := if x.v.JStr? then U("string") else if x.v.JBool? then U("boolean") else U("object");
    match JText(x.v)
    case TOk(t) => ROne(Rej(where, U("expected an integer number of minor units, got ") + ty, JStr(t)))
    case TUnm => RUnm
    case TThrow => RThrow
}
// display(minor): sign, whole units, two-digit hundredths.
function Display(m: int): seq<int> {
  var a := if m < 0 then -m else m;
  (if m < 0 then [45] else []) + NatText(a / 100) + [46] + (if a % 100 < 10 then [48] else []) + NatText(a % 100)
}

// ---- ISO-8601 UTC datetime ----
predicate D(c: int) { 48 <= c <= 57 }
function Dv(s: seq<int>, i: int, n: nat): int requires 0 <= i && i + n <= |s| decreases n { if n == 0 then 0 else Dv(s, i, n - 1) * 10 + (s[i + n - 1] - 48) }
predicate AllD(s: seq<int>, i: int, j: int) requires 0 <= i <= j <= |s| { forall k :: i <= k < j ==> D(s[k]) }
// The text after the minutes: "", ":ss", ".f+", ":ss.f+", then "Z".
predicate TailOk(t: seq<int>) {
  |t| >= 1 && t[|t| - 1] == 90 && var u := t[..|t| - 1];
  (|u| == 0) || (|u| >= 3 && u[0] == 58 && D(u[1]) && D(u[2]) && (|u| == 3 || FracOk(u[3..]))) || FracOk(u)
}
predicate FracOk(f: seq<int>) { |f| >= 2 && f[0] == 46 && AllD(f, 1, |f|) }
predicate Shape(s: seq<int>) {
  |s| >= 17 && AllD(s, 0, 4) && s[4] == 45 && AllD(s, 5, 7) && s[7] == 45 && AllD(s, 8, 10) && s[10] == 84 && AllD(s, 11, 13) && s[13] == 58 && AllD(s, 14, 16) && TailOk(s[16..])
}
function Floor(a: int, b: int): int requires b > 0 { if a >= 0 then a / b else -((-a + b - 1) / b) }
// Days from 1970-01-01 to the first of month m of year y (the proleptic Gregorian calendar).
function DaysFromCivil(y0: int, m: int): int {
  var y := if m <= 2 then y0 - 1 else y0;
  var era := Floor(y, 400); var yoe := y - era * 400;
  var mp := if m > 2 then m - 3 else m + 9;
  var doy := (153 * mp + 2) / 5;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
// Date.parse of a text of the right shape: milliseconds, or none when a field is out of range.
function ParseMs(s: seq<int>): MInt requires Shape(s) {
  var y := Dv(s, 0, 4); var mo := Dv(s, 5, 2); var d := Dv(s, 8, 2); var h := Dv(s, 11, 2); var mi := Dv(s, 14, 2);
  var u := s[16..|s| - 1];
  var hasSec := |u| >= 3 && u[0] == 58;
  var sec := if hasSec then Dv(u, 1, 2) else 0;
  var f := if hasSec then u[3..] else u;
  var fd := if |f| >= 2 then f[1..] else [];
  var ms := if |fd| >= 3 then Dv(fd, 0, 3) else if |fd| == 2 then Dv(fd, 0, 2) * 10 else if |fd| == 1 then Dv(fd, 0, 1) * 100 else 0;
  var fracZero := forall k :: 0 <= k < |fd| ==> fd[k] == 48;
  if mo < 1 || mo > 12 || d < 1 || d > 31 || h > 24 || mi > 59 || sec > 59 || (h == 24 && (mi != 0 || sec != 0 || !fracZero)) then NoInt
  else AnInt((DaysFromCivil(y, mo) + d - 1) * 86400000 + h * 3600000 + mi * 60000 + sec * 1000 + ms)
}
opaque function IsoMs(x: Opt): MInt { if x.Some? && x.v.JStr? && Shape(x.v.s) then ParseMs(x.v.s) else NoInt }

// ---- Records ----
datatype Pos = Pos(id: seq<int>, kind: seq<int>, ccy: seq<int>, units: int, display: seq<int>, complete: bool)
datatype Status = Consented | Declined | Pending | NotRequested
datatype Verdict = NoPositions | WindowMissed | NoConsent | PositionsIncomplete | CollateralIncomplete | Portable

// One position or collateral row: its record, its rejections in order, and whether it is outside the model.
datatype RowOut = RowOut(p: Pos, rej: seq<Rej>, sev: nat)
function RowOf(row: J, i: nat, coll: bool): RowOut {
  var idk := if coll then U("collateral_id") else U("position_id");
  var kindk := if coll then U("asset_type") else U("product_type");
  var amtk := if coll then U("amount_minor_units") else U("notional_minor_units");
  var base := if coll then U("collateral[") else U("positions[");
  var id := NonEmpty(Member(row, idk));
  var kind := NonEmpty(Member(row, kindk));
  var c := NonEmpty(Member(row, U("currency")));
  var amt := Member(row, amtk);
  var ar := AmountRej(amt, base + NatText(i) + U("].") + amtk);
  var cm := Member(row, U("complete"));
  var complete := cm == Some(JBool(true));
  var cr := if cm == Some(JBool(true)) || cm == Some(JBool(false)) then [] else [Rej(base + NatText(i) + U("].complete"), U("absent -- must be explicitly declared true or false, never assumed"), JNull)];
  var units := SafeVal(amt);
  RowOut(Pos(if id == [] then (if coll then U("UNLABELLED-COLL-") else U("UNLABELLED-POS-")) + NatText(i + 1) else id,
             if kind == [] then U("unspecified") else kind, if c == [] then U("USD") else Upper(c), units, Display(units), complete),
         (if ar.ROne? then [ar.r] else []) + cr,
         if ar.RThrow? then 2 else if ar.RUnm? || !Ascii(c) then 1 else 0)
}
function Rows(rows: seq<J>, coll: bool): seq<RowOut> { seq(|rows|, i requires 0 <= i < |rows| => RowOf(rows[i], i, coll)) }
function Recs(rs: seq<RowOut>): seq<Pos> { seq(|rs|, i requires 0 <= i < |rs| => rs[i].p) }
function RejsOf(rs: seq<RowOut>): seq<Rej> decreases |rs| { if |rs| == 0 then [] else RejsOf(rs[..|rs| - 1]) + rs[|rs| - 1].rej }
function SevOf(rs: seq<RowOut>): nat decreases |rs| { if |rs| == 0 then 0 else var a := SevOf(rs[..|rs| - 1]); var b := rs[|rs| - 1].sev; if a >= b then a else b }
function Total(ps: seq<Pos>): int decreases |ps| { if |ps| == 0 then 0 else Total(ps[..|ps| - 1]) + ps[|ps| - 1].units }
function CountIncomplete(ps: seq<Pos>): nat decreases |ps| { if |ps| == 0 then 0 else CountIncomplete(ps[..|ps| - 1]) + (if ps[|ps| - 1].complete then 0 else 1) }

function StatusText(s: Status): seq<int> { match s case Consented => U("consented") case Declined => U("declined") case Pending => U("pending") case NotRequested => U("not_requested") }
datatype MStatus = NoStatus | AStatus(st: Status)
function StatusOf(x: Opt): MStatus {
  if x == Some(JStr(U("consented"))) then AStatus(Consented) else if x == Some(JStr(U("declined"))) then AStatus(Declined)
  else if x == Some(JStr(U("pending"))) then AStatus(Pending) else if x == Some(JStr(U("not_requested"))) then AStatus(NotRequested) else NoStatus
}

// Math.round(diff / 60000)
function RoundMinutes(diff: int): int { Floor(diff + 30000, 60000) }
function Hours(x: Opt): MInt { if SafeInt(x) && SafeVal(x) > 0 then AnInt(SafeVal(x)) else NoInt }

function Line1(client: seq<int>, backup: seq<int>, st: MStatus): seq<int> {
  U("Client reference ") + client + U("; backup clearing member ") + (if backup == [] then U("MISSING") else backup) + U(", consent status ")
  + (if st.AStatus? then StatusText(st.st) else U("MISSING")) + U(" (PFMI Principle 14).")
}
function RejLine(n: nat): seq<int> {
  NatText(n) + (if n == 1 then U(" supplied value was not usable and was treated as absent or zero. Each one is named in rejected_inputs.")
                else U(" supplied values were not usable and were treated as absent or zero. Each one is named in rejected_inputs."))
}
const PORTABLE_LINE: seq<int> := U("On these figures the client's positions and collateral are complete, the backup member has consented, and the declared porting window has not elapsed (17 CFR 240.15c3-3a where a broker-dealer customer-protection structure is in view). This is an evaluation of the supplied snapshot, not a guarantee that porting will in fact occur.")
const NOT_PORTABLE_LINE: seq<int> := U("On these figures the client is not portable as declared. This is an evaluation of the supplied snapshot, not a determination that any party has breached PFMI Principle 14 or SEC Rule 15c3-3a.")
const NO_POSITIONS_LINE: seq<int> := U("No positions were declared, so there is nothing to evaluate for porting. This is a defined outcome under the finite gate, not an error.")
function Rationale(client: seq<int>, backup: seq<int>, st: MStatus, pos: seq<Pos>, coll: seq<Pos>, tn: int, tc: int, el: MInt, win: MInt, hours: MInt, v: Verdict, nrej: nat): seq<seq<int>> {
  [Line1(client, backup, st)]
  + (if |pos| == 0 then [NO_POSITIONS_LINE]
     else [NatText(|pos|) + U(" position(s) declared totalling ") + Display(tn) + U(" notional, ") + NatText(CountIncomplete(pos)) + U(" not yet declared complete."),
           NatText(|coll|) + U(" collateral component(s) declared totalling ") + Display(tc) + U(", ") + NatText(CountIncomplete(coll)) + U(" not yet declared complete.")]
          + (if el.AnInt? && win.AnInt? && hours.AnInt? then [U("Elapsed time since the default event is ") + IntText(el.n) + U(" minute(s) against a declared porting window of ") + IntText(win.n) + U(" minute(s) (") + IntText(hours.n) + U(" hour(s)).")] else []))
  + [if v == Portable then PORTABLE_LINE else NOT_PORTABLE_LINE]
  + (if nrej > 0 then [RejLine(nrej)] else [])
}

datatype Out =
  | Rejected
  | Unmodelled
  | Payload(client: seq<int>, backup: seq<int>, status: MStatus, defaultAt: J, evaluatedAt: J, hours: MInt, elapsed: MInt, window: MInt, missed: bool,
            positions: seq<Pos>, totalN: int, posComplete: bool, collateral: seq<Pos>, totalC: int, collComplete: bool, verdict: Verdict,
            rejected: seq<Rej>, rationale: seq<seq<int>>)

function TopRej(pp: Opt): seq<Rej> {
  (if NonEmpty(Field(pp, U("client_ref"))) == [] then [Rej(U("client_ref"), U("absent"), JNull)] else [])
  + (if NonEmpty(Field(pp, U("backup_member_id"))) == [] then [Rej(U("backup_member_id"), U("absent"), JNull)] else [])
  + (if StatusOf(Field(pp, U("backup_member_consent_status"))).NoStatus? then [Rej(U("backup_member_consent_status"), U("absent or not one of consented/declined/pending/not_requested"), OrNull(Field(pp, U("backup_member_consent_status"))))] else [])
  + (if IsoMs(Field(pp, U("default_event_at"))).NoInt? then [Rej(U("default_event_at"), U("absent or not a full ISO-8601 UTC datetime"), OrNull(Field(pp, U("default_event_at"))))] else [])
  + (if IsoMs(Field(pp, U("evaluated_at"))).NoInt? then [Rej(U("evaluated_at"), U("absent or not a full ISO-8601 UTC datetime"), OrNull(Field(pp, U("evaluated_at"))))] else [])
  + (if Hours(Field(pp, U("porting_window_hours"))).NoInt? then [Rej(U("porting_window_hours"), U("absent or not a positive integer number of hours"), OrNull(Field(pp, U("porting_window_hours"))))] else [])
}

opaque function Compute(pp: Opt): Out {
  var cr := NonEmpty(Field(pp, U("client_ref")));
  var client := if cr == [] then U("UNLABELLED-CLIENT") else cr;
  var backup := NonEmpty(Field(pp, U("backup_member_id")));
  var st := StatusOf(Field(pp, U("backup_member_consent_status")));
  var d := IsoMs(Field(pp, U("default_event_at")));
  var e := IsoMs(Field(pp, U("evaluated_at")));
  var hours := Hours(Field(pp, U("porting_window_hours")));
  var el := if d.AnInt? && e.AnInt? && hours.AnInt? then AnInt(RoundMinutes(e.n - d.n)) else NoInt;
  var win := if d.AnInt? && e.AnInt? && hours.AnInt? then AnInt(hours.n * 60) else NoInt;
  var missed := el.AnInt? && win.AnInt? && el.n > win.n;
  var prs := Rows(Arr(Field(pp, U("positions"))), false);
  var crs := Rows(Arr(Field(pp, U("collateral"))), true);
  var pos := Recs(prs); var coll := Recs(crs);
  var tn := Total(pos); var tc := Total(coll);
  var pc := |pos| > 0 && CountIncomplete(pos) == 0;
  var cc := |coll| == 0 || CountIncomplete(coll) == 0;
  var v := if |pos| == 0 then NoPositions else if missed then WindowMissed else if st != AStatus(Consented) then NoConsent
           else if !pc then PositionsIncomplete else if !cc then CollateralIncomplete else Portable;
  var rej := TopRej(pp) + RejsOf(prs) + RejsOf(crs);
  var sev := if SevOf(prs) >= SevOf(crs) then SevOf(prs) else SevOf(crs);
  if sev >= 2 then Rejected
  else if sev == 1 then Unmodelled
  else Payload(client, backup, st, OrNull(Field(pp, U("default_event_at"))), OrNull(Field(pp, U("evaluated_at"))), hours, el, win, missed,
               pos, tn, pc, coll, tc, cc, v, rej, Rationale(client, backup, st, pos, coll, tn, tc, el, win, hours, v, |rej|))
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Payload? ==> |o.positions| == |SArr(SF(pp, U("positions")))| && |o.collateral| == |SArr(SF(pp, U("collateral")))|
  ensures o.Payload? ==> o.totalN == SSum(o.positions) && o.totalC == SSum(o.collateral)
  ensures o.Payload? ==> (o.posComplete <==> |o.positions| > 0 && forall i :: 0 <= i < |o.positions| ==> o.positions[i].complete) && (o.collComplete <==> forall i :: 0 <= i < |o.collateral| ==> o.collateral[i].complete)
  ensures o.Payload? ==> (o.verdict == NoPositions <==> |o.positions| == 0)
  ensures o.Payload? ==> (o.verdict == WindowMissed <==> |o.positions| > 0 && o.missed)
  ensures o.Payload? ==> (o.verdict == NoConsent <==> |o.positions| > 0 && !o.missed && o.status != AStatus(Consented))
  ensures o.Payload? ==> (o.verdict == Portable <==> |o.positions| > 0 && !o.missed && o.status == AStatus(Consented) && o.posComplete && o.collComplete)
  ensures o.Payload? ==> (o.missed <==> o.elapsed.AnInt? && o.window.AnInt? && o.elapsed.n > o.window.n) && (o.window.AnInt? <==> o.elapsed.AnInt?)
  ensures o.Payload? && o.window.AnInt? ==> o.hours.AnInt? && o.hours.n > 0 && o.window.n == 60 * o.hours.n
  ensures o.Payload? && o.elapsed.AnInt? ==> IsoMs(SF(pp, U("default_event_at"))).AnInt? && IsoMs(SF(pp, U("evaluated_at"))).AnInt? && 60000 * o.elapsed.n - 30000 <= IsoMs(SF(pp, U("evaluated_at"))).n - IsoMs(SF(pp, U("default_event_at"))).n < 60000 * o.elapsed.n + 30000
  ensures o.Payload? ==> forall i :: 0 <= i < |o.positions| ==> o.positions[i].units == SAmount(SMem(SArr(SF(pp, U("positions")))[i], U("notional_minor_units"))) && o.positions[i].display == SDisplay(o.positions[i].units) && (o.positions[i].complete <==> SMem(SArr(SF(pp, U("positions")))[i], U("complete")) == Some(JBool(true)))
  ensures o.Payload? ==> forall i :: 0 <= i < |o.collateral| ==> o.collateral[i].units == SAmount(SMem(SArr(SF(pp, U("collateral")))[i], U("amount_minor_units"))) && o.collateral[i].display == SDisplay(o.collateral[i].units) && (o.collateral[i].complete <==> SMem(SArr(SF(pp, U("collateral")))[i], U("complete")) == Some(JBool(true)))
  ensures o.Payload? ==> forall i :: 0 <= i < |o.positions| ==> (SMem(SArr(SF(pp, U("positions")))[i], U("complete")) != Some(JBool(true)) && SMem(SArr(SF(pp, U("positions")))[i], U("complete")) != Some(JBool(false)) ==> Rej(U("positions[") + NatText(i) + U("].complete"), U("absent -- must be explicitly declared true or false, never assumed"), JNull) in o.rejected)
  ensures o.Payload? ==> o.defaultAt == (if SF(pp, U("default_event_at")).Some? then SF(pp, U("default_event_at")).v else JNull) && o.evaluatedAt == (if SF(pp, U("evaluated_at")).Some? then SF(pp, U("evaluated_at")).v else JNull)
  ensures o.Payload? ==> |o.rationale| == (if |o.positions| == 0 then 3 else if o.elapsed.AnInt? then 5 else 4) + (if o.rejected == [] then 0 else 1) && o.rationale[|o.rationale| - 1] == (if o.rejected == [] then (if o.verdict == Portable then PORTABLE_LINE else NOT_PORTABLE_LINE) else RejLine(|o.rejected|))
{
  o := Compute(pp);
  C1(pp, o); C2(pp, o); C3(pp, o); C4(pp, o); C5(pp, o); C6(pp, o);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

// ---- Specification helpers (separate from the model's functions) ----
function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[|ps| - 1].0 == key && SFind(ps[..|ps| - 1], key).None? then Some(ps[|ps| - 1].1) else SFind(ps[..|ps| - 1], key) }
function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
function SArr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
function SMem(row: J, key: seq<int>): Opt { if row.JObj? then SFind(row.o, key) else None }
function SSum(ps: seq<Pos>): int decreases |ps| { if |ps| == 0 then 0 else ps[0].units + SSum(ps[1..]) }
// A safe-integer JSON number keeps its value; anything else counts as 0.
function SAmount(x: Opt): int { if x.Some? && x.v.JNum? && x.v.r.Floor as real == x.v.r && -9007199254740991 <= x.v.r.Floor <= 9007199254740991 then x.v.r.Floor else 0 }
// Two decimals of a whole number of hundredths, with a minus sign when negative.
function SDigits(n: nat): seq<int> decreases n { if n == 0 then [] else SDigits(n / 10) + [48 + n % 10] }
function SDisplay(m: int): seq<int> {
  var a := if m < 0 then -m else m; var w := a / 100;
  (if m < 0 then U("-") else []) + (if w == 0 then U("0") else SDigits(w)) + U(".") + [48 + (a % 100) / 10, 48 + a % 10]
}

// ---- Lemmas ----
lemma FindEq(ps: seq<(seq<int>, J)>, k: seq<int>) ensures SFind(ps, k) == Lookup(ps, k) decreases |ps|
{
  if |ps| > 0 {
    FindEq(ps[..|ps| - 1], k); FindEq(ps[1..], k);
    if |ps| > 1 { FindEq(ps[1..][..|ps[1..]| - 1], k); assert ps[1..][..|ps[1..]| - 1] == ps[..|ps| - 1][1..]; FindEq(ps[..|ps| - 1][1..], k); LookupTail(ps, k); }
  }
}
lemma LookupTail(ps: seq<(seq<int>, J)>, k: seq<int>) requires |ps| > 0
  ensures Lookup(ps, k) == if Lookup(ps[..|ps| - 1], k).Some? then Lookup(ps[..|ps| - 1], k) else if ps[|ps| - 1].0 == k then Some(ps[|ps| - 1].1) else None
  decreases |ps|
{ if |ps| > 1 && ps[0].0 != k { LookupTail(ps[1..], k); assert ps[1..][..|ps[1..]| - 1] == ps[..|ps| - 1][1..]; } }
lemma FieldEq(pp: Opt, k: seq<int>) ensures SF(pp, k) == Field(pp, k) { if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, k); } }
lemma MemEq(row: J, k: seq<int>) ensures SMem(row, k) == Member(row, k) { if row.JObj? { FindEq(row.o, k); } }
lemma SumEq(ps: seq<Pos>) ensures Total(ps) == SSum(ps) decreases |ps| {
  if |ps| > 0 { SumEq(ps[..|ps| - 1]); SumEq(ps[1..]); if |ps| > 1 { assert ps[1..][..|ps[1..]| - 1] == ps[..|ps| - 1][1..]; SumEq(ps[..|ps| - 1][1..]); } }
}
lemma IncEq(ps: seq<Pos>) ensures CountIncomplete(ps) == 0 <==> forall i :: 0 <= i < |ps| ==> ps[i].complete decreases |ps| {
  if |ps| > 0 { IncEq(ps[..|ps| - 1]); }
}
lemma DigitsEq(n: nat) ensures n > 0 ==> SDigits(n) == NatText(n) decreases n { if n >= 10 { DigitsEq(n / 10); } }
lemma DisplayEq(m: int) ensures Display(m) == SDisplay(m) {
  reveal U(); var a := if m < 0 then -m else m; DigitsEq(a / 100);
  assert U("-") == [45]; assert U("0") == [48]; assert U(".") == [46];
  var f := a % 100; assert f % 10 == a % 10;
  if f < 10 { assert NatText(f) == [48 + f]; assert f / 10 == 0; } else { assert NatText(f / 10) == [48 + f / 10]; assert NatText(f) == [48 + f / 10, 48 + f % 10]; }
  if a / 100 == 0 { assert NatText(a / 100) == [48]; }
}
lemma RejsIn(rs: seq<RowOut>, i: int) requires 0 <= i < |rs| ensures forall r :: r in rs[i].rej ==> r in RejsOf(rs) decreases |rs| {
  if i < |rs| - 1 { RejsIn(rs[..|rs| - 1], i); }
}
lemma SevZero(rs: seq<RowOut>) requires SevOf(rs) == 0 ensures forall i :: 0 <= i < |rs| ==> rs[i].sev == 0 decreases |rs| {
  if |rs| > 0 { SevZero(rs[..|rs| - 1]); }
}

lemma Base(pp: Opt) requires Compute(pp).Payload?
  ensures Compute(pp).positions == Recs(Rows(Arr(Field(pp, U("positions"))), false))
  ensures Compute(pp).collateral == Recs(Rows(Arr(Field(pp, U("collateral"))), true))
  ensures Compute(pp).rejected == TopRej(pp) + RejsOf(Rows(Arr(Field(pp, U("positions"))), false)) + RejsOf(Rows(Arr(Field(pp, U("collateral"))), true))
  ensures var o := Compute(pp); o.totalN == Total(o.positions) && o.totalC == Total(o.collateral) && (o.posComplete <==> |o.positions| > 0 && CountIncomplete(o.positions) == 0) && (o.collComplete <==> |o.collateral| == 0 || CountIncomplete(o.collateral) == 0)
  ensures var o := Compute(pp); o.verdict == (if |o.positions| == 0 then NoPositions else if o.missed then WindowMissed else if o.status != AStatus(Consented) then NoConsent else if !o.posComplete then PositionsIncomplete else if !o.collComplete then CollateralIncomplete else Portable)
  ensures var o := Compute(pp); var d := IsoMs(Field(pp, U("default_event_at"))); var e := IsoMs(Field(pp, U("evaluated_at"))); var h := Hours(Field(pp, U("porting_window_hours")));
    o.hours == h && o.elapsed == (if d.AnInt? && e.AnInt? && h.AnInt? then AnInt(RoundMinutes(e.n - d.n)) else NoInt) && o.window == (if d.AnInt? && e.AnInt? && h.AnInt? then AnInt(h.n * 60) else NoInt) && (o.missed <==> o.elapsed.AnInt? && o.window.AnInt? && o.elapsed.n > o.window.n)
  ensures var o := Compute(pp); o.defaultAt == OrNull(Field(pp, U("default_event_at"))) && o.evaluatedAt == OrNull(Field(pp, U("evaluated_at")))
  ensures var o := Compute(pp); o.rationale == Rationale(o.client, o.backup, o.status, o.positions, o.collateral, o.totalN, o.totalC, o.elapsed, o.window, o.hours, o.verdict, |o.rejected|)
  ensures SevOf(Rows(Arr(Field(pp, U("positions"))), false)) == 0 && SevOf(Rows(Arr(Field(pp, U("collateral"))), true)) == 0
{ reveal Compute(); }

lemma C1(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.Payload? ==> |o.positions| == |SArr(SF(pp, U("positions")))| && |o.collateral| == |SArr(SF(pp, U("collateral")))|
  ensures o.Payload? ==> o.totalN == SSum(o.positions) && o.totalC == SSum(o.collateral)
  ensures o.Payload? ==> (o.posComplete <==> |o.positions| > 0 && forall i :: 0 <= i < |o.positions| ==> o.positions[i].complete) && (o.collComplete <==> forall i :: 0 <= i < |o.collateral| ==> o.collateral[i].complete)
{ if o.Payload? { Base(pp); FieldEq(pp, U("positions")); FieldEq(pp, U("collateral")); SumEq(o.positions); SumEq(o.collateral); IncEq(o.positions); IncEq(o.collateral); } }

lemma C2(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.Payload? ==> (o.verdict == NoPositions <==> |o.positions| == 0)
  ensures o.Payload? ==> (o.verdict == WindowMissed <==> |o.positions| > 0 && o.missed)
  ensures o.Payload? ==> (o.verdict == NoConsent <==> |o.positions| > 0 && !o.missed && o.status != AStatus(Consented))
  ensures o.Payload? ==> (o.verdict == Portable <==> |o.positions| > 0 && !o.missed && o.status == AStatus(Consented) && o.posComplete && o.collComplete)
  ensures o.Payload? ==> (o.missed <==> o.elapsed.AnInt? && o.window.AnInt? && o.elapsed.n > o.window.n) && (o.window.AnInt? <==> o.elapsed.AnInt?)
  ensures o.Payload? && o.window.AnInt? ==> o.hours.AnInt? && o.hours.n > 0 && o.window.n == 60 * o.hours.n
{ if o.Payload? { Base(pp); } }

lemma C3(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.Payload? && o.elapsed.AnInt? ==> IsoMs(SF(pp, U("default_event_at"))).AnInt? && IsoMs(SF(pp, U("evaluated_at"))).AnInt? && 60000 * o.elapsed.n - 30000 <= IsoMs(SF(pp, U("evaluated_at"))).n - IsoMs(SF(pp, U("default_event_at"))).n < 60000 * o.elapsed.n + 30000
  ensures o.Payload? ==> o.defaultAt == (if SF(pp, U("default_event_at")).Some? then SF(pp, U("default_event_at")).v else JNull) && o.evaluatedAt == (if SF(pp, U("evaluated_at")).Some? then SF(pp, U("evaluated_at")).v else JNull)
{ if o.Payload? { Base(pp); FieldEq(pp, U("default_event_at")); FieldEq(pp, U("evaluated_at")); } }

lemma C4(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.Payload? ==> |o.positions| == |SArr(SF(pp, U("positions")))| && |o.collateral| == |SArr(SF(pp, U("collateral")))|
  ensures o.Payload? ==> forall i :: 0 <= i < |o.positions| ==> o.positions[i].units == SAmount(SMem(SArr(SF(pp, U("positions")))[i], U("notional_minor_units"))) && o.positions[i].display == SDisplay(o.positions[i].units) && (o.positions[i].complete <==> SMem(SArr(SF(pp, U("positions")))[i], U("complete")) == Some(JBool(true)))
  ensures o.Payload? ==> forall i :: 0 <= i < |o.collateral| ==> o.collateral[i].units == SAmount(SMem(SArr(SF(pp, U("collateral")))[i], U("amount_minor_units"))) && o.collateral[i].display == SDisplay(o.collateral[i].units) && (o.collateral[i].complete <==> SMem(SArr(SF(pp, U("collateral")))[i], U("complete")) == Some(JBool(true)))
{
  if o.Payload? {
    Base(pp); FieldEq(pp, U("positions")); FieldEq(pp, U("collateral"));
    var rows := Arr(Field(pp, U("positions"))); var crows := Arr(Field(pp, U("collateral")));
    forall i | 0 <= i < |o.positions| ensures o.positions[i].units == SAmount(SMem(rows[i], U("notional_minor_units"))) && o.positions[i].display == SDisplay(o.positions[i].units) && (o.positions[i].complete <==> SMem(rows[i], U("complete")) == Some(JBool(true))) {
      MemEq(rows[i], U("notional_minor_units")); MemEq(rows[i], U("complete")); DisplayEq(o.positions[i].units);
    }
    forall i | 0 <= i < |o.collateral| ensures o.collateral[i].units == SAmount(SMem(crows[i], U("amount_minor_units"))) && o.collateral[i].display == SDisplay(o.collateral[i].units) && (o.collateral[i].complete <==> SMem(crows[i], U("complete")) == Some(JBool(true))) {
      MemEq(crows[i], U("amount_minor_units")); MemEq(crows[i], U("complete")); DisplayEq(o.collateral[i].units);
    }
  }
}

lemma C5(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.Payload? ==> |o.positions| == |SArr(SF(pp, U("positions")))| && |o.collateral| == |SArr(SF(pp, U("collateral")))|
  ensures o.Payload? ==> forall i :: 0 <= i < |o.positions| ==> (SMem(SArr(SF(pp, U("positions")))[i], U("complete")) != Some(JBool(true)) && SMem(SArr(SF(pp, U("positions")))[i], U("complete")) != Some(JBool(false)) ==> Rej(U("positions[") + NatText(i) + U("].complete"), U("absent -- must be explicitly declared true or false, never assumed"), JNull) in o.rejected)
{
  if o.Payload? {
    Base(pp); FieldEq(pp, U("positions")); FieldEq(pp, U("collateral"));
    var rows := Arr(Field(pp, U("positions"))); var prs := Rows(rows, false);
    forall i | 0 <= i < |o.positions| && SMem(rows[i], U("complete")) != Some(JBool(true)) && SMem(rows[i], U("complete")) != Some(JBool(false))
      ensures Rej(U("positions[") + NatText(i) + U("].complete"), U("absent -- must be explicitly declared true or false, never assumed"), JNull) in o.rejected {
      MemEq(rows[i], U("complete")); RejsIn(prs, i);
      var r := Rej(U("positions[") + NatText(i) + U("].complete"), U("absent -- must be explicitly declared true or false, never assumed"), JNull);
      assert r in prs[i].rej; assert r in RejsOf(prs);
    }
  }
}

lemma C6(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.Payload? ==> |o.rationale| == (if |o.positions| == 0 then 3 else if o.elapsed.AnInt? then 5 else 4) + (if o.rejected == [] then 0 else 1) && o.rationale[|o.rationale| - 1] == (if o.rejected == [] then (if o.verdict == Portable then PORTABLE_LINE else NOT_PORTABLE_LINE) else RejLine(|o.rejected|))
{ if o.Payload? { Base(pp); } }

method AssertSpec(pp: Opt) {
  var o := TwinCompute(pp);
  assert o.Payload? ==> |o.positions| == |SArr(SF(pp, U("positions")))| && |o.collateral| == |SArr(SF(pp, U("collateral")))|;
  assert o.Payload? ==> o.totalN == SSum(o.positions) && o.totalC == SSum(o.collateral);
  assert o.Payload? ==> (o.posComplete <==> |o.positions| > 0 && forall i :: 0 <= i < |o.positions| ==> o.positions[i].complete) && (o.collComplete <==> forall i :: 0 <= i < |o.collateral| ==> o.collateral[i].complete);
  assert o.Payload? ==> (o.verdict == NoPositions <==> |o.positions| == 0);
  assert o.Payload? ==> (o.verdict == WindowMissed <==> |o.positions| > 0 && o.missed);
  assert o.Payload? ==> (o.verdict == NoConsent <==> |o.positions| > 0 && !o.missed && o.status != AStatus(Consented));
  assert o.Payload? ==> (o.verdict == Portable <==> |o.positions| > 0 && !o.missed && o.status == AStatus(Consented) && o.posComplete && o.collComplete);
  assert o.Payload? ==> (o.missed <==> o.elapsed.AnInt? && o.window.AnInt? && o.elapsed.n > o.window.n) && (o.window.AnInt? <==> o.elapsed.AnInt?);
  assert o.Payload? && o.window.AnInt? ==> o.hours.AnInt? && o.hours.n > 0 && o.window.n == 60 * o.hours.n;
  assert o.Payload? && o.elapsed.AnInt? ==> IsoMs(SF(pp, U("default_event_at"))).AnInt? && IsoMs(SF(pp, U("evaluated_at"))).AnInt? && 60000 * o.elapsed.n - 30000 <= IsoMs(SF(pp, U("evaluated_at"))).n - IsoMs(SF(pp, U("default_event_at"))).n < 60000 * o.elapsed.n + 30000;
  assert o.Payload? ==> forall i :: 0 <= i < |o.positions| ==> o.positions[i].units == SAmount(SMem(SArr(SF(pp, U("positions")))[i], U("notional_minor_units"))) && o.positions[i].display == SDisplay(o.positions[i].units) && (o.positions[i].complete <==> SMem(SArr(SF(pp, U("positions")))[i], U("complete")) == Some(JBool(true)));
  assert o.Payload? ==> forall i :: 0 <= i < |o.collateral| ==> o.collateral[i].units == SAmount(SMem(SArr(SF(pp, U("collateral")))[i], U("amount_minor_units"))) && o.collateral[i].display == SDisplay(o.collateral[i].units) && (o.collateral[i].complete <==> SMem(SArr(SF(pp, U("collateral")))[i], U("complete")) == Some(JBool(true)));
  assert o.Payload? ==> forall i :: 0 <= i < |o.positions| ==> (SMem(SArr(SF(pp, U("positions")))[i], U("complete")) != Some(JBool(true)) && SMem(SArr(SF(pp, U("positions")))[i], U("complete")) != Some(JBool(false)) ==> Rej(U("positions[") + NatText(i) + U("].complete"), U("absent -- must be explicitly declared true or false, never assumed"), JNull) in o.rejected);
  assert o.Payload? ==> o.defaultAt == (if SF(pp, U("default_event_at")).Some? then SF(pp, U("default_event_at")).v else JNull) && o.evaluatedAt == (if SF(pp, U("evaluated_at")).Some? then SF(pp, U("evaluated_at")).v else JNull);
  assert o.Payload? ==> |o.rationale| == (if |o.positions| == 0 then 3 else if o.elapsed.AnInt? then 5 else 4) + (if o.rejected == [] then 0 else 1) && o.rationale[|o.rationale| - 1] == (if o.rejected == [] then (if o.verdict == Portable then PORTABLE_LINE else NOT_PORTABLE_LINE) else RejLine(|o.rejected|));
}

const NOTE: seq<int> := U("Deterministic client-porting check over a caller-declared snapshot of positions, collateral, backup-member consent status, and porting window. Single-run and stateless: this tool holds no records, runs on no schedule, and retains nothing. The verdict evaluates the supplied snapshot; it is not a guarantee of a porting outcome and it does not itself move any position or collateral.")

// ---- Witnesses ----
lemma WitnessDisplay() ensures Display(-5) == U("-0.05") && Display(123456) == U("1234.56") && Display(0) == U("0.00") {
  reveal U(); assert NatText(0) == [48]; assert NatText(5) == [53]; assert NatText(1234) == NatText(123) + [52]; assert NatText(123) == NatText(12) + [51]; assert NatText(12) == NatText(1) + [50]; assert NatText(56) == NatText(5) + [54];
}
lemma WitnessMinutes() ensures RoundMinutes(30000) == 1 && RoundMinutes(29999) == 0 && RoundMinutes(-30000) == 0 && RoundMinutes(-30001) == -1 && RoundMinutes(172800000) == 2880 { }
