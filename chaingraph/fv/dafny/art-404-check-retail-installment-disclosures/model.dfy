// Model of the retail installment disclosure tie-out: the amount financed, finance charge and
// total of payments worked out in whole cents from the supplied figures and schedule totals,
// each compared with the disclosed figure within a tolerance. Numbers are exact rationals.
// Text, list or object values in numeric fields are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA | JO

datatype Tie = Tie(tag: seq<char>, given: bool, disclosed: real, computed: real, diff_cents: int, within: bool)

datatype Out = Out(compliant: bool, amount_financed: real, total_of_payments: real, finance_charge: real,
  tie_outs: seq<Tie>, tolerance_cents: int, source_tool_id: seq<char>, has_digest: bool, schedule_digest: seq<char>,
  provenance_ok: bool, total_interest: real, total_principal: real, num_payments: J,
  has_markup: bool, markup_pct: real, dealer_reserve_disclosed: bool, has_note: bool, declaration_note: seq<char>,
  dealer_note: seq<char>, disambiguation: seq<char>, regulatory_basis: seq<char>)

const DefaultSource: seq<char> := "art-332-build-amortization-schedule"
const DealerNote: seq<char> := "This dealer-participation record is ASSERTED and receipt-bound only -- a fair-lending ADJACENCY note (dealer markup/reserve practices are a known ECOA/Reg B disparate-impact risk area), NOT a discrimination determination. No disparate-impact or disparate-treatment analysis is computed here."
const Scope: seq<char> := "check_retail_installment_disclosures ties the declared cash-price/downpayment/prepaid-finance-charge inputs against a REUSED amortization schedule (art-332, and where TVM-derived, art-324..331) -- it does not compute or verify the amortization itself, and a wrong schedule_digest/totals yields a faithfully wrong tie-out."
const Basis: seq<char> := "12 CFR 1026.18(b)/(d)/(h) (Reg Z retail-installment TILA disclosures: amount financed, finance charge, total of payments) and 1026.18(d)(1)(i) (finance-charge tolerance)."

predicate Coerced(v: J) { v.JS? || v.JA? || v.JO? }

// Number(v), with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case _ => d
}

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf(_) => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

function Cents(v: J): int { (SafeNum(v, 0.0) * 100.0 + 0.5).Floor }
function Dollars(c: int): real { c as real / 100.0 }

predicate InDomain(cash: J, down: J, other: J, prepaid: J, principal: J, interest: J, numPayments: J,
  dAmount: J, dCharge: J, dTotal: J, tolerance: J, source: J, digest: J, markup: J)
{
  !Coerced(cash) && !Coerced(down) && !Coerced(other) && !Coerced(prepaid) && !Coerced(principal) && !Coerced(interest) &&
  !Coerced(dAmount) && !Coerced(dCharge) && !Coerced(dTotal) && !Coerced(tolerance) && !Coerced(markup) &&
  !numPayments.JNaN? && !numPayments.JInf? && !numPayments.JA? && !numPayments.JO? &&
  (Truthy(source) ==> source.JS?) && (Truthy(digest) ==> digest.JS?)
}

function Model(cash: J, down: J, other: J, prepaid: J, principal: J, interest: J, numPayments: J,
  dAmount: J, dCharge: J, dTotal: J, tolerance: J, source: J, digest: J, markup: J, reserve: J, note: J): Out
{
  var financed := Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid);
  var paidPrincipal := Cents(principal);
  var paidInterest := Cents(interest);
  var total := paidPrincipal + paidInterest;
  var charge := total - financed;
  var tolRaw := (SafeNum(tolerance, 500.0) + 0.5).Floor;
  var tol := if tolRaw < 0 then 0 else tolRaw;
  var first := TieOut("amount_financed", dAmount, financed, tol);
  var second := TieOut("finance_charge", dCharge, charge, tol);
  var third := TieOut("total_of_payments", dTotal, total, tol);
  var ok := digest.JS? && |digest.s| >= 7 && digest.s[..7] == "sha256:";
  var failed := (first.given && !first.within) || (second.given && !second.within) || (third.given && !third.within);
  var src := if source.JS? && source.s != "" then source.s else DefaultSource;
  var digestText := if digest.JS? then digest.s else [];
  var noteText := if note.JS? then note.s else [];
  var payments := if numPayments.JU? then JN else numPayments;
  var hasMarkup := markup.JN? || markup.JB? || markup.JNum?;
  Out(!failed && ok, Dollars(financed), Dollars(total), Dollars(charge), [first, second, third], tol, src,
    digestText != "", digestText, ok, Dollars(paidInterest), Dollars(paidPrincipal), payments,
    hasMarkup, SafeNum(markup, 0.0), Truthy(reserve), note.JS?, noteText, DealerNote, Scope, Basis)
}

method TwinCompute(cash: J, down: J, other: J, prepaid: J, principal: J, interest: J, numPayments: J,
  dAmount: J, dCharge: J, dTotal: J, tolerance: J, source: J, digest: J, markup: J, reserve: J, note: J) returns (o: Out)
  ensures o.amount_financed == Dollars(Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid))
  ensures o.total_principal == Dollars(Cents(principal))
  ensures o.total_interest == Dollars(Cents(interest))
  ensures o.total_of_payments == Dollars(Cents(principal) + Cents(interest))
  ensures o.finance_charge == Dollars(Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)))
  ensures o.tolerance_cents == (if (SafeNum(tolerance, 500.0) + 0.5).Floor < 0 then 0 else (SafeNum(tolerance, 500.0) + 0.5).Floor)
  ensures |o.tie_outs| == 3
  ensures o.tie_outs[0].tag == "amount_financed"
  ensures o.tie_outs[1].tag == "finance_charge"
  ensures o.tie_outs[2].tag == "total_of_payments"
  ensures o.tie_outs[0].computed == o.amount_financed
  ensures o.tie_outs[1].computed == o.finance_charge
  ensures o.tie_outs[2].computed == o.total_of_payments
  ensures o.tie_outs[0].given == !(dAmount.JU? || dAmount.JN?)
  ensures o.tie_outs[1].given == !(dCharge.JU? || dCharge.JN?)
  ensures o.tie_outs[2].given == !(dTotal.JU? || dTotal.JN?)
  ensures o.tie_outs[0].given ==> o.tie_outs[0].disclosed == SafeNum(dAmount, 0.0)
  ensures o.tie_outs[1].given ==> o.tie_outs[1].disclosed == SafeNum(dCharge, 0.0)
  ensures o.tie_outs[2].given ==> o.tie_outs[2].disclosed == SafeNum(dTotal, 0.0)
  ensures o.tie_outs[0].given ==> o.tie_outs[0].diff_cents == (if Cents(dAmount) > Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid) then Cents(dAmount) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)) else (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)) - Cents(dAmount))
  ensures o.tie_outs[1].given ==> o.tie_outs[1].diff_cents == (if Cents(dCharge) > Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)) then Cents(dCharge) - (Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid))) else (Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid))) - Cents(dCharge))
  ensures o.tie_outs[2].given ==> o.tie_outs[2].diff_cents == (if Cents(dTotal) > Cents(principal) + Cents(interest) then Cents(dTotal) - (Cents(principal) + Cents(interest)) else Cents(principal) + Cents(interest) - Cents(dTotal))
  ensures forall k :: 0 <= k < |o.tie_outs| && o.tie_outs[k].given ==> o.tie_outs[k].within == (o.tie_outs[k].diff_cents <= o.tolerance_cents)
  ensures o.provenance_ok == (digest.JS? && |digest.s| >= 7 && digest.s[..7] == "sha256:")
  ensures o.compliant == ((forall k :: 0 <= k < |o.tie_outs| ==> !o.tie_outs[k].given || o.tie_outs[k].within) && o.provenance_ok)
  ensures o.source_tool_id == (if source.JS? && source.s != "" then source.s else DefaultSource)
  ensures o.has_digest == (digest.JS? && digest.s != "")
  ensures o.has_digest && digest.JS? ==> o.schedule_digest == digest.s
  ensures o.num_payments == (if numPayments.JU? then JN else numPayments)
  ensures o.has_markup == (markup.JN? || markup.JB? || markup.JNum?)
  ensures o.markup_pct == SafeNum(markup, 0.0)
  ensures o.dealer_reserve_disclosed == (if reserve.JB? then reserve.b else if reserve.JNum? then reserve.x != 0.0 else if reserve.JS? then reserve.s != [] else reserve.JInf? || reserve.JA? || reserve.JO?)
  ensures o.has_note == note.JS?
  ensures o.has_note ==> o.declaration_note == note.s
  ensures o.dealer_note == "This dealer-participation record is ASSERTED and receipt-bound only -- a fair-lending ADJACENCY note (dealer markup/reserve practices are a known ECOA/Reg B disparate-impact risk area), NOT a discrimination determination. No disparate-impact or disparate-treatment analysis is computed here."
  ensures o.disambiguation == "check_retail_installment_disclosures ties the declared cash-price/downpayment/prepaid-finance-charge inputs against a REUSED amortization schedule (art-332, and where TVM-derived, art-324..331) -- it does not compute or verify the amortization itself, and a wrong schedule_digest/totals yields a faithfully wrong tie-out."
  ensures o.regulatory_basis == "12 CFR 1026.18(b)/(d)/(h) (Reg Z retail-installment TILA disclosures: amount financed, finance charge, total of payments) and 1026.18(d)(1)(i) (finance-charge tolerance)."
{
  o := Model(cash, down, other, prepaid, principal, interest, numPayments, dAmount, dCharge, dTotal, tolerance, source, digest, markup, reserve, note);
}

function AbsDiff(a: int, b: int): int { if a >= b then a - b else b - a }

function TieOut(tag: seq<char>, disclosed: J, computed: int, tol: int): Tie
{
  Tie(tag, !(disclosed.JU? || disclosed.JN?), SafeNum(disclosed, 0.0), Dollars(computed),
    AbsDiff(Cents(disclosed), computed), AbsDiff(Cents(disclosed), computed) <= tol)
}

method TwinComputeFull(cash: J, down: J, other: J, prepaid: J, principal: J, interest: J, numPayments: J,
  dAmount: J, dCharge: J, dTotal: J, tolerance: J, source: J, digest: J, markup: J, reserve: J, note: J) returns (o: Out)
{
  o := TwinCompute(cash, down, other, prepaid, principal, interest, numPayments, dAmount, dCharge, dTotal, tolerance, source, digest, markup, reserve, note);
}

method AssertSpec(cash: J, down: J, other: J, prepaid: J, principal: J, interest: J, numPayments: J,
  dAmount: J, dCharge: J, dTotal: J, tolerance: J, source: J, digest: J, markup: J, reserve: J, note: J)
{
  var o := TwinCompute(cash, down, other, prepaid, principal, interest, numPayments, dAmount, dCharge, dTotal, tolerance, source, digest, markup, reserve, note);
  assert o.amount_financed == Dollars(Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid));
  assert o.total_principal == Dollars(Cents(principal));
  assert o.total_interest == Dollars(Cents(interest));
  assert o.total_of_payments == Dollars(Cents(principal) + Cents(interest));
  assert o.finance_charge == Dollars(Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)));
  assert o.tolerance_cents == (if (SafeNum(tolerance, 500.0) + 0.5).Floor < 0 then 0 else (SafeNum(tolerance, 500.0) + 0.5).Floor);
  assert |o.tie_outs| == 3;
  assert o.tie_outs[0].tag == "amount_financed";
  assert o.tie_outs[1].tag == "finance_charge";
  assert o.tie_outs[2].tag == "total_of_payments";
  assert o.tie_outs[0].computed == o.amount_financed;
  assert o.tie_outs[1].computed == o.finance_charge;
  assert o.tie_outs[2].computed == o.total_of_payments;
  assert o.tie_outs[0].given == !(dAmount.JU? || dAmount.JN?);
  assert o.tie_outs[1].given == !(dCharge.JU? || dCharge.JN?);
  assert o.tie_outs[2].given == !(dTotal.JU? || dTotal.JN?);
  assert o.tie_outs[0].given ==> o.tie_outs[0].disclosed == SafeNum(dAmount, 0.0);
  assert o.tie_outs[1].given ==> o.tie_outs[1].disclosed == SafeNum(dCharge, 0.0);
  assert o.tie_outs[2].given ==> o.tie_outs[2].disclosed == SafeNum(dTotal, 0.0);
  assert o.tie_outs[0].given ==> o.tie_outs[0].diff_cents == (if Cents(dAmount) > Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid) then Cents(dAmount) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)) else (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)) - Cents(dAmount));
  assert o.tie_outs[1].given ==> o.tie_outs[1].diff_cents == (if Cents(dCharge) > Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid)) then Cents(dCharge) - (Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid))) else (Cents(principal) + Cents(interest) - (Cents(cash) - Cents(down) + Cents(other) - Cents(prepaid))) - Cents(dCharge));
  assert o.tie_outs[2].given ==> o.tie_outs[2].diff_cents == (if Cents(dTotal) > Cents(principal) + Cents(interest) then Cents(dTotal) - (Cents(principal) + Cents(interest)) else Cents(principal) + Cents(interest) - Cents(dTotal));
  assert forall k :: 0 <= k < |o.tie_outs| && o.tie_outs[k].given ==> o.tie_outs[k].within == (o.tie_outs[k].diff_cents <= o.tolerance_cents);
  assert o.provenance_ok == (digest.JS? && |digest.s| >= 7 && digest.s[..7] == "sha256:");
  assert o.compliant == ((forall k :: 0 <= k < |o.tie_outs| ==> !o.tie_outs[k].given || o.tie_outs[k].within) && o.provenance_ok);
  assert o.source_tool_id == (if source.JS? && source.s != "" then source.s else DefaultSource);
  assert o.has_digest == (digest.JS? && digest.s != "");
  assert o.has_digest && digest.JS? ==> o.schedule_digest == digest.s;
  assert o.num_payments == (if numPayments.JU? then JN else numPayments);
  assert o.has_markup == (markup.JN? || markup.JB? || markup.JNum?);
  assert o.markup_pct == SafeNum(markup, 0.0);
  assert o.dealer_reserve_disclosed == (if reserve.JB? then reserve.b else if reserve.JNum? then reserve.x != 0.0 else if reserve.JS? then reserve.s != [] else reserve.JInf? || reserve.JA? || reserve.JO?);
  assert o.has_note == note.JS?;
  assert o.has_note ==> o.declaration_note == note.s;
  assert o.dealer_note == "This dealer-participation record is ASSERTED and receipt-bound only -- a fair-lending ADJACENCY note (dealer markup/reserve practices are a known ECOA/Reg B disparate-impact risk area), NOT a discrimination determination. No disparate-impact or disparate-treatment analysis is computed here.";
  assert o.disambiguation == "check_retail_installment_disclosures ties the declared cash-price/downpayment/prepaid-finance-charge inputs against a REUSED amortization schedule (art-332, and where TVM-derived, art-324..331) -- it does not compute or verify the amortization itself, and a wrong schedule_digest/totals yields a faithfully wrong tie-out.";
  assert o.regulatory_basis == "12 CFR 1026.18(b)/(d)/(h) (Reg Z retail-installment TILA disclosures: amount financed, finance charge, total of payments) and 1026.18(d)(1)(i) (finance-charge tolerance).";
}
// Witness lemmas on concrete inputs covering the main branches.
lemma WitnessStandardTie() returns (o: Out)
  ensures o.compliant && o.amount_financed == 8700.0 && o.total_of_payments == 11000.0 && o.finance_charge == 2300.0
  ensures o.tolerance_cents == 500 && |o.tie_outs| == 3
  ensures o.tie_outs[0].given && o.tie_outs[0].diff_cents == 100 && o.tie_outs[0].within && o.tie_outs[0].tag == "amount_financed"
  ensures o.tie_outs[1].given && o.tie_outs[1].diff_cents == 0 && o.tie_outs[1].within
  ensures !o.tie_outs[2].given
  ensures o.provenance_ok && o.source_tool_id == "art-332-build-amortization-schedule" && o.schedule_digest == "sha256:abc123" && o.has_digest
  ensures o.has_markup && o.markup_pct == 2.5 && !o.dealer_reserve_disclosed && o.has_note && o.declaration_note == "note"
{
  o := Model(JNum(10000.0), JNum(1000.0), JNum(200.0), JNum(500.0), JNum(9000.0), JNum(2000.0), JNum(60.0), JNum(8701.0), JNum(2300.0), JN, JNum(500.0), JU, JS("sha256:abc123"), JNum(2.5), JB(false), JS("note"));
}

lemma WitnessToleranceFloorAndFallbacks() returns (o: Out)
  ensures |o.tie_outs| == 3
  ensures o.tolerance_cents == 0 && o.amount_financed == 0.5 && o.total_principal == 0.01 && o.total_of_payments == 0.01 && o.finance_charge == -0.49
  ensures !o.tie_outs[0].given && o.tie_outs[1].given && o.tie_outs[1].diff_cents == 49 && !o.tie_outs[1].within
  ensures o.source_tool_id == "art-332-build-amortization-schedule" && o.num_payments == JN && !o.has_markup && o.dealer_reserve_disclosed && !o.has_note
  ensures !o.compliant && !o.provenance_ok
{
  var d: J := JS("SHA256:zz");
  assert d.JS? && |d.s| == 9;
  assert d.s[..7] == "SHA256:";
  assert d.s[..7] != "sha256:";
  o := Model(JN, JB(true), JU, JNum(-1.5), JNum(0.005), JN, JU, JN, JNum(0.0), JN, JNum(-20.4), JS(""), d, JNaN, JS("yes"), JN);
  assert !o.provenance_ok;
}

lemma WitnessBoundaryCentsAndMarkup() returns (o: Out)
  ensures o.amount_financed == 0.01 && o.total_of_payments == 1.0 && o.finance_charge == 0.99
  ensures |o.tie_outs| == 3
  ensures o.tolerance_cents == 500 && o.tie_outs[0].disclosed == 0.015 && o.tie_outs[0].diff_cents == 1 && o.tie_outs[0].within
  ensures !o.provenance_ok && !o.compliant && o.num_payments == JB(true)
  ensures o.has_markup && o.markup_pct == 0.0 && !o.dealer_reserve_disclosed
{
  o := Model(JNum(0.005), JNum(0.0), JN, JN, JNum(1.0), JN, JB(true), JNum(0.015), JN, JNum(1.0), JU, JU, JU, JB(false), JNum(0.0), JNaN);
}
