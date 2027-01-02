// PAN display-masking and sensitive-authentication-data retention linter model.

datatype OptStr = NoStr | SomeStr(s: string)
datatype OptRaw = NotStr(raw: string) | IsStr(s: string)
datatype OptBool = NoBool | SomeBool(b: bool)

datatype FieldIn = FieldIn(
  is_obj: bool,
  name: OptStr,
  value_class: OptRaw,
  mask_expression: OptStr,
  digest_target: OptStr,
  digest_keyed: OptBool
)

datatype StoredElemIn = StoredElemIn(
  is_obj: bool,
  name: OptStr,
  sad_class: OptRaw,
  retention: OptRaw,
  storage_location_class: OptRaw,
  encrypted: OptBool
)

datatype Input = Input(
  has_record: bool,
  has_stored_elements: bool,
  fields: seq<FieldIn>,
  alias_template: OptStr,
  search_index_expressions: seq<OptStr>,
  container_path: OptStr,
  record_type: OptStr,
  stored_elements: seq<StoredElemIn>
)

datatype MaskParsed = MaskParsed(
  recognized: bool,
  has_directives: bool,
  prefix: nat,
  suffix: nat,
  full: bool
)

datatype FieldExposureOut = FieldExposureOut(
  field: string,
  prefix_digits: nat,
  suffix_digits: nat,
  verdict: string
)

datatype DisplayAnalysisOut = DisplayAnalysisOut(
  expression: OptStr,
  recognized_directives: nat,
  prefix_digits: nat,
  suffix_digits: nat,
  full: bool,
  analyzable: bool,
  declared: bool
)

datatype RetentionOut = RetentionOut(
  element: string,
  sad_class: string,
  retention: string,
  storage_location_class: string,
  encrypted: bool,
  verdict: string
)

datatype DigestOut = DigestOut(
  field: string,
  digest_target: string,
  keyed: bool,
  verdict: string
)

datatype FindingOut = FindingOut(
  code: string,
  subject: string,
  message: string,
  paragraph: string
)

datatype Output = Output(
  verdict: string,
  refused: bool,
  refusal_reasons: seq<string>,
  display_prefix_ceiling: nat,
  display_suffix_ceiling: nat,
  field_exposure: seq<FieldExposureOut>,
  alias_analysis: DisplayAnalysisOut,
  search_index_analysis: seq<DisplayAnalysisOut>,
  retention_verdicts: seq<RetentionOut>,
  digest_verdicts: seq<DigestOut>,
  findings: seq<FindingOut>,
  manual_review: seq<FindingOut>,
  issues: seq<string>,
  manual_review_required: bool,
  findings_count: nat,
  manual_review_count: nat,
  container_path: OptStr,
  record_type: OptStr
)

const MASK_PREFIX_CEILING: nat := 6
const MASK_SUFFIX_CEILING: nat := 4

predicate IsSpace(c: char) { c == ' ' || c == '\t' || c == '\n' || c == '\r' }
predicate IsDigit(c: char) { '0' <= c <= '9' }
predicate IsWordChar(c: char) { ('0' <= c <= '9') || ('a' <= c <= 'z') || ('A' <= c <= 'Z') || c == '_' }

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsSpace(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function TrimStr(s: string): string { TrimRight(TrimLeft(s)) }

function ToLowerAsciiChar(c: char): char
{
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else c
}

function ToLowerAscii(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else [ToLowerAsciiChar(s[0])] + ToLowerAscii(s[1..])
}

predicate AllDigits(s: string)
{
  |s| > 0 && forall i {:trigger s[i]} :: 0 <= i < |s| ==> IsDigit(s[i])
}

function ParseNat(s: string): nat
  decreases |s|
{
  if |s| == 0 then 0
  else
    var d: nat := if IsDigit(s[|s| - 1]) then (s[|s| - 1] as int) - ('0' as int) else 0;
    ParseNat(s[..|s| - 1]) * 10 + d
}

function NatToStr(n: nat): string
  decreases n
{
  var d := n % 10;
  var ch := match d
    case 0 => "0" case 1 => "1" case 2 => "2" case 3 => "3" case 4 => "4"
    case 5 => "5" case 6 => "6" case 7 => "7" case 8 => "8" case _ => "9";
  if n < 10 then ch else NatToStr(n / 10) + ch
}

function IndexOfChar(s: string, ch: char, i: nat): int
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then -1
  else if s[i] == ch then i
  else IndexOfChar(s, ch, i + 1)
}

function SplitComma(s: string, start: nat): seq<string>
  requires start <= |s|
  decreases |s| - start
{
  var idx := IndexOfChar(s, ',', start);
  if idx < start || idx >= |s| then [s[start..]]
  else [s[start..idx]] + SplitComma(s, idx + 1)
}

predicate ValidValueClass(s: string)
{
  s == "primary_account_number" || s == "card_verification_code" ||
  s == "pin_or_pin_block" || s == "full_track_data" ||
  s == "deterministic_digest" || s == "other"
}

predicate ValidSadClass(s: string)
{
  s == "none" || s == "full_track_data" || s == "card_verification_code" || s == "pin_or_pin_block"
}

predicate ValidRetention(s: string)
{
  s == "before_authorization" || s == "during_authorization_only" || s == "after_authorization"
}

predicate ValidStorageClass(s: string)
{
  s == "persistent" || s == "non_persistent_memory" || s == "ephemeral_process"
}

function SadSubRule(sad: string): string
{
  if sad == "full_track_data" then "3.3.1.1"
  else if sad == "card_verification_code" then "3.3.1.2"
  else if sad == "pin_or_pin_block" then "3.3.1.3"
  else ""
}

function RawStr(x: OptRaw): string
{
  match x
  case NotStr(r) => r
  case IsStr(s) => s
}

function ParseMaskToken(tok: string): MaskParsed
{
  var low := ToLowerAscii(tok);
  var ci := IndexOfChar(low, ':', 0);
  if ci < 0 then
    if low == "plain" then MaskParsed(true, true, 0, 0, true)
    else MaskParsed(false, false, 0, 0, false)
  else if ci >= |low| then
    MaskParsed(false, false, 0, 0, false)
  else
    var name := low[..ci];
    var arg := low[ci + 1..];
    if name == "prefix" then
      if AllDigits(arg) then MaskParsed(true, true, ParseNat(arg), 0, false)
      else MaskParsed(false, false, 0, 0, false)
    else if name == "suffix" then
      if AllDigits(arg) then MaskParsed(true, true, 0, ParseNat(arg), false)
      else MaskParsed(false, false, 0, 0, false)
    else if name == "redact" then
      if arg == "all" || AllDigits(arg) then MaskParsed(true, true, 0, 0, false)
      else MaskParsed(false, false, 0, 0, false)
    else
      MaskParsed(false, false, 0, 0, false)
}

function ParseMaskParts(parts: seq<string>): MaskParsed
{
  if |parts| == 0 then MaskParsed(true, false, 0, 0, false)
  else
    var prev := ParseMaskParts(parts[..|parts| - 1]);
    if !prev.recognized then prev
    else
      var tok := TrimStr(parts[|parts| - 1]);
      if |tok| == 0 then prev
      else
        var t := ParseMaskToken(tok);
        if !t.recognized then MaskParsed(false, false, 0, 0, false)
        else MaskParsed(true, true, prev.prefix + t.prefix, prev.suffix + t.suffix, prev.full || t.full)
}

function {:opaque} ParseMask(expr: OptStr): MaskParsed
{
  var trimmed := if expr.NoStr? then "" else TrimStr(expr.s);
  if |trimmed| == 0 then MaskParsed(true, false, 0, 0, false)
  else if ToLowerAscii(trimmed) == "plain" then MaskParsed(true, true, 0, 0, true)
  else
    var r := ParseMaskParts(SplitComma(trimmed, 0));
    if r.recognized && r.has_directives then r else MaskParsed(false, false, 0, 0, false)
}

function CountDigitsFrom(s: string, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i < |s| && IsDigit(s[i]) then 1 + CountDigitsFrom(s, i + 1) else 0
}

function ScanDisplayFrom(s: string, i: nat): (nat, nat, nat, bool)
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then (0, 0, 0, false)
  else if i + 7 <= |s| && ToLowerAscii(s[i..i + 7]) == "prefix:" && CountDigitsFrom(s, i + 7) > 0 then
    var dLen := CountDigitsFrom(s, i + 7);
    var nextI := if i + 7 + dLen <= |s| then i + 7 + dLen else |s|;
    var tail := ScanDisplayFrom(s, nextI);
    var addP: nat := if s[i..i + 6] == "prefix" then ParseNat(s[i + 7..nextI]) else 0;
    (1 + tail.0, addP + tail.1, tail.2, tail.3)
  else if i + 7 <= |s| && ToLowerAscii(s[i..i + 7]) == "suffix:" && CountDigitsFrom(s, i + 7) > 0 then
    var dLen := CountDigitsFrom(s, i + 7);
    var nextI := if i + 7 + dLen <= |s| then i + 7 + dLen else |s|;
    var tail := ScanDisplayFrom(s, nextI);
    var addS: nat := if s[i..i + 6] == "suffix" then ParseNat(s[i + 7..nextI]) else 0;
    (1 + tail.0, tail.1, addS + tail.2, tail.3)
  else if i + 5 <= |s| && (i == 0 || !IsWordChar(s[i - 1])) && ToLowerAscii(s[i..i + 5]) == "plain" && (i + 5 == |s| || !IsWordChar(s[i + 5])) then
    var tail := ScanDisplayFrom(s, i + 5);
    (1 + tail.0, tail.1, tail.2, true)
  else
    ScanDisplayFrom(s, i + 1)
}

function {:opaque} AnalyzeDisplayExpr(text: string, isDeclared: bool): DisplayAnalysisOut
{
  var (hits, p, sf, full) := ScanDisplayFrom(text, 0);
  DisplayAnalysisOut(SomeStr(text), hits, p, sf, full, hits > 0, isDeclared)
}

function ValidateFieldSpec(f: FieldIn): seq<string>
{
  if !f.is_obj || f.name.NoStr? || |f.name.s| == 0 then ["field without a name"]
  else
    var nm := f.name.s;
    (if !(f.value_class.IsStr? && ValidValueClass(f.value_class.s)) then ["field \"" + nm + "\" has unknown value_class \"" + RawStr(f.value_class) + "\""] else []) +
    (if f.value_class == IsStr("primary_account_number") && !ParseMask(f.mask_expression).recognized then ["field \"" + nm + "\" mask_expression unparseable: \"" + (if f.mask_expression.SomeStr? then f.mask_expression.s else "undefined") + "\""] else []) +
    (if f.value_class == IsStr("deterministic_digest") && (f.digest_target.NoStr? || |f.digest_target.s| == 0) then ["field \"" + nm + "\" deterministic_digest missing digest_target"] else []) +
    (if f.value_class == IsStr("deterministic_digest") && f.digest_keyed.NoBool? then ["field \"" + nm + "\" deterministic_digest missing boolean digest_keyed"] else [])
}

function ValidateFieldsSpec(fs: seq<FieldIn>): seq<string>
{
  if |fs| == 0 then []
  else ValidateFieldsSpec(fs[..|fs| - 1]) + ValidateFieldSpec(fs[|fs| - 1])
}

function ValidateElemSpec(e: StoredElemIn): seq<string>
{
  if !e.is_obj || e.name.NoStr? || |e.name.s| == 0 then ["stored element without a name"]
  else
    var nm := e.name.s;
    (if !(e.sad_class.IsStr? && ValidSadClass(e.sad_class.s)) then ["stored element \"" + nm + "\" has unknown sad_class \"" + RawStr(e.sad_class) + "\""] else []) +
    (if !(e.retention.IsStr? && ValidRetention(e.retention.s)) then ["stored element \"" + nm + "\" has unknown retention \"" + RawStr(e.retention) + "\""] else []) +
    (if !(e.storage_location_class.IsStr? && ValidStorageClass(e.storage_location_class.s)) then ["stored element \"" + nm + "\" has unknown storage_location_class \"" + RawStr(e.storage_location_class) + "\""] else []) +
    (if e.encrypted.NoBool? then ["stored element \"" + nm + "\" missing boolean encrypted"] else [])
}

function ValidateElemsSpec(es: seq<StoredElemIn>): seq<string>
{
  if |es| == 0 then []
  else ValidateElemsSpec(es[..|es| - 1]) + ValidateElemSpec(es[|es| - 1])
}

function {:opaque} ValidateAllSpec(inp: Input): seq<string>
{
  if !inp.has_record || !inp.has_stored_elements then
    (if !inp.has_record then ["record object missing"] else []) +
    (if !inp.has_stored_elements then ["stored_elements array missing"] else [])
  else
    (if |inp.fields| == 0 then ["record.fields empty"] else []) +
    ValidateFieldsSpec(inp.fields) +
    ValidateElemsSpec(inp.stored_elements)
}

function JoinSemicolon(xs: seq<string>): string
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else JoinSemicolon(xs[..|xs| - 1]) + "; " + xs[|xs| - 1]
}

function PrefixRefused(xs: seq<string>): seq<string>
{
  if |xs| == 0 then []
  else PrefixRefused(xs[..|xs| - 1]) + ["input refused: " + xs[|xs| - 1]]
}

function FindingsToIssues(fs: seq<FindingOut>): seq<string>
{
  if |fs| == 0 then []
  else FindingsToIssues(fs[..|fs| - 1]) + [fs[|fs| - 1].code + ": " + fs[|fs| - 1].message]
}

function EmptyAliasOut(): DisplayAnalysisOut
{
  DisplayAnalysisOut(NoStr, 0, 0, 0, false, false, false)
}

function PanVerdict(p: MaskParsed): string
{
  if p.full || (!p.full && p.prefix == 0 && p.suffix == 0 && !p.has_directives) then "full_display"
  else if p.prefix > MASK_PREFIX_CEILING || p.suffix > MASK_SUFFIX_CEILING then "exceeds_ceiling"
  else "within_ceiling"
}

function {:opaque} FieldExposureSpec(fs: seq<FieldIn>): seq<FieldExposureOut>
{
  if |fs| == 0 then []
  else
    var f := fs[|fs| - 1];
    FieldExposureSpec(fs[..|fs| - 1]) +
    (if f.value_class == IsStr("primary_account_number") && f.name.SomeStr? then
       var p := ParseMask(f.mask_expression);
       [FieldExposureOut(f.name.s, p.prefix, p.suffix, PanVerdict(p))]
     else [])
}

function {:opaque} FieldFindingsSpec(fs: seq<FieldIn>): seq<FindingOut>
{
  if |fs| == 0 then []
  else
    var f := fs[|fs| - 1];
    var add :=
      if f.value_class == IsStr("primary_account_number") && f.name.SomeStr? then
        var p := ParseMask(f.mask_expression);
        var v := PanVerdict(p);
        if v == "exceeds_ceiling" then
          [FindingOut("MASK_DISPLAY_EXCEEDS_CEILING", f.name.s,
            "mask reveals prefix=" + NatToStr(p.prefix) + " suffix=" + NatToStr(p.suffix) +
            " digits; the display ceiling is the first " + NatToStr(MASK_PREFIX_CEILING) +
            " (BIN) and last " + NatToStr(MASK_SUFFIX_CEILING) + " digits", "Requirement 3.4.1")]
        else if v == "full_display" then
          [FindingOut("MASK_DISPLAY_FULL_PAN", f.name.s,
            "no recognized mask directive: the field displays the full PAN", "Requirement 3.4.1")]
        else []
      else [];
    FieldFindingsSpec(fs[..|fs| - 1]) + add
}

predicate HasTruncatedPan(exps: seq<FieldExposureOut>)
{
  exists i {:trigger exps[i]} :: 0 <= i < |exps| && exps[i].verdict == "within_ceiling"
}

function FilterNonEmpty(xs: seq<OptStr>): seq<string>
{
  if |xs| == 0 then []
  else FilterNonEmpty(xs[..|xs| - 1]) + (if xs[|xs| - 1].SomeStr? && |xs[|xs| - 1].s| > 0 then [xs[|xs| - 1].s] else [])
}

function {:opaque} SearchAnalysisSpec(xs: seq<string>): seq<DisplayAnalysisOut>
{
  if |xs| == 0 then []
  else SearchAnalysisSpec(xs[..|xs| - 1]) + [AnalyzeDisplayExpr(xs[|xs| - 1], false)]
}

function AliasExceedsFinding(a: DisplayAnalysisOut): seq<FindingOut>
{
  if a.analyzable && (a.prefix_digits > MASK_PREFIX_CEILING || a.suffix_digits > MASK_SUFFIX_CEILING) then
    [FindingOut("ALIAS_DISPLAY_EXCEEDS_CEILING", "alias_template",
      "alias template reveals prefix=" + NatToStr(a.prefix_digits) + " suffix=" + NatToStr(a.suffix_digits) +
      " digits, above the display ceiling", "Requirement 3.4.1")]
  else []
}

function {:opaque} SearchExceedsFindingsSpec(sa: seq<DisplayAnalysisOut>): seq<FindingOut>
{
  if |sa| == 0 then []
  else
    var s := sa[|sa| - 1];
    SearchExceedsFindingsSpec(sa[..|sa| - 1]) +
    (if s.analyzable && (s.prefix_digits > MASK_PREFIX_CEILING || s.suffix_digits > MASK_SUFFIX_CEILING) then
       [FindingOut("SEARCH_INDEX_DISPLAY_EXCEEDS_CEILING", "search_index_expressions",
         "search index expression reveals prefix=" + NatToStr(s.prefix_digits) + " suffix=" + NatToStr(s.suffix_digits) +
         " digits, above the display ceiling", "Requirement 3.4.1")]
     else [])
}

function {:opaque} SearchFullFindingsSpec(sa: seq<DisplayAnalysisOut>): seq<FindingOut>
{
  if |sa| == 0 then []
  else
    var s := sa[|sa| - 1];
    SearchFullFindingsSpec(sa[..|sa| - 1]) +
    (if s.full then
       [FindingOut("MASK_DISPLAY_FULL_PAN", "search_index_expressions",
         "the expression declares plain display: it shows the full PAN", "Requirement 3.4.1")]
     else [])
}

predicate AnyUnanalyzed(sa: seq<DisplayAnalysisOut>)
{
  exists i {:trigger sa[i]} :: 0 <= i < |sa| && !sa[i].analyzable
}

function {:opaque} RetentionVerdictsSpec(es: seq<StoredElemIn>): seq<RetentionOut>
{
  if |es| == 0 then []
  else
    var e := es[|es| - 1];
    var add :=
      if e.name.SomeStr? && e.sad_class.IsStr? && e.retention.IsStr? && e.storage_location_class.IsStr? && e.encrypted.SomeBool? then
        var v := if e.sad_class.s == "none" then "no_sad_element"
                 else if e.retention.s == "after_authorization" && e.storage_location_class.s == "persistent" then "sad_stored_after_authorization"
                 else if e.retention.s == "after_authorization" then "manual_review_required"
                 else "not_after_authorization";
        [RetentionOut(e.name.s, e.sad_class.s, e.retention.s, e.storage_location_class.s, e.encrypted.b, v)]
      else [];
    RetentionVerdictsSpec(es[..|es| - 1]) + add
}

function {:opaque} RetentionFindingsSpec(es: seq<StoredElemIn>): seq<FindingOut>
{
  if |es| == 0 then []
  else
    var e := es[|es| - 1];
    var add :=
      if e.name.SomeStr? && e.sad_class.IsStr? && e.retention.IsStr? && e.storage_location_class.IsStr? && e.encrypted.SomeBool? &&
         e.sad_class.s != "none" && e.retention.s == "after_authorization" && e.storage_location_class.s == "persistent" then
        var sub := SadSubRule(e.sad_class.s);
        var para := if |sub| > 0 then "Requirement 3.3.1 / " + sub else "Requirement 3.3.1";
        [FindingOut("SAD_STORED_AFTER_AUTHORIZATION", e.name.s,
          "stores " + e.sad_class.s + " after authorization in persistent storage" +
          (if e.encrypted.b then " (stored encrypted, which the rule does not except)" else ""), para)]
      else [];
    RetentionFindingsSpec(es[..|es| - 1]) + add
}

function {:opaque} RetentionManualSpec(es: seq<StoredElemIn>): seq<FindingOut>
{
  if |es| == 0 then []
  else
    var e := es[|es| - 1];
    var add :=
      if e.name.SomeStr? && e.sad_class.IsStr? && e.retention.IsStr? && e.storage_location_class.IsStr? && e.encrypted.SomeBool? &&
         e.sad_class.s != "none" && e.retention.s == "after_authorization" && e.storage_location_class.s != "persistent" then
        [FindingOut("SAD_NONPERSISTENT_MANUAL_REVIEW", e.name.s,
          "holds " + e.sad_class.s + " after authorization in " + e.storage_location_class.s +
          "; the carve-out conditions (business need, non-persistent state controls, prompt removal) are caller-owned facts this check cannot verify",
          "Requirement 3.3.1 (non-persistent memory guidance)")]
      else [];
    RetentionManualSpec(es[..|es| - 1]) + add
}

function {:opaque} DigestVerdictsSpec(fs: seq<FieldIn>): seq<DigestOut>
{
  if |fs| == 0 then []
  else
    var f := fs[|fs| - 1];
    var add :=
      if f.value_class == IsStr("deterministic_digest") && f.name.SomeStr? && f.digest_target.SomeStr? && f.digest_keyed.SomeBool? then
        var v := if f.digest_target.s != "entire_pan" then "digest_target_not_entire_pan"
                 else if !f.digest_keyed.b then "digest_unkeyed"
                 else "entire_pan_keyed";
        [DigestOut(f.name.s, f.digest_target.s, f.digest_keyed.b, v)]
      else [];
    DigestVerdictsSpec(fs[..|fs| - 1]) + add
}

function {:opaque} DigestFindingsSpec(fs: seq<FieldIn>): seq<FindingOut>
{
  if |fs| == 0 then []
  else
    var f := fs[|fs| - 1];
    var add :=
      if f.value_class == IsStr("deterministic_digest") && f.name.SomeStr? && f.digest_target.SomeStr? && f.digest_keyed.SomeBool? then
        if f.digest_target.s != "entire_pan" then
          [FindingOut("DIGEST_TARGET_NOT_ENTIRE_PAN", f.name.s,
            "digest target \"" + f.digest_target.s + "\" is a PAN fragment or a low-entropy value; a hash used to render PAN unreadable must be of the entire PAN, and a short keyspace is recoverable by brute force",
            "Requirement 3.5.1 (one-way hashes of the entire PAN; truncation bullet)")]
        else if !f.digest_keyed.b then
          [FindingOut("DIGEST_UNKEYED_ENTIRE_PAN", f.name.s,
            "unkeyed hash of the entire PAN; hashes used to render PAN unreadable must be keyed cryptographic hashes",
            "Requirement 3.5.1.1")]
        else []
      else [];
    DigestFindingsSpec(fs[..|fs| - 1]) + add
}

predicate HasDigestOverFullPan(fs: seq<FieldIn>)
{
  exists i {:trigger fs[i]} :: 0 <= i < |fs| && fs[i].value_class == IsStr("deterministic_digest") && fs[i].name.SomeStr? && fs[i].digest_target == SomeStr("entire_pan") && fs[i].digest_keyed.SomeBool?
}

method RunValidate(inp: Input) returns (reasons: seq<string>)
  ensures reasons == ValidateAllSpec(inp)
{
  reveal ValidateAllSpec();
  reasons := [];
  if !inp.has_record || !inp.has_stored_elements {
    if !inp.has_record { reasons := reasons + ["record object missing"]; }
    if !inp.has_stored_elements { reasons := reasons + ["stored_elements array missing"]; }
    return;
  }
  if |inp.fields| == 0 {
    reasons := reasons + ["record.fields empty"];
  }
  var rFields: seq<string> := [];
  var i := 0;
  while i < |inp.fields|
    invariant 0 <= i <= |inp.fields|
    invariant rFields == ValidateFieldsSpec(inp.fields[..i])
  {
    assert inp.fields[..i + 1][..i] == inp.fields[..i];
    rFields := rFields + ValidateFieldSpec(inp.fields[i]);
    i := i + 1;
  }
  assert inp.fields[..|inp.fields|] == inp.fields;

  var rElems: seq<string> := [];
  var j := 0;
  while j < |inp.stored_elements|
    invariant 0 <= j <= |inp.stored_elements|
    invariant rElems == ValidateElemsSpec(inp.stored_elements[..j])
  {
    assert inp.stored_elements[..j + 1][..j] == inp.stored_elements[..j];
    rElems := rElems + ValidateElemSpec(inp.stored_elements[j]);
    j := j + 1;
  }
  assert inp.stored_elements[..|inp.stored_elements|] == inp.stored_elements;
  reasons := reasons + rFields + rElems;
}

method EvalPackAFields(fs: seq<FieldIn>) returns (exps: seq<FieldExposureOut>, finds: seq<FindingOut>, truncDisplayed: bool)
  ensures exps == FieldExposureSpec(fs)
  ensures finds == FieldFindingsSpec(fs)
  ensures truncDisplayed == HasTruncatedPan(exps)
{
  reveal FieldExposureSpec();
  reveal FieldFindingsSpec();
  exps := [];
  finds := [];
  truncDisplayed := false;
  var i := 0;
  while i < |fs|
    invariant 0 <= i <= |fs|
    invariant exps == FieldExposureSpec(fs[..i])
    invariant finds == FieldFindingsSpec(fs[..i])
    invariant truncDisplayed == HasTruncatedPan(exps)
  {
    assert fs[..i + 1][..i] == fs[..i];
    var f := fs[i];
    if f.value_class == IsStr("primary_account_number") && f.name.SomeStr? {
      var parsed := ParseMask(f.mask_expression);
      var fVerd := PanVerdict(parsed);
      if fVerd == "exceeds_ceiling" {
        finds := finds + [FindingOut("MASK_DISPLAY_EXCEEDS_CEILING", f.name.s,
          "mask reveals prefix=" + NatToStr(parsed.prefix) + " suffix=" + NatToStr(parsed.suffix) +
          " digits; the display ceiling is the first " + NatToStr(MASK_PREFIX_CEILING) +
          " (BIN) and last " + NatToStr(MASK_SUFFIX_CEILING) + " digits", "Requirement 3.4.1")];
      }
      if fVerd == "full_display" {
        finds := finds + [FindingOut("MASK_DISPLAY_FULL_PAN", f.name.s,
          "no recognized mask directive: the field displays the full PAN", "Requirement 3.4.1")];
      }
      var nextExps := exps + [FieldExposureOut(f.name.s, parsed.prefix, parsed.suffix, fVerd)];
      assert nextExps[..|exps|] == exps;
      assert nextExps[|exps|].verdict == fVerd;
      if fVerd == "within_ceiling" {
        truncDisplayed := true;
      } else if truncDisplayed {
        var idx :| 0 <= idx < |exps| && exps[idx].verdict == "within_ceiling";
        assert nextExps[idx].verdict == "within_ceiling";
      }
      exps := nextExps;
    }
    i := i + 1;
  }
  assert fs[..|fs|] == fs;
}

method EvalPackASearch(rawSearch: seq<OptStr>) returns (sa: seq<DisplayAnalysisOut>, excFinds: seq<FindingOut>, fullFinds: seq<FindingOut>, anyUnan: bool)
  ensures sa == SearchAnalysisSpec(FilterNonEmpty(rawSearch))
  ensures excFinds == SearchExceedsFindingsSpec(sa)
  ensures fullFinds == SearchFullFindingsSpec(sa)
  ensures anyUnan == AnyUnanalyzed(sa)
{
  reveal SearchAnalysisSpec();
  reveal SearchExceedsFindingsSpec();
  reveal SearchFullFindingsSpec();
  var filtered: seq<string> := [];
  var fi := 0;
  while fi < |rawSearch|
    invariant 0 <= fi <= |rawSearch|
    invariant filtered == FilterNonEmpty(rawSearch[..fi])
  {
    assert rawSearch[..fi + 1][..fi] == rawSearch[..fi];
    if rawSearch[fi].SomeStr? && |rawSearch[fi].s| > 0 {
      filtered := filtered + [rawSearch[fi].s];
    }
    fi := fi + 1;
  }
  assert rawSearch[..|rawSearch|] == rawSearch;

  sa := [];
  excFinds := [];
  fullFinds := [];
  anyUnan := false;
  var si := 0;
  while si < |filtered|
    invariant 0 <= si <= |filtered|
    invariant sa == SearchAnalysisSpec(filtered[..si])
    invariant excFinds == SearchExceedsFindingsSpec(sa)
    invariant fullFinds == SearchFullFindingsSpec(sa)
    invariant anyUnan == AnyUnanalyzed(sa)
  {
    assert filtered[..si + 1][..si] == filtered[..si];
    var item := AnalyzeDisplayExpr(filtered[si], false);
    var nextSa := sa + [item];
    assert nextSa[..|sa|] == sa;
    sa := nextSa;
    if item.analyzable && (item.prefix_digits > MASK_PREFIX_CEILING || item.suffix_digits > MASK_SUFFIX_CEILING) {
      excFinds := excFinds + [FindingOut("SEARCH_INDEX_DISPLAY_EXCEEDS_CEILING", "search_index_expressions",
        "search index expression reveals prefix=" + NatToStr(item.prefix_digits) + " suffix=" + NatToStr(item.suffix_digits) +
        " digits, above the display ceiling", "Requirement 3.4.1")];
    }
    if item.full {
      fullFinds := fullFinds + [FindingOut("MASK_DISPLAY_FULL_PAN", "search_index_expressions",
        "the expression declares plain display: it shows the full PAN", "Requirement 3.4.1")];
    }
    if !item.analyzable { anyUnan := true; }
    si := si + 1;
  }
  assert filtered[..|filtered|] == filtered;
}

method EvalPackB(es: seq<StoredElemIn>) returns (rVerds: seq<RetentionOut>, rFinds: seq<FindingOut>, rMan: seq<FindingOut>)
  ensures rVerds == RetentionVerdictsSpec(es)
  ensures rFinds == RetentionFindingsSpec(es)
  ensures rMan == RetentionManualSpec(es)
{
  reveal RetentionVerdictsSpec();
  reveal RetentionFindingsSpec();
  reveal RetentionManualSpec();
  rVerds := [];
  rFinds := [];
  rMan := [];
  var ei := 0;
  while ei < |es|
    invariant 0 <= ei <= |es|
    invariant rVerds == RetentionVerdictsSpec(es[..ei])
    invariant rFinds == RetentionFindingsSpec(es[..ei])
    invariant rMan == RetentionManualSpec(es[..ei])
  {
    assert es[..ei + 1][..ei] == es[..ei];
    var e := es[ei];
    if e.name.SomeStr? && e.sad_class.IsStr? && e.retention.IsStr? && e.storage_location_class.IsStr? && e.encrypted.SomeBool? {
      var sad := e.sad_class.s;
      var ret := e.retention.s;
      var stg := e.storage_location_class.s;
      var enc := e.encrypted.b;
      if sad == "none" {
        rVerds := rVerds + [RetentionOut(e.name.s, sad, ret, stg, enc, "no_sad_element")];
      } else if ret == "after_authorization" && stg == "persistent" {
        var sub := SadSubRule(sad);
        var para := if |sub| > 0 then "Requirement 3.3.1 / " + sub else "Requirement 3.3.1";
        rFinds := rFinds + [FindingOut("SAD_STORED_AFTER_AUTHORIZATION", e.name.s,
          "stores " + sad + " after authorization in persistent storage" +
          (if enc then " (stored encrypted, which the rule does not except)" else ""), para)];
        rVerds := rVerds + [RetentionOut(e.name.s, sad, ret, stg, enc, "sad_stored_after_authorization")];
      } else if ret == "after_authorization" {
        rMan := rMan + [FindingOut("SAD_NONPERSISTENT_MANUAL_REVIEW", e.name.s,
          "holds " + sad + " after authorization in " + stg +
          "; the carve-out conditions (business need, non-persistent state controls, prompt removal) are caller-owned facts this check cannot verify",
          "Requirement 3.3.1 (non-persistent memory guidance)")];
        rVerds := rVerds + [RetentionOut(e.name.s, sad, ret, stg, enc, "manual_review_required")];
      } else {
        rVerds := rVerds + [RetentionOut(e.name.s, sad, ret, stg, enc, "not_after_authorization")];
      }
    }
    ei := ei + 1;
  }
  assert es[..|es|] == es;
}

method EvalPackC(fs: seq<FieldIn>) returns (dVerds: seq<DigestOut>, dFinds: seq<FindingOut>, digestFull: bool)
  ensures dVerds == DigestVerdictsSpec(fs)
  ensures dFinds == DigestFindingsSpec(fs)
  ensures digestFull == HasDigestOverFullPan(fs)
{
  reveal DigestVerdictsSpec();
  reveal DigestFindingsSpec();
  dVerds := [];
  dFinds := [];
  digestFull := false;
  var di := 0;
  while di < |fs|
    invariant 0 <= di <= |fs|
    invariant dVerds == DigestVerdictsSpec(fs[..di])
    invariant dFinds == DigestFindingsSpec(fs[..di])
    invariant digestFull == HasDigestOverFullPan(fs[..di])
  {
    assert fs[..di + 1][..di] == fs[..di];
    var f := fs[di];
    if f.value_class == IsStr("deterministic_digest") && f.name.SomeStr? && f.digest_target.SomeStr? && f.digest_keyed.SomeBool? {
      var tgt := f.digest_target.s;
      var keyed := f.digest_keyed.b;
      var dVerd := "entire_pan_keyed";
      if tgt != "entire_pan" {
        dVerd := "digest_target_not_entire_pan";
        dFinds := dFinds + [FindingOut("DIGEST_TARGET_NOT_ENTIRE_PAN", f.name.s,
          "digest target \"" + tgt + "\" is a PAN fragment or a low-entropy value; a hash used to render PAN unreadable must be of the entire PAN, and a short keyspace is recoverable by brute force",
          "Requirement 3.5.1 (one-way hashes of the entire PAN; truncation bullet)")];
      } else if !keyed {
        dVerd := "digest_unkeyed";
        digestFull := true;
        dFinds := dFinds + [FindingOut("DIGEST_UNKEYED_ENTIRE_PAN", f.name.s,
          "unkeyed hash of the entire PAN; hashes used to render PAN unreadable must be keyed cryptographic hashes",
          "Requirement 3.5.1.1")];
      } else {
        digestFull := true;
      }
      dVerds := dVerds + [DigestOut(f.name.s, tgt, keyed, dVerd)];
    }
    di := di + 1;
  }
  assert fs[..|fs|] == fs;
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.display_prefix_ceiling == MASK_PREFIX_CEILING && o.display_suffix_ceiling == MASK_SUFFIX_CEILING
  ensures o.refused == (|ValidateAllSpec(inp)| > 0)
  ensures o.refused ==> (o.verdict == "input_refused" && o.refusal_reasons == ValidateAllSpec(inp) && o.findings == [] && o.manual_review == [] && !o.manual_review_required && o.findings_count == 0 && o.manual_review_count == 0)
  ensures o.refused ==> (o.issues == (if !inp.has_record || !inp.has_stored_elements then ["input refused: " + JoinSemicolon(o.refusal_reasons)] else PrefixRefused(o.refusal_reasons)))
  ensures !o.refused ==> (o.refusal_reasons == [] && o.field_exposure == FieldExposureSpec(inp.fields))
  ensures !o.refused ==> (o.alias_analysis == (if inp.alias_template.SomeStr? && |inp.alias_template.s| > 0 then AnalyzeDisplayExpr(inp.alias_template.s, true) else EmptyAliasOut()))
  ensures !o.refused ==> (o.search_index_analysis == SearchAnalysisSpec(FilterNonEmpty(inp.search_index_expressions)))
  ensures !o.refused ==> (o.retention_verdicts == RetentionVerdictsSpec(inp.stored_elements))
  ensures !o.refused ==> (o.digest_verdicts == DigestVerdictsSpec(inp.fields))
  ensures !o.refused ==> (o.findings == FieldFindingsSpec(inp.fields) + AliasExceedsFinding(o.alias_analysis) + SearchExceedsFindingsSpec(o.search_index_analysis) + (if o.alias_analysis.full then [FindingOut("MASK_DISPLAY_FULL_PAN", "alias_template", "the expression declares plain display: it shows the full PAN", "Requirement 3.4.1")] else []) + SearchFullFindingsSpec(o.search_index_analysis) + RetentionFindingsSpec(inp.stored_elements) + DigestFindingsSpec(inp.fields))
  ensures !o.refused ==> (o.manual_review == RetentionManualSpec(inp.stored_elements) + (if HasDigestOverFullPan(inp.fields) && HasTruncatedPan(o.field_exposure) then [FindingOut("DIGEST_TRUNCATION_CORRELATION_REVIEW", "record", "a keyed digest of the entire PAN and a truncated PAN display coexist in one record; whether additional controls prevent correlation is a caller-owned fact this check cannot verify", "Requirement 3.5.1.c")] else []) + (if ((inp.alias_template.SomeStr? && |inp.alias_template.s| > 0 && !o.alias_analysis.analyzable) || AnyUnanalyzed(o.search_index_analysis)) then [FindingOut("DISPLAY_EXPRESSION_NOT_ANALYZED", "alias_template/search_index_expressions", "an alias template or search index expression carries no recognizable display directive, so its revealed digit count is unknown", "Requirement 3.4.1")] else []))
  ensures !o.refused ==> (o.issues == FindingsToIssues(o.findings) + FindingsToIssues(o.manual_review))
  ensures !o.refused ==> (o.findings_count == |o.findings| && o.manual_review_count == |o.manual_review| && o.manual_review_required == (|o.manual_review| > 0))
  ensures !o.refused ==> (o.verdict == (if o.findings_count > 0 then "findings_present" else if o.manual_review_count > 0 then "manual_review_required" else "no_findings"))
  ensures !o.refused ==> (o.container_path == inp.container_path && o.record_type == inp.record_type)
{
  var reasons := RunValidate(inp);
  if |reasons| > 0 {
    var refIssues := if !inp.has_record || !inp.has_stored_elements then ["input refused: " + JoinSemicolon(reasons)] else PrefixRefused(reasons);
    o := Output(
      "input_refused", true, reasons,
      MASK_PREFIX_CEILING, MASK_SUFFIX_CEILING,
      [], EmptyAliasOut(), [], [], [],
      [], [], refIssues, false, 0, 0, NoStr, NoStr
    );
    return;
  }

  var fieldExposure, fieldFinds, truncatedPanDisplayed := EvalPackAFields(inp.fields);
  var hasAlias := inp.alias_template.SomeStr? && |inp.alias_template.s| > 0;
  var aliasAnalysis := if hasAlias then AnalyzeDisplayExpr(inp.alias_template.s, true) else EmptyAliasOut();
  var aliasExcFinds := AliasExceedsFinding(aliasAnalysis);
  var searchAnalysis, searchExcFinds, searchFullFinds, anySearchUnanalyzed := EvalPackASearch(inp.search_index_expressions);
  var aliasFullFinds := if aliasAnalysis.full then [FindingOut("MASK_DISPLAY_FULL_PAN", "alias_template", "the expression declares plain display: it shows the full PAN", "Requirement 3.4.1")] else [];
  var aliasUnanalyzed := (hasAlias && !aliasAnalysis.analyzable) || anySearchUnanalyzed;

  var retentionVerdicts, retFinds, retMan := EvalPackB(inp.stored_elements);
  var digestVerdicts, digFinds, digestOverFullPan := EvalPackC(inp.fields);

  var findings := fieldFinds + aliasExcFinds + searchExcFinds + aliasFullFinds + searchFullFinds + retFinds + digFinds;
  var corrMan := if digestOverFullPan && truncatedPanDisplayed then [FindingOut("DIGEST_TRUNCATION_CORRELATION_REVIEW", "record", "a keyed digest of the entire PAN and a truncated PAN display coexist in one record; whether additional controls prevent correlation is a caller-owned fact this check cannot verify", "Requirement 3.5.1.c")] else [];
  var unanMan := if aliasUnanalyzed then [FindingOut("DISPLAY_EXPRESSION_NOT_ANALYZED", "alias_template/search_index_expressions", "an alias template or search index expression carries no recognizable display directive, so its revealed digit count is unknown", "Requirement 3.4.1")] else [];
  var manualReview := retMan + corrMan + unanMan;
  var issues := FindingsToIssues(findings) + FindingsToIssues(manualReview);
  var verdict := if |findings| > 0 then "findings_present" else if |manualReview| > 0 then "manual_review_required" else "no_findings";

  o := Output(
    verdict, false, [],
    MASK_PREFIX_CEILING, MASK_SUFFIX_CEILING,
    fieldExposure, aliasAnalysis, searchAnalysis,
    retentionVerdicts, digestVerdicts,
    findings, manualReview, issues,
    |manualReview| > 0, |findings|, |manualReview|,
    inp.container_path, inp.record_type
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.display_prefix_ceiling == MASK_PREFIX_CEILING && o.display_suffix_ceiling == MASK_SUFFIX_CEILING;
  assert o.refused == (|ValidateAllSpec(inp)| > 0);
  if o.refused {
    assert o.verdict == "input_refused" && o.refusal_reasons == ValidateAllSpec(inp);
  } else {
    assert o.field_exposure == FieldExposureSpec(inp.fields);
    assert o.retention_verdicts == RetentionVerdictsSpec(inp.stored_elements);
    assert o.digest_verdicts == DigestVerdictsSpec(inp.fields);
    assert o.issues == FindingsToIssues(o.findings) + FindingsToIssues(o.manual_review);
    assert o.verdict == (if o.findings_count > 0 then "findings_present" else if o.manual_review_count > 0 then "manual_review_required" else "no_findings");
  }
}

lemma WitnessConstantsAndVocab()
  ensures MASK_PREFIX_CEILING == 6 && MASK_SUFFIX_CEILING == 4
  ensures ValidValueClass("primary_account_number") && ValidValueClass("deterministic_digest") && !ValidValueClass("unknown")
  ensures ValidSadClass("none") && ValidSadClass("full_track_data") && ValidSadClass("card_verification_code") && ValidSadClass("pin_or_pin_block") && !ValidSadClass("x")
  ensures ValidRetention("before_authorization") && ValidRetention("during_authorization_only") && ValidRetention("after_authorization") && !ValidRetention("x")
  ensures ValidStorageClass("persistent") && ValidStorageClass("non_persistent_memory") && ValidStorageClass("ephemeral_process") && !ValidStorageClass("x")
  ensures SadSubRule("full_track_data") == "3.3.1.1" && SadSubRule("card_verification_code") == "3.3.1.2" && SadSubRule("pin_or_pin_block") == "3.3.1.3"
{}

lemma LemmaToLowerIdentity(s: string)
  requires forall i {:trigger s[i]} :: 0 <= i < |s| ==> !('A' <= s[i] <= 'Z')
  ensures ToLowerAscii(s) == s
{
  if |s| > 0 { LemmaToLowerIdentity(s[1..]); }
}

lemma WitnessMaskParser()
  ensures ParseMask(NoStr).recognized && !ParseMask(NoStr).has_directives
  ensures ParseMask(SomeStr("")).recognized && !ParseMask(SomeStr("")).has_directives
  ensures ParseMask(SomeStr("plain")).recognized && ParseMask(SomeStr("plain")).full
  ensures !ParseMask(SomeStr("123")).recognized
  ensures !ParseMaskToken("bad").recognized
  ensures ParseNat("6") == 6 && ParseNat("4") == 4 && ParseNat("12") == 12
  ensures JoinSemicolon(["a", "b"]) == "a; b"
{
  reveal ParseMask();
  LemmaToLowerIdentity("plain");
  LemmaToLowerIdentity("123");
  LemmaToLowerIdentity("bad");
  assert "a" + "; " + "b" == "a; b";
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.display_prefix_ceiling == MASK_PREFIX_CEILING && o.display_suffix_ceiling == MASK_SUFFIX_CEILING;
  assert o.refused == (|ValidateAllSpec(inp)| > 0);
  assert o.refused ==> (o.verdict == "input_refused" && o.refusal_reasons == ValidateAllSpec(inp) && o.findings == [] && o.manual_review == [] && !o.manual_review_required && o.findings_count == 0 && o.manual_review_count == 0);
  assert o.refused ==> (o.issues == (if !inp.has_record || !inp.has_stored_elements then ["input refused: " + JoinSemicolon(o.refusal_reasons)] else PrefixRefused(o.refusal_reasons)));
  assert !o.refused ==> (o.refusal_reasons == [] && o.field_exposure == FieldExposureSpec(inp.fields));
  assert !o.refused ==> (o.alias_analysis == (if inp.alias_template.SomeStr? && |inp.alias_template.s| > 0 then AnalyzeDisplayExpr(inp.alias_template.s, true) else EmptyAliasOut()));
  assert !o.refused ==> (o.search_index_analysis == SearchAnalysisSpec(FilterNonEmpty(inp.search_index_expressions)));
  assert !o.refused ==> (o.retention_verdicts == RetentionVerdictsSpec(inp.stored_elements));
  assert !o.refused ==> (o.digest_verdicts == DigestVerdictsSpec(inp.fields));
  assert !o.refused ==> (o.findings == FieldFindingsSpec(inp.fields) + AliasExceedsFinding(o.alias_analysis) + SearchExceedsFindingsSpec(o.search_index_analysis) + (if o.alias_analysis.full then [FindingOut("MASK_DISPLAY_FULL_PAN", "alias_template", "the expression declares plain display: it shows the full PAN", "Requirement 3.4.1")] else []) + SearchFullFindingsSpec(o.search_index_analysis) + RetentionFindingsSpec(inp.stored_elements) + DigestFindingsSpec(inp.fields));
  assert !o.refused ==> (o.manual_review == RetentionManualSpec(inp.stored_elements) + (if HasDigestOverFullPan(inp.fields) && HasTruncatedPan(o.field_exposure) then [FindingOut("DIGEST_TRUNCATION_CORRELATION_REVIEW", "record", "a keyed digest of the entire PAN and a truncated PAN display coexist in one record; whether additional controls prevent correlation is a caller-owned fact this check cannot verify", "Requirement 3.5.1.c")] else []) + (if ((inp.alias_template.SomeStr? && |inp.alias_template.s| > 0 && !o.alias_analysis.analyzable) || AnyUnanalyzed(o.search_index_analysis)) then [FindingOut("DISPLAY_EXPRESSION_NOT_ANALYZED", "alias_template/search_index_expressions", "an alias template or search index expression carries no recognizable display directive, so its revealed digit count is unknown", "Requirement 3.4.1")] else []));
  assert !o.refused ==> (o.issues == FindingsToIssues(o.findings) + FindingsToIssues(o.manual_review));
  assert !o.refused ==> (o.findings_count == |o.findings| && o.manual_review_count == |o.manual_review| && o.manual_review_required == (|o.manual_review| > 0));
  assert !o.refused ==> (o.verdict == (if o.findings_count > 0 then "findings_present" else if o.manual_review_count > 0 then "manual_review_required" else "no_findings"));
  assert !o.refused ==> (o.container_path == inp.container_path && o.record_type == inp.record_type);
}
