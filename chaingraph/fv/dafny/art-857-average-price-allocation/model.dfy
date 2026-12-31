// Dafny model of compute() for art-857-average-price-allocation.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals (each input number is a double; the driver passes its exact value). The kernel
// computes with BigInt, and the model with exact integers.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype MBool = NoBool | ABool(b: bool)
datatype Option<T> = Nothing | Just(x: T)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
// Object.hasOwn(o, k) ? o[k] : undefined, with null read as undefined (the kernel's own() and nn()).
function Own(o: J, key: seq<int>): Opt requires o.JObj? { var v := LookupPairs(o.o, key); if v.Some? && v.v == JNull then None else v }
function IntStr(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntStr(n / 10) + [48 + n % 10] }
function NumStr(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

const SAFE: int := 9007199254740991
const MAX_FILLS: int := 5000
const MAX_ACCOUNTS: int := 500
const PRICE_SCALE: int := 100000000
const PP_MAX_DEPTH: int := 504
const PP_MAX_ELEMENTS: int := 199000
const NOTE: seq<int> := U("Average-price allocation in exact integer minor units (ISO 4217 minor unit for the declared currency). total_minor = half-up(sum of quantity x price). average_price = sum(quantity x price) / sum(quantity), 8 decimals half-up. Per account: half-up(shares x average) under unrounded_average, or half-up(shares x average rounded half-up to average_price_dp) under rounded_average_dp. residual_minor = total_minor - sum of account amounts; assign_largest adds it to the account with the most shares (ties to the first declared), report_unallocated leaves it unallocated. Identity: sum of final account amounts + unallocated residual = total_minor. The rounding basis and the residual rule are declared conventions of this tool, not a regulatory or fairness rule. Calculation check, not investment, legal or regulatory advice.")
const MINOR_0: seq<seq<int>> := [U("BIF"), U("CLP"), U("DJF"), U("GNF"), U("ISK"), U("JPY"), U("KMF"), U("KRW"), U("PYG"), U("RWF"), U("UGX"), U("UYI"), U("VND"), U("VUV"), U("XAF"), U("XOF"), U("XPF")]
const MINOR_2: seq<seq<int>> := [U("AED"), U("AFN"), U("ALL"), U("AMD"), U("ANG"), U("AOA"), U("ARS"), U("AUD"), U("AWG"), U("AZN"), U("BAM"), U("BBD"), U("BDT"), U("BGN"), U("BMD"), U("BND"), U("BOB"), U("BOV"), U("BRL"), U("BSD"), U("BTN"), U("BWP"), U("BYN"), U("BZD"), U("CAD"), U("CDF"), U("CHE"), U("CHF"), U("CHW"), U("CNY"), U("COP"), U("COU"), U("CRC"), U("CUP"), U("CVE"), U("CZK"), U("DKK"), U("DOP"), U("DZD"), U("EGP"), U("ERN"), U("ETB"), U("EUR"), U("FJD"), U("FKP"), U("GBP"), U("GEL"), U("GHS"), U("GIP"), U("GMD"), U("GTQ"), U("GYD"), U("HKD"), U("HNL"), U("HTG"), U("HUF"), U("IDR"), U("ILS"), U("INR"), U("IRR"), U("JMD"), U("KES"), U("KGS"), U("KHR"), U("KPW"), U("KYD"), U("KZT"), U("LAK"), U("LBP"), U("LKR"), U("LRD"), U("LSL"), U("MAD"), U("MDL"), U("MGA"), U("MKD"), U("MMK"), U("MNT"), U("MOP"), U("MRU"), U("MUR"), U("MVR"), U("MWK"), U("MXN"), U("MXV"), U("MYR"), U("MZN"), U("NAD"), U("NGN"), U("NIO"), U("NOK"), U("NPR"), U("NZD"), U("PAB"), U("PEN"), U("PGK"), U("PHP"), U("PKR"), U("PLN"), U("QAR"), U("RON"), U("RSD"), U("RUB"), U("SAR"), U("SBD"), U("SCR"), U("SDG"), U("SEK"), U("SGD"), U("SHP"), U("SLE"), U("SOS"), U("SRD"), U("SSP"), U("STN"), U("SVC"), U("SYP"), U("SZL"), U("THB"), U("TJS"), U("TMT"), U("TOP"), U("TRY"), U("TTD"), U("TWD"), U("TZS"), U("UAH"), U("USD"), U("USN"), U("UYU"), U("UZS"), U("VED"), U("VES"), U("WST"), U("XCD"), U("XCG"), U("YER"), U("ZAR"), U("ZMW"), U("ZWG")]
const MINOR_3: seq<seq<int>> := [U("BHD"), U("IQD"), U("JOD"), U("KWD"), U("LYD"), U("OMR"), U("TND")]
const MINOR_4: seq<seq<int>> := [U("CLF"), U("UYW")]
function MinorOf(c: seq<int>): MInt {
  if c in MINOR_4 then AnInt(4) else if c in MINOR_3 then AnInt(3) else if c in MINOR_0 then AnInt(0) else if c in MINOR_2 then AnInt(2) else NoInt
}
function Pow10(n: nat): int decreases n ensures Pow10(n) >= 1 { if n == 0 then 1 else 10 * Pow10(n - 1) }
predicate IsInt(r: real) { r == r.Floor as real }
predicate SafeInt(v: J) { v.JNum? && IsInt(v.r) && -SAFE <= v.r.Floor <= SAFE }
predicate PosSafe(v: Opt) { v.Some? && SafeInt(v.v) && v.v.r.Floor >= 1 }
// x === y for two JSON values: equal primitives; an array or object is never === a different one.
predicate StrictEq(x: Opt, y: Opt) {
  (x.None? && y.None?) || (x.Some? && y.Some? && !x.v.JArr? && !x.v.JObj? && x.v == y.v)
}

// ---- the hash-limit scan: depth and element budget, numbers that are integers past 2^53 - 1, keys in sorted order ----
predicate Less(a: seq<int>, b: seq<int>) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && Less(a[1..], b[1..]))) }
function InsertKV(x: (seq<int>, J), s: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |s| { if |s| == 0 then [x] else if Less(x.0, s[0].0) then [x] + s else [s[0]] + InsertKV(x, s[1..]) }
function SortKV(s: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |s| { if |s| == 0 then [] else InsertKV(s[|s| - 1], SortKV(s[..|s| - 1])) }
lemma InsertKVSize(x: (seq<int>, J), s: seq<(seq<int>, J)>) ensures |InsertKV(x, s)| == |s| + 1 && forall y :: y in InsertKV(x, s) ==> y == x || y in s decreases |s| {
  if |s| > 0 && !Less(x.0, s[0].0) { InsertKVSize(x, s[1..]); }
}
lemma SortKVIn(s: seq<(seq<int>, J)>) ensures forall y :: y in SortKV(s) ==> y in s decreases |s| {
  if |s| > 0 { SortKVIn(s[..|s| - 1]); InsertKVSize(s[|s| - 1], SortKV(s[..|s| - 1])); }
}
datatype Scan = Clear(n: int) | Hit(msg: seq<int>)
// The kernel's scan is a depth-first walk; the model walks a list of pending values, children first, which visits them in the same order.
datatype Item = Item(v: J, path: seq<int>, depth: int)
ghost function Size(v: J): nat decreases v, 1 { match v { case JArr(a) => 1 + SizeA(a) case JObj(o) => 1 + SizeO(v, o) case _ => 1 } }
ghost function SizeA(a: seq<J>): nat decreases a, 0 { if |a| == 0 then 0 else Size(a[0]) + SizeA(a[1..]) }
ghost function SizeO(parent: J, o: seq<(seq<int>, J)>): nat requires parent.JObj? && forall y :: y in o ==> y in parent.o decreases parent, 0, |o| {
  if |o| == 0 then 0 else assert o[0] in parent.o; Size(o[0].1) + SizeO(parent, o[1..])
}
ghost function SizeL(it: seq<Item>): nat decreases |it| { if |it| == 0 then 0 else Size(it[0].v) + SizeL(it[1..]) }
lemma SizeLCat(a: seq<Item>, b: seq<Item>) ensures SizeL(a + b) == SizeL(a) + SizeL(b) decreases |a| { if |a| > 0 { assert (a + b)[1..] == a[1..] + b; assert (a + b)[0] == a[0]; SizeLCat(a[1..], b); } else { assert a + b == b; } }
function KidsA(a: seq<J>, path: seq<int>, depth: int): seq<Item> { seq(|a|, i requires 0 <= i < |a| => Item(a[i], path + U("[") + IntStr(i) + U("]"), depth + 1)) }
function KidsO(o: seq<(seq<int>, J)>, path: seq<int>, depth: int): seq<Item> { seq(|o|, i requires 0 <= i < |o| => Item(o[i].1, path + U(".") + o[i].0, depth + 1)) }
lemma KidsASize(a: seq<J>, path: seq<int>, depth: int) ensures SizeL(KidsA(a, path, depth)) == SizeA(a) decreases |a| {
  if |a| > 0 { var k := KidsA(a, path, depth); var t := seq(|a| - 1, i requires 0 <= i < |a| - 1 => Item(a[1..][i], path + U("[") + IntStr(i + 1) + U("]"), depth + 1));
    assert k[1..] == t; KidsASizeGen(a[1..], 1, path, depth); }
}
lemma KidsASizeGen(a: seq<J>, off: nat, path: seq<int>, depth: int) ensures SizeL(seq(|a|, i requires 0 <= i < |a| => Item(a[i], path + U("[") + IntStr(i + off) + U("]"), depth + 1))) == SizeA(a) decreases |a| {
  if |a| > 0 { var k := seq(|a|, i requires 0 <= i < |a| => Item(a[i], path + U("[") + IntStr(i + off) + U("]"), depth + 1));
    assert k[1..] == seq(|a| - 1, i requires 0 <= i < |a| - 1 => Item(a[1..][i], path + U("[") + IntStr(i + (off + 1)) + U("]"), depth + 1)); KidsASizeGen(a[1..], off + 1, path, depth); }
}
lemma KidsOSize(parent: J, o: seq<(seq<int>, J)>, path: seq<int>, depth: int) requires parent.JObj? && forall y :: y in o ==> y in parent.o
  ensures SizeL(KidsO(o, path, depth)) == SizeO(parent, o) decreases |o|
{ if |o| > 0 { assert KidsO(o, path, depth)[1..] == KidsO(o[1..], path, depth); KidsOSize(parent, o[1..], path, depth); } }
lemma SizeOInsert(parent: J, x: (seq<int>, J), s: seq<(seq<int>, J)>) requires parent.JObj? && x in parent.o && forall y :: y in s ==> y in parent.o
  ensures (forall y :: y in InsertKV(x, s) ==> y in parent.o) && SizeO(parent, InsertKV(x, s)) == Size(x.1) + SizeO(parent, s) decreases |s|
{ InsertKVSize(x, s); if |s| > 0 && !Less(x.0, s[0].0) { SizeOInsert(parent, x, s[1..]); assert InsertKV(x, s)[1..] == InsertKV(x, s[1..]); } }
lemma SizeOSnoc(parent: J, s: seq<(seq<int>, J)>, x: (seq<int>, J)) requires parent.JObj? && x in parent.o && forall y :: y in s ==> y in parent.o
  ensures SizeO(parent, s + [x]) == SizeO(parent, s) + Size(x.1) decreases |s|
{ if |s| > 0 { assert (s + [x])[1..] == s[1..] + [x]; SizeOSnoc(parent, s[1..], x); } }
lemma SizeOSort(parent: J, s: seq<(seq<int>, J)>) requires parent.JObj? && forall y :: y in s ==> y in parent.o
  ensures (forall y :: y in SortKV(s) ==> y in parent.o) && SizeO(parent, SortKV(s)) == SizeO(parent, s) decreases |s|
{
  SortKVIn(s);
  if |s| > 0 { var p := s[..|s| - 1]; var x := s[|s| - 1]; assert x in s; SizeOSort(parent, p); SizeOInsert(parent, x, SortKV(p)); assert s == p + [x]; SizeOSnoc(parent, p, x); }
}
lemma SizeOWhole(v: J) requires v.JObj? ensures Size(v) == 1 + SizeO(v, v.o) { }
function HRL(it: seq<Item>, n: int): Scan decreases SizeL(it) {
  if |it| == 0 then Clear(n)
  else
    var x := it[0];
    if x.depth > PP_MAX_DEPTH then Hit(x.path + U(": too_deep: REFUSED_INPUT_HASH_LIMIT"))
    else if n + 1 > PP_MAX_ELEMENTS then Hit(x.path + U(": too_many_values: REFUSED_INPUT_HASH_LIMIT"))
    else match x.v {
      case JNum(r) => if IsInt(r) && !(-SAFE <= r.Floor <= SAFE) then Hit(x.path + U(": unsafe_integer: REFUSED_INPUT_UNSAFE_NUMBER")) else HRL(it[1..], n + 1)
      case JArr(a) => var k := KidsA(a, x.path, x.depth); KidsASize(a, x.path, x.depth); SizeLCat(k, it[1..]); HRL(k + it[1..], n + 1)
      case JObj(o) => var so := SortKV(o); SizeOSort(x.v, o); var k := KidsO(so, x.path, x.depth); KidsOSize(x.v, so, x.path, x.depth); SizeLCat(k, it[1..]); HRL(k + it[1..], n + 1)
      case _ => HRL(it[1..], n + 1)
    }
}
function HR(v: J, path: seq<int>, depth: int, n: int): Scan { HRL([Item(v, path, depth)], n) }

// ---- the price and account patterns ----
predicate IsDigit(c: int) { 48 <= c <= 57 }
function Digits(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsDigit(s[i]) decreases |s| ensures Digits(s) >= 0 {
  if |s| == 0 then 0 else assert IsDigit(s[|s| - 1]); assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; 10 * Digits(s[..|s| - 1]) + (s[|s| - 1] - 48)
}
function Find(s: seq<int>, c: int): int decreases |s| ensures -1 <= Find(s, c) < |s| { if |s| == 0 then -1 else if s[0] == c then 0 else var k := Find(s[1..], c); if k < 0 then -1 else k + 1 }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
// /^(0|[1-9][0-9]{0,14})(\.[0-9]{1,8})?$/, read as price * 10^8; a zero price is refused as null.
function ParsePrice(s: seq<int>): MInt {
  var d := Find(s, 46);
  var ip := if d >= 0 then s[..d] else s;
  var fp := if d >= 0 then s[d + 1..] else [];
  if !(AllDigits(ip) && 1 <= |ip| <= 15 && (ip[0] != 48 || |ip| == 1)) then NoInt
  else if d >= 0 && !(AllDigits(fp) && 1 <= |fp| <= 8) then NoInt
  else var v := Digits(ip) * PRICE_SCALE + Digits(fp) * Pow10(8 - |fp|); if v > 0 then AnInt(v) else NoInt
}
predicate AcctChar(c: int) { (65 <= c <= 90) || (97 <= c <= 122) || IsDigit(c) || c == 46 || c == 95 || c == 58 || c == 45 }
predicate AcctOk(s: seq<int>) { 1 <= |s| <= 64 && forall i :: 0 <= i < |s| ==> AcctChar(s[i]) }

// ---- validation ----
datatype V = V(currency: MText, exp: MInt, side: MText, basis: MText, dp: MInt, rule: MText, fills: Option<seq<(int, int)>>, allocs: Option<seq<(seq<int>, int)>>)
const FILL_KEYS: seq<seq<int>> := [U("price_per_share"), U("quantity_shares"), U("currency")]
const ALLOC_KEYS: seq<seq<int>> := [U("account"), U("shares")]
function UnknownKeys(o: seq<(seq<int>, J)>, allowed: seq<seq<int>>, at: seq<int>): seq<seq<int>> decreases |o| {
  if |o| == 0 then [] else (if o[0].0 in allowed then [] else [at + U(".") + o[0].0 + U(": REFUSED_INPUT_UNKNOWN_KEY")]) + UnknownKeys(o[1..], allowed, at)
}
datatype FR = FR(refs: seq<seq<int>>, parsed: seq<(int, int)>, ok: bool)
function FillsLoop(fs: seq<J>, i: nat, cur: Opt, acc: FR): FR requires i <= |fs| decreases |fs| - i {
  if i == |fs| then acc else
    var f := fs[i]; var at := U("fills[") + IntStr(i) + U("]");
    if !f.JObj? then FillsLoop(fs, i + 1, cur, FR(acc.refs + [at + U(": REFUSED_INPUT_WRONG_TYPE")], acc.parsed, false))
    else
      var uk := UnknownKeys(f.o, FILL_KEYS, at);
      var p := Own(f, U("price_per_share"));
      var price := if p.Some? && p.v.JStr? then ParsePrice(p.v.s) else NoInt;
      var r1 := if p.None? then [at + U(".price_per_share: REFUSED_INPUT_MISSING")] else if !p.v.JStr? then [at + U(".price_per_share: REFUSED_INPUT_WRONG_TYPE")]
                else if price.NoInt? then [at + U(".price_per_share: REFUSED_INPUT_FORMAT")] else [];
      var q := Own(f, U("quantity_shares"));
      var r2 := if q.None? then [at + U(".quantity_shares: REFUSED_INPUT_MISSING")] else if !PosSafe(q) then [at + U(".quantity_shares: REFUSED_INPUT_NOT_POSITIVE_INTEGER")] else [];
      var fc := Own(f, U("currency"));
      var mis := fc.Some? && !StrictEq(fc, cur);
      var r3 := if mis then [at + U(".currency: REFUSED_INPUT_CURRENCY_MISMATCH")] else [];
      var refs := acc.refs + uk + r1 + r2 + r3;
      var ok := acc.ok && |uk| == 0;
      if price.NoInt? || !PosSafe(q) || mis then FillsLoop(fs, i + 1, cur, FR(refs, acc.parsed, false))
      else FillsLoop(fs, i + 1, cur, FR(refs, acc.parsed + [(price.n, q.v.r.Floor)], ok))
}
datatype AR = AR(refs: seq<seq<int>>, parsed: seq<(seq<int>, int)>, seen: seq<seq<int>>, ok: bool)
function AllocLoop(as_: seq<J>, i: nat, acc: AR): AR requires i <= |as_| decreases |as_| - i {
  if i == |as_| then acc else
    var a := as_[i]; var at := U("allocations[") + IntStr(i) + U("]");
    if !a.JObj? then AllocLoop(as_, i + 1, AR(acc.refs + [at + U(": REFUSED_INPUT_WRONG_TYPE")], acc.parsed, acc.seen, false))
    else
      var uk := UnknownKeys(a.o, ALLOC_KEYS, at);
      var ac := Own(a, U("account"));
      var r1 := if ac.None? then [at + U(".account: REFUSED_INPUT_MISSING")] else if !ac.v.JStr? then [at + U(".account: REFUSED_INPUT_WRONG_TYPE")]
                else if !AcctOk(ac.v.s) then [at + U(".account: REFUSED_INPUT_FORMAT")] else if ac.v.s in acc.seen then [at + U(".account: REFUSED_INPUT_DUPLICATE_ACCOUNT")] else [];
      var acctOk := ac.Some? && ac.v.JStr? && AcctOk(ac.v.s) && ac.v.s !in acc.seen;
      var seen := if acctOk then acc.seen + [ac.v.s] else acc.seen;
      var sh := Own(a, U("shares"));
      var r2 := if sh.None? then [at + U(".shares: REFUSED_INPUT_MISSING")] else if !PosSafe(sh) then [at + U(".shares: REFUSED_INPUT_NOT_POSITIVE_INTEGER")] else [];
      var refs := acc.refs + uk + r1 + r2;
      if !acctOk || !PosSafe(sh) then AllocLoop(as_, i + 1, AR(refs, acc.parsed, seen, false))
      else AllocLoop(as_, i + 1, AR(refs, acc.parsed + [(ac.v.s, sh.v.r.Floor)], seen, acc.ok && |uk| == 0))
}
function SumQ(s: seq<(int, int)>): int decreases |s| { if |s| == 0 then 0 else SumQ(s[..|s| - 1]) + s[|s| - 1].1 }
by method { var t := 0; for i := 0 to |s| invariant t == SumQ(s[..i]) { assert s[..i + 1][..i] == s[..i]; t := t + s[i].1; } assert s[..|s|] == s; return t; }
function SumS(s: seq<(seq<int>, int)>): int decreases |s| { if |s| == 0 then 0 else SumS(s[..|s| - 1]) + s[|s| - 1].1 }
by method { var t := 0; for i := 0 to |s| invariant t == SumS(s[..i]) { assert s[..i + 1][..i] == s[..i]; t := t + s[i].1; } assert s[..|s|] == s; return t; }
function Validate(pp: J): (seq<seq<int>>, V) requires pp.JObj? {
  var cur := Own(pp, U("currency"));
  var mc := if cur.Some? && cur.v.JStr? then MinorOf(cur.v.s) else NoInt;
  var r0 := if cur.None? then [U("currency: REFUSED_INPUT_MISSING")] else if !cur.v.JStr? then [U("currency: REFUSED_INPUT_WRONG_TYPE")] else if mc.NoInt? then [U("currency: REFUSED_INPUT_UNKNOWN_CURRENCY")] else [];
  var currency := if mc.AnInt? then AText(cur.v.s) else NoText;
  var sd := Own(pp, U("side"));
  var sideOk := sd.Some? && sd.v.JStr? && (sd.v.s == U("buy") || sd.v.s == U("sell"));
  var r1 := if sd.None? then [U("side: REFUSED_INPUT_MISSING")] else if !sideOk then [U("side: REFUSED_INPUT_NOT_ALLOWED")] else [];
  var bs := Own(pp, U("amount_basis"));
  var basis := if bs.None? then AText(U("unrounded_average")) else if bs.v.JStr? && (bs.v.s == U("unrounded_average") || bs.v.s == U("rounded_average_dp")) then AText(bs.v.s) else NoText;
  var r2 := if bs.Some? && basis.NoText? then [U("amount_basis: REFUSED_INPUT_NOT_ALLOWED")] else [];
  var dv := Own(pp, U("average_price_dp"));
  var rounded := basis == AText(U("rounded_average_dp"));
  var unr := basis == AText(U("unrounded_average"));
  var dpOk := dv.Some? && SafeInt(dv.v) && 0 <= dv.v.r.Floor <= 8;
  var r3 := if rounded then (if dv.None? then [U("average_price_dp: REFUSED_INPUT_MISSING")] else if !SafeInt(dv.v) then [U("average_price_dp: REFUSED_INPUT_NOT_INTEGER")]
              else if !dpOk then [U("average_price_dp: REFUSED_INPUT_OUT_OF_RANGE")] else [])
            else if unr && dv.Some? then [U("average_price_dp: REFUSED_INPUT_NOT_APPLICABLE")] else [];
  var dp := if rounded && dpOk then AnInt(dv.v.r.Floor) else NoInt;
  var ru := Own(pp, U("residual_handling"));
  var ruleOk := ru.Some? && ru.v.JStr? && (ru.v.s == U("assign_largest") || ru.v.s == U("report_unallocated"));
  var rule := if ru.None? then (if unr then AText(U("assign_largest")) else NoText) else if ruleOk then AText(ru.v.s) else NoText;
  var r4 := if ru.None? then (if rounded then [U("residual_handling: REFUSED_INPUT_MISSING")] else []) else if !ruleOk then [U("residual_handling: REFUSED_INPUT_NOT_ALLOWED")] else [];
  var fv := Own(pp, U("fills"));
  var fr := if fv.Some? && fv.v.JArr? && 1 <= |fv.v.a| <= MAX_FILLS then FillsLoop(fv.v.a, 0, cur, FR([], [], true)) else FR([], [], false);
  var r5 := if fv.None? then [U("fills: REFUSED_INPUT_MISSING")] else if !fv.v.JArr? then [U("fills: REFUSED_INPUT_WRONG_TYPE")] else if |fv.v.a| < 1 then [U("fills: REFUSED_INPUT_EMPTY")]
            else if |fv.v.a| > MAX_FILLS then [U("fills: REFUSED_INPUT_TOO_MANY")] else fr.refs;
  var fills := if fv.Some? && fv.v.JArr? && 1 <= |fv.v.a| <= MAX_FILLS && fr.ok then Just(fr.parsed) else Nothing;
  var av := Own(pp, U("allocations"));
  var ar := if av.Some? && av.v.JArr? && 1 <= |av.v.a| <= MAX_ACCOUNTS then AllocLoop(av.v.a, 0, AR([], [], [], true)) else AR([], [], [], false);
  var r6 := if av.None? then [U("allocations: REFUSED_INPUT_MISSING")] else if !av.v.JArr? then [U("allocations: REFUSED_INPUT_WRONG_TYPE")] else if |av.v.a| < 1 then [U("allocations: REFUSED_INPUT_EMPTY")]
            else if |av.v.a| > MAX_ACCOUNTS then [U("allocations: REFUSED_INPUT_TOO_MANY")] else ar.refs;
  var allocs := if av.Some? && av.v.JArr? && 1 <= |av.v.a| <= MAX_ACCOUNTS && ar.ok then Just(ar.parsed) else Nothing;
  var r7 := if fills.Just? && allocs.Just? then (if SumQ(fills.x) > SAFE then [U("fills: REFUSED_INPUT_UNSAFE_TOTAL")] else if SumS(allocs.x) != SumQ(fills.x) then [U("allocations: REFUSED_INPUT_SHARES_MISMATCH")] else []) else [];
  (r0 + r1 + r2 + r3 + r4 + r5 + r6 + r7, V(currency, mc, if sideOk then AText(sd.v.s) else NoText, basis, dp, rule, fills, allocs))
}

// ---- the allocation ----
function HalfUp(num: int, den: int): int requires den > 0 { (2 * num + den) / (2 * den) }
function FmtFixed(v: nat, dp: nat): seq<int> {
  if dp == 0 then IntStr(v) else var s := IntStr(v); var t := if |s| < dp + 1 then seq(dp + 1 - |s|, _ => 48) + s else s; t[..|t| - dp] + U(".") + t[|t| - dp..]
}
function Notional(fs: seq<(int, int)>): int decreases |fs| { if |fs| == 0 then 0 else Notional(fs[..|fs| - 1]) + fs[|fs| - 1].1 * fs[|fs| - 1].0 }
by method { var t := 0; for i := 0 to |fs| invariant t == Notional(fs[..i]) { assert fs[..i + 1][..i] == fs[..i]; t := t + fs[i].1 * fs[i].0; } assert fs[..|fs|] == fs; return t; }
datatype AOut = AOut(account: seq<int>, shares: int, pre: int, amount: int)
function Pre(as_: seq<(seq<int>, int)>, unr: bool, notional: int, ms: int, qtot: int, ravg: int, dps: int): seq<int> requires qtot > 0 && dps > 0 decreases |as_| {
  if |as_| == 0 then [] else Pre(as_[..|as_| - 1], unr, notional, ms, qtot, ravg, dps) + [if unr then HalfUp(as_[|as_| - 1].1 * notional * ms, qtot * PRICE_SCALE) else HalfUp(as_[|as_| - 1].1 * ravg * ms, dps)]
}
function SumI(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else SumI(s[..|s| - 1]) + s[|s| - 1] }
by method { var t := 0; for i := 0 to |s| invariant t == SumI(s[..i]) { assert s[..i + 1][..i] == s[..i]; t := t + s[i]; } assert s[..|s|] == s; return t; }
function Largest(as_: seq<(seq<int>, int)>, i: nat, t: nat): nat requires t < |as_| && i <= |as_| decreases |as_| - i ensures Largest(as_, i, t) < |as_| {
  if i == |as_| then t else Largest(as_, i + 1, if as_[i].1 > as_[t].1 then i else t)
}
function Abs(x: int): int { if x < 0 then -x else x }

datatype Out = Out(currency: MText, exp: MInt, side: MText, lbl: MText, basis: MText, dp: MInt, rule: MText, totalShares: MInt, totalMinor: MInt,
                   avg: MText, ravg: MText, allocs: seq<AOut>, residual: MInt, resAcct: MText, unalloc: MInt, identity: MBool, overall: seq<int>,
                   refusals: seq<seq<int>>, warnings: seq<seq<int>>, note: seq<int>)
function Refused(v: V, refs: seq<seq<int>>): Out {
  Out(v.currency, v.exp, v.side, if v.side.NoText? then NoText else if v.side.t == U("buy") then AText(U("cost")) else AText(U("proceeds")), v.basis, v.dp, v.rule,
      NoInt, NoInt, NoText, NoText, [], NoInt, NoText, NoInt, NoBool, U("INPUT_REFUSED"), refs, if |refs| > 0 then [U("INPUT_REFUSED")] else [], NOTE)
}
const V0: V := V(NoText, NoInt, NoText, NoText, NoInt, NoText, Nothing, Nothing)
opaque function Compute(pp: Opt): Out { Compute0(pp) }
function Compute0(pp: Opt): Out {
  if pp.None? || !pp.v.JObj? then Refused(V0, [U("policy_parameters: REFUSED_INPUT_WRONG_TYPE")])
  else
    var h := HR(pp.v, U("policy_parameters"), 1, 0);
    if h.Hit? then Refused(V0, [h.msg])
    else
      var r := Validate(pp.v);
      Finish(r.0, r.1)
}

predicate Ready(refs: seq<seq<int>>, v: V) {
  |refs| == 0 && v.fills.Just? && v.allocs.Just? && v.exp.AnInt? && v.exp.n >= 0 && v.basis.AText? && v.side.AText? && SumQ(v.fills.x) > 0
}
predicate Unsafe(totalMinor: int, residual: int, pre: seq<int>) { totalMinor > SAFE || Abs(residual) > SAFE || (exists k :: 0 <= k < |pre| && pre[k] + Abs(residual) > SAFE) }
datatype Calc = Calc(notional: int, qtot: int, ms: int, totalMinor: int, avg8: int, unr: bool, dps: int, ravg: int, pre: seq<int>, residual: int, unsafe: bool)
function Calculate(v: V): Calc requires v.fills.Just? && v.allocs.Just? && v.exp.AnInt? && v.exp.n >= 0 && v.basis.AText? && SumQ(v.fills.x) > 0 {
  var fs := v.fills.x; var as_ := v.allocs.x;
  var ms := Pow10(v.exp.n); var notional := Notional(fs); var qtot := SumQ(fs);
  var totalMinor := HalfUp(notional * ms, PRICE_SCALE);
  var avg8 := HalfUp(notional, qtot);
  var unr := v.basis.t == U("unrounded_average");
  var dps := if !unr && v.dp.AnInt? && v.dp.n >= 0 then Pow10(v.dp.n) else 1;
  var ravg := if !unr then HalfUp(notional * dps, qtot * PRICE_SCALE) else 0;
  var pre := Pre(as_, unr, notional, ms, qtot, ravg, dps);
  var residual := totalMinor - SumI(pre);
  Calc(notional, qtot, ms, totalMinor, avg8, unr, dps, ravg, pre, residual, Unsafe(totalMinor, residual, pre))
}
function Target(v: V): int requires v.allocs.Just? { if v.rule == AText(U("assign_largest")) && |v.allocs.x| > 0 then Largest(v.allocs.x, 1, 0) else -1 }
function Outs(as_: seq<(seq<int>, int)>, pre: seq<int>, target: int, residual: int): seq<AOut> {
  seq(|as_|, i requires 0 <= i < |as_| => AOut(as_[i].0, as_[i].1, if i < |pre| then pre[i] else 0, if i < |pre| then (if i == target then pre[i] + residual else pre[i]) else 0))
}
predicate Negative(outs: seq<AOut>) { exists i :: 0 <= i < |outs| && outs[i].amount < 0 }
function Warns(residual: int, asg: bool, negative: bool, identity: bool): seq<seq<int>> {
  (if residual != 0 && asg then [U("RESIDUAL_ASSIGNED")] else []) + (if residual != 0 && !asg then [U("RESIDUAL_UNALLOCATED")] else [])
  + (if negative then [U("ACCOUNT_AMOUNT_NEGATIVE")] else []) + (if !identity then [U("IDENTITY_FAILED")] else [])
}
function Build(v: V, c: Calc): Out requires v.allocs.Just? && v.side.AText? {
  var as_ := v.allocs.x;
  var target := Target(v);
  var outs := Outs(as_, c.pre, target, c.residual);
  var sumFinal := SumI(seq(|outs|, i requires 0 <= i < |outs| => outs[i].amount));
  var unalloc := if target == -1 then c.residual else 0;
  var identity := sumFinal + unalloc == c.totalMinor;
  var warns := Warns(c.residual, target != -1, Negative(outs), identity);
  Out(v.currency, v.exp, v.side, if v.side.t == U("buy") then AText(U("cost")) else AText(U("proceeds")), v.basis, v.dp, v.rule, AnInt(c.qtot), AnInt(c.totalMinor),
      AText(FmtFixed(if c.avg8 >= 0 then c.avg8 else 0, 8)), if c.unr then NoText else AText(FmtFixed(if c.ravg >= 0 then c.ravg else 0, if v.dp.AnInt? && v.dp.n >= 0 then v.dp.n else 0)),
      outs, AnInt(c.residual), if target == -1 then NoText else AText(as_[target].0), AnInt(unalloc), ABool(identity), U("ALLOCATION_COMPUTED"), [], warns, NOTE)
}
function Finish(refs: seq<seq<int>>, v: V): Out {
  if !Ready(refs, v) then Refused(v, refs)
  else var c := Calculate(v); if c.unsafe then Refused(v, [U("fills: REFUSED_INPUT_AMOUNT_UNSAFE")]) else Build(v, c)
}

lemma HA(pp: Opt)
  ensures var o := Compute(pp); (o.overall == U("ALLOCATION_COMPUTED") || o.overall == U("INPUT_REFUSED")) && (SComputed(o) <==> |o.refusals| == 0)
  ensures var o := Compute(pp); !SComputed(o) ==> o.warnings == [U("INPUT_REFUSED")] && o.allocs == [] && o.totalShares.NoInt? && o.totalMinor.NoInt? && o.residual.NoInt? && o.unalloc.NoInt? && o.identity.NoBool? && o.avg.NoText? && o.ravg.NoText? && o.resAcct.NoText?
  ensures var o := Compute(pp); !(pp.Some? && pp.v.JObj?) ==> o.refusals == [U("policy_parameters: REFUSED_INPUT_WRONG_TYPE")] && o.currency.NoText? && o.side.NoText? && o.basis.NoText?
  ensures var o := Compute(pp); (o.lbl.NoText? <==> o.side.NoText?) && (o.side == AText(U("buy")) ==> o.lbl == AText(U("cost"))) && (o.side == AText(U("sell")) ==> o.lbl == AText(U("proceeds"))) && (o.side.AText? ==> SGet(pp, U("side")) == Some(JStr(o.side.t)))
  ensures var o := Compute(pp); (o.currency.NoText? <==> o.exp.NoInt?) && (o.currency.AText? ==> SGet(pp, U("currency")) == Some(JStr(o.currency.t)) && (o.exp.n == 0 || o.exp.n == 2 || o.exp.n == 3 || o.exp.n == 4))
{
  reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();
  ResIs(pp); RefusedFacts(pp); ShapeFacts(pp);
}

lemma HB(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.currency.AText? && o.side.AText? && o.basis.AText? && o.rule.AText? && (o.dp.AnInt? <==> o.basis == AText(U("rounded_average_dp"))) && (o.ravg.AText? <==> o.dp.AnInt?) && (o.dp.AnInt? ==> 0 <= o.dp.n <= 8)
  ensures var o := Compute(pp); SComputed(o) ==> (o.resAcct.AText? <==> o.rule == AText(U("assign_largest"))) && (o.resAcct.AText? ==> o.unalloc == AnInt(0)) && (o.resAcct.NoText? ==> o.unalloc == o.residual)
  ensures var o := Compute(pp); SComputed(o) ==> o.avg.AText? && SDec(o.avg.t, 8) && (o.ravg.AText? && o.dp.AnInt? ==> SDec(o.ravg.t, o.dp.n))
{
  reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();
  ResIs(pp); GroupB(pp);
}

lemma HC(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.totalShares.AnInt? && |o.allocs| >= 1 && o.totalShares.n == SSumShares(o.allocs) && o.totalShares.n == SQty(SList(pp, U("fills"))) && o.totalShares.n >= |o.allocs|
  ensures var o := Compute(pp); SComputed(o) ==> o.totalMinor.AnInt? && o.residual.AnInt? && o.unalloc.AnInt? && SSumAmt(o.allocs) + o.unalloc.n == o.totalMinor.n && o.identity == ABool(true)
  ensures var o := Compute(pp); SComputed(o) ==> o.residual.AnInt? && o.totalMinor.AnInt? && o.residual.n == o.totalMinor.n - SSumPre(o.allocs) && -9007199254740991 <= o.residual.n <= 9007199254740991 && 0 <= o.totalMinor.n <= 9007199254740991
  ensures var o := Compute(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> o.residual.AnInt? && o.allocs[k].amount == o.allocs[k].pre + (if o.resAcct == AText(o.allocs[k].account) then o.residual.n else 0) && o.allocs[k].shares >= 1 && o.allocs[k].pre >= 0
  ensures var o := Compute(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> -9007199254740991 <= o.allocs[k].amount <= 9007199254740991 && o.allocs[k].pre <= 9007199254740991
{
  reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();
  ResIs(pp); GroupC(pp);
}

lemma HD(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> |o.allocs| == |SList(pp, U("allocations"))| && forall k :: 0 <= k < |o.allocs| ==> SField(SList(pp, U("allocations"))[k], U("account")) == Some(JStr(o.allocs[k].account)) && SField(SList(pp, U("allocations"))[k], U("shares")) == Some(JNum(o.allocs[k].shares as real))
  ensures var o := Compute(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> SAcct(o.allocs[k].account) && forall j :: 0 <= j < k ==> o.allocs[j].account != o.allocs[k].account
{
  reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();
  ResIs(pp); GroupD(pp);
}

lemma HE(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.resAcct.AText? ==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].account == o.resAcct.t && (forall j :: 0 <= j < |o.allocs| ==> o.allocs[j].shares <= o.allocs[k].shares) && (forall j :: 0 <= j < k ==> o.allocs[j].shares < o.allocs[k].shares)
  ensures var o := Compute(pp); SComputed(o) ==> o.residual.AnInt? && (SHas(o.warnings, U("RESIDUAL_ASSIGNED")) <==> o.residual.n != 0 && o.resAcct.AText?) && (SHas(o.warnings, U("RESIDUAL_UNALLOCATED")) <==> o.residual.n != 0 && o.resAcct.NoText?)
  ensures var o := Compute(pp); SComputed(o) ==> (SHas(o.warnings, U("ACCOUNT_AMOUNT_NEGATIVE")) <==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].amount < 0) && !SHas(o.warnings, U("IDENTITY_FAILED")) && !SHas(o.warnings, U("INPUT_REFUSED")) && |o.warnings| <= 2
{
  reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();
  ResIs(pp); GroupE1(pp); GroupE2(pp);
}

lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); (o.overall == U("ALLOCATION_COMPUTED") || o.overall == U("INPUT_REFUSED")) && (SComputed(o) <==> |o.refusals| == 0)
{
  HA(pp);
}

lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); !SComputed(o) ==> o.warnings == [U("INPUT_REFUSED")] && o.allocs == [] && o.totalShares.NoInt? && o.totalMinor.NoInt? && o.residual.NoInt? && o.unalloc.NoInt? && o.identity.NoBool? && o.avg.NoText? && o.ravg.NoText? && o.resAcct.NoText?
{
  HA(pp);
}

lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); !(pp.Some? && pp.v.JObj?) ==> o.refusals == [U("policy_parameters: REFUSED_INPUT_WRONG_TYPE")] && o.currency.NoText? && o.side.NoText? && o.basis.NoText?
{
  HA(pp);
}

lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); (o.lbl.NoText? <==> o.side.NoText?) && (o.side == AText(U("buy")) ==> o.lbl == AText(U("cost"))) && (o.side == AText(U("sell")) ==> o.lbl == AText(U("proceeds"))) && (o.side.AText? ==> SGet(pp, U("side")) == Some(JStr(o.side.t)))
{
  HA(pp);
}

lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); (o.currency.NoText? <==> o.exp.NoInt?) && (o.currency.AText? ==> SGet(pp, U("currency")) == Some(JStr(o.currency.t)) && (o.exp.n == 0 || o.exp.n == 2 || o.exp.n == 3 || o.exp.n == 4))
{
  HA(pp);
}

lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.currency.AText? && o.side.AText? && o.basis.AText? && o.rule.AText? && (o.dp.AnInt? <==> o.basis == AText(U("rounded_average_dp"))) && (o.ravg.AText? <==> o.dp.AnInt?) && (o.dp.AnInt? ==> 0 <= o.dp.n <= 8)
{
  HB(pp);
}

lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> (o.resAcct.AText? <==> o.rule == AText(U("assign_largest"))) && (o.resAcct.AText? ==> o.unalloc == AnInt(0)) && (o.resAcct.NoText? ==> o.unalloc == o.residual)
{
  HB(pp);
}

lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.avg.AText? && SDec(o.avg.t, 8) && (o.ravg.AText? && o.dp.AnInt? ==> SDec(o.ravg.t, o.dp.n))
{
  HB(pp);
}

lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.totalShares.AnInt? && |o.allocs| >= 1 && o.totalShares.n == SSumShares(o.allocs) && o.totalShares.n == SQty(SList(pp, U("fills"))) && o.totalShares.n >= |o.allocs|
{
  HC(pp);
}

lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.totalMinor.AnInt? && o.residual.AnInt? && o.unalloc.AnInt? && SSumAmt(o.allocs) + o.unalloc.n == o.totalMinor.n && o.identity == ABool(true)
{
  HC(pp);
}

lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.residual.AnInt? && o.totalMinor.AnInt? && o.residual.n == o.totalMinor.n - SSumPre(o.allocs) && -9007199254740991 <= o.residual.n <= 9007199254740991 && 0 <= o.totalMinor.n <= 9007199254740991
{
  HC(pp);
}

lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> o.residual.AnInt? && o.allocs[k].amount == o.allocs[k].pre + (if o.resAcct == AText(o.allocs[k].account) then o.residual.n else 0) && o.allocs[k].shares >= 1 && o.allocs[k].pre >= 0
{
  HC(pp);
}

lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> |o.allocs| == |SList(pp, U("allocations"))| && forall k :: 0 <= k < |o.allocs| ==> SField(SList(pp, U("allocations"))[k], U("account")) == Some(JStr(o.allocs[k].account)) && SField(SList(pp, U("allocations"))[k], U("shares")) == Some(JNum(o.allocs[k].shares as real))
{
  HD(pp);
}

lemma Fact13(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> SAcct(o.allocs[k].account) && forall j :: 0 <= j < k ==> o.allocs[j].account != o.allocs[k].account
{
  HD(pp);
}

lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.resAcct.AText? ==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].account == o.resAcct.t && (forall j :: 0 <= j < |o.allocs| ==> o.allocs[j].shares <= o.allocs[k].shares) && (forall j :: 0 <= j < k ==> o.allocs[j].shares < o.allocs[k].shares)
{
  HE(pp);
}

lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> o.residual.AnInt? && (SHas(o.warnings, U("RESIDUAL_ASSIGNED")) <==> o.residual.n != 0 && o.resAcct.AText?) && (SHas(o.warnings, U("RESIDUAL_UNALLOCATED")) <==> o.residual.n != 0 && o.resAcct.NoText?)
{
  HE(pp);
}

lemma Fact16(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> (SHas(o.warnings, U("ACCOUNT_AMOUNT_NEGATIVE")) <==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].amount < 0) && !SHas(o.warnings, U("IDENTITY_FAILED")) && !SHas(o.warnings, U("INPUT_REFUSED")) && |o.warnings| <= 2
{
  HE(pp);
}

lemma Fact17(pp: Opt)
  ensures var o := Compute(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> -9007199254740991 <= o.allocs[k].amount <= 9007199254740991 && o.allocs[k].pre <= 9007199254740991
{
  HC(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures (o.overall == U("ALLOCATION_COMPUTED") || o.overall == U("INPUT_REFUSED")) && (SComputed(o) <==> |o.refusals| == 0)
  ensures !SComputed(o) ==> o.warnings == [U("INPUT_REFUSED")] && o.allocs == [] && o.totalShares.NoInt? && o.totalMinor.NoInt? && o.residual.NoInt? && o.unalloc.NoInt? && o.identity.NoBool? && o.avg.NoText? && o.ravg.NoText? && o.resAcct.NoText?
  ensures !(pp.Some? && pp.v.JObj?) ==> o.refusals == [U("policy_parameters: REFUSED_INPUT_WRONG_TYPE")] && o.currency.NoText? && o.side.NoText? && o.basis.NoText?
  ensures (o.lbl.NoText? <==> o.side.NoText?) && (o.side == AText(U("buy")) ==> o.lbl == AText(U("cost"))) && (o.side == AText(U("sell")) ==> o.lbl == AText(U("proceeds"))) && (o.side.AText? ==> SGet(pp, U("side")) == Some(JStr(o.side.t)))
  ensures (o.currency.NoText? <==> o.exp.NoInt?) && (o.currency.AText? ==> SGet(pp, U("currency")) == Some(JStr(o.currency.t)) && (o.exp.n == 0 || o.exp.n == 2 || o.exp.n == 3 || o.exp.n == 4))
  ensures SComputed(o) ==> o.currency.AText? && o.side.AText? && o.basis.AText? && o.rule.AText? && (o.dp.AnInt? <==> o.basis == AText(U("rounded_average_dp"))) && (o.ravg.AText? <==> o.dp.AnInt?) && (o.dp.AnInt? ==> 0 <= o.dp.n <= 8)
  ensures SComputed(o) ==> (o.resAcct.AText? <==> o.rule == AText(U("assign_largest"))) && (o.resAcct.AText? ==> o.unalloc == AnInt(0)) && (o.resAcct.NoText? ==> o.unalloc == o.residual)
  ensures SComputed(o) ==> o.avg.AText? && SDec(o.avg.t, 8) && (o.ravg.AText? && o.dp.AnInt? ==> SDec(o.ravg.t, o.dp.n))
  ensures SComputed(o) ==> o.totalShares.AnInt? && |o.allocs| >= 1 && o.totalShares.n == SSumShares(o.allocs) && o.totalShares.n == SQty(SList(pp, U("fills"))) && o.totalShares.n >= |o.allocs|
  ensures SComputed(o) ==> o.totalMinor.AnInt? && o.residual.AnInt? && o.unalloc.AnInt? && SSumAmt(o.allocs) + o.unalloc.n == o.totalMinor.n && o.identity == ABool(true)
  ensures SComputed(o) ==> o.residual.AnInt? && o.totalMinor.AnInt? && o.residual.n == o.totalMinor.n - SSumPre(o.allocs) && -9007199254740991 <= o.residual.n <= 9007199254740991 && 0 <= o.totalMinor.n <= 9007199254740991
  ensures SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> o.residual.AnInt? && o.allocs[k].amount == o.allocs[k].pre + (if o.resAcct == AText(o.allocs[k].account) then o.residual.n else 0) && o.allocs[k].shares >= 1 && o.allocs[k].pre >= 0
  ensures SComputed(o) ==> |o.allocs| == |SList(pp, U("allocations"))| && forall k :: 0 <= k < |o.allocs| ==> SField(SList(pp, U("allocations"))[k], U("account")) == Some(JStr(o.allocs[k].account)) && SField(SList(pp, U("allocations"))[k], U("shares")) == Some(JNum(o.allocs[k].shares as real))
  ensures SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> SAcct(o.allocs[k].account) && forall j :: 0 <= j < k ==> o.allocs[j].account != o.allocs[k].account
  ensures SComputed(o) ==> o.resAcct.AText? ==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].account == o.resAcct.t && (forall j :: 0 <= j < |o.allocs| ==> o.allocs[j].shares <= o.allocs[k].shares) && (forall j :: 0 <= j < k ==> o.allocs[j].shares < o.allocs[k].shares)
  ensures SComputed(o) ==> o.residual.AnInt? && (SHas(o.warnings, U("RESIDUAL_ASSIGNED")) <==> o.residual.n != 0 && o.resAcct.AText?) && (SHas(o.warnings, U("RESIDUAL_UNALLOCATED")) <==> o.residual.n != 0 && o.resAcct.NoText?)
  ensures SComputed(o) ==> (SHas(o.warnings, U("ACCOUNT_AMOUNT_NEGATIVE")) <==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].amount < 0) && !SHas(o.warnings, U("IDENTITY_FAILED")) && !SHas(o.warnings, U("INPUT_REFUSED")) && |o.warnings| <= 2
  ensures SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> -9007199254740991 <= o.allocs[k].amount <= 9007199254740991 && o.allocs[k].pre <= 9007199254740991
{
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  Fact11(pp);
  Fact12(pp);
  Fact13(pp);
  Fact14(pp);
  Fact15(pp);
  Fact16(pp);
  Fact17(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert (o.overall == U("ALLOCATION_COMPUTED") || o.overall == U("INPUT_REFUSED")) && (SComputed(o) <==> |o.refusals| == 0);
  assert !SComputed(o) ==> o.warnings == [U("INPUT_REFUSED")] && o.allocs == [] && o.totalShares.NoInt? && o.totalMinor.NoInt? && o.residual.NoInt? && o.unalloc.NoInt? && o.identity.NoBool? && o.avg.NoText? && o.ravg.NoText? && o.resAcct.NoText?;
  assert !(pp.Some? && pp.v.JObj?) ==> o.refusals == [U("policy_parameters: REFUSED_INPUT_WRONG_TYPE")] && o.currency.NoText? && o.side.NoText? && o.basis.NoText?;
  assert (o.lbl.NoText? <==> o.side.NoText?) && (o.side == AText(U("buy")) ==> o.lbl == AText(U("cost"))) && (o.side == AText(U("sell")) ==> o.lbl == AText(U("proceeds"))) && (o.side.AText? ==> SGet(pp, U("side")) == Some(JStr(o.side.t)));
  assert (o.currency.NoText? <==> o.exp.NoInt?) && (o.currency.AText? ==> SGet(pp, U("currency")) == Some(JStr(o.currency.t)) && (o.exp.n == 0 || o.exp.n == 2 || o.exp.n == 3 || o.exp.n == 4));
  assert SComputed(o) ==> o.currency.AText? && o.side.AText? && o.basis.AText? && o.rule.AText? && (o.dp.AnInt? <==> o.basis == AText(U("rounded_average_dp"))) && (o.ravg.AText? <==> o.dp.AnInt?) && (o.dp.AnInt? ==> 0 <= o.dp.n <= 8);
  assert SComputed(o) ==> (o.resAcct.AText? <==> o.rule == AText(U("assign_largest"))) && (o.resAcct.AText? ==> o.unalloc == AnInt(0)) && (o.resAcct.NoText? ==> o.unalloc == o.residual);
  assert SComputed(o) ==> o.avg.AText? && SDec(o.avg.t, 8) && (o.ravg.AText? && o.dp.AnInt? ==> SDec(o.ravg.t, o.dp.n));
  assert SComputed(o) ==> o.totalShares.AnInt? && |o.allocs| >= 1 && o.totalShares.n == SSumShares(o.allocs) && o.totalShares.n == SQty(SList(pp, U("fills"))) && o.totalShares.n >= |o.allocs|;
  assert SComputed(o) ==> o.totalMinor.AnInt? && o.residual.AnInt? && o.unalloc.AnInt? && SSumAmt(o.allocs) + o.unalloc.n == o.totalMinor.n && o.identity == ABool(true);
  assert SComputed(o) ==> o.residual.AnInt? && o.totalMinor.AnInt? && o.residual.n == o.totalMinor.n - SSumPre(o.allocs) && -9007199254740991 <= o.residual.n <= 9007199254740991 && 0 <= o.totalMinor.n <= 9007199254740991;
  assert SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> o.residual.AnInt? && o.allocs[k].amount == o.allocs[k].pre + (if o.resAcct == AText(o.allocs[k].account) then o.residual.n else 0) && o.allocs[k].shares >= 1 && o.allocs[k].pre >= 0;
  assert SComputed(o) ==> |o.allocs| == |SList(pp, U("allocations"))| && forall k :: 0 <= k < |o.allocs| ==> SField(SList(pp, U("allocations"))[k], U("account")) == Some(JStr(o.allocs[k].account)) && SField(SList(pp, U("allocations"))[k], U("shares")) == Some(JNum(o.allocs[k].shares as real));
  assert SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> SAcct(o.allocs[k].account) && forall j :: 0 <= j < k ==> o.allocs[j].account != o.allocs[k].account;
  assert SComputed(o) ==> o.resAcct.AText? ==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].account == o.resAcct.t && (forall j :: 0 <= j < |o.allocs| ==> o.allocs[j].shares <= o.allocs[k].shares) && (forall j :: 0 <= j < k ==> o.allocs[j].shares < o.allocs[k].shares);
  assert SComputed(o) ==> o.residual.AnInt? && (SHas(o.warnings, U("RESIDUAL_ASSIGNED")) <==> o.residual.n != 0 && o.resAcct.AText?) && (SHas(o.warnings, U("RESIDUAL_UNALLOCATED")) <==> o.residual.n != 0 && o.resAcct.NoText?);
  assert SComputed(o) ==> (SHas(o.warnings, U("ACCOUNT_AMOUNT_NEGATIVE")) <==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].amount < 0) && !SHas(o.warnings, U("IDENTITY_FAILED")) && !SHas(o.warnings, U("INPUT_REFUSED")) && |o.warnings| <= 2;
  assert SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> -9007199254740991 <= o.allocs[k].amount <= 9007199254740991 && o.allocs[k].pre <= 9007199254740991;
}

// ---- Specification helpers (separate from the model's functions) ----
// A member of an object, read on its own; a member that is null counts as absent.
opaque function SLook(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[|ps| - 1].0 == key && SLook(ps[..|ps| - 1], key).None? then Some(ps[|ps| - 1].1) else SLook(ps[..|ps| - 1], key) }
opaque function SGet(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then var v := SLook(pp.v.o, key); if v == Some(JNull) then None else v else None }
opaque function SList(pp: Opt, key: seq<int>): seq<J> { var v := SGet(pp, key); if v.Some? && v.v.JArr? then v.v.a else [] }
opaque function SField(x: J, key: seq<int>): Opt { if x.JObj? then SLook(x.o, key) else None }
// The sum of the input fills' quantities.
opaque function SQty(fs: seq<J>): int decreases |fs| {
  if |fs| == 0 then 0 else SQty(fs[..|fs| - 1]) + (var q := SField(fs[|fs| - 1], U("quantity_shares")); if q.Some? && q.v.JNum? then q.v.r.Floor else 0)
}
opaque function SSumShares(a: seq<AOut>): int decreases |a| { if |a| == 0 then 0 else SSumShares(a[..|a| - 1]) + a[|a| - 1].shares }
opaque function SSumAmt(a: seq<AOut>): int decreases |a| { if |a| == 0 then 0 else SSumAmt(a[..|a| - 1]) + a[|a| - 1].amount }
opaque function SSumPre(a: seq<AOut>): int decreases |a| { if |a| == 0 then 0 else SSumPre(a[..|a| - 1]) + a[|a| - 1].pre }
opaque predicate SAcct(s: seq<int>) {
  1 <= |s| <= 64 && forall i :: 0 <= i < |s| ==> (65 <= s[i] <= 90) || (97 <= s[i] <= 122) || (48 <= s[i] <= 57) || s[i] == 46 || s[i] == 95 || s[i] == 58 || s[i] == 45
}
opaque predicate SComputed(o: Out) { o.overall == U("ALLOCATION_COMPUTED") }
opaque predicate SHas(ws: seq<seq<int>>, w: seq<int>) { exists k :: 0 <= k < |ws| && ws[k] == w }
// A decimal text with exactly d digits after one point (or none when d is 0), with at least one digit before it.
opaque predicate SDec(t: seq<int>, d: int) {
  if d <= 0 then |t| >= 1 && forall i :: 0 <= i < |t| ==> 48 <= t[i] <= 57
  else |t| >= d + 2 && t[|t| - d - 1] == 46 && forall i :: 0 <= i < |t| && i != |t| - d - 1 ==> 48 <= t[i] <= 57
}

// ---- Lemmas linking the specification helpers to the model ----
lemma ResIs(pp: Opt) ensures Compute(pp) == Compute0(pp) { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  reveal Compute(); }
lemma LookSnoc(ps: seq<(seq<int>, J)>, x: (seq<int>, J), key: seq<int>)
  ensures LookupPairs(ps + [x], key) == if LookupPairs(ps, key).Some? then LookupPairs(ps, key) else if x.0 == key then Some(x.1) else None
  decreases |ps|
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  if |ps| > 0 { assert (ps + [x])[1..] == ps[1..] + [x]; LookSnoc(ps[1..], x, key); } }
lemma SLookEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SLook(ps, key) == LookupPairs(ps, key) decreases |ps| { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if |ps| > 0 { var q := ps[..|ps| - 1]; SLookEq(q, key); assert ps == q + [ps[|ps| - 1]]; LookSnoc(q, ps[|ps| - 1], key); }
}
lemma SGetOwn(pp: Opt, key: seq<int>) requires pp.Some? && pp.v.JObj? ensures SGet(pp, key) == Own(pp.v, key) { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  SLookEq(pp.v.o, key); }
lemma SFieldEq(x: J, key: seq<int>) requires x.JObj? ensures SField(x, key) == LookupPairs(x.o, key) { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  SLookEq(x.o, key); }

// ---- the fills ----
ghost predicate FillGood(f: J, p: (int, int)) { f.JObj? && p.0 >= 1 && p.1 >= 1 && LookupPairs(f.o, U("quantity_shares")) == Some(JNum(p.1 as real)) }
ghost predicate FInv(fs: seq<J>, i: int, acc: FR) { acc.ok ==> |acc.parsed| == i && i <= |fs| && forall k :: 0 <= k < i ==> FillGood(fs[k], acc.parsed[k]) }
lemma PriceFacts(s: seq<int>) ensures ParsePrice(s).AnInt? ==> ParsePrice(s).n >= 1 { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  }
lemma FillsFacts(fs: seq<J>, i: nat, cur: Opt, acc: FR) requires i <= |fs| && FInv(fs, i, acc)
  ensures FInv(fs, |fs|, FillsLoop(fs, i, cur, acc)) && |FillsLoop(fs, i, cur, acc).refs| >= |acc.refs|
  ensures |FillsLoop(fs, i, cur, acc).refs| == |acc.refs| && acc.ok ==> FillsLoop(fs, i, cur, acc).ok
  decreases |fs| - i
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if i < |fs| {
    var f := fs[i]; var at := U("fills[") + IntStr(i) + U("]");
    if f.JObj? {
      var p := Own(f, U("price_per_share"));
      if p.Some? && p.v.JStr? { PriceFacts(p.v.s); }
      var q := Own(f, U("quantity_shares"));
      var price := if p.Some? && p.v.JStr? then ParsePrice(p.v.s) else NoInt;
      var fc := Own(f, U("currency"));
      var mis := fc.Some? && !StrictEq(fc, cur);
      var uk := UnknownKeys(f.o, FILL_KEYS, at);
      var r1 := if p.None? then [at + U(".price_per_share: REFUSED_INPUT_MISSING")] else if !p.v.JStr? then [at + U(".price_per_share: REFUSED_INPUT_WRONG_TYPE")]
                else if price.NoInt? then [at + U(".price_per_share: REFUSED_INPUT_FORMAT")] else [];
      var r2 := if q.None? then [at + U(".quantity_shares: REFUSED_INPUT_MISSING")] else if !PosSafe(q) then [at + U(".quantity_shares: REFUSED_INPUT_NOT_POSITIVE_INTEGER")] else [];
      var r3 := if mis then [at + U(".currency: REFUSED_INPUT_CURRENCY_MISMATCH")] else [];
      var refs := acc.refs + uk + r1 + r2 + r3;
      if price.NoInt? || !PosSafe(q) || mis {
        assert |refs| > |acc.refs|;
        FillsFacts(fs, i + 1, cur, FR(refs, acc.parsed, false));
      } else {
        var nacc := FR(refs, acc.parsed + [(price.n, q.v.r.Floor)], acc.ok && |uk| == 0);
        if nacc.ok { forall k | 0 <= k < i + 1 ensures FillGood(fs[k], nacc.parsed[k]) { if k < i { assert nacc.parsed[k] == acc.parsed[k]; } } }
        FillsFacts(fs, i + 1, cur, nacc);
      }
    } else {
      FillsFacts(fs, i + 1, cur, FR(acc.refs + [at + U(": REFUSED_INPUT_WRONG_TYPE")], acc.parsed, false));
    }
  }
}
lemma QtySum(fs: seq<J>, ps: seq<(int, int)>) requires |fs| == |ps| && forall k :: 0 <= k < |fs| ==> FillGood(fs[k], ps[k])
  ensures SumQ(ps) == SQty(fs) && SumQ(ps) >= |ps| && Notional(ps) >= 0 decreases |fs|
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if |fs| > 0 {
    var n := |fs| - 1;
    QtySum(fs[..n], ps[..n]); SFieldEq(fs[n], U("quantity_shares"));
  }
}

// ---- the allocations ----
ghost predicate AllocGood(a: J, p: (seq<int>, int)) {
  a.JObj? && p.1 >= 1 && AcctOk(p.0) && LookupPairs(a.o, U("account")) == Some(JStr(p.0)) && LookupPairs(a.o, U("shares")) == Some(JNum(p.1 as real))
}
ghost predicate AInv(as_: seq<J>, i: int, acc: AR) {
  (forall k :: 0 <= k < |acc.parsed| ==> acc.parsed[k].0 in acc.seen)
  && (acc.ok ==> |acc.parsed| == i && i <= |as_| && (forall k :: 0 <= k < i ==> AllocGood(as_[k], acc.parsed[k])) && (forall j, k :: 0 <= j < k < i ==> acc.parsed[j].0 != acc.parsed[k].0))
}
lemma AllocFacts(as_: seq<J>, i: nat, acc: AR) requires i <= |as_| && AInv(as_, i, acc)
  ensures AInv(as_, |as_|, AllocLoop(as_, i, acc)) && |AllocLoop(as_, i, acc).refs| >= |acc.refs|
  ensures |AllocLoop(as_, i, acc).refs| == |acc.refs| && acc.ok ==> AllocLoop(as_, i, acc).ok
  decreases |as_| - i
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if i < |as_| {
    var a := as_[i]; var at := U("allocations[") + IntStr(i) + U("]");
    if a.JObj? {
      var uk := UnknownKeys(a.o, ALLOC_KEYS, at);
      var ac := Own(a, U("account"));
      var r1 := if ac.None? then [at + U(".account: REFUSED_INPUT_MISSING")] else if !ac.v.JStr? then [at + U(".account: REFUSED_INPUT_WRONG_TYPE")]
                else if !AcctOk(ac.v.s) then [at + U(".account: REFUSED_INPUT_FORMAT")] else if ac.v.s in acc.seen then [at + U(".account: REFUSED_INPUT_DUPLICATE_ACCOUNT")] else [];
      var acctOk := ac.Some? && ac.v.JStr? && AcctOk(ac.v.s) && ac.v.s !in acc.seen;
      var seen := if acctOk then acc.seen + [ac.v.s] else acc.seen;
      var sh := Own(a, U("shares"));
      var r2 := if sh.None? then [at + U(".shares: REFUSED_INPUT_MISSING")] else if !PosSafe(sh) then [at + U(".shares: REFUSED_INPUT_NOT_POSITIVE_INTEGER")] else [];
      var refs := acc.refs + uk + r1 + r2;
      if !acctOk || !PosSafe(sh) {
        assert |refs| > |acc.refs|;
        AllocFacts(as_, i + 1, AR(refs, acc.parsed, seen, false));
      } else {
        var nacc := AR(refs, acc.parsed + [(ac.v.s, sh.v.r.Floor)], seen, acc.ok && |uk| == 0);
        forall k | 0 <= k < |nacc.parsed| ensures nacc.parsed[k].0 in nacc.seen { if k < |acc.parsed| { assert nacc.parsed[k] == acc.parsed[k]; } }
        if nacc.ok {
          forall k | 0 <= k < i + 1 ensures AllocGood(as_[k], nacc.parsed[k]) { if k < i { assert nacc.parsed[k] == acc.parsed[k]; } }
          forall j, k | 0 <= j < k < i + 1 ensures nacc.parsed[j].0 != nacc.parsed[k].0 {
            if k == i { assert nacc.parsed[j] == acc.parsed[j]; assert acc.parsed[j].0 in acc.seen; } else { assert nacc.parsed[j] == acc.parsed[j] && nacc.parsed[k] == acc.parsed[k]; }
          }
        }
        AllocFacts(as_, i + 1, nacc);
      }
    } else {
      AllocFacts(as_, i + 1, AR(acc.refs + [at + U(": REFUSED_INPUT_WRONG_TYPE")], acc.parsed, acc.seen, false));
    }
  }
}

// ---- validation as a whole ----
ghost predicate VOk(pp: J, v: V) requires pp.JObj? {
  v.fills.Just? && v.allocs.Just? && v.exp.AnInt? && (v.exp.n == 0 || v.exp.n == 2 || v.exp.n == 3 || v.exp.n == 4)
  && v.currency.AText? && v.side.AText? && (v.side.t == U("buy") || v.side.t == U("sell"))
  && v.basis.AText? && (v.basis.t == U("unrounded_average") || v.basis.t == U("rounded_average_dp"))
  && v.rule.AText? && (v.rule.t == U("assign_largest") || v.rule.t == U("report_unallocated"))
  && (v.dp.AnInt? <==> v.basis.t == U("rounded_average_dp")) && (v.dp.AnInt? ==> 0 <= v.dp.n <= 8)
  && (var fv := Own(pp, U("fills")); fv.Some? && fv.v.JArr? && |fv.v.a| == |v.fills.x| && (forall k :: 0 <= k < |v.fills.x| ==> FillGood(fv.v.a[k], v.fills.x[k])))
  && (var av := Own(pp, U("allocations")); (av.Some? && av.v.JArr? && |av.v.a| == |v.allocs.x| && 1 <= |av.v.a|
      && (forall k :: 0 <= k < |v.allocs.x| ==> AllocGood(av.v.a[k], v.allocs.x[k])) && (forall j, k :: 0 <= j < k < |v.allocs.x| ==> v.allocs.x[j].0 != v.allocs.x[k].0)))
  && SumS(v.allocs.x) == SumQ(v.fills.x) && SumQ(v.fills.x) <= SAFE
}
lemma MinorFacts(c: seq<int>) ensures MinorOf(c).AnInt? ==> MinorOf(c).n == 0 || MinorOf(c).n == 2 || MinorOf(c).n == 3 || MinorOf(c).n == 4 { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  }
lemma ValidFacts(pp: J) requires pp.JObj?
  ensures var (refs, v) := Validate(pp); |refs| == 0 ==> VOk(pp, v)
  ensures var (refs, v) := Validate(pp); (v.currency.NoText? <==> v.exp.NoInt?) && (v.currency.AText? ==> Own(pp, U("currency")) == Some(JStr(v.currency.t)) && (v.exp.n == 0 || v.exp.n == 2 || v.exp.n == 3 || v.exp.n == 4))
  ensures var (refs, v) := Validate(pp); v.side.AText? ==> Own(pp, U("side")) == Some(JStr(v.side.t)) && (v.side.t == U("buy") || v.side.t == U("sell"))
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  var cur := Own(pp, U("currency"));
  if cur.Some? && cur.v.JStr? { MinorFacts(cur.v.s); }
  var (refs, v) := Validate(pp);
  if |refs| == 0 {
    var fv := Own(pp, U("fills"));
    var fr := FillsLoop(fv.v.a, 0, cur, FR([], [], true));
    FillsFacts(fv.v.a, 0, cur, FR([], [], true));
    var av := Own(pp, U("allocations"));
    AllocFacts(av.v.a, 0, AR([], [], [], true));
  }
}
lemma FinishShape(refs: seq<seq<int>>, v: V) requires v.side.AText? ==> v.side.t == U("buy") || v.side.t == U("sell")
  ensures var o := Finish(refs, v); o.side == v.side && o.currency == v.currency && o.exp == v.exp
  ensures var o := Finish(refs, v); o.lbl == if v.side.NoText? then NoText else if v.side.t == U("buy") then AText(U("cost")) else AText(U("proceeds"))
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  }
lemma ShapeFacts(pp: Opt) ensures var o := Compute0(pp); !(pp.Some? && pp.v.JObj?) ==> o.refusals == [U("policy_parameters: REFUSED_INPUT_WRONG_TYPE")] && o.currency.NoText? && o.side.NoText? && o.basis.NoText?
  ensures var o := Compute0(pp); (o.lbl.NoText? <==> o.side.NoText?) && (o.side == AText(U("buy")) ==> o.lbl == AText(U("cost"))) && (o.side == AText(U("sell")) ==> o.lbl == AText(U("proceeds")))
  ensures var o := Compute0(pp); o.side.AText? ==> SGet(pp, U("side")) == Some(JStr(o.side.t))
  ensures var o := Compute0(pp); (o.currency.NoText? <==> o.exp.NoInt?) && (o.currency.AText? ==> SGet(pp, U("currency")) == Some(JStr(o.currency.t)) && (o.exp.n == 0 || o.exp.n == 2 || o.exp.n == 3 || o.exp.n == 4))
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  assert |U("buy")| == 3 && |U("sell")| == 4;
  if pp.Some? && pp.v.JObj? {
    ValidFacts(pp.v); SGetOwn(pp, U("side")); SGetOwn(pp, U("currency"));
    var r := Validate(pp.v); FinishShape(r.0, r.1);
  }
}
// ---- the allocation ----
lemma HalfUpNonneg(num: int, den: int) requires den > 0 && num >= 0 ensures HalfUp(num, den) >= 0 { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  }
lemma NotionalNonneg(fs: seq<(int, int)>) requires forall k :: 0 <= k < |fs| ==> fs[k].0 >= 1 && fs[k].1 >= 1 ensures Notional(fs) >= 0 decreases |fs| { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if |fs| > 0 { NotionalNonneg(fs[..|fs| - 1]); assert fs[|fs| - 1].1 * fs[|fs| - 1].0 >= 1; }
}
lemma PreFacts(as_: seq<(seq<int>, int)>, unr: bool, notional: int, ms: int, qtot: int, ravg: int, dps: int)
  requires qtot > 0 && dps > 0 && ms >= 1 && notional >= 0 && ravg >= 0 && forall k :: 0 <= k < |as_| ==> as_[k].1 >= 1
  ensures var p := Pre(as_, unr, notional, ms, qtot, ravg, dps); |p| == |as_| && forall k :: 0 <= k < |p| ==> p[k] >= 0
  decreases |as_|
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if |as_| > 0 {
    var x := as_[|as_| - 1];
    PreFacts(as_[..|as_| - 1], unr, notional, ms, qtot, ravg, dps);
    assert x.1 * notional >= 0; assert x.1 * notional * ms >= 0; assert x.1 * ravg >= 0; assert x.1 * ravg * ms >= 0;
    HalfUpNonneg(x.1 * notional * ms, qtot * PRICE_SCALE); HalfUpNonneg(x.1 * ravg * ms, dps);
  }
}
lemma OutsPrefix(as_: seq<(seq<int>, int)>, pre: seq<int>, t: int, res: int, n: nat) requires n <= |as_| == |pre|
  ensures Outs(as_, pre, t, res)[..n] == Outs(as_[..n], pre[..n], t, res) { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  }
lemma OutsSums(as_: seq<(seq<int>, int)>, pre: seq<int>, t: int, res: int) requires |as_| == |pre|
  ensures var o := Outs(as_, pre, t, res); SSumShares(o) == SumS(as_) && SSumPre(o) == SumI(pre) && SSumAmt(o) == SumI(pre) + (if 0 <= t < |as_| then res else 0)
  decreases |as_|
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if |as_| > 0 {
    var n := |as_| - 1; var o := Outs(as_, pre, t, res);
    OutsPrefix(as_, pre, t, res, n); OutsSums(as_[..n], pre[..n], t, res);
  }
}
lemma AmtSum(o: seq<AOut>) ensures SumI(seq(|o|, i requires 0 <= i < |o| => o[i].amount)) == SSumAmt(o) decreases |o| { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  if |o| > 0 { var s := seq(|o|, i requires 0 <= i < |o| => o[i].amount); assert s[..|o| - 1] == seq(|o| - 1, i requires 0 <= i < |o| - 1 => o[..|o| - 1][i].amount); AmtSum(o[..|o| - 1]); }
}
lemma SumSAtLeast(as_: seq<(seq<int>, int)>) requires forall k :: 0 <= k < |as_| ==> as_[k].1 >= 1 ensures SumS(as_) >= |as_| decreases |as_| { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  if |as_| > 0 { SumSAtLeast(as_[..|as_| - 1]); } }
lemma IntDigits(n: nat) ensures |IntStr(n)| >= 1 && forall i :: 0 <= i < |IntStr(n)| ==> 48 <= IntStr(n)[i] <= 57 decreases n { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  if n >= 10 { IntDigits(n / 10); } }
lemma FmtDec(v: nat, dp: nat) ensures SDec(FmtFixed(v, dp), dp) { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  IntDigits(v);
  if dp > 0 {
    var s := IntStr(v); var t := if |s| < dp + 1 then seq(dp + 1 - |s|, _ => 48) + s else s;
    assert |t| >= dp + 1 && forall i :: 0 <= i < |t| ==> 48 <= t[i] <= 57;
    var f := FmtFixed(v, dp); assert f == t[..|t| - dp] + U(".") + t[|t| - dp..];
    assert U(".") == [46];
    assert |f| == |t| + 1 && f[|f| - dp - 1] == 46;
    forall i | 0 <= i < |f| && i != |f| - dp - 1 ensures 48 <= f[i] <= 57 { if i < |t| - dp { assert f[i] == t[i]; } else { assert f[i] == t[i - 1]; } }
  }
}
lemma LargestFacts(as_: seq<(seq<int>, int)>, i: nat, t: nat) requires t < |as_| && t < i <= |as_|
  requires forall j :: 0 <= j < i ==> as_[j].1 <= as_[t].1
  requires forall j :: 0 <= j < t ==> as_[j].1 < as_[t].1
  ensures var r := Largest(as_, i, t); (forall j :: 0 <= j < |as_| ==> as_[j].1 <= as_[r].1) && (forall j :: 0 <= j < r ==> as_[j].1 < as_[r].1)
  decreases |as_| - i
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  if i < |as_| { LargestFacts(as_, i + 1, if as_[i].1 > as_[t].1 then i else t); } }

// ---- the result, in parts ----
lemma ReadyIfClean(pp: J) requires pp.JObj? ensures var r := Validate(pp); |r.0| == 0 ==> Ready(r.0, r.1) && VOk(pp, r.1) { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  ValidFacts(pp); var r := Validate(pp);
  if |r.0| == 0 { var fv := Own(pp, U("fills")); QtySum(fv.v.a, r.1.fills.x); }
}
lemma RefusedFacts(pp: Opt) ensures var o := Compute0(pp); (o.overall == U("ALLOCATION_COMPUTED") || o.overall == U("INPUT_REFUSED")) && (SComputed(o) <==> |o.refusals| == 0)
  ensures var o := Compute0(pp); !SComputed(o) ==> o.warnings == [U("INPUT_REFUSED")] && o.allocs == [] && o.totalShares.NoInt? && o.totalMinor.NoInt? && o.residual.NoInt? && o.unalloc.NoInt? && o.identity.NoBool? && o.avg.NoText? && o.ravg.NoText? && o.resAcct.NoText?
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  assert |U("ALLOCATION_COMPUTED")| == 19 && |U("INPUT_REFUSED")| == 13;
  if pp.Some? && pp.v.JObj? { ReadyIfClean(pp.v); }
}
lemma CompIs(pp: Opt) ensures SComputed(Compute0(pp)) ==> pp.Some? && pp.v.JObj? && Ready(Validate(pp.v).0, Validate(pp.v).1) && VOk(pp.v, Validate(pp.v).1)
  ensures SComputed(Compute0(pp)) ==> pp.Some? && pp.v.JObj? && Ready(Validate(pp.v).0, Validate(pp.v).1) && !Calculate(Validate(pp.v).1).unsafe && Compute0(pp) == Build(Validate(pp.v).1, Calculate(Validate(pp.v).1))
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  assert |U("ALLOCATION_COMPUTED")| == 19 && |U("INPUT_REFUSED")| == 13;
  if pp.Some? && pp.v.JObj? { ReadyIfClean(pp.v); }
}
// The facts about one computed result, from the validated values.
lemma CalcFacts(pp: J, v: V) requires pp.JObj? && VOk(pp, v) && SumQ(v.fills.x) > 0
  ensures var c := Calculate(v); c.notional >= 0 && c.ravg >= 0 && c.totalMinor >= 0 && c.qtot == SumQ(v.fills.x) && c.unr == (v.basis.t == U("unrounded_average"))
  ensures var c := Calculate(v); |c.pre| == |v.allocs.x| && (forall k :: 0 <= k < |c.pre| ==> c.pre[k] >= 0) && c.residual == c.totalMinor - SumI(c.pre)
  ensures var c := Calculate(v); !c.unsafe ==> c.totalMinor <= SAFE && -SAFE <= c.residual <= SAFE && forall k :: 0 <= k < |c.pre| ==> c.pre[k] + Abs(c.residual) <= SAFE
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  var fv := Own(pp, U("fills")); NotionalNonneg(v.fills.x);
  var c := Calculate(v);
  assert c.notional * c.ms >= 0; HalfUpNonneg(c.notional * c.ms, PRICE_SCALE);
  if !c.unr { assert c.notional * c.dps >= 0; HalfUpNonneg(c.notional * c.dps, c.qtot * PRICE_SCALE); }
  PreFacts(v.allocs.x, c.unr, c.notional, c.ms, c.qtot, c.ravg, c.dps);
  assert c.unsafe == Unsafe(c.totalMinor, c.residual, c.pre);
  if !c.unsafe {
    forall k | 0 <= k < |c.pre| ensures c.pre[k] + Abs(c.residual) <= SAFE { if c.pre[k] + Abs(c.residual) > SAFE { assert exists j :: 0 <= j < |c.pre| && c.pre[j] + Abs(c.residual) > SAFE; } }
  }
}

// ---- the clauses about a computed result ----
lemma GroupB(pp: Opt) ensures var o := Compute0(pp); SComputed(o) ==> o.currency.AText? && o.side.AText? && o.basis.AText? && o.rule.AText? && (o.dp.AnInt? <==> o.basis == AText(U("rounded_average_dp"))) && (o.ravg.AText? <==> o.dp.AnInt?) && (o.dp.AnInt? ==> 0 <= o.dp.n <= 8)
  ensures var o := Compute0(pp); SComputed(o) ==> (o.resAcct.AText? <==> o.rule == AText(U("assign_largest"))) && (o.resAcct.AText? ==> o.unalloc == AnInt(0)) && (o.resAcct.NoText? ==> o.unalloc == o.residual)
  ensures var o := Compute0(pp); SComputed(o) ==> o.avg.AText? && SDec(o.avg.t, 8) && (o.ravg.AText? && o.dp.AnInt? ==> SDec(o.ravg.t, o.dp.n))
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  CompIs(pp);
  if SComputed(Compute0(pp)) {
    var v := Validate(pp.v).1; var c := Calculate(v); CalcFacts(pp.v, v);
    assert |U("unrounded_average")| == 17 && |U("rounded_average_dp")| == 18 && |U("assign_largest")| == 14 && |U("report_unallocated")| == 18;
    FmtDec(if c.avg8 >= 0 then c.avg8 else 0, 8);
    if !c.unr { FmtDec(if c.ravg >= 0 then c.ravg else 0, v.dp.n); }
  }
}
lemma GroupC(pp: Opt) ensures var o := Compute0(pp); SComputed(o) ==> o.totalShares.AnInt? && |o.allocs| >= 1 && o.totalShares.n == SSumShares(o.allocs) && o.totalShares.n == SQty(SList(pp, U("fills"))) && o.totalShares.n >= |o.allocs|
  ensures var o := Compute0(pp); SComputed(o) ==> o.totalMinor.AnInt? && o.residual.AnInt? && o.unalloc.AnInt? && SSumAmt(o.allocs) + o.unalloc.n == o.totalMinor.n && o.identity == ABool(true)
  ensures var o := Compute0(pp); SComputed(o) ==> o.residual.AnInt? && o.totalMinor.AnInt? && o.residual.n == o.totalMinor.n - SSumPre(o.allocs) && -9007199254740991 <= o.residual.n <= 9007199254740991 && 0 <= o.totalMinor.n <= 9007199254740991
  ensures var o := Compute0(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> (o.residual.AnInt? && o.allocs[k].amount == o.allocs[k].pre + (if o.resAcct == AText(o.allocs[k].account) then o.residual.n else 0) && o.allocs[k].shares >= 1 && o.allocs[k].pre >= 0)
  ensures var o := Compute0(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> (-9007199254740991 <= o.allocs[k].amount <= 9007199254740991 && o.allocs[k].pre <= 9007199254740991)
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  CompIs(pp);
  if SComputed(Compute0(pp)) {
    var v := Validate(pp.v).1; var c := Calculate(v); CalcFacts(pp.v, v);
    var as_ := v.allocs.x; var t := Target(v); var o := Compute0(pp);
    var fv := Own(pp.v, U("fills")); QtySum(fv.v.a, v.fills.x); SGetOwn(pp, U("fills"));
    var av := Own(pp.v, U("allocations"));
    assert forall k :: 0 <= k < |as_| ==> as_[k].1 >= 1;
    SumSAtLeast(as_);
    if t != -1 { LargestFacts(as_, 1, 0); }
    assert t == -1 || 0 <= t < |as_|;
    OutsSums(as_, c.pre, t, c.residual);
    var outs := Outs(as_, c.pre, t, c.residual); AmtSum(outs);
    assert o.allocs == outs;
    forall k | 0 <= k < |outs| ensures outs[k].amount == outs[k].pre + (if o.resAcct == AText(outs[k].account) then c.residual else 0) {
      if t != -1 && k != t { assert as_[k].0 != as_[t].0 by { if k < t { assert as_[k].0 != as_[t].0; } else { assert as_[t].0 != as_[k].0; } } }
    }
  }
}
lemma GroupD(pp: Opt) ensures var o := Compute0(pp); SComputed(o) ==> |o.allocs| == |SList(pp, U("allocations"))| && forall k :: 0 <= k < |o.allocs| ==> SField(SList(pp, U("allocations"))[k], U("account")) == Some(JStr(o.allocs[k].account)) && SField(SList(pp, U("allocations"))[k], U("shares")) == Some(JNum(o.allocs[k].shares as real))
  ensures var o := Compute0(pp); SComputed(o) ==> forall k :: 0 <= k < |o.allocs| ==> SAcct(o.allocs[k].account) && forall j :: 0 <= j < k ==> o.allocs[j].account != o.allocs[k].account
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  CompIs(pp);
  if SComputed(Compute0(pp)) {
    var v := Validate(pp.v).1; var c := Calculate(v); CalcFacts(pp.v, v);
    var as_ := v.allocs.x; var o := Compute0(pp);
    var av := Own(pp.v, U("allocations")); SGetOwn(pp, U("allocations"));
    assert o.allocs == Outs(as_, c.pre, Target(v), c.residual);
    forall k | 0 <= k < |as_| ensures SField(av.v.a[k], U("account")) == Some(JStr(as_[k].0)) && SField(av.v.a[k], U("shares")) == Some(JNum(as_[k].1 as real)) {
      SFieldEq(av.v.a[k], U("account")); SFieldEq(av.v.a[k], U("shares"));
    }
  }
}
lemma HasIn(ws: seq<seq<int>>, x: seq<int>) ensures SHas(ws, x) <==> x in ws { reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec();  if x in ws { var k :| 0 <= k < |ws| && ws[k] == x; } }
lemma WarnsFacts(residual: int, asg: bool, negative: bool)
  ensures var w := Warns(residual, asg, negative, true); (SHas(w, U("RESIDUAL_ASSIGNED")) <==> residual != 0 && asg) && (SHas(w, U("RESIDUAL_UNALLOCATED")) <==> residual != 0 && !asg)
  ensures var w := Warns(residual, asg, negative, true); (SHas(w, U("ACCOUNT_AMOUNT_NEGATIVE")) <==> negative) && !SHas(w, U("IDENTITY_FAILED")) && !SHas(w, U("INPUT_REFUSED")) && |w| <= 2
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  assert |U("RESIDUAL_ASSIGNED")| == 17 && |U("RESIDUAL_UNALLOCATED")| == 20 && |U("ACCOUNT_AMOUNT_NEGATIVE")| == 23 && |U("IDENTITY_FAILED")| == 15 && |U("INPUT_REFUSED")| == 13;
  var w := Warns(residual, asg, negative, true);
  var a := if residual != 0 && asg then [U("RESIDUAL_ASSIGNED")] else [];
  var b := if residual != 0 && !asg then [U("RESIDUAL_UNALLOCATED")] else [];
  var c := if negative then [U("ACCOUNT_AMOUNT_NEGATIVE")] else [];
  assert w == a + b + c;
  assert forall x :: x in w <==> x in a || x in b || x in c;
  HasIn(w, U("RESIDUAL_ASSIGNED")); HasIn(w, U("RESIDUAL_UNALLOCATED")); HasIn(w, U("ACCOUNT_AMOUNT_NEGATIVE")); HasIn(w, U("IDENTITY_FAILED")); HasIn(w, U("INPUT_REFUSED"));
}
lemma GroupE1(pp: Opt) ensures var o := Compute0(pp); SComputed(o) ==> o.resAcct.AText? ==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].account == o.resAcct.t && (forall j :: 0 <= j < |o.allocs| ==> o.allocs[j].shares <= o.allocs[k].shares) && (forall j :: 0 <= j < k ==> o.allocs[j].shares < o.allocs[k].shares)
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  CompIs(pp);
  if SComputed(Compute0(pp)) {
    var v := Validate(pp.v).1; var c := Calculate(v); CalcFacts(pp.v, v);
    var as_ := v.allocs.x; var t := Target(v); var o := Compute0(pp);
    var outs := Outs(as_, c.pre, t, c.residual); assert o.allocs == outs;
    if t != -1 { LargestFacts(as_, 1, 0); assert outs[t].account == as_[t].0; }
  }
}
lemma GroupE2(pp: Opt) ensures var o := Compute0(pp); SComputed(o) ==> o.residual.AnInt? && (SHas(o.warnings, U("RESIDUAL_ASSIGNED")) <==> o.residual.n != 0 && o.resAcct.AText?) && (SHas(o.warnings, U("RESIDUAL_UNALLOCATED")) <==> o.residual.n != 0 && o.resAcct.NoText?)
  ensures var o := Compute0(pp); SComputed(o) ==> (SHas(o.warnings, U("ACCOUNT_AMOUNT_NEGATIVE")) <==> exists k :: 0 <= k < |o.allocs| && o.allocs[k].amount < 0) && !SHas(o.warnings, U("IDENTITY_FAILED")) && !SHas(o.warnings, U("INPUT_REFUSED")) && |o.warnings| <= 2
{ reveal SLook(), SGet(), SList(), SField(), SQty(), SSumShares(), SSumAmt(), SSumPre(), SAcct(), SComputed(), SHas(), SDec(); 
  CompIs(pp); GroupC(pp);
  if SComputed(Compute0(pp)) {
    var v := Validate(pp.v).1; var c := Calculate(v); var t := Target(v); var o := Compute0(pp);
    var outs := Outs(v.allocs.x, c.pre, t, c.residual); assert o.allocs == outs;
    assert o.identity == ABool(true);
    assert o.warnings == Warns(c.residual, t != -1, Negative(outs), true);
    WarnsFacts(c.residual, t != -1, Negative(outs));
  }
}

// ---- Witnesses: concrete inputs where the model gives a known answer ----
// Half-up rounding and the fixed-point text.
lemma WitnessRound()
  ensures HalfUp(5, 2) == 3 && HalfUp(7, 4) == 2 && HalfUp(5, 4) == 1 && HalfUp(0, 9) == 0
  ensures FmtFixed(5, 3) == U("0.005") && FmtFixed(1234, 2) == U("12.34") && FmtFixed(7, 0) == U("7")
{
  assert IntStr(5) == [53] && IntStr(7) == [55]; assert IntStr(12) == [49, 50]; assert IntStr(123) == [49, 50, 51]; assert IntStr(1234) == [49, 50, 51, 52];
  assert seq(3, _ => 48) == [48, 48, 48];
}
// The price pattern, and the account that takes the residual (the first of the largest).
lemma WitnessPrice()
  ensures ParsePrice(U("10.5")) == AnInt(1050000000) && ParsePrice(U("01.5")) == NoInt && ParsePrice(U("0")) == NoInt && ParsePrice(U("1.5")) == AnInt(150000000)
  ensures Largest([(U("a"), 2), (U("b"), 5), (U("c"), 5)], 1, 0) == 1
{
  assert U("10.5") == [49, 48, 46, 53] && Find([49, 48, 46, 53], 46) == 2;
  assert [49, 48, 46, 53][..2] == [49, 48] && [49, 48, 46, 53][3..] == [53];
  assert Digits([49]) == 1; assert [49, 48][..1] == [49]; assert Digits([49, 48]) == 10; assert Digits([53]) == 5; assert Pow10(7) == 10000000;
  assert ParsePrice(U("10.5")) == AnInt(1050000000);
  assert U("01.5") == [48, 49, 46, 53] && Find([48, 49, 46, 53], 46) == 2;
  assert U("0") == [48] && Find([48], 46) == -1 && Digits([48]) == 0;
  assert U("1.5") == [49, 46, 53] && Find([49, 46, 53], 46) == 1 && Digits([49]) == 1;
  assert [49, 46, 53][..1] == [49] && [49, 46, 53][2..] == [53];
  assert ParsePrice(U("1.5")) == AnInt(150000000);
}
