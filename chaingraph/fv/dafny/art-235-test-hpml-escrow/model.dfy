// Dafny model of compute() for art-235-test-hpml-escrow: its output_payload and its compliance_flags.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel's
// arithmetic is in doubles; the model does the same steps in exact arithmetic (see the notes on rounding). A result too
// large for a double is an infinity, as in the kernel.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MReal = NoReal | AReal(r: real)
datatype MBool = NoBool | ABool(b: bool)
datatype MText = NoText | AText(t: seq<int>)
datatype Prov = Prov(efrom: MText, eto: MText, src: MText, digest: MText)
datatype MProv = NoProv | AProv(p: Prov)
datatype Limit = Limit(value: MReal, source: seq<int>, prov: MProv)
datatype Small = Small(status: seq<int>, a: MBool, b: MBool, c: MBool, d: MBool, txnLimit: int, lim: Limit)
datatype Ins = Ins(status: seq<int>, a: MBool, b: MBool, c: MBool, txnLimit: int, lim: Limit)
datatype Out = Out(isHpml: bool, required: bool, taxes: bool, insurance: bool, exemption: MText, exBasis: MText,
                   limited: MText, limBasis: MText, categorical: MText, override: bool, small: Small, ins: Ins,
                   grace: bool, graceSrc: seq<int>, years: seq<int>, spread: Num, apr: Num, apor: Num, lien: seq<int>,
                   jumbo: bool, thr: real, thrBasis: seq<int>, year: int, manual: bool, retired: seq<seq<int>>,
                   notes: seq<seq<int>>, cfrom: seq<int>, cbefore: seq<int>, distressed: bool, icv: seq<int>, tver: seq<int>,
                   consumes: seq<int>, note: seq<int>, flags: seq<seq<int>>, needText: bool)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- JavaScript Number(value) for JSON values, kept exact. ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}

function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }

function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}

function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }

// Unsigned decimal "12.5e-3" etc.; None when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
datatype Opt2 = None2 | Some2(x: real)

function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}

function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }

function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}

// String(value) for a JSON value inside an array (arrays join with ",", null becomes "").
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array.
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}

function Add(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Fin(x + y)
}

// Math.round(x * 1e6) / 1e6: floor(x * 10^6 + 1/2) / 10^6.
function RoundMicro(n: Num): Num {
  match n case Fin(x) => Fin(((x * 1000000.0 + 0.5).Floor as real) / 1000000.0) case other => other
}


function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// pp = pp || {}; a member of anything that is not an object is undefined (a JSON array or text has none of these names).
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then Lookup(pp.v.o, key) else None }

// safeNum(v, def): Number(v) when finite, else the default. A value read from text at or beyond 2^1024 - 2^970 in size
// is an infinity in JavaScript, so it takes the default.
const BIG: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
function SafeNum(x: Opt, def: real): real {
  if x.None? then def else match ToNumber(x.v) case Fin(r) => if r >= BIG || r <= -BIG then def else r case _ => def
}
// r4(v) = Math.round(v * 1e4) / 1e4: floor(v * 10^4 + 1/2) / 10^4, an infinity when v * 10^4 is too large for a double.
opaque function R4(v: real): Num {
  var y := v * 10000.0;
  if y >= BIG then PInf else if y <= -BIG then NInf else Fin((y + 0.5).Floor as real / 10000.0)
}
// num(v): a JSON number; bool(v): a JSON boolean; a text member of a provenance tuple.
function NumOf(x: Opt): MReal { if x.Some? && x.v.JNum? then AReal(x.v.r) else NoReal }
function BoolOf(x: Opt): MBool { if x.Some? && x.v.JBool? then ABool(x.v.b) else NoBool }
function TextOf(x: Opt): MText { if x.Some? && x.v.JStr? then AText(x.v.s) else NoText }
predicate IsTrue(x: Opt) { x == Some(JBool(true)) }
// Boolean(v).
predicate Truthy(x: Opt) {
  x.Some? && match x.v case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case _ => true
}
// isoDate(v): ten code units, '-' at 4 and 7, digits elsewhere, month 1 to 12 and day 1 to 31.
function Iso(x: Opt): MText {
  if x.Some? && x.v.JStr? && |x.v.s| == 10 && x.v.s[4] == 45 && x.v.s[7] == 45
     && (forall i | 0 <= i < 10 && i != 4 && i != 7 :: 48 <= x.v.s[i] <= 57)
     && 1 <= (x.v.s[5] - 48) * 10 + x.v.s[6] - 48 <= 12 && 1 <= (x.v.s[8] - 48) * 10 + x.v.s[9] - 48 <= 31
  then AText(x.v.s) else NoText
}
// String(n) for a whole number below 10^21 in size: its decimal digits, with '-' when negative.
function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + Digits(-n) else Digits(n) }
// a < b for texts: code unit by code unit, a proper prefix first.
function Less(a: seq<int>, b: seq<int>): bool decreases |a| {
  if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else Less(a[1..], b[1..])
}
const TEXT_LIMIT: int := 1000000000000000000000

const RETIRED: seq<seq<int>> := [U("creditor_assets_under_2b"), U("loan_count_under_500"), U("is_rural_or_underserved"), U("property_is_condo_master_policy")]
function Retired(pp: Opt, ks: seq<seq<int>>): seq<seq<int>> decreases |ks| {
  if |ks| == 0 then [] else (if Field(pp, ks[0]).Some? then [ks[0]] else []) + Retired(pp, ks[1..])
}

// readVersionedParam then resolveLimit: the caller's parameter, else the dated table (2026 only), else unresolved.
function ReadParam(raw: Opt): (MReal, MProv) {
  if raw.Some? && raw.v.JNum? then (AReal(raw.v.r), NoProv)
  else if raw.Some? && raw.v.JObj? && NumOf(Field(raw, U("value"))).AReal? then
    (NumOf(Field(raw, U("value"))), AProv(Prov(TextOf(Field(raw, U("effective_from"))), TextOf(Field(raw, U("effective_to"))), TextOf(Field(raw, U("source"))), TextOf(Field(raw, U("source_digest"))))))
  else (NoReal, NoProv)
}
function Resolve(tableValue: real, raw: Opt, yr: int): Limit {
  var p := ReadParam(raw);
  if p.0.AReal? then Limit(p.0, U("caller_versioned_parameter"), p.1)
  else if yr == 2026 then Limit(AReal(tableValue), U("dated_table_2026"), NoProv)
  else Limit(NoReal, U("unresolved"), NoProv)
}

function LegA(p: MBool, n: MBool, g: bool): MBool {
  if p == ABool(true) then ABool(true)
  else if g && n == ABool(true) then ABool(true)
  else if p == NoBool && (!g || n == NoBool) then NoBool
  else ABool(false)
}
function LegCount(p: MReal, n: MReal, g: bool, lim: real): MBool {
  if p.AReal? && p.r <= lim then ABool(true)
  else if g && n.AReal? && n.r <= lim then ABool(true)
  else if p.NoReal? && (!g || n.NoReal?) then NoBool
  else ABool(false)
}
function LegC(p: MReal, n: MReal, g: bool, lim: MReal, limP: MReal): MBool {
  if p.AReal? && lim.AReal? && p.r < lim.r then ABool(true)
  else if g && n.AReal? && limP.AReal? && n.r < limP.r then ABool(true)
  else if !(p.AReal? && lim.AReal?) && !(g && n.AReal? && limP.AReal?) then NoBool
  else ABool(false)
}
function InsA(p: MReal, n: MReal, g: bool, lim: MReal, limP: MReal): MBool {
  if p.AReal? && lim.AReal? && p.r <= lim.r then ABool(true)
  else if g && n.AReal? && limP.AReal? && n.r <= limP.r then ABool(true)
  else if !(p.AReal? && lim.AReal?) && !(g && n.AReal? && limP.AReal?) then NoBool
  else ABool(false)
}
function LegD(m: MBool, w: MBool, c1: MBool, c2: MBool): MBool {
  if m == NoBool then NoBool
  else if m == ABool(false) then ABool(true)
  else if w != ABool(true) then ABool(false)
  else if c1 != ABool(true) && c2 != ABool(true) then NoBool
  else ABool(true)
}
function Status(run: bool, legs: seq<MBool>): seq<int> {
  if !run then U("not_claimed") else if ABool(false) in legs then U("not_satisfied") else if NoBool in legs then U("incomplete") else U("satisfied")
}
function Join(xs: seq<seq<int>>, sep: seq<int>): seq<int> decreases |xs| {
  if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + sep + Join(xs[1..], sep)
}
function Missing(a: MBool, b: MBool, c: MBool, d: MBool): seq<seq<int>> {
  (if a == NoBool then [U("area test (A)")] else []) + (if b == NoBool then [U("transferred first-lien transaction count (B)")] else [])
  + (if c == NoBool then [U("total assets against the indexed limit (C)")] else []) + (if d == NoBool then [U("no other escrow accounts maintained (D)")] else [])
}
const CATS: seq<(seq<int>, seq<int>)> := [(U("secured_by_cooperative_shares"), U("cooperative_shares")), (U("finances_initial_construction_of_dwelling"), U("initial_construction")),
  (U("is_bridge_loan_twelve_months_or_less"), U("bridge_loan_twelve_months_or_less")), (U("is_reverse_mortgage"), U("reverse_mortgage")), (U("is_pace_transaction"), U("pace_transaction"))]
function FirstCat(pp: Opt, cs: seq<(seq<int>, seq<int>)>): MText decreases |cs| {
  if |cs| == 0 then NoText else if IsTrue(Field(pp, cs[0].0)) then AText(cs[0].1) else FirstCat(pp, cs[1..])
}
// label.replace(/_/g, ' ').
function Spaced(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if s[i] == 95 then 32 else s[i]) }

const RET_PRE: seq<int> := U("Retired input key(s) present and IGNORED: ")
const RET_POST: seq<int> := U(". Each encoded a superseded figure, a wrong counting unit, or a carve-out that is narrower than the rule. Re-send under the current input names before relying on this result.")
const SMALL_PRE: seq<int> := U("Small-originator exemption NOT granted: ")
const SMALL_POST: seq<int> := U(" could not be evaluated from the inputs supplied. All four legs are required and an unevaluable leg denies the exemption.")
const INS_NOTE: seq<int> := U("Insured-institution exemption NOT granted: one or more of its three legs could not be evaluated from the inputs supplied. An unevaluable leg denies the exemption.")
const OV_NULL: seq<int> := U("Forward-commitment override applied on an UNANSWERED acquirer test: the loan is subject at consummation to a commitment to be acquired, and it was not stated whether the acquiring person itself satisfies an exemption path. The override is applied because an unevidenced acquirer cannot lift a requirement.")
const OV_FALSE: seq<int> := U("Forward-commitment override applied: the creditor satisfies an exemption path, but the loan is subject at consummation to a commitment to be acquired by a person who does not, so the escrow account is required notwithstanding that path.")
const CAT_PRE: seq<int> := U("Categorical carve-out: the transaction is outside the escrow requirement entirely (")
const CAT_POST: seq<int> := U("). No creditor-size test is reached.")
const LIM_BASIS: seq<int> := U("LIMITED exemption only: where the governing association maintains a master policy insuring all dwellings, insurance premiums need not be included in the escrow account. The escrow account itself is still required, and property taxes must still be escrowed.")
const CONSUMES: seq<int> := U("art-220 (lookup_reg_z_thresholds) supplies the higher-priced spread table. The spread tiers are structural statutory percentages and are not indexed; the two asset limits ARE indexed annually and are carried as dated table entries here.")
const NOTE: seq<int> := U("The escrow requirement reaches first-lien higher-priced transactions only; subordinate liens are never in scope. escrow_required is the account; escrow_property_taxes_required and escrow_insurance_premiums_required are its two components, and the common-interest-community master-policy exemption removes the insurance component ALONE. APOR must be supplied by the caller from the FFIEC weekly table. For the high-cost trigger test use art-234 (test_hoepa_high_cost), not this node.")
const BASIS1: seq<int> := U("Four-leg small-originator exemption satisfied: area test met; no more than 2000 first-lien covered transactions sold, assigned or otherwise transferred by the creditor and its affiliates in a qualifying look-back year; total assets of creditor and affiliates below the indexed limit; and no other escrow accounts maintained outside the two carve-outs.")
const BASIS2: seq<int> := U("Insured depository institution or insured credit union exemption satisfied: institution assets at or below the indexed limit; no more than 1000 first-lien principal-dwelling covered transactions extended by the creditor and its affiliates, portfolio-retained loans included; and the area and no-other-escrows legs both met.")


opaque function Compute(pp: Opt): Out {
  var apr := SafeNum(Field(pp, U("apr_pct")), 0.0);
  var apor := SafeNum(Field(pp, U("apor_pct")), 0.0);
  var lien := if Field(pp, U("lien_type")) == Some(JStr(U("subordinate"))) then U("subordinate") else U("first");
  var jumbo := Truthy(Field(pp, U("is_jumbo")));
  var year := (SafeNum(Field(pp, U("year")), 2026.0) + 0.5).Floor;
  var retired := Retired(pp, RETIRED);
  var thr := if lien == U("subordinate") then 3.5 else if jumbo then 2.5 else 1.5;
  var tbasis := if lien == U("subordinate") then U("subordinate_lien_3.5pp") else if jumbo then U("first_lien_jumbo_2.5pp") else U("first_lien_standard_1.5pp");
  var d := apr - apor;
  var spread := if d >= BIG || d <= -BIG then Fin(0.0) else R4(d);
  var hpml := match spread case Fin(r) => r >= thr - 0.00001 case PInf => true case _ => false;
  var inScope := hpml && lien == U("first");
  var app := Iso(Field(pp, U("application_received_date")));
  var decl := BoolOf(Field(pp, U("application_received_before_april_1")));
  var needText := app.AText? && year >= TEXT_LIMIT;
  var grace := if app.AText? then !needText && Less(app.t, IntText(year) + U("-04-01")) else if decl.ABool? then decl.b else false;
  var gsrc := if app.AText? then U("derived_from_application_received_date") else if decl.ABool? then U("caller_declared_boolean") else U("not_claimed");
  var aP := BoolOf(Field(pp, U("rural_or_underserved_preceding_year")));
  var aN := BoolOf(Field(pp, U("rural_or_underserved_next_to_last_year")));
  var bP := NumOf(Field(pp, U("first_lien_covered_txns_sold_or_transferred_count")));
  var bN := NumOf(Field(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year")));
  var cP := NumOf(Field(pp, U("creditor_and_affiliate_total_assets")));
  var cN := NumOf(Field(pp, U("creditor_and_affiliate_total_assets_next_to_last_year")));
  var tp := Field(pp, U("threshold_parameters"));
  var sLim := Resolve(2785000000.0, Field(tp, U("small_originator_asset_limit")), year);
  var sLimP := Resolve(2785000000.0, Field(tp, U("small_originator_asset_limit_next_to_last_year")), year - 1);
  var m := BoolOf(Field(pp, U("maintains_escrow_for_serviced_loans")));
  var w := BoolOf(Field(pp, U("serviced_escrows_within_carve_outs")));
  var c1 := BoolOf(Field(pp, U("carve_out_pre_june_2021_first_lien_hpml_escrows")));
  var c2 := BoolOf(Field(pp, U("carve_out_distressed_consumer_accommodation_escrows")));
  var insured := BoolOf(Field(pp, U("creditor_is_insured_depository_or_credit_union")));
  var own := bP.AReal? || bN.AReal? || cP.AReal? || cN.AReal?;
  var shared := aP.ABool? || aN.ABool? || m.ABool? || w.ABool?;
  var runSmall := inScope && (own || (shared && insured != ABool(true)));
  var la := if runSmall then LegA(aP, aN, grace) else NoBool;
  var lb := if runSmall then LegCount(bP, bN, grace, 2000.0) else NoBool;
  var lc := if runSmall then LegC(cP, cN, grace, sLim.value, sLimP.value) else NoBool;
  var ld := if runSmall then LegD(m, w, c1, c2) else NoBool;
  var sStatus := Status(runSmall, [la, lb, lc, ld]);
  var iP := NumOf(Field(pp, U("insured_institution_total_assets")));
  var iN := NumOf(Field(pp, U("insured_institution_total_assets_next_to_last_year")));
  var kP := NumOf(Field(pp, U("first_lien_principal_dwelling_covered_txns_count")));
  var kN := NumOf(Field(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year")));
  var iLim := Resolve(12485000000.0, Field(tp, U("insured_institution_asset_limit")), year);
  var iLimP := Resolve(12485000000.0, Field(tp, U("insured_institution_asset_limit_next_to_last_year")), year - 1);
  var runIns := inScope && insured == ABool(true);
  var ia := if runIns then InsA(iP, iN, grace, iLim.value, iLimP.value) else NoBool;
  var ib := if runIns then LegCount(kP, kN, grace, 1000.0) else NoBool;
  var bA := LegA(aP, aN, grace);
  var bD := LegD(m, w, c1, c2);
  var ic := if !runIns then NoBool else if bA == NoBool || bD == NoBool then NoBool else ABool(bA == ABool(true) && bD == ABool(true));
  var iStatus := Status(runIns, [ia, ib, ic]);
  var cat := if inScope then FirstCat(pp, CATS) else NoText;
  var commit := BoolOf(Field(pp, U("subject_to_commitment_to_be_acquired")));
  var acq := BoolOf(Field(pp, U("acquiring_person_satisfies_exemption_conditions")));
  var sSat := sStatus == U("satisfied");
  var iSat := iStatus == U("satisfied");
  var path := inScope && cat.NoText? && (sSat || iSat);
  var override := path && commit == ABool(true) && acq != ABool(true);
  var granted := path && !override;
  var required := inScope && cat.NoText? && !granted;
  var exemption := if cat.AText? then AText(U("categorical_") + cat.t) else if granted then AText(if sSat then U("rural_or_underserved_small_creditor") else U("insured_depository_or_credit_union_small_originator")) else NoText;
  var exBasis := if cat.AText? then AText(CAT_PRE + Spaced(cat.t) + CAT_POST) else if granted then AText(if sSat then BASIS1 else BASIS2) else NoText;
  var cic := IsTrue(Field(pp, U("property_in_common_interest_community_with_master_policy")));
  var limited := if required && cic then AText(U("common_interest_community_master_policy")) else NoText;
  var limBasis := if required && cic then AText(LIM_BASIS) else NoText;
  var notes := (if |retired| > 0 then [RET_PRE + Join(retired, U(", ")) + RET_POST] else [])
    + (if sStatus == U("incomplete") then [SMALL_PRE + Join(Missing(la, lb, lc, ld), U("; ")) + SMALL_POST] else [])
    + (if iStatus == U("incomplete") then [INS_NOTE] else [])
    + (if override then [if acq == NoBool then OV_NULL else OV_FALSE] else []);
  var manual := |retired| > 0 || sStatus == U("incomplete") || iStatus == U("incomplete") || (override && acq == NoBool);
  var flags := (if hpml then [U("HPML_LOAN")] else []) + (if required then [U("HPML_ESCROW_REQUIRED")] else [])
    + (if exemption.AText? then [U("HPML_ESCROW_EXEMPTION_APPLIES")] else []) + (if limited.AText? then [U("HPML_ESCROW_INSURANCE_PREMIUMS_EXEMPT_TAXES_STILL_REQUIRED")] else [])
    + (if override then [U("HPML_ESCROW_FORWARD_COMMITMENT_OVERRIDE")] else []) + (if hpml && lien == U("subordinate") then [U("HPML_SUBORDINATE_NO_ESCROW")] else [])
    + (if sStatus == U("incomplete") || iStatus == U("incomplete") then [U("HPML_ESCROW_EXEMPTION_INPUTS_INCOMPLETE")] else [])
    + (if |retired| > 0 then [U("HPML_RETIRED_INPUT_KEY_PRESENT")] else []) + (if manual then [U("HPML_MANUAL_REVIEW_REQUIRED")] else []);
  Out(hpml, required, required, required && !cic, exemption, exBasis, limited, limBasis, cat, override,
      Small(sStatus, la, lb, lc, ld, 2000, sLim), Ins(iStatus, ia, ib, ic, 1000, iLim),
      grace, gsrc, if grace then [year - 1, year - 2] else [year - 1], spread, R4(apr), R4(apor), lien, jumbo, thr, tbasis, year,
      manual, retired, notes, U("2010-04-01"), U("2021-06-17"), true, U("HPML-ESCROW-INPUTS-2"), U("HPML-ESCROW-2026-08-19"), CONSUMES, NOTE, flags, needText)
}

// ---- Rounding lemma ----
predicate SIsInt(x: real) { x == x.Floor as real }
lemma R4Prop(v: real)
  ensures var y := v * 10000.0; (y >= BIG ==> R4(v) == PInf) && (y <= -BIG ==> R4(v) == NInf) && (-BIG < y < BIG ==> R4(v).Fin? && SIsInt(R4(v).r * 10000.0) && R4(v).r * 10000.0 - y <= 0.5 && y - R4(v).r * 10000.0 < 0.5)
{
  reveal R4();
  var y := v * 10000.0;
  if -BIG < y < BIG {
    var k := (y + 0.5).Floor;
    assert R4(v) == Fin(k as real / 10000.0);
    assert (k as real / 10000.0) * 10000.0 == k as real;
    assert (k as real).Floor == k;
  }
}

// ---- Equalities between the specification helpers and the model's functions ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == Lookup(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], key); } }
lemma FieldEqAll() ensures forall pp: Opt, key: seq<int> {:trigger SF(pp, key)} :: SF(pp, key) == Field(pp, key) {
  forall pp: Opt, key: seq<int> ensures SF(pp, key) == Field(pp, key) { reveal SF(); if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, key); } }
}
lemma LessEq(a: seq<int>, b: seq<int>) ensures SLess(a, b) == Less(a, b) decreases |a| { reveal SLess(); if |a| > 0 && |b| > 0 { LessEq(a[1..], b[1..]); } }
lemma DigitsEq(n: nat) ensures SDigits(n) == Digits(n) decreases n { reveal SDigits(); if n >= 10 { DigitsEq(n / 10); } }
lemma KeepEq(pp: Opt, ks: seq<seq<int>>) ensures SKeep(pp, ks) == Retired(pp, ks) decreases |ks| { reveal SKeep(); FieldEqAll(); if |ks| > 0 { KeepEq(pp, ks[1..]); } }
lemma JoinEq(xs: seq<seq<int>>, sep: seq<int>) ensures SJoin(xs, sep) == Join(xs, sep) decreases |xs| { reveal SJoin(); if |xs| > 1 { JoinEq(xs[1..], sep); } }
lemma TextsEq()
  ensures S_RET_PRE() == RET_PRE && S_RET_POST() == RET_POST && S_SMALL_PRE() == SMALL_PRE && S_SMALL_POST() == SMALL_POST && S_INS_NOTE() == INS_NOTE
  ensures S_OV_NULL() == OV_NULL && S_OV_FALSE() == OV_FALSE && S_CAT_PRE() == CAT_PRE && S_CAT_POST() == CAT_POST && S_LIM_BASIS() == LIM_BASIS
  ensures S_CONSUMES() == CONSUMES && S_NOTE() == NOTE && S_BASIS1() == BASIS1 && S_BASIS2() == BASIS2
{ reveal S_RET_PRE(), S_RET_POST(), S_SMALL_PRE(), S_SMALL_POST(), S_INS_NOTE(), S_OV_NULL(), S_OV_FALSE(), S_CAT_PRE(), S_CAT_POST(), S_LIM_BASIS(), S_CONSUMES(), S_NOTE(), S_BASIS1(), S_BASIS2(); }

lemma Base(pp: Opt)
  ensures var o := Compute(pp); o.lien == (if Field(pp, U("lien_type")) == Some(JStr(U("subordinate"))) then U("subordinate") else U("first")) && o.jumbo == Truthy(Field(pp, U("is_jumbo"))) && o.year == (SafeNum(Field(pp, U("year")), 2026.0) + 0.5).Floor
  ensures var o := Compute(pp); o.apr == R4(SafeNum(Field(pp, U("apr_pct")), 0.0)) && o.apor == R4(SafeNum(Field(pp, U("apor_pct")), 0.0))
  ensures var o := Compute(pp); var d := SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0); o.spread == (if d >= BIG || d <= -BIG then Fin(0.0) else R4(d))
{ reveal Compute(); }

lemma Facts0(pp: Opt)
  ensures var o := Compute(pp); o.lien == (if SF(pp, U("lien_type")) == Some(JStr(U("subordinate"))) then U("subordinate") else U("first")) && o.jumbo == STruthy(SF(pp, U("is_jumbo")))
  ensures var o := Compute(pp); o.year == (SSafe(SF(pp, U("year")), 2026.0) + 0.5).Floor
  ensures var o := Compute(pp); o.thr == (if o.lien == U("subordinate") then 3.5 else if o.jumbo then 2.5 else 1.5) && o.thrBasis == (if o.lien == U("subordinate") then U("subordinate_lien_3.5pp") else if o.jumbo then U("first_lien_jumbo_2.5pp") else U("first_lien_standard_1.5pp"))
  ensures var o := Compute(pp); var y := SSafe(SF(pp, U("apr_pct")), 0.0) * 10000.0; (y >= SBIG ==> o.apr == PInf) && (y <= -SBIG ==> o.apr == NInf) && (-SBIG < y < SBIG ==> o.apr.Fin? && SIsInt(o.apr.r * 10000.0) && o.apr.r * 10000.0 - y <= 0.5 && y - o.apr.r * 10000.0 < 0.5)
  ensures var o := Compute(pp); var y := SSafe(SF(pp, U("apor_pct")), 0.0) * 10000.0; (y >= SBIG ==> o.apor == PInf) && (y <= -SBIG ==> o.apor == NInf) && (-SBIG < y < SBIG ==> o.apor.Fin? && SIsInt(o.apor.r * 10000.0) && o.apor.r * 10000.0 - y <= 0.5 && y - o.apor.r * 10000.0 < 0.5)
  ensures var o := Compute(pp); var d := SSafe(SF(pp, U("apr_pct")), 0.0) - SSafe(SF(pp, U("apor_pct")), 0.0); var y := d * 10000.0; (d >= SBIG || d <= -SBIG ==> o.spread == Fin(0.0)) && (-SBIG < d < SBIG ==> (y >= SBIG ==> o.spread == PInf) && (y <= -SBIG ==> o.spread == NInf) && (-SBIG < y < SBIG ==> o.spread.Fin? && SIsInt(o.spread.r * 10000.0) && o.spread.r * 10000.0 - y <= 0.5 && y - o.spread.r * 10000.0 < 0.5))
  ensures var o := Compute(pp); o.isHpml <==> o.spread == PInf || (o.spread.Fin? && o.spread.r >= o.thr - 0.00001)
{ reveal Compute(); FieldEqAll(); TextsEq(); Base(pp); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apor_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0)); var o := Compute(pp); }

lemma Facts1(pp: Opt)
  ensures var o := Compute(pp); o.grace == (if SIso(SF(pp, U("application_received_date"))).AText? then o.year < 1000000000000000000000 && SLess(SIso(SF(pp, U("application_received_date"))).t, SDec(o.year) + U("-04-01")) else SB(SF(pp, U("application_received_before_april_1"))) == ABool(true)) && o.graceSrc == (if SIso(SF(pp, U("application_received_date"))).AText? then U("derived_from_application_received_date") else if SB(SF(pp, U("application_received_before_april_1"))).ABool? then U("caller_declared_boolean") else U("not_claimed"))
  ensures var o := Compute(pp); o.needText <==> SIso(SF(pp, U("application_received_date"))).AText? && o.year >= 1000000000000000000000
  ensures var o := Compute(pp); o.years == (if o.grace then [o.year - 1, o.year - 2] else [o.year - 1])
  ensures var o := Compute(pp); o.retired == SKeep(pp, [U("creditor_assets_under_2b"), U("loan_count_under_500"), U("is_rural_or_underserved"), U("property_is_condo_master_policy")])
{ reveal Compute(); FieldEqAll(); TextsEq(); Base(pp); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apor_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0)); var o := Compute(pp); if Iso(Field(pp, U("application_received_date"))).AText? { LessEq(Iso(Field(pp, U("application_received_date"))).t, IntText(o.year) + U("-04-01")); } if o.year >= 0 { DigitsEq(o.year); } else { DigitsEq(-o.year); } KeepEq(pp, RETIRED); }

lemma Facts2(pp: Opt)
  ensures var o := Compute(pp); var raw := SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit")); o.small.lim == (if SParam(raw).AReal? then Limit(SParam(raw), U("caller_versioned_parameter"), SProv(raw)) else if o.year == 2026 then Limit(AReal(2785000000.0), U("dated_table_2026"), NoProv) else Limit(NoReal, U("unresolved"), NoProv))
  ensures var o := Compute(pp); var raw := SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit")); o.ins.lim == (if SParam(raw).AReal? then Limit(SParam(raw), U("caller_versioned_parameter"), SProv(raw)) else if o.year == 2026 then Limit(AReal(12485000000.0), U("dated_table_2026"), NoProv) else Limit(NoReal, U("unresolved"), NoProv))
{ reveal Compute(); FieldEqAll(); TextsEq(); Base(pp); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apor_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0)); var o := Compute(pp); }

lemma Facts3(pp: Opt)
  ensures var o := Compute(pp); (o.small.status == U("not_claimed")) <==> !(o.isHpml && o.lien == U("first") && ((SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).AReal? || SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).AReal? || SN(SF(pp, U("creditor_and_affiliate_total_assets"))).AReal? || SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).AReal?) || ((SB(SF(pp, U("rural_or_underserved_preceding_year"))).ABool? || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))).ABool? || SB(SF(pp, U("maintains_escrow_for_serviced_loans"))).ABool? || SB(SF(pp, U("serviced_escrows_within_carve_outs"))).ABool?) && SB(SF(pp, U("creditor_is_insured_depository_or_credit_union"))) != ABool(true))))
  ensures var o := Compute(pp); o.small.status != U("not_claimed") ==> o.small.status == (if ABool(false) in [o.small.a, o.small.b, o.small.c, o.small.d] then U("not_satisfied") else if NoBool in [o.small.a, o.small.b, o.small.c, o.small.d] then U("incomplete") else U("satisfied"))
  ensures var o := Compute(pp); o.small.a == (if o.small.status == U("not_claimed") then NoBool else (if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == ABool(true) || (o.grace && SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == ABool(true)) then ABool(true) else if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == NoBool && (!o.grace || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == NoBool) then NoBool else ABool(false)))
  ensures var o := Compute(pp); o.small.b == (if o.small.status == U("not_claimed") then NoBool else (if (SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).AReal? && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).r <= 2000.0) || (o.grace && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).AReal? && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).r <= 2000.0) then ABool(true) else if SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))) == NoReal && (!o.grace || SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))) == NoReal) then NoBool else ABool(false)))
  ensures var o := Compute(pp); var lp := (if SParam(SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit_next_to_last_year"))).AReal? then SParam(SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit_next_to_last_year"))) else if o.year - 1 == 2026 then AReal(2785000000.0) else NoReal); var q := SN(SF(pp, U("creditor_and_affiliate_total_assets"))).AReal? && o.small.lim.value.AReal?; var g := o.grace && SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).AReal? && lp.AReal?; o.small.c == (if o.small.status == U("not_claimed") then NoBool else (if (q && SN(SF(pp, U("creditor_and_affiliate_total_assets"))).r < o.small.lim.value.r) || (g && SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).r < lp.r) then ABool(true) else if !q && !g then NoBool else ABool(false)))
  ensures var o := Compute(pp); o.small.d == (if o.small.status == U("not_claimed") then NoBool else (if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == NoBool then NoBool else if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == ABool(false) then ABool(true) else if SB(SF(pp, U("serviced_escrows_within_carve_outs"))) != ABool(true) then ABool(false) else if SB(SF(pp, U("carve_out_pre_june_2021_first_lien_hpml_escrows"))) != ABool(true) && SB(SF(pp, U("carve_out_distressed_consumer_accommodation_escrows"))) != ABool(true) then NoBool else ABool(true)))
{ reveal Compute(); FieldEqAll(); TextsEq(); Base(pp); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apor_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0)); var o := Compute(pp); }

lemma Facts4(pp: Opt)
  ensures var o := Compute(pp); (o.ins.status == U("not_claimed")) <==> !(o.isHpml && o.lien == U("first") && SB(SF(pp, U("creditor_is_insured_depository_or_credit_union"))) == ABool(true))
  ensures var o := Compute(pp); o.ins.status != U("not_claimed") ==> o.ins.status == (if ABool(false) in [o.ins.a, o.ins.b, o.ins.c] then U("not_satisfied") else if NoBool in [o.ins.a, o.ins.b, o.ins.c] then U("incomplete") else U("satisfied"))
  ensures var o := Compute(pp); var lp := (if SParam(SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit_next_to_last_year"))).AReal? then SParam(SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit_next_to_last_year"))) else if o.year - 1 == 2026 then AReal(12485000000.0) else NoReal); var q := SN(SF(pp, U("insured_institution_total_assets"))).AReal? && o.ins.lim.value.AReal?; var g := o.grace && SN(SF(pp, U("insured_institution_total_assets_next_to_last_year"))).AReal? && lp.AReal?; o.ins.a == (if o.ins.status == U("not_claimed") then NoBool else (if (q && SN(SF(pp, U("insured_institution_total_assets"))).r <= o.ins.lim.value.r) || (g && SN(SF(pp, U("insured_institution_total_assets_next_to_last_year"))).r <= lp.r) then ABool(true) else if !q && !g then NoBool else ABool(false)))
  ensures var o := Compute(pp); o.ins.b == (if o.ins.status == U("not_claimed") then NoBool else (if (SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))).AReal? && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))).r <= 1000.0) || (o.grace && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))).AReal? && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))).r <= 1000.0) then ABool(true) else if SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))) == NoReal && (!o.grace || SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))) == NoReal) then NoBool else ABool(false)))
  ensures var o := Compute(pp); var la := (if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == ABool(true) || (o.grace && SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == ABool(true)) then ABool(true) else if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == NoBool && (!o.grace || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == NoBool) then NoBool else ABool(false)); var ld := (if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == NoBool then NoBool else if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == ABool(false) then ABool(true) else if SB(SF(pp, U("serviced_escrows_within_carve_outs"))) != ABool(true) then ABool(false) else if SB(SF(pp, U("carve_out_pre_june_2021_first_lien_hpml_escrows"))) != ABool(true) && SB(SF(pp, U("carve_out_distressed_consumer_accommodation_escrows"))) != ABool(true) then NoBool else ABool(true)); o.ins.c == (if o.ins.status == U("not_claimed") || la == NoBool || ld == NoBool then NoBool else ABool(la == ABool(true) && ld == ABool(true)))
  ensures var o := Compute(pp); o.small.txnLimit == 2000 && o.ins.txnLimit == 1000
{ reveal Compute(); FieldEqAll(); TextsEq(); Base(pp); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apor_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0)); var o := Compute(pp); }

lemma Facts5(pp: Opt)
  ensures var o := Compute(pp); o.categorical == (if o.isHpml && o.lien == U("first") then (if SF(pp, U("secured_by_cooperative_shares")) == Some(JBool(true)) then AText(U("cooperative_shares")) else if SF(pp, U("finances_initial_construction_of_dwelling")) == Some(JBool(true)) then AText(U("initial_construction")) else if SF(pp, U("is_bridge_loan_twelve_months_or_less")) == Some(JBool(true)) then AText(U("bridge_loan_twelve_months_or_less")) else if SF(pp, U("is_reverse_mortgage")) == Some(JBool(true)) then AText(U("reverse_mortgage")) else if SF(pp, U("is_pace_transaction")) == Some(JBool(true)) then AText(U("pace_transaction")) else NoText) else NoText)
  ensures var o := Compute(pp); o.override <==> o.isHpml && o.lien == U("first") && o.categorical == NoText && (o.small.status == U("satisfied") || o.ins.status == U("satisfied")) && SB(SF(pp, U("subject_to_commitment_to_be_acquired"))) == ABool(true) && SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) != ABool(true)
  ensures var o := Compute(pp); o.required <==> o.isHpml && o.lien == U("first") && o.categorical == NoText && (o.override || (!(o.small.status == U("satisfied")) && !(o.ins.status == U("satisfied"))))
  ensures var o := Compute(pp); o.exemption == (if o.categorical.AText? then AText(U("categorical_") + o.categorical.t) else if o.isHpml && o.lien == U("first") && !o.required then AText(if o.small.status == U("satisfied") then U("rural_or_underserved_small_creditor") else U("insured_depository_or_credit_union_small_originator")) else NoText)
  ensures var o := Compute(pp); o.exBasis == (if o.categorical.AText? then AText(S_CAT_PRE() + seq(|o.categorical.t|, i requires 0 <= i < |o.categorical.t| => if o.categorical.t[i] == '_' as int then ' ' as int else o.categorical.t[i]) + S_CAT_POST()) else if o.exemption.AText? then AText(if o.small.status == U("satisfied") then S_BASIS1() else S_BASIS2()) else NoText)
  ensures var o := Compute(pp); o.taxes == o.required && o.insurance == (o.required && SF(pp, U("property_in_common_interest_community_with_master_policy")) != Some(JBool(true)))
  ensures var o := Compute(pp); o.limited == (if o.required && SF(pp, U("property_in_common_interest_community_with_master_policy")) == Some(JBool(true)) then AText(U("common_interest_community_master_policy")) else NoText) && o.limBasis == (if o.limited.AText? then AText(S_LIM_BASIS()) else NoText)
{ reveal Compute(); FieldEqAll(); TextsEq(); Base(pp); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apor_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0)); var o := Compute(pp); }

lemma Facts6(pp: Opt)
  ensures var o := Compute(pp); o.notes == (if |o.retired| > 0 then [S_RET_PRE() + SJoin(o.retired, U(", ")) + S_RET_POST()] else []) + (if o.small.status == U("incomplete") then [S_SMALL_PRE() + SJoin((if o.small.a == NoBool then [U("area test (A)")] else []) + (if o.small.b == NoBool then [U("transferred first-lien transaction count (B)")] else []) + (if o.small.c == NoBool then [U("total assets against the indexed limit (C)")] else []) + (if o.small.d == NoBool then [U("no other escrow accounts maintained (D)")] else []), U("; ")) + S_SMALL_POST()] else []) + (if o.ins.status == U("incomplete") then [S_INS_NOTE()] else []) + (if o.override then [if SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) == NoBool then S_OV_NULL() else S_OV_FALSE()] else [])
  ensures var o := Compute(pp); o.manual <==> |o.retired| > 0 || o.small.status == U("incomplete") || o.ins.status == U("incomplete") || (o.override && SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) == NoBool)
  ensures var o := Compute(pp); o.flags == (if o.isHpml then [U("HPML_LOAN")] else []) + (if o.required then [U("HPML_ESCROW_REQUIRED")] else []) + (if o.exemption.AText? then [U("HPML_ESCROW_EXEMPTION_APPLIES")] else []) + (if o.limited.AText? then [U("HPML_ESCROW_INSURANCE_PREMIUMS_EXEMPT_TAXES_STILL_REQUIRED")] else []) + (if o.override then [U("HPML_ESCROW_FORWARD_COMMITMENT_OVERRIDE")] else []) + (if o.isHpml && o.lien == U("subordinate") then [U("HPML_SUBORDINATE_NO_ESCROW")] else []) + (if o.small.status == U("incomplete") || o.ins.status == U("incomplete") then [U("HPML_ESCROW_EXEMPTION_INPUTS_INCOMPLETE")] else []) + (if |o.retired| > 0 then [U("HPML_RETIRED_INPUT_KEY_PRESENT")] else []) + (if o.manual then [U("HPML_MANUAL_REVIEW_REQUIRED")] else [])
  ensures var o := Compute(pp); o.cfrom == U("2010-04-01") && o.cbefore == U("2021-06-17") && o.distressed && o.icv == U("HPML-ESCROW-INPUTS-2") && o.tver == U("HPML-ESCROW-2026-08-19") && o.consumes == S_CONSUMES() && o.note == S_NOTE()
{ reveal Compute(); FieldEqAll(); TextsEq(); Base(pp); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apor_pct")), 0.0)); R4Prop(SafeNum(Field(pp, U("apr_pct")), 0.0) - SafeNum(Field(pp, U("apor_pct")), 0.0)); var o := Compute(pp); JoinEq(o.retired, U(", ")); JoinEq(Missing(o.small.a, o.small.b, o.small.c, o.small.d), U("; ")); }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.lien == (if SF(pp, U("lien_type")) == Some(JStr(U("subordinate"))) then U("subordinate") else U("first")) && o.jumbo == STruthy(SF(pp, U("is_jumbo")))
  ensures o.year == (SSafe(SF(pp, U("year")), 2026.0) + 0.5).Floor
  ensures o.thr == (if o.lien == U("subordinate") then 3.5 else if o.jumbo then 2.5 else 1.5) && o.thrBasis == (if o.lien == U("subordinate") then U("subordinate_lien_3.5pp") else if o.jumbo then U("first_lien_jumbo_2.5pp") else U("first_lien_standard_1.5pp"))
  ensures var y := SSafe(SF(pp, U("apr_pct")), 0.0) * 10000.0; (y >= SBIG ==> o.apr == PInf) && (y <= -SBIG ==> o.apr == NInf) && (-SBIG < y < SBIG ==> o.apr.Fin? && SIsInt(o.apr.r * 10000.0) && o.apr.r * 10000.0 - y <= 0.5 && y - o.apr.r * 10000.0 < 0.5)
  ensures var y := SSafe(SF(pp, U("apor_pct")), 0.0) * 10000.0; (y >= SBIG ==> o.apor == PInf) && (y <= -SBIG ==> o.apor == NInf) && (-SBIG < y < SBIG ==> o.apor.Fin? && SIsInt(o.apor.r * 10000.0) && o.apor.r * 10000.0 - y <= 0.5 && y - o.apor.r * 10000.0 < 0.5)
  ensures var d := SSafe(SF(pp, U("apr_pct")), 0.0) - SSafe(SF(pp, U("apor_pct")), 0.0); var y := d * 10000.0; (d >= SBIG || d <= -SBIG ==> o.spread == Fin(0.0)) && (-SBIG < d < SBIG ==> (y >= SBIG ==> o.spread == PInf) && (y <= -SBIG ==> o.spread == NInf) && (-SBIG < y < SBIG ==> o.spread.Fin? && SIsInt(o.spread.r * 10000.0) && o.spread.r * 10000.0 - y <= 0.5 && y - o.spread.r * 10000.0 < 0.5))
  ensures o.isHpml <==> o.spread == PInf || (o.spread.Fin? && o.spread.r >= o.thr - 0.00001)
  ensures o.grace == (if SIso(SF(pp, U("application_received_date"))).AText? then o.year < 1000000000000000000000 && SLess(SIso(SF(pp, U("application_received_date"))).t, SDec(o.year) + U("-04-01")) else SB(SF(pp, U("application_received_before_april_1"))) == ABool(true)) && o.graceSrc == (if SIso(SF(pp, U("application_received_date"))).AText? then U("derived_from_application_received_date") else if SB(SF(pp, U("application_received_before_april_1"))).ABool? then U("caller_declared_boolean") else U("not_claimed"))
  ensures o.needText <==> SIso(SF(pp, U("application_received_date"))).AText? && o.year >= 1000000000000000000000
  ensures o.years == (if o.grace then [o.year - 1, o.year - 2] else [o.year - 1])
  ensures o.retired == SKeep(pp, [U("creditor_assets_under_2b"), U("loan_count_under_500"), U("is_rural_or_underserved"), U("property_is_condo_master_policy")])
  ensures var raw := SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit")); o.small.lim == (if SParam(raw).AReal? then Limit(SParam(raw), U("caller_versioned_parameter"), SProv(raw)) else if o.year == 2026 then Limit(AReal(2785000000.0), U("dated_table_2026"), NoProv) else Limit(NoReal, U("unresolved"), NoProv))
  ensures var raw := SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit")); o.ins.lim == (if SParam(raw).AReal? then Limit(SParam(raw), U("caller_versioned_parameter"), SProv(raw)) else if o.year == 2026 then Limit(AReal(12485000000.0), U("dated_table_2026"), NoProv) else Limit(NoReal, U("unresolved"), NoProv))
  ensures (o.small.status == U("not_claimed")) <==> !(o.isHpml && o.lien == U("first") && ((SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).AReal? || SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).AReal? || SN(SF(pp, U("creditor_and_affiliate_total_assets"))).AReal? || SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).AReal?) || ((SB(SF(pp, U("rural_or_underserved_preceding_year"))).ABool? || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))).ABool? || SB(SF(pp, U("maintains_escrow_for_serviced_loans"))).ABool? || SB(SF(pp, U("serviced_escrows_within_carve_outs"))).ABool?) && SB(SF(pp, U("creditor_is_insured_depository_or_credit_union"))) != ABool(true))))
  ensures o.small.status != U("not_claimed") ==> o.small.status == (if ABool(false) in [o.small.a, o.small.b, o.small.c, o.small.d] then U("not_satisfied") else if NoBool in [o.small.a, o.small.b, o.small.c, o.small.d] then U("incomplete") else U("satisfied"))
  ensures o.small.a == (if o.small.status == U("not_claimed") then NoBool else (if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == ABool(true) || (o.grace && SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == ABool(true)) then ABool(true) else if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == NoBool && (!o.grace || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == NoBool) then NoBool else ABool(false)))
  ensures o.small.b == (if o.small.status == U("not_claimed") then NoBool else (if (SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).AReal? && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).r <= 2000.0) || (o.grace && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).AReal? && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).r <= 2000.0) then ABool(true) else if SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))) == NoReal && (!o.grace || SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))) == NoReal) then NoBool else ABool(false)))
  ensures var lp := (if SParam(SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit_next_to_last_year"))).AReal? then SParam(SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit_next_to_last_year"))) else if o.year - 1 == 2026 then AReal(2785000000.0) else NoReal); var q := SN(SF(pp, U("creditor_and_affiliate_total_assets"))).AReal? && o.small.lim.value.AReal?; var g := o.grace && SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).AReal? && lp.AReal?; o.small.c == (if o.small.status == U("not_claimed") then NoBool else (if (q && SN(SF(pp, U("creditor_and_affiliate_total_assets"))).r < o.small.lim.value.r) || (g && SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).r < lp.r) then ABool(true) else if !q && !g then NoBool else ABool(false)))
  ensures o.small.d == (if o.small.status == U("not_claimed") then NoBool else (if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == NoBool then NoBool else if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == ABool(false) then ABool(true) else if SB(SF(pp, U("serviced_escrows_within_carve_outs"))) != ABool(true) then ABool(false) else if SB(SF(pp, U("carve_out_pre_june_2021_first_lien_hpml_escrows"))) != ABool(true) && SB(SF(pp, U("carve_out_distressed_consumer_accommodation_escrows"))) != ABool(true) then NoBool else ABool(true)))
  ensures (o.ins.status == U("not_claimed")) <==> !(o.isHpml && o.lien == U("first") && SB(SF(pp, U("creditor_is_insured_depository_or_credit_union"))) == ABool(true))
  ensures o.ins.status != U("not_claimed") ==> o.ins.status == (if ABool(false) in [o.ins.a, o.ins.b, o.ins.c] then U("not_satisfied") else if NoBool in [o.ins.a, o.ins.b, o.ins.c] then U("incomplete") else U("satisfied"))
  ensures var lp := (if SParam(SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit_next_to_last_year"))).AReal? then SParam(SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit_next_to_last_year"))) else if o.year - 1 == 2026 then AReal(12485000000.0) else NoReal); var q := SN(SF(pp, U("insured_institution_total_assets"))).AReal? && o.ins.lim.value.AReal?; var g := o.grace && SN(SF(pp, U("insured_institution_total_assets_next_to_last_year"))).AReal? && lp.AReal?; o.ins.a == (if o.ins.status == U("not_claimed") then NoBool else (if (q && SN(SF(pp, U("insured_institution_total_assets"))).r <= o.ins.lim.value.r) || (g && SN(SF(pp, U("insured_institution_total_assets_next_to_last_year"))).r <= lp.r) then ABool(true) else if !q && !g then NoBool else ABool(false)))
  ensures o.ins.b == (if o.ins.status == U("not_claimed") then NoBool else (if (SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))).AReal? && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))).r <= 1000.0) || (o.grace && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))).AReal? && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))).r <= 1000.0) then ABool(true) else if SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))) == NoReal && (!o.grace || SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))) == NoReal) then NoBool else ABool(false)))
  ensures var la := (if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == ABool(true) || (o.grace && SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == ABool(true)) then ABool(true) else if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == NoBool && (!o.grace || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == NoBool) then NoBool else ABool(false)); var ld := (if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == NoBool then NoBool else if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == ABool(false) then ABool(true) else if SB(SF(pp, U("serviced_escrows_within_carve_outs"))) != ABool(true) then ABool(false) else if SB(SF(pp, U("carve_out_pre_june_2021_first_lien_hpml_escrows"))) != ABool(true) && SB(SF(pp, U("carve_out_distressed_consumer_accommodation_escrows"))) != ABool(true) then NoBool else ABool(true)); o.ins.c == (if o.ins.status == U("not_claimed") || la == NoBool || ld == NoBool then NoBool else ABool(la == ABool(true) && ld == ABool(true)))
  ensures o.small.txnLimit == 2000 && o.ins.txnLimit == 1000
  ensures o.categorical == (if o.isHpml && o.lien == U("first") then (if SF(pp, U("secured_by_cooperative_shares")) == Some(JBool(true)) then AText(U("cooperative_shares")) else if SF(pp, U("finances_initial_construction_of_dwelling")) == Some(JBool(true)) then AText(U("initial_construction")) else if SF(pp, U("is_bridge_loan_twelve_months_or_less")) == Some(JBool(true)) then AText(U("bridge_loan_twelve_months_or_less")) else if SF(pp, U("is_reverse_mortgage")) == Some(JBool(true)) then AText(U("reverse_mortgage")) else if SF(pp, U("is_pace_transaction")) == Some(JBool(true)) then AText(U("pace_transaction")) else NoText) else NoText)
  ensures o.override <==> o.isHpml && o.lien == U("first") && o.categorical == NoText && (o.small.status == U("satisfied") || o.ins.status == U("satisfied")) && SB(SF(pp, U("subject_to_commitment_to_be_acquired"))) == ABool(true) && SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) != ABool(true)
  ensures o.required <==> o.isHpml && o.lien == U("first") && o.categorical == NoText && (o.override || (!(o.small.status == U("satisfied")) && !(o.ins.status == U("satisfied"))))
  ensures o.exemption == (if o.categorical.AText? then AText(U("categorical_") + o.categorical.t) else if o.isHpml && o.lien == U("first") && !o.required then AText(if o.small.status == U("satisfied") then U("rural_or_underserved_small_creditor") else U("insured_depository_or_credit_union_small_originator")) else NoText)
  ensures o.exBasis == (if o.categorical.AText? then AText(S_CAT_PRE() + seq(|o.categorical.t|, i requires 0 <= i < |o.categorical.t| => if o.categorical.t[i] == '_' as int then ' ' as int else o.categorical.t[i]) + S_CAT_POST()) else if o.exemption.AText? then AText(if o.small.status == U("satisfied") then S_BASIS1() else S_BASIS2()) else NoText)
  ensures o.taxes == o.required && o.insurance == (o.required && SF(pp, U("property_in_common_interest_community_with_master_policy")) != Some(JBool(true)))
  ensures o.limited == (if o.required && SF(pp, U("property_in_common_interest_community_with_master_policy")) == Some(JBool(true)) then AText(U("common_interest_community_master_policy")) else NoText) && o.limBasis == (if o.limited.AText? then AText(S_LIM_BASIS()) else NoText)
  ensures o.notes == (if |o.retired| > 0 then [S_RET_PRE() + SJoin(o.retired, U(", ")) + S_RET_POST()] else []) + (if o.small.status == U("incomplete") then [S_SMALL_PRE() + SJoin((if o.small.a == NoBool then [U("area test (A)")] else []) + (if o.small.b == NoBool then [U("transferred first-lien transaction count (B)")] else []) + (if o.small.c == NoBool then [U("total assets against the indexed limit (C)")] else []) + (if o.small.d == NoBool then [U("no other escrow accounts maintained (D)")] else []), U("; ")) + S_SMALL_POST()] else []) + (if o.ins.status == U("incomplete") then [S_INS_NOTE()] else []) + (if o.override then [if SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) == NoBool then S_OV_NULL() else S_OV_FALSE()] else [])
  ensures o.manual <==> |o.retired| > 0 || o.small.status == U("incomplete") || o.ins.status == U("incomplete") || (o.override && SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) == NoBool)
  ensures o.flags == (if o.isHpml then [U("HPML_LOAN")] else []) + (if o.required then [U("HPML_ESCROW_REQUIRED")] else []) + (if o.exemption.AText? then [U("HPML_ESCROW_EXEMPTION_APPLIES")] else []) + (if o.limited.AText? then [U("HPML_ESCROW_INSURANCE_PREMIUMS_EXEMPT_TAXES_STILL_REQUIRED")] else []) + (if o.override then [U("HPML_ESCROW_FORWARD_COMMITMENT_OVERRIDE")] else []) + (if o.isHpml && o.lien == U("subordinate") then [U("HPML_SUBORDINATE_NO_ESCROW")] else []) + (if o.small.status == U("incomplete") || o.ins.status == U("incomplete") then [U("HPML_ESCROW_EXEMPTION_INPUTS_INCOMPLETE")] else []) + (if |o.retired| > 0 then [U("HPML_RETIRED_INPUT_KEY_PRESENT")] else []) + (if o.manual then [U("HPML_MANUAL_REVIEW_REQUIRED")] else [])
  ensures o.cfrom == U("2010-04-01") && o.cbefore == U("2021-06-17") && o.distressed && o.icv == U("HPML-ESCROW-INPUTS-2") && o.tver == U("HPML-ESCROW-2026-08-19") && o.consumes == S_CONSUMES() && o.note == S_NOTE()
{
  Facts0(pp);
  Facts1(pp);
  Facts2(pp);
  Facts3(pp);
  Facts4(pp);
  Facts5(pp);
  Facts6(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.lien == (if SF(pp, U("lien_type")) == Some(JStr(U("subordinate"))) then U("subordinate") else U("first")) && o.jumbo == STruthy(SF(pp, U("is_jumbo")));
  assert o.year == (SSafe(SF(pp, U("year")), 2026.0) + 0.5).Floor;
  assert o.thr == (if o.lien == U("subordinate") then 3.5 else if o.jumbo then 2.5 else 1.5) && o.thrBasis == (if o.lien == U("subordinate") then U("subordinate_lien_3.5pp") else if o.jumbo then U("first_lien_jumbo_2.5pp") else U("first_lien_standard_1.5pp"));
  assert var y := SSafe(SF(pp, U("apr_pct")), 0.0) * 10000.0; (y >= SBIG ==> o.apr == PInf) && (y <= -SBIG ==> o.apr == NInf) && (-SBIG < y < SBIG ==> o.apr.Fin? && SIsInt(o.apr.r * 10000.0) && o.apr.r * 10000.0 - y <= 0.5 && y - o.apr.r * 10000.0 < 0.5);
  assert var y := SSafe(SF(pp, U("apor_pct")), 0.0) * 10000.0; (y >= SBIG ==> o.apor == PInf) && (y <= -SBIG ==> o.apor == NInf) && (-SBIG < y < SBIG ==> o.apor.Fin? && SIsInt(o.apor.r * 10000.0) && o.apor.r * 10000.0 - y <= 0.5 && y - o.apor.r * 10000.0 < 0.5);
  assert var d := SSafe(SF(pp, U("apr_pct")), 0.0) - SSafe(SF(pp, U("apor_pct")), 0.0); var y := d * 10000.0; (d >= SBIG || d <= -SBIG ==> o.spread == Fin(0.0)) && (-SBIG < d < SBIG ==> (y >= SBIG ==> o.spread == PInf) && (y <= -SBIG ==> o.spread == NInf) && (-SBIG < y < SBIG ==> o.spread.Fin? && SIsInt(o.spread.r * 10000.0) && o.spread.r * 10000.0 - y <= 0.5 && y - o.spread.r * 10000.0 < 0.5));
  assert o.isHpml <==> o.spread == PInf || (o.spread.Fin? && o.spread.r >= o.thr - 0.00001);
  assert o.grace == (if SIso(SF(pp, U("application_received_date"))).AText? then o.year < 1000000000000000000000 && SLess(SIso(SF(pp, U("application_received_date"))).t, SDec(o.year) + U("-04-01")) else SB(SF(pp, U("application_received_before_april_1"))) == ABool(true)) && o.graceSrc == (if SIso(SF(pp, U("application_received_date"))).AText? then U("derived_from_application_received_date") else if SB(SF(pp, U("application_received_before_april_1"))).ABool? then U("caller_declared_boolean") else U("not_claimed"));
  assert o.needText <==> SIso(SF(pp, U("application_received_date"))).AText? && o.year >= 1000000000000000000000;
  assert o.years == (if o.grace then [o.year - 1, o.year - 2] else [o.year - 1]);
  assert o.retired == SKeep(pp, [U("creditor_assets_under_2b"), U("loan_count_under_500"), U("is_rural_or_underserved"), U("property_is_condo_master_policy")]);
  assert var raw := SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit")); o.small.lim == (if SParam(raw).AReal? then Limit(SParam(raw), U("caller_versioned_parameter"), SProv(raw)) else if o.year == 2026 then Limit(AReal(2785000000.0), U("dated_table_2026"), NoProv) else Limit(NoReal, U("unresolved"), NoProv));
  assert var raw := SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit")); o.ins.lim == (if SParam(raw).AReal? then Limit(SParam(raw), U("caller_versioned_parameter"), SProv(raw)) else if o.year == 2026 then Limit(AReal(12485000000.0), U("dated_table_2026"), NoProv) else Limit(NoReal, U("unresolved"), NoProv));
  assert (o.small.status == U("not_claimed")) <==> !(o.isHpml && o.lien == U("first") && ((SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).AReal? || SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).AReal? || SN(SF(pp, U("creditor_and_affiliate_total_assets"))).AReal? || SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).AReal?) || ((SB(SF(pp, U("rural_or_underserved_preceding_year"))).ABool? || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))).ABool? || SB(SF(pp, U("maintains_escrow_for_serviced_loans"))).ABool? || SB(SF(pp, U("serviced_escrows_within_carve_outs"))).ABool?) && SB(SF(pp, U("creditor_is_insured_depository_or_credit_union"))) != ABool(true))));
  assert o.small.status != U("not_claimed") ==> o.small.status == (if ABool(false) in [o.small.a, o.small.b, o.small.c, o.small.d] then U("not_satisfied") else if NoBool in [o.small.a, o.small.b, o.small.c, o.small.d] then U("incomplete") else U("satisfied"));
  assert o.small.a == (if o.small.status == U("not_claimed") then NoBool else (if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == ABool(true) || (o.grace && SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == ABool(true)) then ABool(true) else if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == NoBool && (!o.grace || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == NoBool) then NoBool else ABool(false)));
  assert o.small.b == (if o.small.status == U("not_claimed") then NoBool else (if (SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).AReal? && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))).r <= 2000.0) || (o.grace && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).AReal? && SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))).r <= 2000.0) then ABool(true) else if SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count"))) == NoReal && (!o.grace || SN(SF(pp, U("first_lien_covered_txns_sold_or_transferred_count_next_to_last_year"))) == NoReal) then NoBool else ABool(false)));
  assert var lp := (if SParam(SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit_next_to_last_year"))).AReal? then SParam(SF(SF(pp, U("threshold_parameters")), U("small_originator_asset_limit_next_to_last_year"))) else if o.year - 1 == 2026 then AReal(2785000000.0) else NoReal); var q := SN(SF(pp, U("creditor_and_affiliate_total_assets"))).AReal? && o.small.lim.value.AReal?; var g := o.grace && SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).AReal? && lp.AReal?; o.small.c == (if o.small.status == U("not_claimed") then NoBool else (if (q && SN(SF(pp, U("creditor_and_affiliate_total_assets"))).r < o.small.lim.value.r) || (g && SN(SF(pp, U("creditor_and_affiliate_total_assets_next_to_last_year"))).r < lp.r) then ABool(true) else if !q && !g then NoBool else ABool(false)));
  assert o.small.d == (if o.small.status == U("not_claimed") then NoBool else (if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == NoBool then NoBool else if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == ABool(false) then ABool(true) else if SB(SF(pp, U("serviced_escrows_within_carve_outs"))) != ABool(true) then ABool(false) else if SB(SF(pp, U("carve_out_pre_june_2021_first_lien_hpml_escrows"))) != ABool(true) && SB(SF(pp, U("carve_out_distressed_consumer_accommodation_escrows"))) != ABool(true) then NoBool else ABool(true)));
  assert (o.ins.status == U("not_claimed")) <==> !(o.isHpml && o.lien == U("first") && SB(SF(pp, U("creditor_is_insured_depository_or_credit_union"))) == ABool(true));
  assert o.ins.status != U("not_claimed") ==> o.ins.status == (if ABool(false) in [o.ins.a, o.ins.b, o.ins.c] then U("not_satisfied") else if NoBool in [o.ins.a, o.ins.b, o.ins.c] then U("incomplete") else U("satisfied"));
  assert var lp := (if SParam(SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit_next_to_last_year"))).AReal? then SParam(SF(SF(pp, U("threshold_parameters")), U("insured_institution_asset_limit_next_to_last_year"))) else if o.year - 1 == 2026 then AReal(12485000000.0) else NoReal); var q := SN(SF(pp, U("insured_institution_total_assets"))).AReal? && o.ins.lim.value.AReal?; var g := o.grace && SN(SF(pp, U("insured_institution_total_assets_next_to_last_year"))).AReal? && lp.AReal?; o.ins.a == (if o.ins.status == U("not_claimed") then NoBool else (if (q && SN(SF(pp, U("insured_institution_total_assets"))).r <= o.ins.lim.value.r) || (g && SN(SF(pp, U("insured_institution_total_assets_next_to_last_year"))).r <= lp.r) then ABool(true) else if !q && !g then NoBool else ABool(false)));
  assert o.ins.b == (if o.ins.status == U("not_claimed") then NoBool else (if (SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))).AReal? && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))).r <= 1000.0) || (o.grace && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))).AReal? && SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))).r <= 1000.0) then ABool(true) else if SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count"))) == NoReal && (!o.grace || SN(SF(pp, U("first_lien_principal_dwelling_covered_txns_count_next_to_last_year"))) == NoReal) then NoBool else ABool(false)));
  assert var la := (if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == ABool(true) || (o.grace && SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == ABool(true)) then ABool(true) else if SB(SF(pp, U("rural_or_underserved_preceding_year"))) == NoBool && (!o.grace || SB(SF(pp, U("rural_or_underserved_next_to_last_year"))) == NoBool) then NoBool else ABool(false)); var ld := (if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == NoBool then NoBool else if SB(SF(pp, U("maintains_escrow_for_serviced_loans"))) == ABool(false) then ABool(true) else if SB(SF(pp, U("serviced_escrows_within_carve_outs"))) != ABool(true) then ABool(false) else if SB(SF(pp, U("carve_out_pre_june_2021_first_lien_hpml_escrows"))) != ABool(true) && SB(SF(pp, U("carve_out_distressed_consumer_accommodation_escrows"))) != ABool(true) then NoBool else ABool(true)); o.ins.c == (if o.ins.status == U("not_claimed") || la == NoBool || ld == NoBool then NoBool else ABool(la == ABool(true) && ld == ABool(true)));
  assert o.small.txnLimit == 2000 && o.ins.txnLimit == 1000;
  assert o.categorical == (if o.isHpml && o.lien == U("first") then (if SF(pp, U("secured_by_cooperative_shares")) == Some(JBool(true)) then AText(U("cooperative_shares")) else if SF(pp, U("finances_initial_construction_of_dwelling")) == Some(JBool(true)) then AText(U("initial_construction")) else if SF(pp, U("is_bridge_loan_twelve_months_or_less")) == Some(JBool(true)) then AText(U("bridge_loan_twelve_months_or_less")) else if SF(pp, U("is_reverse_mortgage")) == Some(JBool(true)) then AText(U("reverse_mortgage")) else if SF(pp, U("is_pace_transaction")) == Some(JBool(true)) then AText(U("pace_transaction")) else NoText) else NoText);
  assert o.override <==> o.isHpml && o.lien == U("first") && o.categorical == NoText && (o.small.status == U("satisfied") || o.ins.status == U("satisfied")) && SB(SF(pp, U("subject_to_commitment_to_be_acquired"))) == ABool(true) && SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) != ABool(true);
  assert o.required <==> o.isHpml && o.lien == U("first") && o.categorical == NoText && (o.override || (!(o.small.status == U("satisfied")) && !(o.ins.status == U("satisfied"))));
  assert o.exemption == (if o.categorical.AText? then AText(U("categorical_") + o.categorical.t) else if o.isHpml && o.lien == U("first") && !o.required then AText(if o.small.status == U("satisfied") then U("rural_or_underserved_small_creditor") else U("insured_depository_or_credit_union_small_originator")) else NoText);
  assert o.exBasis == (if o.categorical.AText? then AText(S_CAT_PRE() + seq(|o.categorical.t|, i requires 0 <= i < |o.categorical.t| => if o.categorical.t[i] == '_' as int then ' ' as int else o.categorical.t[i]) + S_CAT_POST()) else if o.exemption.AText? then AText(if o.small.status == U("satisfied") then S_BASIS1() else S_BASIS2()) else NoText);
  assert o.taxes == o.required && o.insurance == (o.required && SF(pp, U("property_in_common_interest_community_with_master_policy")) != Some(JBool(true)));
  assert o.limited == (if o.required && SF(pp, U("property_in_common_interest_community_with_master_policy")) == Some(JBool(true)) then AText(U("common_interest_community_master_policy")) else NoText) && o.limBasis == (if o.limited.AText? then AText(S_LIM_BASIS()) else NoText);
  assert o.notes == (if |o.retired| > 0 then [S_RET_PRE() + SJoin(o.retired, U(", ")) + S_RET_POST()] else []) + (if o.small.status == U("incomplete") then [S_SMALL_PRE() + SJoin((if o.small.a == NoBool then [U("area test (A)")] else []) + (if o.small.b == NoBool then [U("transferred first-lien transaction count (B)")] else []) + (if o.small.c == NoBool then [U("total assets against the indexed limit (C)")] else []) + (if o.small.d == NoBool then [U("no other escrow accounts maintained (D)")] else []), U("; ")) + S_SMALL_POST()] else []) + (if o.ins.status == U("incomplete") then [S_INS_NOTE()] else []) + (if o.override then [if SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) == NoBool then S_OV_NULL() else S_OV_FALSE()] else []);
  assert o.manual <==> |o.retired| > 0 || o.small.status == U("incomplete") || o.ins.status == U("incomplete") || (o.override && SB(SF(pp, U("acquiring_person_satisfies_exemption_conditions"))) == NoBool);
  assert o.flags == (if o.isHpml then [U("HPML_LOAN")] else []) + (if o.required then [U("HPML_ESCROW_REQUIRED")] else []) + (if o.exemption.AText? then [U("HPML_ESCROW_EXEMPTION_APPLIES")] else []) + (if o.limited.AText? then [U("HPML_ESCROW_INSURANCE_PREMIUMS_EXEMPT_TAXES_STILL_REQUIRED")] else []) + (if o.override then [U("HPML_ESCROW_FORWARD_COMMITMENT_OVERRIDE")] else []) + (if o.isHpml && o.lien == U("subordinate") then [U("HPML_SUBORDINATE_NO_ESCROW")] else []) + (if o.small.status == U("incomplete") || o.ins.status == U("incomplete") then [U("HPML_ESCROW_EXEMPTION_INPUTS_INCOMPLETE")] else []) + (if |o.retired| > 0 then [U("HPML_RETIRED_INPUT_KEY_PRESENT")] else []) + (if o.manual then [U("HPML_MANUAL_REVIEW_REQUIRED")] else []);
  assert o.cfrom == U("2010-04-01") && o.cbefore == U("2021-06-17") && o.distressed && o.icv == U("HPML-ESCROW-INPUTS-2") && o.tver == U("HPML-ESCROW-2026-08-19") && o.consumes == S_CONSUMES() && o.note == S_NOTE();
}

// ---- Witness lemmas ----

// An empty input: APR and APOR read as 0, so the spread of 0 is below the 1.5 standard threshold; no escrow question arises.
lemma WitnessEmpty() {
  var pp := Some(JObj([]));
  var o := Compute(pp);
  Facts0(pp); Facts3(pp); Facts4(pp); Facts5(pp);
  FieldEqAll();
  assert SF(pp, U("apr_pct")) == None && SF(pp, U("apor_pct")) == None && SF(pp, U("lien_type")) == None;
  assert o.spread == Fin(0.0) by { R4Prop(0.0); }
  assert o.thr == 1.5 && !o.isHpml && !o.required;
  assert o.small.status == U("not_claimed") && o.ins.status == U("not_claimed") && o.categorical == NoText;
}
// The spread 1.49995 rounds half up to 1.5, which meets the standard threshold (1.5 less 0.00001).
lemma WitnessHalfUp() {
  assert R4(1.49995) == Fin(1.5) by { reveal R4(); assert 1.49995 * 10000.0 + 0.5 == 15000.0; }
  assert R4(1.49994) == Fin(1.4999) by { reveal R4(); assert 1.49994 * 10000.0 + 0.5 == 14999.9; }
  assert 1.5 >= 1.5 - 0.00001 && !(1.4999 >= 1.5 - 0.00001);
}
// The look-back grace compares the application date with the year's April 1 as text.
lemma WitnessGrace() {
  assert IntText(2026) == U("2026") by { assert Digits(2026) == Digits(202) + [54] && Digits(202) == Digits(20) + [50] && Digits(20) == Digits(2) + [48]; }
  assert IntText(-5) == U("-5");
  assert Less([51], [52]) && !Less([52], [52]) && !Less([53], [52]) && Less([], [45]) && !Less([48], [45]);
  assert Less([50, 51], [50, 52]) by { assert [50, 51][1..] == [51] && [50, 52][1..] == [52]; }
  assert Iso(Some(JStr(U("2026-13-15")))) == NoText && Iso(Some(JStr(U("2026/02/15")))) == NoText;
}
// Leg (D): no other escrows meets it; other escrows outside the carve-outs fail it; inside them with none named is unanswered.
lemma WitnessLegD() {
  assert LegD(ABool(false), NoBool, NoBool, NoBool) == ABool(true);
  assert LegD(ABool(true), ABool(false), ABool(true), ABool(true)) == ABool(false);
  assert LegD(ABool(true), ABool(true), ABool(false), NoBool) == NoBool;
  assert LegD(ABool(true), ABool(true), NoBool, ABool(true)) == ABool(true);
  assert Status(true, [ABool(true), NoBool, ABool(false), ABool(true)]) == U("not_satisfied");
  assert Status(true, [ABool(true), NoBool, ABool(true)]) == U("incomplete");
  assert Spaced(U("cooperative_shares")) == U("cooperative shares");
}



// ---- Specification helpers (separate from the model's functions) ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
// A member of a JSON value, which has none when the value is not an object.
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
function SB(x: Opt): MBool { match x case Some(JBool(b)) => ABool(b) case _ => NoBool }
function SN(x: Opt): MReal { match x case Some(JNum(r)) => AReal(r) case _ => NoReal }
function ST(x: Opt): MText { match x case Some(JStr(s)) => AText(s) case _ => NoText }
const SBIG: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
// The finite Number() of a member below 2^1024 - 2^970 in size, else the default.
function SSafe(x: Opt, def: real): real { if x.Some? && ToNumber(x.v).Fin? && -SBIG < ToNumber(x.v).r < SBIG then ToNumber(x.v).r else def }
predicate STruthy(x: Opt) { match x case None => false case Some(JNull) => false case Some(JBool(b)) => b case Some(JNum(r)) => r != 0.0 case Some(JStr(s)) => s != [] case _ => true }
function SIso(x: Opt): MText {
  match x
  case Some(JStr(s)) => if |s| == 10 && s[4] == '-' as int && s[7] == '-' as int && (forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> '0' as int <= s[i] <= '9' as int)
      && 1 <= (s[5] - '0' as int) * 10 + (s[6] - '0' as int) <= 12 && 1 <= (s[8] - '0' as int) * 10 + (s[9] - '0' as int) <= 31 then AText(s) else NoText
  case _ => NoText
}
opaque function SDigits(n: nat): seq<int> decreases n { if n >= 10 then SDigits(n / 10) + [n % 10 + '0' as int] else [n + '0' as int] }
function SDec(n: int): seq<int> { if n >= 0 then SDigits(n) else ['-' as int] + SDigits(-n) }
opaque function SLess(a: seq<int>, b: seq<int>): bool decreases |a| {
  if a == [] then b != [] else if b == [] then false else a[0] < b[0] || (a[0] == b[0] && SLess(a[1..], b[1..]))
}
opaque function SKeep(pp: Opt, ks: seq<seq<int>>): seq<seq<int>> decreases |ks| {
  if ks == [] then [] else (if SF(pp, ks[0]) != None then [ks[0]] else []) + SKeep(pp, ks[1..])
}
opaque function SJoin(xs: seq<seq<int>>, sep: seq<int>): seq<int> decreases |xs| {
  if xs == [] then [] else if |xs| == 1 then xs[0] else xs[0] + sep + SJoin(xs[1..], sep)
}
// A versioned threshold parameter: a bare number, or an object whose value is a number (with its four text members).
function SParam(raw: Opt): MReal { match raw case Some(JNum(r)) => AReal(r) case Some(JObj(_)) => SN(SF(raw, U("value"))) case _ => NoReal }
function SProv(raw: Opt): MProv {
  match raw
  case Some(JObj(_)) => if SN(SF(raw, U("value"))).AReal? then AProv(Prov(ST(SF(raw, U("effective_from"))), ST(SF(raw, U("effective_to"))), ST(SF(raw, U("source"))), ST(SF(raw, U("source_digest"))))) else NoProv
  case _ => NoProv
}

opaque function S_RET_PRE(): seq<int> { U("Retired input key(s) present and IGNORED: ") }
opaque function S_RET_POST(): seq<int> { U(". Each encoded a superseded figure, a wrong counting unit, or a carve-out that is narrower than the rule. Re-send under the current input names before relying on this result.") }
opaque function S_SMALL_PRE(): seq<int> { U("Small-originator exemption NOT granted: ") }
opaque function S_SMALL_POST(): seq<int> { U(" could not be evaluated from the inputs supplied. All four legs are required and an unevaluable leg denies the exemption.") }
opaque function S_INS_NOTE(): seq<int> { U("Insured-institution exemption NOT granted: one or more of its three legs could not be evaluated from the inputs supplied. An unevaluable leg denies the exemption.") }
opaque function S_OV_NULL(): seq<int> { U("Forward-commitment override applied on an UNANSWERED acquirer test: the loan is subject at consummation to a commitment to be acquired, and it was not stated whether the acquiring person itself satisfies an exemption path. The override is applied because an unevidenced acquirer cannot lift a requirement.") }
opaque function S_OV_FALSE(): seq<int> { U("Forward-commitment override applied: the creditor satisfies an exemption path, but the loan is subject at consummation to a commitment to be acquired by a person who does not, so the escrow account is required notwithstanding that path.") }
opaque function S_CAT_PRE(): seq<int> { U("Categorical carve-out: the transaction is outside the escrow requirement entirely (") }
opaque function S_CAT_POST(): seq<int> { U("). No creditor-size test is reached.") }
opaque function S_LIM_BASIS(): seq<int> { U("LIMITED exemption only: where the governing association maintains a master policy insuring all dwellings, insurance premiums need not be included in the escrow account. The escrow account itself is still required, and property taxes must still be escrowed.") }
opaque function S_CONSUMES(): seq<int> { U("art-220 (lookup_reg_z_thresholds) supplies the higher-priced spread table. The spread tiers are structural statutory percentages and are not indexed; the two asset limits ARE indexed annually and are carried as dated table entries here.") }
opaque function S_NOTE(): seq<int> { U("The escrow requirement reaches first-lien higher-priced transactions only; subordinate liens are never in scope. escrow_required is the account; escrow_property_taxes_required and escrow_insurance_premiums_required are its two components, and the common-interest-community master-policy exemption removes the insurance component ALONE. APOR must be supplied by the caller from the FFIEC weekly table. For the high-cost trigger test use art-234 (test_hoepa_high_cost), not this node.") }
opaque function S_BASIS1(): seq<int> { U("Four-leg small-originator exemption satisfied: area test met; no more than 2000 first-lien covered transactions sold, assigned or otherwise transferred by the creditor and its affiliates in a qualifying look-back year; total assets of creditor and affiliates below the indexed limit; and no other escrow accounts maintained outside the two carve-outs.") }
opaque function S_BASIS2(): seq<int> { U("Insured depository institution or insured credit union exemption satisfied: institution assets at or below the indexed limit; no more than 1000 first-lien principal-dwelling covered transactions extended by the creditor and its affiliates, portfolio-retained loans included; and the area and no-other-escrows legs both met.") }
