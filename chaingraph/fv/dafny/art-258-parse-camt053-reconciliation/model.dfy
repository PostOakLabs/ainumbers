// Model of the camt.053 statement check: each transaction is put in a bucket from its bank
// transaction code, credits and debits are added up, the balance equation is tested and the
// structured remittance share gives the status. Numbers are exact rationals. Text, list or
// object values in amounts and balances, and non-text codes on which the tool stops with an
// error, are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA | JO

datatype Tx = Tx(amount: J, cdi: J, domain: J, family: J, structured: J, endToEnd: J)

datatype Out = Out(balance_equation_passes: bool, opening_balance: real, calculated_closing: real, closing_balance: real,
  variance: real, credit_sum: real, debit_sum: real, total_transactions: int, structured_count: int, unstructured_count: int,
  match_rate_pct: real, bucket_names: seq<seq<char>>, bucket_counts: seq<int>, bucket_amounts: seq<real>,
  reconciliation_status: seq<char>, day_count_convention: seq<char>)

const TableVersion: seq<char> := "ISO20022-BKTXCD-2023-03"
const TableSource: seq<char> := "ISO 20022 ExternalBankTransactionCode1Code registry 2023-03 release; CGI-MP camt.053 Usage Guide v5.0 2023"
const Basis: seq<char> := "ISO 20022 camt.053 BkTxCd Domain/Family/SubFamily classification per ExternalBankTransactionCode1Code registry 2023-03; balance equation OPBD + Σ movements = CLBD per CGI-MP camt.053 Usage Guide v5.0. Use for automated corporate TMS reconciliation. NOT for reconcile_mpp_subscription (MPP settlement) or reconcile_emir_pairing (EMIR trade reports)."
const Pii: seq<char> := "ZERO PII: structural statement fields, amounts, and transaction codes only. No account holder, beneficiary, or personal data enters this kernel."
const Advice: seq<char> := "Not accounting, tax, or legal advice. Reconciliation output requires review by qualified finance staff before use in financial statements."

predicate Coerced(v: J) { v.JS? || v.JA? || v.JO? }

// Number(v), zero when the result is not finite.
function Num(v: J): real
{
  match v
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case _ => 0.0
}

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf(_) => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

predicate CodeDomain(v: J) { Truthy(v) ==> v.JS? }

predicate InDomain(opening: J, closing: J, ts: seq<Tx>)
{
  !Coerced(opening) && !Coerced(closing) &&
  forall i :: 0 <= i < |ts| ==> !Coerced(ts[i].amount) && CodeDomain(ts[i].cdi) && CodeDomain(ts[i].domain) && CodeDomain(ts[i].family)
}

// Upper case as far as it can produce the letters of a code.
function UpperChar(c: char): seq<char>
{
  if 'a' <= c <= 'z' then [(c as int - 32) as char]
  else if c as int == 0x17F then "S"
  else if c as int == 0x131 then "I"
  else if c as int == 0xDF then "SS"
  else if c as int == 0xFB00 then "FF"
  else if c as int == 0xFB01 then "FI"
  else if c as int == 0xFB02 then "FL"
  else if c as int == 0xFB03 then "FFI"
  else if c as int == 0xFB04 then "FFL"
  else if c as int == 0xFB05 || c as int == 0xFB06 then "ST"
  else [c]
}

function Upper(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else UpperChar(s[0]) + Upper(s[1..])
}

function Code(v: J, d: seq<char>): seq<char> { if Truthy(v) && v.JS? then Upper(v.s) else Upper(d) }

function DomainBucket(d: seq<char>): seq<char>
{
  if d == "PMNT" then "PAYMENT" else if d == "LDAS" then "LOAN_DEPOSIT" else if d == "SECU" then "SECURITIES"
  else if d == "FORX" then "FX_TRADE" else if d == "FEES" then "BANK_CHARGES" else if d == "CAMT" then "CASH_MANAGEMENT"
  else if d == "OPCL" then "OPENING_CLOSING" else if d == "NTAV" then "NOT_AVAILABLE" else if d == "ACMT" then "ACCOUNT_MANAGEMENT"
  else if d == "DERV" then "DERIVATIVES" else if d == "XTND" then "EXTENDED" else "UNKNOWN"
}

function FamilyBucket(f: seq<char>): seq<char>
{
  if f == "RCDT" then "CREDIT_RECEIVED" else if f == "ICDT" then "CREDIT_ISSUED" else if f == "IDDT" then "DIRECT_DEBIT_RECEIVED"
  else if f == "ODDT" then "DIRECT_DEBIT_ISSUED" else if f == "MCRD" then "MERCHANT_CARD" else if f == "CCRD" then "CREDIT_CARD"
  else if f == "BOOK" then "BOOK_TRANSFER" else if f == "XBCT" then "CROSS_BORDER_CREDIT" else if f == "CNTR" then "COUNTER_TRANSACTION"
  else if f == "OTHR" then "OTHER_PAYMENT" else ""
}

function BucketOf(t: Tx): seq<char>
{
  var d := Code(t.domain, "NTAV");
  var f := Code(t.family, "");
  if d == "PMNT" && FamilyBucket(f) != "" then FamilyBucket(f) else DomainBucket(d)
}

predicate IsStructured(t: Tx)
{
  t.structured == JB(true) || (Truthy(t.endToEnd) && t.endToEnd != JS("NOTPROVIDED"))
}

function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

// Running total of the amounts with a given indicator, rounded after every entry.
function Moved(ts: seq<Tx>, n: nat, code: seq<char>): real
  requires n <= |ts|
{
  if n == 0 then 0.0 else
    var t := ts[n - 1];
    if Code(t.cdi, "") == code then Round2(Moved(ts, n - 1, code) + Num(t.amount)) else Moved(ts, n - 1, code)
}

function Total(ts: seq<Tx>, n: nat, b: seq<char>): real
  requires n <= |ts|
{
  if n == 0 then 0.0 else
    var t := ts[n - 1];
    if BucketOf(t) == b then Round2(Total(ts, n - 1, b) + Num(t.amount)) else Total(ts, n - 1, b)
}

function Count(ts: seq<Tx>, n: nat, b: seq<char>): int
  requires n <= |ts|
{
  if n == 0 then 0 else Count(ts, n - 1, b) + (if BucketOf(ts[n - 1]) == b then 1 else 0)
}

function Structured(ts: seq<Tx>, n: nat): int
  requires n <= |ts|
{
  if n == 0 then 0 else Structured(ts, n - 1) + (if IsStructured(ts[n - 1]) then 1 else 0)
}

lemma Absent(ts: seq<Tx>, n: nat, b: seq<char>)
  requires n <= |ts|
  requires forall j :: 0 <= j < n ==> BucketOf(ts[j]) != b
  ensures Count(ts, n, b) == 0 && Total(ts, n, b) == 0.0
{
  if n > 0 { Absent(ts, n - 1, b); }
}

method Buckets(ts: seq<Tx>) returns (names: seq<seq<char>>, counts: seq<int>, amounts: seq<real>)
  ensures |counts| == |names| && |amounts| == |names|
  ensures forall a, b :: 0 <= a < b < |names| ==> names[a] != names[b]
  ensures forall j :: 0 <= j < |ts| ==> BucketOf(ts[j]) in names
  ensures forall k :: 0 <= k < |names| ==> counts[k] == Count(ts, |ts|, names[k]) && counts[k] > 0 && amounts[k] == Total(ts, |ts|, names[k])
{
  names := [];
  counts := [];
  amounts := [];
  var i := 0;
  while i < |ts|
    invariant 0 <= i <= |ts|
    invariant |counts| == |names| && |amounts| == |names|
    invariant forall a, b :: 0 <= a < b < |names| ==> names[a] != names[b]
    invariant forall j :: 0 <= j < i ==> BucketOf(ts[j]) in names
    invariant forall k :: 0 <= k < |names| ==> counts[k] == Count(ts, i, names[k]) && counts[k] > 0 && amounts[k] == Total(ts, i, names[k])
  {
    var amount := Num(ts[i].amount);
    var bucket := BucketOf(ts[i]);
    var at := 0;
    while at < |names| && names[at] != bucket
      invariant 0 <= at <= |names|
      invariant forall a :: 0 <= a < at ==> names[a] != bucket
    {
      at := at + 1;
    }
    if at < |names| {
      counts := counts[at := counts[at] + 1];
      amounts := amounts[at := Round2(amounts[at] + amount)];
    } else {
      Absent(ts, i, bucket);
      names := names + [bucket];
      counts := counts + [1];
      amounts := amounts + [Round2(0.0 + amount)];
    }
    i := i + 1;
  }
}

method Sums(ts: seq<Tx>) returns (credit: real, debit: real, structured: int, unstructured: int)
  ensures credit == Moved(ts, |ts|, "CRDT") && debit == Moved(ts, |ts|, "DBIT")
  ensures structured == Structured(ts, |ts|) && unstructured == |ts| - structured
{
  credit := 0.0;
  debit := 0.0;
  structured := 0;
  unstructured := 0;
  var i := 0;
  while i < |ts|
    invariant 0 <= i <= |ts|
    invariant credit == Moved(ts, i, "CRDT") && debit == Moved(ts, i, "DBIT")
    invariant structured == Structured(ts, i) && unstructured == i - structured
  {
    var t := ts[i];
    var cdi := Code(t.cdi, "");
    if cdi == "CRDT" {
      credit := Round2(credit + Num(t.amount));
    } else if cdi == "DBIT" {
      debit := Round2(debit + Num(t.amount));
    }
    if IsStructured(t) {
      structured := structured + 1;
    } else {
      unstructured := unstructured + 1;
    }
    i := i + 1;
  }
}

method TwinCompute(opening: J, closing: J, convention: J, ts: seq<Tx>) returns (o: Out)
  ensures o.opening_balance == Num(opening)
  ensures o.closing_balance == Num(closing)
  ensures o.credit_sum == Moved(ts, |ts|, "CRDT")
  ensures o.debit_sum == Moved(ts, |ts|, "DBIT")
  ensures o.calculated_closing == Round2(o.opening_balance + o.credit_sum - o.debit_sum)
  ensures o.variance == Round2(o.closing_balance - o.calculated_closing)
  ensures o.balance_equation_passes == (-0.005 < o.variance < 0.005)
  ensures o.total_transactions == |ts|
  ensures o.structured_count == Structured(ts, |ts|)
  ensures o.unstructured_count == |ts| - o.structured_count
  ensures o.match_rate_pct == (if |ts| > 0 then Round2(o.structured_count as real / |ts| as real * 100.0) else 100.0)
  ensures o.reconciliation_status == (if !o.balance_equation_passes then "FAILED_BALANCE" else if o.match_rate_pct >= 90.0 then "CLEAN" else if o.match_rate_pct >= 70.0 then "PARTIAL_MATCH" else "LOW_MATCH_RATE")
  ensures o.day_count_convention == (if convention.JS? && (convention.s == "ACT/360" || convention.s == "ACT/365" || convention.s == "30/360") then convention.s else "ACT/360")
  ensures |o.bucket_counts| == |o.bucket_names| && |o.bucket_amounts| == |o.bucket_names|
  ensures forall a, b :: 0 <= a < b < |o.bucket_names| ==> o.bucket_names[a] != o.bucket_names[b]
  ensures forall i :: 0 <= i < |ts| ==> BucketOf(ts[i]) in o.bucket_names
  ensures forall k :: 0 <= k < |o.bucket_names| && k < |o.bucket_counts| ==> o.bucket_counts[k] == Count(ts, |ts|, o.bucket_names[k]) && o.bucket_counts[k] > 0
  ensures forall k :: 0 <= k < |o.bucket_names| && k < |o.bucket_amounts| ==> o.bucket_amounts[k] == Total(ts, |ts|, o.bucket_names[k])
{
  var names, counts, amounts := Buckets(ts);
  var credit, debit, structured, unstructured := Sums(ts);
  var open := Num(opening);
  var close := Num(closing);
  var calcClosing := Round2(open + credit - debit);
  var variance := Round2(close - calcClosing);
  var passes := (if variance < 0.0 then -variance else variance) < 0.005;
  var rate := 100.0;
  if |ts| > 0 {
    rate := Round2(structured as real / |ts| as real * 100.0);
  }
  var status := "LOW_MATCH_RATE";
  if !passes {
    status := "FAILED_BALANCE";
  } else if rate >= 90.0 {
    status := "CLEAN";
  } else if rate >= 70.0 {
    status := "PARTIAL_MATCH";
  }
  var dayCount := "ACT/360";
  if convention.JS? && (convention.s == "ACT/360" || convention.s == "ACT/365" || convention.s == "30/360") {
    dayCount := convention.s;
  }
  o := Out(passes, open, calcClosing, close, variance, credit, debit, |ts|, structured, unstructured, rate, names, counts, amounts, status, dayCount);
}

method TwinComputeFull(opening: J, closing: J, convention: J, ts: seq<Tx>) returns (o: Out)
{
  o := TwinCompute(opening, closing, convention, ts);
}

method AssertSpec(opening: J, closing: J, convention: J, ts: seq<Tx>)
{
  var o := TwinCompute(opening, closing, convention, ts);
  assert o.opening_balance == Num(opening);
  assert o.closing_balance == Num(closing);
  assert o.credit_sum == Moved(ts, |ts|, "CRDT");
  assert o.debit_sum == Moved(ts, |ts|, "DBIT");
  assert o.calculated_closing == Round2(o.opening_balance + o.credit_sum - o.debit_sum);
  assert o.variance == Round2(o.closing_balance - o.calculated_closing);
  assert o.balance_equation_passes == (-0.005 < o.variance < 0.005);
  assert o.total_transactions == |ts|;
  assert o.structured_count == Structured(ts, |ts|);
  assert o.unstructured_count == |ts| - o.structured_count;
  assert o.match_rate_pct == (if |ts| > 0 then Round2(o.structured_count as real / |ts| as real * 100.0) else 100.0);
  assert o.reconciliation_status == (if !o.balance_equation_passes then "FAILED_BALANCE" else if o.match_rate_pct >= 90.0 then "CLEAN" else if o.match_rate_pct >= 70.0 then "PARTIAL_MATCH" else "LOW_MATCH_RATE");
  assert o.day_count_convention == (if convention.JS? && (convention.s == "ACT/360" || convention.s == "ACT/365" || convention.s == "30/360") then convention.s else "ACT/360");
  assert |o.bucket_counts| == |o.bucket_names| && |o.bucket_amounts| == |o.bucket_names|;
  assert forall a, b :: 0 <= a < b < |o.bucket_names| ==> o.bucket_names[a] != o.bucket_names[b];
  assert forall i :: 0 <= i < |ts| ==> BucketOf(ts[i]) in o.bucket_names;
  assert forall k :: 0 <= k < |o.bucket_names| && k < |o.bucket_counts| ==> o.bucket_counts[k] == Count(ts, |ts|, o.bucket_names[k]) && o.bucket_counts[k] > 0;
  assert forall k :: 0 <= k < |o.bucket_names| && k < |o.bucket_amounts| ==> o.bucket_amounts[k] == Total(ts, |ts|, o.bucket_names[k]);
}
