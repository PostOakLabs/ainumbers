// Model of the MLA charge inclusion classifier: a closed lookup over the charge
// types named by 32 CFR 232.4, with the credit card and short-term loan flags
// deciding the conditional cases.
//
// The raw parameter object is tagged by value kind. The table lookup converts the
// charge type to a property name, so a one-element list is found like its element;
// charge types with their own conversion members are outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

function roundToCents(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundToCentsMono(a: real, b: real)
  requires a <= b
  ensures roundToCents(a) <= roundToCents(b)
{
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

const SHORT_TERM_FACTS: seq<char> := "whether the creditor is a Federal credit union or an insured depository institution, whether the loan is a short-term, small amount loan, and whether the application fee was charged no more than once in any rolling 12-month period"

const SHORT_TERM_PREDICATES: seq<char> := "the 32 CFR 232.4(c)(1)(iii)(B) carve-out turns on three facts this node does not collect: " + SHORT_TERM_FACTS

predicate IsAlwaysIncluded(ct: seq<char>)
{
  ct == "credit_insurance_premium" ||
  ct == "single_premium_credit_insurance_charge" ||
  ct == "debt_cancellation_fee" ||
  ct == "debt_suspension_fee" ||
  ct == "credit_related_ancillary_product_fee"
}

predicate IsKnown(ct: seq<char>)
{
  IsAlwaysIncluded(ct) ||
  ct == "finance_charge" ||
  ct == "application_fee" ||
  ct == "participation_fee" ||
  ct == "other_credit_card_fee"
}

function Charge(pp: J): J { Get(pp, "charge_type") }

predicate CardFlag(pp: J) { Get(pp, "is_credit_card_account") == JBool(true) }

predicate ShortFlag(pp: J) { Get(pp, "short_term_exception_claimed") == JBool(true) }

predicate Known(ct: J)
{
  IsAlwaysIncluded(Elem(ct)) || ct == JStr("finance_charge") || ct == JStr("application_fee") ||
  ct == JStr("participation_fee") || ct == JStr("other_credit_card_fee")
}

predicate InDomain(pp: J)
{
  Converts(Charge(pp))
}

function TextOrNull(s: seq<char>): J
{
  if s == [] then JNull else JStr(s)
}

datatype Out = Out(
  charge_type: J,
  is_credit_card_account: bool,
  short_term_exception_claimed: bool,
  included_in_mapr: J,
  citation: J,
  basis: J,
  conditional_limit_usd: J,
  manual_review_required: bool,
  manual_review_reason: J
)

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures o.charge_type == Charge(pp)
  // SPEC S2
  ensures o.is_credit_card_account == CardFlag(pp)
  // SPEC S3
  ensures o.short_term_exception_claimed == ShortFlag(pp)
  // SPEC S4
  ensures IsAlwaysIncluded(Elem(Charge(pp))) ==> (o.included_in_mapr == JBool(true) && o.citation != JNull && o.basis != JNull)
  // SPEC S5
  ensures Charge(pp) == JStr("finance_charge") ==> (o.included_in_mapr == JBool(true) && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(A)") && o.basis != JNull)
  // SPEC S6
  ensures Charge(pp) == JStr("application_fee") && !ShortFlag(pp) ==> (o.included_in_mapr == JBool(true) && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(B)") && o.basis != JNull)
  // SPEC S7
  ensures Charge(pp) == JStr("application_fee") && ShortFlag(pp) ==> (o.included_in_mapr == JStr("conditional") && o.manual_review_required && o.manual_review_reason != JNull && o.basis != JNull)
  // SPEC S8
  ensures Charge(pp) == JStr("participation_fee") && CardFlag(pp) ==> (o.included_in_mapr == JStr("conditional") && o.conditional_limit_usd == JNum("100") && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(C); 232.4(c)(2)(ii)(B); 232.4(d)(1)"))
  // SPEC S9
  ensures Charge(pp) == JStr("participation_fee") && !CardFlag(pp) ==> (o.included_in_mapr == JBool(true) && o.conditional_limit_usd == JNull && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(C)"))
  // SPEC S10
  ensures Charge(pp) == JStr("other_credit_card_fee") && CardFlag(pp) ==> (o.included_in_mapr == JStr("conditional") && o.citation == JStr("32 CFR 232.4(d)(1); 232.4(d)(3)"))
  // SPEC S11
  ensures Charge(pp) == JStr("other_credit_card_fee") && !CardFlag(pp) ==> (o.included_in_mapr == JBool(false) && o.citation == JStr("32 CFR 232.4(c)(1)"))
  // SPEC S12
  ensures !Known(Charge(pp)) ==> (o.included_in_mapr == JNull && o.citation == JNull && o.basis == JNull && o.conditional_limit_usd == JNull && !o.manual_review_required && o.manual_review_reason == JNull)
  // SPEC S13
  ensures Known(Charge(pp)) ==> (o.citation != JNull && o.basis != JNull)
  // SPEC S14
  ensures o.manual_review_required ==> o.manual_review_reason != JNull
  // SPEC S15
  ensures (o.conditional_limit_usd == JNum("100")) == (Charge(pp) == JStr("participation_fee") && CardFlag(pp))
  // CANDIDATE S16
  ensures Charge(pp) == JStr("application_fee") && ShortFlag(pp) ==> o.manual_review_reason == JStr(SHORT_TERM_PREDICATES)
{
  var ct := Charge(pp);
  var cc := CardFlag(pp);
  var ste := ShortFlag(pp);
  var included: int := -1;
  var cit: seq<char> := [];
  var bas: seq<char> := [];
  var lim: J := JNull;
  var mrr: bool := false;
  var mreason: seq<char> := [];

  if IsAlwaysIncluded(Elem(ct)) {
    included := 1;
    if Elem(ct) == "credit_related_ancillary_product_fee" {
      cit := "32 CFR 232.4(c)(1)(ii)";
    } else {
      cit := "32 CFR 232.4(c)(1)(i)";
    }
    bas := "Included in the MAPR by " + cit + ", and 32 CFR 232.4(d)(2) names this charge as ineligible for the bona fide fee exclusion, so a credit card account does not change the answer.";
  } else if ct == JStr("finance_charge") {
    included := 1;
    cit := "32 CFR 232.4(c)(1)(iii)(A)";
    bas := "Finance charges associated with the consumer credit are included by 32 CFR 232.4(c)(1)(iii)(A), and the 232.4(d)(1) exclusion reaches only a bona fide fee other than a periodic rate, which a finance charge is not.";
  } else if ct == JStr("application_fee") {
    cit := "32 CFR 232.4(c)(1)(iii)(B)";
    if ste {
      included := 2;
      mrr := true;
      mreason := SHORT_TERM_PREDICATES;
      bas := "Application fees are included by 32 CFR 232.4(c)(1)(iii)(B), but the caller claims the short-term small amount loan carve-out, which this closed-set lookup cannot resolve without " + SHORT_TERM_FACTS + ".";
    } else {
      included := 1;
      bas := "Application fees charged to a covered borrower who applies for consumer credit are included by 32 CFR 232.4(c)(1)(iii)(B); the short-term small amount loan carve-out is not claimed here.";
    }
  } else if ct == JStr("participation_fee") {
    if cc {
      included := 2;
      cit := "32 CFR 232.4(c)(1)(iii)(C); 232.4(c)(2)(ii)(B); 232.4(d)(1)";
      lim := JNum("100");
      bas := "A participation fee is included by 32 CFR 232.4(c)(1)(iii)(C) subject to 232.4(c)(2)(ii)(B); on a credit card account a bona fide participation fee may be excluded under 232.4(d)(1), and the $100 per annum figure named here comes from the no balance billing cycle rule of 232.4(c)(2)(ii)(B), which by its own terms does not apply to a bona fide participation fee imposed under paragraph (d).";
    } else {
      included := 1;
      cit := "32 CFR 232.4(c)(1)(iii)(C)";
      bas := "A participation fee is included by 32 CFR 232.4(c)(1)(iii)(C), and the bona fide fee exclusion of 232.4(d)(1) reaches credit card accounts only, so it cannot apply here.";
    }
  } else if ct == JStr("other_credit_card_fee") {
    if cc {
      included := 2;
      cit := "32 CFR 232.4(d)(1); 232.4(d)(3)";
      bas := "On a credit card account this fee is excludable under 32 CFR 232.4(d)(1) only to the extent it is a bona fide fee other than a periodic rate and is reasonable for that type of fee under the 232.4(d)(3) like-kind and safe harbor standards, which rest on comparative market facts this node does not collect.";
    } else {
      included := 0;
      cit := "32 CFR 232.4(c)(1)";
      bas := "This charge is not among those 32 CFR 232.4(c)(1) requires to be included, and the bona fide fee exclusion of 232.4(d) does not arise because it reaches credit card accounts only.";
    }
  }

  var inc: J := if included == 1 then JBool(true) else if included == 0 then JBool(false) else if included == 2 then JStr("conditional") else JNull;
  o := Out(ct, cc, ste, inc, TextOrNull(cit), TextOrNull(bas), lim, mrr, TextOrNull(mreason));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.charge_type == Charge(pp);
  assert o.is_credit_card_account == CardFlag(pp);
  assert o.short_term_exception_claimed == ShortFlag(pp);
  assert IsAlwaysIncluded(Elem(Charge(pp))) ==> (o.included_in_mapr == JBool(true) && o.citation != JNull && o.basis != JNull);
  assert Charge(pp) == JStr("finance_charge") ==> (o.included_in_mapr == JBool(true) && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(A)") && o.basis != JNull);
  assert Charge(pp) == JStr("application_fee") && !ShortFlag(pp) ==> (o.included_in_mapr == JBool(true) && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(B)") && o.basis != JNull);
  assert Charge(pp) == JStr("application_fee") && ShortFlag(pp) ==> (o.included_in_mapr == JStr("conditional") && o.manual_review_required && o.manual_review_reason != JNull && o.basis != JNull);
  assert Charge(pp) == JStr("participation_fee") && CardFlag(pp) ==> (o.included_in_mapr == JStr("conditional") && o.conditional_limit_usd == JNum("100") && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(C); 232.4(c)(2)(ii)(B); 232.4(d)(1)"));
  assert Charge(pp) == JStr("participation_fee") && !CardFlag(pp) ==> (o.included_in_mapr == JBool(true) && o.conditional_limit_usd == JNull && o.citation == JStr("32 CFR 232.4(c)(1)(iii)(C)"));
  assert Charge(pp) == JStr("other_credit_card_fee") && CardFlag(pp) ==> (o.included_in_mapr == JStr("conditional") && o.citation == JStr("32 CFR 232.4(d)(1); 232.4(d)(3)"));
  assert Charge(pp) == JStr("other_credit_card_fee") && !CardFlag(pp) ==> (o.included_in_mapr == JBool(false) && o.citation == JStr("32 CFR 232.4(c)(1)"));
  assert !Known(Charge(pp)) ==> (o.included_in_mapr == JNull && o.citation == JNull && o.basis == JNull && o.conditional_limit_usd == JNull && !o.manual_review_required && o.manual_review_reason == JNull);
  assert Known(Charge(pp)) ==> (o.citation != JNull && o.basis != JNull);
  assert o.manual_review_required ==> o.manual_review_reason != JNull;
  assert (o.conditional_limit_usd == JNum("100")) == (Charge(pp) == JStr("participation_fee") && CardFlag(pp));
  assert Charge(pp) == JStr("application_fee") && ShortFlag(pp) ==> o.manual_review_reason == JStr(SHORT_TERM_PREDICATES);
}
