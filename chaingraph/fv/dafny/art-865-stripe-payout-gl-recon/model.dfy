// Exact-integer model of compute() for the payout and ledger tie-out tool.
// Integer minor units only. Inputs arrive as a tagged JSON tree (J); the model does
// all validation, refusal ordering, bucketing, variance arithmetic, status choice,
// totals and warning selection. The driver only converts types and shapes the result.

datatype Opt<T> = None | Some(v: T)

datatype J =
  JMissing | JNull | JBool(b: bool) | JNum(r: real) | JNaN | JPosInf | JNegInf
  | JStr(s: seq<char>) | JArr(a: seq<J>) | JObj(o: seq<(seq<char>, J)>) | JOther

// ---------------- fixed texts and lists ----------------

const FENCE: seq<char> := "An internal tie-out aid: a deterministic recalculation that flags variances between a caller-supplied balance-transaction export, the caller's bank deposits and the caller's GL clearing entries. Every amount is the caller's declaration. It is not tax-notice, penalty-abatement or audit evidence, not an accounting opinion and not advice. It never contacts the processor, holds no keys and moves no money."

const NOT_PROVEN: seq<seq<char>> := [
  "The export is caller-supplied; its completeness and authenticity are not proven.",
  "Bank deposit totals and GL clearing totals are caller-declared; they are compared, never fetched or checked against a bank or ledger.",
  "Rows without an automatic payout id (manual or instant payouts) are not handled.",
  "Currency conversion is not handled: one currency per run.",
  "Connect transfer rows are summed into the batch net like any other row; platform and connected-account splits are not modelled, so exclude Connect transfers from the export if they do not belong to the payout.",
  "The reconciliation rules are design choices of this node; the processor publishes a data schema, not a reconciliation algorithm.",
  "GL account mapping and journal entries are not produced."
]

const MAX_ROWS: int := 5000
const MAX_PAYOUTS: int := 500
const MAX_SAFE: int := 9007199254740991
const MAX_SAFE_REAL: real := 9007199254740991.0

const FORBIDDEN: seq<seq<char>> := ["__proto__", "constructor", "prototype"]
const TOP_KEYS: seq<seq<char>> := ["currency", "run_label", "transactions", "payouts"]
const ROW_KEYS: seq<seq<char>> := ["balance_transaction_id", "automatic_payout_id", "reporting_category", "type", "amount", "fee", "net", "currency", "available_on"]
const PAYOUT_KEYS: seq<seq<char>> := ["payout_id", "payout_amount", "bank_deposit_total", "gl_clearing_total", "payout_status"]
const STATUSES: seq<seq<char>> := ["paid", "pending", "in_transit", "failed", "canceled"]
const PII_WORDS: seq<seq<char>> := ["name", "email", "address", "phone", "card_", "customer", "shipping", "description", "statement_descriptor", "metadata"]
const SCOPE_WORDS: seq<seq<char>> := ["key", "secret", "token", "password", "create_payout", "create_transfer", "send_payout", "move_funds"]

const CAT_CHARGES: seq<seq<char>> := ["charge", "charge_failure", "partial_capture_reversal"]
const CAT_REFUNDS: seq<seq<char>> := ["refund", "refund_failure"]
const CAT_DISPUTES: seq<seq<char>> := ["dispute", "dispute_reversal"]
const CAT_RESERVES: seq<seq<char>> := ["risk_reserved_funds", "payment_network_reserve_hold", "payment_network_reserve_release", "payout_minimum_balance_hold", "payout_minimum_balance_release", "connect_reserved_funds"]
const CAT_FEE_ROWS: seq<seq<char>> := ["fee", "tax"]
const CAT_OTHER: seq<seq<char>> := ["anticipation_repayment", "climate_order_purchase", "climate_order_refund", "contribution", "currency_conversion", "other_adjustment", "payout", "payout_reversal", "revenue_share", "reward", "stripe_balance_payment_debit", "stripe_balance_payment_debit_reversal", "tax_fund", "tax_withholding", "topup", "topup_reversal", "unreconciled_customer_funds", "issuing_authorization_hold", "issuing_authorization_release", "issuing_disbursement", "issuing_dispute", "issuing_dispute_fraud_liability_debit", "issuing_dispute_provisional_credit", "issuing_dispute_provisional_credit_reversal", "issuing_transaction", "advance", "advance_funding", "connect_collection_transfer", "platform_earning", "platform_earning_refund", "transfer", "transfer_reversal", "fee_credit_funding"]

const WARN_ORDER: seq<seq<char>> := ["SPGR_ROW_NET_BREAK", "SPGR_BATCH_NET_BREAK", "SPGR_PAYOUT_ROW_BREAK", "SPGR_BANK_BREAK", "SPGR_GL_BREAK", "SPGR_ORPHAN_ROWS", "SPGR_UNKNOWN_CATEGORY"]

// ---------------- small sequence helpers ----------------

function InStrs(xs: seq<seq<char>>, s: seq<char>): bool
  decreases |xs|
{ |xs| > 0 && (xs[0] == s || InStrs(xs[1..], s)) }

function AnyPayoutStatusFrom(ps: seq<PayoutOut>, s: seq<char>, i: int): bool
  requires 0 <= i <= |ps|
  decreases |ps| - i
{ if i == |ps| then false else if ps[i].status == s then true else AnyPayoutStatusFrom(ps, s, i + 1) }

function AnyPayoutStatus(ps: seq<PayoutOut>, s: seq<char>): bool { AnyPayoutStatusFrom(ps, s, 0) }

function DigitChar(d: int): char
  requires 0 <= d <= 9
{ (48 + d) as char }

function IntToStr(n: int): seq<char>
  requires n >= 0
  decreases n
{ if n < 10 then [DigitChar(n)] else IntToStr(n / 10) + [DigitChar(n % 10)] }

function HasSub(hay: seq<char>, needle: seq<char>): bool
  decreases |hay|
{ |hay| >= |needle| && (hay[..|needle|] == needle || (|hay| > 0 && HasSub(hay[1..], needle))) }

function HasAnyWord(k: seq<char>, ws: seq<seq<char>>): bool
  decreases |ws|
{ |ws| > 0 && (HasSub(k, ws[0]) || HasAnyWord(k, ws[1..])) }

function FieldsOf(j: J): seq<(seq<char>, J)> { if j.JObj? then j.o else [] }

function GetField(o: seq<(seq<char>, J)>, k: seq<char>): J
  decreases |o|
{ if |o| == 0 then JMissing else if o[0].0 == k then o[0].1 else GetField(o[1..], k) }

function Mem(j: J, k: seq<char>): J { GetField(FieldsOf(j), k) }

function InputRows(pp: J): int {
  var t := Mem(pp, "transactions");
  if t.JArr? then |t.a| else 0
}

// ---------------- character classes ----------------

function IsDigitC(c: char): bool { 48 <= c as int <= 57 }
function IsUpC(c: char): bool { 65 <= c as int <= 90 }
function IsLowC(c: char): bool { 97 <= c as int <= 122 }
function IsIdChar(c: char): bool { IsUpC(c) || IsLowC(c) || IsDigitC(c) || c == '_' }
function GoodId(s: seq<char>): bool { 1 <= |s| <= 64 && (forall i :: 0 <= i < |s| ==> IsIdChar(s[i])) }
function IsCodeChar(c: char): bool { IsLowC(c) || c == '_' }
function GoodCode(s: seq<char>): bool { 1 <= |s| <= 64 && (forall i :: 0 <= i < |s| ==> IsCodeChar(s[i])) }
function IsLabelChar(c: char): bool { IsUpC(c) || IsLowC(c) || IsDigitC(c) || c == '_' || c == '.' || c == '-' }
function GoodLabel(s: seq<char>): bool { 1 <= |s| <= 64 && (forall i :: 0 <= i < |s| ==> IsLabelChar(s[i])) }
function GoodCurrency(s: seq<char>): bool { |s| == 3 && (forall i :: 0 <= i < 3 ==> IsLowC(s[i])) }

function TwoDig(s: seq<char>, i: int): int
  requires 0 <= i && i + 1 < |s|
{ ((s[i] as int) - 48) * 10 + ((s[i + 1] as int) - 48) }

function FourDig(s: seq<char>, i: int): int
  requires 0 <= i && i + 3 < |s|
{ (((s[i] as int) - 48) * 1000 + ((s[i + 1] as int) - 48) * 100) + (((s[i + 2] as int) - 48) * 10 + ((s[i + 3] as int) - 48)) }

function FormatDate(s: seq<char>): bool {
  if |s| != 10 then false else (s[4] == '-' && s[7] == '-' && IsDigitC(s[0]) && IsDigitC(s[1]) && IsDigitC(s[2]) && IsDigitC(s[3]) && IsDigitC(s[5]) && IsDigitC(s[6]) && IsDigitC(s[8]) && IsDigitC(s[9]))
}

function DaysInMonth(y: int, m: int): int {
  if m == 2 then (if y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) then 29 else 28)
  else if (m == 4 || m == 6 || m == 9 || m == 11) then 30
  else 31
}

function DateOk(s: seq<char>): bool {
  if |s| != 10 then false else (
    var y := FourDig(s, 0);
    var mo := TwoDig(s, 5);
    var d := TwoDig(s, 8);
    y >= 1 && 1 <= mo <= 12 && 1 <= d <= DaysInMonth(y, mo)
  )
}

function GoodDateString(s: seq<char>): bool { FormatDate(s) && DateOk(s) }

// ---------------- field readers ----------------

// (bad, code, detail)
function ScanKeys(o: seq<(seq<char>, J)>, path: seq<char>, allowed: seq<seq<char>>, top: bool): (bool, seq<char>, seq<char>)
  decreases |o|
{
  if |o| == 0 then (false, "", "")
  else if InStrs(FORBIDDEN, o[0].0) then (true, "KEY_FORBIDDEN", path + ": reserved key name")
  else if InStrs(allowed, o[0].0) then ScanKeys(o[1..], path, allowed, top)
  else if top && HasAnyWord(o[0].0, SCOPE_WORDS) then (true, "SCOPE_REQUEST", path + "." + o[0].0 + ": keys, credentials and money movement are out of scope")
  else if HasAnyWord(o[0].0, PII_WORDS) then (true, "PII_FIELD", path + "." + o[0].0 + ": personal or descriptive fields are refused; ids and amounts only")
  else (true, "UNKNOWN_FIELD", path + "." + o[0].0 + ": not an accepted field")
}

function IdCheck(v: J, path: seq<char>): (bool, seq<char>, seq<char>) {
  if !v.JStr? || !GoodId(v.s) then (true, "INPUT_TYPE", path + ": id of 1-64 letters, digits or underscores required")
  else if InStrs(FORBIDDEN, v.s) then (true, "KEY_FORBIDDEN", path + ": reserved name")
  else (false, "", "")
}

function IsMathInt(r: real): bool { r.Floor as real == r }
function InSafeR(r: real): bool { -MAX_SAFE_REAL <= r <= MAX_SAFE_REAL }
function InSafeI(n: int): bool { -MAX_SAFE <= n <= MAX_SAFE }

datatype IR = IRBad(code: seq<char>, detail: seq<char>) | IROk(v: int)

function IntCheck(v: J, path: seq<char>, hasLo: bool): IR {
  if !v.JNum? || !IsMathInt(v.r) then IRBad("INPUT_TYPE", path + ": integer minor units required")
  else if !InSafeR(v.r) then IRBad("UNSAFE_INTEGER", path + ": beyond 2^53-1")
  else if hasLo && v.r.Floor < 0 then IRBad("INPUT_TYPE", path + ": must be >= 0")
  else IROk(v.r.Floor)
}

datatype OIR = OIRBad(code: seq<char>, detail: seq<char>) | OIROk(o: Opt<int>)

function OptIntField(v: J, path: seq<char>): OIR {
  if v.JMissing? then OIROk(None)
  else
    var r := IntCheck(v, path, true);
    if r.IRBad? then OIRBad(r.code, r.detail) else OIROk(Some(r.v))
}

// (bad, code, detail)
function DateCheck(v: J, path: seq<char>): (bool, seq<char>, seq<char>) {
  if !v.JStr? then (true, "INPUT_TYPE", path + ": string required")
  else if !FormatDate(v.s) then (true, "DATE_INVALID", path + ": not YYYY-MM-DD")
  else if !DateOk(v.s) then (true, "DATE_INVALID", path + ": impossible calendar date")
  else (false, "", "")
}

// ---------------- input structures and validation ----------------

datatype PayoutDecl = PayoutDecl(payout_id: seq<char>, payout_amount: int, bank: Opt<int>, gl: Opt<int>, pstatus: Opt<seq<char>>)
datatype Txn = Txn(id: seq<char>, pid: seq<char>, cat: seq<char>, amount: int, fee: int, net: int)

datatype St = St(
  bad: bool,
  code: seq<char>,
  detail: seq<char>,
  currency: seq<char>,
  hasLabel: bool,
  run_label: seq<char>,
  payouts: seq<PayoutDecl>,
  txns: seq<Txn>)

function GoodSt(): St { St(false, "", "", "", false, "", [], []) }
function Fail(st: St, code: seq<char>, detail: seq<char>): St { St(true, code, detail, st.currency, st.hasLabel, st.run_label, st.payouts, st.txns) }

datatype PDR = PDBad(code: seq<char>, detail: seq<char>) | PDOk(d: PayoutDecl)

function CheckPayout(p: J, at: seq<char>, seen: seq<seq<char>>): PDR {
  if !p.JObj? then PDBad("INPUT_TYPE", at + ": object required")
  else
    var sk := ScanKeys(p.o, at, PAYOUT_KEYS, false);
    if sk.0 then PDBad(sk.1, sk.2)
    else
      var idJ := Mem(p, "payout_id");
      if idJ.JMissing? then PDBad("INPUT_MISSING", at + ".payout_id")
      else
        var ic := IdCheck(idJ, at + ".payout_id");
        if ic.0 then PDBad(ic.1, ic.2)
        else if InStrs(seen, idJ.s) then PDBad("DUPLICATE_PAYOUT_ID", at + ".payout_id: repeated")
        else
          var amtJ := Mem(p, "payout_amount");
          if amtJ.JMissing? then PDBad("INPUT_MISSING", at + ".payout_amount")
          else
            var amt := IntCheck(amtJ, at + ".payout_amount", true);
            if amt.IRBad? then PDBad(amt.code, amt.detail)
            else
              var bankR := OptIntField(Mem(p, "bank_deposit_total"), at + ".bank_deposit_total");
              if bankR.OIRBad? then PDBad(bankR.code, bankR.detail)
              else
                var glR := OptIntField(Mem(p, "gl_clearing_total"), at + ".gl_clearing_total");
                if glR.OIRBad? then PDBad(glR.code, glR.detail)
                else
                  var psJ := Mem(p, "payout_status");
                  var psOpt: Opt<seq<char>> := if psJ.JStr? then (if InStrs(STATUSES, psJ.s) then Some(psJ.s) else None) else None;
                  if !psJ.JMissing? && psOpt.None? then PDBad("INPUT_TYPE", at + ".payout_status: one of paid, pending, in_transit, failed, canceled required")
                  else PDOk(PayoutDecl(idJ.s, amt.v, bankR.o, glR.o, psOpt))
}

function ParsePayouts(items: seq<J>, i: int, seen: seq<seq<char>>, acc: seq<PayoutDecl>, st: St): St
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i == |items| then st.(payouts := acc)
  else
    var at := "payouts[" + IntToStr(i) + "]";
    var r := CheckPayout(items[i], at, seen);
    if r.PDBad? then Fail(st, r.code, r.detail)
    else ParsePayouts(items, i + 1, seen + [r.d.payout_id], acc + [r.d], st)
}

datatype TDR = TDBad(code: seq<char>, detail: seq<char>) | TDOk(t: Txn)

function CheckTxn(t: J, at: seq<char>, currency: seq<char>, seen: seq<seq<char>>): TDR {
  if !t.JObj? then TDBad("INPUT_TYPE", at + ": object required")
  else
    var sk := ScanKeys(t.o, at, ROW_KEYS, false);
    if sk.0 then TDBad(sk.1, sk.2)
    else
      var idJ := Mem(t, "balance_transaction_id");
      if idJ.JMissing? then TDBad("INPUT_MISSING", at + ".balance_transaction_id")
      else
        var ic := IdCheck(idJ, at + ".balance_transaction_id");
        if ic.0 then TDBad(ic.1, ic.2)
        else if InStrs(seen, idJ.s) then TDBad("DUPLICATE_TRANSACTION_ID", at + ".balance_transaction_id: repeated")
        else
          var pidJ := Mem(t, "automatic_payout_id");
          if pidJ.JMissing? then TDBad("INPUT_MISSING", at + ".automatic_payout_id")
          else
            var pc := IdCheck(pidJ, at + ".automatic_payout_id");
            if pc.0 then TDBad(pc.1, pc.2)
            else
              var rcJ := Mem(t, "reporting_category");
              if rcJ.JMissing? then TDBad("INPUT_MISSING", at + ".reporting_category")
              else if !rcJ.JStr? || !GoodCode(rcJ.s) then TDBad("INPUT_TYPE", at + ".reporting_category: lowercase code required")
              else
                var tyJ := Mem(t, "type");
                var tyOk := tyJ.JMissing? || (tyJ.JStr? && GoodCode(tyJ.s));
                if !tyOk then TDBad("INPUT_TYPE", at + ".type: lowercase code required")
                else
                  var amtJ := Mem(t, "amount");
                  if amtJ.JMissing? then TDBad("INPUT_MISSING", at + ".amount")
                  else
                    var amt := IntCheck(amtJ, at + ".amount", false);
                    if amt.IRBad? then TDBad(amt.code, amt.detail)
                    else
                      var feeJ := Mem(t, "fee");
                      if feeJ.JMissing? then TDBad("INPUT_MISSING", at + ".fee")
                      else
                        var fee := IntCheck(feeJ, at + ".fee", false);
                        if fee.IRBad? then TDBad(fee.code, fee.detail)
                        else
                          var netJ := Mem(t, "net");
                          if netJ.JMissing? then TDBad("INPUT_MISSING", at + ".net")
                          else
                            var net := IntCheck(netJ, at + ".net", false);
                            if net.IRBad? then TDBad(net.code, net.detail)
                            else
                              var curJ := Mem(t, "currency");
                              if curJ.JMissing? then
                                var avJ := Mem(t, "available_on");
                                var dk := DateCheck(avJ, at + ".available_on");
                                if !avJ.JMissing? && dk.0 then TDBad(dk.1, dk.2)
                                else TDOk(Txn(idJ.s, pidJ.s, rcJ.s, amt.v, fee.v, net.v))
                              else if !curJ.JStr? then TDBad("INPUT_TYPE", at + ".currency: string required")
                              else if curJ.s != currency then TDBad("CURRENCY_MIX", at + ".currency differs from the run currency")
                              else
                                var avJ := Mem(t, "available_on");
                                var dk := DateCheck(avJ, at + ".available_on");
                                if !avJ.JMissing? && dk.0 then TDBad(dk.1, dk.2)
                                else TDOk(Txn(idJ.s, pidJ.s, rcJ.s, amt.v, fee.v, net.v))
}

function ParseTxns(items: seq<J>, i: int, seen: seq<seq<char>>, acc: seq<Txn>, st: St): St
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i == |items| then st.(txns := acc)
  else
    var at := "transactions[" + IntToStr(i) + "]";
    var r := CheckTxn(items[i], at, st.currency, seen);
    if r.TDBad? then Fail(st, r.code, r.detail)
    else ParseTxns(items, i + 1, seen + [r.t.id], acc + [r.t], st)
}

function Parse(pp: J): St {
  if !pp.JObj? then Fail(GoodSt(), "INPUT_TYPE", "policy_parameters: object required")
  else
    var sk := ScanKeys(pp.o, "policy_parameters", TOP_KEYS, true);
    if sk.0 then Fail(GoodSt(), sk.1, sk.2)
    else
      var curJ := Mem(pp, "currency");
      if curJ.JMissing? then Fail(GoodSt(), "INPUT_MISSING", "currency")
      else if !curJ.JStr? || !GoodCurrency(curJ.s) then Fail(GoodSt(), "INPUT_TYPE", "currency: three lowercase letters required")
      else
        var rlJ := Mem(pp, "run_label");
        var rlOk := rlJ.JMissing? || (rlJ.JStr? && GoodLabel(rlJ.s));
        if !rlOk then Fail(GoodSt(), "INPUT_TYPE", "run_label: 1-64 of letters, digits, underscore, dot or hyphen")
        else
          var tJ := Mem(pp, "transactions");
          if tJ.JMissing? then Fail(GoodSt(), "INPUT_MISSING", "transactions")
          else if !tJ.JArr? then Fail(GoodSt(), "INPUT_TYPE", "transactions: array required")
          else if |tJ.a| < 1 || |tJ.a| > MAX_ROWS then Fail(GoodSt(), "ROW_COUNT", "transactions: 1 to 5000 rows required")
          else
            var pJ := Mem(pp, "payouts");
            if pJ.JMissing? then Fail(GoodSt(), "INPUT_MISSING", "payouts")
            else if !pJ.JArr? then Fail(GoodSt(), "INPUT_TYPE", "payouts: array required")
            else if |pJ.a| < 1 || |pJ.a| > MAX_PAYOUTS then Fail(GoodSt(), "PAYOUT_COUNT", "payouts: 1 to 500 declared payouts required")
            else
              var st0 := St(false, "", "", curJ.s, !rlJ.JMissing?, if rlJ.JStr? then rlJ.s else "", [], []);
              var st1 := ParsePayouts(pJ.a, 0, [], [], st0);
              if st1.bad then st1 else ParseTxns(tJ.a, 0, [], [], st1)
}

lemma ParseTxnsLen(items: seq<J>, i: int, seen: seq<seq<char>>, acc: seq<Txn>, st: St)
  requires 0 <= i <= |items|
  requires |acc| == i
  requires !st.bad
  ensures !ParseTxns(items, i, seen, acc, st).bad ==> |ParseTxns(items, i, seen, acc, st).txns| == |items|
  decreases |items| - i
{
  if i < |items| {
    var at := "transactions[" + IntToStr(i) + "]";
    var r := CheckTxn(items[i], at, st.currency, seen);
    if r.TDBad? {
      assert ParseTxns(items, i, seen, acc, st).bad;
    } else {
      ParseTxnsLen(items, i + 1, seen + [r.t.id], acc + [r.t], st);
    }
  }
}

lemma ParseRowsLemma(pp: J)
  ensures !Parse(pp).bad ==> |Parse(pp).txns| == InputRows(pp)
{
  if pp.JObj? {
    var sk := ScanKeys(pp.o, "policy_parameters", TOP_KEYS, true);
    if !sk.0 {
      var curJ := Mem(pp, "currency");
      var rlJ := Mem(pp, "run_label");
      var tJ := Mem(pp, "transactions");
      var pJ := Mem(pp, "payouts");
      if curJ.JStr? && GoodCurrency(curJ.s) && (rlJ.JMissing? || (rlJ.JStr? && GoodLabel(rlJ.s))) && tJ.JArr? && 1 <= |tJ.a| <= MAX_ROWS && pJ.JArr? && 1 <= |pJ.a| <= MAX_PAYOUTS {
        var st0 := St(false, "", "", curJ.s, !rlJ.JMissing?, if rlJ.JStr? then rlJ.s else "", [], []);
        var st1 := ParsePayouts(pJ.a, 0, [], [], st0);
        if !st1.bad {
          ParseTxnsLen(tJ.a, 0, [], [], st1);
        }
      }
    }
  }
}

// ---------------- output structures ----------------

datatype Variance = VarRow(identity: seq<char>, balance_transaction_id: seq<char>, delta: int) | VarPlain(identity: seq<char>, delta: int)
datatype Breakdown = Breakdown(charges: int, refunds: int, disputes: int, reserves: int, fee_rows: int, other: int, unknown: int, fees_total: int)
datatype Identities = Identities(row_net: seq<char>, batch_net: seq<char>, payout_row: seq<char>, bank_deposit: seq<char>, gl_clearing: seq<char>)
datatype PayoutOut = PayoutOut(payout_id: seq<char>, status: seq<char>, row_count: int, batch_net: int, payout_amount: int, bank_deposit_total: Opt<int>, gl_clearing_total: Opt<int>, payout_row_net: Opt<int>, breakdown: Breakdown, identities: Identities, variances: seq<Variance>, indeterminate_reasons: seq<seq<char>>, payout_status: Opt<seq<char>>)
datatype Totals = Totals(payout_count: int, row_count: int, payout_amount: int, batch_net: int, bank_deposit_total_declared: int, gl_clearing_total_declared: int)
datatype RefusalInfo = RefusalInfo(code: seq<char>, detail: seq<char>)
datatype Out = Out(refused: bool, status: seq<char>, currency: Opt<seq<char>>, run_label: Opt<seq<char>>, payouts: Opt<seq<PayoutOut>>, orphans: Opt<seq<seq<char>>>, totals: Opt<Totals>, refusal: Opt<RefusalInfo>, errors: seq<seq<char>>, warnings: seq<seq<char>>, not_proven: seq<seq<char>>, fence: seq<char>)

function RefuseOut(code: seq<char>, detail: seq<char>): Out {
  Out(true, "REFUSED", None, None, None, None, None, Some(RefusalInfo(code, detail)), [code], [], NOT_PROVEN, FENCE)
}

// ---------------- per payout computation ----------------

function BucketOf(c: seq<char>): seq<char> {
  if InStrs(CAT_CHARGES, c) then "charges"
  else if InStrs(CAT_REFUNDS, c) then "refunds"
  else if InStrs(CAT_DISPUTES, c) then "disputes"
  else if InStrs(CAT_RESERVES, c) then "reserves"
  else if InStrs(CAT_FEE_ROWS, c) then "fee_rows"
  else if InStrs(CAT_OTHER, c) then "other"
  else "unknown"
}

datatype RowAcc = RowAcc(
  rowNetBroken: bool,
  rowVars: seq<Variance>,
  payoutRowNet: int,
  payoutRows: int,
  reversed: bool,
  batchRows: int,
  unknownSeen: bool,
  bCharges: int,
  bRefunds: int,
  bDisputes: int,
  bReserves: int,
  bFeeRows: int,
  bOther: int,
  bUnknown: int,
  batchNet: int,
  feeTot: int)

function EmptyAcc(): RowAcc { RowAcc(false, [], 0, 0, false, 0, false, 0, 0, 0, 0, 0, 0, 0, 0, 0) }

datatype AR = ARBad(code: seq<char>, detail: seq<char>) | AROk(a: RowAcc)

function FoldRows(rows: seq<Txn>, j: int, a: RowAcc, at: seq<char>): AR
  requires 0 <= j <= |rows|
  decreases |rows| - j
{
  if j == |rows| then AROk(a)
  else
    var r := rows[j];
    var want := r.amount - r.fee;
    var d := r.net - want;
    if r.net != want && !InSafeI(d) then ARBad("UNSAFE_INTEGER", at + ".ROW_NET: beyond 2^53-1")
    else
      var a1 := if r.net != want then a.(rowNetBroken := true, rowVars := a.rowVars + [VarRow("ROW_NET", r.id, d)]) else a;
      if r.cat == "payout" then
        FoldRows(rows, j + 1, a1.(payoutRowNet := a1.payoutRowNet + r.net, payoutRows := a1.payoutRows + 1), at)
      else
        var b := BucketOf(r.cat);
        var a2 := a1.(reversed := a1.reversed || r.cat == "payout_reversal", batchRows := a1.batchRows + 1, unknownSeen := a1.unknownSeen || b == "unknown", batchNet := a1.batchNet + r.net, feeTot := a1.feeTot + r.fee);
        var a3 := a2.(
          bCharges := a2.bCharges + (if b == "charges" then r.amount else 0),
          bRefunds := a2.bRefunds + (if b == "refunds" then r.amount else 0),
          bDisputes := a2.bDisputes + (if b == "disputes" then r.amount else 0),
          bReserves := a2.bReserves + (if b == "reserves" then r.amount else 0),
          bFeeRows := a2.bFeeRows + (if b == "fee_rows" then r.amount else 0),
          bOther := a2.bOther + (if b == "other" then r.amount else 0),
          bUnknown := a2.bUnknown + (if b == "unknown" then r.amount else 0));
        FoldRows(rows, j + 1, a3, at)
}

datatype PRes = PBad(code: seq<char>, detail: seq<char>) | POk(p: PayoutOut, flags: seq<seq<char>>)

datatype PBW = PBW(a: RowAcc, ident: Identities, vars: seq<Variance>, reasons: seq<seq<char>>)
datatype PBWRes = PBWBad(code: seq<char>, detail: seq<char>) | PBWOk(w: PBW)

function StepBatch(w: PBW, pa: int, at: seq<char>): PBWRes {
  if w.a.batchRows == 0 then PBWOk(w.(reasons := w.reasons + ["NO_ROWS_FOR_PAYOUT"]))
  else if w.a.batchNet == pa then PBWOk(w.(ident := w.ident.(batch_net := "HOLDS")))
  else
    var d := w.a.batchNet - pa;
    if !InSafeI(d) then PBWBad("UNSAFE_INTEGER", at + ".BATCH_NET: beyond 2^53-1")
    else PBWOk(w.(ident := w.ident.(batch_net := "BROKEN"), vars := w.vars + [VarPlain("BATCH_NET", d)]))
}

function StepPayoutRow(w: PBW, pa: int, at: seq<char>): PBWRes {
  if w.a.payoutRows == 0 then PBWOk(w)
  else if -w.a.payoutRowNet == pa then PBWOk(w.(ident := w.ident.(payout_row := "HOLDS")))
  else
    var d := -w.a.payoutRowNet - pa;
    if !InSafeI(d) then PBWBad("UNSAFE_INTEGER", at + ".PAYOUT_ROW: beyond 2^53-1")
    else PBWOk(w.(ident := w.ident.(payout_row := "BROKEN"), vars := w.vars + [VarPlain("PAYOUT_ROW", d)]))
}

function StepBank(w: PBW, bank: Opt<int>, pa: int, at: seq<char>): PBWRes {
  if bank.None? then PBWOk(w.(reasons := w.reasons + ["BANK_TOTAL_NOT_DECLARED"]))
  else if bank.v == pa then PBWOk(w.(ident := w.ident.(bank_deposit := "HOLDS")))
  else
    var d := pa - bank.v;
    if !InSafeI(d) then PBWBad("UNSAFE_INTEGER", at + ".BANK_DEPOSIT: beyond 2^53-1")
    else PBWOk(w.(ident := w.ident.(bank_deposit := "BROKEN"), vars := w.vars + [VarPlain("BANK_DEPOSIT", d)]))
}

function StepGL(w: PBW, gl: Opt<int>, pa: int, at: seq<char>): PBWRes {
  if gl.None? then PBWOk(w.(reasons := w.reasons + ["GL_TOTAL_NOT_DECLARED"]))
  else if gl.v == pa then PBWOk(w.(ident := w.ident.(gl_clearing := "HOLDS")))
  else
    var d := pa - gl.v;
    if !InSafeI(d) then PBWBad("UNSAFE_INTEGER", at + ".GL_CLEARING: beyond 2^53-1")
    else PBWOk(w.(ident := w.ident.(gl_clearing := "BROKEN"), vars := w.vars + [VarPlain("GL_CLEARING", d)]))
}

function BuildPayout(d: PayoutDecl, rows: seq<Txn>): PRes {
  var at := "payouts." + d.payout_id;
  var fr := FoldRows(rows, 0, EmptyAcc(), at);
  if fr.ARBad? then PBad(fr.code, fr.detail)
  else
    var a := fr.a;
    var pa := d.payout_amount;
    var ident0 := Identities(if a.rowNetBroken then "BROKEN" else "HOLDS", "NOT_TESTED", "NOT_TESTED", "NOT_TESTED", "NOT_TESTED");
    var s1 := StepBatch(PBW(a, ident0, a.rowVars, []), pa, at);
    if s1.PBWBad? then PBad(s1.code, s1.detail)
    else
      var s2 := StepPayoutRow(s1.w, pa, at);
      if s2.PBWBad? then PBad(s2.code, s2.detail)
      else
        var s3 := StepBank(s2.w, d.bank, pa, at);
        if s3.PBWBad? then PBad(s3.code, s3.detail)
        else
          var s4 := StepGL(s3.w, d.gl, pa, at);
          if s4.PBWBad? then PBad(s4.code, s4.detail)
          else
            var w := s4.w;
            var reasons := w.reasons
              + (if w.a.unknownSeen then ["UNKNOWN_REPORTING_CATEGORY"] else [])
              + (if w.a.reversed then ["PAYOUT_REVERSED"] else [])
              + (if d.pstatus == Some("failed") then ["PAYOUT_FAILED"] else [])
              + (if d.pstatus == Some("canceled") then ["PAYOUT_CANCELED"] else []);
            if !InSafeI(w.a.bCharges) || !InSafeI(w.a.bRefunds) || !InSafeI(w.a.bDisputes) || !InSafeI(w.a.bReserves) || !InSafeI(w.a.bFeeRows) || !InSafeI(w.a.bOther) || !InSafeI(w.a.bUnknown) then
              PBad("UNSAFE_INTEGER", at + ".breakdown: beyond 2^53-1")
            else if !InSafeI(w.a.feeTot) then PBad("UNSAFE_INTEGER", at + ".fees_total: beyond 2^53-1")
            else if !InSafeI(w.a.batchNet) then PBad("UNSAFE_INTEGER", at + ".batch_net: beyond 2^53-1")
            else if w.a.payoutRows > 0 && !InSafeI(w.a.payoutRowNet) then PBad("UNSAFE_INTEGER", at + ".payout_row_net: beyond 2^53-1")
            else
              var fins := (if w.ident.row_net == "BROKEN" then ["SPGR_ROW_NET_BREAK"] else [])
                + (if w.ident.batch_net == "BROKEN" then ["SPGR_BATCH_NET_BREAK"] else [])
                + (if w.ident.payout_row == "BROKEN" then ["SPGR_PAYOUT_ROW_BREAK"] else [])
                + (if w.ident.bank_deposit == "BROKEN" then ["SPGR_BANK_BREAK"] else [])
                + (if w.ident.gl_clearing == "BROKEN" then ["SPGR_GL_BREAK"] else [])
                + (if w.a.unknownSeen then ["SPGR_UNKNOWN_CATEGORY"] else []);
              var notCompleted := d.pstatus == Some("failed") || d.pstatus == Some("canceled");
              var pstatus := if notCompleted then "INDETERMINATE" else if |w.vars| > 0 then "VARIANCE" else if |reasons| > 0 then "INDETERMINATE" else "RECONCILED";
              var bd := Breakdown(w.a.bCharges, w.a.bRefunds, w.a.bDisputes, w.a.bReserves, w.a.bFeeRows, w.a.bOther, w.a.bUnknown, w.a.feeTot);
              var entry := PayoutOut(d.payout_id, pstatus, w.a.batchRows, w.a.batchNet, pa, d.bank, d.gl, (if w.a.payoutRows > 0 then Some(w.a.payoutRowNet) else None), bd, w.ident, w.vars, reasons, d.pstatus);
              POk(entry, fins)
}

// ---------------- run over all payouts ----------------

function RowsFor(ts: seq<Txn>, pid: seq<char>): seq<Txn>
  decreases |ts|
{ if |ts| == 0 then [] else (if ts[0].pid == pid then [ts[0]] else []) + RowsFor(ts[1..], pid) }

function OrphanIdsFrom(ts: seq<Txn>, ids: seq<seq<char>>, i: int, acc: seq<seq<char>>): seq<seq<char>>
  requires 0 <= i <= |ts|
  decreases |ts| - i
{ if i == |ts| then acc else if InStrs(ids, ts[i].pid) then OrphanIdsFrom(ts, ids, i + 1, acc) else OrphanIdsFrom(ts, ids, i + 1, acc + [ts[i].id]) }

function OrphanIds(ts: seq<Txn>, ps: seq<PayoutDecl>): seq<seq<char>> {
  var ids := seq(|ps|, i requires 0 <= i < |ps| => ps[i].payout_id);
  OrphanIdsFrom(ts, ids, 0, [])
}

function OverallStatus(ps: seq<PayoutOut>, orphans: seq<seq<char>>): seq<char> {
  var allRec := forall j :: 0 <= j < |ps| ==> ps[j].status == "RECONCILED";
  if allRec && |orphans| == 0 then "RECONCILED"
  else if AnyPayoutStatus(ps, "VARIANCE") then "VARIANCE"
  else "INDETERMINATE"
}

function WF(flags: seq<seq<char>>, i: int): seq<seq<char>>
  requires 0 <= i <= |WARN_ORDER|
  decreases |WARN_ORDER| - i
{ if i == |WARN_ORDER| then [] else (if InStrs(flags, WARN_ORDER[i]) then [WARN_ORDER[i]] else []) + WF(flags, i + 1) }

function WarningsFrom(flags: seq<seq<char>>): seq<seq<char>> { WF(flags, 0) }

datatype RunState = RunState(outs: seq<PayoutOut>, flags: seq<seq<char>>, totPay: int, totNet: int, totBank: int, totGl: int)
datatype RR = RBad(code: seq<char>, detail: seq<char>) | ROk(rs: RunState)

function InitRun(): RunState { RunState([], [], 0, 0, 0, 0) }

function RunLoop(st: St, k: int, rs: RunState): RR
  requires 0 <= k <= |st.payouts|
  decreases |st.payouts| - k
{
  if k == |st.payouts| then ROk(rs)
  else
    var d := st.payouts[k];
    var pr := BuildPayout(d, RowsFor(st.txns, d.payout_id));
    if pr.PBad? then RBad(pr.code, pr.detail)
    else
      var rs1 := rs.(
        outs := rs.outs + [pr.p],
        flags := rs.flags + pr.flags,
        totPay := rs.totPay + d.payout_amount,
        totNet := rs.totNet + pr.p.batch_net,
        totBank := rs.totBank + (if d.bank.Some? then d.bank.v else 0),
        totGl := rs.totGl + (if d.gl.Some? then d.gl.v else 0));
      RunLoop(st, k + 1, rs1)
}

function FinishOut(st: St, rs: RunState): Out {
  var orphans := OrphanIds(st.txns, st.payouts);
  var flags := rs.flags + (if |orphans| > 0 then ["SPGR_ORPHAN_ROWS"] else []);
  var status := OverallStatus(rs.outs, orphans);
  var tot := Totals(|rs.outs|, |st.txns|, rs.totPay, rs.totNet, rs.totBank, rs.totGl);
  Out(false, status, Some(st.currency), (if st.hasLabel then Some(st.run_label) else None), Some(rs.outs), Some(orphans), Some(tot), None, [], WarningsFrom(flags), NOT_PROVEN, FENCE)
}

function RunAll(st: St): Out {
  var rr := RunLoop(st, 0, InitRun());
  if rr.RBad? then RefuseOut(rr.code, rr.detail)
  else if !InSafeI(rr.rs.totPay) then RefuseOut("UNSAFE_INTEGER", "totals.payout_amount: beyond 2^53-1")
  else if !InSafeI(rr.rs.totNet) then RefuseOut("UNSAFE_INTEGER", "totals.batch_net: beyond 2^53-1")
  else if !InSafeI(rr.rs.totBank) then RefuseOut("UNSAFE_INTEGER", "totals.bank_deposit_total_declared: beyond 2^53-1")
  else if !InSafeI(rr.rs.totGl) then RefuseOut("UNSAFE_INTEGER", "totals.gl_clearing_total_declared: beyond 2^53-1")
  else FinishOut(st, rr.rs)
}

function OutOf(st: St): Out {
  if st.bad then RefuseOut(st.code, st.detail) else RunAll(st)
}

function {:opaque} RawOut(pp: J): Out { OutOf(Parse(pp)) }

function {:opaque} RefusedOf(pp: J): bool { RawOut(pp).refused }
function {:opaque} StatusOf(pp: J): seq<char> { RawOut(pp).status }
function {:opaque} CurrencyOf(pp: J): Opt<seq<char>> { RawOut(pp).currency }
function {:opaque} RunLabelOf(pp: J): Opt<seq<char>> { RawOut(pp).run_label }
function {:opaque} PayoutsOf(pp: J): Opt<seq<PayoutOut>> { RawOut(pp).payouts }
function {:opaque} OrphansOf(pp: J): Opt<seq<seq<char>>> { RawOut(pp).orphans }
function {:opaque} TotalsOf(pp: J): Opt<Totals> { RawOut(pp).totals }
function {:opaque} RefusalOf(pp: J): Opt<RefusalInfo> { RawOut(pp).refusal }
function {:opaque} ErrorsOf(pp: J): seq<seq<char>> { RawOut(pp).errors }
function {:opaque} WarningsOf(pp: J): seq<seq<char>> { RawOut(pp).warnings }

// ---------------- rules about overall status ----------------

lemma AnyStatusExists(ps: seq<PayoutOut>, s: seq<char>, i: int)
  requires 0 <= i <= |ps|
  ensures AnyPayoutStatusFrom(ps, s, i) <==> (exists j :: i <= j < |ps| && ps[j].status == s)
  decreases |ps| - i
{
  if i < |ps| {
    AnyStatusExists(ps, s, i + 1);
  }
}

lemma AnyStatusExists0(ps: seq<PayoutOut>, s: seq<char>)
  ensures AnyPayoutStatus(ps, s) <==> (exists j :: 0 <= j < |ps| && ps[j].status == s)
{
  AnyStatusExists(ps, s, 0);
}

lemma OverallRules(ps: seq<PayoutOut>, orphans: seq<seq<char>>)
  ensures OverallStatus(ps, orphans) == "RECONCILED" ==> ((forall i :: 0 <= i < |ps| ==> ps[i].status == "RECONCILED") && |orphans| == 0)
  ensures OverallStatus(ps, orphans) == "VARIANCE" ==> (exists i :: 0 <= i < |ps| && ps[i].status == "VARIANCE")
  ensures OverallStatus(ps, orphans) == "INDETERMINATE" ==> ((forall i :: 0 <= i < |ps| ==> ps[i].status != "VARIANCE") && (|orphans| > 0 || (exists i :: 0 <= i < |ps| && ps[i].status != "RECONCILED")))
{
  AnyStatusExists0(ps, "VARIANCE");
}

// ---------------- scored contract ----------------

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused == RefusedOf(pp)
  ensures o.status == StatusOf(pp)
  ensures o.currency == CurrencyOf(pp)
  ensures o.run_label == RunLabelOf(pp)
  ensures o.payouts == PayoutsOf(pp)
  ensures o.orphans == OrphansOf(pp)
  ensures o.totals == TotalsOf(pp)
  ensures o.refusal == RefusalOf(pp)
  ensures o.errors == ErrorsOf(pp)
  ensures o.warnings == WarningsOf(pp)
  ensures o.fence == "An internal tie-out aid: a deterministic recalculation that flags variances between a caller-supplied balance-transaction export, the caller's bank deposits and the caller's GL clearing entries. Every amount is the caller's declaration. It is not tax-notice, penalty-abatement or audit evidence, not an accounting opinion and not advice. It never contacts the processor, holds no keys and moves no money."
  ensures o.not_proven == ["The export is caller-supplied; its completeness and authenticity are not proven.", "Bank deposit totals and GL clearing totals are caller-declared; they are compared, never fetched or checked against a bank or ledger.", "Rows without an automatic payout id (manual or instant payouts) are not handled.", "Currency conversion is not handled: one currency per run.", "Connect transfer rows are summed into the batch net like any other row; platform and connected-account splits are not modelled, so exclude Connect transfers from the export if they do not belong to the payout.", "The reconciliation rules are design choices of this node; the processor publishes a data schema, not a reconciliation algorithm.", "GL account mapping and journal entries are not produced."]
  ensures o.refused ==> (o.status == "REFUSED" && o.currency.None? && o.run_label.None? && o.payouts.None? && o.orphans.None? && o.totals.None?)
  ensures o.refused ==> (o.refusal.Some? && o.errors == [o.refusal.v.code] && o.warnings == [])
  ensures !o.refused ==> (o.refusal.None? && o.errors == [] && (o.currency.Some? && o.payouts.Some? && o.orphans.Some? && o.totals.Some?) && (o.status == "RECONCILED" || o.status == "VARIANCE" || o.status == "INDETERMINATE"))
  ensures !o.refused && o.status == "RECONCILED" ==> (|o.orphans.v| == 0 && (forall i :: 0 <= i < |o.payouts.v| ==> o.payouts.v[i].status == "RECONCILED"))
  ensures !o.refused && o.status == "VARIANCE" ==> (exists i :: 0 <= i < |o.payouts.v| && o.payouts.v[i].status == "VARIANCE")
  ensures !o.refused && o.status == "INDETERMINATE" ==> ((forall i :: 0 <= i < |o.payouts.v| ==> o.payouts.v[i].status != "VARIANCE") && (|o.orphans.v| > 0 || (exists i :: 0 <= i < |o.payouts.v| && o.payouts.v[i].status != "RECONCILED")))
  ensures !o.refused ==> o.totals.v.payout_count == |o.payouts.v|
  ensures !o.refused ==> o.totals.v.row_count == InputRows(pp)
{
  reveal RawOut();
  reveal RefusedOf();
  reveal StatusOf();
  reveal CurrencyOf();
  reveal RunLabelOf();
  reveal PayoutsOf();
  reveal OrphansOf();
  reveal TotalsOf();
  reveal RefusalOf();
  reveal ErrorsOf();
  reveal WarningsOf();
  o := RawOut(pp);
  assert o == OutOf(Parse(pp));
  if !o.refused {
    assert !Parse(pp).bad;
    ParseRowsLemma(pp);
    assert o.totals == Some(Totals(|o.payouts.v|, |Parse(pp).txns|, o.totals.v.payout_amount, o.totals.v.batch_net, o.totals.v.bank_deposit_total_declared, o.totals.v.gl_clearing_total_declared));
    OverallRules(o.payouts.v, o.orphans.v);
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.refused == RefusedOf(pp);
  assert o.status == StatusOf(pp);
  assert o.currency == CurrencyOf(pp);
  assert o.run_label == RunLabelOf(pp);
  assert o.payouts == PayoutsOf(pp);
  assert o.orphans == OrphansOf(pp);
  assert o.totals == TotalsOf(pp);
  assert o.refusal == RefusalOf(pp);
  assert o.errors == ErrorsOf(pp);
  assert o.warnings == WarningsOf(pp);
  assert o.fence == "An internal tie-out aid: a deterministic recalculation that flags variances between a caller-supplied balance-transaction export, the caller's bank deposits and the caller's GL clearing entries. Every amount is the caller's declaration. It is not tax-notice, penalty-abatement or audit evidence, not an accounting opinion and not advice. It never contacts the processor, holds no keys and moves no money.";
  assert o.not_proven == ["The export is caller-supplied; its completeness and authenticity are not proven.", "Bank deposit totals and GL clearing totals are caller-declared; they are compared, never fetched or checked against a bank or ledger.", "Rows without an automatic payout id (manual or instant payouts) are not handled.", "Currency conversion is not handled: one currency per run.", "Connect transfer rows are summed into the batch net like any other row; platform and connected-account splits are not modelled, so exclude Connect transfers from the export if they do not belong to the payout.", "The reconciliation rules are design choices of this node; the processor publishes a data schema, not a reconciliation algorithm.", "GL account mapping and journal entries are not produced."];
  assert o.refused ==> (o.status == "REFUSED" && o.currency.None? && o.run_label.None? && o.payouts.None? && o.orphans.None? && o.totals.None?);
  assert o.refused ==> (o.refusal.Some? && o.errors == [o.refusal.v.code] && o.warnings == []);
  assert !o.refused ==> (o.refusal.None? && o.errors == [] && (o.currency.Some? && o.payouts.Some? && o.orphans.Some? && o.totals.Some?) && (o.status == "RECONCILED" || o.status == "VARIANCE" || o.status == "INDETERMINATE"));
  assert !o.refused && o.status == "RECONCILED" ==> (|o.orphans.v| == 0 && (forall i :: 0 <= i < |o.payouts.v| ==> o.payouts.v[i].status == "RECONCILED"));
  assert !o.refused && o.status == "VARIANCE" ==> (exists i :: 0 <= i < |o.payouts.v| && o.payouts.v[i].status == "VARIANCE");
  assert !o.refused && o.status == "INDETERMINATE" ==> ((forall i :: 0 <= i < |o.payouts.v| ==> o.payouts.v[i].status != "VARIANCE") && (|o.orphans.v| > 0 || (exists i :: 0 <= i < |o.payouts.v| && o.payouts.v[i].status != "RECONCILED")));
  assert !o.refused ==> o.totals.v.payout_count == |o.payouts.v|;
  assert !o.refused ==> o.totals.v.row_count == InputRows(pp);
}

// ---------------- witness lemmas on example inputs ----------------

lemma WitnessRefusalInputType()
  ensures RefusedOf(JObj([("currency", JNull)])) && StatusOf(JObj([("currency", JNull)])) == "REFUSED"
  ensures RefusalOf(JObj([("currency", JNull)])) == Some(RefusalInfo("INPUT_TYPE", "currency: three lowercase letters required"))
  ensures ErrorsOf(JObj([("currency", JNull)])) == ["INPUT_TYPE"] && WarningsOf(JObj([("currency", JNull)])) == []
{
  reveal RawOut();
  reveal RefusedOf();
  reveal StatusOf();
  reveal RefusalOf();
  reveal ErrorsOf();
  reveal WarningsOf();
}

lemma WitnessRefusalMissingTransactions()
  ensures RefusedOf(JObj([("currency", JStr("usd"))])) && StatusOf(JObj([("currency", JStr("usd"))])) == "REFUSED"
  ensures RefusalOf(JObj([("currency", JStr("usd"))])) == Some(RefusalInfo("INPUT_MISSING", "transactions"))
{
  reveal RawOut();
  reveal RefusedOf();
  reveal StatusOf();
  reveal RefusalOf();
  assert InStrs(TOP_KEYS, "currency");
  assert GoodCurrency("usd");
  assert ScanKeys([("currency", JStr("usd"))], "policy_parameters", TOP_KEYS, true) == (false, "", "");
  assert Mem(JObj([("currency", JStr("usd"))]), "currency") == JStr("usd");
  assert Mem(JObj([("currency", JStr("usd"))]), "run_label") == JMissing;
  assert Mem(JObj([("currency", JStr("usd"))]), "transactions") == JMissing;
  assert Parse(JObj([("currency", JStr("usd"))])) == St(true, "INPUT_MISSING", "transactions", "", false, "", [], []);
}

lemma WitnessDateAndBucket()
  ensures GoodDateString("2024-02-29") && !GoodDateString("2023-02-29") && !FormatDate("2024-2-09")
  ensures BucketOf("charge") == "charges"
{
  assert DateOk("2024-02-29");
  assert !DateOk("2023-02-29");
  assert InStrs(CAT_CHARGES, "charge");
}
