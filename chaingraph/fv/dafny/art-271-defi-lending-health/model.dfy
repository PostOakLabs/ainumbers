datatype Num = Finite(num:real) | NonNumeric | ConversionError
// J carries raw kind, Number conversion, and the raw and lowercased string projections.
datatype J = J(kind:string, n:Num, raw:string, lower:string, truth:bool)
datatype Text = Absent | Present(text:string)
datatype Config = Config(threshold:Num, bonus:Num, cr:bool, mechanism:Text, note:Text)
datatype Position = Position(protocol:string, cfg:Config, c:real, d:real, p:real, t:Num, b:Num, a:real)
const Missing := J("missing",NonNumeric,"","",false)
const Safe := 9007199254740991.0
const Max64 := 179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368.0
function Raw(pp:map<string,J>, k:string):J { if k in pp then pp[k] else Missing }
function NumberOr(x:Num, fallback:Num):Num { if x.Finite? then x else fallback }
function OrZero(x:Num):real { if x.Finite? then x.num else 0.0 }
function Max(a:real,b:real):real { if a >= b then a else b }
function Min(a:real,b:real):real { if a <= b then a else b }
function Magnitude(x:real):real { if x < 0.0 then -x else x }
function Ratio(a:real,b:real):real { if b == 0.0 then 0.0 else a/b }
function R(v:real, scale:real):real { Ratio((v*scale+0.5).Floor as real,scale) }
predicate Throws(pp:map<string,J>) { (Raw(pp,"protocol").truth && Raw(pp,"protocol").kind != "string") || Raw(pp,"collateral_value_usd").n.ConversionError? || Raw(pp,"debt_value_usd").n.ConversionError? || Raw(pp,"collateral_price_usd").n.ConversionError? || Raw(pp,"liquidation_threshold_pct").n.ConversionError? || Raw(pp,"liquidation_bonus_pct").n.ConversionError? || Raw(pp,"collateral_amount").n.ConversionError? }
function Protocol(pp:map<string,J>):string { if Raw(pp,"protocol").truth then Raw(pp,"protocol").lower else "aave" }
function Params(protocol:string):Config {
  if protocol == "morpho" then Config(Finite(86.0),Finite(3.5),false,Present("mev_auction"),Present("Morpho Blue: permissionless MEV-auction liquidation. Bonus is market-determined per-vault curator (0-5%); full position may be liquidated. More capital-efficient; higher liquidation severity than Aave."))
  else if protocol == "fluid" then Config(Finite(90.0),Finite(2.0),false,Present("continuous"),Present("Fluid: continuous liquidation curve. As health drops below threshold, liquidatable amount increases continuously rather than discretely. Reduces cascades; partial liquidation always available."))
  else if protocol == "sky" then Config(Finite(170.0),Finite(13.0),true,Present("dutch_auction"),Present("Sky (MakerDAO v2): Clipper Dutch-auction. Price starts at collateral_value * multiplier and decays over time. Liquidation Ratio = minimum collateral/debt ratio. DAI/USDS debt; WETH/stETH collateral typical."))
  else if protocol == "liquity_v2" then Config(Finite(110.0),Finite(10.0),true,Present("dutch_auction"),Present("Liquity v2: Dutch-auction liquidation. Minimum Collateral Ratio (MCR) 110%. Stability Pool absorbs BOLD and earns collateral at discount. Recovery mode tightens to 150% CR."))
  else if protocol == "constructor" || protocol == "__proto__" then Config(NonNumeric,NonNumeric,false,Absent,Absent)
  else Config(Finite(83.0),Finite(5.0),false,Present("fixed_bonus"),Present("Aave v3 fixed 5% liquidation bonus; close factor 50% (up to 100% when HF < 0.95). Any address may trigger liquidation. ETH/USDC main market default thresholds."))
}
function Threshold(x:Num):Num { if x.Finite? then Finite(Max(1.0,Min(500.0,x.num))) else NonNumeric }
function Bonus(x:Num):Num { if x.Finite? then Finite(Max(0.0,x.num)) else NonNumeric }
function Collateral(pp:map<string,J>):real { Max(0.0,OrZero(NumberOr(Raw(pp,"collateral_value_usd").n,Finite(10000.0)))) }
function Debt(pp:map<string,J>):real { Max(0.0,OrZero(NumberOr(Raw(pp,"debt_value_usd").n,Finite(5000.0)))) }
function Price(pp:map<string,J>):real { Max(0.000001,OrZero(NumberOr(Raw(pp,"collateral_price_usd").n,Finite(2000.0)))) }
function Amount(pp:map<string,J>):real {
  Max(0.0,OrZero(NumberOr(Raw(pp,"collateral_amount").n,Finite(Ratio(Collateral(pp),Price(pp))))))
}
function PositionOf(pp:map<string,J>):Position {
  var proto := Protocol(pp); var cfg := Params(proto);
  Position(proto,cfg,Collateral(pp),Debt(pp),Price(pp),
    Threshold(NumberOr(Raw(pp,"liquidation_threshold_pct").n,cfg.threshold)),
    Bonus(NumberOr(Raw(pp,"liquidation_bonus_pct").n,cfg.bonus)),Amount(pp))
}
function T(x:Position):real { OrZero(x.t) }
function B(x:Position):real { OrZero(x.b) }
function LtvBase(x:Position):real { if x.d > 0.0 && x.c > 0.0 then Ratio(x.d,x.c)*100.0 else 0.0 }
function HfBase(x:Position):real {
  if x.d <= 0.0 then 9999.0 else if !x.t.Finite? then 0.0
  else if x.cfg.cr then Ratio(Ratio(x.c,x.d)*100.0,T(x)) else Ratio(x.c*(T(x)/100.0),x.d)
}
function Hf(x:Position):real { R(HfBase(x),1000000.0) }
function Status(h:real):string {
  if h >= 2.0 then "SAFE" else if h >= 1.25 then "WATCH" else if h >= 1.0 then "WARNING" else "LIQUIDATABLE"
}
predicate HasPrice(x:Position) { x.a > 0.0 && x.d > 0.0 }
function LiqBase(x:Position):real {
  if !HasPrice(x) || !x.t.Finite? then 0.0
  else if x.cfg.cr then Ratio(x.d*(T(x)/100.0),x.a) else Ratio(x.d,(x.a*T(x))/100.0)
}
function Liq(x:Position):Num { if HasPrice(x) then Finite(R(LiqBase(x),1000000.0)) else NonNumeric }
function DistBase(x:Position):real { Ratio(x.p-OrZero(Liq(x)),x.p)*100.0 }
function Dist(x:Position):Num { if HasPrice(x) then Finite(R(DistBase(x),10000.0)) else NonNumeric }
function MaxDebt(x:Position):real { if x.cfg.cr then Ratio(x.c,T(x)/100.0) else x.c*(T(x)/100.0) }
function BorrowBase(x:Position):real { if x.t.Finite? then Max(0.0,MaxDebt(x)-x.d) else 0.0 }
function PenaltyBase(x:Position):real { x.d*B(x)/100.0 }
function BufferBase(x:Position):real { Max(0.0,Ratio(Hf(x)-1.0,Max(0.001,Hf(x)))*100.0) }
function Flags(x:Position):seq<string> {
  var h := Hf(x);
  (if h < 1.0 then ["LIQUIDATABLE"] else if h < 1.1 then ["CRITICAL_RISK"]
   else if h < 1.25 then ["HIGH_LIQUIDATION_RISK"] else if h < 1.5 then ["ELEVATED_RISK"] else []) +
  (if x.t.Finite? && !x.cfg.cr && R(LtvBase(x),10000.0) > T(x) then ["ABOVE_LIQ_THRESHOLD"] else [])
}
function Large(x:J):bool { x.n.Finite? && Magnitude(x.n.num)>Safe }
function RawOutside(pp:map<string,J>):bool {
  Large(Raw(pp,"collateral_value_usd")) ||
  Large(Raw(pp,"debt_value_usd")) ||
  Large(Raw(pp,"collateral_price_usd")) ||
  Large(Raw(pp,"liquidation_threshold_pct")) ||
  Large(Raw(pp,"liquidation_bonus_pct")) ||
  Large(Raw(pp,"collateral_amount"))
}
function Overflow(x:Position):bool {
  (x.c > 0.0 && x.d > 0.0 && Magnitude(Ratio(x.d,x.c)) > Max64) ||
  (x.d > 0.0 && x.cfg.cr && Magnitude(Ratio(x.c,x.d)*100.0)>Max64) ||
  Magnitude(HfBase(x)*1000000.0)>Max64 || Magnitude(LtvBase(x)*10000.0)>Max64 ||
  Magnitude(LiqBase(x)*1000000.0)>Max64 ||
  (HasPrice(x) && Magnitude(DistBase(x)*10000.0)>Max64)
}
// With bounded operands, all other steps are bounded: amount default <= Safe*1e6,
// penalty product <= Safe^2, maximum debt <= Safe*100, price >= 1e-6,
// threshold/default clamping is finite when available, and buffer <= 100 before scaling.
function IsOutside(pp:map<string,J>):bool { RawOutside(pp) || Overflow(PositionOf(pp)) }
const table_version := "DEFI-LENDING-PROTOCOLS-2024"
const table_source := "Aave v3 Risk Parameters 2024; Morpho Blue vault documentation; Fluid Protocol 2024; Sky (MakerDAO v2) Clipper liquidation; Liquity v2 specification. HF formula: collateral * liq_threshold / debt (Aave-style). Sky/Liquity use collateral-ratio mode. Not live oracle data."
const regulatory_basis := "DeFi lending is unregulated in most jurisdictions. Health factor and liquidation prices are computed from protocol parameters entered by the user; this is not a live risk monitor. Protocol parameters change via governance vote."
const pii_note := "ZERO PII: position amounts and protocol parameters only. No wallet address, ENS name, or personal data enters this kernel."
const not_financial_advice := "Not financial or investment advice. DeFi lending carries smart contract risk, oracle manipulation risk, and liquidation risk. Verify current parameters with protocol risk dashboards before taking any position."
datatype Result = Outside | TypeError | Payload(protocol:string, health_factor:real, health_status:string, current_ltv_pct:real, liquidation_threshold_pct:real, liquidation_bonus_pct:real, liquidation_price_usd:Num, distance_to_liquidation_pct:Num, buffer_to_liquidation_pct:real, borrow_capacity_usd:real, collateral_value_usd:real, debt_value_usd:real, liquidation_penalty_usd:real, liquidation_mechanism:Text, liquidation_mechanism_note:Text, table_version:string, table_source:string, regulatory_basis:string, pii_note:string, not_financial_advice:string, flags:seq<string>)
method TwinCompute(pp:map<string,J>) returns (o:Result)
  ensures o.TypeError? == ((Raw(pp,"protocol").truth && Raw(pp,"protocol").kind != "string") || Raw(pp,"collateral_value_usd").n.ConversionError? || Raw(pp,"debt_value_usd").n.ConversionError? || Raw(pp,"collateral_price_usd").n.ConversionError? || Raw(pp,"liquidation_threshold_pct").n.ConversionError? || Raw(pp,"liquidation_bonus_pct").n.ConversionError? || Raw(pp,"collateral_amount").n.ConversionError?)
  ensures o.Outside? == (!Throws(pp) && (Large(Raw(pp,"collateral_value_usd")) || Large(Raw(pp,"debt_value_usd")) || Large(Raw(pp,"collateral_price_usd")) || Large(Raw(pp,"liquidation_threshold_pct")) || Large(Raw(pp,"liquidation_bonus_pct")) || Large(Raw(pp,"collateral_amount")) || (var x := PositionOf(pp); (x.c>0.0 && x.d>0.0 && Magnitude(Ratio(x.d,x.c))>Max64) || (x.d>0.0 && x.cfg.cr && Magnitude(Ratio(x.c,x.d)*100.0)>Max64) || Magnitude(HfBase(x)*1000000.0)>Max64 || Magnitude(LtvBase(x)*10000.0)>Max64 || Magnitude(LiqBase(x)*1000000.0)>Max64 || (HasPrice(x) && Magnitude(DistBase(x)*10000.0)>Max64))))
  ensures o.Payload? == (!Throws(pp) && !IsOutside(pp))
  ensures o.Payload? ==> o.protocol == (if Raw(pp,"protocol").truth then Raw(pp,"protocol").lower else "aave")
  ensures o.Payload? ==> (var x := PositionOf(pp); o.health_factor == R(R((if x.d<=0.0 then 9999.0 else if !x.t.Finite? then 0.0 else if x.cfg.cr then Ratio(Ratio(x.c,x.d)*100.0,T(x)) else Ratio(x.c*(T(x)/100.0),x.d)),1000000.0),1000000.0))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.health_status == (if Hf(x)>=2.0 then "SAFE" else if Hf(x)>=1.25 then "WATCH" else if Hf(x)>=1.0 then "WARNING" else "LIQUIDATABLE"))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.current_ltv_pct == (if x.d>0.0 && x.c>0.0 then R(Ratio(x.d,x.c)*100.0,10000.0) else 0.0))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.liquidation_threshold_pct == (if x.t.Finite? then R(x.t.num,10000.0) else 0.0))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.liquidation_bonus_pct == (if x.b.Finite? then R(x.b.num,10000.0) else 0.0))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.liquidation_price_usd == (if x.a<=0.0 || x.d<=0.0 then NonNumeric else Finite(R((if !x.t.Finite? then 0.0 else if x.cfg.cr then Ratio(x.d*(T(x)/100.0),x.a) else Ratio(x.d,x.a*T(x)/100.0)),1000000.0))))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.distance_to_liquidation_pct == (if x.a<=0.0 || x.d<=0.0 then NonNumeric else Finite(R(Ratio(x.p-OrZero(o.liquidation_price_usd),x.p)*100.0,10000.0))))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.buffer_to_liquidation_pct == R(Max(0.0,Ratio(Hf(x)-1.0,Max(0.001,Hf(x)))*100.0),10000.0))
  ensures o.Payload? ==> (var x := PositionOf(pp); o.borrow_capacity_usd == (if !x.t.Finite? then 0.0 else R(Max(0.0,(if x.cfg.cr then Ratio(x.c,T(x)/100.0) else x.c*(T(x)/100.0))-x.d),100.0)))
  ensures o.Payload? ==> o.collateral_value_usd == R(Max(0.0,OrZero(NumberOr(Raw(pp,"collateral_value_usd").n,Finite(10000.0)))),100.0)
  ensures o.Payload? ==> o.debt_value_usd == R(Max(0.0,OrZero(NumberOr(Raw(pp,"debt_value_usd").n,Finite(5000.0)))),100.0)
  ensures o.Payload? ==> (var x := PositionOf(pp); o.liquidation_penalty_usd == R(x.d*B(x)/100.0,100.0))
  ensures o.Payload? ==> o.liquidation_mechanism == Params(Protocol(pp)).mechanism
  ensures o.Payload? ==> o.liquidation_mechanism_note == Params(Protocol(pp)).note
  ensures o.Payload? ==> o.table_version == table_version
  ensures o.Payload? ==> o.table_source == table_source
  ensures o.Payload? ==> o.regulatory_basis == regulatory_basis
  ensures o.Payload? ==> o.pii_note == pii_note
  ensures o.Payload? ==> o.not_financial_advice == not_financial_advice
  ensures o.Payload? ==> (var x := PositionOf(pp); o.flags == ((if Hf(x)<1.0 then ["LIQUIDATABLE"] else if Hf(x)<1.1 then ["CRITICAL_RISK"] else if Hf(x)<1.25 then ["HIGH_LIQUIDATION_RISK"] else if Hf(x)<1.5 then ["ELEVATED_RISK"] else []) + (if x.t.Finite? && !x.cfg.cr && o.current_ltv_pct>T(x) then ["ABOVE_LIQ_THRESHOLD"] else [])))
  ensures o.Payload? ==> PositionOf(pp).t == Threshold(NumberOr(Raw(pp,"liquidation_threshold_pct").n,Params(Protocol(pp)).threshold))
  ensures o.Payload? ==> PositionOf(pp).b == Bonus(NumberOr(Raw(pp,"liquidation_bonus_pct").n,Params(Protocol(pp)).bonus))
  ensures o.Payload? ==> PositionOf(pp).p == Max(0.000001,OrZero(NumberOr(Raw(pp,"collateral_price_usd").n,Finite(2000.0))))
  ensures o.Payload? ==> PositionOf(pp).a == Max(0.0,OrZero(NumberOr(Raw(pp,"collateral_amount").n,Finite(Ratio(Collateral(pp),Price(pp))))))
{
  if Throws(pp) { o := TypeError; }
  else if IsOutside(pp) { o := Outside; }
  else {
    var x := PositionOf(pp);
    o := Payload(Protocol(pp), R(Hf(x),1000000.0), Status(Hf(x)), R(LtvBase(x),10000.0), R(T(x),10000.0), R(B(x),10000.0), Liq(x), Dist(x), R(BufferBase(x),10000.0), R(BorrowBase(x),100.0), R(Collateral(pp),100.0), R(Debt(pp),100.0), R(PenaltyBase(x),100.0), Params(Protocol(pp)).mechanism, Params(Protocol(pp)).note, table_version, table_source, regulatory_basis, pii_note, not_financial_advice, Flags(x));
  }
}
method TwinComputeFull(pp:map<string,J>) returns (o:Result)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp:map<string,J>) {
  var o := TwinCompute(pp);
  assert o.TypeError? == ((Raw(pp,"protocol").truth && Raw(pp,"protocol").kind != "string") || Raw(pp,"collateral_value_usd").n.ConversionError? || Raw(pp,"debt_value_usd").n.ConversionError? || Raw(pp,"collateral_price_usd").n.ConversionError? || Raw(pp,"liquidation_threshold_pct").n.ConversionError? || Raw(pp,"liquidation_bonus_pct").n.ConversionError? || Raw(pp,"collateral_amount").n.ConversionError?);
  assert o.Outside? == (!Throws(pp) && (Large(Raw(pp,"collateral_value_usd")) || Large(Raw(pp,"debt_value_usd")) || Large(Raw(pp,"collateral_price_usd")) || Large(Raw(pp,"liquidation_threshold_pct")) || Large(Raw(pp,"liquidation_bonus_pct")) || Large(Raw(pp,"collateral_amount")) || (var x := PositionOf(pp); (x.c>0.0 && x.d>0.0 && Magnitude(Ratio(x.d,x.c))>Max64) || (x.d>0.0 && x.cfg.cr && Magnitude(Ratio(x.c,x.d)*100.0)>Max64) || Magnitude(HfBase(x)*1000000.0)>Max64 || Magnitude(LtvBase(x)*10000.0)>Max64 || Magnitude(LiqBase(x)*1000000.0)>Max64 || (HasPrice(x) && Magnitude(DistBase(x)*10000.0)>Max64))));
  assert o.Payload? == (!Throws(pp) && !IsOutside(pp));
  assert o.Payload? ==> o.protocol == (if Raw(pp,"protocol").truth then Raw(pp,"protocol").lower else "aave");
  assert o.Payload? ==> (var x := PositionOf(pp); o.health_factor == R(R((if x.d<=0.0 then 9999.0 else if !x.t.Finite? then 0.0 else if x.cfg.cr then Ratio(Ratio(x.c,x.d)*100.0,T(x)) else Ratio(x.c*(T(x)/100.0),x.d)),1000000.0),1000000.0));
  assert o.Payload? ==> (var x := PositionOf(pp); o.health_status == (if Hf(x)>=2.0 then "SAFE" else if Hf(x)>=1.25 then "WATCH" else if Hf(x)>=1.0 then "WARNING" else "LIQUIDATABLE"));
  assert o.Payload? ==> (var x := PositionOf(pp); o.current_ltv_pct == (if x.d>0.0 && x.c>0.0 then R(Ratio(x.d,x.c)*100.0,10000.0) else 0.0));
  assert o.Payload? ==> (var x := PositionOf(pp); o.liquidation_threshold_pct == (if x.t.Finite? then R(x.t.num,10000.0) else 0.0));
  assert o.Payload? ==> (var x := PositionOf(pp); o.liquidation_bonus_pct == (if x.b.Finite? then R(x.b.num,10000.0) else 0.0));
  assert o.Payload? ==> (var x := PositionOf(pp); o.liquidation_price_usd == (if x.a<=0.0 || x.d<=0.0 then NonNumeric else Finite(R((if !x.t.Finite? then 0.0 else if x.cfg.cr then Ratio(x.d*(T(x)/100.0),x.a) else Ratio(x.d,x.a*T(x)/100.0)),1000000.0))));
  assert o.Payload? ==> (var x := PositionOf(pp); o.distance_to_liquidation_pct == (if x.a<=0.0 || x.d<=0.0 then NonNumeric else Finite(R(Ratio(x.p-OrZero(o.liquidation_price_usd),x.p)*100.0,10000.0))));
  assert o.Payload? ==> (var x := PositionOf(pp); o.buffer_to_liquidation_pct == R(Max(0.0,Ratio(Hf(x)-1.0,Max(0.001,Hf(x)))*100.0),10000.0));
  assert o.Payload? ==> (var x := PositionOf(pp); o.borrow_capacity_usd == (if !x.t.Finite? then 0.0 else R(Max(0.0,(if x.cfg.cr then Ratio(x.c,T(x)/100.0) else x.c*(T(x)/100.0))-x.d),100.0)));
  assert o.Payload? ==> o.collateral_value_usd == R(Max(0.0,OrZero(NumberOr(Raw(pp,"collateral_value_usd").n,Finite(10000.0)))),100.0);
  assert o.Payload? ==> o.debt_value_usd == R(Max(0.0,OrZero(NumberOr(Raw(pp,"debt_value_usd").n,Finite(5000.0)))),100.0);
  assert o.Payload? ==> (var x := PositionOf(pp); o.liquidation_penalty_usd == R(x.d*B(x)/100.0,100.0));
  assert o.Payload? ==> o.liquidation_mechanism == Params(Protocol(pp)).mechanism;
  assert o.Payload? ==> o.liquidation_mechanism_note == Params(Protocol(pp)).note;
  assert o.Payload? ==> o.table_version == table_version;
  assert o.Payload? ==> o.table_source == table_source;
  assert o.Payload? ==> o.regulatory_basis == regulatory_basis;
  assert o.Payload? ==> o.pii_note == pii_note;
  assert o.Payload? ==> o.not_financial_advice == not_financial_advice;
  assert o.Payload? ==> (var x := PositionOf(pp); o.flags == ((if Hf(x)<1.0 then ["LIQUIDATABLE"] else if Hf(x)<1.1 then ["CRITICAL_RISK"] else if Hf(x)<1.25 then ["HIGH_LIQUIDATION_RISK"] else if Hf(x)<1.5 then ["ELEVATED_RISK"] else []) + (if x.t.Finite? && !x.cfg.cr && o.current_ltv_pct>T(x) then ["ABOVE_LIQ_THRESHOLD"] else [])));
  assert o.Payload? ==> PositionOf(pp).t == Threshold(NumberOr(Raw(pp,"liquidation_threshold_pct").n,Params(Protocol(pp)).threshold));
  assert o.Payload? ==> PositionOf(pp).b == Bonus(NumberOr(Raw(pp,"liquidation_bonus_pct").n,Params(Protocol(pp)).bonus));
  assert o.Payload? ==> PositionOf(pp).p == Max(0.000001,OrZero(NumberOr(Raw(pp,"collateral_price_usd").n,Finite(2000.0))));
  assert o.Payload? ==> PositionOf(pp).a == Max(0.0,OrZero(NumberOr(Raw(pp,"collateral_amount").n,Finite(Ratio(Collateral(pp),Price(pp))))));
}
lemma DefaultHealth()
  ensures Hf(PositionOf(map[])) == 1.66
  ensures Status(Hf(PositionOf(map[]))) == "WATCH"
  ensures Liq(PositionOf(map[])) == Finite(1204.819277)
{}
function ExampleNum(v:real):J { J("number",Finite(v),"","",v!=0.0) }
lemma DebtFreeHasNoLiquidationPrice()
  ensures Hf(PositionOf(map["debt_value_usd":=ExampleNum(0.0)])) == 9999.0
  ensures Liq(PositionOf(map["debt_value_usd":=ExampleNum(0.0)])) == NonNumeric
  ensures Dist(PositionOf(map["debt_value_usd":=ExampleNum(0.0)])) == NonNumeric
{}

function TinyPositionInput():map<string,J> {
  var u := 5.0 / 1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0;
  map["collateral_value_usd":=ExampleNum(0.0), "debt_value_usd":=ExampleNum(u),
      "collateral_amount":=ExampleNum(u), "liquidation_threshold_pct":=ExampleNum(1.0),
      "collateral_price_usd":=ExampleNum(2000.0)]
}
lemma TinyDenominatorStaysInScope()
  ensures !IsOutside(TinyPositionInput())
  ensures Liq(PositionOf(TinyPositionInput())) == Finite(100.0)
  ensures Dist(PositionOf(TinyPositionInput())) == Finite(95.0)
{}
