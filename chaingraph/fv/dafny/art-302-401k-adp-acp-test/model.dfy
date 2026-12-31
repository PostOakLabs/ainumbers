// Model of compute(pp).output_payload for the 401(k) ADP/ACP test.
// The raw parameter object is tagged by value kind; JUndef marks an absent
// property. Numbers arrive as decimal text and are read as exact reals.
// All arithmetic is exact: permitted disparity is max(nhce * 1.25,
// min(nhce + 0.02, nhce * 2)), pass is hce <= allowed and excess is the
// positive gap over allowed. compliance_flags is outside output_payload and is
// not modelled.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>)
datatype NRes = NFin(value: real) | NNotFin
datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptBool = NoBool | JustBool(b: bool)
datatype OptReal = NoReal | JustReal(v: real)
datatype TestOut = TestOut(
  computed: bool,
  hce_pct: OptReal,
  nhce_pct: OptReal,
  allowed_max_pct: OptReal,
  pass: OptBool,
  excess_pct: OptReal
)
datatype Out = Out(
  method_out: OptStr,
  adp: TestOut,
  acp: TestOut,
  all_tests_pass: OptBool,
  err_out: OptStr
)

function {:fuel 30} Look(o: seq<(seq<char>, J)>, k: seq<char>): J
  decreases |o|
{
  if |o| == 0 then JUndef
  else if o[0].0 == k then o[0].1
  else Look(o[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Look(v.entries, k) else JUndef
}

function MethodField(pp: J): J { Get(pp, "method") }

// ---- exact number text interpretation ----

function IsDigC(c: char): bool { '0' <= c <= '9' }
function DigVal(c: char): int { c as int - 48 }
function IsSpaceC(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || (c as int) == 11 || (c as int) == 12
}

function {:fuel 20} TrimL(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[0]) then TrimL(s[1..]) else s
}

function {:fuel 20} TrimR(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpaceC(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function {:fuel 20} Trim(s: seq<char>): seq<char> { TrimR(TrimL(s)) }

function {:fuel 40} AllDig(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsDigC(s[0]) && AllDig(s[1..])
}

function {:fuel 40} DVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else DVal(s[..|s| - 1]) * 10 + DigVal(s[|s| - 1])
}

function {:fuel 20} DotPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= DotPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var r := DotPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:fuel 20} EPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= EPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == 'e' || s[0] == 'E' then 0
  else
    var r := EPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:fuel 20} Pow10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 10.0 * Pow10(n - 1)
}

function {:fuel 20} Recip10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 0.1 * Recip10(n - 1)
}

function {:fuel 20} MantValidU(s: seq<char>): bool
{
  var p := DotPos(s);
  if p < 0 then |s| > 0 && AllDig(s)
  else AllDig(s[..p]) && AllDig(s[p + 1..]) && |s| > 1
}

function {:fuel 20} MantValU(s: seq<char>): real
{
  var p := DotPos(s);
  if p < 0 then DVal(s) as real
  else
    var ip := s[..p];
    var fp := s[p + 1..];
    (DVal(ip) as real) + (DVal(fp) as real) * Recip10(|fp|)
}

function {:fuel 20} MantBody(s: seq<char>): seq<char>
{
  if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s
}

function {:fuel 20} MantValid(s: seq<char>): bool
{
  MantValidU(MantBody(s))
}

function {:fuel 20} MantVal(s: seq<char>): real
{
  var sign := if |s| > 0 && s[0] == '-' then -1.0 else 1.0;
  sign * MantValU(MantBody(s))
}

function {:fuel 20} ExpVal(s: seq<char>): int
{
  if |s| > 0 && s[0] == '+' then DVal(s[1..])
  else if |s| > 0 && s[0] == '-' then -DVal(s[1..])
  else DVal(s)
}

function {:fuel 20} ParseDec(s: seq<char>): NRes
{
  var e := EPos(s);
  if e < 0 then
    if MantValid(s) then NFin(MantVal(s)) else NNotFin
  else
    var mt := s[..e];
    var et := s[e + 1..];
    if !MantValid(mt) then NNotFin
    else if |et| == 0 then NNotFin
    else
      var es := if et[0] == '+' || et[0] == '-' then et[1..] else et;
      if |es| == 0 || !AllDig(es) then NNotFin
      else
        var ex := ExpVal(et);
        if ex > 400 || ex < -400 then NNotFin
        else NFin(MantVal(mt) * (if ex >= 0 then Pow10(ex as nat) else Recip10((-ex) as nat)))
}

function {:fuel 20} ParseStr(s: seq<char>): NRes
{
  var t := Trim(s);
  if |t| == 0 then NFin(0.0)
  else if t == "Infinity" || t == "+Infinity" || t == "-Infinity" || t == "NaN" then NNotFin
  else ParseDec(t)
}

// ---- decided input values ----

function ValidMethodText(s: seq<char>): bool
{
  s == "current_year" || s == "prior_year"
}

function MethodOf(pp: J): OptStr
{
  var v := MethodField(pp);
  if v.JStr? && ValidMethodText(v.s) then Str(v.s) else NoStr
}

function NumFinite(t: seq<char>): OptReal
{
  var n := ParseStr(t);
  if n.NFin? && n.value >= 0.0 then JustReal(n.value) else NoReal
}

function PctVal(v: J): OptReal
{
  if v.JNum? then NumFinite(v.text) else NoReal
}

function AdpHceOf(pp: J): OptReal { PctVal(Get(pp, "adp_hce_pct")) }
function AdpNhceOf(pp: J): OptReal { PctVal(Get(pp, "adp_nhce_pct")) }
function AcpHceOf(pp: J): OptReal { PctVal(Get(pp, "acp_hce_pct")) }
function AcpNhceOf(pp: J): OptReal { PctVal(Get(pp, "acp_nhce_pct")) }

// ---- exact core arithmetic ----

function MinR(a: real, b: real): real { if a <= b then a else b }
function MaxR(a: real, b: real): real { if a >= b then a else b }

function NotComputed(): TestOut
{
  TestOut(false, NoReal, NoReal, NoReal, NoBool, NoReal)
}

function TestCore(h: real, n: real): TestOut
{
  var basic := n * 1.25;
  var alt := MinR(n + 0.02, n * 2.0);
  var allowed := MaxR(basic, alt);
  var pass := h <= allowed;
  var excess := if pass then 0.0 else h - allowed;
  TestOut(true, JustReal(h), JustReal(n), JustReal(allowed), JustBool(pass), JustReal(excess))
}

function TestOf(h: OptReal, n: OptReal): TestOut
{
  if h.JustReal? && n.JustReal? then TestCore(h.v, n.v) else NotComputed()
}

function AdpOf(pp: J): TestOut
{
  var m := MethodOf(pp);
  var h := AdpHceOf(pp);
  var n := AdpNhceOf(pp);
  if m.Str? && h.JustReal? && n.JustReal? then TestCore(h.v, n.v) else NotComputed()
}

function AdpOk(pp: J): bool
{
  AdpOf(pp).computed
}

function AcpOf(pp: J): TestOut
{
  if AdpOk(pp) then TestOf(AcpHceOf(pp), AcpNhceOf(pp)) else NotComputed()
}

function IsTrue(o: OptBool): bool
{
  o.JustBool? && o.b
}

function AllPassOf(pp: J): OptBool
{
  if AdpOk(pp) then
    var adp := AdpOf(pp);
    var acp := AcpOf(pp);
    JustBool(IsTrue(adp.pass) && (!acp.computed || IsTrue(acp.pass)))
  else NoBool
}

function ErrorOf(pp: J): OptStr
{
  if !MethodOf(pp).Str? then Str("unsupported_or_missing_method")
  else if !AdpOk(pp) then Str("missing_required_adp_percentage")
  else NoStr
}

// ---- helper lemmas ----

lemma MethodTextPins()
  ensures ValidMethodText("current_year")
  ensures ValidMethodText("prior_year")
  ensures !ValidMethodText("current_year ")
  ensures !ValidMethodText("")
{
}

lemma InputPins()
  ensures MethodOf(JObj([("method", JStr("current_year"))])) == Str("current_year")
  ensures MethodOf(JObj([("method", JStr("prior_year"))])) == Str("prior_year")
  ensures MethodOf(JObj([("method", JStr("other"))])) == NoStr
  ensures MethodOf(JObj([])) == NoStr
  ensures PctVal(JNum("0.05")) == JustReal(0.05)
  ensures PctVal(JNum("-0.01")) == NoReal
  ensures PctVal(JStr("0.05")) == NoReal
  ensures PctVal(JNull) == NoReal
  ensures PctVal(JBool(true)) == NoReal
{
  assert Trim("0.05") == "0.05";
  assert DotPos("0.05") == 1;
  assert AllDig("0") && AllDig("05");
  assert MantValid("0.05");
  assert MantVal("0.05") == 0.05;
  assert ParseStr("0.05") == NFin(0.05);
  assert Trim("-0.01") == "-0.01";
  assert MantBody("-0.01") == "0.01";
  assert DotPos("0.01") == 1;
  assert AllDig("0") && AllDig("01");
  assert MantValid("-0.01");
  assert MantVal("-0.01") == -0.01;
  assert ParseStr("-0.01") == NFin(-0.01);
}

function ExamplePP1(): J
{
  JObj([("method", JStr("current_year")), ("adp_hce_pct", JNum("0.06")), ("adp_nhce_pct", JNum("0.05")), ("acp_hce_pct", JNum("0.04")), ("acp_nhce_pct", JNum("0.035"))])
}

function ExamplePP2(): J
{
  JObj([("method", JStr("current_year")), ("adp_hce_pct", JNum("0.09")), ("adp_nhce_pct", JNum("0.03")), ("acp_hce_pct", JNum("0.04")), ("acp_nhce_pct", JNum("0.035"))])
}

function ExamplePP3(): J
{
  JObj([("method", JStr("prior_year"))])
}

function ExamplePP4(): J
{
  JObj([("method", JStr("bogus")), ("adp_hce_pct", JNum("0.06")), ("adp_nhce_pct", JNum("0.05"))])
}

function ExamplePP5(): J
{
  JObj([("method", JStr("current_year")), ("adp_hce_pct", JNum("0.06")), ("adp_nhce_pct", JNum("0.05")), ("acp_hce_pct", JNum("0.09")), ("acp_nhce_pct", JNum("0.03"))])
}

function ExamplePP6(): J
{
  JObj([("method", JStr("current_year")), ("adp_hce_pct", JNum("0.06")), ("adp_nhce_pct", JNum("0.05"))])
}

lemma P006()
  ensures ParseStr("0.06") == NFin(0.06)
{
  assert Trim("0.06") == "0.06";
  assert DotPos("0.06") == 1;
  assert AllDig("0") && AllDig("06");
  assert MantValid("0.06");
  assert Recip10(2) == 0.01;
  assert DVal("06") == 6;
  assert MantValU("0.06") == 0.06;
  assert MantVal("0.06") == 0.06;
}

lemma P005()
  ensures ParseStr("0.05") == NFin(0.05)
{
  assert Trim("0.05") == "0.05";
  assert DotPos("0.05") == 1;
  assert AllDig("0") && AllDig("05");
  assert MantValid("0.05");
  assert Recip10(2) == 0.01;
  assert DVal("05") == 5;
  assert MantValU("0.05") == 0.05;
  assert MantVal("0.05") == 0.05;
}

lemma ParsePins1()
  ensures ParseStr("0.06") == NFin(0.06)
  ensures ParseStr("0.05") == NFin(0.05)
{
  P006();
  P005();
}

lemma P04()
  ensures ParseStr("0.04") == NFin(0.04)
{
  assert Trim("0.04") == "0.04";
  assert DotPos("0.04") == 1;
  assert AllDig("0") && AllDig("04");
  assert MantValid("0.04");
  assert Recip10(2) == 0.01;
  assert DVal("04") == 4;
  assert MantValU("0.04") == 0.04;
  assert MantVal("0.04") == 0.04;
  assert ParseStr("0.04") == NFin(0.04);
}

lemma P035()
  ensures ParseStr("0.035") == NFin(0.035)
{
  assert Trim("0.035") == "0.035";
  assert DotPos("0.035") == 1;
  assert AllDig("0") && AllDig("035");
  assert MantValid("0.035");
  assert Recip10(3) == 0.001;
  assert DVal("035") == 35;
  assert MantValU("0.035") == 0.035;
  assert MantVal("0.035") == 0.035;
  assert ParseStr("0.035") == NFin(0.035);
}

lemma P09()
  ensures ParseStr("0.09") == NFin(0.09)
{
  assert Trim("0.09") == "0.09";
  assert DotPos("0.09") == 1;
  assert AllDig("0") && AllDig("09");
  assert MantValid("0.09");
  assert Recip10(2) == 0.01;
  assert DVal("09") == 9;
  assert MantValU("0.09") == 0.09;
  assert MantVal("0.09") == 0.09;
  assert ParseStr("0.09") == NFin(0.09);
}

lemma P03()
  ensures ParseStr("0.03") == NFin(0.03)
{
  assert Trim("0.03") == "0.03";
  assert DotPos("0.03") == 1;
  assert AllDig("0") && AllDig("03");
  assert MantValid("0.03");
  assert Recip10(2) == 0.01;
  assert DVal("03") == 3;
  assert MantValU("0.03") == 0.03;
  assert MantVal("0.03") == 0.03;
  assert ParseStr("0.03") == NFin(0.03);
}

lemma Example1()
  ensures MethodOf(ExamplePP1()) == Str("current_year")
  ensures AdpOf(ExamplePP1()) == TestCore(0.06, 0.05)
  ensures AcpOf(ExamplePP1()) == TestCore(0.04, 0.035)
  ensures AllPassOf(ExamplePP1()) == JustBool(true)
  ensures ErrorOf(ExamplePP1()) == NoStr
{
  ParsePins1(); P04(); P035();
  assert Get(ExamplePP1(), "method") == JStr("current_year");
  assert PctVal(Get(ExamplePP1(), "adp_hce_pct")) == JustReal(0.06);
  assert PctVal(Get(ExamplePP1(), "adp_nhce_pct")) == JustReal(0.05);
  assert PctVal(Get(ExamplePP1(), "acp_hce_pct")) == JustReal(0.04);
  assert PctVal(Get(ExamplePP1(), "acp_nhce_pct")) == JustReal(0.035);
}

lemma PctPP2Hce()
  ensures PctVal(Get(ExamplePP2(), "adp_hce_pct")) == JustReal(0.09)
{
  assert Get(ExamplePP2(), "adp_hce_pct") == JNum("0.09");
  P09();
}

lemma PctPP2Nhce()
  ensures PctVal(Get(ExamplePP2(), "adp_nhce_pct")) == JustReal(0.03)
{
  assert Get(ExamplePP2(), "adp_nhce_pct") == JNum("0.03");
  P03();
}

lemma PctPP4Hce()
  ensures PctVal(Get(ExamplePP4(), "adp_hce_pct")) == JustReal(0.06)
{
  assert Get(ExamplePP4(), "adp_hce_pct") == JNum("0.06");
  P006();
}

lemma PctPP4Nhce()
  ensures PctVal(Get(ExamplePP4(), "adp_nhce_pct")) == JustReal(0.05)
{
  assert Get(ExamplePP4(), "adp_nhce_pct") == JNum("0.05");
  P005();
}

lemma PctPP5AdpHce()
  ensures PctVal(Get(ExamplePP5(), "adp_hce_pct")) == JustReal(0.06)
{
  assert Get(ExamplePP5(), "adp_hce_pct") == JNum("0.06");
  P006();
}

lemma PctPP5AdpNhce()
  ensures PctVal(Get(ExamplePP5(), "adp_nhce_pct")) == JustReal(0.05)
{
  assert Get(ExamplePP5(), "adp_nhce_pct") == JNum("0.05");
  P005();
}

lemma PctPP5AcpHce()
  ensures PctVal(Get(ExamplePP5(), "acp_hce_pct")) == JustReal(0.09)
{
  assert Get(ExamplePP5(), "acp_hce_pct") == JNum("0.09");
  P09();
}

lemma PctPP5AcpNhce()
  ensures PctVal(Get(ExamplePP5(), "acp_nhce_pct")) == JustReal(0.03)
{
  assert Get(ExamplePP5(), "acp_nhce_pct") == JNum("0.03");
  P03();
}

lemma Example2Adp()
  ensures AdpOf(ExamplePP2()) == TestCore(0.09, 0.03)
{
  PctPP2Hce();
  PctPP2Nhce();
}

lemma Example2()
  ensures AllPassOf(ExamplePP2()) == JustBool(false)
  ensures ErrorOf(ExamplePP2()) == NoStr
{
  Example2Adp();
}

lemma Example3()
  ensures AdpOf(ExamplePP3()) == NotComputed()
  ensures AcpOf(ExamplePP3()) == NotComputed()
  ensures AllPassOf(ExamplePP3()) == NoBool
  ensures ErrorOf(ExamplePP3()) == Str("missing_required_adp_percentage")
{
  assert Get(ExamplePP3(), "method") == JStr("prior_year");
}

lemma Example4()
  ensures MethodOf(ExamplePP4()) == NoStr
  ensures AdpOf(ExamplePP4()) == NotComputed()
  ensures ErrorOf(ExamplePP4()) == Str("unsupported_or_missing_method")
  ensures AcpOf(ExamplePP4()) == NotComputed()
  ensures AllPassOf(ExamplePP4()) == NoBool
{
  assert Get(ExamplePP4(), "method") == JStr("bogus");
  PctPP4Hce();
  PctPP4Nhce();
}

lemma Example5Adp()
  ensures AdpOf(ExamplePP5()) == TestCore(0.06, 0.05)
{
  PctPP5AdpHce();
  PctPP5AdpNhce();
}

lemma Example5Acp()
  ensures AcpOf(ExamplePP5()) == TestCore(0.09, 0.03)
{
  Example5Adp();
  PctPP5AcpHce();
  PctPP5AcpNhce();
}

lemma Example5b()
  ensures AllPassOf(ExamplePP5()) == JustBool(false)
{
  Example5Adp();
  Example5Acp();
  assert IsTrue(TestCore(0.06, 0.05).pass);
  assert !IsTrue(TestCore(0.09, 0.03).pass);
}

lemma PctPP6Hce()
  ensures PctVal(Get(ExamplePP6(), "adp_hce_pct")) == JustReal(0.06)
{
  assert Get(ExamplePP6(), "adp_hce_pct") == JNum("0.06");
  P006();
}

lemma PctPP6Nhce()
  ensures PctVal(Get(ExamplePP6(), "adp_nhce_pct")) == JustReal(0.05)
{
  assert Get(ExamplePP6(), "adp_nhce_pct") == JNum("0.05");
  P005();
}

lemma Example6a()
  ensures AdpOf(ExamplePP6()) == TestCore(0.06, 0.05)
  ensures AcpOf(ExamplePP6()) == NotComputed()
{
  PctPP6Hce();
  PctPP6Nhce();
}

lemma Example6b()
  ensures AllPassOf(ExamplePP6()) == JustBool(true)
{
  Example6a();
  assert IsTrue(TestCore(0.06, 0.05).pass);
}

lemma ExampleAdpBothPass()
  ensures TestCore(0.06, 0.05).allowed_max_pct == JustReal(0.07)
  ensures TestCore(0.06, 0.05).pass == JustBool(true)
  ensures TestCore(0.06, 0.05).excess_pct == JustReal(0.0)
  ensures TestCore(0.04, 0.035).allowed_max_pct == JustReal(0.055)
  ensures TestCore(0.04, 0.035).pass == JustBool(true)
{
}

lemma ExampleAdpFail()
  ensures TestCore(0.09, 0.03).allowed_max_pct == JustReal(0.05)
  ensures TestCore(0.09, 0.03).pass == JustBool(false)
  ensures TestCore(0.09, 0.03).excess_pct == JustReal(0.04)
{
}

lemma ExampleEqualityBoundary()
  ensures TestCore(0.06, 0.04).allowed_max_pct == JustReal(0.06)
  ensures TestCore(0.06, 0.04).pass == JustBool(true)
  ensures TestCore(0.06, 0.04).excess_pct == JustReal(0.0)
{
}

lemma ExampleDoubleBind()
  ensures TestCore(0.02, 0.01).allowed_max_pct == JustReal(0.02)
  ensures TestCore(0.03, 0.01).pass == JustBool(false)
  ensures TestCore(0.03, 0.01).excess_pct == JustReal(0.01)
{
}

lemma ExampleBasicBinds()
  ensures TestCore(0.12, 0.10).allowed_max_pct == JustReal(0.125)
  ensures TestCore(0.12, 0.10).pass == JustBool(true)
  ensures TestCore(0.12, 0.10).excess_pct == JustReal(0.0)
{
}

// ---- raw input readers for the contract ----

function MethodIsStr(pp: J): bool { MethodField(pp).JStr? }
function MethodText(pp: J): seq<char> { var v := MethodField(pp); if v.JStr? then v.s else "" }
function AdpHceV(pp: J): real { var o := AdpHceOf(pp); if o.JustReal? then o.v else 0.0 }
function AdpNhceV(pp: J): real { var o := AdpNhceOf(pp); if o.JustReal? then o.v else 0.0 }
function AcpHceV(pp: J): real { var o := AcpHceOf(pp); if o.JustReal? then o.v else 0.0 }
function AcpNhceV(pp: J): real { var o := AcpNhceOf(pp); if o.JustReal? then o.v else 0.0 }

// ---- the published contract ----

method TwinCompute(pp: J) returns (o: Out)
  // The method is echoed when it is "current_year" or "prior_year", else null.
  // method_out echoes current_year or prior_year, else null.
  ensures o.method_out == (if (MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) then Str(MethodText(pp)) else NoStr)
  // ADP is computed iff method is valid and both ADP percentages are finite numbers >= 0.
  ensures o.adp.computed <==> ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?)
  ensures o.adp.hce_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(AdpHceV(pp)) else NoReal)
  ensures o.adp.nhce_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(AdpNhceV(pp)) else NoReal)
  // allowed max = max(nhce * 1.25, min(nhce + 0.02, nhce * 2)), exact arithmetic.
  ensures o.adp.allowed_max_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) else NoReal)
  ensures o.adp.pass == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustBool((AdpHceV(pp) <= MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0)))) else NoBool)
  ensures o.adp.excess_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(if (AdpHceV(pp) <= MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) then 0.0 else AdpHceV(pp) - MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) else NoReal)
  // ACP is computed iff ADP is computed and both ACP percentages are valid numbers.
  ensures o.acp.computed <==> (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?)
  ensures o.acp.hce_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(AcpHceV(pp)) else NoReal)
  ensures o.acp.nhce_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(AcpNhceV(pp)) else NoReal)
  ensures o.acp.allowed_max_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))) else NoReal)
  ensures o.acp.pass == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustBool((AcpHceV(pp) <= MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0)))) else NoBool)
  ensures o.acp.excess_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(if (AcpHceV(pp) <= MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))) then 0.0 else AcpHceV(pp) - MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))) else NoReal)
  // all_tests_pass is present iff ADP is computed; true iff ADP passes and ACP is absent or passes.
  ensures o.all_tests_pass == (if !((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then NoBool else JustBool((AdpHceV(pp) <= MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) && (!(((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) || (AcpHceV(pp) <= MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))))))
  // error_out cases cover every input.
  ensures !(MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) ==> o.err_out == Str("unsupported_or_missing_method")
  ensures (MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && !((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) ==> o.err_out == Str("missing_required_adp_percentage")
  ensures (MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) ==> o.err_out == NoStr
{
  var adp := AdpOf(pp);
  var acp := AcpOf(pp);
  o := Out(MethodOf(pp), adp, acp, AllPassOf(pp), ErrorOf(pp));
}

method TwinComputeFull(pp: J) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.method_out == (if (MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) then Str(MethodText(pp)) else NoStr);
  assert o.adp.computed <==> ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?);
  assert o.adp.hce_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(AdpHceV(pp)) else NoReal);
  assert o.adp.nhce_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(AdpNhceV(pp)) else NoReal);
  assert o.adp.allowed_max_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) else NoReal);
  assert o.adp.pass == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustBool((AdpHceV(pp) <= MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0)))) else NoBool);
  assert o.adp.excess_pct == (if ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then JustReal(if (AdpHceV(pp) <= MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) then 0.0 else AdpHceV(pp) - MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) else NoReal);
  assert o.acp.computed <==> (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?);
  assert o.acp.hce_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(AcpHceV(pp)) else NoReal);
  assert o.acp.nhce_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(AcpNhceV(pp)) else NoReal);
  assert o.acp.allowed_max_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))) else NoReal);
  assert o.acp.pass == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustBool((AcpHceV(pp) <= MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0)))) else NoBool);
  assert o.acp.excess_pct == (if (((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) then JustReal(if (AcpHceV(pp) <= MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))) then 0.0 else AcpHceV(pp) - MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))) else NoReal);
  assert o.all_tests_pass == (if !((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) then NoBool else JustBool((AdpHceV(pp) <= MaxR(AdpNhceV(pp) * 1.25, MinR(AdpNhceV(pp) + 0.02, AdpNhceV(pp) * 2.0))) && (!(((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) && AcpHceOf(pp).JustReal? && AcpNhceOf(pp).JustReal?) || (AcpHceV(pp) <= MaxR(AcpNhceV(pp) * 1.25, MinR(AcpNhceV(pp) + 0.02, AcpNhceV(pp) * 2.0))))));
  assert !(MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) ==> o.err_out == Str("unsupported_or_missing_method");
  assert (MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && !((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) ==> o.err_out == Str("missing_required_adp_percentage");
  assert (MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && ((MethodIsStr(pp) && (MethodText(pp) == "current_year" || MethodText(pp) == "prior_year")) && AdpHceOf(pp).JustReal? && AdpNhceOf(pp).JustReal?) ==> o.err_out == NoStr;
}
