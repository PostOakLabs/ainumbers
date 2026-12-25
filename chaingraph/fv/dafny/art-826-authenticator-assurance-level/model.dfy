// Exact-integer model of an authenticator assurance-level evaluator.
// The evaluator rates a declared authenticator set and session policy against
// a caller-supplied, versioned assurance framework.
//
// Input is the caller's raw policy_parameters value tagged as a JVal tree:
// null, undefined, other JavaScript values, out-of-domain values, booleans,
// strings, exact decimals, non-finite numbers, arrays and objects. A finite
// number is carried exactly as a numerator and a power-of-ten denominator
// (value = n / 10^p). The model performs every shape check, default, refusal
// and classification.
//
// Outputs are exact integers, booleans, strings, sequences and exact decimals.

const NOTE: string := "Rates a DECLARED authenticator set and session policy against a caller-supplied, versioned assurance framework -- never a hardcoded one. Every threshold, required factor category and restriction comes from the framework the caller declares; the kernel never interprets a framework it was not given. A criterion the definition cannot express (malformed criterion value) is reported as AAL_DEFINITION_INSUFFICIENT, distinct from AAL_SHORTFALL (declared data failing a well-formed criterion, reported per criterion as {criterion, required, found}) -- the two are never conflated. When the target level is not met, achieved_level falls back to the highest fully-met level below it. Measures declared capabilities only: it does not assert anyone controls any authenticator, and carries no user identifiers."

datatype JPair = JPair(key: string, val: JVal)

datatype JVal =
  | JNull
  | JUndef
  | JOther
  | JOutOfDomain
  | JBool(b: bool)
  | JStr(s: string)
  | JNum(n: int, p: int)
  | JNonFinite
  | JArr(items: seq<JVal>)
  | JObj(pairs: seq<JPair>)

datatype OptStr = NoStr | SomeStr(s: string)
datatype OptInt = NoInt | SomeInt(v: int) | SomeDec(n: int, p: int)
datatype NumCrit = NumAbsent | NumBad | NumOk(v: int) | NumDec(n: int, p: int)
datatype ArrCrit = ArrAbsent | ArrBad | ArrOk(items: seq<string>)
datatype BoolCrit = BoolAbsent | BoolBad | BoolOk(v: bool)

datatype Level = Level(
  level_id: OptStr,
  min_factors: NumCrit,
  required_factor_kinds: ArrCrit,
  max_reauth_interval_minutes: NumCrit,
  max_idle_minutes: NumCrit,
  restricted_authenticator_kinds: ArrCrit,
  phishing_resistant_required: BoolCrit,
  verifier_impersonation_resistant_required: BoolCrit,
  hardware_bound_required: BoolCrit,
  dynamic_authentication_required: BoolCrit
)

datatype Auth = Auth(
  kind: OptStr,
  factor_kinds: seq<string>,
  phishing_resistant: bool,
  verifier_impersonation_resistant: bool,
  hardware_bound: bool,
  dynamic: bool,
  restricted: bool
)

datatype UnmetVal = UInt(v: int) | UDec(n: int, p: int) | UBool(b: bool) | UStr(s: string) | UStrings(xs: seq<string>) | UNull
datatype Unmet = Unmet(criterion: string, required: UnmetVal, found: UnmetVal)
datatype Undecidable = Undecidable(criterion: string, reason: string)
datatype Step = Step(unmet: seq<Unmet>, undecidable: seq<Undecidable>, flags: seq<string>)
datatype EvalResult = EvalResult(
  criteria_evaluated: int,
  unmet: seq<Unmet>,
  undecidable: seq<Undecidable>,
  flags: seq<string>
)

datatype Out = Out(
  framework_ref_id: OptStr,
  framework_ref_version: OptStr,
  target_level: OptStr,
  target_level_found: bool,
  levels_defined: int,
  authenticator_count: int,
  session_declared: bool,
  criteria_evaluated: int,
  achieved_level: OptStr,
  meets_target: bool,
  unmet_criteria: seq<Unmet>,
  undecidable_count: int,
  undecidable: seq<Undecidable>,
  warnings: seq<string>,
  note: string
)

function Present(b: bool): int {
  if b then 1 else 0
}

// ---- raw tagged input reads ----

function FindPair(ps: seq<JPair>, key: string): JVal
  decreases ps
{
  if |ps| == 0 then JUndef
  else if ps[0].key == key then ps[0].val
  else FindPair(ps[1..], key)
}

function Field(v: JVal, key: string): JVal {
  match v
  case JObj(ps) => FindPair(ps, key)
  case _ => JUndef
}

function IsObjVal(v: JVal): bool {
  match v
  case JArr(_) => true
  case JObj(_) => true
  case _ => false
}

function IsPlainVal(v: JVal): bool {
  match v
  case JObj(_) => true
  case _ => false
}

function IsAbsentRaw(v: JVal): bool {
  match v
  case JUndef => true
  case JNull => true
  case _ => false
}

function SeqSize(xs: seq<JVal>): int
  decreases xs
{
  if |xs| == 0 then 0 else JSize(xs[0]) + SeqSize(xs[1..])
}

function PairSize(ps: seq<JPair>): int
  decreases ps
{
  if |ps| == 0 then 0 else JSize(ps[0].val) + PairSize(ps[1..])
}

function JSize(v: JVal): int
  decreases v
{
  match v
  case JArr(xs) => 1 + SeqSize(xs)
  case JObj(ps) => 1 + PairSize(ps)
  case _ => 1
}

function SeqHeight(xs: seq<JVal>): int
  decreases xs
{
  if |xs| == 0 then 0
  else
    var h := JHeight(xs[0]);
    var r := SeqHeight(xs[1..]);
    if h > r then h else r
}

function PairHeight(ps: seq<JPair>): int
  decreases ps
{
  if |ps| == 0 then 0
  else
    var h := JHeight(ps[0].val);
    var r := PairHeight(ps[1..]);
    if h > r then h else r
}

function JHeight(v: JVal): int
  decreases v
{
  match v
  case JArr(xs) => 1 + SeqHeight(xs)
  case JObj(ps) => 1 + PairHeight(ps)
  case _ => 1
}

function SeqOutOfDomain(xs: seq<JVal>): bool
  decreases xs
{
  if |xs| == 0 then false
  else JOutOfDomainVal(xs[0]) || SeqOutOfDomain(xs[1..])
}

function PairOutOfDomain(ps: seq<JPair>): bool
  decreases ps
{
  if |ps| == 0 then false
  else JOutOfDomainVal(ps[0].val) || PairOutOfDomain(ps[1..])
}

function JOutOfDomainVal(v: JVal): bool
  decreases v
{
  match v
  case JOutOfDomain => true
  case JArr(xs) => SeqOutOfDomain(xs)
  case JObj(ps) => PairOutOfDomain(ps)
  case _ => false
}

function SafeIntVal(n: int): bool {
  -9007199254740991 <= n <= 9007199254740991
}

function SeqBadNum(xs: seq<JVal>): bool
  decreases xs
{
  if |xs| == 0 then false
  else JBadNum(xs[0]) || SeqBadNum(xs[1..])
}

function PairBadNum(ps: seq<JPair>): bool
  decreases ps
{
  if |ps| == 0 then false
  else JBadNum(ps[0].val) || PairBadNum(ps[1..])
}

function JBadNum(v: JVal): bool
  decreases v
{
  match v
  case JNonFinite => true
  case JNum(n, p) => p == 0 && !SafeIntVal(n)
  case JArr(xs) => SeqBadNum(xs)
  case JObj(ps) => PairBadNum(ps)
  case _ => false
}

// Input refusal: pp is not a plain object, or the hash walk refuses it
// (depth above 504, more than 199000 values, a non-finite number or an
// unsafe integer anywhere, or an out-of-domain tagged value).
function Refused(pp: JVal): bool {
  JOutOfDomainVal(pp) || !IsPlainVal(pp) || JHeight(pp) > 504 || JSize(pp) > 199000 || JBadNum(pp)
}

function Eff(pp: JVal): JVal {
  if Refused(pp) then JObj([]) else pp
}

function FrameworkVal(pp: JVal): JVal {
  var f := Field(Eff(pp), "framework");
  if IsObjVal(f) then f else JUndef
}

function FrameworkId(pp: JVal): OptStr {
  OptStrOfRaw(Field(FrameworkVal(pp), "id"))
}

function FrameworkVersion(pp: JVal): OptStr {
  OptStrOfRaw(Field(FrameworkVal(pp), "version"))
}

function TargetLevel(pp: JVal): OptStr {
  OptStrOfRaw(Field(Eff(pp), "target_level"))
}

function LevelsRaw(pp: JVal): seq<JVal> {
  match Field(FrameworkVal(pp), "levels")
  case JArr(xs) => xs
  case _ => []
}

function LevelsSeq(xs: seq<JVal>): seq<Level>
  decreases xs
{
  if |xs| == 0 then [] else [ReadLevel(xs[0])] + LevelsSeq(xs[1..])
}

function Levels(pp: JVal): seq<Level> {
  LevelsSeq(LevelsRaw(pp))
}

function ObjItems(xs: seq<JVal>): seq<JVal>
  decreases xs
{
  if |xs| == 0 then []
  else
    var rest := ObjItems(xs[1..]);
    if IsObjVal(xs[0]) then [xs[0]] + rest else rest
}

function AuthenticatorsRaw(pp: JVal): seq<JVal> {
  match Field(Eff(pp), "authenticators")
  case JArr(xs) => ObjItems(xs)
  case _ => []
}

function AuthsSeq(xs: seq<JVal>): seq<Auth>
  decreases xs
{
  if |xs| == 0 then [] else [ReadAuth(xs[0])] + AuthsSeq(xs[1..])
}

function Auths(pp: JVal): seq<Auth> {
  AuthsSeq(AuthenticatorsRaw(pp))
}

function SessionVal(pp: JVal): JVal {
  var s := Field(Eff(pp), "session");
  if IsObjVal(s) then s else JUndef
}

function SessionDeclared(pp: JVal): bool {
  IsObjVal(Field(Eff(pp), "session"))
}

// ---- raw value classification ----

function OptStrOfRaw(raw: JVal): OptStr {
  match raw
  case JStr(s) => if |s| > 0 then SomeStr(s) else NoStr
  case _ => NoStr
}

function IsTrueRaw(raw: JVal): bool {
  match raw
  case JBool(b) => b
  case _ => false
}

function ClassifyNum(raw: JVal, integerOnly: bool): NumCrit {
  if IsAbsentRaw(raw) then NumAbsent
  else
    match raw
    case JNum(n, p) =>
      if n < 0 then NumBad
      else if n == 0 then NumOk(0)
      else if p == 0 then (if SafeIntVal(n) then NumOk(n) else NumBad)
      else (if integerOnly then NumBad else NumDec(n, p))
    case _ => NumBad
}

function ArrCritOfItems(xs: seq<JVal>): ArrCrit
  decreases xs
{
  if |xs| == 0 then ArrOk([])
  else
    match xs[0]
    case JStr(s) =>
      if |s| == 0 then ArrBad
      else
        (match ArrCritOfItems(xs[1..])
         case ArrOk(rest) => ArrOk([s] + rest)
         case _ => ArrBad)
    case _ => ArrBad
}

function ClassifyArr(raw: JVal): ArrCrit {
  if IsAbsentRaw(raw) then ArrAbsent
  else
    match raw
    case JArr(xs) => ArrCritOfItems(xs)
    case _ => ArrBad
}

function ClassifyBool(raw: JVal): BoolCrit {
  if IsAbsentRaw(raw) then BoolAbsent
  else
    match raw
    case JBool(b) => BoolOk(b)
    case _ => BoolBad
}

function FactorStringsOf(xs: seq<JVal>): seq<string>
  decreases xs
{
  if |xs| == 0 then []
  else
    var rest := FactorStringsOf(xs[1..]);
    match xs[0]
    case JStr(s) => if |s| == 0 then rest else [s] + rest
    case _ => rest
}

function FactorStrings(raw: JVal): seq<string> {
  match raw
  case JArr(xs) => FactorStringsOf(xs)
  case _ => []
}

function ReadLevel(raw: JVal): Level {
  Level(
    OptStrOfRaw(Field(raw, "level_id")),
    ClassifyNum(Field(raw, "min_factors"), true),
    ClassifyArr(Field(raw, "required_factor_kinds")),
    ClassifyNum(Field(raw, "max_reauth_interval_minutes"), false),
    ClassifyNum(Field(raw, "max_idle_minutes"), false),
    ClassifyArr(Field(raw, "restricted_authenticator_kinds")),
    ClassifyBool(Field(raw, "phishing_resistant_required")),
    ClassifyBool(Field(raw, "verifier_impersonation_resistant_required")),
    ClassifyBool(Field(raw, "hardware_bound_required")),
    ClassifyBool(Field(raw, "dynamic_authentication_required"))
  )
}

function ReadAuth(raw: JVal): Auth {
  Auth(
    OptStrOfRaw(Field(raw, "kind")),
    FactorStrings(Field(raw, "factor_kinds")),
    IsTrueRaw(Field(raw, "phishing_resistant")),
    IsTrueRaw(Field(raw, "verifier_impersonation_resistant")),
    IsTrueRaw(Field(raw, "hardware_bound")),
    IsTrueRaw(Field(raw, "dynamic")),
    IsTrueRaw(Field(raw, "restricted"))
  )
}

function SessionNumberRaw(raw: JVal): OptInt {
  match raw
  case JNum(n, p) =>
    if n < 0 then NoInt
    else if n == 0 then SomeInt(0)
    else if p == 0 then SomeInt(n)
    else SomeDec(n, p)
  case _ => NoInt
}

function ReauthFound(pp: JVal): OptInt {
  SessionNumberRaw(Field(SessionVal(pp), "reauth_interval_minutes"))
}

function IdleFound(pp: JVal): OptInt {
  SessionNumberRaw(Field(SessionVal(pp), "idle_timeout_minutes"))
}

// ---- evaluator ----

// Closed authenticator-kind enum owned by the node contract.
function IsKnownKind(s: string): bool {
  s == "password" || s == "otp_device" || s == "otp_sms" || s == "crypto_software"
    || s == "crypto_hardware" || s == "passkey_synced" || s == "passkey_device_bound"
    || s == "biometric_local"
}

function KnownKindOpt(k: OptStr): bool {
  match k
  case NoStr => false
  case SomeStr(s) => IsKnownKind(s)
}

function AllKindsKnown(auths: seq<Auth>): bool
  decreases |auths|
{
  if |auths| == 0 then true
  else KnownKindOpt(auths[0].kind) && AllKindsKnown(auths[1..])
}

// First level whose level_id equals target, or -1.
function FindLevelIndex(levels: seq<Level>, target: string): int
  ensures -1 <= FindLevelIndex(levels, target) < |levels|
  decreases |levels|
{
  if |levels| == 0 then -1
  else if levels[0].level_id == SomeStr(target) then 0
  else
    var r := FindLevelIndex(levels[1..], target);
    if r < 0 then -1 else r + 1
}

function TargetIndex(levels: seq<Level>, targetLevel: OptStr): int {
  match targetLevel
  case NoStr => -1
  case SomeStr(t) => FindLevelIndex(levels, t)
}

// Distinct non-empty factor categories across the declared set.
function NonEmptyStringSet(ks: seq<string>): set<string>
  decreases |ks|
{
  if |ks| == 0 then {}
  else if |ks[0]| > 0 then {ks[0]} + NonEmptyStringSet(ks[1..])
  else NonEmptyStringSet(ks[1..])
}

function FactorKinds(auths: seq<Auth>): set<string>
  decreases |auths|
{
  if |auths| == 0 then {} else NonEmptyStringSet(auths[0].factor_kinds) + FactorKinds(auths[1..])
}

function SetOfStrings(xs: seq<string>): set<string>
  decreases |xs|
{
  if |xs| == 0 then {} else {xs[0]} + SetOfStrings(xs[1..])
}

function MissingKinds(required: seq<string>, fk: set<string>): seq<string>
  decreases |required|
{
  if |required| == 0 then []
  else if required[0] in fk then MissingKinds(required[1..], fk)
  else [required[0]] + MissingKinds(required[1..], fk)
}

function MissingKindUnmets(ks: seq<string>): seq<Unmet>
  decreases |ks|
{
  if |ks| == 0 then []
  else [Unmet("required_factor_kinds", UStr(ks[0]), UNull)] + MissingKindUnmets(ks[1..])
}

function HasPhishingResistant(auths: seq<Auth>): bool
  decreases |auths|
{
  if |auths| == 0 then false
  else auths[0].phishing_resistant || HasPhishingResistant(auths[1..])
}

function HasVerifierImpersonationResistant(auths: seq<Auth>): bool
  decreases |auths|
{
  if |auths| == 0 then false
  else auths[0].verifier_impersonation_resistant || HasVerifierImpersonationResistant(auths[1..])
}

function HasHardwareBound(auths: seq<Auth>): bool
  decreases |auths|
{
  if |auths| == 0 then false
  else auths[0].hardware_bound || HasHardwareBound(auths[1..])
}

function HasDynamic(auths: seq<Auth>): bool
  decreases |auths|
{
  if |auths| == 0 then false
  else auths[0].dynamic || HasDynamic(auths[1..])
}

function KindInSet(k: OptStr, banned: set<string>): bool {
  match k
  case NoStr => false
  case SomeStr(s) => s in banned
}

function KindLabel(k: OptStr): string {
  match k
  case NoStr => "unknown"
  case SomeStr(s) => s
}

function Pow10(k: int): int
  requires k >= 0
  decreases k
{
  if k == 0 then 1 else 10 * Pow10(k - 1)
}

// Exact comparison n1/10^p1 > n2/10^p2.
function GtScaled(n1: int, p1: int, n2: int, p2: int): bool {
  if p1 >= p2 then n1 > n2 * Pow10(p1 - p2)
  else n1 * Pow10(p2 - p1) > n2
}

function ReqVal(c: NumCrit): UnmetVal {
  match c
  case NumOk(v) => UInt(v)
  case NumDec(n, p) => UDec(n, p)
  case _ => UNull
}

function IntervalExceeded(found: OptInt, c: NumCrit): bool {
  match c
  case NumOk(r) =>
    (match found
     case NoInt => true
     case SomeInt(v) => v > r
     case SomeDec(n, p) => GtScaled(n, p, r, 0))
  case NumDec(rn, rp) =>
    (match found
     case NoInt => true
     case SomeInt(v) => GtScaled(v, 0, rn, rp)
     case SomeDec(n, p) => GtScaled(n, p, rn, rp))
  case _ => false
}

function FoundVal(found: OptInt): UnmetVal {
  match found
  case NoInt => UNull
  case SomeInt(v) => UInt(v)
  case SomeDec(n, p) => UDec(n, p)
}

function RestrictedUsed(auths: seq<Auth>, banned: set<string>): seq<string>
  decreases |auths|
{
  if |auths| == 0 then []
  else if KindInSet(auths[0].kind, banned) || auths[0].restricted then
    [KindLabel(auths[0].kind)] + RestrictedUsed(auths[1..], banned)
  else RestrictedUsed(auths[1..], banned)
}

// Criteria present on a level (5 scalar/array keys + 4 capability keys).
function {:opaque} CriteriaCount(l: Level): int
  ensures 0 <= CriteriaCount(l) <= 9
{
  Present(l.min_factors != NumAbsent)
    + Present(l.required_factor_kinds != ArrAbsent)
    + Present(l.max_reauth_interval_minutes != NumAbsent)
    + Present(l.max_idle_minutes != NumAbsent)
    + Present(l.restricted_authenticator_kinds != ArrAbsent)
    + Present(l.phishing_resistant_required != BoolAbsent)
    + Present(l.verifier_impersonation_resistant_required != BoolAbsent)
    + Present(l.hardware_bound_required != BoolAbsent)
    + Present(l.dynamic_authentication_required != BoolAbsent)
}

function EvalMinFactors(c: NumCrit, fk: set<string>): Step {
  match c
  case NumAbsent => Step([], [], [])
  case NumBad => Step([], [Undecidable("min_factors", "min_factors is not a finite non-negative number -- the definition cannot express the factor floor it is asking for")], [])
  case NumDec(_, _) => Step([], [Undecidable("min_factors", "min_factors is not a finite non-negative number -- the definition cannot express the factor floor it is asking for")], [])
  case NumOk(v) =>
    if |fk| < v then Step([Unmet("min_factors", UInt(v), UInt(|fk|))], [], ["AAL_FACTOR_COUNT_SHORT"])
    else Step([], [], [])
}

function EvalRequiredKinds(c: ArrCrit, fk: set<string>): Step {
  match c
  case ArrAbsent => Step([], [], [])
  case ArrBad => Step([], [Undecidable("required_factor_kinds", "required_factor_kinds is not an array of strings -- the definition cannot express which factor categories it is asking for")], [])
  case ArrOk(items) =>
    if |MissingKinds(items, fk)| > 0 then Step(MissingKindUnmets(MissingKinds(items, fk)), [], ["AAL_FACTOR_COUNT_SHORT"])
    else Step([], [], [])
}

function EvalCap(key: string, flag: string, c: BoolCrit, found: bool): Step {
  match c
  case BoolAbsent => Step([], [], [])
  case BoolBad => Step([], [Undecidable(key, key + " is present but not a boolean -- the definition cannot express whether it requires the capability")], [])
  case BoolOk(v) =>
    if !v || found then Step([], [], [])
    else Step([Unmet(key, UBool(true), UBool(false))], [], [flag])
}

function ExceededStep(key: string, flag: string, c: NumCrit, found: OptInt): Step {
  if IntervalExceeded(found, c) then
    Step([Unmet(key, ReqVal(c), FoundVal(found))], [], [flag])
  else Step([], [], [])
}

function EvalInterval(key: string, flag: string, c: NumCrit, found: OptInt, reasonText: string): Step {
  match c
  case NumAbsent => Step([], [], [])
  case NumBad => Step([], [Undecidable(key, reasonText)], [])
  case NumOk(_) => ExceededStep(key, flag, c, found)
  case NumDec(_, _) => ExceededStep(key, flag, c, found)
}

function RestrictedStep(auths: seq<Auth>, banned: set<string>, required: seq<string>): Step {
  var used := RestrictedUsed(auths, banned);
  if |used| > 0 then Step([Unmet("restricted_authenticator_kinds", UStrings(required), UStrings(used))], [], ["AAL_RESTRICTED_AUTHENTICATOR_USED"])
  else Step([], [], [])
}

function EvalRestricted(c: ArrCrit, auths: seq<Auth>): Step {
  match c
  case ArrBad => Step([], [Undecidable("restricted_authenticator_kinds", "restricted_authenticator_kinds is not an array of strings -- the definition cannot express which kinds it restricts")], [])
  case ArrAbsent => RestrictedStep(auths, {}, [])
  case ArrOk(items) => RestrictedStep(auths, SetOfStrings(items), items)
}

function EvalLevel(l: Level, auths: seq<Auth>, reauth: OptInt, idle: OptInt): EvalResult {
  var fk := FactorKinds(auths);
  var s1 := EvalMinFactors(l.min_factors, fk);
  var s2 := EvalRequiredKinds(l.required_factor_kinds, fk);
  var s3 := EvalCap("phishing_resistant_required", "AAL_PHISHING_RESISTANCE_MISSING", l.phishing_resistant_required, HasPhishingResistant(auths));
  var s4 := EvalCap("verifier_impersonation_resistant_required", "AAL_VERIFIER_IMPERSONATION_UNRESISTANT", l.verifier_impersonation_resistant_required, HasVerifierImpersonationResistant(auths));
  var s5 := EvalCap("hardware_bound_required", "AAL_HARDWARE_BINDING_MISSING", l.hardware_bound_required, HasHardwareBound(auths));
  var s6 := EvalCap("dynamic_authentication_required", "AAL_DYNAMIC_AUTHENTICATION_MISSING", l.dynamic_authentication_required, HasDynamic(auths));
  var s7 := EvalInterval("max_reauth_interval_minutes", "AAL_REAUTH_INTERVAL_EXCEEDED", l.max_reauth_interval_minutes, reauth, "max_reauth_interval_minutes is not a finite non-negative number -- the definition cannot express the interval ceiling it is asking for");
  var s8 := EvalInterval("max_idle_minutes", "AAL_IDLE_TIMEOUT_EXCEEDED", l.max_idle_minutes, idle, "max_idle_minutes is not a finite non-negative number -- the definition cannot express the idle ceiling it is asking for");
  var s9 := EvalRestricted(l.restricted_authenticator_kinds, auths);
  EvalResult(
    CriteriaCount(l),
    s1.unmet + s2.unmet + s3.unmet + s4.unmet + s5.unmet + s6.unmet + s7.unmet + s8.unmet + s9.unmet,
    s1.undecidable + s2.undecidable + s3.undecidable + s4.undecidable + s5.undecidable + s6.undecidable + s7.undecidable + s8.undecidable + s9.undecidable,
    s1.flags + s2.flags + s3.flags + s4.flags + s5.flags + s6.flags + s7.flags + s8.flags + s9.flags
  )
}

function LevelPasses(r: EvalResult, nAuth: int): bool {
  r.criteria_evaluated - |r.undecidable| > 0 && |r.undecidable| == 0 && |r.unmet| == 0 && nAuth > 0
}

// Highest fully-met level at or below upto, or NoStr when none is met.
function FindAchieved(levels: seq<Level>, upto: int, auths: seq<Auth>, reauth: OptInt, idle: OptInt): OptStr
  requires -1 <= upto
  requires upto < |levels|
  ensures FindAchieved(levels, upto, auths, reauth, idle) != NoStr ==> |auths| > 0
  decreases upto
{
  if upto < 0 then NoStr
  else
    var r := EvalLevel(levels[upto], auths, reauth, idle);
    if LevelPasses(r, |auths|) then levels[upto].level_id
    else FindAchieved(levels, upto - 1, auths, reauth, idle)
}

function NoDefWarnings(pp: JVal): seq<string> {
  ["AAL_DEFINITION_INSUFFICIENT"]
    + (if |Auths(pp)| == 0 then ["AAL_AUTHENTICATOR_UNDECLARED"] else [])
    + (if Refused(pp) then ["AAL_INPUT_REFUSED"] else [])
}

function UsedWarnings(er: EvalResult, met: bool, nAuth: int): seq<string> {
  (if |er.undecidable| > 0 then ["AAL_DEFINITION_INSUFFICIENT"] else [])
    + (if nAuth == 0 then ["AAL_AUTHENTICATOR_UNDECLARED"] else [])
    + (if met then ["AAL_MET"] else if |er.unmet| > 0 then ["AAL_SHORTFALL"] else [])
    + er.flags
}

method TwinCompute(pp: JVal) returns (result: Out)
  // identity / passthrough fields
  ensures result.framework_ref_id == FrameworkId(pp)
  ensures result.framework_ref_version == FrameworkVersion(pp)
  ensures result.target_level == TargetLevel(pp)
  ensures result.levels_defined == |Levels(pp)|
  ensures result.authenticator_count == |Auths(pp)|
  ensures result.session_declared == SessionDeclared(pp)
  ensures result.note == NOTE
  ensures result.undecidable_count == |result.undecidable|
  // range
  ensures 0 <= result.criteria_evaluated <= 9
  // branch conditions
  ensures result.target_level_found ==> result.target_level != NoStr
  ensures result.target_level_found ==> result.levels_defined > 0
  ensures result.meets_target ==> result.undecidable_count == 0
  ensures result.meets_target ==> result.unmet_criteria == []
  ensures result.meets_target ==> result.authenticator_count > 0
  ensures result.meets_target ==> result.criteria_evaluated > 0
  ensures result.meets_target ==> result.achieved_level == result.target_level
  ensures result.meets_target ==> "AAL_MET" in result.warnings
  ensures result.meets_target ==> "AAL_SHORTFALL" !in result.warnings
  ensures result.achieved_level != NoStr ==> result.target_level_found
  ensures result.achieved_level != NoStr ==> result.authenticator_count > 0
  ensures result.undecidable_count > 0 ==> "AAL_DEFINITION_INSUFFICIENT" in result.warnings
  ensures result.authenticator_count > 0 || "AAL_AUTHENTICATOR_UNDECLARED" in result.warnings
  ensures !result.meets_target && |result.unmet_criteria| > 0 ==> "AAL_SHORTFALL" in result.warnings
  ensures !result.target_level_found ==> result.warnings == ["AAL_DEFINITION_INSUFFICIENT"] + (if |Auths(pp)| == 0 then ["AAL_AUTHENTICATOR_UNDECLARED"] else []) + (if Refused(pp) then ["AAL_INPUT_REFUSED"] else [])
  ensures !result.target_level_found ==> result.unmet_criteria == []
  ensures !result.target_level_found ==> result.criteria_evaluated == 0
  ensures !result.target_level_found ==> result.undecidable_count == 0
{
  var frameworkId := FrameworkId(pp);
  var frameworkVersion := FrameworkVersion(pp);
  var targetLevel := TargetLevel(pp);
  var levels := Levels(pp);
  var auths := Auths(pp);
  var sessionDeclared := SessionDeclared(pp);
  var targetIdx: int := TargetIndex(levels, targetLevel);
  var usable: bool := frameworkId != NoStr && frameworkVersion != NoStr && |levels| > 0 && targetIdx >= 0 && AllKindsKnown(auths);
  if !usable {
    result := Out(
      frameworkId, frameworkVersion, targetLevel, false, |levels|, |auths|, sessionDeclared,
      0, NoStr, false, [], 0, [], NoDefWarnings(pp), NOTE);
  } else {
    var er := EvalLevel(levels[targetIdx], auths, ReauthFound(pp), IdleFound(pp));
    var met := LevelPasses(er, |auths|);
    var achieved := if met then targetLevel else FindAchieved(levels, targetIdx - 1, auths, ReauthFound(pp), IdleFound(pp));
    result := Out(
      frameworkId, frameworkVersion, targetLevel, true, |levels|, |auths|, sessionDeclared,
      er.criteria_evaluated, achieved, met, er.unmet, |er.undecidable|, er.undecidable,
      UsedWarnings(er, met, |auths|), NOTE);
  }
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var result := TwinCompute(pp);
  assert result.framework_ref_id == FrameworkId(pp);
  assert result.framework_ref_version == FrameworkVersion(pp);
  assert result.target_level == TargetLevel(pp);
  assert result.levels_defined == |Levels(pp)|;
  assert result.authenticator_count == |Auths(pp)|;
  assert result.session_declared == SessionDeclared(pp);
  assert result.note == NOTE;
  assert result.undecidable_count == |result.undecidable|;
  assert 0 <= result.criteria_evaluated && result.criteria_evaluated <= 9;
  assert result.target_level_found ==> result.target_level != NoStr;
  assert result.target_level_found ==> result.levels_defined > 0;
  assert result.meets_target ==> result.undecidable_count == 0;
  assert result.meets_target ==> result.unmet_criteria == [];
  assert result.meets_target ==> result.authenticator_count > 0;
  assert result.meets_target ==> result.criteria_evaluated > 0;
  assert result.meets_target ==> result.achieved_level == result.target_level;
  assert result.meets_target ==> "AAL_MET" in result.warnings;
  assert result.meets_target ==> "AAL_SHORTFALL" !in result.warnings;
  assert result.achieved_level != NoStr ==> result.target_level_found;
  assert result.achieved_level != NoStr ==> result.authenticator_count > 0;
  assert result.undecidable_count > 0 ==> "AAL_DEFINITION_INSUFFICIENT" in result.warnings;
  assert result.authenticator_count > 0 || "AAL_AUTHENTICATOR_UNDECLARED" in result.warnings;
  assert !result.meets_target && |result.unmet_criteria| > 0 ==> "AAL_SHORTFALL" in result.warnings;
  assert !result.target_level_found ==> result.warnings == ["AAL_DEFINITION_INSUFFICIENT"] + (if |Auths(pp)| == 0 then ["AAL_AUTHENTICATOR_UNDECLARED"] else []) + (if Refused(pp) then ["AAL_INPUT_REFUSED"] else []);
  assert !result.target_level_found ==> result.unmet_criteria == [];
  assert !result.target_level_found ==> result.criteria_evaluated == 0;
  assert !result.target_level_found ==> result.undecidable_count == 0;
}

// ---- non-vacuous witness lemmas (concrete fixture inputs) ----

// Fixture nist_aal2_password_plus_otp_device: knowledge + possession, session within limits.
lemma WitnessAal2Met()
  ensures CriteriaCount(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent)) == 5
  ensures EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("password"), ["knowledge"], false, false, false, false, false), Auth(SomeStr("otp_device"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)).unmet == []
  ensures LevelPasses(EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("password"), ["knowledge"], false, false, false, false, false), Auth(SomeStr("otp_device"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)), 2)
  ensures UsedWarnings(EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("password"), ["knowledge"], false, false, false, false, false), Auth(SomeStr("otp_device"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)), true, 2) == ["AAL_MET"]
{
  reveal CriteriaCount();
}

// Fixture nist_aal2_sms_otp_restricted: SMS OTP is restricted at aal2 and one factor is too few.
lemma WitnessSmsRestrictedShortfall()
  ensures EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)).unmet == [Unmet("min_factors", UInt(2), UInt(1)), Unmet("restricted_authenticator_kinds", UStrings(["otp_sms"]), UStrings(["otp_sms"]))]
  ensures EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)).flags == ["AAL_FACTOR_COUNT_SHORT", "AAL_RESTRICTED_AUTHENTICATOR_USED"]
  ensures !LevelPasses(EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)), 1)
  ensures FindAchieved([Level(SomeStr("aal1"), NumOk(1), ArrAbsent, NumOk(43200), NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent)], 1, [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)) == SomeStr("aal1")
{
  reveal CriteriaCount();
  var s := SetOfStrings(["otp_sms"]);
  assert s == {"otp_sms"};
  assert RestrictedUsed([Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], s) == ["otp_sms"];
  assert EvalRestricted(ArrOk(["otp_sms"]), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)]) == Step([Unmet("restricted_authenticator_kinds", UStrings(["otp_sms"]), UStrings(["otp_sms"]))], [], ["AAL_RESTRICTED_AUTHENTICATOR_USED"]);
  assert EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)) == EvalResult(5, [Unmet("min_factors", UInt(2), UInt(1)), Unmet("restricted_authenticator_kinds", UStrings(["otp_sms"]), UStrings(["otp_sms"]))], [], ["AAL_FACTOR_COUNT_SHORT", "AAL_RESTRICTED_AUTHENTICATOR_USED"]);
  assert !LevelPasses(EvalLevel(Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)), 1);
  assert EvalLevel(Level(SomeStr("aal1"), NumOk(1), ArrAbsent, NumOk(43200), NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)) == EvalResult(2, [], [], []);
  assert LevelPasses(EvalLevel(Level(SomeStr("aal1"), NumOk(1), ArrAbsent, NumOk(43200), NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)), 1);
  assert FindAchieved([Level(SomeStr("aal1"), NumOk(1), ArrAbsent, NumOk(43200), NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), Level(SomeStr("aal2"), NumOk(2), ArrOk(["possession"]), NumOk(1440), NumOk(60), ArrOk(["otp_sms"]), BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent)], 1, [Auth(SomeStr("otp_sms"), ["possession"], false, false, false, true, false)], SomeInt(600), SomeInt(30)) == SomeStr("aal1");
}

// Fixture hostile_min_factors_fraction_undecidable: a malformed criterion is undecidable.
lemma WitnessMalformedMinFactorsUndecidable()
  ensures EvalLevel(Level(SomeStr("low"), NumBad, ArrAbsent, NumAbsent, NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("password"), ["knowledge"], false, false, false, false, false), Auth(SomeStr("otp_device"), ["possession"], false, false, false, false, false)], NoInt, NoInt).undecidable == [Undecidable("min_factors", "min_factors is not a finite non-negative number -- the definition cannot express the factor floor it is asking for")]
  ensures EvalLevel(Level(SomeStr("low"), NumBad, ArrAbsent, NumAbsent, NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("password"), ["knowledge"], false, false, false, false, false), Auth(SomeStr("otp_device"), ["possession"], false, false, false, false, false)], NoInt, NoInt).unmet == []
  ensures !LevelPasses(EvalLevel(Level(SomeStr("low"), NumBad, ArrAbsent, NumAbsent, NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent), [Auth(SomeStr("password"), ["knowledge"], false, false, false, false, false), Auth(SomeStr("otp_device"), ["possession"], false, false, false, false, false)], NoInt, NoInt), 2)
  ensures TargetIndex([Level(SomeStr("low"), NumBad, ArrAbsent, NumAbsent, NumAbsent, ArrAbsent, BoolAbsent, BoolAbsent, BoolAbsent, BoolAbsent)], SomeStr("low")) == 0
{}
