// Dafny model of compute() for art-654-perp-funding-implied-yield.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel's
// arithmetic is in doubles; the model does the same steps in exact arithmetic (see the notes on floating point).

datatype J = JNull | JUndef | JBool(b: bool) | JNum(r: real) | JNaN | JInf | JNegInf | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MReal = NoReal | AReal(r: real)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then (if ps[0].1 == JUndef then None else Some(ps[0].1)) else LookupPairs(ps[1..], key)
}
// pp is read as an object; anything else reads as {}, as the kernel's first line makes it.
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None }

const NOTE_OFFSHORE: seq<int> := U("offshore-8h-twap: funding_rate = premium_index + clamp(interest_rate - premium_index, -clamp_pct, +clamp_pct), applied to a TWAP-sampled premium index over the declared interval -- the continuous funding formula shape observed on offshore perpetual venues. The TWAP sampling and clamp bound are venue conventions this node lets the caller declare; the cited policy statement (see this node's cited_clause_digest) describes the funding-rate concept in general terms and does not itself prescribe this or any specific formula.")
const NOTE_PERIODIC: seq<int> := U("periodic-settlement: funding_rate = premium_index, a single point-in-time price-differential reset at the declared interval, with no interest-rate offset term and no clamp -- modeled as the simpler, more directly observable mechanism shape a regulated, manipulation-resistant contract market listing would plausibly use in place of a continuously-sampled offshore-style TWAP+clamp formula (see this node's cited_clause_digest for the reliability-at-every-funding-interval discussion this models against). The cited policy statement does not itself prescribe this or any specific formula -- this is a declared modeling choice (standards_basis: cites_informative), not a conformance claim against any venue's actual, unpublished-to-this-node computation.")
const SIGN_NOTE: seq<int> := U("Per the cited policy statement (see this node's cited_clause_digest): when the perpetual contract trades above the underlying spot/index price, long positions make payments while short positions receive them, and vice versa. funding_rate_pct > 0 with position_side=\"long\" therefore yields a positive (paying) funding_payment; the reverse holds for a short position or a negative rate.")
const SCOPE_VALID: seq<int> := U("Recomputes a caller-declared funding-rate formula and its simple-annualized implied yield from caller-declared inputs. Never fetches a live market price or a venue's actual current funding print, never asserts that any venue's own published print matches this recompute, and the mechanism formulas themselves are declared modeling conventions (see mechanism_note), not requirements drawn from the cited policy statement.")
const DISCLAIMER: seq<int> := U("Not financial advice. Verify actual funding mechanics, interval length, and historical prints with your venue before trading. For informational purposes only.")
const SCOPE_REFUSED: seq<int> := U("One or more declared inputs failed domain validation; no funding-rate or implied-yield figure is computed. Inputs are never silently clamped or coerced to a default \U{2014} correct every field named in domain_errors and resubmit.")
const ISSUE_TAIL: seq<int> := U(": a required value is missing, malformed or out of domain (numbers must be finite JSON numbers; strings, null and empty values are refused)")

const MECHANISMS: seq<seq<int>> := [U("offshore-8h-twap"), U("periodic-settlement")]
const CODES: seq<seq<int>> := [U("INVALID_FUNDING_MECHANISM"), U("INVALID_MARK_PRICE"), U("INVALID_INDEX_PRICE"), U("INVALID_INTERVAL_HOURS"),
  U("INVALID_POSITION_NOTIONAL"), U("INVALID_POSITION_SIDE"), U("INVALID_PREMIUM_INDEX_PCT"), U("INVALID_INTEREST_RATE_PCT"), U("INVALID_CLAMP_PCT"), U("INVALID_PREV_FUNDING_HASH")]

// Object.prototype.hasOwnProperty.call(MECHANISM_ALIASES, v) turns v into a property key with String(v): only the
// text "kalshi-periodic", or an array whose one element turns into that text, gives the key.
predicate AliasKey(v: J) decreases v {
  v == JStr(U("kalshi-periodic")) || (v.JArr? && |v.a| == 1 && (assert v.a[0] in v.a; AliasKey(v.a[0])))
}
function Mechanism(m: Opt): Opt { if m.Some? && AliasKey(m.v) then Some(JStr(U("periodic-settlement"))) else m }
predicate IsMech(m: Opt) { m.Some? && m.v.JStr? && m.v.s in MECHANISMS }
predicate IsNum(x: Opt) { x.Some? && x.v.JNum? }
function Num(x: Opt): real requires IsNum(x) { x.v.r }

predicate IsHex(c: int) { (48 <= c <= 57) || (97 <= c <= 102) }
// /^sha256:[0-9a-f]{64}$/
predicate HashText(s: seq<int>) { |s| == 71 && s[..7] == U("sha256:") && forall i :: 7 <= i < 71 ==> IsHex(s[i]) }

function Lower(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function LowerAll(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => Lower(s[i])) }
// code.slice('INVALID_'.length).toLowerCase()
function FieldOf(code: seq<int>): seq<int> { if |code| >= 8 then LowerAll(code[8..]) else [] }

function Round(x: real): int { (x + 1.0 / 2.0).Floor }
opaque function Round6(x: real): real { Round(x * 1000000.0) as real / 1000000.0 }
opaque function Round4(x: real): real { Round(x * 10000.0) as real / 10000.0 }
function Max(a: real, b: real): real { if a >= b then a else b }
function Min(a: real, b: real): real { if a <= b then a else b }

datatype Issue = Issue(field: seq<int>, reason: seq<int>)
datatype Out =
  | Refused(issues: seq<Issue>, rmech: MText, venue: MText, rinterval: MReal, rside: MText, prev: MText, errors: seq<seq<int>>, scope: seq<int>)
  | Valid(mech: seq<int>, venue: MText, mark: real, index: real, interval: real, side: seq<int>, notional: real, premium: real, interest: real,
          clamp: MReal, rate_pct: real, payment: real, direction: seq<int>, ppy: real, implied: real, prev: MText, chained: bool,
          mnote: seq<int>, snote: seq<int>, scope: seq<int>, disclaimer: seq<int>)

// The fields after validation, in the kernel's order of checks.
datatype In = In(mech: Opt, venue: MText, mark: Opt, index: Opt, interval: Opt, notional: Opt, side: Opt, premium: Opt, interest: Opt,
                 clampUsed: bool, clamp: Opt, prevGiven: bool, prev: Opt)

function Read(pp: Opt): In {
  var mech := Mechanism(Field(pp, U("funding_mechanism")));
  var v := Field(pp, U("venue"));
  var interest := Field(pp, U("interest_rate_pct"));
  var prev := Field(pp, U("prev_funding_hash"));
  In(mech, if v.Some? && v.v.JStr? && |v.v.s| > 0 then AText(v.v.s) else NoText,
     Field(pp, U("mark_price")), Field(pp, U("index_price")), Field(pp, U("interval_hours")), Field(pp, U("position_notional")),
     Field(pp, U("position_side")), Field(pp, U("premium_index_pct")), if interest.None? then Some(JNum(0.0)) else interest,
     mech == Some(JStr(U("offshore-8h-twap"))), Field(pp, U("clamp_pct")), prev.Some? && prev.v != JNull, prev)
}
predicate SideOk(x: Opt) { x == Some(JStr(U("long"))) || x == Some(JStr(U("short"))) }
predicate PrevOk(x: In) { x.prev.Some? && x.prev.v.JStr? && HashText(x.prev.v.s) }

// Pick(flags, names): the names whose flag is set, in order.
function Pick(fs: seq<bool>, cs: seq<seq<int>>): seq<seq<int>> requires |fs| == |cs| decreases |fs| {
  if |fs| == 0 then [] else (if fs[0] then [cs[0]] else []) + Pick(fs[1..], cs[1..])
}
function Flags(x: In): seq<bool> {
  [!IsMech(x.mech), !IsNum(x.mark) || Num(x.mark) <= 0.0, !IsNum(x.index) || Num(x.index) <= 0.0,
   !IsNum(x.interval) || Num(x.interval) <= 0.0 || Num(x.interval) > 8760.0, !IsNum(x.notional) || Num(x.notional) < 0.0,
   !SideOk(x.side), !IsNum(x.premium), !IsNum(x.interest), x.clampUsed && (!IsNum(x.clamp) || Num(x.clamp) < 0.0), x.prevGiven && !PrevOk(x)]
}
function Errors(x: In): seq<seq<int>> { Pick(Flags(x), CODES) }

function Issues(errs: seq<seq<int>>): seq<Issue> { seq(|errs|, k requires 0 <= k < |errs| => Issue(FieldOf(errs[k]), errs[k] + ISSUE_TAIL)) }

opaque function RateOf(x: In): real requires IsNum(x.premium) && IsNum(x.interest) && (x.clampUsed ==> IsNum(x.clamp)) {
  var premium := Num(x.premium) / 100.0;
  var interest := Num(x.interest) / 100.0;
  if x.clampUsed then (var c := Num(x.clamp) / 100.0; premium + Max(-c, Min(c, interest - premium))) else premium
}
function PrevOut(x: In): MText { if x.prevGiven && PrevOk(x) then AText(x.prev.v.s) else NoText }

function RefusedOut(x: In, errs: seq<seq<int>>): Out {
  Refused(Issues(errs), if IsMech(x.mech) then AText(x.mech.v.s) else NoText, x.venue, if IsNum(x.interval) then AReal(Num(x.interval)) else NoReal,
          if SideOk(x.side) then AText(x.side.v.s) else NoText, PrevOut(x), errs, SCOPE_REFUSED)
}
opaque function ValidOut(x: In): Out requires Errors(x) == [] {
  assert forall k :: 0 <= k < 10 ==> !Flags(x)[k] by { PickNone(Flags(x), CODES); }
  assert !Flags(x)[0] && !Flags(x)[1] && !Flags(x)[2] && !Flags(x)[3] && !Flags(x)[4] && !Flags(x)[5] && !Flags(x)[6] && !Flags(x)[7] && !Flags(x)[8];
  var rate_pct := RatePct(x);
  var payment := Pay(x);
  var ppy := PPY(x);
  Valid(x.mech.v.s, x.venue, Round6(Num(x.mark)), Round6(Num(x.index)), Num(x.interval), x.side.v.s, Round6(Num(x.notional)), Round6(Num(x.premium)),
        Round6(Num(x.interest)), if x.clampUsed then AReal(Round6(Num(x.clamp))) else NoReal, rate_pct, payment,
        if payment > 0.0 then U("position_pays") else if payment < 0.0 then U("position_receives") else U("flat"),
        ppy, Implied(x), PrevOut(x), PrevOut(x).AText?, if x.clampUsed then NOTE_OFFSHORE else NOTE_PERIODIC, SIGN_NOTE, SCOPE_VALID, DISCLAIMER)
}
function RatePct(x: In): real requires IsNum(x.premium) && IsNum(x.interest) && (x.clampUsed ==> IsNum(x.clamp)) { Round6(RateOf(x) * 100.0) }
function PPY(x: In): real requires IsNum(x.interval) && Num(x.interval) != 0.0 { Round4((24.0 / Num(x.interval)) * 365.0) }
function Implied(x: In): real requires IsNum(x.premium) && IsNum(x.interest) && (x.clampUsed ==> IsNum(x.clamp)) && IsNum(x.interval) && Num(x.interval) != 0.0 { Round6(RatePct(x) * PPY(x)) }
function Sign(x: In): real requires SideOk(x.side) { if x.side.v.s == U("long") then 1.0 else -1.0 }
function Pay(x: In): real requires IsNum(x.notional) && IsNum(x.premium) && IsNum(x.interest) && (x.clampUsed ==> IsNum(x.clamp)) && SideOk(x.side) {
  Round6(Num(x.notional) * RateOf(x) * Sign(x))
}
lemma PickNone(fs: seq<bool>, cs: seq<seq<int>>) requires |fs| == |cs| && Pick(fs, cs) == [] ensures forall k :: 0 <= k < |fs| ==> !fs[k] decreases |fs| {
  if |fs| > 0 { PickNone(fs[1..], cs[1..]); forall k | 0 <= k < |fs| ensures !fs[k] { if k > 0 { assert fs[1..][k - 1] == fs[k]; } } }
}

opaque function Compute(pp: Opt): Out {
  var x := Read(pp);
  var errs := Errors(x);
  if |errs| > 0 then RefusedOut(x, errs) else ValidOut(x)
}

lemma HA(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> |o.errors| > 0
  ensures var o := Compute(pp); o.Refused? ==> o.errors == (if !SMechOk(pp) then [U("INVALID_FUNDING_MECHANISM")] else []) + (if !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 then [U("INVALID_MARK_PRICE")] else []) + (if !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 then [U("INVALID_INDEX_PRICE")] else []) + (if !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 then [U("INVALID_INTERVAL_HOURS")] else []) + (if !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 then [U("INVALID_POSITION_NOTIONAL")] else []) + (if SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short"))) then [U("INVALID_POSITION_SIDE")] else []) + (if !SNum(SF(pp, U("premium_index_pct"))) then [U("INVALID_PREMIUM_INDEX_PCT")] else []) + (if SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct"))) then [U("INVALID_INTEREST_RATE_PCT")] else []) + (if SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0) then [U("INVALID_CLAMP_PCT")] else []) + (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s)) then [U("INVALID_PREV_FUNDING_HASH")] else [])
  ensures var o := Compute(pp); o.Refused? ==> |o.issues| == |o.errors| && (forall k :: 0 <= k < |o.errors| ==> o.issues[k].field == SLowFrom8(o.errors[k]) && o.issues[k].reason == o.errors[k] + ISSUE_TAIL) && o.scope == SCOPE_REFUSED
  ensures var o := Compute(pp); o.Refused? ==> o.rmech == (if SMechOk(pp) then AText(if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) else NoText) && o.rinterval == (if SNum(SF(pp, U("interval_hours"))) then AReal(SV(SF(pp, U("interval_hours")))) else NoReal) && o.rside == (if SF(pp, U("position_side")) == Some(JStr(U("long"))) then AText(U("long")) else if SF(pp, U("position_side")) == Some(JStr(U("short"))) then AText(U("short")) else NoText)
  ensures var o := Compute(pp); o.Valid? ==> !(!SMechOk(pp) || !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 || !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 || !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 || !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 || (SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short")))) || !SNum(SF(pp, U("premium_index_pct"))) || (SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct")))) || (SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0)) || (SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s))))
  ensures var o := Compute(pp); o.prev == (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s) then AText(SF(pp, U("prev_funding_hash")).v.s) else NoText)
  ensures var o := Compute(pp); o.venue == (if SF(pp, U("venue")).Some? && SF(pp, U("venue")).v.JStr? && |SF(pp, U("venue")).v.s| > 0 then AText(SF(pp, U("venue")).v.s) else NoText)
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  Fields(pp);
  FlagSpec(pp);
  RefusedFacts(pp);
  var x := Read(pp);
  ErrorsFacts(x);
  PrevFacts(pp);
  var o := Compute(pp);
  if o.Refused? {
    forall k | 0 <= k < |o.errors| ensures o.issues[k].field == SLowFrom8(o.errors[k]) { LowEq(o.errors[k]); }
    PickExact10(Flags(x), CODES);
  }
  if o.Valid? { ValidFacts(pp); ValidOutFields(x); }
}

lemma HB(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> (o.chained <==> o.prev.AText?) && o.mech == (if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) && o.clamp.AReal? == SOffshore(pp) && o.mnote == (if SOffshore(pp) then NOTE_OFFSHORE else NOTE_PERIODIC) && SNum(SF(pp, U("interval_hours"))) && o.interval == SV(SF(pp, U("interval_hours")))
  ensures var o := Compute(pp); o.Valid? ==> (o.direction == U("position_pays") <==> o.payment > 0.0) && (o.direction == U("position_receives") <==> o.payment < 0.0) && (o.direction == U("flat") <==> o.payment == 0.0)
  ensures var o := Compute(pp); o.Valid? ==> o.snote == SIGN_NOTE && o.scope == SCOPE_VALID && o.disclaimer == DISCLAIMER
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  Fields(pp);
  RefusedFacts(pp);
  PrevFacts(pp);
  if Compute(pp).Valid? { ValidFacts(pp); ValidOutFields(Read(pp)); }
}

lemma HC(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> var p := SV(SF(pp, U("premium_index_pct"))) / 100.0; var ir := if SF(pp, U("interest_rate_pct")).None? then 0.0 else SV(SF(pp, U("interest_rate_pct"))) / 100.0; var c := SV(SF(pp, U("clamp_pct"))) / 100.0; var rt := if SOffshore(pp) then (if ir - p > c then p + c else if ir - p < -c then p - c else ir) else p; SIsInt(o.rate_pct * 1000000.0) && o.rate_pct * 1000000.0 - 0.5 <= rt * 100000000.0 && rt * 100000000.0 < o.rate_pct * 1000000.0 + 0.5
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  if Compute(pp).Valid? {
    Fields(pp);
    ValidFacts(pp);
    var x := Read(pp);
    ValidOutFields(x);
    Round6Prop(RateOf(x) * 100.0);
  }
}

lemma HD(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> var tgt := SMul(SV(SF(pp, U("position_notional"))), SRate(pp)) * (if o.side == U("long") then 1.0 else -1.0); SIsInt(o.payment * 1000000.0) && o.payment * 1000000.0 - 0.5 <= tgt * 1000000.0 && tgt * 1000000.0 < o.payment * 1000000.0 + 0.5
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  if Compute(pp).Valid? { PayClause(pp); }
}

lemma HE(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SV(SF(pp, U("interval_hours"))) > 0.0 && SIsInt(o.ppy * 10000.0) && o.ppy * 10000.0 - 0.5 <= SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 && SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 < o.ppy * 10000.0 + 0.5
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  if Compute(pp).Valid? { PpyClause(pp); }
}

lemma HF(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SIsInt(o.mark * 1000000.0) && o.mark * 1000000.0 - 0.5 <= SV(SF(pp, U("mark_price"))) * 1000000.0 && SV(SF(pp, U("mark_price"))) * 1000000.0 < o.mark * 1000000.0 + 0.5 && SIsInt(o.index * 1000000.0) && o.index * 1000000.0 - 0.5 <= SV(SF(pp, U("index_price"))) * 1000000.0 && SV(SF(pp, U("index_price"))) * 1000000.0 < o.index * 1000000.0 + 0.5 && SIsInt(o.notional * 1000000.0) && o.notional * 1000000.0 - 0.5 <= SV(SF(pp, U("position_notional"))) * 1000000.0 && SV(SF(pp, U("position_notional"))) * 1000000.0 < o.notional * 1000000.0 + 0.5
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  if Compute(pp).Valid? { EchoClause(pp); }
}

lemma HG(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SIsInt(o.implied * 1000000.0) && o.implied * 1000000.0 - 0.5 <= SMul(o.rate_pct, o.ppy) * 1000000.0 && SMul(o.rate_pct, o.ppy) * 1000000.0 < o.implied * 1000000.0 + 0.5
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  if Compute(pp).Valid? { ImpliedClause(pp); }
}

lemma HI(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SIsInt(o.premium * 1000000.0) && o.premium * 1000000.0 - 0.5 <= SV(SF(pp, U("premium_index_pct"))) * 1000000.0 && SV(SF(pp, U("premium_index_pct"))) * 1000000.0 < o.premium * 1000000.0 + 0.5 && (if SF(pp, U("interest_rate_pct")).None? then o.interest == 0.0 else SIsInt(o.interest * 1000000.0) && o.interest * 1000000.0 - 0.5 <= SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 && SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 < o.interest * 1000000.0 + 0.5) && (o.clamp.AReal? ==> SIsInt(o.clamp.r * 1000000.0) && o.clamp.r * 1000000.0 - 0.5 <= SV(SF(pp, U("clamp_pct"))) * 1000000.0 && SV(SF(pp, U("clamp_pct"))) * 1000000.0 < o.clamp.r * 1000000.0 + 0.5) && (o.side == U("long") || o.side == U("short")) && SF(pp, U("position_side")) == Some(JStr(o.side))
{
  reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();
  reveal Compute();
  if Compute(pp).Valid? { OtherClause(pp); }
}

lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> |o.errors| > 0
{
  HA(pp);
}

lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> o.errors == (if !SMechOk(pp) then [U("INVALID_FUNDING_MECHANISM")] else []) + (if !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 then [U("INVALID_MARK_PRICE")] else []) + (if !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 then [U("INVALID_INDEX_PRICE")] else []) + (if !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 then [U("INVALID_INTERVAL_HOURS")] else []) + (if !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 then [U("INVALID_POSITION_NOTIONAL")] else []) + (if SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short"))) then [U("INVALID_POSITION_SIDE")] else []) + (if !SNum(SF(pp, U("premium_index_pct"))) then [U("INVALID_PREMIUM_INDEX_PCT")] else []) + (if SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct"))) then [U("INVALID_INTEREST_RATE_PCT")] else []) + (if SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0) then [U("INVALID_CLAMP_PCT")] else []) + (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s)) then [U("INVALID_PREV_FUNDING_HASH")] else [])
{
  HA(pp);
}

lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> |o.issues| == |o.errors| && (forall k :: 0 <= k < |o.errors| ==> o.issues[k].field == SLowFrom8(o.errors[k]) && o.issues[k].reason == o.errors[k] + ISSUE_TAIL) && o.scope == SCOPE_REFUSED
{
  HA(pp);
}

lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> o.rmech == (if SMechOk(pp) then AText(if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) else NoText) && o.rinterval == (if SNum(SF(pp, U("interval_hours"))) then AReal(SV(SF(pp, U("interval_hours")))) else NoReal) && o.rside == (if SF(pp, U("position_side")) == Some(JStr(U("long"))) then AText(U("long")) else if SF(pp, U("position_side")) == Some(JStr(U("short"))) then AText(U("short")) else NoText)
{
  HA(pp);
}

lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> !(!SMechOk(pp) || !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 || !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 || !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 || !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 || (SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short")))) || !SNum(SF(pp, U("premium_index_pct"))) || (SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct")))) || (SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0)) || (SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s))))
{
  HA(pp);
}

lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); o.prev == (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s) then AText(SF(pp, U("prev_funding_hash")).v.s) else NoText)
{
  HA(pp);
}

lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); o.venue == (if SF(pp, U("venue")).Some? && SF(pp, U("venue")).v.JStr? && |SF(pp, U("venue")).v.s| > 0 then AText(SF(pp, U("venue")).v.s) else NoText)
{
  HA(pp);
}

lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> (o.chained <==> o.prev.AText?) && o.mech == (if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) && o.clamp.AReal? == SOffshore(pp) && o.mnote == (if SOffshore(pp) then NOTE_OFFSHORE else NOTE_PERIODIC) && SNum(SF(pp, U("interval_hours"))) && o.interval == SV(SF(pp, U("interval_hours")))
{
  HB(pp);
}

lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> var p := SV(SF(pp, U("premium_index_pct"))) / 100.0; var ir := if SF(pp, U("interest_rate_pct")).None? then 0.0 else SV(SF(pp, U("interest_rate_pct"))) / 100.0; var c := SV(SF(pp, U("clamp_pct"))) / 100.0; var rt := if SOffshore(pp) then (if ir - p > c then p + c else if ir - p < -c then p - c else ir) else p; SIsInt(o.rate_pct * 1000000.0) && o.rate_pct * 1000000.0 - 0.5 <= rt * 100000000.0 && rt * 100000000.0 < o.rate_pct * 1000000.0 + 0.5
{
  HC(pp);
}

lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> var tgt := SMul(SV(SF(pp, U("position_notional"))), SRate(pp)) * (if o.side == U("long") then 1.0 else -1.0); SIsInt(o.payment * 1000000.0) && o.payment * 1000000.0 - 0.5 <= tgt * 1000000.0 && tgt * 1000000.0 < o.payment * 1000000.0 + 0.5
{
  HD(pp);
}

lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> (o.direction == U("position_pays") <==> o.payment > 0.0) && (o.direction == U("position_receives") <==> o.payment < 0.0) && (o.direction == U("flat") <==> o.payment == 0.0)
{
  HB(pp);
}

lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SV(SF(pp, U("interval_hours"))) > 0.0 && SIsInt(o.ppy * 10000.0) && o.ppy * 10000.0 - 0.5 <= SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 && SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 < o.ppy * 10000.0 + 0.5
{
  HE(pp);
}

lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SIsInt(o.implied * 1000000.0) && o.implied * 1000000.0 - 0.5 <= SMul(o.rate_pct, o.ppy) * 1000000.0 && SMul(o.rate_pct, o.ppy) * 1000000.0 < o.implied * 1000000.0 + 0.5
{
  HG(pp);
}

lemma Fact13(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SIsInt(o.mark * 1000000.0) && o.mark * 1000000.0 - 0.5 <= SV(SF(pp, U("mark_price"))) * 1000000.0 && SV(SF(pp, U("mark_price"))) * 1000000.0 < o.mark * 1000000.0 + 0.5 && SIsInt(o.index * 1000000.0) && o.index * 1000000.0 - 0.5 <= SV(SF(pp, U("index_price"))) * 1000000.0 && SV(SF(pp, U("index_price"))) * 1000000.0 < o.index * 1000000.0 + 0.5 && SIsInt(o.notional * 1000000.0) && o.notional * 1000000.0 - 0.5 <= SV(SF(pp, U("position_notional"))) * 1000000.0 && SV(SF(pp, U("position_notional"))) * 1000000.0 < o.notional * 1000000.0 + 0.5
{
  HF(pp);
}

lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> SIsInt(o.premium * 1000000.0) && o.premium * 1000000.0 - 0.5 <= SV(SF(pp, U("premium_index_pct"))) * 1000000.0 && SV(SF(pp, U("premium_index_pct"))) * 1000000.0 < o.premium * 1000000.0 + 0.5 && (if SF(pp, U("interest_rate_pct")).None? then o.interest == 0.0 else SIsInt(o.interest * 1000000.0) && o.interest * 1000000.0 - 0.5 <= SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 && SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 < o.interest * 1000000.0 + 0.5) && (o.clamp.AReal? ==> SIsInt(o.clamp.r * 1000000.0) && o.clamp.r * 1000000.0 - 0.5 <= SV(SF(pp, U("clamp_pct"))) * 1000000.0 && SV(SF(pp, U("clamp_pct"))) * 1000000.0 < o.clamp.r * 1000000.0 + 0.5) && (o.side == U("long") || o.side == U("short")) && SF(pp, U("position_side")) == Some(JStr(o.side))
{
  HI(pp);
}

lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); o.Valid? ==> o.snote == SIGN_NOTE && o.scope == SCOPE_VALID && o.disclaimer == DISCLAIMER
{
  HB(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Refused? ==> |o.errors| > 0
  ensures o.Refused? ==> o.errors == (if !SMechOk(pp) then [U("INVALID_FUNDING_MECHANISM")] else []) + (if !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 then [U("INVALID_MARK_PRICE")] else []) + (if !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 then [U("INVALID_INDEX_PRICE")] else []) + (if !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 then [U("INVALID_INTERVAL_HOURS")] else []) + (if !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 then [U("INVALID_POSITION_NOTIONAL")] else []) + (if SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short"))) then [U("INVALID_POSITION_SIDE")] else []) + (if !SNum(SF(pp, U("premium_index_pct"))) then [U("INVALID_PREMIUM_INDEX_PCT")] else []) + (if SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct"))) then [U("INVALID_INTEREST_RATE_PCT")] else []) + (if SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0) then [U("INVALID_CLAMP_PCT")] else []) + (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s)) then [U("INVALID_PREV_FUNDING_HASH")] else [])
  ensures o.Refused? ==> |o.issues| == |o.errors| && (forall k :: 0 <= k < |o.errors| ==> o.issues[k].field == SLowFrom8(o.errors[k]) && o.issues[k].reason == o.errors[k] + ISSUE_TAIL) && o.scope == SCOPE_REFUSED
  ensures o.Refused? ==> o.rmech == (if SMechOk(pp) then AText(if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) else NoText) && o.rinterval == (if SNum(SF(pp, U("interval_hours"))) then AReal(SV(SF(pp, U("interval_hours")))) else NoReal) && o.rside == (if SF(pp, U("position_side")) == Some(JStr(U("long"))) then AText(U("long")) else if SF(pp, U("position_side")) == Some(JStr(U("short"))) then AText(U("short")) else NoText)
  ensures o.Valid? ==> !(!SMechOk(pp) || !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 || !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 || !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 || !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 || (SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short")))) || !SNum(SF(pp, U("premium_index_pct"))) || (SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct")))) || (SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0)) || (SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s))))
  ensures o.prev == (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s) then AText(SF(pp, U("prev_funding_hash")).v.s) else NoText)
  ensures o.venue == (if SF(pp, U("venue")).Some? && SF(pp, U("venue")).v.JStr? && |SF(pp, U("venue")).v.s| > 0 then AText(SF(pp, U("venue")).v.s) else NoText)
  ensures o.Valid? ==> (o.chained <==> o.prev.AText?) && o.mech == (if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) && o.clamp.AReal? == SOffshore(pp) && o.mnote == (if SOffshore(pp) then NOTE_OFFSHORE else NOTE_PERIODIC) && SNum(SF(pp, U("interval_hours"))) && o.interval == SV(SF(pp, U("interval_hours")))
  ensures o.Valid? ==> var p := SV(SF(pp, U("premium_index_pct"))) / 100.0; var ir := if SF(pp, U("interest_rate_pct")).None? then 0.0 else SV(SF(pp, U("interest_rate_pct"))) / 100.0; var c := SV(SF(pp, U("clamp_pct"))) / 100.0; var rt := if SOffshore(pp) then (if ir - p > c then p + c else if ir - p < -c then p - c else ir) else p; SIsInt(o.rate_pct * 1000000.0) && o.rate_pct * 1000000.0 - 0.5 <= rt * 100000000.0 && rt * 100000000.0 < o.rate_pct * 1000000.0 + 0.5
  ensures o.Valid? ==> var tgt := SMul(SV(SF(pp, U("position_notional"))), SRate(pp)) * (if o.side == U("long") then 1.0 else -1.0); SIsInt(o.payment * 1000000.0) && o.payment * 1000000.0 - 0.5 <= tgt * 1000000.0 && tgt * 1000000.0 < o.payment * 1000000.0 + 0.5
  ensures o.Valid? ==> (o.direction == U("position_pays") <==> o.payment > 0.0) && (o.direction == U("position_receives") <==> o.payment < 0.0) && (o.direction == U("flat") <==> o.payment == 0.0)
  ensures o.Valid? ==> SV(SF(pp, U("interval_hours"))) > 0.0 && SIsInt(o.ppy * 10000.0) && o.ppy * 10000.0 - 0.5 <= SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 && SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 < o.ppy * 10000.0 + 0.5
  ensures o.Valid? ==> SIsInt(o.implied * 1000000.0) && o.implied * 1000000.0 - 0.5 <= SMul(o.rate_pct, o.ppy) * 1000000.0 && SMul(o.rate_pct, o.ppy) * 1000000.0 < o.implied * 1000000.0 + 0.5
  ensures o.Valid? ==> SIsInt(o.mark * 1000000.0) && o.mark * 1000000.0 - 0.5 <= SV(SF(pp, U("mark_price"))) * 1000000.0 && SV(SF(pp, U("mark_price"))) * 1000000.0 < o.mark * 1000000.0 + 0.5 && SIsInt(o.index * 1000000.0) && o.index * 1000000.0 - 0.5 <= SV(SF(pp, U("index_price"))) * 1000000.0 && SV(SF(pp, U("index_price"))) * 1000000.0 < o.index * 1000000.0 + 0.5 && SIsInt(o.notional * 1000000.0) && o.notional * 1000000.0 - 0.5 <= SV(SF(pp, U("position_notional"))) * 1000000.0 && SV(SF(pp, U("position_notional"))) * 1000000.0 < o.notional * 1000000.0 + 0.5
  ensures o.Valid? ==> SIsInt(o.premium * 1000000.0) && o.premium * 1000000.0 - 0.5 <= SV(SF(pp, U("premium_index_pct"))) * 1000000.0 && SV(SF(pp, U("premium_index_pct"))) * 1000000.0 < o.premium * 1000000.0 + 0.5 && (if SF(pp, U("interest_rate_pct")).None? then o.interest == 0.0 else SIsInt(o.interest * 1000000.0) && o.interest * 1000000.0 - 0.5 <= SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 && SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 < o.interest * 1000000.0 + 0.5) && (o.clamp.AReal? ==> SIsInt(o.clamp.r * 1000000.0) && o.clamp.r * 1000000.0 - 0.5 <= SV(SF(pp, U("clamp_pct"))) * 1000000.0 && SV(SF(pp, U("clamp_pct"))) * 1000000.0 < o.clamp.r * 1000000.0 + 0.5) && (o.side == U("long") || o.side == U("short")) && SF(pp, U("position_side")) == Some(JStr(o.side))
  ensures o.Valid? ==> o.snote == SIGN_NOTE && o.scope == SCOPE_VALID && o.disclaimer == DISCLAIMER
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
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Refused? ==> |o.errors| > 0;
  assert o.Refused? ==> o.errors == (if !SMechOk(pp) then [U("INVALID_FUNDING_MECHANISM")] else []) + (if !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 then [U("INVALID_MARK_PRICE")] else []) + (if !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 then [U("INVALID_INDEX_PRICE")] else []) + (if !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 then [U("INVALID_INTERVAL_HOURS")] else []) + (if !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 then [U("INVALID_POSITION_NOTIONAL")] else []) + (if SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short"))) then [U("INVALID_POSITION_SIDE")] else []) + (if !SNum(SF(pp, U("premium_index_pct"))) then [U("INVALID_PREMIUM_INDEX_PCT")] else []) + (if SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct"))) then [U("INVALID_INTEREST_RATE_PCT")] else []) + (if SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0) then [U("INVALID_CLAMP_PCT")] else []) + (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s)) then [U("INVALID_PREV_FUNDING_HASH")] else []);
  assert o.Refused? ==> |o.issues| == |o.errors| && (forall k :: 0 <= k < |o.errors| ==> o.issues[k].field == SLowFrom8(o.errors[k]) && o.issues[k].reason == o.errors[k] + ISSUE_TAIL) && o.scope == SCOPE_REFUSED;
  assert o.Refused? ==> o.rmech == (if SMechOk(pp) then AText(if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) else NoText) && o.rinterval == (if SNum(SF(pp, U("interval_hours"))) then AReal(SV(SF(pp, U("interval_hours")))) else NoReal) && o.rside == (if SF(pp, U("position_side")) == Some(JStr(U("long"))) then AText(U("long")) else if SF(pp, U("position_side")) == Some(JStr(U("short"))) then AText(U("short")) else NoText);
  assert o.Valid? ==> !(!SMechOk(pp) || !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0 || !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0 || !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0 || !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0 || (SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short")))) || !SNum(SF(pp, U("premium_index_pct"))) || (SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct")))) || (SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0)) || (SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v != JNull && !(SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s))));
  assert o.prev == (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s) then AText(SF(pp, U("prev_funding_hash")).v.s) else NoText);
  assert o.venue == (if SF(pp, U("venue")).Some? && SF(pp, U("venue")).v.JStr? && |SF(pp, U("venue")).v.s| > 0 then AText(SF(pp, U("venue")).v.s) else NoText);
  assert o.Valid? ==> (o.chained <==> o.prev.AText?) && o.mech == (if SOffshore(pp) then U("offshore-8h-twap") else U("periodic-settlement")) && o.clamp.AReal? == SOffshore(pp) && o.mnote == (if SOffshore(pp) then NOTE_OFFSHORE else NOTE_PERIODIC) && SNum(SF(pp, U("interval_hours"))) && o.interval == SV(SF(pp, U("interval_hours")));
  assert o.Valid? ==> var p := SV(SF(pp, U("premium_index_pct"))) / 100.0; var ir := if SF(pp, U("interest_rate_pct")).None? then 0.0 else SV(SF(pp, U("interest_rate_pct"))) / 100.0; var c := SV(SF(pp, U("clamp_pct"))) / 100.0; var rt := if SOffshore(pp) then (if ir - p > c then p + c else if ir - p < -c then p - c else ir) else p; SIsInt(o.rate_pct * 1000000.0) && o.rate_pct * 1000000.0 - 0.5 <= rt * 100000000.0 && rt * 100000000.0 < o.rate_pct * 1000000.0 + 0.5;
  assert o.Valid? ==> var tgt := SMul(SV(SF(pp, U("position_notional"))), SRate(pp)) * (if o.side == U("long") then 1.0 else -1.0); SIsInt(o.payment * 1000000.0) && o.payment * 1000000.0 - 0.5 <= tgt * 1000000.0 && tgt * 1000000.0 < o.payment * 1000000.0 + 0.5;
  assert o.Valid? ==> (o.direction == U("position_pays") <==> o.payment > 0.0) && (o.direction == U("position_receives") <==> o.payment < 0.0) && (o.direction == U("flat") <==> o.payment == 0.0);
  assert o.Valid? ==> SV(SF(pp, U("interval_hours"))) > 0.0 && SIsInt(o.ppy * 10000.0) && o.ppy * 10000.0 - 0.5 <= SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 && SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 < o.ppy * 10000.0 + 0.5;
  assert o.Valid? ==> SIsInt(o.implied * 1000000.0) && o.implied * 1000000.0 - 0.5 <= SMul(o.rate_pct, o.ppy) * 1000000.0 && SMul(o.rate_pct, o.ppy) * 1000000.0 < o.implied * 1000000.0 + 0.5;
  assert o.Valid? ==> SIsInt(o.mark * 1000000.0) && o.mark * 1000000.0 - 0.5 <= SV(SF(pp, U("mark_price"))) * 1000000.0 && SV(SF(pp, U("mark_price"))) * 1000000.0 < o.mark * 1000000.0 + 0.5 && SIsInt(o.index * 1000000.0) && o.index * 1000000.0 - 0.5 <= SV(SF(pp, U("index_price"))) * 1000000.0 && SV(SF(pp, U("index_price"))) * 1000000.0 < o.index * 1000000.0 + 0.5 && SIsInt(o.notional * 1000000.0) && o.notional * 1000000.0 - 0.5 <= SV(SF(pp, U("position_notional"))) * 1000000.0 && SV(SF(pp, U("position_notional"))) * 1000000.0 < o.notional * 1000000.0 + 0.5;
  assert o.Valid? ==> SIsInt(o.premium * 1000000.0) && o.premium * 1000000.0 - 0.5 <= SV(SF(pp, U("premium_index_pct"))) * 1000000.0 && SV(SF(pp, U("premium_index_pct"))) * 1000000.0 < o.premium * 1000000.0 + 0.5 && (if SF(pp, U("interest_rate_pct")).None? then o.interest == 0.0 else SIsInt(o.interest * 1000000.0) && o.interest * 1000000.0 - 0.5 <= SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 && SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 < o.interest * 1000000.0 + 0.5) && (o.clamp.AReal? ==> SIsInt(o.clamp.r * 1000000.0) && o.clamp.r * 1000000.0 - 0.5 <= SV(SF(pp, U("clamp_pct"))) * 1000000.0 && SV(SF(pp, U("clamp_pct"))) * 1000000.0 < o.clamp.r * 1000000.0 + 0.5) && (o.side == U("long") || o.side == U("short")) && SF(pp, U("position_side")) == Some(JStr(o.side));
  assert o.Valid? ==> o.snote == SIGN_NOTE && o.scope == SCOPE_VALID && o.disclaimer == DISCLAIMER;
}

// ---- Specification helpers (separate from the model's functions) ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then (if ps[0].1 == JUndef then None else Some(ps[0].1)) else SFind(ps[1..], key)
}
// A member of policy_parameters, which counts as {} when it is not an object.
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
opaque predicate SNum(x: Opt) { x.Some? && x.v.JNum? }
opaque function SV(x: Opt): real { if x.Some? && x.v.JNum? then x.v.r else 0.0 }
// The mechanism text after the alias: the alias itself, or an array holding just the alias, maps to periodic-settlement.
opaque predicate SAlias(v: J) decreases v { v == JStr(U("kalshi-periodic")) || (v.JArr? && |v.a| == 1 && (assert v.a[0] in v.a; SAlias(v.a[0]))) }
opaque predicate SOffshore(pp: Opt) { SF(pp, U("funding_mechanism")) == Some(JStr(U("offshore-8h-twap"))) }
opaque predicate SMechOk(pp: Opt) { var m := SF(pp, U("funding_mechanism")); SOffshore(pp) || m == Some(JStr(U("periodic-settlement"))) || (m.Some? && SAlias(m.v)) }
opaque predicate SIsInt(x: real) { x == x.Floor as real }
opaque function SAbs(x: real): real { if x < 0.0 then -x else x }
// The funding rate as a fraction: the premium, plus for offshore the interest offset clamped to the clamp.
opaque function SRate(pp: Opt): real {
  var p := SV(SF(pp, U("premium_index_pct"))) / 100.0;
  var i := if SF(pp, U("interest_rate_pct")).None? then 0.0 else SV(SF(pp, U("interest_rate_pct"))) / 100.0;
  var c := SV(SF(pp, U("clamp_pct"))) / 100.0;
  if SOffshore(pp) then (if i - p > c then p + c else if i - p < -c then p - c else i) else p
}
opaque function SCODES(): seq<seq<int>> {
  [U("INVALID_FUNDING_MECHANISM"), U("INVALID_MARK_PRICE"), U("INVALID_INDEX_PRICE"), U("INVALID_INTERVAL_HOURS"), U("INVALID_POSITION_NOTIONAL"),
   U("INVALID_POSITION_SIDE"), U("INVALID_PREMIUM_INDEX_PCT"), U("INVALID_INTEREST_RATE_PCT"), U("INVALID_CLAMP_PCT"), U("INVALID_PREV_FUNDING_HASH")]
}
// a is a subsequence of b: the codes appear in the fixed order, each at most once.
opaque predicate SSub(a: seq<seq<int>>, b: seq<seq<int>>) decreases |b| { a == [] || (b != [] && ((a[0] == b[0] && SSub(a[1..], b[1..])) || SSub(a, b[1..]))) }
opaque function SLowFrom8(code: seq<int>): seq<int> { if |code| < 8 then [] else seq(|code| - 8, i requires 0 <= i < |code| - 8 => if 65 <= code[i + 8] <= 90 then code[i + 8] + 32 else code[i + 8]) }
opaque predicate SHash(s: seq<int>) { |s| == 71 && s[..7] == U("sha256:") && forall i :: 7 <= i < 71 ==> (48 <= s[i] <= 57 || 97 <= s[i] <= 102) }
opaque function SMul(a: real, b: real): real { a * b }
opaque function SDiv(a: real, b: real): real requires b != 0.0 { a / b }

// A code in the list of refusal codes.
opaque predicate SIn(x: seq<int>, xs: seq<seq<int>>) { x in xs }

// ---- Lemmas ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == LookupPairs(ps, key) decreases |ps| { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  if |ps| > 0 { FindEq(ps[1..], key); } }
lemma FieldEq(pp: Opt, key: seq<int>) ensures SF(pp, key) == Field(pp, key) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, key); } }
lemma AliasEq(v: J) ensures SAlias(v) == AliasKey(v) decreases v { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  if v.JArr? && |v.a| == 1 { assert v.a[0] in v.a; AliasEq(v.a[0]); } }

lemma Fields(pp: Opt)
  ensures forall k :: SF(pp, k) == Field(pp, k)
  ensures SOffshore(pp) <==> Read(pp).clampUsed
  ensures SMechOk(pp) <==> IsMech(Read(pp).mech)
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  forall k ensures SF(pp, k) == Field(pp, k) { FieldEq(pp, k); }
  var m := Field(pp, U("funding_mechanism"));
  if m.Some? { AliasEq(m.v); }
  assert U("periodic-settlement") != U("offshore-8h-twap");
}

lemma PickFacts(fs: seq<bool>, cs: seq<seq<int>>) requires |fs| == |cs|
  ensures SSub(Pick(fs, cs), cs)
  ensures forall c :: c in Pick(fs, cs) ==> c in cs
  ensures forall k :: 0 <= k < |fs| && fs[k] ==> cs[k] in Pick(fs, cs)
  ensures Pick(fs, cs) == [] <==> forall k :: 0 <= k < |fs| ==> !fs[k]
  decreases |fs|
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  if |fs| > 0 {
    PickFacts(fs[1..], cs[1..]);
    var rest := Pick(fs[1..], cs[1..]);
    if fs[0] { assert Pick(fs, cs) == [cs[0]] + rest; assert ([cs[0]] + rest)[1..] == rest; assert SSub([cs[0]] + rest, cs); }
    else { assert Pick(fs, cs) == rest; assert cs != []; assert SSub(rest, cs[1..]); if rest != [] { assert SSub(rest, cs); } }
    forall k | 0 <= k < |fs| && fs[k] ensures cs[k] in Pick(fs, cs) { if k > 0 { assert fs[1..][k - 1] == fs[k]; assert cs[1..][k - 1] == cs[k]; } }
    if !(forall k :: 0 <= k < |fs| ==> !fs[k]) { var k :| 0 <= k < |fs| && fs[k]; assert cs[k] in Pick(fs, cs); }
    if forall k :: 0 <= k < |fs| ==> !fs[k] { assert !fs[0]; assert forall k :: 0 <= k < |fs| - 1 ==> !fs[1..][k]; }
  }
}
lemma ErrorsFacts(x: In)
  ensures SSub(Errors(x), SCODES())
  ensures forall c :: c in Errors(x) ==> c in CODES
  ensures forall k :: 0 <= k < 10 && Flags(x)[k] ==> CODES[k] in Errors(x)
  ensures Errors(x) == [] <==> forall k :: 0 <= k < 10 ==> !Flags(x)[k]
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  PickFacts(Flags(x), CODES);
  assert CODES == SCODES();
}

lemma PickStep(fs: seq<bool>, cs: seq<seq<int>>, i: nat)
  requires |fs| == |cs| && i < |fs|
  ensures Pick(fs[i..], cs[i..]) == (if fs[i] then [cs[i]] else []) + Pick(fs[i+1..], cs[i+1..])
{
  assert fs[i..][0] == fs[i] && cs[i..][0] == cs[i];
  assert fs[i..][1..] == fs[i+1..] && cs[i..][1..] == cs[i+1..];
}

lemma SeqAssoc<T>(a: seq<T>, b: seq<T>, c: seq<T>) ensures (a + b) + c == a + (b + c) { }

lemma PickExact10(fs: seq<bool>, cs: seq<seq<int>>)
  requires |fs| == 10 && |cs| == 10
  ensures Pick(fs, cs) == (if fs[0] then [cs[0]] else []) + (if fs[1] then [cs[1]] else []) + (if fs[2] then [cs[2]] else []) + (if fs[3] then [cs[3]] else []) + (if fs[4] then [cs[4]] else []) + (if fs[5] then [cs[5]] else []) + (if fs[6] then [cs[6]] else []) + (if fs[7] then [cs[7]] else []) + (if fs[8] then [cs[8]] else []) + (if fs[9] then [cs[9]] else [])
{
  var s0 := if fs[0] then [cs[0]] else [];
  var s1 := if fs[1] then [cs[1]] else [];
  var s2 := if fs[2] then [cs[2]] else [];
  var s3 := if fs[3] then [cs[3]] else [];
  var s4 := if fs[4] then [cs[4]] else [];
  var s5 := if fs[5] then [cs[5]] else [];
  var s6 := if fs[6] then [cs[6]] else [];
  var s7 := if fs[7] then [cs[7]] else [];
  var s8 := if fs[8] then [cs[8]] else [];
  var s9 := if fs[9] then [cs[9]] else [];
  assert fs[10..] == [] && cs[10..] == [];
  assert Pick(fs[10..], cs[10..]) == [];
  PickStep(fs, cs, 9); assert Pick(fs[9..], cs[9..]) == s9;
  PickStep(fs, cs, 8); assert Pick(fs[8..], cs[8..]) == s8 + s9;
  PickStep(fs, cs, 7); assert Pick(fs[7..], cs[7..]) == s7 + (s8 + s9);
  PickStep(fs, cs, 6); assert Pick(fs[6..], cs[6..]) == s6 + (s7 + (s8 + s9));
  PickStep(fs, cs, 5); assert Pick(fs[5..], cs[5..]) == s5 + (s6 + (s7 + (s8 + s9)));
  PickStep(fs, cs, 4); assert Pick(fs[4..], cs[4..]) == s4 + (s5 + (s6 + (s7 + (s8 + s9))));
  PickStep(fs, cs, 3); assert Pick(fs[3..], cs[3..]) == s3 + (s4 + (s5 + (s6 + (s7 + (s8 + s9)))));
  PickStep(fs, cs, 2); assert Pick(fs[2..], cs[2..]) == s2 + (s3 + (s4 + (s5 + (s6 + (s7 + (s8 + s9))))));
  PickStep(fs, cs, 1); assert Pick(fs[1..], cs[1..]) == s1 + (s2 + (s3 + (s4 + (s5 + (s6 + (s7 + (s8 + s9)))))));
  PickStep(fs, cs, 0); assert fs[0..] == fs && cs[0..] == cs;
  assert Pick(fs, cs) == s0 + (s1 + (s2 + (s3 + (s4 + (s5 + (s6 + (s7 + (s8 + s9))))))));
  var t01 := s0 + s1; var t2 := t01 + s2; var t3 := t2 + s3; var t4 := t3 + s4;
  var t5 := t4 + s5; var t6 := t5 + s6; var t7 := t6 + s7; var t8 := t7 + s8;
  assert t8 + s9 == s0 + s1 + s2 + s3 + s4 + s5 + s6 + s7 + s8 + s9;
  SeqAssoc(s0, s1, s2 + (s3 + (s4 + (s5 + (s6 + (s7 + (s8 + s9)))))));
  SeqAssoc(t01, s2, s3 + (s4 + (s5 + (s6 + (s7 + (s8 + s9))))));
  SeqAssoc(t2, s3, s4 + (s5 + (s6 + (s7 + (s8 + s9)))));
  SeqAssoc(t3, s4, s5 + (s6 + (s7 + (s8 + s9))));
  SeqAssoc(t4, s5, s6 + (s7 + (s8 + s9)));
  SeqAssoc(t5, s6, s7 + (s8 + s9));
  SeqAssoc(t6, s7, s8 + s9);
  SeqAssoc(t7, s8, s9);
}

lemma RoundProp(x: real, scale: real) requires scale > 0.0
  ensures var r := Round(x * scale) as real / scale; SIsInt(r * scale) && r * scale - 0.5 <= x * scale && x * scale < r * scale + 0.5
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  var n := Round(x * scale);
  var r := n as real / scale;
  assert r * scale == n as real;
  assert n as real <= x * scale + 0.5 && x * scale + 0.5 < n as real + 1.0;
  assert (n as real).Floor == n;
}
lemma Round6Prop(x: real) ensures SIsInt(Round6(x) * 1000000.0) && Round6(x) * 1000000.0 - 0.5 <= x * 1000000.0 && x * 1000000.0 < Round6(x) * 1000000.0 + 0.5 { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  reveal Round6(); RoundProp(x, 1000000.0); }
lemma Round4Prop(x: real) ensures SIsInt(Round4(x) * 10000.0) && Round4(x) * 10000.0 - 0.5 <= x * 10000.0 && x * 10000.0 < Round4(x) * 10000.0 + 0.5 { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  reveal Round4(); RoundProp(x, 10000.0); }

// The valid result's numbers, in terms of the inputs.
lemma ValidFacts(pp: Opt) requires Compute(pp).Valid?
  ensures var x := Read(pp); Errors(x) == [] && Compute(pp) == ValidOut(x)
  ensures var x := Read(pp); IsNum(x.premium) && IsNum(x.interest) && IsNum(x.notional) && IsNum(x.interval) && Num(x.interval) > 0.0 && IsNum(x.mark) && IsNum(x.index)
  ensures var x := Read(pp); (x.clampUsed ==> IsNum(x.clamp) && Num(x.clamp) >= 0.0) && SideOk(x.side)
  ensures var x := Read(pp); SRate(pp) == RateOf(x)
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  reveal Compute();
  Fields(pp);
  var x := Read(pp);
  ErrorsFacts(x);
  PickNone(Flags(x), CODES);
  assert !Flags(x)[6] && !Flags(x)[7] && !Flags(x)[4] && !Flags(x)[3] && !Flags(x)[1] && !Flags(x)[2] && !Flags(x)[5] && !Flags(x)[8];
  assert SF(pp, U("premium_index_pct")) == x.premium;
  assert SF(pp, U("clamp_pct")) == x.clamp;
  assert SF(pp, U("interest_rate_pct")).None? ==> x.interest == Some(JNum(0.0));
  assert SF(pp, U("interest_rate_pct")).Some? ==> x.interest == SF(pp, U("interest_rate_pct"));
  reveal RateOf();
}

lemma LowEq(code: seq<int>) ensures SLowFrom8(code) == FieldOf(code) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  }

lemma RefusedFacts(pp: Opt)
  ensures var x := Read(pp); var o := Compute(pp);
    (Errors(x) != [] <==> o.Refused?) && (o.Refused? ==> o == RefusedOut(x, Errors(x)))
  ensures var x := Read(pp); forall k :: 0 <= k < 10 && Flags(x)[k] ==> Compute(pp).Refused? && CODES[k] in Compute(pp).errors
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  reveal Compute();
  var x := Read(pp);
  ErrorsFacts(x);
  if Errors(x) == [] { ValidOutFields(x); assert Compute(pp).Valid?; }
}

lemma PrevFacts(pp: Opt) ensures var x := Read(pp); PrevOut(x) == (if SF(pp, U("prev_funding_hash")).Some? && SF(pp, U("prev_funding_hash")).v.JStr? && SHash(SF(pp, U("prev_funding_hash")).v.s) then AText(SF(pp, U("prev_funding_hash")).v.s) else NoText) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  Fields(pp);
}

// Each check on the read fields, said in the specification's terms.
lemma FlagSpec(pp: Opt)
  ensures var f := Flags(Read(pp)); f[0] <==> !SMechOk(pp)
  ensures var f := Flags(Read(pp)); f[1] <==> !SNum(SF(pp, U("mark_price"))) || SV(SF(pp, U("mark_price"))) <= 0.0
  ensures var f := Flags(Read(pp)); f[2] <==> !SNum(SF(pp, U("index_price"))) || SV(SF(pp, U("index_price"))) <= 0.0
  ensures var f := Flags(Read(pp)); f[3] <==> !SNum(SF(pp, U("interval_hours"))) || SV(SF(pp, U("interval_hours"))) <= 0.0 || SV(SF(pp, U("interval_hours"))) > 8760.0
  ensures var f := Flags(Read(pp)); f[4] <==> !SNum(SF(pp, U("position_notional"))) || SV(SF(pp, U("position_notional"))) < 0.0
  ensures var f := Flags(Read(pp)); f[5] <==> SF(pp, U("position_side")) != Some(JStr(U("long"))) && SF(pp, U("position_side")) != Some(JStr(U("short")))
  ensures var f := Flags(Read(pp)); f[6] <==> !SNum(SF(pp, U("premium_index_pct")))
  ensures var f := Flags(Read(pp)); f[7] <==> SF(pp, U("interest_rate_pct")).Some? && !SNum(SF(pp, U("interest_rate_pct")))
  ensures var f := Flags(Read(pp)); f[8] <==> SOffshore(pp) && (!SNum(SF(pp, U("clamp_pct"))) || SV(SF(pp, U("clamp_pct"))) < 0.0)
  ensures var f := Flags(Read(pp)); var h := SF(pp, U("prev_funding_hash")); f[9] <==> h.Some? && h.v != JNull && !(h.v.JStr? && SHash(h.v.s))
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  Fields(pp);
  var x := Read(pp);
  assert x.mark == SF(pp, U("mark_price")) && x.index == SF(pp, U("index_price")) && x.interval == SF(pp, U("interval_hours"));
  assert x.notional == SF(pp, U("position_notional")) && x.side == SF(pp, U("position_side")) && x.premium == SF(pp, U("premium_index_pct"));
  assert x.clamp == SF(pp, U("clamp_pct")) && x.prev == SF(pp, U("prev_funding_hash"));
}


lemma Round6Nonneg(x: real) requires x >= 0.0 ensures Round6(x) >= 0.0 { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  reveal Round6(); assert x * 1000000.0 + 0.5 >= 0.0; }

// The valid result's fields.
lemma ValidOutFields(x: In) requires Errors(x) == []
  ensures IsNum(x.premium) && IsNum(x.interest) && IsNum(x.notional) && IsNum(x.interval) && Num(x.interval) > 0.0 && IsNum(x.mark) && Num(x.mark) > 0.0
  ensures IsNum(x.index) && Num(x.index) > 0.0 && Num(x.notional) >= 0.0 && (x.clampUsed ==> IsNum(x.clamp) && Num(x.clamp) >= 0.0) && SideOk(x.side) && IsMech(x.mech)
  ensures var o := ValidOut(x); o.Valid? && o.mech == x.mech.v.s && o.venue == x.venue && o.interval == Num(x.interval) && o.side == x.side.v.s
  ensures var o := ValidOut(x); o.mark == Round6(Num(x.mark)) && o.index == Round6(Num(x.index)) && o.notional == Round6(Num(x.notional)) && o.premium == Round6(Num(x.premium)) && o.interest == Round6(Num(x.interest))
  ensures var o := ValidOut(x); o.clamp == (if x.clampUsed then AReal(Round6(Num(x.clamp))) else NoReal) && o.rate_pct == RatePct(x)
  ensures var o := ValidOut(x); o.payment == Pay(x)
  ensures var o := ValidOut(x); o.direction == (if o.payment > 0.0 then U("position_pays") else if o.payment < 0.0 then U("position_receives") else U("flat"))
  ensures var o := ValidOut(x); o.ppy == PPY(x) && o.implied == Implied(x)
  ensures var o := ValidOut(x); o.prev == PrevOut(x) && o.chained == PrevOut(x).AText? && o.mnote == (if x.clampUsed then NOTE_OFFSHORE else NOTE_PERIODIC)
  ensures var o := ValidOut(x); o.snote == SIGN_NOTE && o.scope == SCOPE_VALID && o.disclaimer == DISCLAIMER
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv(); 
  reveal ValidOut();
  PickNone(Flags(x), CODES);
  assert !Flags(x)[0] && !Flags(x)[1] && !Flags(x)[2] && !Flags(x)[3] && !Flags(x)[4] && !Flags(x)[5] && !Flags(x)[6] && !Flags(x)[7] && !Flags(x)[8];
}

lemma NotionalEq(pp: Opt) ensures var x := Read(pp); SV(SF(pp, U("position_notional"))) == (if IsNum(x.notional) then Num(x.notional) else 0.0) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  Fields(pp); }

lemma PayDef(x: In) requires IsNum(x.notional) && IsNum(x.premium) && IsNum(x.interest) && (x.clampUsed ==> IsNum(x.clamp)) && SideOk(x.side)
  ensures Pay(x) == Round6(Num(x.notional) * RateOf(x) * Sign(x)) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  }

lemma IntervalEq(pp: Opt) ensures var x := Read(pp); IsNum(x.interval) ==> SV(SF(pp, U("interval_hours"))) == Num(x.interval) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  Fields(pp); }
lemma EchoEq(pp: Opt) ensures var x := Read(pp);
  (IsNum(x.mark) ==> SV(SF(pp, U("mark_price"))) == Num(x.mark)) && (IsNum(x.index) ==> SV(SF(pp, U("index_price"))) == Num(x.index))
  && (IsNum(x.notional) ==> SV(SF(pp, U("position_notional"))) == Num(x.notional)) && (IsNum(x.premium) ==> SV(SF(pp, U("premium_index_pct"))) == Num(x.premium))
  && (SF(pp, U("interest_rate_pct")).Some? && IsNum(x.interest) ==> SV(SF(pp, U("interest_rate_pct"))) == Num(x.interest))
  && (x.clampUsed && IsNum(x.clamp) ==> SV(SF(pp, U("clamp_pct"))) == Num(x.clamp)) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  Fields(pp); }
lemma ImpliedDef(x: In) requires IsNum(x.premium) && IsNum(x.interest) && (x.clampUsed ==> IsNum(x.clamp)) && IsNum(x.interval) && Num(x.interval) != 0.0
  ensures Implied(x) == Round6(RatePct(x) * PPY(x)) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  }

lemma Round6Zero() ensures Round6(0.0) == 0.0 { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  reveal Round6(); }
lemma SideInterest(pp: Opt) ensures var x := Read(pp); x.side == SF(pp, U("position_side")) && (SF(pp, U("interest_rate_pct")).None? ==> x.interest == Some(JNum(0.0))) { reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  Fields(pp); }

lemma ValidOutImplied(x: In) requires Errors(x) == []
  ensures IsNum(x.premium) && IsNum(x.interest) && (x.clampUsed ==> IsNum(x.clamp)) && IsNum(x.interval) && Num(x.interval) != 0.0
  ensures ValidOut(x).Valid? && ValidOut(x).implied == Implied(x) && ValidOut(x).rate_pct == RatePct(x) && ValidOut(x).ppy == PPY(x)
{ reveal SFind(), SF(), SNum(), SV(), SAlias(), SOffshore(), SMechOk(), SIsInt(), SAbs(), SRate(), SCODES(), SSub(), SLowFrom8(), SHash(), SMul(), SIn(), SDiv();  ValidOutFields(x); }

// The payment clause, proved without unfolding the specification's helpers.
lemma PayClause(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); var tgt := SMul(SV(SF(pp, U("position_notional"))), SRate(pp)) * (if o.side == U("long") then 1.0 else -1.0); SIsInt(o.payment * 1000000.0) && o.payment * 1000000.0 - 0.5 <= tgt * 1000000.0 && tgt * 1000000.0 < o.payment * 1000000.0 + 0.5
{
  ValidFacts(pp);
  var x := Read(pp);
  ValidOutFields(x);
  NotionalEq(pp);
  PayDef(x);
  var o := Compute(pp);
  var v := Num(x.notional) * RateOf(x) * Sign(x);
  assert o.payment == Round6(v);
  var n := SV(SF(pp, U("position_notional")));
  var r := SRate(pp);
  assert n == Num(x.notional) && r == RateOf(x);
  assert SMul(n, r) == n * r by { reveal SMul(); }
  MulEq3(n, r, Sign(x), Num(x.notional), RateOf(x), Sign(x));
  assert v == SMul(n, r) * (if o.side == U("long") then 1.0 else -1.0);
  Round6Prop(v);
}
lemma MulEq3(a: real, b: real, c: real, a2: real, b2: real, c2: real) requires a == a2 && b == b2 && c == c2 ensures a * b * c == a2 * b2 * c2 { }

lemma PpyClause(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); SV(SF(pp, U("interval_hours"))) > 0.0 && SIsInt(o.ppy * 10000.0) && o.ppy * 10000.0 - 0.5 <= SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 && SDiv(8760.0, SV(SF(pp, U("interval_hours")))) * 10000.0 < o.ppy * 10000.0 + 0.5
{
  ValidFacts(pp);
  var x := Read(pp);
  ValidOutFields(x);
  IntervalEq(pp);
  var o := Compute(pp);
  var i := Num(x.interval);
  assert o.ppy == PPY(x) && PPY(x) == Round4((24.0 / i) * 365.0);
  assert (24.0 / i) * 365.0 == 8760.0 / i;
  assert SDiv(8760.0, SV(SF(pp, U("interval_hours")))) == 8760.0 / i by { reveal SDiv(); }
  Round4Prop((24.0 / i) * 365.0);
}
lemma ImpliedClause(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); SIsInt(o.implied * 1000000.0) && o.implied * 1000000.0 - 0.5 <= SMul(o.rate_pct, o.ppy) * 1000000.0 && SMul(o.rate_pct, o.ppy) * 1000000.0 < o.implied * 1000000.0 + 0.5
{
  ValidFacts(pp);
  var x := Read(pp);
  ValidOutImplied(x);
  ImpliedDef(x);
  var o := Compute(pp);
  assert o == ValidOut(x);
  MulEq2(o.rate_pct, o.ppy, RatePct(x), PPY(x));
  RoundCong(o.rate_pct * o.ppy, RatePct(x) * PPY(x));
  assert SMul(o.rate_pct, o.ppy) == o.rate_pct * o.ppy by { reveal SMul(); }
  Round6Prop(o.rate_pct * o.ppy);
}
lemma MulEq2(a: real, b: real, a2: real, b2: real) requires a == a2 && b == b2 ensures a * b == a2 * b2 { }
lemma OtherClause(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); SIsInt(o.premium * 1000000.0) && o.premium * 1000000.0 - 0.5 <= SV(SF(pp, U("premium_index_pct"))) * 1000000.0 && SV(SF(pp, U("premium_index_pct"))) * 1000000.0 < o.premium * 1000000.0 + 0.5 && (if SF(pp, U("interest_rate_pct")).None? then o.interest == 0.0 else SIsInt(o.interest * 1000000.0) && o.interest * 1000000.0 - 0.5 <= SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 && SV(SF(pp, U("interest_rate_pct"))) * 1000000.0 < o.interest * 1000000.0 + 0.5) && (o.clamp.AReal? ==> SIsInt(o.clamp.r * 1000000.0) && o.clamp.r * 1000000.0 - 0.5 <= SV(SF(pp, U("clamp_pct"))) * 1000000.0 && SV(SF(pp, U("clamp_pct"))) * 1000000.0 < o.clamp.r * 1000000.0 + 0.5) && (o.side == U("long") || o.side == U("short")) && SF(pp, U("position_side")) == Some(JStr(o.side))
{
  ValidFacts(pp);
  var x := Read(pp);
  ValidOutFields(x);
  EchoEq(pp);
  SideInterest(pp);
  Round6Prop(Num(x.premium));
  if SF(pp, U("interest_rate_pct")).None? { Round6Zero(); } else { Round6Prop(Num(x.interest)); }
  if x.clampUsed { Round6Prop(Num(x.clamp)); }
}
lemma EchoClause(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); SIsInt(o.mark * 1000000.0) && o.mark * 1000000.0 - 0.5 <= SV(SF(pp, U("mark_price"))) * 1000000.0 && SV(SF(pp, U("mark_price"))) * 1000000.0 < o.mark * 1000000.0 + 0.5 && SIsInt(o.index * 1000000.0) && o.index * 1000000.0 - 0.5 <= SV(SF(pp, U("index_price"))) * 1000000.0 && SV(SF(pp, U("index_price"))) * 1000000.0 < o.index * 1000000.0 + 0.5 && SIsInt(o.notional * 1000000.0) && o.notional * 1000000.0 - 0.5 <= SV(SF(pp, U("position_notional"))) * 1000000.0 && SV(SF(pp, U("position_notional"))) * 1000000.0 < o.notional * 1000000.0 + 0.5
{
  ValidFacts(pp);
  var x := Read(pp);
  ValidOutFields(x);
  EchoEq(pp);
  Round6Prop(Num(x.mark)); Round6Prop(Num(x.index)); Round6Prop(Num(x.notional));
}
lemma RoundCong(a: real, b: real) requires a == b ensures Round6(a) == Round6(b) { }

// ---- Witnesses ----

// The kernel rounds half up with Math.round: 7.5 millionths becomes 8 millionths in exact arithmetic,
// while the kernel's double for 0.0000075 / 100 * 100 lands just below the half and gives 7.
lemma WitnessRoundHalf()
  ensures Round6(0.0000075) == 0.000008 && Round6(-0.0000025) == -0.000002 && Round4(1095.00005) == 1095.0001
{
  reveal Round6(); reveal Round4();
  assert (0.0000075 * 1000000.0 + 1.0 / 2.0).Floor == 8;
  assert (-0.0000025 * 1000000.0 + 1.0 / 2.0).Floor == -2;
  assert (1095.00005 * 10000.0 + 1.0 / 2.0).Floor == 10950001;
}

// The alias key: "kalshi-periodic" and an array holding only it (at any depth) map to periodic-settlement;
// an array with a second element does not, and the field name of a code is its tail in lower case.
lemma WitnessAlias()
  ensures Mechanism(Some(JArr([JArr([JStr(U("kalshi-periodic"))])]))) == Some(JStr(U("periodic-settlement")))
  ensures !AliasKey(JArr([JStr(U("kalshi-periodic")), JStr(U("x"))]))
  ensures FieldOf(U("INVALID_MARK_PRICE")) == U("mark_price")
{
  var k := JStr(U("kalshi-periodic"));
  assert AliasKey(k);
  assert AliasKey(JArr([k]));
  assert AliasKey(JArr([JArr([k])]));
  assert |U("INVALID_MARK_PRICE")| == 18;
  assert U("INVALID_MARK_PRICE")[8..] == U("MARK_PRICE");
}
