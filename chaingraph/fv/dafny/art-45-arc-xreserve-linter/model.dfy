// Arc xReserve 8-check compliance linter model over exact rationals and extended numbers.
// Models compute(pp) output_payload fields: verdict, grade, fail_count, warn_count,
// and all 8 ordered checks (id, pass, warn, message, cite).

datatype ExtNum =
  | ENFinite(v: real)
  | ENPosInf
  | ENNegInf
  | ENNaN

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype BoolInput =
  | BMissing
  | BNull
  | BVal(b: bool)

datatype WarnVal =
  | WBool(b: bool)
  | WNull

datatype StrInput =
  | SMissing
  | SVal(s: seq<char>)

datatype MsgPart =
  | MsgText(s: seq<char>)
  | MsgWithNum(prefix: seq<char>, val: ExtNum, suffix: seq<char>)
  | MsgWithFixed1(prefix: seq<char>, val: ExtNum, suffix: seq<char>)

datatype Check = Check(
  id: seq<char>,
  pass: bool,
  warn: WarnVal,
  message: MsgPart,
  cite: seq<char>
)

datatype Out = Out(
  verdict: seq<char>,
  grade: seq<char>,
  fail_count: int,
  warn_count: int,
  checks: seq<Check>
)

function AbsReal(x: real): real
{
  if x >= 0.0 then x else -x
}

function ExtAdd(a: ExtNum, b: ExtNum): ExtNum
{
  match a {
    case ENNaN => ENNaN
    case ENPosInf => (match b {
      case ENNaN => ENNaN
      case ENNegInf => ENNaN
      case _ => ENPosInf
    })
    case ENNegInf => (match b {
      case ENNaN => ENNaN
      case ENPosInf => ENNaN
      case _ => ENNegInf
    })
    case ENFinite(x) => (match b {
      case ENFinite(y) => ENFinite(x + y)
      case _ => b
    })
  }
}

function ExtSub(a: ExtNum, b: ExtNum): ExtNum
{
  match b {
    case ENFinite(y) => ExtAdd(a, ENFinite(-y))
    case ENPosInf => ExtAdd(a, ENNegInf)
    case ENNegInf => ExtAdd(a, ENPosInf)
    case ENNaN => ENNaN
  }
}

function ExtAbs(a: ExtNum): ExtNum
{
  match a {
    case ENFinite(x) => ENFinite(AbsReal(x))
    case ENPosInf => ENPosInf
    case ENNegInf => ENPosInf
    case ENNaN => ENNaN
  }
}

function ExtLt(a: ExtNum, b: ExtNum): bool
{
  match a {
    case ENNaN => false
    case ENPosInf => false
    case ENNegInf => !b.ENNaN? && !b.ENNegInf?
    case ENFinite(x) => (match b {
      case ENNaN => false
      case ENNegInf => false
      case ENPosInf => true
      case ENFinite(y) => x < y
    })
  }
}

function ExtLeq(a: ExtNum, b: ExtNum): bool
{
  match a {
    case ENNaN => false
    case ENNegInf => !b.ENNaN?
    case ENPosInf => b.ENPosInf?
    case ENFinite(x) => (match b {
      case ENNaN => false
      case ENNegInf => false
      case ENPosInf => true
      case ENFinite(y) => x <= y
    })
  }
}

function ExtGt(a: ExtNum, b: ExtNum): bool
{
  ExtLt(b, a)
}

function ExtGeq(a: ExtNum, b: ExtNum): bool
{
  ExtLeq(b, a)
}

function ExtEq(a: ExtNum, b: ExtNum): bool
{
  match a {
    case ENNaN => false
    case ENPosInf => b.ENPosInf?
    case ENNegInf => b.ENNegInf?
    case ENFinite(x) => b.ENFinite? && x == b.v
  }
}

function ToNum(x: NumInput): ExtNum
{
  match x {
    case NFinite(v) => ENFinite(v)
    case NPosInf => ENPosInf
    case NNegInf => ENNegInf
    case NNaN => ENNaN
    case NMissing => ENFinite(0.0)
    case NNull => ENFinite(0.0)
  }
}

function ToBool(x: BoolInput, def: bool): bool
{
  match x {
    case BMissing => def
    case BNull => false
    case BVal(b) => b
  }
}

function YieldWarnVal(ppsi: BoolInput, yieldEn: BoolInput): WarnVal
{
  match ppsi {
    case BNull => WNull
    case BVal(false) => WBool(false)
    case _ => (match yieldEn {
      case BNull => WNull
      case BMissing => WBool(false)
      case BVal(b) => WBool(b)
    })
  }
}

function WarnTruthy(w: WarnVal): bool
{
  w == WBool(true)
}

function ToCadence(x: StrInput): seq<char>
{
  match x {
    case SMissing => "quarterly"
    case SVal(s) => s
  }
}

function CadencePass(c: seq<char>): bool
{
  c == "daily" || c == "weekly" || c == "monthly"
}

function Grade(failCount: int, warnCount: int): seq<char>
{
  if failCount == 0 && warnCount == 0 then "A"
  else if failCount == 0 && warnCount <= 1 then "B"
  else if failCount == 0 && warnCount <= 3 then "C"
  else if failCount == 1 then "D"
  else if failCount == 2 then "E"
  else "F"
}

function {:opaque} ExpectedChecks(
  usdcPct: ExtNum,
  usycPct: ExtNum,
  otherPct: ExtNum,
  usIssuersOnly: bool,
  yieldWarnRaw: WarnVal,
  isEuEmt: bool,
  reserveSegregated: bool,
  domains: ExtNum,
  cadence: seq<char>,
  mintRoleSegregated: bool
): seq<Check>
{
  var reserveSum := ExtAdd(ExtAdd(usdcPct, usycPct), otherPct);
  var reserveSumPass := ExtLt(ExtAbs(ExtSub(reserveSum, ENFinite(100.0))), ENFinite(0.01));
  var yieldWarn := WarnTruthy(yieldWarnRaw);
  var micaPass := !isEuEmt || reserveSegregated;
  var micaWarn := isEuEmt && !reserveSegregated;
  var usycPass := ExtLeq(usycPct, ENFinite(80.0));
  var usycWarn := ExtGt(usycPct, ENFinite(60.0)) && ExtLeq(usycPct, ENFinite(80.0));
  var cctpPass := ExtGeq(domains, ENFinite(2.0));
  var cctpWarn := ExtEq(domains, ENFinite(1.0));
  var attestPass := CadencePass(cadence);
  var attestWarn := !attestPass && cadence != "none";
  [
    Check(
      "reserve_sum",
      reserveSumPass,
      WBool(false),
      if reserveSumPass then MsgText("Reserve composition sums to 100% ✓")
      else MsgWithFixed1("Reserve composition sums to ", reserveSum, "% — must equal 100%"),
      "GENIUS Act §4; xReserve Program Terms §3"
    ),
    Check(
      "us_issuers_only",
      usIssuersOnly,
      WBool(false),
      if usIssuersOnly then MsgText("Reserve backed by US-issued eligible assets ✓")
      else MsgText("GENIUS Act §4: reserve assets must be US-issued eligible instruments (Treasuries, insured deposits)"),
      "GENIUS Act §4(a)"
    ),
    Check(
      "genius_yield",
      !yieldWarn,
      yieldWarnRaw,
      if yieldWarn then MsgText("GENIUS Act §4(a)(11): US PPSIs may NOT pass yield or interest to token holders")
      else MsgText("Yield prohibition compliant ✓"),
      "GENIUS Act §4(a)(11)"
    ),
    Check(
      "mica_art54",
      micaPass,
      WBool(micaWarn),
      if !isEuEmt then MsgText("MiCA Art. 54 not applicable (non-EU EMT issuer)")
      else if micaPass then MsgText("MiCA Art. 54: reserve assets held in segregated custody ✓")
      else MsgText("MiCA Art. 54: EU EMT issuers must hold reserve in segregated custody accounts"),
      "MiCA (EU) 2023/1114 Art. 54"
    ),
    Check(
      "usyc_ceiling",
      usycPass,
      WBool(usycWarn),
      if ExtGt(usycPct, ENFinite(80.0)) then MsgWithNum("USYC at ", usycPct, "% exceeds 80% ceiling — liquidity risk (tokenized MMF redemption gates)")
      else if usycWarn then MsgWithNum("USYC at ", usycPct, "% — approaching 80% ceiling; consider adding liquid USDC buffer")
      else MsgWithNum("USYC at ", usycPct, "% within 80% ceiling ✓"),
      "xReserve Program Terms §4; GENIUS Act §4(a)(i) liquidity requirement"
    ),
    Check(
      "cctp_domains",
      cctpPass,
      WBool(cctpWarn),
      if ExtLt(domains, ENFinite(1.0)) then MsgText("CCTP v2: no domains configured — cross-chain USDC bridging unavailable")
      else if ExtEq(domains, ENFinite(1.0)) then MsgText("CCTP v2: only 1 domain configured — recommend ≥2 for redundancy")
      else MsgWithNum("CCTP v2: ", domains, " domains configured ✓"),
      "CCTP v2 docs; xReserve cross-chain eligibility"
    ),
    Check(
      "attestation_cadence",
      attestPass,
      WBool(attestWarn),
      if attestPass then MsgText("Attestation cadence \"" + cadence + "\" meets monthly minimum ✓")
      else MsgText("Attestation cadence \"" + cadence + "\" is insufficient — GENIUS Act §4 and xReserve require at least monthly attestation"),
      "GENIUS Act §4; xReserve Program Terms §5"
    ),
    Check(
      "role_segregation",
      mintRoleSegregated,
      WBool(false),
      if mintRoleSegregated then MsgText("Mint/burn roles segregated from admin ✓")
      else MsgText("Mint/burn roles must be segregated from admin — prevents single-key mint-and-transfer attacks"),
      "GENIUS Act §4(a)(8); xReserve Program Terms §6"
    )
  ]
}

function {:opaque} CountFails(cs: seq<Check>): int
  decreases |cs|
{
  if |cs| == 0 then 0
  else CountFails(cs[..|cs| - 1]) + (if !cs[|cs| - 1].pass && !WarnTruthy(cs[|cs| - 1].warn) then 1 else 0)
}

function {:opaque} CountWarns(cs: seq<Check>): int
  decreases |cs|
{
  if |cs| == 0 then 0
  else CountWarns(cs[..|cs| - 1]) + (if WarnTruthy(cs[|cs| - 1].warn) then 1 else 0)
}

method TwinCompute(
  usdc_pct_in: NumInput,
  usyc_pct_in: NumInput,
  other_pct_in: NumInput,
  us_issuers_only_in: BoolInput,
  yield_enabled_in: BoolInput,
  is_us_ppsi_in: BoolInput,
  is_eu_emt_in: BoolInput,
  reserve_segregated_in: BoolInput,
  cctp_domains_in: NumInput,
  attestation_cadence_in: StrInput,
  mint_role_segregated_in: BoolInput
) returns (o: Out)
  ensures o.checks == ExpectedChecks(ToNum(usdc_pct_in), ToNum(usyc_pct_in), ToNum(other_pct_in), ToBool(us_issuers_only_in, false), YieldWarnVal(is_us_ppsi_in, yield_enabled_in), ToBool(is_eu_emt_in, false), ToBool(reserve_segregated_in, false), ToNum(cctp_domains_in), ToCadence(attestation_cadence_in), ToBool(mint_role_segregated_in, false))
  ensures o.fail_count == CountFails(o.checks)
  ensures o.warn_count == CountWarns(o.checks)
  ensures o.verdict == (if o.fail_count == 0 then (if o.warn_count == 0 then "PASS" else "WARN") else "FAIL")
  ensures o.grade == Grade(o.fail_count, o.warn_count)
{
  var usdcPct := ToNum(usdc_pct_in);
  var usycPct := ToNum(usyc_pct_in);
  var otherPct := ToNum(other_pct_in);
  var usIssuersOnly := ToBool(us_issuers_only_in, false);
  var yieldWarnRaw := YieldWarnVal(is_us_ppsi_in, yield_enabled_in);
  var isEuEmt := ToBool(is_eu_emt_in, false);
  var reserveSegregated := ToBool(reserve_segregated_in, false);
  var domains := ToNum(cctp_domains_in);
  var cadence := ToCadence(attestation_cadence_in);
  var mintRoleSegregated := ToBool(mint_role_segregated_in, false);

  var reserveSum := ExtAdd(ExtAdd(usdcPct, usycPct), otherPct);
  var reserveSumPass := ExtLt(ExtAbs(ExtSub(reserveSum, ENFinite(100.0))), ENFinite(0.01));
  var c1 := Check(
    "reserve_sum",
    reserveSumPass,
    WBool(false),
    if reserveSumPass then MsgText("Reserve composition sums to 100% ✓")
    else MsgWithFixed1("Reserve composition sums to ", reserveSum, "% — must equal 100%"),
    "GENIUS Act §4; xReserve Program Terms §3"
  );

  var c2 := Check(
    "us_issuers_only",
    usIssuersOnly,
    WBool(false),
    if usIssuersOnly then MsgText("Reserve backed by US-issued eligible assets ✓")
    else MsgText("GENIUS Act §4: reserve assets must be US-issued eligible instruments (Treasuries, insured deposits)"),
    "GENIUS Act §4(a)"
  );

  var yieldWarn := WarnTruthy(yieldWarnRaw);
  var c3 := Check(
    "genius_yield",
    !yieldWarn,
    yieldWarnRaw,
    if yieldWarn then MsgText("GENIUS Act §4(a)(11): US PPSIs may NOT pass yield or interest to token holders")
    else MsgText("Yield prohibition compliant ✓"),
    "GENIUS Act §4(a)(11)"
  );

  var micaPass := !isEuEmt || reserveSegregated;
  var micaWarn := isEuEmt && !reserveSegregated;
  var c4 := Check(
    "mica_art54",
    micaPass,
    WBool(micaWarn),
    if !isEuEmt then MsgText("MiCA Art. 54 not applicable (non-EU EMT issuer)")
    else if micaPass then MsgText("MiCA Art. 54: reserve assets held in segregated custody ✓")
    else MsgText("MiCA Art. 54: EU EMT issuers must hold reserve in segregated custody accounts"),
    "MiCA (EU) 2023/1114 Art. 54"
  );

  var usycPass := ExtLeq(usycPct, ENFinite(80.0));
  var usycWarn := ExtGt(usycPct, ENFinite(60.0)) && ExtLeq(usycPct, ENFinite(80.0));
  var c5 := Check(
    "usyc_ceiling",
    usycPass,
    WBool(usycWarn),
    if ExtGt(usycPct, ENFinite(80.0)) then MsgWithNum("USYC at ", usycPct, "% exceeds 80% ceiling — liquidity risk (tokenized MMF redemption gates)")
    else if usycWarn then MsgWithNum("USYC at ", usycPct, "% — approaching 80% ceiling; consider adding liquid USDC buffer")
    else MsgWithNum("USYC at ", usycPct, "% within 80% ceiling ✓"),
    "xReserve Program Terms §4; GENIUS Act §4(a)(i) liquidity requirement"
  );

  var cctpPass := ExtGeq(domains, ENFinite(2.0));
  var cctpWarn := ExtEq(domains, ENFinite(1.0));
  var c6 := Check(
    "cctp_domains",
    cctpPass,
    WBool(cctpWarn),
    if ExtLt(domains, ENFinite(1.0)) then MsgText("CCTP v2: no domains configured — cross-chain USDC bridging unavailable")
    else if ExtEq(domains, ENFinite(1.0)) then MsgText("CCTP v2: only 1 domain configured — recommend ≥2 for redundancy")
    else MsgWithNum("CCTP v2: ", domains, " domains configured ✓"),
    "CCTP v2 docs; xReserve cross-chain eligibility"
  );

  var attestPass := CadencePass(cadence);
  var attestWarn := !attestPass && cadence != "none";
  var c7 := Check(
    "attestation_cadence",
    attestPass,
    WBool(attestWarn),
    if attestPass then MsgText("Attestation cadence \"" + cadence + "\" meets monthly minimum ✓")
    else MsgText("Attestation cadence \"" + cadence + "\" is insufficient — GENIUS Act §4 and xReserve require at least monthly attestation"),
    "GENIUS Act §4; xReserve Program Terms §5"
  );

  var c8 := Check(
    "role_segregation",
    mintRoleSegregated,
    WBool(false),
    if mintRoleSegregated then MsgText("Mint/burn roles segregated from admin ✓")
    else MsgText("Mint/burn roles must be segregated from admin — prevents single-key mint-and-transfer attacks"),
    "GENIUS Act §4(a)(8); xReserve Program Terms §6"
  );

  var checks := [c1, c2, c3, c4, c5, c6, c7, c8];
  assert checks == ExpectedChecks(usdcPct, usycPct, otherPct, usIssuersOnly, yieldWarnRaw, isEuEmt, reserveSegregated, domains, cadence, mintRoleSegregated) by {
    reveal ExpectedChecks;
  }
  var failCount := 0;
  var warnCount := 0;
  assert failCount == CountFails(checks[..0]) by { reveal CountFails; }
  assert warnCount == CountWarns(checks[..0]) by { reveal CountWarns; }
  var i := 0;
  while i < |checks|
    invariant 0 <= i <= |checks|
    invariant failCount == CountFails(checks[..i])
    invariant warnCount == CountWarns(checks[..i])
  {
    reveal CountFails, CountWarns;
    assert checks[..i + 1][..i] == checks[..i];
    assert checks[..i + 1][i] == checks[i];
    if !checks[i].pass && !WarnTruthy(checks[i].warn) {
      failCount := failCount + 1;
    }
    if WarnTruthy(checks[i].warn) {
      warnCount := warnCount + 1;
    }
    i := i + 1;
  }
  assert checks[..|checks|] == checks;

  var verdict := if failCount == 0 then (if warnCount == 0 then "PASS" else "WARN") else "FAIL";
  var g := Grade(failCount, warnCount);
  o := Out(verdict, g, failCount, warnCount, checks);
}

method TwinComputeFull(
  usdc_pct_in: NumInput,
  usyc_pct_in: NumInput,
  other_pct_in: NumInput,
  us_issuers_only_in: BoolInput,
  yield_enabled_in: BoolInput,
  is_us_ppsi_in: BoolInput,
  is_eu_emt_in: BoolInput,
  reserve_segregated_in: BoolInput,
  cctp_domains_in: NumInput,
  attestation_cadence_in: StrInput,
  mint_role_segregated_in: BoolInput
) returns (o: Out)
{
  o := TwinCompute(
    usdc_pct_in, usyc_pct_in, other_pct_in, us_issuers_only_in, yield_enabled_in,
    is_us_ppsi_in, is_eu_emt_in, reserve_segregated_in, cctp_domains_in,
    attestation_cadence_in, mint_role_segregated_in
  );
}

method AssertSpec(
  usdc_pct_in: NumInput,
  usyc_pct_in: NumInput,
  other_pct_in: NumInput,
  us_issuers_only_in: BoolInput,
  yield_enabled_in: BoolInput,
  is_us_ppsi_in: BoolInput,
  is_eu_emt_in: BoolInput,
  reserve_segregated_in: BoolInput,
  cctp_domains_in: NumInput,
  attestation_cadence_in: StrInput,
  mint_role_segregated_in: BoolInput
)
{
  var o := TwinCompute(
    usdc_pct_in, usyc_pct_in, other_pct_in, us_issuers_only_in, yield_enabled_in,
    is_us_ppsi_in, is_eu_emt_in, reserve_segregated_in, cctp_domains_in,
    attestation_cadence_in, mint_role_segregated_in
  );
  assert o.checks == ExpectedChecks(ToNum(usdc_pct_in), ToNum(usyc_pct_in), ToNum(other_pct_in), ToBool(us_issuers_only_in, false), YieldWarnVal(is_us_ppsi_in, yield_enabled_in), ToBool(is_eu_emt_in, false), ToBool(reserve_segregated_in, false), ToNum(cctp_domains_in), ToCadence(attestation_cadence_in), ToBool(mint_role_segregated_in, false));
  assert o.fail_count == CountFails(o.checks);
  assert o.warn_count == CountWarns(o.checks);
  assert o.verdict == (if o.fail_count == 0 then (if o.warn_count == 0 then "PASS" else "WARN") else "FAIL");
  assert o.grade == Grade(o.fail_count, o.warn_count);
}

lemma WitnessCleanPass()
  ensures var cs := ExpectedChecks(ENFinite(70.0), ENFinite(25.0), ENFinite(5.0), true, WBool(false), false, false, ENFinite(3.0), "monthly", true);
          |cs| == 8 && cs[0].pass && cs[1].pass && cs[2].pass && cs[3].pass && cs[4].pass && cs[5].pass && cs[6].pass && cs[7].pass && Grade(0, 0) == "A"
{
  reveal ExpectedChecks;
}

lemma WitnessNaNAndFailures()
  ensures !ExtLeq(ENNaN, ENFinite(80.0))
  ensures !ExtGeq(ENNaN, ENFinite(2.0))
  ensures !ExtEq(ENNaN, ENFinite(1.0))
  ensures Grade(1, 0) == "D" && Grade(2, 0) == "E" && Grade(3, 0) == "F"
{
}
