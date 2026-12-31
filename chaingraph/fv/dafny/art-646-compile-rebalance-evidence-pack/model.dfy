// art-646-compile-rebalance-evidence-pack: exact model of compute() for the rebalance diff and evidence pack.
// Identifiers arrive as tagged text; rows and weights are returned by position.
datatype MW = MN | MV(v: real)
datatype Row = Row(id: int, w: MW)
datatype Err = NoErr | ErrIndex | ErrDate | ErrConstituents
datatype Role = RCurC | RCurW | RPriorC | RPriorW
datatype Flag = StructuralErr | Compiled | FirstNoPrior | InputsSupplied | NoReceipts
datatype Delta = Delta(id: int, prior: MW, next: MW)

datatype Out = Out(
  err: Err,
  additions: seq<int>,
  removals: seq<int>,
  deltas: seq<Delta>,
  cited: seq<Role>,
  flags: seq<Flag>,
  indexDeclared: bool,
  dateDeclared: bool
)

function Valid(s: seq<Row>): seq<Row>
  decreases |s|
{
  if |s| == 0 then [] else if s[0].id == 0 then Valid(s[1..]) else [s[0]] + Valid(s[1..])
}
function HasId(s: seq<Row>, id: int): bool
  decreases |s|
{
  if |s| == 0 then false else (if s[0].id != 0 && s[0].id == id then true else HasId(s[1..], id))
}
function Ids(s: seq<Row>): seq<int>
  decreases |s|
{
  if |s| == 0 then []
  else if s[0].id == 0 then Ids(s[1..])
  else [s[0].id] + RemoveId(s[0].id, Ids(s[1..]))
}
function RemoveId(id: int, xs: seq<int>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [] else if xs[0] == id then RemoveId(id, xs[1..]) else [xs[0]] + RemoveId(id, xs[1..])
}
function AllIds(cur: seq<Row>, prior: seq<Row>): seq<int>
{
  Ids(cur) + RemoveAll(Ids(prior), Ids(cur))
}
function RemoveAll(xs: seq<int>, ys: seq<int>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [] else if xs[0] in ys then RemoveAll(xs[1..], ys) else [xs[0]] + RemoveAll(xs[1..], ys)
}
function WeightAux(s: seq<Row>, id: int, acc: MW): MW
  decreases |s|
{
  if |s| == 0 then acc else WeightAux(s[1..], id, if s[0].id == id then s[0].w else acc)
}
function WeightOf(s: seq<Row>, id: int): MW
{
  WeightAux(s, id, MN)
}
function ErrOf(idOk: bool, dateOk: bool, cur: seq<Row>): Err
{
  if !idOk then ErrIndex else if !dateOk then ErrDate else if |Valid(cur)| == 0 then ErrConstituents else NoErr
}
function Additions(cur: seq<Row>, prior: seq<Row>, err: Err): seq<int>
  decreases |cur|
{
  if err != NoErr then []
  else if |cur| == 0 then []
  else (if cur[0].id != 0 && !HasId(prior, cur[0].id) then [cur[0].id] else []) + Additions(cur[1..], prior, err)
}
function Removals(prior: seq<Row>, cur: seq<Row>, err: Err): seq<int>
  decreases |prior|
{
  if err != NoErr then []
  else if |prior| == 0 then []
  else (if prior[0].id != 0 && !HasId(cur, prior[0].id) then [prior[0].id] else []) + Removals(prior[1..], cur, err)
}
function DeltasAux(ids: seq<int>, curW: seq<Row>, priorW: seq<Row>, hasPrior: bool): seq<Delta>
  decreases |ids|
{
  if |ids| == 0 then []
  else
    var p := if hasPrior then WeightOf(priorW, ids[0]) else MN;
    var n := WeightOf(curW, ids[0]);
    (if p != n then [Delta(ids[0], p, n)] else []) + DeltasAux(ids[1..], curW, priorW, hasPrior)
}
function Deltas(cur: seq<Row>, curW: seq<Row>, prior: seq<Row>, priorW: seq<Row>, hasPrior: bool, err: Err): seq<Delta>
{
  if err != NoErr then [] else DeltasAux(AllIds(cur, prior), curW, priorW, hasPrior)
}
function Cites(rc: bool, rw: bool, hasPrior: bool, rpc: bool, rpw: bool): seq<Role>
{
  (if rc then [RCurC] else []) + (if rw then [RCurW] else []) +
  (if hasPrior && rpc then [RPriorC] else []) + (if hasPrior && rpw then [RPriorW] else [])
}
function Flags(err: Err, hasPrior: bool, cites: seq<Role>): seq<Flag>
{
  if err != NoErr then [StructuralErr]
  else [Compiled] + (if !hasPrior then [FirstNoPrior] else []) + [InputsSupplied] +
       (if |cites| == 0 then [NoReceipts] else [])
}

method Core(idOk: bool, dateOk: bool, cur: seq<Row>, curW: seq<Row>,
                   hasPrior: bool, prior: seq<Row>, priorW: seq<Row>,
                   rc: bool, rw: bool, rpc: bool, rpw: bool) returns (o: Out)
  // R1
  ensures o.err == ErrOf(idOk, dateOk, cur)
  // R2
  ensures o.additions == Additions(cur, prior, o.err)
  // R3
  ensures o.removals == Removals(prior, cur, o.err)
  // R4
  ensures o.deltas == Deltas(cur, curW, prior, priorW, hasPrior, o.err)
  // R5
  ensures o.cited == Cites(rc, rw, hasPrior, rpc, rpw)
  // R6
  ensures o.flags == Flags(o.err, hasPrior, o.cited)
  // R7
  ensures o.indexDeclared == idOk
  // R7
  ensures o.dateDeclared == dateOk
{
  var e := ErrOf(idOk, dateOk, cur);
  var cs := Cites(rc, rw, hasPrior, rpc, rpw);
  o := Out(e, Additions(cur, prior, e), Removals(prior, cur, e),
           Deltas(cur, curW, prior, priorW, hasPrior, e), cs,
           Flags(e, hasPrior, cs), idOk, dateOk);
}

method TwinPostconditionConsumer(idOk: bool, dateOk: bool, cur: seq<Row>, curW: seq<Row>,
                                 hasPrior: bool, prior: seq<Row>, priorW: seq<Row>,
                                 rc: bool, rw: bool, rpc: bool, rpw: bool)
{
  // Call and re-establish the exact output relation via the published contract.
  var o := Core(idOk, dateOk, cur, curW, hasPrior, prior, priorW, rc, rw, rpc, rpw);
  assert o.err == ErrOf(idOk, dateOk, cur);
  assert o.additions == Additions(cur, prior, o.err);
  assert o.removals == Removals(prior, cur, o.err);
  assert o.deltas == Deltas(cur, curW, prior, priorW, hasPrior, o.err);
  assert o.cited == Cites(rc, rw, hasPrior, rpc, rpw);
  assert o.flags == Flags(o.err, hasPrior, o.cited);
  assert o.indexDeclared == idOk;
  assert o.dateDeclared == dateOk;
}

method ConcreteConsumer()
{
  var cur := [Row(1, MV(50.0)), Row(3, MV(25.0))];
  var curW := [Row(1, MV(50.0)), Row(3, MV(25.0))];
  var prior := [Row(1, MV(25.0)), Row(2, MV(75.0))];
  var priorW := [Row(1, MV(25.0)), Row(2, MV(75.0))];
  var o := Core(true, true, cur, curW, true, prior, priorW, true, false, false, true);
  assert o.err == NoErr;
  assert o.additions == [3];
  assert o.removals == [2];
  assert o.cited == [RCurC, RPriorW];
  assert o.flags == [Compiled, InputsSupplied];

  var r := Core(false, true, cur, curW, true, prior, priorW, false, false, false, false);
  assert r.err == ErrIndex;
  assert r.additions == [];
  assert r.removals == [];
  assert r.deltas == [];
  assert r.flags == [StructuralErr];
}

// ---- witness lemmas -------------------------------------------------------
// R2/R3/R4: on a structural error every diff array is empty.
// R5: a prior-role citation requires a prior period.
// R6: a structural error yields exactly the single STRUCTURAL_ERROR flag.
// R8: every delta id is drawn from the union of the current and prior ids,
//     every id in additions is a live current id absent from the prior set,
//     every id in removals is a live prior id absent from the current set,
//     and additions and removals are disjoint.

lemma Lemma_AdditionsRemovalsEmptyOnStructuralError(cur: seq<Row>, prior: seq<Row>, err: Err)
  requires err != NoErr
  ensures Additions(cur, prior, err) == []
  ensures Removals(prior, cur, err) == []
{
}

lemma Lemma_DeltasEmptyOnStructuralError(cur: seq<Row>, curW: seq<Row>, prior: seq<Row>, priorW: seq<Row>, hasPrior: bool, err: Err)
  requires err != NoErr
  ensures Deltas(cur, curW, prior, priorW, hasPrior, err) == []
{
}

lemma Lemma_FlagsStructuralOnly(err: Err, hasPrior: bool, cites: seq<Role>)
  requires err != NoErr
  ensures Flags(err, hasPrior, cites) == [StructuralErr]
{
}

lemma Lemma_CitesPriorRolesGated(rc: bool, rw: bool, hasPrior: bool, rpc: bool, rpw: bool)
  ensures (RCurC in Cites(rc, rw, hasPrior, rpc, rpw)) == rc
  ensures (RCurW in Cites(rc, rw, hasPrior, rpc, rpw)) == rw
  ensures (RPriorC in Cites(rc, rw, hasPrior, rpc, rpw)) == (hasPrior && rpc)
  ensures (RPriorW in Cites(rc, rw, hasPrior, rpc, rpw)) == (hasPrior && rpw)
{
}

lemma Lemma_DeltasAuxIdsInIds(ids: seq<int>, curW: seq<Row>, priorW: seq<Row>, hasPrior: bool)
  ensures forall d :: d in DeltasAux(ids, curW, priorW, hasPrior) ==> d.id in ids
  decreases |ids|
{
  if |ids| > 0 {
    Lemma_DeltasAuxIdsInIds(ids[1..], curW, priorW, hasPrior);
  }
}

lemma Lemma_DeltasIdsInAllIds(cur: seq<Row>, curW: seq<Row>, prior: seq<Row>, priorW: seq<Row>, hasPrior: bool)
  ensures forall d :: d in Deltas(cur, curW, prior, priorW, hasPrior, NoErr) ==> d.id in AllIds(cur, prior)
{
  Lemma_DeltasAuxIdsInIds(AllIds(cur, prior), curW, priorW, hasPrior);
}

lemma Lemma_AdditionsIdsNotInPrior(cur: seq<Row>, prior: seq<Row>)
  ensures forall x :: x in Additions(cur, prior, NoErr) ==> !HasId(prior, x)
  decreases |cur|
{
  if |cur| > 0 {
    Lemma_AdditionsIdsNotInPrior(cur[1..], prior);
  }
}

lemma Lemma_RemovalsIdsInPrior(prior: seq<Row>, cur: seq<Row>)
  ensures forall x :: x in Removals(prior, cur, NoErr) ==> HasId(prior, x)
  decreases |prior|
{
  if |prior| > 0 {
    Lemma_RemovalsIdsInPrior(prior[1..], cur);
  }
}

lemma Lemma_AdditionsRemovalsDisjoint(cur: seq<Row>, prior: seq<Row>)
  ensures forall x :: x in Additions(cur, prior, NoErr) ==> !(x in Removals(prior, cur, NoErr))
{
  Lemma_AdditionsIdsNotInPrior(cur, prior);
  Lemma_RemovalsIdsInPrior(prior, cur);
  forall x | x in Additions(cur, prior, NoErr) && x in Removals(prior, cur, NoErr)
    ensures !HasId(prior, x) && HasId(prior, x)
  {
  }
}

// ---- tagged input ---------------------------------------------------------
datatype RawRow = RawRow(truthy: bool, key: seq<int>, finite: bool, weight: real)
datatype Ref = Ref(cited: bool, toolGiven: bool)
datatype Inp = Inp(indexTruthy: bool, indexNullish: bool, dateTruthy: bool, dateNullish: bool,
                   cur: seq<RawRow>, curW: seq<RawRow>, hasPrior: bool, prior: seq<RawRow>, priorW: seq<RawRow>,
                   curC: Ref, curWr: Ref, priorC: Ref, priorWr: Ref)
datatype Cite = Cite(role: Role, toolGiven: bool)
datatype Note = Note(item: string, detail: string)
datatype DeltaRow = DeltaRow(id: int, prior: int, next: int)
datatype Result = Result(
  structural_error: string,
  indexGiven: bool,
  dateGiven: bool,
  additions: seq<int>,
  removals: seq<int>,
  deltas: seq<DeltaRow>,
  cited: seq<Cite>,
  flags: seq<Flag>,
  not_proven: seq<Note>,
  fence: string,
  framework: string
)

const NOT_PROVEN: seq<Note> := [Note("Underlying receipt re-verification", "This kernel cites the supplied constituents_ref/weights_ref execution_hash + tool_id pairs; it does not re-run or independently re-derive the art-557/art-645 receipts those hashes point to."), Note("Diff-row accuracy", "The current-period and prior-period constituent/weight rows used to compute additions, removals and weight_deltas are caller-supplied and asserted. This kernel performs no index-provider or market-data lookups (zero-egress)."), Note("Rebalance-execution correctness", "This bundle attests THAT a rebalance was declared with the stated additions/removals/weight deltas on the stated date, citing the referenced receipts. It is not a determination that the rebalance was correctly executed against live market data, and not evidence the eligibility criteria was correctly applied."), Note("Regulatory benchmark-administrator compliance", "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) Art 13(1) and SEBI (Index Providers) Regulations, 2024 Reg 19(2)/19(3) references are informative context only; this kernel makes no claim of compliance with either.")]
const FENCE: string := "This bundle CITES the supplied constituents_ref/weights_ref receipts (execution_hash + tool_id); it does not re-run or independently verify the weighting arithmetic against a third-party feed, and it makes no claim of BMR/SEBI compliance -- informative citation only."
const FRAMEWORK: string := "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) Art 13(1) and SEBI (Index Providers) Regulations, 2024 Reg 19(2)/19(3) references are informative context only; this kernel makes no compliance claim under either."

// every supplied row, in the order the identifiers are numbered
function Universe(i: Inp): seq<RawRow>
{
  i.cur + i.curW + Kept(i, i.prior) + Kept(i, i.priorW)
}

function Kept(i: Inp, s: seq<RawRow>): seq<RawRow>
{
  if i.hasPrior then s else []
}

function FirstKey(u: seq<RawRow>, key: seq<int>, j: nat): int
  decreases |u| - j
{
  if j >= |u| then 0
  else if u[j].truthy && u[j].key == key then j + 1
  else FirstKey(u, key, j + 1)
}

function RowOf(u: seq<RawRow>, r: RawRow): Row
{
  Row(if r.truthy then FirstKey(u, r.key, 0) else 0, if r.finite then MV(r.weight) else MN)
}

function Numbered(u: seq<RawRow>, s: seq<RawRow>): seq<Row>
{
  seq(|s|, j requires 0 <= j < |s| => RowOf(u, s[j]))
}

// positions of the live rows whose identifier is absent from the other list
function Positions(s: seq<Row>, other: seq<Row>, j: nat): seq<int>
  decreases |s| - j
{
  if j >= |s| then []
  else (if s[j].id != 0 && !HasId(other, s[j].id) then [j] else []) + Positions(s, other, j + 1)
}

// position of the weight that applies (the last row of an identifier), -1 when none
function WeightPos(s: seq<Row>, id: int, j: nat): int
  requires j <= |s|
  decreases j
{
  if j == 0 then -1
  else if s[j - 1].id == id then (if s[j - 1].w.MV? then j - 1 else -1)
  else WeightPos(s, id, j - 1)
}

function DeltaRows(ds: seq<Delta>, curW: seq<Row>, priorW: seq<Row>): seq<DeltaRow>
{
  seq(|ds|, j requires 0 <= j < |ds| => DeltaRow(ds[j].id, WeightPos(priorW, ds[j].id, |priorW|), WeightPos(curW, ds[j].id, |curW|)))
}

function Message(e: Err): string
{
  match e
  case NoErr => ""
  case ErrIndex => "index_id is required."
  case ErrDate => "rebalance_date is required."
  case ErrConstituents => "current.constituents must be a non-empty array."
}

function CiteOf(role: Role, r: Ref, on: bool): seq<Cite>
{
  if on && r.cited then [Cite(role, r.toolGiven)] else []
}

function CiteList(i: Inp): seq<Cite>
{
  CiteOf(RCurC, i.curC, true) + CiteOf(RCurW, i.curWr, true) + CiteOf(RPriorC, i.priorC, i.hasPrior) + CiteOf(RPriorW, i.priorWr, i.hasPrior)
}

function Cur(i: Inp): seq<Row> { Numbered(Universe(i), i.cur) }
function CurW(i: Inp): seq<Row> { Numbered(Universe(i), i.curW) }
function Prior(i: Inp): seq<Row> { Numbered(Universe(i), Kept(i, i.prior)) }
function PriorW(i: Inp): seq<Row> { Numbered(Universe(i), Kept(i, i.priorW)) }
function Error(i: Inp): Err { ErrOf(i.indexTruthy, i.dateTruthy, Cur(i)) }

method TwinCompute(i: Inp) returns (o: Result)
  ensures o.structural_error == Message(Error(i))
  ensures o.indexGiven == !i.indexNullish
  ensures o.dateGiven == !i.dateNullish
  ensures o.additions == (if Error(i) == NoErr then Positions(Cur(i), Prior(i), 0) else [])
  ensures o.removals == (if Error(i) == NoErr then Positions(Prior(i), Cur(i), 0) else [])
  ensures o.deltas == DeltaRows(Deltas(Cur(i), CurW(i), Prior(i), PriorW(i), i.hasPrior, Error(i)), CurW(i), PriorW(i))
  ensures o.cited == CiteList(i)
  ensures o.flags == Flags(Error(i), i.hasPrior, Cites(i.curC.cited, i.curWr.cited, i.hasPrior, i.priorC.cited, i.priorWr.cited))
  ensures o.not_proven == NOT_PROVEN
  ensures o.fence == FENCE
  ensures o.framework == FRAMEWORK
{
  var cur, curW, prior, priorW := Cur(i), CurW(i), Prior(i), PriorW(i);
  var c := Core(i.indexTruthy, i.dateTruthy, cur, curW, i.hasPrior, prior, priorW,
                i.curC.cited, i.curWr.cited, i.priorC.cited, i.priorWr.cited);
  var adds := if c.err == NoErr then Positions(cur, prior, 0) else [];
  var rems := if c.err == NoErr then Positions(prior, cur, 0) else [];
  o := Result(Message(c.err), !i.indexNullish, !i.dateNullish, adds, rems, DeltaRows(c.deltas, curW, priorW),
              CiteList(i), c.flags, NOT_PROVEN, FENCE, FRAMEWORK);
}

method TwinComputeFull(i: Inp) returns (o: Result)
{
  o := TwinCompute(i);
}

method AssertSpec(i: Inp)
{
  var o := TwinCompute(i);
  assert o.structural_error == Message(Error(i));
  assert o.indexGiven == !i.indexNullish;
  assert o.dateGiven == !i.dateNullish;
  assert o.additions == (if Error(i) == NoErr then Positions(Cur(i), Prior(i), 0) else []);
  assert o.removals == (if Error(i) == NoErr then Positions(Prior(i), Cur(i), 0) else []);
  assert o.deltas == DeltaRows(Deltas(Cur(i), CurW(i), Prior(i), PriorW(i), i.hasPrior, Error(i)), CurW(i), PriorW(i));
  assert o.cited == CiteList(i);
  assert o.flags == Flags(Error(i), i.hasPrior, Cites(i.curC.cited, i.curWr.cited, i.hasPrior, i.priorC.cited, i.priorWr.cited));
  assert o.not_proven == NOT_PROVEN;
  assert o.fence == FENCE;
  assert o.framework == FRAMEWORK;
}
