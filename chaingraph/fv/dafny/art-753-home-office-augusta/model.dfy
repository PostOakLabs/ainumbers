// Dafny model of compute() for art-753-home-office-augusta (its output_payload).
// policy_parameters is one JSON value; an absent value is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel
// works in doubles; the model takes the same steps in exact arithmetic (see the notes on rounding).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Err = Err(code: seq<int>, field: seq<int>, kind: seq<int>)
datatype FB = FB(field: seq<int>, fb: J, raw: J)
datatype MS = NoS | S(s: seq<int>)
datatype Out =
  | Typed(reason: seq<int>, hoE: MS, augE: MS, fallback: seq<FB>, flags: seq<seq<int>>, notes: seq<seq<int>>)
  | NonFinite(reason: seq<int>, hoE: MS, augE: MS, fallback: seq<FB>, flags: seq<seq<int>>, notes: seq<seq<int>>)
  | Valid(hoE: MS, augE: MS, fallback: seq<FB>, flags: seq<seq<int>>, notes: seq<seq<int>>,
          office: real, home: real, bu: real, gross: real, days: real, rate: real, corp: real, owner: real,
          totalExp: real, regBefore: real, reg: real, simpBefore: real, simp: real, selectable: bool, simpWins: bool,
          best: real, meth: seq<int>, totalRental: real, qualifies: bool, augFree: real, augCorp: real, augBen: real,
          augBenOwner: real, hoBen: real, comb: real, combOwner: real)

// Text written in the model as a string literal, as UTF-16 code units (every non-ASCII unit is written as an escape).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const NOTE1: seq<int> := U("\U{00A7}280A(g) has two conditions: the dwelling unit must be \"used during the taxable year by the taxpayer as a residence\" AND \"actually rented for less than 15 days during the taxable year\" (26 U.S.C. \U{00A7}280A(g), fetched 2026-10-06). This node tests only the day count \U{2014} no input records residence status \U{2014} so qualifies_280a_g_day_test is a day-count test, not a \U{00A7}280A(g) determination.")
const NOTE2: seq<int> := U("rental_days is the count you plan to rent (Apex #139 control label: \"Days You Plan to Rent to Business\"); \U{00A7}280A(g) tests days \"actually rented\". A plan is not an actual rental; the statutory test is retrospective and this node reads no calendar.")
const NOTE3: seq<int> := U("gross_business_income_usd is a free-standing whole-business figure. Rev. Proc. 2013-13 \U{00A7}2.06 states the \U{00A7}280A(c)(5) limitation as \"the gross income derived from that use for the taxable year reduced by (1) the deductions allocable to the use that are allowable for the taxable year whether or not the unit is used as described in \U{00A7}280A(c)(1) through (4) \U{2026} and (2) the allowable trade or business expenses that are not allocable to the use of the dwelling unit\"; \U{00A7}4.08(2) restates it for the safe harbor. No Form 8829 mechanic is modelled, so the cap's scope is unverified.")
const NOTE4: seq<int> := U("entity_type_ho=scorp: an S-corp owner-employee's home-office deduction runs through an accountable plan (26 U.S.C. \U{00A7}62(a)(2)(A)); Rev. Proc. 2013-13 \U{00A7}4.02 withholds the safe-harbor method from \"an employee with a home office if the employee receives advances, allowances, or reimbursements for expenses related to the qualified business use of the employee's home under a reimbursement or other expense allowance arrangement (as defined in \U{00A7}1.62-2) with his or her employer\". The simplified method is therefore computed but not selectable here, and the regular method is the only candidate (DIFFERS-04).")
const NOTE5: seq<int> := U("entity_type_aug=scorp with rental_days<=14: the owner excludes the rental income under \U{00A7}280A(g)(2) and the corporation books the rent deduction. CAUTION: \U{00A7}280A(g)(1) says \"no deduction otherwise allowable under this chapter because of the rental use of such dwelling unit shall be allowed\" \U{2014} on its face that bars this very deduction; practitioners split on whether the S-corp deduction survives. The figure is retained from Apex #139 and flagged, not endorsed (DIFFERS-06; OPEN QUESTION 1 in APEXPORT-139-REPORT.md).")
const NOTE6: seq<int> := U("rental_days>14: the \U{00A7}280A(g) exclusion is lost \U{2014} all rental income is taxable (26 U.S.C. \U{00A7}280A(g)); the S-corp deduction for the rental use is also lost.")
const NOTE7: seq<int> := U("entity_type_aug=soleProp: renting your own home to yourself has no separate entity to pay or deduct the rent; only the \U{00A7}280A(g)(2) income exclusion (when qualifying) is at stake.")
const NOTE8: seq<int> := U("business-use fraction above 50%: Apex #139 warns that the IRS scrutinizes home-office deductions above ~50%; no official text fetched this run states a 50% threshold (UNGROUNDED) \U{2014} the operative tests are exclusive regular use and the principal-place-of-business test (26 U.S.C. \U{00A7}280A(c)(1)).")
const NOTE9: seq<int> := U("other_home_expenses_usd is a single bucket whose Apex #139 hint lists \"Insurance, repairs, depreciation (optional)\"; a taxpayer using the safe harbor method \"cannot deduct any depreciation (including any additional first-year depreciation) or \U{00A7}179 expense for the portion of the home that is used in a qualified business use\" (Rev. Proc. 2013-13 \U{00A7}4.06), so a depreciation-bearing bucket distorts the regular-vs-simplified comparison.")
const NOTE10: seq<int> := U("gross-income cap applied to the simplified method (DIFFERS-01): IRS Topic 509 \U{2014} \"Regardless of the method used to compute the deduction, you may not deduct business expenses in excess of the gross income limitation.\"")
const NOTE11: seq<int> := U("a 0% rate entry collapsed to the Apex #139 default (corp 37% / owner 32%): the (+value/100)||default idiom treats 0 as falsy, so an explicit 0% cannot be expressed (comparators C12/C13).")
const NOTE12: seq<int> := U("rental_days is fractional; \U{00A7}280A(g) speaks in days and Apex #139 has no integrality test (no rounding rule is invented here \U{2014} UNGROUNDED either way).")
const NOTE13: seq<int> := U("negative input(s) passed through unclamped: Apex #139 has no lower-bound comparator (REPORT ITEM \U{2014} no official value to pick); the published best method is negative.")
const NONFIN_NOTE: seq<int> := U("One or more inputs are non-finite after Apex coercion; refused per the I-JSON guard (RFC 8785 \U{00A7}3.2.2.3). Apex #139 would propagate NaN/Infinity into every derived figure (DIFFERS-07).")
const TPRE: seq<int> := U("Input refused before any arithmetic: ")
const TPOST: seq<int> := U(". Apex #139 fallbacks apply only to a missing (null or undefined) numeric, never to a wrong type; the entity selectors accept exactly \"soleProp\" or \"scorp\".")

const SOLE: seq<int> := U("soleProp")
const SCORP: seq<int> := U("scorp")
const EMPTY: seq<int> := U("(empty control)")
const AUTO: seq<int> := U("auto-derive office_sq_ft / home_sq_ft")
const REFUSED: seq<int> := U("ART753_INPUT_REFUSED")
const NONFIN: seq<int> := U("REFUSED_NON_FINITE_INPUT")
const NOTOBJ: seq<int> := U("REFUSED_INPUT_NOT_OBJECT")
// The smallest exact quotient that a double division rounds to Infinity: 2^1024 - 2^970.
const BIG: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const K_OFF: seq<int> := U("office_sq_ft")
const K_HOME: seq<int> := U("home_sq_ft")
const K_BU: seq<int> := U("business_use_pct")
const K_RENT: seq<int> := U("annual_rent_usd")
const K_UTIL: seq<int> := U("utilities_usd")
const K_OTHER: seq<int> := U("other_home_expenses_usd")
const K_GROSS: seq<int> := U("gross_business_income_usd")
const K_DAYS: seq<int> := U("rental_days")
const K_RATE: seq<int> := U("daily_rental_rate_usd")
const K_CORP: seq<int> := U("corp_tax_rate_pct")
const K_OWNER: seq<int> := U("owner_marginal_rate_pct")
const K_HO: seq<int> := U("entity_type_ho")
const K_AUG: seq<int> := U("entity_type_aug")
// The refusal codes, each 'REFUSED_WRONG_TYPE_' + f.toUpperCase() (or the entity code) written out. Errors checks the fields in
// ART753_NUMERIC_FIELDS order, then the two entities.
const C_OFF: seq<int> := U("REFUSED_WRONG_TYPE_OFFICE_SQ_FT")
const C_HOME: seq<int> := U("REFUSED_WRONG_TYPE_HOME_SQ_FT")
const C_BU: seq<int> := U("REFUSED_WRONG_TYPE_BUSINESS_USE_PCT")
const C_RENT: seq<int> := U("REFUSED_WRONG_TYPE_ANNUAL_RENT_USD")
const C_UTIL: seq<int> := U("REFUSED_WRONG_TYPE_UTILITIES_USD")
const C_OTHER: seq<int> := U("REFUSED_WRONG_TYPE_OTHER_HOME_EXPENSES_USD")
const C_GROSS: seq<int> := U("REFUSED_WRONG_TYPE_GROSS_BUSINESS_INCOME_USD")
const C_DAYS: seq<int> := U("REFUSED_WRONG_TYPE_RENTAL_DAYS")
const C_RATE: seq<int> := U("REFUSED_WRONG_TYPE_DAILY_RENTAL_RATE_USD")
const C_CORP: seq<int> := U("REFUSED_WRONG_TYPE_CORP_TAX_RATE_PCT")
const C_OWNER: seq<int> := U("REFUSED_WRONG_TYPE_OWNER_MARGINAL_RATE_PCT")
const C_HO: seq<int> := U("REFUSED_ENTITY_TYPE_HO_NOT_ALLOWED")
const C_AUG: seq<int> := U("REFUSED_ENTITY_TYPE_AUG_NOT_ALLOWED")
const F1: seq<int> := U("ART753_280A_G_RESIDENCE_CONDITION_UNTESTED")
const F2: seq<int> := U("ART753_PLANNED_NOT_ACTUAL_RENTAL_DAYS")
const F3: seq<int> := U("ART753_GROSS_INCOME_SCOPE_UNVERIFIED")
const F4: seq<int> := U("ART753_SIMPLIFIED_METHOD_WITH_NON_SCHEDULE_A_EXPENSE_BUCKET")
const F5: seq<int> := U("ART753_HIGH_BUSINESS_USE_HEURISTIC_UNGROUNDED")
const F6: seq<int> := U("ART753_SIMPLIFIED_AND_REGULAR_DISAGREE_FOR_S_CORP_EMPLOYEE")
const F7: seq<int> := U("ART753_CORP_DEDUCTION_BARRED_TEXT_280A_G_1")
const F8: seq<int> := U("ART753_RENTAL_DAYS_NOT_A_WHOLE_DAY")
const F9: seq<int> := U("ART753_ZERO_RATE_COLLAPSED_TO_DEFAULT")
const F10: seq<int> := U("ART753_NEGATIVE_INPUT_PUBLISHED")

// ---- The model ----

function Get(m: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |m| {
  if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Get(m[1..], k)
}
predicate Nullish(v: Opt) { v.None? || v.v.JNull? }
function N(v: Opt): real { if v.Some? && v.v.JNum? then v.v.r else 0.0 }
// typeof as the kernel names it, with an array named "array".
function TypeOf(v: J): seq<int> {
  match v
  case JArr(_) => U("array")
  case JStr(_) => U("string")
  case JBool(_) => U("boolean")
  case JNum(_) => U("number")
  case _ => U("object")
}
// One numeric member: wrong when present, not null and not a number.
function NumErr(m: seq<(seq<int>, J)>, k: seq<int>, code: seq<int>): seq<Err> {
  var v := Get(m, k);
  if !Nullish(v) && !v.v.JNum? then [Err(code, k, U("expected_number_or_absent_got_") + TypeOf(v.v))] else []
}
predicate Allowed(v: Opt) { v.Some? && v.v.JStr? && (v.v.s == SOLE || v.v.s == SCORP) }
function EntErr(m: seq<(seq<int>, J)>, f: seq<int>, code: seq<int>): seq<Err> {
  var v := Get(m, f);
  if Allowed(v) then []
  else [Err(code, f, U("expected_one_of_soleProp_scorp_got_")
            + (if Nullish(v) then U("absent_or_null") else if v.v.JArr? then U("array") else if v.v.JStr? then U("other_string") else TypeOf(v.v)))]
}
function Errors(pp: Opt): seq<Err> {
  if !(pp.Some? && pp.v.JObj?) then [Err(NOTOBJ, U("(input)"), U("not_an_object"))]
  else
    var m := pp.v.o;
    NumErr(m, K_OFF, C_OFF) + NumErr(m, K_HOME, C_HOME) + NumErr(m, K_BU, C_BU) + NumErr(m, K_RENT, C_RENT) + NumErr(m, K_UTIL, C_UTIL)
    + NumErr(m, K_OTHER, C_OTHER) + NumErr(m, K_GROSS, C_GROSS) + NumErr(m, K_DAYS, C_DAYS) + NumErr(m, K_RATE, C_RATE)
    + NumErr(m, K_CORP, C_CORP) + NumErr(m, K_OWNER, C_OWNER) + EntErr(m, K_HO, C_HO) + EntErr(m, K_AUG, C_AUG)
}
function ErrText(e: Err): seq<int> { e.field + U(" (") + e.code + U(", ") + e.kind + U(")") }
function Join(es: seq<Err>): seq<int> decreases |es| {
  if |es| == 0 then [] else if |es| == 1 then ErrText(es[0]) else ErrText(es[0]) + U("; ") + Join(es[1..])
}
function EchoE(pp: Opt, k: seq<int>): MS {
  if pp.Some? && pp.v.JObj? && Allowed(Get(pp.v.o, k)) then S(Get(pp.v.o, k).v.s) else NoS
}

// Apex's `+v || fallback` and `+v / 100 || fallback` on a number or an absent value.
function NumOr(v: Opt, fb: real): real { if N(v) == 0.0 then fb else N(v) }
function PctOr(v: Opt, fb: real): real { if N(v) / 100.0 == 0.0 then fb else N(v) / 100.0 }
function FbNum(v: Opt, k: seq<int>, fb: real): seq<FB> {
  if N(v) == 0.0 then [FB(k, JNum(fb), if Nullish(v) then JStr(EMPTY) else v.v)] else []
}
function FbPct(v: Opt, k: seq<int>, fb: real): seq<FB> {
  if N(v) / 100.0 == 0.0 then [FB(k, JNum(fb), if Nullish(v) then JStr(EMPTY) else v.v)] else []
}
opaque function Mul(a: real, b: real): real { a * b }
function Min(a: real, b: real): real { if a <= b then a else b }
function Max(a: real, b: real): real { if a >= b then a else b }
function Abs(x: real): real { if x < 0.0 then -x else x }
predicate IsInt(r: real) { r.Floor as real == r }

opaque function Compute(pp: Opt): Out {
  var errs := Errors(pp);
  if |errs| > 0 then Typed(errs[0].code, EchoE(pp, K_HO), EchoE(pp, K_AUG), [], [REFUSED], [TPRE + Join(errs) + TPOST])
  else
    var m := pp.v.o;
    var off := NumOr(Get(m, K_OFF), 0.0);
    var home := NumOr(Get(m, K_HOME), 1.0);
    var buv := Get(m, K_BU);
    var fbs := FbNum(Get(m, K_OFF), K_OFF, 0.0) + FbNum(Get(m, K_HOME), K_HOME, 1.0)
      + (if Nullish(buv) then [FB(K_BU, JStr(AUTO), JStr(EMPTY))] else [])
      + FbNum(Get(m, K_RENT), K_RENT, 0.0) + FbNum(Get(m, K_UTIL), K_UTIL, 0.0) + FbNum(Get(m, K_OTHER), K_OTHER, 0.0)
      + FbNum(Get(m, K_GROSS), K_GROSS, 0.0) + FbNum(Get(m, K_DAYS), K_DAYS, 0.0) + FbNum(Get(m, K_RATE), K_RATE, 0.0)
      + FbPct(Get(m, K_CORP), K_CORP, 0.37) + FbPct(Get(m, K_OWNER), K_OWNER, 0.32);
    if Nullish(buv) && Abs(off / home) >= BIG then NonFinite(NONFIN, EchoE(pp, K_HO), EchoE(pp, K_AUG), fbs, [REFUSED], [NONFIN_NOTE])
    else
      Calc(EchoE(pp, K_HO), EchoE(pp, K_AUG), fbs, off, home, if Nullish(buv) then off / home else N(buv) / 100.0,
           NumOr(Get(m, K_RENT), 0.0), NumOr(Get(m, K_UTIL), 0.0), NumOr(Get(m, K_OTHER), 0.0), NumOr(Get(m, K_GROSS), 0.0),
           NumOr(Get(m, K_DAYS), 0.0), NumOr(Get(m, K_RATE), 0.0), PctOr(Get(m, K_CORP), 0.37), PctOr(Get(m, K_OWNER), 0.32),
           N(Get(m, K_CORP)) == 0.0 || N(Get(m, K_OWNER)) == 0.0)
}

opaque function FlagsOf(ho: seq<int>, aug: seq<int>, off: real, home: real, bu: real, rent: real, util: real, other: real, gross: real,
                        days: real, rate: real, rateFb: bool, regB: real, simpB: real): seq<seq<int>> {
  var augS := aug == SCORP && days <= 14.0;
  var neg := off < 0.0 || home < 0.0 || rent < 0.0 || util < 0.0 || other < 0.0 || gross < 0.0 || days < 0.0 || rate < 0.0;
  (if days > 0.0 then [F1, F2] else []) + (if regB != 0.0 || simpB != 0.0 then [F3] else [])
    + (if other != 0.0 then [F4] else []) + (if bu > 0.5 then [F5] else []) + (if ho == SCORP && simpB >= regB then [F6] else [])
    + (if augS then [F7] else []) + (if !IsInt(days) then [F8] else []) + (if rateFb then [F9] else []) + (if neg then [F10] else [])
}
opaque function NotesOf(ho: seq<int>, aug: seq<int>, off: real, home: real, bu: real, rent: real, util: real, other: real, gross: real,
                        days: real, rate: real, rateFb: bool, simpB: real): seq<seq<int>> {
  var augS := aug == SCORP && days <= 14.0;
  var q := days <= 14.0;
  var neg := off < 0.0 || home < 0.0 || rent < 0.0 || util < 0.0 || other < 0.0 || gross < 0.0 || days < 0.0 || rate < 0.0;
  [NOTE1, NOTE2, NOTE3] + (if ho == SCORP then [NOTE4] else []) + (if augS then [NOTE5] else [])
    + (if aug == SCORP && !q then [NOTE6] else []) + (if aug == SOLE then [NOTE7] else []) + (if bu > 0.5 then [NOTE8] else [])
    + (if other != 0.0 then [NOTE9] else []) + (if simpB > gross then [NOTE10] else []) + (if rateFb then [NOTE11] else [])
    + (if !IsInt(days) then [NOTE12] else []) + (if neg then [NOTE13] else [])
}

opaque function Calc(hoE: MS, augE: MS, fbs: seq<FB>, off: real, home: real, bu: real, rent: real, util: real, other: real, gross: real,
              days: real, rate: real, corp: real, owner: real, rateFb: bool): Out {
  var ho := if hoE.S? then hoE.s else [];
  var aug := if augE.S? then augE.s else [];
  var totalExp := rent + util + other;
  var regB := Mul(totalExp, bu);
  var reg := Min(regB, gross);
  var simpB := Min(off, 300.0) * 5.0;
  var simp := Min(simpB, gross);
  var sel := ho != SCORP;
  var best := if sel then Max(reg, simp) else reg;
  var meth := if sel then (if reg >= simp then U("Regular") else U("Simplified")) else U("Regular");
  var totalRental := Mul(days, rate);
  var q := days <= 14.0;
  var augS := aug == SCORP && q;
  var augBen := if augS then Mul(totalRental, corp) else 0.0;
  var augBenOwner := if augS then Mul(totalRental, owner) else 0.0;
  var hoBen := Mul(best, owner);
  var flags := FlagsOf(ho, aug, off, home, bu, rent, util, other, gross, days, rate, rateFb, regB, simpB);
  var notes := NotesOf(ho, aug, off, home, bu, rent, util, other, gross, days, rate, rateFb, simpB);
  Valid(hoE, augE, fbs, flags, notes, off, home, bu, gross, days, rate, corp, owner, totalExp, regB, reg, simpB, simp, sel, simpB >= regB,
        best, meth, totalRental, q, if q then totalRental else 0.0, if augS then totalRental else 0.0, augBen, augBenOwner,
        hoBen, hoBen + augBen, hoBen + augBenOwner)
}

// ---- Specification helpers, written apart from the model's functions ----

opaque function SFind(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 != k then SFind(ps[1..], k) else Some(ps[0].1)
}
predicate SObj(pp: Opt) { pp.Some? && pp.v.JObj? }
function SF(pp: Opt, k: seq<int>): Opt { if SObj(pp) then SFind(pp.v.o, k) else None }
predicate SNull(pp: Opt, k: seq<int>) { SF(pp, k) == None || SF(pp, k) == Some(JNull) }
function SV(pp: Opt, k: seq<int>): real { match SF(pp, k) case Some(JNum(r)) => r case _ => 0.0 }
function STy(v: J): seq<int> { if v.JNum? then U("number") else if v.JBool? then U("boolean") else if v.JStr? then U("string") else if v.JArr? then U("array") else U("object") }
// A numeric member is wrong when present, not null and not a number.
function SNE(pp: Opt, k: seq<int>, code: seq<int>): seq<Err> {
  if SNull(pp, k) || SF(pp, k).v.JNum? then [] else [Err(code, k, U("expected_number_or_absent_got_") + STy(SF(pp, k).v))]
}
// An entity member is wrong unless it is exactly the text soleProp or scorp.
function SEE(pp: Opt, k: seq<int>, code: seq<int>): seq<Err> {
  if SF(pp, k) == Some(JStr(SOLE)) || SF(pp, k) == Some(JStr(SCORP)) then []
  else [Err(code, k, U("expected_one_of_soleProp_scorp_got_") + (if SNull(pp, k) then U("absent_or_null") else if SF(pp, k).v.JStr? then U("other_string") else STy(SF(pp, k).v)))]
}
function SErrs(pp: Opt): seq<Err> {
  SNE(pp, K_OFF, C_OFF) + SNE(pp, K_HOME, C_HOME) + SNE(pp, K_BU, C_BU)
  + SNE(pp, K_RENT, C_RENT) + SNE(pp, K_UTIL, C_UTIL) + SNE(pp, K_OTHER, C_OTHER)
  + SNE(pp, K_GROSS, C_GROSS) + SNE(pp, K_DAYS, C_DAYS) + SNE(pp, K_RATE, C_RATE)
  + SNE(pp, K_CORP, C_CORP) + SNE(pp, K_OWNER, C_OWNER)
  + SEE(pp, K_HO, C_HO) + SEE(pp, K_AUG, C_AUG)
}
function SAll(pp: Opt): seq<Err> { if !SObj(pp) then [Err(NOTOBJ, U("(input)"), U("not_an_object"))] else SErrs(pp) }
// The errors joined with "; ", built from the last one back.
function SJoin(es: seq<Err>): seq<int> decreases |es| {
  if |es| == 0 then [] else SJoin(es[..|es| - 1]) + (if |es| > 1 then U("; ") else []) + es[|es| - 1].field + U(" (") + es[|es| - 1].code + U(", ") + es[|es| - 1].kind + U(")")
}
function SEcho(pp: Opt, k: seq<int>): MS { if SF(pp, k) == Some(JStr(SOLE)) || SF(pp, k) == Some(JStr(SCORP)) then S(SF(pp, k).v.s) else NoS }
function SHome(pp: Opt): real { if SV(pp, K_HOME) == 0.0 then 1.0 else SV(pp, K_HOME) }
function SPct(pp: Opt, k: seq<int>, d: real): real { if SV(pp, k) == 0.0 then d else SV(pp, k) / 100.0 }
function SBu(pp: Opt): real { if SNull(pp, K_BU) then SV(pp, K_OFF) / SHome(pp) else SV(pp, K_BU) / 100.0 }
predicate SOver(pp: Opt) { SNull(pp, K_BU) && (SV(pp, K_OFF) / SHome(pp) >= BIG || SV(pp, K_OFF) / SHome(pp) <= -BIG) }
function SRaw(pp: Opt, k: seq<int>): J { if SNull(pp, k) then JStr(EMPTY) else JNum(0.0) }
function SFb(pp: Opt, k: seq<int>, d: real): seq<FB> { if SV(pp, k) == 0.0 then [FB(k, JNum(d), SRaw(pp, k))] else [] }
function SFallback(pp: Opt): seq<FB> {
  SFb(pp, K_OFF, 0.0) + SFb(pp, K_HOME, 1.0) + (if SNull(pp, K_BU) then [FB(K_BU, JStr(AUTO), JStr(EMPTY))] else []) + SFb(pp, K_RENT, 0.0)
  + SFb(pp, K_UTIL, 0.0) + SFb(pp, K_OTHER, 0.0) + SFb(pp, K_GROSS, 0.0) + SFb(pp, K_DAYS, 0.0) + SFb(pp, K_RATE, 0.0) + SFb(pp, K_CORP, 0.37) + SFb(pp, K_OWNER, 0.32)
}
function SMin(a: real, b: real): real { if b < a then b else a }
function SExp(pp: Opt): real { SV(pp, K_RENT) + SV(pp, K_UTIL) + SV(pp, K_OTHER) }
function SSimp0(pp: Opt): real { 5.0 * SMin(SV(pp, K_OFF), 300.0) }
function SReg(pp: Opt): real { SMin(Mul(SExp(pp), SBu(pp)), SV(pp, K_GROSS)) }
function SSimp(pp: Opt): real { SMin(SSimp0(pp), SV(pp, K_GROSS)) }
predicate SSel(pp: Opt) { SF(pp, K_HO) != Some(JStr(SCORP)) }
function SBest(pp: Opt): real { if SSel(pp) && SSimp(pp) > SReg(pp) then SSimp(pp) else SReg(pp) }
function SRent(pp: Opt): real { Mul(SV(pp, K_DAYS), SV(pp, K_RATE)) }
predicate SAugQ(pp: Opt) { SF(pp, K_AUG) == Some(JStr(SCORP)) && SV(pp, K_DAYS) <= 14.0 }
predicate SRateFb(pp: Opt) { SV(pp, K_CORP) == 0.0 || SV(pp, K_OWNER) == 0.0 }
predicate SNeg(pp: Opt) {
  SV(pp, K_OFF) < 0.0 || SHome(pp) < 0.0 || SV(pp, K_RENT) < 0.0 || SV(pp, K_UTIL) < 0.0 || SV(pp, K_OTHER) < 0.0 || SV(pp, K_GROSS) < 0.0 || SV(pp, K_DAYS) < 0.0 || SV(pp, K_RATE) < 0.0
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Typed? <==> !SObj(pp) || SErrs(pp) != []
  ensures o.Typed? ==> o.reason == SAll(pp)[0].code && o.notes == [TPRE + SJoin(SAll(pp)) + TPOST] && o.fallback == []
  ensures o.NonFinite? <==> SObj(pp) && SErrs(pp) == [] && SOver(pp)
  ensures o.NonFinite? ==> o.reason == NONFIN && o.notes == [NONFIN_NOTE]
  ensures o.hoE == SEcho(pp, K_HO) && o.augE == SEcho(pp, K_AUG)
  ensures !o.Typed? ==> o.fallback == SFallback(pp)
  ensures !o.Valid? ==> o.flags == [REFUSED]
  ensures o.Valid? ==> o.office == SV(pp, K_OFF) && o.home == SHome(pp) && o.bu == SBu(pp) && o.gross == SV(pp, K_GROSS) && o.days == SV(pp, K_DAYS) && o.rate == SV(pp, K_RATE) && o.corp == SPct(pp, K_CORP, 0.37) && o.owner == SPct(pp, K_OWNER, 0.32)
  ensures o.Valid? ==> o.totalExp == SExp(pp) && o.regBefore == Mul(SExp(pp), SBu(pp)) && o.reg == SReg(pp)
  ensures o.Valid? ==> o.simpBefore == SSimp0(pp) && o.simp == SSimp(pp) && o.simpWins == (SSimp0(pp) >= Mul(SExp(pp), SBu(pp)))
  ensures o.Valid? ==> o.selectable == SSel(pp) && o.best == SBest(pp) && o.meth == (if SSel(pp) && SSimp(pp) > SReg(pp) then U("Simplified") else U("Regular"))
  ensures o.Valid? ==> o.totalRental == SRent(pp) && o.qualifies == (SV(pp, K_DAYS) <= 14.0) && o.augFree == (if SV(pp, K_DAYS) <= 14.0 then SRent(pp) else 0.0)
  ensures o.Valid? ==> o.augCorp == (if SAugQ(pp) then SRent(pp) else 0.0) && o.augBen == (if SAugQ(pp) then Mul(SRent(pp), SPct(pp, K_CORP, 0.37)) else 0.0) && o.augBenOwner == (if SAugQ(pp) then Mul(SRent(pp), SPct(pp, K_OWNER, 0.32)) else 0.0)
  ensures o.Valid? ==> o.hoBen == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) && o.comb == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) + o.augBen && o.combOwner == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) + o.augBenOwner
  ensures o.Valid? ==> o.flags == (if SV(pp, K_DAYS) > 0.0 then [F1, F2] else []) + (if Mul(SExp(pp), SBu(pp)) != 0.0 || SSimp0(pp) != 0.0 then [F3] else []) + (if SV(pp, K_OTHER) != 0.0 then [F4] else []) + (if SBu(pp) > 0.5 then [F5] else []) + (if !SSel(pp) && SSimp0(pp) >= Mul(SExp(pp), SBu(pp)) then [F6] else []) + (if SAugQ(pp) then [F7] else []) + (if SV(pp, K_DAYS).Floor as real != SV(pp, K_DAYS) then [F8] else []) + (if SRateFb(pp) then [F9] else []) + (if SNeg(pp) then [F10] else [])
  ensures o.Valid? ==> o.notes == [NOTE1, NOTE2, NOTE3] + (if !SSel(pp) then [NOTE4] else []) + (if SAugQ(pp) then [NOTE5] else []) + (if SF(pp, K_AUG) == Some(JStr(SCORP)) && SV(pp, K_DAYS) > 14.0 then [NOTE6] else []) + (if SF(pp, K_AUG) == Some(JStr(SOLE)) then [NOTE7] else []) + (if SBu(pp) > 0.5 then [NOTE8] else []) + (if SV(pp, K_OTHER) != 0.0 then [NOTE9] else []) + (if SSimp0(pp) > SV(pp, K_GROSS) then [NOTE10] else []) + (if SRateFb(pp) then [NOTE11] else []) + (if SV(pp, K_DAYS).Floor as real != SV(pp, K_DAYS) then [NOTE12] else []) + (if SNeg(pp) then [NOTE13] else [])
{
  o := Compute(pp);
  RefusalFacts(pp);
  if o.Valid? { ValidNums(pp); ValidFlags(pp); ValidNotes(pp); }
}

method TwinComputeFull(pp: Opt) returns (o: Out) { o := TwinCompute(pp); }

// ---- Proofs ----

lemma GetEq(m: seq<(seq<int>, J)>, k: seq<int>) ensures Get(m, k) == SFind(m, k) decreases |m| {
  reveal SFind();
  if |m| > 0 && m[0].0 != k { GetEq(m[1..], k); }
}
lemma Reads(pp: Opt) requires SObj(pp)
  ensures Get(pp.v.o, K_OFF) == SF(pp, K_OFF) && Get(pp.v.o, K_HOME) == SF(pp, K_HOME) && Get(pp.v.o, K_BU) == SF(pp, K_BU)
  ensures Get(pp.v.o, K_RENT) == SF(pp, K_RENT) && Get(pp.v.o, K_UTIL) == SF(pp, K_UTIL) && Get(pp.v.o, K_OTHER) == SF(pp, K_OTHER)
  ensures Get(pp.v.o, K_GROSS) == SF(pp, K_GROSS) && Get(pp.v.o, K_DAYS) == SF(pp, K_DAYS) && Get(pp.v.o, K_RATE) == SF(pp, K_RATE)
  ensures Get(pp.v.o, K_CORP) == SF(pp, K_CORP) && Get(pp.v.o, K_OWNER) == SF(pp, K_OWNER) && Get(pp.v.o, K_HO) == SF(pp, K_HO) && Get(pp.v.o, K_AUG) == SF(pp, K_AUG)
{
  var m := pp.v.o;
  GetEq(m, K_OFF); GetEq(m, K_HOME); GetEq(m, K_BU); GetEq(m, K_RENT); GetEq(m, K_UTIL); GetEq(m, K_OTHER); GetEq(m, K_GROSS);
  GetEq(m, K_DAYS); GetEq(m, K_RATE); GetEq(m, K_CORP); GetEq(m, K_OWNER); GetEq(m, K_HO); GetEq(m, K_AUG);
}
lemma NumErrEq(pp: Opt, k: seq<int>, c: seq<int>) requires SObj(pp) && Get(pp.v.o, k) == SF(pp, k) ensures NumErr(pp.v.o, k, c) == SNE(pp, k, c) {
  var v := Get(pp.v.o, k);
  if !Nullish(v) && !v.v.JNum? { assert TypeOf(v.v) == STy(v.v); }
}
lemma EntErrEq(pp: Opt, k: seq<int>, c: seq<int>) requires SObj(pp) && Get(pp.v.o, k) == SF(pp, k) ensures EntErr(pp.v.o, k, c) == SEE(pp, k, c) {
  var v := Get(pp.v.o, k);
  if !Allowed(v) && !Nullish(v) && !v.v.JArr? && !v.v.JStr? { assert TypeOf(v.v) == STy(v.v); }
}
lemma ErrsEq(pp: Opt) ensures Errors(pp) == SAll(pp) {
  if SObj(pp) {
    Reads(pp);
    NumErrEq(pp, K_OFF, C_OFF); NumErrEq(pp, K_HOME, C_HOME); NumErrEq(pp, K_BU, C_BU); NumErrEq(pp, K_RENT, C_RENT); NumErrEq(pp, K_UTIL, C_UTIL);
    NumErrEq(pp, K_OTHER, C_OTHER); NumErrEq(pp, K_GROSS, C_GROSS); NumErrEq(pp, K_DAYS, C_DAYS); NumErrEq(pp, K_RATE, C_RATE);
    NumErrEq(pp, K_CORP, C_CORP); NumErrEq(pp, K_OWNER, C_OWNER); EntErrEq(pp, K_HO, C_HO); EntErrEq(pp, K_AUG, C_AUG);
  }
}
// Join from the front equals the spec's join from the back.
lemma JoinSnoc(es: seq<Err>, x: Err) requires |es| >= 1 ensures Join(es + [x]) == Join(es) + U("; ") + ErrText(x) decreases |es| {
  if |es| == 1 { assert es + [x] == [es[0], x]; }
  else { assert (es + [x])[1..] == es[1..] + [x]; JoinSnoc(es[1..], x); }
}
lemma JoinEq(es: seq<Err>) ensures Join(es) == SJoin(es) decreases |es| {
  if |es| > 1 {
    var a := es[..|es| - 1];
    assert es == a + [es[|es| - 1]];
    JoinEq(a); JoinSnoc(a, es[|es| - 1]);
  } else if |es| == 1 { assert es[..0] == []; }
}
lemma EchoEq(pp: Opt) ensures EchoE(pp, K_HO) == SEcho(pp, K_HO) && EchoE(pp, K_AUG) == SEcho(pp, K_AUG) { if SObj(pp) { Reads(pp); } }

// With no typed error, every numeric member is absent, null or a number, and both entities are allowlisted.
lemma NoErr(pp: Opt) requires SObj(pp) && SErrs(pp) == []
  ensures SNE(pp, K_OFF, C_OFF) == [] && SNE(pp, K_HOME, C_HOME) == [] && SNE(pp, K_BU, C_BU) == [] && SNE(pp, K_RENT, C_RENT) == []
  ensures SNE(pp, K_UTIL, C_UTIL) == [] && SNE(pp, K_OTHER, C_OTHER) == [] && SNE(pp, K_GROSS, C_GROSS) == [] && SNE(pp, K_DAYS, C_DAYS) == []
  ensures SNE(pp, K_RATE, C_RATE) == [] && SNE(pp, K_CORP, C_CORP) == [] && SNE(pp, K_OWNER, C_OWNER) == []
  ensures SEE(pp, K_HO, C_HO) == [] && SEE(pp, K_AUG, C_AUG) == []
{
  assert |SErrs(pp)| == 0;
}
lemma FbN(pp: Opt, k: seq<int>, c: seq<int>, d: real) requires SObj(pp) && SNE(pp, k, c) == [] ensures FbNum(SF(pp, k), k, d) == SFb(pp, k, d) && NumOr(SF(pp, k), d) == (if SV(pp, k) == 0.0 then d else SV(pp, k)) { }
lemma FbP(pp: Opt, k: seq<int>, c: seq<int>, d: real) requires SObj(pp) && SNE(pp, k, c) == [] ensures FbPct(SF(pp, k), k, d) == SFb(pp, k, d) && PctOr(SF(pp, k), d) == SPct(pp, k, d) { }

lemma Fallbacks(pp: Opt) requires SObj(pp) && SErrs(pp) == []
  ensures var m := pp.v.o; (FbNum(Get(m, K_OFF), K_OFF, 0.0) + FbNum(Get(m, K_HOME), K_HOME, 1.0)
      + (if Nullish(Get(m, K_BU)) then [FB(K_BU, JStr(AUTO), JStr(EMPTY))] else [])
      + FbNum(Get(m, K_RENT), K_RENT, 0.0) + FbNum(Get(m, K_UTIL), K_UTIL, 0.0) + FbNum(Get(m, K_OTHER), K_OTHER, 0.0)
      + FbNum(Get(m, K_GROSS), K_GROSS, 0.0) + FbNum(Get(m, K_DAYS), K_DAYS, 0.0) + FbNum(Get(m, K_RATE), K_RATE, 0.0)
      + FbPct(Get(m, K_CORP), K_CORP, 0.37) + FbPct(Get(m, K_OWNER), K_OWNER, 0.32) == SFallback(pp))
{
  Reads(pp); NoErr(pp);
  FbN(pp, K_OFF, C_OFF, 0.0); FbN(pp, K_HOME, C_HOME, 1.0); FbN(pp, K_RENT, C_RENT, 0.0); FbN(pp, K_UTIL, C_UTIL, 0.0); FbN(pp, K_OTHER, C_OTHER, 0.0);
  FbN(pp, K_GROSS, C_GROSS, 0.0); FbN(pp, K_DAYS, C_DAYS, 0.0); FbN(pp, K_RATE, C_RATE, 0.0); FbP(pp, K_CORP, C_CORP, 0.37); FbP(pp, K_OWNER, C_OWNER, 0.32);
}

// Compute, past the typed check, in terms of the specification's values.
lemma Past(pp: Opt) requires SObj(pp) && SErrs(pp) == []
  ensures Compute(pp) == if SOver(pp) then NonFinite(NONFIN, SEcho(pp, K_HO), SEcho(pp, K_AUG), SFallback(pp), [REFUSED], [NONFIN_NOTE])
    else Calc(SEcho(pp, K_HO), SEcho(pp, K_AUG), SFallback(pp), SV(pp, K_OFF), SHome(pp), SBu(pp), SV(pp, K_RENT), SV(pp, K_UTIL), SV(pp, K_OTHER),
              SV(pp, K_GROSS), SV(pp, K_DAYS), SV(pp, K_RATE), SPct(pp, K_CORP, 0.37), SPct(pp, K_OWNER, 0.32), SRateFb(pp))
{
  reveal Compute();
  ErrsEq(pp); EchoEq(pp); Fallbacks(pp); Reads(pp); NoErr(pp);
  FbN(pp, K_OFF, C_OFF, 0.0); FbN(pp, K_HOME, C_HOME, 1.0); FbN(pp, K_RENT, C_RENT, 0.0); FbN(pp, K_UTIL, C_UTIL, 0.0); FbN(pp, K_OTHER, C_OTHER, 0.0);
  FbN(pp, K_GROSS, C_GROSS, 0.0); FbN(pp, K_DAYS, C_DAYS, 0.0); FbN(pp, K_RATE, C_RATE, 0.0); FbP(pp, K_CORP, C_CORP, 0.37); FbP(pp, K_OWNER, C_OWNER, 0.32);
  assert N(SF(pp, K_BU)) == SV(pp, K_BU);
  assert N(SF(pp, K_CORP)) == SV(pp, K_CORP) && N(SF(pp, K_OWNER)) == SV(pp, K_OWNER);
}

lemma RefusalFacts(pp: Opt)
  ensures var o := Compute(pp); o.Typed? <==> !SObj(pp) || SErrs(pp) != []
  ensures var o := Compute(pp); o.Typed? ==> o.reason == SAll(pp)[0].code && o.notes == [TPRE + SJoin(SAll(pp)) + TPOST] && o.fallback == []
  ensures var o := Compute(pp); o.NonFinite? <==> SObj(pp) && SErrs(pp) == [] && SOver(pp)
  ensures var o := Compute(pp); o.NonFinite? ==> o.reason == NONFIN && o.notes == [NONFIN_NOTE]
  ensures var o := Compute(pp); o.hoE == SEcho(pp, K_HO) && o.augE == SEcho(pp, K_AUG)
  ensures var o := Compute(pp); !o.Typed? ==> o.fallback == SFallback(pp)
  ensures var o := Compute(pp); !o.Valid? ==> o.flags == [REFUSED]
{
  if SObj(pp) && SErrs(pp) == [] {
    Past(pp);
    if !SOver(pp) { CalcEcho(SEcho(pp, K_HO), SEcho(pp, K_AUG), SFallback(pp), SV(pp, K_OFF), SHome(pp), SBu(pp), SV(pp, K_RENT), SV(pp, K_UTIL), SV(pp, K_OTHER),
              SV(pp, K_GROSS), SV(pp, K_DAYS), SV(pp, K_RATE), SPct(pp, K_CORP, 0.37), SPct(pp, K_OWNER, 0.32), SRateFb(pp)); }
  } else {
    reveal Compute();
    ErrsEq(pp); JoinEq(SAll(pp)); EchoEq(pp);
  }
}

lemma CalcEcho(hoE: MS, augE: MS, fbs: seq<FB>, off: real, home: real, bu: real, rent: real, util: real, other: real, gross: real,
               days: real, rate: real, corp: real, owner: real, rateFb: bool)
  ensures var o := Calc(hoE, augE, fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.hoE == hoE && o.augE == augE && o.fallback == fbs
{ reveal Calc(); }

// The arithmetic and the lists of one valid output, in terms of Calc's arguments.
lemma {:isolate_assertions} CalcNums(ho: seq<int>, aug: seq<int>, fbs: seq<FB>, off: real, home: real, bu: real, rent: real, util: real, other: real, gross: real,
                days: real, rate: real, corp: real, owner: real, rateFb: bool)
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.office == off && o.home == home && o.bu == bu && o.gross == gross && o.days == days && o.rate == rate && o.corp == corp && o.owner == owner
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.totalExp == rent + util + other && o.regBefore == Mul((rent + util + other), bu) && o.reg == SMin(o.regBefore, o.gross)
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.simpBefore == 5.0 * SMin(off, 300.0) && o.simp == SMin(o.simpBefore, o.gross) && o.simpWins == (5.0 * SMin(off, 300.0) >= Mul((rent + util + other), bu))
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.selectable == (ho != SCORP)
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.best == (if ho != SCORP && SMin(5.0 * SMin(off, 300.0), gross) > SMin(Mul((rent + util + other), bu), gross) then SMin(5.0 * SMin(off, 300.0), gross) else SMin(Mul((rent + util + other), bu), gross))
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.meth == (if ho != SCORP && SMin(5.0 * SMin(off, 300.0), gross) > SMin(Mul((rent + util + other), bu), gross) then U("Simplified") else U("Regular"))
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.totalRental == Mul(days, rate) && o.qualifies == (days <= 14.0) && o.augFree == (if days <= 14.0 then Mul(days, rate) else 0.0)
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.augCorp == (if aug == SCORP && days <= 14.0 then o.totalRental else 0.0)
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.augBen == (if aug == SCORP && days <= 14.0 then Mul(o.totalRental, o.corp) else 0.0) && o.augBenOwner == (if aug == SCORP && days <= 14.0 then Mul(o.totalRental, o.owner) else 0.0)
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb); o.Valid? && o.hoBen == Mul(o.best, o.owner) && o.comb == o.hoBen + o.augBen && o.combOwner == o.hoBen + o.augBenOwner
{ reveal Calc(); }
lemma CalcFlags(ho: seq<int>, aug: seq<int>, fbs: seq<FB>, off: real, home: real, bu: real, rent: real, util: real, other: real, gross: real,
                days: real, rate: real, corp: real, owner: real, rateFb: bool, X: real, Y: real)
  requires X == Mul((rent + util + other), bu) && Y == Min(off, 300.0) * 5.0
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb);
    o.Valid? && o.flags == FlagsOf(ho, aug, off, home, bu, rent, util, other, gross, days, rate, rateFb, X, Y)
{ reveal Calc(); }
lemma CalcNotes(ho: seq<int>, aug: seq<int>, fbs: seq<FB>, off: real, home: real, bu: real, rent: real, util: real, other: real, gross: real,
                days: real, rate: real, corp: real, owner: real, rateFb: bool)
  ensures var o := Calc(S(ho), S(aug), fbs, off, home, bu, rent, util, other, gross, days, rate, corp, owner, rateFb);
    var neg := off < 0.0 || home < 0.0 || rent < 0.0 || util < 0.0 || other < 0.0 || gross < 0.0 || days < 0.0 || rate < 0.0;
    o.notes == [NOTE1, NOTE2, NOTE3] + (if ho == SCORP then [NOTE4] else []) + (if aug == SCORP && days <= 14.0 then [NOTE5] else [])
    + (if aug == SCORP && days > 14.0 then [NOTE6] else []) + (if aug == SOLE then [NOTE7] else []) + (if bu > 0.5 then [NOTE8] else [])
    + (if other != 0.0 then [NOTE9] else []) + (if 5.0 * SMin(off, 300.0) > gross then [NOTE10] else []) + (if rateFb then [NOTE11] else [])
    + (if days.Floor as real != days then [NOTE12] else []) + (if neg then [NOTE13] else [])
{ reveal Calc(), NotesOf(); }

lemma MinCong(a: real, b: real, a2: real, b2: real) requires a == a2 && b == b2 ensures SMin(a, b) == SMin(a2, b2) { }

// What a valid output tells: the two entities are allowlisted texts and Compute is Calc on the specification's values.
lemma ValidIn(pp: Opt) requires Compute(pp).Valid?
  ensures SObj(pp) && SErrs(pp) == [] && !SOver(pp)
  ensures SF(pp, K_HO).Some? && SF(pp, K_HO).v.JStr? && SF(pp, K_AUG).Some? && SF(pp, K_AUG).v.JStr?
  ensures (SF(pp, K_HO).v.s == SCORP) == (SF(pp, K_HO) == Some(JStr(SCORP)))
  ensures (SF(pp, K_AUG).v.s == SCORP) == (SF(pp, K_AUG) == Some(JStr(SCORP))) && (SF(pp, K_AUG).v.s == SOLE) == (SF(pp, K_AUG) == Some(JStr(SOLE)))
  ensures Compute(pp) == Calc(S(SF(pp, K_HO).v.s), S(SF(pp, K_AUG).v.s), SFallback(pp), SV(pp, K_OFF), SHome(pp), SBu(pp), SV(pp, K_RENT), SV(pp, K_UTIL), SV(pp, K_OTHER),
            SV(pp, K_GROSS), SV(pp, K_DAYS), SV(pp, K_RATE), SPct(pp, K_CORP, 0.37), SPct(pp, K_OWNER, 0.32), SRateFb(pp))
{
  RefusalFacts(pp);
  Past(pp);
  NoErr(pp);
}
lemma {:isolate_assertions} ValidNums(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); o.office == SV(pp, K_OFF) && o.home == SHome(pp) && o.bu == SBu(pp) && o.gross == SV(pp, K_GROSS) && o.days == SV(pp, K_DAYS) && o.rate == SV(pp, K_RATE) && o.corp == SPct(pp, K_CORP, 0.37) && o.owner == SPct(pp, K_OWNER, 0.32)
  ensures var o := Compute(pp); o.totalExp == SExp(pp) && o.regBefore == Mul(SExp(pp), SBu(pp)) && o.reg == SReg(pp)
  ensures var o := Compute(pp); o.simpBefore == SSimp0(pp) && o.simp == SSimp(pp) && o.simpWins == (SSimp0(pp) >= Mul(SExp(pp), SBu(pp)))
  ensures var o := Compute(pp); o.selectable == SSel(pp) && o.best == SBest(pp) && o.meth == (if SSel(pp) && SSimp(pp) > SReg(pp) then U("Simplified") else U("Regular"))
  ensures var o := Compute(pp); o.totalRental == SRent(pp) && o.qualifies == (SV(pp, K_DAYS) <= 14.0) && o.augFree == (if SV(pp, K_DAYS) <= 14.0 then SRent(pp) else 0.0)
  ensures var o := Compute(pp); o.augCorp == (if SAugQ(pp) then SRent(pp) else 0.0) && o.augBen == (if SAugQ(pp) then Mul(SRent(pp), SPct(pp, K_CORP, 0.37)) else 0.0) && o.augBenOwner == (if SAugQ(pp) then Mul(SRent(pp), SPct(pp, K_OWNER, 0.32)) else 0.0)
  ensures var o := Compute(pp); o.hoBen == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) && o.comb == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) + o.augBen && o.combOwner == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) + o.augBenOwner
{
  ValidIn(pp);
  var ho := SF(pp, K_HO).v.s;
  var aug := SF(pp, K_AUG).v.s;
  CalcNums(ho, aug, SFallback(pp), SV(pp, K_OFF), SHome(pp), SBu(pp), SV(pp, K_RENT), SV(pp, K_UTIL), SV(pp, K_OTHER),
            SV(pp, K_GROSS), SV(pp, K_DAYS), SV(pp, K_RATE), SPct(pp, K_CORP, 0.37), SPct(pp, K_OWNER, 0.32), SRateFb(pp));
  var o := Compute(pp);
  assert o.corp == SPct(pp, K_CORP, 0.37) && o.owner == SPct(pp, K_OWNER, 0.32);
  assert o.totalExp == SExp(pp);
  assert o.gross == SV(pp, K_GROSS) && o.regBefore == Mul(SExp(pp), SBu(pp)) && o.simpBefore == SSimp0(pp);
  MinCong(o.regBefore, o.gross, Mul(SExp(pp), SBu(pp)), SV(pp, K_GROSS));
  assert o.reg == SReg(pp);
  MinCong(o.simpBefore, o.gross, SSimp0(pp), SV(pp, K_GROSS));
  assert o.simp == SSimp(pp);
  assert o.best == SBest(pp);
  assert SRent(pp) == Mul(SV(pp, K_DAYS), SV(pp, K_RATE));
  assert o.totalRental == SRent(pp);
  assert SAugQ(pp) == (aug == SCORP && SV(pp, K_DAYS) <= 14.0);
}
lemma {:isolate_assertions} ValidFlags(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); o.flags == (if SV(pp, K_DAYS) > 0.0 then [F1, F2] else []) + (if Mul(SExp(pp), SBu(pp)) != 0.0 || SSimp0(pp) != 0.0 then [F3] else []) + (if SV(pp, K_OTHER) != 0.0 then [F4] else []) + (if SBu(pp) > 0.5 then [F5] else []) + (if !SSel(pp) && SSimp0(pp) >= Mul(SExp(pp), SBu(pp)) then [F6] else []) + (if SAugQ(pp) then [F7] else []) + (if SV(pp, K_DAYS).Floor as real != SV(pp, K_DAYS) then [F8] else []) + (if SRateFb(pp) then [F9] else []) + (if SNeg(pp) then [F10] else [])
{
  ValidIn(pp);
  var ho := SF(pp, K_HO).v.s;
  var aug := SF(pp, K_AUG).v.s;
  var X := Mul(SExp(pp), SBu(pp));
  assert Min(SV(pp, K_OFF), 300.0) * 5.0 == SSimp0(pp);
  CalcFlags(ho, aug, SFallback(pp), SV(pp, K_OFF), SHome(pp), SBu(pp), SV(pp, K_RENT), SV(pp, K_UTIL), SV(pp, K_OTHER),
            SV(pp, K_GROSS), SV(pp, K_DAYS), SV(pp, K_RATE), SPct(pp, K_CORP, 0.37), SPct(pp, K_OWNER, 0.32), SRateFb(pp), X, SSimp0(pp));
  assert (ho == SCORP) == !SSel(pp) && (aug == SCORP && SV(pp, K_DAYS) <= 14.0) == SAugQ(pp);
  assert (SV(pp, K_OFF) < 0.0 || SHome(pp) < 0.0 || SV(pp, K_RENT) < 0.0 || SV(pp, K_UTIL) < 0.0 || SV(pp, K_OTHER) < 0.0 || SV(pp, K_GROSS) < 0.0 || SV(pp, K_DAYS) < 0.0 || SV(pp, K_RATE) < 0.0) == SNeg(pp);
  assert Compute(pp).flags == FlagsOf(ho, aug, SV(pp, K_OFF), SHome(pp), SBu(pp), SV(pp, K_RENT), SV(pp, K_UTIL), SV(pp, K_OTHER), SV(pp, K_GROSS), SV(pp, K_DAYS), SV(pp, K_RATE), SRateFb(pp), X, SSimp0(pp));
  reveal FlagsOf();
}
lemma ValidNotes(pp: Opt) requires Compute(pp).Valid?
  ensures var o := Compute(pp); o.notes == [NOTE1, NOTE2, NOTE3] + (if !SSel(pp) then [NOTE4] else []) + (if SAugQ(pp) then [NOTE5] else []) + (if SF(pp, K_AUG) == Some(JStr(SCORP)) && SV(pp, K_DAYS) > 14.0 then [NOTE6] else []) + (if SF(pp, K_AUG) == Some(JStr(SOLE)) then [NOTE7] else []) + (if SBu(pp) > 0.5 then [NOTE8] else []) + (if SV(pp, K_OTHER) != 0.0 then [NOTE9] else []) + (if SSimp0(pp) > SV(pp, K_GROSS) then [NOTE10] else []) + (if SRateFb(pp) then [NOTE11] else []) + (if SV(pp, K_DAYS).Floor as real != SV(pp, K_DAYS) then [NOTE12] else []) + (if SNeg(pp) then [NOTE13] else [])
{
  ValidIn(pp);
  var ho := SF(pp, K_HO).v.s;
  var aug := SF(pp, K_AUG).v.s;
  assert 5.0 * SMin(SV(pp, K_OFF), 300.0) == SSimp0(pp);
  assert (ho == SCORP) == !SSel(pp) && (aug == SCORP && SV(pp, K_DAYS) <= 14.0) == SAugQ(pp);
  CalcNotes(ho, aug, SFallback(pp), SV(pp, K_OFF), SHome(pp), SBu(pp), SV(pp, K_RENT), SV(pp, K_UTIL), SV(pp, K_OTHER),
            SV(pp, K_GROSS), SV(pp, K_DAYS), SV(pp, K_RATE), SPct(pp, K_CORP, 0.37), SPct(pp, K_OWNER, 0.32), SRateFb(pp));
}

method AssertSpec(pp: Opt)
{
  hide *;
  reveal SAll, SJoin, TPOST, TPRE;
  var o := TwinCompute(pp);
  assert o.Typed? <==> !SObj(pp) || SErrs(pp) != [];
  assert o.Typed? ==> o.reason == SAll(pp)[0].code && o.notes == [TPRE + SJoin(SAll(pp)) + TPOST] && o.fallback == [];
  assert o.NonFinite? <==> SObj(pp) && SErrs(pp) == [] && SOver(pp);
  assert o.NonFinite? ==> o.reason == NONFIN && o.notes == [NONFIN_NOTE];
  assert o.hoE == SEcho(pp, K_HO) && o.augE == SEcho(pp, K_AUG);
  assert !o.Typed? ==> o.fallback == SFallback(pp);
  assert !o.Valid? ==> o.flags == [REFUSED];
  assert o.Valid? ==> o.office == SV(pp, K_OFF) && o.home == SHome(pp) && o.bu == SBu(pp) && o.gross == SV(pp, K_GROSS) && o.days == SV(pp, K_DAYS) && o.rate == SV(pp, K_RATE) && o.corp == SPct(pp, K_CORP, 0.37) && o.owner == SPct(pp, K_OWNER, 0.32);
  assert o.Valid? ==> o.totalExp == SExp(pp) && o.regBefore == Mul(SExp(pp), SBu(pp)) && o.reg == SReg(pp);
  assert o.Valid? ==> o.simpBefore == SSimp0(pp) && o.simp == SSimp(pp) && o.simpWins == (SSimp0(pp) >= Mul(SExp(pp), SBu(pp)));
  assert o.Valid? ==> o.selectable == SSel(pp) && o.best == SBest(pp) && o.meth == (if SSel(pp) && SSimp(pp) > SReg(pp) then U("Simplified") else U("Regular"));
  assert o.Valid? ==> o.totalRental == SRent(pp) && o.qualifies == (SV(pp, K_DAYS) <= 14.0) && o.augFree == (if SV(pp, K_DAYS) <= 14.0 then SRent(pp) else 0.0);
  assert o.Valid? ==> o.augCorp == (if SAugQ(pp) then SRent(pp) else 0.0) && o.augBen == (if SAugQ(pp) then Mul(SRent(pp), SPct(pp, K_CORP, 0.37)) else 0.0) && o.augBenOwner == (if SAugQ(pp) then Mul(SRent(pp), SPct(pp, K_OWNER, 0.32)) else 0.0);
  assert o.Valid? ==> o.hoBen == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) && o.comb == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) + o.augBen && o.combOwner == Mul(SBest(pp), SPct(pp, K_OWNER, 0.32)) + o.augBenOwner;
  assert o.Valid? ==> o.flags == (if SV(pp, K_DAYS) > 0.0 then [F1, F2] else []) + (if Mul(SExp(pp), SBu(pp)) != 0.0 || SSimp0(pp) != 0.0 then [F3] else []) + (if SV(pp, K_OTHER) != 0.0 then [F4] else []) + (if SBu(pp) > 0.5 then [F5] else []) + (if !SSel(pp) && SSimp0(pp) >= Mul(SExp(pp), SBu(pp)) then [F6] else []) + (if SAugQ(pp) then [F7] else []) + (if SV(pp, K_DAYS).Floor as real != SV(pp, K_DAYS) then [F8] else []) + (if SRateFb(pp) then [F9] else []) + (if SNeg(pp) then [F10] else []);
  assert o.Valid? ==> o.notes == [NOTE1, NOTE2, NOTE3] + (if !SSel(pp) then [NOTE4] else []) + (if SAugQ(pp) then [NOTE5] else []) + (if SF(pp, K_AUG) == Some(JStr(SCORP)) && SV(pp, K_DAYS) > 14.0 then [NOTE6] else []) + (if SF(pp, K_AUG) == Some(JStr(SOLE)) then [NOTE7] else []) + (if SBu(pp) > 0.5 then [NOTE8] else []) + (if SV(pp, K_OTHER) != 0.0 then [NOTE9] else []) + (if SSimp0(pp) > SV(pp, K_GROSS) then [NOTE10] else []) + (if SRateFb(pp) then [NOTE11] else []) + (if SV(pp, K_DAYS).Floor as real != SV(pp, K_DAYS) then [NOTE12] else []) + (if SNeg(pp) then [NOTE13] else []);
}

// ---- Witnesses ----

// A non-object input is refused with the not-object code and no fallbacks; two errors join with "; ".
lemma WitnessRefusal()
  ensures Compute(None).Typed? && Compute(None).reason == NOTOBJ && Compute(Some(JArr([]))).Typed? && Compute(None).fallback == []
  ensures var es := [Err(U("C"), U("a"), U("k")), Err(U("D"), U("b"), U("l"))]; Join(es) == ErrText(es[0]) + U("; ") + ErrText(es[1])
{
  RefusalFacts(None); RefusalFacts(Some(JArr([])));
}
// The first published case: 200 of 1,800 square feet, expenses 28,800, income 120,000, 14 days at 800, both rates given.
lemma WitnessCase1()
  ensures var o := Calc(S(SOLE), S(SCORP), [], 200.0, 1800.0, 200.0 / 1800.0, 24000.0, 3600.0, 1200.0, 120000.0, 14.0, 800.0, 0.37, 0.32, false);
    o.Valid? && o.regBefore == 3200.0 && o.simpBefore == 1000.0 && o.best == 3200.0 && o.meth == U("Regular") && o.augBen == 4144.0 && o.comb == 1024.0 + 4144.0
  ensures Abs(BIG / 1.0) >= BIG && !(Abs((BIG - 1.0) / 1.0) >= BIG)
{
  reveal Mul();
  CalcNums(SOLE, SCORP, [], 200.0, 1800.0, 200.0 / 1800.0, 24000.0, 3600.0, 1200.0, 120000.0, 14.0, 800.0, 0.37, 0.32, false);
}
