// Dafny model of compute() for art-452-build-ai-training-data-lineage-record.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype Check = Check(check: seq<int>, pass: bool, detail: seq<int>)

// retention_months: null, or a number that may be Infinity.
datatype Ret = RNull | RNum(n: Num)

datatype Out = Out(record_status: J, dataset_id: J, dataset_version: J, source_dataset_ids: J, collection_method: J, governance_notes: J, referenced_receipt: J, sha256_prev_lineage_hash: J, chain_position: J, retention_months: Ret, operator_id: J, checks: seq<Check>, zero_pii_notice: J, scope_note: J, regulatory_basis: J, table_version: J)

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == key then Some(ps[0].1)
  else LookupPairs(ps[1..], key)
}

// (pp || {})[key]: only an object has the fields read here (none of them is a built-in property).
function Get(pp: Opt, key: seq<int>): Opt {
  if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None
}

// ---- JavaScript Number(value) for JSON values, kept exact. ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}

function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }

function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}

function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }

// Unsigned decimal "12.5e-3" etc.; None when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
datatype Opt2 = None2 | Some2(x: real)

function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}

function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }

function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}

// String(value) for a JSON value inside an array (arrays join with ",", null becomes "").
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array.
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}



// The smallest magnitude that Number() rounds to Infinity: 2^1024 - 2^970.
const Overflow: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0

function Rounded(n: Num): Num {
  match n
  case Fin(r) => if r >= Overflow then PInf else if r <= -Overflow then NInf else n
  case other => other
}

// Math.max(6, Math.round(Number(v) || 6))
function Retention(v: Opt): Num {
  var n := if v.None? then NaN else Rounded(ToNumber(v.v));
  var t := if n == NaN || n == Fin(0.0) then Fin(6.0) else n;
  var r := match t case Fin(x) => Fin(((x + 0.5).Floor) as real) case other => other;
  match r
  case Fin(x) => Fin(if x > 6.0 then x else 6.0)
  case PInf => PInf
  case _ => Fin(6.0)
}

// typeof v === 'string' ? v.trim() : ''
function SafeStr(v: Opt): seq<int> {
  if v.Some? && v.v.JStr? then TrimR(TrimL(v.v.s)) else []
}

function Bounded(v: Opt, max: nat): seq<int> {
  var t := SafeStr(v);
  if |t| <= max then t else t[..max] + U("[TRUNCATED]")
}

function BoundedItems(a: seq<J>): seq<J>
  decreases |a|
{
  if |a| == 0 then []
  else
    var b := Bounded(Some(a[0]), 128);
    (if |b| > 0 then [JStr(b)] else []) + BoundedItems(a[1..])
}

function BoundedList(v: Opt): seq<J> {
  if v.Some? && v.v.JArr? then BoundedItems(if |v.v.a| > 32 then v.v.a[..32] else v.v.a) else []
}

// String.prototype.toLowerCase on ASCII letters. Other characters are kept; none of them can lower-case
// into a string that the hex tests accept, so the result fields (shown only when valid) are unaffected.
function Lower(s: seq<int>): seq<int> {
  seq(|s|, i requires 0 <= i < |s| => if 'A' as int <= s[i] <= 'Z' as int then s[i] + 32 else s[i])
}

predicate Hex64(s: seq<int>) {
  |s| == 64 && forall i :: 0 <= i < 64 ==> ('0' as int <= s[i] <= '9' as int) || ('a' as int <= s[i] <= 'f' as int)
}

predicate Digest(s: seq<int>) {
  |s| == 71 && s[..7] == U("sha256:") && Hex64(s[7..])
}

const METHODS: seq<seq<int>> := [U("internal_transaction_records"), U("third_party_licensed"), U("public_dataset"), U("synthetic_generated"), U("human_labeled"), U("model_generated")]

const RECEIPT_MSG: seq<int> := U("referenced_receipt_tool_id, _tool_version, a valid 64-char hex execution_hash, and a valid sha256:-prefixed kernel_digest must ALL be present together or ALL be absent")

function Compute(pp: Opt): Out {
  var dataset_id := Bounded(Get(pp, U("dataset_id")), 128);
  var dataset_version := Bounded(Get(pp, U("dataset_version")), 64);
  var sources := BoundedList(Get(pp, U("source_dataset_ids")));
  var cmethod := SafeStr(Get(pp, U("collection_method")));
  var notes := Bounded(Get(pp, U("governance_notes")), 512);
  var tool_id := Bounded(Get(pp, U("referenced_receipt_tool_id")), 128);
  var tool_version := Bounded(Get(pp, U("referenced_receipt_tool_version")), 64);
  var exec_hash := Lower(SafeStr(Get(pp, U("referenced_receipt_execution_hash"))));
  var kernel_digest := Lower(SafeStr(Get(pp, U("referenced_receipt_kernel_digest"))));
  var prev := Lower(SafeStr(Get(pp, U("sha256_prev_lineage_hash"))));
  var retention := Retention(Get(pp, U("retention_months")));
  var opid := Bounded(Get(pp, U("operator_id")), 128);
  var given := (if |tool_id| > 0 then 1 else 0) + (if |exec_hash| > 0 then 1 else 0) + (if |kernel_digest| > 0 then 1 else 0);
  var all3 := given == 3 && |tool_version| > 0;
  var receiptOk := given == 0 || (all3 && (exec_hash == [] || Hex64(exec_hash)) && (kernel_digest == [] || Digest(kernel_digest)));
  var prevOk := prev == [] || Hex64(prev);
  var methodOk := cmethod in METHODS;
  var checks := [
    Check(U("dataset_id_present"), |dataset_id| > 0, if |dataset_id| > 0 then dataset_id else U("dataset_id is required")),
    Check(U("dataset_version_present"), |dataset_version| > 0, if |dataset_version| > 0 then dataset_version else U("dataset_version is required")),
    Check(U("collection_method_valid"), methodOk, if methodOk then cmethod else U("collection_method must be one of: internal_transaction_records, third_party_licensed, public_dataset, synthetic_generated, human_labeled, model_generated")),
    Check(U("referenced_receipt_valid_if_present"), receiptOk, if receiptOk then (if all3 then U("ok") else U("not referenced")) else RECEIPT_MSG),
    Check(U("prev_lineage_hash_valid_if_present"), prevOk, if prevOk then U("ok") else U("sha256_prev_lineage_hash, if provided, must be a 64-char lowercase hex SHA-256"))];
  var ok := |dataset_id| > 0 && |dataset_version| > 0 && methodOk && receiptOk && prevOk;
  Out(
    JStr(if ok then U("COMPLETE") else U("INCOMPLETE")),
    if ok then JStr(dataset_id) else JNull,
    if ok then JStr(dataset_version) else JNull,
    if ok then JArr(sources) else JNull,
    if ok then JStr(cmethod) else JNull,
    if ok && |notes| > 0 then JStr(notes) else JNull,
    if ok && all3 then JObj([(U("tool_id"), JStr(tool_id)), (U("tool_version"), JStr(tool_version)), (U("execution_hash"), JStr(exec_hash)), (U("kernel_digest"), JStr(kernel_digest))]) else JNull,
    if ok && |prev| > 0 then JStr(prev) else JNull,
    if ok then JStr(if |prev| > 0 then U("chained") else U("first")) else JNull,
    if ok then RNum(retention) else RNull,
    if ok && |opid| > 0 then JStr(opid) else JNull,
    checks,
    JStr(U("dataset_id and source_dataset_ids are STRUCTURAL catalog identifiers only. This kernel never ingests, stores, or echoes dataset contents -- zero PII by construction.")), JStr(U("Documents dataset lineage and governance metadata for a training run. Does NOT validate dataset quality, bias, or representativeness -- those remain a firm judgment call outside this kernel's deterministic boundary.")), JStr(U("EU AI Act (Reg. 2024/1689) Art 10 (data and data governance), Annex IV 2(d) (technical documentation: data provenance, collection, labelling, cleaning); SR 26-2 model risk management data-lineage practice (US domestic analog; supersedes SR 11-7 from 2026-04-17)")), JStr(U("EU-AIA-ART10-2024-1689-R1")))
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures !SValid(pp) ==> o.record_status == JStr(U("INCOMPLETE"))
  ensures !SValid(pp) ==> o.dataset_id == JNull && o.dataset_version == JNull && o.source_dataset_ids == JNull && o.collection_method == JNull
  ensures !SValid(pp) ==> o.governance_notes == JNull && o.referenced_receipt == JNull && o.sha256_prev_lineage_hash == JNull && o.chain_position == JNull && o.retention_months == RNull && o.operator_id == JNull
  ensures SValid(pp) ==> o.dataset_id == JStr(SCut(SGet(pp, U("dataset_id")), 128)) && o.dataset_version == JStr(SCut(SGet(pp, U("dataset_version")), 64)) && o.collection_method == JStr(SStr(SGet(pp, U("collection_method"))))
  ensures SValid(pp) ==> o.source_dataset_ids == JArr(SList(SGet(pp, U("source_dataset_ids"))))
  ensures SValid(pp) ==> o.governance_notes == (if SCut(SGet(pp, U("governance_notes")), 512) == [] then JNull else JStr(SCut(SGet(pp, U("governance_notes")), 512)))
  ensures SValid(pp) ==> o.operator_id == (if SCut(SGet(pp, U("operator_id")), 128) == [] then JNull else JStr(SCut(SGet(pp, U("operator_id")), 128)))
  ensures (SValid(pp) && SAll3(pp)) ==> o.referenced_receipt == JObj([(U("tool_id"), JStr(SCut(SGet(pp, U("referenced_receipt_tool_id")), 128))), (U("tool_version"), JStr(SCut(SGet(pp, U("referenced_receipt_tool_version")), 64))), (U("execution_hash"), JStr(SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash")))))), (U("kernel_digest"), JStr(SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest"))))))])
  ensures (SValid(pp) && !SAll3(pp)) ==> o.referenced_receipt == JNull
  ensures (SValid(pp) && SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) != []) ==> o.sha256_prev_lineage_hash == JStr(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))) && o.chain_position == JStr(U("chained"))
  ensures (SValid(pp) && SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == []) ==> o.sha256_prev_lineage_hash == JNull && o.chain_position == JStr(U("first"))
  ensures (SValid(pp) && (SGet(pp, U("retention_months")).None? || SGet(pp, U("retention_months")) == Some(JNull) || SGet(pp, U("retention_months")) == Some(JBool(false)) || SGet(pp, U("retention_months")) == Some(JBool(true)))) ==> o.retention_months == RNum(Fin(6.0))
  ensures (SValid(pp) && SGet(pp, U("retention_months")).Some? && SGet(pp, U("retention_months")).v.JNum? && -100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0 < SGet(pp, U("retention_months")).v.r < 100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0) ==> o.retention_months == RNum(Fin(if SGet(pp, U("retention_months")).v.r == 0.0 || (SGet(pp, U("retention_months")).v.r + 0.5).Floor < 6 then 6.0 else (SGet(pp, U("retention_months")).v.r + 0.5).Floor as real))
  ensures (SValid(pp) && SGet(pp, U("retention_months")).Some? && SGet(pp, U("retention_months")).v.JStr? && SStr(SGet(pp, U("retention_months"))) == []) ==> o.retention_months == RNum(Fin(6.0))
  ensures SValid(pp) ==> o.retention_months.RNum? && (o.retention_months.n.PInf? || (o.retention_months.n.Fin? && o.retention_months.n.r >= 6.0 && o.retention_months.n.r == o.retention_months.n.r.Floor as real))
  ensures |o.checks| == 5
  ensures o.record_status == JStr(U("COMPLETE")) <==> (o.checks[0].pass && o.checks[1].pass && o.checks[2].pass && o.checks[3].pass && o.checks[4].pass)
  ensures o.checks[0] == Check(U("dataset_id_present"), SCut(SGet(pp, U("dataset_id")), 128) != [], if SCut(SGet(pp, U("dataset_id")), 128) != [] then SCut(SGet(pp, U("dataset_id")), 128) else U("dataset_id is required"))
  ensures o.checks[1] == Check(U("dataset_version_present"), SCut(SGet(pp, U("dataset_version")), 64) != [], if SCut(SGet(pp, U("dataset_version")), 64) != [] then SCut(SGet(pp, U("dataset_version")), 64) else U("dataset_version is required"))
  ensures o.checks[2] == Check(U("collection_method_valid"), SMethodOk(pp), if SMethodOk(pp) then SStr(SGet(pp, U("collection_method"))) else U("collection_method must be one of: internal_transaction_records, third_party_licensed, public_dataset, synthetic_generated, human_labeled, model_generated"))
  ensures o.checks[3] == Check(U("referenced_receipt_valid_if_present"), SReceiptOk(pp), if !SReceiptOk(pp) then U("referenced_receipt_tool_id, _tool_version, a valid 64-char hex execution_hash, and a valid sha256:-prefixed kernel_digest must ALL be present together or ALL be absent") else if SAll3(pp) then U("ok") else U("not referenced"))
  ensures o.checks[4] == Check(U("prev_lineage_hash_valid_if_present"), SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == [] || SHex(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))), if SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == [] || SHex(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))) then U("ok") else U("sha256_prev_lineage_hash, if provided, must be a 64-char lowercase hex SHA-256"))
  ensures o.zero_pii_notice == JStr(U("dataset_id and source_dataset_ids are STRUCTURAL catalog identifiers only. This kernel never ingests, stores, or echoes dataset contents -- zero PII by construction.")) && o.scope_note == JStr(U("Documents dataset lineage and governance metadata for a training run. Does NOT validate dataset quality, bias, or representativeness -- those remain a firm judgment call outside this kernel's deterministic boundary."))
  ensures o.regulatory_basis == JStr(U("EU AI Act (Reg. 2024/1689) Art 10 (data and data governance), Annex IV 2(d) (technical documentation: data provenance, collection, labelling, cleaning); SR 26-2 model risk management data-lineage practice (US domestic analog; supersedes SR 11-7 from 2026-04-17)")) && o.table_version == JStr(U("EU-AIA-ART10-2024-1689-R1"))
{
  SameAsSpec(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert !SValid(pp) ==> o.record_status == JStr(U("INCOMPLETE"));
  assert !SValid(pp) ==> o.dataset_id == JNull && o.dataset_version == JNull && o.source_dataset_ids == JNull && o.collection_method == JNull;
  assert !SValid(pp) ==> o.governance_notes == JNull && o.referenced_receipt == JNull && o.sha256_prev_lineage_hash == JNull && o.chain_position == JNull && o.retention_months == RNull && o.operator_id == JNull;
  assert SValid(pp) ==> o.dataset_id == JStr(SCut(SGet(pp, U("dataset_id")), 128)) && o.dataset_version == JStr(SCut(SGet(pp, U("dataset_version")), 64)) && o.collection_method == JStr(SStr(SGet(pp, U("collection_method"))));
  assert SValid(pp) ==> o.source_dataset_ids == JArr(SList(SGet(pp, U("source_dataset_ids"))));
  assert SValid(pp) ==> o.governance_notes == (if SCut(SGet(pp, U("governance_notes")), 512) == [] then JNull else JStr(SCut(SGet(pp, U("governance_notes")), 512)));
  assert SValid(pp) ==> o.operator_id == (if SCut(SGet(pp, U("operator_id")), 128) == [] then JNull else JStr(SCut(SGet(pp, U("operator_id")), 128)));
  assert (SValid(pp) && SAll3(pp)) ==> o.referenced_receipt == JObj([(U("tool_id"), JStr(SCut(SGet(pp, U("referenced_receipt_tool_id")), 128))), (U("tool_version"), JStr(SCut(SGet(pp, U("referenced_receipt_tool_version")), 64))), (U("execution_hash"), JStr(SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash")))))), (U("kernel_digest"), JStr(SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest"))))))]);
  assert (SValid(pp) && !SAll3(pp)) ==> o.referenced_receipt == JNull;
  assert (SValid(pp) && SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) != []) ==> o.sha256_prev_lineage_hash == JStr(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))) && o.chain_position == JStr(U("chained"));
  assert (SValid(pp) && SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == []) ==> o.sha256_prev_lineage_hash == JNull && o.chain_position == JStr(U("first"));
  assert (SValid(pp) && (SGet(pp, U("retention_months")).None? || SGet(pp, U("retention_months")) == Some(JNull) || SGet(pp, U("retention_months")) == Some(JBool(false)) || SGet(pp, U("retention_months")) == Some(JBool(true)))) ==> o.retention_months == RNum(Fin(6.0));
  assert (SValid(pp) && SGet(pp, U("retention_months")).Some? && SGet(pp, U("retention_months")).v.JNum? && -100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0 < SGet(pp, U("retention_months")).v.r < 100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0) ==> o.retention_months == RNum(Fin(if SGet(pp, U("retention_months")).v.r == 0.0 || (SGet(pp, U("retention_months")).v.r + 0.5).Floor < 6 then 6.0 else (SGet(pp, U("retention_months")).v.r + 0.5).Floor as real));
  assert (SValid(pp) && SGet(pp, U("retention_months")).Some? && SGet(pp, U("retention_months")).v.JStr? && SStr(SGet(pp, U("retention_months"))) == []) ==> o.retention_months == RNum(Fin(6.0));
  assert SValid(pp) ==> o.retention_months.RNum? && (o.retention_months.n.PInf? || (o.retention_months.n.Fin? && o.retention_months.n.r >= 6.0 && o.retention_months.n.r == o.retention_months.n.r.Floor as real));
  assert |o.checks| == 5;
  assert o.record_status == JStr(U("COMPLETE")) <==> (o.checks[0].pass && o.checks[1].pass && o.checks[2].pass && o.checks[3].pass && o.checks[4].pass);
  assert o.checks[0] == Check(U("dataset_id_present"), SCut(SGet(pp, U("dataset_id")), 128) != [], if SCut(SGet(pp, U("dataset_id")), 128) != [] then SCut(SGet(pp, U("dataset_id")), 128) else U("dataset_id is required"));
  assert o.checks[1] == Check(U("dataset_version_present"), SCut(SGet(pp, U("dataset_version")), 64) != [], if SCut(SGet(pp, U("dataset_version")), 64) != [] then SCut(SGet(pp, U("dataset_version")), 64) else U("dataset_version is required"));
  assert o.checks[2] == Check(U("collection_method_valid"), SMethodOk(pp), if SMethodOk(pp) then SStr(SGet(pp, U("collection_method"))) else U("collection_method must be one of: internal_transaction_records, third_party_licensed, public_dataset, synthetic_generated, human_labeled, model_generated"));
  assert o.checks[3] == Check(U("referenced_receipt_valid_if_present"), SReceiptOk(pp), if !SReceiptOk(pp) then U("referenced_receipt_tool_id, _tool_version, a valid 64-char hex execution_hash, and a valid sha256:-prefixed kernel_digest must ALL be present together or ALL be absent") else if SAll3(pp) then U("ok") else U("not referenced"));
  assert o.checks[4] == Check(U("prev_lineage_hash_valid_if_present"), SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == [] || SHex(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))), if SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == [] || SHex(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))) then U("ok") else U("sha256_prev_lineage_hash, if provided, must be a 64-char lowercase hex SHA-256"));
  assert o.zero_pii_notice == JStr(U("dataset_id and source_dataset_ids are STRUCTURAL catalog identifiers only. This kernel never ingests, stores, or echoes dataset contents -- zero PII by construction.")) && o.scope_note == JStr(U("Documents dataset lineage and governance metadata for a training run. Does NOT validate dataset quality, bias, or representativeness -- those remain a firm judgment call outside this kernel's deterministic boundary."));
  assert o.regulatory_basis == JStr(U("EU AI Act (Reg. 2024/1689) Art 10 (data and data governance), Annex IV 2(d) (technical documentation: data provenance, collection, labelling, cleaning); SR 26-2 model risk management data-lineage practice (US domestic analog; supersedes SR 11-7 from 2026-04-17)")) && o.table_version == JStr(U("EU-AIA-ART10-2024-1689-R1"));
}

// ---- Specification helpers, written independently of the functions above ----

function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 != key then SFind(ps[1..], key)
  else Some(ps[0].1)
}

function SGet(pp: Opt, key: seq<int>): Opt {
  match pp
  case Some(JObj(ps)) => SFind(ps, key)
  case _ => None
}

// The characters String.prototype.trim removes (WhiteSpace and LineTerminator).
predicate SWs(c: int) {
  c in {9, 10, 11, 12, 13, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279} || 8192 <= c <= 8202
}

function SDropL(s: seq<int>): seq<int>
  decreases |s|
{
  if s != [] && SWs(s[0]) then SDropL(s[1..]) else s
}

function SDropR(s: seq<int>): seq<int>
  decreases |s|
{
  if s != [] && SWs(s[|s| - 1]) then SDropR(s[..|s| - 1]) else s
}

function SStr(v: Opt): seq<int> {
  match v
  case Some(JStr(s)) => SDropR(SDropL(s))
  case _ => []
}

function SCut(v: Opt, max: nat): seq<int> {
  if |SStr(v)| > max then SStr(v)[..max] + U("[TRUNCATED]") else SStr(v)
}

function SItems(a: seq<J>): seq<J>
  decreases |a|
{
  if a == [] then []
  else if SCut(Some(a[0]), 128) == [] then SItems(a[1..])
  else [JStr(SCut(Some(a[0]), 128))] + SItems(a[1..])
}

function SList(v: Opt): seq<J> {
  match v
  case Some(JArr(a)) => SItems(a[..if |a| < 32 then |a| else 32])
  case _ => []
}

function SLow(s: seq<int>): seq<int> {
  seq(|s|, i requires 0 <= i < |s| => s[i] + (if 65 <= s[i] <= 90 then 32 else 0))
}

predicate SHex(s: seq<int>) {
  |s| == 64 && forall c :: c in s ==> (48 <= c <= 57 || 97 <= c <= 102)
}

predicate SDigest(s: seq<int>) {
  |s| == 71 && s[0] == 115 && s[1] == 104 && s[2] == 97 && s[3] == 50 && s[4] == 53 && s[5] == 54 && s[6] == 58 && SHex(s[7..])
}

predicate SAll3(pp: Opt) {
  SCut(SGet(pp, U("referenced_receipt_tool_id")), 128) != [] && SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash")))) != [] && SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest")))) != [] && SCut(SGet(pp, U("referenced_receipt_tool_version")), 64) != []
}

predicate SReceiptOk(pp: Opt) {
  (SCut(SGet(pp, U("referenced_receipt_tool_id")), 128) == [] && SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash")))) == [] && SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest")))) == []) || (SAll3(pp) && (SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash")))) == [] || SHex(SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash")))))) && (SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest")))) == [] || SDigest(SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest")))))))
}

predicate SMethodOk(pp: Opt) {
  SStr(SGet(pp, U("collection_method"))) == U("internal_transaction_records") || SStr(SGet(pp, U("collection_method"))) == U("third_party_licensed") || SStr(SGet(pp, U("collection_method"))) == U("public_dataset") || SStr(SGet(pp, U("collection_method"))) == U("synthetic_generated") || SStr(SGet(pp, U("collection_method"))) == U("human_labeled") || SStr(SGet(pp, U("collection_method"))) == U("model_generated")
}

predicate SValid(pp: Opt) {
  SCut(SGet(pp, U("dataset_id")), 128) != [] && SCut(SGet(pp, U("dataset_version")), 64) != [] && SMethodOk(pp) && SReceiptOk(pp) && (SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == [] || SHex(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))))
}

// ---- Lemmas tying the model's functions to the specification helpers ----

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SFind(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{
  if |ps| > 0 && ps[0].0 != key { FindSame(ps[1..], key); }
}

lemma WsSame(c: int)
  ensures SWs(c) <==> IsWs(c)
{
}

lemma TrimLSame(s: seq<int>)
  ensures SDropL(s) == TrimL(s)
  decreases |s|
{
  if s != [] { WsSame(s[0]); if IsWs(s[0]) { TrimLSame(s[1..]); } }
}

lemma TrimRSame(s: seq<int>)
  ensures SDropR(s) == TrimR(s)
  decreases |s|
{
  if s != [] { WsSame(s[|s| - 1]); if IsWs(s[|s| - 1]) { TrimRSame(s[..|s| - 1]); } }
}

lemma StrSame(v: Opt)
  ensures SStr(v) == SafeStr(v)
  ensures forall m: nat :: SCut(v, m) == Bounded(v, m)
  ensures SLow(SafeStr(v)) == Lower(SafeStr(v))
{
  if v.Some? && v.v.JStr? { TrimLSame(v.v.s); TrimRSame(TrimL(v.v.s)); }
}

lemma ItemsSame(a: seq<J>)
  ensures SItems(a) == BoundedItems(a)
  decreases |a|
{
  if a != [] { StrSame(Some(a[0])); ItemsSame(a[1..]); }
}

lemma ListSame(v: Opt)
  ensures SList(v) == BoundedList(v)
{
  if v.Some? && v.v.JArr? {
    var a := v.v.a;
    assert a[..if |a| < 32 then |a| else 32] == (if |a| > 32 then a[..32] else a);
    ItemsSame(if |a| > 32 then a[..32] else a);
  }
}

lemma HexSame(s: seq<int>)
  ensures SHex(s) <==> Hex64(s)
  ensures SDigest(s) <==> Digest(s)
{
  if |s| == 64 {
    if Hex64(s) { forall c | c in s ensures 48 <= c <= 57 || 97 <= c <= 102 { var i :| 0 <= i < 64 && s[i] == c; } }
    if SHex(s) { forall i | 0 <= i < 64 ensures ('0' as int <= s[i] <= '9' as int) || ('a' as int <= s[i] <= 'f' as int) { assert s[i] in s; } }
  }
  if |s| == 71 {
    var t := s[7..];
    if Hex64(t) { forall c | c in t ensures 48 <= c <= 57 || 97 <= c <= 102 { var i :| 0 <= i < 64 && t[i] == c; } }
    if SHex(t) { forall i | 0 <= i < 64 ensures ('0' as int <= t[i] <= '9' as int) || ('a' as int <= t[i] <= 'f' as int) { assert t[i] in t; } }
    assert U("sha256:") == [115, 104, 97, 50, 53, 54, 58];
    assert s[..7] == [s[0], s[1], s[2], s[3], s[4], s[5], s[6]];
  }
}

lemma SameAsSpec(pp: Opt)
  ensures SCut(SGet(pp, U("dataset_id")), 128) == Bounded(Get(pp, U("dataset_id")), 128)
  ensures SCut(SGet(pp, U("dataset_version")), 64) == Bounded(Get(pp, U("dataset_version")), 64)
  ensures SCut(SGet(pp, U("governance_notes")), 512) == Bounded(Get(pp, U("governance_notes")), 512)
  ensures SCut(SGet(pp, U("operator_id")), 128) == Bounded(Get(pp, U("operator_id")), 128)
  ensures SCut(SGet(pp, U("referenced_receipt_tool_id")), 128) == Bounded(Get(pp, U("referenced_receipt_tool_id")), 128)
  ensures SCut(SGet(pp, U("referenced_receipt_tool_version")), 64) == Bounded(Get(pp, U("referenced_receipt_tool_version")), 64)
  ensures SStr(SGet(pp, U("collection_method"))) == SafeStr(Get(pp, U("collection_method")))
  ensures SStr(SGet(pp, U("referenced_receipt_execution_hash"))) == SafeStr(Get(pp, U("referenced_receipt_execution_hash")))
  ensures SStr(SGet(pp, U("referenced_receipt_kernel_digest"))) == SafeStr(Get(pp, U("referenced_receipt_kernel_digest")))
  ensures SStr(SGet(pp, U("sha256_prev_lineage_hash"))) == SafeStr(Get(pp, U("sha256_prev_lineage_hash")))
  ensures SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash")))) == Lower(SafeStr(Get(pp, U("referenced_receipt_execution_hash"))))
  ensures SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest")))) == Lower(SafeStr(Get(pp, U("referenced_receipt_kernel_digest"))))
  ensures SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash")))) == Lower(SafeStr(Get(pp, U("sha256_prev_lineage_hash"))))
  ensures SHex(SLow(SStr(SGet(pp, U("referenced_receipt_execution_hash"))))) <==> Hex64(Lower(SafeStr(Get(pp, U("referenced_receipt_execution_hash")))))
  ensures SHex(SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest"))))) <==> Hex64(Lower(SafeStr(Get(pp, U("referenced_receipt_kernel_digest")))))
  ensures SHex(SLow(SStr(SGet(pp, U("sha256_prev_lineage_hash"))))) <==> Hex64(Lower(SafeStr(Get(pp, U("sha256_prev_lineage_hash")))))
  ensures SDigest(SLow(SStr(SGet(pp, U("referenced_receipt_kernel_digest"))))) <==> Digest(Lower(SafeStr(Get(pp, U("referenced_receipt_kernel_digest")))))
  ensures SList(SGet(pp, U("source_dataset_ids"))) == BoundedList(Get(pp, U("source_dataset_ids")))
  ensures SMethodOk(pp) <==> SafeStr(Get(pp, U("collection_method"))) in METHODS
  ensures SGet(pp, U("retention_months")) == Get(pp, U("retention_months"))
  ensures SStr(SGet(pp, U("retention_months"))) == SafeStr(Get(pp, U("retention_months")))
{
  if pp.Some? && pp.v.JObj? { forall k { FindSame(pp.v.o, k); } }
  StrSame(Get(pp, U("dataset_id")));
  StrSame(Get(pp, U("dataset_version")));
  StrSame(Get(pp, U("governance_notes")));
  StrSame(Get(pp, U("operator_id")));
  StrSame(Get(pp, U("referenced_receipt_tool_id")));
  StrSame(Get(pp, U("referenced_receipt_tool_version")));
  StrSame(Get(pp, U("collection_method")));
  StrSame(Get(pp, U("referenced_receipt_execution_hash")));
  StrSame(Get(pp, U("referenced_receipt_kernel_digest")));
  StrSame(Get(pp, U("sha256_prev_lineage_hash")));
  HexSame(Lower(SafeStr(Get(pp, U("referenced_receipt_execution_hash")))));
  HexSame(Lower(SafeStr(Get(pp, U("referenced_receipt_kernel_digest")))));
  HexSame(Lower(SafeStr(Get(pp, U("sha256_prev_lineage_hash")))));
  ListSame(Get(pp, U("source_dataset_ids")));
  var v := Get(pp, U("retention_months"));
  StrSame(v);
  var cm := SafeStr(Get(pp, U("collection_method")));
  assert cm in METHODS <==> (cm == METHODS[0] || cm == METHODS[1] || cm == METHODS[2] || cm == METHODS[3] || cm == METHODS[4] || cm == METHODS[5]);
}

// Witness: the empty input gives an incomplete record with the default checks.
lemma WitnessEmpty()
  ensures var o := Compute(Some(JObj([]))); o.record_status == JStr(U("INCOMPLETE")) && !o.checks[0].pass && o.checks[3].pass && o.retention_months == RNull
{
}

// Witness: a minimal complete record keeps the default retention of 6 months.
lemma WitnessMinimal()
  ensures var o := Compute(Some(JObj([(U("dataset_id"), JStr(U("d"))), (U("dataset_version"), JStr(U("1"))), (U("collection_method"), JStr(U("public_dataset")))]))); o.record_status == JStr(U("COMPLETE")) && o.retention_months == RNum(Fin(6.0)) && o.chain_position == JStr(U("first"))
{
  assert U("public_dataset") in METHODS;
}

// Witness: 7.5 months rounds up to 8.
lemma WitnessRound()
  ensures Retention(Some(JNum(7.5))) == Fin(8.0) && Retention(Some(JNum(0.0))) == Fin(6.0)
{
}

// Witnesses: what Number() gives for short texts and arrays, as the kernel's Number does.
lemma WitnessNumberText()
  ensures StringToNumber(U("0xa")) == Fin(10.0) && StringToNumber(U("0XF")) == Fin(15.0)
  ensures StringToNumber(U("0xA")) == Fin(10.0) && StringToNumber(U("0xf")) == Fin(15.0)
  ensures StringToNumber(U("0o7")) == Fin(7.0) && StringToNumber(U("0O7")) == Fin(7.0)
  ensures StringToNumber(U("0b1")) == Fin(1.0) && StringToNumber(U("0B1")) == Fin(1.0)
  ensures StringToNumber(U("x")) == NaN
{
}

lemma WitnessNumberArrays()
  ensures ToNumber(JArr([])) == Fin(0.0) && ToNumber(JArr([JNum(7.0)])) == Fin(7.0) && ToNumber(JArr([JNum(1.0), JNum(2.0)])) == NaN
  ensures ToNumber(JArr([JArr([JNum(24.0)])])) == Fin(24.0) && ToNumber(JArr([JNull])) == Fin(0.0) && ToNumber(JObj([])) == NaN
{
}
