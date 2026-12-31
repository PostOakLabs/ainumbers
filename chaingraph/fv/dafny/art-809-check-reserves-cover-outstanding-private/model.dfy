// Dafny model of art-809-check-reserves-cover-outstanding-private, in both of its modes.
// Private figures supplied (the input carries reserves, outstanding or either salt): the verdict is
// made by buildArtifact over the private witness. This models buildArtifact's output_payload and
// every refusal it throws, in the kernel's order. The witness is one JSON value; an absent field is
// None.
// No private figures supplied (the input is the policy parameters only): the verdict is not
// recomputable there, so the payload has reserves_cover_outstanding null, unit equal to the input's
// unit unless that is missing or null (then null), and a fixed note. An input that is missing or null
// has no unit member to read and the call fails.
// Text is a sequence of UTF-16 code units. Amounts are exact integers, as the kernel's BigInt ones are.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Out = Refused(code: seq<int>) | Done(cover: bool, unit: seq<int>, asof: seq<int>, basis: seq<int>, privacy: seq<int>, advice: seq<int>) | Echo(echo_unit: J, echo_note: seq<int>) | Crashed
datatype MInt = NoInt | AnInt(n: int)
datatype Step = Bad(code: seq<int>) | Good(add: int)
datatype Walked = WErr(code: seq<int>) | WTot(total: int)
datatype Cov = CErr(code: seq<int>) | CV(b: bool)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const BASIS: seq<int> := U("Shows that the committed reserve amounts, in the categories the GENIUS Act lists, add up to at least the committed amount outstanding. It does not show the reserves exist, are unencumbered, or are approved where approval is required, and it does not replace the monthly report the Act requires.")
const PRIVACY: seq<int> := U("The verdict is public. The inputs are not in the receipt. A receipt made from inputs you gave a server was seen by that server. Each receipt answers one yes/no question; asking many questions about the same figures reveals more.")
const ADVICE: seq<int> := U("Not legal or regulatory advice. Reserve adequacy determinations require review by the issuer's qualified finance and compliance staff and the applicable regulator.")
const ELIGIBLE: seq<seq<int>> := [U("01"), U("02"), U("03"), U("04"), U("05"), U("06"), U("07"), U("08")]
const NOTE: seq<int> := U("Private-input node: verdict is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs.")

// ---- The model: the kernel's steps, in its order ----

function Lookup(ps: seq<(seq<int>, J)>, k: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == k then Some(ps[0].1)
  else Lookup(ps[1..], k)
}

// `raw || {}` and then a member read: a value other than an object has none of the members read here.
function Field(raw: Opt, k: seq<int>): Opt
{
  if raw.Some? && raw.v.JObj? then Lookup(raw.v.o, k) else None
}

predicate HasKey(ps: seq<(seq<int>, J)>, k: seq<int>)
{
  exists i :: 0 <= i < |ps| && ps[i].0 == k
}

// exactKeys: a plain object (not an array, not null) with exactly these own keys.
predicate ExactKeys(v: J, keys: seq<seq<int>>)
{
  v.JObj? && |v.o| == |keys| && forall k :: k in keys ==> HasKey(v.o, k)
}

predicate IsDigit(c: int)
{
  48 <= c <= 57
}

predicate IsWord(c: int)
{
  IsDigit(c) || (65 <= c <= 90) || (97 <= c <= 122) || c == 95
}

predicate IsHex(c: int)
{
  IsDigit(c) || (65 <= c <= 70) || (97 <= c <= 102)
}

// /^[A-Za-z0-9_]{1,16}$/
predicate UnitOk(v: Opt)
{
  v.Some? && v.v.JStr? && 1 <= |v.v.s| <= 16 && forall i :: 0 <= i < |v.v.s| ==> IsWord(v.v.s[i])
}

// /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/
predicate DateOk(v: Opt)
{
  v.Some? && v.v.JStr? && |v.v.s| == 10 && forall i :: 0 <= i < 10 ==> (if i == 4 || i == 7 then v.v.s[i] == 45 else IsDigit(v.v.s[i]))
}

// `===`: both absent, or the same primitive value; two arrays or objects are never the same reference.
predicate StrictEq(a: Opt, b: Opt)
{
  match a
  case None => b.None?
  case Some(x) => b.Some? && !x.JArr? && !x.JObj? && x == b.v
}

// commitPrivateInput's salt check: a string of at least 64 characters, /^[0-9a-f]+$/i.
predicate SaltOk(v: Opt)
{
  v.Some? && v.v.JStr? && |v.v.s| >= 64 && forall i :: 0 <= i < |v.v.s| ==> IsHex(v.v.s[i])
}

function DecOf(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else DecOf(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48)
}

// amt: exactly 20 decimal digits, read as an integer; anything else is AMOUNT_FORMAT.
function Amt(v: Opt): MInt
{
  if v.Some? && v.v.JStr? && |v.v.s| == 20 && forall i :: 0 <= i < 20 ==> IsDigit(v.v.s[i]) then AnInt(DecOf(v.v.s)) else NoInt
}

// One reserve slot, as coverVerdict's loop body reads it.
function SlotStep(e: J): Step
{
  if !ExactKeys(e, [U("category"), U("amount_minor")]) then Bad(U("SLOT_SHAPE"))
  else
    var a := Amt(Lookup(e.o, U("amount_minor")));
    var c := Lookup(e.o, U("category"));
    if a.NoInt? then Bad(U("AMOUNT_FORMAT"))
    else if c == Some(JStr(U("00"))) then (if a.n != 0 then Bad(U("PAD_NONZERO")) else Good(0))
    else if !(c.Some? && c.v.JStr? && c.v.s in ELIGIBLE) then Bad(U("CATEGORY"))
    else Good(a.n)
}

function Walk(a: seq<J>, i: nat, t: int): Walked
  requires i <= |a|
  decreases |a| - i
{
  if i == |a| then WTot(t)
  else match SlotStep(a[i])
    case Bad(c) => WErr(c)
    case Good(x) => Walk(a, i + 1, t + x)
}

function CoverVerdict(rs: Opt, os: Opt): Cov
{
  if !(rs.Some? && rs.v.JArr? && |rs.v.a| == 16) then CErr(U("RESERVE_SLOTS"))
  else match Walk(rs.v.a, 0, 0)
    case WErr(c) => CErr(c)
    case WTot(t) =>
      if !(os.Some? && ExactKeys(os.v, [U("outstanding_minor")])) then CErr(U("OUTSTANDING_SHAPE"))
      else match Amt(Lookup(os.v.o, U("outstanding_minor")))
        case NoInt => CErr(U("AMOUNT_FORMAT"))
        case AnInt(n) => CV(t >= n)
}

opaque function Compute(raw: Opt): Out
{
  var u := Field(raw, U("unit"));
  var d := Field(raw, U("as_of"));
  var rsalt := Field(raw, U("reserves_salt"));
  var osalt := Field(raw, U("outstanding_salt"));
  if !UnitOk(u) then Refused(U("UNIT"))
  else if !DateOk(d) then Refused(U("AS_OF"))
  else if StrictEq(rsalt, osalt) then Refused(U("SALT_REUSE"))
  else match CoverVerdict(Field(raw, U("reserves")), Field(raw, U("outstanding")))
    case CErr(c) => Refused(c)
    case CV(b) => if !SaltOk(rsalt) || !SaltOk(osalt) then Refused(U("SALT_FORMAT")) else Done(b, u.v.s, d.v.s, BASIS, PRIVACY, ADVICE)
}

// The unit echoed when no private figures are supplied: the input's unit when it is present and not
// null, otherwise null.
function EchoUnit(raw: Opt): J
{
  if raw.Some? && raw.v.JObj? then (match Lookup(raw.v.o, U("unit")) case Some(v) => (if v.JNull? then JNull else v) case None => JNull) else JNull
}

// ---- Specification helpers, written apart from the model's functions ----

opaque function SGet(ps: seq<(seq<int>, J)>, k: seq<int>): Opt
  decreases |ps|
{
  if |ps| > 0 && ps[0].0 != k then SGet(ps[1..], k) else if |ps| > 0 then Some(ps[0].1) else None
}

function SF(raw: Opt, k: seq<int>): Opt
{
  if raw.Some? && raw.v.JObj? then SGet(raw.v.o, k) else None
}

function STxt(v: Opt): seq<int>
{
  if v.Some? && v.v.JStr? then v.v.s else []
}

function SArr(v: Opt): seq<J>
{
  if v.Some? && v.v.JArr? then v.v.a else []
}

function SMem(v: Opt, k: seq<int>): Opt
{
  if v.Some? && v.v.JObj? then SGet(v.v.o, k) else None
}

opaque predicate SUnit(v: Opt)
{
  v.Some? && v.v.JStr? && 0 < |v.v.s| < 17 && forall c :: c in v.v.s ==> ('0' as int <= c <= '9' as int || 'A' as int <= c <= 'Z' as int || 'a' as int <= c <= 'z' as int || c == '_' as int)
}

opaque predicate SDate(v: Opt)
{
  v.Some? && v.v.JStr? && |v.v.s| == 10 && v.v.s[4] == '-' as int && v.v.s[7] == '-' as int && forall i :: i in {0, 1, 2, 3, 5, 6, 8, 9} ==> '0' as int <= v.v.s[i] <= '9' as int
}

opaque predicate SHexText(v: Opt)
{
  v.Some? && v.v.JStr? && |v.v.s| >= 64 && forall c :: c in v.v.s ==> ('0' as int <= c <= '9' as int || 'a' as int <= c <= 'f' as int || 'A' as int <= c <= 'F' as int)
}

opaque predicate SDigits20(v: Opt)
{
  v.Some? && v.v.JStr? && |v.v.s| == 20 && forall c :: c in v.v.s ==> '0' as int <= c <= '9' as int
}

function SPow10(n: nat): nat
{
  if n == 0 then 1 else 10 * SPow10(n - 1)
}

opaque function SVal(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else (s[0] - '0' as int) * SPow10(|s| - 1) + SVal(s[1..])
}

opaque predicate SSlotShape(e: J)
{
  e.JObj? && |e.o| == 2 && SGet(e.o, U("category")).Some? && SGet(e.o, U("amount_minor")).Some?
}

opaque predicate SElig(c: Opt)
{
  c.Some? && c.v.JStr? && |c.v.s| == 2 && c.v.s[0] == '0' as int && '1' as int <= c.v.s[1] <= '8' as int
}

opaque predicate SSlotOk(e: J)
{
  SSlotShape(e) && SDigits20(SMem(Some(e), U("amount_minor"))) && (if SMem(Some(e), U("category")) == Some(JStr(U("00"))) then SVal(STxt(SMem(Some(e), U("amount_minor")))) == 0 else SElig(SMem(Some(e), U("category"))))
}

// Sum of every slot's amount (empty slots included: an accepted empty slot holds zero).
opaque function SSum(a: seq<J>): int
  decreases |a|
{
  if |a| == 0 then 0 else SVal(STxt(SMem(Some(a[0]), U("amount_minor")))) + SSum(a[1..])
}

opaque predicate SPre(raw: Opt)
{
  SUnit(SF(raw, U("unit"))) && SDate(SF(raw, U("as_of"))) && !(SF(raw, U("reserves_salt")) == SF(raw, U("outstanding_salt")) && !(SF(raw, U("reserves_salt")).Some? && (SF(raw, U("reserves_salt")).v.JArr? || SF(raw, U("reserves_salt")).v.JObj?)))
}

opaque predicate SAllSlots(r: Opt)
{
  r.Some? && r.v.JArr? && |r.v.a| == 16 && forall k :: 0 <= k < 16 ==> SSlotOk(r.v.a[k])
}

opaque predicate SOutShape(s: Opt)
{
  s.Some? && s.v.JObj? && |s.v.o| == 1 && SGet(s.v.o, U("outstanding_minor")).Some?
}

opaque predicate SWit(raw: Opt)
{
  SPre(raw) && SAllSlots(SF(raw, U("reserves"))) && SOutShape(SF(raw, U("outstanding"))) && SDigits20(SMem(SF(raw, U("outstanding")), U("outstanding_minor")))
}

// ---- Proofs that the model meets the specification ----

lemma GetEq(ps: seq<(seq<int>, J)>, k: seq<int>)
  ensures SGet(ps, k) == Lookup(ps, k)
  ensures SGet(ps, k).Some? <==> HasKey(ps, k)
  decreases |ps|
{
  reveal SGet();
  if |ps| > 0 {
    GetEq(ps[1..], k);
    if ps[0].0 != k {
      if HasKey(ps, k) { var i :| 0 <= i < |ps| && ps[i].0 == k; assert ps[1..][i - 1].0 == k; }
      if HasKey(ps[1..], k) { var i :| 0 <= i < |ps[1..]| && ps[1..][i].0 == k; assert ps[i + 1].0 == k; }
    } else {
      assert ps[0].0 == k;
    }
  }
}

lemma FieldEq(raw: Opt, k: seq<int>)
  ensures SF(raw, k) == Field(raw, k)
{
  if raw.Some? && raw.v.JObj? { GetEq(raw.v.o, k); }
}

lemma Pow10Step(n: nat)
  ensures SPow10(n + 1) == SPow10(n) * 10
{
}

lemma DecFront(s: seq<int>)
  requires |s| >= 1
  ensures DecOf(s) == (s[0] - 48) * SPow10(|s| - 1) + DecOf(s[1..])
  decreases |s|
{
  if |s| == 1 {
    assert s[..0] == [];
    assert s[1..] == [];
  } else {
    var n := |s|;
    var t := s[..n - 1];
    DecFront(t);
    assert t[1..] == s[1..][..n - 2];
    assert s[1..][n - 2] == s[n - 1];
    assert t[0] == s[0];
    var d0, dl, p, x := s[0] - 48, s[n - 1] - 48, SPow10(n - 2), DecOf(t[1..]);
    assert DecOf(t) == d0 * p + x;
    assert DecOf(s) == DecOf(t) * 10 + dl;
    assert DecOf(s[1..]) == x * 10 + dl;
    assert SPow10(n - 1) == p * 10;
    assert (d0 * p + x) * 10 == d0 * (p * 10) + x * 10 by { MulDist(d0, p, x); }
  }
}

lemma MulDist(d: int, p: int, x: int)
  ensures (d * p + x) * 10 == d * (p * 10) + x * 10
{
}

lemma DecVal(s: seq<int>)
  ensures DecOf(s) == SVal(s)
  decreases |s|
{
  reveal SVal();
  if |s| > 0 { DecFront(s); DecVal(s[1..]); }
}

lemma UnitEq(v: Opt)
  ensures UnitOk(v) <==> SUnit(v)
{
  reveal SUnit();
  if v.Some? && v.v.JStr? {
    if SUnit(v) { forall i | 0 <= i < |v.v.s| ensures IsWord(v.v.s[i]) { assert v.v.s[i] in v.v.s; } }
  }
}

lemma DateEq(v: Opt)
  ensures DateOk(v) <==> SDate(v)
{
  reveal SDate();
  if v.Some? && v.v.JStr? && |v.v.s| == 10 {
    if SDate(v) {
      forall i | 0 <= i < 10 ensures (if i == 4 || i == 7 then v.v.s[i] == 45 else IsDigit(v.v.s[i])) {
        if i != 4 && i != 7 { assert i in {0, 1, 2, 3, 5, 6, 8, 9}; }
      }
    }
    if DateOk(v) {
      assert v.v.s[4] == 45 && v.v.s[7] == 45;
      forall i | i in {0, 1, 2, 3, 5, 6, 8, 9} ensures '0' as int <= v.v.s[i] <= '9' as int { assert 0 <= i < 10 && i != 4 && i != 7; }
    }
  }
}

lemma SaltEq(v: Opt)
  ensures SaltOk(v) <==> SHexText(v)
{
  reveal SHexText();
  if v.Some? && v.v.JStr? {
    if SHexText(v) { forall i | 0 <= i < |v.v.s| ensures IsHex(v.v.s[i]) { assert v.v.s[i] in v.v.s; } }
  }
}

lemma AmtEq(v: Opt)
  ensures Amt(v).AnInt? <==> SDigits20(v)
  ensures Amt(v).AnInt? ==> Amt(v).n == SVal(STxt(v))
{
  reveal SDigits20();
  if v.Some? && v.v.JStr? {
    if SDigits20(v) { forall i | 0 <= i < 20 ensures IsDigit(v.v.s[i]) { assert v.v.s[i] in v.v.s; } }
    DecVal(v.v.s);
  }
}

lemma EligEq(c: Opt)
  ensures (c.Some? && c.v.JStr? && c.v.s in ELIGIBLE) <==> SElig(c)
{
  reveal SElig();
  assert U("01") == [48, 49] && U("02") == [48, 50] && U("03") == [48, 51] && U("04") == [48, 52];
  assert U("05") == [48, 53] && U("06") == [48, 54] && U("07") == [48, 55] && U("08") == [48, 56];
  if SElig(c) {
    var s := c.v.s;
    assert s == [48, s[1]];
  }
}

lemma StepFacts(e: J)
  ensures SlotStep(e).Good? <==> SSlotOk(e)
  ensures SlotStep(e).Good? ==> SlotStep(e).add == SVal(STxt(SMem(Some(e), U("amount_minor"))))
  ensures !SSlotShape(e) ==> SlotStep(e) == Bad(U("SLOT_SHAPE"))
  ensures SSlotShape(e) && !SDigits20(SMem(Some(e), U("amount_minor"))) ==> SlotStep(e) == Bad(U("AMOUNT_FORMAT"))
  ensures SSlotShape(e) && SDigits20(SMem(Some(e), U("amount_minor"))) && SMem(Some(e), U("category")) == Some(JStr(U("00"))) && SVal(STxt(SMem(Some(e), U("amount_minor")))) != 0 ==> SlotStep(e) == Bad(U("PAD_NONZERO"))
  ensures SSlotShape(e) && SDigits20(SMem(Some(e), U("amount_minor"))) && SMem(Some(e), U("category")) != Some(JStr(U("00"))) && !SElig(SMem(Some(e), U("category"))) ==> SlotStep(e) == Bad(U("CATEGORY"))
{
  reveal SSlotShape(), SSlotOk();
  if e.JObj? {
    GetEq(e.o, U("category"));
    GetEq(e.o, U("amount_minor"));
    var keys := [U("category"), U("amount_minor")];
    assert ExactKeys(e, keys) <==> SSlotShape(e) by {
      if SSlotShape(e) { forall k | k in keys ensures HasKey(e.o, k) { } }
      if ExactKeys(e, keys) { assert keys[0] in keys && keys[1] in keys; }
    }
    AmtEq(Lookup(e.o, U("amount_minor")));
    EligEq(Lookup(e.o, U("category")));
  } else {
    assert !SSlotShape(e);
  }
}

lemma WalkFacts(a: seq<J>, i: nat, t: int)
  requires i <= |a|
  ensures (forall k :: i <= k < |a| ==> SSlotOk(a[k])) ==> Walk(a, i, t) == WTot(t + SSum(a[i..]))
  ensures forall k :: i <= k < |a| && (forall j :: i <= j < k ==> SSlotOk(a[j])) && !SSlotOk(a[k]) ==> SlotStep(a[k]).Bad? && Walk(a, i, t) == WErr(SlotStep(a[k]).code)
  decreases |a| - i
{
  reveal SSum();
  if i < |a| {
    StepFacts(a[i]);
    match SlotStep(a[i])
    case Bad(c) => { }
    case Good(x) => {
      WalkFacts(a, i + 1, t + x);
      assert a[i..][1..] == a[i + 1..];
      assert a[i..][0] == a[i];
    }
  } else {
    assert a[i..] == [];
  }
}

lemma WalkCodes(a: seq<J>, i: nat, t: int)
  requires i <= |a|
  ensures Walk(a, i, t).WErr? ==> Walk(a, i, t).code in {U("SLOT_SHAPE"), U("AMOUNT_FORMAT"), U("PAD_NONZERO"), U("CATEGORY")}
  decreases |a| - i
{
  if i < |a| && SlotStep(a[i]).Good? { WalkCodes(a, i + 1, t + SlotStep(a[i]).add); }
}

lemma OutFacts(s: Opt)
  ensures (s.Some? && ExactKeys(s.v, [U("outstanding_minor")])) <==> SOutShape(s)
  ensures SMem(s, U("outstanding_minor")) == (if s.Some? && s.v.JObj? then Lookup(s.v.o, U("outstanding_minor")) else None)
{
  reveal SOutShape();
  if s.Some? && s.v.JObj? {
    GetEq(s.v.o, U("outstanding_minor"));
    var keys := [U("outstanding_minor")];
    if SOutShape(s) { forall k | k in keys ensures HasKey(s.v.o, k) { } }
    if ExactKeys(s.v, keys) { assert keys[0] in keys; }
  }
}

lemma Head(raw: Opt)
  ensures var o := Compute(raw); !SUnit(SF(raw, U("unit"))) ==> o == Refused(U("UNIT"))
  ensures var o := Compute(raw); SUnit(SF(raw, U("unit"))) && !SDate(SF(raw, U("as_of"))) ==> o == Refused(U("AS_OF"))
  ensures var o := Compute(raw); var rs := SF(raw, U("reserves_salt")); SUnit(SF(raw, U("unit"))) && SDate(SF(raw, U("as_of"))) && rs == SF(raw, U("outstanding_salt")) && !(rs.Some? && (rs.v.JArr? || rs.v.JObj?)) ==> o == Refused(U("SALT_REUSE"))
  ensures var o := Compute(raw); SPre(raw) ==> Compute(raw) == (match CoverVerdict(SF(raw, U("reserves")), SF(raw, U("outstanding"))) case CErr(c) => Refused(c) case CV(b) => if !SHexText(SF(raw, U("reserves_salt"))) || !SHexText(SF(raw, U("outstanding_salt"))) then Refused(U("SALT_FORMAT")) else Done(b, STxt(SF(raw, U("unit"))), STxt(SF(raw, U("as_of"))), BASIS, PRIVACY, ADVICE))
  ensures var o := Compute(raw); !SPre(raw) ==> o == Refused(U("UNIT")) || o == Refused(U("AS_OF")) || o == Refused(U("SALT_REUSE"))
  ensures var o := Compute(raw); o.Done? ==> SPre(raw) && SF(raw, U("unit")) == Some(JStr(o.unit)) && SF(raw, U("as_of")) == Some(JStr(o.asof)) && o.basis == BASIS && o.privacy == PRIVACY && o.advice == ADVICE
{
  reveal Compute(), SPre();
  FieldEq(raw, U("unit"));
  FieldEq(raw, U("as_of"));
  FieldEq(raw, U("reserves_salt"));
  FieldEq(raw, U("outstanding_salt"));
  FieldEq(raw, U("reserves"));
  FieldEq(raw, U("outstanding"));
  UnitEq(SF(raw, U("unit")));
  DateEq(SF(raw, U("as_of")));
  SaltEq(SF(raw, U("reserves_salt")));
  SaltEq(SF(raw, U("outstanding_salt")));
}

lemma CoverFacts(r: Opt, s: Opt)
  ensures !(r.Some? && r.v.JArr? && |r.v.a| == 16) ==> CoverVerdict(r, s) == CErr(U("RESERVE_SLOTS"))
  ensures r.Some? && r.v.JArr? && |r.v.a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(r.v.a[j])) && !SSlotOk(r.v.a[k]) ==> SlotStep(r.v.a[k]).Bad? && CoverVerdict(r, s) == CErr(SlotStep(r.v.a[k]).code)
  ensures SAllSlots(r) && !SOutShape(s) ==> CoverVerdict(r, s) == CErr(U("OUTSTANDING_SHAPE"))
  ensures SAllSlots(r) && SOutShape(s) && !SDigits20(SMem(s, U("outstanding_minor"))) ==> CoverVerdict(r, s) == CErr(U("AMOUNT_FORMAT"))
  ensures SAllSlots(r) && SOutShape(s) && SDigits20(SMem(s, U("outstanding_minor"))) ==> CoverVerdict(r, s) == CV(SSum(SArr(r)) >= SVal(STxt(SMem(s, U("outstanding_minor")))))
  ensures CoverVerdict(r, s).CV? ==> SAllSlots(r) && SOutShape(s) && SDigits20(SMem(s, U("outstanding_minor")))
  ensures CoverVerdict(r, s).CErr? ==> CoverVerdict(r, s).code != U("SALT_FORMAT")
{
  assert U("PAD_NONZERO")[0] != U("SALT_FORMAT")[0];
  OutFacts(s);
  if r.Some? && r.v.JArr? && |r.v.a| == 16 {
    var a := r.v.a;
    WalkFacts(a, 0, 0);
    WalkCodes(a, 0, 0);
    assert a[0..] == a;
    var w := Walk(a, 0, 0);
    assert SAllSlots(r) <==> forall k :: 0 <= k < 16 ==> SSlotOk(a[k]) by { reveal SAllSlots(); }
    if SAllSlots(r) {
      assert w == WTot(SSum(a));
      if s.Some? && s.v.JObj? {
        var m := Lookup(s.v.o, U("outstanding_minor"));
        AmtEq(m);
      }
    } else {
      var k :| 0 <= k < 16 && !SSlotOk(a[k]);
      var f := FirstBad(a, k);
      assert w.WErr?;
    }
  } else {
    assert !SAllSlots(r) by { reveal SAllSlots(); }
  }
}

lemma FirstBad(a: seq<J>, k: nat) returns (m: nat)
  requires k < |a| && !SSlotOk(a[k])
  ensures m <= k && !SSlotOk(a[m]) && forall j :: 0 <= j < m ==> SSlotOk(a[j])
  decreases k
{
  if j :| 0 <= j < k && !SSlotOk(a[j]) { m := FirstBad(a, j); } else { m := k; }
}

lemma Body(raw: Opt)
  ensures var o := Compute(raw); var r := SF(raw, U("reserves")); SPre(raw) && !(r.Some? && r.v.JArr? && |r.v.a| == 16) ==> o == Refused(U("RESERVE_SLOTS"))
  ensures var o := Compute(raw); var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && !SSlotOk(a[k]) ==> SlotStep(a[k]).Bad? && o == Refused(SlotStep(a[k]).code)
  ensures var o := Compute(raw); SPre(raw) && SAllSlots(SF(raw, U("reserves"))) && !SOutShape(SF(raw, U("outstanding"))) ==> o == Refused(U("OUTSTANDING_SHAPE"))
  ensures var o := Compute(raw); SPre(raw) && SAllSlots(SF(raw, U("reserves"))) && SOutShape(SF(raw, U("outstanding"))) && !SDigits20(SMem(SF(raw, U("outstanding")), U("outstanding_minor"))) ==> o == Refused(U("AMOUNT_FORMAT"))
  ensures var o := Compute(raw); o == Refused(U("SALT_FORMAT")) <==> SWit(raw) && !(SHexText(SF(raw, U("reserves_salt"))) && SHexText(SF(raw, U("outstanding_salt"))))
  ensures var o := Compute(raw); o.Done? <==> SWit(raw) && SHexText(SF(raw, U("reserves_salt"))) && SHexText(SF(raw, U("outstanding_salt")))
  ensures var o := Compute(raw); o.Done? ==> (o.cover <==> SSum(SArr(SF(raw, U("reserves")))) >= SVal(STxt(SMem(SF(raw, U("outstanding")), U("outstanding_minor")))))
{
  reveal SWit();
  Head(raw);
  CoverFacts(SF(raw, U("reserves")), SF(raw, U("outstanding")));
}

lemma Slots(raw: Opt)
  ensures var o := Compute(raw); var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && !SSlotShape(a[k]) ==> o == Refused(U("SLOT_SHAPE"))
  ensures var o := Compute(raw); var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && !SDigits20(SMem(Some(a[k]), U("amount_minor"))) ==> o == Refused(U("AMOUNT_FORMAT"))
  ensures var o := Compute(raw); var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && SDigits20(SMem(Some(a[k]), U("amount_minor"))) && SMem(Some(a[k]), U("category")) == Some(JStr(U("00"))) && SVal(STxt(SMem(Some(a[k]), U("amount_minor")))) != 0 ==> o == Refused(U("PAD_NONZERO"))
  ensures var o := Compute(raw); var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && SDigits20(SMem(Some(a[k]), U("amount_minor"))) && SMem(Some(a[k]), U("category")) != Some(JStr(U("00"))) && !SElig(SMem(Some(a[k]), U("category"))) ==> o == Refused(U("CATEGORY"))
{
  Body(raw);
  var a := SArr(SF(raw, U("reserves")));
  forall k | 0 <= k < |a| { StepFacts(a[k]); }
}

method TwinCompute(priv: bool, raw: Opt) returns (o: Out)
  ensures priv && !SUnit(SF(raw, U("unit"))) ==> o == Refused(U("UNIT"))
  ensures priv && SUnit(SF(raw, U("unit"))) && !SDate(SF(raw, U("as_of"))) ==> o == Refused(U("AS_OF"))
  ensures priv ==> (var rs := SF(raw, U("reserves_salt")); SUnit(SF(raw, U("unit"))) && SDate(SF(raw, U("as_of"))) && rs == SF(raw, U("outstanding_salt")) && !(rs.Some? && (rs.v.JArr? || rs.v.JObj?)) ==> o == Refused(U("SALT_REUSE")))
  ensures priv ==> (var r := SF(raw, U("reserves")); SPre(raw) && !(r.Some? && r.v.JArr? && |r.v.a| == 16) ==> o == Refused(U("RESERVE_SLOTS")))
  ensures priv ==> (var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && !SSlotShape(a[k]) ==> o == Refused(U("SLOT_SHAPE")))
  ensures priv ==> (var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && !SDigits20(SMem(Some(a[k]), U("amount_minor"))) ==> o == Refused(U("AMOUNT_FORMAT")))
  ensures priv ==> (var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && SDigits20(SMem(Some(a[k]), U("amount_minor"))) && SMem(Some(a[k]), U("category")) == Some(JStr(U("00"))) && SVal(STxt(SMem(Some(a[k]), U("amount_minor")))) != 0 ==> o == Refused(U("PAD_NONZERO")))
  ensures priv ==> (var a := SArr(SF(raw, U("reserves"))); SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && SDigits20(SMem(Some(a[k]), U("amount_minor"))) && SMem(Some(a[k]), U("category")) != Some(JStr(U("00"))) && !SElig(SMem(Some(a[k]), U("category"))) ==> o == Refused(U("CATEGORY")))
  ensures priv && SPre(raw) && SAllSlots(SF(raw, U("reserves"))) && !SOutShape(SF(raw, U("outstanding"))) ==> o == Refused(U("OUTSTANDING_SHAPE"))
  ensures priv && SPre(raw) && SAllSlots(SF(raw, U("reserves"))) && SOutShape(SF(raw, U("outstanding"))) && !SDigits20(SMem(SF(raw, U("outstanding")), U("outstanding_minor"))) ==> o == Refused(U("AMOUNT_FORMAT"))
  ensures priv ==> (o == Refused(U("SALT_FORMAT")) <==> (SWit(raw) && !(SHexText(SF(raw, U("reserves_salt"))) && SHexText(SF(raw, U("outstanding_salt"))))))
  ensures priv ==> (o.Done? <==> (SWit(raw) && SHexText(SF(raw, U("reserves_salt"))) && SHexText(SF(raw, U("outstanding_salt")))))
  ensures o.Done? ==> (o.cover <==> SSum(SArr(SF(raw, U("reserves")))) >= SVal(STxt(SMem(SF(raw, U("outstanding")), U("outstanding_minor")))))
  ensures o.Done? ==> SF(raw, U("unit")) == Some(JStr(o.unit)) && SF(raw, U("as_of")) == Some(JStr(o.asof))
  ensures o.Done? ==> o.basis == BASIS && o.privacy == PRIVACY && o.advice == ADVICE
  ensures !priv ==> (o.Crashed? <==> (raw.None? || (raw.Some? && raw.v.JNull?)))
  ensures !priv ==> (o.Echo? <==> !(raw.None? || (raw.Some? && raw.v.JNull?)))
  ensures o.Echo? ==> o.echo_unit == (if raw.Some? && raw.v.JObj? then (match Lookup(raw.v.o, U("unit")) case Some(v) => (if v.JNull? then JNull else v) case None => JNull) else JNull)
  ensures o.Echo? ==> o.echo_note == NOTE
{
  if priv {
    Head(raw);
    Body(raw);
    Slots(raw);
    o := Compute(raw);
  } else if raw.None? || (raw.Some? && raw.v.JNull?) {
    o := Crashed;
  } else {
    o := Echo(EchoUnit(raw), NOTE);
  }
}

method TwinComputeFull(priv: bool, raw: Opt) returns (o: Out)
{
  o := TwinCompute(priv, raw);
}

method {:vcs_split_on_every_assert} AssertSpec(priv: bool, raw: Opt)
{
  hide *;
  var o := TwinCompute(priv, raw);
  var rs := SF(raw, U("reserves_salt"));
  var r := SF(raw, U("reserves"));
  var a := SArr(r);
  var s := SF(raw, U("outstanding"));
  assert priv && !SUnit(SF(raw, U("unit"))) ==> o == Refused(U("UNIT"));
  assert priv && SUnit(SF(raw, U("unit"))) && !SDate(SF(raw, U("as_of"))) ==> o == Refused(U("AS_OF"));
  assert priv ==> (SUnit(SF(raw, U("unit"))) && SDate(SF(raw, U("as_of"))) && rs == SF(raw, U("outstanding_salt")) && !(rs.Some? && (rs.v.JArr? || rs.v.JObj?)) ==> o == Refused(U("SALT_REUSE")));
  assert priv ==> (SPre(raw) && !(r.Some? && r.v.JArr? && |r.v.a| == 16) ==> o == Refused(U("RESERVE_SLOTS")));
  assert priv ==> (SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && !SSlotShape(a[k]) ==> o == Refused(U("SLOT_SHAPE")));
  assert priv ==> (SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && !SDigits20(SMem(Some(a[k]), U("amount_minor"))) ==> o == Refused(U("AMOUNT_FORMAT")));
  assert priv ==> (SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && SDigits20(SMem(Some(a[k]), U("amount_minor"))) && SMem(Some(a[k]), U("category")) == Some(JStr(U("00"))) && SVal(STxt(SMem(Some(a[k]), U("amount_minor")))) != 0 ==> o == Refused(U("PAD_NONZERO")));
  assert priv ==> (SPre(raw) && |a| == 16 ==> forall k :: 0 <= k < 16 && (forall j :: 0 <= j < k ==> SSlotOk(a[j])) && SSlotShape(a[k]) && SDigits20(SMem(Some(a[k]), U("amount_minor"))) && SMem(Some(a[k]), U("category")) != Some(JStr(U("00"))) && !SElig(SMem(Some(a[k]), U("category"))) ==> o == Refused(U("CATEGORY")));
  assert priv && SPre(raw) && SAllSlots(r) && !SOutShape(s) ==> o == Refused(U("OUTSTANDING_SHAPE"));
  assert priv && SPre(raw) && SAllSlots(r) && SOutShape(s) && !SDigits20(SMem(s, U("outstanding_minor"))) ==> o == Refused(U("AMOUNT_FORMAT"));
  assert priv ==> (o == Refused(U("SALT_FORMAT")) <==> (SWit(raw) && !(SHexText(rs) && SHexText(SF(raw, U("outstanding_salt"))))));
  assert priv ==> (o.Done? <==> (SWit(raw) && SHexText(rs) && SHexText(SF(raw, U("outstanding_salt")))));
  assert o.Done? ==> (o.cover <==> SSum(a) >= SVal(STxt(SMem(s, U("outstanding_minor")))));
  assert o.Done? ==> SF(raw, U("unit")) == Some(JStr(o.unit)) && SF(raw, U("as_of")) == Some(JStr(o.asof));
  assert o.Done? ==> o.basis == BASIS && o.privacy == PRIVACY && o.advice == ADVICE;
  assert !priv ==> (o.Crashed? <==> (raw.None? || (raw.Some? && raw.v.JNull?)));
  assert !priv ==> (o.Echo? <==> !(raw.None? || (raw.Some? && raw.v.JNull?)));
  assert o.Echo? ==> o.echo_unit == (if raw.Some? && raw.v.JObj? then (match Lookup(raw.v.o, U("unit")) case Some(v) => (if v.JNull? then JNull else v) case None => JNull) else JNull);
  assert o.Echo? ==> o.echo_note == NOTE;
}

// ---- Witnesses ----

// Both salts missing are `===` (undefined === undefined), so the kernel refuses with SALT_REUSE, not SALT_FORMAT.
lemma WitnessMissingSalts()
  ensures Compute(Some(JObj([(U("unit"), JStr(U("USD_cents"))), (U("as_of"), JStr(U("2026-10-31")))]))) == Refused(U("SALT_REUSE"))
{
  reveal Compute();
  var u := JStr(U("USD_cents"));
  assert UnitOk(Some(u));
  assert DateOk(Some(JStr(U("2026-10-31"))));
}

// Fifteen empty slots and one slot of 5 in category (i), with salts of 64 ones and 64 twos:
// outstanding 5 is covered (1 to 1 exactly), 6 is not.
function WPad(): J { JObj([(U("category"), JStr(U("00"))), (U("amount_minor"), JStr(U("00000000000000000000")))]) }
function WOne(): J { JObj([(U("category"), JStr(U("01"))), (U("amount_minor"), JStr(U("00000000000000000005")))]) }
function WSlots(): seq<J> { [WOne()] + seq(15, _ => WPad()) }
function WRaw(o: seq<int>): Opt {
  Some(JObj([(U("reserves"), JArr(WSlots())), (U("outstanding"), JObj([(U("outstanding_minor"), JStr(o))])),
    (U("reserves_salt"), JStr(seq(64, _ => 49))), (U("outstanding_salt"), JStr(seq(64, _ => 50))),
    (U("unit"), JStr(U("USD_cents"))), (U("as_of"), JStr(U("2026-10-31")))]))
}

lemma WalkZero(a: seq<J>, i: nat, t: int)
  requires i <= |a| && forall k :: i <= k < |a| ==> SlotStep(a[k]) == Good(0)
  ensures Walk(a, i, t) == WTot(t)
  decreases |a| - i
{
  if i < |a| { WalkZero(a, i + 1, t); }
}

lemma DecZero(s: seq<int>)
  requires forall i :: 0 <= i < |s| ==> s[i] == 48
  ensures DecOf(s) == 0
  decreases |s|
{
  if |s| > 0 { DecZero(s[..|s| - 1]); }
}

lemma WitnessExactCover()
  ensures Compute(WRaw(U("00000000000000000005"))) == Done(true, U("USD_cents"), U("2026-10-31"), BASIS, PRIVACY, ADVICE)
  ensures Compute(WRaw(U("00000000000000000006"))) == Done(false, U("USD_cents"), U("2026-10-31"), BASIS, PRIVACY, ADVICE)
{
  reveal Compute();
  var z, f, x := U("00000000000000000000"), U("00000000000000000005"), U("00000000000000000006");
  DecZero(z);
  assert f[..19] == z[..19] && x[..19] == z[..19];
  DecZero(z[..19]);
  assert DecOf(f) == 5 && DecOf(x) == 6;
  var keys := [U("category"), U("amount_minor")];
  assert WPad().o[0].0 == keys[0] && WPad().o[1].0 == keys[1] && WOne().o[0].0 == keys[0] && WOne().o[1].0 == keys[1];
  assert ExactKeys(WPad(), keys) && ExactKeys(WOne(), keys);
  assert Amt(Some(JStr(z))) == AnInt(0) && Amt(Some(JStr(f))) == AnInt(5) && Amt(Some(JStr(x))) == AnInt(6);
  assert U("01") in ELIGIBLE;
  assert SlotStep(WPad()) == Good(0);
  assert U("01")[1] != U("00")[1] && U("category")[0] != U("amount_minor")[0];
  assert Lookup(WOne().o, U("amount_minor")) == Some(JStr(f));
  assert SlotStep(WOne()) == Good(5);
  var a := WSlots();
  WalkZero(a, 1, 5);
  assert Walk(a, 0, 0) == WTot(5);
  forall o | o == f || o == x
    ensures CoverVerdict(Field(WRaw(o), U("reserves")), Field(WRaw(o), U("outstanding"))) == CV(5 >= (if o == f then 5 else 6))
  {
    var so := JObj([(U("outstanding_minor"), JStr(o))]);
    assert so.o[0].0 == U("outstanding_minor");
    assert [U("outstanding_minor")][0] == U("outstanding_minor");
    assert ExactKeys(so, [U("outstanding_minor")]);
    assert U("reserves")[0] != U("unit")[0] && U("reserves")[0] != U("as_of")[0];
    assert U("outstanding")[0] != U("reserves")[0];
    assert Field(WRaw(o), U("reserves")) == Some(JArr(a));
    var ps := WRaw(o).v.o;
    assert ps[1] == (U("outstanding"), so);
    assert Lookup(ps, U("outstanding")) == Lookup(ps[1..], U("outstanding"));
    assert Field(WRaw(o), U("outstanding")) == Some(so);
    assert Lookup(so.o, U("outstanding_minor")) == Some(JStr(o));
    assert Amt(Some(JStr(o))) == AnInt(if o == f then 5 else 6);
  }
  assert UnitOk(Some(JStr(U("USD_cents"))));
  assert DateOk(Some(JStr(U("2026-10-31"))));
  var s1, s2 := seq(64, _ => 49), seq(64, _ => 50);
  assert s1[0] != s2[0];
  assert SaltOk(Some(JStr(s1))) && SaltOk(Some(JStr(s2)));
}

// No private figures: the unit is echoed when present and not null, otherwise null.
lemma WitnessNoPrivateFigures()
  ensures EchoUnit(Some(JObj([(U("unit"), JStr(U("USD_cents")))]))) == JStr(U("USD_cents"))
  ensures EchoUnit(Some(JObj([(U("unit"), JNull)]))) == JNull
  ensures EchoUnit(Some(JObj([]))) == JNull
  ensures EchoUnit(Some(JNum(5.0))) == JNull
  ensures EchoUnit(None) == JNull
{
}
