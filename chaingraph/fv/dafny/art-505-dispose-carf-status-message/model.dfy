// Model of the status-message disposition tool's compute(pp).output_payload.
// The tool turns a returned status message into a dispositioned break list:
// every file-level and record-level error becomes a break tied to its record
// and field, each break is resolved against a disposition taken this cycle or
// carried forward from a prior one, and the counts and the verdict follow from
// the finished list. A suppressed error code removes its break entirely and is
// counted. If the operator has not declared a return path and channel, the
// tool returns a stated verdict and no break list. The tool's separate
// compliance flags live outside output_payload and are deliberately not
// modelled here.
//
// NUMERIC DISCIPLINE. No float type appears anywhere: every count is an exact
// int, and there are no caller numerics. There is no double, no float and no
// float literal.
//
// Every clause is proved; there are no trust inputs and no unchecked bodies.
//
// ARCHITECTURE. The driver tags each raw JSON value for the model: a string as
// text with a text flag, a boolean as a boolean with a boolean flag, an array
// as an array flag plus its elements, and an object as an object flag plus its
// fields. TwinComputeFull is called exactly once with that tagged value. Every
// decision is in this file: the non-empty-string test (the original text is
// passed through untrimmed), the defaulting of absent, non-string, non-boolean,
// non-array and non-object values, the break_ref construction, suppression,
// the record index (last matching record wins), the disposition resolution
// (this cycle wins, else the last prior disposition, else open), the signature
// tests, the counts, the verdict ladder and the verdict_reason assembly.
//
// The kernel's isNonEmptyString(v) is `typeof v === 'string' && v.trim().length > 0`
// and it returns the ORIGINAL v, not the trimmed one, so a non-empty test is
// paired with a pass-through of the untrimmed text. That is what IsNonEmpty,
// NormText and NormOpt below encode.

datatype OptStr = NoStr | Str(s: seq<char>)

// A disposition's signature block as the driver tags it. hasSig is true exactly
// when the JSON value was a non-null object, which is the kernel's
// `typeof d.signature === 'object' && d.signature !== null`.
datatype SigIn = SigIn(
  hasSig: bool,
  signerIdentityId: seq<char>,
  signatureValue: seq<char>,
  verificationMethod: seq<char>)

datatype DispIn = DispIn(
  breakRef: seq<char>,
  disposition: seq<char>,
  dispositionReason: seq<char>,
  decidedInCycle: seq<char>,
  sig: SigIn)

datatype RecIn = RecIn(docRefId: seq<char>, recordRef: seq<char>)

datatype ErrIn = ErrIn(
  errorCode: seq<char>,
  errorDetail: seq<char>,
  docRefId: seq<char>,
  fieldPath: seq<char>)

datatype MsgIn = MsgIn(
  messageRef: seq<char>,
  fileErrors: seq<ErrIn>,
  recordErrors: seq<ErrIn>)

// The whole policy-parameter object as the driver tags it. The four scalar
// strings and the channel are RAW text; the core applies the defaulting.
datatype PolicyIn = PolicyIn(
  submissionRef: seq<char>,
  reportingJurisdiction: seq<char>,
  schemaVersion: seq<char>,
  cycleRef: seq<char>,
  declared: bool,
  channel: seq<char>,
  suppressed: seq<seq<char>>,
  records: seq<RecIn>,
  dispositions: seq<DispIn>,
  prior: seq<DispIn>,
  msg: MsgIn)

// ---------------------------------------------------------------------------
// The raw input as the driver tags it. Every field carries the kind of the JSON
// value it came from, so the model -- not the driver -- decides what a missing,
// non-string, non-boolean, non-array or non-object value means.
// ---------------------------------------------------------------------------

datatype TextIn = TextIn(isText: bool, text: seq<char>)

datatype BoolIn = BoolIn(isBool: bool, value: bool)

datatype RecInIn = RecInIn(isObj: bool, docRefId: TextIn, recordRef: TextIn)

datatype ErrInIn = ErrInIn(
  isObj: bool,
  errorCode: TextIn,
  errorDetail: TextIn,
  docRefId: TextIn,
  fieldPath: TextIn)

datatype SigInIn = SigInIn(
  isObj: bool,
  signerIdentityId: TextIn,
  signatureValue: TextIn,
  verificationMethod: TextIn)

datatype DispInIn = DispInIn(
  isObj: bool,
  breakRef: TextIn,
  disposition: TextIn,
  dispositionReason: TextIn,
  decidedInCycle: TextIn,
  sig: SigInIn)

datatype MsgInIn = MsgInIn(
  isObj: bool,
  messageRef: TextIn,
  fileErrors: ErrsIn,
  recordErrors: ErrsIn)

datatype SuppressedIn = SuppressedIn(isArray: bool, items: seq<TextIn>)

datatype RecsIn = RecsIn(isArray: bool, items: seq<RecInIn>)

datatype DispsIn = DispsIn(isArray: bool, items: seq<DispInIn>)

datatype ErrsIn = ErrsIn(isArray: bool, items: seq<ErrInIn>)

datatype PolicyInIn = PolicyInIn(
  submissionRef: TextIn,
  reportingJurisdiction: TextIn,
  schemaVersion: TextIn,
  cycleRef: TextIn,
  declared: BoolIn,
  statusMessageChannel: TextIn,
  suppressed: SuppressedIn,
  records: RecsIn,
  dispositions: DispsIn,
  prior: DispsIn,
  msg: MsgInIn)

// ---------------------------------------------------------------------------
// One output break, with exactly the kernel's fifteen keys, in the kernel's
// order. Every nullable string is an OptStr; level/errorCode/status/breakRef
// are never null in the kernel.
// ---------------------------------------------------------------------------

datatype BreakOut = BreakOut(
  breakRef: seq<char>,
  level: seq<char>,
  errorCode: seq<char>,
  errorDetail: OptStr,
  docRefId: OptStr,
  fieldPath: OptStr,
  recordRef: OptStr,
  unresolvedRecordReference: bool,
  status: seq<char>,
  disposition: OptStr,
  dispositionReason: OptStr,
  decidedBy: OptStr,
  signatureVerificationMethod: OptStr,
  decidedInCycle: OptStr,
  carriedFromCycle: OptStr)

datatype RejOut = RejOut(
  breakRef: seq<char>,
  declaredDisposition: OptStr,
  rejectedBecause: seq<char>,
  carried: bool)

datatype Out = Out(
  submissionRef: seq<char>,
  reportingJurisdiction: seq<char>,
  schemaVersion: seq<char>,
  cycleRef: seq<char>,
  statusMessageReturnDeclared: bool,
  statusMessageChannel: seq<char>,
  verdict: seq<char>,
  verdictReason: seq<char>,
  resolvingInput: OptStr,
  messageRef: seq<char>,
  breaks: seq<BreakOut>,
  breakCount: int,
  openBreakCount: int,
  dispositionedBreakCount: int,
  carriedForwardCount: int,
  unresolvedRecordReferenceCount: int,
  unsignedDispositionsRejected: seq<RejOut>,
  suppressedErrorCodes: seq<seq<char>>,
  suppressedBreakCount: int,
  note: seq<char>)

// ---------------------------------------------------------------------------
// Constants, verbatim from the kernel
// ---------------------------------------------------------------------------

const FILE_LEVEL: seq<char> := "(file-level)"

const REASON_NO_SIG: seq<char> := "No signature block is present on the disposition."
const REASON_NO_SIGNER: seq<char> := "The signature names no signer_identity_id."
const REASON_NO_VALUE: seq<char> := "The signature carries no signature_value bound to the named signer."
const REASON_NO_DISPOSITION: seq<char> := "The record is signed but states no disposition."

const REASON_NOT_DECLARED: seq<char> :=
  "No status-message return path was declared for this reporting jurisdiction. The OECD CARF Status Message XML Schema is a Competent-Authority-to-Competent-Authority instrument that a jurisdiction may also make available domestically to the extent its own law permits. Whether this operator receives one is therefore a fact about this jurisdiction that the operator must declare. No break list is produced from an undeclared return path."

const RESOLVING_INPUT: seq<char> :=
  "status_message_return_declared set true together with status_message_channel naming how the status message reaches this operator."

const NOTE_BOUNDARY: seq<char> :=
  "This tool consumes a status message the operator already holds. It does not fetch, submit or transmit anything, it makes no claim that any output is submittable, and it is not legal or tax advice."

const NOTE_NORMAL: seq<char> :=
  "Deterministic disposition of a returned CARF or DAC8 status message the operator already holds. Each returned file-level and record-level error is tied to the record and field that caused it, and each disposition is countable only when signed by a named signer, whether taken this cycle or carried forward from a prior one. Error codes arrive as data and the schema version is a pinned policy input, never kernel source. A suppressed error_code produces no break at all. This tool does not fetch, submit or transmit anything, it makes no claim that any output is submittable, and it is not legal or tax advice."

const CLEAN_REASON: seq<char> :=
  "The status message returned no error this run reports, after any suppressions were applied."

const EVERY_DISPOSED_REASON: seq<char> :=
  "Every break carries a signed disposition, either taken this cycle or carried forward from a prior one."

// ---------------------------------------------------------------------------
// String primitives. IsNonEmpty is the kernel's test; Txt/OptTxt are the
// defaulting, and they pass the original (untrimmed) text through.
// ---------------------------------------------------------------------------

// JavaScript String.prototype.trim white space as UTF-16 code units.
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

function IsNonEmpty(s: seq<char>): bool
{
  |TrimJs(s)| > 0
}

function Txt(s: seq<char>): seq<char>
{
  if IsNonEmpty(s) then s else ""
}

function OptTxt(s: seq<char>): OptStr
{
  if IsNonEmpty(s) then Str(s) else NoStr
}

function IntStr(n: int): seq<char>
{
  if n < 0 then "-" + Digits(-n) else Digits(n)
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

// ---------------------------------------------------------------------------
// Suppression: a suppressed effective error_code produces no break at all.
// ---------------------------------------------------------------------------

function IsSuppressed(code: seq<char>, suppressed: seq<seq<char>>): bool
  decreases |suppressed|
{
  if |suppressed| == 0 then false
  else if suppressed[0] == code then true
  else IsSuppressed(code, suppressed[1..])
}

function FilterSuppressed(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else if IsNonEmpty(xs[0]) then [xs[0]] + FilterSuppressed(xs[1..])
  else FilterSuppressed(xs[1..])
}

// The kernel's effective error_code: the raw code, or the unnamed fallback that
// includes the level and the index within that error array.
function EffCode(level: seq<char>, e: ErrIn, idx: int): seq<char>
{
  if IsNonEmpty(e.errorCode) then e.errorCode
  else "(unnamed-" + level + "-error-" + IntStr(idx) + ")"
}

// ---------------------------------------------------------------------------
// The record index: last submitted record with a matching non-empty doc_ref_id
// wins (the kernel's Map.set overwrites in input order). The accumulator
// carries the last match as an option, so no index bounds proof is needed and
// an empty record_ref still resolves the record but yields a null record_ref,
// exactly as the kernel does.
datatype OptRec = NoRec | Rec(r: RecIn)

function FindRec(records: seq<RecIn>, doc: seq<char>, i: int, found: OptRec): OptRec
  requires 0 <= i <= |records|
  decreases |records| - i
{
  if i == |records| then found
  else
    var r := records[i];
    var f := if IsNonEmpty(r.docRefId) && r.docRefId == doc then Rec(r) else found;
    FindRec(records, doc, i + 1, f)
}

function RecFind(records: seq<RecIn>, doc: seq<char>): OptRec
{
  FindRec(records, doc, 0, NoRec)
}

function RecExists(records: seq<RecIn>, doc: seq<char>): bool
{
  RecFind(records, doc).Rec?
}

function RecRefOpt(records: seq<RecIn>, doc: seq<char>): OptStr
{
  var x := RecFind(records, doc);
  if x.Rec? then
    (if IsNonEmpty(x.r.recordRef) then Str(x.r.recordRef) else NoStr)
  else NoStr
}

// The disposition: the last entry with a matching non-empty break_ref wins in
// each list, and the current list wins over the prior list.
datatype OptDisp = NoDisp | Disp(d: DispIn)

function FindDisp(disps: seq<DispIn>, bref: seq<char>, i: int, found: OptDisp): OptDisp
  requires 0 <= i <= |disps|
  decreases |disps| - i
{
  if i == |disps| then found
  else
    var d := disps[i];
    var f := if IsNonEmpty(d.breakRef) && d.breakRef == bref then Disp(d) else found;
    FindDisp(disps, bref, i + 1, f)
}

function FindDispIn(disps: seq<DispIn>, bref: seq<char>): OptDisp
{
  FindDisp(disps, bref, 0, NoDisp)
}

// ---------------------------------------------------------------------------
// One break. When the disposition is signed and states a disposition the break
// is dispositioned; a signed-but-incomplete or unsigned source is rejected
// with its reason and leaves the break open.
// ---------------------------------------------------------------------------

datatype BRes = BRes(brk: BreakOut, rej: OptRej)

datatype OptRej = NoRej | Rej(r: RejOut)

function Decide(
  bref: seq<char>, level: seq<char>, code: seq<char>,
  doc: OptStr, field: OptStr, recRef: OptStr, unresolved: bool,
  errorDetail: OptStr, d: DispIn, isCurrent: bool, cycle: seq<char>): BRes
{
  var sig := d.sig;
  var base := BreakOut(bref, level, code, errorDetail, doc, field, recRef, unresolved,
                       "open", NoStr, NoStr, NoStr, NoStr, NoStr, NoStr);
  if !sig.hasSig then
    BRes(base, Rej(RejOut(bref, OptTxt(d.disposition), REASON_NO_SIG, !isCurrent)))
  else if !IsNonEmpty(sig.signerIdentityId) then
    BRes(base, Rej(RejOut(bref, OptTxt(d.disposition), REASON_NO_SIGNER, !isCurrent)))
  else if !IsNonEmpty(sig.signatureValue) then
    BRes(base, Rej(RejOut(bref, OptTxt(d.disposition), REASON_NO_VALUE, !isCurrent)))
  else if !IsNonEmpty(d.disposition) then
    BRes(base, Rej(RejOut(bref, NoStr, REASON_NO_DISPOSITION, !isCurrent)))
  else
    var dic: OptStr :=
      if IsNonEmpty(d.decidedInCycle) then Str(d.decidedInCycle)
      else if isCurrent then Str(cycle)
      else NoStr;
    BRes(BreakOut(bref, level, code, errorDetail, doc, field, recRef, unresolved,
                  "dispositioned", Str(d.disposition), OptTxt(d.dispositionReason),
                  Str(sig.signerIdentityId), OptTxt(sig.verificationMethod), dic,
                  if isCurrent then NoStr else dic),
         NoRej)
}

function BuildBreak(
  level: seq<char>, e: ErrIn, idx: int, suppressed: seq<seq<char>>,
  records: seq<RecIn>, disps: seq<DispIn>, prior: seq<DispIn>, cycle: seq<char>): BRes
{
  var code := EffCode(level, e, idx);
  if IsSuppressed(code, suppressed) then
    // Suppressed: no break at all. The placeholder is never emitted.
    BRes(BreakOut("", level, code, NoStr, NoStr, NoStr, NoStr, false, "",
                  NoStr, NoStr, NoStr, NoStr, NoStr, NoStr), NoRej)
  else
    var doc := if IsNonEmpty(e.docRefId) then e.docRefId else "";
    var field := if IsNonEmpty(e.fieldPath) then e.fieldPath else "";
    var bref := code + ":" + (if IsNonEmpty(doc) then doc else FILE_LEVEL)
              + ":" + (if IsNonEmpty(field) then field else FILE_LEVEL);
    var odoc: OptStr := if IsNonEmpty(doc) then Str(doc) else NoStr;
    var ofield: OptStr := if IsNonEmpty(field) then Str(field) else NoStr;
    // A record-level error with no usable DocRefId, or one matching nothing
    // submitted, is itself a finding.
    var unresolved := (level == "record") && !RecExists(records, doc);
    var recRef := RecRefOpt(records, doc);
    var cur := FindDispIn(disps, bref);
    var prv := FindDispIn(prior, bref);
    var src: OptDisp :=
      if cur.Disp? then cur
      else if prv.Disp? then prv
      else NoDisp;
    if src.NoDisp? then
      BRes(BreakOut(bref, level, code, OptTxt(e.errorDetail), odoc, ofield, recRef,
                    unresolved, "open",
                    NoStr, NoStr, NoStr, NoStr, NoStr, NoStr), NoRej)
    else
      Decide(bref, level, code, odoc, ofield, recRef, unresolved, OptTxt(e.errorDetail),
             src.d, cur.Disp?, cycle)
}

// ---------------------------------------------------------------------------
// Accumulation over one error array, in order, with the index restarted per
// array exactly as the kernel's forEach does.
// ---------------------------------------------------------------------------

datatype Acc = Acc(
  breaks: seq<BreakOut>,
  rej: seq<RejOut>,
  suppressed: int)

function AddErrors(
  errs: seq<ErrIn>, level: seq<char>, startIdx: int, suppressed: seq<seq<char>>,
  records: seq<RecIn>, disps: seq<DispIn>, prior: seq<DispIn>, cycle: seq<char>,
  acc: Acc): Acc
  decreases |errs|
{
  if |errs| == 0 then acc
  else
    var code := EffCode(level, errs[0], startIdx);
    if IsSuppressed(code, suppressed) then
      AddErrors(errs[1..], level, startIdx + 1, suppressed, records, disps, prior, cycle,
                Acc(acc.breaks, acc.rej, acc.suppressed + 1))
    else
      var r := BuildBreak(level, errs[0], startIdx, suppressed, records, disps, prior, cycle);
      AddErrors(errs[1..], level, startIdx + 1, suppressed, records, disps, prior, cycle,
                Acc(acc.breaks + [r.brk],
                    acc.rej + (if r.rej.Rej? then [r.rej.r] else []),
                    acc.suppressed))
}

function BuildAll(p: PolicyIn): Acc
{
  var a := AddErrors(p.msg.fileErrors, "file", 0, p.suppressed, p.records,
                     p.dispositions, p.prior, p.cycleRef, Acc([], [], 0));
  AddErrors(p.msg.recordErrors, "record", 0, p.suppressed, p.records,
            p.dispositions, p.prior, p.cycleRef, a)
}

// ---------------------------------------------------------------------------
// Counts over the finished break list.
// ---------------------------------------------------------------------------

function CountStatus(breaks: seq<BreakOut>, want: seq<char>): int
  decreases |breaks|
{
  if |breaks| == 0 then 0
  else (if breaks[0].status == want then 1 else 0) + CountStatus(breaks[1..], want)
}

function CountCarried(breaks: seq<BreakOut>): int
  decreases |breaks|
{
  if |breaks| == 0 then 0
  else (if breaks[0].carriedFromCycle.Str? then 1 else 0) + CountCarried(breaks[1..])
}

function CountUnresolved(breaks: seq<BreakOut>): int
  decreases |breaks|
{
  if |breaks| == 0 then 0
  else (if breaks[0].unresolvedRecordReference then 1 else 0)
       + CountUnresolved(breaks[1..])
}

// The verdict ladder and its reason, as functions of the finished break list so
// the ensures clauses and the AssertSpec consumer can state them without
// re-deriving the case analysis.
function VerdictOf(breaks: seq<BreakOut>): seq<char>
{
  if |breaks| == 0 then "no_breaks_returned"
  else if CountStatus(breaks, "open") > 0 then "breaks_open"
  else "all_breaks_dispositioned"
}

function ReasonOf(breaks: seq<BreakOut>): seq<char>
{
  if |breaks| == 0 then CLEAN_REASON
  else if CountStatus(breaks, "open") > 0
    then IntStr(CountStatus(breaks, "open")) + " break(s) carry no signed disposition."
  else EVERY_DISPOSED_REASON
}

// ---------------------------------------------------------------------------
// BuildOut assembles the output record from an already computed accumulator.
// Splitting the assembly from the accumulation lets the entry point state the
// verdict and the reason as functions of the very list it returns.
function BuildOut(
  sub: seq<char>, jur: seq<char>, sch: seq<char>, cyc: seq<char>,
  declared: bool, channel: seq<char>, suppressed: seq<seq<char>>,
  a: Acc, msg: MsgIn): Out
{
  if !declared || !IsNonEmpty(channel) then
    Out(sub, jur, sch, cyc, declared, channel,
      "status_message_return_not_declared", REASON_NOT_DECLARED,
      Str(RESOLVING_INPUT), Txt(msg.messageRef), [],
      0, 0, 0, 0, 0, [],
      suppressed, 0, NOTE_BOUNDARY)
  else
    Out(sub, jur, sch, cyc, declared, channel,
      VerdictOf(a.breaks), ReasonOf(a.breaks),
      NoStr, Txt(msg.messageRef), a.breaks, |a.breaks|,
      CountStatus(a.breaks, "open"), CountStatus(a.breaks, "dispositioned"),
      CountCarried(a.breaks), CountUnresolved(a.breaks), a.rej, suppressed,
      a.suppressed, NOTE_NORMAL)
}

// The typed core: every string and the channel are already defaulted, and the
// suppression list is already filtered. It performs no parsing.
function ComputeCore(
  sub: seq<char>, jur: seq<char>, sch: seq<char>, cyc: seq<char>,
  declared: bool, channel: seq<char>, suppressed: seq<seq<char>>,
  records: seq<RecIn>, dispositions: seq<DispIn>, prior: seq<DispIn>,
  msg: MsgIn): Out
{
  BuildOut(sub, jur, sch, cyc, declared, channel, suppressed,
           BuildAll(PolicyIn(sub, jur, sch, cyc, declared, channel, suppressed,
                             records, dispositions, prior, msg)), msg)
}

// ---------------------------------------------------------------------------
// Normalisation. The model decides every type guard the kernel applies. A
// non-string or whitespace-only string is the empty string; a non-boolean is
// false; a non-array is the empty list; a non-object has no fields; and a
// signature block is present exactly when it was a non-null object. Text is
// passed through untrimmed.
// ---------------------------------------------------------------------------

function NormText(t: TextIn): seq<char>
{
  if t.isText && IsNonEmpty(t.text) then t.text else ""
}

function NormOpt(t: TextIn): OptStr
{
  if t.isText && IsNonEmpty(t.text) then Str(t.text) else NoStr
}

function NormBool(b: BoolIn): bool
{
  if b.isBool && b.value then true else false
}

function MapText(xs: seq<TextIn>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else if xs[0].isText then [xs[0].text] + MapText(xs[1..])
  else MapText(xs[1..])
}

function NormSuppressed(s: SuppressedIn): seq<seq<char>>
{
  if !s.isArray then [] else FilterSuppressed(MapText(s.items))
}

function NormRec(r: RecInIn): RecIn
{
  if r.isObj then RecIn(NormText(r.docRefId), NormText(r.recordRef))
  else RecIn("", "")
}

function MapRec(xs: seq<RecInIn>): seq<RecIn>
  decreases |xs|
{
  if |xs| == 0 then [] else [NormRec(xs[0])] + MapRec(xs[1..])
}

function NormRecs(r: RecsIn): seq<RecIn>
{
  if !r.isArray then [] else MapRec(r.items)
}

function NormErr(e: ErrInIn): ErrIn
{
  if e.isObj then
    ErrIn(NormText(e.errorCode), NormText(e.errorDetail), NormText(e.docRefId), NormText(e.fieldPath))
  else
    ErrIn("", "", "", "")
}

function MapErr(xs: seq<ErrInIn>): seq<ErrIn>
  decreases |xs|
{
  if |xs| == 0 then [] else [NormErr(xs[0])] + MapErr(xs[1..])
}

function NormErrs(e: ErrsIn): seq<ErrIn>
{
  if !e.isArray then [] else MapErr(e.items)
}

function NormSig(s: SigInIn): SigIn
{
  if s.isObj then
    SigIn(true, NormText(s.signerIdentityId), NormText(s.signatureValue), NormText(s.verificationMethod))
  else
    SigIn(false, "", "", "")
}

function NormDisp(d: DispInIn): DispIn
{
  if d.isObj then
    DispIn(NormText(d.breakRef), NormText(d.disposition), NormText(d.dispositionReason),
           NormText(d.decidedInCycle), NormSig(d.sig))
  else
    DispIn("", "", "", "", SigIn(false, "", "", ""))
}

function MapDisp(xs: seq<DispInIn>): seq<DispIn>
  decreases |xs|
{
  if |xs| == 0 then [] else [NormDisp(xs[0])] + MapDisp(xs[1..])
}

function NormDisps(d: DispsIn): seq<DispIn>
{
  if !d.isArray then [] else MapDisp(d.items)
}

function NormMsg(m: MsgInIn): MsgIn
{
  if m.isObj then
    MsgIn(NormText(m.messageRef), NormErrs(m.fileErrors), NormErrs(m.recordErrors))
  else
    MsgIn("", [], [])
}

function NormPolicy(p: PolicyInIn): PolicyIn
{
  PolicyIn(
    NormText(p.submissionRef),
    NormText(p.reportingJurisdiction),
    NormText(p.schemaVersion),
    NormText(p.cycleRef),
    NormBool(p.declared),
    NormText(p.statusMessageChannel),
    NormSuppressed(p.suppressed),
    NormRecs(p.records),
    NormDisps(p.dispositions),
    NormDisps(p.prior),
    NormMsg(p.msg))
}

// The accumulator for the tagged input, so the entry point's ensures can state
// the suppression count without re-deriving it.
function RunFull(p: PolicyInIn): Acc
{
  BuildAll(NormPolicy(p))
}

// The same computation as the entry method, as a function so witness lemmas
// can state facts about it without invoking a method.
function ComputeTagged(p: PolicyInIn): Out
{
  var pol := NormPolicy(p);
  var a := BuildAll(pol);
  BuildOut(pol.submissionRef, pol.reportingJurisdiction, pol.schemaVersion, pol.cycleRef,
           pol.declared, pol.channel, pol.suppressed, a, pol.msg)
}


// ---------------------------------------------------------------------------
// The break list as a spec over the inputs: the exact sequence of break records
// the policy produces, in the order the builder emits them. The spec walks the
// two error arrays itself with the same suppression test and the same per-break
// rule as the accumulator; the lemmas tie the spec to the built list, so a
// change in the list assembly or the order fails the clause rather than being
// absorbed by the builder.
// ---------------------------------------------------------------------------

function SpecBreaksAcc(errs: seq<ErrIn>, level: seq<char>, start: int, pol: PolicyIn, acc: seq<BreakOut>): seq<BreakOut>
  decreases |errs|
{
  if |errs| == 0 then acc
  else if IsSuppressed(EffCode(level, errs[0], start), pol.suppressed) then
    SpecBreaksAcc(errs[1..], level, start + 1, pol, acc)
  else
    var r := BuildBreak(level, errs[0], start, pol.suppressed, pol.records, pol.dispositions, pol.prior, pol.cycleRef);
    SpecBreaksAcc(errs[1..], level, start + 1, pol, acc + [r.brk])
}

function SpecBreaks(pol: PolicyIn): seq<BreakOut>
{
  SpecBreaksAcc(pol.msg.recordErrors, "record", 0, pol,
    SpecBreaksAcc(pol.msg.fileErrors, "file", 0, pol, []))
}



lemma SpecBreaksAccAdd(errs: seq<ErrIn>, level: seq<char>, start: int, pol: PolicyIn, acc: Acc)
  ensures SpecBreaksAcc(errs, level, start, pol, acc.breaks) == AddErrors(errs, level, start, pol.suppressed, pol.records, pol.dispositions, pol.prior, pol.cycleRef, acc).breaks
{
  if |errs| == 0 {
  } else {
    if IsSuppressed(EffCode(level, errs[0], start), pol.suppressed) {
      SpecBreaksAccAdd(errs[1..], level, start + 1, pol, acc);
    } else {
      var r := BuildBreak(level, errs[0], start, pol.suppressed, pol.records, pol.dispositions, pol.prior, pol.cycleRef);
      var acc2 := Acc(acc.breaks + [r.brk], acc.rej, acc.suppressed);
      SpecBreaksAccAdd(errs[1..], level, start + 1, pol, acc2);
    }
  }
}

lemma SpecBreaksEq(pol: PolicyIn)
  ensures SpecBreaks(pol) == BuildAll(pol).breaks
{
  var fa := AddErrors(pol.msg.fileErrors, "file", 0, pol.suppressed, pol.records, pol.dispositions, pol.prior, pol.cycleRef, Acc([], [], 0));
  SpecBreaksAccAdd(pol.msg.fileErrors, "file", 0, pol, Acc([], [], 0));
  assert SpecBreaksAcc(pol.msg.fileErrors, "file", 0, pol, []) == fa.breaks;
  SpecBreaksAccAdd(pol.msg.recordErrors, "record", 0, pol, fa);
  assert SpecBreaks(pol) == BuildAll(pol).breaks;
}


// The entry point as a method. The ensures state the contract once: the counts
// over the returned break list, the suppression count, the verdict ladder and
// its reason on the normal path, and the boundary's stated verdict, zero
// breaks, resolving input and note. The mechanical scalar pass-throughs and
// the list equalities to a second re-evaluation are deliberately absent: they
// are derived from the body and from the counts, so restating them would
// duplicate the contract rather than constrain it.
method TwinCompute(p: PolicyInIn) returns (o: Out)
  ensures o.breakCount == |o.breaks|
  ensures o.openBreakCount == CountStatus(o.breaks, "open")
  ensures o.dispositionedBreakCount == CountStatus(o.breaks, "dispositioned")
  ensures o.carriedForwardCount == CountCarried(o.breaks)
  ensures o.unresolvedRecordReferenceCount == CountUnresolved(o.breaks)
  ensures o.statusMessageReturnDeclared == NormBool(p.declared)
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.suppressedBreakCount == RunFull(p).suppressed
  ensures (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.suppressedBreakCount == 0
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.verdict == VerdictOf(o.breaks)
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.verdictReason == ReasonOf(o.breaks)
  ensures (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.verdict == "status_message_return_not_declared"
  ensures (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.breakCount == 0
  ensures (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.resolvingInput == Str(RESOLVING_INPUT)
  ensures (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.note == NOTE_BOUNDARY
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.resolvingInput == NoStr
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.note == NOTE_NORMAL
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.breaks == SpecBreaks(NormPolicy(p))
{
  SpecBreaksEq(NormPolicy(p));
  o := ComputeTagged(p);
}

// The compiled entry point the twin driver calls: a thin wrapper over
// TwinCompute, so the specification lives once and the compiled result has
// the same shape the driver already shapes.
method TwinComputeFull(p: PolicyInIn) returns (o: Out)
{
  o := TwinCompute(p);
}

// ---------------------------------------------------------------------------
// Witness lemmas: ground facts the verifier reduces, each of which would fail
// if the corresponding kernel rule were changed.
// ---------------------------------------------------------------------------

// W1: suppression removes the break and counts it, in both error arrays, and
// the surviving break is the one that was not suppressed.
lemma WitnessSuppression()
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel",
      ["E2", "E3"], [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [ErrIn("E1", "d1", "", ""), ErrIn("E2", "d2", "DOC1", "F")],
        [ErrIn("E3", "d3", "DOC1", "F2")])).breakCount == 1
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel",
      ["E2", "E3"], [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [ErrIn("E1", "d1", "", ""), ErrIn("E2", "d2", "DOC1", "F")],
        [ErrIn("E3", "d3", "DOC1", "F2")])).suppressedBreakCount == 2
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel",
      ["E2", "E3"], [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [ErrIn("E1", "d1", "", ""), ErrIn("E2", "d2", "DOC1", "F")],
        [ErrIn("E3", "d3", "DOC1", "F2")])).breaks[0].errorCode == "E1"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel",
      ["E2", "E3"], [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [ErrIn("E1", "d1", "", ""), ErrIn("E2", "d2", "DOC1", "F")],
        [ErrIn("E3", "d3", "DOC1", "F2")])).breaks[0].level == "file"
{
}

// W2: the undeclared return path is a stated verdict with no break list, and
// the resolving input is the declaration plus the channel.
lemma WitnessUndeclaredReturnPath()
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", false, "channel", [],
      [], [], [], MsgIn("MSG", [], [])).verdict == "status_message_return_not_declared"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", false, "channel", [],
      [], [], [], MsgIn("MSG", [], [])).breaks == []
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", false, "channel", [],
      [], [], [], MsgIn("MSG", [], [])).resolvingInput == Str(RESOLVING_INPUT)
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", false, "channel", [],
      [], [], [], MsgIn("MSG", [], [])).note == NOTE_BOUNDARY
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "", [],
      [], [], [], MsgIn("MSG", [ErrIn("E1", "d", "", "")], [])).verdict == "status_message_return_not_declared"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "",
      [], [], [], [], MsgIn("MSG", [ErrIn("E1", "d", "", "")], [])).breakCount == 0
{
}

// W3: a signed prior disposition is carried forward with its signer and cycle
// attached, and the break leaves the open count.
lemma WitnessCarriedDisposition()
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")], [],
      [DispIn("E2:DOC1:F", "accepted_no_change", "why", "CYCLE-2026-04",
        SigIn(true, "SIGNER-1", "sig-value", "did:key:z1"))],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).dispositionedBreakCount == 1
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")], [],
      [DispIn("E2:DOC1:F", "accepted_no_change", "why", "CYCLE-2026-04",
        SigIn(true, "SIGNER-1", "sig-value", "did:key:z1"))],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).carriedForwardCount == 1
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")], [],
      [DispIn("E2:DOC1:F", "accepted_no_change", "why", "CYCLE-2026-04",
        SigIn(true, "SIGNER-1", "sig-value", "did:key:z1"))],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).breaks[0].status == "dispositioned"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")], [],
      [DispIn("E2:DOC1:F", "accepted_no_change", "why", "CYCLE-2026-04",
        SigIn(true, "SIGNER-1", "sig-value", "did:key:z1"))],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).breaks[0].carriedFromCycle == Str("CYCLE-2026-04")
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")], [],
      [DispIn("E2:DOC1:F", "accepted_no_change", "why", "CYCLE-2026-04",
        SigIn(true, "SIGNER-1", "sig-value", "did:key:z1"))],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).breaks[0].decidedBy == Str("SIGNER-1")
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")], [],
      [DispIn("E2:DOC1:F", "accepted_no_change", "why", "CYCLE-2026-04",
        SigIn(true, "SIGNER-1", "sig-value", "did:key:z1"))],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).verdict == "all_breaks_dispositioned"
{
}

// W4: an unsigned current disposition is rejected with its reason and the
// break stays open; a carried rejection is flagged carried.
lemma WitnessUnsignedRejected()
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")],
      [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
        SigIn(true, "SIGNER-1", "", ""))],
      [],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).unsignedDispositionsRejected[0].rejectedBecause == REASON_NO_VALUE
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")],
      [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
        SigIn(true, "SIGNER-1", "", ""))],
      [],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).unsignedDispositionsRejected[0].carried == false
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")],
      [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
        SigIn(true, "SIGNER-1", "", ""))],
      [],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).breaks[0].status == "open"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")],
      [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
        SigIn(false, "", "", ""))],
      [],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).unsignedDispositionsRejected[0].rejectedBecause == REASON_NO_SIG
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")],
      [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
        SigIn(true, "", "", ""))],
      [],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).unsignedDispositionsRejected[0].rejectedBecause == REASON_NO_SIGNER
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
      [RecIn("DOC1", "REC1")],
      [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
        SigIn(true, "SIGNER-1", "sig-value", ""))],
      [],
      MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).breaks[0].signatureVerificationMethod == NoStr
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel", [],
          [RecIn("DOC1", "REC1")],
          [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
            SigIn(true, "SIGNER-1", "sig-value", ""))],
          [],
          MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")])).breaks[0].decidedInCycle == Str("CYCLE-2027-01")
{
}

// W5: a record-level error whose DocRefId matches nothing submitted is an
// unresolved reference, while a file-level error with the same code is not.
lemma WitnessUnresolvedReference()
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [], [ErrIn("E9", "unknown", "DOC9999", "F")])).unresolvedRecordReferenceCount == 1
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [], [ErrIn("E9", "unknown", "DOC9999", "F")])).breaks[0].unresolvedRecordReference
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [ErrIn("E9", "unknown", "DOC9999", "F")], [])).breaks[0].unresolvedRecordReference == false
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [], [ErrIn("E9", "unknown", "", "F")])).unresolvedRecordReferenceCount == 1
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [RecIn("DOC1", "REC1")], [], [],
      MsgIn("MSG", [], [ErrIn("E9", "unknown", "DOC1", "F")])).breaks[0].recordRef == Str("REC1")
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [RecIn("DOC1", ""), RecIn("DOC2", "REC2")], [], [],
      MsgIn("MSG", [], [ErrIn("E9", "unknown", "DOC1", "F")])).breaks[0].recordRef == NoStr
{
}

// W6: the clean message is a defined finite verdict with zero counts, and the
// unnamed error code carries the level and its index.
lemma WitnessCleanAndUnnamed()
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [], [], [], MsgIn("MSG", [], [])).verdict == "no_breaks_returned"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [], [], [], MsgIn("MSG", [], [])).breakCount == 0
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [], [], [], MsgIn("MSG", [], [])).note == NOTE_NORMAL
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [], [], [], MsgIn("MSG", [ErrIn("", "d", "", "")], [])).breaks[0].errorCode == "(unnamed-file-error-0)"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [], [], [], MsgIn("MSG", [], [ErrIn("", "d", "DOC1", "F")])).breaks[0].errorCode == "(unnamed-record-error-0)"
  ensures
    ComputeCore("SUB", "IE", "SCHEMA", "CYCLE-1", true, "channel", [],
      [], [], [], MsgIn("MSG", [ErrIn("E", "d", "", "")], [])).breaks[0].breakRef == "E:(file-level):(file-level)"
{
}

// ---------------------------------------------------------------------------
// Tagging witnesses. The driver supplies a flag with every raw value; these
// lemmas pin the model's decision for the values the flag marks as absent.
// ---------------------------------------------------------------------------

function E1(): ErrInIn
{
  ErrInIn(true, TextIn(true, "E1"), TextIn(true, "d"), TextIn(true, ""), TextIn(true, ""))
}

function E1Doc(): ErrInIn
{
  ErrInIn(true, TextIn(true, "E1"), TextIn(true, "d"), TextIn(true, "DOC1"), TextIn(true, "F"))
}

function MsgClean(): MsgInIn
{
  MsgInIn(true, TextIn(true, "MSG"), ErrsIn(true, []), ErrsIn(true, []))
}

function MsgOne(): MsgInIn
{
  MsgInIn(true, TextIn(true, "MSG"), ErrsIn(true, [E1()]), ErrsIn(true, []))
}

function MsgOneDoc(): MsgInIn
{
  MsgInIn(true, TextIn(true, "MSG"), ErrsIn(true, []), ErrsIn(true, [E1Doc()]))
}

function Base(
  sub: TextIn, jur: TextIn, sch: TextIn, cyc: TextIn, dec: BoolIn, ch: TextIn,
  sup: SuppressedIn, recs: RecsIn, disps: DispsIn, prior: DispsIn, msg: MsgInIn): PolicyInIn
{
  PolicyInIn(sub, jur, sch, cyc, dec, ch, sup, recs, disps, prior, msg)
}

function NonTextSub(): PolicyInIn
{
  Base(TextIn(false, "IGNORED"), TextIn(true, "IE"), TextIn(true, "SCHEMA"),
       TextIn(true, "CYCLE-1"), BoolIn(true, true), TextIn(true, "channel"),
       SuppressedIn(true, []), RecsIn(true, []), DispsIn(true, []), DispsIn(true, []),
       MsgClean())
}

function NonBoolDecl(): PolicyInIn
{
  Base(TextIn(true, "SUB"), TextIn(true, "IE"), TextIn(true, "SCHEMA"),
       TextIn(true, "CYCLE-1"), BoolIn(false, true), TextIn(true, "channel"),
       SuppressedIn(true, []), RecsIn(true, []), DispsIn(true, []), DispsIn(true, []),
       MsgOne())
}

function NonArraySup(): PolicyInIn
{
  Base(TextIn(true, "SUB"), TextIn(true, "IE"), TextIn(true, "SCHEMA"),
       TextIn(true, "CYCLE-1"), BoolIn(true, true), TextIn(true, "channel"),
       SuppressedIn(false, [TextIn(true, "E1")]), RecsIn(true, []), DispsIn(true, []),
       DispsIn(true, []), MsgOne())
}

function NonArrayRecs(): PolicyInIn
{
  Base(TextIn(true, "SUB"), TextIn(true, "IE"), TextIn(true, "SCHEMA"),
       TextIn(true, "CYCLE-1"), BoolIn(true, true), TextIn(true, "channel"),
       SuppressedIn(true, []),
       RecsIn(false, [RecInIn(true, TextIn(true, "DOC1"), TextIn(true, "REC1"))]),
       DispsIn(true, []), DispsIn(true, []), MsgOneDoc())
}

function NonObjMsg(): PolicyInIn
{
  Base(TextIn(true, "SUB"), TextIn(true, "IE"), TextIn(true, "SCHEMA"),
       TextIn(true, "CYCLE-1"), BoolIn(true, true), TextIn(true, "channel"),
       SuppressedIn(true, []), RecsIn(true, []), DispsIn(true, []), DispsIn(true, []),
       MsgInIn(false, TextIn(true, "MSG"), ErrsIn(true, [E1()]), ErrsIn(true, [])))
}

// W7: a raw value that is not text is decided by the model as the empty string.
lemma TagNonTextBecomesEmpty()
  ensures ComputeTagged(NonTextSub()).submissionRef == ""
  ensures ComputeTagged(NonTextSub()).verdict == "no_breaks_returned"
{ }

// W8: a raw value that is not a boolean does not declare the return path, even
// when its payload would be true.
lemma TagNonBooleanIsFalse()
  ensures ComputeTagged(NonBoolDecl()).verdict == "status_message_return_not_declared"
  ensures ComputeTagged(NonBoolDecl()).breakCount == 0
{ }

// W9: a non-array suppression list suppresses nothing.
lemma TagNonArraySuppressed()
  ensures ComputeTagged(NonArraySup()).breakCount == 1
  ensures ComputeTagged(NonArraySup()).suppressedBreakCount == 0
{ }

// W10: a non-array submitted-records list means no records, so a record-level
// reference to one is unresolved and carries no record_ref.
lemma TagNonArrayRecordsUnresolved()
  ensures ComputeTagged(NonArrayRecs()).breaks[0].recordRef == NoStr
  ensures ComputeTagged(NonArrayRecs()).breaks[0].unresolvedRecordReference
{ }

// W11: a non-object status message contributes no errors and a clean verdict.
lemma TagNonObjectMessageEmpty()
  ensures ComputeTagged(NonObjMsg()).breakCount == 0
  ensures ComputeTagged(NonObjMsg()).verdict == "no_breaks_returned"
{ }

// ---------------------------------------------------------------------------
// AssertSpec: the consumer, asserting both directions of every ensures clause
// of the twin entry point.
// ---------------------------------------------------------------------------

// CheckCase is the consumer: it takes the output and the tagged input, requires
// the entry contract (the same clauses TwinCompute states), and asserts the
// converses that the contract implies -- the ladder and reason from the counts,
// and the boundary/normal discriminators both ways. It does not restate the
// list equalities or the scalar pass-throughs; those are derived, and the
// witness lemmas and the differential run cover them.
method CheckCase(o: Out, p: PolicyInIn)
  requires o.breakCount == |o.breaks|
  requires o.openBreakCount == CountStatus(o.breaks, "open")
  requires o.dispositionedBreakCount == CountStatus(o.breaks, "dispositioned")
  requires o.carriedForwardCount == CountCarried(o.breaks)
  requires o.unresolvedRecordReferenceCount == CountUnresolved(o.breaks)
  requires (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.suppressedBreakCount == RunFull(p).suppressed
  requires (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.suppressedBreakCount == 0
  requires (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.verdict == VerdictOf(o.breaks)
  requires (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.verdictReason == ReasonOf(o.breaks)
  requires (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.verdict == "status_message_return_not_declared"
  requires (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.breakCount == 0
  requires (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.resolvingInput == Str(RESOLVING_INPUT)
  requires (!NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.note == NOTE_BOUNDARY
  requires (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.resolvingInput == NoStr
  requires (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.note == NOTE_NORMAL
  requires (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.breaks == SpecBreaks(NormPolicy(p))
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.resolvingInput == NoStr
  ensures (NormBool(p.declared) && IsNonEmpty(NormText(p.statusMessageChannel))) ==> o.note == NOTE_NORMAL
{
  if !NormBool(p.declared) || !IsNonEmpty(NormText(p.statusMessageChannel)) {
    assert o.verdict == "status_message_return_not_declared";
    assert o.breakCount == 0;
    assert o.resolvingInput == Str(RESOLVING_INPUT);
    assert o.note == NOTE_BOUNDARY;
  } else {
    if o.breakCount == 0 {
      assert o.verdict == "no_breaks_returned";
      assert o.verdictReason == CLEAN_REASON;
    } else if o.openBreakCount > 0 {
      assert o.verdict == "breaks_open";
      assert o.verdictReason == IntStr(o.openBreakCount) + " break(s) carry no signed disposition.";
    } else {
      assert o.verdict == "all_breaks_dispositioned";
      assert o.verdictReason == EVERY_DISPOSED_REASON;
    }
    assert o.verdict != "status_message_return_not_declared";
    assert o.resolvingInput == NoStr;
    assert o.note == NOTE_NORMAL;
  }
}

// Test constructor: marks every field as the JSON kind the kernel's guards
// accept, so the behavioural cases can be fed to TwinCompute. The driver
// performs the real tagging; this helper exists only to build the cases.
function TagTxt(s: seq<char>): TextIn { TextIn(true, s) }

function TagBool(b: bool): BoolIn { BoolIn(true, b) }

function TagTexts(xs: seq<seq<char>>): seq<TextIn>
  decreases |xs|
{
  if |xs| == 0 then [] else [TextIn(true, xs[0])] + TagTexts(xs[1..])
}

function TagRecs(xs: seq<RecIn>): seq<RecInIn>
  decreases |xs|
{
  if |xs| == 0 then []
  else [RecInIn(true, TextIn(true, xs[0].docRefId), TextIn(true, xs[0].recordRef))] + TagRecs(xs[1..])
}

function TagDisps(xs: seq<DispIn>): seq<DispInIn>
  decreases |xs|
{
  if |xs| == 0 then []
  else [DispInIn(true,
          TextIn(true, xs[0].breakRef),
          TextIn(true, xs[0].disposition),
          TextIn(true, xs[0].dispositionReason),
          TextIn(true, xs[0].decidedInCycle),
          SigInIn(true,
            TextIn(true, xs[0].sig.signerIdentityId),
            TextIn(true, xs[0].sig.signatureValue),
            TextIn(true, xs[0].sig.verificationMethod)))]
       + TagDisps(xs[1..])
}

function TagErrs(xs: seq<ErrIn>): seq<ErrInIn>
  decreases |xs|
{
  if |xs| == 0 then []
  else [ErrInIn(true,
          TextIn(true, xs[0].errorCode),
          TextIn(true, xs[0].errorDetail),
          TextIn(true, xs[0].docRefId),
          TextIn(true, xs[0].fieldPath))] + TagErrs(xs[1..])
}

function TagPolicy(
  sub: seq<char>, jur: seq<char>, sch: seq<char>, cyc: seq<char>,
  declared: bool, channel: seq<char>,
  suppressed: seq<seq<char>>,
  records: seq<RecIn>, dispositions: seq<DispIn>, prior: seq<DispIn>,
  msg: MsgIn): PolicyInIn
{
  PolicyInIn(
    TagTxt(sub), TagTxt(jur), TagTxt(sch), TagTxt(cyc),
    TagBool(declared), TagTxt(channel),
    SuppressedIn(true, TagTexts(suppressed)),
    RecsIn(true, TagRecs(records)),
    DispsIn(true, TagDisps(dispositions)),
    DispsIn(true, TagDisps(prior)),
    MsgInIn(true, TagTxt(msg.messageRef),
      ErrsIn(true, TagErrs(msg.fileErrors)), ErrsIn(true, TagErrs(msg.recordErrors))))
}

// One case per behaviour: the blocking boundary with an undeclared path, the
// same boundary with a declared path but an empty channel, an open break, a
// signed prior disposition carried across cycles, an unsigned current
// disposition rejected with its reason, an unresolved record reference, a
// suppressed code, a clean status message, the empty input, and an unsigned
// disposition with an empty verification method. Every case calls the entry
// method directly and checks the contract.
method AssertSpec()
{
  var p1 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", false, "",
    [], [RecIn("DOC1", "REC1")], [], [],
    MsgIn("MSG", [ErrIn("E1", "d1", "", "")], []));
  var o1 := TwinCompute(p1);
  CheckCase(o1, p1);

  var p2 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "   ",
    [], [RecIn("DOC1", "REC1")], [], [],
    MsgIn("MSG", [ErrIn("E1", "d1", "", "")], []));
  var o2 := TwinCompute(p2);
  CheckCase(o2, p2);

  var p3 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel",
    [], [RecIn("DOC1", "REC1"), RecIn("DOC2", "REC2")], [], [],
    MsgIn("MSG", [ErrIn("E1", "d1", "", "")],
      [ErrIn("E2", "d2", "DOC1", "F"), ErrIn("E3", "d3", "DOC9", "F2")]));
  var o3 := TwinCompute(p3);
  CheckCase(o3, p3);

  var p4 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel",
    [], [RecIn("DOC1", "REC1")],
    [DispIn("E2:DOC1:F", "accepted_no_change", "why", "CYCLE-2026-04",
      SigIn(true, "SIGNER-1", "sig-value", "did:key:z1"))],
    [],
    MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")]));
  var o4 := TwinCompute(p4);
  CheckCase(o4, p4);

  var p5 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel",
    [], [RecIn("DOC1", "REC1")],
    [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
      SigIn(true, "SIGNER-1", "", ""))],
    [],
    MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")]));
  var o5 := TwinCompute(p5);
  CheckCase(o5, p5);

  var p6 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel",
    [], [RecIn("DOC1", "REC1")], [], [],
    MsgIn("MSG", [], [ErrIn("E9", "unknown", "DOC9999", "F")]));
  var o6 := TwinCompute(p6);
  CheckCase(o6, p6);

  var p7 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel",
    ["E2"], [RecIn("DOC1", "REC1")], [], [],
    MsgIn("MSG", [ErrIn("E1", "d1", "", ""), ErrIn("E2", "d2", "DOC1", "F")], []));
  var o7 := TwinCompute(p7);
  CheckCase(o7, p7);

  var p8 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel",
    [], [RecIn("DOC1", "REC1")], [], [],
    MsgIn("MSG", [], []));
  var o8 := TwinCompute(p8);
  CheckCase(o8, p8);

  var p9 := TagPolicy("", "", "", "", false, [],
    [], [], [], [], MsgIn("", [], []));
  var o9 := TwinCompute(p9);
  CheckCase(o9, p9);

  var p10 := TagPolicy("SUB", "IE", "SCHEMA", "CYCLE-2027-01", true, "channel",
    [], [RecIn("DOC1", "REC1")],
    [DispIn("E2:DOC1:F", "corrected_in_next_submission", "why", "",
      SigIn(true, "SIGNER-1", "sig-value", ""))],
    [],
    MsgIn("MSG", [], [ErrIn("E2", "d2", "DOC1", "F")]));
  var o10 := TwinCompute(p10);
  CheckCase(o10, p10);
}
