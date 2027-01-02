// MT103 to pacs.008 translation fidelity scoring model.

datatype OptVal = Absent | StrVal(s: string) | OtherNonNull
datatype OptDeadline = NoDeadline | Deadline(s: string)
datatype KvPair = KvPair(k: string, v: string)

datatype MappingResult = MappingResult(
  mt_field: string,
  mx_field: string,
  mt_present: bool,
  mx_present: bool,
  note: string
)

datatype TruncationRisk = TruncationRisk(
  field: string,
  severity: string,
  message: string
)

datatype IssueItem = IssueItem(
  code: string,
  severity: string,
  field: string,
  message: string
)

datatype Input = Input(
  mt_f20: OptVal,
  mt_f23b: OptVal,
  mt_f32a: OptVal,
  mt_f50: OptVal,
  mt_f52a: OptVal,
  mt_f57a: OptVal,
  mt_f59: OptVal,
  mt_f70: OptVal,
  mt_f71a: OptVal,
  mx_cdtr_agt: OptVal,
  mx_cdtr_nm: OptVal,
  mx_chrg_br: OptVal,
  mx_dbtr_agt: OptVal,
  mx_dbtr_nm: OptVal,
  mx_rmt_ustrd: OptVal,
  mx_uetr: OptVal
)

datatype Output = Output(
  fidelity_score: int,
  fidelity_tier: string,
  indeterminate: bool,
  compliant: bool,
  error_count: nat,
  mapping_results: seq<MappingResult>,
  truncation_risks: seq<TruncationRisk>,
  issues: seq<IssueItem>,
  missing_required_fields: seq<string>,
  verdict: string,
  charge_bearer_map: seq<KvPair>,
  cbpr_plus_deadline: OptDeadline,
  cbpr_plus_deadline_status: string,
  pii_note: string,
  table_version: string,
  table_source: string,
  regulatory_basis: string
)

const REQUIRED_NAMES: seq<string> := [
  "mt_f20", "mt_f23b", "mt_f32a", "mt_f50", "mt_f52a", "mt_f57a", "mt_f59", "mt_f70", "mt_f71a",
  "mx_cdtr_agt", "mx_cdtr_nm", "mx_chrg_br", "mx_dbtr_agt", "mx_dbtr_nm", "mx_rmt_ustrd", "mx_uetr"
]

const TABLE_VERSION: string := "MT103-PACS008-FIELD-MAP-CBPR-V1"
const TABLE_SOURCE: string := "SWIFT Standards Release Guide MT103 (swift.com/standards); ISO 20022 pacs.008.001.10 message definition (iso20022.org); SWIFT CBPR+ Translation Rules for MT103 to pacs.008 migration"
const DEADLINE_STATUS: string := "deferred by Swift on 27 Aug 2026; no new date published"
const PII_NOTE: string := "MT and pacs.008 field values are processed structurally (presence, length, code mapping). No real party PII processed. Use synthetic message fields for testing."
const REGULATORY_BASIS: string := "SWIFT CBPR+ mandatory migration; Swift notice of 27 Aug 2026 (structured-address date deferred, no new date published);SWIFT MT103 Standards Release Guide; ISO 20022 pacs.008.001.10"

const NOTE_M0: string := ":20: is the MT reference; pacs.008 requires a new UUIDv4 UETR (not a direct carry-over of :20:)."
const NOTE_M1: string := ":50K: 4 lines x 35 chars; Dbtr/Nm allows 140 chars. Name truncation risk if MT line contained both name and account on same line."
const NOTE_M2: string := ":59: 4 lines x 35 chars; Cdtr/Nm max 140 chars. Beneficiary name + address must be split into Nm and PostalAddress24 in pacs.008."
const NOTE_M3: string := ":52A BIC carries directly to DbtrAgt/BICFI. Direct 1-to-1 mapping."
const NOTE_M4: string := ":57A BIC carries directly to CdtrAgt/BICFI. Direct 1-to-1 mapping."
const NOTE_M5: string := ":70: allows 4 lines x 35 chars = 140 chars. RmtInf/Ustrd max 140 chars. Near-identical capacity but line concatenation must not lose data."
const NOTE_M6: string := "OUR->DEBT, SHA->SHAR, BEN->CRED. Direct table mapping."

const MX_MAX_NM: int := 140
const MX_MAX_USTRD: int := 140
const HIGH_TIER_MIN: int := 90
const MEDIUM_TIER_MIN: int := 70

predicate IsSpace(c: char)
{
  (9 <= (c as int) <= 13) || (c as int) == 32 || (c as int) == 160 || (c as int) == 5760 || (8192 <= (c as int) <= 8202) || (c as int) == 8232 || (c as int) == 8233 || (c as int) == 8239 || (c as int) == 8287 || (c as int) == 12288 || (c as int) == 65279
}

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else if IsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else if IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function TrimStr(s: string): string
{
  TrimRight(TrimLeft(s))
}

function ToUpperAsciiChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function ToUpperAscii(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else [ToUpperAsciiChar(s[0])] + ToUpperAscii(s[1..])
}

function DigitChar(d: nat): char
  requires d < 10
{
  (('0' as int) + d) as char
}

function {:opaque} NatToStr(n: nat): string
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function {:opaque} SafeStr(v: OptVal): string
{
  if v.StrVal? then TrimStr(v.s) else ""
}

function {:opaque} SafeUpperStr(v: OptVal): string
{
  ToUpperAscii(SafeStr(v))
}

predicate RequiredPresent(v: OptVal)
{
  match v {
    case Absent => false
    case StrVal(s) => |TrimStr(s)| > 0
    case OtherNonNull => true
  }
}

function RequiredVals(inp: Input): seq<OptVal>
{
  [
    inp.mt_f20, inp.mt_f23b, inp.mt_f32a, inp.mt_f50, inp.mt_f52a, inp.mt_f57a, inp.mt_f59, inp.mt_f70, inp.mt_f71a,
    inp.mx_cdtr_agt, inp.mx_cdtr_nm, inp.mx_chrg_br, inp.mx_dbtr_agt, inp.mx_dbtr_nm, inp.mx_rmt_ustrd, inp.mx_uetr
  ]
}

function ChargeBearerEntries(): seq<KvPair>
{
  [KvPair("OUR", "DEBT"), KvPair("SHA", "SHAR"), KvPair("BEN", "CRED")]
}

function ChargeBearerLookup(mt71a: string): string
{
  if mt71a == "OUR" then "DEBT"
  else if mt71a == "SHA" then "SHAR"
  else if mt71a == "BEN" then "CRED"
  else ""
}

function {:opaque} MissingFieldsSpec(vals: seq<OptVal>, names: seq<string>): seq<string>
  requires |vals| == |names|
{
  if |vals| == 0 then []
  else MissingFieldsSpec(vals[..|vals| - 1], names[..|names| - 1]) + (if !RequiredPresent(vals[|vals| - 1]) then [names[|names| - 1]] else [])
}

function {:opaque} TruncDbtrNm(f50Len: nat, nmLen: nat): seq<TruncationRisk>
{
  if f50Len > 0 && nmLen > MX_MAX_NM then
    [TruncationRisk("Dbtr/Nm", "WARNING", "Dbtr/Nm exceeds 140 chars (" + NatToStr(nmLen) + "). ISO 20022 max name length is 140 chars.")]
  else []
}

function {:opaque} TruncRmtUstrd(f70Len: nat, rmtLen: nat): seq<TruncationRisk>
{
  if f70Len > 0 && rmtLen > MX_MAX_USTRD then
    [TruncationRisk("RmtInf/Ustrd", "ERROR", "RmtInf/Ustrd exceeds 140 chars (" + NatToStr(rmtLen) + "). MT :70: 4-line content must fit within 140 chars.")]
  else []
}

// Text length as the tool counts it: two units for a character above U+FFFF.
function U16Len(s: string): nat
{
  if |s| == 0 then 0 else (if (s[0] as int) >= 65536 then 2 else 1) + U16Len(s[1..])
}

function {:opaque} IssueUetr(uetrLen: nat): seq<IssueItem>
{
  if uetrLen == 0 then [IssueItem("UETR_ABSENT", "ERROR", "mx_uetr", "UETR absent in pacs.008 output. A new UUIDv4 UETR must be generated for each pacs.008 instruction (GPI mandatory).")] else []
}

function {:opaque} IssueDbtrNm(f50Len: nat, nmLen: nat): seq<IssueItem>
{
  if f50Len > 0 && nmLen == 0 then [IssueItem("DBTR_NM_MISSING_FROM_MT50", "ERROR", "mx_dbtr_nm", "MT :50K/A present but Dbtr/Nm absent in pacs.008. Extract ordering customer name from MT field.")] else []
}

function {:opaque} IssueCdtrNm(f59Len: nat, nmLen: nat): seq<IssueItem>
{
  if f59Len > 0 && nmLen == 0 then [IssueItem("CDTR_NM_MISSING_FROM_MT59", "ERROR", "mx_cdtr_nm", "MT :59/:59A present but Cdtr/Nm absent in pacs.008.")] else []
}

function {:opaque} IssueDbtrAgt(f52Len: nat, agtLen: nat): seq<IssueItem>
{
  if f52Len > 0 && agtLen == 0 then [IssueItem("DBTR_AGT_MISSING", "WARNING", "mx_dbtr_agt", ":52A present but DbtrAgt/BICFI absent in pacs.008.")] else []
}

function {:opaque} IssueCdtrAgt(f57Len: nat, agtLen: nat): seq<IssueItem>
{
  if f57Len > 0 && agtLen == 0 then [IssueItem("CDTR_AGT_MISSING", "WARNING", "mx_cdtr_agt", ":57A present but CdtrAgt/BICFI absent in pacs.008.")] else []
}

function {:opaque} IssueRmtTrunc(f70Len: nat, rmtLen: nat): seq<IssueItem>
{
  if f70Len > 0 && rmtLen > MX_MAX_USTRD then [IssueItem("REMITTANCE_INFO_TRUNCATION", "ERROR", "RmtInf/Ustrd", "Remittance info " + NatToStr(rmtLen) + " chars; pacs.008 RmtInf/Ustrd max is 140 chars. Truncation will lose data.")] else []
}

function {:opaque} Issue71A(mt71a: string, mxChrg: string): seq<IssueItem>
{
  var exp := ChargeBearerLookup(mt71a);
  if |mt71a| > 0 && exp == "" then
    [IssueItem("CHARGE_BEARER_MT_UNKNOWN", "WARNING", "mx_chrg_br", "MT :71A value \"" + mt71a + "\" not in known mapping table (OUR/SHA/BEN). Verify correct pacs.008 ChrgBr value.")]
  else if |mt71a| > 0 && |mxChrg| > 0 && mxChrg != exp then
    [IssueItem("CHARGE_BEARER_MISMATCH", "ERROR", "mx_chrg_br", "MT :71A \"" + mt71a + "\" should map to ChrgBr \"" + exp + "\" but found \"" + mxChrg + "\".")]
  else []
}

method RatioOf(scored: nat, mapped: nat) returns (r: int)
  ensures r == (if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored))
{
  r := if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored);
}

method ScoreOf(f20p: bool, uetrp: bool, f50p: bool, dbtrp: bool, f59p: bool, cdtrp: bool, f52p: bool, dbtrAgtp: bool, f57p: bool, cdtrAgtp: bool, f70p: bool, rmtp: bool, f71p: bool, chrgp: bool) returns (score: int)
  ensures score == (var scored := (if f20p then 1 else 0) + (if f50p then 1 else 0) + (if f59p then 1 else 0) + (if f52p then 1 else 0) + (if f57p then 1 else 0) + (if f70p then 1 else 0) + (if f71p then 1 else 0); var mapped := (if f20p && uetrp then 1 else 0) + (if f50p && dbtrp then 1 else 0) + (if f59p && cdtrp then 1 else 0) + (if f52p && dbtrAgtp then 1 else 0) + (if f57p && cdtrAgtp then 1 else 0) + (if f70p && rmtp then 1 else 0) + (if f71p && chrgp then 1 else 0); if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored))
{
  hide *;
  var scored: nat :=
    (if f20p then 1 else 0) + (if f50p then 1 else 0) + (if f59p then 1 else 0) +
    (if f52p then 1 else 0) + (if f57p then 1 else 0) + (if f70p then 1 else 0) + (if f71p then 1 else 0);
  var mapped: nat :=
    (if f20p && uetrp then 1 else 0) + (if f50p && dbtrp then 1 else 0) + (if f59p && cdtrp then 1 else 0) +
    (if f52p && dbtrAgtp then 1 else 0) + (if f57p && cdtrAgtp then 1 else 0) + (if f70p && rmtp then 1 else 0) + (if f71p && chrgp then 1 else 0);

  score := RatioOf(scored, mapped);
}

method BuildMapping(inp: Input) returns (mResults: seq<MappingResult>)
  ensures |mResults| == 7
  ensures mResults[0] == MappingResult(":20: TRN", "UETR", |SafeStr(inp.mt_f20)| > 0, |SafeStr(inp.mx_uetr)| > 0, NOTE_M0)
  ensures mResults[1] == MappingResult(":50K/A OrderingCustomer", "Dbtr/Nm", |SafeStr(inp.mt_f50)| > 0, |SafeStr(inp.mx_dbtr_nm)| > 0, NOTE_M1)
  ensures mResults[2] == MappingResult(":59/A Beneficiary", "Cdtr/Nm", |SafeStr(inp.mt_f59)| > 0, |SafeStr(inp.mx_cdtr_nm)| > 0, NOTE_M2)
  ensures mResults[3] == MappingResult(":52A OrderingInstitution", "DbtrAgt/BICFI", |SafeStr(inp.mt_f52a)| > 0, |SafeStr(inp.mx_dbtr_agt)| > 0, NOTE_M3)
  ensures mResults[4] == MappingResult(":57A AccountWithInstitution", "CdtrAgt/BICFI", |SafeStr(inp.mt_f57a)| > 0, |SafeStr(inp.mx_cdtr_agt)| > 0, NOTE_M4)
  ensures mResults[5] == MappingResult(":70: RemittanceInfo", "RmtInf/Ustrd", |SafeStr(inp.mt_f70)| > 0, |SafeStr(inp.mx_rmt_ustrd)| > 0, NOTE_M5)
  ensures mResults[6] == MappingResult(":71A DetailsOfCharges", "ChrgBr", |SafeUpperStr(inp.mt_f71a)| > 0, |SafeUpperStr(inp.mx_chrg_br)| > 0, NOTE_M6)
{
  var f20p := |SafeStr(inp.mt_f20)| > 0;
  var uetrp := |SafeStr(inp.mx_uetr)| > 0;
  var f50p := |SafeStr(inp.mt_f50)| > 0;
  var dbtrp := |SafeStr(inp.mx_dbtr_nm)| > 0;
  var f59p := |SafeStr(inp.mt_f59)| > 0;
  var cdtrp := |SafeStr(inp.mx_cdtr_nm)| > 0;
  var f52p := |SafeStr(inp.mt_f52a)| > 0;
  var dbtrAgtp := |SafeStr(inp.mx_dbtr_agt)| > 0;
  var f57p := |SafeStr(inp.mt_f57a)| > 0;
  var cdtrAgtp := |SafeStr(inp.mx_cdtr_agt)| > 0;
  var f70p := |SafeStr(inp.mt_f70)| > 0;
  var rmtp := |SafeStr(inp.mx_rmt_ustrd)| > 0;
  var f71p := |SafeUpperStr(inp.mt_f71a)| > 0;
  var chrgp := |SafeUpperStr(inp.mx_chrg_br)| > 0;

  mResults := [
    MappingResult(":20: TRN", "UETR", f20p, uetrp, NOTE_M0),
    MappingResult(":50K/A OrderingCustomer", "Dbtr/Nm", f50p, dbtrp, NOTE_M1),
    MappingResult(":59/A Beneficiary", "Cdtr/Nm", f59p, cdtrp, NOTE_M2),
    MappingResult(":52A OrderingInstitution", "DbtrAgt/BICFI", f52p, dbtrAgtp, NOTE_M3),
    MappingResult(":57A AccountWithInstitution", "CdtrAgt/BICFI", f57p, cdtrAgtp, NOTE_M4),
    MappingResult(":70: RemittanceInfo", "RmtInf/Ustrd", f70p, rmtp, NOTE_M5),
    MappingResult(":71A DetailsOfCharges", "ChrgBr", f71p, chrgp, NOTE_M6)
  ];
}

method BuildScore(inp: Input) returns (score: int, tier: string)
  ensures score == (var scored := (if |SafeStr(inp.mt_f20)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 then 1 else 0); var mapped := (if |SafeStr(inp.mt_f20)| > 0 && |SafeStr(inp.mx_uetr)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 && |SafeStr(inp.mx_dbtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 && |SafeStr(inp.mx_cdtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && |SafeStr(inp.mx_rmt_ustrd)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && |SafeUpperStr(inp.mx_chrg_br)| > 0 then 1 else 0); if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored))
  ensures tier == (if score >= HIGH_TIER_MIN then "HIGH" else if score >= MEDIUM_TIER_MIN then "MEDIUM" else "LOW")
{
  var f20p := |SafeStr(inp.mt_f20)| > 0;
  var uetrp := |SafeStr(inp.mx_uetr)| > 0;
  var f50p := |SafeStr(inp.mt_f50)| > 0;
  var dbtrp := |SafeStr(inp.mx_dbtr_nm)| > 0;
  var f59p := |SafeStr(inp.mt_f59)| > 0;
  var cdtrp := |SafeStr(inp.mx_cdtr_nm)| > 0;
  var f52p := |SafeStr(inp.mt_f52a)| > 0;
  var dbtrAgtp := |SafeStr(inp.mx_dbtr_agt)| > 0;
  var f57p := |SafeStr(inp.mt_f57a)| > 0;
  var cdtrAgtp := |SafeStr(inp.mx_cdtr_agt)| > 0;
  var f70p := |SafeStr(inp.mt_f70)| > 0;
  var rmtp := |SafeStr(inp.mx_rmt_ustrd)| > 0;
  var f71p := |SafeUpperStr(inp.mt_f71a)| > 0;
  var chrgp := |SafeUpperStr(inp.mx_chrg_br)| > 0;

  score := ScoreOf(f20p, uetrp, f50p, dbtrp, f59p, cdtrp, f52p, dbtrAgtp, f57p, cdtrAgtp, f70p, rmtp, f71p, chrgp);
  tier := if score >= HIGH_TIER_MIN then "HIGH" else if score >= MEDIUM_TIER_MIN then "MEDIUM" else "LOW";
}

method BuildMappingAndScore(inp: Input) returns (mResults: seq<MappingResult>, score: int, tier: string)
  ensures |mResults| == 7
  ensures mResults[0] == MappingResult(":20: TRN", "UETR", |SafeStr(inp.mt_f20)| > 0, |SafeStr(inp.mx_uetr)| > 0, NOTE_M0)
  ensures mResults[1] == MappingResult(":50K/A OrderingCustomer", "Dbtr/Nm", |SafeStr(inp.mt_f50)| > 0, |SafeStr(inp.mx_dbtr_nm)| > 0, NOTE_M1)
  ensures mResults[2] == MappingResult(":59/A Beneficiary", "Cdtr/Nm", |SafeStr(inp.mt_f59)| > 0, |SafeStr(inp.mx_cdtr_nm)| > 0, NOTE_M2)
  ensures mResults[3] == MappingResult(":52A OrderingInstitution", "DbtrAgt/BICFI", |SafeStr(inp.mt_f52a)| > 0, |SafeStr(inp.mx_dbtr_agt)| > 0, NOTE_M3)
  ensures mResults[4] == MappingResult(":57A AccountWithInstitution", "CdtrAgt/BICFI", |SafeStr(inp.mt_f57a)| > 0, |SafeStr(inp.mx_cdtr_agt)| > 0, NOTE_M4)
  ensures mResults[5] == MappingResult(":70: RemittanceInfo", "RmtInf/Ustrd", |SafeStr(inp.mt_f70)| > 0, |SafeStr(inp.mx_rmt_ustrd)| > 0, NOTE_M5)
  ensures mResults[6] == MappingResult(":71A DetailsOfCharges", "ChrgBr", |SafeUpperStr(inp.mt_f71a)| > 0, |SafeUpperStr(inp.mx_chrg_br)| > 0, NOTE_M6)
  ensures score == (var scored := (if |SafeStr(inp.mt_f20)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 then 1 else 0); var mapped := (if |SafeStr(inp.mt_f20)| > 0 && |SafeStr(inp.mx_uetr)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 && |SafeStr(inp.mx_dbtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 && |SafeStr(inp.mx_cdtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && |SafeStr(inp.mx_rmt_ustrd)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && |SafeUpperStr(inp.mx_chrg_br)| > 0 then 1 else 0); if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored))
  ensures tier == (if score >= HIGH_TIER_MIN then "HIGH" else if score >= MEDIUM_TIER_MIN then "MEDIUM" else "LOW")
{
  mResults := BuildMapping(inp);
  score, tier := BuildScore(inp);
}

method BuildTruncations(inp: Input) returns (truncs: seq<TruncationRisk>, truncErr: nat)
  ensures truncs == TruncDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + TruncRmtUstrd(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd)))
  ensures truncErr == (if |SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD then 1 else 0)
{
  var f50Len := U16Len(SafeStr(inp.mt_f50));
  var nmLen := U16Len(SafeStr(inp.mx_dbtr_nm));
  var f70Len := U16Len(SafeStr(inp.mt_f70));
  var rmtLen := U16Len(SafeStr(inp.mx_rmt_ustrd));
  truncs := TruncDbtrNm(f50Len, nmLen) + TruncRmtUstrd(f70Len, rmtLen);
  truncErr := if f70Len > 0 && rmtLen > MX_MAX_USTRD then 1 else 0;
}

method BuildIssues(inp: Input) returns (issues: seq<IssueItem>, errors: nat)
  ensures issues == IssueUetr(|SafeStr(inp.mx_uetr)|) + IssueDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + IssueCdtrNm(|SafeStr(inp.mt_f59)|, |SafeStr(inp.mx_cdtr_nm)|) + IssueDbtrAgt(|SafeStr(inp.mt_f52a)|, |SafeStr(inp.mx_dbtr_agt)|) + IssueCdtrAgt(|SafeStr(inp.mt_f57a)|, |SafeStr(inp.mx_cdtr_agt)|) + IssueRmtTrunc(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd))) + Issue71A(SafeUpperStr(inp.mt_f71a), SafeUpperStr(inp.mx_chrg_br))
  ensures errors == (if |SafeStr(inp.mx_uetr)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) != "" && |SafeUpperStr(inp.mx_chrg_br)| > 0 && SafeUpperStr(inp.mx_chrg_br) != ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) then 1 else 0)
{
  var mt_f50 := SafeStr(inp.mt_f50);
  var mt_f52a := SafeStr(inp.mt_f52a);
  var mt_f57a := SafeStr(inp.mt_f57a);
  var mt_f59 := SafeStr(inp.mt_f59);
  var mt_f70 := SafeStr(inp.mt_f70);
  var mt_f71a := SafeUpperStr(inp.mt_f71a);
  var mx_uetr := SafeStr(inp.mx_uetr);
  var mx_dbtr_nm := SafeStr(inp.mx_dbtr_nm);
  var mx_cdtr_nm := SafeStr(inp.mx_cdtr_nm);
  var mx_dbtr_agt := SafeStr(inp.mx_dbtr_agt);
  var mx_cdtr_agt := SafeStr(inp.mx_cdtr_agt);
  var mx_rmt_ustrd := SafeStr(inp.mx_rmt_ustrd);
  var mx_chrg_br := SafeUpperStr(inp.mx_chrg_br);

  issues := IssueUetr(|mx_uetr|) + IssueDbtrNm(U16Len(mt_f50), U16Len(mx_dbtr_nm)) + IssueCdtrNm(|mt_f59|, |mx_cdtr_nm|) + IssueDbtrAgt(|mt_f52a|, |mx_dbtr_agt|) + IssueCdtrAgt(|mt_f57a|, |mx_cdtr_agt|) + IssueRmtTrunc(U16Len(mt_f70), U16Len(mx_rmt_ustrd)) + Issue71A(mt_f71a, mx_chrg_br);

  errors := 0;
  if |mx_uetr| == 0 { errors := errors + 1; }
  if |mt_f50| > 0 && |mx_dbtr_nm| == 0 { errors := errors + 1; }
  if |mt_f59| > 0 && |mx_cdtr_nm| == 0 { errors := errors + 1; }
  if |mt_f70| > 0 && U16Len(mx_rmt_ustrd) > MX_MAX_USTRD { errors := errors + 1; }
  var expChrg := ChargeBearerLookup(mt_f71a);
  if |mt_f71a| > 0 && expChrg != "" && |mx_chrg_br| > 0 && mx_chrg_br != expChrg {
    errors := errors + 1;
  }
}

method FindMissingRequired(inp: Input) returns (missing: seq<string>)
  ensures missing == MissingFieldsSpec(RequiredVals(inp), REQUIRED_NAMES)
{
  reveal MissingFieldsSpec();
  var vals := RequiredVals(inp);
  missing := [];
  var i := 0;
  while i < |vals|
    invariant 0 <= i <= |vals|
    invariant missing == MissingFieldsSpec(vals[..i], REQUIRED_NAMES[..i])
  {
    assert vals[..i + 1][..i] == vals[..i];
    assert REQUIRED_NAMES[..i + 1][..i] == REQUIRED_NAMES[..i];
    if !RequiredPresent(vals[i]) {
      missing := missing + [REQUIRED_NAMES[i]];
    }
    i := i + 1;
  }
  assert vals[..|vals|] == vals;
  assert REQUIRED_NAMES[..|REQUIRED_NAMES|] == REQUIRED_NAMES;
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures |o.mapping_results| == 7
  ensures o.mapping_results[0] == MappingResult(":20: TRN", "UETR", |SafeStr(inp.mt_f20)| > 0, |SafeStr(inp.mx_uetr)| > 0, NOTE_M0)
  ensures o.mapping_results[1] == MappingResult(":50K/A OrderingCustomer", "Dbtr/Nm", |SafeStr(inp.mt_f50)| > 0, |SafeStr(inp.mx_dbtr_nm)| > 0, NOTE_M1)
  ensures o.mapping_results[2] == MappingResult(":59/A Beneficiary", "Cdtr/Nm", |SafeStr(inp.mt_f59)| > 0, |SafeStr(inp.mx_cdtr_nm)| > 0, NOTE_M2)
  ensures o.mapping_results[3] == MappingResult(":52A OrderingInstitution", "DbtrAgt/BICFI", |SafeStr(inp.mt_f52a)| > 0, |SafeStr(inp.mx_dbtr_agt)| > 0, NOTE_M3)
  ensures o.mapping_results[4] == MappingResult(":57A AccountWithInstitution", "CdtrAgt/BICFI", |SafeStr(inp.mt_f57a)| > 0, |SafeStr(inp.mx_cdtr_agt)| > 0, NOTE_M4)
  ensures o.mapping_results[5] == MappingResult(":70: RemittanceInfo", "RmtInf/Ustrd", |SafeStr(inp.mt_f70)| > 0, |SafeStr(inp.mx_rmt_ustrd)| > 0, NOTE_M5)
  ensures o.mapping_results[6] == MappingResult(":71A DetailsOfCharges", "ChrgBr", |SafeUpperStr(inp.mt_f71a)| > 0, |SafeUpperStr(inp.mx_chrg_br)| > 0, NOTE_M6)
  ensures o.truncation_risks == TruncDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + TruncRmtUstrd(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd)))
  ensures o.issues == IssueUetr(|SafeStr(inp.mx_uetr)|) + IssueDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + IssueCdtrNm(|SafeStr(inp.mt_f59)|, |SafeStr(inp.mx_cdtr_nm)|) + IssueDbtrAgt(|SafeStr(inp.mt_f52a)|, |SafeStr(inp.mx_dbtr_agt)|) + IssueCdtrAgt(|SafeStr(inp.mt_f57a)|, |SafeStr(inp.mx_cdtr_agt)|) + IssueRmtTrunc(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd))) + Issue71A(SafeUpperStr(inp.mt_f71a), SafeUpperStr(inp.mx_chrg_br))
  ensures o.error_count == (if |SafeStr(inp.mx_uetr)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) != "" && |SafeUpperStr(inp.mx_chrg_br)| > 0 && SafeUpperStr(inp.mx_chrg_br) != ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) then 1 else 0)
  ensures o.fidelity_score == (var scored := (if |SafeStr(inp.mt_f20)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 then 1 else 0); var mapped := (if |SafeStr(inp.mt_f20)| > 0 && |SafeStr(inp.mx_uetr)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 && |SafeStr(inp.mx_dbtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 && |SafeStr(inp.mx_cdtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && |SafeStr(inp.mx_rmt_ustrd)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && |SafeUpperStr(inp.mx_chrg_br)| > 0 then 1 else 0); if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored))
  ensures o.fidelity_tier == (if o.fidelity_score >= HIGH_TIER_MIN then "HIGH" else if o.fidelity_score >= MEDIUM_TIER_MIN then "MEDIUM" else "LOW")
  ensures o.missing_required_fields == MissingFieldsSpec(RequiredVals(inp), REQUIRED_NAMES)
  ensures o.indeterminate == (|o.missing_required_fields| > 0)
  ensures o.verdict == (if o.indeterminate then "INDETERMINATE" else "")
  ensures o.compliant == (!o.indeterminate && o.error_count == 0 && !(|SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD))
  ensures o.charge_bearer_map == [KvPair("OUR", "DEBT"), KvPair("SHA", "SHAR"), KvPair("BEN", "CRED")]
  ensures o.cbpr_plus_deadline == NoDeadline
  ensures o.cbpr_plus_deadline_status == DEADLINE_STATUS
  ensures o.pii_note == PII_NOTE
  ensures o.table_version == TABLE_VERSION
  ensures o.table_source == TABLE_SOURCE
  ensures o.regulatory_basis == REGULATORY_BASIS
{
  var mResults, score, tier := BuildMappingAndScore(inp);
  var truncs, truncErr := BuildTruncations(inp);
  var issues, errors := BuildIssues(inp);
  var missing := FindMissingRequired(inp);

  var indet := |missing| > 0;
  var comp := !indet && errors == 0 && truncErr == 0;
  var verd := if indet then "INDETERMINATE" else "";
  var cbMap := ChargeBearerEntries();

  o := Output(score, tier, indet, comp, errors, mResults, truncs, issues, missing, verd, cbMap, NoDeadline, DEADLINE_STATUS, PII_NOTE, TABLE_VERSION, TABLE_SOURCE, REGULATORY_BASIS);
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input)
{
  hide *;
  reveal MissingFieldsSpec, REQUIRED_NAMES, RequiredVals;
  var o := TwinCompute(inp);
  assert |o.mapping_results| == 7;
  assert o.mapping_results[0] == MappingResult(":20: TRN", "UETR", |SafeStr(inp.mt_f20)| > 0, |SafeStr(inp.mx_uetr)| > 0, NOTE_M0);
  assert o.mapping_results[1] == MappingResult(":50K/A OrderingCustomer", "Dbtr/Nm", |SafeStr(inp.mt_f50)| > 0, |SafeStr(inp.mx_dbtr_nm)| > 0, NOTE_M1);
  assert o.mapping_results[2] == MappingResult(":59/A Beneficiary", "Cdtr/Nm", |SafeStr(inp.mt_f59)| > 0, |SafeStr(inp.mx_cdtr_nm)| > 0, NOTE_M2);
  assert o.mapping_results[3] == MappingResult(":52A OrderingInstitution", "DbtrAgt/BICFI", |SafeStr(inp.mt_f52a)| > 0, |SafeStr(inp.mx_dbtr_agt)| > 0, NOTE_M3);
  assert o.mapping_results[4] == MappingResult(":57A AccountWithInstitution", "CdtrAgt/BICFI", |SafeStr(inp.mt_f57a)| > 0, |SafeStr(inp.mx_cdtr_agt)| > 0, NOTE_M4);
  assert o.mapping_results[5] == MappingResult(":70: RemittanceInfo", "RmtInf/Ustrd", |SafeStr(inp.mt_f70)| > 0, |SafeStr(inp.mx_rmt_ustrd)| > 0, NOTE_M5);
  assert o.mapping_results[6] == MappingResult(":71A DetailsOfCharges", "ChrgBr", |SafeUpperStr(inp.mt_f71a)| > 0, |SafeUpperStr(inp.mx_chrg_br)| > 0, NOTE_M6);
  assert o.truncation_risks == TruncDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + TruncRmtUstrd(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd)));
  assert o.issues == IssueUetr(|SafeStr(inp.mx_uetr)|) + IssueDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + IssueCdtrNm(|SafeStr(inp.mt_f59)|, |SafeStr(inp.mx_cdtr_nm)|) + IssueDbtrAgt(|SafeStr(inp.mt_f52a)|, |SafeStr(inp.mx_dbtr_agt)|) + IssueCdtrAgt(|SafeStr(inp.mt_f57a)|, |SafeStr(inp.mx_cdtr_agt)|) + IssueRmtTrunc(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd))) + Issue71A(SafeUpperStr(inp.mt_f71a), SafeUpperStr(inp.mx_chrg_br));
  assert o.error_count == (if |SafeStr(inp.mx_uetr)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) != "" && |SafeUpperStr(inp.mx_chrg_br)| > 0 && SafeUpperStr(inp.mx_chrg_br) != ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) then 1 else 0);
  assert o.fidelity_score == (var scored := (if |SafeStr(inp.mt_f20)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 then 1 else 0); var mapped := (if |SafeStr(inp.mt_f20)| > 0 && |SafeStr(inp.mx_uetr)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 && |SafeStr(inp.mx_dbtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 && |SafeStr(inp.mx_cdtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && |SafeStr(inp.mx_rmt_ustrd)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && |SafeUpperStr(inp.mx_chrg_br)| > 0 then 1 else 0); if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored));
  assert o.fidelity_tier == (if o.fidelity_score >= HIGH_TIER_MIN then "HIGH" else if o.fidelity_score >= MEDIUM_TIER_MIN then "MEDIUM" else "LOW");
  assert o.missing_required_fields == MissingFieldsSpec(RequiredVals(inp), REQUIRED_NAMES);
  assert o.indeterminate == (|o.missing_required_fields| > 0);
  assert o.verdict == (if o.indeterminate then "INDETERMINATE" else "");
  assert o.compliant == (!o.indeterminate && o.error_count == 0 && !(|SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD));
  assert o.charge_bearer_map == [KvPair("OUR", "DEBT"), KvPair("SHA", "SHAR"), KvPair("BEN", "CRED")];
  assert o.cbpr_plus_deadline == NoDeadline;
  assert o.cbpr_plus_deadline_status == DEADLINE_STATUS;
  assert o.pii_note == PII_NOTE;
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.regulatory_basis == REGULATORY_BASIS;
}

lemma WitnessConstantsAndMaps()
  ensures TABLE_VERSION == "MT103-PACS008-FIELD-MAP-CBPR-V1"
  ensures TABLE_SOURCE == "SWIFT Standards Release Guide MT103 (swift.com/standards); ISO 20022 pacs.008.001.10 message definition (iso20022.org); SWIFT CBPR+ Translation Rules for MT103 to pacs.008 migration"
  ensures DEADLINE_STATUS == "deferred by Swift on 27 Aug 2026; no new date published"
  ensures PII_NOTE == "MT and pacs.008 field values are processed structurally (presence, length, code mapping). No real party PII processed. Use synthetic message fields for testing."
  ensures REGULATORY_BASIS == "SWIFT CBPR+ mandatory migration; Swift notice of 27 Aug 2026 (structured-address date deferred, no new date published);SWIFT MT103 Standards Release Guide; ISO 20022 pacs.008.001.10"
  ensures NOTE_M0 == ":20: is the MT reference; pacs.008 requires a new UUIDv4 UETR (not a direct carry-over of :20:)."
  ensures NOTE_M6 == "OUR->DEBT, SHA->SHAR, BEN->CRED. Direct table mapping."
  ensures MX_MAX_NM == 140 && MX_MAX_USTRD == 140
  ensures HIGH_TIER_MIN == 90 && MEDIUM_TIER_MIN == 70
  ensures |REQUIRED_NAMES| == 16 && REQUIRED_NAMES[0] == "mt_f20" && REQUIRED_NAMES[15] == "mx_uetr"
  ensures ChargeBearerEntries() == [KvPair("OUR", "DEBT"), KvPair("SHA", "SHAR"), KvPair("BEN", "CRED")]
  ensures ChargeBearerLookup("OUR") == "DEBT" && ChargeBearerLookup("SHA") == "SHAR" && ChargeBearerLookup("BEN") == "CRED" && ChargeBearerLookup("XYZ") == ""
{}

lemma WitnessTrimAndNat()
  ensures TrimStr(" a ") == "a"
  ensures TrimStr("  ") == ""
  ensures ToUpperAscii("ab") == "AB"
  ensures SafeStr(StrVal(" a ")) == "a" && SafeStr(Absent) == ""
  ensures SafeUpperStr(StrVal("our")) == "OUR"
  ensures NatToStr(0) == "0" && NatToStr(141) == "141"
  ensures !RequiredPresent(Absent)
  ensures !RequiredPresent(StrVal("  "))
  ensures RequiredPresent(StrVal("x"))
  ensures RequiredPresent(OtherNonNull)
{
  reveal SafeStr();
  reveal SafeUpperStr();
  reveal NatToStr();
  assert TrimLeft(" a ") == "a ";
  assert TrimRight("a ") == "a";
  assert TrimLeft("  ") == "";
  assert ToUpperAsciiChar('a') == 'A' && ToUpperAsciiChar('b') == 'B';
  assert ToUpperAsciiChar('o') == 'O' && ToUpperAsciiChar('u') == 'U' && ToUpperAsciiChar('r') == 'R';
  assert NatToStr(14) == "14";
}

lemma WitnessIssuesAndTruncs()
  ensures |TruncDbtrNm(1, 141)| == 1 && TruncDbtrNm(1, 140) == []
  ensures |TruncRmtUstrd(1, 141)| == 1 && TruncRmtUstrd(1, 140) == []
  ensures |IssueUetr(0)| == 1 && IssueUetr(1) == []
  ensures |IssueDbtrNm(1, 0)| == 1 && IssueDbtrNm(1, 1) == []
  ensures |IssueCdtrNm(1, 0)| == 1 && IssueCdtrNm(1, 1) == []
  ensures |IssueDbtrAgt(1, 0)| == 1 && IssueDbtrAgt(1, 1) == []
  ensures |IssueCdtrAgt(1, 0)| == 1 && IssueCdtrAgt(1, 1) == []
  ensures |IssueRmtTrunc(1, 141)| == 1 && IssueRmtTrunc(1, 140) == []
  ensures |Issue71A("XYZ", "DEBT")| == 1 && Issue71A("XYZ", "DEBT")[0].code == "CHARGE_BEARER_MT_UNKNOWN"
  ensures |Issue71A("OUR", "CRED")| == 1 && Issue71A("OUR", "CRED")[0].code == "CHARGE_BEARER_MISMATCH"
  ensures Issue71A("OUR", "DEBT") == []
{
  reveal TruncDbtrNm();
  reveal TruncRmtUstrd();
  reveal IssueUetr();
  reveal IssueDbtrNm();
  reveal IssueCdtrNm();
  reveal IssueDbtrAgt();
  reveal IssueCdtrAgt();
  reveal IssueRmtTrunc();
  reveal Issue71A();
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert |o.mapping_results| == 7;
  assert o.mapping_results[0] == MappingResult(":20: TRN", "UETR", |SafeStr(inp.mt_f20)| > 0, |SafeStr(inp.mx_uetr)| > 0, NOTE_M0);
  assert o.mapping_results[1] == MappingResult(":50K/A OrderingCustomer", "Dbtr/Nm", |SafeStr(inp.mt_f50)| > 0, |SafeStr(inp.mx_dbtr_nm)| > 0, NOTE_M1);
  assert o.mapping_results[2] == MappingResult(":59/A Beneficiary", "Cdtr/Nm", |SafeStr(inp.mt_f59)| > 0, |SafeStr(inp.mx_cdtr_nm)| > 0, NOTE_M2);
  assert o.mapping_results[3] == MappingResult(":52A OrderingInstitution", "DbtrAgt/BICFI", |SafeStr(inp.mt_f52a)| > 0, |SafeStr(inp.mx_dbtr_agt)| > 0, NOTE_M3);
  assert o.mapping_results[4] == MappingResult(":57A AccountWithInstitution", "CdtrAgt/BICFI", |SafeStr(inp.mt_f57a)| > 0, |SafeStr(inp.mx_cdtr_agt)| > 0, NOTE_M4);
  assert o.mapping_results[5] == MappingResult(":70: RemittanceInfo", "RmtInf/Ustrd", |SafeStr(inp.mt_f70)| > 0, |SafeStr(inp.mx_rmt_ustrd)| > 0, NOTE_M5);
  assert o.mapping_results[6] == MappingResult(":71A DetailsOfCharges", "ChrgBr", |SafeUpperStr(inp.mt_f71a)| > 0, |SafeUpperStr(inp.mx_chrg_br)| > 0, NOTE_M6);
  assert o.truncation_risks == TruncDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + TruncRmtUstrd(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd)));
  assert o.issues == IssueUetr(|SafeStr(inp.mx_uetr)|) + IssueDbtrNm(U16Len(SafeStr(inp.mt_f50)), U16Len(SafeStr(inp.mx_dbtr_nm))) + IssueCdtrNm(|SafeStr(inp.mt_f59)|, |SafeStr(inp.mx_cdtr_nm)|) + IssueDbtrAgt(|SafeStr(inp.mt_f52a)|, |SafeStr(inp.mx_dbtr_agt)|) + IssueCdtrAgt(|SafeStr(inp.mt_f57a)|, |SafeStr(inp.mx_cdtr_agt)|) + IssueRmtTrunc(U16Len(SafeStr(inp.mt_f70)), U16Len(SafeStr(inp.mx_rmt_ustrd))) + Issue71A(SafeUpperStr(inp.mt_f71a), SafeUpperStr(inp.mx_chrg_br));
  assert o.error_count == (if |SafeStr(inp.mx_uetr)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| == 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) != "" && |SafeUpperStr(inp.mx_chrg_br)| > 0 && SafeUpperStr(inp.mx_chrg_br) != ChargeBearerLookup(SafeUpperStr(inp.mt_f71a)) then 1 else 0);
  assert o.fidelity_score == (var scored := (if |SafeStr(inp.mt_f20)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 then 1 else 0); var mapped := (if |SafeStr(inp.mt_f20)| > 0 && |SafeStr(inp.mx_uetr)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f50)| > 0 && |SafeStr(inp.mx_dbtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f59)| > 0 && |SafeStr(inp.mx_cdtr_nm)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f52a)| > 0 && |SafeStr(inp.mx_dbtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f57a)| > 0 && |SafeStr(inp.mx_cdtr_agt)| > 0 then 1 else 0) + (if |SafeStr(inp.mt_f70)| > 0 && |SafeStr(inp.mx_rmt_ustrd)| > 0 then 1 else 0) + (if |SafeUpperStr(inp.mt_f71a)| > 0 && |SafeUpperStr(inp.mx_chrg_br)| > 0 then 1 else 0); if scored == 0 then 0 else ((mapped * 200) + scored) / (2 * scored));
  assert o.fidelity_tier == (if o.fidelity_score >= HIGH_TIER_MIN then "HIGH" else if o.fidelity_score >= MEDIUM_TIER_MIN then "MEDIUM" else "LOW");
  assert o.missing_required_fields == MissingFieldsSpec(RequiredVals(inp), REQUIRED_NAMES);
  assert o.indeterminate == (|o.missing_required_fields| > 0);
  assert o.verdict == (if o.indeterminate then "INDETERMINATE" else "");
  assert o.compliant == (!o.indeterminate && o.error_count == 0 && !(|SafeStr(inp.mt_f70)| > 0 && U16Len(SafeStr(inp.mx_rmt_ustrd)) > MX_MAX_USTRD));
  assert o.charge_bearer_map == [KvPair("OUR", "DEBT"), KvPair("SHA", "SHAR"), KvPair("BEN", "CRED")];
  assert o.cbpr_plus_deadline == NoDeadline;
  assert o.cbpr_plus_deadline_status == DEADLINE_STATUS;
  assert o.pii_note == PII_NOTE;
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.regulatory_basis == REGULATORY_BASIS;
}
