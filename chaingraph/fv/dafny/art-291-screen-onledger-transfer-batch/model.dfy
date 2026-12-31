// Integer-only Dafny model of the batch pre-commit sanctions and purpose-code
// screen for a shared-ledger transfer batch.
//
// Exact integers, booleans, strings, sequences and datatypes only. No real, no
// floating point, no verification escapes.
//
// Architecture. The driver is a pure converter: it tags each raw JSON slot,
// turns transfer elements and flagged-name lists into Dafny sequences, calls
// TwinComputeFull once, and shapes the returned Out into output_payload. Every
// default, trim, case fold, list filter, hit match, status decision, coverage
// gap message and profile default is decided here.
//
// Contract style. TwinCompute carries tight behavioural postconditions only:
// relations to inputs, branch conditions and relations between result fields.
// No result.field == PureWrapper(...) clauses. AssertSpec calls TwinCompute and
// re-asserts every clause, so each clause is load-bearing. Witness lemmas state
// concrete outcomes.

// ---------------------------------------------------------------------------
// Datatypes
// ---------------------------------------------------------------------------

// Raw name slot: a JSON string, an absent/null slot, or another value.
datatype NameSlot = NameAbsent | NameStr(s: string) | NameOther

// Raw purpose_code slot: a JSON string or any other value (strict membership
// against the enum is false for every non-string).
datatype PurposeSlot = PurStr(s: string) | PurOther

// One element of pp.transfers: a non-null object with its three fields, null,
// or another primitive.
datatype ElIn = ElObj(orig: NameSlot, benef: NameSlot, purpose: PurposeSlot) | ElNull | ElOther

// Raw pp.profile slot. Truthiness is decided here, not in the driver.
datatype ProfileSlot = ProfAbsent | ProfStr(s: string) | ProfBool(b: bool) | ProfNum(isZero: bool) | ProfObj

// Decided raw input of a screen call.
datatype RawIn = RawIn(
  transfersArr: bool,
  els: seq<ElIn>,
  namesArr: bool,
  flaggedNames: seq<NameSlot>,
  profile: ProfileSlot
)

datatype Hit = Hit(field: string, value: string)

datatype Row = Row(
  index: int,
  status: string,
  hits: seq<Hit>,
  purposeCodeOk: bool
)

datatype Out = Out(
  perTransfer: seq<Row>,
  batchClean: bool,
  coverageGaps: seq<string>,
  profile: string,
  transferCount: int
)

// ---------------------------------------------------------------------------
// Fixed text
// ---------------------------------------------------------------------------

const PROFILE_NAME: string := "sli-batch-screen-v1"
const GAP_NAMES: string := "screening_lists_meta.flagged_names not supplied; sanctions coverage is a gap for this batch."
const GAP_EMPTY: string := "transfers[] is empty; nothing to screen."
const HIT_ORIGINATOR: string := "originator"
const HIT_BENEFICIARY: string := "beneficiary"

// ---------------------------------------------------------------------------
// String primitives: ECMAScript trim and ASCII case fold
// ---------------------------------------------------------------------------

function IsJsSpace(c: char): bool {
  (c as int) == 0x09 || (c as int) == 0x0A || (c as int) == 0x0B ||
  (c as int) == 0x0C || (c as int) == 0x0D || (c as int) == 0x20 ||
  (c as int) == 0xA0 || (c as int) == 0x1680 ||
  (0x2000 <= (c as int) && (c as int) <= 0x200A) ||
  (c as int) == 0x2028 || (c as int) == 0x2029 ||
  (c as int) == 0x202F || (c as int) == 0x205F ||
  (c as int) == 0x3000 || (c as int) == 0xFEFF
}

function {:fuel 64} TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function {:fuel 64} TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function {:fuel 64} Trim(s: string): string {
  TrimLeft(TrimRight(s))
}

function LowerChar(c: char): char {
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else c
}

function LowerAscii(s: string): string {
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

// Kernel normalizeName on a string: trim, then lowercase.
function {:fuel 64} Normalize(s: string): string {
  LowerAscii(Trim(s))
}

function {:fuel 24} IsAscii(s: string): bool
  decreases |s|
{
  if |s| == 0 then true
  else (s[0] as int) < 128 && IsAscii(s[1..])
}

// ---------------------------------------------------------------------------
// Slot accessors and decisions
// ---------------------------------------------------------------------------

function OrigOf(e: ElIn): NameSlot {
  match e
  case ElObj(o, b, p) => o
  case ElNull => NameAbsent
  case ElOther => NameAbsent
}

function BenefOf(e: ElIn): NameSlot {
  match e
  case ElObj(o, b, p) => b
  case ElNull => NameAbsent
  case ElOther => NameAbsent
}

function PurposeOf(e: ElIn): PurposeSlot {
  match e
  case ElObj(o, b, p) => p
  case ElNull => PurOther
  case ElOther => PurOther
}

// Raw string carried by a name slot; absent and other slots are unused here
// because only string slots can match a flagged name.
function RawName(n: NameSlot): string {
  match n
  case NameStr(s) => s
  case _ => ""
}

function NormName(n: NameSlot): string {
  match n
  case NameStr(s) => Normalize(s)
  case _ => ""
}

// Strict membership in the purpose-code enum.
function PurposeOk(p: PurposeSlot): bool {
  match p
  case PurStr(s) =>
    s == "SALA" || s == "SUPP" || s == "TRAD" || s == "INTC" || s == "GDDS" ||
    s == "SVCS" || s == "TAXS" || s == "DIVI" || s == "LOAN"
  case PurOther => false
}

function {:fuel 40} ContainsStr(names: seq<string>, x: string): bool
  decreases |names|
{
  if |names| == 0 then false
  else if names[0] == x then true
  else ContainsStr(names[1..], x)
}

// flagged_names.map(normalizeName).filter(Boolean), in order.
function {:fuel 40} NormNames(ns: seq<NameSlot>): seq<string>
  decreases |ns|
{
  if |ns| == 0 then []
  else
    var t := NormName(ns[0]);
    if |t| > 0 then [t] + NormNames(ns[1..]) else NormNames(ns[1..])
}

// Membership in the normalized, non-empty filtered list equals membership of
// some raw list entry's normalized text, for any non-empty probe text.
lemma NormNamesMembers(ns: seq<NameSlot>, x: string)
  requires |x| > 0
  ensures ContainsStr(NormNames(ns), x) <==>
    (exists j {:trigger ns[j]} :: (0 <= j < |ns| &&
      (match ns[j] case NameStr(t) => Normalize(t) == x case _ => false)))
  decreases |ns|
{
  if |ns| == 0 {
  } else {
    var head := ns[0];
    var rest := ns[1..];
    var fnRest := NormNames(rest);
    NormNamesMembers(rest, x);
    match head {
      case NameStr(u) =>
        var t := Normalize(u);
        if |t| > 0 {
          assert NormNames(ns) == [t] + fnRest;
          assert ([t] + fnRest)[0] == t;
          assert ([t] + fnRest)[1..] == fnRest;
          assert ContainsStr([t] + fnRest, x) == (t == x || ContainsStr(fnRest, x));
          if t == x {
            assert ContainsStr([t] + fnRest, x);
            assert (exists j {:trigger ns[j]} :: (0 <= j < |ns| &&
              (match ns[j] case NameStr(v) => Normalize(v) == x case _ => false)));
          } else {
            assert (exists j {:trigger ns[j]} :: (0 <= j < |ns| &&
              (match ns[j] case NameStr(v) => Normalize(v) == x case _ => false))) <==>
              (exists j {:trigger rest[j]} :: (0 <= j < |rest| &&
              (match rest[j] case NameStr(v) => Normalize(v) == x case _ => false)));
          }
        } else {
          assert NormNames(ns) == fnRest;
          assert t != x;
          assert !(match head case NameStr(v) => Normalize(v) == x case _ => false);
          assert (exists j {:trigger ns[j]} :: (0 <= j < |ns| &&
            (match ns[j] case NameStr(v) => Normalize(v) == x case _ => false))) <==>
            (exists j {:trigger rest[j]} :: (0 <= j < |rest| &&
            (match rest[j] case NameStr(v) => Normalize(v) == x case _ => false)));
        }
      case NameAbsent =>
        assert NormNames(ns) == fnRest;
        assert !(match head case NameStr(v) => Normalize(v) == x case _ => false);
        assert (exists j {:trigger ns[j]} :: (0 <= j < |ns| &&
          (match ns[j] case NameStr(v) => Normalize(v) == x case _ => false))) <==>
          (exists j {:trigger rest[j]} :: (0 <= j < |rest| &&
          (match rest[j] case NameStr(v) => Normalize(v) == x case _ => false)));
      case NameOther =>
        assert NormNames(ns) == fnRest;
        assert !(match head case NameStr(v) => Normalize(v) == x case _ => false);
        assert (exists j {:trigger ns[j]} :: (0 <= j < |ns| &&
          (match ns[j] case NameStr(v) => Normalize(v) == x case _ => false))) <==>
          (exists j {:trigger rest[j]} :: (0 <= j < |rest| &&
          (match rest[j] case NameStr(v) => Normalize(v) == x case _ => false)));
    }
  }
}

// One per-transfer row: hits are tested in originator-then-beneficiary order,
// and only when a flagged-name list was supplied (namesArr).
function {:fuel 16} RowOf(i: int, e: ElIn, namesArr: bool, names: seq<string>): Row {
  var ok := PurposeOk(PurposeOf(e));
  var origN := NormName(OrigOf(e));
  var benefN := NormName(BenefOf(e));
  var hits :=
    if namesArr then
      (if |origN| > 0 && ContainsStr(names, origN) then [Hit(HIT_ORIGINATOR, RawName(OrigOf(e)))] else [])
      + (if |benefN| > 0 && ContainsStr(names, benefN) then [Hit(HIT_BENEFICIARY, RawName(BenefOf(e)))] else [])
    else [];
  Row(
    i,
    (if |hits| > 0 then "hit" else if !ok then "flagged_purpose_code" else "clean"),
    hits,
    ok
  )
}

function {:opaque} RowsFrom(es: seq<ElIn>, namesArr: bool, names: seq<string>, i: nat): seq<Row>
  ensures |RowsFrom(es, namesArr, names, i)| == |es|
  ensures forall k {:trigger RowsFrom(es, namesArr, names, i)[k]} :: 0 <= k < |es| ==> RowsFrom(es, namesArr, names, i)[k] == RowOf(i + k, es[k], namesArr, names)
  decreases |es|
{
  if |es| == 0 then []
  else [RowOf(i, es[0], namesArr, names)] + RowsFrom(es[1..], namesArr, names, i + 1)
}

function {:fuel 40} AllClean(rows: seq<Row>): bool
  decreases |rows|
{
  if |rows| == 0 then true
  else rows[0].status == "clean" && AllClean(rows[1..])
}

function GapsOf(namesArr: bool, count: int): seq<string> {
  (if !namesArr then [GAP_NAMES] else []) + (if count == 0 then [GAP_EMPTY] else [])
}

function ProfileTruthy(p: ProfileSlot): bool {
  match p
  case ProfAbsent => false
  case ProfStr(s) => |s| > 0
  case ProfBool(b) => b
  case ProfNum(isZero) => !isZero
  case ProfObj => true
}

// pp.profile || PROFILE_NAME, for every slot that is inside the model domain.
function EffectiveProfile(p: ProfileSlot): string {
  if ProfileTruthy(p) then (match p case ProfStr(s) => s case _ => PROFILE_NAME) else PROFILE_NAME
}

// ---------------------------------------------------------------------------
// Outside-domain guard. Shapes the model cannot reproduce exactly:
// - a transfer element that is a non-null primitive,
// - a nonzero/zero primitive originator or beneficiary, or a non-ASCII name
//   (JS toLowerCase folds non-ASCII case; the model folds ASCII only),
// - a flagged_name element that is neither a string nor null/undefined, or a
//   non-ASCII flagged name,
// - a truthy non-string profile (it would be echoed as a non-string).
// ---------------------------------------------------------------------------

function NameSupported(n: NameSlot): bool {
  match n
  case NameAbsent => true
  case NameStr(s) => IsAscii(s)
  case NameOther => false
}

function ElSupported(e: ElIn): bool {
  match e
  case ElObj(o, b, p) => NameSupported(o) && NameSupported(b)
  case ElNull => true
  case ElOther => false
}

function {:fuel 64} AllElsSupported(es: seq<ElIn>): bool
  decreases |es|
{
  if |es| == 0 then true
  else ElSupported(es[0]) && AllElsSupported(es[1..])
}

function {:fuel 64} AllNamesSupported(ns: seq<NameSlot>): bool
  decreases |ns|
{
  if |ns| == 0 then true
  else NameSupported(ns[0]) && AllNamesSupported(ns[1..])
}

function ProfileSupported(p: ProfileSlot): bool {
  match p
  case ProfBool(b) => !b
  case ProfNum(isZero) => isZero
  case ProfObj => false
  case _ => true
}

function Outside(r: RawIn): bool {
  !AllElsSupported(r.els) || !AllNamesSupported(r.flaggedNames) || !ProfileSupported(r.profile)
}

// ---------------------------------------------------------------------------
// Scored method. TwinCompute owns the behavioural contract.
// ---------------------------------------------------------------------------

method TwinCompute(r: RawIn) returns (o: Out)
  ensures o.transferCount == (if r.transfersArr then |r.els| else 0)
  ensures |o.perTransfer| == o.transferCount
  ensures o.batchClean <==> (|o.coverageGaps| == 0 && AllClean(o.perTransfer))
  ensures !r.namesArr && o.transferCount > 0 ==> o.coverageGaps == [GAP_NAMES]
  ensures !r.namesArr && o.transferCount == 0 ==> o.coverageGaps == [GAP_NAMES, GAP_EMPTY]
  ensures r.namesArr && o.transferCount > 0 ==> o.coverageGaps == []
  ensures r.namesArr && o.transferCount == 0 ==> o.coverageGaps == [GAP_EMPTY]
  ensures r.profile.ProfStr? && |r.profile.s| > 0 ==> o.profile == r.profile.s
  ensures !(r.profile.ProfStr? && |r.profile.s| > 0) ==> o.profile == PROFILE_NAME
  ensures forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: (o.perTransfer[k].status == "hit") <==> (|o.perTransfer[k].hits| > 0)
  ensures forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: (o.perTransfer[k].status == "flagged_purpose_code") <==> (|o.perTransfer[k].hits| == 0 && !o.perTransfer[k].purposeCodeOk)
  ensures forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: (o.perTransfer[k].status == "clean") <==> (|o.perTransfer[k].hits| == 0 && o.perTransfer[k].purposeCodeOk)
  ensures forall k {:trigger o.perTransfer[k], o.perTransfer[k].hits} :: 0 <= k < |o.perTransfer| && |o.perTransfer[k].hits| > 1 ==> o.perTransfer[k].hits[0].field == HIT_ORIGINATOR && o.perTransfer[k].hits[1].field == HIT_BENEFICIARY
  ensures forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: o.perTransfer[k].index == k
  ensures forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: o.perTransfer[k].purposeCodeOk <==> (r.transfersArr && (match r.els[k] case ElObj(_, _, PurStr(s)) => s == "SALA" || s == "SUPP" || s == "TRAD" || s == "INTC" || s == "GDDS" || s == "SVCS" || s == "TAXS" || s == "DIVI" || s == "LOAN" case _ => false))
  ensures forall k {:trigger o.perTransfer[k], o.perTransfer[k].hits} | 0 <= k < |o.perTransfer| :: (exists i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_ORIGINATOR) <==> (r.namesArr && (match r.els[k] case ElObj(o, _, _) => (match o case NameStr(s) => |Normalize(s)| > 0 && (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| && (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false)) case _ => false) case _ => false))
  ensures forall k {:trigger o.perTransfer[k], o.perTransfer[k].hits} | 0 <= k < |o.perTransfer| :: (exists i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_BENEFICIARY) <==> (r.namesArr && (match r.els[k] case ElObj(_, b, _) => (match b case NameStr(s) => |Normalize(s)| > 0 && (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| && (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false)) case _ => false) case _ => false))
  ensures forall k {:trigger o.perTransfer[k], o.perTransfer[k].hits} | 0 <= k < |o.perTransfer| :: forall i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| ==> ((o.perTransfer[k].hits[i].field == HIT_ORIGINATOR && (match r.els[k] case ElObj(NameStr(s), _, _) => o.perTransfer[k].hits[i].value == s case _ => false)) || (o.perTransfer[k].hits[i].field == HIT_BENEFICIARY && (match r.els[k] case ElObj(_, NameStr(s), _) => o.perTransfer[k].hits[i].value == s case _ => false)))
  ensures forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: (forall i, j {:trigger o.perTransfer[k].hits[i], o.perTransfer[k].hits[j]} | 0 <= i < |o.perTransfer[k].hits| && 0 <= j < |o.perTransfer[k].hits| :: o.perTransfer[k].hits[i].field == o.perTransfer[k].hits[j].field ==> i == j)
{
  var eff := if r.transfersArr then r.els else [];
  var names := if r.namesArr then NormNames(r.flaggedNames) else [];
  var rows := RowsFrom(eff, r.namesArr, names, 0);
  var gaps := GapsOf(r.namesArr, |eff|);
  o := Out(rows, |gaps| == 0 && AllClean(rows), gaps, EffectiveProfile(r.profile), |eff|);
  forall k | 0 <= k < |rows|
    ensures 0 <= k < |o.perTransfer| ==> o.perTransfer[k] == RowOf(k, eff[k], r.namesArr, names)
  {
  }
  forall k | 0 <= k < |o.perTransfer|
    ensures o.perTransfer[k].index == k
    ensures o.perTransfer[k].purposeCodeOk <==>
      (r.transfersArr && (match r.els[k]
        case ElObj(_, _, PurStr(s)) =>
          s == "SALA" || s == "SUPP" || s == "TRAD" || s == "INTC" || s == "GDDS" ||
          s == "SVCS" || s == "TAXS" || s == "DIVI" || s == "LOAN"
        case _ => false))
    ensures (exists i :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_ORIGINATOR) <==>
      (r.namesArr && (match r.els[k]
        case ElObj(o, _, _) => (match o
          case NameStr(s) => |Normalize(s)| > 0 &&
            (exists j :: 0 <= j < |r.flaggedNames| &&
              (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
          case _ => false)
        case _ => false))
    ensures (exists i :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_BENEFICIARY) <==>
      (r.namesArr && (match r.els[k]
        case ElObj(_, b, _) => (match b
          case NameStr(s) => |Normalize(s)| > 0 &&
            (exists j :: 0 <= j < |r.flaggedNames| &&
              (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
          case _ => false)
        case _ => false))
    ensures forall i :: 0 <= i < |o.perTransfer[k].hits| ==>
      ((o.perTransfer[k].hits[i].field == HIT_ORIGINATOR &&
        (match r.els[k] case ElObj(NameStr(s), _, _) => o.perTransfer[k].hits[i].value == s case _ => false)) ||
       (o.perTransfer[k].hits[i].field == HIT_BENEFICIARY &&
        (match r.els[k] case ElObj(_, NameStr(s), _) => o.perTransfer[k].hits[i].value == s case _ => false)))
    ensures forall i, j | 0 <= i < |o.perTransfer[k].hits| && 0 <= j < |o.perTransfer[k].hits| ::
      o.perTransfer[k].hits[i].field == o.perTransfer[k].hits[j].field ==> i == j
  {
    var row := o.perTransfer[k];
    assert row == RowOf(k, eff[k], r.namesArr, names);
    assert r.transfersArr && 0 <= k < |r.els|;
    assert eff[k] == r.els[k];
    var e := r.els[k];
    assert row.index == k;
    assert row.purposeCodeOk == PurposeOk(PurposeOf(e));
    assert row.purposeCodeOk <==>
      (match e
        case ElObj(_, _, PurStr(s)) =>
          s == "SALA" || s == "SUPP" || s == "TRAD" || s == "INTC" || s == "GDDS" ||
          s == "SVCS" || s == "TAXS" || s == "DIVI" || s == "LOAN"
        case _ => false);
    var origN := NormName(OrigOf(e));
    var benefN := NormName(BenefOf(e));
    assert row.hits == (if r.namesArr then
      (if |origN| > 0 && ContainsStr(names, origN) then [Hit(HIT_ORIGINATOR, RawName(OrigOf(e)))] else []) +
      (if |benefN| > 0 && ContainsStr(names, benefN) then [Hit(HIT_BENEFICIARY, RawName(BenefOf(e)))] else [])
      else []);
    if r.namesArr {
      assert names == NormNames(r.flaggedNames);
      if |origN| > 0 { NormNamesMembers(r.flaggedNames, origN); }
      if |benefN| > 0 { NormNamesMembers(r.flaggedNames, benefN); }
      var oH := |origN| > 0 && ContainsStr(names, origN);
      var bH := |benefN| > 0 && ContainsStr(names, benefN);
      var oHits := (exists i {:trigger row.hits[i]} :: 0 <= i < |row.hits| && row.hits[i].field == HIT_ORIGINATOR);
      var bHits := (exists i {:trigger row.hits[i]} :: 0 <= i < |row.hits| && row.hits[i].field == HIT_BENEFICIARY);
      if oH {
        assert |row.hits| >= 1 && row.hits[0].field == HIT_ORIGINATOR;
        assert oHits;
      } else {
        assert row.hits == (if bH then [Hit(HIT_BENEFICIARY, RawName(BenefOf(e)))] else []);
        assert !oHits;
      }
      if bH {
        assert |row.hits| >= 1 && row.hits[|row.hits| - 1].field == HIT_BENEFICIARY;
        assert bHits;
      } else {
        assert row.hits == (if oH then [Hit(HIT_ORIGINATOR, RawName(OrigOf(e)))] else []);
        assert !bHits;
      }
      assert oHits <==>
        (r.namesArr && (match e
          case ElObj(o, _, _) => (match o
            case NameStr(s) => |Normalize(s)| > 0 &&
              (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| &&
                (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
            case _ => false)
          case _ => false));
      assert bHits <==>
        (r.namesArr && (match e
          case ElObj(_, b, _) => (match b
            case NameStr(s) => |Normalize(s)| > 0 &&
              (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| &&
                (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
            case _ => false)
          case _ => false));
    } else {
      assert row.hits == [];
      assert !(exists i {:trigger row.hits[i]} :: 0 <= i < |row.hits| && row.hits[i].field == HIT_ORIGINATOR);
      assert !(exists i {:trigger row.hits[i]} :: 0 <= i < |row.hits| && row.hits[i].field == HIT_BENEFICIARY);
    }
  }
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert o.transferCount == (if r.transfersArr then |r.els| else 0);
  assert |o.perTransfer| == o.transferCount;
  assert o.batchClean <==> (|o.coverageGaps| == 0 && AllClean(o.perTransfer));
  assert !r.namesArr && o.transferCount > 0 ==> o.coverageGaps == [GAP_NAMES];
  assert !r.namesArr && o.transferCount == 0 ==> o.coverageGaps == [GAP_NAMES, GAP_EMPTY];
  assert r.namesArr && o.transferCount > 0 ==> o.coverageGaps == [];
  assert r.namesArr && o.transferCount == 0 ==> o.coverageGaps == [GAP_EMPTY];
  assert r.profile.ProfStr? && |r.profile.s| > 0 ==> o.profile == r.profile.s;
  assert !(r.profile.ProfStr? && |r.profile.s| > 0) ==> o.profile == PROFILE_NAME;
  assert forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: (o.perTransfer[k].status == "hit") <==> (|o.perTransfer[k].hits| > 0);
  assert forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: (o.perTransfer[k].status == "flagged_purpose_code") <==> (|o.perTransfer[k].hits| == 0 && !o.perTransfer[k].purposeCodeOk);
  assert forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: (o.perTransfer[k].status == "clean") <==> (|o.perTransfer[k].hits| == 0 && o.perTransfer[k].purposeCodeOk);
  assert forall k {:trigger o.perTransfer[k], o.perTransfer[k].hits} :: 0 <= k < |o.perTransfer| && |o.perTransfer[k].hits| > 1 ==> o.perTransfer[k].hits[0].field == HIT_ORIGINATOR && o.perTransfer[k].hits[1].field == HIT_BENEFICIARY;
  assert forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| :: o.perTransfer[k].index == k;
  assert forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer| ::
    o.perTransfer[k].purposeCodeOk <==>
      (r.transfersArr && (match r.els[k]
        case ElObj(_, _, PurStr(s)) =>
          s == "SALA" || s == "SUPP" || s == "TRAD" || s == "INTC" || s == "GDDS" ||
          s == "SVCS" || s == "TAXS" || s == "DIVI" || s == "LOAN"
        case _ => false));
  forall k {:trigger o.perTransfer[k]} | 0 <= k < |o.perTransfer|
    ensures (exists i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_ORIGINATOR) <==>
      (r.namesArr && (match r.els[k]
        case ElObj(o, _, _) => (match o
          case NameStr(s) => |Normalize(s)| > 0 &&
            (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| &&
              (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
          case _ => false)
        case _ => false))
    ensures (exists i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_BENEFICIARY) <==>
      (r.namesArr && (match r.els[k]
        case ElObj(_, b, _) => (match b
          case NameStr(s) => |Normalize(s)| > 0 &&
            (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| &&
              (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
          case _ => false)
        case _ => false))
    ensures forall i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| ==>
      ((o.perTransfer[k].hits[i].field == HIT_ORIGINATOR &&
        (match r.els[k] case ElObj(NameStr(s), _, _) => o.perTransfer[k].hits[i].value == s case _ => false)) ||
       (o.perTransfer[k].hits[i].field == HIT_BENEFICIARY &&
        (match r.els[k] case ElObj(_, NameStr(s), _) => o.perTransfer[k].hits[i].value == s case _ => false)))
    ensures (forall i, j {:trigger o.perTransfer[k].hits[i], o.perTransfer[k].hits[j]} | 0 <= i < |o.perTransfer[k].hits| && 0 <= j < |o.perTransfer[k].hits| ::
      o.perTransfer[k].hits[i].field == o.perTransfer[k].hits[j].field ==> i == j)
  {
    assert (exists i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_ORIGINATOR) <==>
      (r.namesArr && (match r.els[k]
        case ElObj(o, _, _) => (match o
          case NameStr(s) => |Normalize(s)| > 0 &&
            (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| &&
              (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
          case _ => false)
        case _ => false));
    assert (exists i {:trigger o.perTransfer[k].hits[i]} :: 0 <= i < |o.perTransfer[k].hits| && o.perTransfer[k].hits[i].field == HIT_BENEFICIARY) <==>
      (r.namesArr && (match r.els[k]
        case ElObj(_, b, _) => (match b
          case NameStr(s) => |Normalize(s)| > 0 &&
            (exists j {:trigger r.flaggedNames[j]} :: 0 <= j < |r.flaggedNames| &&
              (match r.flaggedNames[j] case NameStr(t) => Normalize(t) == Normalize(s) case _ => false))
          case _ => false)
        case _ => false));
    forall i {:trigger o.perTransfer[k].hits[i]} | 0 <= i < |o.perTransfer[k].hits|
      ensures ((o.perTransfer[k].hits[i].field == HIT_ORIGINATOR &&
        (match r.els[k] case ElObj(NameStr(s), _, _) => o.perTransfer[k].hits[i].value == s case _ => false)) ||
       (o.perTransfer[k].hits[i].field == HIT_BENEFICIARY &&
        (match r.els[k] case ElObj(_, NameStr(s), _) => o.perTransfer[k].hits[i].value == s case _ => false)))
    {
      assert ((o.perTransfer[k].hits[i].field == HIT_ORIGINATOR &&
        (match r.els[k] case ElObj(NameStr(s), _, _) => o.perTransfer[k].hits[i].value == s case _ => false)) ||
       (o.perTransfer[k].hits[i].field == HIT_BENEFICIARY &&
        (match r.els[k] case ElObj(_, NameStr(s), _) => o.perTransfer[k].hits[i].value == s case _ => false)));
    }
    assert (forall i, j {:trigger o.perTransfer[k].hits[i], o.perTransfer[k].hits[j]} | 0 <= i < |o.perTransfer[k].hits| && 0 <= j < |o.perTransfer[k].hits| ::
      o.perTransfer[k].hits[i].field == o.perTransfer[k].hits[j].field ==> i == j);
  }
}

// ---------------------------------------------------------------------------
// Concrete inputs for witness lemmas (the published fixtures)
// ---------------------------------------------------------------------------

// Fixture batch_clean: two clean transfers, flagged list supplied.
function FixtureClean(): RawIn {
  RawIn(
    true,
    [
      ElObj(NameStr("Alice Corp"), NameStr("Bob Ltd"), PurStr("TRAD")),
      ElObj(NameStr("Carol Inc"), NameStr("Dan LLC"), PurStr("SVCS"))
    ],
    true,
    [NameStr("sanctioned party a")],
    ProfStr("sli-batch-screen-v1")
  )
}

// Fixture hit: originator matches the flagged name after normalization.
function FixtureHit(): RawIn {
  RawIn(
    true,
    [ElObj(NameStr("Sanctioned Party A"), NameStr("Bob Ltd"), PurStr("TRAD"))],
    true,
    [NameStr("sanctioned party a")],
    ProfStr("sli-batch-screen-v1")
  )
}

function FixtureEmpty(): RawIn {
  RawIn(false, [], false, [], ProfAbsent)
}

lemma WitnessBatchClean()
  ensures PurposeOk(PurStr("TRAD")) && PurposeOk(PurStr("SVCS"))
  ensures !PurposeOk(PurStr("trad")) && !PurposeOk(PurOther)
  ensures Normalize("Ab") == "ab"
  ensures NormNames([NameStr("Ab"), NameAbsent]) == ["ab"]
  ensures |RowsFrom(FixtureClean().els, true, ["alice corp"], 0)| == 2
  ensures AllClean(RowsFrom(FixtureClean().els, true, ["sanctioned party a"], 0))
  ensures GapsOf(true, 2) == []
{
  assert Trim("Ab") == "Ab";
  assert LowerAscii("Ab") == "ab";
  assert ContainsStr(["sanctioned party a"], "alice corp") == false;
  assert ContainsStr(["sanctioned party a"], "bob ltd") == false;
  assert ContainsStr(["sanctioned party a"], "carol inc") == false;
  assert ContainsStr(["sanctioned party a"], "dan llc") == false;
  assert LowerAscii("Alice Corp") == "alice corp";
  assert LowerAscii("Bob Ltd") == "bob ltd";
  assert LowerAscii("Carol Inc") == "carol inc";
  assert LowerAscii("Dan LLC") == "dan llc";
  assert Trim("Alice Corp") == "Alice Corp";
  assert Trim("Bob Ltd") == "Bob Ltd";
  assert Trim("Carol Inc") == "Carol Inc";
  assert Trim("Dan LLC") == "Dan LLC";
  reveal RowsFrom();
}

lemma WitnessHit()
  ensures Normalize("Sanctioned Party A") == "sanctioned party a"
  ensures ContainsStr(["sanctioned party a"], Normalize("Sanctioned Party A"))
  ensures RowOf(0, ElObj(NameStr("Sanctioned Party A"), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["sanctioned party a"]).status == "hit"
  ensures RowOf(0, ElObj(NameStr("Sanctioned Party A"), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["sanctioned party a"]).hits == [Hit("originator", "Sanctioned Party A")]
  ensures RowOf(0, ElObj(NameStr("Alice Corp"), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["sanctioned party a"]).status == "clean"
{
  assert Trim("Sanctioned Party A") == "Sanctioned Party A";
  assert LowerAscii("Sanctioned Party A") == "sanctioned party a";
  assert ContainsStr(["sanctioned party a"], "sanctioned party a");
  assert Trim("Bob Ltd") == "Bob Ltd";
  assert LowerAscii("Bob Ltd") == "bob ltd";
  assert Trim("Alice Corp") == "Alice Corp";
  assert LowerAscii("Alice Corp") == "alice corp";
  assert !ContainsStr(["sanctioned party a"], "alice corp");
}

lemma WitnessPurposeAndGaps()
  ensures RowOf(0, ElObj(NameStr("Alice Corp"), NameStr("Bob Ltd"), PurStr("BAD")), true, []).status == "flagged_purpose_code"
  ensures !RowOf(0, ElObj(NameStr("Alice Corp"), NameStr("Bob Ltd"), PurStr("BAD")), true, []).purposeCodeOk
  ensures RowOf(0, ElNull, false, []).status == "flagged_purpose_code"
  ensures RowOf(0, ElNull, false, []).hits == []
  ensures GapsOf(false, 0) == [GAP_NAMES, GAP_EMPTY]
  ensures GapsOf(false, 3) == [GAP_NAMES]
  ensures GapsOf(true, 0) == [GAP_EMPTY]
  ensures EffectiveProfile(ProfAbsent) == PROFILE_NAME
  ensures EffectiveProfile(ProfStr("")) == PROFILE_NAME
  ensures EffectiveProfile(ProfStr("custom")) == "custom"
  ensures AllClean([])
{ }

// Name that matches the flagged list only after trimming and lower-casing.
lemma {:fuel TrimRight, 64} {:fuel TrimLeft, 64} {:fuel Trim, 64} WitnessTrimLowerHit()
  ensures Normalize(" AbC ") == "abc"
  ensures " AbC " != "abc"
  ensures !ContainsStr(["abc"], " AbC ")
  ensures RowOf(0, ElObj(NameStr(" AbC "), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["abc"]).status == "hit"
  ensures RowOf(0, ElObj(NameStr(" AbC "), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["abc"]).hits == [Hit("originator", " AbC ")]
{
  assert IsJsSpace(' ');
  assert " AbC "[..| " AbC "| - 1] == " AbC";
  assert TrimRight(" AbC") == " AbC";
  assert TrimRight(" AbC ") == TrimRight(" AbC");
  assert TrimRight(" AbC ") == " AbC";
  assert " AbC"[1..] == "AbC";
  assert TrimLeft(" AbC") == "AbC";
  assert Trim(" AbC ") == "AbC";
  assert LowerAscii("AbC") == "abc";
  assert Normalize(" AbC ") == "abc";
  assert ContainsStr(["abc"], "abc");
  assert !ContainsStr(["abc"], " AbC ");
  assert Trim("Bob Ltd") == "Bob Ltd";
  assert LowerAscii("Bob Ltd") == "bob ltd";
  assert !ContainsStr(["abc"], "bob ltd");
}

// Name that is not on the flagged list produces no hit and a clean row.
lemma WitnessNotOnList()
  ensures Normalize("Alice Corp") == "alice corp"
  ensures !ContainsStr(["sanctioned party a"], Normalize("Alice Corp"))
  ensures RowOf(0, ElObj(NameStr("Alice Corp"), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["sanctioned party a"]).status == "clean"
  ensures RowOf(0, ElObj(NameStr("Alice Corp"), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["sanctioned party a"]).hits == []
  ensures RowOf(0, ElObj(NameStr("Alice Corp"), NameStr("Bob Ltd"), PurStr("TRAD")), true, ["sanctioned party a"]).purposeCodeOk
{
  assert Trim("Alice Corp") == "Alice Corp";
  assert LowerAscii("Alice Corp") == "alice corp";
  assert Normalize("Alice Corp") == "alice corp";
  assert !ContainsStr(["sanctioned party a"], "alice corp");
  assert Trim("Bob Ltd") == "Bob Ltd";
  assert LowerAscii("Bob Ltd") == "bob ltd";
  assert !ContainsStr(["sanctioned party a"], "bob ltd");
  assert PurposeOk(PurStr("TRAD"));
}

lemma WitnessBothHitsAndProfile()
  ensures RowOf(0, ElObj(NameStr("A"), NameStr("B"), PurStr("LOAN")), true, ["a", "b"]).hits == [Hit("originator", "A"), Hit("beneficiary", "B")]
  ensures RowOf(0, ElObj(NameStr("A"), NameStr("B"), PurStr("LOAN")), true, ["a", "b"]).status == "hit"
  ensures RowOf(0, ElObj(NameStr("A"), NameStr("B"), PurStr("LOAN")), false, ["a", "b"]).hits == []
  ensures RowOf(0, ElObj(NameStr("A"), NameStr("B"), PurStr("LOAN")), false, ["a", "b"]).status == "clean"
  ensures !Outside(FixtureClean())
  ensures !Outside(FixtureHit())
{
  assert IsAscii("Alice Corp") && IsAscii("Bob Ltd") && IsAscii("Carol Inc") && IsAscii("Dan LLC");
  assert IsAscii("Sanctioned Party A");
  assert IsAscii("sanctioned party a");
  assert ElSupported(FixtureClean().els[0]) && ElSupported(FixtureClean().els[1]);
  assert AllElsSupported(FixtureClean().els);
  assert AllNamesSupported(FixtureClean().flaggedNames);
  assert ProfileSupported(FixtureClean().profile);
  assert ElSupported(FixtureHit().els[0]);
  assert AllElsSupported(FixtureHit().els);
  assert AllNamesSupported(FixtureHit().flaggedNames);
  assert ProfileSupported(FixtureHit().profile);
}
