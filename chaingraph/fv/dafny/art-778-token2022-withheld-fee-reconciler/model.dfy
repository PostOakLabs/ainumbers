// art-778-token2022-withheld-fee-reconciler: exact model of compute() for Token-2022 withheld fee reconciliation.
// The raw input arrives tagged; a number carries its JavaScript string form. All amounts are exact integers.
// Out of domain: text or a member name with an unpaired surrogate, anywhere in the input, and more than 64 accounts.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JOdd
           | JArr(items: seq<J>) | JObj(keys: seq<seq<char>>, vals: seq<J>)

datatype MaybeInt = NoInt | JustInt(n: int)
datatype MaybeStr = NoStr | JustStr(s: seq<char>)

datatype Account = Account(address: seq<char>, mint: seq<char>, withheld: nat)
datatype WrongMint = WrongMint(address: seq<char>, declared_mint: seq<char>, account_mint: seq<char>)
datatype Duplicate = Duplicate(address: seq<char>, declared_count: nat)
datatype Destination = Destination(address: seq<char>, mint: seq<char>, authority: seq<char>)

datatype Placement = NoPlacement | Placement(declared_destination_address: seq<char>, declared_destination_mint: seq<char>, declared_mint: seq<char>,
  destination_mint_matches_declared_mint: bool, declared_withdraw_authority: seq<char>, config_withdraw_withheld_authority: MaybeStr,
  declared_withdraw_authority_matches_config: bool, authority_basis: seq<char>)

datatype Out =
  | Refused(code: seq<char>, error: seq<char>, detail: seq<char>)
  | Done(mint: seq<char>, account_count: seq<char>, harvestable_account_count: seq<char>, wrong_mint_account_count: seq<char>,
         duplicate_address_count: seq<char>, mint_withheld_accumulated: seq<char>, recomputed_account_sum: seq<char>,
         declared_total: seq<char>, reconciliation: seq<char>, declared_minus_recomputed: seq<char>,
         sum_over_all_declared_entries: seq<char>, sum_exceeds_u64: bool, post_harvest_mint_withheld: seq<char>,
         post_harvest_would_overflow_u64: bool, wrong_mint_accounts: seq<WrongMint>, duplicate_addresses: seq<Duplicate>,
         fee_receiver_placement: Placement, note: seq<char>)

const U64_MAX: int := 18446744073709551615
const Basis: seq<char> := "WithdrawWithheldTokensFromAccounts and WithdrawWithheldTokensFromMint require the config withdraw_withheld_authority as signer (\"Withdraw from mint instructions must be signed by this key\", pinned source); harvest to the mint is permissionless and needs no authority."
const NoteText: seq<char> := "Withheld amounts are per-account TransferFeeAmount.withheld_amount and the mint-level TransferFeeConfig.withheld_amount, both u64 in token minor units, pinned at solana-program/token-2022 commit b5b7511e5d4f19a6a118b858d83a7fe3b0017b1e. recomputed_account_sum counts only accounts whose mint matches the declared mint: the harvest instruction skips a wrong-mint account with MintMismatch instead of moving its fees. post_harvest_mint_withheld is what the mint would accumulate after harvesting every mint-matching account; the on-chain addition is checked_add, so an amount past u64 fails the harvest with TokenError::Overflow, reported here as post_harvest_would_overflow_u64. Mint and authority comparisons are string equality on the pasted values; this kernel reads nothing on-chain."

function Lookup(ks: seq<seq<char>>, vs: seq<J>, k: seq<char>): J
  decreases |ks|
{
  if |ks| == 0 || |vs| == 0 then JUndef else if ks[0] == k then vs[0] else Lookup(ks[1..], vs[1..], k)
}

function Get(o: J, k: seq<char>): J
{
  if o.JObj? then Lookup(o.keys, o.vals, k) else JUndef
}

// a member of the top-level input: null counts as absent
function Top(pp: J, k: seq<char>): J
{
  if Get(pp, k).JNull? then JUndef else Get(pp, k)
}

predicate Clean(v: J)
  decreases v
{
  match v
  case JOdd => false
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Clean(xs[i])
  case JObj(_, vs) => forall i :: 0 <= i < |vs| ==> Clean(vs[i])
  case _ => true
}

function Digit(d: int): char
  requires 0 <= d <= 15
{
  "0123456789abcdef"[d]
}

function NatStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

predicate AllDigits(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9'
}

function DecValue(s: seq<char>): nat
  requires AllDigits(s)
  decreases |s|
{
  if |s| == 0 then 0 else 10 * DecValue(s[..|s| - 1]) + (s[|s| - 1] as int - '0' as int)
}

function ParseU64(v: J): MaybeInt
{
  if v.JStr? && |v.s| > 0 && AllDigits(v.s) && DecValue(v.s) <= U64_MAX then JustInt(DecValue(v.s)) else NoInt
}

// ---- JSON.stringify ----

function EscapeChar(c: char): seq<char>
{
  var n := c as int;
  if c == '"' then "\\\""
  else if c == '\\' then "\\\\"
  else if n == 8 then "\\b"
  else if n == 9 then "\\t"
  else if n == 10 then "\\n"
  else if n == 12 then "\\f"
  else if n == 13 then "\\r"
  else if n < 32 then "\\u00" + [Digit(n / 16), Digit(n % 16)]
  else [c]
}

function Escape(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then "" else EscapeChar(s[0]) + Escape(s[1..])
}

function Quote(s: seq<char>): seq<char>
{
  "\"" + Escape(s) + "\""
}

function Json(v: J): seq<char>
  decreases v, 1
{
  match v
  case JUndef => "null"
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => if t == "NaN" || t == "Infinity" || t == "-Infinity" then "null" else t
  case JStr(s) => Quote(s)
  case JOdd => ""
  case JArr(xs) => "[" + JsonItems(xs) + "]"
  case JObj(ks, vs) => "{" + JsonMembers(ks, vs) + "}"
}

function JsonItems(xs: seq<J>): seq<char>
  decreases xs, 0
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Json(xs[0])
  else Json(xs[0]) + "," + JsonItems(xs[1..])
}

function JsonMembers(ks: seq<seq<char>>, vs: seq<J>): seq<char>
  decreases vs, 0
{
  if |ks| == 0 || |vs| == 0 then ""
  else
    var rest := JsonMembers(ks[1..], vs[1..]);
    if vs[0].JUndef? then rest
    else
      var head := Quote(ks[0]) + ":" + Json(vs[0]);
      if rest == "" then head else head + "," + rest
}

// ---- kernel rules ----

lemma ParsedBounds(v: J)
  ensures ParseU64(v).JustInt? ==> 0 <= ParseU64(v).n <= U64_MAX
{
}

function Value(v: J): nat
{
  if ParseU64(v).JustInt? && 0 <= ParseU64(v).n then ParseU64(v).n else 0
}

predicate NonEmpty(v: J)
{
  v.JStr? && v.s != ""
}

function Cfg(pp: J): J
{
  Top(pp, "transfer_fee_config")
}

function Authority(pp: J): J
{
  Get(Cfg(pp), "withdraw_withheld_authority")
}

function Entries(pp: J): seq<J>
{
  var v := Top(pp, "accounts");
  if v.JArr? then v.items else []
}

predicate EntryOk(a: J)
{
  a.JObj? && NonEmpty(Get(a, "address")) && NonEmpty(Get(a, "mint")) && ParseU64(Get(a, "withheld_amount")).JustInt?
}

function EntryDetail(a: J, i: nat): seq<char>
{
  var at := "accounts[" + NatStr(i) + "]";
  if !a.JObj? then at + " must be an object { address, mint, withheld_amount }."
  else if !NonEmpty(Get(a, "address")) then at + ".address must be a non-empty string."
  else if !NonEmpty(Get(a, "mint")) then at + ".mint must be a non-empty string."
  else at + ".withheld_amount must be a decimal string in u64 range (TransferFeeAmount.withheld_amount); got " + Json(Get(a, "withheld_amount")) + "."
}

function FirstBad(xs: seq<J>, i: nat): (r: nat)
  requires i <= |xs|
  decreases |xs| - i
  ensures i <= r <= |xs|
  ensures r < |xs| ==> !EntryOk(xs[r])
  ensures forall k :: i <= k < r ==> EntryOk(xs[k])
{
  if i == |xs| || !EntryOk(xs[i]) then i else FirstBad(xs, i + 1)
}

function Text(v: J): seq<char>
{
  if v.JStr? then v.s else ""
}

function AccountOf(a: J): Account
{
  Account(Text(Get(a, "address")), Text(Get(a, "mint")), Value(Get(a, "withheld_amount")))
}

function Accounts(pp: J): seq<Account>
{
  var xs := Entries(pp);
  seq(|xs|, i requires 0 <= i < |xs| => AccountOf(xs[i]))
}

predicate DestOk(d: J)
{
  d.JObj? && NonEmpty(Get(d, "address")) && NonEmpty(Get(d, "mint")) && NonEmpty(Get(d, "withdraw_authority"))
}

datatype Gate = Open | Shut(out: Out)

function ShutCfg(detail: seq<char>): Gate
{
  Shut(Refused("TRANSFER_FEE_CONFIG_MALFORMED", "transfer_fee_config_malformed", detail))
}

function ShutAccounts(detail: seq<char>): Gate
{
  Shut(Refused("ACCOUNTS_MALFORMED", "accounts_malformed", detail))
}

function GateOf(pp: J): Gate
{
  if !NonEmpty(Top(pp, "mint")) then Shut(Refused("MINT_INVALID", "mint_invalid", "mint must be a non-empty string (the declared mint address); got " + Json(Top(pp, "mint")) + "."))
  else if !Cfg(pp).JObj? then ShutCfg("transfer_fee_config must be an object { withdraw_withheld_authority, withheld_amount }.")
  else if !Authority(pp).JNull? && !NonEmpty(Authority(pp)) then ShutCfg("transfer_fee_config.withdraw_withheld_authority must be a non-empty string or null (MaybeNull in the pinned source); got " + Json(Authority(pp)) + ".")
  else if ParseU64(Get(Cfg(pp), "withheld_amount")).NoInt? then ShutCfg("transfer_fee_config.withheld_amount must be a decimal string in u64 range (the mint-accumulated withheld amount); got " + Json(Get(Cfg(pp), "withheld_amount")) + ".")
  else if !Top(pp, "accounts").JArr? then ShutAccounts("accounts must be an array of { address, mint, withheld_amount } objects; an empty array is valid (sum 0).")
  else if FirstBad(Entries(pp), 0) < |Entries(pp)| then ShutAccounts(EntryDetail(Entries(pp)[FirstBad(Entries(pp), 0)], FirstBad(Entries(pp), 0)))
  else if ParseU64(Top(pp, "declared_total")).NoInt? then Shut(Refused("DECLARED_TOTAL_INVALID", "declared_total_invalid", "declared_total must be a decimal string in u64 range; got " + Json(Top(pp, "declared_total")) + "."))
  else if !Top(pp, "destination").JUndef? && !Top(pp, "destination").JObj? then Shut(Refused("DESTINATION_MALFORMED", "destination_malformed", "destination, when supplied, must be an object { address, mint, withdraw_authority }."))
  else if !Top(pp, "destination").JUndef? && !DestOk(Top(pp, "destination")) then Shut(Refused("DESTINATION_MALFORMED", "destination_malformed", "destination.{address, mint, withdraw_authority} must each be a non-empty string when a destination is supplied."))
  else Open
}

function Total(s: seq<Account>): nat
  decreases |s|
{
  if |s| == 0 then 0 else s[0].withheld + Total(s[1..])
}

function Matching(s: seq<Account>, mint: seq<char>): seq<Account>
  decreases |s|
{
  if |s| == 0 then [] else (if s[0].mint == mint then [s[0]] else []) + Matching(s[1..], mint)
}

function Wrong(s: seq<Account>, mint: seq<char>): seq<WrongMint>
  decreases |s|
{
  if |s| == 0 then [] else (if s[0].mint != mint then [WrongMint(s[0].address, mint, s[0].mint)] else []) + Wrong(s[1..], mint)
}

function CountOf(s: seq<Account>, address: seq<char>): nat
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0].address == address then 1 else 0) + CountOf(s[1..], address)
}

// addresses declared more than once, in order of first appearance
function Dups(all: seq<Account>, i: nat): seq<Duplicate>
  requires i <= |all|
  decreases |all| - i
{
  if i == |all| then []
  else
    var rest := Dups(all, i + 1);
    var a := all[i].address;
    if CountOf(all[..i], a) == 0 && CountOf(all, a) > 1 then [Duplicate(a, CountOf(all, a))] + rest else rest
}

function Dec(n: nat): seq<char>
{
  NatStr(n)
}

function Mint(pp: J): seq<char>
{
  Text(Top(pp, "mint"))
}

function Recomputed(pp: J): nat
{
  Total(Matching(Accounts(pp), Mint(pp)))
}

function Declared(pp: J): nat
{
  Value(Top(pp, "declared_total"))
}

function MintWithheld(pp: J): nat
{
  Value(Get(Cfg(pp), "withheld_amount"))
}

function AuthorityOut(pp: J): MaybeStr
{
  if Authority(pp).JStr? then JustStr(Authority(pp).s) else NoStr
}

function PlacementOf(pp: J): Placement
{
  var d := Top(pp, "destination");
  if d.JUndef? then NoPlacement
  else
    var dm := Text(Get(d, "mint"));
    var da := Text(Get(d, "withdraw_authority"));
    Placement(Text(Get(d, "address")), dm, Mint(pp), dm == Mint(pp), da, AuthorityOut(pp), AuthorityOut(pp) == JustStr(da), Basis)
}

predicate InModel(pp: J)
{
  Clean(pp) && |Entries(pp)| <= 64
}

lemma MatchingPlusWrong(s: seq<Account>, mint: seq<char>)
  ensures |Matching(s, mint)| + |Wrong(s, mint)| == |s|
  ensures Total(Matching(s, mint)) <= Total(s)
  decreases |s|
{
  if |s| > 0 {
    MatchingPlusWrong(s[1..], mint);
    var rest := Matching(s[1..], mint);
    if s[0].mint == mint {
      assert Matching(s, mint) == [s[0]] + rest;
      assert ([s[0]] + rest)[1..] == rest;
    } else {
      assert Matching(s, mint) == rest;
    }
  }
}

method TwinCompute(pp: J) returns (ood: bool, o: Out)
  ensures GateOf(pp).Shut? ==> o == GateOf(pp).out
  ensures o.Done? ==> GateOf(pp).Open?
  ensures o.Done? ==> o.mint == Mint(pp)
  ensures o.Done? ==> o.account_count == Dec(|Entries(pp)|)
  ensures o.Done? ==> o.harvestable_account_count == Dec(|Matching(Accounts(pp), Mint(pp))|)
  ensures o.Done? ==> o.wrong_mint_account_count == Dec(|o.wrong_mint_accounts|)
  ensures o.Done? ==> o.duplicate_address_count == Dec(|o.duplicate_addresses|)
  ensures o.Done? ==> o.mint_withheld_accumulated == Dec(MintWithheld(pp))
  ensures o.Done? ==> o.recomputed_account_sum == Dec(Recomputed(pp))
  ensures o.Done? ==> o.declared_total == Dec(Declared(pp))
  ensures o.Done? ==> o.reconciliation == (if Declared(pp) == Recomputed(pp) then "MATCH" else if Declared(pp) > Recomputed(pp) then "DECLARED_ABOVE_RECOMPUTED" else "DECLARED_BELOW_RECOMPUTED")
  ensures o.Done? ==> o.declared_minus_recomputed == (if Declared(pp) == Recomputed(pp) then "0" else if Declared(pp) > Recomputed(pp) then "+" + Dec(Declared(pp) - Recomputed(pp)) else "-" + Dec(Recomputed(pp) - Declared(pp)))
  ensures o.Done? ==> o.sum_over_all_declared_entries == Dec(Total(Accounts(pp)))
  ensures o.Done? ==> o.sum_exceeds_u64 == (Recomputed(pp) > U64_MAX)
  ensures o.Done? ==> o.post_harvest_mint_withheld == Dec(MintWithheld(pp) + Recomputed(pp))
  ensures o.Done? ==> o.post_harvest_would_overflow_u64 == (MintWithheld(pp) + Recomputed(pp) > U64_MAX)
  ensures o.Done? ==> o.wrong_mint_accounts == Wrong(Accounts(pp), Mint(pp))
  ensures o.Done? ==> o.duplicate_addresses == Dups(Accounts(pp), 0)
  ensures o.Done? ==> o.fee_receiver_placement == PlacementOf(pp)
  ensures o.Done? ==> o.note == NoteText
{
  ood := !InModel(pp);
  var gate := GateOf(pp);
  if gate.Shut? {
    assert gate.out.Refused?;
    o := gate.out;
    return;
  }
  var accounts := Accounts(pp);
  var mint := Mint(pp);
  MatchingPlusWrong(accounts, mint);
  var recomputed := Recomputed(pp);
  var declared := Declared(pp);
  var withheld := MintWithheld(pp);
  var wrong := Wrong(accounts, mint);
  var dups := Dups(accounts, 0);
  var reconciliation, difference := "MATCH", "0";
  if declared > recomputed {
    reconciliation, difference := "DECLARED_ABOVE_RECOMPUTED", "+" + Dec(declared - recomputed);
  } else if declared < recomputed {
    reconciliation, difference := "DECLARED_BELOW_RECOMPUTED", "-" + Dec(recomputed - declared);
  }
  o := Done(mint, Dec(|accounts|), Dec(|Matching(accounts, mint)|), Dec(|wrong|), Dec(|dups|), Dec(withheld), Dec(recomputed),
    Dec(declared), reconciliation, difference, Dec(Total(accounts)), recomputed > U64_MAX, Dec(withheld + recomputed),
    withheld + recomputed > U64_MAX, wrong, dups, PlacementOf(pp), NoteText);
}

method TwinComputeFull(pp: J) returns (ood: bool, o: Out)
{
  ood, o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var ood, o := TwinCompute(pp);
  assert GateOf(pp).Shut? ==> o == GateOf(pp).out;
  assert o.Done? ==> GateOf(pp).Open?;
  assert o.Done? ==> o.mint == Mint(pp);
  assert o.Done? ==> o.account_count == Dec(|Entries(pp)|);
  assert o.Done? ==> o.harvestable_account_count == Dec(|Matching(Accounts(pp), Mint(pp))|);
  assert o.Done? ==> o.wrong_mint_account_count == Dec(|o.wrong_mint_accounts|);
  assert o.Done? ==> o.duplicate_address_count == Dec(|o.duplicate_addresses|);
  assert o.Done? ==> o.mint_withheld_accumulated == Dec(MintWithheld(pp));
  assert o.Done? ==> o.recomputed_account_sum == Dec(Recomputed(pp));
  assert o.Done? ==> o.declared_total == Dec(Declared(pp));
  assert o.Done? ==> o.reconciliation == (if Declared(pp) == Recomputed(pp) then "MATCH" else if Declared(pp) > Recomputed(pp) then "DECLARED_ABOVE_RECOMPUTED" else "DECLARED_BELOW_RECOMPUTED");
  assert o.Done? ==> o.declared_minus_recomputed == (if Declared(pp) == Recomputed(pp) then "0" else if Declared(pp) > Recomputed(pp) then "+" + Dec(Declared(pp) - Recomputed(pp)) else "-" + Dec(Recomputed(pp) - Declared(pp)));
  assert o.Done? ==> o.sum_over_all_declared_entries == Dec(Total(Accounts(pp)));
  assert o.Done? ==> o.sum_exceeds_u64 == (Recomputed(pp) > U64_MAX);
  assert o.Done? ==> o.post_harvest_mint_withheld == Dec(MintWithheld(pp) + Recomputed(pp));
  assert o.Done? ==> o.post_harvest_would_overflow_u64 == (MintWithheld(pp) + Recomputed(pp) > U64_MAX);
  assert o.Done? ==> o.wrong_mint_accounts == Wrong(Accounts(pp), Mint(pp));
  assert o.Done? ==> o.duplicate_addresses == Dups(Accounts(pp), 0);
  assert o.Done? ==> o.fee_receiver_placement == PlacementOf(pp);
  assert o.Done? ==> o.note == NoteText;
}

lemma SumCases()
  ensures Total([Account("a", "m", 2), Account("a", "n", 3)]) == 5
  ensures Total(Matching([Account("a", "m", 2), Account("a", "n", 3)], "m")) == 2
  ensures CountOf([Account("a", "m", 2), Account("a", "n", 3)], "a") == 2
  ensures Dec(0) == "0" && Dec(120) == "120"
{
}
