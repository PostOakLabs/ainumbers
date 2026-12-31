// Model of the safeguarding method classifier: each funds stream is classified as
// relevant or not, its asserted method is checked for coherence with the account
// and instrument facts supplied, the audit exemption indicator is computed from the
// two integer figures, and the counts, verdict and rationale follow.
//
// The raw parameter object is tagged by value kind.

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


datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | IntVal(v: int)
datatype Cond = CondTrue | CondFalse | CondUnknown

const RULESET_ID: seq<char> := "FCA-CASS15-PS25-12"
const RULESET_LABEL: seq<char> := "FCA CASS 15 safeguarding rules, as made by PS25/12"
const RULESET_IN_FORCE: seq<char> := "2026-05-07"
const RULESET_FIELD_SET_VERSION: seq<char> := "1.0.0"
const RULESET_SOURCED_FROM: seq<char> := "handbook.fca.org.uk"
const RULESET_SOURCED_ON: seq<char> := "2026-07-30"

const CITATION_SCHEME: seq<char> := "fca-handbook"
const CITATION_MAPPED_BY: seq<char> := "AINumbers CASS15-K-1"
const CITATION_MAPPED_AT: seq<char> := "2026-07-30"
const CITATION_IN_FORCE: seq<char> := "2026-05-07"

const CITE_SEGREGATION: seq<char> := "CASS 15.3.1G"
const CITE_MIXED: seq<char> := "CASS 15.3.2R"
const CITE_INS_COND: seq<char> := "CASS 15.5.4R"
const CITE_INS_PROVIDER: seq<char> := "CASS 15.5.8R"
const CITE_ACK: seq<char> := "CASS 15.7"
const CITE_AUDIT: seq<char> := "SUP 3A"

const URI_S3: seq<char> := "https://handbook.fca.org.uk/handbook/cass15/cass15s3"
const URI_S5: seq<char> := "https://handbook.fca.org.uk/handbook/cass15/cass15s5"
const URI_S7: seq<char> := "https://handbook.fca.org.uk/handbook/cass15/cass15s7"
const URI_SUP3A: seq<char> := "https://handbook.fca.org.uk/handbook/SUP/3A/"

const AUDITOR_AND_FIRM: seq<char> :=
  "The firm, on the facts in its own books and records. A safeguarding auditor tests that conclusion under SUP 3A. This tool does not decide it."

const NOTE_TEXT: seq<char> :=
  "Deterministic UK CASS 15 safeguarding method classifier over a caller-declared set of funds streams. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It checks whether the method asserted for each stream is coherent with the account and instrument facts supplied, and names every question those facts leave open together with the input that would resolve it and the person who decides. It is not a determination of compliance or breach, not an opinion on the legal effectiveness of any insurance policy or guarantee, not a regulatory filing, and not legal advice."
const AUDIT_THRESHOLD_MINOR: int := 10000000
const AUDIT_MIN_WEEKS: int := 53
const MINOR_SCALE: int := 100
const MINOR_EXPONENT: int := 2
const C1_LABEL: seq<char> := "proceeds are payable upon an insolvency event"
const C2_LABEL: seq<char> := "there is no condition or restriction on prompt payout other than certification of the insolvency event"
const C3_LABEL: seq<char> := "any certification requirement is no more onerous than is practically necessary"
const C4_LABEL: seq<char> := "proceeds are to be promptly paid into a relevant funds bank account"
const C5_LABEL: seq<char> := "the provider cannot cancel before expiry except for non-payment of premium and on at least 3 months notice to the firm and the FCA"

datatype Citation = Citation(
  scheme: seq<char>,
  id: seq<char>,
  in_force_from: seq<char>,
  mapped_by: seq<char>,
  mapped_at: seq<char>,
  uri: seq<char>)

datatype Citations = Citations(
  segregation_method: Citation,
  mixed_remittances: Citation,
  insurance_or_guarantee_conditions: Citation,
  insurance_or_guarantee_provider: Citation,
  acknowledgement_letters: Citation,
  safeguarding_audit: Citation)

datatype Ruleset = Ruleset(
  ruleset_id: seq<char>,
  ruleset_label: seq<char>,
  in_force_from: seq<char>,
  field_set_version: seq<char>,
  sourced_from: seq<char>,
  sourced_on: seq<char>)
datatype Finding = Finding(
  outcome: seq<char>,
  basis: OptStr,
  what_is_undetermined: OptStr,
  resolving_input: OptStr,
  decided_by: OptStr,
  citation_id: OptStr)

datatype Determination = Determination(
  stream_ref: seq<char>,
  funds_category: seq<char>,
  method_asserted: seq<char>,
  relevant_funds_determination: Finding,
  method_coherence: seq<char>,
  method_findings: seq<Finding>,
  incoherence_count: int,
  judgment_required_count: int)

datatype AuditOut = AuditOut(
  outcome: seq<char>,
  basis: OptStr,
  what_is_undetermined: OptStr,
  resolving_input: OptStr,
  decided_by: OptStr,
  citation_id: OptStr)
datatype StreamIn = StreamIn(
  stream_ref: seq<char>,
  funds_category: seq<char>,
  method_asserted: seq<char>,
  designated_account_status: seq<char>,
  acknowledgement_letter_status: seq<char>,
  receipt_to_segregation_timing: seq<char>,
  provider_ref: seq<char>,
  c1: int,
  c2: int,
  c3: int,
  c4: int,
  c5: int)

datatype Out = Out(
  ruleset: Ruleset,
  as_of_date: OptStr,
  minor_unit_exponent: int,
  classification_verdict: seq<char>,
  stream_count: int,
  coherent_count: int,
  incoherent_count: int,
  judgment_stream_count: int,
  open_judgment_count: int,
  determinations: seq<Determination>,
  audit_exemption_indicator: AuditOut,
  citations: Citations,
  rationale: seq<seq<char>>,
  note: seq<char>)
function IsTrimChar(c: char): bool
{
  var u := c as int;
  (0x0009 <= u && u <= 0x000D) ||
  u == 0x0020 ||
  u == 0x00A0 ||
  u == 0x1680 ||
  (0x2000 <= u && u <= 0x200A) ||
  u == 0x2028 ||
  u == 0x2029 ||
  u == 0x202F ||
  u == 0x205F ||
  u == 0x3000 ||
  u == 0xFEFF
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

function TrimJs(s: seq<char>): seq<char>
{
  TrimRightAux(TrimLeftAux(s))
}

function T(s: seq<char>, fb: seq<char>): seq<char>
{
  var t := TrimJs(s);
  if |t| == 0 then fb else t
}

function IsNonEmpty(s: seq<char>): bool
{
  |TrimJs(s)| > 0
}
function IsoDateShape(s: seq<char>): bool
{
  |s| == 10 &&
  '0' <= s[0] <= '9' && '0' <= s[1] <= '9' &&
  '0' <= s[2] <= '9' && '0' <= s[3] <= '9' &&
  s[4] == '-' &&
  '0' <= s[5] <= '9' && '0' <= s[6] <= '9' &&
  s[7] == '-' &&
  '0' <= s[8] <= '9' && '0' <= s[9] <= '9'
}

function DigitChar(d: int): seq<char>
{
  if d == 0 then "0" else if d == 1 then "1" else if d == 2 then "2"
  else if d == 3 then "3" else if d == 4 then "4" else if d == 5 then "5"
  else if d == 6 then "6" else if d == 7 then "7" else if d == 8 then "8"
  else "9"
}

function Digits(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n == 0 then "0"
  else if n < 10 then DigitChar(n)
  else Digits(n / 10) + DigitChar(n % 10)
}

function IntStr(n: int): seq<char>
{
  if n < 0 then "-" + Digits(-n) else Digits(n)
}

function Pad2(n: int): seq<char>
  requires n >= 0 && n < 100
{
  if n < 10 then "0" + DigitChar(n) else Digits(n)
}
function Display(minor: int): seq<char>
{
  if minor < 0 then "-" + DisplayPos(-minor) else DisplayPos(minor)
}

function DisplayPos(abs: int): seq<char>
  requires abs >= 0
{
  Digits(abs / MINOR_SCALE) + "."
  + Pad2(abs - (abs / MINOR_SCALE) * MINOR_SCALE)
}
function DigitsValue(s: seq<char>, i: int, acc: int): OptInt
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then IntVal(acc)
  else if '0' <= s[i] <= '9' then DigitsValue(s, i + 1, acc * 10 + (s[i] as int - ('0' as int)))
  else NoInt
}

function NegOpt(o: OptInt): OptInt
{
  if o.IntVal? then IntVal(-o.v) else NoInt
}

function BoundSafe(o: OptInt): OptInt
{
  if o.IntVal? && o.v >= -9007199254740991 && o.v <= 9007199254740991 then o else NoInt
}

function ParseSigned(s: seq<char>): OptInt
{
  if |s| == 0 then NoInt
  else if s[0] == '-' then (if |s| == 1 then NoInt else NegOpt(DigitsValue(s, 1, 0)))
  else if s[0] == '+' then (if |s| == 1 then NoInt else DigitsValue(s, 1, 0))
  else DigitsValue(s, 0, 0)
}

function ParseSafeInt(s: seq<char>): OptInt
{
  BoundSafe(ParseSigned(s))
}

function OptIntValue(o: OptInt): int
{
  if o.IntVal? then o.v else 0
}

function CondOf(code: int): Cond
{
  if code == 0 then CondTrue else if code == 1 then CondFalse else CondUnknown
}

function Det(outcome: seq<char>, basis: seq<char>, cite: seq<char>): Finding
{
  Finding(outcome, Str(basis), NoStr, NoStr, NoStr,
    if cite == "" then NoStr else Str(cite))
}

function Judg(what: seq<char>, resolving: seq<char>, cite: seq<char>): Finding
{
  Finding("judgment_required", NoStr, Str(what), Str(resolving), Str(AUDITOR_AND_FIRM),
    if cite == "" then NoStr else Str(cite))
}

function UnknownMethodFinding(): Finding
{
  Judg(
    "Which safeguarding method applies to this stream. The method asserted was absent or not one of the two the rules provide for.",
    "A declared method for the stream: segregation, or insurance_or_guarantee.",
    CITE_SEGREGATION)
}

function ClassifyRelevantFn(cat: seq<char>): Finding
{
  if cat == "payment_service_relevant_funds" || cat == "emoney_relevant_funds" then
    Det("relevant", "Declared as " + cat + ", which the firm has identified as relevant funds.", "")
  else if cat == "own_funds" then
    Det("not_relevant", "Declared as the firm's own funds, so outside the relevant funds the safeguarding requirement is computed over.", "")
  else if cat == "mixed_remittance" then
    Judg(
      "Which portion of this mixed remittance is relevant funds and which is not. A mixed remittance carries both, and the split cannot be read off the stream-level facts supplied here.",
      "The transaction-level breakdown of the remittance showing the amount received in respect of payment services or the issuance of electronic money, separated from any other amount.",
      CITE_MIXED)
  else
    Judg(
      "Whether these funds are relevant funds at all. The funds category supplied was absent or not one this classifier recognises.",
      "A declared funds category for the stream: payment_service_relevant_funds, emoney_relevant_funds, mixed_remittance, or own_funds.",
      "")
}

function SegNotDesignated(): Finding
{
  Det("incoherent",
    "Segregation is asserted, but the account holding the funds is declared as not being a designated relevant funds bank account. Under the segregation method the funds are held in a relevant funds bank account, so the asserted method and the declared account status do not agree.",
    CITE_SEGREGATION)
}

function SegAccountUnknown(): Finding
{
  Judg(
    "Whether the account holding these funds is a designated relevant funds bank account. The account status supplied was absent or not recognised, and segregation turns on it.",
    "The account designation as recorded on the bank mandate or account-opening documentation for the account referenced by this stream.",
    CITE_SEGREGATION)
}

function SegNotReceived(): Finding
{
  Det("incoherent",
    "Segregation is asserted, but the firm declares that no countersigned acknowledgement letter is held for the account. CASS 15.7 requires the acknowledgement letter for an account used to hold relevant funds.",
    CITE_ACK)
}

function SegAckUnknown(): Finding
{
  Judg(
    "Whether a countersigned acknowledgement letter is held for the account used for this stream. The acknowledgement letter status supplied was absent or not recognised.",
    "The countersigned acknowledgement letter for the account, or the firm's register recording its receipt date.",
    CITE_ACK)
}

function SegTiming(timing: seq<char>): Finding
{
  Judg(
    "Whether the declared receipt-to-segregation timing for this stream (" + timing + ") meets the segregation deadline. That deadline sits in regulation 21 of the Electronic Money Regulations and regulations 23(5) to (11) of the Payment Services Regulations, which CASS 15.3.1G points to rather than restates, and this tool does not assert a deadline it has not verified against those Regulations.",
    "The applicable deadline in the Electronic Money Regulations or the Payment Services Regulations for the firm's permission type, read against the firm's own record of when the funds were received and when they were placed in a relevant funds bank account.",
    CITE_SEGREGATION)
}

function ClassifySegregationFn(s: StreamIn): seq<Finding>
{
  var account := T(s.designated_account_status, "unknown");
  var ack := T(s.acknowledgement_letter_status, "unknown");
  var timing := T(s.receipt_to_segregation_timing, "unknown");
  var f1 := if account == "not_designated" then [SegNotDesignated()]
            else if account != "designated_relevant_funds_bank_account" then [SegAccountUnknown()]
            else [];
  var f2 := if ack == "not_received" then [SegNotReceived()]
            else if ack != "received_and_countersigned" then [SegAckUnknown()]
            else [];
  var f3 := if timing != "same_business_day" then [SegTiming(timing)] else [];
  f1 + f2 + f3
}

function CondFailure(code: int, cond_label: seq<char>): Finding
{
  if code == 1 then
    Det("incoherent",
      "The insurance or guarantee method is asserted, but the firm declares that this CASS 15.5.4R condition is not met: " + cond_label + ".",
      CITE_INS_COND)
  else if code == 0 then
    Det("coherent", "", "")
  else
    Judg(
      "Whether this CASS 15.5.4R condition is met: " + cond_label + ". It was supplied as absent or unknown, and the method depends on all five conditions holding.",
      "The executed wording of the insurance policy or guarantee, at the term that governs: " + cond_label + ".",
      CITE_INS_COND)
}

function ClassifyCondFn(code: int, cond_label: seq<char>): seq<Finding>
{
  if code == 0 then [] else [CondFailure(code, cond_label)]
}

function ProviderUnknown(): Finding
{
  Judg(
    "Which person provides the insurance policy or guarantee for this stream. No provider reference was supplied.",
    "An opaque provider reference for the policy or guarantee, together with the executed instrument it refers to.",
    CITE_INS_PROVIDER)
}

function ClassifyInsuranceFn(s: StreamIn): seq<Finding>
{
  var findings := ClassifyCondFn(s.c1, C1_LABEL) + ClassifyCondFn(s.c2, C2_LABEL)
    + ClassifyCondFn(s.c3, C3_LABEL) + ClassifyCondFn(s.c4, C4_LABEL) + ClassifyCondFn(s.c5, C5_LABEL);
  if IsNonEmpty(s.provider_ref) then findings else findings + [ProviderUnknown()]
}

function CountOutcome(fs: seq<Finding>, want: seq<char>): int
  decreases |fs|
{
  if |fs| == 0 then 0
  else (if fs[0].outcome == want then 1 else 0) + CountOutcome(fs[1..], want)
}

function DetFor(i: int, s: StreamIn, hw: OptInt, weeks: OptInt): Determination
{
  var ref := T(s.stream_ref, "UNLABELLED-" + IntStr(i + 1));
  var cat := T(s.funds_category, "unknown");
  var meth := T(s.method_asserted, "unknown");
  var rfd := ClassifyRelevantFn(cat);
  var findings := if meth == "segregation" then ClassifySegregationFn(s)
                  else if meth == "insurance_or_guarantee" then ClassifyInsuranceFn(s)
                  else [UnknownMethodFinding()];
  var incoher := CountOutcome(findings, "incoherent");
  var judg := CountOutcome(findings, "judgment_required");
  var mc := if incoher > 0 then "incoherent"
            else if judg > 0 then "judgment_required"
            else "coherent";
  Determination(ref, cat, meth, rfd, mc, findings, incoher,
    judg + (if rfd.outcome == "judgment_required" then 1 else 0))
}

function MapDets(rest: seq<StreamIn>, hw: OptInt, weeks: OptInt, i: int): seq<Determination>
  decreases |rest|
{
  if |rest| == 0 then []
  else [DetFor(i, rest[0], hw, weeks)] + MapDets(rest[1..], hw, weeks, i + 1)
}

function CountCoherent(rest: seq<StreamIn>, hw: OptInt, weeks: OptInt, i: int): int
  decreases |rest|
{
  if |rest| == 0 then 0
  else (if DetFor(i, rest[0], hw, weeks).method_coherence == "coherent" then 1 else 0)
       + CountCoherent(rest[1..], hw, weeks, i + 1)
}

function CountIncoherent(rest: seq<StreamIn>, hw: OptInt, weeks: OptInt, i: int): int
  decreases |rest|
{
  if |rest| == 0 then 0
  else (if DetFor(i, rest[0], hw, weeks).method_coherence == "incoherent" then 1 else 0)
       + CountIncoherent(rest[1..], hw, weeks, i + 1)
}

function CountJudgmentStreams(rest: seq<StreamIn>, hw: OptInt, weeks: OptInt, i: int): int
  decreases |rest|
{
  if |rest| == 0 then 0
  else (if DetFor(i, rest[0], hw, weeks).judgment_required_count > 0 then 1 else 0)
       + CountJudgmentStreams(rest[1..], hw, weeks, i + 1)
}

function CountOpen(rest: seq<StreamIn>, hw: OptInt, weeks: OptInt, i: int): int
  decreases |rest|
{
  if |rest| == 0 then 0
  else DetFor(i, rest[0], hw, weeks).judgment_required_count + CountOpen(rest[1..], hw, weeks, i + 1)
}

function AuditExemption(hw: OptInt, weeks: OptInt): AuditOut
{
  if !hw.IntVal? || !weeks.IntVal? then
    AuditOut("judgment_required", NoStr,
      Str("Whether the firm is indicated as exempt from arranging a safeguarding audit. The highest amount of relevant funds the firm has been required to safeguard, or the length of the observation period, was not supplied as an integer."),
      Str("The highest relevant funds figure the firm has been required to safeguard at any time, in minor units, and the number of whole weeks that figure has been observed over."),
      Str(AUDITOR_AND_FIRM), Str(CITE_AUDIT))
  else if weeks.v < AUDIT_MIN_WEEKS then
    AuditOut("judgment_required", NoStr,
      Str("Whether the safeguarding audit exemption is indicated. The exemption is expressed over a period of at least 53 weeks, and only " + IntStr(weeks.v) + " weeks of observation were supplied, so the supplied window is too short to indicate it either way."),
      Str("A relevant funds high-water figure observed over at least 53 weeks."),
      Str(AUDITOR_AND_FIRM), Str(CITE_AUDIT))
  else if hw.v <= AUDIT_THRESHOLD_MINOR then
    AuditOut("audit_exemption_indicated",
      Str("Over " + IntStr(weeks.v) + " weeks the firm reports never having been required to safeguard more than " + Display(hw.v) + " in relevant funds, which is at or below the 100000.00 threshold the exemption is expressed against. This is an indicator computed from the figures supplied. Whether the exemption is available to this firm is for the firm and its auditor."),
      NoStr, NoStr, NoStr, Str(CITE_AUDIT))
  else
    AuditOut("audit_exemption_not_indicated",
      Str("Over " + IntStr(weeks.v) + " weeks the firm reports a relevant funds high-water figure of " + Display(hw.v) + ", above the 100000.00 threshold the exemption is expressed against."),
      NoStr, NoStr, NoStr, Str(CITE_AUDIT))
}

function RulesetOf(): Ruleset
{
  Ruleset(RULESET_ID, RULESET_LABEL, RULESET_IN_FORCE, RULESET_FIELD_SET_VERSION, RULESET_SOURCED_FROM, RULESET_SOURCED_ON)
}

function CitationsOf(): Citations
{
  Citations(
    Citation(CITATION_SCHEME, CITE_SEGREGATION, CITATION_IN_FORCE, CITATION_MAPPED_BY, CITATION_MAPPED_AT, URI_S3),
    Citation(CITATION_SCHEME, CITE_MIXED, CITATION_IN_FORCE, CITATION_MAPPED_BY, CITATION_MAPPED_AT, URI_S3),
    Citation(CITATION_SCHEME, CITE_INS_COND, CITATION_IN_FORCE, CITATION_MAPPED_BY, CITATION_MAPPED_AT, URI_S5),
    Citation(CITATION_SCHEME, CITE_INS_PROVIDER, CITATION_IN_FORCE, CITATION_MAPPED_BY, CITATION_MAPPED_AT, URI_S5),
    Citation(CITATION_SCHEME, CITE_ACK, CITATION_IN_FORCE, CITATION_MAPPED_BY, CITATION_MAPPED_AT, URI_S7),
    Citation(CITATION_SCHEME, CITE_AUDIT, CITATION_IN_FORCE, CITATION_MAPPED_BY, CITATION_MAPPED_AT, URI_SUP3A))
}

function RationaleHead(n: int): seq<char>
{
  IntStr(n) + " funds stream" + (if n == 1 then "" else "s") + " classified against " + RULESET_LABEL + ", in force from " + RULESET_IN_FORCE + "."
}

function RationaleIncoherence(n: int): seq<char>
{
  IntStr(n) + " stream" + (if n == 1 then "" else "s") + " carry facts that do not agree with the method asserted for them. An incoherence here is an inconsistency between the facts as supplied, not a determination that the firm has breached CASS 15."
}

function RationaleOpen(n: int): seq<char>
{
  IntStr(n) + " question" + (if n == 1 then " remains" else "s remain") + " undetermined on the facts supplied. Each one names what is undetermined, which input would resolve it, and who decides. This tool does not decide any of them."
}

const RATIONALE_EMPTY: seq<char> :=
  "No streams were supplied, so there is nothing to classify. This is a defined empty result, not a finding about the firm."

const RATIONALE_COHERENT: seq<char> :=
  "Every stream is internally consistent with the method asserted for it, on the facts supplied. That is a consistency check on the declarations, not a validation that the declarations are true or that the firm complies with CASS 15."

function BuildRationale(streams: seq<StreamIn>, coherent: int, incoherent: int, open: int, verdict: seq<char>): seq<seq<char>>
{
  var r0 := [RationaleHead(|streams|)];
  var r1 := if |streams| == 0 then r0 + [RATIONALE_EMPTY] else r0;
  var r2 := if incoherent > 0 then r1 + [RationaleIncoherence(incoherent)] else r1;
  var r3 := if open > 0 then r2 + [RationaleOpen(open)] else r2;
  if verdict == "COHERENT_ON_SUPPLIED_FACTS" then r3 + [RATIONALE_COHERENT] else r3
}
function TextOf(v: J): seq<char> { if v.JStr? then v.s else "" }
function NumText(v: J): seq<char> { if v.JNum? then v.text else "" }

function CondCode(v: J): int
{
  if v == JBool(true) || v == JStr("true") then 0 else if v == JBool(false) || v == JStr("false") then 1 else 2
}

function StreamOf(raw: J): StreamIn
{
  var ic := Get(raw, "insurance_conditions");
  StreamIn(TextOf(Get(raw, "stream_ref")), TextOf(Get(raw, "funds_category")), TextOf(Get(raw, "method_asserted")),
    TextOf(Get(raw, "designated_account_status")), TextOf(Get(raw, "acknowledgement_letter_status")),
    TextOf(Get(raw, "receipt_to_segregation_timing")), TextOf(Get(raw, "provider_ref")),
    CondCode(Get(ic, "proceeds_payable_on_insolvency_event")), CondCode(Get(ic, "no_conditions_on_prompt_payout")),
    CondCode(Get(ic, "certification_no_more_onerous_than_necessary")),
    CondCode(Get(ic, "proceeds_paid_into_relevant_funds_bank_account")),
    CondCode(Get(ic, "cancellation_restricted_with_3_months_notice")))
}

function Streams(pp: J): seq<StreamIn>
{
  var v := Get(pp, "streams");
  if v.JArr? then seq(|v.items|, i requires 0 <= i < |v.items| => StreamOf(v.items[i])) else []
}

function Hw(pp: J): OptInt { ParseSafeInt(NumText(Get(pp, "relevant_funds_high_water_minor_units"))) }
function Weeks(pp: J): OptInt { ParseSafeInt(NumText(Get(pp, "weeks_observed"))) }

function AsOf(pp: J): OptStr
{
  var v := Get(pp, "as_of_date");
  if v.JStr? && IsoDateShape(v.s) then Str(v.s) else NoStr
}

method CoreCompute(
  asOf: OptStr,
  hw: OptInt,
  weeks: OptInt,
  streams: seq<StreamIn>
) returns (o: Out)
  ensures o.stream_count == |streams|
  ensures o.coherent_count == CountCoherent(streams, hw, weeks, 0)
  ensures o.incoherent_count == CountIncoherent(streams, hw, weeks, 0)
  ensures o.judgment_stream_count == CountJudgmentStreams(streams, hw, weeks, 0)
  ensures o.open_judgment_count == CountOpen(streams, hw, weeks, 0)
         + (if o.audit_exemption_indicator.outcome == "judgment_required" then 1 else 0)
  ensures o.classification_verdict ==
    (if |streams| == 0 then "NO_STREAMS_SUPPLIED"
     else if o.incoherent_count > 0 then "INCOHERENCE_PRESENT"
     else if o.open_judgment_count > 0 then "JUDGMENT_REQUIRED"
     else "COHERENT_ON_SUPPLIED_FACTS")
  ensures o.audit_exemption_indicator == AuditExemption(hw, weeks)
  ensures |o.rationale| ==
    1 + (if |streams| == 0 then 1 else 0)
      + (if o.incoherent_count > 0 then 1 else 0)
      + (if o.open_judgment_count > 0 then 1 else 0)
      + (if o.classification_verdict == "COHERENT_ON_SUPPLIED_FACTS" then 1 else 0)
  ensures o.as_of_date == asOf
  ensures o.minor_unit_exponent == 2
  ensures o.determinations == MapDets(streams, hw, weeks, 0)
  ensures o.ruleset == RulesetOf()
  ensures o.citations == CitationsOf()
  ensures o.note == NOTE_TEXT
  ensures o.rationale == BuildRationale(streams, o.coherent_count, o.incoherent_count, o.open_judgment_count, o.classification_verdict)
{
  var audit := AuditExemption(hw, weeks);
  var coherent := CountCoherent(streams, hw, weeks, 0);
  var incoherent := CountIncoherent(streams, hw, weeks, 0);
  var jstreams := CountJudgmentStreams(streams, hw, weeks, 0);
  var open := CountOpen(streams, hw, weeks, 0)
    + (if audit.outcome == "judgment_required" then 1 else 0);
  var verdict := if |streams| == 0 then "NO_STREAMS_SUPPLIED"
                 else if incoherent > 0 then "INCOHERENCE_PRESENT"
                 else if open > 0 then "JUDGMENT_REQUIRED"
                 else "COHERENT_ON_SUPPLIED_FACTS";
  return Out(RulesetOf(), asOf, 2, verdict, |streams|, coherent, incoherent, jstreams, open,
    MapDets(streams, hw, weeks, 0), audit, CitationsOf(),
    BuildRationale(streams, coherent, incoherent, open, verdict), NOTE_TEXT);
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.stream_count == |Streams(pp)|
  ensures o.coherent_count == CountCoherent(Streams(pp), Hw(pp), Weeks(pp), 0)
  ensures o.incoherent_count == CountIncoherent(Streams(pp), Hw(pp), Weeks(pp), 0)
  ensures o.judgment_stream_count == CountJudgmentStreams(Streams(pp), Hw(pp), Weeks(pp), 0)
  ensures o.open_judgment_count == CountOpen(Streams(pp), Hw(pp), Weeks(pp), 0) + (if o.audit_exemption_indicator.outcome == "judgment_required" then 1 else 0)
  ensures o.classification_verdict == (if |Streams(pp)| == 0 then "NO_STREAMS_SUPPLIED" else if o.incoherent_count > 0 then "INCOHERENCE_PRESENT" else if o.open_judgment_count > 0 then "JUDGMENT_REQUIRED" else "COHERENT_ON_SUPPLIED_FACTS")
  ensures o.audit_exemption_indicator == AuditExemption(Hw(pp), Weeks(pp))
  ensures o.as_of_date == AsOf(pp)
  ensures o.minor_unit_exponent == 2
  ensures o.determinations == MapDets(Streams(pp), Hw(pp), Weeks(pp), 0)
  ensures o.ruleset == RulesetOf()
  ensures o.citations == CitationsOf()
  ensures o.note == NOTE_TEXT
  ensures o.rationale == BuildRationale(Streams(pp), o.coherent_count, o.incoherent_count, o.open_judgment_count, o.classification_verdict)
{
  o := CoreCompute(AsOf(pp), Hw(pp), Weeks(pp), Streams(pp));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}
lemma WitnessDisplay()
  ensures Display(0) == "0.00"
  ensures Display(100) == "1.00"
  ensures Display(999) == "9.99"
  ensures Display(-5) == "-0.05"
{
}
lemma WitnessExemptionBoundary()
  ensures AuditExemption(IntVal(10000000), IntVal(53)).outcome == "audit_exemption_indicated"
  ensures AuditExemption(IntVal(10000001), IntVal(53)).outcome == "audit_exemption_not_indicated"
  ensures AuditExemption(IntVal(10000000), IntVal(52)).outcome == "judgment_required"
  ensures AuditExemption(NoInt, IntVal(60)).outcome == "judgment_required"
  ensures AuditExemption(IntVal(5000000), NoInt).outcome == "judgment_required"
  ensures AuditExemption(IntVal(4200000), IntVal(60)).outcome == "audit_exemption_indicated"
  ensures AuditExemption(IntVal(90000000), IntVal(60)).outcome == "audit_exemption_not_indicated"
  ensures AuditExemption(IntVal(10000000), IntVal(60)).basis.Str?
  ensures AuditExemption(IntVal(90000000), IntVal(60)).basis.Str?
  ensures AuditExemption(NoInt, IntVal(60)).what_is_undetermined.Str?
  ensures AuditExemption(IntVal(5000000), IntVal(60)).basis.Str?
{
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.stream_count == |Streams(pp)|;
  assert o.coherent_count == CountCoherent(Streams(pp), Hw(pp), Weeks(pp), 0);
  assert o.incoherent_count == CountIncoherent(Streams(pp), Hw(pp), Weeks(pp), 0);
  assert o.judgment_stream_count == CountJudgmentStreams(Streams(pp), Hw(pp), Weeks(pp), 0);
  assert o.open_judgment_count == CountOpen(Streams(pp), Hw(pp), Weeks(pp), 0) + (if o.audit_exemption_indicator.outcome == "judgment_required" then 1 else 0);
  assert o.classification_verdict == (if |Streams(pp)| == 0 then "NO_STREAMS_SUPPLIED" else if o.incoherent_count > 0 then "INCOHERENCE_PRESENT" else if o.open_judgment_count > 0 then "JUDGMENT_REQUIRED" else "COHERENT_ON_SUPPLIED_FACTS");
  assert o.audit_exemption_indicator == AuditExemption(Hw(pp), Weeks(pp));
  assert o.as_of_date == AsOf(pp);
  assert o.minor_unit_exponent == 2;
  assert o.determinations == MapDets(Streams(pp), Hw(pp), Weeks(pp), 0);
  assert o.ruleset == RulesetOf();
  assert o.citations == CitationsOf();
  assert o.note == NOTE_TEXT;
  assert o.rationale == BuildRationale(Streams(pp), o.coherent_count, o.incoherent_count, o.open_judgment_count, o.classification_verdict);
}
