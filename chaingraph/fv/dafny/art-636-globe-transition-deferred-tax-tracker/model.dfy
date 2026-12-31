// Model of compute() of the GloBE transition deferred-tax tracker, in exact arithmetic.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MT = NoT | AT(t: seq<int>)
datatype MI = NoI | AI(n: int)
// A number as the tool can show it: a finite value or an infinity after overflow.
datatype X = Fin(r: real) | PInf | NInf
datatype MN = NoN | AN(x: X)
datatype Acc = AF(r: real) | APos | ANeg | ANaN
datatype Ctx = Ctx(minRate: real, cut: int, tk: MI, en: seq<seq<int>>)
datatype Rec = Rec(idx: int, atype: MT, adate: MT, carrying: MN, basis: MN, bsrc: MT, rrate: MN, drate: MN, cap: MN, rate: MN, td: MN, recast: MN, capped: bool, uplifted: bool, excluded: bool, xreason: MT, manual: bool, reasons: seq<seq<int>>, err: MT)
datatype Step = Step(step: seq<int>, expr: seq<int>, prec: int, mode: seq<int>, oracle: seq<int>)
datatype Out = Out(cv: MT, minRate: MN, cutoff: MT, tys: MT, rules: seq<seq<int>>, canon: seq<int>, hasItems: bool, items: seq<Rec>, count: int, nExcl: int, nCap: int, nUpl: int, nErr: int, nMan: int, total: MN, complete: bool, errCode: MT, note: seq<int>, steps: seq<Step>)

opaque function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// Smallest magnitude that IEEE double arithmetic rounds to an infinity (2^1024 - 2^970).
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const MAXITEMS: int := 500

// Product and quotient of exact numbers, kept as named steps.
opaque function Mul(a: real, b: real): real { a * b }
opaque function Div(a: real, b: real): real requires b != 0.0 { a / b }
function Abs(x: real): real { if x < 0.0 then -x else x }
function P10(p: nat): real ensures P10(p) >= 1.0 { if p == 0 then 1.0 else 10.0 * P10(p - 1) }
opaque function Ov(q: real): X { if Abs(q) >= OVF then (if q > 0.0 then PInf else NInf) else Fin(q) }
// Math.round of a scaled value, ties away from zero for both signs.
function RAway(s: real): int { if s < 0.0 then -((-s + 0.5).Floor) else (s + 0.5).Floor }
opaque function RoundAt(x: real, p: nat): X {
  var s := x * P10(p);
  if Abs(s) >= OVF then (if s > 0.0 then PInf else NInf) else Fin(RAway(s) as real / P10(p))
}
function RoundX(x: X, p: nat): X { if x.Fin? then RoundAt(x.r, p) else Fin(0.0) }
function AddAcc(a: Acc, x: X): Acc {
  match a
  case AF(r) => (match x case Fin(y) => (if Abs(r + y) >= OVF then (if r + y > 0.0 then APos else ANeg) else AF(r + y)) case PInf => APos case NInf => ANeg)
  case APos => if x.NInf? then ANaN else APos
  case ANeg => if x.PInf? then ANaN else ANeg
  case ANaN => ANaN
}

function Mem(o: seq<(seq<int>, J)>, k: seq<int>): Opt { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Mem(o[1..], k) }
function Get(it: J, k: string): Opt { if it.JObj? then Mem(it.o, U(k)) else None }
function Base(pp: Opt): J { if pp.Some? && pp.v.JObj? then pp.v else JObj([]) }
function ObjOf(v: J): J { if v.JObj? then v else JObj([]) }
predicate IsT(o: Opt) { o == Some(JBool(true)) }
predicate IsB(o: Opt) { o.Some? && o.v.JBool? }
predicate IsN(o: Opt) { o.Some? && o.v.JNum? }
function NumEcho(o: Opt): MN { if IsN(o) then AN(Fin(o.v.r)) else NoN }
function StrEcho(o: Opt): MT { if o.Some? && o.v.JStr? then AT(o.v.s) else NoT }

predicate Dig(c: int) { 48 <= c <= 57 }
function D2(s: seq<int>, i: nat): int requires i + 1 < |s| { (s[i] - 48) * 10 + (s[i + 1] - 48) }
function DIM(y: int, m: int): int { if m == 2 then (if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31 }
function DateKey(o: Opt): MI {
  if !(o.Some? && o.v.JStr? && |o.v.s| == 10) then NoI
  else
    var s := o.v.s;
    if s[4] != 45 || s[7] != 45 || !(Dig(s[0]) && Dig(s[1]) && Dig(s[2]) && Dig(s[3]) && Dig(s[5]) && Dig(s[6]) && Dig(s[8]) && Dig(s[9])) then NoI
    else
      var y := D2(s, 0) * 100 + D2(s, 2);
      var m := D2(s, 5);
      var d := D2(s, 8);
      if m < 1 || m > 12 || d < 1 || d > DIM(y, m) then NoI else AI(y * 10000 + m * 100 + d)
}

function Codes(): seq<seq<int>> { [U("EXCL_NOT_REFLECTABLE_UNDER_AFAS"), U("EXCL_CH3_ITEM_POST_CUTOFF"), U("EXCL_GOVERNMENTAL_ARRANGEMENT_POST_CUTOFF"), U("EXCL_RETROACTIVE_ELECTION_POST_CUTOFF"), U("EXCL_NEW_CIT_BASIS_STEP_UP_POST_CUTOFF")] }
function Types(): seq<seq<int>> { [U("deferred_tax_asset"), U("deferred_tax_asset_from_globe_loss"), U("deferred_tax_liability")] }
function CharKeys(): seq<(string, seq<int>)> { [("arises_from_chapter3_excluded_item", U("characterization absent: arises_from_chapter3_excluded_item")), ("arises_from_governmental_arrangement", U("characterization absent: arises_from_governmental_arrangement")), ("arises_from_retroactive_election", U("characterization absent: arises_from_retroactive_election")), ("arises_from_new_cit_basis_step_up", U("characterization absent: arises_from_new_cit_basis_step_up")), ("reflectable_under_authorised_accounting_standard", U("characterization absent: reflectable_under_authorised_accounting_standard"))] }
function CanonText(): seq<int> { U("arising_date asc, attribute_type asc, carrying_amount asc, input_index asc") }
function OkNote(): seq<int> { U("Recomputes the Article 9.1 transition recast from caller-declared attributes and versioned policy parameters. Characterization and any GloBE-Loss demonstration stay with the filer. Grace Period treatment under Commentary 8.8-8.12 is a separate determination this node does not make.") }
function Steps(): seq<Step> {
  var o := U("declared \U{2014} clause silent");
  [Step(U("cap_rate_selection"), U("min(minimum_rate, domestic_tax_rate)"), 10, U("half_up"), o),
   Step(U("temporary_difference_derivation"), U("basis_amount / recorded_at_rate"), 2, U("half_up"), o),
   Step(U("per_item_recast"), U("temporary_difference * rate_applied"), 2, U("half_up"), o),
   Step(U("jurisdictional_roll_forward_sum"), U("canonical-order sum of the reported per-item recasts"), 2, U("half_up"), o)]
}

// ---- the model's per-item evaluation, in the kernel's order ----
function Absent(it: J, ks: seq<(string, seq<int>)>): seq<seq<int>> {
  if |ks| == 0 then [] else (if IsB(Get(it, ks[0].0)) then [] else [ks[0].1]) + Absent(it, ks[1..])
}
function LimbHolds(i: nat, it: J, ctx: Ctx, dta: bool, post: bool, cit: MI): bool {
  if i == 0 then Get(it, "reflectable_under_authorised_accounting_standard") == Some(JBool(false))
  else if i == 1 then dta && IsT(Get(it, "arises_from_chapter3_excluded_item")) && post
  else if i == 2 then dta && IsT(Get(it, "arises_from_governmental_arrangement")) && post
  else if i == 3 then dta && IsT(Get(it, "arises_from_retroactive_election")) && post
  else IsT(Get(it, "arises_from_new_cit_basis_step_up")) && cit.AI? && ctx.tk.AI? && cit.n > ctx.cut && cit.n < ctx.tk.n
}
function FirstLimb(i: nat, it: J, ctx: Ctx, dta: bool, post: bool, cit: MI): MT decreases 5 - i {
  if i >= 5 then NoT
  else if Codes()[i] in ctx.en && LimbHolds(i, it, ctx, dta, post, cit) then AT(Codes()[i])
  else FirstLimb(i + 1, it, ctx, dta, post, cit)
}
function Blank(i: int): Rec { Rec(i, NoT, NoT, NoN, NoN, NoT, NoN, NoN, NoN, NoN, NoN, NoN, false, false, false, NoT, false, [], NoT) }
function Fail(r: Rec, code: string, why: string): Rec { r.(err := AT(U(code)), manual := true, reasons := r.reasons + [U(why)]) }

// Up to and including the exclusion test.
opaque function Front(it: J, i: int, ctx: Ctx): Rec {
  var r0 := Blank(i).(adate := StrEcho(Get(it, "arising_date")), carrying := NumEcho(Get(it, "carrying_amount")), rrate := NumEcho(Get(it, "recorded_at_rate")), drate := NumEcho(Get(it, "domestic_tax_rate")));
  var at := Get(it, "attribute_type");
  if !(at.Some? && at.v.JStr? && at.v.s in Types()) then Fail(r0, "ERR_UNKNOWN_ATTRIBUTE_TYPE", "attribute_type is not one of the three declared values")
  else
    var r1 := r0.(atype := AT(at.v.s));
    var ak := DateKey(Get(it, "arising_date"));
    if ak.NoI? then Fail(r1, "ERR_ARISING_DATE_INVALID", "arising_date is not a YYYY-MM-DD calendar date")
    else
      var post := ak.n > ctx.cut;
      var dta := at.v.s == U("deferred_tax_asset") || at.v.s == U("deferred_tax_asset_from_globe_loss");
      var cit := DateKey(Get(it, "cit_enactment_date"));
      var citOn := IsT(Get(it, "arises_from_new_cit_basis_step_up")) && U("EXCL_NEW_CIT_BASIS_STEP_UP_POST_CUTOFF") in ctx.en;
      var rs := Absent(it, CharKeys()) + (if citOn && cit.NoI? then [U("NEW_CIT_ENACTMENT_DATE_MISSING_OR_INVALID")] else []) + (if citOn && ctx.tk.NoI? then [U("NEW_CIT_BASIS_TRANSITION_YEAR_START_MISSING")] else []);
      var xr := FirstLimb(0, it, ctx, dta, post, cit);
      var rs2 := rs + (if IsT(Get(it, "arises_under_newly_enacted_cit")) then [U("NEWLY_ENACTED_CIT_FIVE_YEAR_TEST_NOT_APPLIED")] else []);
      r1.(xreason := xr, reasons := rs2, manual := |rs2| > 0)
}
// After the exclusion test: basis, rates, temporary difference and recast.
opaque function Back(it: J, ctx: Ctx, r2: Rec): Rec {
  var ak := DateKey(Get(it, "arising_date"));
  var akn := if ak.AI? then ak.n else 0;
  var post := akn > ctx.cut;
  if !IsN(Get(it, "carrying_amount")) then Fail(r2, "ERR_CARRYING_AMOUNT_MISSING", "carrying_amount is not a finite number")
  else
    var val := IsT(Get(it, "valuation_adjustment_reflected"));
    var gross := Get(it, "carrying_amount_gross_of_valuation_adjustment");
    if val && !IsN(gross) then Fail(r2, "ERR_GROSS_CARRYING_AMOUNT_MISSING", "valuation adjustment declared reflected but no gross carrying amount supplied")
    else
      var b1 := if val then gross.v.r else Get(it, "carrying_amount").v.r;
      var s1 := if val then U("gross_of_valuation_adjustment") else U("reported_carrying_amount");
      var intra := Get(it, "arises_from_intra_group_transfer");
      var disp := Get(it, "disposing_entity_carrying_value");
      if IsT(intra) && ctx.tk.NoI? then Fail(r2, "ERR_TRANSITION_YEAR_START_MISSING", "intra-group transfer window needs transition_year_start_date")
      else if IsT(intra) && post && akn < ctx.tk.n && !IsN(disp) then Fail(r2, "ERR_INTRA_GROUP_BASIS_MISSING", "intra-group transfer rule applies but disposing_entity_carrying_value was not supplied")
      else
        var win := IsT(intra) && post && akn < ctx.tk.n;
        var basis := if win then disp.v.r else b1;
        var src := if win then U("disposing_entity_carrying_value") else s1;
        var rs3 := r2.reasons + (if !IsT(intra) && !IsB(intra) then [U("characterization absent: arises_from_intra_group_transfer")] else []);
        var r3 := r2.(basis := AN(Fin(basis)), bsrc := AT(src), reasons := rs3, manual := |rs3| > 0);
        var rr := Get(it, "recorded_at_rate");
        var dr := Get(it, "domestic_tax_rate");
        if !(IsN(rr) && rr.v.r > 0.0) then Fail(r3, "ERR_RECORDED_RATE_NOT_POSITIVE", "recorded_at_rate must be a finite number greater than zero to derive the temporary difference")
        else if !(IsN(dr) && dr.v.r >= 0.0) then Fail(r3, "ERR_DOMESTIC_RATE_MISSING", "domestic_tax_rate must be a finite non-negative number")
        else
          var rec := rr.v.r;
          var cap := RoundAt(if ctx.minRate < dr.v.r then ctx.minRate else dr.v.r, 10);
          var lower := if cap.Fin? && cap.r < rec then cap.r else rec;
          var elig := r2.atype == AT(U("deferred_tax_asset_from_globe_loss")) && rec < ctx.minRate;
          var up := elig && IsT(Get(it, "globe_loss_demonstrated"));
          var rate := if up then RoundAt(ctx.minRate, 10) else RoundAt(lower, 10);
          var rs4 := r3.reasons + (if elig && !up then [U("GLOBE_LOSS_UPLIFT_CLAIMED_WITHOUT_DEMONSTRATION")] else []);
          var td := RoundX(Ov(Div(basis, rec)), 2);
          var rc := if td.Fin? && rate.Fin? then RoundX(Ov(Mul(td.r, rate.r)), 2) else Fin(0.0);
          r3.(cap := AN(cap), rate := AN(rate), uplifted := up, capped := rate.Fin? && rate.r < rec, reasons := rs4, manual := |rs4| > 0, td := AN(td), recast := AN(rc))
}
opaque function Eval(raw: J, i: int, ctx: Ctx): Rec {
  var it := ObjOf(raw);
  var r := Front(it, i, ctx);
  if r.err.AT? then r
  else if r.xreason.AT? then
    var g := r.xreason.t in [Codes()[2], Codes()[3], Codes()[4]];
    r.(excluded := true, recast := AN(Fin(0.0)), manual := r.manual || g, reasons := r.reasons + (if g then [U("GRACE_PERIOD_DETERMINATION_NOT_MADE")] else []))
  else Back(it, ctx, r)
}

// ---- canonical order ----
predicate LexLess(a: seq<int>, b: seq<int>) decreases |a| { if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else LexLess(a[1..], b[1..]) }
function SortKey(r: Rec): int { if r.atype.NoT? then -1 else var k := DateKey(if r.adate.AT? then Some(JStr(r.adate.t)) else None); if k.AI? then k.n else -1 }
function TypeKey(r: Rec): seq<int> { if r.atype.AT? then r.atype.t else [] }
predicate Before(a: Rec, b: Rec) {
  if SortKey(a) != SortKey(b) then SortKey(a) < SortKey(b)
  else if TypeKey(a) != TypeKey(b) then LexLess(TypeKey(a), TypeKey(b))
  else if a.carrying != b.carrying then (a.carrying.NoN? || (b.carrying.AN? && a.carrying.x.Fin? && b.carrying.x.Fin? && a.carrying.x.r < b.carrying.x.r))
  else a.idx < b.idx
}
function Ins(x: Rec, s: seq<Rec>): seq<Rec> decreases |s| { if |s| == 0 then [x] else if Before(x, s[0]) then [x] + s else [s[0]] + Ins(x, s[1..]) }
function SortR(s: seq<Rec>): seq<Rec> decreases |s| { if |s| == 0 then [] else Ins(s[0], SortR(s[1..])) }

function Evals(raws: seq<J>, ctx: Ctx): seq<Rec> { seq(|raws|, i requires 0 <= i < |raws| => Eval(raws[i], i, ctx)) }
function Fold(a: Acc, rs: seq<Rec>): Acc decreases |rs| { if |rs| == 0 then a else Fold(if rs[0].recast.AN? then AddAcc(a, rs[0].recast.x) else a, rs[1..]) }
datatype Sel = ByErr | ByExcl | ByCap | ByUpl | ByMan
function Pick(r: Rec, f: Sel): bool { match f case ByErr => r.err.AT? case ByExcl => r.excluded case ByCap => r.capped case ByUpl => r.uplifted case ByMan => r.manual }
function CountIf(rs: seq<Rec>, f: Sel): int decreases |rs| { if |rs| == 0 then 0 else (if Pick(rs[0], f) then 1 else 0) + CountIf(rs[1..], f) }

function ErrOut(code: string, note: string): Out {
  Out(NoT, NoN, NoT, NoT, [], CanonText(), false, [], 0, 0, 0, 0, 0, 0, NoN, false, AT(U(code)), U(note), Steps())
}
function Enabled(cs: seq<seq<int>>, raw: seq<J>): seq<seq<int>> decreases |cs| { if |cs| == 0 then [] else (if JStr(cs[0]) in raw then [cs[0]] else []) + Enabled(cs[1..], raw) }

opaque function Compute(pp: Opt): Out {
  var b := Base(pp);
  var cvO := Get(b, "constants_version");
  var mr := Get(b, "minimum_rate");
  var cutO := Get(b, "cutoff_date");
  var tyO := Get(b, "transition_year_start_date");
  var tySup := tyO.Some? && !tyO.v.JNull?;
  var ru := Get(b, "exclusion_rules");
  var itO := Get(b, "items");
  if !(IsN(mr) && mr.v.r > 0.0) then ErrOut("ERR_MINIMUM_RATE_MISSING", "minimum_rate must be supplied as a finite positive policy parameter; it is never a kernel constant.")
  else if DateKey(cutO).NoI? then ErrOut("ERR_CUTOFF_DATE_INVALID", "cutoff_date must be supplied as a YYYY-MM-DD policy parameter.")
  else if tySup && DateKey(tyO).NoI? then ErrOut("ERR_TRANSITION_YEAR_START_INVALID", "transition_year_start_date, when supplied, must be a YYYY-MM-DD policy parameter.")
  else if !(ru.Some? && ru.v.JArr?) then ErrOut("ERR_EXCLUSION_RULES_MISSING", "exclusion_rules must be supplied as a versioned array of named exclusion codes.")
  else if exists k :: 0 <= k < |ru.v.a| && !(ru.v.a[k].JStr? && ru.v.a[k].s in Codes()) then ErrOut("ERR_UNKNOWN_EXCLUSION_RULE", "exclusion_rules carries a code this kernel does not implement; a guidance change is a parameter version bump against a kernel that knows the code.")
  else if !(itO.Some? && itO.v.JArr?) then ErrOut("ERR_ITEMS_MISSING", "items must be supplied as an array of deferred tax attributes.")
  else if |itO.v.a| > MAXITEMS then ErrOut("ERR_MAX_DTA_ITEMS_EXCEEDED", "items exceeds the declared MAX_DTA_ITEMS bound of 500; no recast was computed.")
  else
    var tk := if tySup then DateKey(tyO) else NoI;
    var ctx := Ctx(mr.v.r, DateKey(cutO).n, tk, Enabled(Codes(), ru.v.a));
    var items := SortR(Evals(itO.v.a, ctx));
    var acc := Fold(AF(0.0), items);
    var nErr := CountIf(items, ByErr);
    Out(StrEcho(cvO), AN(Fin(mr.v.r)), StrEcho(cutO), if tk.AI? then StrEcho(tyO) else NoT, ctx.en, CanonText(), true, items, |items|,
        CountIf(items, ByExcl), CountIf(items, ByCap), CountIf(items, ByUpl), nErr, CountIf(items, ByMan),
        AN(if acc.AF? then RoundAt(acc.r, 2) else Fin(0.0)), nErr == 0, NoT, OkNote(), Steps())
}

// ======== specification helpers (separate from the model's functions) ========
datatype Stage = StType | StDate | StExcl | StCarry | StGross | StTy | StIntra | StRec | StDom | StDone

function SRaw(pp: Opt): seq<J> { var v := Get(Base(pp), "items"); if v.Some? && v.v.JArr? then v.v.a else [] }
function SRules(pp: Opt): seq<J> { var v := Get(Base(pp), "exclusion_rules"); if v.Some? && v.v.JArr? then v.v.a else [] }
predicate STySup(pp: Opt) { Get(Base(pp), "transition_year_start_date").Some? && Get(Base(pp), "transition_year_start_date") != Some(JNull) }
function SRef(pp: Opt): MT {
  var b := Base(pp); var mr := Get(b, "minimum_rate"); var ru := Get(b, "exclusion_rules"); var it := Get(b, "items");
  if !(mr.Some? && mr.v.JNum? && mr.v.r > 0.0) then AT(U("ERR_MINIMUM_RATE_MISSING"))
  else if DateKey(Get(b, "cutoff_date")).NoI? then AT(U("ERR_CUTOFF_DATE_INVALID"))
  else if STySup(pp) && DateKey(Get(b, "transition_year_start_date")).NoI? then AT(U("ERR_TRANSITION_YEAR_START_INVALID"))
  else if !(ru.Some? && ru.v.JArr?) then AT(U("ERR_EXCLUSION_RULES_MISSING"))
  else if exists k :: 0 <= k < |ru.v.a| && ru.v.a[k] !in [JStr(Codes()[0]), JStr(Codes()[1]), JStr(Codes()[2]), JStr(Codes()[3]), JStr(Codes()[4])] then AT(U("ERR_UNKNOWN_EXCLUSION_RULE"))
  else if !(it.Some? && it.v.JArr?) then AT(U("ERR_ITEMS_MISSING"))
  else if |it.v.a| > 500 then AT(U("ERR_MAX_DTA_ITEMS_EXCEEDED"))
  else NoT
}
function SRefNote(pp: Opt): seq<int> {
  var b := Base(pp); var mr := Get(b, "minimum_rate"); var ru := Get(b, "exclusion_rules"); var it := Get(b, "items");
  if !(mr.Some? && mr.v.JNum? && mr.v.r > 0.0) then U("minimum_rate must be supplied as a finite positive policy parameter; it is never a kernel constant.")
  else if DateKey(Get(b, "cutoff_date")).NoI? then U("cutoff_date must be supplied as a YYYY-MM-DD policy parameter.")
  else if STySup(pp) && DateKey(Get(b, "transition_year_start_date")).NoI? then U("transition_year_start_date, when supplied, must be a YYYY-MM-DD policy parameter.")
  else if !(ru.Some? && ru.v.JArr?) then U("exclusion_rules must be supplied as a versioned array of named exclusion codes.")
  else if exists k :: 0 <= k < |ru.v.a| && ru.v.a[k] !in [JStr(Codes()[0]), JStr(Codes()[1]), JStr(Codes()[2]), JStr(Codes()[3]), JStr(Codes()[4])] then U("exclusion_rules carries a code this kernel does not implement; a guidance change is a parameter version bump against a kernel that knows the code.")
  else if !(it.Some? && it.v.JArr?) then U("items must be supplied as an array of deferred tax attributes.")
  else if |it.v.a| > 500 then U("items exceeds the declared MAX_DTA_ITEMS bound of 500; no recast was computed.")
  else OkNote()
}
function SEnabled(ru: seq<J>): seq<seq<int>> {
  (if JStr(Codes()[0]) in ru then [Codes()[0]] else []) + (if JStr(Codes()[1]) in ru then [Codes()[1]] else []) + (if JStr(Codes()[2]) in ru then [Codes()[2]] else []) + (if JStr(Codes()[3]) in ru then [Codes()[3]] else []) + (if JStr(Codes()[4]) in ru then [Codes()[4]] else [])
}
function SCtx(pp: Opt, en: seq<seq<int>>): Ctx {
  var b := Base(pp); var mr := Get(b, "minimum_rate");
  var ck := DateKey(Get(b, "cutoff_date"));
  Ctx(if mr.Some? && mr.v.JNum? then mr.v.r else 0.0, if ck.AI? then ck.n else 0, if STySup(pp) then DateKey(Get(b, "transition_year_start_date")) else NoI, en)
}
function SAK(it: J): MI { DateKey(Get(it, "arising_date")) }
function SType(it: J): seq<int> { var a := Get(it, "attribute_type"); if a.Some? && a.v.JStr? then a.v.s else [] }
predicate STypeOk(it: J) { var a := Get(it, "attribute_type"); a.Some? && a.v.JStr? && (a.v.s == U("deferred_tax_asset") || a.v.s == U("deferred_tax_asset_from_globe_loss") || a.v.s == U("deferred_tax_liability")) }
predicate SPost(it: J, c: Ctx) { SAK(it).AI? && SAK(it).n > c.cut }
predicate SDta(it: J) { SType(it) == U("deferred_tax_asset") || SType(it) == U("deferred_tax_asset_from_globe_loss") }
predicate SCitWin(it: J, c: Ctx) { var k := DateKey(Get(it, "cit_enactment_date")); k.AI? && c.tk.AI? && c.cut < k.n < c.tk.n }
function SXR(it: J, c: Ctx): MT {
  if Codes()[0] in c.en && Get(it, "reflectable_under_authorised_accounting_standard") == Some(JBool(false)) then AT(Codes()[0])
  else if Codes()[1] in c.en && SDta(it) && SPost(it, c) && IsT(Get(it, "arises_from_chapter3_excluded_item")) then AT(Codes()[1])
  else if Codes()[2] in c.en && SDta(it) && SPost(it, c) && IsT(Get(it, "arises_from_governmental_arrangement")) then AT(Codes()[2])
  else if Codes()[3] in c.en && SDta(it) && SPost(it, c) && IsT(Get(it, "arises_from_retroactive_election")) then AT(Codes()[3])
  else if Codes()[4] in c.en && IsT(Get(it, "arises_from_new_cit_basis_step_up")) && SCitWin(it, c) then AT(Codes()[4])
  else NoT
}
predicate SWin(it: J, c: Ctx) { IsT(Get(it, "arises_from_intra_group_transfer")) && SPost(it, c) && c.tk.AI? && SAK(it).n < c.tk.n }
predicate SPos(o: Opt) { o.Some? && o.v.JNum? && o.v.r > 0.0 }
predicate SNonNeg(o: Opt) { o.Some? && o.v.JNum? && o.v.r >= 0.0 }
function SStage(it: J, c: Ctx): Stage {
  if !STypeOk(it) then StType
  else if SAK(it).NoI? then StDate
  else if SXR(it, c).AT? then StExcl
  else if !IsN(Get(it, "carrying_amount")) then StCarry
  else if IsT(Get(it, "valuation_adjustment_reflected")) && !IsN(Get(it, "carrying_amount_gross_of_valuation_adjustment")) then StGross
  else if IsT(Get(it, "arises_from_intra_group_transfer")) && c.tk.NoI? then StTy
  else if SWin(it, c) && !IsN(Get(it, "disposing_entity_carrying_value")) then StIntra
  else if !SPos(Get(it, "recorded_at_rate")) then StRec
  else if !SNonNeg(Get(it, "domestic_tax_rate")) then StDom
  else StDone
}
function SErrName(s: Stage): MT {
  match s
  case StType => AT(U("ERR_UNKNOWN_ATTRIBUTE_TYPE")) case StDate => AT(U("ERR_ARISING_DATE_INVALID")) case StCarry => AT(U("ERR_CARRYING_AMOUNT_MISSING"))
  case StGross => AT(U("ERR_GROSS_CARRYING_AMOUNT_MISSING")) case StTy => AT(U("ERR_TRANSITION_YEAR_START_MISSING")) case StIntra => AT(U("ERR_INTRA_GROUP_BASIS_MISSING"))
  case StRec => AT(U("ERR_RECORDED_RATE_NOT_POSITIVE")) case StDom => AT(U("ERR_DOMESTIC_RATE_MISSING")) case _ => NoT
}
function SErrWhy(s: Stage): seq<seq<int>> {
  match s
  case StType => [U("attribute_type is not one of the three declared values")] case StDate => [U("arising_date is not a YYYY-MM-DD calendar date")]
  case StCarry => [U("carrying_amount is not a finite number")] case StGross => [U("valuation adjustment declared reflected but no gross carrying amount supplied")]
  case StTy => [U("intra-group transfer window needs transition_year_start_date")] case StIntra => [U("intra-group transfer rule applies but disposing_entity_carrying_value was not supplied")]
  case StRec => [U("recorded_at_rate must be a finite number greater than zero to derive the temporary difference")] case StDom => [U("domestic_tax_rate must be a finite non-negative number")]
  case _ => []
}
function NR(it: J, k: string): real { var v := Get(it, k); if v.Some? && v.v.JNum? then v.v.r else 0.0 }
function SBasis(it: J, c: Ctx): real { if SWin(it, c) then NR(it, "disposing_entity_carrying_value") else if IsT(Get(it, "valuation_adjustment_reflected")) then NR(it, "carrying_amount_gross_of_valuation_adjustment") else NR(it, "carrying_amount") }
function SSrc(it: J, c: Ctx): seq<int> { if SWin(it, c) then U("disposing_entity_carrying_value") else if IsT(Get(it, "valuation_adjustment_reflected")) then U("gross_of_valuation_adjustment") else U("reported_carrying_amount") }
function SCap(it: J, c: Ctx): X { RoundAt(if NR(it, "domestic_tax_rate") < c.minRate then NR(it, "domestic_tax_rate") else c.minRate, 10) }
predicate SElig(it: J, c: Ctx) { SType(it) == U("deferred_tax_asset_from_globe_loss") && NR(it, "recorded_at_rate") < c.minRate }
predicate SUp(it: J, c: Ctx) { SElig(it, c) && IsT(Get(it, "globe_loss_demonstrated")) }
function SRate(it: J, c: Ctx): X {
  var rr := NR(it, "recorded_at_rate"); var cp := SCap(it, c);
  if SUp(it, c) then RoundAt(c.minRate, 10) else if cp.Fin? && cp.r < rr then RoundAt(cp.r, 10) else RoundAt(rr, 10)
}
function STd(it: J, c: Ctx): X requires SPos(Get(it, "recorded_at_rate")) { RoundX(Ov(Div(SBasis(it, c), NR(it, "recorded_at_rate"))), 2) }
// The recast as the tool forms it from the item's own reported temporary difference and rate.
function RecastOf(td: MN, rate: MN): X { if td.AN? && rate.AN? && td.x.Fin? && rate.x.Fin? then RoundX(Ov(Mul(td.x.r, rate.x.r)), 2) else Fin(0.0) }
function SPre(it: J, c: Ctx): seq<seq<int>> {
  var citOn := IsT(Get(it, "arises_from_new_cit_basis_step_up")) && Codes()[4] in c.en;
  (if IsB(Get(it, "arises_from_chapter3_excluded_item")) then [] else [U("characterization absent: arises_from_chapter3_excluded_item")])
  + (if IsB(Get(it, "arises_from_governmental_arrangement")) then [] else [U("characterization absent: arises_from_governmental_arrangement")])
  + (if IsB(Get(it, "arises_from_retroactive_election")) then [] else [U("characterization absent: arises_from_retroactive_election")])
  + (if IsB(Get(it, "arises_from_new_cit_basis_step_up")) then [] else [U("characterization absent: arises_from_new_cit_basis_step_up")])
  + (if IsB(Get(it, "reflectable_under_authorised_accounting_standard")) then [] else [U("characterization absent: reflectable_under_authorised_accounting_standard")])
  + (if citOn && DateKey(Get(it, "cit_enactment_date")).NoI? then [U("NEW_CIT_ENACTMENT_DATE_MISSING_OR_INVALID")] else [])
  + (if citOn && c.tk.NoI? then [U("NEW_CIT_BASIS_TRANSITION_YEAR_START_MISSING")] else [])
  + (if IsT(Get(it, "arises_under_newly_enacted_cit")) then [U("NEWLY_ENACTED_CIT_FIVE_YEAR_TEST_NOT_APPLIED")] else [])
}
function SReasons(it: J, c: Ctx): seq<seq<int>> {
  var s := SStage(it, c);
  var intraR := if !IsT(Get(it, "arises_from_intra_group_transfer")) && !IsB(Get(it, "arises_from_intra_group_transfer")) then [U("characterization absent: arises_from_intra_group_transfer")] else [];
  if s == StType || s == StDate then SErrWhy(s)
  else if s == StExcl then SPre(it, c) + (if SXR(it, c) in [AT(Codes()[2]), AT(Codes()[3]), AT(Codes()[4])] then [U("GRACE_PERIOD_DETERMINATION_NOT_MADE")] else [])
  else if s == StCarry || s == StGross || s == StTy || s == StIntra then SPre(it, c) + SErrWhy(s)
  else SPre(it, c) + intraR + SErrWhy(s) + (if s == StDone && SElig(it, c) && !SUp(it, c) then [U("GLOBE_LOSS_UPLIFT_CLAIMED_WITHOUT_DEMONSTRATION")] else [])
}
predicate StOn(s: Stage) { s == StRec || s == StDom || s == StDone }
function SHas(r: Rec, f: Sel): bool { if f == ByErr then !r.err.NoT? else if f == ByExcl then r.excluded else if f == ByCap then r.capped else if f == ByUpl then r.uplifted else r.manual }
function SCount(rs: seq<Rec>, f: Sel): int { if |rs| == 0 then 0 else SCount(rs[..|rs| - 1], f) + (if SHas(rs[|rs| - 1], f) then 1 else 0) }
// The tool's running sum of the reported recasts, in item order, with overflow to an infinity and an infinity minus an infinity giving no number.
function SSum(rs: seq<Rec>): Acc {
  if |rs| == 0 then AF(0.0) else SStep(SSum(rs[..|rs| - 1]), rs[|rs| - 1].recast)
}
function SStep(a: Acc, x: MN): Acc {
    if x.NoN? then a else if a.ANaN? || (a.APos? && x.x.NInf?) || (a.ANeg? && x.x.PInf?) then ANaN else if a.APos? || x.x.PInf? then APos else if a.ANeg? || x.x.NInf? then ANeg
    else (match Ov(a.r + x.x.r) case Fin(v) => AF(v) case PInf => APos case NInf => ANeg)
}
function STotal(rs: seq<Rec>): X { var a := SSum(rs); if a.AF? then RoundAt(a.r, 2) else Fin(0.0) }
function SItem(pp: Opt, r: Rec): J { if 0 <= r.idx < |SRaw(pp)| then ObjOf(SRaw(pp)[r.idx]) else JObj([]) }
function Idxs(rs: seq<Rec>): set<int> { set k | 0 <= k < |rs| :: rs[k].idx }

// ======== lemmas ========
lemma P10Pos(p: nat) ensures P10(p) > 0.0 { }
lemma StepL(a: Acc, x: MN) ensures (if x.AN? then AddAcc(a, x.x) else a) == SStep(a, x) { reveal Ov(); }
lemma FoldSnoc(a: Acc, rs: seq<Rec>, x: Rec) ensures Fold(a, rs + [x]) == (if x.recast.AN? then AddAcc(Fold(a, rs), x.recast.x) else Fold(a, rs)) decreases |rs| {
  if |rs| > 0 { assert (rs + [x])[1..] == rs[1..] + [x]; FoldSnoc(if rs[0].recast.AN? then AddAcc(a, rs[0].recast.x) else a, rs[1..], x); }
}
lemma FoldL(rs: seq<Rec>) ensures Fold(AF(0.0), rs) == SSum(rs) decreases |rs| {
  if |rs| > 0 { var p := rs[..|rs| - 1]; assert rs == p + [rs[|rs| - 1]]; FoldL(p); FoldSnoc(AF(0.0), p, rs[|rs| - 1]); StepL(SSum(p), rs[|rs| - 1].recast); }
}
lemma CountSnoc(rs: seq<Rec>, x: Rec, f: Sel) ensures CountIf(rs + [x], f) == CountIf(rs, f) + (if Pick(x, f) then 1 else 0) decreases |rs| {
  if |rs| > 0 { assert (rs + [x])[1..] == rs[1..] + [x]; CountSnoc(rs[1..], x, f); }
}
lemma CountL(rs: seq<Rec>, f: Sel) ensures CountIf(rs, f) == SCount(rs, f) decreases |rs| {
  if |rs| > 0 { var q := rs[..|rs| - 1]; assert rs == q + [rs[|rs| - 1]]; CountSnoc(q, rs[|rs| - 1], f); CountL(q, f); }
}
lemma LexTot(a: seq<int>, b: seq<int>) requires a != b ensures LexLess(a, b) || LexLess(b, a) decreases |a| {
  if |a| > 0 && |b| > 0 && a[0] == b[0] { assert a[1..] != b[1..] by { if a[1..] == b[1..] { assert a == [a[0]] + a[1..] && b == [b[0]] + b[1..]; } } LexTot(a[1..], b[1..]); }
}
predicate WF(r: Rec) { r.carrying.NoN? || r.carrying.x.Fin? }
lemma BeforeTot(a: Rec, b: Rec) requires WF(a) && WF(b) && a.idx != b.idx ensures Before(a, b) || Before(b, a) {
  if SortKey(a) == SortKey(b) && TypeKey(a) != TypeKey(b) { LexTot(TypeKey(a), TypeKey(b)); }
}
predicate Adj(s: seq<Rec>) { forall k :: 0 <= k < |s| - 1 ==> Before(s[k], s[k + 1]) }
lemma InsL(x: Rec, s: seq<Rec>) requires Adj(s) && WF(x) && (forall y :: y in s ==> WF(y) && y.idx != x.idx)
  ensures Adj(Ins(x, s)) && multiset(Ins(x, s)) == multiset{x} + multiset(s) && (Ins(x, s)[0] == x || (|s| > 0 && Ins(x, s)[0] == s[0])) decreases |s| {
  if |s| > 0 && !Before(x, s[0]) {
    InsL(x, s[1..]); BeforeTot(x, s[0]);
    assert s == [s[0]] + s[1..];
    var t := Ins(x, s[1..]);
    assert Ins(x, s) == [s[0]] + t;
    assert Before(s[0], t[0]);
  }
}
lemma SortL(s: seq<Rec>) requires forall i :: 0 <= i < |s| ==> WF(s[i]) requires forall i, j :: 0 <= i < j < |s| ==> s[i].idx != s[j].idx
  ensures Adj(SortR(s)) && multiset(SortR(s)) == multiset(s) decreases |s| {
  if |s| > 0 {
    SortL(s[1..]);
    forall y | y in SortR(s[1..]) ensures WF(y) && y.idx != s[0].idx { assert y in multiset(s[1..]); var j :| 0 <= j < |s[1..]| && s[1..][j] == y; assert y == s[j + 1]; }
    InsL(s[0], SortR(s[1..]));
    assert s == [s[0]] + s[1..];
  }
}
lemma LimbL(it: J, ctx: Ctx, dta: bool, post: bool, cit: MI)
  requires dta == SDta(it) && post == SPost(it, ctx) && cit == DateKey(Get(it, "cit_enactment_date")) && STypeOk(it)
  ensures FirstLimb(0, it, ctx, dta, post, cit) == SXR(it, ctx) {
  assert FirstLimb(5, it, ctx, dta, post, cit) == NoT;
}
lemma ValsL(it: J, ctx: Ctx) requires SPos(Get(it, "recorded_at_rate"))
  ensures var dr := NR(it, "domestic_tax_rate"); var rec := NR(it, "recorded_at_rate"); var cap := RoundAt(if ctx.minRate < dr then ctx.minRate else dr, 10); var lower := if cap.Fin? && cap.r < rec then cap.r else rec; SCap(it, ctx) == cap && SRate(it, ctx) == (if SUp(it, ctx) then RoundAt(ctx.minRate, 10) else RoundAt(lower, 10)) && STd(it, ctx) == RoundX(Ov(Div(SBasis(it, ctx), rec)), 2)
{
  var dr := NR(it, "domestic_tax_rate"); var rec := NR(it, "recorded_at_rate");
  var lo := if ctx.minRate < dr then ctx.minRate else dr;
  assert (if dr < ctx.minRate then dr else ctx.minRate) == lo;
  var cap := RoundAt(lo, 10);
  assert A1: SCap(it, ctx) == cap;
  var lower := if cap.Fin? && cap.r < rec then cap.r else rec;
  assert A2: SRate(it, ctx) == (if SUp(it, ctx) then RoundAt(ctx.minRate, 10) else RoundAt(lower, 10)) by { reveal A1; }
  assert A3: STd(it, ctx) == RoundX(Ov(Div(SBasis(it, ctx), rec)), 2);
  reveal A1, A2, A3;
}
lemma FrontL(it: J, i: int, ctx: Ctx)
  ensures var r := Front(it, i, ctx); var s := SStage(it, ctx); var early := s == StType || s == StDate; r.idx == i && WF(r) && r.err == (if early then SErrName(s) else NoT) && r.xreason == (if early then NoT else SXR(it, ctx)) && r.atype == (if STypeOk(it) then AT(SType(it)) else NoT) && r.adate == StrEcho(Get(it, "arising_date")) && r.carrying == NumEcho(Get(it, "carrying_amount")) && r.rrate == NumEcho(Get(it, "recorded_at_rate")) && r.drate == NumEcho(Get(it, "domestic_tax_rate")) && r.reasons == (if early then SErrWhy(s) else SPre(it, ctx)) && r.manual == (|r.reasons| > 0) && !r.excluded && r.basis.NoN? && r.bsrc.NoT? && r.cap.NoN? && r.rate.NoN? && r.td.NoN? && r.recast.NoN? && !r.capped && !r.uplifted
{
  reveal Front(); AbsentL(it);
  if STypeOk(it) && SAK(it).AI? { LimbL(it, ctx, SDta(it), SPost(it, ctx), DateKey(Get(it, "cit_enactment_date"))); }
}
lemma BackL(it: J, i: int, ctx: Ctx) requires var s := SStage(it, ctx); s != StType && s != StDate && s != StExcl
  ensures var f := Front(it, i, ctx); var r := Back(it, ctx, f); var s := SStage(it, ctx); r.idx == i && WF(r) && r.err == SErrName(s) && !r.excluded && r.xreason == NoT && r.atype == f.atype && r.adate == f.adate && r.carrying == f.carrying && r.rrate == f.rrate && r.drate == f.drate && r.basis == (if StOn(s) then AN(Fin(SBasis(it, ctx))) else NoN) && r.bsrc == (if StOn(s) then AT(SSrc(it, ctx)) else NoT) && r.reasons == SReasons(it, ctx) && r.manual == (|r.reasons| > 0) && r.cap == (if s == StDone then AN(SCap(it, ctx)) else NoN) && r.rate == (if s == StDone then AN(SRate(it, ctx)) else NoN) && r.uplifted == (s == StDone && SUp(it, ctx)) && r.capped == (s == StDone && SRate(it, ctx).Fin? && SRate(it, ctx).r < NR(it, "recorded_at_rate")) && r.td == (if s == StDone then AN(STd(it, ctx)) else NoN) && r.recast == (if s == StDone then AN(RecastOf(r.td, r.rate)) else NoN)
{
  FrontL(it, i, ctx);
  if SPos(Get(it, "recorded_at_rate")) { ValsL(it, ctx); }
  reveal Back();
  var s := SStage(it, ctx);
  if s == StCarry { } else if s == StGross { } else if s == StTy { } else if s == StIntra { } else if s == StRec { } else if s == StDom { } else { BackDone(it, i, ctx); }
}
lemma BackDone(it: J, i: int, ctx: Ctx) requires SStage(it, ctx) == StDone
  ensures var f := Front(it, i, ctx); var r := Back(it, ctx, f); r.idx == i && WF(r) && r.err == NoT && !r.excluded && r.xreason == NoT && r.atype == f.atype && r.adate == f.adate && r.carrying == f.carrying && r.rrate == f.rrate && r.drate == f.drate && r.basis == AN(Fin(SBasis(it, ctx))) && r.bsrc == AT(SSrc(it, ctx)) && r.reasons == SReasons(it, ctx) && r.manual == (|r.reasons| > 0) && r.cap == AN(SCap(it, ctx)) && r.rate == AN(SRate(it, ctx)) && r.uplifted == SUp(it, ctx) && r.capped == (SRate(it, ctx).Fin? && SRate(it, ctx).r < NR(it, "recorded_at_rate")) && r.td == AN(STd(it, ctx)) && r.recast == AN(RecastOf(r.td, r.rate))
{
  FrontL(it, i, ctx); ValsL(it, ctx);
  var f := Front(it, i, ctx); var r := Back(it, ctx, f);
  var rec := NR(it, "recorded_at_rate");
  var ak := SAK(it);
  assert SWin(it, ctx) == (IsT(Get(it, "arises_from_intra_group_transfer")) && ak.n > ctx.cut && ctx.tk.AI? && ak.n < ctx.tk.n);
  assert SElig(it, ctx) == (f.atype == AT(U("deferred_tax_asset_from_globe_loss")) && rec < ctx.minRate);
  assert B1: r.basis == AN(Fin(SBasis(it, ctx))) && r.bsrc == AT(SSrc(it, ctx)) && r.cap == AN(SCap(it, ctx)) by { reveal Back(); }
  assert B2: r.rate == AN(SRate(it, ctx)) && r.uplifted == SUp(it, ctx) by { reveal Back(); }
  assert B3: r.capped == (SRate(it, ctx).Fin? && SRate(it, ctx).r < rec) && r.td == AN(STd(it, ctx)) by { reveal Back(); }
  assert B4: r.recast == AN(RecastOf(r.td, r.rate)) by { reveal Back(); }
  assert B5: r.reasons == SPre(it, ctx) + (if !IsT(Get(it, "arises_from_intra_group_transfer")) && !IsB(Get(it, "arises_from_intra_group_transfer")) then [U("characterization absent: arises_from_intra_group_transfer")] else []) + (if SElig(it, ctx) && !SUp(it, ctx) then [U("GLOBE_LOSS_UPLIFT_CLAIMED_WITHOUT_DEMONSTRATION")] else []) by { reveal Back(); }
  assert B6: r.idx == i && r.err == NoT && !r.excluded && r.xreason == NoT && r.atype == f.atype && r.adate == f.adate && r.carrying == f.carrying && r.rrate == f.rrate && r.drate == f.drate && r.manual == (|r.reasons| > 0) by { reveal Back(); }
  assert SErrWhy(StDone) == [];
  reveal B1, B2, B3, B4, B5, B6;
}
lemma EvalAll(raw: J, i: int, ctx: Ctx)
  ensures var r := Eval(raw, i, ctx); var it := ObjOf(raw); var s := SStage(it, ctx); r.idx == i && WF(r) && r.err == SErrName(s) && r.excluded == (s == StExcl) && r.xreason == (if s == StType || s == StDate then NoT else SXR(it, ctx)) && r.atype == (if STypeOk(it) then AT(SType(it)) else NoT) && r.adate == StrEcho(Get(it, "arising_date")) && r.carrying == NumEcho(Get(it, "carrying_amount")) && r.rrate == NumEcho(Get(it, "recorded_at_rate")) && r.drate == NumEcho(Get(it, "domestic_tax_rate")) && r.basis == (if StOn(s) then AN(Fin(SBasis(it, ctx))) else NoN) && r.bsrc == (if StOn(s) then AT(SSrc(it, ctx)) else NoT) && r.cap == (if s == StDone then AN(SCap(it, ctx)) else NoN) && r.rate == (if s == StDone then AN(SRate(it, ctx)) else NoN) && r.uplifted == (s == StDone && SUp(it, ctx)) && r.capped == (s == StDone && SRate(it, ctx).Fin? && SRate(it, ctx).r < NR(it, "recorded_at_rate")) && r.td == (if s == StDone then AN(STd(it, ctx)) else NoN) && r.recast == (if s == StExcl then AN(Fin(0.0)) else if s == StDone then AN(RecastOf(r.td, r.rate)) else NoN) && r.reasons == SReasons(it, ctx) && r.manual == (|r.reasons| > 0)
{
  var it := ObjOf(raw); var s := SStage(it, ctx);
  FrontL(it, i, ctx);
  if s != StType && s != StDate && s != StExcl { BackL(it, i, ctx); }
  reveal Eval();
}
lemma EnabledL(ru: seq<J>) ensures Enabled(Codes(), ru) == SEnabled(ru) {
  var c := Codes(); assert c[1..][1..][1..][1..][1..] == [];
}
lemma RefL(pp: Opt) ensures (Compute(pp).errCode.AT?) == SRef(pp).AT? && Compute(pp).errCode == SRef(pp) && (SRef(pp).AT? ==> Compute(pp) == Out(NoT, NoN, NoT, NoT, [], CanonText(), false, [], 0, 0, 0, 0, 0, 0, NoN, false, SRef(pp), SRefNote(pp), Steps())) {
  reveal Compute();
  var ru := Get(Base(pp), "exclusion_rules");
  if ru.Some? && ru.v.JArr? {
    var L := [JStr(Codes()[0]), JStr(Codes()[1]), JStr(Codes()[2]), JStr(Codes()[3]), JStr(Codes()[4])];
    forall k | 0 <= k < |ru.v.a| ensures (ru.v.a[k].JStr? && ru.v.a[k].s in Codes()) == (ru.v.a[k] in L) { }
  }
}
lemma OkL(pp: Opt) requires SRef(pp).NoT?
  ensures var b := Base(pp); var ctx := SCtx(pp, SEnabled(SRules(pp))); var items := SortR(Evals(SRaw(pp), ctx)); var acc := Fold(AF(0.0), items); Compute(pp) == Out(StrEcho(Get(b, "constants_version")), AN(Fin(NR(b, "minimum_rate"))), StrEcho(Get(b, "cutoff_date")), if STySup(pp) then StrEcho(Get(b, "transition_year_start_date")) else NoT, ctx.en, CanonText(), true, items, |items|, CountIf(items, ByExcl), CountIf(items, ByCap), CountIf(items, ByUpl), CountIf(items, ByErr), CountIf(items, ByMan), AN(if acc.AF? then RoundAt(acc.r, 2) else Fin(0.0)), CountIf(items, ByErr) == 0, NoT, OkNote(), Steps())
{
  RefL(pp); reveal Compute(); EnabledL(SRules(pp));
}
lemma ItemsL(pp: Opt, ctx: Ctx) ensures var s := SortR(Evals(SRaw(pp), ctx)); Adj(s) && |s| == |SRaw(pp)| && (forall k :: 0 <= k < |s| ==> 0 <= s[k].idx < |SRaw(pp)| && s[k] == Eval(SRaw(pp)[s[k].idx], s[k].idx, ctx)) && (forall i :: 0 <= i < |SRaw(pp)| ==> i in Idxs(s)) {
  var e := Evals(SRaw(pp), ctx);
  forall i | 0 <= i < |e| ensures WF(e[i]) && e[i].idx == i { EvalAll(SRaw(pp)[i], i, ctx); }
  SortL(e);
  var s := SortR(e);
  assert |s| == |e| by { assert |multiset(s)| == |multiset(e)|; }
  forall k | 0 <= k < |s| ensures 0 <= s[k].idx < |SRaw(pp)| && s[k] == Eval(SRaw(pp)[s[k].idx], s[k].idx, ctx) { assert s[k] in multiset(e); var j :| 0 <= j < |e| && e[j] == s[k]; }
  forall i | 0 <= i < |SRaw(pp)| ensures i in Idxs(s) { assert e[i] in multiset(s); var k :| 0 <= k < |s| && s[k] == e[i]; assert s[k].idx == i; }
}
lemma TotalL(rs: seq<Rec>) ensures (var a := Fold(AF(0.0), rs); if a.AF? then RoundAt(a.r, 2) else Fin(0.0)) == STotal(rs) { FoldL(rs); }
lemma AbsentL(it: J) ensures Absent(it, CharKeys()) == (if IsB(Get(it, "arises_from_chapter3_excluded_item")) then [] else [U("characterization absent: arises_from_chapter3_excluded_item")]) + (if IsB(Get(it, "arises_from_governmental_arrangement")) then [] else [U("characterization absent: arises_from_governmental_arrangement")]) + (if IsB(Get(it, "arises_from_retroactive_election")) then [] else [U("characterization absent: arises_from_retroactive_election")]) + (if IsB(Get(it, "arises_from_new_cit_basis_step_up")) then [] else [U("characterization absent: arises_from_new_cit_basis_step_up")]) + (if IsB(Get(it, "reflectable_under_authorised_accounting_standard")) then [] else [U("characterization absent: reflectable_under_authorised_accounting_standard")]) {
  var k := CharKeys();
  assert Absent(it, k[5..]) == [];
  assert Absent(it, k[4..]) == (if IsB(Get(it, k[4].0)) then [] else [k[4].1]) + Absent(it, k[5..]);
  assert Absent(it, k[3..]) == (if IsB(Get(it, k[3].0)) then [] else [k[3].1]) + Absent(it, k[4..]);
  assert Absent(it, k[2..]) == (if IsB(Get(it, k[2].0)) then [] else [k[2].1]) + Absent(it, k[3..]);
  assert Absent(it, k[1..]) == (if IsB(Get(it, k[1].0)) then [] else [k[1].1]) + Absent(it, k[2..]);
  assert Absent(it, k) == (if IsB(Get(it, k[0].0)) then [] else [k[0].1]) + Absent(it, k[1..]);
}
lemma WitnessRound() ensures RoundAt(1.005, 2) == Fin(1.01) && RoundAt(-2.5, 0) == Fin(-3.0) && RoundAt(2.4999, 0) == Fin(2.0) && RoundAt(0.15, 10) == Fin(0.15) && RoundX(PInf, 2) == Fin(0.0) && Ov(OVF) == PInf && Ov(-1.0) == Fin(-1.0) {
  reveal RoundAt(), Ov(); assert P10(2) == 100.0; assert P10(10) == 10000000000.0;
  assert (1.005 * 100.0 + 0.5).Floor == 101; assert (2.5 + 0.5).Floor == 3; assert (2.4999 + 0.5).Floor == 2; assert (0.15 * 10000000000.0 + 0.5).Floor == 1500000000;
}
lemma WitnessDates() ensures DateKey(Some(JStr(U("2024-02-29")))) == AI(20240229) && DateKey(Some(JStr(U("2023-02-29")))) == NoI && DateKey(Some(JStr(U("2021-11-31")))) == NoI && DateKey(Some(JStr(U("2021-1-30")))) == NoI && AddAcc(APos, NInf) == ANaN && AddAcc(AF(1.0), Fin(2.0)) == AF(3.0) {
  reveal U(); assert U("2024-02-29") == [50, 48, 50, 52, 45, 48, 50, 45, 50, 57];
  assert U("2023-02-29") == [50, 48, 50, 51, 45, 48, 50, 45, 50, 57];
  assert U("2021-11-31") == [50, 48, 50, 49, 45, 49, 49, 45, 51, 49];
  assert |U("2021-1-30")| == 9;
}

// ======== the twin ========
method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.errCode == SRef(pp)
  ensures o.errCode.AT? ==> o.note == SRefNote(pp) && o.cv.NoT? && o.minRate.NoN? && o.cutoff.NoT? && o.tys.NoT? && o.rules == [] && !o.hasItems && o.items == [] && o.nExcl == 0 && o.nCap == 0 && o.nUpl == 0 && o.nErr == 0 && o.nMan == 0 && o.total.NoN? && !o.complete
  ensures o.canon == U("arising_date asc, attribute_type asc, carrying_amount asc, input_index asc") && o.steps == Steps()
  ensures o.errCode.NoT? ==> o.note == OkNote() && o.hasItems && o.cv == StrEcho(Get(Base(pp), "constants_version")) && o.minRate == AN(Fin(NR(Base(pp), "minimum_rate"))) && o.cutoff == StrEcho(Get(Base(pp), "cutoff_date")) && o.tys == (if STySup(pp) then StrEcho(Get(Base(pp), "transition_year_start_date")) else NoT)
  ensures o.errCode.NoT? ==> o.rules == SEnabled(SRules(pp))
  ensures o.count == |o.items| && (o.errCode.NoT? ==> |o.items| == |SRaw(pp)|)
  ensures o.nErr == SCount(o.items, ByErr) && o.nExcl == SCount(o.items, ByExcl) && o.nCap == SCount(o.items, ByCap) && o.nUpl == SCount(o.items, ByUpl) && o.nMan == SCount(o.items, ByMan)
  ensures o.complete == (o.errCode.NoT? && o.nErr == 0)
  ensures o.errCode.NoT? ==> o.total == AN(STotal(o.items))
  ensures o.errCode.NoT? ==> forall i :: 0 <= i < |SRaw(pp)| ==> i in Idxs(o.items)
  ensures forall k :: 0 <= k < |o.items| - 1 ==> Before(o.items[k], o.items[k + 1])
  ensures forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var s := SStage(it, SCtx(pp, o.rules)); 0 <= o.items[k].idx < |SRaw(pp)| && o.items[k].err == SErrName(s) && o.items[k].excluded == (s == StExcl) && o.items[k].xreason == (if s == StType || s == StDate then NoT else SXR(it, SCtx(pp, o.rules)))
  ensures forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); o.items[k].atype == (if STypeOk(it) then AT(SType(it)) else NoT) && o.items[k].adate == StrEcho(Get(it, "arising_date")) && o.items[k].carrying == NumEcho(Get(it, "carrying_amount")) && o.items[k].rrate == NumEcho(Get(it, "recorded_at_rate")) && o.items[k].drate == NumEcho(Get(it, "domestic_tax_rate"))
  ensures forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var c := SCtx(pp, o.rules); var s := SStage(it, c); o.items[k].basis == (if StOn(s) then AN(Fin(SBasis(it, c))) else NoN) && o.items[k].bsrc == (if StOn(s) then AT(SSrc(it, c)) else NoT)
  ensures forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var c := SCtx(pp, o.rules); var s := SStage(it, c); o.items[k].cap == (if s == StDone then AN(SCap(it, c)) else NoN) && o.items[k].rate == (if s == StDone then AN(SRate(it, c)) else NoN) && o.items[k].uplifted == (s == StDone && SUp(it, c)) && o.items[k].capped == (s == StDone && SRate(it, c).Fin? && SRate(it, c).r < NR(it, "recorded_at_rate"))
  ensures forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var c := SCtx(pp, o.rules); var s := SStage(it, c); o.items[k].td == (if s == StDone then AN(STd(it, c)) else NoN) && o.items[k].recast == (if s == StExcl then AN(Fin(0.0)) else if s == StDone then AN(RecastOf(o.items[k].td, o.items[k].rate)) else NoN)
  ensures forall k :: 0 <= k < |o.items| ==> o.items[k].reasons == SReasons(SItem(pp, o.items[k]), SCtx(pp, o.rules)) && o.items[k].manual == (|o.items[k].reasons| > 0)
{
  o := Compute(pp);
  RefL(pp);
  if SRef(pp).AT? { assert o.items == []; }
  if SRef(pp).NoT? {
    OkL(pp);
    var ctx := SCtx(pp, SEnabled(SRules(pp)));
    var items := SortR(Evals(SRaw(pp), ctx));
    ItemsL(pp, ctx); TotalL(items);
    CountL(o.items, ByErr); CountL(o.items, ByExcl); CountL(o.items, ByCap); CountL(o.items, ByUpl); CountL(o.items, ByMan);
    assert o.items == items && o.rules == ctx.en;
    forall k | 0 <= k < |items| ensures var r := items[k]; var it := SItem(pp, r); r == Eval(SRaw(pp)[r.idx], r.idx, ctx) && it == ObjOf(SRaw(pp)[r.idx]) {
    }
    forall k | 0 <= k < |items| ensures var r := items[k]; var it := SItem(pp, r); var s := SStage(it, ctx); 0 <= r.idx < |SRaw(pp)| && r.err == SErrName(s) && r.excluded == (s == StExcl) && r.xreason == (if s == StType || s == StDate then NoT else SXR(it, ctx)) && r.atype == (if STypeOk(it) then AT(SType(it)) else NoT) && r.adate == StrEcho(Get(it, "arising_date")) && r.carrying == NumEcho(Get(it, "carrying_amount")) && r.rrate == NumEcho(Get(it, "recorded_at_rate")) && r.drate == NumEcho(Get(it, "domestic_tax_rate")) && r.basis == (if StOn(s) then AN(Fin(SBasis(it, ctx))) else NoN) && r.bsrc == (if StOn(s) then AT(SSrc(it, ctx)) else NoT) {
      EvalAll(SRaw(pp)[items[k].idx], items[k].idx, ctx);
    }
    forall k | 0 <= k < |items| ensures var r := items[k]; var it := SItem(pp, r); var s := SStage(it, ctx); r.cap == (if s == StDone then AN(SCap(it, ctx)) else NoN) && r.rate == (if s == StDone then AN(SRate(it, ctx)) else NoN) && r.uplifted == (s == StDone && SUp(it, ctx)) && r.capped == (s == StDone && SRate(it, ctx).Fin? && SRate(it, ctx).r < NR(it, "recorded_at_rate")) && r.td == (if s == StDone then AN(STd(it, ctx)) else NoN) && r.recast == (if s == StExcl then AN(Fin(0.0)) else if s == StDone then AN(RecastOf(r.td, r.rate)) else NoN) {
      EvalAll(SRaw(pp)[items[k].idx], items[k].idx, ctx);
    }
    forall k | 0 <= k < |items| ensures var r := items[k]; r.reasons == SReasons(SItem(pp, r), ctx) && r.manual == (|r.reasons| > 0) {
      EvalAll(SRaw(pp)[items[k].idx], items[k].idx, ctx);
    }
  }
}

method TwinComputeFull(pp: Opt) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt) { hide *; reveal RecastOf, SCtx, SItem, SStage, STd;
  var o := TwinCompute(pp);
  assert o.errCode == SRef(pp);
  assert o.errCode.AT? ==> o.note == SRefNote(pp) && o.cv.NoT? && o.minRate.NoN? && o.cutoff.NoT? && o.tys.NoT? && o.rules == [] && !o.hasItems && o.items == [] && o.nExcl == 0 && o.nCap == 0 && o.nUpl == 0 && o.nErr == 0 && o.nMan == 0 && o.total.NoN? && !o.complete;
  assert o.canon == U("arising_date asc, attribute_type asc, carrying_amount asc, input_index asc") && o.steps == Steps();
  assert o.errCode.NoT? ==> o.note == OkNote() && o.hasItems && o.cv == StrEcho(Get(Base(pp), "constants_version")) && o.minRate == AN(Fin(NR(Base(pp), "minimum_rate"))) && o.cutoff == StrEcho(Get(Base(pp), "cutoff_date")) && o.tys == (if STySup(pp) then StrEcho(Get(Base(pp), "transition_year_start_date")) else NoT);
  assert o.errCode.NoT? ==> o.rules == SEnabled(SRules(pp));
  assert o.count == |o.items| && (o.errCode.NoT? ==> |o.items| == |SRaw(pp)|);
  assert o.nErr == SCount(o.items, ByErr) && o.nExcl == SCount(o.items, ByExcl) && o.nCap == SCount(o.items, ByCap) && o.nUpl == SCount(o.items, ByUpl) && o.nMan == SCount(o.items, ByMan);
  assert o.complete == (o.errCode.NoT? && o.nErr == 0);
  assert o.errCode.NoT? ==> o.total == AN(STotal(o.items));
  assert o.errCode.NoT? ==> forall i :: 0 <= i < |SRaw(pp)| ==> i in Idxs(o.items);
  assert forall k :: 0 <= k < |o.items| - 1 ==> Before(o.items[k], o.items[k + 1]);
  assert forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var s := SStage(it, SCtx(pp, o.rules)); 0 <= o.items[k].idx < |SRaw(pp)| && o.items[k].err == SErrName(s) && o.items[k].excluded == (s == StExcl) && o.items[k].xreason == (if s == StType || s == StDate then NoT else SXR(it, SCtx(pp, o.rules)));
  assert forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); o.items[k].atype == (if STypeOk(it) then AT(SType(it)) else NoT) && o.items[k].adate == StrEcho(Get(it, "arising_date")) && o.items[k].carrying == NumEcho(Get(it, "carrying_amount")) && o.items[k].rrate == NumEcho(Get(it, "recorded_at_rate")) && o.items[k].drate == NumEcho(Get(it, "domestic_tax_rate"));
  assert forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var c := SCtx(pp, o.rules); var s := SStage(it, c); o.items[k].basis == (if StOn(s) then AN(Fin(SBasis(it, c))) else NoN) && o.items[k].bsrc == (if StOn(s) then AT(SSrc(it, c)) else NoT);
  assert forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var c := SCtx(pp, o.rules); var s := SStage(it, c); o.items[k].cap == (if s == StDone then AN(SCap(it, c)) else NoN) && o.items[k].rate == (if s == StDone then AN(SRate(it, c)) else NoN) && o.items[k].uplifted == (s == StDone && SUp(it, c)) && o.items[k].capped == (s == StDone && SRate(it, c).Fin? && SRate(it, c).r < NR(it, "recorded_at_rate"));
  assert forall k :: 0 <= k < |o.items| ==> var it := SItem(pp, o.items[k]); var c := SCtx(pp, o.rules); var s := SStage(it, c); o.items[k].td == (if s == StDone then AN(STd(it, c)) else NoN) && o.items[k].recast == (if s == StExcl then AN(Fin(0.0)) else if s == StDone then AN(RecastOf(o.items[k].td, o.items[k].rate)) else NoN);
  assert forall k :: 0 <= k < |o.items| ==> o.items[k].reasons == SReasons(SItem(pp, o.items[k]), SCtx(pp, o.rules)) && o.items[k].manual == (|o.items[k].reasons| > 0);
}
