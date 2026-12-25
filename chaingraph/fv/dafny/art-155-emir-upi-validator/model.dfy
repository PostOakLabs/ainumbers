// Dafny model of compute() for art-155-emir-upi-validator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

datatype Opt = None | Some(v: J)

datatype Out = Out(upi_valid: bool, format_ok: bool, asset_ok: bool, classification_consistent: bool, asset_class: J)

// Text written in the model as a string literal, as UTF-16 code units (all literals here are ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const ASSET: seq<seq<int>> := [U("IR"), U("CR"), U("EQ"), U("CO"), U("FX")]

predicate IsAsciiAlnum(c: int) {
  ('A' as int <= c <= 'Z' as int) || ('a' as int <= c <= 'z' as int) || ('0' as int <= c <= '9' as int)
}

predicate AllAlnum(s: seq<int>) {
  forall i :: 0 <= i < |s| ==> IsAsciiAlnum(s[i])
}

function FormatOk(upi: Opt): bool {
  if upi.None? then false
  else if !upi.v.JStr? then false
  else if |upi.v.s| != 12 then false
  else AllAlnum(upi.v.s)
}

function AssetOk(ac: Opt): bool {
  if ac.None? then false
  else if !ac.v.JStr? then false
  else ac.v.s in ASSET
}

function Consistent(asset_ok: bool, it: Opt): bool {
  if !asset_ok then false
  else if it.None? then false
  else if !it.v.JStr? then false
  else |it.v.s| > 0
}

function Echo(ac: Opt): J {
  if ac.None? then JNull
  else if ac.v.JNull? then JNull
  else ac.v
}

function Compute(upi: Opt, ac: Opt, it: Opt): Out {
  var format_ok := FormatOk(upi);
  var asset_ok := AssetOk(ac);
  var consistent := Consistent(asset_ok, it);
  Out(format_ok && consistent, format_ok, asset_ok, consistent, Echo(ac))
}

method TwinCompute(upi: Opt, ac: Opt, it: Opt) returns (o: Out)
  ensures upi.None? ==> !o.format_ok
  ensures (upi.Some? && !upi.v.JStr?) ==> !o.format_ok
  ensures (upi.Some? && upi.v.JStr? && |upi.v.s| != 12) ==> !o.format_ok
  ensures (upi.Some? && upi.v.JStr? && |upi.v.s| == 12 && (forall i :: 0 <= i < 12 ==> ('A' as int <= upi.v.s[i] <= 'Z' as int) || ('a' as int <= upi.v.s[i] <= 'z' as int) || ('0' as int <= upi.v.s[i] <= '9' as int))) ==> o.format_ok
  ensures (upi.Some? && upi.v.JStr? && |upi.v.s| == 12 && (exists i :: 0 <= i < 12 && !(('A' as int <= upi.v.s[i] <= 'Z' as int) || ('a' as int <= upi.v.s[i] <= 'z' as int) || ('0' as int <= upi.v.s[i] <= '9' as int)))) ==> !o.format_ok
  ensures ac.None? ==> !o.asset_ok
  ensures (ac.Some? && !ac.v.JStr?) ==> !o.asset_ok
  ensures (ac.Some? && ac.v.JStr? && (ac.v.s == U("IR") || ac.v.s == U("CR") || ac.v.s == U("EQ") || ac.v.s == U("CO") || ac.v.s == U("FX"))) ==> o.asset_ok
  ensures (ac.Some? && ac.v.JStr? && ac.v.s != U("IR") && ac.v.s != U("CR") && ac.v.s != U("EQ") && ac.v.s != U("CO") && ac.v.s != U("FX")) ==> !o.asset_ok
  ensures !o.asset_ok ==> !o.classification_consistent
  ensures (o.asset_ok && it.None?) ==> !o.classification_consistent
  ensures (o.asset_ok && it.Some? && !it.v.JStr?) ==> !o.classification_consistent
  ensures (o.asset_ok && it.Some? && it.v.JStr? && |it.v.s| == 0) ==> !o.classification_consistent
  ensures (o.asset_ok && it.Some? && it.v.JStr? && |it.v.s| > 0) ==> o.classification_consistent
  ensures o.upi_valid <==> (o.format_ok && o.classification_consistent)
  ensures ac.None? ==> o.asset_class == JNull
  ensures (ac.Some? && ac.v.JNull?) ==> o.asset_class == JNull
  ensures (ac.Some? && !ac.v.JNull?) ==> o.asset_class == ac.v
{
  o := Compute(upi, ac, it);
}

method TwinComputeFull(upi: Opt, ac: Opt, it: Opt) returns (o: Out)
{
  o := TwinCompute(upi, ac, it);
}

method AssertSpec(upi: Opt, ac: Opt, it: Opt)
{
  var o := TwinCompute(upi, ac, it);
  assert upi.None? ==> !o.format_ok;
  assert (upi.Some? && !upi.v.JStr?) ==> !o.format_ok;
  assert (upi.Some? && upi.v.JStr? && |upi.v.s| != 12) ==> !o.format_ok;
  assert (upi.Some? && upi.v.JStr? && |upi.v.s| == 12 && (forall i :: 0 <= i < 12 ==> ('A' as int <= upi.v.s[i] <= 'Z' as int) || ('a' as int <= upi.v.s[i] <= 'z' as int) || ('0' as int <= upi.v.s[i] <= '9' as int))) ==> o.format_ok;
  assert (upi.Some? && upi.v.JStr? && |upi.v.s| == 12 && (exists i :: 0 <= i < 12 && !(('A' as int <= upi.v.s[i] <= 'Z' as int) || ('a' as int <= upi.v.s[i] <= 'z' as int) || ('0' as int <= upi.v.s[i] <= '9' as int)))) ==> !o.format_ok;
  assert ac.None? ==> !o.asset_ok;
  assert (ac.Some? && !ac.v.JStr?) ==> !o.asset_ok;
  assert (ac.Some? && ac.v.JStr? && (ac.v.s == U("IR") || ac.v.s == U("CR") || ac.v.s == U("EQ") || ac.v.s == U("CO") || ac.v.s == U("FX"))) ==> o.asset_ok;
  assert (ac.Some? && ac.v.JStr? && ac.v.s != U("IR") && ac.v.s != U("CR") && ac.v.s != U("EQ") && ac.v.s != U("CO") && ac.v.s != U("FX")) ==> !o.asset_ok;
  assert !o.asset_ok ==> !o.classification_consistent;
  assert (o.asset_ok && it.None?) ==> !o.classification_consistent;
  assert (o.asset_ok && it.Some? && !it.v.JStr?) ==> !o.classification_consistent;
  assert (o.asset_ok && it.Some? && it.v.JStr? && |it.v.s| == 0) ==> !o.classification_consistent;
  assert (o.asset_ok && it.Some? && it.v.JStr? && |it.v.s| > 0) ==> o.classification_consistent;
  assert o.upi_valid <==> (o.format_ok && o.classification_consistent);
  assert ac.None? ==> o.asset_class == JNull;
  assert (ac.Some? && ac.v.JNull?) ==> o.asset_class == JNull;
  assert (ac.Some? && !ac.v.JNull?) ==> o.asset_class == ac.v;
}

// Witness: the first published test case is a valid UPI.
lemma WitnessValid()
  ensures Compute(Some(JStr(U("DJMM0VX7HY4A"))), Some(JStr(U("IR"))), Some(JStr(U("IRS")))).upi_valid
{
}

// Witness: a well-formed UPI with an asset class outside the list is invalid, but the format still passes.
lemma WitnessBadAsset()
  ensures var o := Compute(Some(JStr(U("DJMM0VX7HY4A"))), Some(JStr(U("XX"))), Some(JStr(U("IRS")))); o.format_ok && !o.asset_ok && !o.upi_valid && o.asset_class == JStr(U("XX"))
{
  assert U("XX")[0] == 'X' as int;
  assert U("IR")[0] == 'I' as int && U("CR")[0] == 'C' as int && U("EQ")[0] == 'E' as int && U("CO")[1] == 'O' as int && U("FX")[0] == 'F' as int;
  assert U("CO")[0] == 'C' as int && U("XX")[1] == 'X' as int;
}

// Witness: an 8-character UPI fails the format but keeps a consistent classification.
lemma WitnessShort()
  ensures var o := Compute(Some(JStr(U("SHORTBAD"))), Some(JStr(U("FX"))), Some(JStr(U("FXSwap")))); !o.format_ok && o.classification_consistent && !o.upi_valid
{
}
