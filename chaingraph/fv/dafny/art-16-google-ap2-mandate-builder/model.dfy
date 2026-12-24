// Target: art-16-google-ap2-mandate-builder
// Model of compute(pp)'s output_payload over exact values. No float types.
// TwinCompute pins the decision values with SPEC ensures. TwinComputeFull
// takes the raw strings and performs every comparison, fallback, split,
// uppercasing and branch itself. No assume, no axioms, no verify false.

datatype OptStr = NoStr | Str(s: seq<char>)

// The whitespace set of JavaScript trim() and the \s class.
predicate isWs(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function trimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isWs(s[0]) then trimLeft(s[1..]) else s
}

function trimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isWs(s[|s| - 1]) then trimRight(s[..|s| - 1]) else s
}

function trim(s: seq<char>): seq<char>
{
  trimRight(trimLeft(s))
}

function strOr(v: seq<char>, fb: seq<char>): seq<char>
{
  if |trim(v)| > 0 then trim(v) else fb
}

function tokEnd(s: seq<char>, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
  ensures i <= tokEnd(s, i) <= |s|
{
  if i < |s| && !isWs(s[i]) then tokEnd(s, i + 1) else i
}

function wsEnd(s: seq<char>, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
  ensures i <= wsEnd(s, i) <= |s|
{
  if i < |s| && isWs(s[i]) then wsEnd(s, i + 1) else i
}

function firstTok(s: seq<char>): seq<char>
{
  s[..tokEnd(s, 0)]
}

function secondTok(s: seq<char>): seq<char>
{
  var j := wsEnd(s, tokEnd(s, 0));
  s[j..tokEnd(s, j)]
}

function upChar(c: char): char
{
  if c == 'a' then 'A' else if c == 'b' then 'B' else if c == 'c' then 'C'
  else if c == 'd' then 'D' else if c == 'e' then 'E' else if c == 'f' then 'F'
  else if c == 'g' then 'G' else if c == 'h' then 'H' else if c == 'i' then 'I'
  else if c == 'j' then 'J' else if c == 'k' then 'K' else if c == 'l' then 'L'
  else if c == 'm' then 'M' else if c == 'n' then 'N' else if c == 'o' then 'O'
  else if c == 'p' then 'P' else if c == 'q' then 'Q' else if c == 'r' then 'R'
  else if c == 's' then 'S' else if c == 't' then 'T' else if c == 'u' then 'U'
  else if c == 'v' then 'V' else if c == 'w' then 'W' else if c == 'x' then 'X'
  else if c == 'y' then 'Y' else if c == 'z' then 'Z' else c
}

function upSeq(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [upChar(s[0])] + upSeq(s[1..])
}

function valueOr0(amt: seq<char>): seq<char>
{
  if |firstTok(amt)| == 0 then "0" else firstTok(amt)
}

function currencyOrUsd(amt: seq<char>): seq<char>
{
  if |secondTok(amt)| == 0 then "USD" else upSeq(secondTok(amt))
}

function mandType(raw: seq<char>): seq<char>
{
  if raw == "payment" then "payment" else "checkout"
}

function stageOf(raw: seq<char>): seq<char>
{
  if raw == "closed" then "closed" else "open"
}

function typeName(mt: seq<char>): seq<char>
{
  if mt == "checkout" then "CheckoutMandate" else "PaymentMandate"
}

datatype Out = Out(
  vdc_type: seq<char>,
  vdc_stage: seq<char>,
  issuer: seq<char>,
  has_proof: bool,
  cs_id: seq<char>,
  cs_mandate_type: seq<char>,
  cs_stage: seq<char>,
  cs_merchant: seq<char>,
  cs_checkout_ref: OptStr,
  cs_amount_value: OptStr,
  cs_amount_currency: OptStr,
  cs_max_value: OptStr,
  cs_max_currency: OptStr,
  cs_allow_merchant: OptStr,
  proof_vm: seq<char>
)

lemma RawFacts()
  ensures strOr("", "0 USD") == "0 USD"
  ensures strOr("3239 USD", "0 USD") == "3239 USD"
  ensures firstTok("3239 USD") == "3239"
  ensures secondTok("3239 USD") == "USD"
  ensures upSeq("usd") == "USD"
  ensures mandType("payment") == "payment"
  ensures mandType("checkout") == "checkout"
  ensures stageOf("closed") == "closed"
  ensures stageOf("open") == "open"
  ensures typeName("checkout") == "CheckoutMandate"
  ensures typeName("payment") == "PaymentMandate"
{
}

lemma WitnessFacts()
  ensures valueOr0("") == "0"
  ensures valueOr0("3239 USD") == "3239"
  ensures currencyOrUsd("") == "USD"
  ensures currencyOrUsd("3239 usd") == "USD"
  ensures mandType("") == "checkout"
  ensures stageOf("") == "open"
{
}

method TwinCompute(
  mt: seq<char>, st: seq<char>, agent: seq<char>, subj: seq<char>,
  merch: seq<char>, amt_value: seq<char>, amt_curr: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.vdc_type == typeName(mt)
  // SPEC S2
  ensures o.vdc_stage == st
  // SPEC S3
  ensures o.issuer == agent
  // SPEC S4
  ensures o.has_proof == true
  // SPEC S5
  ensures o.cs_id == subj
  // SPEC S6
  ensures o.cs_mandate_type == mt
  // SPEC S7
  ensures o.cs_stage == st
  // SPEC S8
  ensures o.cs_merchant == merch
  // SPEC S9
  ensures o.proof_vm == agent + "#key-1"
  // SPEC S10
  ensures st == "closed" ==> (o.cs_checkout_ref == Str("checkout:" + merch) && o.cs_amount_value == Str(amt_value) && o.cs_amount_currency == Str(amt_curr))
  // SPEC S11
  // SPEC S12
  // SPEC S13
  // SPEC S14
  ensures st == "closed" ==> (o.cs_max_value == NoStr && o.cs_max_currency == NoStr && o.cs_allow_merchant == NoStr)
  // SPEC S15 non-closed stage leaves checkout and amount fields empty
  ensures !(st == "closed") ==> o.cs_checkout_ref == NoStr
  ensures !(st == "closed") ==> o.cs_amount_value == NoStr
  ensures !(st == "closed") ==> o.cs_amount_currency == NoStr
  // SPEC S16 non-closed payment stage fills max amount fields
  ensures !(st == "closed") && mt == "payment" ==> o.cs_max_value == Str(amt_value)
  ensures !(st == "closed") && mt == "payment" ==> o.cs_max_currency == Str(amt_curr)
  ensures !(st == "closed") && mt == "payment" ==> o.cs_allow_merchant == NoStr
  // SPEC S17 non-closed non-payment stage fills the merchant allow field
  ensures !(st == "closed") && !(mt == "payment") ==> o.cs_max_value == NoStr
  ensures !(st == "closed") && !(mt == "payment") ==> o.cs_max_currency == NoStr
  ensures !(st == "closed") && !(mt == "payment") ==> o.cs_allow_merchant == Str(merch)
{
  var cr: OptStr := NoStr;
  var av: OptStr := NoStr;
  var ac: OptStr := NoStr;
  var mv: OptStr := NoStr;
  var mc: OptStr := NoStr;
  var al: OptStr := NoStr;
  if st == "closed" {
    cr := Str("checkout:" + merch);
    av := Str(amt_value);
    ac := Str(amt_curr);
  } else {
    if mt == "payment" {
      mv := Str(amt_value);
      mc := Str(amt_curr);
    } else {
      al := Str(merch);
    }
  }
  o := Out(typeName(mt), st, agent, true, subj, mt, st, merch, cr, av, ac, mv, mc, al, agent + "#key-1");
}

method TwinComputeFull(
  mt_raw: seq<char>, st_raw: seq<char>, agent_raw: seq<char>,
  subj_raw: seq<char>, merch_raw: seq<char>, amount_raw: seq<char>
) returns (o: Out)
  ensures o.vdc_type == typeName(mandType(mt_raw))
  ensures o.vdc_stage == stageOf(st_raw)
  ensures o.issuer == strOr(agent_raw, "did:example:agent")
  ensures o.has_proof == true
  ensures o.cs_id == strOr(subj_raw, "did:example:subject")
  ensures o.cs_mandate_type == mandType(mt_raw)
  ensures o.cs_stage == stageOf(st_raw)
  ensures o.cs_merchant == strOr(merch_raw, "example-merchant")
  ensures o.proof_vm == strOr(agent_raw, "did:example:agent") + "#key-1"
  ensures stageOf(st_raw) == "closed" ==>
    o.cs_checkout_ref == Str("checkout:" + strOr(merch_raw, "example-merchant"))
  ensures stageOf(st_raw) == "open" ==> o.cs_checkout_ref == NoStr
  ensures stageOf(st_raw) == "open" && mandType(mt_raw) == "checkout" ==>
    o.cs_allow_merchant == Str(strOr(merch_raw, "example-merchant"))
  ensures stageOf(st_raw) == "open" && mandType(mt_raw) == "payment" ==>
    o.cs_allow_merchant == NoStr
{
  o := TwinCompute(mandType(mt_raw), stageOf(st_raw), strOr(agent_raw, "did:example:agent"), strOr(subj_raw, "did:example:subject"), strOr(merch_raw, "example-merchant"), valueOr0(strOr(amount_raw, "0 USD")), currencyOrUsd(strOr(amount_raw, "0 USD")));
}

// A raw field is tagged Str when it is a string, NoStr otherwise.
function textOf(v: OptStr): seq<char>
{
  if v.Str? then v.s else []
}

// The currency is upper-cased; only ASCII currency text is modelled.
predicate Outside(amount: OptStr)
{
  var t := secondTok(strOr(textOf(amount), "0 USD"));
  exists i :: 0 <= i < |t| && t[i] as int > 127
}

method TwinComputeRaw(mt: OptStr, st: OptStr, agent: OptStr, subj: OptStr, merch: OptStr, amount: OptStr) returns (o: Out)
{
  o := TwinComputeFull(textOf(mt), textOf(st), textOf(agent), textOf(subj), textOf(merch), textOf(amount));
}

method AssertSpec(
  mt: seq<char>, st: seq<char>, agent: seq<char>, subj: seq<char>,
  merch: seq<char>, amt_value: seq<char>, amt_curr: seq<char>
)
{
  var o := TwinCompute(mt, st, agent, subj, merch, amt_value, amt_curr);
  assert o.vdc_type == typeName(mt);
  assert o.vdc_stage == st;
  assert o.issuer == agent;
  assert o.has_proof == true;
  assert o.cs_id == subj;
  assert o.cs_mandate_type == mt;
  assert o.cs_stage == st;
  assert o.cs_merchant == merch;
  assert o.proof_vm == agent + "#key-1";
  assert st == "closed" ==> (o.cs_checkout_ref == Str("checkout:" + merch) &&
    o.cs_amount_value == Str(amt_value) && o.cs_amount_currency == Str(amt_curr));
  assert st == "closed" ==> (o.cs_max_value == NoStr && o.cs_max_currency == NoStr && o.cs_allow_merchant == NoStr);
  assert !(st == "closed") ==> o.cs_checkout_ref == NoStr;
  assert !(st == "closed") ==> o.cs_amount_value == NoStr;
  assert !(st == "closed") ==> o.cs_amount_currency == NoStr;
  assert !(st == "closed") && mt == "payment" ==> o.cs_max_value == Str(amt_value);
  assert !(st == "closed") && mt == "payment" ==> o.cs_max_currency == Str(amt_curr);
  assert !(st == "closed") && mt == "payment" ==> o.cs_allow_merchant == NoStr;
  assert !(st == "closed") && !(mt == "payment") ==> o.cs_max_value == NoStr;
  assert !(st == "closed") && !(mt == "payment") ==> o.cs_max_currency == NoStr;
  assert !(st == "closed") && !(mt == "payment") ==> o.cs_allow_merchant == Str(merch);
  if st == "closed" {
    assert o.cs_checkout_ref == Str("checkout:" + merch);
  }
  if st == "open" && mt == "payment" {
    assert o.cs_max_value == Str(amt_value);
  }
}

method Witness()
{
  RawFacts();
  var a := TwinComputeFull("checkout", "open", "agent", "user", "merch", "3239 USD");
  assert a.vdc_type == "CheckoutMandate";
  assert a.cs_checkout_ref == NoStr;
  assert a.cs_allow_merchant == Str("merch");

  var b := TwinComputeFull("payment", "closed", "agent", "user", "merch", "3239 USD");
  assert b.vdc_type == "PaymentMandate";
  assert b.cs_checkout_ref == Str("checkout:merch");
}
