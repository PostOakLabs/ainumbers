// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
// Taken as given: fl rounds to binary64, ex and lg are the tool's pasted fdlibm exp and log, show prints a number as JavaScript does.
datatype Math = Math(fl: real -> real, ex: real -> real, lg: real -> real, show: real -> str)
datatype Num = No | Yes(v: real, t: str)
datatype Txt = Nil | Text(s: str)
datatype Prov = NoProv | Prov(from: Txt, to: Txt, source: Txt, digest: Txt)
datatype Band = Band(provided: bool, value: Num, prov: Prov)
datatype Segs = Segs(used: int, sum: Num, adb: Num, ok: bool, flags: seq<string>, notes: seq<str>)
datatype Loop = Over(at: nat) | Bad(i: nat, days: bool) | Sums(bd: real, d: real)
datatype Clc = Clc(apy: Num, rounded: Num, diff: Num, within: int, verdict: string)
datatype Out = Outside | Out(interest: Num, days: Num, adb: Num, direct: Num, used: int, sum: Num, band: Num, prov: Prov, disclosed: Num,
  apy: Num, rounded: Num, diff: Num, within: int, verdict: string, special: bool, manual: bool, warnings: seq<string>, notes: seq<str>, flags: seq<string>)

function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
const DefaultBand: real := 3602879701896397.0 / 72057594037927936.0
const YearDays: int := 365
// The smallest magnitude that rounds to infinity: 2^1024 - 2^970.
const Huge: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
function Abs(x: real): real { if x < 0.0 then -x else x }
predicate Big(x: real) { Abs(x) >= Huge }
function AsNum(v: Opt): Num { if v.Some? && v.v.JNum? then Yes(v.v.r, v.v.t) else No }
function AsTxt(v: Opt): Txt { if v.Some? && v.v.JStr? then Text(v.v.s) else Nil }
predicate Integral(x: real) { x == x.Floor as real }
function Note(on: bool, s: str): seq<str> { if on then [s] else [] }
function Flag(on: bool, f: string): seq<string> { if on then [f] else [] }

function InterestFlags(n: Num): seq<string> {
  if n.No? then ["MISSING_INTEREST_EARNED"] else if n.v < 0.0 then ["NEGATIVE_INTEREST_EARNED"] else []
}
function InterestNotes(n: Num): seq<str> {
  if n.No? then [U("policy_parameters.interest_earned is absent, null, blank or whitespace-only, or not a finite number. Interest actually earned for the period is a required input and is never defaulted.")]
  else if n.v < 0.0 then [U("interest_earned ") + n.t + U(" is negative. The recompute domain is interest actually earned for the period (non-negative); a net-negative figure is held for review rather than fed into the formula.")] else []
}
function DaysFlags(n: Num): seq<string> {
  if n.No? then ["MISSING_DAYS_IN_PERIOD"] else if !Integral(n.v) then ["DAYS_NOT_INTEGER"] else if n.v < 1.0 || n.v > 366.0 then ["DAYS_IN_PERIOD_OUT_OF_RANGE"] else []
}
function DaysNotes(n: Num): seq<str> {
  if n.No? then [U("policy_parameters.days_in_period is absent, null, blank or whitespace-only, or not a finite number. The actual number of days in the period is a required input and is never defaulted.")]
  else if !Integral(n.v) then [U("days_in_period ") + n.t + U(" is not an integer. The period length is an actual day count.")]
  else if n.v < 1.0 || n.v > 366.0 then [U("days_in_period ") + n.t + U(" is outside the enforced range 1..366. A periodic-statement (or other computed-for) period cannot exceed a leap-year length.")] else []
}
function DisclosedFlags(n: Num): seq<string> {
  if n.No? then ["DISCLOSED_APY_ABSENT"] else if n.v < 0.0 then ["DISCLOSED_APY_NEGATIVE"] else []
}
function DisclosedNotes(n: Num): seq<str> {
  if n.No? then [U("policy_parameters.disclosed_apy_earned is absent or not a finite number. The recompute runs, but with no disclosed figure to diff against the verdict is INDETERMINATE rather than MATCHES or DIVERGES.")]
  else if n.v < 0.0 then [U("disclosed_apy_earned ") + n.t + U(" is negative. A disclosed annual percentage yield earned is a percentage and cannot be negative on this domain.")] else []
}
function ReadBand(raw: Opt): Band {
  if raw.None? || raw.v.JNull? then Band(false, Yes(DefaultBand, U("0.05")), NoProv)
  else if raw.v.JNum? then Band(true, Yes(raw.v.r, raw.v.t), NoProv)
  else if AsNum(Get(raw.v, "value")).Yes? then Band(true, AsNum(Get(raw.v, "value")),
    Prov(AsTxt(Get(raw.v, "effective_from")), AsTxt(Get(raw.v, "effective_to")), AsTxt(Get(raw.v, "source")), AsTxt(Get(raw.v, "source_digest"))))
  else Band(true, No, NoProv)
}
function BandFlags(b: Band): seq<string> {
  if b.provided && b.value.No? then ["ACCURACY_BAND_INVALID"] else if b.value.Yes? && (b.value.v <= 0.0 || b.value.v > 1.0) then ["ACCURACY_BAND_OUT_OF_RANGE"] else []
}
function BandNotes(b: Band): seq<str> {
  if b.provided && b.value.No? then [U("accuracy_band_pp was supplied but is neither a finite number nor a valid versioned (value, ...) tuple.")]
  else if b.value.Yes? && (b.value.v <= 0.0 || b.value.v > 1.0) then [U("accuracy_band_pp ") + b.value.t + U(" is outside the enforced range (0..1] percentage points.")] else []
}
function Prod(x: real, y: real): real { x * y }
function Walk(s: seq<J>, i: nat, bd: real, d: real, m: Math): Loop
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then Sums(bd, d)
  else
    var bal := AsNum(Get(s[i], "balance"));
    var n := AsNum(Get(s[i], "days"));
    if bal.No? || bal.v < 0.0 then Bad(i, false)
    else if n.No? || !Integral(n.v) || n.v < 1.0 then Bad(i, true)
    else if Big(Prod(bal.v, n.v)) then Over(i)
    else
      var term := m.fl(Prod(bal.v, n.v));
      if Big(bd + term) || Big(d + n.v) then Over(i)
      else Walk(s, i + 1, m.fl(bd + term), m.fl(d + n.v), m)
}
datatype MSegs = Ovf | Got(g: Segs)
function Direct(direct: Num): Segs { Segs(0, No, direct, direct.Yes?, [], []) }
function Segments(raw: Opt, days: Num, direct: Num, m: Math): MSegs {
  if !(raw.Some? && raw.v.JArr?) then Got(Direct(direct))
  else if |raw.v.a| == 0 then Got(Segs(0, No, No, false, ["SEGMENTS_EMPTY"], [U("balance_segments was supplied as an empty array. Either supply spans or supply average_daily_balance directly.")]))
  else if |raw.v.a| > 512 then Got(Segs(0, No, No, false, ["SEGMENTS_EXCEED_CEILING"], [U("balance_segments carries ") + NatStr(|raw.v.a|) + U(" entries against an enforced ceiling of 512.")]))
  else
    var w := Walk(raw.v.a, 0, 0.0, 0.0, m);
    if w.Over? then Ovf
    else if w.Bad? then Got(Segs(0, No, No, false, ["SEGMENTS_INVALID"], [U("balance_segments entry ") + NatStr(w.i) + U(if w.days then " carries a non-positive-integer days value." else " carries a missing or negative balance.")]))
    else
      var sum := Yes(w.d, m.show(w.d));
      if days.Yes? && Integral(days.v) && w.d != days.v then Got(Segs(|raw.v.a|, sum, No, false, ["SEGMENT_DAYS_MISMATCH"],
        [U("balance_segments span ") + sum.t + U(" day(s) in total but days_in_period is ") + days.t + U(". The spans are held for review rather than silently normalized.")]))
      else if w.d == 0.0 || Big(w.bd / w.d) then Ovf
      else
        var adb := m.fl(w.bd / w.d);
        Got(Segs(|raw.v.a|, sum, Yes(adb, m.show(adb)), true, Flag(direct.Yes?, "BALANCE_INPUT_OVERLAP"),
          Note(direct.Yes?, U("Both balance_segments and average_daily_balance were supplied. The days-weighted mean of the segments is used; the direct figure is reported as supplied."))))
}
function MissingFlags(raw: Opt, direct: Num): seq<string> { Flag(!(raw.Some? && raw.v.JArr?) && direct.No?, "MISSING_BALANCE_INPUT") }
function MissingNotes(raw: Opt, direct: Num): seq<str> {
  Note(!(raw.Some? && raw.v.JArr?) && direct.No?, U("policy_parameters carries neither average_daily_balance nor balance_segments. The average daily balance for the period is a required input and is never defaulted."))
}
function BalFlags(adb: Num): seq<string> { Flag(adb.Yes? && adb.v <= 0.0, "AVERAGE_DAILY_BALANCE_NONPOSITIVE") }
function BalNotes(adb: Num): seq<str> {
  if adb.Yes? && adb.v <= 0.0 then [U("The average daily balance for the period is ") + adb.t + U(". The general formula is undefined for a non-positive balance on this domain, and the recompute is refused rather than reported as a number.")] else []
}
predicate Refusing(f: string) { f != "DISCLOSED_APY_ABSENT" && f != "BALANCE_INPUT_OVERLAP" }
datatype MClc = COvf | Done(c: Clc)
function Formula(run: bool, interest: Num, days: Num, adb: Num, disclosed: Num, band: Num, m: Math): MClc {
  if !(run && interest.Yes? && days.Yes? && adb.Yes? && band.Yes?) then Done(Clc(No, No, No, -1, "INDETERMINATE"))
  else if adb.v == 0.0 || days.v == 0.0 || Big(interest.v / adb.v) then COvf
  else
    var ratio := m.fl(interest.v / adb.v);
    if Big(1.0 + ratio) || Big(365.0 / days.v) then COvf
    else
      var base := m.lg(m.fl(1.0 + ratio));
      var k := m.fl(365.0 / days.v);
      if Big(Prod(k, base)) || m.fl(Prod(k, base)) > 6243314768165359.0 / 8796093022208.0 then COvf
      else
        var e := m.ex(m.fl(Prod(k, base)));
        if Big(e - 1.0) || Big(Prod(100.0, m.fl(e - 1.0))) then COvf
        else
          var apy := m.fl(Prod(100.0, m.fl(e - 1.0)));
          if Big(Prod(apy, 100.0)) then COvf
          else
            var scaled := m.fl(Prod(apy, 100.0));
            var rounded := m.fl((scaled + 0.5).Floor as real / 100.0);
            if disclosed.No? then Done(Clc(Yes(apy, []), Yes(rounded, []), No, -1, "INDETERMINATE"))
            else if Big(apy - disclosed.v) then COvf
            else
              var diff := Abs(m.fl(apy - disclosed.v));
              Done(Clc(Yes(apy, []), Yes(rounded, []), Yes(diff, []), if diff <= band.v then 1 else 0, if diff <= band.v then "MATCHES" else "DIVERGES"))
}
predicate Manual(flags: seq<string>) { exists i | 0 <= i < |flags| :: Refusing(flags[i]) }
function VerdictFlag(v: string): string {
  if v == "MATCHES" then "APY_EARNED_RECOMPUTE_MATCHES" else if v == "DIVERGES" then "APY_EARNED_RECOMPUTE_DIVERGES" else "APY_EARNED_RECOMPUTE_INDETERMINATE"
}
function Model(pp: J, m: Math): Out {
  var interest := AsNum(Get(pp, "interest_earned"));
  var days := AsNum(Get(pp, "days_in_period"));
  var disclosed := AsNum(Get(pp, "disclosed_apy_earned"));
  var special := Get(pp, "special_formula_declared") == Some(JBool(true));
  var band := ReadBand(Get(pp, "accuracy_band_pp"));
  var direct := AsNum(Get(pp, "average_daily_balance"));
  var raw := Get(pp, "balance_segments");
  var segs := Segments(raw, days, direct, m);
  if segs.Ovf? then Outside
  else
    var g := segs.g;
    var head := InterestFlags(interest) + DaysFlags(days) + DisclosedFlags(disclosed) + Flag(special, "SPECIAL_FORMULA_NOT_IMPLEMENTED") + BandFlags(band);
    var flags := head + g.flags + MissingFlags(raw, direct) + BalFlags(g.adb);
    var notes := InterestNotes(interest) + DaysNotes(days) + DisclosedNotes(disclosed)
      + Note(special, U("special_formula_declared is true: the statement-more-often-than-compounding case has its own formula in the source text, which this kernel does not implement. It is refused rather than approximated by the general formula."))
      + BandNotes(band) + g.notes + MissingNotes(raw, direct) + BalNotes(g.adb);
    var manual := Manual(flags);
    var clc := Formula(!manual && g.ok && BalFlags(g.adb) == [], interest, days, g.adb, disclosed, band.value, m);
    if clc.COvf? then Outside
    else
      var c := clc.c;
      Out(interest, days, g.adb, direct, g.used, g.sum, band.value, band.prov, disclosed, c.apy, c.rounded, c.diff, c.within, c.verdict, special, manual,
        flags, notes, flags + [VerdictFlag(c.verdict)] + Flag(manual, "MANUAL_REVIEW_REQUIRED"))
}

// SPEC
predicate IsNum(o: J, k: string) { Get(o, k).Some? && Get(o, k).v.JNum? }
function V(o: J, k: string): real { if IsNum(o, k) then Get(o, k).v.r else 0.0 }
function Echo(o: J, k: string): Num { if IsNum(o, k) then Yes(Get(o, k).v.r, Get(o, k).v.t) else No }
predicate Whole(x: real) { x.Floor as real == x }
predicate Special(pp: J) { Get(pp, "special_formula_declared").Some? && Get(pp, "special_formula_declared").v.JBool? && Get(pp, "special_formula_declared").v.b }
predicate BandGiven(pp: J) { Get(pp, "accuracy_band_pp").Some? && !Get(pp, "accuracy_band_pp").v.JNull? }
function BandSource(pp: J): J requires BandGiven(pp) { Get(pp, "accuracy_band_pp").v }
predicate BandReadable(pp: J) { !BandGiven(pp) || BandSource(pp).JNum? || IsNum(BandSource(pp), "value") }
function BandValue(pp: J): real { if !BandGiven(pp) then 3602879701896397.0 / 72057594037927936.0 else if BandSource(pp).JNum? then BandSource(pp).r else V(BandSource(pp), "value") }
predicate BandOutOfRange(pp: J) { BandReadable(pp) && !(0.0 < BandValue(pp) <= 1.0) }
function Str(o: J, k: string): Txt { if Get(o, k).Some? && Get(o, k).v.JStr? then Text(Get(o, k).v.s) else Nil }
predicate HasSegs(pp: J) { Get(pp, "balance_segments").Some? && Get(pp, "balance_segments").v.JArr? }
function SegList(pp: J): seq<J> { if HasSegs(pp) then Get(pp, "balance_segments").v.a else [] }
predicate Walked(pp: J) { HasSegs(pp) && 1 <= |SegList(pp)| <= 512 }
// Segment rules: a balance of zero or more and a whole number of days of one or more.
predicate BalanceOk(s: J) { IsNum(s, "balance") && V(s, "balance") >= 0.0 }
predicate Entry(s: J) { BalanceOk(s) && IsNum(s, "days") && Whole(V(s, "days")) && V(s, "days") >= 1.0 }
// Running totals, rounded after every operation as the tool does.
function Days(s: seq<J>, n: nat, m: Math): real requires n <= |s| { if n == 0 then 0.0 else m.fl(Days(s, n - 1, m) + V(s[n - 1], "days")) }
function Weighted(s: seq<J>, n: nat, m: Math): real requires n <= |s| { if n == 0 then 0.0 else m.fl(Weighted(s, n - 1, m) + m.fl(V(s[n - 1], "balance") * V(s[n - 1], "days"))) }
function Times(a: real, b: real): real { a * b }
predicate TooBig(x: real) { x >= Huge || x <= -Huge }
predicate Overruns(s: seq<J>, k: nat, m: Math) requires k < |s| {
  TooBig(V(s[k], "balance") * V(s[k], "days")) || TooBig(Weighted(s, k, m) + m.fl(V(s[k], "balance") * V(s[k], "days"))) || TooBig(Days(s, k, m) + V(s[k], "days"))
}
predicate Fine(s: seq<J>, k: nat, m: Math) requires k < |s| { Entry(s[k]) && !Overruns(s, k, m) }
predicate FineBefore(s: seq<J>, k: nat, m: Math) requires k <= |s| { forall j | 0 <= j < k :: Fine(s, j, m) }
predicate AllFine(pp: J, m: Math) { Walked(pp) && FineBefore(SegList(pp), |SegList(pp)|, m) }
predicate SegmentBad(pp: J, m: Math) { Walked(pp) && exists k :: 0 <= k < |SegList(pp)| && FineBefore(SegList(pp), k, m) && !Entry(SegList(pp)[k]) }
predicate SegmentOverflow(pp: J, m: Math) { Walked(pp) && exists k :: 0 <= k < |SegList(pp)| && FineBefore(SegList(pp), k, m) && Entry(SegList(pp)[k]) && Overruns(SegList(pp), k, m) }
function DayTotal(pp: J, m: Math): real { Days(SegList(pp), |SegList(pp)|, m) }
predicate WholeDays(pp: J) { IsNum(pp, "days_in_period") && Whole(V(pp, "days_in_period")) }
predicate Mismatch(pp: J, m: Math) { AllFine(pp, m) && WholeDays(pp) && DayTotal(pp, m) != V(pp, "days_in_period") }
predicate FromSegments(pp: J, m: Math) { AllFine(pp, m) && !Mismatch(pp, m) }
predicate MeanOverflow(pp: J, m: Math) { FromSegments(pp, m) && (DayTotal(pp, m) == 0.0 || TooBig(Weighted(SegList(pp), |SegList(pp)|, m) / DayTotal(pp, m))) }
function Mean(pp: J, m: Math): real { if AllFine(pp, m) && DayTotal(pp, m) != 0.0 then m.fl(Weighted(SegList(pp), |SegList(pp)|, m) / DayTotal(pp, m)) else 0.0 }
// Which average daily balance the tool ends up with.
predicate HasBalance(pp: J, m: Math) { if HasSegs(pp) then FromSegments(pp, m) else IsNum(pp, "average_daily_balance") }
function Balance(pp: J, m: Math): real { if HasSegs(pp) then Mean(pp, m) else V(pp, "average_daily_balance") }
predicate NonPositive(pp: J, m: Math) { HasBalance(pp, m) && Balance(pp, m) <= 0.0 }
predicate DaysOutOfRange(pp: J) { WholeDays(pp) && !(1.0 <= V(pp, "days_in_period") <= 366.0) }
// Every condition that sends the statement to manual review.
predicate Review(pp: J, m: Math) {
  !IsNum(pp, "interest_earned") || V(pp, "interest_earned") < 0.0 || !WholeDays(pp) || DaysOutOfRange(pp) || V(pp, "disclosed_apy_earned") < 0.0 || Special(pp)
  || !BandReadable(pp) || BandOutOfRange(pp) || (HasSegs(pp) && (|SegList(pp)| == 0 || |SegList(pp)| > 512)) || SegmentBad(pp, m) || Mismatch(pp, m)
  || (!HasSegs(pp) && !IsNum(pp, "average_daily_balance")) || NonPositive(pp, m)
}
predicate Computes(pp: J, m: Math) { !Review(pp, m) && HasBalance(pp, m) }
// The general formula 100 * ((1 + I/B)^(365/D) - 1), one rounding per operation.
function Ratio(pp: J, m: Math): real { if Balance(pp, m) == 0.0 then 0.0 else m.fl(V(pp, "interest_earned") / Balance(pp, m)) }
function Power(pp: J, m: Math): real { if V(pp, "days_in_period") == 0.0 then 0.0 else m.fl(Times(m.fl(365.0 / V(pp, "days_in_period")), m.lg(m.fl(1.0 + Ratio(pp, m))))) }
function Apy(pp: J, m: Math): real { m.fl(Times(100.0, m.fl(m.ex(Power(pp, m)) - 1.0))) }
function Shown(pp: J, m: Math): real { m.fl((m.fl(Times(Apy(pp, m), 100.0)) + 0.5).Floor as real / 100.0) }
function Gap(pp: J, m: Math): real { var g := m.fl(Apy(pp, m) - V(pp, "disclosed_apy_earned")); if g < 0.0 then -g else g }
predicate FormulaOverflow(pp: J, m: Math) {
  Computes(pp, m) && (Balance(pp, m) == 0.0 || V(pp, "days_in_period") == 0.0 || TooBig(V(pp, "interest_earned") / Balance(pp, m))
  || TooBig(1.0 + Ratio(pp, m)) || TooBig(365.0 / V(pp, "days_in_period"))
  || TooBig(Times(m.fl(365.0 / V(pp, "days_in_period")), m.lg(m.fl(1.0 + Ratio(pp, m))))) || Power(pp, m) > 6243314768165359.0 / 8796093022208.0
  || TooBig(m.ex(Power(pp, m)) - 1.0) || TooBig(Times(100.0, m.fl(m.ex(Power(pp, m)) - 1.0))) || TooBig(Times(Apy(pp, m), 100.0))
  || (IsNum(pp, "disclosed_apy_earned") && TooBig(Apy(pp, m) - V(pp, "disclosed_apy_earned"))))
}
function When(on: bool, f: string): seq<string> { if on then [f] else [] }
function ExpInterest(pp: J): seq<string> { When(!IsNum(pp, "interest_earned"), "MISSING_INTEREST_EARNED") + When(V(pp, "interest_earned") < 0.0, "NEGATIVE_INTEREST_EARNED") }
function ExpDays(pp: J): seq<string> { When(!IsNum(pp, "days_in_period"), "MISSING_DAYS_IN_PERIOD") + When(IsNum(pp, "days_in_period") && !WholeDays(pp), "DAYS_NOT_INTEGER") + When(DaysOutOfRange(pp), "DAYS_IN_PERIOD_OUT_OF_RANGE") }
function ExpDisclosed(pp: J): seq<string> { When(!IsNum(pp, "disclosed_apy_earned"), "DISCLOSED_APY_ABSENT") + When(V(pp, "disclosed_apy_earned") < 0.0, "DISCLOSED_APY_NEGATIVE") }
function ExpBand(pp: J): seq<string> { When(!BandReadable(pp), "ACCURACY_BAND_INVALID") + When(BandOutOfRange(pp), "ACCURACY_BAND_OUT_OF_RANGE") }
function ExpSegments(pp: J, m: Math): seq<string> {
  When(HasSegs(pp) && |SegList(pp)| == 0, "SEGMENTS_EMPTY") + When(HasSegs(pp) && |SegList(pp)| > 512, "SEGMENTS_EXCEED_CEILING")
  + When(SegmentBad(pp, m), "SEGMENTS_INVALID") + When(Mismatch(pp, m), "SEGMENT_DAYS_MISMATCH") + When(FromSegments(pp, m) && IsNum(pp, "average_daily_balance"), "BALANCE_INPUT_OVERLAP")
}
function Expected(pp: J, m: Math): seq<string> {
  ExpInterest(pp) + ExpDays(pp) + ExpDisclosed(pp) + When(Special(pp), "SPECIAL_FORMULA_NOT_IMPLEMENTED") + ExpBand(pp) + ExpSegments(pp, m)
  + When(!HasSegs(pp) && !IsNum(pp, "average_daily_balance"), "MISSING_BALANCE_INPUT") + When(NonPositive(pp, m), "AVERAGE_DAILY_BALANCE_NONPOSITIVE")
}
function VerdictIs(pp: J, m: Math): string {
  if Computes(pp, m) && IsNum(pp, "disclosed_apy_earned") then (if Gap(pp, m) <= BandValue(pp) then "MATCHES" else "DIVERGES") else "INDETERMINATE"
}
lemma BigIs(x: real)
  ensures Big(x) <==> TooBig(x)
{
}
lemma Step(s: seq<J>, i: nat, bd: real, d: real, m: Math, x: real, y: real, t: real)
  requires i < |s|
  requires AsNum(Get(s[i], "balance")).Yes? && AsNum(Get(s[i], "balance")).v == x
  requires AsNum(Get(s[i], "days")).Yes? && AsNum(Get(s[i], "days")).v == y
  requires x >= 0.0 && Integral(y) && y >= 1.0 && t == Prod(x, y) && !Big(t) && !Big(bd + m.fl(t)) && !Big(d + y)
  ensures Walk(s, i, bd, d, m) == Walk(s, i + 1, m.fl(bd + m.fl(t)), m.fl(d + y), m)
{
}
lemma Last(s: seq<J>, i: nat, bd: real, d: real, m: Math, x: real, y: real, t: real)
  requires i < |s|
  requires AsNum(Get(s[i], "balance")).Yes? && AsNum(Get(s[i], "balance")).v == x
  requires AsNum(Get(s[i], "days")).Yes? && AsNum(Get(s[i], "days")).v == y
  requires x >= 0.0 && Integral(y) && y >= 1.0 && t == Prod(x, y) && (Big(t) || Big(bd + m.fl(t)) || Big(d + y))
  ensures Walk(s, i, bd, d, m) == Over(i)
{
}
lemma WalkIs(s: seq<J>, i: nat, m: Math)
  requires i <= |s| && FineBefore(s, i, m)
  ensures var w := Walk(s, i, Weighted(s, i, m), Days(s, i, m), m); (w.Sums? ==> FineBefore(s, |s|, m) && w.bd == Weighted(s, |s|, m) && w.d == Days(s, |s|, m))
  ensures var w := Walk(s, i, Weighted(s, i, m), Days(s, i, m), m); (w.Bad? ==> w.i < |s| && FineBefore(s, w.i, m) && !Entry(s[w.i]) && (w.days <==> BalanceOk(s[w.i])))
  ensures var w := Walk(s, i, Weighted(s, i, m), Days(s, i, m), m); (w.Over? ==> w.at < |s| && FineBefore(s, w.at, m) && Entry(s[w.at]) && Overruns(s, w.at, m))
  decreases |s| - i
{
  if i < |s| {
    var bal := AsNum(Get(s[i], "balance"));
    var n := AsNum(Get(s[i], "days"));
    assert bal.Yes? <==> IsNum(s[i], "balance");
    assert n.Yes? <==> IsNum(s[i], "days");
    assert bal.Yes? ==> bal.v == V(s[i], "balance");
    assert n.Yes? ==> n.v == V(s[i], "days");
    var bd := Weighted(s, i, m);
    var d := Days(s, i, m);
    if Fine(s, i, m) {
      assert !Overruns(s, i, m);
      var p := V(s[i], "balance") * V(s[i], "days");
      assert p == bal.v * n.v;
      BigIs(p); BigIs(bd + m.fl(p)); BigIs(d + V(s[i], "days"));
      var x := AsNum(Get(s[i], "balance")).v;
      var y := AsNum(Get(s[i], "days")).v;
      assert x >= 0.0;
      assert Integral(y);
      assert y >= 1.0;
      assert x * y == p;
      assert !Big(x * y);
      assert !Big(bd + m.fl(x * y));
      assert !Big(d + y);
      assert Prod(x, y) == p;
      Step(s, i, bd, d, m, x, y, p);
      assert FineBefore(s, i + 1, m);
      assert Weighted(s, i + 1, m) == m.fl(Weighted(s, i, m) + m.fl(bal.v * n.v));
      assert Days(s, i + 1, m) == m.fl(Days(s, i, m) + n.v);
      WalkIs(s, i + 1, m);
    } else {
      var w := Walk(s, i, bd, d, m);
      assert !Entry(s[i]) ==> w == Bad(i, BalanceOk(s[i]));
      if Entry(s[i]) {
        var p := V(s[i], "balance") * V(s[i], "days");
        assert p == bal.v * n.v;
        BigIs(p); BigIs(bd + m.fl(p)); BigIs(d + V(s[i], "days"));
        Last(s, i, bd, d, m, bal.v, n.v, p);
      }
    }
  }
}
lemma Outcomes(pp: J, m: Math)
  requires Walked(pp)
  ensures var w := Walk(SegList(pp), 0, 0.0, 0.0, m); (w.Sums? <==> AllFine(pp, m))
  ensures var w := Walk(SegList(pp), 0, 0.0, 0.0, m); (w.Bad? <==> SegmentBad(pp, m))
  ensures var w := Walk(SegList(pp), 0, 0.0, 0.0, m); (w.Over? <==> SegmentOverflow(pp, m))
  ensures var w := Walk(SegList(pp), 0, 0.0, 0.0, m); (w.Sums? ==> w.bd == Weighted(SegList(pp), |SegList(pp)|, m) && w.d == DayTotal(pp, m))
  ensures var w := Walk(SegList(pp), 0, 0.0, 0.0, m); (w.Bad? ==> w.i < |SegList(pp)| && (w.days <==> BalanceOk(SegList(pp)[w.i])))
{
  var s := SegList(pp);
  assert Weighted(s, 0, m) == 0.0 && Days(s, 0, m) == 0.0;
  WalkIs(s, 0, m);
  var w := Walk(s, 0, 0.0, 0.0, m);
  hide Walk, Fine, Entry, Overruns, BalanceOk, Weighted, Days;
  // There is only one first segment that fails.
  forall k | 0 <= k < |s| && FineBefore(s, k, m) && !Fine(s, k, m)
    ensures (w.Bad? && w.i == k) || (w.Over? && w.at == k)
  {
    if w.Bad? { assert !Fine(s, w.i, m) by { reveal Fine; } }
    if w.Over? { assert !Fine(s, w.at, m) by { reveal Fine; } }
    if w.Sums? { assert Fine(s, k, m); }
  }
  if SegmentBad(pp, m) {
    var k :| 0 <= k < |s| && FineBefore(s, k, m) && !Entry(s[k]);
    assert !Fine(s, k, m) by { reveal Fine; }
  }
  if SegmentOverflow(pp, m) {
    var k :| 0 <= k < |s| && FineBefore(s, k, m) && Entry(s[k]) && Overruns(s, k, m);
    assert !Fine(s, k, m) by { reveal Fine; }
  }
  if w.Over? { assert Entry(s[w.at]) && Overruns(s, w.at, m); }
  if w.Bad? { assert !Entry(s[w.i]); }
}
lemma SegmentsAre(pp: J, m: Math)
  ensures var r := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m); (r.Ovf? <==> SegmentOverflow(pp, m) || MeanOverflow(pp, m))
  ensures var r := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m); (r.Got? ==> (r.g.ok <==> HasBalance(pp, m)) && (r.g.adb.Yes? <==> HasBalance(pp, m)) && (r.g.adb.Yes? ==> r.g.adb.v == Balance(pp, m)))
  ensures var r := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m); (r.Got? ==> r.g.flags == ExpSegments(pp, m))
  ensures var r := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m); (r.Got? ==> |r.g.notes| == |r.g.flags| && r.g.used == (if AllFine(pp, m) then |SegList(pp)| else 0) && (r.g.sum.Yes? <==> AllFine(pp, m)) && (r.g.sum.Yes? ==> r.g.sum.v == DayTotal(pp, m)))
{
  if Walked(pp) { Outcomes(pp, m); }
}
lemma FlagList(pp: J, m: Math)
  requires Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).Got?
  ensures var g := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).g; InterestFlags(Echo(pp, "interest_earned")) + DaysFlags(Echo(pp, "days_in_period")) + DisclosedFlags(Echo(pp, "disclosed_apy_earned")) + Flag(Special(pp), "SPECIAL_FORMULA_NOT_IMPLEMENTED") + BandFlags(ReadBand(Get(pp, "accuracy_band_pp"))) + g.flags + MissingFlags(Get(pp, "balance_segments"), Echo(pp, "average_daily_balance")) + BalFlags(g.adb) == Expected(pp, m)
  ensures (ReadBand(Get(pp, "accuracy_band_pp")).value.Yes? <==> BandReadable(pp)) && (BandReadable(pp) ==> ReadBand(Get(pp, "accuracy_band_pp")).value.v == BandValue(pp))
{
  SegmentsAre(pp, m);
  hide Segments, ExpSegments;
  var g := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).g;
  var band := ReadBand(Get(pp, "accuracy_band_pp"));
  assert InterestFlags(Echo(pp, "interest_earned")) == ExpInterest(pp);
  assert DaysFlags(Echo(pp, "days_in_period")) == ExpDays(pp);
  assert DisclosedFlags(Echo(pp, "disclosed_apy_earned")) == ExpDisclosed(pp);
  assert BandFlags(band) == ExpBand(pp);
  assert g.flags == ExpSegments(pp, m);
  assert MissingFlags(Get(pp, "balance_segments"), Echo(pp, "average_daily_balance")) == When(!HasSegs(pp) && !IsNum(pp, "average_daily_balance"), "MISSING_BALANCE_INPUT");
  assert BalFlags(g.adb) == When(NonPositive(pp, m), "AVERAGE_DAILY_BALANCE_NONPOSITIVE");
}
lemma ManualCat(a: seq<string>, b: seq<string>)
  ensures Manual(a + b) <==> Manual(a) || Manual(b)
{
  if Manual(a) { var i :| 0 <= i < |a| && Refusing(a[i]); assert (a + b)[i] == a[i]; }
  if Manual(b) { var i :| 0 <= i < |b| && Refusing(b[i]); assert (a + b)[|a| + i] == b[i]; }
}
lemma ManualOne(on: bool, f: string)
  ensures Manual(When(on, f)) <==> on && Refusing(f)
{
  if on && Refusing(f) { assert When(on, f)[0] == f; }
}
lemma Reviews(pp: J, m: Math)
  ensures Manual(Expected(pp, m)) <==> Review(pp, m)
{
  ReviewParts(pp);
  ReviewSegments(pp, m);
  var miss := When(!HasSegs(pp) && !IsNum(pp, "average_daily_balance"), "MISSING_BALANCE_INPUT");
  var low := When(NonPositive(pp, m), "AVERAGE_DAILY_BALANCE_NONPOSITIVE");
  var special := When(Special(pp), "SPECIAL_FORMULA_NOT_IMPLEMENTED");
  ManualOne(!HasSegs(pp) && !IsNum(pp, "average_daily_balance"), "MISSING_BALANCE_INPUT");
  ManualOne(NonPositive(pp, m), "AVERAGE_DAILY_BALANCE_NONPOSITIVE");
  ManualOne(Special(pp), "SPECIAL_FORMULA_NOT_IMPLEMENTED");
  var a := ExpInterest(pp); var b := a + ExpDays(pp); var c := b + ExpDisclosed(pp); var d := c + special; var e := d + ExpBand(pp); var f := e + ExpSegments(pp, m); var g := f + miss;
  assert Expected(pp, m) == g + low;
  ManualCat(a, ExpDays(pp)); ManualCat(b, ExpDisclosed(pp)); ManualCat(c, special); ManualCat(d, ExpBand(pp)); ManualCat(e, ExpSegments(pp, m)); ManualCat(f, miss); ManualCat(g, low);
  hide Manual, ExpInterest, ExpDays, ExpDisclosed, ExpBand, ExpSegments, Expected, When;
}
lemma ReviewParts(pp: J)
  ensures Manual(ExpInterest(pp)) <==> !IsNum(pp, "interest_earned") || V(pp, "interest_earned") < 0.0
  ensures Manual(ExpDays(pp)) <==> !WholeDays(pp) || DaysOutOfRange(pp)
  ensures Manual(ExpDisclosed(pp)) <==> V(pp, "disclosed_apy_earned") < 0.0
  ensures Manual(ExpBand(pp)) <==> !BandReadable(pp) || BandOutOfRange(pp)
{
  var i1 := !IsNum(pp, "interest_earned"); var i2 := V(pp, "interest_earned") < 0.0;
  ManualOne(i1, "MISSING_INTEREST_EARNED"); ManualOne(i2, "NEGATIVE_INTEREST_EARNED"); ManualCat(When(i1, "MISSING_INTEREST_EARNED"), When(i2, "NEGATIVE_INTEREST_EARNED"));
  var d1 := !IsNum(pp, "days_in_period"); var d2 := IsNum(pp, "days_in_period") && !WholeDays(pp); var d3 := DaysOutOfRange(pp);
  ManualOne(d1, "MISSING_DAYS_IN_PERIOD"); ManualOne(d2, "DAYS_NOT_INTEGER"); ManualOne(d3, "DAYS_IN_PERIOD_OUT_OF_RANGE");
  ManualCat(When(d1, "MISSING_DAYS_IN_PERIOD"), When(d2, "DAYS_NOT_INTEGER")); ManualCat(When(d1, "MISSING_DAYS_IN_PERIOD") + When(d2, "DAYS_NOT_INTEGER"), When(d3, "DAYS_IN_PERIOD_OUT_OF_RANGE"));
  var s1 := !IsNum(pp, "disclosed_apy_earned"); var s2 := V(pp, "disclosed_apy_earned") < 0.0;
  ManualOne(s1, "DISCLOSED_APY_ABSENT"); ManualOne(s2, "DISCLOSED_APY_NEGATIVE"); ManualCat(When(s1, "DISCLOSED_APY_ABSENT"), When(s2, "DISCLOSED_APY_NEGATIVE"));
  var b1 := !BandReadable(pp); var b2 := BandOutOfRange(pp);
  ManualOne(b1, "ACCURACY_BAND_INVALID"); ManualOne(b2, "ACCURACY_BAND_OUT_OF_RANGE"); ManualCat(When(b1, "ACCURACY_BAND_INVALID"), When(b2, "ACCURACY_BAND_OUT_OF_RANGE"));
  hide Manual, When;
}
lemma ReviewSegments(pp: J, m: Math)
  ensures Manual(ExpSegments(pp, m)) <==> (HasSegs(pp) && (|SegList(pp)| == 0 || |SegList(pp)| > 512)) || SegmentBad(pp, m) || Mismatch(pp, m)
{
  var e := HasSegs(pp) && |SegList(pp)| == 0; var x := HasSegs(pp) && |SegList(pp)| > 512; var b := SegmentBad(pp, m); var mm := Mismatch(pp, m); var o := FromSegments(pp, m) && IsNum(pp, "average_daily_balance");
  var a1 := When(e, "SEGMENTS_EMPTY"); var a2 := When(x, "SEGMENTS_EXCEED_CEILING"); var a3 := When(b, "SEGMENTS_INVALID"); var a4 := When(mm, "SEGMENT_DAYS_MISMATCH"); var a5 := When(o, "BALANCE_INPUT_OVERLAP");
  assert ExpSegments(pp, m) == a1 + a2 + a3 + a4 + a5;
  ManualOne(e, "SEGMENTS_EMPTY"); ManualOne(x, "SEGMENTS_EXCEED_CEILING"); ManualOne(b, "SEGMENTS_INVALID"); ManualOne(mm, "SEGMENT_DAYS_MISMATCH"); ManualOne(o, "BALANCE_INPUT_OVERLAP");
  ManualCat(a1, a2); ManualCat(a1 + a2, a3); ManualCat(a1 + a2 + a3, a4); ManualCat(a1 + a2 + a3 + a4, a5);
  hide Manual, When, SegmentBad, Mismatch, FromSegments;
}
// The model's formula step, spelled out.
function Run(pp: J, m: Math): MClc {
  var segs := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m);
  if segs.Ovf? then COvf else
  var interest := Echo(pp, "interest_earned"); var days := Echo(pp, "days_in_period"); var disclosed := Echo(pp, "disclosed_apy_earned");
  var band := ReadBand(Get(pp, "accuracy_band_pp"));
  var direct := Echo(pp, "average_daily_balance");
  var g := segs.g;
  var flags := InterestFlags(interest) + DaysFlags(days) + DisclosedFlags(disclosed) + Flag(Special(pp), "SPECIAL_FORMULA_NOT_IMPLEMENTED") + BandFlags(band) + g.flags + MissingFlags(Get(pp, "balance_segments"), direct) + BalFlags(g.adb);
  Formula(!Manual(flags) && g.ok && BalFlags(g.adb) == [], interest, days, g.adb, disclosed, band.value, m)
}
lemma Parts(pp: J, m: Math)
  ensures Model(pp, m).Outside? <==> Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).Ovf? || Run(pp, m).COvf?
  ensures var o := Model(pp, m); o.Out? ==> Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).Got? && Run(pp, m).Done? && o.apy == Run(pp, m).c.apy && o.rounded == Run(pp, m).c.rounded && o.diff == Run(pp, m).c.diff && o.within == Run(pp, m).c.within && o.verdict == Run(pp, m).c.verdict
{
  hide Segments, Formula;
  assert AsNum(Get(pp, "days_in_period")) == Echo(pp, "days_in_period");
  assert AsNum(Get(pp, "average_daily_balance")) == Echo(pp, "average_daily_balance");
  assert Get(pp, "special_formula_declared") == Some(JBool(true)) <==> Special(pp);
}
lemma CoreFlags(pp: J, m: Math)
  requires Model(pp, m).Out?
  ensures Model(pp, m).warnings == Expected(pp, m) && (Model(pp, m).manual <==> Review(pp, m)) && |Model(pp, m).notes| == |Model(pp, m).warnings|
{
  SegmentsAre(pp, m);
  Parts(pp, m);
  FlagList(pp, m);
  Reviews(pp, m);
  hide Segments, Formula, Expected, Review;
  assert AsNum(Get(pp, "days_in_period")) == Echo(pp, "days_in_period");
  assert AsNum(Get(pp, "average_daily_balance")) == Echo(pp, "average_daily_balance");
  assert Get(pp, "special_formula_declared") == Some(JBool(true)) <==> Special(pp);
}
// Whether the formula runs at all.
lemma Ready(pp: J, m: Math)
  requires Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).Got?
  ensures Run(pp, m) == Formula(Computes(pp, m), Echo(pp, "interest_earned"), Echo(pp, "days_in_period"), Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).g.adb, Echo(pp, "disclosed_apy_earned"), ReadBand(Get(pp, "accuracy_band_pp")).value, m)
  ensures var g := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).g; Computes(pp, m) ==> IsNum(pp, "interest_earned") && IsNum(pp, "days_in_period") && g.adb.Yes? && g.adb.v == Balance(pp, m) && Balance(pp, m) > 0.0 && V(pp, "days_in_period") >= 1.0
  ensures Computes(pp, m) ==> ReadBand(Get(pp, "accuracy_band_pp")).value.Yes? && ReadBand(Get(pp, "accuracy_band_pp")).value.v == BandValue(pp)
{
  SegmentsAre(pp, m);
  FlagList(pp, m);
  Reviews(pp, m);
  hide Segments, Formula, Expected;
  assert Computes(pp, m) <==> !Review(pp, m) && HasBalance(pp, m);
}
// The arithmetic chain of the general formula.
lemma Arithmetic(pp: J, m: Math)
  requires Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).Got?
  ensures Run(pp, m).COvf? <==> FormulaOverflow(pp, m)
  ensures var r := Run(pp, m); r.Done? ==> (r.c.apy.Yes? <==> Computes(pp, m)) && (r.c.apy.Yes? ==> r.c.apy.v == Apy(pp, m) && r.c.rounded == Yes(Shown(pp, m), []))
  ensures var r := Run(pp, m); r.Done? ==> (r.c.diff.Yes? <==> Computes(pp, m) && IsNum(pp, "disclosed_apy_earned")) && (r.c.diff.Yes? ==> r.c.diff.v == Gap(pp, m))
  ensures var r := Run(pp, m); r.Done? ==> r.c.verdict == VerdictIs(pp, m) && r.c.within == (if !r.c.diff.Yes? then -1 else if Gap(pp, m) <= BandValue(pp) then 1 else 0)
{
  Ready(pp, m);
  hide Segments, Review, SegmentOverflow, Computes, Run;
  var g := Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).g;
  var band := ReadBand(Get(pp, "accuracy_band_pp")).value;
  assert Run(pp, m) == Formula(Computes(pp, m), Echo(pp, "interest_earned"), Echo(pp, "days_in_period"), g.adb, Echo(pp, "disclosed_apy_earned"), band, m);
  if Computes(pp, m) {
    assert Echo(pp, "interest_earned").Yes? && Echo(pp, "interest_earned").v == V(pp, "interest_earned");
    assert Echo(pp, "days_in_period").Yes? && Echo(pp, "days_in_period").v == V(pp, "days_in_period");
    assert IsNum(pp, "disclosed_apy_earned") <==> Echo(pp, "disclosed_apy_earned").Yes?;
    Chain(V(pp, "interest_earned"), Echo(pp, "days_in_period"), g.adb, Echo(pp, "disclosed_apy_earned"), band, Echo(pp, "interest_earned"), m);
    assert g.adb.v == Balance(pp, m) && band.v == BandValue(pp);
    assert m.fl(V(pp, "interest_earned") / g.adb.v) == Ratio(pp, m);
    assert m.fl(Times(m.fl(365.0 / V(pp, "days_in_period")), m.lg(m.fl(1.0 + Ratio(pp, m))))) == Power(pp, m);
    assert m.fl(Times(100.0, m.fl(m.ex(Power(pp, m)) - 1.0))) == Apy(pp, m);
  }
}
lemma Chain(i: real, days: Num, adb: Num, disclosed: Num, band: Num, interest: Num, m: Math)
  requires interest.Yes? && interest.v == i && days.Yes? && days.v >= 1.0 && adb.Yes? && adb.v > 0.0 && band.Yes?
  ensures var ratio := m.fl(i / adb.v); var k := m.fl(365.0 / days.v); var base := m.lg(m.fl(1.0 + ratio)); var p := m.fl(Times(k, base)); var apy := m.fl(Times(100.0, m.fl(m.ex(p) - 1.0))); var r := Formula(true, interest, days, adb, disclosed, band, m); (r.COvf? <==> TooBig(i / adb.v) || TooBig(1.0 + ratio) || TooBig(365.0 / days.v) || TooBig(Times(k, base)) || p > 6243314768165359.0 / 8796093022208.0 || TooBig(m.ex(p) - 1.0) || TooBig(Times(100.0, m.fl(m.ex(p) - 1.0))) || TooBig(Times(apy, 100.0)) || (disclosed.Yes? && TooBig(apy - disclosed.v)))
  ensures var ratio := m.fl(i / adb.v); var k := m.fl(365.0 / days.v); var base := m.lg(m.fl(1.0 + ratio)); var p := m.fl(Times(k, base)); var apy := m.fl(Times(100.0, m.fl(m.ex(p) - 1.0))); var r := Formula(true, interest, days, adb, disclosed, band, m); (r.Done? ==> r.c.apy == Yes(apy, []) && r.c.rounded == Yes(m.fl((m.fl(Times(apy, 100.0)) + 0.5).Floor as real / 100.0), []) && (r.c.diff.Yes? <==> disclosed.Yes?) && (disclosed.Yes? ==> var gap := m.fl(apy - disclosed.v); r.c.diff == Yes(if gap < 0.0 then -gap else gap, []) && r.c.within == (if r.c.diff.v <= band.v then 1 else 0) && r.c.verdict == (if r.c.diff.v <= band.v then "MATCHES" else "DIVERGES")) && (disclosed.No? ==> r.c.within == -1 && r.c.verdict == "INDETERMINATE"))
{
  var ratio := m.fl(i / adb.v); var k := m.fl(365.0 / days.v); var base := m.lg(m.fl(1.0 + ratio)); var p := m.fl(Times(k, base)); var apy := m.fl(Times(100.0, m.fl(m.ex(p) - 1.0)));
  BigIs(i / adb.v); BigIs(1.0 + ratio); BigIs(365.0 / days.v); BigIs(Times(k, base)); BigIs(m.ex(p) - 1.0); BigIs(Times(100.0, m.fl(m.ex(p) - 1.0))); BigIs(Times(apy, 100.0));
  assert Times(k, base) == Prod(k, base) && Times(100.0, m.fl(m.ex(p) - 1.0)) == Prod(100.0, m.fl(m.ex(p) - 1.0)) && Times(apy, 100.0) == Prod(apy, 100.0);
  if disclosed.Yes? { BigIs(apy - disclosed.v); }
}
lemma CoreOutside(pp: J, m: Math)
  ensures Model(pp, m).Outside? <==> SegmentOverflow(pp, m) || MeanOverflow(pp, m) || FormulaOverflow(pp, m)
{
  SegmentsAre(pp, m);
  Parts(pp, m);
  if Segments(Get(pp, "balance_segments"), Echo(pp, "days_in_period"), Echo(pp, "average_daily_balance"), m).Got? {
    Arithmetic(pp, m);
  } else {
    assert SegmentOverflow(pp, m) || MeanOverflow(pp, m);
  }
  hide Segments, Run, Review, Expected, SegmentOverflow, MeanOverflow, FormulaOverflow, Model;
}
lemma Verdicts(pp: J, m: Math)
  requires Model(pp, m).Out?
  ensures var o := Model(pp, m); o.verdict == VerdictIs(pp, m) && (o.apy.Yes? <==> Computes(pp, m)) && (o.apy.Yes? ==> o.apy.v == Apy(pp, m) && o.rounded == Yes(Shown(pp, m), []))
  ensures var o := Model(pp, m); (o.diff.Yes? <==> Computes(pp, m) && IsNum(pp, "disclosed_apy_earned")) && (o.diff.Yes? ==> o.diff.v == Gap(pp, m))
  ensures var o := Model(pp, m); o.within == (if !o.diff.Yes? then -1 else if Gap(pp, m) <= BandValue(pp) then 1 else 0)
{
  Parts(pp, m);
  Arithmetic(pp, m);
  hide Model, Run, Computes, Gap, Apy, Shown, VerdictIs, Segments;
}
lemma Named(v: string)
  requires v == "MATCHES" || v == "DIVERGES" || v == "INDETERMINATE"
  ensures VerdictFlag(v) == "APY_EARNED_RECOMPUTE_" + v
{
  assert "APY_EARNED_RECOMPUTE_" + "MATCHES" == "APY_EARNED_RECOMPUTE_MATCHES";
  assert "APY_EARNED_RECOMPUTE_" + "DIVERGES" == "APY_EARNED_RECOMPUTE_DIVERGES";
  assert "APY_EARNED_RECOMPUTE_" + "INDETERMINATE" == "APY_EARNED_RECOMPUTE_INDETERMINATE";
}
lemma Rest(pp: J, m: Math)
  requires Model(pp, m).Out?
  ensures var o := Model(pp, m); o.interest == Echo(pp, "interest_earned") && o.days == Echo(pp, "days_in_period") && o.direct == Echo(pp, "average_daily_balance") && o.disclosed == Echo(pp, "disclosed_apy_earned") && (o.special <==> Special(pp))
  ensures var o := Model(pp, m); (o.band.Yes? <==> BandReadable(pp)) && (o.band.Yes? ==> o.band.v == BandValue(pp))
  ensures var o := Model(pp, m); (o.prov.Prov? <==> BandGiven(pp) && BandSource(pp).JObj? && IsNum(BandSource(pp), "value"))
  ensures var o := Model(pp, m); o.prov.Prov? ==> o.prov == Prov(Str(BandSource(pp), "effective_from"), Str(BandSource(pp), "effective_to"), Str(BandSource(pp), "source"), Str(BandSource(pp), "source_digest"))
  ensures var o := Model(pp, m); (o.adb.Yes? <==> HasBalance(pp, m)) && (o.adb.Yes? ==> o.adb.v == Balance(pp, m))
  ensures var o := Model(pp, m); o.used == (if AllFine(pp, m) then |SegList(pp)| else 0) && (o.sum.Yes? <==> AllFine(pp, m)) && (o.sum.Yes? ==> o.sum.v == DayTotal(pp, m))
  ensures var o := Model(pp, m); o.flags == o.warnings + ["APY_EARNED_RECOMPUTE_" + o.verdict] + When(o.manual, "MANUAL_REVIEW_REQUIRED")
{
  SegmentsAre(pp, m);
  Parts(pp, m);
  FlagList(pp, m);
  Arithmetic(pp, m);
  assert Model(pp, m).verdict == VerdictIs(pp, m);
  Named(Model(pp, m).verdict);
  hide Segments, Formula, Run, Expected, Review, Computes, VerdictIs, Gap, Apy, Shown, VerdictFlag;
  assert AsNum(Get(pp, "days_in_period")) == Echo(pp, "days_in_period");
  assert AsNum(Get(pp, "average_daily_balance")) == Echo(pp, "average_daily_balance");
  assert Get(pp, "special_formula_declared") == Some(JBool(true)) <==> Special(pp);
}
method TwinCompute(pp: J, m: Math) returns (o: Out)
  ensures o.Outside? <==> SegmentOverflow(pp, m) || MeanOverflow(pp, m) || FormulaOverflow(pp, m)
  ensures o.Out? ==> o.interest == Echo(pp, "interest_earned") && o.days == Echo(pp, "days_in_period")
  ensures o.Out? ==> o.direct == Echo(pp, "average_daily_balance") && o.disclosed == Echo(pp, "disclosed_apy_earned")
  ensures o.Out? ==> (o.band.Yes? <==> BandReadable(pp)) && (o.band.Yes? ==> o.band.v == BandValue(pp))
  ensures o.Out? ==> (o.prov.Prov? <==> BandGiven(pp) && BandSource(pp).JObj? && IsNum(BandSource(pp), "value"))
  ensures o.Out? && o.prov.Prov? ==> o.prov == Prov(Str(BandSource(pp), "effective_from"), Str(BandSource(pp), "effective_to"), Str(BandSource(pp), "source"), Str(BandSource(pp), "source_digest"))
  ensures o.Out? ==> (o.adb.Yes? <==> HasBalance(pp, m)) && (o.adb.Yes? ==> o.adb.v == Balance(pp, m))
  ensures o.Out? ==> o.used == (if AllFine(pp, m) then |SegList(pp)| else 0)
  ensures o.Out? ==> (o.sum.Yes? <==> AllFine(pp, m)) && (o.sum.Yes? ==> o.sum.v == DayTotal(pp, m))
  ensures o.Out? ==> o.warnings == Expected(pp, m) && |o.notes| == |o.warnings|
  ensures o.Out? ==> (o.manual <==> Review(pp, m))
  ensures o.Out? ==> (o.special <==> Special(pp))
  ensures o.Out? ==> (o.apy.Yes? <==> Computes(pp, m)) && (o.apy.Yes? ==> o.apy.v == Apy(pp, m))
  ensures o.Out? ==> (o.apy.Yes? ==> o.rounded.Yes? && o.rounded.v == Shown(pp, m))
  ensures o.Out? ==> (o.diff.Yes? <==> Computes(pp, m) && IsNum(pp, "disclosed_apy_earned")) && (o.diff.Yes? ==> o.diff.v == Gap(pp, m))
  ensures o.Out? ==> o.within == (if !o.diff.Yes? then -1 else if Gap(pp, m) <= BandValue(pp) then 1 else 0)
  ensures o.Out? ==> o.verdict == VerdictIs(pp, m)
  ensures o.Out? ==> o.flags == o.warnings + ["APY_EARNED_RECOMPUTE_" + o.verdict] + When(Review(pp, m), "MANUAL_REVIEW_REQUIRED")
{
  o := Model(pp, m);
  CoreOutside(pp, m);
  if o.Out? { CoreFlags(pp, m); Verdicts(pp, m); Rest(pp, m); }
}
method AssertSpec(pp: J, m: Math) {
  hide *;
  var o := TwinCompute(pp, m);
  assert o.Outside? <==> SegmentOverflow(pp, m) || MeanOverflow(pp, m) || FormulaOverflow(pp, m);
  assert o.Out? ==> o.interest == Echo(pp, "interest_earned") && o.days == Echo(pp, "days_in_period");
  assert o.Out? ==> o.direct == Echo(pp, "average_daily_balance") && o.disclosed == Echo(pp, "disclosed_apy_earned");
  assert o.Out? ==> (o.band.Yes? <==> BandReadable(pp)) && (o.band.Yes? ==> o.band.v == BandValue(pp));
  assert o.Out? ==> (o.prov.Prov? <==> BandGiven(pp) && BandSource(pp).JObj? && IsNum(BandSource(pp), "value"));
  assert o.Out? && o.prov.Prov? ==> o.prov == Prov(Str(BandSource(pp), "effective_from"), Str(BandSource(pp), "effective_to"), Str(BandSource(pp), "source"), Str(BandSource(pp), "source_digest"));
  assert o.Out? ==> (o.adb.Yes? <==> HasBalance(pp, m)) && (o.adb.Yes? ==> o.adb.v == Balance(pp, m));
  assert o.Out? ==> o.used == (if AllFine(pp, m) then |SegList(pp)| else 0);
  assert o.Out? ==> (o.sum.Yes? <==> AllFine(pp, m)) && (o.sum.Yes? ==> o.sum.v == DayTotal(pp, m));
  assert o.Out? ==> o.warnings == Expected(pp, m) && |o.notes| == |o.warnings|;
  assert o.Out? ==> (o.manual <==> Review(pp, m));
  assert o.Out? ==> (o.special <==> Special(pp));
  assert o.Out? ==> (o.apy.Yes? <==> Computes(pp, m)) && (o.apy.Yes? ==> o.apy.v == Apy(pp, m));
  assert o.Out? ==> (o.apy.Yes? ==> o.rounded.Yes? && o.rounded.v == Shown(pp, m));
  assert o.Out? ==> (o.diff.Yes? <==> Computes(pp, m) && IsNum(pp, "disclosed_apy_earned")) && (o.diff.Yes? ==> o.diff.v == Gap(pp, m));
  assert o.Out? ==> o.within == (if !o.diff.Yes? then -1 else if Gap(pp, m) <= BandValue(pp) then 1 else 0);
  assert o.Out? ==> o.verdict == VerdictIs(pp, m);
  assert o.Out? ==> o.flags == o.warnings + ["APY_EARNED_RECOMPUTE_" + o.verdict] + When(Review(pp, m), "MANUAL_REVIEW_REQUIRED");
}
lemma ExampleRules()
{
  assert YearDays == 365;
  assert Refusing("SEGMENTS_EMPTY") && !Refusing("DISCLOSED_APY_ABSENT") && !Refusing("BALANCE_INPUT_OVERLAP");
  assert NatStr(0) == [48] && NatStr(9) == [57] && NatStr(10) == [49, 48] && NatStr(512) == [53, 49, 50];
}
lemma ExampleBounds()
{
  assert DaysFlags(Yes(366.0, [])) == [] && DaysFlags(Yes(367.0, [])) == ["DAYS_IN_PERIOD_OUT_OF_RANGE"];
  assert DaysFlags(Yes(1.0, [])) == [] && DaysFlags(Yes(0.0, [])) == ["DAYS_IN_PERIOD_OUT_OF_RANGE"];
  assert Big(Huge) && !Big(Huge - 1.0) && Big(-Huge);
}
