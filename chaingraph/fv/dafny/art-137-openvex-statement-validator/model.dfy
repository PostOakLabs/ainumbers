
//
// Model of compute(pp)'s output_payload over exact values: strings are
// seq<char>, every number is an int (statement_count and the invalid-row
// indices), booleans are bool, and JSON scalars are a closed tag datatype.
// NO float types anywhere: the kernel performs no arithmetic, so nothing
// needs a real and none is modelled.
//
// Kernel contract (art-137-openvex-statement-validator.kernel.mjs, compute):
//   const { vex = {} } = pp;
//   const STATUS = ['not_affected','affected','fixed','under_investigation'];
//   const statements = Array.isArray(vex.statements) ? vex.statements : [];
//   for each statement s at index i:
//     has_vuln     = !!(s && (s.vulnerability && (typeof s.vulnerability === 'string'
//                    || s.vulnerability.name || s.vulnerability['@id'])))
//     has_products = Array.isArray(s && s.products) && s.products.length > 0
//     status_ok    = s && STATUS.includes(s.status)
//     just_ok      = !(s && s.status === 'not_affected')
//                    || (typeof s.justification === 'string' && s.justification.length > 0)
//     if !(has_vuln && has_products && status_ok && just_ok) push
//       { index: i, has_vuln, has_products, status_ok, just_ok }
//   context_ok = typeof vex['@context'] === 'string' || Array.isArray(vex['@context'])
//   vex_valid  = context_ok && statements.length > 0 && invalid_statements.length === 0
//
// Refusals (the kernel throws a TypeError): pp is null/undefined (object
// destructuring) or vex is null (property read). TwinComputeFull reports
// refused; the driver throws before emitting any payload, so no payload is
// twin-compared on a refused input.
//
// Scope: output_payload only. compliance_flags is returned beside
// output_payload by compute and is never twin-compared; buildArtifact,
// execution_hash and the chain metadata are outside compute(pp).

datatype Scalar = SNull | SFalse | SZero | SEmptyStr | STrue | SPosNum
                | SText(s: seq<char>) | SObj

datatype RawVuln = VulnMissing | VulnText(s: seq<char>)
                 | VulnObj(name: Scalar, id: Scalar) | VulnOther

datatype FalsyTag = FNull | FFalse | FZero | FEmpty

datatype StatusOkEcho = SokBool(b: bool) | SokNull | SokFalse | SokZero | SokEmptyStr

datatype RawStmt = RawStmt(
  sIsFalsy: bool,
  sTag: FalsyTag,
  vuln: RawVuln,
  productsIsArr: bool,
  productsLen: int,
  statusIsStr: bool,
  statusText: seq<char>,
  justIsStr: bool,
  justText: seq<char>
)

datatype RawIn = RawIn(
  ppIsNull: bool,
  ppIsObj: bool,
  vexIsNull: bool,
  vexIsObj: bool,
  ctxIsStr: bool,
  ctxIsArr: bool,
  stmtsIsArr: bool,
  stmts: seq<RawStmt>
)

datatype DecidedStmt = DecidedStmt(
  index: int,
  hasVuln: bool,
  hasProducts: bool,
  statusOk: StatusOkEcho,
  justOk: bool
)

datatype InvalidStmt = InvalidStmt(
  index: int,
  hasVuln: bool,
  hasProducts: bool,
  statusOk: StatusOkEcho,
  justOk: bool
)

datatype Out = MkOut(
  vexValid: bool,
  statementCount: int,
  invalidStatements: seq<InvalidStmt>,
  contextOk: bool,
  refused: bool
)

// ---- JSON scalar observations ------------------------------------------------

function Truthy(x: Scalar): bool {
  match x
  case SNull | SFalse | SZero | SEmptyStr => false
  case SText(s) => |s| > 0
  case STrue | SPosNum | SObj => true
}

// ---- statement predicates ---------------------------------------------------

function HasVuln(v: RawVuln): bool {
  match v
  case VulnMissing | VulnOther => false
  case VulnText(s) => |s| > 0
  case VulnObj(name, id) => Truthy(name) || Truthy(id)
}

function HasProducts(r: RawStmt): bool {
  !r.sIsFalsy && r.productsIsArr && r.productsLen > 0
}

function StatusValid(r: RawStmt): bool {
  r.statusIsStr && (r.statusText == "not_affected" || r.statusText == "affected"
                 || r.statusText == "fixed" || r.statusText == "under_investigation")
}

function StatusOkOf(r: RawStmt): StatusOkEcho {
  if r.sIsFalsy then
    (if r.sTag == FNull then SokNull
     else if r.sTag == FFalse then SokFalse
     else if r.sTag == FZero then SokZero
     else SokEmptyStr)
  else SokBool(StatusValid(r))
}

function JustOkOf(r: RawStmt): bool {
  if r.sIsFalsy then true
  else if r.statusIsStr && r.statusText == "not_affected" then (r.justIsStr && |r.justText| > 0)
  else true
}

function IsInvalid(r: DecidedStmt): bool {
  !(r.hasVuln && r.hasProducts && StatusOkBool(r.statusOk) && r.justOk)
}

function StatusOkBool(e: StatusOkEcho): bool {
  match e
  case SokBool(b) => b
  case _ => false
}

// ---- invalid-row accumulation (downward prefix) ------------------------------

function InvalidPrefix(rows: seq<DecidedStmt>, i: nat): seq<InvalidStmt>
  requires i <= |rows|
  decreases i
{
  if i == 0 then []
  else
    InvalidPrefix(rows, i - 1) +
    (if IsInvalid(rows[i - 1])
     then [InvalidStmt(rows[i - 1].index, rows[i - 1].hasVuln, rows[i - 1].hasProducts,
                       rows[i - 1].statusOk, rows[i - 1].justOk)]
     else [])
}

function CountInvalidPrefix(rows: seq<DecidedStmt>, i: nat): int
  requires i <= |rows|
  decreases i
{
  if i == 0 then 0
  else CountInvalidPrefix(rows, i - 1) + (if IsInvalid(rows[i - 1]) then 1 else 0)
}

function CountInvalid(rows: seq<DecidedStmt>): int {
  CountInvalidPrefix(rows, |rows|)
}

function InvalidFrom(rows: seq<DecidedStmt>): seq<InvalidStmt> {
  InvalidPrefix(rows, |rows|)
}

lemma InvalidPrefixCount(rows: seq<DecidedStmt>, i: nat)
  requires i <= |rows|
  ensures |InvalidPrefix(rows, i)| == CountInvalidPrefix(rows, i)
  decreases i
{
  if i > 0 {
    InvalidPrefixCount(rows, i - 1);
  }
}

function DecidedPrefix(stmts: seq<RawStmt>, i: nat): seq<DecidedStmt>
  requires i <= |stmts|
  decreases i
{
  if i == 0 then []
  else DecidedPrefix(stmts, i - 1) +
       [DecidedStmt(i - 1, HasVuln(stmts[i - 1].vuln), HasProducts(stmts[i - 1]),
                    StatusOkOf(stmts[i - 1]), JustOkOf(stmts[i - 1]))]
}

lemma DecidedPrefixLen(stmts: seq<RawStmt>, i: nat)
  requires i <= |stmts|
  ensures |DecidedPrefix(stmts, i)| == i
  decreases i
{
  if i > 0 {
    DecidedPrefixLen(stmts, i - 1);
  }
}

// ---- decision layer ---------------------------------------------------------

function Rows(r: RawIn): seq<DecidedStmt>
{
  var stmts := if !r.ppIsNull && !r.vexIsNull && r.ppIsObj && r.vexIsObj && r.stmtsIsArr then r.stmts else [];
  DecidedPrefix(stmts, |stmts|)
}

method TwinCompute(r: RawIn) returns (o: Out)
  ensures o.refused == (r.ppIsNull || r.vexIsNull)
  ensures o.refused == false ==> (o.contextOk == (r.ppIsObj && r.vexIsObj && (r.ctxIsStr || r.ctxIsArr)))
  ensures o.refused == false ==> (o.statementCount == (if r.ppIsObj && r.vexIsObj && r.stmtsIsArr then |r.stmts| else 0))
  ensures o.refused == false && r.ppIsObj && r.vexIsObj && r.stmtsIsArr ==> (o.invalidStatements == InvalidFrom(DecidedPrefix(r.stmts, |r.stmts|)))
  ensures o.vexValid == (o.contextOk && o.statementCount > 0 && |o.invalidStatements| == 0)
{
  if r.ppIsNull || r.vexIsNull {
    o := MkOut(false, 0, [], false, true);
  } else if !r.ppIsObj || !r.vexIsObj {
    o := MkOut(false, 0, [], false, false);
  } else {
    var stmts := if r.stmtsIsArr then r.stmts else [];
    var rows := Rows(r);
    assert rows == DecidedPrefix(stmts, |stmts|);
    DecidedPrefixLen(stmts, |stmts|);
    var inv := InvalidFrom(rows);
    var ctx := r.ctxIsStr || r.ctxIsArr;
    o := MkOut(ctx && |rows| > 0 && |inv| == 0, |rows|, inv, ctx, false);
  }
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert o.refused == (r.ppIsNull || r.vexIsNull);
  assert o.refused == false ==> (o.contextOk == (r.ppIsObj && r.vexIsObj && (r.ctxIsStr || r.ctxIsArr)));
  assert o.refused == false ==> (o.statementCount == (if r.ppIsObj && r.vexIsObj && r.stmtsIsArr then |r.stmts| else 0));
  assert o.refused == false && r.ppIsObj && r.vexIsObj && r.stmtsIsArr ==> (o.invalidStatements == InvalidFrom(DecidedPrefix(r.stmts, |r.stmts|)));
  assert o.vexValid == (o.contextOk && o.statementCount > 0 && |o.invalidStatements| == 0);
}
