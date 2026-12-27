// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
function NatStr(n: int): str requires 0 <= n decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
// JSON.stringify of a parsed JSON value.
function HexDigit(d: int): int { if d < 10 then 48 + d else 87 + d }
function Escape(c: int): str {
  if c == 34 then [92, 34] else if c == 92 then [92, 92] else if c == 8 then [92, 98] else if c == 9 then [92, 116] else if c == 10 then [92, 110]
  else if c == 12 then [92, 102] else if c == 13 then [92, 114]
  else if c < 32 then [92, 117, 48, 48, HexDigit(c / 16), HexDigit(c % 16)]
  else [c]
}
function LoneEscape(c: int): str { [92, 117, HexDigit(c / 4096 % 16), HexDigit(c / 256 % 16), HexDigit(c / 16 % 16), HexDigit(c % 16)] }
function Body(s: str): str decreases |s| {
  if |s| == 0 then []
  else if 55296 <= s[0] <= 56319 && |s| > 1 && 56320 <= s[1] <= 57343 then [s[0], s[1]] + Body(s[2..])
  else if 55296 <= s[0] <= 57343 then LoneEscape(s[0]) + Body(s[1..])
  else Escape(s[0]) + Body(s[1..])
}
function Quote(s: str): str { [34] + Body(s) + [34] }
function Json(v: J): str decreases v {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => Quote(s)
  case JArr(a) => U("[") + Items(a) + U("]")
  case JObj(o) => U("{") + Members(o) + U("}")
}
function Items(a: seq<J>): str decreases a {
  if |a| == 0 then [] else if |a| == 1 then Json(a[0]) else Json(a[0]) + U(",") + Items(a[1..])
}
function Members(o: seq<(str, J)>): str decreases o {
  if |o| == 0 then []
  else
    var p := o[0];
    assert o[0] in o && p.1 < p;
    if |o| == 1 then Quote(p.0) + U(":") + Json(p.1) else Quote(p.0) + U(":") + Json(p.1) + U(",") + Members(o[1..])
}

predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimLeft(s: str): str decreases |s| { if |s| > 0 && Space(s[0]) then TrimLeft(s[1..]) else s }
function TrimRight(s: str): str decreases |s| { if |s| > 0 && Space(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimRight(TrimLeft(s)) }

function Dec(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
predicate AllDigits(s: str) { forall i | 0 <= i < |s| :: 48 <= s[i] <= 57 }
function Digits(s: str): int decreases |s| { if |s| == 0 then 0 else Digits(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
datatype N = Nil | Int(n: int)
const I64Min: int := -9223372036854775808
const I64Max: int := 9223372036854775807
const U64Max: int := 18446744073709551615
function I64(v: Opt): N {
  if v.None? then Nil
  else if v.v.JStr? then
    var s := v.v.s;
    var neg := |s| > 0 && s[0] == 45;
    var d := if neg then s[1..] else s;
    if |d| > 0 && AllDigits(d) then
      var n := if neg then -Digits(d) else Digits(d);
      if I64Min <= n <= I64Max then Int(n) else Nil
    else Nil
  else if v.v.JNum? && v.v.r == v.v.r.Floor as real && -9007199254740991 <= v.v.r.Floor <= 9007199254740991 then Int(v.v.r.Floor)
  else Nil
}
function Ranged(v: Opt, max: int): N { var n := I64(v); if n.Int? && 0 <= n.n <= max then n else Nil }
predicate Address(v: Opt) { v.Some? && v.v.JStr? && 1 <= |v.v.s| <= 64 }
function Str(v: Opt): str { if v.Some? && v.v.JStr? then v.v.s else [] }
function OrNull(v: Opt): J { if v.Some? then v.v else JNull }
predicate Given(v: Opt) { v.Some? && !v.v.JNull? }

function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
// The alias table. "constructor" and "__proto__" are found on the table's prototype, so the tool accepts them and they mean nothing.
function Alias(k: str): string {
  if k == U("transferfee") || k == U("transferfeeconfig") then "TransferFeeConfig"
  else if k == U("interestbearing") || k == U("interestbearingconfig") then "InterestBearingConfig"
  else if k == U("scaleduiamount") || k == U("scaleduiamountconfig") then "ScaledUiAmountConfig"
  else if k == U("nontransferable") then "NonTransferable"
  else if k == U("permanentdelegate") then "PermanentDelegate"
  else if k == U("pausable") then "Pausable"
  else if k == U("mintcloseauthority") then "MintCloseAuthority"
  else if k == U("defaulaccountstate") || k == U("defaultaccountstate") then "DefaultAccountState"
  else if k == U("transferhook") then "TransferHook"
  else if k == U("confidentialtransfer") then "ConfidentialTransfer"
  else if k == U("confidentialtransferfeeconfig") then "ConfidentialTransferFeeConfig"
  else if k == U("constructor") || k == U("__proto__") then "Inherited"
  else ""
}
function Norm(e: J): string { if e.JStr? then Alias(Lower(Trim(e.s))) else "" }
datatype L = BadList(detail: str) | List(names: seq<string>)
function Names(a: seq<J>, name: string, acc: seq<string>): L decreases |a| {
  if |a| == 0 then List(acc)
  else if !a[0].JStr? then BadList(U(name) + U(" entries must be strings; got ") + Json(a[0]) + U("."))
  else if Norm(a[0]) == "" then BadList(U(name) + U(" contains an unrecognised extension name ") + Json(a[0]) + U("; pass Token-2022 extension names such as \"TransferFeeConfig\" or \"PermanentDelegate\"."))
  else Names(a[1..], name, if Norm(a[0]) in acc then acc else acc + [Norm(a[0])])
}
function Extensions(v: Opt, name: string): L {
  if !Given(v) then List([])
  else if !v.v.JArr? then BadList(U(name) + U(" must be an array of extension name strings; got ") + Json(v.v) + U("."))
  else Names(v.v.a, name, [])
}
predicate BoolBad(v: Opt) { Given(v) && !v.v.JBool? }
predicate IsTrue(v: Opt) { v == Some(JBool(true)) }

datatype E = Err(code: string, detail: str) | Ok
function Got(v: Opt): str { if Given(v) then Json(v.v) else U("null") }
function Check(bad: bool, code: string, msg: string, v: Opt): E { if bad then Err(code, U(msg) + Got(v) + U(".")) else Ok }
function First(a: E, b: E): E { if a.Err? then a else b }

const Required: seq<(string, string)> := [("user_a", "party A (cash receiver)"), ("user_b", "party B (asset receiver)"),
  ("mint_a", "leg A mint"), ("mint_b", "leg B mint"), ("token_program_a", "leg A token program"), ("token_program_b", "leg B token program"),
  ("settlement_authority", "settlement authority"), ("destination_a", "user A's settlement destination"), ("destination_b", "user B's settlement destination"),
  ("mint_a_authority", "mint A authority captured at Create"), ("mint_b_authority", "mint B authority captured at Create")]
function Fields(pp: J, i: nat): E requires i <= |Required| decreases |Required| - i {
  if i == |Required| then Ok
  else if !Address(Get(pp, Required[i].0)) then Err("FIELD_MALFORMED", U(Required[i].0) + U(" (") + U(Required[i].1) + U(") must be a non-empty address string; got ") + Got(Get(pp, Required[i].0)) + U("."))
  else Fields(pp, i + 1)
}
function Head(pp: J): E {
  var nonce := Get(pp, "nonce");
  First(Check(!Address(Get(pp, "owner_program_id")), "OWNER_MALFORMED", "owner_program_id must be a non-empty program-id string; got ", Get(pp, "owner_program_id")),
  First(Check(Ranged(Get(pp, "byte_length"), 65535).Nil?, "BYTE_LENGTH_MALFORMED", "byte_length must be the account data length in bytes (decimal, 0-65535); got ", Get(pp, "byte_length")),
  First(if I64(Get(pp, "now")).Nil? then Err("NOW_REQUIRED", U("now is required and must be the CLUSTER unix timestamp in seconds (Clock::unix_timestamp, validator-vote median \U{2014} cluster time, not wall-clock; never read from the system clock). Pass it explicitly so the expiry checks are deterministic.")) else Ok,
  First(Check(I64(Get(pp, "creation_timestamp")).Nil?, "CREATION_MALFORMED", "creation_timestamp must be a decimal string in i64 range (the record's creation cluster time); got ", Get(pp, "creation_timestamp")),
  First(Check(!(nonce.Some? && nonce.v.JStr? && |nonce.v.s| > 0), "NONCE_MALFORMED", "nonce must be the pasted nonce value as a non-empty string; got ", nonce),
  First(if |Str(nonce)| > 78 then Err("NONCE_MALFORMED", U("nonce must be the pasted nonce value as a non-empty string of at most 78 characters (a decimal u64 has at most 20 digits; a 32-byte seed hex has 64); got a ") + NatStr(|Str(nonce)|) + U("-character string.")) else Ok,
  Fields(pp, 0)))))))
}
function Tail(pp: J): E {
  var e := Get(pp, "earliest_settlement_timestamp");
  First(Check(Ranged(Get(pp, "amount_a"), U64Max).Nil?, "AMOUNT_INVALID", "amount_a must be a decimal string in u64 range; got ", Get(pp, "amount_a")),
  First(Check(Ranged(Get(pp, "amount_b"), U64Max).Nil?, "AMOUNT_INVALID", "amount_b must be a decimal string in u64 range; got ", Get(pp, "amount_b")),
  First(Check(I64(Get(pp, "expiry_timestamp")).Nil?, "EXPIRY_INVALID", "expiry_timestamp must be a decimal string in i64 range; got ", Get(pp, "expiry_timestamp")),
  First(Check(Given(e) && I64(e).Nil?, "EARLIEST_INVALID", "earliest_settlement_timestamp must be null (None = no lower bound) or a decimal string in i64 range; got ", e),
  First(Check(Ranged(Get(pp, "leg_a_extras_count"), 255).Nil?, "HOOK_EXTRAS_INVALID", "leg_a_extras_count must be a u8 count (0-255) of hook trailing accounts for leg A; got ", Get(pp, "leg_a_extras_count")),
  Check(Ranged(Get(pp, "leg_b_extras_count"), 255).Nil?, "HOOK_EXTRAS_INVALID", "leg_b_extras_count must be a u8 count (0-255) of hook trailing accounts for leg B; got ", Get(pp, "leg_b_extras_count")))))))
}
function Mint(pp: J, ext: string, frozen: string, freeze: string): E {
  var l := Extensions(Get(pp, ext), ext);
  if l.BadList? then Err("EXTENSION_LIST_MALFORMED", l.detail)
  else First(if BoolBad(Get(pp, frozen)) then Err("FIELD_MALFORMED", U(frozen) + U(" must be a boolean; got ") + Json(Get(pp, frozen).v) + U(".")) else Ok,
    if BoolBad(Get(pp, freeze)) then Err("FIELD_MALFORMED", U(freeze) + U(" must be a boolean; got ") + Json(Get(pp, freeze).v) + U(".")) else Ok)
}
function Term(exp: J, k: string): Opt { Get(exp, k) }
function Need(exp: J, k: string): E { if Term(exp, k).None? then Err("EXPECTED_TERMS_REQUIRED", U("expected.") + U(k) + U(" is required; the pre-funding checklist verifies the stored record against the agreed deal.")) else Ok }
function Bad(exp: J, k: string, bad: bool, msg: string): E { if bad then Err("EXPECTED_TERMS_MALFORMED", U("expected.") + U(k) + U(msg) + Got(Term(exp, k)) + U(".")) else Ok }
function Party(exp: J, k: string): E { Bad(exp, k, !Address(Term(exp, k)), " must be a non-empty address string; got ") }
function Expected(pp: J): E {
  var raw := Get(pp, "expected");
  if !(raw.Some? && raw.v.JObj?) then Err("EXPECTED_TERMS_REQUIRED", U("expected is required: the funder-supplied agreed terms { amount_a, amount_b, expiry_timestamp, earliest_settlement_timestamp?, user_a, user_b, settlement_authority, destination_a, destination_b }. Without it there is nothing to verify the record against."))
  else
    var x := raw.v;
    var e := Term(x, "earliest_settlement_timestamp");
    First(Need(x, "amount_a"), First(Need(x, "amount_b"), First(Need(x, "expiry_timestamp"), First(Need(x, "user_a"), First(Need(x, "user_b"),
    First(Need(x, "settlement_authority"), First(Need(x, "destination_a"), First(Need(x, "destination_b"),
    First(Bad(x, "amount_a", Ranged(Term(x, "amount_a"), U64Max).Nil?, " must be a decimal string in u64 range; got "),
    First(Bad(x, "amount_b", Ranged(Term(x, "amount_b"), U64Max).Nil?, " must be a decimal string in u64 range; got "),
    First(Bad(x, "expiry_timestamp", I64(Term(x, "expiry_timestamp")).Nil?, " must be a decimal string in i64 range; got "),
    First(Bad(x, "earliest_settlement_timestamp", Given(e) && I64(e).Nil?, " must be null (no lower bound) or a decimal string in i64 range; got "),
    First(Party(x, "user_a"), First(Party(x, "user_b"), First(Party(x, "settlement_authority"), First(Party(x, "destination_a"), Party(x, "destination_b")))))))))))))))))
}
function Refusal(pp: J): E {
  First(Head(pp), First(Tail(pp), First(Mint(pp, "mint_a_extensions", "mint_a_frozen_by_default", "mint_a_freeze_authority_set"),
    First(Mint(pp, "mint_b_extensions", "mint_b_frozen_by_default", "mint_b_freeze_authority_set"), Expected(pp)))))
}

datatype MB = Unbounded | Within(b: bool)
datatype Rec = Rec(owner: str, byteLength: str, userA: str, userB: str, mintA: str, mintB: str, progA: str, progB: str, authority: str,
                   destA: str, destB: str, mintAuthA: str, mintAuthB: str, amountA: str, amountB: str, expiry: str, earliest: Opt2,
                   creation: str, nonce: str, now: str, legA: str, legB: str)
datatype Opt2 = No | Yes(s: str)
datatype Out = Refused(code: string, error: str, detail: str)
             | Done(pass: string, owner: bool, length: bool, terms: bool, mismatches: seq<string>, earliestOk: MB, year: bool, future: bool,
                    noBlocked: bool, blocked: seq<string>, hooks: bool, failed: seq<string>, trust: seq<string>, warnings: seq<str>, rec: Rec)

const Owner: string := "dvp34bdbcEm4f4FCUjGV4mDAkDshaQR4LkK8fdcsyZq"
const Disclaimer: str := U("Values-only recompute over pasted data: NOT legal finality and NOT proof of agreement. CreateDvp is permissionless \U{2014} a record is not proof of agreement (README Notes: the economic terms are not part of the PDA seeds).")
const AuditNote: str := U("The Cantina audit scope mapping for this program commit is UNVERIFIED (the report lists a different repository); this output never cites the audit as coverage.")
const YearNote: str := U("The one-year expiry cap is recomputed against a fixed 365-day year (31,536,000 seconds) from the creation timestamp you supply.")
const TermsNote: string := "Verification is only as good as the expected terms supplied: they come from the funder's record of the agreed deal, and supplying the forged record's own values as \"expected\" makes the check circular."
const LagNote: string := "Cluster time lag: the cluster clock is a validator-vote median that lags real time ~10-30s and can jump; budget ~60s of drift around expiry and earliest boundaries."
const Year: int := 31536000

predicate Blocked(n: string) { n == "TransferFeeConfig" || n == "InterestBearingConfig" || n == "ScaledUiAmountConfig" || n == "NonTransferable" }
function Found(leg: string, names: seq<string>): seq<string> decreases |names| {
  if |names| == 0 then [] else (if Blocked(names[0]) then [leg + names[0]] else []) + Found(leg, names[1..])
}
function Trust(names: seq<string>, frozen: bool, freeze: bool, leg: string): seq<string> {
  (if "PermanentDelegate" in names then ["TRUST_PERMANENT_DELEGATE_MINT_" + leg] else []) +
  (if "Pausable" in names then ["TRUST_PAUSABLE_MINT_" + leg] else []) +
  (if "MintCloseAuthority" in names then ["TRUST_MINT_CLOSE_AUTHORITY_MINT_" + leg] else []) +
  (if "TransferHook" in names then ["TRUST_MUTABLE_TRANSFER_HOOK_MINT_" + leg] else []) +
  (if "ConfidentialTransfer" in names || "ConfidentialTransferFeeConfig" in names then ["TRUST_CONFIDENTIAL_TRANSFER_MINT_" + leg] else []) +
  (if "DefaultAccountState" in names || frozen || freeze then ["TRUST_FROZEN_BY_DEFAULT_OR_FREEZE_AUTHORITY_MINT_" + leg] else [])
}
function Join(a: seq<string>): str decreases |a| { if |a| == 0 then [] else if |a| == 1 then U(a[0]) else U(a[0]) + U(", ") + Join(a[1..]) }
function Val(n: N): int { if n.Int? then n.n else 0 }
function Differ(d: bool, name: string): seq<string> { if d then [name] else [] }
function NamesOf(l: L): seq<string> { if l.List? then l.names else [] }
function Model(pp: J): Out {
  var err := Refusal(pp);
  if err.Err? then Refused(err.code, Lower(U(err.code)), err.detail)
  else
    var x := OrNull(Get(pp, "expected"));
    var owner := Str(Get(pp, "owner_program_id"));
    var byteLength := Val(I64(Get(pp, "byte_length")));
    var now := Val(I64(Get(pp, "now")));
    var creation := Val(I64(Get(pp, "creation_timestamp")));
    var amountA := Val(I64(Get(pp, "amount_a")));
    var amountB := Val(I64(Get(pp, "amount_b")));
    var expiry := Val(I64(Get(pp, "expiry_timestamp")));
    var earliest := I64(Get(pp, "earliest_settlement_timestamp"));
    var legA := Val(I64(Get(pp, "leg_a_extras_count")));
    var legB := Val(I64(Get(pp, "leg_b_extras_count")));
    var a := NamesOf(Extensions(Get(pp, "mint_a_extensions"), "mint_a_extensions"));
    var b := NamesOf(Extensions(Get(pp, "mint_b_extensions"), "mint_b_extensions"));
    var mismatches :=
      Differ(amountA != Val(I64(Get(x, "amount_a"))), "amount_a") + Differ(amountB != Val(I64(Get(x, "amount_b"))), "amount_b") +
      Differ(expiry != Val(I64(Get(x, "expiry_timestamp"))), "expiry_timestamp") +
      Differ(earliest != I64(Get(x, "earliest_settlement_timestamp")), "earliest_settlement_timestamp") +
      Differ(Str(Get(pp, "user_a")) != Str(Get(x, "user_a")), "user_a") + Differ(Str(Get(pp, "user_b")) != Str(Get(x, "user_b")), "user_b") +
      Differ(Str(Get(pp, "settlement_authority")) != Str(Get(x, "settlement_authority")), "settlement_authority") +
      Differ(Str(Get(pp, "destination_a")) != Str(Get(x, "destination_a")), "destination_a") +
      Differ(Str(Get(pp, "destination_b")) != Str(Get(x, "destination_b")), "destination_b");
    var earliestOk := if earliest.Nil? then Unbounded else Within(earliest.n <= expiry);
    var year := expiry <= creation + Year;
    var future := expiry > now;
    var blocked := Found("mint_a:", a) + Found("mint_b:", b);
    var hooks := legA <= 32 && legB <= 32;
    var trust := Trust(a, IsTrue(Get(pp, "mint_a_frozen_by_default")), IsTrue(Get(pp, "mint_a_freeze_authority_set")), "A") +
                 Trust(b, IsTrue(Get(pp, "mint_b_frozen_by_default")), IsTrue(Get(pp, "mint_b_freeze_authority_set")), "B");
    var ownerOk := owner == U(Owner);
    var lengthOk := byteLength == 458;
    var failed :=
      Differ(!ownerOk, "owner") + Differ(!lengthOk, "length") + Differ(|mismatches| != 0, "terms") + Differ(earliestOk == Within(false), "earliest_after_expiry") +
      Differ(!year, "expiry_over_one_year") + Differ(!future, "expiry_not_in_future") + Differ(|blocked| != 0, "blocked_extension") + Differ(!hooks, "hook_extras_over_cap");
    var warnings :=
      (if |mismatches| > 0 then [U("Terms differ on: ") + Join(mismatches) + U(". A forged CreateDvp with attacker destinations would fail exactly this check (README Notes: verify stored terms before depositing).")] else []) +
      (if |blocked| > 0 then [U("Blocked mint extension(s) present: ") + Join(blocked) + U(". The program rejects these with BlockedMintExtension; funding such a leg strands both legs.")] else []) +
      (if !hooks then [U("Hook extras exceed the 32-per-leg cap; the terminal TransferChecked CPI cannot carry them.")] else []) +
      (if |trust| > 0 then [U("Trusted-authority risks accepted as-is by the program: ") + Join(trust) + U(". Surface these in settlement UIs rather than presenting such mints as ordinary tokens.")] else []) +
      (if earliest.Int? && earliestOk == Within(true) && future && now < earliest.n then [U("Cluster time is before earliest_settlement_timestamp: Settle additionally rejects until then.")] else []) +
      [Disclaimer, AuditNote, YearNote, U(LagNote)];
    Done(if |failed| == 0 then "PASS" else "FAIL", ownerOk, lengthOk, |mismatches| == 0, mismatches, earliestOk, year, future, |blocked| == 0, blocked, hooks, failed, trust, warnings,
      Rec(owner, Dec(byteLength), Str(Get(pp, "user_a")), Str(Get(pp, "user_b")), Str(Get(pp, "mint_a")), Str(Get(pp, "mint_b")), Str(Get(pp, "token_program_a")), Str(Get(pp, "token_program_b")),
        Str(Get(pp, "settlement_authority")), Str(Get(pp, "destination_a")), Str(Get(pp, "destination_b")), Str(Get(pp, "mint_a_authority")), Str(Get(pp, "mint_b_authority")),
        Dec(amountA), Dec(amountB), Dec(expiry), if earliest.Int? then Yes(Dec(earliest.n)) else No, Dec(creation), Str(Get(pp, "nonce")), Dec(now), Dec(legA), Dec(legB)))
}
// SPEC
// What an accepted whole number is: a decimal string in i64 range, or a whole number that a double holds exactly.
function Num(pp: J, k: string): int { Val(I64(Get(pp, k))) }
function Expect(pp: J): J { OrNull(Get(pp, "expected")) }
predicate Signed(pp: J, k: string) { I64(Get(pp, k)).Int? }
predicate UpTo(pp: J, k: string, max: int) { Signed(pp, k) && 0 <= Num(pp, k) <= max }
predicate Present(pp: J, k: string) { Given(Get(pp, k)) }
predicate HeadOk(pp: J) {
  Address(Get(pp, "owner_program_id")) && UpTo(pp, "byte_length", 65535) && Signed(pp, "now") && Signed(pp, "creation_timestamp") &&
  Get(pp, "nonce").Some? && Get(pp, "nonce").v.JStr? && 1 <= |Get(pp, "nonce").v.s| <= 78
}
predicate PartiesOk(pp: J) {
  Address(Get(pp, "user_a")) && Address(Get(pp, "user_b")) && Address(Get(pp, "mint_a")) && Address(Get(pp, "mint_b")) &&
  Address(Get(pp, "token_program_a")) && Address(Get(pp, "token_program_b")) && Address(Get(pp, "settlement_authority")) &&
  Address(Get(pp, "destination_a")) && Address(Get(pp, "destination_b")) && Address(Get(pp, "mint_a_authority")) && Address(Get(pp, "mint_b_authority"))
}
predicate TailOk(pp: J) {
  UpTo(pp, "amount_a", 18446744073709551615) && UpTo(pp, "amount_b", 18446744073709551615) && Signed(pp, "expiry_timestamp") &&
  (Present(pp, "earliest_settlement_timestamp") ==> Signed(pp, "earliest_settlement_timestamp")) && UpTo(pp, "leg_a_extras_count", 255) && UpTo(pp, "leg_b_extras_count", 255)
}
predicate ListOk(pp: J, k: string) {
  var v := Get(pp, k);
  Given(v) ==> v.v.JArr? && forall i | 0 <= i < |v.v.a| :: Norm(v.v.a[i]) != ""
}
predicate Flag(pp: J, k: string) { Present(pp, k) ==> Get(pp, k).v.JBool? }
predicate LegOk(pp: J, ext: string, frozen: string, freeze: string) { ListOk(pp, ext) && Flag(pp, frozen) && Flag(pp, freeze) }
predicate ExpectedOk(pp: J) {
  var x := Expect(pp);
  x.JObj? && UpTo(x, "amount_a", 18446744073709551615) && UpTo(x, "amount_b", 18446744073709551615) && Signed(x, "expiry_timestamp") &&
  (Present(x, "earliest_settlement_timestamp") ==> Signed(x, "earliest_settlement_timestamp")) &&
  Address(Get(x, "user_a")) && Address(Get(x, "user_b")) && Address(Get(x, "settlement_authority")) && Address(Get(x, "destination_a")) && Address(Get(x, "destination_b"))
}
predicate Valid(pp: J) {
  HeadOk(pp) && PartiesOk(pp) && TailOk(pp) && LegOk(pp, "mint_a_extensions", "mint_a_frozen_by_default", "mint_a_freeze_authority_set") &&
  LegOk(pp, "mint_b_extensions", "mint_b_frozen_by_default", "mint_b_freeze_authority_set") && ExpectedOk(pp)
}
// Leg extension lists, read as "some entry of the pasted array names it".
predicate Has(pp: J, k: string, name: string) {
  var v := Get(pp, k);
  Given(v) && v.v.JArr? && exists i | 0 <= i < |v.v.a| :: Norm(v.v.a[i]) == name
}
predicate Same(pp: J, k: string) { Str(Get(pp, k)) == Str(Get(Expect(pp), k)) }
predicate SameNum(pp: J, k: string) { Num(pp, k) == Num(Expect(pp), k) }
predicate SameEarliest(pp: J) { I64(Get(pp, "earliest_settlement_timestamp")) == I64(Get(Expect(pp), "earliest_settlement_timestamp")) }
predicate TermsAgree(pp: J) {
  SameNum(pp, "amount_a") && SameNum(pp, "amount_b") && SameNum(pp, "expiry_timestamp") && SameEarliest(pp) && Same(pp, "user_a") && Same(pp, "user_b") &&
  Same(pp, "settlement_authority") && Same(pp, "destination_a") && Same(pp, "destination_b")
}
predicate OwnerOk(pp: J) { Str(Get(pp, "owner_program_id")) == U("dvp34bdbcEm4f4FCUjGV4mDAkDshaQR4LkK8fdcsyZq") }
predicate EarliestLate(pp: J) { Signed(pp, "earliest_settlement_timestamp") && Num(pp, "earliest_settlement_timestamp") > Num(pp, "expiry_timestamp") }
predicate WithinYear(pp: J) { Num(pp, "expiry_timestamp") <= Num(pp, "creation_timestamp") + 31536000 }
predicate Future(pp: J) { Num(pp, "expiry_timestamp") > Num(pp, "now") }
predicate LegBlocked(pp: J, k: string) { Has(pp, k, "TransferFeeConfig") || Has(pp, k, "InterestBearingConfig") || Has(pp, k, "ScaledUiAmountConfig") || Has(pp, k, "NonTransferable") }
predicate NoneBlocked(pp: J) { !LegBlocked(pp, "mint_a_extensions") && !LegBlocked(pp, "mint_b_extensions") }
predicate HooksOk(pp: J) { Num(pp, "leg_a_extras_count") <= 32 && Num(pp, "leg_b_extras_count") <= 32 }
predicate AllPass(pp: J) { OwnerOk(pp) && Num(pp, "byte_length") == 458 && TermsAgree(pp) && !EarliestLate(pp) && WithinYear(pp) && Future(pp) && NoneBlocked(pp) && HooksOk(pp) }
predicate Frozen(pp: J, ext: string, frozen: string, freeze: string) { Has(pp, ext, "DefaultAccountState") || Get(pp, frozen) == Some(JBool(true)) || Get(pp, freeze) == Some(JBool(true)) }

lemma NamesAre(a: seq<J>, name: string, acc: seq<string>)
  ensures Names(a, name, acc).List? <==> forall i | 0 <= i < |a| :: Norm(a[i]) != ""
  ensures Names(a, name, acc).List? ==> forall n :: n in Names(a, name, acc).names <==> n in acc || exists i | 0 <= i < |a| :: Norm(a[i]) == n
  decreases |a|
{
  hide U, Json, Alias, Trim, Lower;
  if |a| > 0 && Norm(a[0]) != "" {
    var next := if Norm(a[0]) in acc then acc else acc + [Norm(a[0])];
    NamesAre(a[1..], name, next);
    if Names(a, name, acc).List? {
      forall n ensures n in Names(a, name, acc).names <==> n in acc || exists i | 0 <= i < |a| :: Norm(a[i]) == n {
        assert n in next <==> n in acc || n == Norm(a[0]);
        if exists i | 0 <= i < |a| :: Norm(a[i]) == n {
          var i :| 0 <= i < |a| && Norm(a[i]) == n;
          if i > 0 { assert a[1..][i - 1] == a[i]; }
        }
        if exists i | 0 <= i < |a[1..]| :: Norm(a[1..][i]) == n {
          var i :| 0 <= i < |a[1..]| && Norm(a[1..][i]) == n;
          assert a[i + 1] == a[1..][i];
        }
      }
    }
    assert forall i | 0 <= i < |a[1..]| :: a[1..][i] == a[i + 1];
  }
}
lemma ListIs(pp: J, k: string)
  ensures Extensions(Get(pp, k), k).List? <==> ListOk(pp, k)
  ensures ListOk(pp, k) ==> forall n :: n != "" ==> (n in NamesOf(Extensions(Get(pp, k), k)) <==> Has(pp, k, n))
{
  var v := Get(pp, k);
  if Given(v) && v.v.JArr? { NamesAre(v.v.a, k, []); }
  hide U, Json, Names, Norm;
}
lemma FieldsAre(pp: J, i: nat)
  requires i <= |Required|
  ensures Fields(pp, i).Ok? <==> forall j | i <= j < |Required| :: Address(Get(pp, Required[j].0))
  ensures Fields(pp, i).Err? ==> Fields(pp, i).code == "FIELD_MALFORMED"
  decreases |Required| - i
{ hide U, Got, Address, Get; if i < |Required| { FieldsAre(pp, i + 1); } }
lemma PartyIs(pp: J)
  ensures Fields(pp, 0).Ok? <==> PartiesOk(pp)
  ensures Fields(pp, 0).Err? ==> Fields(pp, 0).code == "FIELD_MALFORMED"
{
  FieldsAre(pp, 0);
  hide U, Got, Address, Get, Fields;
  assert Required[0].0 == "user_a" && Required[1].0 == "user_b" && Required[2].0 == "mint_a" && Required[3].0 == "mint_b";
  assert Required[4].0 == "token_program_a" && Required[5].0 == "token_program_b" && Required[6].0 == "settlement_authority";
  assert Required[7].0 == "destination_a" && Required[8].0 == "destination_b" && Required[9].0 == "mint_a_authority" && Required[10].0 == "mint_b_authority";
  if PartiesOk(pp) {
    forall j | 0 <= j < |Required| ensures Address(Get(pp, Required[j].0)) {
      assert j == 0 || j == 1 || j == 2 || j == 3 || j == 4 || j == 5 || j == 6 || j == 7 || j == 8 || j == 9 || j == 10;
    }
  }
}
lemma HeadIs(pp: J)
  ensures Head(pp).Ok? <==> HeadOk(pp) && PartiesOk(pp)
{
  PartyIs(pp);
  hide U, Got, Json, Fields, NatStr, I64, PartiesOk;
}
lemma TailIs(pp: J)
  ensures Tail(pp).Ok? <==> TailOk(pp)
{ hide U, Got, Json, I64; }
lemma MintIs(pp: J, ext: string, frozen: string, freeze: string)
  ensures Mint(pp, ext, frozen, freeze).Ok? <==> LegOk(pp, ext, frozen, freeze)
{
  ListIs(pp, ext);
  hide U, Json, Extensions, ListOk;
}
lemma ExpectedIs(pp: J)
  ensures Expected(pp).Ok? <==> ExpectedOk(pp)
{
  hide U, Got, Json, Digits, AllDigits;
  var raw := Get(pp, "expected");
  assert Expect(pp).JObj? <==> raw.Some? && raw.v.JObj?;
  if raw.Some? && raw.v.JObj? {
    var x := raw.v;
    assert x == Expect(pp);
    var e := Term(x, "earliest_settlement_timestamp");
    var needs := Term(x, "amount_a").Some? && Term(x, "amount_b").Some? && Term(x, "expiry_timestamp").Some? && Term(x, "user_a").Some? && Term(x, "user_b").Some? &&
      Term(x, "settlement_authority").Some? && Term(x, "destination_a").Some? && Term(x, "destination_b").Some?;
    var numbers := !Ranged(Term(x, "amount_a"), U64Max).Nil? && !Ranged(Term(x, "amount_b"), U64Max).Nil? && !I64(Term(x, "expiry_timestamp")).Nil? && (Given(e) ==> !I64(e).Nil?);
    var names := Address(Term(x, "user_a")) && Address(Term(x, "user_b")) && Address(Term(x, "settlement_authority")) && Address(Term(x, "destination_a")) && Address(Term(x, "destination_b"));
    assert Expected(pp).Ok? <==> needs && numbers && names by { hide U, Got, Json, Get, I64, Ranged, Address; }
    assert ExpectedOk(pp) <==> numbers && names;
    assert numbers && names ==> needs;
  } else {
    assert !ExpectedOk(pp);
  }
}
lemma Accepts(pp: J)
  ensures Refusal(pp).Ok? <==> Valid(pp)
  ensures Model(pp).Refused? <==> !Valid(pp)
{
  HeadIs(pp); TailIs(pp); ExpectedIs(pp);
  MintIs(pp, "mint_a_extensions", "mint_a_frozen_by_default", "mint_a_freeze_authority_set");
  MintIs(pp, "mint_b_extensions", "mint_b_frozen_by_default", "mint_b_freeze_authority_set");
  hide U, Head, Tail, Mint, Expected, HeadOk, PartiesOk, TailOk, LegOk, ExpectedOk, Lower, Join, Dec, NatStr, I64, Found, Trust, Extensions;
}
lemma Checks(pp: J)
  requires Model(pp).Done?
  ensures Valid(pp)
  ensures var o := Model(pp); (o.owner <==> OwnerOk(pp)) && (o.length <==> Num(pp, "byte_length") == 458) && (o.year <==> WithinYear(pp)) && (o.future <==> Future(pp)) && (o.hooks <==> HooksOk(pp))
  ensures var o := Model(pp); o.earliestOk == (if Signed(pp, "earliest_settlement_timestamp") then Within(!EarliestLate(pp)) else Unbounded)
  ensures var o := Model(pp); (o.terms <==> TermsAgree(pp)) && o.mismatches == Differ(!SameNum(pp, "amount_a"), "amount_a") + Differ(!SameNum(pp, "amount_b"), "amount_b") + Differ(!SameNum(pp, "expiry_timestamp"), "expiry_timestamp") + Differ(!SameEarliest(pp), "earliest_settlement_timestamp") + Differ(!Same(pp, "user_a"), "user_a") + Differ(!Same(pp, "user_b"), "user_b") + Differ(!Same(pp, "settlement_authority"), "settlement_authority") + Differ(!Same(pp, "destination_a"), "destination_a") + Differ(!Same(pp, "destination_b"), "destination_b")
{
  Accepts(pp);
  hide U, Refusal, Lower, Join, Dec, I64, Found, Trust, Extensions, Valid;
}
lemma FoundAre(leg: string, names: seq<string>)
  ensures |Found(leg, names)| == 0 <==> forall n | n in names :: !Blocked(n)
  ensures forall x :: x in Found(leg, names) <==> exists n | n in names :: Blocked(n) && x == leg + n
  decreases |names|
{
  if |names| > 0 { FoundAre(leg, names[1..]); assert names == [names[0]] + names[1..]; }
}
lemma LegFacts(pp: J, k: string)
  requires ListOk(pp, k)
  ensures var names := NamesOf(Extensions(Get(pp, k), k));
    ("PermanentDelegate" in names <==> Has(pp, k, "PermanentDelegate")) && ("Pausable" in names <==> Has(pp, k, "Pausable")) &&
    ("MintCloseAuthority" in names <==> Has(pp, k, "MintCloseAuthority")) && ("TransferHook" in names <==> Has(pp, k, "TransferHook")) &&
    ("ConfidentialTransfer" in names <==> Has(pp, k, "ConfidentialTransfer")) && ("ConfidentialTransferFeeConfig" in names <==> Has(pp, k, "ConfidentialTransferFeeConfig")) &&
    ("DefaultAccountState" in names <==> Has(pp, k, "DefaultAccountState"))
  ensures var names := NamesOf(Extensions(Get(pp, k), k)); (forall n | n in names :: !Blocked(n)) <==> !LegBlocked(pp, k)
{
  ListIs(pp, k);
  hide U, Extensions, Has, ListOk;
}
lemma Legs(pp: J)
  requires Model(pp).Done?
  ensures var o := Model(pp); (o.noBlocked <==> NoneBlocked(pp)) && (o.noBlocked <==> |o.blocked| == 0)
  ensures Model(pp).trust ==
    Trust(NamesOf(Extensions(Get(pp, "mint_a_extensions"), "mint_a_extensions")), IsTrue(Get(pp, "mint_a_frozen_by_default")), IsTrue(Get(pp, "mint_a_freeze_authority_set")), "A") +
    Trust(NamesOf(Extensions(Get(pp, "mint_b_extensions"), "mint_b_extensions")), IsTrue(Get(pp, "mint_b_frozen_by_default")), IsTrue(Get(pp, "mint_b_freeze_authority_set")), "B")
{
  Accepts(pp);
  var a := NamesOf(Extensions(Get(pp, "mint_a_extensions"), "mint_a_extensions"));
  var b := NamesOf(Extensions(Get(pp, "mint_b_extensions"), "mint_b_extensions"));
  LegFacts(pp, "mint_a_extensions"); LegFacts(pp, "mint_b_extensions");
  FoundAre("mint_a:", a); FoundAre("mint_b:", b);
  hide U, Refusal, Lower, Join, Dec, I64, Extensions, Has, Found, Trust;
}
function TrustWant(pp: J, ext: string, frozen: string, freeze: string, leg: string): seq<string> {
  (if Has(pp, ext, "PermanentDelegate") then ["TRUST_PERMANENT_DELEGATE_MINT_" + leg] else []) +
  (if Has(pp, ext, "Pausable") then ["TRUST_PAUSABLE_MINT_" + leg] else []) +
  (if Has(pp, ext, "MintCloseAuthority") then ["TRUST_MINT_CLOSE_AUTHORITY_MINT_" + leg] else []) +
  (if Has(pp, ext, "TransferHook") then ["TRUST_MUTABLE_TRANSFER_HOOK_MINT_" + leg] else []) +
  (if Has(pp, ext, "ConfidentialTransfer") || Has(pp, ext, "ConfidentialTransferFeeConfig") then ["TRUST_CONFIDENTIAL_TRANSFER_MINT_" + leg] else []) +
  (if Frozen(pp, ext, frozen, freeze) then ["TRUST_FROZEN_BY_DEFAULT_OR_FREEZE_AUTHORITY_MINT_" + leg] else [])
}
lemma TrustIs(pp: J, ext: string, frozen: string, freeze: string, leg: string)
  requires ListOk(pp, ext)
  ensures Trust(NamesOf(Extensions(Get(pp, ext), ext)), IsTrue(Get(pp, frozen)), IsTrue(Get(pp, freeze)), leg) == TrustWant(pp, ext, frozen, freeze, leg)
{
  LegFacts(pp, ext);
  hide Extensions, Has, ListOk;
}
lemma TrustAll(pp: J)
  requires Model(pp).Done?
  ensures Model(pp).trust == TrustWant(pp, "mint_a_extensions", "mint_a_frozen_by_default", "mint_a_freeze_authority_set", "A") + TrustWant(pp, "mint_b_extensions", "mint_b_frozen_by_default", "mint_b_freeze_authority_set", "B")
{
  Accepts(pp); Legs(pp);
  TrustIs(pp, "mint_a_extensions", "mint_a_frozen_by_default", "mint_a_freeze_authority_set", "A");
  TrustIs(pp, "mint_b_extensions", "mint_b_frozen_by_default", "mint_b_freeze_authority_set", "B");
  hide U, Model, Trust, TrustWant, Extensions, ListOk;
}
function FailedWant(pp: J): seq<string> {
  Differ(!OwnerOk(pp), "owner") + Differ(Num(pp, "byte_length") != 458, "length") + Differ(!TermsAgree(pp), "terms") + Differ(EarliestLate(pp), "earliest_after_expiry") +
  Differ(!WithinYear(pp), "expiry_over_one_year") + Differ(!Future(pp), "expiry_not_in_future") + Differ(!NoneBlocked(pp), "blocked_extension") + Differ(!HooksOk(pp), "hook_extras_over_cap")
}
lemma Verdict(pp: J)
  requires Model(pp).Done?
  ensures Model(pp).failed == FailedWant(pp)
  ensures Model(pp).pass == (if AllPass(pp) then "PASS" else "FAIL")
{
  Checks(pp); Legs(pp);
  var o := Model(pp);
  assert o.failed == Differ(!o.owner, "owner") + Differ(!o.length, "length") + Differ(|o.mismatches| != 0, "terms") + Differ(o.earliestOk == Within(false), "earliest_after_expiry") +
    Differ(!o.year, "expiry_over_one_year") + Differ(!o.future, "expiry_not_in_future") + Differ(|o.blocked| != 0, "blocked_extension") + Differ(!o.hooks, "hook_extras_over_cap")
    by { hide U, Refusal, Lower, Join, Dec, I64, Found, Trust, Extensions; }
  assert o.pass == (if |o.failed| == 0 then "PASS" else "FAIL") by { hide U, Refusal, Lower, Join, Dec, I64, Found, Trust, Extensions; }
  assert o.terms <==> |o.mismatches| == 0 by { hide U, Refusal, Lower, Join, Dec, I64, Found, Trust, Extensions; }
  hide U, Model, OwnerOk, TermsAgree, EarliestLate, WithinYear, Future, NoneBlocked, HooksOk, Signed, Num;
}
lemma Echo(pp: J)
  requires Model(pp).Done?
  ensures var r := Model(pp).rec; r.owner == Str(Get(pp, "owner_program_id")) && r.byteLength == Dec(Num(pp, "byte_length")) && r.nonce == Str(Get(pp, "nonce")) && r.now == Dec(Num(pp, "now")) && r.creation == Dec(Num(pp, "creation_timestamp"))
  ensures var r := Model(pp).rec; r.userA == Str(Get(pp, "user_a")) && r.userB == Str(Get(pp, "user_b")) && r.mintA == Str(Get(pp, "mint_a")) && r.mintB == Str(Get(pp, "mint_b")) && r.progA == Str(Get(pp, "token_program_a")) && r.progB == Str(Get(pp, "token_program_b"))
  ensures var r := Model(pp).rec; r.authority == Str(Get(pp, "settlement_authority")) && r.destA == Str(Get(pp, "destination_a")) && r.destB == Str(Get(pp, "destination_b")) && r.mintAuthA == Str(Get(pp, "mint_a_authority")) && r.mintAuthB == Str(Get(pp, "mint_b_authority"))
  ensures var r := Model(pp).rec; r.amountA == Dec(Num(pp, "amount_a")) && r.amountB == Dec(Num(pp, "amount_b")) && r.expiry == Dec(Num(pp, "expiry_timestamp")) && r.legA == Dec(Num(pp, "leg_a_extras_count")) && r.legB == Dec(Num(pp, "leg_b_extras_count"))
  ensures var r := Model(pp).rec; r.earliest == (if Signed(pp, "earliest_settlement_timestamp") then Yes(Dec(Num(pp, "earliest_settlement_timestamp"))) else No)
{
  hide U, Refusal, Lower, Join, Dec, I64, Found, Trust, Extensions;
}
method TwinCompute(pp: J) returns (o: Out)
  ensures o.Refused? <==> !Valid(pp)
  ensures o.Done? ==> (o.owner <==> OwnerOk(pp))
  ensures o.Done? ==> (o.length <==> Num(pp, "byte_length") == 458)
  ensures o.Done? ==> (o.terms <==> TermsAgree(pp))
  ensures o.Done? ==> o.mismatches == Differ(!SameNum(pp, "amount_a"), "amount_a") + Differ(!SameNum(pp, "amount_b"), "amount_b") + Differ(!SameNum(pp, "expiry_timestamp"), "expiry_timestamp") + Differ(!SameEarliest(pp), "earliest_settlement_timestamp") + Differ(!Same(pp, "user_a"), "user_a") + Differ(!Same(pp, "user_b"), "user_b") + Differ(!Same(pp, "settlement_authority"), "settlement_authority") + Differ(!Same(pp, "destination_a"), "destination_a") + Differ(!Same(pp, "destination_b"), "destination_b")
  ensures o.Done? ==> o.earliestOk == (if Signed(pp, "earliest_settlement_timestamp") then Within(!EarliestLate(pp)) else Unbounded)
  ensures o.Done? ==> (o.year <==> Num(pp, "expiry_timestamp") <= Num(pp, "creation_timestamp") + 31536000)
  ensures o.Done? ==> (o.future <==> Num(pp, "expiry_timestamp") > Num(pp, "now"))
  ensures o.Done? ==> (o.noBlocked <==> NoneBlocked(pp))
  ensures o.Done? ==> (o.hooks <==> Num(pp, "leg_a_extras_count") <= 32 && Num(pp, "leg_b_extras_count") <= 32)
  ensures o.Done? ==> o.failed == FailedWant(pp)
  ensures o.Done? ==> o.pass == (if AllPass(pp) then "PASS" else "FAIL")
  ensures o.Done? ==> o.trust == TrustWant(pp, "mint_a_extensions", "mint_a_frozen_by_default", "mint_a_freeze_authority_set", "A") + TrustWant(pp, "mint_b_extensions", "mint_b_frozen_by_default", "mint_b_freeze_authority_set", "B")
  ensures o.Done? ==> o.rec.owner == Str(Get(pp, "owner_program_id")) && o.rec.byteLength == Dec(Num(pp, "byte_length")) && o.rec.nonce == Str(Get(pp, "nonce"))
  ensures o.Done? ==> o.rec.now == Dec(Num(pp, "now")) && o.rec.creation == Dec(Num(pp, "creation_timestamp")) && o.rec.expiry == Dec(Num(pp, "expiry_timestamp"))
  ensures o.Done? ==> o.rec.amountA == Dec(Num(pp, "amount_a")) && o.rec.amountB == Dec(Num(pp, "amount_b"))
  ensures o.Done? ==> o.rec.legA == Dec(Num(pp, "leg_a_extras_count")) && o.rec.legB == Dec(Num(pp, "leg_b_extras_count"))
  ensures o.Done? ==> o.rec.userA == Str(Get(pp, "user_a")) && o.rec.userB == Str(Get(pp, "user_b")) && o.rec.mintA == Str(Get(pp, "mint_a")) && o.rec.mintB == Str(Get(pp, "mint_b"))
  ensures o.Done? ==> o.rec.progA == Str(Get(pp, "token_program_a")) && o.rec.progB == Str(Get(pp, "token_program_b")) && o.rec.authority == Str(Get(pp, "settlement_authority"))
  ensures o.Done? ==> o.rec.destA == Str(Get(pp, "destination_a")) && o.rec.destB == Str(Get(pp, "destination_b")) && o.rec.mintAuthA == Str(Get(pp, "mint_a_authority")) && o.rec.mintAuthB == Str(Get(pp, "mint_b_authority"))
  ensures o.Done? ==> o.rec.earliest == (if Signed(pp, "earliest_settlement_timestamp") then Yes(Dec(Num(pp, "earliest_settlement_timestamp"))) else No)
{
  o := Model(pp);
  hide *;
  reveal WithinYear, Future, HooksOk;
  Accepts(pp);
  if o.Done? { Checks(pp); Legs(pp); TrustAll(pp); Verdict(pp); Echo(pp); }
}
method AssertSpec(pp: J) {
  hide *;
  var o := TwinCompute(pp);
  assert o.Refused? <==> !Valid(pp);
  assert o.Done? ==> (o.owner <==> OwnerOk(pp));
  assert o.Done? ==> (o.length <==> Num(pp, "byte_length") == 458);
  assert o.Done? ==> (o.terms <==> TermsAgree(pp));
  assert o.Done? ==> o.mismatches == Differ(!SameNum(pp, "amount_a"), "amount_a") + Differ(!SameNum(pp, "amount_b"), "amount_b") + Differ(!SameNum(pp, "expiry_timestamp"), "expiry_timestamp") + Differ(!SameEarliest(pp), "earliest_settlement_timestamp") + Differ(!Same(pp, "user_a"), "user_a") + Differ(!Same(pp, "user_b"), "user_b") + Differ(!Same(pp, "settlement_authority"), "settlement_authority") + Differ(!Same(pp, "destination_a"), "destination_a") + Differ(!Same(pp, "destination_b"), "destination_b");
  assert o.Done? ==> o.earliestOk == (if Signed(pp, "earliest_settlement_timestamp") then Within(!EarliestLate(pp)) else Unbounded);
  assert o.Done? ==> (o.year <==> Num(pp, "expiry_timestamp") <= Num(pp, "creation_timestamp") + 31536000);
  assert o.Done? ==> (o.future <==> Num(pp, "expiry_timestamp") > Num(pp, "now"));
  assert o.Done? ==> (o.noBlocked <==> NoneBlocked(pp));
  assert o.Done? ==> (o.hooks <==> Num(pp, "leg_a_extras_count") <= 32 && Num(pp, "leg_b_extras_count") <= 32);
  assert o.Done? ==> o.failed == FailedWant(pp);
  assert o.Done? ==> o.pass == (if AllPass(pp) then "PASS" else "FAIL");
  assert o.Done? ==> o.trust == TrustWant(pp, "mint_a_extensions", "mint_a_frozen_by_default", "mint_a_freeze_authority_set", "A") + TrustWant(pp, "mint_b_extensions", "mint_b_frozen_by_default", "mint_b_freeze_authority_set", "B");
  assert o.Done? ==> o.rec.owner == Str(Get(pp, "owner_program_id")) && o.rec.byteLength == Dec(Num(pp, "byte_length")) && o.rec.nonce == Str(Get(pp, "nonce"));
  assert o.Done? ==> o.rec.now == Dec(Num(pp, "now")) && o.rec.creation == Dec(Num(pp, "creation_timestamp")) && o.rec.expiry == Dec(Num(pp, "expiry_timestamp"));
  assert o.Done? ==> o.rec.amountA == Dec(Num(pp, "amount_a")) && o.rec.amountB == Dec(Num(pp, "amount_b"));
  assert o.Done? ==> o.rec.legA == Dec(Num(pp, "leg_a_extras_count")) && o.rec.legB == Dec(Num(pp, "leg_b_extras_count"));
  assert o.Done? ==> o.rec.userA == Str(Get(pp, "user_a")) && o.rec.userB == Str(Get(pp, "user_b")) && o.rec.mintA == Str(Get(pp, "mint_a")) && o.rec.mintB == Str(Get(pp, "mint_b"));
  assert o.Done? ==> o.rec.progA == Str(Get(pp, "token_program_a")) && o.rec.progB == Str(Get(pp, "token_program_b")) && o.rec.authority == Str(Get(pp, "settlement_authority"));
  assert o.Done? ==> o.rec.destA == Str(Get(pp, "destination_a")) && o.rec.destB == Str(Get(pp, "destination_b")) && o.rec.mintAuthA == Str(Get(pp, "mint_a_authority")) && o.rec.mintAuthB == Str(Get(pp, "mint_b_authority"));
  assert o.Done? ==> o.rec.earliest == (if Signed(pp, "earliest_settlement_timestamp") then Yes(Dec(Num(pp, "earliest_settlement_timestamp"))) else No);
}
lemma ExampleRead()
{
  assert Lower([64, 65, 90, 91]) == [64, 97, 122, 91];
  assert Digits([49, 50]) == 12 && Dec(-7) == [45, 55] && NatStr(10) == [49, 48];
  assert I64(Some(JNum(5.0, [53]))) == Int(5) && I64(Some(JNum(1.5, [49]))) == Nil && I64(Some(JBool(true))) == Nil && I64(None) == Nil;
  assert I64(Some(JNum(9007199254740991.0, []))) == Int(9007199254740991) && I64(Some(JNum(9007199254740992.0, []))) == Nil;
  assert I64(Some(JNum(-9007199254740991.0, []))) == Int(-9007199254740991) && I64(Some(JNum(-9007199254740992.0, []))) == Nil;
  assert I64(Some(JStr([45, 53]))) == Int(-5) && I64(Some(JStr([45]))) == Nil && I64(Some(JStr([]))) == Nil;
  assert !Address(Some(JStr([]))) && Address(Some(JStr([97]))) && !Given(Some(JNull)) && !Given(None);
  assert Join([]) == [] && Join(["a"]) == U("a") && Join(["a", "b"]) == U("a") + U(", ") + U("b");
  assert Differ(true, "a") == ["a"] && Differ(false, "a") == [];
}
lemma ExampleNames()
{
  assert Alias([116, 114, 97, 110, 115, 102, 101, 114, 102, 101, 101]) == "TransferFeeConfig" by { assert U("transferfee") == [116, 114, 97, 110, 115, 102, 101, 114, 102, 101, 101]; }
  assert Alias([116, 114, 97, 110, 115, 102, 101, 114, 102, 101, 101, 99, 111, 110, 102, 105, 103]) == "TransferFeeConfig" by { assert U("transferfeeconfig") == [116, 114, 97, 110, 115, 102, 101, 114, 102, 101, 101, 99, 111, 110, 102, 105, 103]; }
  assert Alias([105, 110, 116, 101, 114, 101, 115, 116, 98, 101, 97, 114, 105, 110, 103]) == "InterestBearingConfig" by { assert U("interestbearing") == [105, 110, 116, 101, 114, 101, 115, 116, 98, 101, 97, 114, 105, 110, 103]; }
  assert Alias([105, 110, 116, 101, 114, 101, 115, 116, 98, 101, 97, 114, 105, 110, 103, 99, 111, 110, 102, 105, 103]) == "InterestBearingConfig" by { assert U("interestbearingconfig") == [105, 110, 116, 101, 114, 101, 115, 116, 98, 101, 97, 114, 105, 110, 103, 99, 111, 110, 102, 105, 103]; }
  assert Alias([115, 99, 97, 108, 101, 100, 117, 105, 97, 109, 111, 117, 110, 116]) == "ScaledUiAmountConfig" by { assert U("scaleduiamount") == [115, 99, 97, 108, 101, 100, 117, 105, 97, 109, 111, 117, 110, 116]; }
  assert Alias([115, 99, 97, 108, 101, 100, 117, 105, 97, 109, 111, 117, 110, 116, 99, 111, 110, 102, 105, 103]) == "ScaledUiAmountConfig" by { assert U("scaleduiamountconfig") == [115, 99, 97, 108, 101, 100, 117, 105, 97, 109, 111, 117, 110, 116, 99, 111, 110, 102, 105, 103]; }
  assert Alias([110, 111, 110, 116, 114, 97, 110, 115, 102, 101, 114, 97, 98, 108, 101]) == "NonTransferable" by { assert U("nontransferable") == [110, 111, 110, 116, 114, 97, 110, 115, 102, 101, 114, 97, 98, 108, 101]; }
  assert Alias([112, 101, 114, 109, 97, 110, 101, 110, 116, 100, 101, 108, 101, 103, 97, 116, 101]) == "PermanentDelegate" by { assert U("permanentdelegate") == [112, 101, 114, 109, 97, 110, 101, 110, 116, 100, 101, 108, 101, 103, 97, 116, 101]; }
  assert Alias([112, 97, 117, 115, 97, 98, 108, 101]) == "Pausable" by { assert U("pausable") == [112, 97, 117, 115, 97, 98, 108, 101]; }
  assert Alias([109, 105, 110, 116, 99, 108, 111, 115, 101, 97, 117, 116, 104, 111, 114, 105, 116, 121]) == "MintCloseAuthority" by { assert U("mintcloseauthority") == [109, 105, 110, 116, 99, 108, 111, 115, 101, 97, 117, 116, 104, 111, 114, 105, 116, 121]; }
  assert Alias([100, 101, 102, 97, 117, 108, 97, 99, 99, 111, 117, 110, 116, 115, 116, 97, 116, 101]) == "DefaultAccountState" by { assert U("defaulaccountstate") == [100, 101, 102, 97, 117, 108, 97, 99, 99, 111, 117, 110, 116, 115, 116, 97, 116, 101]; }
  assert Alias([100, 101, 102, 97, 117, 108, 116, 97, 99, 99, 111, 117, 110, 116, 115, 116, 97, 116, 101]) == "DefaultAccountState" by { assert U("defaultaccountstate") == [100, 101, 102, 97, 117, 108, 116, 97, 99, 99, 111, 117, 110, 116, 115, 116, 97, 116, 101]; }
  assert Alias([116, 114, 97, 110, 115, 102, 101, 114, 104, 111, 111, 107]) == "TransferHook" by { assert U("transferhook") == [116, 114, 97, 110, 115, 102, 101, 114, 104, 111, 111, 107]; }
  assert Alias([99, 111, 110, 102, 105, 100, 101, 110, 116, 105, 97, 108, 116, 114, 97, 110, 115, 102, 101, 114]) == "ConfidentialTransfer" by { assert U("confidentialtransfer") == [99, 111, 110, 102, 105, 100, 101, 110, 116, 105, 97, 108, 116, 114, 97, 110, 115, 102, 101, 114]; }
  assert Alias([99, 111, 110, 102, 105, 100, 101, 110, 116, 105, 97, 108, 116, 114, 97, 110, 115, 102, 101, 114, 102, 101, 101, 99, 111, 110, 102, 105, 103]) == "ConfidentialTransferFeeConfig" by { assert U("confidentialtransferfeeconfig") == [99, 111, 110, 102, 105, 100, 101, 110, 116, 105, 97, 108, 116, 114, 97, 110, 115, 102, 101, 114, 102, 101, 101, 99, 111, 110, 102, 105, 103]; }
  assert Alias([99, 111, 110, 115, 116, 114, 117, 99, 116, 111, 114]) == "Inherited" by { assert U("constructor") == [99, 111, 110, 115, 116, 114, 117, 99, 116, 111, 114]; }
  assert Alias([95, 95, 112, 114, 111, 116, 111, 95, 95]) == "Inherited" by { assert U("__proto__") == [95, 95, 112, 114, 111, 116, 111, 95, 95]; }
  assert Alias([]) == "";
}
lemma ExampleSpace()
{
  assert Space(9) && Space(13) && !Space(8) && !Space(14) && Space(32) && !Space(33) && Space(160) && Space(5760) && Space(8192) && Space(8202) && !Space(8203) && !Space(8191);
  assert Space(8232) && Space(8233) && Space(8239) && Space(8287) && Space(12288) && Space(65279) && !Space(65);
  assert TrimLeft([32, 97]) == [97] && TrimRight([97, 32]) == [97] by { assert [32, 97][1..] == [97]; assert [97, 32][..1] == [97]; }
}
lemma ExampleEscape()
{
  assert Escape(34) == [92, 34] && Escape(92) == [92, 92] && Escape(8) == [92, 98] && Escape(9) == [92, 116] && Escape(10) == [92, 110] && Escape(12) == [92, 102] && Escape(13) == [92, 114];
  assert Escape(31) == [92, 117, 48, 48, 49, 102] && Escape(32) == [32] && HexDigit(9) == 57 && HexDigit(10) == 97;
  assert LoneEscape(55296) == [92, 117, 100, 56, 48, 48];
  assert [55296, 56320][2..] == [];
  assert Body([55296, 56320]) == [55296, 56320];
  assert Body([56319, 57343]) == [56319, 57343] by { assert [56319, 57343][2..] == []; }
  assert [55296][1..] == [] && [57343][1..] == [];
  assert Body([55296]) == LoneEscape(55296) && Body([57343]) == LoneEscape(57343);
  assert Body([55295]) == [55295] && Body([57344]) == [57344] by { assert [55295][1..] == [] && [57344][1..] == []; }
  assert Body([56320, 56320]) == LoneEscape(56320) + LoneEscape(56320) by { assert [56320, 56320][1..] == [56320] && [56320][1..] == []; }
}
lemma ExampleMore()
{
  assert Val(Nil) == 0 && Val(Int(3)) == 3;
  assert Names([], "x", ["Pausable"]) == List(["Pausable"]);
}
