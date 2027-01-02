// Stablecoin token admin-role configuration linter model.

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptRat = NoRat | SomeRat(r: Rat)
datatype OptStr = NoStr | SomeStr(s: string)
datatype KindVal = KindUndef | KindNull | KindStr(s: string) | KindOther(json: string)
datatype RawProfile = ProfUndef | ProfNull | ProfStr(s: string) | ProfOther

datatype RawNumVal =
  | RawUndef
  | RawNull
  | RawBool(b: bool)
  | RawNum(r: Rat)
  | RawNaN
  | RawInf
  | RawStr(s: string, parsed: OptRat)
  | RawOther(parsed: OptRat)

datatype RawDistinctEntry = DistinctNotArr | DistinctArr(elems: seq<string>)

datatype HolderIn = HolderIn(
  is_obj: bool,
  has_label: bool,
  lbl: string,
  kind: KindVal,
  kind_raw: string,
  threshold_val: RawNumVal,
  threshold_raw: string,
  signers_val: RawNumVal,
  signers_raw: string
)

datatype RoleEntryIn = RoleEntryIn(
  role_name: string,
  has_val: bool,
  holder_label: string
)

datatype MinterIn = MinterIn(
  holder_label: string,
  allowance_val: RawNumVal
)

datatype PairIn = PairIn(a: string, b: string)

datatype Input = Input(
  profile: RawProfile,
  holders: seq<HolderIn>,
  roles_is_obj: bool,
  roles: seq<RoleEntryIn>,
  minters: seq<MinterIn>,
  max_single: RawNumVal,
  max_total: RawNumVal,
  require_distinct: seq<RawDistinctEntry>,
  require_multisig_for: seq<string>
)

datatype RefusedHit = RefusedHit(field: string, kind: string)
datatype Finding = Finding(domain: string, severity: string, message: string, cite: string)
datatype CheckedPair = CheckedPair(a: string, b: string, holder: string, violated: bool)
datatype Violation = Violation(a: string, b: string, holder: string, cite: string)
datatype MultiRole = MultiRole(lbl: string, roles: seq<string>)
datatype SingleSigner = SingleSigner(lbl: string, role: string, kind: KindVal)
datatype PerMinter = PerMinter(holder_label: string, allowance_minor: OptRat, over_single_ceiling: bool)
datatype OptTotalBreach = NoBreach | TotalBreach(total_allowance_minor: OptRat, ceiling: OptRat)
datatype CapOut = CapAbsent | CapPresent(exists_role: bool, role: string, holder: OptStr)

datatype Output = Output(
  refused: bool,
  manual_review_required: bool,
  verdict: string,
  reason: string,
  refused_hits: seq<RefusedHit>,
  profile: string,
  checked_pairs: seq<CheckedPair>,
  violations: seq<Violation>,
  multi_role_labels: seq<MultiRole>,
  single_signer_critical: seq<SingleSigner>,
  per_minter: seq<PerMinter>,
  total_breach: OptTotalBreach,
  cap_pause: CapOut,
  cap_freeze: CapOut,
  cap_upgrade: CapOut,
  findings: seq<Finding>,
  fail_count: nat,
  warn_count: nat
)

const FIATTOKEN_CITE: string := "Circle stablecoin-evm (pinned commit fc85788b): Pausable.sol, Blacklistable.sol, Rescuable.sol, MasterMinter.sol, AdminUpgradeabilityProxy.sol"
const USDP_CITE: string := "Paxos usdp-contracts (pinned commits 1af2c7f0 / 674ac104): PaxosTokenV2.sol setSupplyControl, pause, freeze, increaseSupply"
const GENERIC_CITE: string := "caller-declared policy"
const EVM_HEX_MIN: nat := 20
const LONG_HEX_MIN: nat := 64
const BASE58_MIN: nat := 26
const BASE58_MAX: nat := 44

predicate RatGt(a: Rat, b: Rat) { a.num * b.den > b.num * a.den }
predicate RatGe(a: Rat, b: Rat) { a.num * b.den >= b.num * a.den }
function RatAdd(a: Rat, b: Rat): Rat { Rat(a.num * b.den + b.num * a.den, a.den * b.den) }

function OptRatAdd(a: OptRat, b: OptRat): OptRat
{
  if a.SomeRat? && b.SomeRat? then SomeRat(RatAdd(a.r, b.r)) else NoRat
}

predicate OptRatGt(a: OptRat, b: OptRat)
{
  a.SomeRat? && b.SomeRat? && RatGt(a.r, b.r)
}

predicate IsFalsyNum(v: RawNumVal)
{
  match v
  case RawUndef => true
  case RawNull => true
  case RawBool(b) => !b
  case RawNum(r) => r.num == 0
  case RawNaN => true
  case RawInf => false
  case RawStr(s, _) => |s| == 0
  case RawOther(_) => false
}

function NumOrZero(v: RawNumVal): OptRat
{
  if IsFalsyNum(v) then SomeRat(Rat(0, 1))
  else match v
    case RawBool(_) => SomeRat(Rat(1, 1))
    case RawNum(r) => SomeRat(r)
    case RawInf => NoRat
    case RawStr(_, p) => p
    case RawOther(p) => p
    case _ => SomeRat(Rat(0, 1))
}

predicate HasCeiling(v: RawNumVal)
{
  !(v.RawUndef? || v.RawNull?)
}

function CeilingNum(v: RawNumVal): OptRat
{
  match v
  case RawUndef => NoRat
  case RawNull => SomeRat(Rat(0, 1))
  case RawBool(b) => SomeRat(Rat(if b then 1 else 0, 1))
  case RawNum(r) => SomeRat(r)
  case RawNaN => NoRat
  case RawInf => NoRat
  case RawStr(_, p) => p
  case RawOther(p) => p
}

function ExtractValidPairs(ps: seq<RawDistinctEntry>): seq<PairIn>
{
  if |ps| == 0 then []
  else
    var prev := ExtractValidPairs(ps[..|ps| - 1]);
    var p := ps[|ps| - 1];
    if p.DistinctArr? && |p.elems| == 2 then prev + [PairIn(p.elems[0], p.elems[1])] else prev
}

predicate IsSpace(c: char) { c == ' ' || c == '\t' || c == '\n' || c == '\r' }
predicate IsHexChar(c: char) { ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F') }
predicate IsWordChar(c: char) { ('0' <= c <= '9') || ('a' <= c <= 'z') || ('A' <= c <= 'Z') || c == '_' }
predicate IsBase58Char(c: char)
{
  ('1' <= c <= '9') || ('A' <= c <= 'H') || ('J' <= c <= 'N') || ('P' <= c <= 'Z') || ('a' <= c <= 'k') || ('m' <= c <= 'z')
}

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsSpace(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else if IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function TrimStr(s: string): string { TrimRight(TrimLeft(s)) }

function CountHexFrom(s: string, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i < |s| && IsHexChar(s[i]) then 1 + CountHexFrom(s, i + 1) else 0
}

function CountBase58From(s: string, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i < |s| && IsBase58Char(s[i]) then 1 + CountBase58From(s, i + 1) else 0
}

predicate HasEvmAddrFrom(s: string, i: nat)
  requires i <= |s|
  decreases |s| - i
{
  if i + 2 > |s| then false
  else if s[i] == '0' && s[i + 1] == 'x' && CountHexFrom(s, i + 2) >= EVM_HEX_MIN then true
  else HasEvmAddrFrom(s, i + 1)
}

predicate HasLongHexFrom(s: string, i: nat)
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then false
  else
    var atStart := i == 0 || !IsWordChar(s[i - 1]);
    var len := CountHexFrom(s, i);
    var atEnd := i + len >= |s| || !IsWordChar(s[i + len]);
    if atStart && len >= LONG_HEX_MIN && atEnd then true
    else HasLongHexFrom(s, i + 1)
}

predicate HasBase58From(s: string, i: nat)
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then false
  else
    var atStart := i == 0 || !IsWordChar(s[i - 1]);
    var len := CountBase58From(s, i);
    var atEnd := i + len >= |s| || !IsWordChar(s[i + len]);
    if atStart && BASE58_MIN <= len <= BASE58_MAX && atEnd then true
    else HasBase58From(s, i + 1)
}

function LabelKeyMaterialKind(s: string): string
{
  if HasEvmAddrFrom(s, 0) then "evm_address"
  else if HasLongHexFrom(s, 0) then "long_hex_key"
  else if HasBase58From(s, 0) then "base58_address"
  else ""
}

predicate ValidProfile(p: RawProfile)
{
  p.ProfStr? && (p.s == "fiattoken" || p.s == "usdp" || p.s == "generic")
}

function ProfileRoles(p: string): seq<string>
{
  if p == "fiattoken" then ["owner", "proxy_admin", "master_minter", "pauser", "blacklister", "rescuer"]
  else if p == "usdp" then ["owner", "pauser", "asset_protection", "supply_controller"]
  else []
}

function ProfileCite(p: string): string
{
  if p == "fiattoken" then FIATTOKEN_CITE
  else if p == "usdp" then USDP_CITE
  else GENERIC_CITE
}

function ProfileDistinctPairs(p: string): seq<PairIn>
{
  if p == "fiattoken" then [PairIn("owner", "master_minter"), PairIn("owner", "proxy_admin"), PairIn("master_minter", "pauser")]
  else if p == "usdp" then [PairIn("owner", "supply_controller")]
  else []
}

function CapRoleName(p: string, cap: string): OptStr
{
  if cap == "pause" then SomeStr("pauser")
  else if cap == "freeze" then SomeStr(if p == "usdp" then "asset_protection" else "blacklister")
  else if p == "usdp" then NoStr
  else SomeStr("proxy_admin")
}

predicate IsMultisigHolder(h: HolderIn)
{
  var thr := NumOrZero(h.threshold_val);
  var sig := NumOrZero(h.signers_val);
  h.kind.KindStr? &&
  (h.kind.s == "multisig" || h.kind.s == "timelock" || h.kind.s == "hsm_service") &&
  ((thr.SomeRat? && RatGe(thr.r, Rat(2, 1))) ||
   (sig.SomeRat? && RatGe(sig.r, Rat(2, 1))) ||
   (thr.SomeRat? && thr.r.num == 0 &&
    sig.SomeRat? && sig.r.num == 0 && h.kind.s != "multisig"))
}

predicate IsSingleSignerHolder(h: HolderIn)
{
  var sig := NumOrZero(h.signers_val);
  h.kind == KindStr("eoa") ||
  (sig.SomeRat? && sig.r.num == sig.r.den && IsFalsyNum(h.threshold_val))
}

function LookupRole(roles: seq<RoleEntryIn>, name: string): OptStr
{
  if |roles| == 0 then NoStr
  else if roles[0].role_name == name then (if roles[0].has_val then SomeStr(roles[0].holder_label) else NoStr)
  else LookupRole(roles[1..], name)
}

function LookupHolder(holders: seq<HolderIn>, lbl: string): int
{
  if |holders| == 0 then -1
  else
    var r := LookupHolder(holders[1..], lbl);
    if r >= 0 then r + 1
    else if holders[0].lbl == lbl then 0
    else -1
}

lemma LemmaLookupHolderBounds(holders: seq<HolderIn>, lbl: string)
  ensures -1 <= LookupHolder(holders, lbl) < |holders|
{
  if |holders| > 0 { LemmaLookupHolderBounds(holders[1..], lbl); }
}

function JoinComma(xs: seq<string>): string
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinComma(xs[1..])
}

function NatToStr(n: nat): string
  decreases n
{
  var d := n % 10;
  var ch := match d
    case 0 => "0" case 1 => "1" case 2 => "2" case 3 => "3" case 4 => "4"
    case 5 => "5" case 6 => "6" case 7 => "7" case 8 => "8" case _ => "9";
  if n < 10 then ch else NatToStr(n / 10) + ch
}

function MissingProfileRoles(pRoles: seq<string>, roles: seq<RoleEntryIn>): seq<string>
{
  if |pRoles| == 0 then []
  else (if LookupRole(roles, pRoles[0]).NoStr? then [pRoles[0]] else []) + MissingProfileRoles(pRoles[1..], roles)
}

function HolderHits(hs: seq<HolderIn>): seq<RefusedHit>
{
  if |hs| == 0 then []
  else
    var k := if hs[0].has_label && |hs[0].lbl| > 0 then LabelKeyMaterialKind(hs[0].lbl) else "";
    (if k != "" then [RefusedHit("holders.label", k)] else []) + HolderHits(hs[1..])
}

function RoleHits(rs: seq<RoleEntryIn>): seq<RefusedHit>
{
  if |rs| == 0 then []
  else
    var k := if rs[0].has_val then LabelKeyMaterialKind(rs[0].holder_label) else "";
    (if k != "" then [RefusedHit("roles." + rs[0].role_name, k)] else []) + RoleHits(rs[1..])
}

function KeyMaterialHits(holders: seq<HolderIn>, roles: seq<RoleEntryIn>): seq<RefusedHit>
{
  HolderHits(holders) + RoleHits(roles)
}

predicate HoldersValid(hs: seq<HolderIn>)
{
  forall i {:trigger hs[i]} :: 0 <= i < |hs| ==> hs[i].is_obj && hs[i].has_label && |hs[i].lbl| > 0
}

predicate GenericRoleNamesValid(rs: seq<RoleEntryIn>)
{
  forall i {:trigger rs[i]} :: 0 <= i < |rs| ==> |TrimStr(rs[i].role_name)| > 0
}

function NonNullRoleNames(roles: seq<RoleEntryIn>): seq<string>
{
  if |roles| == 0 then []
  else (if roles[0].has_val then [roles[0].role_name] else []) + NonNullRoleNames(roles[1..])
}

function DeclaredRolesSpec(p: string, roles: seq<RoleEntryIn>): seq<string>
{
  if p != "generic" then ProfileRoles(p) else NonNullRoleNames(roles)
}

predicate StrLt(a: string, b: string)
  decreases |a|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else StrLt(a[1..], b[1..])
}

function PairKey(a: string, b: string): string
{
  if StrLt(b, a) then b + "|" + a else a + "|" + b
}

function {:opaque} UnknownRoleFindingsSpec(p: string, roles: seq<RoleEntryIn>): seq<Finding>
{
  if p == "generic" || |roles| == 0 then []
  else
    var rn := roles[|roles| - 1].role_name;
    UnknownRoleFindingsSpec(p, roles[..|roles| - 1]) +
    (if !(rn in ProfileRoles(p)) then [Finding("roles", "warn", "unknown or misspelled role \"" + rn + "\" in roles map", ProfileCite(p))] else [])
}

function DedupPairsStep(seen: set<string>, pairs: seq<(string, string, string)>): seq<(string, string, string)>
  decreases |pairs|
{
  if |pairs| == 0 then []
  else
    var (a, b, c) := pairs[0];
    var k := PairKey(a, b);
    if k in seen then DedupPairsStep(seen, pairs[1..])
    else [(a, b, c)] + DedupPairsStep(seen + {k}, pairs[1..])
}

function TagPairs(ps: seq<PairIn>, cite: string): seq<(string, string, string)>
{
  if |ps| == 0 then []
  else TagPairs(ps[..|ps| - 1], cite) + [(ps[|ps| - 1].a, ps[|ps| - 1].b, cite)]
}

function {:opaque} AllDistinctPairsSpec(p: string, policyPairs: seq<RawDistinctEntry>): seq<(string, string, string)>
{
  var raw := (if p != "generic" then TagPairs(ProfileDistinctPairs(p), ProfileCite(p)) else []) +
             TagPairs(ExtractValidPairs(policyPairs), "caller-declared policy (require_distinct)");
  DedupPairsStep({}, raw)
}

function {:opaque} CheckedPairsSpec(pairs: seq<(string, string, string)>, roles: seq<RoleEntryIn>): seq<CheckedPair>
{
  if |pairs| == 0 then []
  else
    var (pa, pb, _) := pairs[|pairs| - 1];
    var va := LookupRole(roles, pa);
    var vb := LookupRole(roles, pb);
    CheckedPairsSpec(pairs[..|pairs| - 1], roles) +
    (if va.SomeStr? && vb.SomeStr? then [CheckedPair(pa, pb, va.s, va.s == vb.s)] else [])
}

function {:opaque} ViolationsSpec(pairs: seq<(string, string, string)>, roles: seq<RoleEntryIn>): seq<Violation>
{
  if |pairs| == 0 then []
  else
    var (pa, pb, pcite) := pairs[|pairs| - 1];
    var va := LookupRole(roles, pa);
    var vb := LookupRole(roles, pb);
    ViolationsSpec(pairs[..|pairs| - 1], roles) +
    (if va.SomeStr? && vb.SomeStr? && va.s == vb.s then [Violation(pa, pb, va.s, pcite)] else [])
}

function {:opaque} SepFindingsSpec(pairs: seq<(string, string, string)>, roles: seq<RoleEntryIn>): seq<Finding>
{
  if |pairs| == 0 then []
  else
    var (pa, pb, pcite) := pairs[|pairs| - 1];
    var va := LookupRole(roles, pa);
    var vb := LookupRole(roles, pb);
    SepFindingsSpec(pairs[..|pairs| - 1], roles) +
    (if va.SomeStr? && vb.SomeStr? && va.s == vb.s then
       [Finding("separation", "fail", "roles \"" + pa + "\" and \"" + pb + "\" are held by the same label \"" + va.s + "\"", pcite)]
     else [])
}

function SeenLabelsSpec(declRoles: seq<string>, roles: seq<RoleEntryIn>): seq<string>
{
  if |declRoles| == 0 then []
  else
    var prev := SeenLabelsSpec(declRoles[..|declRoles| - 1], roles);
    var lv := LookupRole(roles, declRoles[|declRoles| - 1]);
    if lv.SomeStr? && !(lv.s in prev) then prev + [lv.s] else prev
}

function RolesForLabelSpec(declRoles: seq<string>, roles: seq<RoleEntryIn>, lbl: string): seq<string>
{
  if |declRoles| == 0 then []
  else
    var rn := declRoles[|declRoles| - 1];
    var lv := LookupRole(roles, rn);
    RolesForLabelSpec(declRoles[..|declRoles| - 1], roles, lbl) +
    (if lv == SomeStr(lbl) then [rn] else [])
}

function {:opaque} MultiRolesSpec(labels: seq<string>, declRoles: seq<string>, roles: seq<RoleEntryIn>): seq<MultiRole>
{
  if |labels| == 0 then []
  else
    var lbl := labels[|labels| - 1];
    var held := RolesForLabelSpec(declRoles, roles, lbl);
    MultiRolesSpec(labels[..|labels| - 1], declRoles, roles) +
    (if |held| > 1 then [MultiRole(lbl, held)] else [])
}

function SingleSignersForHeld(lbl: string, held: seq<string>, holders: seq<HolderIn>): seq<SingleSigner>
{
  if |held| == 0 then []
  else
    var hIdx := LookupHolder(holders, lbl);
    SingleSignersForHeld(lbl, held[..|held| - 1], holders) +
    (if 0 <= hIdx < |holders| && IsSingleSignerHolder(holders[hIdx]) then [SingleSigner(lbl, held[|held| - 1], holders[hIdx].kind)] else [])
}

function {:opaque} SingleSignersSpec(labels: seq<string>, declRoles: seq<string>, roles: seq<RoleEntryIn>, holders: seq<HolderIn>): seq<SingleSigner>
{
  if |labels| == 0 then []
  else
    var lbl := labels[|labels| - 1];
    var held := RolesForLabelSpec(declRoles, roles, lbl);
    SingleSignersSpec(labels[..|labels| - 1], declRoles, roles, holders) + SingleSignersForHeld(lbl, held, holders)
}

function ConcFindingsForHeld(lbl: string, held: seq<string>, holders: seq<HolderIn>): seq<Finding>
{
  if |held| == 0 then []
  else
    var hIdx := LookupHolder(holders, lbl);
    ConcFindingsForHeld(lbl, held[..|held| - 1], holders) +
    (if 0 <= hIdx < |holders| && IsSingleSignerHolder(holders[hIdx]) then
       [Finding("concentration", "warn", "critical role \"" + held[|held| - 1] + "\" held by single-signer \"" + lbl + "\" (kind " + holders[hIdx].kind_raw + ")", "caller-declared policy (key concentration)")]
     else [])
}

function {:opaque} ConcFindingsSpec(p: string, labels: seq<string>, declRoles: seq<string>, roles: seq<RoleEntryIn>, holders: seq<HolderIn>): seq<Finding>
{
  if |labels| == 0 then []
  else
    var lbl := labels[|labels| - 1];
    var held := RolesForLabelSpec(declRoles, roles, lbl);
    var mf := if |held| > 1 then [Finding("concentration", if |held| >= 3 then "fail" else "warn", "label \"" + lbl + "\" holds " + NatToStr(|held|) + " critical roles (" + JoinComma(held) + ")", ProfileCite(p))] else [];
    ConcFindingsSpec(p, labels[..|labels| - 1], declRoles, roles, holders) + mf + ConcFindingsForHeld(lbl, held, holders)
}

function SumMinters(ms: seq<MinterIn>): OptRat
{
  if |ms| == 0 then SomeRat(Rat(0, 1))
  else OptRatAdd(SumMinters(ms[..|ms| - 1]), NumOrZero(ms[|ms| - 1].allowance_val))
}

function {:opaque} PerMinterSpec(ms: seq<MinterIn>, maxSingleRaw: RawNumVal): seq<PerMinter>
{
  if |ms| == 0 then []
  else
    var m := ms[|ms| - 1];
    var allow := NumOrZero(m.allowance_val);
    PerMinterSpec(ms[..|ms| - 1], maxSingleRaw) + [PerMinter(m.holder_label, allow, HasCeiling(maxSingleRaw) && OptRatGt(allow, CeilingNum(maxSingleRaw)))]
}

function {:opaque} PerMinterFindingsSpec(ms: seq<MinterIn>, maxSingleRaw: RawNumVal): seq<Finding>
{
  if |ms| == 0 then []
  else
    var m := ms[|ms| - 1];
    var allow := NumOrZero(m.allowance_val);
    var maxS := CeilingNum(maxSingleRaw);
    PerMinterFindingsSpec(ms[..|ms| - 1], maxSingleRaw) +
    (if HasCeiling(maxSingleRaw) && OptRatGt(allow, maxS) then
       [Finding("issuance", "fail", "minter \"" + m.holder_label + "\" allowance " + RatToStr(allow.r) + " exceeds single-minter ceiling " + RatToStr(maxS.r), "caller-declared policy (max_single_minter_allowance_minor)")]
     else [])
}

function {:opaque} MultisigFindingsSpec(reqMsig: seq<string>, roles: seq<RoleEntryIn>, holders: seq<HolderIn>): seq<Finding>
{
  if |reqMsig| == 0 then []
  else
    var rn := reqMsig[|reqMsig| - 1];
    var lv := LookupRole(roles, rn);
    var add :=
      if lv.SomeStr? then
        var hIdx := LookupHolder(holders, lv.s);
        if !(0 <= hIdx < |holders|) || !IsMultisigHolder(holders[hIdx]) then
          var hKind := if 0 <= hIdx < |holders| then holders[hIdx].kind_raw else "undefined";
          var hThr := if 0 <= hIdx < |holders| then holders[hIdx].threshold_raw else "undefined";
          var hSig := if 0 <= hIdx < |holders| then holders[hIdx].signers_raw else "undefined";
          [Finding("multisig", "fail", "role \"" + rn + "\" requires a multisig holder but \"" + lv.s + "\" is kind " + hKind + " with threshold " + hThr + " signers " + hSig, "caller-declared policy (require_multisig_for)")]
        else []
      else [];
    MultisigFindingsSpec(reqMsig[..|reqMsig| - 1], roles, holders) + add
}

function EvalCap(p: string, cap: string, declRoles: seq<string>, roles: seq<RoleEntryIn>): CapOut
{
  var rn := CapRoleName(p, cap);
  if rn.NoStr? then CapAbsent
  else
    var h := LookupRole(roles, rn.s);
    var present := (rn.s in declRoles) && h.SomeStr?;
    CapPresent(present, rn.s, if present then h else NoStr)
}

function CountSeverity(fs: seq<Finding>, sev: string): nat
{
  if |fs| == 0 then 0
  else CountSeverity(fs[..|fs| - 1], sev) + (if fs[|fs| - 1].severity == sev then 1 else 0)
}

function RatToStr(r: Rat): string
{
  var q := r.num / r.den;
  var rem := r.num % r.den;
  if rem == 0 then (if q < 0 then "-" + NatToStr(-q) else NatToStr(q))
  else
    var neg := r.num < 0;
    var a := if neg then -r.num else r.num;
    var ip := a / r.den;
    var fp := a % r.den;
    (if neg then "-" else "") + NatToStr(ip) + "." + FracToStr(fp, r.den, 15)
}

function FracToStr(rem: nat, den: PosInt, fuel: nat): string
  decreases fuel
{
  if rem == 0 || fuel == 0 then ""
  else
    var d := (rem * 10) / den;
    var nr := (rem * 10) % den;
    NatToStr(d) + FracToStr(nr, den, fuel - 1)
}

function MakeRefusalOut(reason: string, hits: seq<RefusedHit>): Output
{
  Output(true, true, "REFUSED", reason, hits, "", [], [], [], [], [], NoBreach, CapAbsent, CapAbsent, CapAbsent, [], 0, 0)
}

method {:opaque} CheckKeyMaterial(holders: seq<HolderIn>, roles: seq<RoleEntryIn>) returns (hits: seq<RefusedHit>)
  ensures hits == KeyMaterialHits(holders, roles)
{
  var hHits: seq<RefusedHit> := [];
  var i := |holders|;
  while i > 0
    invariant 0 <= i <= |holders|
    invariant hHits == HolderHits(holders[i..])
  {
    i := i - 1;
    var k := if holders[i].has_label && |holders[i].lbl| > 0 then LabelKeyMaterialKind(holders[i].lbl) else "";
    if k != "" { hHits := [RefusedHit("holders.label", k)] + hHits; }
  }
  assert holders[0..] == holders;

  var rHits: seq<RefusedHit> := [];
  var j := |roles|;
  while j > 0
    invariant 0 <= j <= |roles|
    invariant rHits == RoleHits(roles[j..])
  {
    j := j - 1;
    var k := if roles[j].has_val then LabelKeyMaterialKind(roles[j].holder_label) else "";
    if k != "" { rHits := [RefusedHit("roles." + roles[j].role_name, k)] + rHits; }
  }
  assert roles[0..] == roles;
  hits := hHits + rHits;
}

method EvalUnknownRoles(p: string, roles: seq<RoleEntryIn>) returns (uFinds: seq<Finding>)
  ensures uFinds == UnknownRoleFindingsSpec(p, roles)
{
  reveal UnknownRoleFindingsSpec();
  uFinds := [];
  if p == "generic" { return; }
  var profRoles := ProfileRoles(p);
  var profCite := ProfileCite(p);
  var i := 0;
  while i < |roles|
    invariant 0 <= i <= |roles|
    invariant uFinds == UnknownRoleFindingsSpec(p, roles[..i])
  {
    assert roles[..i + 1][..i] == roles[..i];
    var rn := roles[i].role_name;
    if !(rn in profRoles) {
      uFinds := uFinds + [Finding("roles", "warn", "unknown or misspelled role \"" + rn + "\" in roles map", profCite)];
    }
    i := i + 1;
  }
  assert roles[..|roles|] == roles;
}

method EvalSeparation(p: string, roles: seq<RoleEntryIn>, policyPairs: seq<RawDistinctEntry>)
  returns (checked: seq<CheckedPair>, viols: seq<Violation>, sepFinds: seq<Finding>)
  ensures checked == CheckedPairsSpec(AllDistinctPairsSpec(p, policyPairs), roles)
  ensures viols == ViolationsSpec(AllDistinctPairsSpec(p, policyPairs), roles)
  ensures sepFinds == SepFindingsSpec(AllDistinctPairsSpec(p, policyPairs), roles)
{
  reveal AllDistinctPairsSpec();
  reveal CheckedPairsSpec();
  reveal ViolationsSpec();
  reveal SepFindingsSpec();
  var pairList := AllDistinctPairsSpec(p, policyPairs);
  checked := [];
  viols := [];
  sepFinds := [];
  var ci := 0;
  while ci < |pairList|
    invariant 0 <= ci <= |pairList|
    invariant checked == CheckedPairsSpec(pairList[..ci], roles)
    invariant viols == ViolationsSpec(pairList[..ci], roles)
    invariant sepFinds == SepFindingsSpec(pairList[..ci], roles)
  {
    assert pairList[..ci + 1][..ci] == pairList[..ci];
    var (pa, pb, pcite) := pairList[ci];
    var va := LookupRole(roles, pa);
    var vb := LookupRole(roles, pb);
    if va.SomeStr? && vb.SomeStr? {
      var viol := va.s == vb.s;
      checked := checked + [CheckedPair(pa, pb, va.s, viol)];
      if viol {
        sepFinds := sepFinds + [Finding("separation", "fail", "roles \"" + pa + "\" and \"" + pb + "\" are held by the same label \"" + va.s + "\"", pcite)];
        viols := viols + [Violation(pa, pb, va.s, pcite)];
      }
    }
    ci := ci + 1;
  }
  assert pairList[..|pairList|] == pairList;
}

method EvalConcentration(p: string, declRoles: seq<string>, roles: seq<RoleEntryIn>, holders: seq<HolderIn>)
  returns (multiRoles: seq<MultiRole>, singleSigners: seq<SingleSigner>, concFinds: seq<Finding>)
  ensures multiRoles == MultiRolesSpec(SeenLabelsSpec(declRoles, roles), declRoles, roles)
  ensures singleSigners == SingleSignersSpec(SeenLabelsSpec(declRoles, roles), declRoles, roles, holders)
  ensures concFinds == ConcFindingsSpec(p, SeenLabelsSpec(declRoles, roles), declRoles, roles, holders)
{
  reveal MultiRolesSpec();
  reveal SingleSignersSpec();
  reveal ConcFindingsSpec();
  var labels := SeenLabelsSpec(declRoles, roles);
  var profCite := ProfileCite(p);
  multiRoles := [];
  singleSigners := [];
  concFinds := [];
  var li := 0;
  while li < |labels|
    invariant 0 <= li <= |labels|
    invariant multiRoles == MultiRolesSpec(labels[..li], declRoles, roles)
    invariant singleSigners == SingleSignersSpec(labels[..li], declRoles, roles, holders)
    invariant concFinds == ConcFindingsSpec(p, labels[..li], declRoles, roles, holders)
  {
    assert labels[..li + 1][..li] == labels[..li];
    var lbl := labels[li];
    var held := RolesForLabelSpec(declRoles, roles, lbl);
    if |held| > 1 {
      multiRoles := multiRoles + [MultiRole(lbl, held)];
      var sev := if |held| >= 3 then "fail" else "warn";
      concFinds := concFinds + [Finding("concentration", sev, "label \"" + lbl + "\" holds " + NatToStr(|held|) + " critical roles (" + JoinComma(held) + ")", profCite)];
    }
    var ssForLbl := SingleSignersForHeld(lbl, held, holders);
    var cfForLbl := ConcFindingsForHeld(lbl, held, holders);
    singleSigners := singleSigners + ssForLbl;
    concFinds := concFinds + cfForLbl;
    li := li + 1;
  }
  assert labels[..|labels|] == labels;
}

method EvalIssuance(ms: seq<MinterIn>, maxSingleRaw: RawNumVal, maxTotalRaw: RawNumVal)
  returns (perMinter: seq<PerMinter>, totBreach: OptTotalBreach, issFinds: seq<Finding>)
  ensures perMinter == PerMinterSpec(ms, maxSingleRaw)
  ensures totBreach == (if HasCeiling(maxTotalRaw) && OptRatGt(SumMinters(ms), CeilingNum(maxTotalRaw)) then TotalBreach(SumMinters(ms), CeilingNum(maxTotalRaw)) else NoBreach)
  ensures issFinds == PerMinterFindingsSpec(ms, maxSingleRaw) + (if HasCeiling(maxTotalRaw) && OptRatGt(SumMinters(ms), CeilingNum(maxTotalRaw)) then [Finding("issuance", "fail", "total minter allowance " + RatToStr(SumMinters(ms).r) + " exceeds policy ceiling " + RatToStr(CeilingNum(maxTotalRaw).r), "caller-declared policy (max_total_allowance_minor)")] else [])
{
  reveal PerMinterSpec();
  reveal PerMinterFindingsSpec();
  var hasMaxS := HasCeiling(maxSingleRaw);
  var maxS := CeilingNum(maxSingleRaw);
  var hasMaxT := HasCeiling(maxTotalRaw);
  var maxT := CeilingNum(maxTotalRaw);
  perMinter := [];
  issFinds := [];
  var totAllow: OptRat := SomeRat(Rat(0, 1));
  var mi := 0;
  while mi < |ms|
    invariant 0 <= mi <= |ms|
    invariant totAllow == SumMinters(ms[..mi])
    invariant perMinter == PerMinterSpec(ms[..mi], maxSingleRaw)
    invariant issFinds == PerMinterFindingsSpec(ms[..mi], maxSingleRaw)
  {
    assert ms[..mi + 1][..mi] == ms[..mi];
    var m := ms[mi];
    var allow := NumOrZero(m.allowance_val);
    totAllow := OptRatAdd(totAllow, allow);
    var overS := hasMaxS && OptRatGt(allow, maxS);
    perMinter := perMinter + [PerMinter(m.holder_label, allow, overS)];
    if overS {
      issFinds := issFinds + [Finding("issuance", "fail", "minter \"" + m.holder_label + "\" allowance " + RatToStr(allow.r) + " exceeds single-minter ceiling " + RatToStr(maxS.r), "caller-declared policy (max_single_minter_allowance_minor)")];
    }
    mi := mi + 1;
  }
  assert ms[..|ms|] == ms;

  totBreach := NoBreach;
  if hasMaxT && OptRatGt(totAllow, maxT) {
    totBreach := TotalBreach(totAllow, maxT);
    issFinds := issFinds + [Finding("issuance", "fail", "total minter allowance " + RatToStr(totAllow.r) + " exceeds policy ceiling " + RatToStr(maxT.r), "caller-declared policy (max_total_allowance_minor)")];
  }
}

method EvalMultisig(reqMsig: seq<string>, roles: seq<RoleEntryIn>, holders: seq<HolderIn>) returns (msigFinds: seq<Finding>)
  ensures msigFinds == MultisigFindingsSpec(reqMsig, roles, holders)
{
  reveal MultisigFindingsSpec();
  msigFinds := [];
  var msi := 0;
  while msi < |reqMsig|
    invariant 0 <= msi <= |reqMsig|
    invariant msigFinds == MultisigFindingsSpec(reqMsig[..msi], roles, holders)
  {
    assert reqMsig[..msi + 1][..msi] == reqMsig[..msi];
    var rn := reqMsig[msi];
    var lv := LookupRole(roles, rn);
    if lv.SomeStr? {
      LemmaLookupHolderBounds(holders, lv.s);
      var hIdx := LookupHolder(holders, lv.s);
      if hIdx < 0 || !IsMultisigHolder(holders[hIdx]) {
        var hKind := if hIdx >= 0 then holders[hIdx].kind_raw else "undefined";
        var hThr := if hIdx >= 0 then holders[hIdx].threshold_raw else "undefined";
        var hSig := if hIdx >= 0 then holders[hIdx].signers_raw else "undefined";
        msigFinds := msigFinds + [Finding("multisig", "fail", "role \"" + rn + "\" requires a multisig holder but \"" + lv.s + "\" is kind " + hKind + " with threshold " + hThr + " signers " + hSig, "caller-declared policy (require_multisig_for)")];
      }
    }
    msi := msi + 1;
  }
  assert reqMsig[..|reqMsig|] == reqMsig;
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures (!ValidProfile(inp.profile) || !inp.roles_is_obj || |inp.roles| == 0 || |inp.holders| == 0) ==> (o.refused && o.manual_review_required && o.verdict == "REFUSED" && o.reason == (if !ValidProfile(inp.profile) then "profile must be one of fiattoken, usdp, generic" else "roles map and at least one holder are required"))
  ensures (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && !HoldersValid(inp.holders)) ==> (o.refused && o.verdict == "REFUSED" && o.reason == "holders must be non-null objects with a label")
  ensures (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| > 0) ==> (o.refused && o.verdict == "REFUSED" && o.refused_hits == KeyMaterialHits(inp.holders, inp.roles))
  ensures (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| == 0 && inp.profile.s != "generic" && |MissingProfileRoles(ProfileRoles(inp.profile.s), inp.roles)| > 0) ==> (o.refused && o.verdict == "REFUSED" && o.reason == "partial role map: missing required roles (" + JoinComma(MissingProfileRoles(ProfileRoles(inp.profile.s), inp.roles)) + ")")
  ensures (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| == 0 && inp.profile.s == "generic" && !GenericRoleNamesValid(inp.roles)) ==> (o.refused && o.verdict == "REFUSED" && o.reason == "role names must be non-empty, non-whitespace labels")
  ensures (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| == 0 && (inp.profile.s == "generic" || |MissingProfileRoles(ProfileRoles(inp.profile.s), inp.roles)| == 0) && (inp.profile.s != "generic" || GenericRoleNamesValid(inp.roles))) ==> !o.refused
  ensures !o.refused ==> (ValidProfile(inp.profile) && o.profile == inp.profile.s && o.checked_pairs == CheckedPairsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles) && o.violations == ViolationsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles))
  ensures !o.refused ==> (o.multi_role_labels == MultiRolesSpec(SeenLabelsSpec(DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles), DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles) && o.single_signer_critical == SingleSignersSpec(SeenLabelsSpec(DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles), DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles, inp.holders))
  ensures !o.refused ==> (o.per_minter == PerMinterSpec(inp.minters, inp.max_single) && o.total_breach == (if HasCeiling(inp.max_total) && OptRatGt(SumMinters(inp.minters), CeilingNum(inp.max_total)) then TotalBreach(SumMinters(inp.minters), CeilingNum(inp.max_total)) else NoBreach))
  ensures !o.refused ==> (o.cap_pause == EvalCap(inp.profile.s, "pause", DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles) && o.cap_freeze == EvalCap(inp.profile.s, "freeze", DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles) && o.cap_upgrade == EvalCap(inp.profile.s, "upgrade", DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles))
  ensures !o.refused ==> (o.findings == UnknownRoleFindingsSpec(inp.profile.s, inp.roles) + SepFindingsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles) + ConcFindingsSpec(inp.profile.s, SeenLabelsSpec(DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles), DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles, inp.holders) + PerMinterFindingsSpec(inp.minters, inp.max_single) + (if HasCeiling(inp.max_total) && OptRatGt(SumMinters(inp.minters), CeilingNum(inp.max_total)) then [Finding("issuance", "fail", "total minter allowance " + RatToStr(SumMinters(inp.minters).r) + " exceeds policy ceiling " + RatToStr(CeilingNum(inp.max_total).r), "caller-declared policy (max_total_allowance_minor)")] else []) + MultisigFindingsSpec(inp.require_multisig_for, inp.roles, inp.holders))
  ensures !o.refused ==> (o.fail_count == CountSeverity(o.findings, "fail") && o.warn_count == CountSeverity(o.findings, "warn") && o.verdict == (if o.fail_count > 0 then "FAIL" else if o.warn_count > 0 then "PASS_WITH_FINDINGS" else "PASS") && o.manual_review_required == (o.verdict != "PASS"))
{
  if !ValidProfile(inp.profile) || !inp.roles_is_obj || |inp.roles| == 0 || |inp.holders| == 0 {
    var reason := if !ValidProfile(inp.profile) then "profile must be one of fiattoken, usdp, generic" else "roles map and at least one holder are required";
    o := MakeRefusalOut(reason, []);
    return;
  }
  var prof := inp.profile.s;

  var hi := 0;
  while hi < |inp.holders|
    invariant 0 <= hi <= |inp.holders|
    invariant forall j {:trigger inp.holders[j]} :: 0 <= j < hi ==> inp.holders[j].is_obj && inp.holders[j].has_label && |inp.holders[j].lbl| > 0
  {
    var h := inp.holders[hi];
    if !h.is_obj || !h.has_label || |h.lbl| == 0 {
      o := MakeRefusalOut("holders must be non-null objects with a label", []);
      return;
    }
    hi := hi + 1;
  }

  var hits := CheckKeyMaterial(inp.holders, inp.roles);
  if |hits| > 0 {
    o := MakeRefusalOut("holder or role values look like an address, public key or private key — this tool accepts role labels only", hits);
    return;
  }

  if prof != "generic" {
    var missing := MissingProfileRoles(ProfileRoles(prof), inp.roles);
    if |missing| > 0 {
      o := MakeRefusalOut("partial role map: missing required roles (" + JoinComma(missing) + ")", []);
      return;
    }
  } else {
    var ri := 0;
    while ri < |inp.roles|
      invariant 0 <= ri <= |inp.roles|
      invariant forall j {:trigger inp.roles[j]} :: 0 <= j < ri ==> |TrimStr(inp.roles[j].role_name)| > 0
    {
      if |TrimStr(inp.roles[ri].role_name)| == 0 {
        o := MakeRefusalOut("role names must be non-empty, non-whitespace labels", []);
        return;
      }
      ri := ri + 1;
    }
  }

  var declRoles := DeclaredRolesSpec(prof, inp.roles);
  var uFinds := EvalUnknownRoles(prof, inp.roles);
  var checkedPairs, violations, sepFinds := EvalSeparation(prof, inp.roles, inp.require_distinct);
  var multiRoles, singleSigners, concFinds := EvalConcentration(prof, declRoles, inp.roles, inp.holders);
  var perMinter, totBreach, issFinds := EvalIssuance(inp.minters, inp.max_single, inp.max_total);
  var capPause := EvalCap(prof, "pause", declRoles, inp.roles);
  var capFreeze := EvalCap(prof, "freeze", declRoles, inp.roles);
  var capUpgrade := EvalCap(prof, "upgrade", declRoles, inp.roles);
  var msigFinds := EvalMultisig(inp.require_multisig_for, inp.roles, inp.holders);

  var findings := uFinds + sepFinds + concFinds + issFinds + msigFinds;
  var failCnt: nat := 0;
  var warnCnt: nat := 0;
  var fi := 0;
  while fi < |findings|
    invariant 0 <= fi <= |findings|
    invariant failCnt == CountSeverity(findings[..fi], "fail")
    invariant warnCnt == CountSeverity(findings[..fi], "warn")
  {
    assert findings[..fi + 1][..fi] == findings[..fi];
    if findings[fi].severity == "fail" { failCnt := failCnt + 1; }
    else if findings[fi].severity == "warn" { warnCnt := warnCnt + 1; }
    fi := fi + 1;
  }
  assert findings[..|findings|] == findings;

  var verdict := if failCnt > 0 then "FAIL" else if warnCnt > 0 then "PASS_WITH_FINDINGS" else "PASS";
  o := Output(
    false, verdict != "PASS", verdict, "", [],
    prof, checkedPairs, violations, multiRoles, singleSigners,
    perMinter, totBreach, capPause, capFreeze, capUpgrade,
    findings, failCnt, warnCnt
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  if !ValidProfile(inp.profile) {
    assert o.refused && o.verdict == "REFUSED" && o.reason == "profile must be one of fiattoken, usdp, generic";
  } else if !o.refused {
    assert o.profile == inp.profile.s;
    assert o.checked_pairs == CheckedPairsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles);
    assert o.violations == ViolationsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles);
    assert o.single_signer_critical == SingleSignersSpec(SeenLabelsSpec(DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles), DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles, inp.holders);
    assert o.per_minter == PerMinterSpec(inp.minters, inp.max_single);
    assert o.total_breach == (if HasCeiling(inp.max_total) && OptRatGt(SumMinters(inp.minters), CeilingNum(inp.max_total)) then TotalBreach(SumMinters(inp.minters), CeilingNum(inp.max_total)) else NoBreach);
    assert o.fail_count == CountSeverity(o.findings, "fail") && o.warn_count == CountSeverity(o.findings, "warn");
    assert o.verdict == (if o.fail_count > 0 then "FAIL" else if o.warn_count > 0 then "PASS_WITH_FINDINGS" else "PASS");
  }
}

lemma WitnessConstantsAndProfiles()
  ensures EVM_HEX_MIN == 20 && LONG_HEX_MIN == 64 && BASE58_MIN == 26 && BASE58_MAX == 44
  ensures ValidProfile(ProfStr("fiattoken")) && ValidProfile(ProfStr("usdp")) && ValidProfile(ProfStr("generic"))
  ensures !ValidProfile(ProfStr("other")) && !ValidProfile(ProfUndef) && !ValidProfile(ProfNull) && !ValidProfile(ProfOther)
  ensures |ProfileRoles("fiattoken")| == 6 && |ProfileRoles("usdp")| == 4 && |ProfileRoles("generic")| == 0
  ensures CapRoleName("fiattoken", "freeze") == SomeStr("blacklister") && CapRoleName("usdp", "freeze") == SomeStr("asset_protection") && CapRoleName("usdp", "upgrade") == NoStr
{}

lemma WitnessHoldersAndRats()
  ensures IsMultisigHolder(HolderIn(true, true, "m", KindStr("multisig"), "multisig", RawNum(Rat(2, 1)), "2", RawNum(Rat(1, 1)), "1"))
  ensures !IsMultisigHolder(HolderIn(true, true, "m", KindStr("multisig"), "multisig", RawNum(Rat(0, 1)), "0", RawNum(Rat(0, 1)), "0"))
  ensures IsMultisigHolder(HolderIn(true, true, "t", KindStr("timelock"), "timelock", RawUndef, "undefined", RawUndef, "undefined"))
  ensures !IsMultisigHolder(HolderIn(true, true, "t", KindStr("timelock"), "timelock", RawStr("abc", NoRat), "abc", RawUndef, "undefined"))
  ensures IsSingleSignerHolder(HolderIn(true, true, "e", KindStr("eoa"), "eoa", RawNum(Rat(0, 1)), "0", RawNum(Rat(0, 1)), "0"))
  ensures IsSingleSignerHolder(HolderIn(true, true, "s", KindStr("multisig"), "multisig", RawUndef, "undefined", RawNum(Rat(1, 1)), "1"))
  ensures !IsSingleSignerHolder(HolderIn(true, true, "s", KindStr("multisig"), "multisig", RawStr("abc", NoRat), "abc", RawNum(Rat(1, 1)), "1"))
  ensures !HasCeiling(RawUndef) && !HasCeiling(RawNull) && HasCeiling(RawNum(Rat(0, 1)))
  ensures ExtractValidPairs([DistinctNotArr, DistinctArr(["a"]), DistinctArr(["a", "b"]), DistinctArr(["a", "b", "c"])]) == [PairIn("a", "b")]
  ensures OptRatGt(SomeRat(Rat(1, 10)), SomeRat(Rat(0, 1)))
  ensures !OptRatGt(NoRat, SomeRat(Rat(0, 1)))
  ensures PairKey("owner", "master_minter") == "master_minter|owner"
{
  var ps := [DistinctNotArr, DistinctArr(["a"]), DistinctArr(["a", "b"]), DistinctArr(["a", "b", "c"])];
  assert ps[..3] == [DistinctNotArr, DistinctArr(["a"]), DistinctArr(["a", "b"])];
  assert ps[..3][..2] == ps[..2];
  assert ps[..2][..1] == ps[..1];
  assert ps[..1][..0] == [];
  assert ExtractValidPairs(ps[..1]) == [];
  assert ExtractValidPairs(ps[..2]) == [];
  assert ExtractValidPairs(ps[..3]) == [PairIn("a", "b")];
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert (!ValidProfile(inp.profile) || !inp.roles_is_obj || |inp.roles| == 0 || |inp.holders| == 0) ==> (o.refused && o.manual_review_required && o.verdict == "REFUSED" && o.reason == (if !ValidProfile(inp.profile) then "profile must be one of fiattoken, usdp, generic" else "roles map and at least one holder are required"));
  assert (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && !HoldersValid(inp.holders)) ==> (o.refused && o.verdict == "REFUSED" && o.reason == "holders must be non-null objects with a label");
  assert (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| > 0) ==> (o.refused && o.verdict == "REFUSED" && o.refused_hits == KeyMaterialHits(inp.holders, inp.roles));
  assert (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| == 0 && inp.profile.s != "generic" && |MissingProfileRoles(ProfileRoles(inp.profile.s), inp.roles)| > 0) ==> (o.refused && o.verdict == "REFUSED" && o.reason == "partial role map: missing required roles (" + JoinComma(MissingProfileRoles(ProfileRoles(inp.profile.s), inp.roles)) + ")");
  assert (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| == 0 && inp.profile.s == "generic" && !GenericRoleNamesValid(inp.roles)) ==> (o.refused && o.verdict == "REFUSED" && o.reason == "role names must be non-empty, non-whitespace labels");
  assert (ValidProfile(inp.profile) && inp.roles_is_obj && |inp.roles| > 0 && |inp.holders| > 0 && HoldersValid(inp.holders) && |KeyMaterialHits(inp.holders, inp.roles)| == 0 && (inp.profile.s == "generic" || |MissingProfileRoles(ProfileRoles(inp.profile.s), inp.roles)| == 0) && (inp.profile.s != "generic" || GenericRoleNamesValid(inp.roles))) ==> !o.refused;
  assert !o.refused ==> (ValidProfile(inp.profile) && o.profile == inp.profile.s && o.checked_pairs == CheckedPairsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles) && o.violations == ViolationsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles));
  assert !o.refused ==> (o.multi_role_labels == MultiRolesSpec(SeenLabelsSpec(DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles), DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles) && o.single_signer_critical == SingleSignersSpec(SeenLabelsSpec(DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles), DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles, inp.holders));
  assert !o.refused ==> (o.per_minter == PerMinterSpec(inp.minters, inp.max_single) && o.total_breach == (if HasCeiling(inp.max_total) && OptRatGt(SumMinters(inp.minters), CeilingNum(inp.max_total)) then TotalBreach(SumMinters(inp.minters), CeilingNum(inp.max_total)) else NoBreach));
  assert !o.refused ==> (o.cap_pause == EvalCap(inp.profile.s, "pause", DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles) && o.cap_freeze == EvalCap(inp.profile.s, "freeze", DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles) && o.cap_upgrade == EvalCap(inp.profile.s, "upgrade", DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles));
  assert !o.refused ==> (o.findings == UnknownRoleFindingsSpec(inp.profile.s, inp.roles) + SepFindingsSpec(AllDistinctPairsSpec(inp.profile.s, inp.require_distinct), inp.roles) + ConcFindingsSpec(inp.profile.s, SeenLabelsSpec(DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles), DeclaredRolesSpec(inp.profile.s, inp.roles), inp.roles, inp.holders) + PerMinterFindingsSpec(inp.minters, inp.max_single) + (if HasCeiling(inp.max_total) && OptRatGt(SumMinters(inp.minters), CeilingNum(inp.max_total)) then [Finding("issuance", "fail", "total minter allowance " + RatToStr(SumMinters(inp.minters).r) + " exceeds policy ceiling " + RatToStr(CeilingNum(inp.max_total).r), "caller-declared policy (max_total_allowance_minor)")] else []) + MultisigFindingsSpec(inp.require_multisig_for, inp.roles, inp.holders));
  assert !o.refused ==> (o.fail_count == CountSeverity(o.findings, "fail") && o.warn_count == CountSeverity(o.findings, "warn") && o.verdict == (if o.fail_count > 0 then "FAIL" else if o.warn_count > 0 then "PASS_WITH_FINDINGS" else "PASS") && o.manual_review_required == (o.verdict != "PASS"));
}
