// Target: art-363-compute-dscr
// Exact-rational twin of compute(pp). No float, no include.
// Nullable JSON fields are OptR/OptB datatypes; flags are a Flag enum.
// The lender table is a seq<Lender> mapped by the recursive function Assess.

datatype OptR = NoneR | SomeR(v: real)
datatype OptB = NoneB | SomeB(v: bool)
datatype Lender = Lender(name: seq<char>, dscr_min: real, icr_min: OptR)
datatype Row = Row(lender_category: seq<char>, dscr_min: real, icr_min: OptR,
                   dscr_pass: bool, icr_pass: OptB, meets_threshold: bool)
datatype Flag = ZeroDenom | BelowOne
datatype Out = Out(
  basic_dscr: OptR, cash_dscr: OptR, fcf_dscr: OptR, fccr: OptR,
  icr_ebit_basis: OptR, icr_ebitda_basis: OptR,
  net_leverage: OptR, gross_leverage: OptR,
  total_debt_service_musd: real,
  lender_assessment: seq<Row>, compliance_flags: seq<Flag>)

function max0(x: real): real
{
  if x > 0.0 then x else 0.0
}

const LENDERS: seq<Lender> := [
  Lender("Investment Grade Corporate", 1.50, SomeR(4.0)),
  Lender("Leveraged Loan (BB)", 1.25, SomeR(2.5)),
  Lender("CRE / Property", 1.25, NoneR),
  Lender("Infrastructure", 1.15, NoneR),
  Lender("SME / Mid-market", 1.20, SomeR(2.0))
]

function RowFor(ldr: Lender, b: OptR, ic: OptR): Row
{
  var dOk := match b { case SomeR(v) => v >= ldr.dscr_min case NoneR => false };
  var iOk := match ldr.icr_min {
    case NoneR => true
    case SomeR(m) => match ic { case SomeR(v) => v >= m case NoneR => false }
  };
  Row(ldr.name, ldr.dscr_min, ldr.icr_min, dOk,
      if ldr.icr_min == NoneR then NoneB else SomeB(iOk), dOk && iOk)
}

function Assess(tt: seq<Lender>, idx: int, b: OptR, ic: OptR): seq<Row>
  decreases |tt| - idx
{
  if idx < 0 || idx >= |tt| then [] else [RowFor(tt[idx], b, ic)] + Assess(tt, idx + 1, b, ic)
}

method TwinCompute(
  ebitda: real, ebit: real, interestR: real, principalR: real, leasesR: real,
  capexR: real, taxesR: real, wc: real, revolverR: real,
  totalDebtR: real, cashR: real
) returns (o: Out)
  ensures o.basic_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR((((ebitda / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R1
  ensures o.cash_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(((((ebitda - max0(capexR) - max0(taxesR)) / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R2
  ensures o.fcf_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(((((ebitda - max0(capexR) - wc - max0(taxesR)) / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R3
  ensures o.fccr == (if (max0(interestR) + max0(leasesR) + max0(principalR)) > 0.0 then SomeR(((((ebitda + max0(leasesR)) / (max0(interestR) + max0(leasesR) + max0(principalR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R4
  ensures o.icr_ebit_basis == (if max0(interestR) > 0.0 then SomeR((((ebit / max0(interestR)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R5a
  ensures o.icr_ebitda_basis == (if max0(interestR) > 0.0 then SomeR((((ebitda / max0(interestR)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R5b
  ensures o.net_leverage == (if ebitda > 0.0 then SomeR(((((max0(totalDebtR) - max0(cashR)) / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R6a
  ensures o.gross_leverage == (if ebitda > 0.0 then SomeR((((max0(totalDebtR) / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // R6b
  ensures o.total_debt_service_musd == ((((max0(interestR) + max0(principalR) + max0(revolverR)) * 100.0 + 0.5).Floor as real) / 100.0) // R7
  ensures o.lender_assessment == Assess(LENDERS, 0, (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(ebitda / (max0(interestR) + max0(principalR) + max0(revolverR))) else NoneR), (if max0(interestR) > 0.0 then SomeR(ebitda / max0(interestR)) else NoneR)) // R8
  ensures o.compliance_flags == (if (max0(interestR) + max0(principalR) + max0(revolverR)) <= 0.0 then [ZeroDenom] else []) + (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 && ebitda / (max0(interestR) + max0(principalR) + max0(revolverR)) < 1.0 then [BelowOne] else []) // R9
{
  var i := max0(interestR);
  var p := max0(principalR);
  var l := max0(leasesR);
  var c := max0(capexR);
  var t := max0(taxesR);
  var rv := max0(revolverR);
  var d := max0(totalDebtR);
  var s := max0(cashR);
  var ds := i + p + rv;
  var fd := i + l + p;

  var basic: OptR := if ds > 0.0 then SomeR((((ebitda / ds) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;
  var cashD: OptR := if ds > 0.0 then SomeR(((((ebitda - c - t) / ds) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;
  var fcfD: OptR := if ds > 0.0 then SomeR(((((ebitda - c - wc - t) / ds) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;
  var fccrO: OptR := if fd > 0.0 then SomeR(((((ebitda + l) / fd) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;
  var icrE: OptR := if i > 0.0 then SomeR((((ebit / i) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;
  var icrEb: OptR := if i > 0.0 then SomeR((((ebitda / i) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;
  var netLev: OptR := if ebitda > 0.0 then SomeR(((((d - s) / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;
  var grossLev: OptR := if ebitda > 0.0 then SomeR((((d / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR;

  var rawBasic: OptR := if ds > 0.0 then SomeR(ebitda / ds) else NoneR;
  var rawIcr: OptR := if i > 0.0 then SomeR(ebitda / i) else NoneR;
  var rows := Assess(LENDERS, 0, rawBasic, rawIcr);
  var flags := (if ds <= 0.0 then [ZeroDenom] else []) + (if ds > 0.0 && ebitda / ds < 1.0 then [BelowOne] else []);

  o := Out(basic, cashD, fcfD, fccrO, icrE, icrEb, netLev, grossLev,
           (((ds * 100.0 + 0.5).Floor as real) / 100.0), rows, flags);
}

// Consumer: each assert mirrors one TwinCompute ensures verbatim. Dropping or
// weakening any ensures therefore breaks this method's verification.
method TwinPostconditionConsumer(
  ebitda: real, ebit: real, interestR: real, principalR: real, leasesR: real,
  capexR: real, taxesR: real, wc: real, revolverR: real,
  totalDebtR: real, cashR: real
)
{
  var o := TwinCompute(ebitda, ebit, interestR, principalR, leasesR, capexR, taxesR, wc, revolverR, totalDebtR, cashR);
  assert o.basic_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR((((ebitda / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R1
  assert o.cash_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(((((ebitda - max0(capexR) - max0(taxesR)) / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R2
  assert o.fcf_dscr == (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(((((ebitda - max0(capexR) - wc - max0(taxesR)) / (max0(interestR) + max0(principalR) + max0(revolverR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R3
  assert o.fccr == (if (max0(interestR) + max0(leasesR) + max0(principalR)) > 0.0 then SomeR(((((ebitda + max0(leasesR)) / (max0(interestR) + max0(leasesR) + max0(principalR))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R4
  assert o.icr_ebit_basis == (if max0(interestR) > 0.0 then SomeR((((ebit / max0(interestR)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R5a
  assert o.icr_ebitda_basis == (if max0(interestR) > 0.0 then SomeR((((ebitda / max0(interestR)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R5b
  assert o.net_leverage == (if ebitda > 0.0 then SomeR(((((max0(totalDebtR) - max0(cashR)) / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R6a
  assert o.gross_leverage == (if ebitda > 0.0 then SomeR((((max0(totalDebtR) / ebitda) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // R6b
  assert o.total_debt_service_musd == ((((max0(interestR) + max0(principalR) + max0(revolverR)) * 100.0 + 0.5).Floor as real) / 100.0); // R7
  assert o.lender_assessment == Assess(LENDERS, 0, (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 then SomeR(ebitda / (max0(interestR) + max0(principalR) + max0(revolverR))) else NoneR), (if max0(interestR) > 0.0 then SomeR(ebitda / max0(interestR)) else NoneR)); // R8
  assert o.compliance_flags == (if (max0(interestR) + max0(principalR) + max0(revolverR)) <= 0.0 then [ZeroDenom] else []) + (if (max0(interestR) + max0(principalR) + max0(revolverR)) > 0.0 && ebitda / (max0(interestR) + max0(principalR) + max0(revolverR)) < 1.0 then [BelowOne] else []); // R9
}

// Additive raw repair. Everything above this comment is the supplied file,
// byte for byte and in the original order. The driver now passes only the
// finiteness of each pp field and its finite value. Every default that
// safeNum applies, and every sign clamp the kernel applies to p, is decided
// here in Dafny.

function resolve(r: OptR, def: real): real
{
  match r { case SomeR(v) => v case NoneR => def }
}

function ebitdaOf(r: OptR): real
{
  resolve(r, 30.0)
}

function ebitOf(r: OptR): real
{
  resolve(r, 22.0)
}

function interestOf(r: OptR): real
{
  resolve(r, 6.0)
}

function principalOf(r: OptR): real
{
  resolve(r, 5.0)
}

function leasesOf(r: OptR): real
{
  resolve(r, 2.0)
}

function capexOf(r: OptR): real
{
  resolve(r, 6.0)
}

function taxesOf(r: OptR): real
{
  resolve(r, 5.0)
}

function wcOf(r: OptR): real
{
  resolve(r, 1.5)
}

function revolverOf(r: OptR): real
{
  resolve(r, 0.0)
}

function totalDebtOf(r: OptR): real
{
  resolve(r, 80.0)
}

function cashOf(r: OptR): real
{
  resolve(r, 12.0)
}

lemma RawDefaultsBridge(r: OptR, def: real)
  ensures resolve(r, def) == (match r { case SomeR(v) => v case NoneR => def })
{
}

method RawDefaultsBridgeConsumer(r: OptR, def: real)
{
  RawDefaultsBridge(r, def);
  assert resolve(r, def) == (match r { case SomeR(v) => v case NoneR => def });
}

method TwinComputeRaw(
  ebitdaRaw: OptR, ebitRaw: OptR, interestRaw: OptR, principalRaw: OptR,
  leasesRaw: OptR, capexRaw: OptR, taxesRaw: OptR, wcRaw: OptR,
  revolverRaw: OptR, totalDebtRaw: OptR, cashRaw: OptR
) returns (o: Out)
  ensures o.basic_dscr == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR((((ebitdaOf(ebitdaRaw) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R1
  ensures o.cash_dscr == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR(((((ebitdaOf(ebitdaRaw) - max0(capexOf(capexRaw)) - max0(taxesOf(taxesRaw))) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R2
  ensures o.fcf_dscr == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR(((((ebitdaOf(ebitdaRaw) - max0(capexOf(capexRaw)) - wcOf(wcRaw) - max0(taxesOf(taxesRaw))) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R3
  ensures o.fccr == (if (max0(interestOf(interestRaw)) + max0(leasesOf(leasesRaw)) + max0(principalOf(principalRaw))) > 0.0 then SomeR(((((ebitdaOf(ebitdaRaw) + max0(leasesOf(leasesRaw))) / (max0(interestOf(interestRaw)) + max0(leasesOf(leasesRaw)) + max0(principalOf(principalRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R4
  ensures o.icr_ebit_basis == (if max0(interestOf(interestRaw)) > 0.0 then SomeR((((ebitOf(ebitRaw) / max0(interestOf(interestRaw))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R5a
  ensures o.icr_ebitda_basis == (if max0(interestOf(interestRaw)) > 0.0 then SomeR((((ebitdaOf(ebitdaRaw) / max0(interestOf(interestRaw))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R5b
  ensures o.net_leverage == (if ebitdaOf(ebitdaRaw) > 0.0 then SomeR(((((max0(totalDebtOf(totalDebtRaw)) - max0(cashOf(cashRaw))) / ebitdaOf(ebitdaRaw)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R6a
  ensures o.gross_leverage == (if ebitdaOf(ebitdaRaw) > 0.0 then SomeR((((max0(totalDebtOf(totalDebtRaw)) / ebitdaOf(ebitdaRaw)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR) // SPEC R6b
  ensures o.total_debt_service_musd == ((((max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) * 100.0 + 0.5).Floor as real) / 100.0) // SPEC R7
  ensures o.lender_assessment == Assess(LENDERS, 0, (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR(ebitdaOf(ebitdaRaw) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) else NoneR), (if max0(interestOf(interestRaw)) > 0.0 then SomeR(ebitdaOf(ebitdaRaw) / max0(interestOf(interestRaw))) else NoneR)) // SPEC R8
  ensures o.compliance_flags == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) <= 0.0 then [ZeroDenom] else []) + (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 && ebitdaOf(ebitdaRaw) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) < 1.0 then [BelowOne] else []) // SPEC R9
{
  RawDefaultsBridge(ebitdaRaw, 30.0);
  o := TwinCompute(
    ebitdaOf(ebitdaRaw), ebitOf(ebitRaw), interestOf(interestRaw),
    principalOf(principalRaw), leasesOf(leasesRaw), capexOf(capexRaw),
    taxesOf(taxesRaw), wcOf(wcRaw), revolverOf(revolverRaw),
    totalDebtOf(totalDebtRaw), cashOf(cashRaw));
}

// Consumer: each assert mirrors one TwinComputeRaw ensures verbatim.
method RawPostconditionConsumer(
  ebitdaRaw: OptR, ebitRaw: OptR, interestRaw: OptR, principalRaw: OptR,
  leasesRaw: OptR, capexRaw: OptR, taxesRaw: OptR, wcRaw: OptR,
  revolverRaw: OptR, totalDebtRaw: OptR, cashRaw: OptR
)
{
  var o := TwinComputeRaw(ebitdaRaw, ebitRaw, interestRaw, principalRaw, leasesRaw, capexRaw, taxesRaw, wcRaw, revolverRaw, totalDebtRaw, cashRaw);
  assert o.basic_dscr == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR((((ebitdaOf(ebitdaRaw) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R1
  assert o.cash_dscr == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR(((((ebitdaOf(ebitdaRaw) - max0(capexOf(capexRaw)) - max0(taxesOf(taxesRaw))) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R2
  assert o.fcf_dscr == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR(((((ebitdaOf(ebitdaRaw) - max0(capexOf(capexRaw)) - wcOf(wcRaw) - max0(taxesOf(taxesRaw))) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R3
  assert o.fccr == (if (max0(interestOf(interestRaw)) + max0(leasesOf(leasesRaw)) + max0(principalOf(principalRaw))) > 0.0 then SomeR(((((ebitdaOf(ebitdaRaw) + max0(leasesOf(leasesRaw))) / (max0(interestOf(interestRaw)) + max0(leasesOf(leasesRaw)) + max0(principalOf(principalRaw)))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R4
  assert o.icr_ebit_basis == (if max0(interestOf(interestRaw)) > 0.0 then SomeR((((ebitOf(ebitRaw) / max0(interestOf(interestRaw))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R5a
  assert o.icr_ebitda_basis == (if max0(interestOf(interestRaw)) > 0.0 then SomeR((((ebitdaOf(ebitdaRaw) / max0(interestOf(interestRaw))) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R5b
  assert o.net_leverage == (if ebitdaOf(ebitdaRaw) > 0.0 then SomeR(((((max0(totalDebtOf(totalDebtRaw)) - max0(cashOf(cashRaw))) / ebitdaOf(ebitdaRaw)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R6a
  assert o.gross_leverage == (if ebitdaOf(ebitdaRaw) > 0.0 then SomeR((((max0(totalDebtOf(totalDebtRaw)) / ebitdaOf(ebitdaRaw)) * 100.0 + 0.5).Floor as real) / 100.0) else NoneR); // RAW-R6b
  assert o.total_debt_service_musd == ((((max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) * 100.0 + 0.5).Floor as real) / 100.0); // RAW-R7
  assert o.lender_assessment == Assess(LENDERS, 0, (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 then SomeR(ebitdaOf(ebitdaRaw) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw)))) else NoneR), (if max0(interestOf(interestRaw)) > 0.0 then SomeR(ebitdaOf(ebitdaRaw) / max0(interestOf(interestRaw))) else NoneR)); // RAW-R8
  assert o.compliance_flags == (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) <= 0.0 then [ZeroDenom] else []) + (if (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) > 0.0 && ebitdaOf(ebitdaRaw) / (max0(interestOf(interestRaw)) + max0(principalOf(principalRaw)) + max0(revolverOf(revolverRaw))) < 1.0 then [BelowOne] else []); // RAW-R9
}

method ConcreteRawConsumer()
{
  var a := TwinComputeRaw(NoneR, NoneR, NoneR, NoneR, NoneR, NoneR, NoneR, NoneR, NoneR, NoneR, NoneR);
  assert a.compliance_flags == [];
  assert a.basic_dscr == SomeR(2.73);

  var b := TwinComputeRaw(SomeR(100.0), SomeR(20.0), SomeR(-5.0), SomeR(0.0), SomeR(2.0), SomeR(6.0), SomeR(5.0), SomeR(1.5), SomeR(0.0), SomeR(80.0), SomeR(12.0));
  assert b.basic_dscr == NoneR;
  assert b.compliance_flags == [ZeroDenom];

  var c := TwinComputeRaw(NoneR, SomeR(22.0), SomeR(6.0), SomeR(5.0), SomeR(2.0), SomeR(6.0), SomeR(5.0), SomeR(1.5), SomeR(0.0), SomeR(80.0), SomeR(12.0));
  assert c.icr_ebitda_basis == SomeR(5.0);
  assert c.compliance_flags == [];
}
