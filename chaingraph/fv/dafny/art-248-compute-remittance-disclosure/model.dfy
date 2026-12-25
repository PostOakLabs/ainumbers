// Model of compute() for the remittance disclosure arithmetic, over exact rationals.
// Each numeric field arrives as the value Number() gives for it, read as the decimal that
// String() prints. A field that reads as no number takes the tool's default. A field that
// reads as Infinity or -Infinity, or is beyond 9007199254740991, makes the input Outside.

const TABLE_VERSION: seq<char> := "REG-E-SUBPART-B-12CFR1005.31-2024"
const TABLE_SOURCE: seq<char> := "12 CFR §1005.31 (CFPB, effective 2013, current 2024 ed.); 12 CFR §1005.32 estimate conditions"
const REGULATORY_BASIS: seq<char> := "12 CFR §1005.31 (Reg E subpart B, CFPB) required disclosure field set; 12 CFR §1005.32 estimate permissibility conditions"
const PII_NOTE: seq<char> := "ZERO PII: amounts, rates, fees, taxes only. No sender, recipient, or account data enters this kernel."
const ANCHOR_SURFACE: seq<char> := "anchor.ainumbers.co/mcp -- anchor execution_hash pre-transfer to create a tamper-evident disclosure receipt for CFPB exam and error-resolution disputes (12 CFR §1005.33)"

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function Round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function Abs(v: real): real
{
  if v < 0.0 then -v else v
}

function TransferOf(send_amount: real, provider_fee: real, third_party_fees: real, taxes: real): real
{
  Round6(if send_amount - Round6(provider_fee + third_party_fees + taxes) > 0.0
         then send_amount - Round6(provider_fee + third_party_fees + taxes) else 0.0)
}

function RateOf(exchange_rate: real): real
{
  Round6(exchange_rate)
}

datatype DisclosureType = EXACT_D | ESTIMATED_D
datatype Fees = Fees(provider_fee: real, third_party_fees: real, taxes: real, total_fees_usd: real)
datatype Out = Out(
  transfer_amount_usd: real,
  exchange_rate_disclosed: real,
  amount_received_dest: real,
  destination_currency: seq<char>,
  destination_country: seq<char>,
  fees: Fees,
  total_to_sender_usd: real,
  disclosure_type: DisclosureType,
  estimate_permissible: bool,
  required_fields_complete: bool,
  accounting_identity_ok: bool,
  accounting_identity_delta: real,
  table_version: seq<char>,
  table_source: seq<char>,
  regulatory_basis: seq<char>,
  pii_note: seq<char>,
  anchor_surface: seq<char>
)

// Rounding a nonnegative amount to six decimals cannot make it negative.
lemma Round6Nonnegative(v: real)
  requires v >= 0.0
  ensures Round6(v) >= 0.0
{
  var f := (v * 1000000.0 + 0.5).Floor;
  assert (f as real) <= v * 1000000.0 + 0.5;
  assert v * 1000000.0 + 0.5 < (f as real) + 1.0;
  assert (f as real) > -0.5;
  assert f >= 0;
}

// When rounded deductions cover the send amount the disclosed transfer is zero.
lemma TransferOfZeroWhenCovered(send_amount: real, provider_fee: real, third_party_fees: real, taxes: real)
  requires send_amount <= Round6(provider_fee + third_party_fees + taxes)
  ensures TransferOf(send_amount, provider_fee, third_party_fees, taxes) == 0.0
{ }

// With no deductions a positive send amount is disclosed at six decimals unchanged.
lemma TransferOfNoDeductions(send_amount: real)
  requires send_amount > 0.0
  ensures TransferOf(send_amount, 0.0, 0.0, 0.0) == Round6(send_amount)
{ }

// The strict boolean test is true for JBool(true) only, not for lookalikes.
lemma StrictTrueOnlyBoolTrue(b: bool)
  requires b
  ensures StrictTrue(JBool(b)) && !StrictTrue(JNum(1.0)) && !StrictTrue(JStr("true")) && !StrictTrue(JNull) && !StrictTrue(JMissing) && !StrictTrue(JArr([]))
{ }

// A JSON value as it reaches the tool, for the text and flag fields.
datatype JVal =
  | JMissing
  | JNull
  | JBool(b: bool)
  | JNum(n: real)
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)
  | JOther

// Number(value) of a numeric field.
datatype NumIn = Finite(v: real) | NotNum | PlusInf | MinusInf

datatype Input = Input(send: NumIn, rate: NumIn, provider: NumIn, third: NumIn, taxes: NumIn, currency: JVal, country: JVal, estimate: JVal)

datatype Result = Outside | Inside(o: Out)

predicate Beyond(n: NumIn)
{
  n.PlusInf? || n.MinusInf? || (n.Finite? && (n.v > 9007199254740991.0 || n.v < -9007199254740991.0))
}

// _finite(v, def): the number when it is finite, otherwise the default.
function SafeNum(n: NumIn, def: real): real
{
  if n.Finite? then n.v else def
}

// typeof p.<field> === 'string' ? p.<field> : <default>.
function RawString(v: JVal, def: seq<char>): seq<char>
{
  match v
  case JStr(s) => s
  case _ => def
}

// p.estimate_permissible === true. Every other JSON shape is false.
function StrictTrue(v: JVal): bool
{
  match v
  case JBool(b) => b
  case _ => false
}

method TwinCompute(inp: Input) returns (r: Result)
  ensures r.Outside? <==> (Beyond(inp.send) || Beyond(inp.rate) || Beyond(inp.provider) || Beyond(inp.third) || Beyond(inp.taxes))
  ensures r.Inside? ==> r.o.transfer_amount_usd == TransferOf(SafeNum(inp.send, 0.0), SafeNum(inp.provider, 0.0), SafeNum(inp.third, 0.0), SafeNum(inp.taxes, 0.0))
  ensures r.Inside? ==> r.o.exchange_rate_disclosed == RateOf(SafeNum(inp.rate, 1.0))
  ensures r.Inside? ==> r.o.amount_received_dest == Round2(TransferOf(SafeNum(inp.send, 0.0), SafeNum(inp.provider, 0.0), SafeNum(inp.third, 0.0), SafeNum(inp.taxes, 0.0)) * RateOf(SafeNum(inp.rate, 1.0)))
  ensures r.Inside? ==> r.o.destination_currency == RawString(inp.currency, "MXN")
  ensures r.Inside? ==> r.o.destination_country == RawString(inp.country, "MX")
  ensures r.Inside? ==> r.o.fees.provider_fee == Round2(SafeNum(inp.provider, 0.0))
  ensures r.Inside? ==> r.o.fees.third_party_fees == Round2(SafeNum(inp.third, 0.0))
  ensures r.Inside? ==> r.o.fees.taxes == Round2(SafeNum(inp.taxes, 0.0))
  ensures r.Inside? ==> r.o.fees.total_fees_usd == Round2(SafeNum(inp.provider, 0.0) + SafeNum(inp.third, 0.0) + SafeNum(inp.taxes, 0.0))
  ensures r.Inside? ==> r.o.total_to_sender_usd == Round2(SafeNum(inp.send, 0.0))
  ensures r.Inside? ==> r.o.disclosure_type == (if StrictTrue(inp.estimate) then ESTIMATED_D else EXACT_D)
  ensures r.Inside? ==> r.o.estimate_permissible == StrictTrue(inp.estimate)
  ensures r.Inside? ==> r.o.required_fields_complete == (SafeNum(inp.send, 0.0) > 0.0 && SafeNum(inp.rate, 1.0) > 0.0 && |RawString(inp.currency, "MXN")| > 0 && |RawString(inp.country, "MX")| > 0)
  ensures r.Inside? ==> r.o.accounting_identity_delta == 0.0
  ensures r.Inside? ==> r.o.accounting_identity_ok == (r.o.accounting_identity_delta < 0.01)
  ensures r.Inside? ==> r.o.table_version == TABLE_VERSION
  ensures r.Inside? ==> r.o.table_source == TABLE_SOURCE
  ensures r.Inside? ==> r.o.regulatory_basis == REGULATORY_BASIS
  ensures r.Inside? ==> r.o.pii_note == PII_NOTE
  ensures r.Inside? ==> r.o.anchor_surface == ANCHOR_SURFACE
{
  if Beyond(inp.send) || Beyond(inp.rate) || Beyond(inp.provider) || Beyond(inp.third) || Beyond(inp.taxes) {
    return Outside;
  }
  var send := SafeNum(inp.send, 0.0);
  var exchange := SafeNum(inp.rate, 1.0);
  var provider := SafeNum(inp.provider, 0.0);
  var third := SafeNum(inp.third, 0.0);
  var taxes := SafeNum(inp.taxes, 0.0);
  var currency := RawString(inp.currency, "MXN");
  var country := RawString(inp.country, "MX");
  var estimate := StrictTrue(inp.estimate);
  var transfer: real := TransferOf(send, provider, third, taxes);
  var rate: real := RateOf(exchange);
  var received: real := Round2(TransferOf(SafeNum(inp.send, 0.0), SafeNum(inp.provider, 0.0), SafeNum(inp.third, 0.0), SafeNum(inp.taxes, 0.0)) * RateOf(SafeNum(inp.rate, 1.0)));
  var fees: Fees := Fees(Round2(provider), Round2(third), Round2(taxes), Round2(provider + third + taxes));
  var delta: real := Round6(Abs(received - received));
  r := Inside(Out(transfer, rate, received, currency, country, fees,
           Round2(send), if estimate then ESTIMATED_D else EXACT_D,
           estimate,
           send > 0.0 && exchange > 0.0 && |currency| > 0 && |country| > 0,
           delta < 0.01, delta, TABLE_VERSION, TABLE_SOURCE, REGULATORY_BASIS, PII_NOTE, ANCHOR_SURFACE));
}

method TwinComputeFull(inp: Input) returns (r: Result)
{
  r := TwinCompute(inp);
}

method AssertSpec(inp: Input)
{
  var r := TwinCompute(inp);
  assert r.Outside? <==> (Beyond(inp.send) || Beyond(inp.rate) || Beyond(inp.provider) || Beyond(inp.third) || Beyond(inp.taxes));
  assert r.Inside? ==> r.o.transfer_amount_usd == TransferOf(SafeNum(inp.send, 0.0), SafeNum(inp.provider, 0.0), SafeNum(inp.third, 0.0), SafeNum(inp.taxes, 0.0));
  assert r.Inside? ==> r.o.exchange_rate_disclosed == RateOf(SafeNum(inp.rate, 1.0));
  assert r.Inside? ==> r.o.amount_received_dest == Round2(TransferOf(SafeNum(inp.send, 0.0), SafeNum(inp.provider, 0.0), SafeNum(inp.third, 0.0), SafeNum(inp.taxes, 0.0)) * RateOf(SafeNum(inp.rate, 1.0)));
  assert r.Inside? ==> r.o.destination_currency == RawString(inp.currency, "MXN");
  assert r.Inside? ==> r.o.destination_country == RawString(inp.country, "MX");
  assert r.Inside? ==> r.o.fees.provider_fee == Round2(SafeNum(inp.provider, 0.0));
  assert r.Inside? ==> r.o.fees.third_party_fees == Round2(SafeNum(inp.third, 0.0));
  assert r.Inside? ==> r.o.fees.taxes == Round2(SafeNum(inp.taxes, 0.0));
  assert r.Inside? ==> r.o.fees.total_fees_usd == Round2(SafeNum(inp.provider, 0.0) + SafeNum(inp.third, 0.0) + SafeNum(inp.taxes, 0.0));
  assert r.Inside? ==> r.o.total_to_sender_usd == Round2(SafeNum(inp.send, 0.0));
  assert r.Inside? ==> r.o.disclosure_type == (if StrictTrue(inp.estimate) then ESTIMATED_D else EXACT_D);
  assert r.Inside? ==> r.o.estimate_permissible == StrictTrue(inp.estimate);
  assert r.Inside? ==> r.o.required_fields_complete == (SafeNum(inp.send, 0.0) > 0.0 && SafeNum(inp.rate, 1.0) > 0.0 && |RawString(inp.currency, "MXN")| > 0 && |RawString(inp.country, "MX")| > 0);
  assert r.Inside? ==> r.o.accounting_identity_delta == 0.0;
  assert r.Inside? ==> r.o.accounting_identity_ok == (r.o.accounting_identity_delta < 0.01);
  assert r.Inside? ==> r.o.table_version == TABLE_VERSION;
  assert r.Inside? ==> r.o.table_source == TABLE_SOURCE;
  assert r.Inside? ==> r.o.regulatory_basis == REGULATORY_BASIS;
  assert r.Inside? ==> r.o.pii_note == PII_NOTE;
  assert r.Inside? ==> r.o.anchor_surface == ANCHOR_SURFACE;
}

method SamplePins()
{
  var a := TwinCompute(Input(Finite(500.0), Finite(18.5), Finite(10.0), Finite(5.0), Finite(2.0), JStr("MXN"), JStr("MX"), JBool(false)));
  assert a.o.transfer_amount_usd == 483.0;
  assert a.o.amount_received_dest == 8935.5;
  assert a.o.required_fields_complete && a.o.disclosure_type == EXACT_D && a.o.accounting_identity_ok;
  var b := TwinCompute(Input(Finite(17.0), Finite(20.0), Finite(10.0), Finite(5.0), Finite(2.0), JStr("EUR"), JStr("US"), JBool(true)));
  assert b.o.transfer_amount_usd == 0.0 && b.o.disclosure_type == ESTIMATED_D;
}

method DefaultPins()
{
  var d := TwinCompute(Input(NotNum, NotNum, NotNum, NotNum, NotNum, JMissing, JMissing, JMissing));
  assert d.o.exchange_rate_disclosed == 1.0 && d.o.destination_currency == "MXN" && d.o.destination_country == "MX";
  assert !d.o.required_fields_complete;
  var e := TwinCompute(Input(PlusInf, NotNum, NotNum, NotNum, NotNum, JMissing, JMissing, JMissing));
  assert e.Outside?;
}
