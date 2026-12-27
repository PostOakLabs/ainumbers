// Model of a closed-end MLA MAPR recompute tool (Regulation Z actuarial method).
// Text is a sequence of UTF-16 code units. Numbers carry their exact value.
// The present-value residual of the cash flows is a function parameter R (exact arithmetic in the driver's copy of the kernel formula).
// All other steps are in the model: parsing, defaults, schedule building, charge classification, bracketing, bisection limit, rounding, cap test and rendering.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function PairSeq(ks: seq<str>, vs: seq<J>): seq<(str, J)> { seq(|ks|, i requires 0 <= i < |ks| => (ks[i], if i < |vs| then vs[i] else JUndef)) }
function P(v: J, k: str): J {
  match v
  case JObj(ks, vs) => var f := Find(PairSeq(ks, vs), k); if f.Some? then f.v else JUndef
  case _ => JUndef
}
function Has(v: J, k: str): bool { match v case JObj(ks, vs) => Find(PairSeq(ks, vs), k).Some? case _ => false }

// ---- number and string helpers ----
function DigVal(c: int): int { if 48 <= c <= 57 then c - 48 else -1 }
function HexVal(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
function Pow10I(n: int): int decreases n { if n <= 0 then 1 else 10 * Pow10I(n - 1) }
function Pow10R(n: int): real decreases n ensures Pow10R(n) > 0.0 { if n <= 0 then 1.0 else 10.0 * Pow10R(n - 1) }
function AllDigits(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else DigVal(s[i]) >= 0 && AllDigits(s, i + 1) }
function NatVal(s: str, i: int): real requires 0 <= i decreases |s| - i { if i >= |s| then 0.0 else (DigVal(s[i]) as real) * Pow10R(|s| - 1 - i) + NatVal(s, i + 1) }
function HexNat(s: str, i: int): real requires 0 <= i decreases |s| - i { if i >= |s| then 0.0 else (HexVal(s[i]) as real) * Pow10R(0) * HexPow(|s| - 1 - i) + HexNat(s, i + 1) }
function HexPow(n: int): real decreases n { if n <= 0 then 1.0 else 16.0 * HexPow(n - 1) }
function AllHex(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else HexVal(s[i]) >= 0 && AllHex(s, i + 1) }
// JavaScript trim set.
function Space(c: int): bool { c == 9 || (10 <= c <= 13) || c == 32 || c == 160 || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF }
function TrimL(s: str, i: int): int requires 0 <= i <= |s| ensures 0 <= TrimL(s, i) <= |s| decreases |s| - i { if i < |s| && Space(s[i]) then TrimL(s, i + 1) else i }
function TrimR(s: str, i: int): int requires 0 <= i <= |s| ensures 0 <= TrimR(s, i) <= i decreases i { if i > 0 && Space(s[i - 1]) then TrimR(s, i - 1) else i }
function FindE(s: str, i: int): int requires 0 <= i <= |s| ensures FindE(s, i) == -1 || (i <= FindE(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 101 || s[i] == 69 then i else FindE(s, i + 1) }
function FindDot(s: str, i: int): int requires 0 <= i <= |s| ensures FindDot(s, i) == -1 || (i <= FindDot(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 46 then i else FindDot(s, i + 1) }
datatype PN = PNone | POk(r: real)
// Parses a decimal string to a finite real, or PNone when JavaScript Number() gives NaN or Infinity.
function ParseDec(body: str, neg: bool): PN {
  var ePos := FindE(body, 0);
  var mant := if ePos >= 0 then body[..ePos] else body;
  var ex := if ePos >= 0 then body[ePos + 1..] else [];
  var dot := FindDot(mant, 0);
  var whole := if dot >= 0 then mant[..dot] else mant;
  var frac := if dot >= 0 then mant[dot + 1..] else [];
  if (|whole| == 0 && |frac| == 0) || (|whole| > 0 && !AllDigits(whole, 0)) || (|frac| > 0 && !AllDigits(frac, 0)) then PNone
  else if ePos >= 0 && |ex| == 0 then PNone
  else
    var exNeg := |ex| > 0 && ex[0] == 45;
    var exBody := if |ex| > 0 && (ex[0] == 45 || ex[0] == 43) then ex[1..] else ex;
    if ePos >= 0 && (|exBody| == 0 || !AllDigits(exBody, 0)) then PNone
    else
      var digits := NatVal(whole, 0) * Pow10R(|frac|) + NatVal(frac, 0);
      var e2 := (if exNeg then -(NatVal(exBody, 0).Floor) else NatVal(exBody, 0).Floor) - |frac|;
      if e2 > 308 then PNone
      else if e2 < -400 then POk(0.0)
      else
        var v := digits * (if e2 >= 0 then Pow10R(e2) else 1.0 / Pow10R(-e2));
        POk(if neg then -v else v)
}
function Wan(v: J): PN {
  match v
  case JNum(r, _) => POk(r)
  case JBool(b) => POk(if b then 1.0 else 0.0)
  case JNaN => PNone
  case JPosInf => PNone
  case JNegInf => PNone
  case JStr(s) =>
    var a := TrimL(s, 0); var b := TrimR(s, |s|); var t := if a <= b then s[a..b] else [];
    if |t| == 0 then POk(0.0)
    else if |t| >= 2 && t[0] == 48 && (t[1] == 120 || t[1] == 88) then
      if |t| > 2 && AllHex(t[2..], 0) then POk(HexNat(t[2..], 0)) else PNone
    else if t[0] == 45 then ParseDec(t[1..], true)
    else if t[0] == 43 then ParseDec(t[1..], false)
    else ParseDec(t, false)
  case _ => PNone
}
// Number(v) when v is a number, string or boolean; otherwise and for non-finite values, the default.
function SafeNum(v: J, def: real): real {
  match v
  case JNull => def
  case JUndef => def
  case JArr(_) => def
  case JObj(_, _) => def
  case _ => match Wan(v) case POk(r) => r case PNone => def
}
function Truthy(v: J): bool {
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JStr(s) => |s| != 0
  case JArr(_) => true
  case JObj(_, _) => true
  case JNaN => false
  case JPosInf => true
  case JNegInf => true
}
function MathRound(x: real): int { (x + 0.5).Floor }
function FloorR(x: real): int { x.Floor }

// Outside for a non-finite or oversized number anywhere in the input.
function BadNum(v: J): bool { match v case JNaN => true case JPosInf => true case JNegInf => true case JNum(r, _) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false }
function AnyBad(a: seq<J>, i: int): bool requires 0 <= i decreases a, |a| - i { if i >= |a| then false else BadJ(a[i]) || AnyBad(a, i + 1) }
function BadJ(v: J): bool decreases v {
  if BadNum(v) then true else
  match v
  case JArr(a) => AnyBad(a, 0)
  case JObj(ks, vs) => AnyBad(vs, 0)
  case _ => false
}
function Outside(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real): bool { BadJ(pp) }

// ---- cash flows ----
datatype Flow = Flow(amount: real, full: int, frac: real)
function FF(f: Flow, i: real): Flow { Flow(f.amount, f.full, f.frac) }
// Normalise one flow. Objects that are null/missing read as zero; primitives read as zero fields.
function NormFlow(x: J): Flow {
  var amount := SafeNum(P(x, U("amount")), 0.0);
  if x.JObj? && Has(x, U("full_periods")) && !P(x, U("full_periods")).JNull? && !P(x, U("full_periods")).JUndef? then
    var full := MathRound(SafeNum(P(x, U("full_periods")), 0.0)); var f0 := if full < 0 then 0 else full;
    var fr := SafeNum(P(x, U("fraction")), 0.0);
    var fr1 := if fr >= 0.0 then fr else 0.0;
    if fr1 >= 1.0 then Flow(amount, f0 + FloorR(fr1), fr1 - (FloorR(fr1) as real)) else Flow(amount, f0, fr1)
  else
    var t0 := SafeNum(P(x, U("periods_from_consummation")), 0.0);
    var t := if t0 > 0.0 then t0 else 0.0;
    var full := FloorR(t);
    Flow(amount, full, t - (full as real))
}
function NormFlows(a: seq<J>, i: int): seq<Flow> requires 0 <= i decreases |a| - i { if i >= |a| then [] else [NormFlow(a[i])] + NormFlows(a, i + 1) }

function SumAdv(a: seq<Flow>, i: int): real requires 0 <= i decreases |a| - i { if i >= |a| then 0.0 else a[i].amount + SumAdv(a, i + 1) }
function SumPay(a: seq<Flow>, i: int): real requires 0 <= i decreases |a| - i { if i >= |a| then 0.0 else a[i].amount + SumPay(a, i + 1) }
lemma GenPayLen(amount: real, frac: real, n: int, k: int)
  requires k >= 1
  decreases n - k
  ensures |GenPay(amount, frac, n, k)| == (if k > n then 0 else n - k + 1)
{
  if k <= n { GenPayLen(amount, frac, n, k + 1); }
}
function GenPay(amount: real, frac: real, n: int, k: int): seq<Flow> decreases n - k
  ensures |GenPay(amount, frac, n, k)| == (if k > n then 0 else n - k + 1)
{
  if k > n then [] else [Flow(amount, k, frac)] + GenPay(amount, frac, n, k + 1)
}
function FirstDeduct(a: seq<Flow>, ded: real): seq<Flow> {
  if |a| == 0 then [] else [Flow(a[0].amount - ded, a[0].full, a[0].frac)] + a[1..]
}

// ---- charge classification ----
datatype Ch = Ch(kind: int, amount: real, included: bool, prepaid: bool, manual: bool)
// kind: 0 unrecognised, 1 prepaid_deducted, 2 already_in_payment_schedule, 3 excluded
function RowIdx(t: str): int {
  if t == U("credit_insurance_premium") then 1 else if t == U("single_premium_credit_insurance_charge") then 1
  else if t == U("debt_cancellation_fee") then 1 else if t == U("debt_suspension_fee") then 1
  else if t == U("credit_related_ancillary_product_fee") then 1 else if t == U("finance_charge") then 2
  else if t == U("application_fee") then 1 else if t == U("participation_fee") then 1
  else if t == U("other_credit_card_fee") then 1 else 0
}
function Classify(raw: J): Ch {
  var ct := if raw.JObj? && P(raw, U("charge_type")).JStr? then P(raw, U("charge_type")).s else [];
  var amt := SafeNum(P(raw, U("amount")), 0.0);
  var cc := raw.JObj? && P(raw, U("is_credit_card_account")).JBool? && P(raw, U("is_credit_card_account")).b;
  var st := raw.JObj? && P(raw, U("short_term_exception_claimed")).JBool? && P(raw, U("short_term_exception_claimed")).b;
  var r := RowIdx(ct);
  if r == 0 then Ch(0, amt, false, false, true)
  else
    var excl := ct == U("other_credit_card_fee") && cc;
    var man := (ct == U("application_fee") && st) || (ct == U("participation_fee") && cc) || excl;
    var kind := if excl then 3 else r;
    Ch(kind, amt, !excl, kind == 1, man)
}
function ClassifyAll(a: seq<J>, i: int): seq<Ch> requires 0 <= i decreases |a| - i { if i >= |a| then [] else [Classify(a[i])] + ClassifyAll(a, i + 1) }
function PrepaidSum(cs: seq<Ch>, i: int): real requires 0 <= i decreases |cs| - i { if i >= |cs| then 0.0 else (if cs[i].included && cs[i].prepaid then cs[i].amount else 0.0) + PrepaidSum(cs, i + 1) }
function FinSum(cs: seq<Ch>, i: int): real requires 0 <= i decreases |cs| - i { if i >= |cs| then 0.0 else (if cs[i].included && cs[i].kind == 2 then cs[i].amount else 0.0) + FinSum(cs, i + 1) }
function AnyManual(cs: seq<Ch>, i: int): bool requires 0 <= i decreases |cs| - i { if i >= |cs| then false else cs[i].manual || AnyManual(cs, i + 1) }

// Half-up to 2 decimals, sign-symmetric.
function R2(v: real): real {
  if v < 0.0 then -(((-v) * 100.0 + 0.5).Floor as real) / 100.0
  else (((v * 100.0 + 0.5).Floor) as real) / 100.0
}
function R6(v: real): real { ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0 }

// ---- input parsing ----
function Pk(pp: J, k: string): J { P(pp, U(k)) }
function ArrOf(v: J): seq<J> { match v case JArr(a) => a case _ => [] }
function Stri(v: J): str { match v case JStr(s) => s case _ => [] }
function IsRealArr(v: J): bool { v.JArr? }
function PPY(pp: J, def: real): real { var v := SafeNum(Pk(pp, "periods_per_year"), def); if v < 1.0 then 1.0 else v }

datatype Inputs = Inputs(adv: seq<Flow>, pay: seq<Flow>, ppy: real, capped: bool, charges: seq<Ch>, prepaidRaw: real, finRaw: real, manual: bool)
function BuildStandard(pp: J): Inputs {
  var loan := SafeNum(Pk(pp, "loan_amount"), 0.0);
  var payAmt := SafeNum(Pk(pp, "payment_amount"), 0.0);
  var req := MathRound(SafeNum(Pk(pp, "num_payments"), 1.0));
  var n := if req > 12000 then 12000 else if req < 1 then 1 else req;
  var capped := req > 12000;
  var w := PPY(pp, 12.0);
  var od0 := SafeNum(Pk(pp, "odd_days"), 0.0);
  var od := if od0 > 0.0 then od0 else 0.0;
  var ud0 := SafeNum(Pk(pp, "unit_period_days"), 30.0);
  var ud := if ud0 > 1.0 then ud0 else 1.0;
  var of0 := od / ud;
  var of1 := if of0 >= 0.0 then of0 else 0.0;
  var of := if of1 >= 1.0 then of1 - (FloorR(of1) as real) else of1;
  var adv: seq<Flow> := [Flow(loan, 0, 0.0)];
  var pay := GenPay(payAmt, of, n, 1);
  var cs := ClassifyAll(ArrOf(Pk(pp, "mla_charges")), 0);
  Inputs(adv, pay, w, capped, cs, PrepaidSum(cs, 0), FinSum(cs, 0), AnyManual(cs, 0))
}
function BuildInputs(pp: J): Inputs {
  if IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments")) then
    var adv := NormFlows(ArrOf(Pk(pp, "advances")), 0);
    var pay := NormFlows(ArrOf(Pk(pp, "payments")), 0);
    var w := PPY(pp, 12.0);
    var cs := ClassifyAll(ArrOf(Pk(pp, "mla_charges")), 0);
    Inputs(adv, pay, w, false, cs, PrepaidSum(cs, 0), FinSum(cs, 0), AnyManual(cs, 0))
  else BuildStandard(pp)
}

// ---- solver ----
const BISECT_STEPS: int := 300
function RateDependent(pay: seq<Flow>, i: int): bool requires 0 <= i decreases |pay| - i {
  if i >= |pay| then false else (pay[i].amount != 0.0 && (pay[i].full > 0 || pay[i].frac > 0.0)) || RateDependent(pay, i + 1)
}
// Grow the upper end until R <= 0 or hi > 100. Fuel 50 covers 1e-9 * 2^37 > 100.
datatype Brack = BrFound(lo: real, hi: real) | BrNone
function Grow(adv: seq<Flow>, pay: seq<Flow>, R: (seq<Flow>, seq<Flow>, real) -> real, lo: real, hi: real, fuel: int): Brack decreases fuel {
  if fuel <= 0 then BrNone
  else if hi > 100.0 then BrNone
  else
    var g := R(adv, pay, hi);
    if g <= 0.0 then BrFound(lo, hi) else Grow(adv, pay, R, hi, hi * 2.0, fuel - 1)
}
datatype Bis = BisDone(lo: real, hi: real, iters: int) | BisStop(lo: real, hi: real, iters: int)
function Bisect(adv: seq<Flow>, pay: seq<Flow>, R: (seq<Flow>, seq<Flow>, real) -> real, lo: real, hi: real, iters: int, w: real, fuel: int): Bis decreases fuel {
  if fuel <= 0 || iters >= BISECT_STEPS || (hi - lo) * (w * 100.0) <= 1e-6 then BisDone(lo, hi, iters)
  else
    var mid := lo + (hi - lo) / 2.0;
    if mid <= lo || mid >= hi then BisStop(lo, hi, iters)
    else
      var gm := R(adv, pay, mid);
      if gm >= 0.0 then Bisect(adv, pay, R, mid, hi, iters + 1, w, fuel - 1)
      else Bisect(adv, pay, R, lo, mid, iters + 1, w, fuel - 1)
}
datatype Solved = SNone | SDone(periodic: real, pct: real, iters: int, converged: bool, bracketed: bool)
function Solve(adv: seq<Flow>, pay: seq<Flow>, R: (seq<Flow>, seq<Flow>, real) -> real, w0: real): Solved {
  var w := if w0 < 1.0 then 1.0 else w0;
  if !RateDependent(pay, 0) then SNone
  else
    var g0 := R(adv, pay, 0.0);
    if g0 < 0.0 then SNone
    else
      var br := if g0 == 0.0 then BrFound(0.0, 0.0) else Grow(adv, pay, R, 0.0, 1e-9, 50);
      match br
      case BrNone => SNone
      case BrFound(lo, hi) =>
        var b := Bisect(adv, pay, R, lo, hi, 0, w, BISECT_STEPS);
        match b
        case BisDone(l2, h2, it) =>
          if (h2 - l2) * (w * 100.0) <= 1e-6 then
            var i := l2 + (h2 - l2) / 2.0;
            SDone(R6(i), i * w * 100.0, it, true, true)
          else SDone(0.0, 0.0, it, false, true)
        case BisStop(l2, h2, it) => SDone(0.0, 0.0, it, false, true)
}

// ---- result ----
datatype OR = ORNone | ORSome(r: real)
datatype OB = OBNone | OBSome(b: bool)
datatype Core = Core(mapr: OR, exceeds: OB, periodic: OR, ppy: real, nAdv: int, nPay: int, advTotal: real, payTotal: real,
  amtFin: real, prepaid: real, finSched: real, manual: bool, iters: int, conv: bool, brack: bool, sel: int)

function EmptyCore(): Core { Core(ORNone, OBNone, ORNone, 0.0, 0, 0, 0.0, 0.0, 0.0, 0.0, 0.0, false, 0, false, false, 1) }
function Compute(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real): Core {
  if Outside(pp, R) then EmptyCore()
  else
    var inp := BuildInputs(pp);
    var cs := inp.charges;
    var prepaid := R2(inp.prepaidRaw);
    var finSched := R2(inp.finRaw);
    var advTotal := SumAdv(inp.adv, 0);
    var payTotal := SumPay(inp.pay, 0);
    var chargesExceed := prepaid > advTotal;
    var maprAdv := FirstDeduct(inp.adv, prepaid);
    var solved := if chargesExceed then SNone else Solve(maprAdv, inp.pay, R, inp.ppy);
    var brack := match solved case SNone => false case SDone(_, _, _, _, b) => b;
    var conv := match solved case SNone => false case SDone(_, _, _, c, _) => c;
    var iters := match solved case SNone => 0 case SDone(_, _, it, _, _) => it;
    var reportable := brack && conv;
    var pct := match solved case SNone => 0.0 case SDone(_, p, _, _, _) => p;
    var per := match solved case SNone => 0.0 case SDone(q, _, _, _, _) => q;
    var mapr := if reportable then ORSome(R2(pct)) else ORNone;
    var exceeds := if !reportable then OBNone else
      match mapr case ORSome(m) => OBSome(m > 36.0) case ORNone => OBNone;
    var psolved := if reportable then ORSome(per) else ORNone;
    Core(mapr, exceeds, psolved, inp.ppy, |inp.adv|, |inp.pay|, R2(advTotal), R2(payTotal),
      R2(advTotal - prepaid), prepaid, finSched, inp.manual, iters, conv, brack, 0)
}

// ---- output ----
function F(k: string, v: O): (str, O) { (U(k), v) }
function ORO(r: OR): O { match r case ORNone => ONull case ORSome(v) => OReal(v) }
function OBO(b: OB): O { match b case OBNone => ONull case OBSome(v) => OBool(v) }
const REG_BASIS: str := U("32 CFR 232.4(b) MAPR cap and 232.4(c)(1) charge set, computed by the Regulation Z actuarial method that 232.4(c)(2)(i) cross-references (Appendix J to 12 CFR part 1026).")
const NOTE: str := U("Closed-end MAPR recomputed by the Regulation Z actuarial method. Includable prepaid charges under 232.4(c)(1) reduce the amount advanced; a finance charge already carried by the payment schedule is echoed and not deducted twice. A rate is reported only when a sign-change bracket was established and narrowed, otherwise mapr_pct is null and MAPR_NOT_BRACKETED or MAPR_DID_NOT_CONVERGE is raised. The $100 participation-fee figure is the 232.4(c)(2)(ii)(B) open-end no-balance limit, reported as a cited constant and not netted out of this closed-end calculation. Whether a fee is bona fide and reasonable under 232.4(d)(3), and whether the 232.4(c)(1)(iii)(B) application-fee exception applies, both turn on facts this node does not hold and are surfaced as manual review rather than decided.")
function Render(c: Core): O {
  if c.sel == 1 then OStr(U("Outside"))
  else OObj([F("mapr_pct", ORO(c.mapr)), F("mapr_cap_pct", OInt(36)), F("exceeds_cap", OBO(c.exceeds)),
    F("periodic_rate", ORO(c.periodic)), F("periods_per_year", OReal(c.ppy)), F("num_advances", OInt(c.nAdv)), F("num_payments", OInt(c.nPay)),
    F("advance_total", OReal(c.advTotal)), F("payment_total", OReal(c.payTotal)), F("amount_financed_mapr", OReal(c.amtFin)),
    F("prepaid_included_total", OReal(c.prepaid)), F("finance_charge_in_schedule_total", OReal(c.finSched)),
    F("manual_review_required", OBool(c.manual)), F("participation_fee_open_end_no_balance_limit_usd", OInt(100)),
    F("iterations", OInt(c.iters)), F("converged", OBool(c.conv)), F("bracketed", OBool(c.brack)),
    F("regulatory_basis", OStr(REG_BASIS)), F("note", OStr(NOTE))])
}

// ---- properties ----
lemma OutsideProps(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real)
  ensures Compute(pp, R).sel == 1 <==> BadJ(pp)
  ensures Compute(pp, R).sel == 0 || Compute(pp, R).sel == 1
{
}
lemma ShapeProps(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real)
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).nAdv == |BuildInputs(pp).adv| && Compute(pp, R).nPay == |BuildInputs(pp).pay| && Compute(pp, R).ppy == BuildInputs(pp).ppy && Compute(pp, R).manual == BuildInputs(pp).manual
  ensures Compute(pp, R).sel == 0 && !(IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) ==> Compute(pp, R).nPay <= 12000 && Compute(pp, R).nPay >= 1 && Compute(pp, R).nAdv == 1 && (SafeNum(Pk(pp, "num_payments"), 1.0) == 1.5 ==> Compute(pp, R).nPay == 2)
  ensures Compute(pp, R).sel == 0 && (IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) ==> Compute(pp, R).nPay == |NormFlows(ArrOf(Pk(pp, "payments")), 0)| && Compute(pp, R).nAdv == |NormFlows(ArrOf(Pk(pp, "advances")), 0)|
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).advTotal == R2(SumAdv(BuildInputs(pp).adv, 0)) && Compute(pp, R).payTotal == R2(SumPay(BuildInputs(pp).pay, 0))
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).prepaid == R2(BuildInputs(pp).prepaidRaw) && Compute(pp, R).finSched == R2(BuildInputs(pp).finRaw) && Compute(pp, R).amtFin == R2(SumAdv(BuildInputs(pp).adv, 0) - R2(BuildInputs(pp).prepaidRaw))
{
  if Compute(pp, R).sel == 0 && !(IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) {
    var req := MathRound(SafeNum(Pk(pp, "num_payments"), 1.0));
    var n := if req > 12000 then 12000 else if req < 1 then 1 else req;
    assert |BuildStandard(pp).pay| == n;
    assert Compute(pp, R).nPay == n;
  }
}
lemma VerdictProps(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real)
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).brack == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => false case SDone(_, _, _, _, b) => b)
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).conv == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => false case SDone(_, _, _, c, _) => c)
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).iters == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => 0 case SDone(_, _, it, _, _) => it)
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).mapr == (if Compute(pp, R).brack && Compute(pp, R).conv then (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SDone(_, p, _, _, _) => ORSome(R2(p)) case SNone => ORNone) else ORNone)
  ensures Compute(pp, R).sel == 0 ==> Compute(pp, R).periodic == (if Compute(pp, R).brack && Compute(pp, R).conv then (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SDone(q, _, _, _, _) => ORSome(q) case SNone => ORNone) else ORNone)
  ensures Compute(pp, R).sel == 0 ==> (match Compute(pp, R).mapr case ORSome(m) => Compute(pp, R).exceeds == OBSome(m > 36.0) case ORNone => Compute(pp, R).exceeds == OBNone)
{
}

predicate Answered(c: Core)
{
  c.sel == 0
}

method TwinCompute(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real) returns (c: Core)
  ensures c.sel == 1 <==> BadJ(pp)
  ensures Answered(c) ==> c.nAdv == |BuildInputs(pp).adv| && c.nPay == |BuildInputs(pp).pay| && c.ppy == BuildInputs(pp).ppy && c.manual == BuildInputs(pp).manual
  ensures Answered(c) && !(IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) ==> c.nPay <= 12000 && c.nPay >= 1 && c.nAdv == 1 && (SafeNum(Pk(pp, "num_payments"), 1.0) == 1.5 ==> c.nPay == 2)
  ensures Answered(c) && (IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) ==> c.nPay == |NormFlows(ArrOf(Pk(pp, "payments")), 0)| && c.nAdv == |NormFlows(ArrOf(Pk(pp, "advances")), 0)|
  ensures Answered(c) ==> c.advTotal == R2(SumAdv(BuildInputs(pp).adv, 0)) && c.payTotal == R2(SumPay(BuildInputs(pp).pay, 0))
  ensures Answered(c) ==> c.prepaid == R2(BuildInputs(pp).prepaidRaw) && c.finSched == R2(BuildInputs(pp).finRaw) && c.amtFin == R2(SumAdv(BuildInputs(pp).adv, 0) - R2(BuildInputs(pp).prepaidRaw))
  ensures Answered(c) ==> c.brack == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => false case SDone(_, _, _, _, b) => b)
  ensures Answered(c) ==> c.conv == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => false case SDone(_, _, _, co, _) => co)
  ensures Answered(c) ==> c.iters == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => 0 case SDone(_, _, it, _, _) => it)
  ensures Answered(c) ==> c.mapr == (if c.brack && c.conv then (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SDone(_, p, _, _, _) => ORSome(R2(p)) case SNone => ORNone) else ORNone)
  ensures Answered(c) ==> c.periodic == (if c.brack && c.conv then (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SDone(q, _, _, _, _) => ORSome(q) case SNone => ORNone) else ORNone)
  ensures Answered(c) ==> (match c.mapr case ORSome(m) => c.exceeds == OBSome(m > 36.0) case ORNone => c.exceeds == OBNone)
{
  c := Compute(pp, R);
  OutsideProps(pp, R);
  ShapeProps(pp, R);
  VerdictProps(pp, R);
}

method TwinComputeFull(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real) returns (o: O) {
  var c := TwinCompute(pp, R);
  o := Render(c);
}
method AssertSpec(pp: J, R: (seq<Flow>, seq<Flow>, real) -> real) {
  hide *;
  var c := TwinCompute(pp, R);
  assert c.sel == 1 <==> BadJ(pp);
  assert Answered(c) ==> c.nAdv == |BuildInputs(pp).adv| && c.nPay == |BuildInputs(pp).pay| && c.ppy == BuildInputs(pp).ppy && c.manual == BuildInputs(pp).manual;
  assert Answered(c) && !(IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) ==> c.nPay <= 12000 && c.nPay >= 1 && c.nAdv == 1 && (SafeNum(Pk(pp, "num_payments"), 1.0) == 1.5 ==> c.nPay == 2);
  assert Answered(c) && (IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) ==> c.nPay == (|NormFlows(ArrOf(Pk(pp, "payments")), 0)|);
  assert Answered(c) && (IsRealArr(Pk(pp, "advances")) && IsRealArr(Pk(pp, "payments"))) ==> c.nAdv == (|NormFlows(ArrOf(Pk(pp, "advances")), 0)|);
  assert Answered(c) ==> c.advTotal == R2(SumAdv(BuildInputs(pp).adv, 0)) && c.payTotal == R2(SumPay(BuildInputs(pp).pay, 0));
  assert Answered(c) ==> c.prepaid == R2(BuildInputs(pp).prepaidRaw) && c.finSched == R2(BuildInputs(pp).finRaw) && c.amtFin == R2(SumAdv(BuildInputs(pp).adv, 0) - R2(BuildInputs(pp).prepaidRaw));
  assert Answered(c) ==> c.brack == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => false case SDone(_, _, _, _, b) => b);
  assert Answered(c) ==> c.conv == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => false case SDone(_, _, _, co, _) => co);
  assert Answered(c) ==> c.iters == (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SNone => 0 case SDone(_, _, it, _, _) => it);
  assert Answered(c) ==> c.mapr == (if c.brack && c.conv then (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SDone(_, p, _, _, _) => ORSome(R2(p)) case SNone => ORNone) else ORNone);
  assert Answered(c) ==> c.periodic == (if c.brack && c.conv then (match (if R2(BuildInputs(pp).prepaidRaw) > SumAdv(BuildInputs(pp).adv, 0) then SNone else Solve(FirstDeduct(BuildInputs(pp).adv, R2(BuildInputs(pp).prepaidRaw)), BuildInputs(pp).pay, R, BuildInputs(pp).ppy)) case SDone(q, _, _, _, _) => ORSome(q) case SNone => ORNone) else ORNone);
  assert Answered(c) ==> (c.mapr.ORSome? <==> c.exceeds.OBSome?);
  assert Answered(c) && c.mapr.ORSome? && c.exceeds.OBSome? ==> (c.exceeds.b <==> c.mapr.r > 36.0);
}

// ---- witness lemmas ----
lemma WitnessRound()
  ensures R2(75.005) == 75.01 && R2(-75.005) == -75.01 && R2(1000.0) == 1000.0 && R6(0.0200005) == 0.020001
{
}
lemma WitnessCharge()
  ensures Classify(JObj([U("charge_type"), U("amount")], [JStr(U("credit_insurance_premium")), JNum(75.0, U("75"))])) == Ch(1, 75.0, true, true, false)
  ensures Classify(JObj([U("charge_type"), U("amount"), U("is_credit_card_account")], [JStr(U("other_credit_card_fee")), JNum(10.0, U("10")), JBool(true)])) == Ch(3, 10.0, false, false, true)
  ensures Classify(JObj([U("charge_type")], [JStr(U("unknown"))])).manual
  ensures Classify(JNum(5.0, U("5"))) == Ch(0, 0.0, false, false, true)
{
}
