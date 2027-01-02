// Model of compute() in the operator exit and data portability tool.
// Text is a sequence of UTF-16 code units (seq<int>).

datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Tri = TTrue | TFalse | TUnd
// What the kernel writes as `supplied`: a text as it is, the JSON text of an object or array,
// the JavaScript text of a number, or the input value itself.
datatype Sup = SText(t: seq<int>) | SJson(j: J) | SNumText(r: real) | SValue(v: J)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: Sup)
datatype Cat = Cat(name: seq<int>, exists_: Tri, format: Opt<seq<int>>, fopen: Tri, cadence: Opt<seq<int>>, last: Opt<seq<int>>, verdict: seq<int>)
datatype Comp = Comp(name: seq<int>, ctrl: seq<int>)
datatype Dep = Dep(name: seq<int>, single: Tri, subst: Tri)
datatype Exc = Exc(area: seq<int>, name: seq<int>, detail: seq<int>)
datatype Out = Unsupported | Out(asOf: Opt<seq<int>>, cop: Tri, cats: seq<Cat>, catCount: int, stranded: seq<Cat>, strandedCount: int, prop: seq<Cat>, undecl: seq<Cat>, portable: bool,
  comps: seq<Comp>, opc: int, supc: int, undc: int, declc: int, ratio: seq<int>, claimUnsup: bool, deps: seq<Dep>, ssns: seq<Dep>, escrow: Tri, edesc: Opt<seq<int>>,
  notice: Opt<int>, noticeDecl: bool, ta: Opt<seq<int>>, taDecl: bool, exc: seq<Exc>, rej: seq<Rej>, rationale: seq<seq<int>>, note: seq<int>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- JSON member access (a value that is not a plain object has none of the members read)
function Look(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Look(o[1..], k) }
function Get(v: Opt<J>, k: seq<int>): Opt<J> { if v.Some? && v.v.JObj? then Look(v.v.o, k) else None }
function ArrOf(v: Opt<J>): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }

// ---- String.prototype.trim white space and line terminators
function WS(c: int): bool { c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279 }
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && WS(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && WS(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
function NES(v: Opt<J>): Opt<seq<int>> { if v.Some? && v.v.JStr? && Trim(v.v.s) != [] then Some(Trim(v.v.s)) else None }
function IntText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntText(n / 10) + [48 + n % 10] }
function NameOr(v: Opt<J>, i: nat): seq<int> { if NES(v).Some? then NES(v).v else U("UNLABELLED-") + IntText(i + 1) }
// /^\d{4}-\d{2}-\d{2}$/
function IsDig(c: int): bool { 48 <= c <= 57 }
function IsoDate(v: Opt<J>): Opt<seq<int>> {
  if v.Some? && v.v.JStr? && |v.v.s| == 10 && v.v.s[4] == 45 && v.v.s[7] == 45 && (forall k :: 0 <= k < 10 && k != 4 && k != 7 ==> IsDig(v.v.s[k])) then Some(v.v.s) else None
}
// ASCII lower case (other text in controlled_by is outside the model)
function Lower(s: seq<int>): seq<int> { seq(|s|, k requires 0 <= k < |s| => if 65 <= s[k] <= 90 then s[k] + 32 else s[k]) }
predicate Ascii(s: seq<int>) { forall k :: 0 <= k < |s| ==> s[k] < 128 }

// ---- tri-state fields
function TriOf(v: Opt<J>): Tri { if v == Some(JBool(true)) then TTrue else if v == Some(JBool(false)) then TFalse else TUnd }
function SupOf(v: J): Sup { if v.JObj? || v.JArr? then SJson(v) else if v.JNum? then SNumText(v.r) else if v.JStr? then SText(v.s) else SValue(v) }
function TriRej(v: Opt<J>, where: seq<int>): seq<Rej> { if v.Some? && !v.v.JBool? && !v.v.JNull? then [Rej(where, R_TRI(), SupOf(v.v))] else [] }

// ---- data categories
function CatOf(c: J, i: nat): Cat {
  var ex := TriOf(Get(Some(c), U("export_exists"))); var fo := TriOf(Get(Some(c), U("format_open")));
  var vd := if ex == TUnd then U("UNDECLARED") else if ex == TFalse then U("STRANDED") else if fo == TTrue then U("PORTABLE") else if fo == TFalse then U("PORTABLE_PROPRIETARY_FORMAT") else U("PORTABLE_FORMAT_UNDECLARED");
  Cat(NameOr(Get(Some(c), U("category")), i), ex, NES(Get(Some(c), U("format"))), fo, NES(Get(Some(c), U("export_cadence"))), IsoDate(Get(Some(c), U("last_successful_export"))), vd)
}
function Cats(xs: seq<J>): seq<Cat> { seq(|xs|, i requires 0 <= i < |xs| => CatOf(xs[i], i)) }
function CatRej(xs: seq<J>, i: nat): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  TriRej(Get(Some(xs[0]), U("export_exists")), U("data_categories[") + IntText(i) + U("].export_exists")) + TriRej(Get(Some(xs[0]), U("format_open")), U("data_categories[") + IntText(i) + U("].format_open")) + CatRej(xs[1..], i + 1)
}
function WithV(cs: seq<Cat>, v: seq<int>, w: seq<int>): seq<Cat> decreases |cs| { if |cs| == 0 then [] else (if cs[0].verdict == v || cs[0].verdict == w then [cs[0]] else []) + WithV(cs[1..], v, w) }
function CatExc(cs: seq<Cat>, kind: nat): seq<Exc> decreases |cs| {
  if |cs| == 0 then [] else
  [Exc(U("data_category"), cs[0].name, if kind == 0 then U("declared no export path -- stranded") else if kind == 1 then U("export exists in a declared proprietary format (") + (if cs[0].format.Some? then cs[0].format.v else U("format unnamed")) + U(")") else U("export existence or format openness not declared"))] + CatExc(cs[1..], kind)
}

// ---- components
function CtrlText(v: Opt<J>): Opt<seq<int>> { if NES(v).Some? then Some(Lower(NES(v).v)) else None }
function CompOf(c: J, i: nat): Comp {
  var t := CtrlText(Get(Some(c), U("controlled_by")));
  Comp(NameOr(Get(Some(c), U("name")), i), if t == Some(U("operator")) || t == Some(U("supplier")) then t.v else U("undeclared"))
}
function Comps(xs: seq<J>): seq<Comp> { seq(|xs|, i requires 0 <= i < |xs| => CompOf(xs[i], i)) }
function CompRej(xs: seq<J>, i: nat): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  var t := CtrlText(Get(Some(xs[0]), U("controlled_by")));
  (if t.Some? && t.v != U("operator") && t.v != U("supplier") then [Rej(U("declared_components[") + IntText(i) + U("].controlled_by"), U("expected 'operator' or 'supplier'"), SText(t.v))] else []) + CompRej(xs[1..], i + 1)
}
function CountC(cs: seq<Comp>, c: seq<int>): nat decreases |cs| { if |cs| == 0 then 0 else (if cs[0].ctrl == c then 1 else 0) + CountC(cs[1..], c) }

// ---- dependencies
function DepOf(d: J, i: nat): Dep { Dep(NameOr(Get(Some(d), U("name")), i), TriOf(Get(Some(d), U("single_supplier"))), TriOf(Get(Some(d), U("substitutable")))) }
function Deps(xs: seq<J>): seq<Dep> { seq(|xs|, i requires 0 <= i < |xs| => DepOf(xs[i], i)) }
function DepRej(xs: seq<J>, i: nat): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  TriRej(Get(Some(xs[0]), U("single_supplier")), U("dependencies[") + IntText(i) + U("].single_supplier")) + TriRej(Get(Some(xs[0]), U("substitutable")), U("dependencies[") + IntText(i) + U("].substitutable")) + DepRej(xs[1..], i + 1)
}
function NoSub(ds: seq<Dep>): seq<Dep> decreases |ds| { if |ds| == 0 then [] else (if ds[0].single == TTrue && ds[0].subst == TFalse then [ds[0]] else []) + NoSub(ds[1..]) }
function DepExc(ds: seq<Dep>): seq<Exc> decreases |ds| { if |ds| == 0 then [] else [Exc(U("dependency"), ds[0].name, U("single-supplier dependency with no declared substitute"))] + DepExc(ds[1..]) }

predicate Sup_(pp: Opt<J>) {
  var xs := ArrOf(Get(pp, U("declared_components")));
  forall k :: 0 <= k < |xs| ==> var t := NES(Get(Some(xs[k]), U("controlled_by"))); t.None? || Ascii(t.v)
}

function Plural(n: int, one: seq<int>, many: seq<int>): seq<int> { if n == 1 then one else many }

opaque function Compute(pp: Opt<J>): Out {
  if !Sup_(pp) then Unsupported else
  var cop := TriOf(Get(pp, U("contractual_operator")));
  var catIn := ArrOf(Get(pp, U("data_categories")));
  var cats := Cats(catIn);
  var str := WithV(cats, U("STRANDED"), U("STRANDED"));
  var prop := WithV(cats, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT"));
  var und := WithV(cats, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"));
  var compIn := ArrOf(Get(pp, U("declared_components")));
  var comps := Comps(compIn);
  var opc := CountC(comps, U("operator")); var supc := CountC(comps, U("supplier")); var undc := CountC(comps, U("undeclared"));
  var declc := opc + supc;
  var ratio := if declc > 0 then IntText(opc) + U("/") + IntText(declc) else U("undeclared");
  var claim := cop == TTrue && declc > 0 && opc == 0;
  var opExc := if claim then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but all ") + IntText(declc) + U(" definitively-declared components are supplier-controlled"))]
    else if cop == TTrue && declc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but no component control was declared to support or refute the claim"))] else [];
  var cmpExc := if undc > 0 then [Exc(U("components"), U("declared_components"), IntText(undc) + U(" declared component") + Plural(undc, [], U("s")) + U(" with control not stated"))] else [];
  var depIn := ArrOf(Get(pp, U("dependencies")));
  var deps := Deps(depIn);
  var ssns := NoSub(deps);
  var esc := Get(pp, U("escrow_arrangements"));
  var escrow := TriOf(Get(esc, U("exists")));
  var escExc := if escrow == TFalse then [Exc(U("escrow"), U("escrow_arrangements"), U("declared: no escrow arrangement"))] else if escrow == TUnd then [Exc(U("escrow"), U("escrow_arrangements"), U("escrow arrangement not declared"))] else [];
  var nv := Get(pp, U("notice_period_days"));
  var notice := if nv.Some? && nv.v.JNum? && nv.v.r >= 0.0 then Some(nv.v.r.Floor) else None;
  var nRej := if notice.None? && nv.Some? && !nv.v.JNull? then [Rej(U("notice_period_days"), U("expected a non-negative number"), SValue(nv.v))] else [];
  var nExc := if notice.None? then [Exc(U("transition"), U("notice_period_days"), U("notice period not declared"))] else [];
  var ta := NES(Get(pp, U("transition_assistance_terms")));
  var tExc := if ta.None? then [Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))] else [];
  var rej := TriRej(Get(pp, U("contractual_operator")), U("contractual_operator")) + CatRej(catIn, 0) + CompRej(compIn, 0) + DepRej(depIn, 0) + TriRej(Get(esc, U("exists")), U("escrow_arrangements.exists")) + nRej;
  var exc := CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc + cmpExc + DepExc(ssns) + escExc + nExc + tExc;
  var rat := [IntText(|cats|) + U(" declared data categor") + Plural(|cats|, U("y"), U("ies")) + U(": ") + IntText(|str|) + U(" stranded (no export path), ") + IntText(|prop|) + U(" portable in a proprietary format, ") + IntText(|und|) + U(" with export status or format openness undeclared."),
    if |str| == 0 then U("No stranded categories declared.") else IntText(|str|) + U(" categor") + Plural(|str|, U("y has"), U("ies have")) + U(" no declared export path."),
    U("Operator-control ratio as declared: ") + ratio + U(" of definitively-declared components (") + IntText(undc) + U(" undeclared).")]
    + (if claim then [U("Contractual-operator claim is UNSUPPORTED by the declared component control -- every definitively-declared component is supplier-controlled.")] else [])
    + (if |ssns| > 0 then [IntText(|ssns|) + U(" single-supplier dependenc") + Plural(|ssns|, U("y has"), U("ies have")) + U(" no declared substitute.")] else [])
    + [if escrow == TTrue then U("Escrow arrangement declared.") else if escrow == TFalse then U("No escrow arrangement declared.") else U("Escrow arrangement not declared (undeclared, not scored as a failure)."),
       U("This evaluates the declared exit posture only. It does not audit a supplier, rate a vendor, or opine on contract enforceability.")];
  Out(IsoDate(Get(pp, U("as_of"))), cop, cats, |cats|, str, |str|, prop, und, |str| == 0, comps, opc, supc, undc, declc, ratio, claim, deps, ssns, escrow, NES(Get(esc, U("description"))),
    notice, notice.Some?, ta, ta.Some?, exc, rej, rat, NOTE())
}
function R_TRI(): seq<int> { U("expected boolean true/false or absent (undeclared)") }
function NOTE(): seq<int> { U("Deterministic evaluation of a caller-declared operator-exit and data-portability posture: per-category export/format portability with a stranded-category list, declared operator- vs supplier-control of named components (with an unsupported-operator-claim check), single-supplier dependencies with no declared substitute, escrow declaration, and notice/transition terms. Evaluates declarations only -- never a supplier audit, rating, or enforceability opinion.") }

// ================= specification helpers (separate from the model's functions)
function CatsIn(pp: Opt<J>): seq<J> { ArrOf(Get(pp, U("data_categories"))) }
function CompsIn(pp: Opt<J>): seq<J> { ArrOf(Get(pp, U("declared_components"))) }
function DepsIn(pp: Opt<J>): seq<J> { ArrOf(Get(pp, U("dependencies"))) }
function STri(v: Opt<J>): Tri { if v.Some? && v.v.JBool? then (if v.v.b then TTrue else TFalse) else TUnd }
function SDec(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else SDec(n / 10) + [48 + n % 10] }
function SFilt(cs: seq<Cat>, v: seq<int>, w: seq<int>): seq<Cat> decreases |cs| { if |cs| == 0 then [] else SFilt(cs[..|cs| - 1], v, w) + (if cs[|cs| - 1].verdict in {v, w} then [cs[|cs| - 1]] else []) }
function SNoSub(ds: seq<Dep>): seq<Dep> decreases |ds| { if |ds| == 0 then [] else SNoSub(ds[..|ds| - 1]) + (if ds[|ds| - 1].single == TTrue && ds[|ds| - 1].subst == TFalse then [ds[|ds| - 1]] else []) }
function SCount(cs: seq<Comp>, c: seq<int>): nat decreases |cs| { if |cs| == 0 then 0 else SCount(cs[..|cs| - 1], c) + (if cs[|cs| - 1].ctrl == c then 1 else 0) }
predicate CaseEq(t: seq<int>, w: seq<int>) { |t| == |w| && forall i :: 0 <= i < |t| ==> t[i] == w[i] || t[i] + 32 == w[i] }
predicate SDate(s: seq<int>) { |s| == 10 && s[4] == 45 && s[7] == 45 && (forall k :: 0 <= k < 4 ==> 48 <= s[k] <= 57) && 48 <= s[5] <= 57 && 48 <= s[6] <= 57 && 48 <= s[8] <= 57 && 48 <= s[9] <= 57 }
predicate Trimmed(t: seq<int>) { t != [] && !WS(t[0]) && !WS(t[|t| - 1]) }
function Areas(xs: seq<Exc>): seq<seq<int>> { seq(|xs|, k requires 0 <= k < |xs| => xs[k].area) }
function SPlural(n: int, one: seq<int>, many: seq<int>): seq<int> { if n == 1 then one else many }
function SKeep(c: Cat, kind: nat): bool {
  (kind == 0 && c.verdict == U("STRANDED")) ||
  (kind == 1 && c.verdict == U("PORTABLE_PROPRIETARY_FORMAT")) ||
  (kind == 2 && (c.verdict == U("UNDECLARED") || c.verdict == U("PORTABLE_FORMAT_UNDECLARED")))
}
function SExcCat(c: Cat, kind: nat): Exc {
  Exc(U("data_category"), c.name, if kind == 0 then U("declared no export path -- stranded") else if kind == 1 then U("export exists in a declared proprietary format (") + (if c.format.Some? then c.format.v else U("format unnamed")) + U(")") else U("export existence or format openness not declared"))
}
opaque function SExcCats(cs: seq<Cat>, kind: nat): seq<Exc> decreases |cs| {
  if |cs| == 0 then [] else
  var a := cs[..|cs| - 1]; var c := cs[|cs| - 1];
  SExcCats(a, kind) + (if SKeep(c, kind) then [SExcCat(c, kind)] else [])
}
function SExcDep(d: Dep): Exc { Exc(U("dependency"), d.name, U("single-supplier dependency with no declared substitute")) }
opaque function SExcDeps(ds: seq<Dep>): seq<Exc> decreases |ds| {
  if |ds| == 0 then [] else
  var a := ds[..|ds| - 1]; var d := ds[|ds| - 1];
  SExcDeps(a) + (if d.single == TTrue && d.subst == TFalse then [SExcDep(d)] else [])
}
function SR_TRI(): seq<int> { U("expected boolean true/false or absent (undeclared)") }
function SR_CTRL(): seq<int> { U("expected 'operator' or 'supplier'") }
function SR_NUM(): seq<int> { U("expected a non-negative number") }
function SSupOf(v: J): Sup { if v.JObj? || v.JArr? then SJson(v) else if v.JNum? then SNumText(v.r) else if v.JStr? then SText(v.s) else SValue(v) }
function STriRej(v: Opt<J>, where: seq<int>): seq<Rej> { if v.Some? && !v.v.JBool? && !v.v.JNull? then [Rej(where, SR_TRI(), SSupOf(v.v))] else [] }
function SCtrlOf(v: Opt<J>): Opt<seq<int>> { var t := NES(v); if t.Some? then Some(Lower(t.v)) else None }
opaque function SCatRej(xs: seq<J>, i: nat): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  var c := xs[0];
  STriRej(Get(Some(c), U("export_exists")), U("data_categories[") + SDec(i) + U("].export_exists")) +
  STriRej(Get(Some(c), U("format_open")), U("data_categories[") + SDec(i) + U("].format_open")) +
  SCatRej(xs[1..], i + 1)
}
opaque function SCompRej(xs: seq<J>, i: nat): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  var t := SCtrlOf(Get(Some(xs[0]), U("controlled_by")));
  (if t.Some? && t.v != U("operator") && t.v != U("supplier") then [Rej(U("declared_components[") + SDec(i) + U("].controlled_by"), SR_CTRL(), SText(t.v))] else []) +
  SCompRej(xs[1..], i + 1)
}
opaque function SDepRej(xs: seq<J>, i: nat): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  var d := xs[0];
  STriRej(Get(Some(d), U("single_supplier")), U("dependencies[") + SDec(i) + U("].single_supplier")) +
  STriRej(Get(Some(d), U("substitutable")), U("dependencies[") + SDec(i) + U("].substitutable")) +
  SDepRej(xs[1..], i + 1)
}
function SNoticeRej(pp: Opt<J>): seq<Rej> {
  var nv := Get(pp, U("notice_period_days"));
  if nv.Some? && !nv.v.JNull? && !(nv.v.JNum? && nv.v.r >= 0.0) then [Rej(U("notice_period_days"), SR_NUM(), SValue(nv.v))] else []
}

// ================= lemmas
lemma AreasAppend(a: seq<Exc>, b: seq<Exc>)
  ensures Areas(a + b) == Areas(a) + Areas(b)
  decreases |a|
{
  if |a| > 0 {
    assert (a + b)[0] == a[0];
    assert (a + b)[1..] == a[1..] + b;
    AreasAppend(a[1..], b);
  }
}
lemma CatExcAreas(cs: seq<Cat>, kind: nat)
  ensures Areas(CatExc(cs, kind)) == seq(|cs|, k requires 0 <= k < |cs| => U("data_category"))
  decreases |cs|
{
  if |cs| > 0 {
    assert CatExc(cs, kind)[0].area == U("data_category");
    assert CatExc(cs, kind) == [CatExc(cs, kind)[0]] + CatExc(cs[1..], kind);
    AreasAppend([CatExc(cs, kind)[0]], CatExc(cs[1..], kind));
    CatExcAreas(cs[1..], kind);
  }
}
lemma DepExcAreas(ds: seq<Dep>)
  ensures Areas(DepExc(ds)) == seq(|ds|, k requires 0 <= k < |ds| => U("dependency"))
  decreases |ds|
{
  if |ds| > 0 {
    assert DepExc(ds)[0].area == U("dependency");
    assert DepExc(ds) == [DepExc(ds)[0]] + DepExc(ds[1..]);
    AreasAppend([DepExc(ds)[0]], DepExc(ds[1..]));
    DepExcAreas(ds[1..]);
  }
}
lemma DecEq(n: nat) ensures IntText(n) == SDec(n) decreases n { if n >= 10 { DecEq(n / 10); } }
lemma WithVSnoc(a: seq<Cat>, x: Cat, v: seq<int>, w: seq<int>) ensures WithV(a + [x], v, w) == WithV(a, v, w) + (if x.verdict == v || x.verdict == w then [x] else []) decreases |a| { if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; WithVSnoc(a[1..], x, v, w); } }
lemma WithVEq(cs: seq<Cat>, v: seq<int>, w: seq<int>) ensures WithV(cs, v, w) == SFilt(cs, v, w) decreases |cs| { if |cs| > 0 { var a := cs[..|cs| - 1]; assert cs == a + [cs[|cs| - 1]]; WithVEq(a, v, w); WithVSnoc(a, cs[|cs| - 1], v, w); } }
lemma NoSubSnoc(a: seq<Dep>, x: Dep) ensures NoSub(a + [x]) == NoSub(a) + (if x.single == TTrue && x.subst == TFalse then [x] else []) decreases |a| { if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; NoSubSnoc(a[1..], x); } }
lemma NoSubEq(ds: seq<Dep>) ensures NoSub(ds) == SNoSub(ds) decreases |ds| { if |ds| > 0 { var a := ds[..|ds| - 1]; assert ds == a + [ds[|ds| - 1]]; NoSubEq(a); NoSubSnoc(a, ds[|ds| - 1]); } }
lemma CountSnoc(a: seq<Comp>, x: Comp, c: seq<int>) ensures CountC(a + [x], c) == CountC(a, c) + (if x.ctrl == c then 1 else 0) decreases |a| { if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; CountSnoc(a[1..], x, c); } }
lemma CountEq(cs: seq<Comp>, c: seq<int>) ensures CountC(cs, c) == SCount(cs, c) decreases |cs| { if |cs| > 0 { var a := cs[..|cs| - 1]; assert cs == a + [cs[|cs| - 1]]; CountEq(a, c); CountSnoc(a, cs[|cs| - 1], c); } }
lemma CountSum(cs: seq<Comp>) requires forall k :: 0 <= k < |cs| ==> cs[k].ctrl in {U("operator"), U("supplier"), U("undeclared")} ensures CountC(cs, U("operator")) + CountC(cs, U("supplier")) + CountC(cs, U("undeclared")) == |cs| decreases |cs| { Texts(); if |cs| > 0 { CountSum(cs[1..]); } }
lemma CatExcLen(cs: seq<Cat>, kind: nat) ensures |CatExc(cs, kind)| == |cs| && (kind == 0 ==> forall k :: 0 <= k < |cs| ==> CatExc(cs, kind)[k] == Exc(U("data_category"), cs[k].name, U("declared no export path -- stranded"))) decreases |cs| { if |cs| > 0 { CatExcLen(cs[1..], kind); } }
lemma DepExcLen(ds: seq<Dep>) ensures |DepExc(ds)| == |ds| decreases |ds| { if |ds| > 0 { DepExcLen(ds[1..]); } }
lemma TrimLFirst(s: seq<int>) ensures TrimL(s) == [] || !WS(TrimL(s)[0]) decreases |s| { if |s| > 0 && WS(s[0]) { TrimLFirst(s[1..]); } }
lemma TrimRProps(s: seq<int>) ensures |TrimR(s)| <= |s| && TrimR(s) == s[..|TrimR(s)|] && (TrimR(s) == [] || !WS(TrimR(s)[|TrimR(s)| - 1])) decreases |s| { if |s| > 0 && WS(s[|s| - 1]) { TrimRProps(s[..|s| - 1]); } }
lemma NESEdge(v: Opt<J>) ensures NES(v).Some? ==> Trimmed(NES(v).v) { if v.Some? && v.v.JStr? { TrimLFirst(v.v.s); TrimRProps(TrimL(v.v.s)); } }
lemma LowerEq(t: seq<int>, w: seq<int>) requires forall i :: 0 <= i < |w| ==> 97 <= w[i] <= 122 ensures Lower(t) == w <==> CaseEq(t, w) {
  if CaseEq(t, w) { assert forall i :: 0 <= i < |t| ==> Lower(t)[i] == w[i]; }
  if Lower(t) == w { assert forall i :: 0 <= i < |t| ==> Lower(t)[i] == w[i]; }
}
lemma Texts() ensures U("STRANDED") != U("PORTABLE") && U("operator") != U("supplier") && U("operator") != U("undeclared") && U("supplier") != U("undeclared") {
  assert U("STRANDED")[0] != U("PORTABLE")[0]; assert U("operator")[0] != U("supplier")[0]; assert |U("operator")| != |U("undeclared")|; assert |U("supplier")| != |U("undeclared")|;
}
lemma CompFacts(c: J, i: nat)
  ensures var x := CompOf(c, i); var t := NES(Get(Some(c), U("controlled_by"))); (x.ctrl == U("operator") <==> t.Some? && CaseEq(t.v, U("operator"))) && (x.ctrl == U("supplier") <==> t.Some? && CaseEq(t.v, U("supplier"))) && x.ctrl in {U("operator"), U("supplier"), U("undeclared")}
{
  var t := NES(Get(Some(c), U("controlled_by")));
  if t.Some? { LowerEq(t.v, U("operator")); LowerEq(t.v, U("supplier")); }
  Texts();
}
lemma CatFacts(c: J, i: nat)
  ensures var x := CatOf(c, i); x.exists_ == STri(Get(Some(c), U("export_exists"))) && x.fopen == STri(Get(Some(c), U("format_open")))
  ensures var x := CatOf(c, i); x.name == (if NES(Get(Some(c), U("category"))).Some? then NES(Get(Some(c), U("category"))).v else U("UNLABELLED-") + SDec(i + 1))
  ensures var x := CatOf(c, i); (x.verdict == U("UNDECLARED") <==> x.exists_ == TUnd) && (x.verdict == U("STRANDED") <==> x.exists_ == TFalse) && (x.verdict == U("PORTABLE") <==> x.exists_ == TTrue && x.fopen == TTrue) && (x.verdict == U("PORTABLE_PROPRIETARY_FORMAT") <==> x.exists_ == TTrue && x.fopen == TFalse)
{ DecEq(i + 1); Texts(); }

lemma GTop(pp: Opt<J>)
  ensures var o := Compute(pp); o.Unsupported? <==> !Sup_(pp)
  ensures var o := Compute(pp); o.Out? ==> o.cop == STri(Get(pp, U("contractual_operator"))) && o.escrow == STri(Get(Get(pp, U("escrow_arrangements")), U("exists")))
  ensures var o := Compute(pp); o.Out? ==> (o.asOf.Some? <==> Get(pp, U("as_of")).Some? && Get(pp, U("as_of")).v.JStr? && SDate(Get(pp, U("as_of")).v.s)) && (o.asOf.Some? ==> Get(pp, U("as_of")) == Some(JStr(o.asOf.v)))
  ensures var o := Compute(pp); o.Out? ==> (o.notice.Some? <==> Get(pp, U("notice_period_days")).Some? && Get(pp, U("notice_period_days")).v.JNum? && Get(pp, U("notice_period_days")).v.r >= 0.0) && o.noticeDecl == o.notice.Some?
  ensures var o := Compute(pp); o.Out? && o.notice.Some? ==> o.notice.v as real <= Get(pp, U("notice_period_days")).v.r < o.notice.v as real + 1.0
  ensures var o := Compute(pp); o.Out? ==> o.taDecl == o.ta.Some? && (o.ta.Some? ==> Trimmed(o.ta.v)) && (o.edesc.Some? ==> Trimmed(o.edesc.v))
  ensures var o := Compute(pp); o.Out? ==> forall j :: 0 <= j < |o.rej| ==> o.rej[j].reason in {U("expected boolean true/false or absent (undeclared)"), U("expected 'operator' or 'supplier'"), U("expected a non-negative number")}
  ensures var o := Compute(pp); o.Out? && o.notice.None? && Get(pp, U("notice_period_days")).Some? && !Get(pp, U("notice_period_days")).v.JNull? ==> o.rej != [] && o.rej[|o.rej| - 1] == Rej(U("notice_period_days"), U("expected a non-negative number"), SValue(Get(pp, U("notice_period_days")).v))
{
  reveal Compute();
  NESEdge(Get(pp, U("transition_assistance_terms"))); NESEdge(Get(Get(pp, U("escrow_arrangements")), U("description")));
  RejReasons(pp);
}
lemma CatRejR(xs: seq<J>, i: nat) ensures forall j :: 0 <= j < |CatRej(xs, i)| ==> CatRej(xs, i)[j].reason == R_TRI() decreases |xs| { if |xs| > 0 { CatRejR(xs[1..], i + 1); } }
lemma DepRejR(xs: seq<J>, i: nat) ensures forall j :: 0 <= j < |DepRej(xs, i)| ==> DepRej(xs, i)[j].reason == R_TRI() decreases |xs| { if |xs| > 0 { DepRejR(xs[1..], i + 1); } }
lemma CompRejR(xs: seq<J>, i: nat) ensures forall j :: 0 <= j < |CompRej(xs, i)| ==> CompRej(xs, i)[j].reason == U("expected 'operator' or 'supplier'") decreases |xs| { if |xs| > 0 { CompRejR(xs[1..], i + 1); } }
lemma RejReasons(pp: Opt<J>) ensures Compute(pp).Out? ==> forall j :: 0 <= j < |Compute(pp).rej| ==> Compute(pp).rej[j].reason in {U("expected boolean true/false or absent (undeclared)"), U("expected 'operator' or 'supplier'"), U("expected a non-negative number")} {
  reveal Compute(); CatRejR(CatsIn(pp), 0); DepRejR(DepsIn(pp), 0); CompRejR(CompsIn(pp), 0);
}
lemma GCats(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> |o.cats| == |CatsIn(pp)| && o.catCount == |o.cats|
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.cats| ==> o.cats[k].exists_ == STri(Get(Some(CatsIn(pp)[k]), U("export_exists"))) && o.cats[k].fopen == STri(Get(Some(CatsIn(pp)[k]), U("format_open")))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.cats| ==> o.cats[k].name == (if NES(Get(Some(CatsIn(pp)[k]), U("category"))).Some? then NES(Get(Some(CatsIn(pp)[k]), U("category"))).v else U("UNLABELLED-") + SDec(k + 1))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.cats| ==> (o.cats[k].verdict == U("UNDECLARED") <==> o.cats[k].exists_ == TUnd) && (o.cats[k].verdict == U("STRANDED") <==> o.cats[k].exists_ == TFalse) && (o.cats[k].verdict == U("PORTABLE") <==> o.cats[k].exists_ == TTrue && o.cats[k].fopen == TTrue) && (o.cats[k].verdict == U("PORTABLE_PROPRIETARY_FORMAT") <==> o.cats[k].exists_ == TTrue && o.cats[k].fopen == TFalse)
  ensures var o := Compute(pp); o.Out? ==> o.stranded == SFilt(o.cats, U("STRANDED"), U("STRANDED")) && o.prop == SFilt(o.cats, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT")) && o.undecl == SFilt(o.cats, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"))
  ensures var o := Compute(pp); o.Out? ==> o.strandedCount == |o.stranded| && (o.portable <==> o.stranded == [])
{
  reveal Compute();
  if Sup_(pp) {
    var xs := CatsIn(pp);
    forall k | 0 <= k < |xs| { CatFacts(xs[k], k); }
    var cs := Cats(xs);
    WithVEq(cs, U("STRANDED"), U("STRANDED")); WithVEq(cs, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT")); WithVEq(cs, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"));
  }
}
lemma CompsFacts(xs: seq<J>)
  ensures forall k :: 0 <= k < |xs| ==> var t := NES(Get(Some(xs[k]), U("controlled_by"))); (Comps(xs)[k].ctrl == U("operator") <==> t.Some? && CaseEq(t.v, U("operator"))) && (Comps(xs)[k].ctrl == U("supplier") <==> t.Some? && CaseEq(t.v, U("supplier"))) && Comps(xs)[k].ctrl in {U("operator"), U("supplier"), U("undeclared")}
{ forall k | 0 <= k < |xs| { CompFacts(xs[k], k); } }
lemma GComps1(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> |o.comps| == |CompsIn(pp)| && forall k :: 0 <= k < |o.comps| ==> o.comps[k].ctrl in {U("operator"), U("supplier"), U("undeclared")}
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.comps| ==> (o.comps[k].ctrl == U("operator") <==> NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).Some? && CaseEq(NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).v, U("operator")))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.comps| ==> (o.comps[k].ctrl == U("supplier") <==> NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).Some? && CaseEq(NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).v, U("supplier")))
{
  reveal Compute();
  if Sup_(pp) { CompsFacts(CompsIn(pp)); }
}
lemma GComps2(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> o.opc == SCount(o.comps, U("operator")) && o.supc == SCount(o.comps, U("supplier")) && o.undc == SCount(o.comps, U("undeclared"))
  ensures var o := Compute(pp); o.Out? ==> o.declc == o.opc + o.supc && o.opc + o.supc + o.undc == |o.comps|
  ensures var o := Compute(pp); o.Out? ==> o.ratio == (if o.declc > 0 then SDec(o.opc) + [47] + SDec(o.declc) else U("undeclared"))
  ensures var o := Compute(pp); o.Out? ==> (o.claimUnsup <==> o.cop == TTrue && o.declc > 0 && o.opc == 0)
{
  reveal Compute();
  if Sup_(pp) {
    var xs := CompsIn(pp);
    CompsFacts(xs);
    var cs := Comps(xs);
    CountEq(cs, U("operator")); CountEq(cs, U("supplier")); CountEq(cs, U("undeclared")); CountSum(cs);
    DecEq(CountC(cs, U("operator"))); DecEq(CountC(cs, U("operator")) + CountC(cs, U("supplier")));
  }
}
lemma GDeps(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> |o.deps| == |DepsIn(pp)| && forall k :: 0 <= k < |o.deps| ==> o.deps[k].single == STri(Get(Some(DepsIn(pp)[k]), U("single_supplier"))) && o.deps[k].subst == STri(Get(Some(DepsIn(pp)[k]), U("substitutable")))
  ensures var o := Compute(pp); o.Out? ==> o.ssns == SNoSub(o.deps)
{
  reveal Compute();
  if Sup_(pp) { NoSubEq(Deps(DepsIn(pp))); }
}
lemma GExcHeadTail(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> |o.exc| == |o.stranded| + |o.prop| + |o.undecl| + (if o.cop == TTrue && (o.declc == 0 || o.opc == 0) then 1 else 0) + (if o.undc > 0 then 1 else 0) + |o.ssns| + (if o.escrow == TTrue then 0 else 1) + (if o.notice.None? then 1 else 0) + (if o.ta.None? then 1 else 0)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.stranded| ==> o.exc[k] == Exc(U("data_category"), o.stranded[k].name, U("declared no export path -- stranded"))
  ensures var o := Compute(pp); o.Out? && o.ta.None? ==> o.exc[|o.exc| - 1] == Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))
{
  reveal Compute();
  var o := Compute(pp);
  if Sup_(pp) {
    var cs := Cats(CatsIn(pp));
    var str := WithV(cs, U("STRANDED"), U("STRANDED"));
    var prop := WithV(cs, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT"));
    var und := WithV(cs, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"));
    CatExcLen(str, 0); CatExcLen(prop, 1); CatExcLen(und, 2);
    var ssns := NoSub(Deps(DepsIn(pp)));
    DepExcLen(ssns);
    var opc := o.opc; var undc := o.undc; var declc := o.declc;
    var opExc := if o.cop == TTrue && declc > 0 && opc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but all ") + IntText(declc) + U(" definitively-declared components are supplier-controlled"))] else if o.cop == TTrue && declc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but no component control was declared to support or refute the claim"))] else [];
    var cmpExc := if undc > 0 then [Exc(U("components"), U("declared_components"), IntText(undc) + U(" declared component") + Plural(undc, [], U("s")) + U(" with control not stated"))] else [];
    var escExc := if o.escrow == TFalse then [Exc(U("escrow"), U("escrow_arrangements"), U("declared: no escrow arrangement"))] else if o.escrow == TUnd then [Exc(U("escrow"), U("escrow_arrangements"), U("escrow arrangement not declared"))] else [];
    var nExc := if o.notice.None? then [Exc(U("transition"), U("notice_period_days"), U("notice period not declared"))] else [];
    var tExc := if o.ta.None? then [Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))] else [];
    assert o.exc == CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc + cmpExc + DepExc(ssns) + escExc + nExc + tExc;
    if |str| > 0 { assert IntText(|str|)[0] != 78 by { DigitFirst(|str|); } }
  }
}
lemma GExcAreas(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> seq(|o.exc|, k requires 0 <= k < |o.exc| => o.exc[k].area) == seq(|o.stranded| + |o.prop| + |o.undecl|, k requires 0 <= k < |o.stranded| + |o.prop| + |o.undecl| => U("data_category")) + (if o.cop == TTrue && (o.declc == 0 || o.opc == 0) then [U("operator_claim")] else []) + (if o.undc > 0 then [U("components")] else []) + seq(|o.ssns|, k requires 0 <= k < |o.ssns| => U("dependency")) + (if o.escrow == TTrue then [] else [U("escrow")]) + (if o.notice.None? then [U("transition")] else []) + (if o.ta.None? then [U("transition")] else [])
{
  reveal Compute();
  var o := Compute(pp);
  if Sup_(pp) {
    var cs := Cats(CatsIn(pp));
    var str := WithV(cs, U("STRANDED"), U("STRANDED"));
    var prop := WithV(cs, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT"));
    var und := WithV(cs, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"));
    CatExcLen(str, 0); CatExcLen(prop, 1); CatExcLen(und, 2);
    CatExcAreas(str, 0); CatExcAreas(prop, 1); CatExcAreas(und, 2);
    var ssns := NoSub(Deps(DepsIn(pp)));
    DepExcLen(ssns); DepExcAreas(ssns);
    var opc := o.opc; var undc := o.undc; var declc := o.declc;
    var opExc := if o.cop == TTrue && declc > 0 && opc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but all ") + IntText(declc) + U(" definitively-declared components are supplier-controlled"))] else if o.cop == TTrue && declc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but no component control was declared to support or refute the claim"))] else [];
    var cmpExc := if undc > 0 then [Exc(U("components"), U("declared_components"), IntText(undc) + U(" declared component") + Plural(undc, [], U("s")) + U(" with control not stated"))] else [];
    var escExc := if o.escrow == TFalse then [Exc(U("escrow"), U("escrow_arrangements"), U("declared: no escrow arrangement"))] else if o.escrow == TUnd then [Exc(U("escrow"), U("escrow_arrangements"), U("escrow arrangement not declared"))] else [];
    var nExc := if o.notice.None? then [Exc(U("transition"), U("notice_period_days"), U("notice period not declared"))] else [];
    var tExc := if o.ta.None? then [Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))] else [];
    assert o.exc == CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc + cmpExc + DepExc(ssns) + escExc + nExc + tExc;
    assert Areas(opExc) == (if o.cop == TTrue && (declc == 0 || opc == 0) then [U("operator_claim")] else []);
    assert Areas(cmpExc) == (if undc > 0 then [U("components")] else []);
    assert Areas(escExc) == (if o.escrow == TTrue then [] else [U("escrow")]);
    assert Areas(nExc) == (if o.notice.None? then [U("transition")] else []);
    assert Areas(tExc) == (if o.ta.None? then [U("transition")] else []);
    AreasAppend(CatExc(str, 0), CatExc(prop, 1));
    AreasAppend(CatExc(str, 0) + CatExc(prop, 1), CatExc(und, 2));
    AreasAppend(CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2), opExc);
    AreasAppend(CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc, cmpExc);
    AreasAppend(CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc + cmpExc, DepExc(ssns));
    AreasAppend(CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc + cmpExc + DepExc(ssns), escExc);
    AreasAppend(CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc + cmpExc + DepExc(ssns) + escExc, nExc);
    AreasAppend(CatExc(str, 0) + CatExc(prop, 1) + CatExc(und, 2) + opExc + cmpExc + DepExc(ssns) + escExc + nExc, tExc);
  }
}
lemma GRat(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> |o.rationale| == 5 + (if o.claimUnsup then 1 else 0) + (if o.ssns != [] then 1 else 0) && o.rationale[|o.rationale| - 1] == U("This evaluates the declared exit posture only. It does not audit a supplier, rate a vendor, or opine on contract enforceability.")
  ensures var o := Compute(pp); o.Out? ==> (o.rationale[1] == U("No stranded categories declared.") <==> o.portable)
{
  reveal Compute();
  var o := Compute(pp);
  if Sup_(pp) {
    var str := WithV(Cats(CatsIn(pp)), U("STRANDED"), U("STRANDED"));
    if |str| > 0 { assert IntText(|str|)[0] != 78 by { DigitFirst(|str|); } }
  }
}
lemma DigitFirst(n: nat) ensures |IntText(n)| > 0 && 48 <= IntText(n)[0] <= 57 decreases n { if n >= 10 { DigitFirst(n / 10); } }
lemma PluralEq(n: int, one: seq<int>, many: seq<int>) ensures Plural(n, one, many) == SPlural(n, one, many) { }
lemma CatExcSnoc(cs: seq<Cat>, x: Cat, kind: nat)
  ensures CatExc(cs + [x], kind) == CatExc(cs, kind) + [SExcCat(x, kind)]
  decreases |cs|
{
  if |cs| == 0 {
    assert CatExc([x], kind) == [SExcCat(x, kind)];
  } else {
    assert (cs + [x])[0] == cs[0];
    assert (cs + [x])[1..] == cs[1..] + [x];
    CatExcSnoc(cs[1..], x, kind);
    assert CatExc(cs + [x], kind) == [CatExc(cs, kind)[0]] + (CatExc(cs[1..], kind) + [SExcCat(x, kind)]);
    assert CatExc(cs, kind) + [SExcCat(x, kind)] == ([CatExc(cs, kind)[0]] + CatExc(cs[1..], kind)) + [SExcCat(x, kind)];
  }
}
lemma SExcCatsEq(cs: seq<Cat>, v: seq<int>, w: seq<int>, kind: nat)
  requires forall c: Cat :: (c.verdict == v || c.verdict == w) <==> SKeep(c, kind)
  ensures CatExc(WithV(cs, v, w), kind) == SExcCats(cs, kind)
  decreases |cs|
{
  reveal SExcCats();
  if |cs| > 0 {
    var a := cs[..|cs| - 1]; var x := cs[|cs| - 1];
    assert cs == a + [x];
    assert SExcCats(cs, kind) == SExcCats(a, kind) + (if SKeep(x, kind) then [SExcCat(x, kind)] else []);
    WithVSnoc(a, x, v, w);
    assert WithV(cs, v, w) == WithV(a, v, w) + (if x.verdict == v || x.verdict == w then [x] else []);
    if x.verdict == v || x.verdict == w {
      assert SKeep(x, kind);
      CatExcSnoc(WithV(a, v, w), x, kind);
    } else {
      assert !SKeep(x, kind);
      assert WithV(cs, v, w) == WithV(a, v, w);
    }
    SExcCatsEq(a, v, w, kind);
  }
}
lemma DepExcSnoc(ds: seq<Dep>, x: Dep) ensures DepExc(ds + [x]) == DepExc(ds) + [SExcDep(x)] decreases |ds| { if |ds| > 0 { assert (ds + [x])[1..] == ds[1..] + [x]; DepExcSnoc(ds[1..], x); } }
lemma SExcDepsEq(ds: seq<Dep>) ensures DepExc(NoSub(ds)) == SExcDeps(ds) decreases |ds| {
  reveal SExcDeps();
  if |ds| > 0 {
    var a := ds[..|ds| - 1]; var x := ds[|ds| - 1];
    assert ds == a + [x];
    assert SExcDeps(ds) == SExcDeps(a) + (if x.single == TTrue && x.subst == TFalse then [SExcDep(x)] else []);
    NoSubSnoc(a, x);
    if x.single == TTrue && x.subst == TFalse {
      assert NoSub(ds) == NoSub(a) + [x];
    } else {
      assert NoSub(ds) == NoSub(a);
    }
    DepExcSnoc(NoSub(a), x);
    SExcDepsEq(a);
  }
}
lemma RTriEq() ensures R_TRI() == SR_TRI() { }
lemma RCtrlEq() ensures U("expected 'operator' or 'supplier'") == SR_CTRL() { }
lemma RNumEq() ensures U("expected a non-negative number") == SR_NUM() { }
lemma SupOfEq(v: J) ensures SupOf(v) == SSupOf(v) { }
lemma CtrlTextEq(v: Opt<J>) ensures CtrlText(v) == SCtrlOf(v) { }
lemma TriRejEq(v: Opt<J>, where: seq<int>) ensures TriRej(v, where) == STriRej(v, where) { RTriEq(); if v.Some? { SupOfEq(v.v); } }
lemma CatRejEq(xs: seq<J>, i: nat) ensures CatRej(xs, i) == SCatRej(xs, i) decreases |xs| {
  reveal SCatRej();
  if |xs| > 0 {
    var e := U("data_categories[") + IntText(i) + U("].export_exists");
    var f := U("data_categories[") + IntText(i) + U("].format_open");
    DecEq(i);
    TriRejEq(Get(Some(xs[0]), U("export_exists")), e);
    TriRejEq(Get(Some(xs[0]), U("format_open")), f);
    CatRejEq(xs[1..], i + 1);
  }
}
lemma CompRejEq(xs: seq<J>, i: nat) ensures CompRej(xs, i) == SCompRej(xs, i) decreases |xs| {
  reveal SCompRej();
  if |xs| > 0 {
    CtrlTextEq(Get(Some(xs[0]), U("controlled_by")));
    RCtrlEq(); DecEq(i);
    CompRejEq(xs[1..], i + 1);
  }
}
lemma DepRejEq(xs: seq<J>, i: nat) ensures DepRej(xs, i) == SDepRej(xs, i) decreases |xs| {
  reveal SDepRej();
  if |xs| > 0 {
    var s := U("dependencies[") + IntText(i) + U("].single_supplier");
    var b := U("dependencies[") + IntText(i) + U("].substitutable");
    DecEq(i);
    TriRejEq(Get(Some(xs[0]), U("single_supplier")), s);
    TriRejEq(Get(Some(xs[0]), U("substitutable")), b);
    DepRejEq(xs[1..], i + 1);
  }
}
lemma GExcFull(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> o.exc == SExcCats(o.cats, 0) + SExcCats(o.cats, 1) + SExcCats(o.cats, 2) + (if o.cop == TTrue && o.declc > 0 && o.opc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but all ") + SDec(o.declc) + U(" definitively-declared components are supplier-controlled"))] else if o.cop == TTrue && o.declc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but no component control was declared to support or refute the claim"))] else []) + (if o.undc > 0 then [Exc(U("components"), U("declared_components"), SDec(o.undc) + U(" declared component") + SPlural(o.undc, [], U("s")) + U(" with control not stated"))] else []) + SExcDeps(o.deps) + (if o.escrow == TFalse then [Exc(U("escrow"), U("escrow_arrangements"), U("declared: no escrow arrangement"))] else if o.escrow == TUnd then [Exc(U("escrow"), U("escrow_arrangements"), U("escrow arrangement not declared"))] else []) + (if o.notice.None? then [Exc(U("transition"), U("notice_period_days"), U("notice period not declared"))] else []) + (if o.ta.None? then [Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))] else [])
{
  reveal Compute();
  if Sup_(pp) {
    var cs := Cats(CatsIn(pp));
    SExcCatsEq(cs, U("STRANDED"), U("STRANDED"), 0);
    SExcCatsEq(cs, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT"), 1);
    SExcCatsEq(cs, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"), 2);
    SExcDepsEq(Deps(DepsIn(pp)));
    PluralEq(Compute(pp).undc, [], U("s"));
    DecEq(Compute(pp).declc); DecEq(Compute(pp).undc);
  }
}
lemma GRej(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> o.rej == STriRej(Get(pp, U("contractual_operator")), U("contractual_operator")) + SCatRej(CatsIn(pp), 0) + SCompRej(CompsIn(pp), 0) + SDepRej(DepsIn(pp), 0) + STriRej(Get(Get(pp, U("escrow_arrangements")), U("exists")), U("escrow_arrangements.exists")) + SNoticeRej(pp)
{
  reveal Compute();
  if Sup_(pp) {
    CatRejEq(CatsIn(pp), 0);
    CompRejEq(CompsIn(pp), 0);
    DepRejEq(DepsIn(pp), 0);
    TriRejEq(Get(pp, U("contractual_operator")), U("contractual_operator"));
    TriRejEq(Get(Get(pp, U("escrow_arrangements")), U("exists")), U("escrow_arrangements.exists"));
    RNumEq();
    var nv := Get(pp, U("notice_period_days"));
    if nv.Some? && nv.v.JNum? { }
  }
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.Unsupported? <==> !Sup_(pp)
  ensures o.Out? ==> o.cop == STri(Get(pp, U("contractual_operator"))) && o.escrow == STri(Get(Get(pp, U("escrow_arrangements")), U("exists")))
  ensures o.Out? ==> (o.asOf.Some? <==> Get(pp, U("as_of")).Some? && Get(pp, U("as_of")).v.JStr? && SDate(Get(pp, U("as_of")).v.s)) && (o.asOf.Some? ==> Get(pp, U("as_of")) == Some(JStr(o.asOf.v)))
  ensures o.Out? ==> (o.notice.Some? <==> Get(pp, U("notice_period_days")).Some? && Get(pp, U("notice_period_days")).v.JNum? && Get(pp, U("notice_period_days")).v.r >= 0.0) && o.noticeDecl == o.notice.Some?
  ensures o.Out? && o.notice.Some? ==> o.notice.v as real <= Get(pp, U("notice_period_days")).v.r < o.notice.v as real + 1.0
  ensures o.Out? ==> o.taDecl == o.ta.Some? && (o.ta.Some? ==> Trimmed(o.ta.v)) && (o.edesc.Some? ==> Trimmed(o.edesc.v))
  ensures o.Out? ==> forall j :: 0 <= j < |o.rej| ==> o.rej[j].reason in {U("expected boolean true/false or absent (undeclared)"), U("expected 'operator' or 'supplier'"), U("expected a non-negative number")}
  ensures o.Out? && o.notice.None? && Get(pp, U("notice_period_days")).Some? && !Get(pp, U("notice_period_days")).v.JNull? ==> o.rej != [] && o.rej[|o.rej| - 1] == Rej(U("notice_period_days"), U("expected a non-negative number"), SValue(Get(pp, U("notice_period_days")).v))
  ensures o.Out? ==> |o.cats| == |CatsIn(pp)| && o.catCount == |o.cats|
  ensures o.Out? ==> forall k :: 0 <= k < |o.cats| ==> o.cats[k].exists_ == STri(Get(Some(CatsIn(pp)[k]), U("export_exists"))) && o.cats[k].fopen == STri(Get(Some(CatsIn(pp)[k]), U("format_open")))
  ensures o.Out? ==> forall k :: 0 <= k < |o.cats| ==> o.cats[k].name == (if NES(Get(Some(CatsIn(pp)[k]), U("category"))).Some? then NES(Get(Some(CatsIn(pp)[k]), U("category"))).v else U("UNLABELLED-") + SDec(k + 1))
  ensures o.Out? ==> forall k :: 0 <= k < |o.cats| ==> (o.cats[k].verdict == U("UNDECLARED") <==> o.cats[k].exists_ == TUnd) && (o.cats[k].verdict == U("STRANDED") <==> o.cats[k].exists_ == TFalse) && (o.cats[k].verdict == U("PORTABLE") <==> o.cats[k].exists_ == TTrue && o.cats[k].fopen == TTrue) && (o.cats[k].verdict == U("PORTABLE_PROPRIETARY_FORMAT") <==> o.cats[k].exists_ == TTrue && o.cats[k].fopen == TFalse)
  ensures o.Out? ==> o.stranded == SFilt(o.cats, U("STRANDED"), U("STRANDED")) && o.prop == SFilt(o.cats, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT")) && o.undecl == SFilt(o.cats, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"))
  ensures o.Out? ==> o.strandedCount == |o.stranded| && (o.portable <==> o.stranded == [])
  ensures o.Out? ==> |o.comps| == |CompsIn(pp)| && forall k :: 0 <= k < |o.comps| ==> o.comps[k].ctrl in {U("operator"), U("supplier"), U("undeclared")}
  ensures o.Out? ==> forall k :: 0 <= k < |o.comps| ==> (o.comps[k].ctrl == U("operator") <==> NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).Some? && CaseEq(NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).v, U("operator")))
  ensures o.Out? ==> forall k :: 0 <= k < |o.comps| ==> (o.comps[k].ctrl == U("supplier") <==> NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).Some? && CaseEq(NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).v, U("supplier")))
  ensures o.Out? ==> o.opc == SCount(o.comps, U("operator")) && o.supc == SCount(o.comps, U("supplier")) && o.undc == SCount(o.comps, U("undeclared"))
  ensures o.Out? ==> o.declc == o.opc + o.supc && o.opc + o.supc + o.undc == |o.comps|
  ensures o.Out? ==> o.ratio == (if o.declc > 0 then SDec(o.opc) + [47] + SDec(o.declc) else U("undeclared"))
  ensures o.Out? ==> (o.claimUnsup <==> o.cop == TTrue && o.declc > 0 && o.opc == 0)
  ensures o.Out? ==> |o.deps| == |DepsIn(pp)| && forall k :: 0 <= k < |o.deps| ==> o.deps[k].single == STri(Get(Some(DepsIn(pp)[k]), U("single_supplier"))) && o.deps[k].subst == STri(Get(Some(DepsIn(pp)[k]), U("substitutable")))
  ensures o.Out? ==> o.ssns == SNoSub(o.deps)
  ensures o.Out? ==> |o.exc| == |o.stranded| + |o.prop| + |o.undecl| + (if o.cop == TTrue && (o.declc == 0 || o.opc == 0) then 1 else 0) + (if o.undc > 0 then 1 else 0) + |o.ssns| + (if o.escrow == TTrue then 0 else 1) + (if o.notice.None? then 1 else 0) + (if o.ta.None? then 1 else 0)
  ensures o.Out? ==> seq(|o.exc|, k requires 0 <= k < |o.exc| => o.exc[k].area) == seq(|o.stranded| + |o.prop| + |o.undecl|, k requires 0 <= k < |o.stranded| + |o.prop| + |o.undecl| => U("data_category")) + (if o.cop == TTrue && (o.declc == 0 || o.opc == 0) then [U("operator_claim")] else []) + (if o.undc > 0 then [U("components")] else []) + seq(|o.ssns|, k requires 0 <= k < |o.ssns| => U("dependency")) + (if o.escrow == TTrue then [] else [U("escrow")]) + (if o.notice.None? then [U("transition")] else []) + (if o.ta.None? then [U("transition")] else [])
  ensures o.Out? ==> forall k :: 0 <= k < |o.stranded| ==> o.exc[k] == Exc(U("data_category"), o.stranded[k].name, U("declared no export path -- stranded"))
  ensures o.Out? && o.ta.None? ==> o.exc[|o.exc| - 1] == Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))
  ensures o.Out? ==> |o.rationale| == 5 + (if o.claimUnsup then 1 else 0) + (if o.ssns != [] then 1 else 0) && o.rationale[|o.rationale| - 1] == U("This evaluates the declared exit posture only. It does not audit a supplier, rate a vendor, or opine on contract enforceability.")
  ensures o.Out? ==> (o.rationale[1] == U("No stranded categories declared.") <==> o.portable)
  ensures o.Out? ==> o.rej == STriRej(Get(pp, U("contractual_operator")), U("contractual_operator")) + SCatRej(CatsIn(pp), 0) + SCompRej(CompsIn(pp), 0) + SDepRej(DepsIn(pp), 0) + STriRej(Get(Get(pp, U("escrow_arrangements")), U("exists")), U("escrow_arrangements.exists")) + SNoticeRej(pp)
  ensures o.Out? ==> o.exc == SExcCats(o.cats, 0) + SExcCats(o.cats, 1) + SExcCats(o.cats, 2) + (if o.cop == TTrue && o.declc > 0 && o.opc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but all ") + SDec(o.declc) + U(" definitively-declared components are supplier-controlled"))] else if o.cop == TTrue && o.declc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but no component control was declared to support or refute the claim"))] else []) + (if o.undc > 0 then [Exc(U("components"), U("declared_components"), SDec(o.undc) + U(" declared component") + SPlural(o.undc, [], U("s")) + U(" with control not stated"))] else []) + SExcDeps(o.deps) + (if o.escrow == TFalse then [Exc(U("escrow"), U("escrow_arrangements"), U("declared: no escrow arrangement"))] else if o.escrow == TUnd then [Exc(U("escrow"), U("escrow_arrangements"), U("escrow arrangement not declared"))] else []) + (if o.notice.None? then [Exc(U("transition"), U("notice_period_days"), U("notice period not declared"))] else []) + (if o.ta.None? then [Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))] else [])
{
  o := Compute(pp);
  GTop(pp); GCats(pp); GComps1(pp); GComps2(pp); GDeps(pp); GExcHeadTail(pp); GExcAreas(pp); GRat(pp); GExcFull(pp); GRej(pp);
}
method TwinComputeFull(pp: Opt<J>) returns (o: Out) {
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt<J>) {
  var o := TwinCompute(pp);
  assert o.Unsupported? <==> !Sup_(pp);
  assert o.Out? ==> o.cop == STri(Get(pp, U("contractual_operator"))) && o.escrow == STri(Get(Get(pp, U("escrow_arrangements")), U("exists")));
  assert o.Out? ==> (o.asOf.Some? <==> Get(pp, U("as_of")).Some? && Get(pp, U("as_of")).v.JStr? && SDate(Get(pp, U("as_of")).v.s)) && (o.asOf.Some? ==> Get(pp, U("as_of")) == Some(JStr(o.asOf.v)));
  assert o.Out? ==> (o.notice.Some? <==> Get(pp, U("notice_period_days")).Some? && Get(pp, U("notice_period_days")).v.JNum? && Get(pp, U("notice_period_days")).v.r >= 0.0) && o.noticeDecl == o.notice.Some?;
  assert o.Out? && o.notice.Some? ==> o.notice.v as real <= Get(pp, U("notice_period_days")).v.r < o.notice.v as real + 1.0;
  assert o.Out? ==> o.taDecl == o.ta.Some? && (o.ta.Some? ==> Trimmed(o.ta.v)) && (o.edesc.Some? ==> Trimmed(o.edesc.v));
  assert o.Out? ==> forall j :: 0 <= j < |o.rej| ==> o.rej[j].reason in {U("expected boolean true/false or absent (undeclared)"), U("expected 'operator' or 'supplier'"), U("expected a non-negative number")};
  assert o.Out? && o.notice.None? && Get(pp, U("notice_period_days")).Some? && !Get(pp, U("notice_period_days")).v.JNull? ==> o.rej != [] && o.rej[|o.rej| - 1] == Rej(U("notice_period_days"), U("expected a non-negative number"), SValue(Get(pp, U("notice_period_days")).v));
  assert o.Out? ==> |o.cats| == |CatsIn(pp)| && o.catCount == |o.cats|;
  assert o.Out? ==> forall k :: 0 <= k < |o.cats| ==> o.cats[k].exists_ == STri(Get(Some(CatsIn(pp)[k]), U("export_exists"))) && o.cats[k].fopen == STri(Get(Some(CatsIn(pp)[k]), U("format_open")));
  assert o.Out? ==> forall k :: 0 <= k < |o.cats| ==> o.cats[k].name == (if NES(Get(Some(CatsIn(pp)[k]), U("category"))).Some? then NES(Get(Some(CatsIn(pp)[k]), U("category"))).v else U("UNLABELLED-") + SDec(k + 1));
  assert o.Out? ==> forall k :: 0 <= k < |o.cats| ==> (o.cats[k].verdict == U("UNDECLARED") <==> o.cats[k].exists_ == TUnd) && (o.cats[k].verdict == U("STRANDED") <==> o.cats[k].exists_ == TFalse) && (o.cats[k].verdict == U("PORTABLE") <==> o.cats[k].exists_ == TTrue && o.cats[k].fopen == TTrue) && (o.cats[k].verdict == U("PORTABLE_PROPRIETARY_FORMAT") <==> o.cats[k].exists_ == TTrue && o.cats[k].fopen == TFalse);
  assert o.Out? ==> o.stranded == SFilt(o.cats, U("STRANDED"), U("STRANDED")) && o.prop == SFilt(o.cats, U("PORTABLE_PROPRIETARY_FORMAT"), U("PORTABLE_PROPRIETARY_FORMAT")) && o.undecl == SFilt(o.cats, U("UNDECLARED"), U("PORTABLE_FORMAT_UNDECLARED"));
  assert o.Out? ==> o.strandedCount == |o.stranded| && (o.portable <==> o.stranded == []);
  assert o.Out? ==> |o.comps| == |CompsIn(pp)| && forall k :: 0 <= k < |o.comps| ==> o.comps[k].ctrl in {U("operator"), U("supplier"), U("undeclared")};
  assert o.Out? ==> forall k :: 0 <= k < |o.comps| ==> (o.comps[k].ctrl == U("operator") <==> NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).Some? && CaseEq(NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).v, U("operator")));
  assert o.Out? ==> forall k :: 0 <= k < |o.comps| ==> (o.comps[k].ctrl == U("supplier") <==> NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).Some? && CaseEq(NES(Get(Some(CompsIn(pp)[k]), U("controlled_by"))).v, U("supplier")));
  assert o.Out? ==> o.opc == SCount(o.comps, U("operator")) && o.supc == SCount(o.comps, U("supplier")) && o.undc == SCount(o.comps, U("undeclared"));
  assert o.Out? ==> o.declc == o.opc + o.supc && o.opc + o.supc + o.undc == |o.comps|;
  assert o.Out? ==> o.ratio == (if o.declc > 0 then SDec(o.opc) + [47] + SDec(o.declc) else U("undeclared"));
  assert o.Out? ==> (o.claimUnsup <==> o.cop == TTrue && o.declc > 0 && o.opc == 0);
  assert o.Out? ==> |o.deps| == |DepsIn(pp)| && forall k :: 0 <= k < |o.deps| ==> o.deps[k].single == STri(Get(Some(DepsIn(pp)[k]), U("single_supplier"))) && o.deps[k].subst == STri(Get(Some(DepsIn(pp)[k]), U("substitutable")));
  assert o.Out? ==> o.ssns == SNoSub(o.deps);
  assert o.Out? ==> |o.exc| == |o.stranded| + |o.prop| + |o.undecl| + (if o.cop == TTrue && (o.declc == 0 || o.opc == 0) then 1 else 0) + (if o.undc > 0 then 1 else 0) + |o.ssns| + (if o.escrow == TTrue then 0 else 1) + (if o.notice.None? then 1 else 0) + (if o.ta.None? then 1 else 0);
  assert o.Out? ==> seq(|o.exc|, k requires 0 <= k < |o.exc| => o.exc[k].area) == seq(|o.stranded| + |o.prop| + |o.undecl|, k requires 0 <= k < |o.stranded| + |o.prop| + |o.undecl| => U("data_category")) + (if o.cop == TTrue && (o.declc == 0 || o.opc == 0) then [U("operator_claim")] else []) + (if o.undc > 0 then [U("components")] else []) + seq(|o.ssns|, k requires 0 <= k < |o.ssns| => U("dependency")) + (if o.escrow == TTrue then [] else [U("escrow")]) + (if o.notice.None? then [U("transition")] else []) + (if o.ta.None? then [U("transition")] else []);
  assert o.Out? ==> forall k :: 0 <= k < |o.stranded| ==> o.exc[k] == Exc(U("data_category"), o.stranded[k].name, U("declared no export path -- stranded"));
  assert o.Out? && o.ta.None? ==> o.exc[|o.exc| - 1] == Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"));
  assert o.Out? ==> |o.rationale| == 5 + (if o.claimUnsup then 1 else 0) + (if o.ssns != [] then 1 else 0) && o.rationale[|o.rationale| - 1] == U("This evaluates the declared exit posture only. It does not audit a supplier, rate a vendor, or opine on contract enforceability.");
  assert o.Out? ==> (o.rationale[1] == U("No stranded categories declared.") <==> o.portable);
  assert o.Out? ==> o.rej == STriRej(Get(pp, U("contractual_operator")), U("contractual_operator")) + SCatRej(CatsIn(pp), 0) + SCompRej(CompsIn(pp), 0) + SDepRej(DepsIn(pp), 0) + STriRej(Get(Get(pp, U("escrow_arrangements")), U("exists")), U("escrow_arrangements.exists")) + SNoticeRej(pp);
  assert o.Out? ==> o.exc == SExcCats(o.cats, 0) + SExcCats(o.cats, 1) + SExcCats(o.cats, 2) + (if o.cop == TTrue && o.declc > 0 && o.opc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but all ") + SDec(o.declc) + U(" definitively-declared components are supplier-controlled"))] else if o.cop == TTrue && o.declc == 0 then [Exc(U("operator_claim"), U("contractual_operator"), U("declared the contractual operator, but no component control was declared to support or refute the claim"))] else []) + (if o.undc > 0 then [Exc(U("components"), U("declared_components"), SDec(o.undc) + U(" declared component") + SPlural(o.undc, [], U("s")) + U(" with control not stated"))] else []) + SExcDeps(o.deps) + (if o.escrow == TFalse then [Exc(U("escrow"), U("escrow_arrangements"), U("declared: no escrow arrangement"))] else if o.escrow == TUnd then [Exc(U("escrow"), U("escrow_arrangements"), U("escrow arrangement not declared"))] else []) + (if o.notice.None? then [Exc(U("transition"), U("notice_period_days"), U("notice period not declared"))] else []) + (if o.ta.None? then [Exc(U("transition"), U("transition_assistance_terms"), U("transition-assistance terms not declared"))] else []);
}

// ================= witness lemmas
lemma WitnessCategory()
  ensures CatOf(JObj([(U("export_exists"), JBool(true)), (U("format_open"), JBool(false)), (U("category"), JStr(U("  "))), (U("last_successful_export"), JStr(U("2026-07-31")))]), 2)
    == Cat(U("UNLABELLED-3"), TTrue, None, TFalse, None, Some(U("2026-07-31")), U("PORTABLE_PROPRIETARY_FORMAT"))
{ assert IntText(3) == [51]; }
lemma WitnessControl()
  ensures CompOf(JObj([(U("controlled_by"), JStr(U(" OpErAtOr ")))]), 0).ctrl == U("operator")
  ensures CompRej([JObj([(U("controlled_by"), JStr(U("Vendor")))])], 4) == [Rej(U("declared_components[4].controlled_by"), U("expected 'operator' or 'supplier'"), SText(U("vendor")))]
{
  assert Trim(U(" OpErAtOr ")) == U("OpErAtOr") by { assert TrimL(U(" OpErAtOr ")) == U("OpErAtOr "); assert TrimR(U("OpErAtOr ")) == U("OpErAtOr"); }
  assert Lower(U("OpErAtOr")) == U("operator");
  assert TrimL(U("Vendor")) == U("Vendor"); assert TrimR(U("Vendor")) == U("Vendor"); assert Trim(U("Vendor")) == U("Vendor"); assert Lower(U("Vendor")) == U("vendor"); assert IntText(4) == [52];
  assert U("vendor") != U("operator") && U("vendor") != U("supplier");
  assert U("declared_components[") + [52] + U("].controlled_by") == U("declared_components[4].controlled_by");
  var xs := [JObj([(U("controlled_by"), JStr(U("Vendor")))])];
  assert xs[1..] == [];
  assert CtrlText(Get(Some(xs[0]), U("controlled_by"))) == Some(U("vendor"));
}
lemma WitnessCounts() ensures IntText(120) == U("120") && Plural(1, U("y"), U("ies")) == U("y") && Plural(0, U("y"), U("ies")) == U("ies") { }
