// Target: art-839-statement-footing-crossfoot
// Model of compute(pp): refusal walk (unknown keys, id format, account-number
// lookalikes), validation flags in kernel order, footing, cross-footing, note
// ties against the declared tolerance, completeness and unreferenced lines.
// The driver only converts JS values into these types and shapes output.

datatype IntVal = IntNum(v: int) | IntStr(s: string) | NotInt
datatype Id = S(s: string) | NS
datatype List<T> = Nullish | NotArray | Arr(items: seq<T>)
datatype Member = Member(isObj: bool, keys: seq<string>, id: Id, sign: int)
datatype Line = Line(isObj: bool, keys: seq<string>, id: Id, section: Id, role: Id, amounts: List<IntVal>)
datatype TotRel = TotRel(isObj: bool, keys: seq<string>, total: Id, members: List<Member>)
datatype CrossRel = CrossRel(isObj: bool, keys: seq<string>, line: Id, totalCol: Id, members: List<Id>)
datatype NoteRef = NoteRef(isObj: bool, keys: seq<string>, id: Id, line: Id, col: Id, noted: IntVal)
datatype Input = Input(keys: seq<string>, columns: List<Id>, lines: List<Line>, totals: List<TotRel>,
  crosses: List<CrossRel>, notes: List<NoteRef>, tol: IntVal, sign: Id)

datatype MaybeInt = NoInt | JustInt(n: int)
datatype MaybeStr = NoStr | JustStr(s: string)
datatype Mem = Mem(id: string, sign: int)
datatype LineRec = LineRec(id: string, section: string, role: string, amts: seq<int>)
datatype TRec = TRec(total: string, members: seq<Mem>)
datatype CRec = CRec(line: string, cols: seq<string>, totalCol: string)
datatype NRec = NRec(id: string, noted: int, line: string, col: string)
datatype State = State(flags: seq<string>, cols: seq<string>, lines: seq<LineRec>, refd: seq<string>,
  totals: seq<TRec>, seenTotals: seq<string>, crosses: seq<CRec>, notes: seq<NRec>, seenNotes: seq<string>)
datatype FBreak = FBreak(total: string, column: string, expected: int, stated: int, diff: int)
datatype CBreak = CBreak(line: string, totalColumn: string, expected: int, stated: int, diff: int)
datatype NBreak = NBreak(note: string, line: string, column: string, noted: int, stated: int, diff: int)
datatype Unref = Unref(line: string, section: string)
datatype Out = Out(verdict: string, refusal: MaybeStr, sign: MaybeStr, tol: MaybeInt, cols: seq<string>,
  footingChecked: int, crossChecked: int, noteChecked: int,
  footing: seq<FBreak>, crossfoot: seq<CBreak>, noteBreaks: seq<NBreak>, unref: seq<Unref>, warnings: seq<string>)

const MAX_MINOR: int := 10000000000000
const MAX_SAFE: int := 9007199254740991

// ---- integers ----

predicate IsDigit(c: char) { '0' <= c <= '9' }
predicate AllDigits(s: string) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }

function DigitVal(c: char): int
  requires IsDigit(c)
{ c as int - '0' as int }

function Digits(s: string): int
  requires AllDigits(s)
  decreases |s|
{
  if |s| == 0 then 0 else Digits(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1])
}

function ParseStr(s: string): MaybeInt {
  var neg := |s| > 0 && s[0] == '-';
  var body := if neg then s[1..] else s;
  if 1 <= |body| <= 20 && AllDigits(body) then JustInt(if neg then -Digits(body) else Digits(body)) else NoInt
}

function ToInt(v: IntVal): MaybeInt {
  match v
  case IntNum(n) => if -MAX_SAFE <= n <= MAX_SAFE then JustInt(n) else NoInt
  case IntStr(s) => ParseStr(s)
  case NotInt => NoInt
}

function Abs(x: int): int { if x < 0 then -x else x }

// ---- refusal walk ----

predicate IsLower(c: char) { 'a' <= c <= 'z' }
predicate IdChar(c: char) { IsLower(c) || IsDigit(c) || c == '_' || c == '-' }

predicate RunAt(s: string, i: int) { 0 <= i <= |s| - 8 && forall j :: i <= j < i + 8 ==> IsDigit(s[j]) }
predicate AccountRun(s: string) { exists i {:trigger RunAt(s, i)} :: 0 <= i <= |s| - 8 && RunAt(s, i) }

predicate IbanLike(s: string) {
  |s| >= 14 && IsLower(s[0]) && IsLower(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && forall i :: 4 <= i < |s| ==> IdChar(s[i])
}

predicate IdFormat(s: string) {
  1 <= |s| <= 32 && (IsLower(s[0]) || IsDigit(s[0])) && forall i :: 1 <= i < |s| ==> IdChar(s[i])
}

function IdRefusal(id: Id): string {
  if !id.S? then ""
  else if AccountRun(id.s) || IbanLike(id.s) then "ACCOUNT_NUMBER_LOOKALIKE_REFUSED"
  else if !IdFormat(id.s) then "ID_FORMAT_REFUSED"
  else ""
}

function First(a: string, b: string): string { if a != "" then a else b }

const TOP_KEYS: seq<string> := ["columns", "lines", "total_relations", "crossfoot_relations", "note_refs", "tolerance_minor", "sign_convention"]
const LINE_KEYS: seq<string> := ["line_id", "section_id", "role", "amounts_minor"]
const TOTAL_REL_KEYS: seq<string> := ["total_line_id", "members"]
const MEMBER_KEYS: seq<string> := ["line_id", "sign"]
const CROSS_REL_KEYS: seq<string> := ["line_id", "member_column_ids", "total_column_id"]
const NOTE_KEYS: seq<string> := ["note_id", "noted_amount_minor", "line_id", "column_id"]

function KeyRefusal(isObj: bool, keys: seq<string>, allowed: seq<string>): string {
  if isObj && exists i :: 0 <= i < |keys| && keys[i] !in allowed then "FREE_TEXT_FIELD_REFUSED" else ""
}

function Items<T>(l: List<T>): seq<T> { if l.Arr? then l.items else [] }

function ScanIds(ids: seq<Id>): string
  decreases |ids|
{
  if |ids| == 0 then "" else First(IdRefusal(ids[0]), ScanIds(ids[1..]))
}

function ScanLine(l: Line): string {
  First(KeyRefusal(l.isObj, l.keys, LINE_KEYS), if l.isObj then First(IdRefusal(l.id), IdRefusal(l.section)) else "")
}

function ScanLines(ls: seq<Line>): string
  decreases |ls|
{
  if |ls| == 0 then "" else First(ScanLine(ls[0]), ScanLines(ls[1..]))
}

function ScanMembers(ms: seq<Member>): string
  decreases |ms|
{
  if |ms| == 0 then ""
  else First(First(KeyRefusal(ms[0].isObj, ms[0].keys, MEMBER_KEYS), if ms[0].isObj then IdRefusal(ms[0].id) else ""), ScanMembers(ms[1..]))
}

function ScanTotals(rs: seq<TotRel>): string
  decreases |rs|
{
  if |rs| == 0 then ""
  else
    var r := rs[0];
    First(First(KeyRefusal(r.isObj, r.keys, TOTAL_REL_KEYS), if r.isObj then First(IdRefusal(r.total), ScanMembers(Items(r.members))) else ""), ScanTotals(rs[1..]))
}

function ScanCrosses(rs: seq<CrossRel>): string
  decreases |rs|
{
  if |rs| == 0 then ""
  else
    var r := rs[0];
    First(First(KeyRefusal(r.isObj, r.keys, CROSS_REL_KEYS), if r.isObj then First(First(IdRefusal(r.line), IdRefusal(r.totalCol)), ScanIds(Items(r.members))) else ""), ScanCrosses(rs[1..]))
}

function ScanNotes(ns: seq<NoteRef>): string
  decreases |ns|
{
  if |ns| == 0 then ""
  else
    var n := ns[0];
    First(First(KeyRefusal(n.isObj, n.keys, NOTE_KEYS), if n.isObj then First(First(IdRefusal(n.id), IdRefusal(n.line)), IdRefusal(n.col)) else ""), ScanNotes(ns[1..]))
}

opaque function RefusalScan(x: Input): string {
  First(KeyRefusal(true, x.keys, TOP_KEYS),
  First(ScanIds(Items(x.columns)),
  First(ScanLines(Items(x.lines)),
  First(ScanTotals(Items(x.totals)),
  First(ScanCrosses(Items(x.crosses)),
  ScanNotes(Items(x.notes)))))))
}

// ---- validation ----

function AddFlag(fl: seq<string>, f: string): seq<string> { if f in fl then fl else fl + [f] }
function AddIf(c: bool, fl: seq<string>, f: string): seq<string> { if c then AddFlag(fl, f) else fl }
function F(st: State, f: string): State { st.(flags := AddFlag(st.flags, f)) }
function FIf(c: bool, st: State, f: string): State { if c then F(st, f) else st }

predicate SignValid(s: Id) { s.S? && (s.s == "signed" || s.s == "magnitude") }
predicate RoleValid(r: Id) { r.S? && (r.s == "detail" || r.s == "subtotal" || r.s == "total") }

function HasLine(ls: seq<LineRec>, id: string): bool {
  exists i :: 0 <= i < |ls| && ls[i].id == id
}

function Find(ls: seq<LineRec>, id: string): LineRec
  decreases |ls|
{
  if |ls| == 0 then LineRec("", "", "", []) else if ls[0].id == id then ls[0] else Find(ls[1..], id)
}

function VCols(st: State, cs: seq<Id>): State
  decreases |cs|
{
  if |cs| == 0 then st
  else
    var c := cs[0];
    var st1 := if !c.S? then F(st, "COLUMN_ID_INVALID")
      else if c.s in st.cols then F(st, "DUPLICATE_COLUMN_ID")
      else st.(cols := st.cols + [c.s]);
    VCols(st1, cs[1..])
}

datatype Amts = Amts(flags: seq<string>, vals: seq<int>)

function VAmounts(acc: Amts, a: seq<IntVal>, magnitude: bool): Amts
  decreases |a|
{
  if |a| == 0 then acc
  else
    var v := ToInt(a[0]);
    var next := if v.NoInt? then Amts(AddFlag(acc.flags, "LINE_AMOUNT_INVALID"), acc.vals + [0])
      else if Abs(v.n) > MAX_MINOR then Amts(AddFlag(acc.flags, "LINE_AMOUNT_EXCEEDS_LIMIT"), acc.vals + [0])
      else Amts(AddIf(magnitude && v.n < 0, acc.flags, "NEGATIVE_AMOUNT_UNDER_MAGNITUDE_CONVENTION"), acc.vals + [v.n]);
    VAmounts(next, a[1..], magnitude)
}

function VLine(st: State, l: Line, magnitude: bool): State {
  if !l.isObj || !l.id.S? || !l.section.S? then F(st, "LINE_FIELD_INVALID")
  else if HasLine(st.lines, l.id.s) then F(st, "DUPLICATE_LINE_ID")
  else
    var st1 := FIf(!RoleValid(l.role), st, "LINE_ROLE_INVALID");
    var am := if !l.amounts.Arr? || |l.amounts.items| != |st1.cols| then Amts(AddFlag(st1.flags, "LINE_AMOUNTS_SHAPE_INVALID"), [])
      else VAmounts(Amts(st1.flags, []), l.amounts.items, magnitude);
    st1.(flags := am.flags, lines := st1.lines + [LineRec(l.id.s, l.section.s, if l.role.S? then l.role.s else "", am.vals)])
}

function VLines(st: State, ls: seq<Line>, magnitude: bool): State
  decreases |ls|
{
  if |ls| == 0 then st else VLines(VLine(st, ls[0], magnitude), ls[1..], magnitude)
}

datatype MAcc = MAcc(flags: seq<string>, refd: seq<string>, seen: seq<string>, members: seq<Mem>)

function VMembers(acc: MAcc, ms: seq<Member>, lines: seq<LineRec>, total: string): MAcc
  decreases |ms|
{
  if |ms| == 0 then acc
  else
    var m := ms[0];
    var next := if !m.isObj || !m.id.S? || (m.sign != 1 && m.sign != -1) then acc.(flags := AddFlag(acc.flags, "MEMBER_INVALID"))
      else if m.id.s in acc.seen || m.id.s == total then acc.(flags := AddFlag(acc.flags, "MEMBER_DUPLICATE_OR_SELF"))
      else
        var found := HasLine(lines, m.id.s);
        MAcc(AddIf(!found, acc.flags, "REFERENCED_ID_MISSING"), if found then acc.refd + [m.id.s] else acc.refd, acc.seen + [m.id.s], acc.members + [Mem(m.id.s, m.sign)]);
    VMembers(next, ms[1..], lines, total)
}

function VTotal(st: State, r: TotRel): State {
  if !r.isObj || !r.total.S? || !r.members.Arr? || |r.members.items| == 0 || |r.members.items| > 200 then F(st, "TOTAL_RELATION_INVALID")
  else
    var t := r.total.s;
    var st1 := FIf(t in st.seenTotals, st, "DUPLICATE_TOTAL_RELATION");
    var st2 := st1.(seenTotals := st1.seenTotals + [t]);
    var st3 := if !HasLine(st2.lines, t) then F(st2, "REFERENCED_ID_MISSING")
      else FIf(Find(st2.lines, t).role == "detail", st2.(refd := st2.refd + [t]), "TOTAL_LINE_ROLE_MISMATCH");
    var acc := VMembers(MAcc(st3.flags, st3.refd, [], []), r.members.items, st3.lines, t);
    st3.(flags := acc.flags, refd := acc.refd, totals := st3.totals + [TRec(t, acc.members)])
}

function VTotals(st: State, rs: seq<TotRel>): State
  decreases |rs|
{
  if |rs| == 0 then st else VTotals(VTotal(st, rs[0]), rs[1..])
}

datatype CAcc = CAcc(flags: seq<string>, seen: seq<string>, cols: seq<string>)

function VCrossMembers(acc: CAcc, ms: seq<Id>, cols: seq<string>, totalCol: string): CAcc
  decreases |ms|
{
  if |ms| == 0 then acc
  else
    var c := ms[0];
    var next := if !c.S? || c.s in acc.seen || c.s == totalCol then acc.(flags := AddFlag(acc.flags, "CROSSFOOT_MEMBER_INVALID"), cols := acc.cols + [if c.S? then c.s else ""])
      else CAcc(AddIf(c.s !in cols, acc.flags, "REFERENCED_ID_MISSING"), acc.seen + [c.s], acc.cols + [c.s]);
    VCrossMembers(next, ms[1..], cols, totalCol)
}

function VCross(st: State, r: CrossRel): State {
  if !r.isObj || !r.line.S? || !r.totalCol.S? || !r.members.Arr? || |r.members.items| == 0 || |r.members.items| > 8 then F(st, "CROSSFOOT_RELATION_INVALID")
  else
    var found := HasLine(st.lines, r.line.s);
    var st1 := if found then st.(refd := st.refd + [r.line.s]) else F(st, "REFERENCED_ID_MISSING");
    var st2 := FIf(r.totalCol.s !in st1.cols, st1, "REFERENCED_ID_MISSING");
    var acc := VCrossMembers(CAcc(st2.flags, [], []), r.members.items, st2.cols, r.totalCol.s);
    st2.(flags := acc.flags, crosses := st2.crosses + [CRec(r.line.s, acc.cols, r.totalCol.s)])
}

function VCrosses(st: State, rs: seq<CrossRel>): State
  decreases |rs|
{
  if |rs| == 0 then st else VCrosses(VCross(st, rs[0]), rs[1..])
}

function VNote(st: State, n: NoteRef): State {
  if !n.isObj || !n.id.S? || !n.line.S? || !n.col.S? then F(st, "NOTE_REF_INVALID")
  else
    var st1 := FIf(n.id.s in st.seenNotes, st, "DUPLICATE_NOTE_ID");
    var st2 := st1.(seenNotes := st1.seenNotes + [n.id.s]);
    var noted := ToInt(n.noted);
    var st3 := if noted.NoInt? then F(st2, "NOTE_AMOUNT_INVALID") else FIf(Abs(noted.n) > MAX_MINOR, st2, "NOTE_AMOUNT_EXCEEDS_LIMIT");
    var st4 := if HasLine(st3.lines, n.line.s) then st3.(refd := st3.refd + [n.line.s]) else F(st3, "REFERENCED_ID_MISSING");
    var st5 := FIf(n.col.s !in st4.cols, st4, "REFERENCED_ID_MISSING");
    st5.(notes := st5.notes + [NRec(n.id.s, if noted.JustInt? then noted.n else 0, n.line.s, n.col.s)])
}

function VNotes(st: State, ns: seq<NoteRef>): State
  decreases |ns|
{
  if |ns| == 0 then st else VNotes(VNote(st, ns[0]), ns[1..])
}

function VRules(x: Input): State {
  var st := State([], [], [], [], [], [], [], [], []);
  var tol := ToInt(x.tol);
  var st1 := if tol.JustInt? && tol.n > MAX_MINOR then F(st, "TOLERANCE_EXCEEDS_LIMIT")
    else FIf(tol.NoInt? || tol.n < 0, st, "TOLERANCE_INVALID_OR_MISSING");
  FIf(!SignValid(x.sign), st1, "SIGN_CONVENTION_INVALID_OR_MISSING")
}

opaque function Validate(x: Input): State {
  var magnitude := x.sign == S("magnitude");
  var s0 := VRules(x);
  var s1 := if !x.columns.Arr? || |x.columns.items| == 0 then F(s0, "COLUMNS_MISSING")
    else if |x.columns.items| > 8 then F(s0, "MAX_COLUMNS_EXCEEDED")
    else VCols(s0, x.columns.items);
  var s2 := if !x.lines.Arr? || |x.lines.items| == 0 then F(s1, "LINES_MISSING")
    else if |x.lines.items| > 200 then F(s1, "MAX_LINES_EXCEEDED")
    else VLines(s1, x.lines.items, magnitude);
  var s3 := if x.totals.Nullish? then s2
    else if !x.totals.Arr? || |x.totals.items| > 200 then F(s2, "TOTAL_RELATIONS_INVALID")
    else VTotals(s2, x.totals.items);
  var s4 := if x.crosses.Nullish? then s3
    else if !x.crosses.Arr? || |x.crosses.items| > 200 then F(s3, "CROSSFOOT_RELATIONS_INVALID")
    else VCrosses(s3, x.crosses.items);
  var s5 := if x.notes.Nullish? then s4
    else if !x.notes.Arr? || |x.notes.items| > 200 then F(s4, "NOTE_REFS_INVALID")
    else VNotes(s4, x.notes.items);
  FIf(|s5.totals| + |s5.crosses| + |s5.notes| == 0 && "LINES_MISSING" !in s5.flags, s5, "NO_RELATIONS_DECLARED")
}

// ---- checks ----

function Amt(lines: seq<LineRec>, id: string, i: int): int {
  var l := Find(lines, id);
  if 0 <= i < |l.amts| then l.amts[i] else 0
}

function ColIndex(cols: seq<string>, c: string): int
  decreases |cols|
{
  if |cols| == 0 then 0 else if cols[0] == c then 0 else 1 + ColIndex(cols[1..], c)
}

function MemberSum(lines: seq<LineRec>, ms: seq<Mem>, i: int): int
  decreases |ms|
{
  if |ms| == 0 then 0 else ms[0].sign * Amt(lines, ms[0].id, i) + MemberSum(lines, ms[1..], i)
}

function FootCols(st: State, r: TRec, tol: int, i: nat): seq<FBreak>
  requires i <= |st.cols|
  decreases |st.cols| - i
{
  if i == |st.cols| then []
  else
    var expected := MemberSum(st.lines, r.members, i);
    var stated := Amt(st.lines, r.total, i);
    (if Abs(stated - expected) > tol then [FBreak(r.total, st.cols[i], expected, stated, stated - expected)] else []) + FootCols(st, r, tol, i + 1)
}

opaque function FootAll(st: State, rs: seq<TRec>, tol: int): seq<FBreak>
  decreases |rs|
{
  if |rs| == 0 then [] else FootCols(st, rs[0], tol, 0) + FootAll(st, rs[1..], tol)
}

function ColSum(st: State, line: string, cs: seq<string>): int
  decreases |cs|
{
  if |cs| == 0 then 0 else Amt(st.lines, line, ColIndex(st.cols, cs[0])) + ColSum(st, line, cs[1..])
}

function CrossExpected(st: State, r: CRec): int { ColSum(st, r.line, r.cols) }
function CrossStated(st: State, r: CRec): int { Amt(st.lines, r.line, ColIndex(st.cols, r.totalCol)) }

opaque function CrossAll(st: State, rs: seq<CRec>, tol: int): seq<CBreak>
  decreases |rs|
{
  if |rs| == 0 then []
  else
    var e := CrossExpected(st, rs[0]);
    var s := CrossStated(st, rs[0]);
    (if Abs(s - e) > tol then [CBreak(rs[0].line, rs[0].totalCol, e, s, s - e)] else []) + CrossAll(st, rs[1..], tol)
}

function NoteStated(st: State, n: NRec): int { Amt(st.lines, n.line, ColIndex(st.cols, n.col)) }

opaque function NoteAll(st: State, ns: seq<NRec>, tol: int): seq<NBreak>
  decreases |ns|
{
  if |ns| == 0 then []
  else
    var s := NoteStated(st, ns[0]);
    (if Abs(ns[0].noted - s) > tol then [NBreak(ns[0].id, ns[0].line, ns[0].col, ns[0].noted, s, ns[0].noted - s)] else []) + NoteAll(st, ns[1..], tol)
}

predicate Footed(ts: seq<TRec>, id: string) { exists i :: 0 <= i < |ts| && ts[i].total == id }
predicate Unfooted(st: State, l: LineRec) { (l.role == "total" || l.role == "subtotal") && !Footed(st.totals, l.id) }
opaque predicate AnyUnfooted(st: State) { exists i :: 0 <= i < |st.lines| && Unfooted(st, st.lines[i]) }

opaque function UnrefOf(st: State, ls: seq<LineRec>): seq<Unref>
  decreases |ls|
{
  if |ls| == 0 then []
  else (if ls[0].id !in st.refd || Unfooted(st, ls[0]) then [Unref(ls[0].id, ls[0].section)] else []) + UnrefOf(st, ls[1..])
}

opaque predicate CrossMissing(st: State) { |st.cols| > 1 && |st.crosses| == 0 }

lemma FootColsBeyond(st: State, r: TRec, tol: int, i: nat)
  requires i <= |st.cols|
  ensures forall k {:trigger FootCols(st, r, tol, i)[k]} :: 0 <= k < |FootCols(st, r, tol, i)| ==> Abs(FootCols(st, r, tol, i)[k].diff) > tol && FootCols(st, r, tol, i)[k].diff == FootCols(st, r, tol, i)[k].stated - FootCols(st, r, tol, i)[k].expected
  decreases |st.cols| - i
{
  if i < |st.cols| {
    FootColsBeyond(st, r, tol, i + 1);
  }
}

lemma FootAllBeyond(st: State, rs: seq<TRec>, tol: int)
  ensures forall k {:trigger FootAll(st, rs, tol)[k]} :: 0 <= k < |FootAll(st, rs, tol)| ==> Abs(FootAll(st, rs, tol)[k].diff) > tol && FootAll(st, rs, tol)[k].diff == FootAll(st, rs, tol)[k].stated - FootAll(st, rs, tol)[k].expected
  decreases |rs|
{
  reveal FootAll();
  if |rs| > 0 {
    FootColsBeyond(st, rs[0], tol, 0);
    FootAllBeyond(st, rs[1..], tol);
  }
}

lemma CrossAllBeyond(st: State, rs: seq<CRec>, tol: int)
  ensures forall k {:trigger CrossAll(st, rs, tol)[k]} :: 0 <= k < |CrossAll(st, rs, tol)| ==> Abs(CrossAll(st, rs, tol)[k].diff) > tol && CrossAll(st, rs, tol)[k].diff == CrossAll(st, rs, tol)[k].stated - CrossAll(st, rs, tol)[k].expected
  decreases |rs|
{
  reveal CrossAll();
  if |rs| > 0 {
    CrossAllBeyond(st, rs[1..], tol);
  }
}

lemma NoteAllBeyond(st: State, ns: seq<NRec>, tol: int)
  ensures forall k {:trigger NoteAll(st, ns, tol)[k]} :: 0 <= k < |NoteAll(st, ns, tol)| ==> Abs(NoteAll(st, ns, tol)[k].diff) > tol && NoteAll(st, ns, tol)[k].diff == NoteAll(st, ns, tol)[k].noted - NoteAll(st, ns, tol)[k].stated
  decreases |ns|
{
  reveal NoteAll();
  if |ns| > 0 {
    NoteAllBeyond(st, ns[1..], tol);
  }
}

opaque function Flags(fb: bool, cb: bool, nb: bool, unref: bool, unfooted: bool, missing: bool, nothing: bool, indet: bool): seq<string> {
  (if fb then ["FOOTING_BREAK"] else []) +
  (if cb then ["CROSSFOOT_BREAK"] else []) +
  (if nb then ["NOTE_TIE_BREAK"] else []) +
  (if unref then ["UNREFERENCED_LINES"] else []) +
  (if unfooted then ["TOTAL_LINE_NOT_FOOTED"] else []) +
  (if missing then ["CROSSFOOT_NOT_DECLARED"] else []) +
  (if nothing then ["NOTHING_FOOTED"] else []) +
  (if indet then ["INDETERMINATE"] else [])
}

lemma FlagFacts(fb: bool, cb: bool, nb: bool, unref: bool, unfooted: bool, missing: bool, nothing: bool, indet: bool)
  ensures var w := Flags(fb, cb, nb, unref, unfooted, missing, nothing, indet);
    ("FOOTING_BREAK" in w <==> fb) && ("CROSSFOOT_BREAK" in w <==> cb) && ("NOTE_TIE_BREAK" in w <==> nb) && ("UNREFERENCED_LINES" in w <==> unref) &&
    ("TOTAL_LINE_NOT_FOOTED" in w <==> unfooted) && ("CROSSFOOT_NOT_DECLARED" in w <==> missing) && ("NOTHING_FOOTED" in w <==> nothing) && ("INDETERMINATE" in w <==> indet)
{
  reveal Flags();
}

predicate Refused(x: Input) { |RefusalScan(x)| > 0 }
predicate Invalid(x: Input) { !Refused(x) && |Validate(x).flags| > 0 }
predicate Checked(x: Input) { !Refused(x) && |Validate(x).flags| < 1 }

lemma ValidTol(x: Input)
  requires |Validate(x).flags| < 1
  ensures ToInt(x.tol).JustInt? && 0 <= ToInt(x.tol).n <= MAX_MINOR && SignValid(x.sign)
{
  if !(ToInt(x.tol).JustInt? && 0 <= ToInt(x.tol).n <= MAX_MINOR && SignValid(x.sign)) {
    RulesKept(x);
    assert false;
  }
}

predicate Grows(a: State, b: State) { |a.flags| <= |b.flags| }

lemma VColsGrows(st: State, cs: seq<Id>)
  ensures Grows(st, VCols(st, cs))
  decreases |cs|
{
  if |cs| > 0 {
    var c := cs[0];
    var st1 := if !c.S? then F(st, "COLUMN_ID_INVALID")
      else if c.s in st.cols then F(st, "DUPLICATE_COLUMN_ID")
      else st.(cols := st.cols + [c.s]);
    VColsGrows(st1, cs[1..]);
  }
}

lemma VAmountsGrows(acc: Amts, a: seq<IntVal>, magnitude: bool)
  ensures |acc.flags| <= |VAmounts(acc, a, magnitude).flags|
  decreases |a|
{
  if |a| > 0 {
    var v := ToInt(a[0]);
    var next := if v.NoInt? then Amts(AddFlag(acc.flags, "LINE_AMOUNT_INVALID"), acc.vals + [0])
      else if Abs(v.n) > MAX_MINOR then Amts(AddFlag(acc.flags, "LINE_AMOUNT_EXCEEDS_LIMIT"), acc.vals + [0])
      else Amts(AddIf(magnitude && v.n < 0, acc.flags, "NEGATIVE_AMOUNT_UNDER_MAGNITUDE_CONVENTION"), acc.vals + [v.n]);
    VAmountsGrows(next, a[1..], magnitude);
  }
}

lemma VLinesGrows(st: State, ls: seq<Line>, magnitude: bool)
  ensures Grows(st, VLines(st, ls, magnitude))
  decreases |ls|
{
  if |ls| > 0 {
    var l := ls[0];
    if l.isObj && l.id.S? && l.section.S? && !HasLine(st.lines, l.id.s) && l.amounts.Arr? {
      var st1 := FIf(!RoleValid(l.role), st, "LINE_ROLE_INVALID");
      VAmountsGrows(Amts(st1.flags, []), l.amounts.items, magnitude);
    }
    VLinesGrows(VLine(st, ls[0], magnitude), ls[1..], magnitude);
  }
}

lemma VMembersGrows(acc: MAcc, ms: seq<Member>, lines: seq<LineRec>, total: string)
  ensures |acc.flags| <= |VMembers(acc, ms, lines, total).flags|
  decreases |ms|
{
  if |ms| > 0 {
    var m := ms[0];
    var next := if !m.isObj || !m.id.S? || (m.sign != 1 && m.sign != -1) then acc.(flags := AddFlag(acc.flags, "MEMBER_INVALID"))
      else if m.id.s in acc.seen || m.id.s == total then acc.(flags := AddFlag(acc.flags, "MEMBER_DUPLICATE_OR_SELF"))
      else
        var found := HasLine(lines, m.id.s);
        MAcc(AddIf(!found, acc.flags, "REFERENCED_ID_MISSING"), if found then acc.refd + [m.id.s] else acc.refd, acc.seen + [m.id.s], acc.members + [Mem(m.id.s, m.sign)]);
    VMembersGrows(next, ms[1..], lines, total);
  }
}

lemma VTotalsGrows(st: State, rs: seq<TotRel>)
  ensures Grows(st, VTotals(st, rs))
  decreases |rs|
{
  if |rs| > 0 {
    var r := rs[0];
    if r.isObj && r.total.S? && r.members.Arr? && 0 < |r.members.items| <= 200 {
      var t := r.total.s;
      var st1 := FIf(t in st.seenTotals, st, "DUPLICATE_TOTAL_RELATION");
      var st2 := st1.(seenTotals := st1.seenTotals + [t]);
      var st3 := if !HasLine(st2.lines, t) then F(st2, "REFERENCED_ID_MISSING")
        else FIf(Find(st2.lines, t).role == "detail", st2.(refd := st2.refd + [t]), "TOTAL_LINE_ROLE_MISMATCH");
      VMembersGrows(MAcc(st3.flags, st3.refd, [], []), r.members.items, st3.lines, t);
    }
    VTotalsGrows(VTotal(st, rs[0]), rs[1..]);
  }
}

lemma VCrossMembersGrows(acc: CAcc, ms: seq<Id>, cols: seq<string>, totalCol: string)
  ensures |acc.flags| <= |VCrossMembers(acc, ms, cols, totalCol).flags|
  decreases |ms|
{
  if |ms| > 0 {
    var c := ms[0];
    var next := if !c.S? || c.s in acc.seen || c.s == totalCol then acc.(flags := AddFlag(acc.flags, "CROSSFOOT_MEMBER_INVALID"), cols := acc.cols + [if c.S? then c.s else ""])
      else CAcc(AddIf(c.s !in cols, acc.flags, "REFERENCED_ID_MISSING"), acc.seen + [c.s], acc.cols + [c.s]);
    VCrossMembersGrows(next, ms[1..], cols, totalCol);
  }
}

lemma VCrossesGrows(st: State, rs: seq<CrossRel>)
  ensures Grows(st, VCrosses(st, rs))
  decreases |rs|
{
  if |rs| > 0 {
    var r := rs[0];
    if r.isObj && r.line.S? && r.totalCol.S? && r.members.Arr? && 0 < |r.members.items| <= 8 {
      var found := HasLine(st.lines, r.line.s);
      var st1 := if found then st.(refd := st.refd + [r.line.s]) else F(st, "REFERENCED_ID_MISSING");
      var st2 := FIf(r.totalCol.s !in st1.cols, st1, "REFERENCED_ID_MISSING");
      VCrossMembersGrows(CAcc(st2.flags, [], []), r.members.items, st2.cols, r.totalCol.s);
    }
    VCrossesGrows(VCross(st, rs[0]), rs[1..]);
  }
}

lemma VNotesGrows(st: State, ns: seq<NoteRef>)
  ensures Grows(st, VNotes(st, ns))
  decreases |ns|
{
  if |ns| > 0 {
    VNotesGrows(VNote(st, ns[0]), ns[1..]);
  }
}

// The declared-rule flags survive every later pass, so a clean state had clean rules.
lemma RulesKept(x: Input)
  ensures |VRules(x).flags| <= |Validate(x).flags|
{
  reveal Validate();
  var magnitude := x.sign == S("magnitude");
  var s0 := VRules(x);
  if x.columns.Arr? && 0 < |x.columns.items| <= 8 {
    VColsGrows(s0, x.columns.items);
  }
  var s1 := if !x.columns.Arr? || |x.columns.items| == 0 then F(s0, "COLUMNS_MISSING")
    else if |x.columns.items| > 8 then F(s0, "MAX_COLUMNS_EXCEEDED")
    else VCols(s0, x.columns.items);
  if x.lines.Arr? && 0 < |x.lines.items| <= 200 {
    VLinesGrows(s1, x.lines.items, magnitude);
  }
  var s2 := if !x.lines.Arr? || |x.lines.items| == 0 then F(s1, "LINES_MISSING")
    else if |x.lines.items| > 200 then F(s1, "MAX_LINES_EXCEEDED")
    else VLines(s1, x.lines.items, magnitude);
  if x.totals.Arr? && |x.totals.items| <= 200 {
    VTotalsGrows(s2, x.totals.items);
  }
  var s3 := if x.totals.Nullish? then s2
    else if !x.totals.Arr? || |x.totals.items| > 200 then F(s2, "TOTAL_RELATIONS_INVALID")
    else VTotals(s2, x.totals.items);
  if x.crosses.Arr? && |x.crosses.items| <= 200 {
    VCrossesGrows(s3, x.crosses.items);
  }
  var s4 := if x.crosses.Nullish? then s3
    else if !x.crosses.Arr? || |x.crosses.items| > 200 then F(s3, "CROSSFOOT_RELATIONS_INVALID")
    else VCrosses(s3, x.crosses.items);
  if x.notes.Arr? && |x.notes.items| <= 200 {
    VNotesGrows(s4, x.notes.items);
  }
}

method TwinCompute(x: Input) returns (o: Out)
  ensures Refused(x) <==> o.verdict == "input_refused"
  ensures Refused(x) ==> o.refusal == JustStr(RefusalScan(x)) && o.warnings == ["INPUT_REFUSED"]
  ensures !Refused(x) ==> o.refusal == NoStr
  ensures SignValid(x.sign) ==> o.sign == JustStr(x.sign.s)
  ensures !SignValid(x.sign) ==> o.sign == NoStr
  ensures o.tol == ToInt(x.tol)
  ensures Invalid(x) ==> o.verdict == "indeterminate" && o.warnings == Validate(x).flags + ["INDETERMINATE"]
  ensures !Checked(x) ==> |o.cols| < 1 && o.footingChecked < 1 && o.crossChecked < 1 && o.noteChecked < 1
  ensures !Checked(x) ==> |o.footing| < 1 && |o.crossfoot| < 1 && |o.noteBreaks| < 1 && |o.unref| < 1
  ensures Checked(x) ==> o.tol.JustInt? && 0 <= o.tol.n <= MAX_MINOR && o.sign.JustStr?
  ensures Checked(x) ==> o.cols == Validate(x).cols
  ensures Checked(x) ==> o.footingChecked == |Validate(x).totals| * |o.cols|
  ensures Checked(x) ==> o.crossChecked == |Validate(x).crosses|
  ensures Checked(x) ==> o.noteChecked == |Validate(x).notes|
  ensures Checked(x) && ToInt(x.tol).JustInt? ==> o.footing == FootAll(Validate(x), Validate(x).totals, ToInt(x.tol).n)
  ensures Checked(x) && ToInt(x.tol).JustInt? ==> o.crossfoot == CrossAll(Validate(x), Validate(x).crosses, ToInt(x.tol).n)
  ensures Checked(x) && ToInt(x.tol).JustInt? ==> o.noteBreaks == NoteAll(Validate(x), Validate(x).notes, ToInt(x.tol).n)
  ensures forall k {:trigger o.footing[k]} :: 0 <= k < |o.footing| ==> o.tol.JustInt? && Abs(o.footing[k].diff) > o.tol.n && o.footing[k].diff == o.footing[k].stated - o.footing[k].expected
  ensures forall k {:trigger o.crossfoot[k]} :: 0 <= k < |o.crossfoot| ==> o.tol.JustInt? && Abs(o.crossfoot[k].diff) > o.tol.n && o.crossfoot[k].diff == o.crossfoot[k].stated - o.crossfoot[k].expected
  ensures forall k {:trigger o.noteBreaks[k]} :: 0 <= k < |o.noteBreaks| ==> o.tol.JustInt? && Abs(o.noteBreaks[k].diff) > o.tol.n && o.noteBreaks[k].diff == o.noteBreaks[k].noted - o.noteBreaks[k].stated
  ensures Checked(x) ==> o.unref == UnrefOf(Validate(x), Validate(x).lines)
  ensures Checked(x) ==> (o.verdict == "breaks" <==> |o.footing| + |o.crossfoot| + |o.noteBreaks| >= 1)
  ensures Checked(x) ==> (o.verdict == "ties" <==> |o.footing| + |o.crossfoot| + |o.noteBreaks| < 1 && !AnyUnfooted(Validate(x)) && !CrossMissing(Validate(x)))
  ensures Checked(x) ==> (o.verdict == "indeterminate" <==> |o.footing| + |o.crossfoot| + |o.noteBreaks| < 1 && (AnyUnfooted(Validate(x)) || CrossMissing(Validate(x))))
  ensures Checked(x) ==> ("FOOTING_BREAK" in o.warnings <==> |o.footing| >= 1)
  ensures Checked(x) ==> ("CROSSFOOT_BREAK" in o.warnings <==> |o.crossfoot| >= 1)
  ensures Checked(x) ==> ("NOTE_TIE_BREAK" in o.warnings <==> |o.noteBreaks| >= 1)
  ensures Checked(x) ==> ("UNREFERENCED_LINES" in o.warnings <==> |o.unref| >= 1)
  ensures Checked(x) ==> ("TOTAL_LINE_NOT_FOOTED" in o.warnings <==> AnyUnfooted(Validate(x)))
  ensures Checked(x) ==> ("CROSSFOOT_NOT_DECLARED" in o.warnings <==> CrossMissing(Validate(x)))
  ensures Checked(x) ==> ("NOTHING_FOOTED" in o.warnings <==> o.footingChecked < 1)
  ensures Checked(x) ==> ("INDETERMINATE" in o.warnings <==> o.verdict == "indeterminate")
{
  var sign := if SignValid(x.sign) then JustStr(x.sign.s) else NoStr;
  var tolOut := ToInt(x.tol);
  var code := RefusalScan(x);
  if |code| > 0 {
    o := Out("input_refused", JustStr(code), sign, tolOut, [], 0, 0, 0, [], [], [], [], ["INPUT_REFUSED"]);
    return;
  }
  var st := Validate(x);
  if |st.flags| > 0 {
    o := Out("indeterminate", NoStr, sign, tolOut, [], 0, 0, 0, [], [], [], [], st.flags + ["INDETERMINATE"]);
    return;
  }
  ValidTol(x);
  var tol := tolOut.n;
  var fb := FootAll(st, st.totals, tol);
  var cb := CrossAll(st, st.crosses, tol);
  var nb := NoteAll(st, st.notes, tol);
  FootAllBeyond(st, st.totals, tol);
  CrossAllBeyond(st, st.crosses, tol);
  NoteAllBeyond(st, st.notes, tol);
  var unfooted := AnyUnfooted(st);
  var missing := CrossMissing(st);
  var unref := UnrefOf(st, st.lines);
  var checked := |st.totals| * |st.cols|;
  var broke := |fb| + |cb| + |nb| > 0;
  var incomplete := unfooted || missing;
  var flags := Flags(|fb| > 0, |cb| > 0, |nb| > 0, |unref| > 0, unfooted, missing, checked == 0, !broke && incomplete);
  FlagFacts(|fb| > 0, |cb| > 0, |nb| > 0, |unref| > 0, unfooted, missing, checked == 0, !broke && incomplete);
  var verdict := if broke then "breaks" else if incomplete then "indeterminate" else "ties";
  o := Out(verdict, NoStr, sign, tolOut, st.cols, checked, |st.crosses|, |st.notes|, fb, cb, nb, unref, flags);
}

method TwinComputeFull(x: Input) returns (o: Out)
{
  o := TwinCompute(x);
}

method AssertSpec(x: Input) returns (o: Out)
{
  o := TwinCompute(x);
  assert Refused(x) <==> o.verdict == "input_refused";
  assert Refused(x) ==> o.refusal == JustStr(RefusalScan(x)) && o.warnings == ["INPUT_REFUSED"];
  assert !Refused(x) ==> o.refusal == NoStr;
  assert SignValid(x.sign) ==> o.sign == JustStr(x.sign.s);
  assert !SignValid(x.sign) ==> o.sign == NoStr;
  assert o.tol == ToInt(x.tol);
  assert Invalid(x) ==> o.verdict == "indeterminate" && o.warnings == Validate(x).flags + ["INDETERMINATE"];
  assert !Checked(x) ==> |o.cols| < 1 && o.footingChecked < 1 && o.crossChecked < 1 && o.noteChecked < 1;
  assert !Checked(x) ==> |o.footing| < 1 && |o.crossfoot| < 1 && |o.noteBreaks| < 1 && |o.unref| < 1;
  assert Checked(x) ==> o.tol.JustInt? && 0 <= o.tol.n <= MAX_MINOR && o.sign.JustStr?;
  assert Checked(x) ==> o.cols == Validate(x).cols;
  assert Checked(x) ==> o.footingChecked == |Validate(x).totals| * |o.cols|;
  assert Checked(x) ==> o.crossChecked == |Validate(x).crosses|;
  assert Checked(x) ==> o.noteChecked == |Validate(x).notes|;
  assert Checked(x) && ToInt(x.tol).JustInt? ==> o.footing == FootAll(Validate(x), Validate(x).totals, ToInt(x.tol).n);
  assert Checked(x) && ToInt(x.tol).JustInt? ==> o.crossfoot == CrossAll(Validate(x), Validate(x).crosses, ToInt(x.tol).n);
  assert Checked(x) && ToInt(x.tol).JustInt? ==> o.noteBreaks == NoteAll(Validate(x), Validate(x).notes, ToInt(x.tol).n);
  assert forall k {:trigger o.footing[k]} :: 0 <= k < |o.footing| ==> o.tol.JustInt? && Abs(o.footing[k].diff) > o.tol.n && o.footing[k].diff == o.footing[k].stated - o.footing[k].expected;
  assert forall k {:trigger o.crossfoot[k]} :: 0 <= k < |o.crossfoot| ==> o.tol.JustInt? && Abs(o.crossfoot[k].diff) > o.tol.n && o.crossfoot[k].diff == o.crossfoot[k].stated - o.crossfoot[k].expected;
  assert forall k {:trigger o.noteBreaks[k]} :: 0 <= k < |o.noteBreaks| ==> o.tol.JustInt? && Abs(o.noteBreaks[k].diff) > o.tol.n && o.noteBreaks[k].diff == o.noteBreaks[k].noted - o.noteBreaks[k].stated;
  assert Checked(x) ==> o.unref == UnrefOf(Validate(x), Validate(x).lines);
  assert Checked(x) ==> (o.verdict == "breaks" <==> |o.footing| + |o.crossfoot| + |o.noteBreaks| >= 1);
  assert Checked(x) ==> (o.verdict == "ties" <==> |o.footing| + |o.crossfoot| + |o.noteBreaks| < 1 && !AnyUnfooted(Validate(x)) && !CrossMissing(Validate(x)));
  assert Checked(x) ==> (o.verdict == "indeterminate" <==> |o.footing| + |o.crossfoot| + |o.noteBreaks| < 1 && (AnyUnfooted(Validate(x)) || CrossMissing(Validate(x))));
  assert Checked(x) ==> ("FOOTING_BREAK" in o.warnings <==> |o.footing| >= 1);
  assert Checked(x) ==> ("CROSSFOOT_BREAK" in o.warnings <==> |o.crossfoot| >= 1);
  assert Checked(x) ==> ("NOTE_TIE_BREAK" in o.warnings <==> |o.noteBreaks| >= 1);
  assert Checked(x) ==> ("UNREFERENCED_LINES" in o.warnings <==> |o.unref| >= 1);
  assert Checked(x) ==> ("TOTAL_LINE_NOT_FOOTED" in o.warnings <==> AnyUnfooted(Validate(x)));
  assert Checked(x) ==> ("CROSSFOOT_NOT_DECLARED" in o.warnings <==> CrossMissing(Validate(x)));
  assert Checked(x) ==> ("NOTHING_FOOTED" in o.warnings <==> o.footingChecked < 1);
  assert Checked(x) ==> ("INDETERMINATE" in o.warnings <==> o.verdict == "indeterminate");
}

// ---- witnesses ----

lemma WitnessParse()
  ensures ParseStr("-12") == JustInt(-12)
  ensures ParseStr("1.5") == NoInt
{
  assert "-12"[1..] == "12";
  assert "12"[..1] == "1";
  assert "1"[..0] == "";
  assert !IsDigit("1.5"[1]);
}

lemma WitnessAccountRun()
  ensures IdRefusal(S("12345678")) == "ACCOUNT_NUMBER_LOOKALIKE_REFUSED"
  ensures IdRefusal(S("rev_a")) == ""
{
  var s := "12345678";
  assert RunAt(s, 0);
  assert AccountRun(s);
}
