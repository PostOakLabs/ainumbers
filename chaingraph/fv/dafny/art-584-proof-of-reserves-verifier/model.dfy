datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
function Abs(x: real): real { if x < 0.0 then -x else x }
predicate Nullish(j: J) { j.JU? || j.JN? }
predicate Truthy(j: J) { j.JO? || j.JA? || (j.JB? && j.b) || (j.JNum? && j.r != 0.0) || (j.JS? && |j.s| > 0) }
function Str(v: J, text: J -> string): string { if Nullish(v) then "" else text(v) }
function Num(v: J, number: J -> Opt<real>): real { if Nullish(v) then 0.0 else var n := number(v); if n.Some? then n.x else 0.0 }
predicate BadNum(v: J, number: J -> Opt<real>) { !Nullish(v) && (number(v).Nil? || Abs(number(v).x) > 100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0) }
function Path(raw: J): seq<J> { var l := Get(raw,"path"); if l.JA? then l.a else [] }
predicate BadProof(raw: J, leafKey: string, number: J -> Opt<real>) {
  Truthy(raw) && ((!Nullish(Get(raw,"path")) && !Get(raw,"path").JA?) || (exists i :: 0 <= i < |Path(raw)| && (Nullish(Path(raw)[i]) || BadNum(Get(Path(raw)[i],"sum"),number)))
    || BadNum(Get(Get(raw,"root"),"sum"),number) || BadNum(Get(raw,leafKey),number))
}
predicate BadFigure(f: J, number: J -> Opt<real>) { Truthy(f) && BadNum(Get(f,"total_reserves_usd"),number) }
predicate Unanswerable(p: J, number: J -> Opt<real>) {
  BadProof(Get(p,"reserve_proof"),"leaf_balance",number) || BadProof(Get(p,"liability_branch"),"leaf_sum",number) || BadFigure(Get(p,"published_reserve_figures"),number)
}
datatype Node = Node(hash: string, sum: real)
function Combine(l: Node, r: Node, hash: string -> string, show: real -> string, fl: real -> real): Node {
  Node(hash(l.hash + "|" + show(l.sum) + "|" + r.hash + "|" + show(r.sum)), fl(l.sum + r.sum))
}
function Walk(leaf: Node, path: seq<J>, text: J -> string, number: J -> Opt<real>, hash: string -> string, show: real -> string, fl: real -> real): Node
  decreases |path|
{
  if |path| == 0 then leaf else
    var cur := Walk(leaf, path[..|path|-1], text, number, hash, show, fl);
    var st := path[|path|-1];
    var sib := Node(Str(Get(st,"hash"),text), Num(Get(st,"sum"),number));
    if Get(st,"position") == JS("left") then Combine(sib,cur,hash,show,fl) else Combine(cur,sib,hash,show,fl)
}
function Leaf(lbl: string, sum: real, hash: string -> string, show: real -> string): Node { Node(hash(lbl + "|" + show(sum)), sum) }
function ReserveLeaf(raw: J, text: J -> string, number: J -> Opt<real>, hash: string -> string, show: real -> string): Node {
  Leaf(Str(Get(raw,"leaf_user_id_hash"),text), Num(Get(raw,"leaf_balance"),number), hash, show)
}
function LiabilityLeaf(raw: J, text: J -> string, number: J -> Opt<real>, hash: string -> string, show: real -> string): Node {
  Leaf(if Nullish(Get(raw,"leaf_label")) then "liability-branch-leaf" else text(Get(raw,"leaf_label")), Num(Get(raw,"leaf_sum"),number), hash, show)
}
function Root(raw: J, text: J -> string, number: J -> Opt<real>): Node { Node(Str(Get(Get(raw,"root"),"hash"),text), Num(Get(Get(raw,"root"),"sum"),number)) }
function Computed(raw: J, leaf: Node, text: J -> string, number: J -> Opt<real>, hash: string -> string, show: real -> string, fl: real -> real): Opt<Node> {
  if Truthy(raw) && |Path(raw)| <= 40 then Some(Walk(leaf,Path(raw),text,number,hash,show,fl)) else Nil
}
function PathVerdict(computed: Opt<Node>, root: Node): string {
  if computed.Nil? then "INDETERMINATE" else if computed.x.hash == root.hash && root.hash != "" && computed.x.sum == root.sum then "CONSISTENT" else "INCONSISTENT"
}
function Fix4(x: real, fl: real -> real): real {
  if Abs(x) >= 1000000000000000000000.0 then x else
  var v := fl((Abs(x) * 10000.0 + 0.5).Floor as real / 10000.0);
  if x < 0.0 then -v else v
}
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
datatype Cross = Cross(published_total_reserves_usd: real, recomputed_reserve_sum: real, delta_pct: Opt<real>, within_tolerance: bool, as_of: J, source: J)
function Delta(published: real, reserve: real, fl: real -> real): Opt<real> {
  if reserve > 0.0 then Some(Fix4(fl(fl(Div(Abs(fl(published - reserve)), reserve)) * 100.0), fl)) else if published == 0.0 then Some(0.0) else Nil
}
function OrNull(v: J): J { if v.JU? then JN else v }
function CrossCheck(f: J, reserve: Opt<Node>, liability: Opt<Node>, number: J -> Opt<real>, fl: real -> real): Opt<Cross> {
  if reserve.Some? && liability.Some? && Truthy(f) && !Nullish(Get(f,"total_reserves_usd")) then
    var pub := Num(Get(f,"total_reserves_usd"),number);
    var d := Delta(pub, reserve.x.sum, fl);
    Some(Cross(pub, reserve.x.sum, d, d.Some? && d.x <= fl(0.01), OrNull(Get(f,"as_of")), OrNull(Get(f,"source"))))
  else Nil
}
predicate Filled(v: J, trim: string -> string) { !Nullish(v) && !(v.JS? && |trim(v.s)| == 0) }
function Missing(p: J, trim: string -> string): seq<J> {
  (if !Filled(Get(p,"reserve_proof"),trim) then [JS("reserve_proof")] else []) +
  (if !Filled(Get(p,"liability_branch"),trim) then [JS("liability_branch")] else []) +
  (if !Filled(Get(p,"published_reserve_figures"),trim) || !Filled(Get(Get(p,"published_reserve_figures"),"total_reserves_usd"),trim) then [JS("published_reserve_figures")] else [])
}
predicate WrongType(v: J) { !Nullish(v) && !v.JO? }
function Worst(a: string, b: string, c: string): string {
  if a == "INCONSISTENT" || b == "INCONSISTENT" || c == "INCONSISTENT" then "INCONSISTENT"
  else if a == "INDETERMINATE" || b == "INDETERMINATE" || c == "INDETERMINATE" then "INDETERMINATE" else "CONSISTENT"
}
datatype Finding = Finding(check: string, verdict: string)
datatype Out = Out(overall_determination: string, findings: seq<Finding>, computed_reserve_root: Opt<Node>, declared_reserve_root: Opt<Node>,
  computed_liability_root: Opt<Node>, declared_liability_root: Opt<Node>, coverage_ratio_pct: Opt<real>, reserve_figure_cross_check: Opt<Cross>, missing_required_fields: J)
datatype Result = Outside | Done(d: Out)
// The worst of the three checks before the required-input gate, read back from the output's own fields.
function RawOverall(d: Out): string {
  Worst(PathVerdict(d.computed_reserve_root, if d.declared_reserve_root.Some? then d.declared_reserve_root.x else Node("",0.0)),
    PathVerdict(d.computed_liability_root, if d.declared_liability_root.Some? then d.declared_liability_root.x else Node("",0.0)),
    CoverageVerdict(d.computed_reserve_root, d.computed_liability_root, d.reserve_figure_cross_check))
}
function CoverageVerdict(r: Opt<Node>, l: Opt<Node>, c: Opt<Cross>): string {
  if r.Nil? || l.Nil? || l.x.sum <= 0.0 then "INDETERMINATE" else if c.Some? && !c.x.within_tolerance then "INCONSISTENT" else "CONSISTENT"
}
function Gate(v: string, closed: bool): string { if closed && (v == "CONSISTENT" || v == "INCONSISTENT") then "INDETERMINATE" else v }
lemma WalkRule(text: J -> string, number: J -> Opt<real>, hash: string -> string, show: real -> string, fl: real -> real)
  ensures forall leaf: Node, path: seq<J> {:trigger Walk(leaf,path,text,number,hash,show,fl)} :: |path| > 0 ==> var cur := Walk(leaf,path[..|path|-1],text,number,hash,show,fl); var st := path[|path|-1]; var sh := Str(Get(st,"hash"),text); var ss := Num(Get(st,"sum"),number); var out := Walk(leaf,path,text,number,hash,show,fl); out.sum == (if Get(st,"position") == JS("left") then fl(ss + cur.sum) else fl(cur.sum + ss)) && out.hash == (if Get(st,"position") == JS("left") then hash(sh + "|" + show(ss) + "|" + cur.hash + "|" + show(cur.sum)) else hash(cur.hash + "|" + show(cur.sum) + "|" + sh + "|" + show(ss)))
{
}
lemma FixRule(fl: real -> real)
  ensures forall v: real {:trigger Fix4(v,fl)} :: Abs(v) < 1000000000000000000000.0 ==> Fix4(v,fl) == (if v < 0.0 then -fl(((-v) * 10000.0 + 0.5).Floor as real / 10000.0) else fl((v * 10000.0 + 0.5).Floor as real / 10000.0))
{
}
method TwinCompute(p: J, text: J -> string, number: J -> Opt<real>, trim: string -> string, hash: string -> string, show: real -> string, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> Unanswerable(p,number)
  ensures o.Done? ==> (o.d.computed_reserve_root == Computed(Get(p,"reserve_proof"),ReserveLeaf(Get(p,"reserve_proof"),text,number,hash,show),text,number,hash,show,fl) && o.d.computed_liability_root == Computed(Get(p,"liability_branch"),LiabilityLeaf(Get(p,"liability_branch"),text,number,hash,show),text,number,hash,show,fl))
  ensures o.Done? ==> (o.d.declared_reserve_root == (if Truthy(Get(p,"reserve_proof")) then Some(Root(Get(p,"reserve_proof"),text,number)) else Nil))
  ensures o.Done? ==> (o.d.declared_liability_root == (if Truthy(Get(p,"liability_branch")) then Some(Root(Get(p,"liability_branch"),text,number)) else Nil))
  ensures o.Done? ==> ((!Truthy(Get(p,"reserve_proof")) || |Path(Get(p,"reserve_proof"))| > 40 <==> o.d.computed_reserve_root.Nil?) && (!Truthy(Get(p,"liability_branch")) || |Path(Get(p,"liability_branch"))| > 40 <==> o.d.computed_liability_root.Nil?))
  ensures o.Done? ==> (|o.d.findings| == 3 && o.d.findings[0].check == "reserve_inclusion" && o.d.findings[1].check == "liability_aggregation" && o.d.findings[2].check == "coverage_ratio")
  ensures o.Done? ==> (o.d.missing_required_fields == (if (WrongType(Get(p,"reserve_proof")) || WrongType(Get(p,"liability_branch")) || WrongType(Get(p,"published_reserve_figures")) || (|Missing(p,trim)| > 0 && RawOverall(o.d) != "INCONSISTENT")) then JA(Missing(p,trim)) else JU))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[0].verdict == "CONSISTENT" <==> (o.d.computed_reserve_root.Some? && o.d.declared_reserve_root.Some? && o.d.computed_reserve_root.x.hash == o.d.declared_reserve_root.x.hash && o.d.declared_reserve_root.x.hash != "" && o.d.computed_reserve_root.x.sum == o.d.declared_reserve_root.x.sum)))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[0].verdict == "INDETERMINATE" <==> o.d.computed_reserve_root.Nil?))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[0].verdict == "INCONSISTENT" <==> o.d.computed_reserve_root.Some? && !(o.d.computed_reserve_root.Some? && o.d.declared_reserve_root.Some? && o.d.computed_reserve_root.x.hash == o.d.declared_reserve_root.x.hash && o.d.declared_reserve_root.x.hash != "" && o.d.computed_reserve_root.x.sum == o.d.declared_reserve_root.x.sum)))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[1].verdict == "CONSISTENT" <==> (o.d.computed_liability_root.Some? && o.d.declared_liability_root.Some? && o.d.computed_liability_root.x.hash == o.d.declared_liability_root.x.hash && o.d.declared_liability_root.x.hash != "" && o.d.computed_liability_root.x.sum == o.d.declared_liability_root.x.sum)))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[1].verdict == "INDETERMINATE" <==> o.d.computed_liability_root.Nil?))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[1].verdict == "INCONSISTENT" <==> o.d.computed_liability_root.Some? && !(o.d.computed_liability_root.Some? && o.d.declared_liability_root.Some? && o.d.computed_liability_root.x.hash == o.d.declared_liability_root.x.hash && o.d.declared_liability_root.x.hash != "" && o.d.computed_liability_root.x.sum == o.d.declared_liability_root.x.sum)))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[2].verdict == "CONSISTENT" <==> ((o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && o.d.computed_liability_root.x.sum > 0.0 && (o.d.reserve_figure_cross_check.Some? ==> o.d.reserve_figure_cross_check.x.within_tolerance))))
  ensures o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[2].verdict == "INDETERMINATE" <==> !((o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && o.d.computed_liability_root.x.sum > 0.0)))
  ensures o.Done? ==> (o.d.coverage_ratio_pct == (if (o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && o.d.computed_liability_root.x.sum > 0.0 then Some(Fix4(fl(fl(Div(o.d.computed_reserve_root.x.sum, o.d.computed_liability_root.x.sum)) * 100.0),fl)) else Nil))
  ensures o.Done? ==> (o.d.reserve_figure_cross_check.Some? <==> (o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && Truthy(Get(p,"published_reserve_figures")) && !Nullish(Get(Get(p,"published_reserve_figures"),"total_reserves_usd")))
  ensures o.Done? ==> (o.d.reserve_figure_cross_check.Some? && o.d.computed_reserve_root.Some? ==> o.d.reserve_figure_cross_check.x.published_total_reserves_usd == Num(Get(Get(p,"published_reserve_figures"),"total_reserves_usd"),number) && o.d.reserve_figure_cross_check.x.recomputed_reserve_sum == o.d.computed_reserve_root.x.sum && o.d.reserve_figure_cross_check.x.as_of == OrNull(Get(Get(p,"published_reserve_figures"),"as_of")) && o.d.reserve_figure_cross_check.x.source == OrNull(Get(Get(p,"published_reserve_figures"),"source")))
  ensures o.Done? ==> (o.d.reserve_figure_cross_check.Some? && o.d.reserve_figure_cross_check.x.recomputed_reserve_sum > 0.0 ==> o.d.reserve_figure_cross_check.x.delta_pct == Some(Fix4(fl(fl(Div(Abs(fl(o.d.reserve_figure_cross_check.x.published_total_reserves_usd - o.d.reserve_figure_cross_check.x.recomputed_reserve_sum)), o.d.reserve_figure_cross_check.x.recomputed_reserve_sum)) * 100.0),fl)))
  ensures o.Done? ==> (o.d.reserve_figure_cross_check.Some? && o.d.reserve_figure_cross_check.x.recomputed_reserve_sum <= 0.0 ==> o.d.reserve_figure_cross_check.x.delta_pct == (if o.d.reserve_figure_cross_check.x.published_total_reserves_usd == 0.0 then Some(0.0) else Nil))
  ensures o.Done? ==> (o.d.reserve_figure_cross_check.Some? ==> (o.d.reserve_figure_cross_check.x.within_tolerance <==> o.d.reserve_figure_cross_check.x.delta_pct.Some? && o.d.reserve_figure_cross_check.x.delta_pct.x <= fl(0.01)))
  ensures o.Done? ==> (|o.d.findings| == 3 ==> (o.d.overall_determination == "INCONSISTENT" <==> exists i :: 0 <= i < 3 && o.d.findings[i].verdict == "INCONSISTENT"))
  ensures o.Done? ==> (|o.d.findings| == 3 ==> (o.d.overall_determination == "CONSISTENT" <==> forall i :: 0 <= i < 3 ==> o.d.findings[i].verdict == "CONSISTENT"))
  ensures o.Done? ==> (o.d.missing_required_fields.JA? ==> o.d.overall_determination == "INDETERMINATE" && forall i :: 0 <= i < |o.d.findings| ==> o.d.findings[i].verdict == "INDETERMINATE")
  ensures forall leaf: Node, path: seq<J> {:trigger Walk(leaf,path,text,number,hash,show,fl)} :: |path| > 0 ==> var cur := Walk(leaf,path[..|path|-1],text,number,hash,show,fl); var st := path[|path|-1]; var sh := Str(Get(st,"hash"),text); var ss := Num(Get(st,"sum"),number); var out := Walk(leaf,path,text,number,hash,show,fl); out.sum == (if Get(st,"position") == JS("left") then fl(ss + cur.sum) else fl(cur.sum + ss)) && out.hash == (if Get(st,"position") == JS("left") then hash(sh + "|" + show(ss) + "|" + cur.hash + "|" + show(cur.sum)) else hash(cur.hash + "|" + show(cur.sum) + "|" + sh + "|" + show(ss)))
  ensures o.Done? ==> (o.d.declared_reserve_root.Nil? <==> Get(p,"reserve_proof").JU? || Get(p,"reserve_proof").JN? || Get(p,"reserve_proof") == JB(false) || Get(p,"reserve_proof") == JNum(0.0) || Get(p,"reserve_proof") == JS(""))
  ensures o.Done? ==> (o.d.declared_reserve_root.Some? ==> o.d.declared_reserve_root.x.hash == (if Get(Get(Get(p,"reserve_proof"),"root"),"hash").JU? || Get(Get(Get(p,"reserve_proof"),"root"),"hash").JN? then "" else text(Get(Get(Get(p,"reserve_proof"),"root"),"hash"))) && o.d.declared_reserve_root.x.sum == (if Get(Get(Get(p,"reserve_proof"),"root"),"sum").JU? || Get(Get(Get(p,"reserve_proof"),"root"),"sum").JN? || number(Get(Get(Get(p,"reserve_proof"),"root"),"sum")).Nil? then 0.0 else number(Get(Get(Get(p,"reserve_proof"),"root"),"sum")).x))
  ensures o.Done? ==> (o.d.computed_reserve_root.Some? && |Path(Get(p,"reserve_proof"))| == 0 ==> o.d.computed_reserve_root.x.sum == (if Get(Get(p,"reserve_proof"),"leaf_balance").JU? || Get(Get(p,"reserve_proof"),"leaf_balance").JN? || number(Get(Get(p,"reserve_proof"),"leaf_balance")).Nil? then 0.0 else number(Get(Get(p,"reserve_proof"),"leaf_balance")).x) && o.d.computed_reserve_root.x.hash == hash((if Get(Get(p,"reserve_proof"),"leaf_user_id_hash").JU? || Get(Get(p,"reserve_proof"),"leaf_user_id_hash").JN? then "" else text(Get(Get(p,"reserve_proof"),"leaf_user_id_hash"))) + "|" + show((if Get(Get(p,"reserve_proof"),"leaf_balance").JU? || Get(Get(p,"reserve_proof"),"leaf_balance").JN? || number(Get(Get(p,"reserve_proof"),"leaf_balance")).Nil? then 0.0 else number(Get(Get(p,"reserve_proof"),"leaf_balance")).x))))
  ensures o.Done? ==> (o.d.declared_liability_root.Nil? <==> Get(p,"liability_branch").JU? || Get(p,"liability_branch").JN? || Get(p,"liability_branch") == JB(false) || Get(p,"liability_branch") == JNum(0.0) || Get(p,"liability_branch") == JS(""))
  ensures o.Done? ==> (o.d.declared_liability_root.Some? ==> o.d.declared_liability_root.x.hash == (if Get(Get(Get(p,"liability_branch"),"root"),"hash").JU? || Get(Get(Get(p,"liability_branch"),"root"),"hash").JN? then "" else text(Get(Get(Get(p,"liability_branch"),"root"),"hash"))) && o.d.declared_liability_root.x.sum == (if Get(Get(Get(p,"liability_branch"),"root"),"sum").JU? || Get(Get(Get(p,"liability_branch"),"root"),"sum").JN? || number(Get(Get(Get(p,"liability_branch"),"root"),"sum")).Nil? then 0.0 else number(Get(Get(Get(p,"liability_branch"),"root"),"sum")).x))
  ensures o.Done? ==> (o.d.computed_liability_root.Some? && |Path(Get(p,"liability_branch"))| == 0 ==> o.d.computed_liability_root.x.sum == (if Get(Get(p,"liability_branch"),"leaf_sum").JU? || Get(Get(p,"liability_branch"),"leaf_sum").JN? || number(Get(Get(p,"liability_branch"),"leaf_sum")).Nil? then 0.0 else number(Get(Get(p,"liability_branch"),"leaf_sum")).x) && o.d.computed_liability_root.x.hash == hash((if Get(Get(p,"liability_branch"),"leaf_label").JU? || Get(Get(p,"liability_branch"),"leaf_label").JN? then "liability-branch-leaf" else text(Get(Get(p,"liability_branch"),"leaf_label"))) + "|" + show((if Get(Get(p,"liability_branch"),"leaf_sum").JU? || Get(Get(p,"liability_branch"),"leaf_sum").JN? || number(Get(Get(p,"liability_branch"),"leaf_sum")).Nil? then 0.0 else number(Get(Get(p,"liability_branch"),"leaf_sum")).x))))
  ensures o.Done? ==> (!(Get(p,"reserve_proof").JU? || Get(p,"reserve_proof").JN? || Get(p,"reserve_proof").JO?) ==> o.d.missing_required_fields.JA?)
  ensures o.Done? ==> (!(Get(p,"liability_branch").JU? || Get(p,"liability_branch").JN? || Get(p,"liability_branch").JO?) ==> o.d.missing_required_fields.JA?)
  ensures o.Done? ==> (!(Get(p,"published_reserve_figures").JU? || Get(p,"published_reserve_figures").JN? || Get(p,"published_reserve_figures").JO?) ==> o.d.missing_required_fields.JA?)
  ensures o.Done? ==> (o.d.missing_required_fields.JA? ==> (JS("reserve_proof") in o.d.missing_required_fields.a <==> Get(p,"reserve_proof").JU? || Get(p,"reserve_proof").JN? || (Get(p,"reserve_proof").JS? && |trim(Get(p,"reserve_proof").s)| == 0)))
  ensures o.Done? ==> (o.d.missing_required_fields.JA? ==> (JS("liability_branch") in o.d.missing_required_fields.a <==> Get(p,"liability_branch").JU? || Get(p,"liability_branch").JN? || (Get(p,"liability_branch").JS? && |trim(Get(p,"liability_branch").s)| == 0)))
  ensures o.Done? ==> (o.d.missing_required_fields.JA? ==> (JS("published_reserve_figures") in o.d.missing_required_fields.a <==> Get(p,"published_reserve_figures").JU? || Get(p,"published_reserve_figures").JN? || (Get(p,"published_reserve_figures").JS? && |trim(Get(p,"published_reserve_figures").s)| == 0) || Get(Get(p,"published_reserve_figures"),"total_reserves_usd").JU? || Get(Get(p,"published_reserve_figures"),"total_reserves_usd").JN? || (Get(Get(p,"published_reserve_figures"),"total_reserves_usd").JS? && |trim(Get(Get(p,"published_reserve_figures"),"total_reserves_usd").s)| == 0)))
  ensures forall v: real {:trigger Fix4(v,fl)} :: Abs(v) < 1000000000000000000000.0 ==> Fix4(v,fl) == (if v < 0.0 then -fl(((-v) * 10000.0 + 0.5).Floor as real / 10000.0) else fl((v * 10000.0 + 0.5).Floor as real / 10000.0))
{
  hide *;
  WalkRule(text,number,hash,show,fl);
  FixRule(fl);
  if Unanswerable(p,number) { return Outside; }
  var rp := Get(p,"reserve_proof");
  var lb := Get(p,"liability_branch");
  var fig := Get(p,"published_reserve_figures");
  var cr := Computed(rp,ReserveLeaf(rp,text,number,hash,show),text,number,hash,show,fl);
  var cl := Computed(lb,LiabilityLeaf(lb,text,number,hash,show),text,number,hash,show,fl);
  var dr := if Truthy(rp) then Some(Root(rp,text,number)) else Nil;
  var dl := if Truthy(lb) then Some(Root(lb,text,number)) else Nil;
  assert cr.Some? <==> Truthy(rp) && |Path(rp)| <= 40 by { reveal Computed; }
  assert cl.Some? <==> Truthy(lb) && |Path(lb)| <= 40 by { reveal Computed; }
  var vr := PathVerdict(cr, if dr.Some? then dr.x else Node("",0.0));
  var vl := PathVerdict(cl, if dl.Some? then dl.x else Node("",0.0));
  var cross := CrossCheck(fig,cr,cl,number,fl);
  var vc := CoverageVerdict(cr,cl,cross);
  var ratio: Opt<real> := Nil;
  reveal CoverageVerdict;
  if cr.Some? && cl.Some? && cl.x.sum > 0.0 {
    ratio := Some(Fix4(fl(fl(Div(cr.x.sum,cl.x.sum)) * 100.0),fl));
  }
  var missing := Missing(p,trim);
  var raw := Worst(vr,vl,vc);
  reveal Truthy; reveal Root; reveal Str; reveal Num; reveal Nullish; reveal Missing; reveal Filled; reveal WrongType;
  assert cr.Some? && |Path(rp)| == 0 ==> cr.x == ReserveLeaf(rp,text,number,hash,show) by { reveal Computed; reveal Walk; }
  assert cl.Some? && |Path(lb)| == 0 ==> cl.x == LiabilityLeaf(lb,text,number,hash,show) by { reveal Computed; reveal Walk; }
  reveal ReserveLeaf; reveal LiabilityLeaf; reveal Leaf;
  var closed := WrongType(rp) || WrongType(lb) || WrongType(fig) || (|missing| > 0 && raw != "INCONSISTENT");
  var findings := [Finding("reserve_inclusion",Gate(vr,closed)), Finding("liability_aggregation",Gate(vl,closed)), Finding("coverage_ratio",Gate(vc,closed))];
  var overall := if closed then "INDETERMINATE" else raw;
  var out := Out(overall, findings, cr, dr, cl, dl, ratio, cross, if closed then JA(missing) else JU);
  assert raw == RawOverall(out) by { reveal RawOverall; }
  reveal PathVerdict; reveal Worst; reveal Gate; reveal CrossCheck; reveal Delta;
  o := Done(out);
}
lemma ExampleWalk()
  ensures Walk(Node("a",1.0), [JO([],map["hash" := JS("b"), "sum" := JNum(2.0), "position" := JS("left")])], j => "b", j => Some(2.0), s => s, r => "n", x => x) == Node("b|n|a|n", 3.0)
{
  var path := [JO([],map["hash" := JS("b"), "sum" := JNum(2.0), "position" := JS("left")])];
  assert path[..0] == [];
}
lemma ExampleMissing()
  ensures |Missing(JO([],map[]), s => s)| == 3 && !Filled(JS(""), s => s) && Filled(JNum(0.0), s => s)
  ensures Delta(0.0, 0.0, x => x) == Some(0.0) && Delta(1.0, 0.0, x => x) == Nil
  ensures Fix4(0.00005, x => x) == 0.0001
{
}

method AssertSpec(p: J, text: J -> string, number: J -> Opt<real>, trim: string -> string, hash: string -> string, show: real -> string, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, text, number, trim, hash, show, fl);
  assert o.Outside? <==> Unanswerable(p,number);
  assert o.Done? ==> (o.d.computed_reserve_root == Computed(Get(p,"reserve_proof"),ReserveLeaf(Get(p,"reserve_proof"),text,number,hash,show),text,number,hash,show,fl) && o.d.computed_liability_root == Computed(Get(p,"liability_branch"),LiabilityLeaf(Get(p,"liability_branch"),text,number,hash,show),text,number,hash,show,fl));
  assert o.Done? ==> (o.d.declared_reserve_root == (if Truthy(Get(p,"reserve_proof")) then Some(Root(Get(p,"reserve_proof"),text,number)) else Nil));
  assert o.Done? ==> (o.d.declared_liability_root == (if Truthy(Get(p,"liability_branch")) then Some(Root(Get(p,"liability_branch"),text,number)) else Nil));
  assert o.Done? ==> ((!Truthy(Get(p,"reserve_proof")) || |Path(Get(p,"reserve_proof"))| > 40 <==> o.d.computed_reserve_root.Nil?) && (!Truthy(Get(p,"liability_branch")) || |Path(Get(p,"liability_branch"))| > 40 <==> o.d.computed_liability_root.Nil?));
  assert o.Done? ==> (|o.d.findings| == 3 && o.d.findings[0].check == "reserve_inclusion" && o.d.findings[1].check == "liability_aggregation" && o.d.findings[2].check == "coverage_ratio");
  assert o.Done? ==> (o.d.missing_required_fields == (if (WrongType(Get(p,"reserve_proof")) || WrongType(Get(p,"liability_branch")) || WrongType(Get(p,"published_reserve_figures")) || (|Missing(p,trim)| > 0 && RawOverall(o.d) != "INCONSISTENT")) then JA(Missing(p,trim)) else JU));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[0].verdict == "CONSISTENT" <==> (o.d.computed_reserve_root.Some? && o.d.declared_reserve_root.Some? && o.d.computed_reserve_root.x.hash == o.d.declared_reserve_root.x.hash && o.d.declared_reserve_root.x.hash != "" && o.d.computed_reserve_root.x.sum == o.d.declared_reserve_root.x.sum)));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[0].verdict == "INDETERMINATE" <==> o.d.computed_reserve_root.Nil?));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[0].verdict == "INCONSISTENT" <==> o.d.computed_reserve_root.Some? && !(o.d.computed_reserve_root.Some? && o.d.declared_reserve_root.Some? && o.d.computed_reserve_root.x.hash == o.d.declared_reserve_root.x.hash && o.d.declared_reserve_root.x.hash != "" && o.d.computed_reserve_root.x.sum == o.d.declared_reserve_root.x.sum)));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[1].verdict == "CONSISTENT" <==> (o.d.computed_liability_root.Some? && o.d.declared_liability_root.Some? && o.d.computed_liability_root.x.hash == o.d.declared_liability_root.x.hash && o.d.declared_liability_root.x.hash != "" && o.d.computed_liability_root.x.sum == o.d.declared_liability_root.x.sum)));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[1].verdict == "INDETERMINATE" <==> o.d.computed_liability_root.Nil?));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[1].verdict == "INCONSISTENT" <==> o.d.computed_liability_root.Some? && !(o.d.computed_liability_root.Some? && o.d.declared_liability_root.Some? && o.d.computed_liability_root.x.hash == o.d.declared_liability_root.x.hash && o.d.declared_liability_root.x.hash != "" && o.d.computed_liability_root.x.sum == o.d.declared_liability_root.x.sum)));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[2].verdict == "CONSISTENT" <==> ((o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && o.d.computed_liability_root.x.sum > 0.0 && (o.d.reserve_figure_cross_check.Some? ==> o.d.reserve_figure_cross_check.x.within_tolerance))));
  assert o.Done? ==> (|o.d.findings| == 3 && !o.d.missing_required_fields.JA? ==> (o.d.findings[2].verdict == "INDETERMINATE" <==> !((o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && o.d.computed_liability_root.x.sum > 0.0)));
  assert o.Done? ==> (o.d.coverage_ratio_pct == (if (o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && o.d.computed_liability_root.x.sum > 0.0 then Some(Fix4(fl(fl(Div(o.d.computed_reserve_root.x.sum, o.d.computed_liability_root.x.sum)) * 100.0),fl)) else Nil));
  assert o.Done? ==> (o.d.reserve_figure_cross_check.Some? <==> (o.d.computed_reserve_root.Some? && o.d.computed_liability_root.Some?) && Truthy(Get(p,"published_reserve_figures")) && !Nullish(Get(Get(p,"published_reserve_figures"),"total_reserves_usd")));
  assert o.Done? ==> (o.d.reserve_figure_cross_check.Some? && o.d.computed_reserve_root.Some? ==> o.d.reserve_figure_cross_check.x.published_total_reserves_usd == Num(Get(Get(p,"published_reserve_figures"),"total_reserves_usd"),number) && o.d.reserve_figure_cross_check.x.recomputed_reserve_sum == o.d.computed_reserve_root.x.sum && o.d.reserve_figure_cross_check.x.as_of == OrNull(Get(Get(p,"published_reserve_figures"),"as_of")) && o.d.reserve_figure_cross_check.x.source == OrNull(Get(Get(p,"published_reserve_figures"),"source")));
  assert o.Done? ==> (o.d.reserve_figure_cross_check.Some? && o.d.reserve_figure_cross_check.x.recomputed_reserve_sum > 0.0 ==> o.d.reserve_figure_cross_check.x.delta_pct == Some(Fix4(fl(fl(Div(Abs(fl(o.d.reserve_figure_cross_check.x.published_total_reserves_usd - o.d.reserve_figure_cross_check.x.recomputed_reserve_sum)), o.d.reserve_figure_cross_check.x.recomputed_reserve_sum)) * 100.0),fl)));
  assert o.Done? ==> (o.d.reserve_figure_cross_check.Some? && o.d.reserve_figure_cross_check.x.recomputed_reserve_sum <= 0.0 ==> o.d.reserve_figure_cross_check.x.delta_pct == (if o.d.reserve_figure_cross_check.x.published_total_reserves_usd == 0.0 then Some(0.0) else Nil));
  assert o.Done? ==> (o.d.reserve_figure_cross_check.Some? ==> (o.d.reserve_figure_cross_check.x.within_tolerance <==> o.d.reserve_figure_cross_check.x.delta_pct.Some? && o.d.reserve_figure_cross_check.x.delta_pct.x <= fl(0.01)));
  assert o.Done? ==> (|o.d.findings| == 3 ==> (o.d.overall_determination == "INCONSISTENT" <==> exists i :: 0 <= i < 3 && o.d.findings[i].verdict == "INCONSISTENT"));
  assert o.Done? ==> (|o.d.findings| == 3 ==> (o.d.overall_determination == "CONSISTENT" <==> forall i :: 0 <= i < 3 ==> o.d.findings[i].verdict == "CONSISTENT"));
  assert o.Done? ==> (o.d.missing_required_fields.JA? ==> o.d.overall_determination == "INDETERMINATE" && forall i :: 0 <= i < |o.d.findings| ==> o.d.findings[i].verdict == "INDETERMINATE");
  assert forall leaf: Node, path: seq<J> {:trigger Walk(leaf,path,text,number,hash,show,fl)} :: |path| > 0 ==> var cur := Walk(leaf,path[..|path|-1],text,number,hash,show,fl); var st := path[|path|-1]; var sh := Str(Get(st,"hash"),text); var ss := Num(Get(st,"sum"),number); var out := Walk(leaf,path,text,number,hash,show,fl); out.sum == (if Get(st,"position") == JS("left") then fl(ss + cur.sum) else fl(cur.sum + ss)) && out.hash == (if Get(st,"position") == JS("left") then hash(sh + "|" + show(ss) + "|" + cur.hash + "|" + show(cur.sum)) else hash(cur.hash + "|" + show(cur.sum) + "|" + sh + "|" + show(ss)));
  assert o.Done? ==> (o.d.declared_reserve_root.Nil? <==> Get(p,"reserve_proof").JU? || Get(p,"reserve_proof").JN? || Get(p,"reserve_proof") == JB(false) || Get(p,"reserve_proof") == JNum(0.0) || Get(p,"reserve_proof") == JS(""));
  assert o.Done? ==> (o.d.declared_reserve_root.Some? ==> o.d.declared_reserve_root.x.hash == (if Get(Get(Get(p,"reserve_proof"),"root"),"hash").JU? || Get(Get(Get(p,"reserve_proof"),"root"),"hash").JN? then "" else text(Get(Get(Get(p,"reserve_proof"),"root"),"hash"))) && o.d.declared_reserve_root.x.sum == (if Get(Get(Get(p,"reserve_proof"),"root"),"sum").JU? || Get(Get(Get(p,"reserve_proof"),"root"),"sum").JN? || number(Get(Get(Get(p,"reserve_proof"),"root"),"sum")).Nil? then 0.0 else number(Get(Get(Get(p,"reserve_proof"),"root"),"sum")).x));
  assert o.Done? ==> (o.d.computed_reserve_root.Some? && |Path(Get(p,"reserve_proof"))| == 0 ==> o.d.computed_reserve_root.x.sum == (if Get(Get(p,"reserve_proof"),"leaf_balance").JU? || Get(Get(p,"reserve_proof"),"leaf_balance").JN? || number(Get(Get(p,"reserve_proof"),"leaf_balance")).Nil? then 0.0 else number(Get(Get(p,"reserve_proof"),"leaf_balance")).x) && o.d.computed_reserve_root.x.hash == hash((if Get(Get(p,"reserve_proof"),"leaf_user_id_hash").JU? || Get(Get(p,"reserve_proof"),"leaf_user_id_hash").JN? then "" else text(Get(Get(p,"reserve_proof"),"leaf_user_id_hash"))) + "|" + show((if Get(Get(p,"reserve_proof"),"leaf_balance").JU? || Get(Get(p,"reserve_proof"),"leaf_balance").JN? || number(Get(Get(p,"reserve_proof"),"leaf_balance")).Nil? then 0.0 else number(Get(Get(p,"reserve_proof"),"leaf_balance")).x))));
  assert o.Done? ==> (o.d.declared_liability_root.Nil? <==> Get(p,"liability_branch").JU? || Get(p,"liability_branch").JN? || Get(p,"liability_branch") == JB(false) || Get(p,"liability_branch") == JNum(0.0) || Get(p,"liability_branch") == JS(""));
  assert o.Done? ==> (o.d.declared_liability_root.Some? ==> o.d.declared_liability_root.x.hash == (if Get(Get(Get(p,"liability_branch"),"root"),"hash").JU? || Get(Get(Get(p,"liability_branch"),"root"),"hash").JN? then "" else text(Get(Get(Get(p,"liability_branch"),"root"),"hash"))) && o.d.declared_liability_root.x.sum == (if Get(Get(Get(p,"liability_branch"),"root"),"sum").JU? || Get(Get(Get(p,"liability_branch"),"root"),"sum").JN? || number(Get(Get(Get(p,"liability_branch"),"root"),"sum")).Nil? then 0.0 else number(Get(Get(Get(p,"liability_branch"),"root"),"sum")).x));
  assert o.Done? ==> (o.d.computed_liability_root.Some? && |Path(Get(p,"liability_branch"))| == 0 ==> o.d.computed_liability_root.x.sum == (if Get(Get(p,"liability_branch"),"leaf_sum").JU? || Get(Get(p,"liability_branch"),"leaf_sum").JN? || number(Get(Get(p,"liability_branch"),"leaf_sum")).Nil? then 0.0 else number(Get(Get(p,"liability_branch"),"leaf_sum")).x) && o.d.computed_liability_root.x.hash == hash((if Get(Get(p,"liability_branch"),"leaf_label").JU? || Get(Get(p,"liability_branch"),"leaf_label").JN? then "liability-branch-leaf" else text(Get(Get(p,"liability_branch"),"leaf_label"))) + "|" + show((if Get(Get(p,"liability_branch"),"leaf_sum").JU? || Get(Get(p,"liability_branch"),"leaf_sum").JN? || number(Get(Get(p,"liability_branch"),"leaf_sum")).Nil? then 0.0 else number(Get(Get(p,"liability_branch"),"leaf_sum")).x))));
  assert o.Done? ==> (!(Get(p,"reserve_proof").JU? || Get(p,"reserve_proof").JN? || Get(p,"reserve_proof").JO?) ==> o.d.missing_required_fields.JA?);
  assert o.Done? ==> (!(Get(p,"liability_branch").JU? || Get(p,"liability_branch").JN? || Get(p,"liability_branch").JO?) ==> o.d.missing_required_fields.JA?);
  assert o.Done? ==> (!(Get(p,"published_reserve_figures").JU? || Get(p,"published_reserve_figures").JN? || Get(p,"published_reserve_figures").JO?) ==> o.d.missing_required_fields.JA?);
  assert o.Done? ==> (o.d.missing_required_fields.JA? ==> (JS("reserve_proof") in o.d.missing_required_fields.a <==> Get(p,"reserve_proof").JU? || Get(p,"reserve_proof").JN? || (Get(p,"reserve_proof").JS? && |trim(Get(p,"reserve_proof").s)| == 0)));
  assert o.Done? ==> (o.d.missing_required_fields.JA? ==> (JS("liability_branch") in o.d.missing_required_fields.a <==> Get(p,"liability_branch").JU? || Get(p,"liability_branch").JN? || (Get(p,"liability_branch").JS? && |trim(Get(p,"liability_branch").s)| == 0)));
  assert o.Done? ==> (o.d.missing_required_fields.JA? ==> (JS("published_reserve_figures") in o.d.missing_required_fields.a <==> Get(p,"published_reserve_figures").JU? || Get(p,"published_reserve_figures").JN? || (Get(p,"published_reserve_figures").JS? && |trim(Get(p,"published_reserve_figures").s)| == 0) || Get(Get(p,"published_reserve_figures"),"total_reserves_usd").JU? || Get(Get(p,"published_reserve_figures"),"total_reserves_usd").JN? || (Get(Get(p,"published_reserve_figures"),"total_reserves_usd").JS? && |trim(Get(Get(p,"published_reserve_figures"),"total_reserves_usd").s)| == 0)));
  assert forall v: real {:trigger Fix4(v,fl)} :: Abs(v) < 1000000000000000000000.0 ==> Fix4(v,fl) == (if v < 0.0 then -fl(((-v) * 10000.0 + 0.5).Floor as real / 10000.0) else fl((v * 10000.0 + 0.5).Floor as real / 10000.0));
}
