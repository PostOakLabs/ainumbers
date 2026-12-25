// MT9xx to ISO 20022 camt statement/notification migration mapping model.

datatype OptStr = NoneStr | SomeStr(v: string)
datatype OptInt = NoneInt | SomeInt(v: int)
datatype RawVal = RawMissing | RawNull | RawText(s: string) | RawNum | RawBool | RawOther

datatype Input = Input(
  message_text: RawVal,
  declared_mt_type: RawVal,
  requested_target: RawVal
)

function SafeStr(v: RawVal): string
{
  match v
  case RawText(s) => s
  case _ => ""
}

datatype TagField = TagField(tag: string, value: string)

datatype BalanceParsed = BalanceParsed(
  dc: string,
  date_iso: string,
  currency: string,
  amount_cents: int,
  signed_cents: int
)
datatype OptBalance = NoneBal | SomeBal(v: BalanceParsed)

datatype StatementEntry = StatementEntry(
  value_date_iso: string,
  entry_date_mmdd: OptStr,
  dc: string,
  funds_code: OptStr,
  amount_cents: int,
  signed_cents: int,
  transaction_type_code: OptStr,
  customer_reference: OptStr,
  bank_reference: OptStr,
  narrative: OptStr,
  camt_path: string
)
datatype OptEntry = NoneEntry | SomeEntry(v: StatementEntry)

datatype NotifValue = NotifValue(
  value_date_iso: string,
  currency: string,
  amount_cents: int,
  dc: string
)
datatype OptNotifVal = NoneNotifVal | SomeNotifVal(v: NotifValue)

datatype MappingItem = MappingItem(
  mt_tag: string,
  camt_path: string,
  value: string,
  transform: string
)

datatype TruncFinding = TruncFinding(
  tag: string,
  has_entry_index: bool,
  entry_index: nat,
  code: string,
  detail: string
)

datatype UnmapTag = UnmapTag(
  tag: string,
  index: nat,
  reason: string,
  supplied: string
)

datatype RejectedInput = RejectedInput(
  where_str: string,
  reason: string,
  has_supplied: bool,
  supplied: string
)

datatype BalanceCheck = BalanceCheck(
  opening_signed_cents: int,
  sum_entries_signed_cents: int,
  expected_closing_signed_cents: int,
  actual_closing_signed_cents: int,
  currency_consistent: bool,
  pass: bool,
  discrepancy_cents: OptInt
)
datatype OptBalanceCheck = NoneBC | SomeBC(v: BalanceCheck)

datatype StatementOut = StatementOut(
  stmt_number: OptStr,
  seq_number: OptStr,
  opening: OptBalance,
  closing: OptBalance,
  entries: seq<StatementEntry>
)
datatype OptStatement = NoneStmt | SomeStmt(v: StatementOut)

datatype NotificationOut = NotificationOut(
  related_reference: OptStr,
  ordering_institution: OptStr,
  notification_info: OptStr,
  value: OptNotifVal
)
datatype OptNotification = NoneNotif | SomeNotif(v: NotificationOut)

datatype Output = Output(
  mt_type: OptStr,
  mt_type_conflict: bool,
  target: OptStr,
  default_target: OptStr,
  target_overridden: bool,
  camt_message_root: OptStr,
  account_id: OptStr,
  message_id: OptStr,
  mapping: seq<MappingItem>,
  statement: OptStatement,
  notification: OptNotification,
  truncation_findings: seq<TruncFinding>,
  unmappable_tags: seq<UnmapTag>,
  data_loss_warnings: seq<string>,
  balance_check: OptBalanceCheck,
  verdict: string,
  rejected_inputs: seq<RejectedInput>,
  disambiguation: string,
  pii_note: string,
  no_swift_endorsement: string,
  coexistence_note: string
)

const MT86_MT_LIMIT: int := 390
const MT72_MT_LIMIT: int := 210
const CAMT_INSTR_MAX: int := 140

const DISAMBIGUATION: string := "map_mt9xx_to_camt maps a pasted MT900/910/940/942/950 statement/notification message to a camt.052/053/054-shaped JSON mapping object plus a fidelity report (truncation, unmappable tags, 60F+61=62F balance check). It reuses tools/402's MT-to-camt field vocabulary but does not duplicate art-565-camt053-reconciliation-workbench's bank-vs-ledger reconciliation semantics -- this node maps message format, art-565 (tools/565) reconciles already-mapped camt.053 data against a ledger."
const PII_NOTE: string := "Statement/notification data may include real account numbers and counterparty references if a caller pastes a genuine message. This tool is zero-egress and computes entirely client-side or server-side per compute_mode; goldens ship synthetic statements only."
const NO_SWIFT_ENDORSEMENT: string := "This mapping is produced by AINumbers.co and carries no Swift endorsement. Swift does not provide MT-to-ISO 20022 conversion tooling."
const COEXISTENCE_NOTE: string := "Swift MT900/910/940/942/950 retirement runs the 2027-28 coexistence window; camt receive-capability is mandated from 2027-11 (dated observation, not a compliance-deadline claim by this tool)."

function IsWs(c: char): bool
{
  (9 <= (c as int) <= 13) || (c as int) == 32 || (c as int) == 160 || (c as int) == 5760 || (8192 <= (c as int) <= 8202) || (c as int) == 8232 || (c as int) == 8233 || (c as int) == 8239 || (c as int) == 8287 || (c as int) == 12288 || (c as int) == 65279
}
function IsDigit(c: char): bool { '0' <= c <= '9' }
function IsUpper(c: char): bool { 'A' <= c <= 'Z' }
function IsUpperOrDigit(c: char): bool { IsUpper(c) || IsDigit(c) }

function NatToString(n: nat): string
  decreases n
{
  var d := n % 10;
  var ch := match d
    case 0 => "0" case 1 => "1" case 2 => "2" case 3 => "3" case 4 => "4"
    case 5 => "5" case 6 => "6" case 7 => "7" case 8 => "8" case _ => "9";
  if n < 10 then ch else NatToString(n / 10) + ch
}

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsWs(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsWs(s[|s|-1]) then TrimRight(s[..|s|-1]) else s
}

function TrimStr(s: string): string { TrimRight(TrimLeft(s)) }

function StripTrailingNewlines(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if s[|s|-1] == '\n' then StripTrailingNewlines(s[..|s|-1]) else s
}

function AllDigits(s: string): bool
{
  forall i {:trigger s[i]} :: 0 <= i < |s| ==> IsDigit(s[i])
}

function ParseNat(s: string): nat
  decreases |s|
{
  if |s| == 0 then 0
  else
    var d: nat := if IsDigit(s[|s|-1]) then (s[|s|-1] as int) - ('0' as int) else 0;
    ParseNat(s[..|s|-1]) * 10 + d
}

function IndexOfChar(s: string, ch: char, start: nat): int
  requires start <= |s|
  decreases |s| - start
{
  if start == |s| then -1
  else if s[start] == ch then start
  else IndexOfChar(s, ch, start + 1)
}

lemma LemmaIndexOfCharBounds(s: string, ch: char, start: nat)
  requires start <= |s|
  ensures IndexOfChar(s, ch, start) == -1 || (start <= IndexOfChar(s, ch, start) < |s|)
  decreases |s| - start
{
  if start < |s| && s[start] != ch {
    LemmaIndexOfCharBounds(s, ch, start + 1);
  }
}

// Text length as the tool counts it: two units for a character above U+FFFF.
function U16Len(s: string): nat
{
  if |s| == 0 then 0 else (if (s[0] as int) >= 65536 then 2 else 1) + U16Len(s[1..])
}

// The second part of a text split at '/'.
function UpToSlash(t: string): string
{
  var k := IndexOfChar(t, '/', 0);
  if 0 <= k < |t| then t[..k] else t
}

function IndexOfDoubleSlash(s: string, start: nat): int
  requires start <= |s|
  decreases |s| - start
{
  if start + 2 > |s| then -1
  else if s[start] == '/' && s[start + 1] == '/' then start
  else IndexOfDoubleSlash(s, start + 1)
}

lemma LemmaIndexOfDoubleSlashBounds(s: string, start: nat)
  requires start <= |s|
  ensures IndexOfDoubleSlash(s, start) == -1 || (start <= IndexOfDoubleSlash(s, start) && IndexOfDoubleSlash(s, start) + 2 <= |s|)
  decreases |s| - start
{
  if start + 2 <= |s| && !(s[start] == '/' && s[start + 1] == '/') {
    LemmaIndexOfDoubleSlashBounds(s, start + 1);
  }
}

function {:opaque} DetectHeaderMtType(s: string): OptStr
{
  DetectHeaderFrom(s, 0)
}

function DetectHeaderFrom(s: string, i: nat): OptStr
  requires i <= |s|
  decreases |s| - i
{
  if i + 7 > |s| then NoneStr
  else if s[i] == '{' && s[i+1] == '2' && s[i+2] == ':' && (s[i+3] == 'I' || s[i+3] == 'O') &&
          IsDigit(s[i+4]) && IsDigit(s[i+5]) && IsDigit(s[i+6]) then
    SomeStr(s[i+4..i+7])
  else
    DetectHeaderFrom(s, i + 1)
}

function DefaultTargetFor(mt: string): OptStr
{
  match mt
  case "940" => SomeStr("camt.053")
  case "950" => SomeStr("camt.053")
  case "942" => SomeStr("camt.052")
  case "900" => SomeStr("camt.054")
  case "910" => SomeStr("camt.054")
  case _ => NoneStr
}

function NormalizeNewlines(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else if |s| >= 2 && s[0] == '\r' && s[1] == '\n' then "\n" + NormalizeNewlines(s[2..])
  else if s[0] == '\r' then "\n" + NormalizeNewlines(s[1..])
  else [s[0]] + NormalizeNewlines(s[1..])
}

function SplitLinesFrom(s: string, start: nat): seq<string>
  requires start <= |s|
  decreases |s| - start
{
  var idx := IndexOfChar(s, '\n', start);
  if idx < start || idx >= |s| then [s[start..]]
  else [s[start..idx]] + SplitLinesFrom(s, idx + 1)
}

// A regular-expression dot does not match a line terminator.
function HasLineEnd(s: string): bool
{
  exists i :: 0 <= i < |s| && (s[i] == '\n' || s[i] == '\r' || (s[i] as int) == 8232 || (s[i] as int) == 8233)
}

function MatchTagLine(line: string): (bool, string, string)
{
  if HasLineEnd(line) then
    (false, "", "")
  else if |line| >= 4 && line[0] == ':' && IsDigit(line[1]) && IsDigit(line[2]) && line[3] == ':' then
    (true, line[1..3], line[4..])
  else if |line| >= 5 && line[0] == ':' && IsDigit(line[1]) && IsDigit(line[2]) && IsUpper(line[3]) && line[4] == ':' then
    (true, line[1..4], line[5..])
  else
    (false, "", "")
}

function {:opaque} ParseFields(text: string): seq<TagField>
{
  var norm := NormalizeNewlines(text);
  var lines := SplitLinesFrom(norm, 0);
  ParseFieldsAcc(lines, 0, [], false, TagField("", ""))
}

function ParseFieldsAcc(lines: seq<string>, i: nat, acc: seq<TagField>, hasCur: bool, cur: TagField): seq<TagField>
  requires i <= |lines|
  decreases |lines| - i
{
  if i == |lines| then
    if hasCur then acc + [TagField(cur.tag, StripTrailingNewlines(cur.value))] else acc
  else
    var (isTag, tag, val) := MatchTagLine(lines[i]);
    if isTag then
      var nextAcc := if hasCur then acc + [TagField(cur.tag, StripTrailingNewlines(cur.value))] else acc;
      ParseFieldsAcc(lines, i + 1, nextAcc, true, TagField(tag, val))
    else if hasCur then
      ParseFieldsAcc(lines, i + 1, acc, true, TagField(cur.tag, cur.value + "\n" + lines[i]))
    else
      ParseFieldsAcc(lines, i + 1, acc, false, cur)
}

function CentsFromMtAmount(s: string): OptInt
{
  var ci := IndexOfChar(s, ',', 0);
  if ci <= 0 || ci >= |s| then NoneInt
  else
    var whole := s[..ci];
    var frac := s[ci+1..];
    if !AllDigits(whole) || !AllDigits(frac) then NoneInt
    else
      var f2 := if |frac| == 0 then "00" else if |frac| == 1 then frac + "0" else frac[..2];
      SomeInt(ParseNat(whole) * 100 + ParseNat(f2))
}

function YymmddToIso(s: string): OptStr
{
  if |s| != 6 || !AllDigits(s) then NoneStr
  else
    var yy := ParseNat(s[0..2]);
    SomeStr(NatToString(2000 + yy) + "-" + s[2..4] + "-" + s[4..6])
}

function {:opaque} ParseBalanceField(v: string): OptBalance
{
  if |v| < 12 then NoneBal
  else if !(v[0] == 'D' || v[0] == 'C') then NoneBal
  else if !AllDigits(v[1..7]) then NoneBal
  else if !(IsUpper(v[7]) && IsUpper(v[8]) && IsUpper(v[9])) then NoneBal
  else
    var c := CentsFromMtAmount(v[10..]);
    var d := YymmddToIso(v[1..7]);
    if c.NoneInt? || d.NoneStr? then NoneBal
    else
      var dc := [v[0]];
      var signed := if v[0] == 'C' then c.v else -c.v;
      SomeBal(BalanceParsed(dc, d.v, v[7..10], c.v, signed))
}

function ScanDigitsComma(s: string, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i < |s| && IsDigit(s[i]) then ScanDigitsComma(s, i + 1) else i
}

function {:opaque} ParseStatementLine(v: string, entryCamtPath: string): OptEntry
{
  if |v| < 7 || !AllDigits(v[0..6]) then NoneEntry
  else
    var vd := YymmddToIso(v[0..6]);
    if vd.NoneStr? then NoneEntry
    else
      var hasEd := |v| >= 10 && AllDigits(v[6..10]);
      var ed := if hasEd then SomeStr(v[6..10]) else NoneStr;
      var pos1: nat := if hasEd then 10 else 6;
      if pos1 >= |v| then NoneEntry
      else
        var isR := pos1 + 1 < |v| && v[pos1] == 'R' && (v[pos1+1] == 'D' || v[pos1+1] == 'C');
        var isDC := v[pos1] == 'D' || v[pos1] == 'C';
        if !isR && !isDC then NoneEntry
        else
          var dc := if isR then v[pos1..pos1+2] else v[pos1..pos1+1];
          var pos2: nat := if isR then pos1 + 2 else pos1 + 1;
          var hasFc := pos2 < |v| && IsUpper(v[pos2]);
          var fc := if hasFc then SomeStr(v[pos2..pos2+1]) else NoneStr;
          var pos3: nat := if hasFc then pos2 + 1 else pos2;
          if pos3 > |v| then NoneEntry
          else
            var endWhole := ScanDigitsComma(v, pos3);
            if endWhole <= pos3 || endWhole >= |v| || v[endWhole] != ',' then NoneEntry
            else
              var endFrac := ScanDigitsComma(v, endWhole + 1);
              if endFrac < pos3 || endFrac > |v| then NoneEntry
              else
                var amtRaw := v[pos3..endFrac];
                var cents := CentsFromMtAmount(amtRaw);
                if cents.NoneInt? then NoneEntry
                else
                  var signed := if dc == "C" || dc == "RD" then cents.v else -cents.v;
                  var hasTx := endFrac + 4 <= |v| && IsUpper(v[endFrac]) && IsUpperOrDigit(v[endFrac+1]) && IsUpperOrDigit(v[endFrac+2]) && IsUpperOrDigit(v[endFrac+3]);
                  var tx := if hasTx then SomeStr(v[endFrac..endFrac+4]) else NoneStr;
                  var rest := if hasTx then v[endFrac+4..] else v[endFrac..];
                  var sl := IndexOfDoubleSlash(rest, 0);
                  var custRef := if 0 <= sl && sl + 2 <= |rest| then (if sl > 0 then SomeStr(rest[..sl]) else NoneStr)
                                 else if |rest| > 0 then SomeStr(rest) else NoneStr;
                  var bankRef := if 0 <= sl && sl + 2 < |rest| then SomeStr(rest[sl+2..]) else NoneStr;
                  if HasLineEnd(rest) then NoneEntry
                  else SomeEntry(StatementEntry(vd.v, ed, dc, fc, cents.v, signed, tx, custRef, bankRef, NoneStr, entryCamtPath))
}

function HasStructuredSubfieldFrom(s: string, i: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i + 3 > |s| then false
  else if s[i] == '?' && IsDigit(s[i+1]) && IsDigit(s[i+2]) then true
  else HasStructuredSubfieldFrom(s, i + 1)
}

function {:opaque} Mt86Findings(value: string, entryIndex: nat): seq<TruncFinding>
{
  var len := U16Len(value);
  var f1 := if len > MT86_MT_LIMIT then
    [TruncFinding("86", true, entryIndex, "TAG_86_EXCEEDS_MT_LIMIT",
      ":86: narrative is " + NatToString(len) + " chars, exceeding the MT 6x65=" + NatToString(MT86_MT_LIMIT) + "-char field spec; source message was already non-conformant.")]
  else [];
  var f2 := if HasStructuredSubfieldFrom(value, 0) then
    [TruncFinding("86", true, entryIndex, "STRUCTURED_SUBFIELDS_NOT_DECODED",
      "Narrative contains structured ?nn subfield codes; this mapper carries the raw text into AddtlNtryInf without decoding individual ?nn codes to camt.053 usage-guideline sub-elements.")]
  else [];
  f1 + f2
}

function FindFirstTag(fields: seq<TagField>, tag: string): int
{
  if |fields| == 0 then -1
  else if fields[0].tag == tag then 0
  else
    var r := FindFirstTag(fields[1..], tag);
    if r == -1 then -1 else r + 1
}

lemma LemmaFindFirstTagBounds(fields: seq<TagField>, tag: string)
  ensures -1 <= FindFirstTag(fields, tag) < |fields|
{
  if |fields| > 0 && fields[0].tag != tag {
    LemmaFindFirstTagBounds(fields[1..], tag);
  }
}

function FindFirstTag2(fields: seq<TagField>, t1: string, t2: string): int
{
  if |fields| == 0 then -1
  else if fields[0].tag == t1 || fields[0].tag == t2 then 0
  else
    var r := FindFirstTag2(fields[1..], t1, t2);
    if r == -1 then -1 else r + 1
}

lemma LemmaFindFirstTag2Bounds(fields: seq<TagField>, t1: string, t2: string)
  ensures -1 <= FindFirstTag2(fields, t1, t2) < |fields|
{
  if |fields| > 0 && !(fields[0].tag == t1 || fields[0].tag == t2) {
    LemmaFindFirstTag2Bounds(fields[1..], t1, t2);
  }
}

function {:opaque} SumEntrySignedCents(xs: seq<StatementEntry>): int
{
  if |xs| == 0 then 0 else xs[0].signed_cents + SumEntrySignedCents(xs[1..])
}

lemma LemmaSumEntryAppend(xs: seq<StatementEntry>, x: StatementEntry)
  ensures SumEntrySignedCents(xs + [x]) == SumEntrySignedCents(xs) + x.signed_cents
{
  reveal SumEntrySignedCents();
  if |xs| > 0 {
    assert (xs + [x])[0] == xs[0];
    assert (xs + [x])[1..] == xs[1..] + [x];
    LemmaSumEntryAppend(xs[1..], x);
  }
}

function {:opaque} ScanStmtFields(fields: seq<TagField>, entryCamtPath: string, i: nat): (seq<StatementEntry>, seq<UnmapTag>, seq<TruncFinding>)
  requires i <= |fields|
{
  if i == 0 then ([], [], [])
  else
    var (entries, unmap, truncs) := ScanStmtFields(fields, entryCamtPath, i - 1);
    var idx := i - 1;
    if fields[idx].tag == "61" then
      var entryIndex: nat := |entries|;
      var parsed := ParseStatementLine(fields[idx].value, entryCamtPath);
      if parsed.NoneEntry? then
        (entries, unmap + [UnmapTag("61", entryIndex, "statement line did not match the MT :61: composite format", fields[idx].value)], truncs)
      else if idx + 1 < |fields| && fields[idx + 1].tag == "86" then
        var narr := fields[idx + 1].value;
        (entries + [parsed.v.(narrative := SomeStr(narr))], unmap, truncs + Mt86Findings(narr, entryIndex))
      else
        (entries + [parsed.v], unmap, truncs)
    else
      (entries, unmap, truncs)
}

function {:opaque} StmtRejectedSpec(fields: seq<TagField>, target: string): seq<RejectedInput>
{
  var i20 := FindFirstTag(fields, "20");
  var i25 := FindFirstTag(fields, "25");
  var iOpen := FindFirstTag2(fields, "60F", "60M");
  var iClose := FindFirstTag2(fields, "62F", "62M");
  var opening := if 0 <= iOpen < |fields| then ParseBalanceField(fields[iOpen].value) else NoneBal;
  var closing := if 0 <= iClose < |fields| then ParseBalanceField(fields[iClose].value) else NoneBal;
  (if i20 < 0 then [RejectedInput(":20:", "missing Transaction Reference Number", false, "")] else []) +
  (if i25 < 0 then [RejectedInput(":25:", "missing Account Identification", false, "")] else []) +
  (if iOpen < 0 then [RejectedInput(":60F:/:60M:", "missing opening balance", false, "")] else []) +
  (if iClose < 0 && target != "camt.052" then [RejectedInput(":62F:/:62M:", "missing closing balance", false, "")] else []) +
  (if 0 <= iOpen < |fields| && opening.NoneBal? then [RejectedInput(":" + fields[iOpen].tag + ":", "opening balance did not match [D/C]YYMMDD CCY amount format", true, fields[iOpen].value)] else []) +
  (if 0 <= iClose < |fields| && closing.NoneBal? then [RejectedInput(":" + fields[iClose].tag + ":", "closing balance did not match [D/C]YYMMDD CCY amount format", true, fields[iClose].value)] else [])
}

function {:opaque} StmtOutSpec(fields: seq<TagField>, target: string): StatementOut
{
  var i28 := FindFirstTag(fields, "28C");
  var iOpen := FindFirstTag2(fields, "60F", "60M");
  var iClose := FindFirstTag2(fields, "62F", "62M");
  var opening := if 0 <= iOpen < |fields| then ParseBalanceField(fields[iOpen].value) else NoneBal;
  var closing := if 0 <= iClose < |fields| then ParseBalanceField(fields[iClose].value) else NoneBal;
  var stmtNum := if 0 <= i28 < |fields| then
    var v28 := fields[i28].value;
    var sl := IndexOfChar(v28, '/', 0);
    if 0 <= sl < |v28| then (if sl > 0 then SomeStr(v28[..sl]) else NoneStr)
    else if |v28| > 0 then SomeStr(v28) else NoneStr
  else NoneStr;
  var seqNum := if 0 <= i28 < |fields| then
    var v28 := fields[i28].value;
    var sl := IndexOfChar(v28, '/', 0);
    if 0 <= sl < |v28| then SomeStr(UpToSlash(v28[sl+1..])) else NoneStr
  else NoneStr;
  var root := if target == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt";
  var entries := ScanStmtFields(fields, root + "/Ntry", |fields|).0;
  StatementOut(stmtNum, seqNum, opening, closing, entries)
}

function {:opaque} StmtMappingSpec(fields: seq<TagField>, target: string): seq<MappingItem>
{
  var i20 := FindFirstTag(fields, "20");
  var i25 := FindFirstTag(fields, "25");
  var i28 := FindFirstTag(fields, "28C");
  var iOpen := FindFirstTag2(fields, "60F", "60M");
  var iClose := FindFirstTag2(fields, "62F", "62M");
  var opening := if 0 <= iOpen < |fields| then ParseBalanceField(fields[iOpen].value) else NoneBal;
  var closing := if 0 <= iClose < |fields| then ParseBalanceField(fields[iClose].value) else NoneBal;
  var root := if target == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt";
  var hdrRoot := if target == "camt.052" then "BkToCstmrAcctRpt/GrpHdr" else "BkToCstmrStmt/GrpHdr";
  var pgntn := if target == "camt.052" then "RptPgntn" else "StmtPgntn";
  var entries := ScanStmtFields(fields, root + "/Ntry", |fields|).0;
  (if 0 <= i20 < |fields| then [MappingItem("20", hdrRoot + "/MsgId", fields[i20].value, "direct")] else []) +
  (if 0 <= i25 < |fields| then [MappingItem("25", root + "/Acct/Id/IBAN or Othr", TrimStr(fields[i25].value), "IBAN direct; non-IBAN to Othr/Id")] else []) +
  (if 0 <= i28 < |fields| then [MappingItem("28C", root + "/" + pgntn + " or LglSeqNb", fields[i28].value, "split statement/sequence number")] else []) +
  (if 0 <= iOpen < |fields| && opening.SomeBal? then [MappingItem(fields[iOpen].tag, root + "/Bal[Tp/CdOrPrtry/Cd=OPBD]", fields[iOpen].value, "balance field parse")] else []) +
  (if 0 <= iClose < |fields| && closing.SomeBal? then [MappingItem(fields[iClose].tag, root + "/Bal[Tp/CdOrPrtry/Cd=CLBD]", fields[iClose].value, "balance field parse")] else []) +
  (if |entries| > 0 then [MappingItem("61", root + "/Ntry", NatToString(|entries|) + " statement line(s)", "composite MT61 parse to structured Ntry[]")] else [])
}

function ParseNotifVal(v32: string, dcAssumed: string): OptNotifVal
{
  if |v32| >= 11 && AllDigits(v32[0..6]) && IsUpper(v32[6]) && IsUpper(v32[7]) && IsUpper(v32[8]) then
    var d := YymmddToIso(v32[0..6]);
    var c := CentsFromMtAmount(v32[9..]);
    if d.SomeStr? && c.SomeInt? then SomeNotifVal(NotifValue(d.v, v32[6..9], c.v, dcAssumed)) else NoneNotifVal
  else NoneNotifVal
}

function {:opaque} NotifRejectedSpec(fields: seq<TagField>, dcAssumed: string): seq<RejectedInput>
{
  var i20 := FindFirstTag(fields, "20");
  var i25 := FindFirstTag(fields, "25");
  var i32 := FindFirstTag(fields, "32A");
  (if i20 < 0 then [RejectedInput(":20:", "missing Transaction Reference Number", false, "")] else []) +
  (if i25 < 0 then [RejectedInput(":25:", "missing Account Identification", false, "")] else []) +
  (if i32 < 0 then [RejectedInput(":32A:", "missing value date / currency / amount", false, "")] else []) +
  (if 0 <= i32 < |fields| && ParseNotifVal(fields[i32].value, dcAssumed).NoneNotifVal? then [RejectedInput(":32A:", "did not match YYMMDD CCY amount format", true, fields[i32].value)] else [])
}

function {:opaque} NotifTruncsSpec(fields: seq<TagField>): seq<TruncFinding>
{
  var i72 := FindFirstTag(fields, "72");
  if 0 <= i72 < |fields| then
    var len: nat := U16Len(fields[i72].value);
    (if len > MT72_MT_LIMIT then [TruncFinding("72", false, 0, "TAG_72_EXCEEDS_MT_LIMIT", ":72: is " + NatToString(len) + " chars, exceeding the MT 6x35=" + NatToString(MT72_MT_LIMIT) + "-char field spec.")] else []) +
    (if len > CAMT_INSTR_MAX then [TruncFinding("72", false, 0, "DATA_LOSS_RISK_MAX140TEXT", ":72: content (" + NatToString(len) + " chars) exceeds camt Max140Text (" + NatToString(CAMT_INSTR_MAX) + "); mapping to InstrForNxtAgt truncates or requires SplmtryData carry-over.")] else [])
  else []
}

function {:opaque} NotifMappingSpec(fields: seq<TagField>): seq<MappingItem>
{
  var i20 := FindFirstTag(fields, "20");
  var i21 := FindFirstTag(fields, "21");
  var i25 := FindFirstTag(fields, "25");
  var i32 := FindFirstTag(fields, "32A");
  var i52 := FindFirstTag2(fields, "52A", "52D");
  var i72 := FindFirstTag(fields, "72");
  var root := "BkToCstmrDbtCdtNtfctn/Ntfctn";
  (if 0 <= i20 < |fields| then [MappingItem("20", "BkToCstmrDbtCdtNtfctn/GrpHdr/MsgId", fields[i20].value, "direct")] else []) +
  (if 0 <= i21 < |fields| then [MappingItem("21", root + "/Ntry/NtryDtls/TxDtls/Refs/InstrId", fields[i21].value, "direct")] else []) +
  (if 0 <= i25 < |fields| then [MappingItem("25", root + "/Acct/Id/IBAN or Othr", TrimStr(fields[i25].value), "IBAN direct; non-IBAN to Othr/Id")] else []) +
  (if 0 <= i32 < |fields| then [MappingItem("32A", root + "/Ntry/(Amt + ValDt/Dt + CdtDbtInd)", fields[i32].value, "split date/currency/amount; CdtDbtInd from message type (900=DBIT,910=CRDT)")] else []) +
  (if 0 <= i52 < |fields| then [MappingItem(fields[i52].tag, root + "/Ntry/NtryDtls/TxDtls/RltdAgts/InstgAgt", fields[i52].value, "BIC direct")] else []) +
  (if 0 <= i72 < |fields| then [MappingItem("72", root + "/Ntry/NtryDtls/TxDtls/AddtlTxInf", fields[i72].value, "6x35=210 chars vs Max140Text -- data-loss risk direction")] else [])
}

function {:opaque} NotifOutSpec(fields: seq<TagField>, dcAssumed: string): NotificationOut
{
  var i21 := FindFirstTag(fields, "21");
  var i32 := FindFirstTag(fields, "32A");
  var i52 := FindFirstTag2(fields, "52A", "52D");
  var i72 := FindFirstTag(fields, "72");
  NotificationOut(
    if 0 <= i21 < |fields| then SomeStr(TrimStr(fields[i21].value)) else NoneStr,
    if 0 <= i52 < |fields| then SomeStr(TrimStr(fields[i52].value)) else NoneStr,
    if 0 <= i72 < |fields| then SomeStr(fields[i72].value) else NoneStr,
    if 0 <= i32 < |fields| then ParseNotifVal(fields[i32].value, dcAssumed) else NoneNotifVal
  )
}

function TopRejectedSpec(inp: Input, mtType: OptStr): seq<RejectedInput>
{
  var msgText := SafeStr(inp.message_text);
  var trimmed := TrimStr(msgText);
  (if trimmed == "" then [RejectedInput("message_text", "absent or empty", false, "")] else []) +
  (if mtType.NoneStr? then [RejectedInput("mt_type", "could not detect a supported MT9xx type from the {2:...} header and no declared_mt_type override supplied", false, "")] else []) +
  (if trimmed != "" && |ParseFields(msgText)| == 0 then [RejectedInput("message_text", "no :NN: tag-line fields found", false, "")] else [])
}

method BuildStatement(fields: seq<TagField>, target: string)
  returns (
    root: string,
    accountId: OptStr,
    messageId: OptStr,
    stmt: StatementOut,
    mapping: seq<MappingItem>,
    unmappable: seq<UnmapTag>,
    truncs: seq<TruncFinding>,
    bc: OptBalanceCheck,
    rejected: seq<RejectedInput>
  )
  ensures root == (if target == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt")
  ensures accountId == (var i25 := FindFirstTag(fields, "25"); if 0 <= i25 < |fields| then SomeStr(TrimStr(fields[i25].value)) else NoneStr)
  ensures messageId == (var i20 := FindFirstTag(fields, "20"); if 0 <= i20 < |fields| then SomeStr(TrimStr(fields[i20].value)) else NoneStr)
  ensures stmt == StmtOutSpec(fields, target)
  ensures mapping == StmtMappingSpec(fields, target)
  ensures unmappable == ScanStmtFields(fields, root + "/Ntry", |fields|).1
  ensures truncs == ScanStmtFields(fields, root + "/Ntry", |fields|).2
  ensures rejected == StmtRejectedSpec(fields, target)
  ensures bc.SomeBC? <==> (stmt.opening.SomeBal? && stmt.closing.SomeBal?)
  ensures bc.SomeBC? ==> bc.v.opening_signed_cents == stmt.opening.v.signed_cents
  ensures bc.SomeBC? ==> bc.v.sum_entries_signed_cents == SumEntrySignedCents(stmt.entries)
  ensures bc.SomeBC? ==> bc.v.expected_closing_signed_cents == bc.v.opening_signed_cents + bc.v.sum_entries_signed_cents
  ensures bc.SomeBC? ==> bc.v.actual_closing_signed_cents == stmt.closing.v.signed_cents
  ensures bc.SomeBC? ==> bc.v.currency_consistent == (stmt.opening.v.currency == stmt.closing.v.currency)
  ensures bc.SomeBC? ==> bc.v.pass == (bc.v.currency_consistent && bc.v.expected_closing_signed_cents == bc.v.actual_closing_signed_cents)
  ensures bc.SomeBC? ==> bc.v.discrepancy_cents == (if bc.v.currency_consistent then SomeInt(bc.v.actual_closing_signed_cents - bc.v.expected_closing_signed_cents) else NoneInt)
{
  reveal SumEntrySignedCents();
  reveal ScanStmtFields();
  LemmaFindFirstTagBounds(fields, "20");
  LemmaFindFirstTagBounds(fields, "25");
  LemmaFindFirstTagBounds(fields, "28C");
  LemmaFindFirstTag2Bounds(fields, "60F", "60M");
  LemmaFindFirstTag2Bounds(fields, "62F", "62M");

  rejected := [];
  var i20 := FindFirstTag(fields, "20");
  var i25 := FindFirstTag(fields, "25");
  var i28 := FindFirstTag(fields, "28C");
  var iOpen := FindFirstTag2(fields, "60F", "60M");
  var iClose := FindFirstTag2(fields, "62F", "62M");

  if i20 < 0 { rejected := rejected + [RejectedInput(":20:", "missing Transaction Reference Number", false, "")]; }
  if i25 < 0 { rejected := rejected + [RejectedInput(":25:", "missing Account Identification", false, "")]; }
  if iOpen < 0 { rejected := rejected + [RejectedInput(":60F:/:60M:", "missing opening balance", false, "")]; }
  if iClose < 0 && target != "camt.052" { rejected := rejected + [RejectedInput(":62F:/:62M:", "missing closing balance", false, "")]; }

  var opening := if iOpen >= 0 then ParseBalanceField(fields[iOpen].value) else NoneBal;
  if iOpen >= 0 && opening.NoneBal? {
    rejected := rejected + [RejectedInput(":" + fields[iOpen].tag + ":", "opening balance did not match [D/C]YYMMDD CCY amount format", true, fields[iOpen].value)];
  }
  var closing := if iClose >= 0 then ParseBalanceField(fields[iClose].value) else NoneBal;
  if iClose >= 0 && closing.NoneBal? {
    rejected := rejected + [RejectedInput(":" + fields[iClose].tag + ":", "closing balance did not match [D/C]YYMMDD CCY amount format", true, fields[iClose].value)];
  }

  var stmtNum := NoneStr;
  var seqNum := NoneStr;
  if i28 >= 0 {
    var v28 := fields[i28].value;
    LemmaIndexOfCharBounds(v28, '/', 0);
    var sl := IndexOfChar(v28, '/', 0);
    if sl >= 0 {
      stmtNum := if sl > 0 then SomeStr(v28[..sl]) else NoneStr;
      seqNum := SomeStr(UpToSlash(v28[sl+1..]));
    } else {
      stmtNum := if |v28| > 0 then SomeStr(v28) else NoneStr;
      seqNum := NoneStr;
    }
  }

  root := if target == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt";
  var entryCamtPath := root + "/Ntry";
  var entries: seq<StatementEntry> := [];
  var sumEntries: int := 0;
  unmappable := [];
  truncs := [];

  var i := 0;
  while i < |fields|
    invariant 0 <= i <= |fields|
    invariant sumEntries == SumEntrySignedCents(entries)
    invariant (entries, unmappable, truncs) == ScanStmtFields(fields, entryCamtPath, i)
  {
    if fields[i].tag == "61" {
      var entryIndex: nat := |entries|;
      var parsed := ParseStatementLine(fields[i].value, entryCamtPath);
      if parsed.NoneEntry? {
        unmappable := unmappable + [UnmapTag("61", entryIndex, "statement line did not match the MT :61: composite format", fields[i].value)];
      } else {
        var e := parsed.v;
        if i + 1 < |fields| && fields[i + 1].tag == "86" {
          var narr := fields[i + 1].value;
          e := e.(narrative := SomeStr(narr));
          truncs := truncs + Mt86Findings(narr, entryIndex);
        }
        LemmaSumEntryAppend(entries, e);
        entries := entries + [e];
        sumEntries := sumEntries + e.signed_cents;
      }
    }
    i := i + 1;
  }

  if opening.SomeBal? && closing.SomeBal? {
    var ccyOk := opening.v.currency == closing.v.currency;
    var expClose := opening.v.signed_cents + sumEntries;
    var pass := ccyOk && expClose == closing.v.signed_cents;
    var disc := if ccyOk then SomeInt(closing.v.signed_cents - expClose) else NoneInt;
    bc := SomeBC(BalanceCheck(opening.v.signed_cents, sumEntries, expClose, closing.v.signed_cents, ccyOk, pass, disc));
  } else {
    bc := NoneBC;
  }

  var hdrRoot := if target == "camt.052" then "BkToCstmrAcctRpt/GrpHdr" else "BkToCstmrStmt/GrpHdr";
  var pgntn := if target == "camt.052" then "RptPgntn" else "StmtPgntn";
  mapping := [];
  if i20 >= 0 { mapping := mapping + [MappingItem("20", hdrRoot + "/MsgId", fields[i20].value, "direct")]; }
  if i25 >= 0 { mapping := mapping + [MappingItem("25", root + "/Acct/Id/IBAN or Othr", TrimStr(fields[i25].value), "IBAN direct; non-IBAN to Othr/Id")]; }
  if i28 >= 0 { mapping := mapping + [MappingItem("28C", root + "/" + pgntn + " or LglSeqNb", fields[i28].value, "split statement/sequence number")]; }
  if opening.SomeBal? && iOpen >= 0 { mapping := mapping + [MappingItem(fields[iOpen].tag, root + "/Bal[Tp/CdOrPrtry/Cd=OPBD]", fields[iOpen].value, "balance field parse")]; }
  if closing.SomeBal? && iClose >= 0 { mapping := mapping + [MappingItem(fields[iClose].tag, root + "/Bal[Tp/CdOrPrtry/Cd=CLBD]", fields[iClose].value, "balance field parse")]; }
  if |entries| > 0 { mapping := mapping + [MappingItem("61", root + "/Ntry", NatToString(|entries|) + " statement line(s)", "composite MT61 parse to structured Ntry[]")]; }

  accountId := if i25 >= 0 then SomeStr(TrimStr(fields[i25].value)) else NoneStr;
  messageId := if i20 >= 0 then SomeStr(TrimStr(fields[i20].value)) else NoneStr;
  stmt := StatementOut(stmtNum, seqNum, opening, closing, entries);
  reveal StmtRejectedSpec();
  reveal StmtOutSpec();
  reveal StmtMappingSpec();
}

method BuildNotification(fields: seq<TagField>, dcAssumed: string)
  returns (
    root: string,
    accountId: OptStr,
    messageId: OptStr,
    notif: NotificationOut,
    mapping: seq<MappingItem>,
    truncs: seq<TruncFinding>,
    rejected: seq<RejectedInput>
  )
  ensures root == "BkToCstmrDbtCdtNtfctn/Ntfctn"
  ensures accountId == (var i25 := FindFirstTag(fields, "25"); if 0 <= i25 < |fields| then SomeStr(TrimStr(fields[i25].value)) else NoneStr)
  ensures messageId == (var i20 := FindFirstTag(fields, "20"); if 0 <= i20 < |fields| then SomeStr(TrimStr(fields[i20].value)) else NoneStr)
  ensures notif == NotifOutSpec(fields, dcAssumed)
  ensures mapping == NotifMappingSpec(fields)
  ensures truncs == NotifTruncsSpec(fields)
  ensures rejected == NotifRejectedSpec(fields, dcAssumed)
{
  reveal SumEntrySignedCents();
  reveal ScanStmtFields();
  LemmaFindFirstTagBounds(fields, "20");
  LemmaFindFirstTagBounds(fields, "21");
  LemmaFindFirstTagBounds(fields, "25");
  LemmaFindFirstTagBounds(fields, "32A");
  LemmaFindFirstTag2Bounds(fields, "52A", "52D");
  LemmaFindFirstTagBounds(fields, "72");

  rejected := [];
  var i20 := FindFirstTag(fields, "20");
  var i21 := FindFirstTag(fields, "21");
  var i25 := FindFirstTag(fields, "25");
  var i32 := FindFirstTag(fields, "32A");
  var i52 := FindFirstTag2(fields, "52A", "52D");
  var i72 := FindFirstTag(fields, "72");

  if i20 < 0 { rejected := rejected + [RejectedInput(":20:", "missing Transaction Reference Number", false, "")]; }
  if i25 < 0 { rejected := rejected + [RejectedInput(":25:", "missing Account Identification", false, "")]; }
  if i32 < 0 { rejected := rejected + [RejectedInput(":32A:", "missing value date / currency / amount", false, "")]; }

  var nval := NoneNotifVal;
  if i32 >= 0 {
    var v32 := fields[i32].value;
    if |v32| >= 11 && AllDigits(v32[0..6]) && IsUpper(v32[6]) && IsUpper(v32[7]) && IsUpper(v32[8]) {
      var d := YymmddToIso(v32[0..6]);
      var c := CentsFromMtAmount(v32[9..]);
      if d.SomeStr? && c.SomeInt? {
        nval := SomeNotifVal(NotifValue(d.v, v32[6..9], c.v, dcAssumed));
      }
    }
    if nval.NoneNotifVal? {
      rejected := rejected + [RejectedInput(":32A:", "did not match YYMMDD CCY amount format", true, v32)];
    }
  }

  truncs := [];
  if i72 >= 0 {
    var len: nat := U16Len(fields[i72].value);
    if len > MT72_MT_LIMIT {
      truncs := truncs + [TruncFinding("72", false, 0, "TAG_72_EXCEEDS_MT_LIMIT",
        ":72: is " + NatToString(len) + " chars, exceeding the MT 6x35=" + NatToString(MT72_MT_LIMIT) + "-char field spec.")];
    }
    if len > CAMT_INSTR_MAX {
      truncs := truncs + [TruncFinding("72", false, 0, "DATA_LOSS_RISK_MAX140TEXT",
        ":72: content (" + NatToString(len) + " chars) exceeds camt Max140Text (" + NatToString(CAMT_INSTR_MAX) + "); mapping to InstrForNxtAgt truncates or requires SplmtryData carry-over.")];
    }
  }

  root := "BkToCstmrDbtCdtNtfctn/Ntfctn";
  mapping := [];
  if i20 >= 0 { mapping := mapping + [MappingItem("20", "BkToCstmrDbtCdtNtfctn/GrpHdr/MsgId", fields[i20].value, "direct")]; }
  if i21 >= 0 { mapping := mapping + [MappingItem("21", root + "/Ntry/NtryDtls/TxDtls/Refs/InstrId", fields[i21].value, "direct")]; }
  if i25 >= 0 { mapping := mapping + [MappingItem("25", root + "/Acct/Id/IBAN or Othr", TrimStr(fields[i25].value), "IBAN direct; non-IBAN to Othr/Id")]; }
  if i32 >= 0 { mapping := mapping + [MappingItem("32A", root + "/Ntry/(Amt + ValDt/Dt + CdtDbtInd)", fields[i32].value, "split date/currency/amount; CdtDbtInd from message type (900=DBIT,910=CRDT)")]; }
  if i52 >= 0 { mapping := mapping + [MappingItem(fields[i52].tag, root + "/Ntry/NtryDtls/TxDtls/RltdAgts/InstgAgt", fields[i52].value, "BIC direct")]; }
  if i72 >= 0 { mapping := mapping + [MappingItem("72", root + "/Ntry/NtryDtls/TxDtls/AddtlTxInf", fields[i72].value, "6x35=210 chars vs Max140Text -- data-loss risk direction")]; }

  accountId := if i25 >= 0 then SomeStr(TrimStr(fields[i25].value)) else NoneStr;
  messageId := if i20 >= 0 then SomeStr(TrimStr(fields[i20].value)) else NoneStr;
  notif := NotificationOut(
    if i21 >= 0 then SomeStr(TrimStr(fields[i21].value)) else NoneStr,
    if i52 >= 0 then SomeStr(TrimStr(fields[i52].value)) else NoneStr,
    if i72 >= 0 then SomeStr(fields[i72].value) else NoneStr,
    nval
  );
  reveal NotifRejectedSpec();
  reveal NotifTruncsSpec();
  reveal NotifMappingSpec();
  reveal NotifOutSpec();
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.mt_type == (var msg := SafeStr(inp.message_text); var decl := SafeStr(inp.declared_mt_type); var h := DetectHeaderMtType(msg); if h.SomeStr? && h.v in {"900", "910", "940", "942", "950"} then h else if decl in {"900", "910", "940", "942", "950"} then SomeStr(decl) else NoneStr)
  ensures o.mt_type_conflict == (var msg := SafeStr(inp.message_text); var decl := SafeStr(inp.declared_mt_type); var h := DetectHeaderMtType(msg); h.SomeStr? && decl in {"900", "910", "940", "942", "950"} && h.v != decl)
  ensures o.default_target == (if o.mt_type.SomeStr? then DefaultTargetFor(o.mt_type.v) else NoneStr)
  ensures o.target == (var req := SafeStr(inp.requested_target); if req in {"camt.052", "camt.053", "camt.054"} then SomeStr(req) else o.default_target)
  ensures o.target_overridden == (var req := SafeStr(inp.requested_target); req in {"camt.052", "camt.053", "camt.054"} && o.default_target.SomeStr? && req != o.default_target.v)
  ensures o.camt_message_root == (if o.mt_type.SomeStr? && o.target.SomeStr? then SomeStr(if o.mt_type.v in {"940", "950", "942"} then (if o.target.v == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt") else "BkToCstmrDbtCdtNtfctn/Ntfctn") else NoneStr)
  ensures o.statement == (if o.mt_type.SomeStr? && o.target.SomeStr? && o.mt_type.v in {"940", "950", "942"} then SomeStmt(StmtOutSpec(ParseFields(SafeStr(inp.message_text)), o.target.v)) else NoneStmt)
  ensures o.notification == (if o.mt_type.SomeStr? && o.target.SomeStr? && o.mt_type.v in {"900", "910"} then SomeNotif(NotifOutSpec(ParseFields(SafeStr(inp.message_text)), if o.mt_type.v == "900" then "DBIT" else "CRDT")) else NoneNotif)
  ensures o.mapping == (if o.mt_type.SomeStr? && o.target.SomeStr? then (if o.mt_type.v in {"940", "950", "942"} then StmtMappingSpec(ParseFields(SafeStr(inp.message_text)), o.target.v) else NotifMappingSpec(ParseFields(SafeStr(inp.message_text)))) else [])
  ensures o.truncation_findings == (if o.mt_type.SomeStr? && o.target.SomeStr? then (if o.mt_type.v in {"940", "950", "942"} then ScanStmtFields(ParseFields(SafeStr(inp.message_text)), (if o.target.v == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt") + "/Ntry", |ParseFields(SafeStr(inp.message_text))|).2 else NotifTruncsSpec(ParseFields(SafeStr(inp.message_text)))) else [])
  ensures o.unmappable_tags == (if o.mt_type.SomeStr? && o.target.SomeStr? && o.mt_type.v in {"940", "950", "942"} then ScanStmtFields(ParseFields(SafeStr(inp.message_text)), (if o.target.v == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt") + "/Ntry", |ParseFields(SafeStr(inp.message_text))|).1 else [])
  ensures o.rejected_inputs == TopRejectedSpec(inp, o.mt_type) + (if o.mt_type.SomeStr? && o.target.SomeStr? then (if o.mt_type.v in {"940", "950", "942"} then StmtRejectedSpec(ParseFields(SafeStr(inp.message_text)), o.target.v) else NotifRejectedSpec(ParseFields(SafeStr(inp.message_text)), if o.mt_type.v == "900" then "DBIT" else "CRDT")) else [])
  ensures o.account_id == (if o.mt_type.SomeStr? && o.target.SomeStr? then (var fs := ParseFields(SafeStr(inp.message_text)); var i25 := FindFirstTag(fs, "25"); if 0 <= i25 < |fs| then SomeStr(TrimStr(fs[i25].value)) else NoneStr) else NoneStr)
  ensures o.message_id == (if o.mt_type.SomeStr? && o.target.SomeStr? then (var fs := ParseFields(SafeStr(inp.message_text)); var i20 := FindFirstTag(fs, "20"); if 0 <= i20 < |fs| then SomeStr(TrimStr(fs[i20].value)) else NoneStr) else NoneStr)
  ensures o.data_loss_warnings == (if o.mt_type_conflict then ["DECLARED_MT_TYPE_CONFLICTS_WITH_HEADER: using header-detected type."] else []) + (if o.target_overridden && o.mt_type.SomeStr? && o.default_target.SomeStr? then ["TARGET_OVERRIDDEN_FROM_DEFAULT: requested " + SafeStr(inp.requested_target) + ", default for MT" + o.mt_type.v + " is " + o.default_target.v + "."] else [])
  ensures o.balance_check.SomeBC? <==> (o.statement.SomeStmt? && o.statement.v.opening.SomeBal? && o.statement.v.closing.SomeBal?)
  ensures o.balance_check.SomeBC? ==> o.balance_check.v.opening_signed_cents == o.statement.v.opening.v.signed_cents
  ensures o.balance_check.SomeBC? ==> o.balance_check.v.sum_entries_signed_cents == SumEntrySignedCents(o.statement.v.entries)
  ensures o.balance_check.SomeBC? ==> o.balance_check.v.expected_closing_signed_cents == o.balance_check.v.opening_signed_cents + o.balance_check.v.sum_entries_signed_cents
  ensures o.balance_check.SomeBC? ==> o.balance_check.v.actual_closing_signed_cents == o.statement.v.closing.v.signed_cents
  ensures o.balance_check.SomeBC? ==> o.balance_check.v.currency_consistent == (o.statement.v.opening.v.currency == o.statement.v.closing.v.currency)
  ensures o.balance_check.SomeBC? ==> o.balance_check.v.pass == (o.balance_check.v.currency_consistent && o.balance_check.v.expected_closing_signed_cents == o.balance_check.v.actual_closing_signed_cents)
  ensures o.balance_check.SomeBC? ==> o.balance_check.v.discrepancy_cents == (if o.balance_check.v.currency_consistent then SomeInt(o.balance_check.v.actual_closing_signed_cents - o.balance_check.v.expected_closing_signed_cents) else NoneInt)
  ensures o.verdict == (if !(o.mt_type.SomeStr? && o.target.SomeStr?) || |o.rejected_inputs| > |TopRejectedSpec(inp, o.mt_type)| then "UNMAPPABLE" else if |o.unmappable_tags| > 0 || |o.truncation_findings| > 0 || (o.balance_check.SomeBC? && !o.balance_check.v.pass) || |o.data_loss_warnings| > 0 then "MAPPED_WITH_WARNINGS" else "CLEAN")
  ensures o.disambiguation == DISAMBIGUATION && o.pii_note == PII_NOTE && o.no_swift_endorsement == NO_SWIFT_ENDORSEMENT && o.coexistence_note == COEXISTENCE_NOTE
{
  var msgText := SafeStr(inp.message_text);
  var declMt := SafeStr(inp.declared_mt_type);
  var reqTgt := SafeStr(inp.requested_target);

  var topRej: seq<RejectedInput> := [];
  var trimmed := TrimStr(msgText);
  if trimmed == "" {
    topRej := topRej + [RejectedInput("message_text", "absent or empty", false, "")];
  }

  var headerType := DetectHeaderMtType(msgText);
  var declValid := declMt in {"900", "910", "940", "942", "950"};
  var mtType := if headerType.SomeStr? && headerType.v in {"900", "910", "940", "942", "950"} then headerType
                else if declValid then SomeStr(declMt)
                else NoneStr;
  var mtConflict := headerType.SomeStr? && declValid && headerType.v != declMt;
  if mtType.NoneStr? {
    topRej := topRej + [RejectedInput("mt_type", "could not detect a supported MT9xx type from the {2:...} header and no declared_mt_type override supplied", false, "")];
  }

  var reqValid := reqTgt in {"camt.052", "camt.053", "camt.054"};
  var defTarget := if mtType.SomeStr? then DefaultTargetFor(mtType.v) else NoneStr;
  var target := if reqValid then SomeStr(reqTgt) else defTarget;
  var tgtOverridden := reqValid && defTarget.SomeStr? && reqTgt != defTarget.v;

  var fields := ParseFields(msgText);
  if trimmed != "" && |fields| == 0 {
    topRej := topRej + [RejectedInput("message_text", "no :NN: tag-line fields found", false, "")];
  }

  var supported := mtType.SomeStr? && target.SomeStr?;
  var rootOpt := NoneStr;
  var acctOpt := NoneStr;
  var msgOpt := NoneStr;
  var mapping: seq<MappingItem> := [];
  var stmtOpt := NoneStmt;
  var notifOpt := NoneNotif;
  var truncs: seq<TruncFinding> := [];
  var unmap: seq<UnmapTag> := [];
  var bcOpt := NoneBC;
  var bodyRej: seq<RejectedInput> := [];

  if supported {
    if mtType.v in {"940", "950", "942"} {
      var r, a, m, st, mp, um, tr, bc, br := BuildStatement(fields, target.v);
      rootOpt := SomeStr(r);
      acctOpt := a;
      msgOpt := m;
      mapping := mp;
      stmtOpt := SomeStmt(st);
      unmap := um;
      truncs := tr;
      bcOpt := bc;
      bodyRej := br;
    } else {
      var dc := if mtType.v == "900" then "DBIT" else "CRDT";
      var r, a, m, nf, mp, tr, br := BuildNotification(fields, dc);
      rootOpt := SomeStr(r);
      acctOpt := a;
      msgOpt := m;
      mapping := mp;
      notifOpt := SomeNotif(nf);
      truncs := tr;
      bodyRej := br;
    }
  }

  var warnings: seq<string> := [];
  if mtConflict {
    warnings := warnings + ["DECLARED_MT_TYPE_CONFLICTS_WITH_HEADER: using header-detected type."];
  }
  if tgtOverridden && mtType.SomeStr? && defTarget.SomeStr? {
    warnings := warnings + ["TARGET_OVERRIDDEN_FROM_DEFAULT: requested " + reqTgt + ", default for MT" + mtType.v + " is " + defTarget.v + "."];
  }

  var structuralIncomplete := !supported || |bodyRej| > 0;
  var hasFindings := supported && (|unmap| > 0 || |truncs| > 0 || (bcOpt.SomeBC? && !bcOpt.v.pass) || |warnings| > 0);
  var verdict := if structuralIncomplete then "UNMAPPABLE" else if hasFindings then "MAPPED_WITH_WARNINGS" else "CLEAN";

  o := Output(
    mtType, mtConflict, target, defTarget, tgtOverridden,
    rootOpt, acctOpt, msgOpt,
    mapping, stmtOpt, notifOpt,
    truncs, unmap, warnings, bcOpt,
    verdict, topRej + bodyRej,
    DISAMBIGUATION, PII_NOTE, NO_SWIFT_ENDORSEMENT, COEXISTENCE_NOTE
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  var msg := SafeStr(inp.message_text);
  var decl := SafeStr(inp.declared_mt_type);
  var req := SafeStr(inp.requested_target);
  var h := DetectHeaderMtType(msg);
  assert o.mt_type == (if h.SomeStr? && h.v in {"900", "910", "940", "942", "950"} then h else if decl in {"900", "910", "940", "942", "950"} then SomeStr(decl) else NoneStr);
  assert o.mt_type_conflict == (h.SomeStr? && decl in {"900", "910", "940", "942", "950"} && h.v != decl);
  assert o.default_target == (if o.mt_type.SomeStr? then DefaultTargetFor(o.mt_type.v) else NoneStr);
  assert o.target == (if req in {"camt.052", "camt.053", "camt.054"} then SomeStr(req) else o.default_target);
  assert o.target_overridden == (req in {"camt.052", "camt.053", "camt.054"} && o.default_target.SomeStr? && req != o.default_target.v);
  assert o.camt_message_root == (if o.mt_type.SomeStr? && o.target.SomeStr? then SomeStr(if o.mt_type.v in {"940", "950", "942"} then (if o.target.v == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt") else "BkToCstmrDbtCdtNtfctn/Ntfctn") else NoneStr);
  assert o.statement == (if o.mt_type.SomeStr? && o.target.SomeStr? && o.mt_type.v in {"940", "950", "942"} then SomeStmt(StmtOutSpec(ParseFields(msg), o.target.v)) else NoneStmt);
  assert o.notification == (if o.mt_type.SomeStr? && o.target.SomeStr? && o.mt_type.v in {"900", "910"} then SomeNotif(NotifOutSpec(ParseFields(msg), if o.mt_type.v == "900" then "DBIT" else "CRDT")) else NoneNotif);
  assert o.mapping == (if o.mt_type.SomeStr? && o.target.SomeStr? then (if o.mt_type.v in {"940", "950", "942"} then StmtMappingSpec(ParseFields(msg), o.target.v) else NotifMappingSpec(ParseFields(msg))) else []);
  assert o.truncation_findings == (if o.mt_type.SomeStr? && o.target.SomeStr? then (if o.mt_type.v in {"940", "950", "942"} then ScanStmtFields(ParseFields(msg), (if o.target.v == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt") + "/Ntry", |ParseFields(msg)|).2 else NotifTruncsSpec(ParseFields(msg))) else []);
  assert o.unmappable_tags == (if o.mt_type.SomeStr? && o.target.SomeStr? && o.mt_type.v in {"940", "950", "942"} then ScanStmtFields(ParseFields(msg), (if o.target.v == "camt.052" then "BkToCstmrAcctRpt/Rpt" else "BkToCstmrStmt/Stmt") + "/Ntry", |ParseFields(msg)|).1 else []);
  assert o.rejected_inputs == TopRejectedSpec(inp, o.mt_type) + (if o.mt_type.SomeStr? && o.target.SomeStr? then (if o.mt_type.v in {"940", "950", "942"} then StmtRejectedSpec(ParseFields(msg), o.target.v) else NotifRejectedSpec(ParseFields(msg), if o.mt_type.v == "900" then "DBIT" else "CRDT")) else []);
  assert o.data_loss_warnings == (if o.mt_type_conflict then ["DECLARED_MT_TYPE_CONFLICTS_WITH_HEADER: using header-detected type."] else []) + (if o.target_overridden && o.mt_type.SomeStr? && o.default_target.SomeStr? then ["TARGET_OVERRIDDEN_FROM_DEFAULT: requested " + req + ", default for MT" + o.mt_type.v + " is " + o.default_target.v + "."] else []);
  assert o.balance_check.SomeBC? <==> (o.statement.SomeStmt? && o.statement.v.opening.SomeBal? && o.statement.v.closing.SomeBal?);
  assert o.balance_check.SomeBC? ==> o.balance_check.v.opening_signed_cents == o.statement.v.opening.v.signed_cents;
  assert o.balance_check.SomeBC? ==> o.balance_check.v.sum_entries_signed_cents == SumEntrySignedCents(o.statement.v.entries);
  assert o.balance_check.SomeBC? ==> o.balance_check.v.expected_closing_signed_cents == o.balance_check.v.opening_signed_cents + o.balance_check.v.sum_entries_signed_cents;
  assert o.balance_check.SomeBC? ==> o.balance_check.v.actual_closing_signed_cents == o.statement.v.closing.v.signed_cents;
  assert o.balance_check.SomeBC? ==> o.balance_check.v.currency_consistent == (o.statement.v.opening.v.currency == o.statement.v.closing.v.currency);
  assert o.balance_check.SomeBC? ==> o.balance_check.v.pass == (o.balance_check.v.currency_consistent && o.balance_check.v.expected_closing_signed_cents == o.balance_check.v.actual_closing_signed_cents);
  assert o.balance_check.SomeBC? ==> o.balance_check.v.discrepancy_cents == (if o.balance_check.v.currency_consistent then SomeInt(o.balance_check.v.actual_closing_signed_cents - o.balance_check.v.expected_closing_signed_cents) else NoneInt);
  assert o.verdict == (if !(o.mt_type.SomeStr? && o.target.SomeStr?) || |o.rejected_inputs| > |TopRejectedSpec(inp, o.mt_type)| then "UNMAPPABLE" else if |o.unmappable_tags| > 0 || |o.truncation_findings| > 0 || (o.balance_check.SomeBC? && !o.balance_check.v.pass) || |o.data_loss_warnings| > 0 then "MAPPED_WITH_WARNINGS" else "CLEAN");
  assert o.disambiguation == DISAMBIGUATION && o.pii_note == PII_NOTE && o.no_swift_endorsement == NO_SWIFT_ENDORSEMENT && o.coexistence_note == COEXISTENCE_NOTE;
}

lemma WitnessDefaultTargetAndConstants()
  ensures MT86_MT_LIMIT == 390 && MT72_MT_LIMIT == 210 && CAMT_INSTR_MAX == 140
  ensures DefaultTargetFor("940") == SomeStr("camt.053")
  ensures DefaultTargetFor("950") == SomeStr("camt.053")
  ensures DefaultTargetFor("942") == SomeStr("camt.052")
  ensures DefaultTargetFor("900") == SomeStr("camt.054")
  ensures DefaultTargetFor("910") == SomeStr("camt.054")
  ensures DefaultTargetFor("999") == NoneStr
  ensures SafeStr(RawText("940")) == "940"
  ensures SafeStr(RawMissing) == "" && SafeStr(RawNull) == "" && SafeStr(RawNum) == "" && SafeStr(RawBool) == "" && SafeStr(RawOther) == ""
{}

lemma WitnessCentsAndDate()
  ensures CentsFromMtAmount("12,34") == SomeInt(1234)
  ensures YymmddToIso("260801") == SomeStr("2026-08-01")
{
  assert IndexOfChar("12,34", ',', 0) == 2;
  assert "12,34"[..2] == "12";
  assert "12,34"[3..] == "34";
  assert "34"[..2] == "34";
  assert ParseNat("12") == 12;
  assert ParseNat("34") == 34;
  assert "260801"[0..2] == "26";
  assert "260801"[2..4] == "08";
  assert "260801"[4..6] == "01";
  assert ParseNat("26") == 26;
  assert NatToString(2026) == "2026";
}
