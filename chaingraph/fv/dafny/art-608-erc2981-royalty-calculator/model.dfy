// Target: art-608-erc2981-royalty-calculator
// Dafny model. Model of compute(pp)'s decision layer over exact ints.
// NO float types anywhere. sale_price, royalty_fraction_bps and the claim are
// non-negative integers in the kernel (BigInt throughout), so the royalty is
// an exact quotient (sale * bps) / 10000 on the non-negative domain, which is
// the same floored integer division the reference ERC-2981 pattern uses.
// The driver mirrors the string parsing and the JS float formatting of
// effective_royalty_pct, then passes parsed ints, validity flags and echo
// strings. Dafny decides the range, match and overall verdicts and the amount.
// The validation-failure branch is modelled with the same output fields.
// Detail strings and constant arrays are built in the driver only.

datatype OptStr = NoStr | Str(s: seq<char>)

function royaltyOf(sale: int, bps: int): int
{
  (sale * bps) / 10000
}

function rangeVerdictOf(bps: int): seq<char>
{
  if bps <= 10000 then "CONSISTENT" else "INCONSISTENT"
}

function matchVerdictOf(claim_has: bool, claim: int, computed: int): seq<char>
{
  if !claim_has then "INDETERMINATE"
  else if claim == computed then "CONSISTENT"
  else "INCONSISTENT"
}

function overallOf(valid: bool, rv: seq<char>, mv: seq<char>): seq<char>
{
  if !valid then "INDETERMINATE"
  else if rv == "INCONSISTENT" || mv == "INCONSISTENT" then "INCONSISTENT"
  else if mv == "INDETERMINATE" then "INDETERMINATE"
  else "CONSISTENT"
}

datatype Out = Out(
  overall: seq<char>,
  range_verdict: seq<char>,
  match_verdict: seq<char>,
  royalty: int,
  valid: bool,
  sale_price: OptStr,
  bps_echo: OptStr,
  pct_echo: OptStr,
  claim_echo: OptStr,
  receiver: OptStr
)

lemma VerdictFacts()
  ensures royaltyOf(100, 250) == 2
  ensures royaltyOf(9, 250) == 0
  ensures rangeVerdictOf(250) == "CONSISTENT"
  ensures rangeVerdictOf(10000) == "CONSISTENT"
  ensures rangeVerdictOf(10001) == "INCONSISTENT"
  ensures matchVerdictOf(false, 0, 0) == "INDETERMINATE"
  ensures matchVerdictOf(true, 5, 5) == "CONSISTENT"
  ensures matchVerdictOf(true, 6, 5) == "INCONSISTENT"
  ensures overallOf(false, "CONSISTENT", "CONSISTENT") == "INDETERMINATE"
  ensures overallOf(true, "INCONSISTENT", "CONSISTENT") == "INCONSISTENT"
  ensures overallOf(true, "CONSISTENT", "INCONSISTENT") == "INCONSISTENT"
  ensures overallOf(true, "CONSISTENT", "INDETERMINATE") == "INDETERMINATE"
  ensures overallOf(true, "CONSISTENT", "CONSISTENT") == "CONSISTENT"
{
}

method TwinCompute(
  sale: int, bps: int,
  sale_ok: bool, bps_ok: bool,
  claim: int, claim_has: bool, claim_ok: bool,
  receiver: seq<char>, receiver_ok: bool,
  pct: seq<char>, sale_str: seq<char>, bps_str: seq<char>, claim_str: seq<char>
) returns (o: Out)
  requires 0 <= sale && 0 <= bps && 0 <= claim
  // SPEC S1
  ensures o.royalty == (sale * bps) / 10000
  // SPEC S2
  ensures o.range_verdict == rangeVerdictOf(bps)
  // SPEC S3
  ensures o.match_verdict == matchVerdictOf(claim_has, claim, o.royalty)
  // SPEC S4
  ensures o.overall == overallOf(o.valid, o.range_verdict, o.match_verdict)
  // SPEC S5
  ensures o.valid == (sale_ok && bps_ok && claim_ok)
  // SPEC S6
  ensures o.sale_price == (if sale_ok then Str(sale_str) else NoStr)
  // SPEC S7
  ensures o.bps_echo == (if bps_ok then Str(bps_str) else NoStr)
  // SPEC S8
  ensures o.claim_echo == (if claim_has then Str(claim_str) else NoStr)
  // SPEC S9
  ensures o.receiver == (if receiver_ok then Str(receiver) else NoStr)
  // SPEC S10
  ensures o.pct_echo == (if o.valid then Str(pct) else NoStr)
  // CANDIDATE S11
  ensures o.valid ==> ((o.range_verdict == "INCONSISTENT") == (bps > 10000))
{
  var ok: bool := sale_ok && bps_ok && claim_ok;
  var r: int := royaltyOf(sale, bps);
  var rv: seq<char> := rangeVerdictOf(bps);
  var mv: seq<char> := matchVerdictOf(claim_has, claim, r);
  var ov: seq<char> := overallOf(ok, rv, mv);
  var sp: OptStr := if sale_ok then Str(sale_str) else NoStr;
  var be: OptStr := if bps_ok then Str(bps_str) else NoStr;
  var ce: OptStr := if claim_has then Str(claim_str) else NoStr;
  var recv: OptStr := if receiver_ok then Str(receiver) else NoStr;
  var pe: OptStr := if ok then Str(pct) else NoStr;
  o := Out(ov, rv, mv, r, ok, sp, be, pe, ce, recv);
}

method AssertSpec(
  sale: int, bps: int,
  sale_ok: bool, bps_ok: bool,
  claim: int, claim_has: bool, claim_ok: bool,
  receiver: seq<char>, receiver_ok: bool,
  pct: seq<char>, sale_str: seq<char>, bps_str: seq<char>, claim_str: seq<char>
)
  requires 0 <= sale && 0 <= bps && 0 <= claim
{
  var o := TwinCompute(sale, bps, sale_ok, bps_ok, claim, claim_has, claim_ok,
                       receiver, receiver_ok, pct, sale_str, bps_str, claim_str);
  assert o.royalty == (sale * bps) / 10000;
  assert o.range_verdict == rangeVerdictOf(bps);
  assert o.match_verdict == matchVerdictOf(claim_has, claim, o.royalty);
  assert o.overall == overallOf(o.valid, o.range_verdict, o.match_verdict);
  assert o.valid == (sale_ok && bps_ok && claim_ok);
  assert o.sale_price == (if sale_ok then Str(sale_str) else NoStr);
  assert o.bps_echo == (if bps_ok then Str(bps_str) else NoStr);
  assert o.claim_echo == (if claim_has then Str(claim_str) else NoStr);
  assert o.receiver == (if receiver_ok then Str(receiver) else NoStr);
  assert o.pct_echo == (if o.valid then Str(pct) else NoStr);
  assert o.valid ==> ((o.range_verdict == "INCONSISTENT") == (bps > 10000));
  VerdictFacts();
}
