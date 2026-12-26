// Dafny model of compute() for art-772-money-primitives-demonstrator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals (each input number is a double; the driver passes its exact value). The kernel's
// money arithmetic is on BigInt, and the model's is on exact integers.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
predicate Falsy(v: J) { v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([]) }
function Mem(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }
// A member read after the kernel deletes a null member: null reads as absent.
function MemN(x: Opt, key: seq<int>): Opt { var m := Mem(x, key); if m == Some(JNull) then None else m }
predicate IsObj(x: Opt) { x.Some? && x.v.JObj? }

// ---- integers and texts ----
function IntStr(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntStr(n / 10) + [48 + n % 10] }
lemma IntStrDigits(n: nat) ensures |IntStr(n)| >= 1 && forall k :: 0 <= k < |IntStr(n)| ==> 48 <= IntStr(n)[k] <= 57 decreases n { if n >= 10 { IntStrDigits(n / 10); } }
function P10(n: nat): nat decreases n ensures P10(n) >= 1 { if n == 0 then 1 else 10 * P10(n - 1) }
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate AllDigits(s: seq<int>) { forall k :: 0 <= k < |s| ==> IsDigit(s[k]) }
function DigitsVal(s: seq<int>): nat decreases |s| { if |s| == 0 then 0 else 10 * DigitsVal(s[..|s| - 1]) + (if IsDigit(s[|s| - 1]) then s[|s| - 1] - 48 else 0) }
function Find(s: seq<int>, c: int): int decreases |s| ensures -1 <= Find(s, c) < |s| { if |s| == 0 then -1 else if s[0] == c then 0 else var k := Find(s[1..], c); if k < 0 then -1 else k + 1 }
function StripZeros(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && s[0] == 48 then StripZeros(s[1..]) else s }
function Hex4(n: int): seq<int> requires 0 <= n < 65536 {
  var h := (d: int) requires 0 <= d < 16 => if d < 10 then 48 + d else 87 + d;
  [h(n / 4096), h((n / 256) % 16), h((n / 16) % 16), h(n % 16)]
}
// JSON.stringify of a text: quotes, backslash, the short escapes, \u00XX for other control units and \uXXXX for lone surrogates.
function Esc(s: seq<int>, i: nat): seq<int> requires i <= |s| decreases |s| - i {
  if i == |s| then [] else
  var c := s[i];
  var hi := 0xD800 <= c <= 0xDBFF; var lo := 0xDC00 <= c <= 0xDFFF;
  if hi && i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF then [c, s[i + 1]] + Esc(s, i + 2)
  else
    var e := if c == 34 then U("\\\"") else if c == 92 then U("\\\\") else if c == 8 then U("\\b") else if c == 12 then U("\\f")
      else if c == 10 then U("\\n") else if c == 13 then U("\\r") else if c == 9 then U("\\t")
      else if (0 <= c < 32) || hi || lo then U("\\u") + Hex4(c) else [c];
    e + Esc(s, i + 1)
}
opaque function Quote(s: seq<int>): seq<int> { U("\"") + Esc(s, 0) + U("\"") }
predicate Upper3(s: seq<int>) { |s| == 3 && forall k :: 0 <= k < 3 ==> 65 <= s[k] <= 90 }

// ---- the money value and its operations ----
datatype Val = Val(v: int, s: nat)
datatype R<T> = Ok(x: T) | Refuse(code: seq<int>, detail: seq<int>)
const MODES: seq<seq<int>> := [U("half_up"), U("half_down"), U("half_even"), U("truncate"), U("floor"), U("ceiling")]

// /^-?\d+(\.\d+)?$/
predicate Grammar(t: seq<int>) {
  var b := if |t| > 0 && t[0] == 45 then t[1..] else t;
  var d := Find(b, 46);
  if d < 0 then |b| > 0 && AllDigits(b) else d > 0 && d + 1 < |b| && AllDigits(b[..d]) && AllDigits(b[d + 1..])
}
opaque function ParseDecimal(t: seq<int>, s: nat, trunc: bool): R<Val> {
  if !Grammar(t) then Refuse(U("REFUSED_MONEY_PARSE"), U("expected -?digits(.digits)? at scale ") + IntStr(s) + U(", got ") + Quote(t))
  else
    var neg := t[0] == 45;
    var body := if neg then t[1..] else t;
    var dot := Find(body, 46);
    var ip := if dot == -1 then body else body[..dot];
    var fp := if dot == -1 then [] else body[dot + 1..];
    if |fp| > s && !trunc then Refuse(U("REFUSED_MONEY_PRECISION"), U("input has ") + IntStr(|fp|) + U(" fractional digits, scale is ") + IntStr(s) + U("; pass {truncateExcess:true} to DECLARE truncation"))
    else
      var used := if |fp| > s then fp[..s] else fp;
      var digits := (if ip == U("0") then [] else ip) + used;
      if |StripZeros(digits)| > 38 then Refuse(U("REFUSED_MONEY_OVERFLOW"), U("value exceeds MAX_DIGITS=38 significant digits"))
      else
        var v := DigitsVal(ip + used) * P10(s - |used|);
        Ok(Val(if neg then -v else v, s))
}
predicate ModeOk(m: seq<int>) { m in MODES }
// _rescale: the value at scale sTo, with one rounding in mode when the scale drops.
opaque function Rescale(x: Val, sTo: nat, mode: seq<int>): int {
  if sTo == x.s then x.v
  else if sTo > x.s then x.v * P10(sTo - x.s)
  else
    var f := P10(x.s - sTo);
    var neg := x.v < 0;
    var av := if neg then -x.v else x.v;
    var q := av / f; var r := av % f;
    var inc := r != 0 && (if mode == U("truncate") then false else if mode == U("floor") then neg else if mode == U("ceiling") then !neg
      else if mode == U("half_up") then r * 2 >= f else if mode == U("half_down") then r * 2 > f else r * 2 > f || (r * 2 == f && q % 2 == 1));
    var out := if inc then q + 1 else q;
    if neg then -out else out
}
function TypeOf(x: Opt): seq<int> {
  if x.None? then U("undefined") else match x.v case JNull => U("object") case JBool(_) => U("boolean") case JNum(_) => U("number") case JStr(_) => U("string") case _ => U("object")
}
function Round(x: Val, places: nat, mode: Opt): R<Val> {
  if !(mode.Some? && mode.v.JStr?) then Refuse(U("REFUSED_UNKNOWN_ROUNDING_MODE"), U("round mode must be a string, got ") + TypeOf(mode))
  else if !ModeOk(mode.v.s) then Refuse(U("REFUSED_UNKNOWN_ROUNDING_MODE"), U("round mode \"") + mode.v.s + U("\" is outside the closed set {half_up, half_down, half_even, truncate, floor, ceiling}"))
  else Ok(Val(Rescale(x, places, mode.v.s), places))
}
// Largest remainder: floors of total * w / sum, then one more unit to the largest remainders, the first on a tie.
function Sum(ws: seq<int>): int decreases |ws| { if |ws| == 0 then 0 else Sum(ws[..|ws| - 1]) + ws[|ws| - 1] }
function Best(rems: seq<int>, i: nat, best: int): int requires i <= |rems| && -1 <= best < |rems| decreases |rems| - i ensures -1 <= Best(rems, i, best) < |rems| {
  if i == |rems| then best
  else if rems[i] < 0 then Best(rems, i + 1, best)
  else if best == -1 || rems[i] > rems[best] then Best(rems, i + 1, i) else Best(rems, i + 1, best)
}
function Promote(floors: seq<int>, rems: seq<int>, left: int): R<seq<int>> requires |floors| == |rems| decreases if left > 0 then left else 0 {
  if left <= 0 then Ok(floors)
  else
    var b := Best(rems, 0, -1);
    if b == -1 then Refuse(U("REFUSED_ALLOCATE_WEIGHTS"), U("internal: remainder exhausted before total was placed"))
    else Promote(floors[b := floors[b] + 1], rems[b := -1], left - 1)
}
function AllocPos(tv: nat, ws: seq<nat>): R<seq<int>> {
  var wsum := Sum(ws);
  if wsum == 0 then Refuse(U("REFUSED_ALLOCATE_WEIGHTS"), U("weight sum is zero"))
  else
    var floors := seq(|ws|, i requires 0 <= i < |ws| => (tv * ws[i]) / wsum);
    var rems := seq(|ws|, i requires 0 <= i < |ws| => tv * ws[i] - floors[i] * wsum);
    Promote(floors, rems, tv - Sum(floors))
}
opaque function Allocate(total: Val, ws: seq<nat>): R<seq<int>> {
  if total.v < 0 then
    var r := AllocPos(-total.v, ws);
    if r.Refuse? then r else Ok(seq(|r.x|, i requires 0 <= i < |r.x| => -r.x[i]))
  else AllocPos(total.v, ws)
}
// toString(value, places) at the value's own scale.
opaque function Fmt(x: Val): seq<int> {
  var av: nat := if x.v < 0 then -x.v else x.v;
  var d := IntStr(av);
  var pd := if |d| <= x.s then seq(x.s + 1 - |d|, _ => 48) + d else d;
  var out := if x.s == 0 then pd else pd[..|pd| - x.s] + U(".") + pd[|pd| - x.s..];
  (if x.v < 0 then U("-") else []) + out
}

// ---- the currency slice ----
datatype Entry = Entry(ccy: seq<int>, exp: int, hasExp: bool, status: Opt, from: Opt, to: Opt)
function EntryOf(e: J): Entry requires e.JObj? {
  var c := Mem(Some(e), U("ccy")); var x := Mem(Some(e), U("exponent"));
  Entry(if c.Some? && c.v.JStr? then c.v.s else [], if x.Some? && x.v.JNum? then x.v.r.Floor else 0, !(x.Some? && x.v == JNull),
        Mem(Some(e), U("status")), Mem(Some(e), U("valid_from")), Mem(Some(e), U("valid_to")))
}
predicate IntIn(x: Opt, lo: int, hi: int) { x.Some? && x.v.JNum? && x.v.r.Floor as real == x.v.r && lo as real <= x.v.r <= hi as real }
opaque function Slice1(sl: seq<J>, i: nat, seen: seq<seq<int>>): seq<int> requires i <= |sl| decreases |sl| - i {
  if i == |sl| then []
  else
    var e := sl[i];
    if !e.JObj? then U("currency_slice[") + IntStr(i) + U("] is not an object")
    else
      var c := Mem(Some(e), U("ccy"));
      if !(c.Some? && c.v.JStr? && Upper3(c.v.s)) then U("currency_slice[") + IntStr(i) + U("].ccy must be a 3-letter uppercase ISO 4217 code")
      else if c.v.s in seen then U("currency_slice carries duplicate code ") + c.v.s
      else
        var x := Mem(Some(e), U("exponent"));
        if !(x == Some(JNull) || IntIn(x, 0, 4)) then U("currency_slice[") + IntStr(i) + U("].exponent must be an integer 0..4 or null (no minor unit)")
        else Slice1(sl, i + 1, seen + [c.v.s])
}
// The first entry with the code, by its index.
opaque function FindCcy(sl: seq<J>, ccy: seq<int>, i: nat): int requires i <= |sl| decreases |sl| - i
  ensures -1 <= FindCcy(sl, ccy, i) < |sl| && (FindCcy(sl, ccy, i) >= 0 ==> sl[FindCcy(sl, ccy, i)].JObj?) {
  if i == |sl| then -1 else if sl[i].JObj? && Mem(Some(sl[i]), U("ccy")) == Some(JStr(ccy)) then i else FindCcy(sl, ccy, i + 1)
}

// ---- the result ----
const MAX_SLICE: int := 64
const MAX_SCALE: int := 38
const MAX_PARTS: int := 1000
const MAX_WEIGHT: int := 1000000000000000
const OK_MESSAGE: seq<int> := U("parsed at the currency exponent, rounded once with the required mode, allocated by largest remainder (parts sum exactly)")
const SCOPE: seq<int> := U("Demonstrator for the _money shared bundle: strict decimal parse at the currency exponent, one rounding with a required named mode from the closed set {half_up, half_down, half_even, truncate, floor, ceiling}, and largest-remainder allocation whose parts sum exactly. No FX, no float math, no default mode. Currency exponents are caller data (policy_parameters.currency_slice), never kernel bytes. Not a migration target: existing sealed kernels are out of scope by row fence.")
datatype Out =
  | Refused(code: seq<int>, msg: seq<int>)
  | Res(mode: seq<int>, ccy: seq<int>, exponent: nat, places: nat, status: Opt, from: Opt, to: Opt, table: MText, amount: seq<int>,
        pu: int, ru: int, weights: seq<int>, au: seq<int>, parsed: seq<int>, rounded: seq<int>, allocs: seq<seq<int>>, sum: seq<int>, trunc: bool)
  | Thrown
function Ref(code: string, detail: seq<int>): Out { RefR(U(code), detail) }
function RefR(code: seq<int>, detail: seq<int>): Out { Refused(code, code + U(": ") + detail) }
predicate SafeW(x: J) { x.JNum? && x.r.Floor as real == x.r && 0.0 <= x.r <= 1000000000000000.0 }
opaque function Compute(pp: Opt): Out { Compute0(pp) }
function Compute0(pp: Opt): Out {
  var p := if pp.None? || Falsy(pp.v) then Some(JObj([])) else pp;
  var root := MemN(p, U("currency_slice"));
  var rootObj := root.Some? && root.v.JObj?;
  var slice := if rootObj then Mem(root, U("currencies")) else root;
  var table := if rootObj then (var t := Mem(root, U("table_version")); if t.Some? && t.v.JStr? then AText(t.v.s) else NoText) else NoText;
  if !(slice.Some? && slice.v.JArr?) then Ref("REFUSED_SLICE_MALFORMED", U("currency_slice must be an array of {ccy, exponent} entries"))
  else
    var sl := slice.v.a;
    if |sl| == 0 || |sl| > 64 then Ref("REFUSED_SLICE_MALFORMED", U("currency_slice must hold 1..64 entries, got ") + IntStr(|sl|))
    else
      var bad := Slice1(sl, 0, []);
      if |bad| > 0 then Ref("REFUSED_SLICE_MALFORMED", bad)
      else
        var cc := MemN(p, U("ccy"));
        var ccy := if cc.Some? && cc.v.JStr? then cc.v.s else [];
        var k := FindCcy(sl, ccy, 0);
        if k < 0 then Ref("REFUSED_CCY_NOT_IN_SLICE", U("currency code ") + Quote(ccy) + U(" is not in the caller-supplied currency_slice - exponents are data and this kernel bakes none"))
        else
          var e := EntryOf(sl[k]);
          if !e.hasExp then Ref("REFUSED_CCY_NO_MINOR_UNIT", e.ccy + U(" has no minor unit in the supplied slice; minor-unit arithmetic is undefined"))
          else
            var pl := MemN(p, U("places"));
            if pl.Some? && !IntIn(pl, 0, 38) then Ref("REFUSED_PLACES_INVALID", U("places must be an integer 0..38"))
            else
              var exp: nat := if e.exp >= 0 then e.exp else 0;
              var places: nat := if pl.Some? then (if pl.v.r.Floor >= 0 then pl.v.r.Floor else 0) else exp;
              var am := MemN(p, U("amount"));
              var amount := if am.Some? && am.v.JStr? then am.v.s else [];
              var trunc := MemN(p, U("truncate_excess")) == Some(JBool(true));
              var parsed := ParseDecimal(amount, exp, trunc);
              if parsed.Refuse? then RefR(parsed.code, parsed.detail)
              else
                var mode := MemN(p, U("mode"));
                var rounded := Round(parsed.x, places, mode);
                if rounded.Refuse? then RefR(rounded.code, rounded.detail)
                else
                  var wj := MemN(p, U("weights"));
                  if !(wj.Some? && wj.v.JArr? && 1 <= |wj.v.a| <= 1000) then Ref("REFUSED_ALLOCATE_WEIGHTS", U("weights must be a non-empty array of at most 1000 integers"))
                  else
                    var wa := wj.v.a;
                    var wbad := FirstBadW(wa, 0);
                    if wbad >= 0 then Ref("REFUSED_ALLOCATE_WEIGHTS", U("weight[") + IntStr(wbad) + U("] must be a non-negative safe integer <= 1000000000000000"))
                    else
                      var ws: seq<nat> := seq(|wa|, i requires 0 <= i < |wa| => WInt(wa[i]));
                      var parts := Allocate(rounded.x, ws);
                      if parts.Refuse? then RefR(parts.code, parts.detail)
                      else if Sum(parts.x) != rounded.x.v then Thrown
                      else
                        Res(mode.v.s, e.ccy, exp, places, e.status, e.from, e.to, table, amount, parsed.x.v, rounded.x.v, ws, parts.x,
                            Fmt(parsed.x), Fmt(rounded.x), seq(|parts.x|, i requires 0 <= i < |parts.x| => Fmt(Val(parts.x[i], places))),
                            Fmt(Val(Sum(parts.x), places)), trunc)
}
function WInt(x: J): nat { if x.JNum? && x.r >= 0.0 then x.r.Floor else 0 }
opaque function FirstBadW(wa: seq<J>, i: nat): int requires i <= |wa| decreases |wa| - i ensures -1 <= FirstBadW(wa, i) < |wa| {
  if i == |wa| then -1 else if !SafeW(wa[i]) then i else FirstBadW(wa, i + 1)
}

lemma HA(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.au| == |o.weights| && |o.allocs| == |o.weights| && 1 <= |o.weights| <= 1000
  ensures var o := Compute(pp); o.Res? ==> SSum(o.au) == o.ru && o.sum == o.rounded
  ensures var o := Compute(pp); o.Res? ==> forall i :: 0 <= i < |o.au| ==> (o.ru >= 0 ==> o.au[i] >= 0) && (o.ru < 0 ==> o.au[i] <= 0)
{
  reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();
  ResIs(pp);
  if Compute0(pp).Res? { var o := Compute0(pp); ResParts(pp); AllocFacts(Val(o.ru, o.places), o.weights); SumEq(o.weights); SumEq(o.au); }
}

lemma HB(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> 0 <= o.exponent < o.places ==> o.ru == o.pu * SP10(o.places - o.exponent)
  ensures var o := Compute(pp); o.Res? ==> 0 <= o.places <= o.exponent ==> -SP10(o.exponent - o.places) < o.ru * SP10(o.exponent - o.places) - o.pu < SP10(o.exponent - o.places)
  ensures var o := Compute(pp); o.Res? ==> 0 <= o.places <= o.exponent ==> (o.mode == U("floor") ==> o.ru * SP10(o.exponent - o.places) <= o.pu) && (o.mode == U("ceiling") ==> o.ru * SP10(o.exponent - o.places) >= o.pu) && (o.mode == U("truncate") ==> SAbs(o.ru * SP10(o.exponent - o.places)) <= SAbs(o.pu))
  ensures var o := Compute(pp); o.Res? ==> 0 <= o.places <= o.exponent && (o.mode == U("half_up") || o.mode == U("half_down") || o.mode == U("half_even")) ==> 2 * SAbs(o.ru * SP10(o.exponent - o.places) - o.pu) <= SP10(o.exponent - o.places)
{
  reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();
  ResIs(pp);
  if Compute0(pp).Res? { var o := Compute0(pp); ResParts(pp); ResEntry(pp); RescaleFacts(Val(o.pu, o.exponent), o.places, o.mode); if o.places <= o.exponent { P10Eq(o.exponent - o.places); } else { P10Eq(o.places - o.exponent); } }
}

lemma HC(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.mode in SModes() && SGet(pp, U("mode")) == Some(JStr(o.mode))
  ensures var o := Compute(pp); o.Res? ==> SUpper3(o.ccy) && SGet(pp, U("ccy")) == Some(JStr(o.ccy)) && 0 <= o.exponent <= 4
  ensures var o := Compute(pp); o.Res? ==> 0 <= o.places <= 38 && (SGetN(pp, U("places")).None? ==> o.places == o.exponent) && (SGetN(pp, U("places")).Some? ==> SGet(pp, U("places")) == Some(JNum(o.places as real)))
  ensures var o := Compute(pp); o.Res? ==> SGet(pp, U("amount")) == Some(JStr(o.amount)) && (o.trunc <==> SGet(pp, U("truncate_excess")) == Some(JBool(true)))
  ensures var o := Compute(pp); o.Res? ==> SGet(pp, U("weights")).Some? && SGet(pp, U("weights")).v.JArr? && |SGet(pp, U("weights")).v.a| == |o.weights| && forall i :: 0 <= i < |o.weights| ==> SGet(pp, U("weights")).v.a[i] == JNum(o.weights[i] as real) && o.weights[i] <= 1000000000000000
  ensures var o := Compute(pp); o.Res? ==> o.table.AText? ==> SGet(pp, U("currency_slice")).Some? && SGet(pp, U("currency_slice")).v.JObj? && SGet(SGet(pp, U("currency_slice")), U("table_version")) == Some(JStr(o.table.t))
{
  reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();
  ResIs(pp);
  if Compute0(pp).Res? { ResParts(pp); ResEntry(pp); ResEcho(pp); ModesEq(); }
}

lemma HD(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> SShape(o.parsed, o.exponent) && SShape(o.rounded, o.places) && SShape(o.sum, o.places) && forall i :: 0 <= i < |o.allocs| ==> SShape(o.allocs[i], o.places)
  ensures var o := Compute(pp); o.Res? ==> |o.rounded| > 0 && |o.parsed| > 0 && (o.rounded[0] == 45 <==> o.ru < 0) && (o.parsed[0] == 45 <==> o.pu < 0)
{
  reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();
  ResIs(pp);
  if Compute0(pp).Res? { var o := Compute0(pp); ResParts(pp); ResEntry(pp); FmtFacts(Val(o.pu, o.exponent)); FmtFacts(Val(o.ru, o.places)); FmtFacts(Val(o.ru, o.places));
    forall i | 0 <= i < |o.allocs| ensures SShape(o.allocs[i], o.places) { FmtFacts(Val(o.au[i], o.places)); } }
}

lemma HE(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> |o.msg| >= |o.code| + 2 && o.msg[..|o.code| + 2] == o.code + U(": ")
  ensures var o := Compute(pp); !(pp.Some? && pp.v.JObj?) ==> o.Refused? && o.code == U("REFUSED_SLICE_MALFORMED") && o.msg == U("REFUSED_SLICE_MALFORMED") + U(": ") + U("currency_slice must be an array of {ccy, exponent} entries")
{
  reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();
  ResIs(pp); RefusedFacts(pp);
}

lemma HF(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.au| == |o.weights| && SSum(o.weights) > 0 && forall i :: 0 <= i < |o.au| ==> 0 <= SAbs(o.au[i]) - SQ(o.ru, o.weights[i], SSum(o.weights)) <= 1
  ensures var o := Compute(pp); o.Res? ==> |o.au| == |o.weights| ==> forall i, j :: 0 <= i < |o.au| && 0 <= j < |o.au| && SAbs(o.au[i]) > SQ(o.ru, o.weights[i], SSum(o.weights)) && SAbs(o.au[j]) == SQ(o.ru, o.weights[j], SSum(o.weights)) ==> SRm(o.ru, o.weights[i], SSum(o.weights)) > SRm(o.ru, o.weights[j], SSum(o.weights)) || (SRm(o.ru, o.weights[i], SSum(o.weights)) == SRm(o.ru, o.weights[j], SSum(o.weights)) && i < j)
{
  ResIs(pp);
  if Compute0(pp).Res? { var o := Compute0(pp); ResParts(pp); AllocExact(Val(o.ru, o.places), o.weights); SumEq(o.weights); }
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Res? ==> |o.au| == |o.weights| && |o.allocs| == |o.weights| && 1 <= |o.weights| <= 1000
  ensures o.Res? ==> SSum(o.au) == o.ru && o.sum == o.rounded
  ensures o.Res? ==> |o.au| == |o.weights| && SSum(o.weights) > 0 && forall i :: 0 <= i < |o.au| ==> 0 <= SAbs(o.au[i]) - SQ(o.ru, o.weights[i], SSum(o.weights)) <= 1
  ensures o.Res? ==> |o.au| == |o.weights| ==> forall i, j :: 0 <= i < |o.au| && 0 <= j < |o.au| && SAbs(o.au[i]) > SQ(o.ru, o.weights[i], SSum(o.weights)) && SAbs(o.au[j]) == SQ(o.ru, o.weights[j], SSum(o.weights)) ==> SRm(o.ru, o.weights[i], SSum(o.weights)) > SRm(o.ru, o.weights[j], SSum(o.weights)) || (SRm(o.ru, o.weights[i], SSum(o.weights)) == SRm(o.ru, o.weights[j], SSum(o.weights)) && i < j)
  ensures o.Res? ==> forall i :: 0 <= i < |o.au| ==> (o.ru >= 0 ==> o.au[i] >= 0) && (o.ru < 0 ==> o.au[i] <= 0)
  ensures o.Res? ==> 0 <= o.exponent < o.places ==> o.ru == o.pu * SP10(o.places - o.exponent)
  ensures o.Res? ==> 0 <= o.places <= o.exponent ==> -SP10(o.exponent - o.places) < o.ru * SP10(o.exponent - o.places) - o.pu < SP10(o.exponent - o.places)
  ensures o.Res? ==> 0 <= o.places <= o.exponent ==> (o.mode == U("floor") ==> o.ru * SP10(o.exponent - o.places) <= o.pu) && (o.mode == U("ceiling") ==> o.ru * SP10(o.exponent - o.places) >= o.pu) && (o.mode == U("truncate") ==> SAbs(o.ru * SP10(o.exponent - o.places)) <= SAbs(o.pu))
  ensures o.Res? ==> 0 <= o.places <= o.exponent && (o.mode == U("half_up") || o.mode == U("half_down") || o.mode == U("half_even")) ==> 2 * SAbs(o.ru * SP10(o.exponent - o.places) - o.pu) <= SP10(o.exponent - o.places)
  ensures o.Res? ==> o.mode in SModes() && SGet(pp, U("mode")) == Some(JStr(o.mode))
  ensures o.Res? ==> SUpper3(o.ccy) && SGet(pp, U("ccy")) == Some(JStr(o.ccy)) && 0 <= o.exponent <= 4
  ensures o.Res? ==> 0 <= o.places <= 38 && (SGetN(pp, U("places")).None? ==> o.places == o.exponent) && (SGetN(pp, U("places")).Some? ==> SGet(pp, U("places")) == Some(JNum(o.places as real)))
  ensures o.Res? ==> SGet(pp, U("amount")) == Some(JStr(o.amount)) && (o.trunc <==> SGet(pp, U("truncate_excess")) == Some(JBool(true)))
  ensures o.Res? ==> SGet(pp, U("weights")).Some? && SGet(pp, U("weights")).v.JArr? && |SGet(pp, U("weights")).v.a| == |o.weights| && forall i :: 0 <= i < |o.weights| ==> SGet(pp, U("weights")).v.a[i] == JNum(o.weights[i] as real) && o.weights[i] <= 1000000000000000
  ensures o.Res? ==> o.table.AText? ==> SGet(pp, U("currency_slice")).Some? && SGet(pp, U("currency_slice")).v.JObj? && SGet(SGet(pp, U("currency_slice")), U("table_version")) == Some(JStr(o.table.t))
  ensures o.Res? ==> SShape(o.parsed, o.exponent) && SShape(o.rounded, o.places) && SShape(o.sum, o.places) && forall i :: 0 <= i < |o.allocs| ==> SShape(o.allocs[i], o.places)
  ensures o.Res? ==> |o.rounded| > 0 && |o.parsed| > 0 && (o.rounded[0] == 45 <==> o.ru < 0) && (o.parsed[0] == 45 <==> o.pu < 0)
  ensures o.Refused? ==> |o.msg| >= |o.code| + 2 && o.msg[..|o.code| + 2] == o.code + U(": ")
  ensures !(pp.Some? && pp.v.JObj?) ==> o.Refused? && o.code == U("REFUSED_SLICE_MALFORMED") && o.msg == U("REFUSED_SLICE_MALFORMED") + U(": ") + U("currency_slice must be an array of {ccy, exponent} entries")
{
  HA(pp); HB(pp); HC(pp); HD(pp); HE(pp); HF(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Res? ==> |o.au| == |o.weights| && |o.allocs| == |o.weights| && 1 <= |o.weights| <= 1000;
  assert o.Res? ==> SSum(o.au) == o.ru && o.sum == o.rounded;
  assert o.Res? ==> |o.au| == |o.weights| && SSum(o.weights) > 0 && forall i :: 0 <= i < |o.au| ==> 0 <= SAbs(o.au[i]) - SQ(o.ru, o.weights[i], SSum(o.weights)) <= 1;
  assert o.Res? ==> |o.au| == |o.weights| ==> forall i, j :: 0 <= i < |o.au| && 0 <= j < |o.au| && SAbs(o.au[i]) > SQ(o.ru, o.weights[i], SSum(o.weights)) && SAbs(o.au[j]) == SQ(o.ru, o.weights[j], SSum(o.weights)) ==> SRm(o.ru, o.weights[i], SSum(o.weights)) > SRm(o.ru, o.weights[j], SSum(o.weights)) || (SRm(o.ru, o.weights[i], SSum(o.weights)) == SRm(o.ru, o.weights[j], SSum(o.weights)) && i < j);
  assert o.Res? ==> forall i :: 0 <= i < |o.au| ==> (o.ru >= 0 ==> o.au[i] >= 0) && (o.ru < 0 ==> o.au[i] <= 0);
  assert o.Res? ==> 0 <= o.exponent < o.places ==> o.ru == o.pu * SP10(o.places - o.exponent);
  assert o.Res? ==> 0 <= o.places <= o.exponent ==> -SP10(o.exponent - o.places) < o.ru * SP10(o.exponent - o.places) - o.pu < SP10(o.exponent - o.places);
  assert o.Res? ==> 0 <= o.places <= o.exponent ==> (o.mode == U("floor") ==> o.ru * SP10(o.exponent - o.places) <= o.pu) && (o.mode == U("ceiling") ==> o.ru * SP10(o.exponent - o.places) >= o.pu) && (o.mode == U("truncate") ==> SAbs(o.ru * SP10(o.exponent - o.places)) <= SAbs(o.pu));
  assert o.Res? ==> 0 <= o.places <= o.exponent && (o.mode == U("half_up") || o.mode == U("half_down") || o.mode == U("half_even")) ==> 2 * SAbs(o.ru * SP10(o.exponent - o.places) - o.pu) <= SP10(o.exponent - o.places);
  assert o.Res? ==> o.mode in SModes() && SGet(pp, U("mode")) == Some(JStr(o.mode));
  assert o.Res? ==> SUpper3(o.ccy) && SGet(pp, U("ccy")) == Some(JStr(o.ccy)) && 0 <= o.exponent <= 4;
  assert o.Res? ==> 0 <= o.places <= 38 && (SGetN(pp, U("places")).None? ==> o.places == o.exponent) && (SGetN(pp, U("places")).Some? ==> SGet(pp, U("places")) == Some(JNum(o.places as real)));
  assert o.Res? ==> SGet(pp, U("amount")) == Some(JStr(o.amount)) && (o.trunc <==> SGet(pp, U("truncate_excess")) == Some(JBool(true)));
  assert o.Res? ==> SGet(pp, U("weights")).Some? && SGet(pp, U("weights")).v.JArr? && |SGet(pp, U("weights")).v.a| == |o.weights| && forall i :: 0 <= i < |o.weights| ==> SGet(pp, U("weights")).v.a[i] == JNum(o.weights[i] as real) && o.weights[i] <= 1000000000000000;
  assert o.Res? ==> o.table.AText? ==> SGet(pp, U("currency_slice")).Some? && SGet(pp, U("currency_slice")).v.JObj? && SGet(SGet(pp, U("currency_slice")), U("table_version")) == Some(JStr(o.table.t));
  assert o.Res? ==> SShape(o.parsed, o.exponent) && SShape(o.rounded, o.places) && SShape(o.sum, o.places) && forall i :: 0 <= i < |o.allocs| ==> SShape(o.allocs[i], o.places);
  assert o.Res? ==> |o.rounded| > 0 && |o.parsed| > 0 && (o.rounded[0] == 45 <==> o.ru < 0) && (o.parsed[0] == 45 <==> o.pu < 0);
  assert o.Refused? ==> |o.msg| >= |o.code| + 2 && o.msg[..|o.code| + 2] == o.code + U(": ");
  assert !(pp.Some? && pp.v.JObj?) ==> o.Refused? && o.code == U("REFUSED_SLICE_MALFORMED") && o.msg == U("REFUSED_SLICE_MALFORMED") + U(": ") + U("currency_slice must be an array of {ccy, exponent} entries");
}

// ---- Specification helpers (separate from the model's functions) ----
opaque function SLook(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[|ps| - 1].0 == key && SLook(ps[..|ps| - 1], key).None? then Some(ps[|ps| - 1].1) else SLook(ps[..|ps| - 1], key) }
opaque function SGet(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SLook(pp.v.o, key) else None }
// The member as the kernel reads it after deleting a null member.
opaque function SGetN(pp: Opt, key: seq<int>): Opt { if SGet(pp, key) == Some(JNull) then None else SGet(pp, key) }
opaque function SModes(): seq<seq<int>> { [U("half_up"), U("half_down"), U("half_even"), U("truncate"), U("floor"), U("ceiling")] }
opaque predicate SUpper3(s: seq<int>) { |s| == 3 && 65 <= s[0] <= 90 && 65 <= s[1] <= 90 && 65 <= s[2] <= 90 }
opaque function SP10(n: nat): int decreases n { if n == 0 then 1 else SP10(n - 1) * 10 }
opaque function SSum(xs: seq<int>): int decreases |xs| { if |xs| == 0 then 0 else xs[0] + SSum(xs[1..]) }
opaque function SAbs(x: int): int { if x < 0 then -x else x }
// The floor and the remainder of |t| * w / W, for the largest-remainder rule.
opaque function SQ(t: int, w: int, W: int): int { if W > 0 then ((if t < 0 then -t else t) * w) / W else 0 }
opaque function SRm(t: int, w: int, W: int): int { if W > 0 then ((if t < 0 then -t else t) * w) % W else 0 }
opaque predicate SDigs(t: seq<int>) { forall k :: 0 <= k < |t| ==> 48 <= t[k] <= 57 }
// A decimal text with an optional minus sign, at least one whole digit, and exactly s digits after a point when s > 0.
opaque predicate SShape(t: seq<int>, s: nat) {
  var b := if |t| > 0 && t[0] == 45 then t[1..] else t;
  if s == 0 then |b| >= 1 && SDigs(b) else |b| >= s + 2 && b[|b| - s - 1] == 46 && SDigs(b[..|b| - s - 1]) && SDigs(b[|b| - s..])
}

// ---- Lemmas ----
lemma ResIs(pp: Opt) ensures Compute(pp) == Compute0(pp) { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  reveal Compute(); }
lemma LookPre(ps: seq<(seq<int>, J)>, key: seq<int>) requires |ps| > 0
  ensures LookupPairs(ps, key) == (if LookupPairs(ps[..|ps| - 1], key).Some? then LookupPairs(ps[..|ps| - 1], key) else if ps[|ps| - 1].0 == key then Some(ps[|ps| - 1].1) else None)
  decreases |ps| { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  if |ps| > 1 { LookPre(ps[1..], key); assert ps[1..][..|ps| - 2] == ps[..|ps| - 1][1..]; }
}
lemma SLookEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SLook(ps, key) == LookupPairs(ps, key) decreases |ps| { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal SLook();
  if |ps| > 0 { SLookEq(ps[..|ps| - 1], key); LookPre(ps, key); }
}
lemma SGetEq(pp: Opt, key: seq<int>) ensures SGet(pp, key) == Mem(pp, key) && SGetN(pp, key) == MemN(pp, key) { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  reveal SGet(); reveal SGetN(); if pp.Some? && pp.v.JObj? { SLookEq(pp.v.o, key); } }
lemma P10Eq(n: nat) ensures SP10(n) == P10(n) decreases n { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  reveal SP10(); if n > 0 { P10Eq(n - 1); } }
lemma SumEq(xs: seq<int>) ensures SSum(xs) == Sum(xs) decreases |xs| { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal SSum();
  if |xs| > 0 { SumEq(xs[1..]); SumEq(xs[..|xs| - 1]); if |xs| > 1 { SumEq(xs[1..][..|xs| - 2]); assert xs[1..][..|xs| - 2] == xs[..|xs| - 1][1..]; SumSplit(xs); } }
}
lemma SumSplit(xs: seq<int>) requires |xs| > 0 ensures Sum(xs) == xs[0] + Sum(xs[1..]) decreases |xs| { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  if |xs| > 1 { SumSplit(xs[..|xs| - 1]); assert xs[..|xs| - 1][1..] == xs[1..][..|xs| - 2]; }
}
lemma ModesEq() ensures SModes() == MODES { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  reveal SModes(); }
lemma DivBound(a: int, b: int) requires a >= 0 && b > 0 ensures 0 <= a / b && (a / b) * b <= a < (a / b) * b + b && a % b == a - (a / b) * b { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  }
lemma BestFacts(rems: seq<int>, i: nat, best: int) requires i <= |rems| && -1 <= best < |rems| && (best >= 0 ==> rems[best] >= 0)
  ensures var b := Best(rems, i, best); b >= 0 ==> rems[b] >= 0 decreases |rems| - i { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  if i < |rems| {
    if rems[i] < 0 { BestFacts(rems, i + 1, best); }
    else if best == -1 || rems[i] > rems[best] { BestFacts(rems, i + 1, i); } else { BestFacts(rems, i + 1, best); }
  }
}
lemma PromoteFacts(f: seq<int>, rm: seq<int>, left: int) requires |f| == |rm|
  ensures var r := Promote(f, rm, left); r.Ok? ==> |r.x| == |f| && forall i :: 0 <= i < |f| ==> (rm[i] < 0 ==> r.x[i] == f[i]) && (r.x[i] == f[i] || r.x[i] == f[i] + 1)
  decreases if left > 0 then left else 0 { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  if left > 0 {
    var b := Best(rm, 0, -1); BestFacts(rm, 0, -1);
    if b != -1 { PromoteFacts(f[b := f[b] + 1], rm[b := -1], left - 1); }
  }
}
lemma AllocPosFacts(tv: nat, ws: seq<nat>)
  ensures var r := AllocPos(tv, ws); r.Ok? ==> |r.x| == |ws| && Sum(ws) > 0 && forall i :: 0 <= i < |ws| ==> r.x[i] >= 0 && -Sum(ws) < r.x[i] * Sum(ws) - tv * ws[i] <= Sum(ws)
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  var wsum := Sum(ws);
  var r := AllocPos(tv, ws);
  if r.Ok? {
    assert wsum != 0; SumNonneg(ws);
    var floors := seq(|ws|, i requires 0 <= i < |ws| => (tv * ws[i]) / wsum);
    var rems := seq(|ws|, i requires 0 <= i < |ws| => tv * ws[i] - floors[i] * wsum);
    assert r == Promote(floors, rems, tv - Sum(floors));
    PromoteFacts(floors, rems, tv - Sum(floors));
    forall i | 0 <= i < |ws| ensures r.x[i] >= 0 && -wsum < r.x[i] * wsum - tv * ws[i] <= wsum {
      assert tv * ws[i] >= 0 by { MulNonneg(tv, ws[i]); }
      DivBound(tv * ws[i], wsum);
      assert r.x[i] == floors[i] || r.x[i] == floors[i] + 1;
      if r.x[i] == floors[i] + 1 { assert r.x[i] * wsum == floors[i] * wsum + wsum; }
    }
  }
}
lemma MulNonneg(a: int, b: int) requires a >= 0 && b >= 0 ensures a * b >= 0 { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  }
lemma SumNonneg(ws: seq<nat>) ensures Sum(ws) >= 0 decreases |ws| { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  if |ws| > 0 { SumNonneg(ws[..|ws| - 1]); } }
lemma AllocFacts(total: Val, ws: seq<nat>)
  ensures var r := Allocate(total, ws); r.Ok? ==> |r.x| == |ws| && Sum(ws) > 0 && forall i :: 0 <= i < |ws| ==> (total.v >= 0 ==> r.x[i] >= 0) && (total.v < 0 ==> r.x[i] <= 0) && -Sum(ws) <= r.x[i] * Sum(ws) - total.v * ws[i] <= Sum(ws)
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal Allocate();
  if total.v < 0 {
    AllocPosFacts(-total.v, ws);
    var p := AllocPos(-total.v, ws);
    if p.Ok? {
      forall i | 0 <= i < |ws| ensures -Sum(ws) <= -p.x[i] * Sum(ws) - total.v * ws[i] <= Sum(ws) {
        assert -p.x[i] * Sum(ws) - total.v * ws[i] == -(p.x[i] * Sum(ws) - (-total.v) * ws[i]);
      }
    }
  } else { AllocPosFacts(total.v, ws); }
}
// The allocator hands the extra units to the largest remainders, the lower index first on a tie.
predicate Before(R: seq<int>, i: int, j: int) requires 0 <= i < |R| && 0 <= j < |R| { R[i] > R[j] || (R[i] == R[j] && i < j) }
lemma BestMax(rems: seq<int>, i: nat, best: int) requires i <= |rems| && -1 <= best < |rems|
  requires best == -1 ==> forall j :: 0 <= j < i ==> rems[j] < 0
  requires best >= 0 ==> best < i && rems[best] >= 0 && forall j :: 0 <= j < i && rems[j] >= 0 ==> rems[best] > rems[j] || (rems[best] == rems[j] && best <= j)
  ensures var b := Best(rems, i, best); (b == -1 ==> forall j :: 0 <= j < |rems| ==> rems[j] < 0) && (b >= 0 ==> rems[b] >= 0 && forall j :: 0 <= j < |rems| && rems[j] >= 0 ==> rems[b] > rems[j] || (rems[b] == rems[j] && b <= j))
  decreases |rems| - i
{
  if i < |rems| {
    if rems[i] < 0 { BestMax(rems, i + 1, best); }
    else if best == -1 || rems[i] > rems[best] { BestMax(rems, i + 1, i); }
    else { BestMax(rems, i + 1, best); }
  }
}
lemma PromoteOrder(f: seq<int>, rm: seq<int>, left: int, f0: seq<int>, R: seq<int>)
  requires |f| == |rm| == |f0| == |R|
  requires forall i :: 0 <= i < |R| ==> R[i] >= 0
  requires forall i :: 0 <= i < |R| ==> (rm[i] < 0 && f[i] == f0[i] + 1) || (rm[i] == R[i] && f[i] == f0[i])
  requires forall i, j :: 0 <= i < |R| && 0 <= j < |R| && rm[i] < 0 && rm[j] >= 0 ==> Before(R, i, j)
  ensures var r := Promote(f, rm, left); r.Ok? ==> |r.x| == |f0| && (forall i :: 0 <= i < |R| ==> r.x[i] == f0[i] || r.x[i] == f0[i] + 1) && forall i, j :: 0 <= i < |R| && 0 <= j < |R| && r.x[i] == f0[i] + 1 && r.x[j] == f0[j] ==> Before(R, i, j)
  decreases if left > 0 then left else 0
{
  if left > 0 {
    var b := Best(rm, 0, -1);
    BestMax(rm, 0, -1);
    if b != -1 {
      var f2 := f[b := f[b] + 1]; var rm2 := rm[b := -1];
      assert rm[b] >= 0 && rm[b] == R[b] && f[b] == f0[b];
      forall i | 0 <= i < |R| ensures (rm2[i] < 0 && f2[i] == f0[i] + 1) || (rm2[i] == R[i] && f2[i] == f0[i]) { if i != b { assert rm2[i] == rm[i] && f2[i] == f[i]; } }
      forall i, j | 0 <= i < |R| && 0 <= j < |R| && rm2[i] < 0 && rm2[j] >= 0 ensures Before(R, i, j) {
        assert j != b && rm2[j] == rm[j] && rm[j] >= 0;
        if i != b { assert rm2[i] == rm[i]; }
        else { assert rm[j] == R[j]; }
      }
      PromoteOrder(f2, rm2, left - 1, f0, R);
    }
  }
}
lemma AllocPosOrder(tv: nat, ws: seq<nat>)
  ensures var r := AllocPos(tv, ws); r.Ok? ==> |r.x| == |ws| && Sum(ws) > 0 && (forall i :: 0 <= i < |ws| ==> r.x[i] == (tv * ws[i]) / Sum(ws) || r.x[i] == (tv * ws[i]) / Sum(ws) + 1) && forall i, j :: 0 <= i < |ws| && 0 <= j < |ws| && r.x[i] == (tv * ws[i]) / Sum(ws) + 1 && r.x[j] == (tv * ws[j]) / Sum(ws) ==> (tv * ws[i]) % Sum(ws) > (tv * ws[j]) % Sum(ws) || ((tv * ws[i]) % Sum(ws) == (tv * ws[j]) % Sum(ws) && i < j)
{
  var wsum := Sum(ws);
  var r := AllocPos(tv, ws);
  if r.Ok? {
    assert wsum != 0; SumNonneg(ws);
    var floors := seq(|ws|, i requires 0 <= i < |ws| => (tv * ws[i]) / wsum);
    var rems := seq(|ws|, i requires 0 <= i < |ws| => tv * ws[i] - floors[i] * wsum);
    assert r == Promote(floors, rems, tv - Sum(floors));
    forall i | 0 <= i < |ws| ensures rems[i] == (tv * ws[i]) % wsum && rems[i] >= 0 { DivMod(tv * ws[i], wsum); }
    PromoteOrder(floors, rems, tv - Sum(floors), floors, rems);
  }
}
lemma DivMod(a: int, b: int) requires b > 0 ensures a - (a / b) * b == a % b && a % b >= 0 { }
lemma AllocExact(total: Val, ws: seq<nat>)
  ensures var r := Allocate(total, ws); r.Ok? ==> |r.x| == |ws| && SSum(ws) > 0 && (forall i :: 0 <= i < |ws| ==> 0 <= SAbs(r.x[i]) - SQ(total.v, ws[i], SSum(ws)) <= 1) && forall i, j :: 0 <= i < |ws| && 0 <= j < |ws| && SAbs(r.x[i]) > SQ(total.v, ws[i], SSum(ws)) && SAbs(r.x[j]) == SQ(total.v, ws[j], SSum(ws)) ==> SRm(total.v, ws[i], SSum(ws)) > SRm(total.v, ws[j], SSum(ws)) || (SRm(total.v, ws[i], SSum(ws)) == SRm(total.v, ws[j], SSum(ws)) && i < j)
{
  reveal Allocate(), SAbs(), SQ(), SRm();
  SumEq(ws);
  var a: nat := if total.v < 0 then -total.v else total.v;
  AllocPosOrder(a, ws); AllocPosFacts(a, ws);
  var p := AllocPos(a, ws);
  var r := Allocate(total, ws);
  if r.Ok? {
    assert p.Ok?;
    forall i | 0 <= i < |ws| ensures SAbs(r.x[i]) == p.x[i] && SQ(total.v, ws[i], SSum(ws)) == (a * ws[i]) / Sum(ws) && SRm(total.v, ws[i], SSum(ws)) == (a * ws[i]) % Sum(ws) {
      if total.v < 0 { assert r.x[i] == -p.x[i]; } else { assert r.x[i] == p.x[i]; }
    }
  }
}
function Fd(x: Val, sTo: nat): nat { if sTo <= x.s then P10(x.s - sTo) else 1 }
lemma ModesDistinct()
  ensures U("half_up") != U("half_down") && U("half_up") != U("half_even") && U("half_up") != U("truncate") && U("half_up") != U("floor") && U("half_up") != U("ceiling")
  ensures U("half_down") != U("half_even") && U("half_down") != U("truncate") && U("half_down") != U("floor") && U("half_down") != U("ceiling")
  ensures U("half_even") != U("truncate") && U("half_even") != U("floor") && U("half_even") != U("ceiling")
  ensures U("truncate") != U("floor") && U("truncate") != U("ceiling") && U("floor") != U("ceiling")
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  assert |U("half_up")| == 7 && |U("half_down")| == 9 && |U("half_even")| == 9 && |U("truncate")| == 8 && |U("floor")| == 5 && |U("ceiling")| == 7;
  assert U("half_up")[0] == 104 && U("ceiling")[0] == 99 && U("half_down")[5] == 100 && U("half_even")[5] == 101;
}
lemma RescaleFacts(x: Val, sTo: nat, m: seq<int>) requires m in MODES
  ensures sTo > x.s ==> Rescale(x, sTo, m) == x.v * P10(sTo - x.s)
  ensures sTo <= x.s ==> -(Fd(x, sTo) as int) < Rescale(x, sTo, m) * Fd(x, sTo) - x.v < Fd(x, sTo)
  ensures sTo <= x.s && m == U("floor") ==> Rescale(x, sTo, m) * Fd(x, sTo) <= x.v
  ensures sTo <= x.s && m == U("ceiling") ==> Rescale(x, sTo, m) * Fd(x, sTo) >= x.v
  ensures sTo <= x.s && m == U("truncate") ==> SAbs(Rescale(x, sTo, m) * Fd(x, sTo)) <= SAbs(x.v)
  ensures sTo <= x.s && (m == U("half_up") || m == U("half_down") || m == U("half_even")) ==> 2 * SAbs(Rescale(x, sTo, m) * Fd(x, sTo) - x.v) <= Fd(x, sTo)
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal Rescale(); reveal SAbs(); ModesDistinct();
  if sTo < x.s {
    var f := Fd(x, sTo);
    var neg := x.v < 0;
    var av := if neg then -x.v else x.v;
    var q := av / f; var rr := av % f;
    DivBound(av, f);
    assert av == q * f + rr && 0 <= rr < f;
    var inc := rr != 0 && (if m == U("truncate") then false else if m == U("floor") then neg else if m == U("ceiling") then !neg
      else if m == U("half_up") then rr * 2 >= f else if m == U("half_down") then rr * 2 > f else rr * 2 > f || (rr * 2 == f && q % 2 == 1));
    var out := if inc then q + 1 else q;
    var r := if neg then -out else out;
    assert r == Rescale(x, sTo, m);
    assert (q + 1) * f == q * f + f;
    assert out * f - av == (if inc then f - rr else -rr);
    assert r * f - x.v == (if neg then -(out * f - av) else out * f - av);
    if m == U("half_up") || m == U("half_down") || m == U("half_even") {
      if inc { assert rr * 2 >= f; } else { assert rr == 0 || rr * 2 <= f; }
    }
    if m == U("floor") { assert inc == (rr != 0 && neg); }
    if m == U("ceiling") { assert inc == (rr != 0 && !neg); }
    if m == U("truncate") { assert !inc; assert out * f <= av; }
  }
}
lemma PadFacts(d: seq<int>, sc: nat) requires |d| >= 1 && forall k :: 0 <= k < |d| ==> 48 <= d[k] <= 57
  ensures var pd := if |d| <= sc then seq(sc + 1 - |d|, _ => 48) + d else d; |pd| >= sc + 1 && forall k :: 0 <= k < |pd| ==> 48 <= pd[k] <= 57 { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  }
lemma SplitFacts(pd: seq<int>, sc: nat) requires sc > 0 && |pd| >= sc + 1 && forall k :: 0 <= k < |pd| ==> 48 <= pd[k] <= 57
  ensures var out := pd[..|pd| - sc] + U(".") + pd[|pd| - sc..]; |out| >= sc + 2 && out[0] != 45 && out[|out| - sc - 1] == 46 && SDigs(out[..|out| - sc - 1]) && SDigs(out[|out| - sc..])
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal SDigs();
  var out := pd[..|pd| - sc] + U(".") + pd[|pd| - sc..];
  assert out[..|out| - sc - 1] == pd[..|pd| - sc];
  assert out[|out| - sc..] == pd[|pd| - sc..];
}
lemma FmtFacts(x: Val) ensures |Fmt(x)| > 0 && SShape(Fmt(x), x.s) && (Fmt(x)[0] == 45 <==> x.v < 0) { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal Fmt();
  var av: nat := if x.v < 0 then -x.v else x.v;
  var d := IntStr(av); IntStrDigits(av);
  PadFacts(d, x.s);
  var pd := if |d| <= x.s then seq(x.s + 1 - |d|, _ => 48) + d else d;
  var out := if x.s == 0 then pd else pd[..|pd| - x.s] + U(".") + pd[|pd| - x.s..];
  if x.s > 0 { SplitFacts(pd, x.s); } else { reveal SDigs(); assert out[0] != 45 && SDigs(out); }
  var t := (if x.v < 0 then U("-") else []) + out;
  assert t == Fmt(x);
  assert |out| > 0 && out[0] != 45;
  var b := if |t| > 0 && t[0] == 45 then t[1..] else t;
  assert b == out;
  reveal SShape();
}
predicate EntryOk(e: J) { var c := Mem(Some(e), U("ccy")); var x := Mem(Some(e), U("exponent")); c.Some? && c.v.JStr? && Upper3(c.v.s) && (x == Some(JNull) || IntIn(x, 0, 4)) }
lemma Slice1Facts(sl: seq<J>, i: nat, seen: seq<seq<int>>) requires i <= |sl| && Slice1(sl, i, seen) == []
  ensures forall k :: i <= k < |sl| ==> sl[k].JObj? && EntryOk(sl[k])
  decreases |sl| - i { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal Slice1();
  if i < |sl| { var c := Mem(Some(sl[i]), U("ccy")); Slice1Facts(sl, i + 1, seen + [c.v.s]); }
}
lemma FindFacts(sl: seq<J>, ccy: seq<int>, i: nat) requires i <= |sl| ensures var k := FindCcy(sl, ccy, i); k >= 0 ==> Mem(Some(sl[k]), U("ccy")) == Some(JStr(ccy)) decreases |sl| - i { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal FindCcy(); if i < |sl| { FindFacts(sl, ccy, i + 1); }
}
lemma BadWFacts(wa: seq<J>, i: nat) requires i <= |wa| && FirstBadW(wa, i) == -1 ensures forall k :: i <= k < |wa| ==> SafeW(wa[k]) decreases |wa| - i { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  reveal FirstBadW(); if i < |wa| { BadWFacts(wa, i + 1); }
}
lemma ParseFacts(t: seq<int>, s: nat, trunc: bool) ensures var r := ParseDecimal(t, s, trunc); r.Ok? ==> |t| > 0 && r.x.s == s { reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape();  reveal ParseDecimal(); }
// The steps of a computed result, named.
datatype Ch = Ch(sl: seq<J>, ccy: seq<int>, k: int, e: Entry, pl: Opt, exp: nat, places: nat, amount: seq<int>, trunc: bool, parsed: Val, mode: seq<int>, ru: int, wa: seq<J>, ws: seq<nat>, parts: seq<int>)
lemma ResParts(pp: Opt) requires Compute0(pp).Res?
  ensures pp.Some? && pp.v.JObj?
  ensures var o := Compute0(pp); var root := MemN(pp, U("currency_slice")); var rootObj := root.Some? && root.v.JObj?; var slice := if rootObj then Mem(root, U("currencies")) else root; slice.Some? && slice.v.JArr? && var sl := slice.v.a; 1 <= |sl| <= 64 && Slice1(sl, 0, []) == [] && var cc := MemN(pp, U("ccy")); var ccy := if cc.Some? && cc.v.JStr? then cc.v.s else []; var k := FindCcy(sl, ccy, 0); k >= 0 && var e := EntryOf(sl[k]); e.hasExp && o.ccy == e.ccy && (e.exp >= 0 ==> o.exponent == e.exp) && o.status == e.status && o.from == e.from && o.to == e.to && var pl := MemN(pp, U("places")); (pl.Some? ==> IntIn(pl, 0, 38)) && var exp: nat := if e.exp >= 0 then e.exp else 0; var places: nat := if pl.Some? then (if pl.v.r.Floor >= 0 then pl.v.r.Floor else 0) else exp; o.places == places && var am := MemN(pp, U("amount")); var amount := if am.Some? && am.v.JStr? then am.v.s else []; var trunc := MemN(pp, U("truncate_excess")) == Some(JBool(true)); o.amount == amount && o.trunc == trunc && var parsed := ParseDecimal(amount, exp, trunc); parsed.Ok? && o.pu == parsed.x.v && o.parsed == Fmt(parsed.x) && var mode := MemN(pp, U("mode")); var rounded := Round(parsed.x, places, mode); rounded.Ok? && o.ru == rounded.x.v && o.rounded == Fmt(rounded.x) && mode.Some? && mode.v.JStr? && o.mode == mode.v.s && ModeOk(o.mode) && rounded.x == Val(Rescale(parsed.x, places, o.mode), places) && var wj := MemN(pp, U("weights")); wj.Some? && wj.v.JArr? && 1 <= |wj.v.a| <= 1000 && FirstBadW(wj.v.a, 0) == -1 && var wa := wj.v.a; var ws: seq<nat> := seq(|wa|, i requires 0 <= i < |wa| => WInt(wa[i])); o.weights == ws && var parts := Allocate(rounded.x, ws); parts.Ok? && o.au == parts.x && Sum(parts.x) == rounded.x.v && o.allocs == seq(|parts.x|, i requires 0 <= i < |parts.x| => Fmt(Val(parts.x[i], places))) && o.sum == Fmt(Val(Sum(parts.x), places)) && o.table == (if rootObj then (var t := Mem(root, U("table_version")); if t.Some? && t.v.JStr? then AText(t.v.s) else NoText) else NoText)
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  var p := if pp.None? || Falsy(pp.v) then Some(JObj([])) else pp;
  if !(pp.Some? && pp.v.JObj?) { assert MemN(p, U("currency_slice")) == None; }
}
lemma ResEntry(pp: Opt) requires Compute0(pp).Res?
  ensures var o := Compute0(pp); 0 <= o.exponent <= 4 && Upper3(o.ccy) && MemN(pp, U("ccy")) == Some(JStr(o.ccy)) && 0 <= o.places <= 38 && Val(o.pu, o.exponent) == ParseDecimal(o.amount, o.exponent, o.trunc).x && ParseDecimal(o.amount, o.exponent, o.trunc).Ok? && |o.amount| > 0 && (MemN(pp, U("places")).None? ==> o.places == o.exponent) && (MemN(pp, U("places")).Some? ==> MemN(pp, U("places")) == Some(JNum(o.places as real)))
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  ResParts(pp);
  var o := Compute0(pp);
  var root := MemN(pp, U("currency_slice")); var rootObj := root.Some? && root.v.JObj?;
  var sl := (if rootObj then Mem(root, U("currencies")) else root).v.a;
  var cc := MemN(pp, U("ccy")); var ccy := if cc.Some? && cc.v.JStr? then cc.v.s else [];
  var k := FindCcy(sl, ccy, 0);
  Slice1Facts(sl, 0, []); FindFacts(sl, ccy, 0);
  assert EntryOk(sl[k]);
  var e := EntryOf(sl[k]);
  assert e.ccy == ccy;
  var am := MemN(pp, U("amount")); var amount := if am.Some? && am.v.JStr? then am.v.s else [];
  var trunc := MemN(pp, U("truncate_excess")) == Some(JBool(true));
  ParseFacts(amount, e.exp, trunc);
}
lemma ResEcho(pp: Opt) requires Compute0(pp).Res?
  ensures var o := Compute0(pp); SGet(pp, U("mode")) == Some(JStr(o.mode)) && SGet(pp, U("ccy")) == Some(JStr(o.ccy)) && SUpper3(o.ccy) && (SGetN(pp, U("places")).None? ==> o.places == o.exponent) && (SGetN(pp, U("places")).Some? ==> SGet(pp, U("places")) == Some(JNum(o.places as real))) && SGet(pp, U("amount")) == Some(JStr(o.amount)) && (o.trunc <==> SGet(pp, U("truncate_excess")) == Some(JBool(true))) && SGet(pp, U("weights")).Some? && SGet(pp, U("weights")).v.JArr? && |SGet(pp, U("weights")).v.a| == |o.weights| && (forall i :: 0 <= i < |o.weights| ==> SGet(pp, U("weights")).v.a[i] == JNum(o.weights[i] as real) && o.weights[i] <= 1000000000000000) && (o.table.AText? ==> SGet(pp, U("currency_slice")).Some? && SGet(pp, U("currency_slice")).v.JObj? && SGet(SGet(pp, U("currency_slice")), U("table_version")) == Some(JStr(o.table.t)))
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  ResParts(pp); ResEntry(pp);
  var o := Compute0(pp);
  SGetEq(pp, U("mode")); SGetEq(pp, U("ccy")); SGetEq(pp, U("places")); SGetEq(pp, U("amount")); SGetEq(pp, U("truncate_excess")); SGetEq(pp, U("weights")); SGetEq(pp, U("currency_slice"));
  reveal SUpper3();
  var wa := MemN(pp, U("weights")).v.a;
  BadWFacts(wa, 0);
  var root := MemN(pp, U("currency_slice"));
  if root.Some? && root.v.JObj? { SGetEq(root, U("table_version")); }
}
lemma RefusedFacts(pp: Opt)
  ensures var o := Compute0(pp); o.Refused? ==> |o.msg| >= |o.code| + 2 && o.msg[..|o.code| + 2] == o.code + U(": ") ensures !(pp.Some? && pp.v.JObj?) ==> Compute0(pp).Refused? && Compute0(pp).code == U("REFUSED_SLICE_MALFORMED") && Compute0(pp).msg == U("REFUSED_SLICE_MALFORMED") + U(": ") + U("currency_slice must be an array of {ccy, exponent} entries")
{ reveal SLook(), SGet(), SGetN(), SModes(), SUpper3(), SP10(), SSum(), SAbs(), SDigs(), SShape(); 
  var p := if pp.None? || Falsy(pp.v) then Some(JObj([])) else pp;
  if !(pp.Some? && pp.v.JObj?) { assert MemN(p, U("currency_slice")) == None; }
  forall c: seq<int>, d: seq<int> ensures var o := RefR(c, d); |o.msg| >= |o.code| + 2 && o.msg[..|o.code| + 2] == o.code + U(": ") {
    assert (c + U(": ") + d)[..|c| + 2] == c + U(": ");
  }
}

// ---- Witnesses ----
// Rounding 25 tenths to whole units in each mode, and -25 tenths half up and half even.
lemma WitnessRound() ensures Rescale(Val(25, 1), 0, U("half_up")) == 3 && Rescale(Val(25, 1), 0, U("half_down")) == 2 && Rescale(Val(25, 1), 0, U("half_even")) == 2
  && Rescale(Val(-25, 1), 0, U("half_up")) == -3 && Rescale(Val(-25, 1), 0, U("half_even")) == -2 && Rescale(Val(-21, 1), 0, U("floor")) == -3 && Rescale(Val(-21, 1), 0, U("ceiling")) == -2
  && Rescale(Val(-29, 1), 0, U("truncate")) == -2 && Rescale(Val(35, 1), 0, U("half_even")) == 4 && Rescale(Val(7, 0), 2, U("floor")) == 700 {
  reveal Rescale(); ModesDistinct();
  assert P10(1) == 10 && P10(2) == 100;
}
// Formatting and allocation: -5 hundredths is -0.05, and 100 units split 1:1:1 is 34, 33, 33, the first remainder taking the extra unit.
lemma WitnessAlloc() ensures Fmt(Val(-5, 2)) == U("-0.05") && Fmt(Val(1234, 0)) == U("1234") && Allocate(Val(100, 2), [1, 1, 1]) == Ok([34, 33, 33]) {
  reveal Fmt(); reveal Allocate();
  assert IntStr(5) == [53]; assert IntStr(1234) == [49, 50, 51, 52];
  assert [1, 1, 1][..2] == [1, 1] && [1, 1][..1] == [1] && [1][..0] == [];
  assert Sum([1]) == 1 && Sum([1, 1]) == 2 && Sum([1, 1, 1]) == 3;
  var floors := [33, 33, 33]; var rems := [1, 1, 1];
  assert floors[..2] == [33, 33] && [33, 33][..1] == [33] && [33][..0] == [];
  assert Sum([33]) == 33 && Sum([33, 33]) == 66;
  assert seq(3, i requires 0 <= i < 3 => (100 * [1, 1, 1][i]) / 3) == floors;
  assert seq(3, i requires 0 <= i < 3 => 100 * [1, 1, 1][i] - floors[i] * 3) == rems;
  assert Sum(floors) == 99;
  assert Best(rems, 3, 0) == 0 && Best(rems, 2, 0) == 0 && Best(rems, 1, 0) == 0 && Best(rems, 0, -1) == 0;
  assert floors[0 := 34] == [34, 33, 33] && rems[0 := -1] == [-1, 1, 1];
  assert Promote(floors, rems, 1) == Promote([34, 33, 33], [-1, 1, 1], 0);
}
