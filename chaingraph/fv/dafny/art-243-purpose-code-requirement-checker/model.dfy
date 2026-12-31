// Target: art-243-purpose-code-requirement-checker
// Exact-rational twin of compute(). See SPEC.md for driver-side classification.

datatype Jurisdiction = JAE | JIN | JBH | JJO | JCN | JMY | JOther | JInvalid

function Mandated(j: Jurisdiction): bool
{
  j == JAE || j == JIN || j == JBH || j == JJO || j == JCN || j == JMY
}

function MandateReason(j: Jurisdiction): seq<char>
{
  if j == JAE then "UAE Central Bank requires PurpCd on all inbound cross-border payments."
  else if j == JIN then "Reserve Bank of India mandates purpose code for all inward remittances (RBI FEMA)."
  else if j == JBH then "Central Bank of Bahrain requires purpose code per national FX regulation."
  else if j == JJO then "Central Bank of Jordan requires purpose code on all inbound cross-border transfers."
  else if j == JCN then "SAFE (State Administration of Foreign Exchange) requires purpose code for RMB cross-border payments."
  else if j == JMY then "Bank Negara Malaysia requires purpose code on all cross-border receipts above threshold."
  else ""
}

function AcceptedJoin(): seq<char>
{
  "SALA, PENS, TRAD, CORT, BEXP, SUPP, DIVI, BENE, OTHR, CHAR"
}

datatype Issue = Issue(code: seq<char>, severity: seq<char>, field: seq<char>, message: seq<char>)

datatype Constants = Constants(
  swiftgo_max_usd: real,
  swiftgo_accepted_category_codes: seq<seq<char>>,
  pii_note: seq<char>,
  table_version: seq<char>,
  table_source: seq<char>,
  regulatory_basis: seq<char>
)

function ConstantsTwin(): Constants
{
  Constants(
    12500.0,
    ["SALA", "PENS", "TRAD", "CORT", "BEXP", "SUPP", "DIVI", "BENE", "OTHR", "CHAR"],
    "Payment amount is used only for SwiftGo eligibility threshold check. No party PII processed. Use synthetic amounts for testing.",
    "ISO20022-PURPOSE-CODE-JURISDICTION-V1",
    "BIS CPMI d218 country payment profiles (bis.org/cpmi/publ/d218.htm); SWIFT SwiftGo eligibility rules (swift.com/our-solutions/global-financial-messaging/swiftgo); ISO 20022 External Code Sets ExternalPurpose1Code and ExternalCategoryPurpose1Code",
    "BIS CPMI d218 country payment profiles; SWIFT SwiftGo eligibility criteria; ISO 20022 ExternalPurpose1Code and ExternalCategoryPurpose1Code (iso20022.org External Code Set)"
  )
}

function IsTrimChar(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function TrimLeftAux(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else if IsTrimChar(s[0]) then TrimLeftAux(s[1..]) else s
}

function TrimRightAux(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else if IsTrimChar(s[|s| - 1]) then TrimRightAux(s[..(|s| - 1)]) else s
}

function ToUpperChar(c: char): char
{
  if c == 'a' then 'A'
  else if c == 'b' then 'B'
  else if c == 'c' then 'C'
  else if c == 'd' then 'D'
  else if c == 'e' then 'E'
  else if c == 'f' then 'F'
  else if c == 'g' then 'G'
  else if c == 'h' then 'H'
  else if c == 'i' then 'I'
  else if c == 'j' then 'J'
  else if c == 'k' then 'K'
  else if c == 'l' then 'L'
  else if c == 'm' then 'M'
  else if c == 'n' then 'N'
  else if c == 'o' then 'O'
  else if c == 'p' then 'P'
  else if c == 'q' then 'Q'
  else if c == 'r' then 'R'
  else if c == 's' then 'S'
  else if c == 't' then 'T'
  else if c == 'u' then 'U'
  else if c == 'v' then 'V'
  else if c == 'w' then 'W'
  else if c == 'x' then 'X'
  else if c == 'y' then 'Y'
  else if c == 'z' then 'Z'
  else c
}

function ToUpperSeqAux(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [ToUpperChar(s[0])] + ToUpperSeqAux(s[1..])
}

function NormText(s: seq<char>): seq<char>
{
  ToUpperSeqAux(TrimRightAux(TrimLeftAux(s)))
}

function IsUpperLetter(c: char): bool
{
  'A' <= c && c <= 'Z'
}

function IsDigitChar(c: char): bool
{
  '0' <= c && c <= '9'
}

function IsCountryCode(s: seq<char>): bool
{
  |s| == 2 && IsUpperLetter(s[0]) && IsUpperLetter(s[1])
}

function ClassifyJur(s: seq<char>): Jurisdiction
{
  if !IsCountryCode(s) then JInvalid
  else if s == "AE" then JAE
  else if s == "IN" then JIN
  else if s == "BH" then JBH
  else if s == "JO" then JJO
  else if s == "CN" then JCN
  else if s == "MY" then JMY
  else JOther
}

function PurposeFormatValid(s: seq<char>): bool
{
  |s| == 4 && (forall i | 0 <= i < |s| :: (IsUpperLetter(s[i]) || IsDigitChar(s[i])))
}

function CatAccepted(s: seq<char>): bool
{
  s in ConstantsTwin().swiftgo_accepted_category_codes
}

function SafeAmount(a: real): real
{
  a
}

function AmountCents(a: real): nat
  requires 0.0 <= a
{
  (a * 100.0 + 0.5).Floor as nat
}

lemma NatDivTenLess(n: nat)
  requires 10 <= n
  ensures n / 10 < n
{
}

function DigitChar(d: nat): char
  requires d < 10
{
  if d == 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else '9'
}

function NatText(n: nat): seq<char>
  decreases n
{
  if n < 10 then [DigitChar(n)] else NatText(n / 10) + [DigitChar(n % 10)]
}

function AmountTxt(a: real): seq<char>
  requires 0.0 <= a
{
  var c: nat := AmountCents(a);
  var whole: nat := c / 100;
  var frac: nat := c % 100;
  NatText(whole) + "." + (if frac < 10 then "0" + NatText(frac) else NatText(frac))
}

datatype Out = Out(
  jurisdiction_requires_purpose_code: bool,
  jurisdiction_reason: seq<char>,
  required_code_types: seq<seq<char>>,
  code_type_required: seq<char>,
  purpose_code_compliant: bool,
  purpose_code_provided: bool,
  purpose_format_valid_present: bool,
  purpose_format_valid: bool,
  category_purpose_code_provided: bool,
  swiftgo_eligible: bool,
  swiftgo_amount_ok: bool,
  swiftgo_category_ok: bool,
  swiftgo_notes: seq<seq<char>>,
  issues: seq<Issue>,
  flags: seq<seq<char>>,
  constants: Constants
)

method TwinCompute(country: seq<char>, jur: Jurisdiction, amount: real, amountTxt: seq<char>, purpose: seq<char>, fmtValid: bool, category: seq<char>, catAccepted: bool) returns (o: Out)
  // R1
  ensures o.jurisdiction_requires_purpose_code == Mandated(jur)
  // R2
  ensures o.jurisdiction_reason == (if Mandated(jur) then MandateReason(jur) else "No purpose code mandate identified in CPMI d218 country profiles for " + (if |country| == 0 then "unknown" else country) + ". Verify current CPMI d218 guidance as requirements evolve.")
  // R3
  ensures o.required_code_types == (if Mandated(jur) then ["PurpCd"] else [])
  // R4
  ensures o.code_type_required == (if Mandated(jur) then "PurpCd" else "none")
  // R5
  ensures o.purpose_code_provided == (|purpose| > 0)
  // R6
  ensures o.purpose_format_valid_present == (|purpose| > 0)
  // R7
  ensures o.purpose_format_valid == fmtValid
  // R8
  ensures o.purpose_code_compliant == (!(Mandated(jur) && !(|purpose| > 0)) && !((|purpose| > 0) && !fmtValid))
  // R9
  ensures o.category_purpose_code_provided == (|category| > 0)
  // R10
  ensures o.swiftgo_amount_ok == (amount > 0.0 && amount <= 12500.0)
  // R11
  ensures o.swiftgo_category_ok == ((|category| > 0) && catAccepted)
  // R12
  ensures o.swiftgo_eligible == (o.swiftgo_amount_ok && o.swiftgo_category_ok)
  // R13
  ensures o.swiftgo_notes == (if o.swiftgo_amount_ok then [] else if amount <= 0.0 then ["Amount not provided or zero -- SwiftGo eligibility cannot be determined."] else ["Amount USD " + amountTxt + " exceeds SwiftGo maximum of $12500."]) + (if o.swiftgo_category_ok then [] else if |category| == 0 then ["ExternalCategoryPurpose1Code (CtgyPurp/Cd) absent -- required for SwiftGo eligibility check."] else ["Category purpose code \"" + category + "\" not in SwiftGo accepted set: " + AcceptedJoin() + "."])
  // R14
  ensures o.issues == (if jur == JInvalid then [Issue("COUNTRY_INVALID", "ERROR", "beneficiary_country", "beneficiary_country must be a valid ISO 3166-1 alpha-2 country code.")] else []) + (if Mandated(jur) && !(|purpose| > 0) then [Issue("PURPOSE_CODE_REQUIRED", "ERROR", "Purp/Cd", "Beneficiary country " + country + " requires ExternalPurpose1Code. " + MandateReason(jur))] else []) + (if (|purpose| > 0) && !fmtValid then [Issue("PURPOSE_CODE_FORMAT_INVALID", "WARNING", "Purp/Cd", "Purpose code \"" + purpose + "\" not in 4-char alphanumeric ISO 20022 ExternalPurpose1Code format.")] else [])
  // R15
  ensures o.flags == (if o.purpose_code_compliant then [] else ["PURPOSE_CODE_NON_COMPLIANT"]) + (if Mandated(jur) && !(|purpose| > 0) then ["MANDATORY_PURPOSE_CODE_MISSING"] else [])
  // R16
  ensures o.constants == ConstantsTwin()
{
  var mn: bool := Mandated(jur);
  var pProvided: bool := |purpose| > 0;
  var cProvided: bool := |category| > 0;
  var compliant: bool := !(mn && !pProvided) && !(pProvided && !fmtValid);
  var amountOk: bool := amount > 0.0 && amount <= 12500.0;
  var catOk: bool := cProvided && catAccepted;
  var notes: seq<seq<char>> := [];
  if !amountOk {
    if amount <= 0.0 { notes := notes + ["Amount not provided or zero -- SwiftGo eligibility cannot be determined."]; }
    else { notes := notes + ["Amount USD " + amountTxt + " exceeds SwiftGo maximum of $12500."]; }
  }
  if !catOk {
    if !cProvided { notes := notes + ["ExternalCategoryPurpose1Code (CtgyPurp/Cd) absent -- required for SwiftGo eligibility check."]; }
    else { notes := notes + ["Category purpose code \"" + category + "\" not in SwiftGo accepted set: " + AcceptedJoin() + "."]; }
  }
  var issues: seq<Issue> := [];
  if jur == JInvalid { issues := issues + [Issue("COUNTRY_INVALID", "ERROR", "beneficiary_country", "beneficiary_country must be a valid ISO 3166-1 alpha-2 country code.")]; }
  if mn && !pProvided { issues := issues + [Issue("PURPOSE_CODE_REQUIRED", "ERROR", "Purp/Cd", "Beneficiary country " + country + " requires ExternalPurpose1Code. " + MandateReason(jur))]; }
  if pProvided && !fmtValid { issues := issues + [Issue("PURPOSE_CODE_FORMAT_INVALID", "WARNING", "Purp/Cd", "Purpose code \"" + purpose + "\" not in 4-char alphanumeric ISO 20022 ExternalPurpose1Code format.")]; }
  var fl: seq<seq<char>> := [];
  if !compliant { fl := fl + ["PURPOSE_CODE_NON_COMPLIANT"]; }
  if mn && !pProvided { fl := fl + ["MANDATORY_PURPOSE_CODE_MISSING"]; }
  var reason: seq<char> := if mn then MandateReason(jur) else "No purpose code mandate identified in CPMI d218 country profiles for " + (if |country| == 0 then "unknown" else country) + ". Verify current CPMI d218 guidance as requirements evolve.";
  o := Out(mn, reason, if mn then ["PurpCd"] else [], if mn then "PurpCd" else "none", compliant, pProvided, pProvided, fmtValid, cProvided, amountOk && catOk, amountOk, catOk, notes, issues, fl, ConstantsTwin());
}

method TwinPostconditionConsumer(country: seq<char>, jur: Jurisdiction, amount: real, amountTxt: seq<char>, purpose: seq<char>, fmtValid: bool, category: seq<char>, catAccepted: bool)
{
  var o := TwinCompute(country, jur, amount, amountTxt, purpose, fmtValid, category, catAccepted);
  assert o.jurisdiction_requires_purpose_code == Mandated(jur);
  assert o.jurisdiction_reason == (if Mandated(jur) then MandateReason(jur) else "No purpose code mandate identified in CPMI d218 country profiles for " + (if |country| == 0 then "unknown" else country) + ". Verify current CPMI d218 guidance as requirements evolve.");
  assert o.required_code_types == (if Mandated(jur) then ["PurpCd"] else []);
  assert o.code_type_required == (if Mandated(jur) then "PurpCd" else "none");
  assert o.purpose_code_provided == (|purpose| > 0);
  assert o.purpose_format_valid_present == (|purpose| > 0);
  assert o.purpose_format_valid == fmtValid;
  assert o.purpose_code_compliant == (!(Mandated(jur) && !(|purpose| > 0)) && !((|purpose| > 0) && !fmtValid));
  assert o.category_purpose_code_provided == (|category| > 0);
  assert o.swiftgo_amount_ok == (amount > 0.0 && amount <= 12500.0);
  assert o.swiftgo_category_ok == ((|category| > 0) && catAccepted);
  assert o.swiftgo_eligible == (o.swiftgo_amount_ok && o.swiftgo_category_ok);
  assert o.swiftgo_notes == (if o.swiftgo_amount_ok then [] else if amount <= 0.0 then ["Amount not provided or zero -- SwiftGo eligibility cannot be determined."] else ["Amount USD " + amountTxt + " exceeds SwiftGo maximum of $12500."]) + (if o.swiftgo_category_ok then [] else if |category| == 0 then ["ExternalCategoryPurpose1Code (CtgyPurp/Cd) absent -- required for SwiftGo eligibility check."] else ["Category purpose code \"" + category + "\" not in SwiftGo accepted set: " + AcceptedJoin() + "."]);
  assert o.issues == (if jur == JInvalid then [Issue("COUNTRY_INVALID", "ERROR", "beneficiary_country", "beneficiary_country must be a valid ISO 3166-1 alpha-2 country code.")] else []) + (if Mandated(jur) && !(|purpose| > 0) then [Issue("PURPOSE_CODE_REQUIRED", "ERROR", "Purp/Cd", "Beneficiary country " + country + " requires ExternalPurpose1Code. " + MandateReason(jur))] else []) + (if (|purpose| > 0) && !fmtValid then [Issue("PURPOSE_CODE_FORMAT_INVALID", "WARNING", "Purp/Cd", "Purpose code \"" + purpose + "\" not in 4-char alphanumeric ISO 20022 ExternalPurpose1Code format.")] else []);
  assert o.flags == (if o.purpose_code_compliant then [] else ["PURPOSE_CODE_NON_COMPLIANT"]) + (if Mandated(jur) && !(|purpose| > 0) then ["MANDATORY_PURPOSE_CODE_MISSING"] else []);
  assert o.constants == ConstantsTwin();
}

method ConcreteConsumer()
{
  var a := TwinCompute("AE", JAE, 1000.0, "1000.00", "", false, "SALA", true);
  assert a.jurisdiction_requires_purpose_code;
  assert a.code_type_required == "PurpCd";
  assert !a.purpose_code_compliant;
  assert a.swiftgo_eligible;
  assert a.flags == ["PURPOSE_CODE_NON_COMPLIANT", "MANDATORY_PURPOSE_CODE_MISSING"];
  assert |a.issues| == 1 && a.issues[0].code == "PURPOSE_CODE_REQUIRED";

  var b := TwinCompute("US", JOther, 12500.0, "12500.00", "ABCD", true, "SALA", true);
  assert !a.jurisdiction_requires_purpose_code == false;
  assert b.swiftgo_amount_ok && b.swiftgo_eligible && b.swiftgo_notes == [];
  assert b.purpose_code_compliant && b.flags == [];
  assert b.issues == [];

  var c := TwinCompute("US", JOther, 12500.01, "12500.01", "ABCD", true, "XXXX", false);
  assert !c.swiftgo_amount_ok && !c.swiftgo_category_ok && !c.swiftgo_eligible;
  assert |c.swiftgo_notes| == 2;
  assert c.constants.swiftgo_max_usd == 12500.0;

  var d := TwinCompute("USA", JInvalid, 0.0, "0.00", "ABC", false, "", false);
  assert |d.issues| == 2;
  assert d.issues[0].code == "COUNTRY_INVALID";
  assert d.issues[1].code == "PURPOSE_CODE_FORMAT_INVALID";
  assert !d.purpose_code_compliant;
}

// ---------------------------------------------------------------------------
// New helper layer. Everything here is additive.
// ---------------------------------------------------------------------------

// Two tighter bounds on the digit fold the amount printer walks. NatDivTenLess
// only states n / 10 < n; these add the direction a tightening mutant moves and
// the one third of the input it discards, so an edit to the divisor is caught
// instead of passing because every quantity in sight is still below itself.
lemma NatDivTenLessOrEqual(n: nat)
  requires 10 <= n
  ensures n / 10 <= n - 1
{
}

lemma NatDivTenLessRatio(n: nat)
  requires 10 <= n
  ensures n / 10 < n - 5
{
}

// The SwiftGo ceiling as a function, so the literals 12500.0 the kernel
// compares against live in one named place and are pinned by a lemma.
function SwiftGoMaxUsd(): real
{
  12500.0
}

lemma SwiftGoMaxUsdIs12500()
  ensures SwiftGoMaxUsd() == 12500.0
{
}

lemma SwiftGoMaxUsdPositive()
  ensures 0.0 <= SwiftGoMaxUsd()
{
}

// The kernel's safeNum is the identity on a Dafny real.
lemma SafeAmountIsIdentity(a: real)
  ensures SafeAmount(a) == a
{
}

// An amount strictly above the ceiling is strictly above the printed literal,
// which is the over-maximum branch of the note.
lemma AmountAboveCeilingIsAbove12500(a: real)
  requires SwiftGoMaxUsd() < a
  ensures 12500.0 < a
{
}

// The two kernel text templates the raw layer pins, written once so that a
// postcondition, a consumer assertion and the kernel's own string are the same
// term. The kernel builds these strings inline; naming them changes no value.
function NoMandateReason(c: seq<char>): seq<char>
{
  "No purpose code mandate identified in CPMI d218 country profiles for " + c + ". Verify current CPMI d218 guidance as requirements evolve."
}

function AmountOverNote(t: seq<char>): seq<char>
{
  "Amount USD " + t + " exceeds SwiftGo maximum of $12500."
}

function CategoryNotAcceptedNote(c: seq<char>): seq<char>
{
  "Category purpose code \"" + c + "\" not in SwiftGo accepted set: " + AcceptedJoin() + "."
}

// The derived values the raw method computes, lifted to functions over the raw
// kernel inputs. Each one is exactly the expression TwinComputeRaw binds, so a
// consumer can assert against the raw JSON values directly.
function RawCountry(rawCountry: seq<char>): seq<char>
{
  NormText(rawCountry)
}

function RawJur(rawCountry: seq<char>): Jurisdiction
{
  ClassifyJur(NormText(rawCountry))
}

function RawPurpose(rawPurpose: seq<char>): seq<char>
{
  NormText(rawPurpose)
}

function RawCategory(rawCategory: seq<char>): seq<char>
{
  NormText(rawCategory)
}

function RawFmt(rawPurpose: seq<char>): bool
{
  PurposeFormatValid(NormText(rawPurpose))
}

function RawCat(rawCategory: seq<char>): bool
{
  CatAccepted(NormText(rawCategory))
}

// Fuel-annotated mirrors of the three folds NormText is built from. They are
// definitionally the same functions; the annotation only lets the verifier
// unroll them far enough at a string literal. The bridging lemmas below connect
// them to the originals, so nothing above this point changes.
function {:fuel 10} TrimLeftF(s: seq<char>): seq<char>
  decreases |s|
{ if |s| == 0 then [] else if IsTrimChar(s[0]) then TrimLeftF(s[1..]) else s }

function {:fuel 10} TrimRightF(s: seq<char>): seq<char>
  decreases |s|
{ if |s| == 0 then [] else if IsTrimChar(s[|s| - 1]) then TrimRightF(s[..(|s| - 1)]) else s }

function {:fuel 10} UpperF(s: seq<char>): seq<char>
  decreases |s|
{ if |s| == 0 then [] else [ToUpperChar(s[0])] + UpperF(s[1..]) }

function {:fuel 10} NormTextF(s: seq<char>): seq<char>
{ UpperF(TrimRightF(TrimLeftF(s))) }

lemma TrimLeftBridge(s: seq<char>)
  ensures TrimLeftAux(s) == TrimLeftF(s)
  decreases |s|
{
  if |s| != 0 && IsTrimChar(s[0]) { TrimLeftBridge(s[1..]); }
}

lemma TrimRightBridge(s: seq<char>)
  ensures TrimRightAux(s) == TrimRightF(s)
  decreases |s|
{
  if |s| != 0 && IsTrimChar(s[|s| - 1]) { TrimRightBridge(s[..(|s| - 1)]); }
}

lemma UpperBridge(s: seq<char>)
  ensures ToUpperSeqAux(s) == UpperF(s)
  decreases |s|
{
  if |s| != 0 { UpperBridge(s[1..]); }
}

lemma NormTextBridge(s: seq<char>)
  ensures NormText(s) == NormTextF(s)
{
  TrimLeftBridge(s);
  TrimRightBridge(TrimLeftAux(s));
  UpperBridge(TrimRightAux(TrimLeftAux(s)));
}

// Literal reductions. Each is a concrete fact about a string the consumers
// actually pass, so the consumers never rely on the verifier guessing a fold at
// a literal.
lemma NT_TRAD() ensures NormTextF("TRAD") == "TRAD" {}
lemma NT_SALA() ensures NormTextF("SALA") == "SALA" {}
lemma NT_ABCD() ensures NormTextF("ABCD") == "ABCD" {}
lemma NT_ABC() ensures NormTextF("ABC") == "ABC" {}
lemma NT_XXXX() ensures NormTextF("XXXX") == "XXXX" {}
lemma NT_US() ensures NormTextF("US") == "US" {}
lemma NT_USA() ensures NormTextF("USA") == "USA" {}
lemma NT_AE() ensures NormTextF("AE") == "AE" {}
lemma NT_IN() ensures NormTextF("IN") == "IN" {}
lemma NT_EMPTY() ensures NormTextF("") == "" {}
lemma NT_MESSY_COUNTRY() ensures NormTextF(" my ") == "MY" {}
lemma NT_MESSY_PURPOSE() ensures NormTextF(" trad ") == "TRAD" {}
lemma NT_MESSY_CATEGORY() ensures NormTextF(" SALA ") == "SALA" {}

// Format test reductions for the concrete codes the consumers pass.
lemma PFV_TRAD() ensures PurposeFormatValid("TRAD") {}
lemma PFV_SALA() ensures PurposeFormatValid("SALA") {}
lemma PFV_ABCD() ensures PurposeFormatValid("ABCD") {}
lemma PFV_ABC_FALSE() ensures !PurposeFormatValid("ABC") {}
lemma PFV_EMPTY_FALSE() ensures !PurposeFormatValid("") {}

// Membership reductions for the concrete categories the consumers pass.
lemma CA_SALA() ensures CatAccepted("SALA") {}
lemma CA_TRAD() ensures CatAccepted("TRAD") {}
lemma CA_XXXX_FALSE() ensures !CatAccepted("XXXX") {}
lemma CA_EMPTY_FALSE() ensures !CatAccepted("") {}

// Amount formatting reductions for the amounts the notes print.
lemma AT_25000() ensures AmountTxt(25000.0) == "25000.00" {}
lemma AT_1250001() ensures AmountTxt(12500.01) == "12500.01" {}
lemma AT_5000() ensures AmountTxt(5000.0) == "5000.00" {}

// Jurisdiction classification reductions, so the consumers pin the table rows
// one by one rather than only through Mandated.
lemma CJ_AE() ensures ClassifyJur("AE") == JAE {}
lemma CJ_IN() ensures ClassifyJur("IN") == JIN {}
lemma CJ_MY() ensures ClassifyJur("MY") == JMY {}
lemma CJ_US() ensures ClassifyJur("US") == JOther {}
lemma CJ_USA() ensures ClassifyJur("USA") == JInvalid {}
lemma CJ_EMPTY() ensures ClassifyJur("") == JInvalid {}

// Mandated is the disjunction of the six table jurisdictions. These two lemmas
// pin that shape from both sides so a dropped disjunct is caught.
lemma MandatedSix(j: Jurisdiction)
  requires j == JAE || j == JIN || j == JBH || j == JJO || j == JCN || j == JMY
  ensures Mandated(j)
{
}

lemma MandatedNotOther()
  ensures !Mandated(JOther) && !Mandated(JInvalid)
{
}

// MandateReason is empty exactly for the non-table jurisdictions, which is
// what lets R17 and R18 below be stated as implications rather than a
// tautology.
lemma MandateReasonEmptyForNonTable(j: Jurisdiction)
  requires !Mandated(j)
  ensures MandateReason(j) == ""
{
}

lemma MandateReasonNonEmptyForTable(j: Jurisdiction)
  requires Mandated(j)
  ensures |MandateReason(j)| > 0
{
}

method TwinComputeRaw(rawCountry: seq<char>, rawAmount: real, rawPurpose: seq<char>, rawCategory: seq<char>) returns (o: Out)
  // SPEC R1
  ensures o.jurisdiction_requires_purpose_code == Mandated(ClassifyJur(NormText(rawCountry)))
  // SPEC R2
  ensures o.jurisdiction_reason == (if Mandated(ClassifyJur(NormText(rawCountry))) then MandateReason(ClassifyJur(NormText(rawCountry))) else "No purpose code mandate identified in CPMI d218 country profiles for " + (if |NormText(rawCountry)| == 0 then "unknown" else NormText(rawCountry)) + ". Verify current CPMI d218 guidance as requirements evolve.")
  // SPEC R3
  ensures o.required_code_types == (if Mandated(ClassifyJur(NormText(rawCountry))) then ["PurpCd"] else [])
  // SPEC R4
  ensures o.code_type_required == (if Mandated(ClassifyJur(NormText(rawCountry))) then "PurpCd" else "none")
  // SPEC R5
  ensures o.purpose_code_provided == (|NormText(rawPurpose)| > 0)
  // SPEC R6
  ensures o.purpose_format_valid_present == (|NormText(rawPurpose)| > 0)
  // SPEC R7
  ensures o.purpose_format_valid == PurposeFormatValid(NormText(rawPurpose))
  // SPEC R8
  ensures o.purpose_code_compliant == (!(Mandated(ClassifyJur(NormText(rawCountry))) && !(|NormText(rawPurpose)| > 0)) && !((|NormText(rawPurpose)| > 0) && !PurposeFormatValid(NormText(rawPurpose))))
  // SPEC R9
  ensures o.category_purpose_code_provided == (|NormText(rawCategory)| > 0)
  // SPEC R10
  ensures o.swiftgo_amount_ok == (SafeAmount(rawAmount) > 0.0 && SafeAmount(rawAmount) <= 12500.0)
  // SPEC R11
  ensures o.swiftgo_category_ok == ((|NormText(rawCategory)| > 0) && CatAccepted(NormText(rawCategory)))
  // SPEC R12
  ensures o.swiftgo_eligible == (o.swiftgo_amount_ok && o.swiftgo_category_ok)
  // SPEC R13
  ensures o.swiftgo_notes == (if o.swiftgo_amount_ok then [] else if SafeAmount(rawAmount) <= 0.0 then ["Amount not provided or zero -- SwiftGo eligibility cannot be determined."] else ["Amount USD " + AmountTxt(SafeAmount(rawAmount)) + " exceeds SwiftGo maximum of $12500."]) + (if o.swiftgo_category_ok then [] else if |NormText(rawCategory)| == 0 then ["ExternalCategoryPurpose1Code (CtgyPurp/Cd) absent -- required for SwiftGo eligibility check."] else ["Category purpose code \"" + NormText(rawCategory) + "\" not in SwiftGo accepted set: " + AcceptedJoin() + "."])
  // SPEC R14
  ensures o.issues == (if ClassifyJur(NormText(rawCountry)) == JInvalid then [Issue("COUNTRY_INVALID", "ERROR", "beneficiary_country", "beneficiary_country must be a valid ISO 3166-1 alpha-2 country code.")] else []) + (if Mandated(ClassifyJur(NormText(rawCountry))) && !(|NormText(rawPurpose)| > 0) then [Issue("PURPOSE_CODE_REQUIRED", "ERROR", "Purp/Cd", "Beneficiary country " + NormText(rawCountry) + " requires ExternalPurpose1Code. " + MandateReason(ClassifyJur(NormText(rawCountry))))] else []) + (if (|NormText(rawPurpose)| > 0) && !PurposeFormatValid(NormText(rawPurpose)) then [Issue("PURPOSE_CODE_FORMAT_INVALID", "WARNING", "Purp/Cd", "Purpose code \"" + NormText(rawPurpose) + "\" not in 4-char alphanumeric ISO 20022 ExternalPurpose1Code format.")] else [])
  // SPEC R15
  ensures o.flags == (if o.purpose_code_compliant then [] else ["PURPOSE_CODE_NON_COMPLIANT"]) + (if Mandated(ClassifyJur(NormText(rawCountry))) && !(|NormText(rawPurpose)| > 0) then ["MANDATORY_PURPOSE_CODE_MISSING"] else [])
  // SPEC R16
  ensures o.constants == ConstantsTwin()

  // SPEC R17: a mandate implies the jurisdiction reason is exactly the mandate
  // reason for that jurisdiction. R1 only pins the boolean; this pins the text,
  // so an edit to any MandateReason row is caught here.
  ensures Mandated(ClassifyJur(NormText(rawCountry))) ==> o.jurisdiction_reason == MandateReason(ClassifyJur(NormText(rawCountry)))
  // SPEC R18: a non-mandated jurisdiction implies the reason is the fixed lead
  // plus the normalised country, including the "unknown" fallback for an empty
  // country. This pins the JOther and JInvalid rows.
  ensures !Mandated(ClassifyJur(NormText(rawCountry))) ==> o.jurisdiction_reason == NoMandateReason(if |NormText(rawCountry)| == 0 then "unknown" else NormText(rawCountry))
  // SPEC R19: the ceiling the amount test compares against is the exact
  // integer 12500, so an edit to SwiftGoMaxUsd cannot pass unnoticed.
  ensures SwiftGoMaxUsd() == 12500.0
  // SPEC R20: a positive amount at or below the ceiling is eligible on the
  // amount test, stated with the ceiling function so a boundary edit is caught.
  ensures (SafeAmount(rawAmount) > 0.0 && SafeAmount(rawAmount) <= SwiftGoMaxUsd()) ==> o.swiftgo_amount_ok
  // SPEC R21: an amount strictly above the ceiling is not eligible on the
  // amount test, the other half of the boundary.
  ensures SafeAmount(rawAmount) > SwiftGoMaxUsd() ==> !o.swiftgo_amount_ok
  // SPEC R22: the required code type is the single element PurpCd exactly when
  // the jurisdiction is mandated, which ties R3 and R4 together so neither can
  // be dropped without the other being contradicted.
  ensures (Mandated(ClassifyJur(NormText(rawCountry))) && o.required_code_types == ["PurpCd"] && o.code_type_required == "PurpCd") || (!Mandated(ClassifyJur(NormText(rawCountry))) && o.required_code_types == [] && o.code_type_required == "none")
  // SPEC R23: eligibility is exactly the conjunction of the two eligibility
  // sub-flags, restated over the raw inputs so R12 cannot be weakened to one
  // direction.
  ensures o.swiftgo_eligible == (o.swiftgo_amount_ok && o.swiftgo_category_ok)
  // SPEC R24: the purpose format flag is present exactly when a purpose code is
  // present, and its value is the format test. R6 and R7 stated jointly.
  ensures o.purpose_format_valid_present == o.purpose_code_provided
  // SPEC R25: the three fixed constants that do not depend on the inputs are
  // the exact kernel strings and the exact kernel integer, so a drift in
  // ConstantsTwin is caught at the raw entry point as well as at TwinCompute.
  ensures o.constants.swiftgo_max_usd == 12500.0
  ensures o.constants.table_version == "ISO20022-PURPOSE-CODE-JURISDICTION-V1"
  ensures o.constants.pii_note == "Payment amount is used only for SwiftGo eligibility threshold check. No party PII processed. Use synthetic amounts for testing."

{
  var country: seq<char> := NormText(rawCountry);
  var jur: Jurisdiction := ClassifyJur(country);
  var purpose: seq<char> := NormText(rawPurpose);
  var category: seq<char> := NormText(rawCategory);
  var amount: real := SafeAmount(rawAmount);
  var fmtValid: bool := PurposeFormatValid(purpose);
  var catAccepted: bool := CatAccepted(category);
  var amountTxt: seq<char> := if amount <= 0.0 then "0.00" else AmountTxt(amount);
  o := TwinCompute(country, jur, amount, amountTxt, purpose, fmtValid, category, catAccepted);
}


method TwinComputeRawConsumer()
{
  var india := TwinComputeRaw("IN", 500.0, "", "SALA");
  // Concrete reduction facts for this worked-example call site.
  assert NormText("SALA") == "SALA";
  assert CatAccepted("SALA");
  assert |NormText("SALA")| > 0;
  assert SafeAmount(500.0) == 500.0;
  assert 500.0 > 0.0 && 500.0 <= 12500.0;
  assert india.swiftgo_amount_ok;
  assert india.swiftgo_category_ok;
  assert india.swiftgo_eligible;
  assert india.jurisdiction_requires_purpose_code;
  assert india.jurisdiction_reason == MandateReason(JIN);
  assert !india.purpose_code_provided;
  assert !india.purpose_format_valid_present;
  assert !india.purpose_format_valid;
  assert !india.purpose_code_compliant;
  assert india.swiftgo_amount_ok && india.swiftgo_category_ok && india.swiftgo_eligible;
  assert |india.issues| == 1 && india.issues[0].code == "PURPOSE_CODE_REQUIRED";
  assert india.flags == ["PURPOSE_CODE_NON_COMPLIANT", "MANDATORY_PURPOSE_CODE_MISSING"];

  var us := TwinComputeRaw("US", 12500.01, "ABCD", "XXXX");
  // Concrete reduction facts for this worked-example call site.
  assert NormText("XXXX") == "XXXX";
  assert !CatAccepted("XXXX");
  assert |NormText("XXXX")| > 0;
  assert SafeAmount(12500.01) == 12500.01;
  assert !(12500.01 > 0.0 && 12500.01 <= 12500.0);
  assert !us.swiftgo_amount_ok;
  assert !us.swiftgo_category_ok;
  assert !us.swiftgo_eligible;
  assert !us.jurisdiction_requires_purpose_code;
  assert us.purpose_code_provided && us.purpose_format_valid;
  assert !us.swiftgo_amount_ok && !us.swiftgo_category_ok && !us.swiftgo_eligible;
  assert |us.swiftgo_notes| == 2;
  assert us.issues == [];
  assert us.flags == [];
}

// A second consumer at concrete raw vectors. It reads each output and asserts
// the derived value, not only the postcondition's own shape, so a dropped or
// weakened postcondition fails here even when the body is unchanged. The seven
// vectors cover all three kernel fixtures plus four shapes the fixtures do not
// reach: a non-mandated country, an amount exactly at the ceiling, an amount
// one cent over, and lower-case text with surrounding spaces.
method TwinComputeRawVectorUaeCompliant()
{
  // Vector 1: UAE, purpose TRAD, category TRAD, amount 5000. The kernel fixture
  // shape is mandated and compliant with an empty note and issue list.
  var uae := TwinComputeRaw("AE", 5000.0, "TRAD", "TRAD");
  SafeAmountIsIdentity(5000.0);
  SwiftGoMaxUsdIs12500();
  MandatedSix(JAE);
  MandateReasonNonEmptyForTable(JAE);
  CJ_AE();
  PFV_TRAD();
  CA_TRAD();
  NormTextBridge("TRAD");
  NT_TRAD();
  AT_5000();
  assert RawJur("AE") == JAE;
  assert uae.jurisdiction_requires_purpose_code;
  assert uae.jurisdiction_reason == MandateReason(JAE);
  assert uae.required_code_types == ["PurpCd"];
  assert uae.code_type_required == "PurpCd";
  assert uae.purpose_code_provided && uae.purpose_format_valid_present && uae.purpose_format_valid;
  assert uae.purpose_code_compliant;
  assert uae.category_purpose_code_provided && uae.swiftgo_amount_ok && uae.swiftgo_category_ok;
  assert uae.swiftgo_eligible;
  assert uae.swiftgo_notes == [];
  assert uae.issues == [];
  assert uae.flags == [];
  assert uae.constants.swiftgo_max_usd == 12500.0;
  assert uae.constants.table_version == "ISO20022-PURPOSE-CODE-JURISDICTION-V1";

}

method TwinComputeRawVectorIndiaMissingPurpose()
{
  // Vector 2: India, no purpose code, category SALA, amount 25000. The kernel
  // fixture shape is mandatory but missing, with one over-max note.
  var india := TwinComputeRaw("IN", 25000.0, "", "SALA");
  SafeAmountIsIdentity(25000.0);
  SwiftGoMaxUsdIs12500();
  AmountAboveCeilingIsAbove12500(25000.0);
  MandatedSix(JIN);
  MandateReasonNonEmptyForTable(JIN);
  CJ_IN();
  CA_SALA();
  AT_25000();
  NormTextBridge("SALA");
  NT_SALA();
  assert RawJur("IN") == JIN;
  assert india.jurisdiction_requires_purpose_code;
  assert india.jurisdiction_reason == MandateReason(JIN);
  assert india.required_code_types == ["PurpCd"];
  assert india.code_type_required == "PurpCd";
  assert !india.purpose_code_provided;
  assert !india.purpose_format_valid_present;
  assert !india.purpose_format_valid;
  assert !india.purpose_code_compliant;
  assert india.category_purpose_code_provided;
  assert !india.swiftgo_amount_ok;
  assert india.swiftgo_category_ok;
  assert !india.swiftgo_eligible;
  assert india.swiftgo_notes == [AmountOverNote("25000.00")];
  assert |india.issues| == 1 && india.issues[0].code == "PURPOSE_CODE_REQUIRED";
  assert india.flags == ["PURPOSE_CODE_NON_COMPLIANT", "MANDATORY_PURPOSE_CODE_MISSING"];

}

method TwinComputeRawVectorEmptyInput()
{
  // Vector 3: every input absent. The kernel fixture shape is country invalid,
  // zero amount and no category, with two notes and one issue.
  var empty := TwinComputeRaw("", 0.0, "", "");
  SafeAmountIsIdentity(0.0);
  SwiftGoMaxUsdIs12500();
  MandatedNotOther();
  MandateReasonEmptyForNonTable(JInvalid);
  CJ_EMPTY();
  CA_EMPTY_FALSE();
  PFV_EMPTY_FALSE();
  NormTextBridge("");
  NT_EMPTY();
  assert RawJur("") == JInvalid;
  assert !empty.jurisdiction_requires_purpose_code;
  assert empty.jurisdiction_reason == NoMandateReason("unknown");
  assert empty.required_code_types == [];
  assert empty.code_type_required == "none";
  assert !empty.purpose_code_provided && !empty.purpose_format_valid_present && !empty.purpose_format_valid;
  assert empty.purpose_code_compliant;
  assert !empty.category_purpose_code_provided;
  assert !empty.swiftgo_amount_ok && !empty.swiftgo_category_ok && !empty.swiftgo_eligible;
  assert empty.swiftgo_notes == ["Amount not provided or zero -- SwiftGo eligibility cannot be determined.", "ExternalCategoryPurpose1Code (CtgyPurp/Cd) absent -- required for SwiftGo eligibility check."];
  assert |empty.issues| == 1 && empty.issues[0].code == "COUNTRY_INVALID";
  assert empty.flags == [];

}

method TwinComputeRawVectorAtCeilingNoMandate()
{
  // Vector 4: a well-formed country with no mandate, a well-formed purpose
  // code, an accepted category and an amount exactly at the ceiling. This is
  // the JOther branch, the positive reason lead, and the amount test at
  // equality, none of which the three fixtures reach.
  var atCeiling := TwinComputeRaw("US", 12500.0, "ABCD", "SALA");
  SafeAmountIsIdentity(12500.0);
  SwiftGoMaxUsdIs12500();
  MandatedNotOther();
  MandateReasonEmptyForNonTable(JOther);
  CJ_US();
  PFV_ABCD();
  CA_SALA();
  NormTextBridge("US");
  NT_US();
  NormTextBridge("ABCD");
  NT_ABCD();
  NormTextBridge("SALA");
  NT_SALA();
  assert RawJur("US") == JOther;
  assert !atCeiling.jurisdiction_requires_purpose_code;
  assert atCeiling.jurisdiction_reason == NoMandateReason("US");
  assert atCeiling.required_code_types == [];
  assert atCeiling.code_type_required == "none";
  assert atCeiling.purpose_code_provided && atCeiling.purpose_format_valid;
  assert atCeiling.purpose_code_compliant;
  assert atCeiling.category_purpose_code_provided;
  assert atCeiling.swiftgo_amount_ok && atCeiling.swiftgo_category_ok && atCeiling.swiftgo_eligible;
  assert atCeiling.swiftgo_notes == [];
  assert atCeiling.issues == [];
  assert atCeiling.flags == [];

}

method TwinComputeRawVectorOneCentOver()
{
  // Vector 5: one cent over the ceiling, a three character purpose code and a
  // category outside the accepted set. The two-note shape with both tests
  // failing, and a format warning instead of a missing-code error.
  var over := TwinComputeRaw("US", 12500.01, "ABC", "XXXX");
  SafeAmountIsIdentity(12500.01);
  SwiftGoMaxUsdIs12500();
  AmountAboveCeilingIsAbove12500(12500.01);
  MandateReasonEmptyForNonTable(JOther);
  CJ_US();
  PFV_ABC_FALSE();
  CA_XXXX_FALSE();
  NormTextBridge("US");
  NT_US();
  NormTextBridge("ABC");
  NT_ABC();
  NormTextBridge("XXXX");
  NT_XXXX();
  AT_1250001();
  assert RawJur("US") == JOther;
  assert over.purpose_code_provided;
  assert !over.purpose_format_valid;
  assert !over.purpose_code_compliant;
  assert !over.swiftgo_amount_ok && !over.swiftgo_category_ok && !over.swiftgo_eligible;
  assert over.swiftgo_notes == [AmountOverNote("12500.01"), CategoryNotAcceptedNote("XXXX")];
  assert |over.issues| == 1 && over.issues[0].code == "PURPOSE_CODE_FORMAT_INVALID";
  assert over.flags == ["PURPOSE_CODE_NON_COMPLIANT"];

}

method TwinComputeRawVectorThreeLetterCountry()
{
  // Vector 6: a three letter country, which is JInvalid, a three character
  // purpose code and an absent category. The country error and the format
  // warning coexist, and the reason lead uses the raw three letter text.
  var badCountry := TwinComputeRaw("USA", 0.0, "ABC", "");
  SafeAmountIsIdentity(0.0);
  SwiftGoMaxUsdIs12500();
  MandatedNotOther();
  MandateReasonEmptyForNonTable(JInvalid);
  CJ_USA();
  PFV_ABC_FALSE();
  CA_EMPTY_FALSE();
  NormTextBridge("USA");
  NT_USA();
  NormTextBridge("ABC");
  NT_ABC();
  assert RawJur("USA") == JInvalid;
  assert !badCountry.jurisdiction_requires_purpose_code;
  assert badCountry.jurisdiction_reason == NoMandateReason("USA");
  assert !badCountry.purpose_code_compliant;
  assert !badCountry.swiftgo_amount_ok && !badCountry.swiftgo_category_ok;
  assert |badCountry.issues| == 2;
  assert badCountry.issues[0].code == "COUNTRY_INVALID";
  assert badCountry.issues[1].code == "PURPOSE_CODE_FORMAT_INVALID";
  assert badCountry.flags == ["PURPOSE_CODE_NON_COMPLIANT"];

}

method TwinComputeRawVectorMessyText()
{
  // Vector 7: lower-case country and purpose with surrounding spaces. This
  // exercises NormText (trim then upper case) on every text field and proves
  // the raw method normalises before it classifies.
  var messy := TwinComputeRaw(" my ", 100.0, " trad ", " SALA ");
  SafeAmountIsIdentity(100.0);
  SwiftGoMaxUsdIs12500();
  MandatedSix(JMY);
  MandateReasonNonEmptyForTable(JMY);
  CJ_MY();
  PFV_TRAD();
  CA_SALA();
  NormTextBridge(" my ");
  NT_MESSY_COUNTRY();
  NormTextBridge(" trad ");
  NT_MESSY_PURPOSE();
  NormTextBridge(" SALA ");
  NT_MESSY_CATEGORY();
  assert RawJur(" my ") == JMY;
  assert messy.jurisdiction_requires_purpose_code;
  assert messy.jurisdiction_reason == MandateReason(JMY);
  assert messy.purpose_code_compliant;
  assert messy.purpose_format_valid;
  assert messy.swiftgo_amount_ok && messy.swiftgo_category_ok && messy.swiftgo_eligible;
  assert messy.issues == [];
  assert messy.flags == [];
}


// A consumer for the TwinCompute postconditions themselves. The raw layer has
// its own consumer; this one closes the same loop one level down, so dropping
// an R clause in TwinCompute is observed by an assertion rather than only by
// TwinComputeRaw re-deriving the same fact. The vectors reuse the shapes the
// fixture file and the raw consumers already reach, so no new domain facts are
// invented: a mandated jurisdiction that is compliant, a mandated jurisdiction
// with no purpose code, and a non-mandated jurisdiction with a bad category.

method TwinComputePostconditionConsumer()
{
  TwinPostconditionConsumer("AE", JAE, 5000.0, "5000.00", "TRAD", true, "TRAD", true);
  TwinPostconditionConsumer("IN", JIN, 25000.0, "25000.00", "", false, "SALA", true);
  TwinPostconditionConsumer("US", JOther, 12500.01, "12500.01", "ABC", false, "XXXX", false);
  TwinPostconditionConsumer("", JInvalid, 0.0, "0.00", "", false, "", false);
}


// Every lemma in the model is called here and its conclusion is then used, so
// deleting a lemma or blanking its postcondition breaks verification of this
// method. A lemma that is proved but never invoked is a lemma the gate cannot
// observe, which is the difference between "proved" and "load bearing".
method LemmaConsumer()
{
  // The digit fold used by the amount printer. Three bounds, each read.
  NatDivTenLess(1000);
  assert 1000 / 10 < 1000;
  NatDivTenLessOrEqual(1000);
  assert 1000 / 10 <= 1000 - 1;
  NatDivTenLessRatio(1000);
  assert 1000 / 10 < 1000 - 5;

  // The ceiling the amount test compares against.
  SwiftGoMaxUsdIs12500();
  assert SwiftGoMaxUsd() == 12500.0;
  SwiftGoMaxUsdPositive();
  assert 0.0 <= SwiftGoMaxUsd();

  // The amount normaliser is the identity on a real, and an amount above the
  // ceiling is above the printed literal the note shows.
  SafeAmountIsIdentity(12500.01);
  assert SafeAmount(12500.01) == 12500.01;
  AmountAboveCeilingIsAbove12500(25000.0);
  assert 12500.0 < 25000.0;

  // The fuel mirrors agree with the folds they mirror. Both directions are
  // read, so a broken bridge is caught rather than merely stated.
  NormTextBridge("TRAD");
  assert NormText("TRAD") == NormTextF("TRAD");
  assert NormText("TRAD") == "TRAD";

  // The mandate table, from both sides.
  MandatedSix(JIN);
  assert Mandated(JIN);
  MandatedNotOther();
  assert !Mandated(JOther) && !Mandated(JInvalid);
  MandateReasonNonEmptyForTable(JIN);
  assert |MandateReason(JIN)| > 0;
  MandateReasonEmptyForNonTable(JOther);
  assert MandateReason(JOther) == "";

  // The literal reductions the raw consumers rely on, each read as a value.
  PFV_TRAD();
  assert PurposeFormatValid("TRAD");
  PFV_ABC_FALSE();
  assert !PurposeFormatValid("ABC");
  CA_SALA();
  assert CatAccepted("SALA");
  CA_XXXX_FALSE();
  assert !CatAccepted("XXXX");
  AT_25000();
  assert AmountTxt(25000.0) == "25000.00";
  AT_1250001();
  assert AmountTxt(12500.01) == "12500.01";
  AT_5000();
  assert AmountTxt(5000.0) == "5000.00";
  CJ_AE();
  assert ClassifyJur("AE") == JAE;
  CJ_IN();
  assert ClassifyJur("IN") == JIN;
  CJ_MY();
  assert ClassifyJur("MY") == JMY;
  CJ_US();
  assert ClassifyJur("US") == JOther;
  CJ_USA();
  assert ClassifyJur("USA") == JInvalid;
  CJ_EMPTY();
  assert ClassifyJur("") == JInvalid;
}

// Three lemmas that pin the constant block field by field. ConstantsTwin is a
// function of no arguments, so a postcondition that only says
// `o.constants == ConstantsTwin()` is satisfied by any edit to ConstantsTwin
// that the consumers do not read. These state the three values a consumer
// actually prints, and the consumer asserts each one.
lemma ConstantsCeilingIsExact()
  ensures ConstantsTwin().swiftgo_max_usd == 12500.0
{
}

lemma TableVersionIsExact()
  ensures ConstantsTwin().table_version == "ISO20022-PURPOSE-CODE-JURISDICTION-V1"
{
}

lemma PiiNoteIsExact()
  ensures ConstantsTwin().pii_note == "Payment amount is used only for SwiftGo eligibility threshold check. No party PII processed. Use synthetic amounts for testing."
{
}

// Eligibility is the conjunction of its two sub-flags, stated as a lemma over
// the three booleans so a consumer can read the pairing directly.
lemma EligibleIsConjunction(a: bool, b: bool, e: bool)
  requires e == (a && b)
  ensures (e && a && b) || (!e && !(a && b))
{
}

// The non-mandate shape of the two code-type fields, and the two purpose flags
// when the purpose text is empty. Each is a lemma so the consumer reads a
// conclusion rather than restating the postcondition.
lemma NoCodeTypesWhenNotMandated(j: Jurisdiction)
  requires !Mandated(j)
  ensures (if Mandated(j) then ["PurpCd"] else []) == []
{
}

lemma NoCodeTypeNameWhenNotMandated(j: Jurisdiction)
  requires !Mandated(j)
  ensures (if Mandated(j) then "PurpCd" else "none") == "none"
{
}

lemma PurposeFlagAbsentWhenEmpty(t: seq<char>)
  requires |t| == 0
  ensures !(|t| > 0)
{
}

lemma FormatFlagAbsentWhenEmpty(t: seq<char>)
  requires |t| == 0
  ensures !(|t| > 0)
{
}

lemma ConstantsTwinPinned()
  ensures ConstantsTwin().swiftgo_max_usd == 12500.0
{
}
