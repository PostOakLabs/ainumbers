// Model of compute(pp).output_payload for the tokenized fund collateral validator.
// The raw parameter object is tagged by value kind; JUndef marks an absent
// property. Numbers arrive as decimal text and are read as exact reals.
// All arithmetic is exact; the deliberate rounding to two decimals is modelled
// explicitly as floor(v * 100 + 0.5) / 100.
// compliance_flags is outside output_payload and is not modelled.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>)
datatype NRes = NFin(value: real) | NPosInf | NNegInf | NNaN
datatype Out = Out(
  eligibility: seq<char>,
  haircut_applied: real,
  adjusted_collateral_value: real,
  hqla_tier: seq<char>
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

function FundField(pp: J): J { Get(pp, "fund_type") }
function UseField(pp: J): J { Get(pp, "collateral_use") }
function DlaField(pp: J): J { Get(pp, "daily_liquid_assets_pct") }
function WlaField(pp: J): J { Get(pp, "weekly_liquid_assets_pct") }
function NavField(pp: J): J { Get(pp, "nav") }
function TfvField(pp: J): J { Get(pp, "total_fund_value") }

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
    if MantValid(s) then NFin(MantVal(s)) else NNaN
  else
    var mt := s[..e];
    var et := s[e + 1..];
    if !MantValid(mt) then NNaN
    else if |et| == 0 then NNaN
    else
      var es := if et[0] == '+' || et[0] == '-' then et[1..] else et;
      if |es| == 0 || !AllDig(es) then NNaN
      else
        var ex := ExpVal(et);
        if ex > 400 then (if |mt| > 0 && mt[0] == '-' then NNegInf else NPosInf)
        else if ex < -400 then NFin(0.0)
        else NFin(MantVal(mt) * (if ex >= 0 then Pow10(ex as nat) else Recip10((-ex) as nat)))
}

function IsHexC(c: char): bool
{
  IsDigC(c) || ('a' <= c && c <= 'f') || ('A' <= c && c <= 'F')
}

function {:fuel 40} AllHex(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsHexC(s[0]) && AllHex(s[1..])
}

function HexValC(c: char): int
{
  if IsDigC(c) then DigVal(c) else if 'a' <= c && c <= 'f' then c as int - 87 else c as int - 55
}

function {:fuel 40} HexVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else HexVal(s[..|s| - 1]) * 16 + HexValC(s[|s| - 1])
}

function {:fuel 40} AllIn(s: seq<char>, lo: char, hi: char): bool
  decreases |s|
{
  if |s| == 0 then true else lo <= s[0] <= hi && AllIn(s[1..], lo, hi)
}

function {:fuel 40} BaseVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0 else BaseVal(s[..|s| - 1], base) * base + (s[|s| - 1] as int - 48)
}

function {:fuel 20} ParseStr(s: seq<char>): NRes
{
  var t := Trim(s);
  if |t| == 0 then NFin(0.0)
  else if t == "Infinity" || t == "+Infinity" then NPosInf
  else if t == "-Infinity" then NNegInf
  else if t == "NaN" then NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    if AllHex(t[2..]) then NFin(HexVal(t[2..]) as real) else NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    if AllIn(t[2..], '0', '7') then NFin(BaseVal(t[2..], 8) as real) else NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    if AllIn(t[2..], '0', '1') then NFin(BaseVal(t[2..], 2) as real) else NNaN
  else ParseDec(t)
}

function ArrElemNum(v: J): NRes
{
  match v
  case JUndef => NFin(0.0)
  case JNull => NFin(0.0)
  case JNum(text) => ParseStr(text)
  case JStr(s) => ParseStr(s)
  case JArr(_) => NNaN
  case JBool(_) => NNaN
  case JObj(_) => NNaN
}

function NumberOf(v: J): NRes
{
  match v
  case JUndef => NFin(0.0)
  case JNull => NFin(0.0)
  case JBool(b) => NFin(if b then 1.0 else 0.0)
  case JNum(text) => ParseStr(text)
  case JStr(s) => ParseStr(s)
  case JArr(items) =>
    if |items| == 0 then NFin(0.0)
    else if |items| == 1 then ArrElemNum(items[0])
    else NNaN
  case JObj(_) => NNaN
}

// ---- decided input values ----

function FundText(pp: J): seq<char>
{
  var v := FundField(pp);
  if v.JStr? then v.s else ""
}

function UseText(pp: J): seq<char>
{
  var v := UseField(pp);
  if v.JStr? then v.s else ""
}

// Missing numeric inputs make comparisons false (undefined coerces to NaN);
// present values use the same number rules as Number().
function RawNumOf(v: J): NRes
{
  if v.JUndef? then NNaN else NumberOf(v)
}

function DlaOf(pp: J): NRes { RawNumOf(DlaField(pp)) }
function WlaOf(pp: J): NRes { RawNumOf(WlaField(pp)) }
function NavOf(pp: J): NRes { RawNumOf(NavField(pp)) }

function TfvOf(pp: J): real
{
  var n := NumberOf(TfvField(pp));
  if n.NFin? then n.value else 0.0
}

// ---- exact core rules ----

function SecRegime(t: seq<char>): bool
{
  t == "sec_govt_mmf" || t == "sec_retail_prime_mmf" || t == "sec_inst_prime_mmf"
}

function EuRegime(t: seq<char>): bool
{
  t == "eu_cnav" || t == "eu_lvnav" || t == "eu_vnav"
}

function GovtFund(t: seq<char>): bool
{
  t == "sec_govt_mmf" || t == "other_govt_fund" || t == "eu_cnav"
}

function NumLt(r: NRes, limit: real): bool
{
  if r.NFin? then r.value < limit else r.NNegInf?
}

function NavClose(r: NRes): bool
{
  if r.NFin? then
    (if r.value >= 1.0 then r.value - 1.0 else 1.0 - r.value) < 0.0001
  else false
}

function NavFar(r: NRes): bool
{
  if r.NFin? then
    (if r.value >= 1.0 then r.value - 1.0 else 1.0 - r.value) > 0.0020
  else (r.NPosInf? || r.NNegInf?)
}

function HardFailCore(t: seq<char>, dla: NRes, wla: NRes, nav: NRes, cu: seq<char>): bool
{
  (SecRegime(t) && NumLt(dla, 25.0)) || (SecRegime(t) && NumLt(wla, 50.0))
  || (t == "sec_inst_prime_mmf" && NavClose(nav))
  || (EuRegime(t) && NumLt(dla, if t == "eu_vnav" then 7.5 else 10.0))
  || (EuRegime(t) && NumLt(wla, if t == "eu_vnav" then 15.0 else 30.0))
  || (t == "eu_lvnav" && NavFar(nav))
  || cu == "repo_collateral"
}

function EligibilityCore(t: seq<char>, dla: NRes, wla: NRes, nav: NRes, cu: seq<char>): seq<char>
{
  if cu == "repo_collateral" || HardFailCore(t, dla, wla, nav, cu) then "INELIGIBLE"
  else if cu == "im_derivative" || cu == "vm_derivative" then "ELIGIBLE_WITH_CONDITIONS"
  else "ELIGIBLE"
}

function HaircutCore(t: seq<char>): real
{
  if GovtFund(t) then 0.0 else 0.10
}

function Round2(v: real): real
{
  (((v * 100.0) + 0.5).Floor as real) / 100.0
}

function AdjustedCore(t: seq<char>, tfv: real): real
{
  Round2(tfv * (1.0 - HaircutCore(t)))
}

// ---- output formulas ----

function EligibilityOf(pp: J): seq<char>
{
  EligibilityCore(FundText(pp), DlaOf(pp), WlaOf(pp), NavOf(pp), UseText(pp))
}

function HaircutOf(pp: J): real
{
  HaircutCore(FundText(pp))
}

function AdjustedOf(pp: J): real
{
  AdjustedCore(FundText(pp), TfvOf(pp))
}

// ---- helper lemmas ----

lemma RegimeTextPins()
  ensures SecRegime("sec_govt_mmf") && SecRegime("sec_retail_prime_mmf") && SecRegime("sec_inst_prime_mmf")
  ensures EuRegime("eu_cnav") && EuRegime("eu_lvnav") && EuRegime("eu_vnav")
  ensures GovtFund("sec_govt_mmf") && GovtFund("other_govt_fund") && GovtFund("eu_cnav")
  ensures !GovtFund("eu_lvnav") && !GovtFund("eu_vnav")
  ensures !SecRegime("eu_cnav") && !EuRegime("sec_govt_mmf")
{
}

lemma ExampleMinimal()
  ensures EligibilityCore("sec_govt_mmf", NFin(30.0), NFin(60.0), NFin(1.0), "lender_collateral") == "ELIGIBLE"
  ensures HaircutCore("sec_govt_mmf") == 0.0
  ensures AdjustedCore("sec_govt_mmf", 123.456) == 123.46
  ensures AdjustedCore("sec_govt_mmf", 1000000.0) == 1000000.0
{
}

lemma ExampleInstPrimeWla29()
  ensures EligibilityCore("sec_inst_prime_mmf", NFin(40.0), NFin(29.0), NFin(0.9995), "lender_collateral") == "INELIGIBLE"
  ensures HaircutCore("sec_inst_prime_mmf") == 0.10
  ensures AdjustedCore("sec_inst_prime_mmf", 1000000.0) == 900000.0
{
}

lemma ExampleInstPrimeWla55()
  ensures EligibilityCore("sec_inst_prime_mmf", NFin(40.0), NFin(55.0), NFin(0.9995), "lender_collateral") == "ELIGIBLE"
  ensures AdjustedCore("sec_inst_prime_mmf", 1000000.0) == 900000.0
{
}

lemma ExampleSecDlaBreach()
  ensures EligibilityCore("sec_retail_prime_mmf", NFin(24.99), NFin(50.0), NFin(1.0), "lender_collateral") == "INELIGIBLE"
  ensures EligibilityCore("sec_retail_prime_mmf", NFin(25.0), NFin(50.0), NFin(1.0), "lender_collateral") == "ELIGIBLE"
{
}

lemma ExampleInstPrimeFnav()
  ensures EligibilityCore("sec_inst_prime_mmf", NFin(40.0), NFin(60.0), NFin(0.99995), "lender_collateral") == "INELIGIBLE"
  ensures EligibilityCore("sec_inst_prime_mmf", NFin(40.0), NFin(60.0), NFin(0.9999), "lender_collateral") == "ELIGIBLE"
{
}

lemma ExampleEuVnav()
  ensures EligibilityCore("eu_vnav", NFin(7.5), NFin(15.0), NFin(1.0), "lender_collateral") == "ELIGIBLE"
  ensures EligibilityCore("eu_vnav", NFin(7.49), NFin(15.0), NFin(1.0), "lender_collateral") == "INELIGIBLE"
  ensures EligibilityCore("eu_vnav", NFin(7.5), NFin(14.99), NFin(1.0), "lender_collateral") == "INELIGIBLE"
  ensures HaircutCore("eu_vnav") == 0.10
{
}

lemma ExampleEuCnavHaircut()
  ensures HaircutCore("eu_cnav") == 0.0
  ensures EligibilityCore("eu_cnav", NFin(10.0), NFin(30.0), NFin(1.0), "im_derivative") == "ELIGIBLE_WITH_CONDITIONS"
  ensures EligibilityCore("eu_cnav", NFin(10.0), NFin(30.0), NFin(1.0), "other") == "ELIGIBLE"
  ensures AdjustedCore("eu_cnav", 500.0) == 500.0
{
}

lemma ExampleRepoAndLvnav()
  ensures EligibilityCore("sec_govt_mmf", NFin(30.0), NFin(60.0), NFin(1.0), "repo_collateral") == "INELIGIBLE"
  ensures EligibilityCore("eu_lvnav", NFin(20.0), NFin(40.0), NFin(1.0021), "lender_collateral") == "INELIGIBLE"
  ensures EligibilityCore("eu_lvnav", NFin(20.0), NFin(40.0), NFin(1.0020), "lender_collateral") == "ELIGIBLE"
  ensures HaircutCore("eu_lvnav") == 0.10
{
}

lemma ParsePins1()
  ensures NumberOf(JUndef) == NFin(0.0)
  ensures NumberOf(JNull) == NFin(0.0)
  ensures NumberOf(JBool(true)) == NFin(1.0)
  ensures NumberOf(JBool(false)) == NFin(0.0)
  ensures !NumLt(RawNumOf(JUndef), 25.0)
  ensures NumLt(NumberOf(JNull), 25.0)
  ensures TfvOf(JObj([])) == 0.0
  ensures TfvOf(JObj([("total_fund_value", JStr("abc"))])) == 0.0
  ensures !NumLt(RawNumOf(Get(JNum("1"), "nav")), 25.0)
{
}

lemma ParsePins2()
  ensures NumberOf(JNum("40")) == NFin(40.0)
  ensures NumberOf(JArr([JNum("30")])) == NFin(30.0)
  ensures NumberOf(JArr([JNull])) == NFin(0.0)
  ensures NumberOf(JStr("Infinity")) == NPosInf
  ensures NumberOf(JStr("-Infinity")) == NNegInf
  ensures NumberOf(JStr("NaN")) == NNaN
  ensures NumberOf(JArr([JNum("1"), JNum("2")])) == NNaN
  ensures NavFar(NPosInf) && NavFar(NNegInf) && !NavClose(NPosInf)
{
}

lemma ParsePins3()
  ensures Trim(" 12.5 ") == "12.5"
  ensures Trim("\t5\n") == "5"
  ensures MantVal("12.5") == 12.5
  ensures ParseDec("12.5") == NFin(12.5)
  ensures ParseStr(" 12.5 ") == NFin(12.5)
  ensures NumberOf(JStr(" 12.5 ")) == NFin(12.5)
{
  assert MantBody("12.5") == "12.5";
  assert DotPos("12.5") == 2;
  assert AllDig("12") && AllDig("5");
  assert MantValidU("12.5");
  assert DVal("12") == 12 && DVal("5") == 5;
  assert Recip10(1) == 0.1;
  assert MantValU("12.5") == 12.5;
  assert EPos("12.5") == -1;
  assert TrimL(" 12.5 ") == "12.5 " && TrimR("12.5 ") == "12.5";
}

lemma ParsePins4()
  ensures MantVal("1.005") == 1.005
  ensures NumberOf(JNum("1.005")) == NFin(1.005)
{
  assert DotPos("1.005") == 1;
  assert DVal("1") == 1 && DVal("005") == 5;
  assert Recip10(3) == 0.001;
  assert MantValU("1.005") == 1.005;
}

lemma ParsePins5()
  ensures MantVal("2.675") == 2.675
  ensures NumberOf(JNum("2.675")) == NFin(2.675)
{
  assert DotPos("2.675") == 1;
  assert DVal("2") == 2 && DVal("675") == 675;
  assert Recip10(3) == 0.001;
  assert MantValU("2.675") == 2.675;
}

lemma ParsePins6()
  ensures NumberOf(JNum("0x10")) == NFin(16.0)
  ensures NumberOf(JNum("0b101")) == NFin(5.0)
{
}

lemma ParsePins7()
  ensures ExpVal("2") == 2
  ensures Pow10(2) == 100.0
  ensures MantVal("1") * Pow10(2) == 100.0
  ensures ParseDec("1e2") == NFin(100.0)
  ensures NumberOf(JNum("1e2")) == NFin(100.0)
{
  assert EPos("1e2") == 1;
  assert MantValid("1");
  assert AllDig("2");
}

lemma ParsePins8()
  ensures ExpVal("-2") == -2
  ensures Recip10(2) == 0.01
  ensures MantVal("+2.5") == 2.5
  ensures ParseDec("1.5e-2") == NFin(0.015)
  ensures NumberOf(JNum("1.5e-2")) == NFin(0.015)
{
  assert EPos("1.5e-2") == 3;
  assert MantVal("1.5") == 1.5;
  assert AllDig("2");
  assert MantVal("1.5") * Recip10(2) == 0.015;
}

lemma RoundPins()
  ensures AdjustedCore("sec_govt_mmf", 0.994) == 0.99
  ensures AdjustedCore("sec_govt_mmf", 0.995) == 1.0
  ensures AdjustedCore("sec_govt_mmf", 0.005) == 0.01
  ensures AdjustedCore("eu_lvnav", 100.0) == 90.0
  ensures AdjustedCore("eu_cnav", 0.0) == 0.0
{
}

lemma FieldKeyPins()
  ensures EligibilityOf(JObj([("fund_type", JStr("sec_govt_mmf")), ("daily_liquid_assets_pct", JNum("30")), ("collateral_use", JStr("lender_collateral"))])) == "ELIGIBLE"
  ensures EligibilityOf(JObj([("fund_type", JStr("sec_govt_mmf")), ("daily_liquid_assets_pct", JNum("30"))])) == "ELIGIBLE"
  ensures HaircutOf(JObj([("fund_type", JStr("eu_cnav"))])) == 0.0
  ensures HaircutOf(JObj([("fund_type", JStr("eu_lvnav"))])) == 0.10
{
}

lemma KeyPinDla()
  ensures EligibilityOf(JObj([("fund_type", JStr("sec_govt_mmf")), ("daily_liquid_assets_pct", JNum("24")), ("weekly_liquid_assets_pct", JNum("60")), ("nav", JNum("1")), ("collateral_use", JStr("lender_collateral"))])) == "INELIGIBLE"
{
}

lemma KeyPinWla()
  ensures EligibilityOf(JObj([("fund_type", JStr("sec_govt_mmf")), ("weekly_liquid_assets_pct", JNum("40"))])) == "INELIGIBLE"
{
}

lemma KeyPinLvnavFar()
  ensures EligibilityOf(JObj([("fund_type", JStr("eu_lvnav")), ("nav", JNum("1.0021")), ("collateral_use", JStr("im_derivative"))])) == "INELIGIBLE"
  ensures NavFar(NFin(1.0021))
{
}

lemma KeyPinLvnavEdge()
  ensures !NavFar(NFin(1.0020))
  ensures EligibilityOf(JObj([("fund_type", JStr("eu_lvnav")), ("nav", JNum("1")), ("collateral_use", JStr("im_derivative"))])) == "ELIGIBLE_WITH_CONDITIONS"
{
}

lemma KeyPinFnav()
  ensures NavClose(NFin(0.99995))
  ensures EligibilityOf(JObj([("fund_type", JStr("sec_inst_prime_mmf")), ("nav", JNum("1")), ("collateral_use", JStr("none"))])) == "INELIGIBLE"
{
}

lemma AdjustedPin1()
  ensures AdjustedOf(JObj([("fund_type", JStr("sec_govt_mmf")), ("total_fund_value", JNum("100"))])) == 100.0
{
}

lemma AdjustedPin2()
  ensures AdjustedOf(JObj([("fund_type", JStr("sec_inst_prime_mmf")), ("total_fund_value", JNum("100"))])) == 90.0
{
}

lemma AdjustedPin3()
  ensures AdjustedCore("eu_cnav", 1.005) == 1.01
  ensures AdjustedOf(JObj([("fund_type", JStr("eu_cnav")), ("total_fund_value", JNum("2"))])) == 2.0
{
}

lemma AdjustedPin4()
  ensures HaircutCore("") == 0.10
  ensures AdjustedOf(JObj([("total_fund_value", JNum("2"))])) == 1.8
{
  var pp := JObj([("total_fund_value", JNum("2"))]);
  assert FundText(pp) == "";
  assert TfvOf(pp) == 2.0;
  assert AdjustedCore("", 2.0) == 1.8;
}

lemma AdjustedPin5()
  ensures AdjustedOf(JObj([("fund_type", JStr("sec_govt_mmf")), ("total_fund_value", JNull)])) == 0.0
{
}

lemma AdjustedPin6()
  ensures AdjustedOf(JObj([("fund_type", JStr("sec_govt_mmf"))])) == 0.0
{
}

// ---- direct rule readers used by the contract ----

function Below(r: NRes, limit: real): bool
{
  if r.NFin? then r.value < limit else r.NNegInf?
}

function NavAbsLt(pp: J, eps: real): bool
{
  var r := NavOf(pp);
  r.NFin? && (if r.value >= 1.0 then r.value - 1.0 else 1.0 - r.value) < eps
}

function NavAbsGt(pp: J, eps: real): bool
{
  var r := NavOf(pp);
  if r.NFin? then (if r.value >= 1.0 then r.value - 1.0 else 1.0 - r.value) > eps
  else (r.NPosInf? || r.NNegInf?)
}

// ---- the published contract ----

method TwinCompute(pp: J) returns (o: Out)
  // The eligibility verdict from the fund regime liquidity checks, the
  // collateral-use hard fail and warning rules.
  // Eligibility is refused for repo collateral or any liquidity/Nav breach:
  // SEC DLA < 25, WLA < 50; EU DLA < 10 (7.5 for vnav), WLA < 30 (15 for vnav);
  // SEC inst prime with |nav - 1| < 0.0001; EU lvnav with |nav - 1| > 0.0020.
  ensures (UseText(pp) == "repo_collateral" || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(DlaOf(pp), 25.0)) || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(WlaOf(pp), 50.0)) || (FundText(pp) == "sec_inst_prime_mmf" && NavAbsLt(pp, 0.0001)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(DlaOf(pp), if FundText(pp) == "eu_vnav" then 7.5 else 10.0)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(WlaOf(pp), if FundText(pp) == "eu_vnav" then 15.0 else 30.0)) || (FundText(pp) == "eu_lvnav" && NavAbsGt(pp, 0.0020))) ==> o.eligibility == "INELIGIBLE"
  ensures !(UseText(pp) == "repo_collateral" || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(DlaOf(pp), 25.0)) || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(WlaOf(pp), 50.0)) || (FundText(pp) == "sec_inst_prime_mmf" && NavAbsLt(pp, 0.0001)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(DlaOf(pp), if FundText(pp) == "eu_vnav" then 7.5 else 10.0)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(WlaOf(pp), if FundText(pp) == "eu_vnav" then 15.0 else 30.0)) || (FundText(pp) == "eu_lvnav" && NavAbsGt(pp, 0.0020))) && (UseText(pp) == "im_derivative" || UseText(pp) == "vm_derivative") ==> o.eligibility == "ELIGIBLE_WITH_CONDITIONS"
  ensures !(UseText(pp) == "repo_collateral" || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(DlaOf(pp), 25.0)) || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(WlaOf(pp), 50.0)) || (FundText(pp) == "sec_inst_prime_mmf" && NavAbsLt(pp, 0.0001)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(DlaOf(pp), if FundText(pp) == "eu_vnav" then 7.5 else 10.0)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(WlaOf(pp), if FundText(pp) == "eu_vnav" then 15.0 else 30.0)) || (FundText(pp) == "eu_lvnav" && NavAbsGt(pp, 0.0020))) && !(UseText(pp) == "im_derivative" || UseText(pp) == "vm_derivative") ==> o.eligibility == "ELIGIBLE"
  // The haircut is 0 for sec_govt_mmf, other_govt_fund or eu_cnav; else 0.10.
  ensures o.haircut_applied == (if (FundText(pp) == "sec_govt_mmf" || FundText(pp) == "other_govt_fund" || FundText(pp) == "eu_cnav") then 0.0 else 0.10)
  // Adjusted value: total_fund_value (non-finite counts as 0) times 1 for
  // government funds or 0.9 otherwise, rounded half up to 2 decimals.
  ensures o.adjusted_collateral_value == Round2(TfvOf(pp) * (if (FundText(pp) == "sec_govt_mmf" || FundText(pp) == "other_govt_fund" || FundText(pp) == "eu_cnav") then 1.0 else 0.9))
  // The HQLA tier is always the fixed text NON_HQLA.
  ensures o.hqla_tier == "NON_HQLA"
{
  o := Out(EligibilityOf(pp), HaircutOf(pp), AdjustedOf(pp), "NON_HQLA");
}

method TwinComputeFull(pp: J) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert (UseText(pp) == "repo_collateral" || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(DlaOf(pp), 25.0)) || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(WlaOf(pp), 50.0)) || (FundText(pp) == "sec_inst_prime_mmf" && NavAbsLt(pp, 0.0001)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(DlaOf(pp), if FundText(pp) == "eu_vnav" then 7.5 else 10.0)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(WlaOf(pp), if FundText(pp) == "eu_vnav" then 15.0 else 30.0)) || (FundText(pp) == "eu_lvnav" && NavAbsGt(pp, 0.0020))) ==> o.eligibility == "INELIGIBLE";
  assert !(UseText(pp) == "repo_collateral" || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(DlaOf(pp), 25.0)) || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(WlaOf(pp), 50.0)) || (FundText(pp) == "sec_inst_prime_mmf" && NavAbsLt(pp, 0.0001)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(DlaOf(pp), if FundText(pp) == "eu_vnav" then 7.5 else 10.0)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(WlaOf(pp), if FundText(pp) == "eu_vnav" then 15.0 else 30.0)) || (FundText(pp) == "eu_lvnav" && NavAbsGt(pp, 0.0020))) && (UseText(pp) == "im_derivative" || UseText(pp) == "vm_derivative") ==> o.eligibility == "ELIGIBLE_WITH_CONDITIONS";
  assert !(UseText(pp) == "repo_collateral" || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(DlaOf(pp), 25.0)) || ((FundText(pp) == "sec_govt_mmf" || FundText(pp) == "sec_retail_prime_mmf" || FundText(pp) == "sec_inst_prime_mmf") && Below(WlaOf(pp), 50.0)) || (FundText(pp) == "sec_inst_prime_mmf" && NavAbsLt(pp, 0.0001)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(DlaOf(pp), if FundText(pp) == "eu_vnav" then 7.5 else 10.0)) || ((FundText(pp) == "eu_cnav" || FundText(pp) == "eu_lvnav" || FundText(pp) == "eu_vnav") && Below(WlaOf(pp), if FundText(pp) == "eu_vnav" then 15.0 else 30.0)) || (FundText(pp) == "eu_lvnav" && NavAbsGt(pp, 0.0020))) && !(UseText(pp) == "im_derivative" || UseText(pp) == "vm_derivative") ==> o.eligibility == "ELIGIBLE";
  assert o.haircut_applied == (if (FundText(pp) == "sec_govt_mmf" || FundText(pp) == "other_govt_fund" || FundText(pp) == "eu_cnav") then 0.0 else 0.10);
  assert o.adjusted_collateral_value == Round2(TfvOf(pp) * (if (FundText(pp) == "sec_govt_mmf" || FundText(pp) == "other_govt_fund" || FundText(pp) == "eu_cnav") then 1.0 else 0.9));
  assert o.hqla_tier == "NON_HQLA";
}
