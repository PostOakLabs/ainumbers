// Target: art-592-x402-domain-nonce-window-checker
// Dafny model. Model of compute(pp)'s determinate output_payload path.
// Inputs are POST-NORMALISATION by the driver: uint256 fields are ints,
// addresses and nonce are normalised strings, signature is not used here.
// NO float types anywhere.

datatype OptBool = NoBool | YesBool(b: bool)

const ZERO_BYTES32: seq<char> := "0x0000000000000000000000000000000000000000000000000000000000000000"
const DISCLOSURE: seq<char> := "On-chain nonce uniqueness is enforced by the token contract at settlement time, not by this verifier. This tool confirms the authorization is well-formed, correctly signed, and not self-reported as already used -- it cannot confirm the nonce has never been spent on-chain."

function digit(c: int): char
  requires 0 <= c < 10
{
  if c == 0 then '0' else if c == 1 then '1' else if c == 2 then '2'
  else if c == 3 then '3' else if c == 4 then '4' else if c == 5 then '5'
  else if c == 6 then '6' else if c == 7 then '7' else if c == 8 then '8' else '9'
}

function intToStr(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [digit(n)] else intToStr(n / 10) + [digit(n % 10)]
}

datatype Out = Out(
  verdict: seq<char>,
  chain_match: bool,
  contract_match: bool,
  within: bool,
  expired: bool,
  not_yet: bool,
  nonce_ok: bool,
  hard_refuse: bool,
  expected_chain_s: seq<char>,
  expected_contract_s: seq<char>,
  signed_chain_s: seq<char>,
  signed_contract_s: seq<char>,
  valid_after_s: seq<char>,
  valid_before_s: seq<char>,
  now_s: seq<char>,
  nonce: seq<char>,
  nonce_used: OptBool,
  disclosure: seq<char>
)

lemma StrHelpers()
  ensures intToStr(0) == "0"
  ensures intToStr(1) == "1"
  ensures intToStr(8453) == "8453"
  ensures intToStr(2000000000) == "2000000000"
  ensures |ZERO_BYTES32| == 66
{
}

lemma OptBoolHelpers()
  ensures NoBool != YesBool(true)
  ensures NoBool != YesBool(false)
  ensures YesBool(true) != YesBool(false)
{
}

method TwinCompute(
  expected_chain_id: int, signed_chain_id: int,
  valid_after: int, valid_before: int, now_unix: int,
  expected_contract: seq<char>, signed_contract: seq<char>, nonce: seq<char>,
  nonce_used_supplied: bool, nonce_used_value: bool
) returns (o: Out)
  requires 0 <= expected_chain_id && 0 <= signed_chain_id
  requires 0 <= valid_after && 0 <= valid_before && 0 <= now_unix
  // SPEC S1
  ensures o.chain_match == (expected_chain_id == signed_chain_id)
  // SPEC S2
  ensures o.contract_match == (expected_contract == signed_contract)
  // SPEC S3
  ensures o.within == (valid_after <= now_unix && now_unix <= valid_before)
  // SPEC S4
  ensures o.expired == (now_unix > valid_before)
  // SPEC S5
  ensures o.not_yet == (now_unix < valid_after)
  // SPEC S6
  ensures o.nonce_ok == (nonce != ZERO_BYTES32)
  // SPEC S7
  ensures o.hard_refuse == (!o.chain_match || !o.contract_match || !o.within || !o.nonce_ok || o.nonce_used == YesBool(true))
  // SPEC S8
  ensures o.verdict == (if o.hard_refuse then "REFUSE" else "PASS")
  // SPEC S9
  ensures o.expected_chain_s == intToStr(expected_chain_id)
  // SPEC S10
  ensures o.expected_contract_s == expected_contract
  // SPEC S11
  ensures o.signed_chain_s == intToStr(signed_chain_id)
  // SPEC S12
  ensures o.signed_contract_s == signed_contract
  // SPEC S13
  ensures o.valid_after_s == intToStr(valid_after)
  // SPEC S14
  ensures o.valid_before_s == intToStr(valid_before)
  // SPEC S15
  ensures o.now_s == intToStr(now_unix)
  // SPEC S16
  ensures o.nonce == nonce
  // SPEC S17
  ensures o.nonce_used == (if nonce_used_supplied then YesBool(nonce_used_value) else NoBool)
  // SPEC S18
  ensures o.disclosure == DISCLOSURE
  // CANDIDATE S19
  ensures o.verdict == "PASS" ==> (o.chain_match && o.contract_match && o.within && o.nonce_ok && o.nonce_used != YesBool(true))
{
  var cm := expected_chain_id == signed_chain_id;
  var ctm := expected_contract == signed_contract;
  var win := valid_after <= now_unix && now_unix <= valid_before;
  var expd := now_unix > valid_before;
  var ny := now_unix < valid_after;
  var nok := nonce != ZERO_BYTES32;
  var nu: OptBool := if nonce_used_supplied then YesBool(nonce_used_value) else NoBool;
  var hr := !cm || !ctm || !win || !nok || nu == YesBool(true);
  var vd: seq<char> := if hr then "REFUSE" else "PASS";
  o := Out(vd, cm, ctm, win, expd, ny, nok, hr,
           intToStr(expected_chain_id), expected_contract,
           intToStr(signed_chain_id), signed_contract,
           intToStr(valid_after), intToStr(valid_before), intToStr(now_unix),
           nonce, nu, DISCLOSURE);
}

method AssertSpec(
  expected_chain_id: int, signed_chain_id: int,
  valid_after: int, valid_before: int, now_unix: int,
  expected_contract: seq<char>, signed_contract: seq<char>, nonce: seq<char>,
  nonce_used_supplied: bool, nonce_used_value: bool
)
  requires 0 <= expected_chain_id && 0 <= signed_chain_id
  requires 0 <= valid_after && 0 <= valid_before && 0 <= now_unix
{
  var o := TwinCompute(expected_chain_id, signed_chain_id, valid_after, valid_before,
                       now_unix, expected_contract, signed_contract, nonce,
                       nonce_used_supplied, nonce_used_value);
  assert o.chain_match == (expected_chain_id == signed_chain_id);
  assert o.contract_match == (expected_contract == signed_contract);
  assert o.within == (valid_after <= now_unix && now_unix <= valid_before);
  assert o.expired == (now_unix > valid_before);
  assert o.not_yet == (now_unix < valid_after);
  assert o.nonce_ok == (nonce != ZERO_BYTES32);
  assert o.hard_refuse == (!o.chain_match || !o.contract_match || !o.within || !o.nonce_ok || o.nonce_used == YesBool(true));
  assert o.verdict == (if o.hard_refuse then "REFUSE" else "PASS");
  assert o.expected_chain_s == intToStr(expected_chain_id);
  assert o.expected_contract_s == expected_contract;
  assert o.signed_chain_s == intToStr(signed_chain_id);
  assert o.signed_contract_s == signed_contract;
  assert o.valid_after_s == intToStr(valid_after);
  assert o.valid_before_s == intToStr(valid_before);
  assert o.now_s == intToStr(now_unix);
  assert o.nonce == nonce;
  assert o.nonce_used == (if nonce_used_supplied then YesBool(nonce_used_value) else NoBool);
  assert o.disclosure == DISCLOSURE;
  assert o.verdict == "PASS" ==> (o.chain_match && o.contract_match && o.within && o.nonce_ok && o.nonce_used != YesBool(true));
  StrHelpers();
  OptBoolHelpers();
}
