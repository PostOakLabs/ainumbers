// Model of the eBAM acmt message-flow validator: request, acknowledgement and
// report sequencing, duplicate ids, unmatched requests and the resulting state.
// The input arrives as tagged raw values.

datatype Ty = T007 | T010 | T011 | T017 | T019 | Other(s: seq<char>)
datatype MaybeId = NoId | YesId(v: seq<char>)
datatype Msg = Msg(ty: Ty, id: seq<char>, accountId: seq<char>, ref: MaybeId)
datatype Role = ReqRole | AckRole | ReportRole | UnknownRole | NoRole
datatype Issue = IUnknown | IDuplicate | IOrphan | IAckNoPending
datatype Pending = Pending(id: seq<char>, ty: Ty, accountId: seq<char>, seqNo: int)
datatype MaybePending = NoPending | YesPending(p: Pending)
datatype Entry = Entry(seqNo: int, msgId: seq<char>, ty: Ty, role: Role, lbl: seq<char>,
                       accountId: seq<char>, valid: bool, expectsAck: bool,
                       refId: MaybeId, resolves: MaybeId)
datatype Err = Err(seqNo: int, msgId: seq<char>, issue: Issue, detail: seq<char>)
datatype Warn = Warn(seqNo: int, msgId: seq<char>, issue: Issue, detail: seq<char>)
datatype Orphan = Orphan(msgId: seq<char>, ty: Ty, accountId: seq<char>, seqNo: int)
datatype Acc = Acc(seen: seq<seq<char>>, pending: seq<Pending>, reqCount: int,
                   ackCount: int, reportCount: int, entries: seq<Entry>,
                   errors: seq<Err>, warnings: seq<Warn>)
datatype State = Empty | Invalid | PendingAck | ClosureConfirmed |
                ModificationConfirmed | OpeningConfirmed | ReportingOnly

datatype Out = Out(
  isValid: bool,
  acmtState: State,
  totalMessages: int,
  requestCount: int,
  ackCount: int,
  reportCount: int,
  orphanCount: int,
  errorCount: int,
  warningCount: int,
  validationErrors: seq<Err>,
  validationWarnings: seq<Warn>,
  orphanRequests: seq<Orphan>,
  messageSequence: seq<Entry>,
  tableVersion: seq<char>,
  tableSource: seq<char>,
  regulatoryBasis: seq<char>,
  piiNote: seq<char>,
  notLegalAdvice: seq<char>,
  outOfDomain: bool
)

// ---------------- branch-selection strings become an enum ----------------
function TyOf(s: seq<char>): Ty
{
  if s == "acmt.007" then T007
  else if s == "acmt.010" then T010
  else if s == "acmt.011" then T011
  else if s == "acmt.017" then T017
  else if s == "acmt.019" then T019
  else Other(s)
}

function RawLower(t: Ty): seq<char>
{
  match t {
    case T007 => "acmt.007"
    case T010 => "acmt.010"
    case T011 => "acmt.011"
    case T017 => "acmt.017"
    case T019 => "acmt.019"
    case Other(s) => s
  }
}

function MsgTypeString(t: Ty): seq<char>
{
  var s := RawLower(t);
  if s == "" then "UNKNOWN" else s
}

function IsKnown(t: Ty): bool
{
  match t {
    case Other(s) => false
    case T007 => true
    case T010 => true
    case T011 => true
    case T017 => true
    case T019 => true
  }
}

function IsReq(t: Ty): bool
{
  t == T007 || t == T011 || t == T017
}

function RoleOf(t: Ty): Role
{
  match t {
    case T007 => ReqRole
    case T010 => AckRole
    case T011 => ReqRole
    case T017 => ReqRole
    case T019 => ReportRole
    case Other(s) => UnknownRole
  }
}

function LabelOf(t: Ty): seq<char>
{
  match t {
    case T007 => "AccountOpeningRequest"
    case T010 => "AccountRequestAcknowledgement"
    case T011 => "AccountModificationRequest"
    case T017 => "AccountClosureRequest"
    case T019 => "AccountReport"
    case Other(s) => ""
  }
}

// ---------------- pending-map operations ----------------
function ContainsId(xs: seq<seq<char>>, id: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == id || ContainsId(xs[1..], id)
}

function FindPending(p: seq<Pending>, id: seq<char>): MaybePending
  decreases |p|
{
  if |p| == 0 then NoPending
  else if p[0].id == id then YesPending(p[0])
  else FindPending(p[1..], id)
}

function PutPending(p: seq<Pending>, e: Pending): seq<Pending>
  decreases |p|
{
  if |p| == 0 then [e]
  else if p[0].id == e.id then [e] + p[1..]
  else [p[0]] + PutPending(p[1..], e)
}

function DelPending(p: seq<Pending>, id: seq<char>): seq<Pending>
  decreases |p|
{
  if |p| == 0 then []
  else if p[0].id == id then p[1..]
  else [p[0]] + DelPending(p[1..], id)
}

// ---------------- one message step ----------------
// Names every plain JavaScript object already answers to. The tool keeps ids in
// plain objects, so these read as already seen and as pending.
predicate ProtoName(s: seq<char>)
{
  s == "constructor" || s == "toString" || s == "toLocaleString" || s == "valueOf" || s == "hasOwnProperty" || s == "isPrototypeOf" || s == "propertyIsEnumerable" || s == "__defineGetter__" || s == "__defineSetter__" || s == "__lookupGetter__" || s == "__lookupSetter__" || s == "__proto__"
}

function AckMatched(a: Acc, m: Msg): bool
{
  m.ref.YesId? && (FindPending(a.pending, m.ref.v).YesPending? || ProtoName(m.ref.v))
}

function AckPending(a: Acc, m: Msg): seq<Pending>
{
  if AckMatched(a, m) then DelPending(a.pending, m.ref.v) else a.pending
}

function AckResolves(a: Acc, m: Msg): MaybeId
{
  if AckMatched(a, m) then YesId(m.ref.v) else NoId
}

function AckWarnings(a: Acc, m: Msg, n: int, strict: bool): seq<Warn>
{
  if strict && m.ref.YesId? && !AckMatched(a, m) then
    a.warnings + [Warn(n, m.id, IAckNoPending,
      "acmt.010 references message ID not found in pending requests: " + m.ref.v)]
  else a.warnings
}

function Seen2(a: Acc, m: Msg): seq<seq<char>>
{
  if ContainsId(a.seen, m.id) then a.seen else a.seen + [m.id]
}

function DupErrs(a: Acc, m: Msg, n: int): seq<Err>
{
  if ContainsId(a.seen, m.id) || ProtoName(m.id) then
    a.errors + [Err(n, m.id, IDuplicate, "Message ID appears more than once: " + m.id)]
  else a.errors
}

function UnknownErr(n: int, m: Msg): Err
{
  // NB: the detail uses the RAW lowercased type (possibly ""), unlike the
  // message_sequence echo which applies `msg_type || "UNKNOWN"`.
  Err(n, m.id, IUnknown, "Unrecognised acmt message type: " + RawLower(m.ty))
}

function UnknownEntry(n: int, m: Msg): Entry
{
  Entry(n, m.id, m.ty, UnknownRole, "", m.accountId, false, false, NoId, NoId)
}

function KnownEntry(n: int, m: Msg, role: Role, exp: bool, refId: MaybeId, res: MaybeId): Entry
{
  Entry(n, m.id, m.ty, role, LabelOf(m.ty), m.accountId, true, exp, refId, res)
}

function Step(a: Acc, m: Msg, i: int, strict: bool): Acc
{
  var n := i + 1;
  if !IsKnown(m.ty) && ProtoName(RawLower(m.ty)) then
    Acc(Seen2(a, m), a.pending, a.reqCount, a.ackCount, a.reportCount,
        a.entries + [KnownEntry(n, m, NoRole, false, NoId, NoId)], DupErrs(a, m, n), a.warnings)
  else if !IsKnown(m.ty) then
    Acc(a.seen, a.pending, a.reqCount, a.ackCount, a.reportCount,
        a.entries + [UnknownEntry(n, m)], a.errors + [UnknownErr(n, m)], a.warnings)
  else if IsReq(m.ty) then
    Acc(Seen2(a, m), PutPending(a.pending, Pending(m.id, m.ty, m.accountId, n)),
        a.reqCount + 1, a.ackCount, a.reportCount,
        a.entries + [KnownEntry(n, m, ReqRole, true, NoId, NoId)],
        DupErrs(a, m, n), a.warnings)
  else if m.ty == T010 then
    Acc(Seen2(a, m), AckPending(a, m),
        a.reqCount, a.ackCount + 1, a.reportCount,
        a.entries + [KnownEntry(n, m, AckRole, false, m.ref, AckResolves(a, m))],
        DupErrs(a, m, n), AckWarnings(a, m, n, strict))
  else
    Acc(Seen2(a, m), a.pending,
        a.reqCount, a.ackCount, a.reportCount + 1,
        a.entries + [KnownEntry(n, m, ReportRole, false, NoId, NoId)],
        DupErrs(a, m, n), a.warnings)
}

function ProcessAux(strict: bool, msgs: seq<Msg>, i: int, a: Acc): Acc
  requires 0 <= i <= |msgs|
  decreases |msgs| - i
{
  if i >= |msgs| then a
  else ProcessAux(strict, msgs, i + 1, Step(a, msgs[i], i, strict))
}

function Process(strict: bool, msgs: seq<Msg>): Acc
{
  ProcessAux(strict, msgs, 0, Acc([], [], 0, 0, 0, [], [], []))
}

// ---------------- JS object-key enumeration for orphan requests ----------------
function AllDigits(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else (s[0] >= '0' && s[0] <= '9') && AllDigits(s[1..])
}

function IsIndexKey(s: seq<char>): bool
{
  |s| > 0 && |s| <= 10 && (|s| == 1 || s[0] != '0') && AllDigits(s) && DigitsVal(s, 0) < 4294967295
}

function DigitsVal(s: seq<char>, acc: int): int
  decreases |s|
{
  if |s| == 0 then acc else DigitsVal(s[1..], acc * 10 + (s[0] as int - '0' as int))
}

function IndexVal(s: seq<char>): int
{
  DigitsVal(s, 0)
}

function InsertIndex(e: Pending, xs: seq<Pending>): seq<Pending>
  decreases |xs|
{
  if |xs| == 0 then [e]
  else if !IsIndexKey(xs[0].id) || IndexVal(e.id) < IndexVal(xs[0].id) then [e] + xs
  else [xs[0]] + InsertIndex(e, xs[1..])
}

function IndexPart(p: seq<Pending>): seq<Pending>
  decreases |p|
{
  if |p| == 0 then []
  else if IsIndexKey(p[0].id) then InsertIndex(p[0], IndexPart(p[1..]))
  else IndexPart(p[1..])
}

function NonIndexPart(p: seq<Pending>): seq<Pending>
  decreases |p|
{
  if |p| == 0 then []
  else if IsIndexKey(p[0].id) then NonIndexPart(p[1..])
  else [p[0]] + NonIndexPart(p[1..])
}

function PendingOrder(p: seq<Pending>): seq<Pending>
{
  IndexPart(p) + NonIndexPart(p)
}

function OrphansOf(p: seq<Pending>): seq<Orphan>
  decreases |p|
{
  if |p| == 0 then []
  else [Orphan(p[0].id, p[0].ty, p[0].accountId, p[0].seqNo)] + OrphansOf(p[1..])
}

function OrphanErrs(p: seq<Pending>): seq<Err>
  decreases |p|
{
  if |p| == 0 then []
  else [Err(p[0].seqNo, p[0].id, IOrphan,
       MsgTypeString(p[0].ty) + " has no acmt.010 acknowledgement in the provided message set.")]
       + OrphanErrs(p[1..])
}

// ---------------- pure projections of the final state ----------------
function FinalPending(strict: bool, msgs: seq<Msg>): seq<Pending>
{
  PendingOrder(Process(strict, msgs).pending)
}

function OrphanList(strict: bool, msgs: seq<Msg>): seq<Orphan>
{
  OrphansOf(FinalPending(strict, msgs))
}

function OrphanErrList(strict: bool, msgs: seq<Msg>): seq<Err>
{
  OrphanErrs(FinalPending(strict, msgs))
}

function Errors(strict: bool, msgs: seq<Msg>): seq<Err>
{
  Process(strict, msgs).errors + OrphanErrList(strict, msgs)
}

function Warnings(strict: bool, msgs: seq<Msg>): seq<Warn>
{
  Process(strict, msgs).warnings
}

function Entries(strict: bool, msgs: seq<Msg>): seq<Entry>
{
  Process(strict, msgs).entries
}

function ReqCount(strict: bool, msgs: seq<Msg>): int { Process(strict, msgs).reqCount }
function AckCount(strict: bool, msgs: seq<Msg>): int { Process(strict, msgs).ackCount }
function ReportCount(strict: bool, msgs: seq<Msg>): int { Process(strict, msgs).reportCount }
function ErrCount(strict: bool, msgs: seq<Msg>): int { |Errors(strict, msgs)| }
function WarnCount(strict: bool, msgs: seq<Msg>): int { |Warnings(strict, msgs)| }
function OrphanCount(strict: bool, msgs: seq<Msg>): int { |OrphanList(strict, msgs)| }
function IsValid(strict: bool, msgs: seq<Msg>): bool { ErrCount(strict, msgs) == 0 }

function HasTy(es: seq<Entry>, t: Ty): bool
  decreases |es|
{
  if |es| == 0 then false else es[0].ty == t || HasTy(es[1..], t)
}

function LastRole(es: seq<Entry>): Role
{
  if |es| == 0 then UnknownRole else es[|es| - 1].role
}

function AState(strict: bool, msgs: seq<Msg>): State
{
  var es := Entries(strict, msgs);
  if |msgs| == 0 then Empty
  else if !IsValid(strict, msgs) then Invalid
  else if OrphanCount(strict, msgs) > 0 then PendingAck
  else if LastRole(es) == ReqRole then PendingAck
  else if HasTy(es, T017) then ClosureConfirmed
  else if HasTy(es, T011) then ModificationConfirmed
  else if HasTy(es, T007) then OpeningConfirmed
  else ReportingOnly
}

function TableVersion(): seq<char> { "CGI-MP-EBAM-2023" }
function TableSource(): seq<char> { "CGI-MP eBAM Usage Guide 2023 v1.0; ISO 20022 acmt message catalogue (acmt.007.001.06 / acmt.010.001.04 / acmt.011.001.07 / acmt.017.001.05 / acmt.019.001.07); SWIFT eBAM SLA guidelines 2023" }
function RegulatoryBasis(): seq<char> { "CGI-MP eBAM Usage Guide 2023: acmt.007 AccountOpeningRequest / acmt.010 AccountRequestAcknowledgement / acmt.011 AccountModificationRequest / acmt.017 AccountClosureRequest / acmt.019 AccountReport state-machine. Each REQUEST must be followed by an ACK (acmt.010); REPORT (acmt.019) is permitted at any point. Gated chain routes on /acmt_state." }
function PiiNote(): seq<char> { "ZERO PII: message type codes, sequence numbers, account identifiers (synthetic/structural), and state machine fields only. No account holder, signatory, or personal data enters this kernel." }
function NotLegalAdvice(): seq<char> { "Not legal or compliance advice. eBAM flow validation requires review by qualified treasury operations staff and the account servicer." }

// strict_order is read only by AckWarnings, the sole contributor to Warnings;
// ---------------- raw tagged input ----------------
// A field is falsy, a string, or some other truthy value.
datatype V = Falsy | Str(s: seq<char>) | Odd
datatype RawMsg = RawMsg(mtype: V, mid: V, account: V, ref: V)
datatype Raw = Raw(strictIsFalse: bool, items: seq<RawMsg>)

function natStr(n: nat): seq<char>
  decreases n
{
  var d := ["0123456789"[n % 10]];
  if n < 10 then d else natStr(n / 10) + d
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

function TextOr(v: V, d: seq<char>): seq<char>
{
  if v.Str? && |v.s| > 0 then v.s else d
}

function MsgOf(x: RawMsg, i: nat): Msg
{
  Msg(TyOf(Lower(TextOr(x.mtype, ""))), TextOr(x.mid, "msg_" + natStr(i)), TextOr(x.account, "UNKNOWN"), if x.ref.Str? && |x.ref.s| > 0 then YesId(x.ref.s) else NoId)
}

function MsgsOf(r: Raw): seq<Msg>
{
  seq(|r.items|, i requires 0 <= i < |r.items| => MsgOf(r.items[i], i))
}

predicate StrictOf(r: Raw)
{
  !r.strictIsFalse
}

// Shapes outside the model: a non-text truthy field (echoed or thrown on by the
// tool), a type with non-ASCII letters (lowercasing), and the key "__proto__".
predicate OutsideMsg(x: RawMsg)
{
  x.mtype.Odd? || x.mid.Odd? || x.account.Odd? || x.ref.Odd? ||
  (x.mtype.Str? && exists j :: 0 <= j < |x.mtype.s| && x.mtype.s[j] as int >= 128) ||
  (x.mid.Str? && x.mid.s == "__proto__") || (x.ref.Str? && x.ref.s == "__proto__")
}

predicate Outside(r: Raw)
{
  exists i :: 0 <= i < |r.items| && OutsideMsg(r.items[i])
}

lemma StepStrictCore(a: Acc, m: Msg, i: int)
  ensures Step(a, m, i, false).seen == Step(a, m, i, true).seen
  ensures Step(a, m, i, false).pending == Step(a, m, i, true).pending
  ensures Step(a, m, i, false).reqCount == Step(a, m, i, true).reqCount
  ensures Step(a, m, i, false).ackCount == Step(a, m, i, true).ackCount
  ensures Step(a, m, i, false).reportCount == Step(a, m, i, true).reportCount
  ensures Step(a, m, i, false).entries == Step(a, m, i, true).entries
  ensures Step(a, m, i, false).errors == Step(a, m, i, true).errors
{
}

method TwinCompute(r: Raw) returns (o: Out)
  ensures o.isValid == IsValid(StrictOf(r), MsgsOf(r))
  ensures o.acmtState == AState(StrictOf(r), MsgsOf(r))
  ensures o.totalMessages == |MsgsOf(r)|
  ensures o.requestCount == ReqCount(StrictOf(r), MsgsOf(r))
  ensures o.ackCount == AckCount(StrictOf(r), MsgsOf(r))
  ensures o.reportCount == ReportCount(StrictOf(r), MsgsOf(r))
  ensures o.orphanCount == OrphanCount(StrictOf(r), MsgsOf(r))
  ensures o.errorCount == ErrCount(StrictOf(r), MsgsOf(r))
  ensures o.warningCount == WarnCount(StrictOf(r), MsgsOf(r))
  ensures o.validationErrors == Errors(StrictOf(r), MsgsOf(r))
  ensures o.validationWarnings == Warnings(StrictOf(r), MsgsOf(r))
  ensures o.orphanRequests == OrphanList(StrictOf(r), MsgsOf(r))
  ensures o.messageSequence == Entries(StrictOf(r), MsgsOf(r))
  ensures o.tableVersion == TableVersion()
  ensures o.tableSource == TableSource()
  ensures o.regulatoryBasis == RegulatoryBasis()
  ensures o.piiNote == PiiNote()
  ensures o.notLegalAdvice == NotLegalAdvice()
  ensures o.isValid <==> o.errorCount == 0
{
  var strict := StrictOf(r);
  var msgs := MsgsOf(r);
  o := Out(IsValid(strict, msgs), AState(strict, msgs), |msgs|,
           ReqCount(strict, msgs), AckCount(strict, msgs), ReportCount(strict, msgs),
           OrphanCount(strict, msgs), ErrCount(strict, msgs), WarnCount(strict, msgs),
           Errors(strict, msgs), Warnings(strict, msgs), OrphanList(strict, msgs),
           Entries(strict, msgs), TableVersion(), TableSource(), RegulatoryBasis(),
           PiiNote(), NotLegalAdvice(), Outside(r));
}

method TwinComputeFull(r: Raw) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: Raw)
{
  var o := TwinCompute(r);
  assert o.isValid == IsValid(StrictOf(r), MsgsOf(r));
  assert o.acmtState == AState(StrictOf(r), MsgsOf(r));
  assert o.totalMessages == |MsgsOf(r)|;
  assert o.requestCount == ReqCount(StrictOf(r), MsgsOf(r));
  assert o.ackCount == AckCount(StrictOf(r), MsgsOf(r));
  assert o.reportCount == ReportCount(StrictOf(r), MsgsOf(r));
  assert o.orphanCount == OrphanCount(StrictOf(r), MsgsOf(r));
  assert o.errorCount == ErrCount(StrictOf(r), MsgsOf(r));
  assert o.warningCount == WarnCount(StrictOf(r), MsgsOf(r));
  assert o.validationErrors == Errors(StrictOf(r), MsgsOf(r));
  assert o.validationWarnings == Warnings(StrictOf(r), MsgsOf(r));
  assert o.orphanRequests == OrphanList(StrictOf(r), MsgsOf(r));
  assert o.messageSequence == Entries(StrictOf(r), MsgsOf(r));
  assert o.tableVersion == TableVersion();
  assert o.tableSource == TableSource();
  assert o.regulatoryBasis == RegulatoryBasis();
  assert o.piiNote == PiiNote();
  assert o.notLegalAdvice == NotLegalAdvice();
  assert o.isValid <==> o.errorCount == 0;
}

method ConcreteConsumer()
{
  // request + matching ack: valid, opening confirmed
  var i1 := Raw(false, [RawMsg(Str("acmt.007"), Str("m0"), Str("ACC1"), Falsy), RawMsg(Str("acmt.010"), Str("a1"), Str("ACC1"), Str("m0"))]);
  assert Lower("acmt.007") == "acmt.007" && Lower("acmt.010") == "acmt.010";
  assert MsgsOf(i1) == [Msg(T007, "m0", "ACC1", NoId), Msg(T010, "a1", "ACC1", YesId("m0"))];
  var ms := MsgsOf(i1);
  var s0 := Acc([], [], 0, 0, 0, [], [], []);
  var s1 := Step(s0, ms[0], 0, true);
  var s2 := Step(s1, ms[1], 1, true);
  assert !ProtoName("m0") && !ProtoName("a1");
  assert s1.reqCount == 1 && s1.seen == ["m0"] && s1.errors == [];
  assert s2.ackCount == 1 && s2.reqCount == 1 && s2.reportCount == 0 && s2.errors == [] && s2.warnings == [] && s2.pending == [];
  assert ProcessAux(true, ms, 2, s2) == s2;
  assert ProcessAux(true, ms, 1, s1) == s2;
  assert Process(true, ms) == s2;
  assert s2.entries == [KnownEntry(1, ms[0], ReqRole, true, NoId, NoId), KnownEntry(2, ms[1], AckRole, false, YesId("m0"), YesId("m0"))];
  assert FinalPending(true, ms) == PendingOrder(s2.pending);
  assert Errors(true, ms) == [];
  assert OrphanList(true, ms) == [];
  assert s2.entries[1..] == [s2.entries[1]] && s2.entries[1..][1..] == [];
  assert !HasTy(s2.entries[1..][1..], T017) && !HasTy(s2.entries[1..][1..], T011);
  assert !HasTy(s2.entries[1..], T017) && !HasTy(s2.entries[1..], T011);
  assert !HasTy(s2.entries, T017) && !HasTy(s2.entries, T011);
  var o := TwinCompute(i1);
  assert o.isValid;
  assert o.acmtState == OpeningConfirmed;
  assert o.totalMessages == 2;
  assert o.requestCount == 1;
  assert o.ackCount == 1;
  assert o.reportCount == 0;
  assert o.orphanCount == 0;
  assert o.errorCount == 0;
  assert o.warningCount == 0;
  assert o.orphanRequests == [];
  assert o.validationErrors == [];
  assert o.validationWarnings == [];
  assert LastRole(o.messageSequence) == AckRole;

  // unmatched ack in strict mode: warning only (but the request stays orphaned)
  var i2 := Raw(false, [RawMsg(Str("acmt.011"), Str("m1"), Str("ACC2"), Falsy), RawMsg(Str("acmt.010"), Str("a1"), Str("ACC2"), Str("ghost"))]);
  assert Lower("acmt.011") == "acmt.011" && Lower("acmt.010") == "acmt.010";
  assert MsgsOf(i2) == [Msg(T011, "m1", "ACC2", NoId), Msg(T010, "a1", "ACC2", YesId("ghost"))];
  var ns := MsgsOf(i2);
  var u1 := Step(s0, ns[0], 0, true);
  var u2 := Step(u1, ns[1], 1, true);
  assert !ProtoName("m1") && !ProtoName("a1") && !ProtoName("ghost");
  assert u1.pending == [Pending("m1", T011, "ACC2", 1)] && u1.errors == [] && u1.warnings == [];
  assert !AckMatched(u1, ns[1]);
  assert u2.pending == u1.pending && u2.errors == [] && |u2.warnings| == 1;
  assert ProcessAux(true, ns, 2, u2) == u2;
  assert ProcessAux(true, ns, 1, u1) == u2;
  assert Process(true, ns) == u2;
  assert !IsIndexKey("m1");
  assert FinalPending(true, ns) == PendingOrder(u2.pending);
  assert u2.pending[1..] == [];
  assert IndexPart(u2.pending) == [];
  assert NonIndexPart(u2.pending) == u2.pending;
  assert PendingOrder(u2.pending) == u2.pending;
  assert |OrphansOf(u2.pending)| == 1;
  assert |OrphanErrs(u2.pending)| == 1;
  assert |OrphanList(true, ns)| == 1;
  assert |Errors(true, ns)| == 1;
  assert |Warnings(true, ns)| == 1;
  var r := TwinCompute(i2);
  assert !r.isValid;
  assert r.acmtState == Invalid;
  assert r.orphanCount == 1;
  assert r.errorCount == 1;
  assert r.warningCount == 1;

  // empty input
  var i3 := Raw(true, []);
  assert MsgsOf(i3) == [];
  var e := TwinCompute(i3);
  assert e.acmtState == Empty;
  assert e.isValid;
  assert e.totalMessages == 0;
  assert e.messageSequence == [];
  assert e.validationErrors == [];

  // unknown type: one error, no counters
  var i4 := Raw(false, [RawMsg(Falsy, Falsy, Falsy, Falsy)]);
  assert natStr(0) == "0";
  assert Lower("") == "";
  assert TextOr(Falsy, "") == "" && TyOf("") == Other("");
  assert |MsgsOf(i4)| == 1 && MsgsOf(i4)[0] == MsgOf(i4.items[0], 0);
  assert MsgOf(i4.items[0], 0) == Msg(Other(""), "msg_0", "UNKNOWN", NoId);
  assert MsgsOf(i4) == [Msg(Other(""), "msg_0", "UNKNOWN", NoId)];
  var ks := MsgsOf(i4);
  var w1 := Step(s0, ks[0], 0, true);
  assert RawLower(Other("")) == "";
  assert !IsKnown(Other("")) && !ProtoName("");
  assert w1.errors == [UnknownErr(1, ks[0])] && w1.reqCount == 0 && w1.ackCount == 0 && w1.reportCount == 0 && w1.pending == [] && w1.warnings == [];
  assert ProcessAux(true, ks, 1, w1) == w1;
  assert Process(true, ks) == w1;
  assert FinalPending(true, ks) == PendingOrder([]);
  assert PendingOrder([]) == [] && OrphanErrs([]) == [];
  assert |Errors(true, ks)| == 1;
  var u := TwinCompute(i4);
  assert !u.isValid;
  assert u.acmtState == Invalid;
  assert u.requestCount == 0;
  assert u.ackCount == 0;
  assert u.reportCount == 0;
  assert u.errorCount == 1;
  assert u.messageSequence == [Entry(1, "msg_0", Other(""), UnknownRole, "", "UNKNOWN", false, false, NoId, NoId)];
}
