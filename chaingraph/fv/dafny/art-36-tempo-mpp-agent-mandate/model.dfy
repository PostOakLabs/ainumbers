// Dafny model of the Tempo MPP agent mandate kernel: decode an agent payment
// session and score its risk from the agent DID, the spend cap and the rail.
//
// Numbers cross as a tagged slot: missing, null, not a number, positive or
// negative infinity, or an exact rational taken from the decimal text of the
// value. The model works in exact arithmetic; a numeric input that is not
// finite or is larger in size than 9007199254740991 returns Outside.
// Text crosses as a sequence of characters. The rail and the stablecoin cross
// as tagged values so that a value that is not text is reported unchanged.
// A rail whose property key names a member inherited from the base object
// prototype is reported as Outside.
// compliance_flags lives outside output_payload and is not modelled here.

datatype NumIn =
  | NMissing
  | NNull
  | NNaN
  | NPosInf
  | NNegInf
  | NFin(r: real)

datatype RailIn =
  | RMissing
  | RNull
  | RStr(s: string)
  | ROther(text: string)

datatype CoinIn =
  | CMissing
  | CNull
  | CStr(s: string)
  | COther(text: string)

datatype Out = Out(
  risk_level: string,
  risk_reasons: seq<string>,
  did_valid: bool,
  max_vouchers: int,
  cost_per_call: real,
  rail: string,
  stablecoin: string,
  spend_cap: real,
  rail_is_input: bool,
  coin_is_input: bool,
  spend_is_input: bool
)

datatype Result = Outside | Done(o: Out)

function OutsideNum(n: NumIn): bool
{
  match n
  case NMissing => false
  case NNull => false
  case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0
  case _ => true
}

function SpendOf(n: NumIn): real
{
  match n
  case NFin(r) => r
  case _ => 0.0
}

function SpendIsInput(n: NumIn): bool
{
  match n
  case NMissing => false
  case NNull => false
  case _ => true
}

function RailIsInput(r: RailIn): bool
{
  match r
  case RMissing => false
  case RNull => false
  case _ => true
}

function CoinIsInput(c: CoinIn): bool
{
  match c
  case CMissing => false
  case CNull => false
  case _ => true
}

function RailKeyOf(r: RailIn): string
{
  match r
  case RStr(s) => s
  case ROther(t) => t
  case RMissing => "tempo_stablecoin"
  case RNull => "tempo_stablecoin"
}

function RailIsText(r: RailIn): bool
{
  match r
  case ROther(t) => false
  case _ => true
}

function CoinTextOf(c: CoinIn): string
{
  match c
  case CStr(s) => s
  case COther(t) => t
  case CMissing => "USDC"
  case CNull => "USDC"
}

function JsProtoKey(k: string): bool
{
  k == "constructor" || k == "__defineGetter__" || k == "__defineSetter__"
    || k == "hasOwnProperty" || k == "__lookupGetter__" || k == "__lookupSetter__"
    || k == "isPrototypeOf" || k == "propertyIsEnumerable" || k == "toString"
    || k == "valueOf" || k == "__proto__" || k == "toLocaleString"
}

function DidOK(isStr: bool, t: string): bool
{
  isStr && |t| >= |"did:key:z6Mk"| && t[..|"did:key:z6Mk"|] == "did:key:z6Mk"
}

function RailCost(key: string): real
{
  if key == "tempo_stablecoin" then 1.0 / 1000.0
  else if key == "fiat_card" then 1.0 / 10.0
  else if key == "lightning" then 1.0 / 2000.0
  else 1.0 / 1000.0
}

function LevelOf(valid: bool, railIsStr: bool, railText: string, spend: real): string
{
  if !valid then "HIGH"
  else if railIsStr && railText == "tempo_stablecoin" && spend <= 50.0 then "LOW"
  else "MEDIUM"
}

function ReasonsOf(valid: bool, railIsStr: bool, railText: string, spend: real, spendText: string): seq<string>
{
  if !valid then [
    "Agent DID does not match did:key:z6Mk... format — identity unverified",
    "KYA check failed: cannot confirm agent signer"
  ]
  else if railIsStr && railText == "tempo_stablecoin" && spend <= 50.0 then [
    "Agent DID validated as did:key method (z6Mk prefix, self-describing, registry-free)",
    "Tempo stablecoin rail selected — on-chain settlement, no chargeback risk",
    "Spend cap ≤ $50 — low-value session, minimal exposure"
  ]
  else (["Agent DID validated as did:key method (z6Mk prefix, self-describing, registry-free)"]
    + (if spend > 50.0 then ["Spend cap $" + spendText + " exceeds $50 threshold — elevated exposure"] else [])
    + (if railIsStr && railText == "fiat_card" then ["Fiat card rail — chargeback window applies (60–120 days CNP)"] else [])
    + (if railIsStr && railText == "lightning" then ["Lightning rail — payment channel risk, routing uncertainty"] else []))
}

method TwinCompute(spendCapIn: NumIn, spendCapText: string, didIsStr: bool, didText: string, railIn: RailIn, coinIn: CoinIn) returns (res: Result)
  ensures res.Outside? <==> ((match spendCapIn case NMissing => false case NNull => false case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => true) || (match railIn case RStr(s) => s == "constructor" || s == "__defineGetter__" || s == "__defineSetter__" || s == "hasOwnProperty" || s == "__lookupGetter__" || s == "__lookupSetter__" || s == "isPrototypeOf" || s == "propertyIsEnumerable" || s == "toString" || s == "valueOf" || s == "__proto__" || s == "toLocaleString" case ROther(t) => t == "constructor" || t == "__defineGetter__" || t == "__defineSetter__" || t == "hasOwnProperty" || t == "__lookupGetter__" || t == "__lookupSetter__" || t == "isPrototypeOf" || t == "propertyIsEnumerable" || t == "toString" || t == "valueOf" || t == "__proto__" || t == "toLocaleString" case RMissing => false case RNull => false))
  ensures !res.Outside? ==> res.o.did_valid == (didIsStr && |didText| >= |"did:key:z6Mk"| && didText[..|"did:key:z6Mk"|] == "did:key:z6Mk")
  ensures !res.Outside? ==> res.o.spend_cap == (if spendCapIn.NFin? then spendCapIn.r else 0.0)
  ensures !res.Outside? ==> res.o.rail == (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin")
  ensures !res.Outside? ==> res.o.stablecoin == (match coinIn case CStr(s) => s case COther(t) => t case CMissing => "USDC" case CNull => "USDC")
  ensures !res.Outside? ==> res.o.rail_is_input == (match railIn case RMissing => false case RNull => false case _ => true)
  ensures !res.Outside? ==> res.o.coin_is_input == (match coinIn case CMissing => false case CNull => false case _ => true)
  ensures !res.Outside? ==> res.o.spend_is_input == (match spendCapIn case NMissing => false case NNull => false case _ => true)
  ensures !res.Outside? ==> res.o.cost_per_call == (if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" then 1.0 / 1000.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "fiat_card" then 1.0 / 10.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "lightning" then 1.0 / 2000.0 else 1.0 / 1000.0)
  ensures !res.Outside? ==> res.o.max_vouchers == ((if spendCapIn.NFin? then spendCapIn.r else 0.0) / (if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" then 1.0 / 1000.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "fiat_card" then 1.0 / 10.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "lightning" then 1.0 / 2000.0 else 1.0 / 1000.0)).Floor
  ensures !res.Outside? ==> res.o.risk_level == (if !(didIsStr && |didText| >= |"did:key:z6Mk"| && didText[..|"did:key:z6Mk"|] == "did:key:z6Mk") then "HIGH" else if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" && (if spendCapIn.NFin? then spendCapIn.r else 0.0) <= 50.0 then "LOW" else "MEDIUM")
  ensures !res.Outside? ==> res.o.risk_reasons == (if !(didIsStr && |didText| >= |"did:key:z6Mk"| && didText[..|"did:key:z6Mk"|] == "did:key:z6Mk") then ["Agent DID does not match did:key:z6Mk... format — identity unverified", "KYA check failed: cannot confirm agent signer"] else if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" && (if spendCapIn.NFin? then spendCapIn.r else 0.0) <= 50.0 then ["Agent DID validated as did:key method (z6Mk prefix, self-describing, registry-free)", "Tempo stablecoin rail selected — on-chain settlement, no chargeback risk", "Spend cap ≤ $50 — low-value session, minimal exposure"] else ["Agent DID validated as did:key method (z6Mk prefix, self-describing, registry-free)"] + (if (if spendCapIn.NFin? then spendCapIn.r else 0.0) > 50.0 then ["Spend cap $" + spendCapText + " exceeds $50 threshold — elevated exposure"] else []) + (if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "fiat_card" then ["Fiat card rail — chargeback window applies (60–120 days CNP)"] else []) + (if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "lightning" then ["Lightning rail — payment channel risk, routing uncertainty"] else []))
{
  if OutsideNum(spendCapIn) || JsProtoKey(RailKeyOf(railIn)) {
    res := Outside;
  } else {
    var spend := SpendOf(spendCapIn);
    var valid := DidOK(didIsStr, didText);
    var cpc := RailCost(RailKeyOf(railIn));
    var lvl := LevelOf(valid, RailIsText(railIn), RailKeyOf(railIn), spend);
    var rs := ReasonsOf(valid, RailIsText(railIn), RailKeyOf(railIn), spend, spendCapText);
    res := Done(Out(lvl, rs, valid, (spend / cpc).Floor, cpc, RailKeyOf(railIn), CoinTextOf(coinIn), spend, RailIsInput(railIn), CoinIsInput(coinIn), SpendIsInput(spendCapIn)));
  }
}

method TwinComputeFull(spendCapIn: NumIn, spendCapText: string, didIsStr: bool, didText: string, railIn: RailIn, coinIn: CoinIn) returns (res: Result)
{
  res := TwinCompute(spendCapIn, spendCapText, didIsStr, didText, railIn, coinIn);
}

method AssertSpec(spendCapIn: NumIn, spendCapText: string, didIsStr: bool, didText: string, railIn: RailIn, coinIn: CoinIn)
{
  var res := TwinCompute(spendCapIn, spendCapText, didIsStr, didText, railIn, coinIn);
  assert res.Outside? <==> ((match spendCapIn case NMissing => false case NNull => false case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => true) || (match railIn case RStr(s) => s == "constructor" || s == "__defineGetter__" || s == "__defineSetter__" || s == "hasOwnProperty" || s == "__lookupGetter__" || s == "__lookupSetter__" || s == "isPrototypeOf" || s == "propertyIsEnumerable" || s == "toString" || s == "valueOf" || s == "__proto__" || s == "toLocaleString" case ROther(t) => t == "constructor" || t == "__defineGetter__" || t == "__defineSetter__" || t == "hasOwnProperty" || t == "__lookupGetter__" || t == "__lookupSetter__" || t == "isPrototypeOf" || t == "propertyIsEnumerable" || t == "toString" || t == "valueOf" || t == "__proto__" || t == "toLocaleString" case RMissing => false case RNull => false));
  assert !res.Outside? ==> res.o.did_valid == (didIsStr && |didText| >= |"did:key:z6Mk"| && didText[..|"did:key:z6Mk"|] == "did:key:z6Mk");
  assert !res.Outside? ==> res.o.spend_cap == (if spendCapIn.NFin? then spendCapIn.r else 0.0);
  assert !res.Outside? ==> res.o.rail == (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin");
  assert !res.Outside? ==> res.o.stablecoin == (match coinIn case CStr(s) => s case COther(t) => t case CMissing => "USDC" case CNull => "USDC");
  assert !res.Outside? ==> res.o.rail_is_input == (match railIn case RMissing => false case RNull => false case _ => true);
  assert !res.Outside? ==> res.o.coin_is_input == (match coinIn case CMissing => false case CNull => false case _ => true);
  assert !res.Outside? ==> res.o.spend_is_input == (match spendCapIn case NMissing => false case NNull => false case _ => true);
  assert !res.Outside? ==> res.o.cost_per_call == (if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" then 1.0 / 1000.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "fiat_card" then 1.0 / 10.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "lightning" then 1.0 / 2000.0 else 1.0 / 1000.0);
  assert !res.Outside? ==> res.o.max_vouchers == ((if spendCapIn.NFin? then spendCapIn.r else 0.0) / (if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" then 1.0 / 1000.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "fiat_card" then 1.0 / 10.0 else if (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "lightning" then 1.0 / 2000.0 else 1.0 / 1000.0)).Floor;
  assert !res.Outside? ==> res.o.risk_level == (if !(didIsStr && |didText| >= |"did:key:z6Mk"| && didText[..|"did:key:z6Mk"|] == "did:key:z6Mk") then "HIGH" else if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" && (if spendCapIn.NFin? then spendCapIn.r else 0.0) <= 50.0 then "LOW" else "MEDIUM");
  assert !res.Outside? ==> res.o.risk_reasons == (if !(didIsStr && |didText| >= |"did:key:z6Mk"| && didText[..|"did:key:z6Mk"|] == "did:key:z6Mk") then ["Agent DID does not match did:key:z6Mk... format — identity unverified", "KYA check failed: cannot confirm agent signer"] else if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "tempo_stablecoin" && (if spendCapIn.NFin? then spendCapIn.r else 0.0) <= 50.0 then ["Agent DID validated as did:key method (z6Mk prefix, self-describing, registry-free)", "Tempo stablecoin rail selected — on-chain settlement, no chargeback risk", "Spend cap ≤ $50 — low-value session, minimal exposure"] else ["Agent DID validated as did:key method (z6Mk prefix, self-describing, registry-free)"] + (if (if spendCapIn.NFin? then spendCapIn.r else 0.0) > 50.0 then ["Spend cap $" + spendCapText + " exceeds $50 threshold — elevated exposure"] else []) + (if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "fiat_card" then ["Fiat card rail — chargeback window applies (60–120 days CNP)"] else []) + (if (match railIn case ROther(t) => false case _ => true) && (match railIn case RStr(s) => s case ROther(t) => t case RMissing => "tempo_stablecoin" case RNull => "tempo_stablecoin") == "lightning" then ["Lightning rail — payment channel risk, routing uncertainty"] else []));
}

lemma WitnessPublishedMinimal()
  ensures (25.0 / (1.0 / 1000.0)).Floor == 25000
  ensures (if 25.0 <= 50.0 then "LOW" else "MEDIUM") == "LOW"
  ensures |"did:key:z6MkA"| >= |"did:key:z6Mk"|
  ensures "did:key:z6MkA"[..|"did:key:z6Mk"|] == "did:key:z6Mk"
{
}

lemma WitnessFiatCardAboveFifty()
  ensures (if "fiat_card" == "tempo_stablecoin" then 1.0 / 1000.0 else if "fiat_card" == "fiat_card" then 1.0 / 10.0 else if "fiat_card" == "lightning" then 1.0 / 2000.0 else 1.0 / 1000.0) == 1.0 / 10.0
  ensures (100.0 / (1.0 / 10.0)).Floor == 1000
  ensures (if 100.0 > 50.0 then ["Spend cap $100 exceeds $50 threshold — elevated exposure"] else []) == ["Spend cap $100 exceeds $50 threshold — elevated exposure"]
{
}

lemma WitnessOutsideAndDefaults()
  ensures OutsideNum(NNaN) && OutsideNum(NPosInf) && OutsideNum(NNegInf)
  ensures OutsideNum(NFin(9007199254740992.0)) && !OutsideNum(NFin(9007199254740991.0))
  ensures !OutsideNum(NMissing) && !OutsideNum(NNull) && SpendOf(NMissing) == 0.0 && SpendOf(NFin(0.043)) == 0.043
  ensures RailKeyOf(RMissing) == "tempo_stablecoin" && CoinTextOf(CMissing) == "USDC"
  ensures JsProtoKey("toString") && JsProtoKey("__proto__") && !JsProtoKey("fiat_card")
{
}
