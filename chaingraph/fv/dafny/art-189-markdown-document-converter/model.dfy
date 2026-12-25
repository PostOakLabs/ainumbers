// Model of compute() for art-189-markdown-document-converter.
// Text is a sequence of UTF-16 code units. The SHA-256 hash is a parameter H (bytes to bytes).

datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

function U(t: string): (r: seq<int>) ensures |r| == |t| { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Tag(t: string): (r: seq<int>) ensures |r| == |t| + 1 && r[0] == 60 { [60] + U(t) }

// ---------- input fields ----------
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function Md(pp: Opt<J>): seq<int>
{
  if pp.Some? && pp.v.JObj? then (match Get(pp.v.o, U("markdown")) case Some(JStr(s)) => s case _ => []) else []
}
function OptField(pp: Opt<J>, k: seq<int>): Opt<J>
{
  if pp.Some? && pp.v.JObj? then (match Get(pp.v.o, U("options")) case Some(JObj(q)) => Get(q, k) case _ => None) else None
}

// ---------- characters ----------
predicate IsWS(c: int) { c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279 }
predicate IsLT(c: int) { c == 10 || c == 13 || c == 8232 || c == 8233 }
predicate Blank(s: seq<int>) { forall j :: 0 <= j < |s| ==> IsWS(s[j]) }
predicate Pipe(s: seq<int>) { 124 in s }

function LeadFrom(s: seq<int>, i: nat): (r: nat) requires i <= |s| ensures i <= r <= |s| && (forall j :: i <= j < r ==> IsWS(s[j])) && (r < |s| ==> !IsWS(s[r])) decreases |s| - i
{ if i < |s| && IsWS(s[i]) then LeadFrom(s, i + 1) else i }
function Lead(s: seq<int>): (r: nat) ensures r <= |s| { LeadFrom(s, 0) }
function BackWS(s: seq<int>, e: nat): (r: nat) requires e <= |s| ensures r <= e && (forall j :: r <= j < e ==> IsWS(s[j])) && (r > 0 ==> !IsWS(s[r - 1])) decreases e
{ if e > 0 && IsWS(s[e - 1]) then BackWS(s, e - 1) else e }
function BackC(s: seq<int>, e: nat, c: int): (r: nat) requires e <= |s| ensures r <= e decreases e
{ if e > 0 && s[e - 1] == c then BackC(s, e - 1, c) else e }
function RunC(s: seq<int>, i: nat, c: int): (r: nat) requires i <= |s| ensures i <= r <= |s| && (forall j :: i <= j < r ==> s[j] == c) decreases |s| - i
{ if i < |s| && s[i] == c then RunC(s, i + 1, c) else i }
function DigEnd(s: seq<int>, i: nat): (r: nat) requires i <= |s| ensures i <= r <= |s| && (forall j :: i <= j < r ==> 48 <= s[j] <= 57) decreases |s| - i
{ if i < |s| && 48 <= s[i] <= 57 then DigEnd(s, i + 1) else i }
function Find(s: seq<int>, c: int, i: nat): (r: nat) requires i <= |s| ensures i <= r <= |s| && (r < |s| ==> s[r] == c) && (forall j :: i <= j < r ==> s[j] != c) decreases |s| - i
{ if i < |s| && s[i] != c then Find(s, c, i + 1) else i }
function UrlEnd(s: seq<int>, i: nat): (r: nat) requires i <= |s| ensures i <= r <= |s| && (forall j :: i <= j < r ==> s[j] != 41 && !IsWS(s[j])) decreases |s| - i
{ if i < |s| && s[i] != 41 && !IsWS(s[i]) then UrlEnd(s, i + 1) else i }
function Trim(s: seq<int>): (r: seq<int>) ensures forall c :: c in r ==> c in s
{
  var a := Lead(s);
  if a == |s| then [] else var b := BackWS(s, |s|); assert a < b by { if b <= a { assert IsWS(s[a]); } } assert forall c :: c in s[a..b] ==> c in s; s[a..b]
}
function MapTrim(x: seq<seq<int>>): seq<seq<int>> { if |x| == 0 then [] else [Trim(x[0])] + MapTrim(x[1..]) }
function Count(s: seq<int>, c: int, n: nat): nat requires n <= |s| { if n == 0 then 0 else Count(s, c, n - 1) + (if s[n - 1] == c then 1 else 0) }

function Dec(n: nat): (r: seq<int>) ensures |r| >= 1 && forall c :: c in r ==> 48 <= c <= 57 decreases n
{ if n < 10 then [48 + n] else Dec(n / 10) + [48 + n % 10] }
function DV(d: seq<int>): int { if |d| == 0 then 0 else DV(d[..|d| - 1]) * 10 + (d[|d| - 1] - 48) }

function Join(p: seq<seq<int>>, sep: seq<int>): seq<int> { if |p| == 0 then [] else if |p| == 1 then p[0] else p[0] + sep + Join(p[1..], sep) }
function Norm(s: seq<int>, i: nat, acc: seq<int>): seq<int> requires i <= |s| decreases |s| - i
{ if i == |s| then acc else if s[i] == 13 then Norm(s, if i + 1 < |s| && s[i + 1] == 10 then i + 2 else i + 1, acc + [10]) else Norm(s, i + 1, acc + [s[i]]) }
function SplitC(s: seq<int>, c: int, i: nat, start: nat, acc: seq<seq<int>>): seq<seq<int>> requires start <= i <= |s| decreases |s| - i
{ if i == |s| then acc + [s[start..]] else if s[i] == c then SplitC(s, c, i + 1, i + 1, acc + [s[start..i]]) else SplitC(s, c, i + 1, start, acc) }

// ---------- escaping, URLs, slugs ----------
function EscC(c: int): (r: seq<int>) ensures 60 !in r && 62 !in r && 34 !in r && |r| >= 1
{ if c == 38 then [38, 97, 109, 112, 59] else if c == 60 then [38, 108, 116, 59] else if c == 62 then [38, 103, 116, 59] else if c == 34 then [38, 113, 117, 111, 116, 59] else [c] }
function EscN(s: seq<int>, n: nat): (r: seq<int>) requires n <= |s| ensures 60 !in r && 62 !in r && 34 !in r && |r| >= n
{ if n == 0 then [] else EscN(s, n - 1) + EscC(s[n - 1]) }
function Esc(s: seq<int>): (r: seq<int>) ensures 60 !in r && 62 !in r && 34 !in r { EscN(s, |s|) }

function LowA(c: int): int { if 65 <= c <= 90 then c + 32 else c }
predicate PrefixCI(s: seq<int>, p: seq<int>) { |p| <= |s| && forall j :: 0 <= j < |p| ==> LowA(s[j]) == p[j] }
predicate IsAlpha(c: int) { 65 <= c <= 90 || 97 <= c <= 122 }
predicate SchemeC(c: int) { IsAlpha(c) || 48 <= c <= 57 || c == 43 || c == 46 || c == 45 }
function SchemeEnd(s: seq<int>, i: nat): (r: nat) requires i <= |s| ensures i <= r <= |s| decreases |s| - i
{ if i < |s| && SchemeC(s[i]) then SchemeEnd(s, i + 1) else i }
predicate HasScheme(s: seq<int>) { |s| > 0 && IsAlpha(s[0]) && SchemeEnd(s, 1) < |s| && s[SchemeEnd(s, 1)] == 58 }
function SafeUrl(u: seq<int>): seq<int>
{
  var raw := Trim(u);
  if raw == [] then [35] else if PrefixCI(raw, U("http:")) || PrefixCI(raw, U("https:")) || PrefixCI(raw, U("mailto:")) then raw else if HasScheme(raw) then [35] else raw
}

predicate WordC(c: int) { 48 <= c <= 57 || 65 <= c <= 90 || 97 <= c <= 122 || c == 95 }
function LowC(c: int): (r: int) ensures !(65 <= r <= 90) { if 65 <= c <= 90 then c + 32 else if c == 304 then 105 else if c == 8490 then 107 else c }
function MapLow(s: seq<int>, n: nat): (r: seq<int>) requires n <= |s| ensures forall c :: c in r ==> !(65 <= c <= 90)
{ if n == 0 then [] else MapLow(s, n - 1) + [LowC(s[n - 1])] }
function Keep(s: seq<int>, n: nat): (r: seq<int>) requires n <= |s| ensures forall c :: c in r ==> c in s && (WordC(c) || IsWS(c) || c == 45)
{ if n == 0 then [] else Keep(s, n - 1) + (if WordC(s[n - 1]) || IsWS(s[n - 1]) || s[n - 1] == 45 then [s[n - 1]] else []) }
function Collapse(f: seq<int>, i: nat, sep: bool, acc: seq<int>): (r: seq<int>) requires i <= |f| requires forall c :: c in acc ==> (c in f && !IsWS(c)) || c == 45 ensures forall c :: c in r ==> (c in f && !IsWS(c)) || c == 45 decreases |f| - i
{
  if i == |f| then acc
  else if IsWS(f[i]) || f[i] == 45 then Collapse(f, i + 1, true, if sep then acc else acc + [45])
  else Collapse(f, i + 1, false, acc + [f[i]])
}
function StripDash(c: seq<int>): (r: seq<int>) ensures forall x :: x in r ==> x in c
{ var a := if |c| > 0 && c[0] == 45 then c[1..] else c; if |a| > 0 && a[|a| - 1] == 45 then a[..|a| - 1] else a }
predicate SlugC(c: int) { 48 <= c <= 57 || 97 <= c <= 122 || c == 95 || c == 45 }
function Slug(t: seq<int>): (r: seq<int>) ensures forall c :: c in r ==> SlugC(c)
{ var low := MapLow(t, |t|); var tr := Trim(low); var f := Keep(tr, |tr|); StripDash(Collapse(f, 0, false, [])) }

function SumLen(u: seq<seq<int>>): nat { if |u| == 0 then 0 else |u[0]| + SumLen(u[1..]) }
function Pow10(k: nat): nat { if k == 0 then 1 else 10 * Pow10(k - 1) }
lemma SumLenGe(u: seq<seq<int>>, x: seq<int>) requires x in u ensures |x| <= SumLen(u) { if u[0] != x { SumLenGe(u[1..], x); } }
lemma DecLen(n: nat, k: nat) requires n >= Pow10(k) ensures |Dec(n)| > k { if k > 0 { DecLen(n / 10, k - 1); } }
lemma LongNotIn(id: seq<int>, u: seq<seq<int>>) requires |id| > SumLen(u) ensures id !in u { if id in u { SumLenGe(u, id); } }
function FindId(base: seq<int>, n: nat, used: seq<seq<int>>): (r: seq<int>) ensures r !in used decreases Pow10(SumLen(used)) - n
{
  var id := base + [45] + Dec(n);
  if n < Pow10(SumLen(used)) && id in used then FindId(base, n + 1, used)
  else if id in used then DecLen(n, SumLen(used)); LongNotIn(id, used); id else id
}
function PickId(base: seq<int>, used: seq<seq<int>>): (r: seq<int>) ensures r !in used { if base !in used then base else FindId(base, 2, used) }

// ---------- inline formatting ----------
function LinkAt(s: seq<int>, i: nat): (r: Opt<(nat, nat)>) requires i < |s| ensures r.Some? ==> i + 1 < r.v.0 && r.v.0 + 2 < r.v.1 < |s|
{
  if s[i] != 91 then None else
  var q := Find(s, 93, i + 1);
  if q > i + 1 && q + 1 < |s| && s[q + 1] == 40 then (var r := UrlEnd(s, q + 2); if r > q + 2 && r < |s| && s[r] == 41 then Some((q, r)) else None) else None
}
function ImgAt(s: seq<int>, i: nat): (r: Opt<(nat, nat)>) requires i < |s| ensures r.Some? ==> i + 2 <= r.v.0 && r.v.0 + 2 < r.v.1 < |s|
{
  if !(s[i] == 33 && i + 1 < |s| && s[i + 1] == 91) then None else
  var q := Find(s, 93, i + 2);
  if q + 1 < |s| && s[q + 1] == 40 then (var r := UrlEnd(s, q + 2); if r > q + 2 && r < |s| && s[r] == 41 then Some((q, r)) else None) else None
}
function CL(s: seq<int>, i: nat, n: nat): nat requires i <= |s| decreases |s| - i
{
  if i == |s| then n else match LinkAt(s, i)
    case Some(qr) => CL(s, qr.1 + 1, n + 1)
    case None => (match ImgAt(s, i) case Some(qr) => CL(s, qr.1 + 1, n + 1) case None => CL(s, i + 1, n))
}
function CountLinks(s: seq<int>): nat { CL(s, 0, 0) }

function D1(s: seq<int>, c: int, pre: seq<int>, post: seq<int>, i: nat, acc: seq<int>): seq<int> requires i <= |s| decreases |s| - i
{
  if i == |s| then acc
  else if s[i] == c && Find(s, c, i + 1) < |s| && Find(s, c, i + 1) > i + 1 then D1(s, c, pre, post, Find(s, c, i + 1) + 1, acc + pre + s[i + 1..Find(s, c, i + 1)] + post)
  else D1(s, c, pre, post, i + 1, acc + [s[i]])
}
function D2(s: seq<int>, c: int, pre: seq<int>, post: seq<int>, i: nat, acc: seq<int>): seq<int> requires i <= |s| decreases |s| - i
{
  if i == |s| then acc
  else if s[i] == c && i + 1 < |s| && s[i + 1] == c && Find(s, c, i + 2) > i + 2 && Find(s, c, i + 2) + 1 < |s| && s[Find(s, c, i + 2) + 1] == c then D2(s, c, pre, post, Find(s, c, i + 2) + 2, acc + pre + s[i + 2..Find(s, c, i + 2)] + post)
  else D2(s, c, pre, post, i + 1, acc + [s[i]])
}
function Ph(k: nat): seq<int> { [57344, 67, 79, 68, 69] + Dec(k) + [57344] }
function CodeP(s: seq<int>, i: nat, acc: seq<int>, codes: seq<seq<int>>): (seq<int>, seq<seq<int>>) requires i <= |s| decreases |s| - i
{
  if i == |s| then (acc, codes)
  else if s[i] == 96 && Find(s, 96, i + 1) < |s| && Find(s, 96, i + 1) > i + 1 then CodeP(s, Find(s, 96, i + 1) + 1, acc + Ph(|codes|), codes + [Tag("code>") + Esc(s[i + 1..Find(s, 96, i + 1)]) + Tag("/code>")])
  else CodeP(s, i + 1, acc + [s[i]], codes)
}
function RestoreP(s: seq<int>, i: nat, acc: seq<int>, codes: seq<seq<int>>): seq<int> requires i <= |s| decreases |s| - i
{
  if i == |s| then acc
  else if s[i] == 57344 && i + 5 < |s| && s[i + 1..i + 5] == [67, 79, 68, 69] && DigEnd(s, i + 5) > i + 5 && DigEnd(s, i + 5) < |s| && s[DigEnd(s, i + 5)] == 57344 then
    (var v := DV(s[i + 5..DigEnd(s, i + 5)]); RestoreP(s, DigEnd(s, i + 5) + 1, acc + (if 0 <= v < |codes| then codes[v] else U("undefined")), codes))
  else RestoreP(s, i + 1, acc + [s[i]], codes)
}
function AHtml(t: seq<int>, url: seq<int>): seq<int> { Tag("a href=\"") + Esc(SafeUrl(url)) + U("\">") + t + Tag("/a>") }
function ImgP(s: seq<int>, i: nat, acc: seq<int>, html: bool): seq<int> requires i <= |s| decreases |s| - i
{
  if i == |s| then acc else match ImgAt(s, i)
    case Some(qr) => ImgP(s, qr.1 + 1, acc + (if html then AHtml(if qr.0 > i + 2 then s[i + 2..qr.0] else Esc(s[qr.0 + 2..qr.1]), s[qr.0 + 2..qr.1]) else if qr.0 > i + 2 then s[i + 2..qr.0] else s[qr.0 + 2..qr.1]), html)
    case None => ImgP(s, i + 1, acc + [s[i]], html)
}
function LinkP(s: seq<int>, i: nat, acc: seq<int>, html: bool): seq<int> requires i <= |s| decreases |s| - i
{
  if i == |s| then acc else match LinkAt(s, i)
    case Some(qr) => LinkP(s, qr.1 + 1, acc + (if html then AHtml(s[i + 1..qr.0], s[qr.0 + 2..qr.1]) else s[i + 1..qr.0]), html)
    case None => LinkP(s, i + 1, acc + [s[i]], html)
}
function Inline(t: seq<int>): seq<int>
{
  var cp := CodeP(t, 0, [], []);
  var s3 := ImgP(Esc(cp.0), 0, [], true);
  var s4 := LinkP(s3, 0, [], true);
  var s6 := D2(D2(s4, 42, Tag("strong>"), Tag("/strong>"), 0, []), 95, Tag("strong>"), Tag("/strong>"), 0, []);
  var s8 := D1(D1(s6, 42, Tag("em>"), Tag("/em>"), 0, []), 95, Tag("em>"), Tag("/em>"), 0, []);
  RestoreP(s8, 0, [], cp.1)
}
function InlineText(t: seq<int>): seq<int>
{
  var s3 := LinkP(ImgP(D1(t, 96, [], [], 0, []), 0, [], false), 0, [], false);
  D1(D1(D2(D2(s3, 42, [], [], 0, []), 95, [], [], 0, []), 42, [], [], 0, []), 95, [], [], 0, [])
}

// ---------- block tests ----------
predicate FencePre(s: seq<int>) { var k := Lead(s); k + 3 <= |s| && (s[k..k + 3] == [96, 96, 96] || s[k..k + 3] == [126, 126, 126]) }
predicate Fence(s: seq<int>) { FencePre(s) && forall j :: Lead(s) + 3 <= j < |s| ==> !IsLT(s[j]) }
predicate CloseF(s: seq<int>, m: seq<int>) { var k := Lead(s); k + 3 <= |s| && s[k..k + 3] == m }
predicate HeadPre(s: seq<int>) { var k := Lead(s); var p := RunC(s, k, 35); 1 <= p - k <= 6 && p < |s| && IsWS(s[p]) }
function HeadText(s: seq<int>): seq<int> requires HeadPre(s)
{
  var q := LeadFrom(s, RunC(s, Lead(s), 35));
  var e3 := BackWS(s, BackC(s, BackWS(s, |s|), 35));
  s[q..if e3 > q then e3 else q]
}
predicate Heading(s: seq<int>) { HeadPre(s) && forall c :: c in HeadText(s) ==> !IsLT(c) }
predicate HR(s: seq<int>) { var k := Lead(s); k < |s| && (s[k] == 45 || s[k] == 42 || s[k] == 95) && (forall j :: k <= j < |s| ==> IsWS(s[j]) || s[j] == s[k]) && Count(s, s[k], |s|) >= 3 }
predicate BQ(s: seq<int>) { Lead(s) < |s| && s[Lead(s)] == 62 }
predicate UL(s: seq<int>) { var k := Lead(s); k + 1 < |s| && (s[k] == 45 || s[k] == 42 || s[k] == 43) && IsWS(s[k + 1]) }
predicate OL(s: seq<int>) { var d := DigEnd(s, Lead(s)); d > Lead(s) && d + 1 < |s| && s[d] == 46 && IsWS(s[d + 1]) }
predicate ParaStop(s: seq<int>) { Blank(s) || FencePre(s) || HeadPre(s) || BQ(s) || UL(s) || OL(s) || HR(s) }
predicate CellPat(c: seq<int>) { var a := if |c| > 0 && c[0] == 58 then 1 else 0; var b := if |c| > a && c[|c| - 1] == 58 then |c| - 1 else |c|; a < b && forall j :: a <= j < b ==> c[j] == 45 }
predicate Delim(s: seq<int>)
{
  var g := SplitC(s, 124, 0, 0, []);
  var n := |g|;
  n >= 2 && (var a := if Trim(g[0]) == [] then 1 else 0; var t := if Trim(g[n - 1]) == [] then 1 else 0; n - a - t >= 2 && forall j :: a <= j < n - t ==> CellPat(Trim(g[j])))
}

// ---------- blocks ----------
datatype St = St(html: seq<seq<int>>, plain: seq<seq<int>>, h: nat, links: nat, code: nat, tables: nat, used: seq<seq<int>>)
datatype Stp = Go(j: nat, st: St) | NoGo
datatype Res = RDone(st: St) | RStuck

function FBody(L: seq<seq<int>>, j: nat, m: seq<int>, acc: seq<seq<int>>): (r: (nat, seq<seq<int>>)) requires j <= |L| ensures j <= r.0 <= |L| decreases |L| - j
{ if j < |L| && !CloseF(L[j], m) then FBody(L, j + 1, m, acc + [L[j]]) else (j, acc) }
function DoFence(L: seq<seq<int>>, i: nat, st: St): (r: Stp) requires i < |L| && Fence(L[i]) ensures r.Go? && i < r.j <= |L|
{
  var line := L[i]; var k := Lead(line);
  var lang := Trim(line[k + 3..]);
  var b := FBody(L, i + 1, line[k..k + 3], []);
  var body := Join(b.1, [10]);
  var cls := if lang == [] then [] else U(" class=\"language-") + Esc(Slug(lang)) + [34];
  Go(if b.0 < |L| then b.0 + 1 else b.0, st.(html := st.html + [Tag("pre><code") + cls + [62] + Esc(body) + Tag("/code></pre>")], plain := st.plain + [body], code := st.code + 1))
}
function DoHeading(L: seq<seq<int>>, i: nat, ids: bool, st: St): (r: Stp) requires i < |L| && Heading(L[i]) ensures r.Go? && r.j == i + 1
{
  var line := L[i]; var text := HeadText(line);
  var lv := Dec(RunC(line, Lead(line), 35) - Lead(line));
  var base := Slug(InlineText(text));
  var id := PickId(if base == [] then U("section") else base, st.used);
  var attr := if ids then U(" id=\"") + Esc(id) + [34] else [];
  Go(i + 1, st.(html := st.html + [Tag("h") + lv + attr + [62] + Inline(text) + Tag("/h") + lv + [62]], plain := st.plain + [InlineText(text)], h := st.h + 1, links := st.links + CountLinks(text), used := if ids then st.used + [id] else st.used))
}
function SplitRow(r: seq<int>): seq<seq<int>>
{
  var k := Lead(r);
  var r1 := if k < |r| && r[k] == 124 then r[k + 1..] else r;
  var e := BackWS(r1, |r1|);
  var r2 := if e > 0 && r1[e - 1] == 124 then r1[..e - 1] else r1;
  MapTrim(SplitC(r2, 124, 0, 0, []))
}
function TBody(L: seq<seq<int>>, j: nat, acc: seq<seq<seq<int>>>): (r: (nat, seq<seq<seq<int>>>)) requires j <= |L| ensures j <= r.0 <= |L| decreases |L| - j
{ if j < |L| && Pipe(L[j]) && !Blank(L[j]) then TBody(L, j + 1, acc + [SplitRow(L[j])]) else (j, acc) }
function CellAt(row: seq<seq<int>>, ci: nat): seq<int> { if ci < |row| then row[ci] else [] }
function Ths(h: seq<seq<int>>): seq<int> { if |h| == 0 then [] else Tag("th>") + Inline(h[0]) + Tag("/th>") + Ths(h[1..]) }
function Tds(row: seq<seq<int>>, ci: nat, n: nat): seq<int> decreases n - ci { if ci >= n then [] else Tag("td>") + Inline(CellAt(row, ci)) + Tag("/td>") + Tds(row, ci + 1, n) }
function Trs(rows: seq<seq<seq<int>>>, n: nat): seq<int> { if |rows| == 0 then [] else Tag("tr>") + Tds(rows[0], 0, n) + Tag("/tr>") + Trs(rows[1..], n) }
function LkCells(h: seq<seq<int>>): nat { if |h| == 0 then 0 else CountLinks(h[0]) + LkCells(h[1..]) }
function LkTds(row: seq<seq<int>>, ci: nat, n: nat): nat decreases n - ci { if ci >= n then 0 else CountLinks(CellAt(row, ci)) + LkTds(row, ci + 1, n) }
function LkRows(rows: seq<seq<seq<int>>>, n: nat): nat { if |rows| == 0 then 0 else LkTds(rows[0], 0, n) + LkRows(rows[1..], n) }
function MapIT(row: seq<seq<int>>): seq<seq<int>> { if |row| == 0 then [] else [InlineText(row[0])] + MapIT(row[1..]) }
function PlainRows(rows: seq<seq<seq<int>>>): seq<seq<int>> { if |rows| == 0 then [] else [Join(MapIT(rows[0]), [9])] + PlainRows(rows[1..]) }
function DoTable(L: seq<seq<int>>, i: nat, st: St): (r: Stp) requires i + 1 < |L| ensures r.Go? && i + 2 <= r.j <= |L|
{
  var hd := SplitRow(L[i]);
  var b := TBody(L, i + 2, []);
  Go(b.0, st.(html := st.html + [Tag("table><thead><tr>") + Ths(hd) + Tag("/tr></thead><tbody>") + Trs(b.1, |hd|) + Tag("/tbody></table>")], plain := st.plain + [Join(PlainRows([hd] + b.1), [10])], links := st.links + LkCells(hd) + LkRows(b.1, |hd|), tables := st.tables + 1))
}
function QStrip(s: seq<int>): seq<int> requires BQ(s) { var r := s[Lead(s) + 1..]; if |r| > 0 && IsWS(r[0]) then r[1..] else r }
function QLoop(L: seq<seq<int>>, j: nat, acc: seq<seq<int>>): (r: (nat, seq<seq<int>>)) requires j <= |L| ensures j <= r.0 <= |L| && (j < |L| && BQ(L[j]) ==> r.0 > j) decreases |L| - j
{ if j < |L| && BQ(L[j]) then QLoop(L, j + 1, acc + [QStrip(L[j])]) else (j, acc) }
function ULoop(L: seq<seq<int>>, j: nat, acc: seq<seq<int>>): (r: (nat, seq<seq<int>>)) requires j <= |L| ensures j <= r.0 <= |L| && (j < |L| && UL(L[j]) ==> r.0 > j) decreases |L| - j
{ if j < |L| && UL(L[j]) then ULoop(L, j + 1, acc + [L[j][LeadFrom(L[j], Lead(L[j]) + 1)..]]) else (j, acc) }
function OLoop(L: seq<seq<int>>, j: nat, acc: seq<seq<int>>): (r: (nat, seq<seq<int>>)) requires j <= |L| ensures j <= r.0 <= |L| && (j < |L| && OL(L[j]) ==> r.0 > j) decreases |L| - j
{ if j < |L| && OL(L[j]) then OLoop(L, j + 1, acc + [L[j][LeadFrom(L[j], DigEnd(L[j], Lead(L[j])) + 1)..]]) else (j, acc) }
function PLoop(L: seq<seq<int>>, j: nat, acc: seq<seq<int>>): (r: (nat, seq<seq<int>>)) requires j <= |L| ensures j <= r.0 <= |L| && (j < |L| && !ParaStop(L[j]) ==> r.0 > j) && (r.0 == j ==> r.1 == acc) decreases |L| - j
{ if j < |L| && !ParaStop(L[j]) then PLoop(L, j + 1, acc + [L[j]]) else (j, acc) }
function Lis(t: seq<seq<int>>): seq<int> { if |t| == 0 then [] else Tag("li>") + Inline(t[0]) + Tag("/li>") + Lis(t[1..]) }
function LkList(t: seq<seq<int>>): nat { if |t| == 0 then 0 else CountLinks(t[0]) + LkList(t[1..]) }
function UPlain(t: seq<seq<int>>): seq<seq<int>> { if |t| == 0 then [] else [[45, 32] + InlineText(t[0])] + UPlain(t[1..]) }
function OPlain(t: seq<seq<int>>, n: nat): seq<seq<int>> decreases |t| { if |t| == 0 then [] else [Dec(n + 1) + [46, 32] + InlineText(t[0])] + OPlain(t[1..], n + 1) }

function Step(L: seq<seq<int>>, i: nat, ids: bool, tbl: bool, st: St): (r: Stp) requires i < |L|
  ensures r.Go? ==> i < r.j <= |L|
{
  var line := L[i];
  if Fence(line) then DoFence(L, i, st)
  else if Heading(line) then DoHeading(L, i, ids, st)
  else if HR(line) then Go(i + 1, st.(html := st.html + [Tag("hr>")]))
  else if tbl && Pipe(line) && i + 1 < |L| && Delim(L[i + 1]) then DoTable(L, i, st)
  else if BQ(line) then (var q := QLoop(L, i, []); var inner := Join(q.1, [32]);
    Go(q.0, st.(html := st.html + [Tag("blockquote><p>") + Inline(inner) + Tag("/p></blockquote>")], plain := st.plain + [InlineText(inner)], links := st.links + CountLinks(inner))))
  else if UL(line) then (var q := ULoop(L, i, []);
    Go(q.0, st.(html := st.html + [Tag("ul>") + Lis(q.1) + Tag("/ul>")], plain := st.plain + [Join(UPlain(q.1), [10])], links := st.links + LkList(q.1))))
  else if OL(line) then (var q := OLoop(L, i, []);
    Go(q.0, st.(html := st.html + [Tag("ol>") + Lis(q.1) + Tag("/ol>")], plain := st.plain + [Join(OPlain(q.1, 0), [10])], links := st.links + LkList(q.1))))
  else (var q := PLoop(L, i, []); var ptext := Join(q.1, [32]);
    if q.0 == i then NoGo else Go(q.0, st.(html := st.html + [Tag("p>") + Inline(ptext) + Tag("/p>")], plain := st.plain + [InlineText(ptext)], links := st.links + CountLinks(ptext))))
}
function Blocks(L: seq<seq<int>>, i: nat, ids: bool, tbl: bool, st: St): Res requires i <= |L| decreases |L| - i
{
  if i == |L| then RDone(st)
  else if Blank(L[i]) then Blocks(L, i + 1, ids, tbl, st)
  else match Step(L, i, ids, tbl, st)
    case NoGo => RStuck
    case Go(j, st2) => Blocks(L, j, ids, tbl, st2)
}

// ---------- digests and words ----------
function Utf8(s: seq<int>, i: nat, acc: seq<int>): seq<int> requires i <= |s| decreases |s| - i
{
  if i == |s| then acc
  else if s[i] < 128 then Utf8(s, i + 1, acc + [s[i]])
  else if s[i] < 2048 then Utf8(s, i + 1, acc + [192 + s[i] / 64, 128 + s[i] % 64])
  else if 55296 <= s[i] <= 56319 then
    (if i + 1 < |s| then (var cp := 65536 + (s[i] - 55296) * 1024 + (s[i + 1] - 56320); Utf8(s, i + 2, acc + [240 + cp / 262144, 128 + (cp / 4096) % 64, 128 + (cp / 64) % 64, 128 + cp % 64])) else acc + [240, 128, 128, 128])
  else Utf8(s, i + 1, acc + [224 + s[i] / 4096, 128 + (s[i] / 64) % 64, 128 + s[i] % 64])
}
function HexD(d: int): int requires 0 <= d < 16 { if d < 10 then 48 + d else 87 + d }
function Hex(b: seq<int>): (r: seq<int>) ensures |r| == 2 * |b| { if |b| == 0 then [] else Hex(b[..|b| - 1]) + [HexD((b[|b| - 1] % 256) / 16), HexD(b[|b| - 1] % 16)] }
function W(s: seq<int>, n: nat): nat requires n <= |s| { if n == 0 then 0 else if IsWS(s[n - 1]) then W(s, n - 1) else if n == 1 || IsWS(s[n - 2]) then W(s, n - 1) + 1 else W(s, n - 1) }

datatype Out = Done(html: seq<int>, plain: seq<int>, headings: nat, links: nat, code: nat, tables: nat, words: nat, basis: seq<int>, inSha: seq<int>, htmlSha: seq<int>, plainSha: seq<int>) | Hang

function Lines(md: seq<int>): seq<seq<int>> { SplitC(Norm(md, 0, []), 10, 0, 0, []) }
opaque function Compute(pp: Opt<J>, H: seq<int> -> seq<int>): Out
{
  var md := Md(pp);
  match Blocks(Lines(md), 0, OptField(pp, U("heading_ids")) == Some(JBool(true)), OptField(pp, U("table_support")) != Some(JBool(false)), St([], [], 0, 0, 0, 0, []))
  case RStuck => Hang
  case RDone(st) =>
    var html := Join(st.html, [10]); var plain := Join(st.plain, [10, 10]);
    Done(html, plain, st.h, st.links, st.code, st.tables, W(plain, |plain|), U("utf8-bytes-no-normalization"), Hex(H(Utf8(md, 0, []))), Hex(H(Utf8(html, 0, []))), Hex(H(Utf8(plain, 0, []))))
}


// ---------- when the block loop stops: a scan of the lines by what each block consumes ----------
// The mode says what the line at i continues: nothing (a new block starts), a fence with its marker, a table body,
// a quote, a bullet list, a numbered list or a paragraph. SHang holds when the scan meets a line at which a new
// block starts, that is no block, and that also ends a paragraph: the kernel's paragraph loop then takes no line.
datatype Mode = MN | MF(m: seq<int>) | MT | MQ | MU | MO | MP
predicate SHang(L: seq<seq<int>>, i: nat, tbl: bool, md: Mode) requires i <= |L| decreases |L| - i, if md.MN? then 0 else 1
{
  if i == |L| then false
  else match md
    case MF(m) => if CloseF(L[i], m) then SHang(L, i + 1, tbl, MN) else SHang(L, i + 1, tbl, md)
    case MT => if Pipe(L[i]) && !Blank(L[i]) then SHang(L, i + 1, tbl, MT) else SHang(L, i, tbl, MN)
    case MQ => if BQ(L[i]) then SHang(L, i + 1, tbl, MQ) else SHang(L, i, tbl, MN)
    case MU => if UL(L[i]) then SHang(L, i + 1, tbl, MU) else SHang(L, i, tbl, MN)
    case MO => if OL(L[i]) then SHang(L, i + 1, tbl, MO) else SHang(L, i, tbl, MN)
    case MP => if !ParaStop(L[i]) then SHang(L, i + 1, tbl, MP) else SHang(L, i, tbl, MN)
    case MN =>
      var s := L[i];
      if Blank(s) then SHang(L, i + 1, tbl, MN)
      else if Fence(s) then SHang(L, i + 1, tbl, MF(s[Lead(s)..Lead(s) + 3]))
      else if Heading(s) || HR(s) then SHang(L, i + 1, tbl, MN)
      else if tbl && Pipe(s) && i + 1 < |L| && Delim(L[i + 1]) then SHang(L, i + 2, tbl, MT)
      else if BQ(s) then SHang(L, i + 1, tbl, MQ)
      else if UL(s) then SHang(L, i + 1, tbl, MU)
      else if OL(s) then SHang(L, i + 1, tbl, MO)
      else ParaStop(s) || SHang(L, i + 1, tbl, MP)
}

// ---------- proofs ----------

lemma FBodyH(L: seq<seq<int>>, j: nat, tbl: bool, m: seq<int>, acc: seq<seq<int>>) requires j <= |L|
  ensures var e := FBody(L, j, m, acc).0; SHang(L, j, tbl, MF(m)) == (e < |L| && SHang(L, e + 1, tbl, MN)) decreases |L| - j
{ if j < |L| && !CloseF(L[j], m) { FBodyH(L, j + 1, tbl, m, acc + [L[j]]); } }
lemma TBodyH(L: seq<seq<int>>, j: nat, tbl: bool, acc: seq<seq<seq<int>>>) requires j <= |L|
  ensures SHang(L, j, tbl, MT) == SHang(L, TBody(L, j, acc).0, tbl, MN) decreases |L| - j
{ if j < |L| && Pipe(L[j]) && !Blank(L[j]) { TBodyH(L, j + 1, tbl, acc + [SplitRow(L[j])]); } }
lemma QLoopH(L: seq<seq<int>>, j: nat, tbl: bool, acc: seq<seq<int>>) requires j <= |L|
  ensures SHang(L, j, tbl, MQ) == SHang(L, QLoop(L, j, acc).0, tbl, MN) decreases |L| - j
{ if j < |L| && BQ(L[j]) { QLoopH(L, j + 1, tbl, acc + [QStrip(L[j])]); } }
lemma ULoopH(L: seq<seq<int>>, j: nat, tbl: bool, acc: seq<seq<int>>) requires j <= |L|
  ensures SHang(L, j, tbl, MU) == SHang(L, ULoop(L, j, acc).0, tbl, MN) decreases |L| - j
{ if j < |L| && UL(L[j]) { ULoopH(L, j + 1, tbl, acc + [L[j][LeadFrom(L[j], Lead(L[j]) + 1)..]]); } }
lemma OLoopH(L: seq<seq<int>>, j: nat, tbl: bool, acc: seq<seq<int>>) requires j <= |L|
  ensures SHang(L, j, tbl, MO) == SHang(L, OLoop(L, j, acc).0, tbl, MN) decreases |L| - j
{ if j < |L| && OL(L[j]) { OLoopH(L, j + 1, tbl, acc + [L[j][LeadFrom(L[j], DigEnd(L[j], Lead(L[j])) + 1)..]]); } }
lemma PLoopH(L: seq<seq<int>>, j: nat, tbl: bool, acc: seq<seq<int>>) requires j <= |L|
  ensures SHang(L, j, tbl, MP) == SHang(L, PLoop(L, j, acc).0, tbl, MN) decreases |L| - j
{ if j < |L| && !ParaStop(L[j]) { PLoopH(L, j + 1, tbl, acc + [L[j]]); } }
lemma BlocksH(L: seq<seq<int>>, i: nat, ids: bool, tbl: bool, st: St) requires i <= |L|
  ensures Blocks(L, i, ids, tbl, st).RStuck? <==> SHang(L, i, tbl, MN) decreases |L| - i
{
  if i < |L| {
    var s := L[i];
    if Blank(s) { BlocksH(L, i + 1, ids, tbl, st); }
    else {
      var r := Step(L, i, ids, tbl, st);
      if Fence(s) {
        var k := Lead(s); var b := FBody(L, i + 1, s[k..k + 3], []);
        FBodyH(L, i + 1, tbl, s[k..k + 3], []);
        assert r.Go? && r.j == (if b.0 < |L| then b.0 + 1 else b.0);
        BlocksH(L, r.j, ids, tbl, r.st);
      } else if Heading(s) || HR(s) {
        BlocksH(L, i + 1, ids, tbl, r.st);
      } else if tbl && Pipe(s) && i + 1 < |L| && Delim(L[i + 1]) {
        TBodyH(L, i + 2, tbl, []); BlocksH(L, r.j, ids, tbl, r.st);
      } else if BQ(s) {
        assert [] + [QStrip(s)] == [QStrip(s)]; assert QLoop(L, i, []) == QLoop(L, i + 1, [QStrip(s)]);
        QLoopH(L, i + 1, tbl, [QStrip(s)]); BlocksH(L, r.j, ids, tbl, r.st);
      } else if UL(s) {
        var u := s[LeadFrom(s, Lead(s) + 1)..]; assert [] + [u] == [u]; assert ULoop(L, i, []) == ULoop(L, i + 1, [u]);
        ULoopH(L, i + 1, tbl, [u]); BlocksH(L, r.j, ids, tbl, r.st);
      } else if OL(s) {
        var u := s[LeadFrom(s, DigEnd(s, Lead(s)) + 1)..]; assert [] + [u] == [u]; assert OLoop(L, i, []) == OLoop(L, i + 1, [u]);
        OLoopH(L, i + 1, tbl, [u]); BlocksH(L, r.j, ids, tbl, r.st);
      } else if !ParaStop(s) {
        assert [] + [s] == [s]; assert PLoop(L, i, []) == PLoop(L, i + 1, [s]);
        PLoopH(L, i + 1, tbl, [s]); BlocksH(L, r.j, ids, tbl, r.st);
      }
    }
  }
}
predicate PieceOK(p: seq<int>) { |p| > 0 && p[0] == 60 }

lemma HeadTextIn(s: seq<int>) requires HeadPre(s) ensures forall c :: c in HeadText(s) ==> c in s
{
  var q := LeadFrom(s, RunC(s, Lead(s), 35));
  var e3 := BackWS(s, BackC(s, BackWS(s, |s|), 35));
  var x := if e3 > q then e3 else q;
  forall c | c in HeadText(s) ensures c in s { var k :| 0 <= k < |s[q..x]| && s[q..x][k] == c; assert s[q + k] == c; }
}

lemma StepFacts(L: seq<seq<int>>, i: nat, ids: bool, tbl: bool, st: St)
  requires i < |L| && !Blank(L[i])
  ensures var r := Step(L, i, ids, tbl, st); r.Go? ==> |r.st.html| == |st.html| + 1 && r.st.html == st.html + [r.st.html[|st.html|]] && PieceOK(r.st.html[|st.html|])
  ensures var r := Step(L, i, ids, tbl, st); r.Go? ==> r.st.tables == st.tables || (r.st.tables == st.tables + 1 && tbl && Pipe(L[i]) && r.j >= i + 2)
  ensures var r := Step(L, i, ids, tbl, st); r.Go? ==> r.st.h == st.h || (r.st.h == st.h + 1 && 35 in L[i])
  ensures var r := Step(L, i, ids, tbl, st); r.Go? ==> r.st.code == st.code || (r.st.code == st.code + 1 && (96 in L[i] || 126 in L[i]))
  ensures var r := Step(L, i, ids, tbl, st); r.Go? ==> r.st.h + 2 * r.st.tables + r.st.code <= st.h + 2 * st.tables + st.code + (r.j - i)
  ensures Step(L, i, ids, tbl, st).NoGo? ==> exists c :: c in L[i] && IsLT(c)
{
  var s := L[i]; var k := Lead(s);
  if Fence(s) { assert s[k] == s[k..k + 3][0]; }
  else if Heading(s) { assert s[k] == 35; }
  else if HR(s) {}
  else if tbl && Pipe(s) && i + 1 < |L| && Delim(L[i + 1]) {}
  else if BQ(s) {} else if UL(s) {} else if OL(s) {}
  else {
    var q := PLoop(L, i, []);
    if q.0 == i {
      assert ParaStop(s);
      if FencePre(s) { var j :| k + 3 <= j < |s| && IsLT(s[j]); assert s[j] in s; }
      else { assert HeadPre(s); HeadTextIn(s); var c :| c in HeadText(s) && IsLT(c); assert c in s; }
    }
  }
}

lemma BL(L: seq<seq<int>>, i: nat, ids: bool, tbl: bool, st: St)
  requires i <= |L|
  ensures var res := Blocks(L, i, ids, tbl, st); res.RStuck? ==> exists j, c :: i <= j < |L| && c in L[j] && IsLT(c)
  ensures (forall j :: i <= j < |L| ==> Blank(L[j])) ==> Blocks(L, i, ids, tbl, st) == RDone(st)
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? ==> |res.st.html| >= |st.html|
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? && (exists j :: i <= j < |L| && !Blank(L[j])) ==> |res.st.html| > |st.html|
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? && (forall p :: p in st.html ==> PieceOK(p)) ==> forall p :: p in res.st.html ==> PieceOK(p)
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? && !tbl ==> res.st.tables == st.tables
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? && (forall j :: i <= j < |L| ==> 124 !in L[j]) ==> res.st.tables == st.tables
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? && (forall j :: i <= j < |L| ==> 35 !in L[j]) ==> res.st.h == st.h
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? && (forall j :: i <= j < |L| ==> 96 !in L[j] && 126 !in L[j]) ==> res.st.code == st.code
  ensures var res := Blocks(L, i, ids, tbl, st); res.RDone? ==> res.st.h + 2 * res.st.tables + res.st.code <= st.h + 2 * st.tables + st.code + (|L| - i)
  decreases |L| - i
{
  if i == |L| {}
  else if Blank(L[i]) { BL(L, i + 1, ids, tbl, st); }
  else {
    StepFacts(L, i, ids, tbl, st);
    match Step(L, i, ids, tbl, st)
    case NoGo => { var c :| c in L[i] && IsLT(c); }
    case Go(j, st2) => {
      BL(L, j, ids, tbl, st2);
      var res := Blocks(L, j, ids, tbl, st2);
      if res.RDone? && (forall p :: p in st.html ==> PieceOK(p)) {
        assert forall p :: p in st2.html ==> PieceOK(p) by { forall p | p in st2.html ensures PieceOK(p) { assert p in st.html || p == st2.html[|st.html|]; } }
      }
    }
  }
}

lemma NormFacts(s: seq<int>, i: nat, acc: seq<int>)
  requires i <= |s|
  ensures forall c :: c in Norm(s, i, acc) ==> c in acc || c == 10 || (c in s && c != 13)
  ensures forall j :: i <= j < |s| && s[j] != 13 ==> s[j] in Norm(s, i, acc)
  ensures forall c :: c in acc ==> c in Norm(s, i, acc)
  ensures |Norm(s, i, acc)| <= |acc| + |s| - i
  decreases |s| - i
{
  if i < |s| {
    if s[i] == 13 { NormFacts(s, if i + 1 < |s| && s[i + 1] == 10 then i + 2 else i + 1, acc + [10]); }
    else { NormFacts(s, i + 1, acc + [s[i]]); }
  }
}

lemma SplitFacts(s: seq<int>, c: int, i: nat, start: nat, acc: seq<seq<int>>)
  requires start <= i <= |s| && forall j :: start <= j < i ==> s[j] != c
  ensures forall l, x :: l in SplitC(s, c, i, start, acc) && x in l ==> (exists m :: m in acc && x in m) || (x in s && x != c)
  ensures forall j :: start <= j < |s| && s[j] != c ==> exists l :: l in SplitC(s, c, i, start, acc) && s[j] in l
  ensures forall m :: m in acc ==> m in SplitC(s, c, i, start, acc)
  ensures |SplitC(s, c, i, start, acc)| <= |acc| + 1 + |s| - i
  decreases |s| - i
{
  if i == |s| {
    var l := s[start..];
    forall x | x in l ensures x in s && x != c { var k :| 0 <= k < |l| && l[k] == x; assert s[start + k] == x; }
    assert SplitC(s, c, i, start, acc) == acc + [l];
    forall j | start <= j < |s| && s[j] != c ensures exists l :: l in SplitC(s, c, i, start, acc) && s[j] in l { assert s[j] == l[j - start]; assert l in acc + [l]; }
  } else if s[i] == c {
    var l := s[start..i];
    SplitFacts(s, c, i + 1, i + 1, acc + [l]);
    forall x | x in l ensures x in s && x != c { var k :| 0 <= k < |l| && l[k] == x; assert s[start + k] == x; }
    forall j | start <= j < |s| && s[j] != c ensures exists l' :: l' in SplitC(s, c, i, start, acc) && s[j] in l' {
      if j < i { assert s[j] == l[j - start]; assert l in acc + [l]; assert l in SplitC(s, c, i + 1, i + 1, acc + [l]); }
      else { assert j > i; }
    }
  } else { SplitFacts(s, c, i + 1, start, acc); }
}

lemma LinesFacts(md: seq<int>)
  ensures forall l, c :: l in Lines(md) && c in l ==> c in md && c != 10 && c != 13
  ensures forall c :: c in md ==> c == 13 || c == 10 || exists l :: l in Lines(md) && c in l
  ensures |Lines(md)| <= |md| + 1
{
  var n := Norm(md, 0, []);
  NormFacts(md, 0, []);
  SplitFacts(n, 10, 0, 0, []);
  forall c | c in md && c != 13 && c != 10 ensures exists l :: l in Lines(md) && c in l { var j :| 0 <= j < |md| && md[j] == c; assert c in n; var k :| 0 <= k < |n| && n[k] == c; }
}

lemma JoinFacts(ps: seq<seq<int>>, sep: seq<int>)
  requires forall p :: p in ps ==> PieceOK(p)
  ensures (Join(ps, sep) == []) == (ps == [])
  ensures ps != [] ==> Join(ps, sep)[0] == 60
{
  if |ps| > 1 { assert ps[0] in ps; } else if |ps| == 1 { assert ps[0] in ps; }
}

lemma WFacts(s: seq<int>, n: nat)
  requires n <= |s|
  ensures (W(s, n) == 0) == (forall j :: 0 <= j < n ==> IsWS(s[j]))
  ensures 2 * W(s, n) <= n + (if n > 0 && !IsWS(s[n - 1]) then 1 else 0)
{
  if n > 0 { WFacts(s, n - 1); }
}

lemma Props(pp: Opt<J>, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.Hang? ==> 8232 in Md(pp) || 8233 in Md(pp)
  ensures var o := Compute(pp, H); o.Hang? <==> SHang(Lines(Md(pp)), 0, OptField(pp, U("table_support")) != Some(JBool(false)), MN)
  ensures var o := Compute(pp, H); o.Done? ==> o.basis == U("utf8-bytes-no-normalization")
  ensures var o := Compute(pp, H); o.Done? ==> o.inSha == Hex(H(Utf8(Md(pp), 0, [])))
  ensures var o := Compute(pp, H); o.Done? ==> o.htmlSha == Hex(H(Utf8(o.html, 0, [])))
  ensures var o := Compute(pp, H); o.Done? ==> o.plainSha == Hex(H(Utf8(o.plain, 0, [])))
  ensures var o := Compute(pp, H); o.Done? ==> (o.html == [] <==> forall c :: c in Md(pp) ==> IsWS(c))
  ensures var o := Compute(pp, H); o.Done? && o.html == [] ==> o.plain == [] && o.headings == 0 && o.links == 0 && o.code == 0 && o.tables == 0 && o.words == 0
  ensures var o := Compute(pp, H); o.Done? && o.html != [] ==> o.html[0] == 60
  ensures var o := Compute(pp, H); o.Done? ==> (o.words == 0 <==> forall c :: c in o.plain ==> IsWS(c))
  ensures var o := Compute(pp, H); o.Done? ==> 2 * o.words <= |o.plain| + 1
  ensures var o := Compute(pp, H); o.Done? && OptField(pp, U("table_support")) == Some(JBool(false)) ==> o.tables == 0
  ensures var o := Compute(pp, H); o.Done? && 124 !in Md(pp) ==> o.tables == 0
  ensures var o := Compute(pp, H); o.Done? && 35 !in Md(pp) ==> o.headings == 0
  ensures var o := Compute(pp, H); o.Done? && 96 !in Md(pp) && 126 !in Md(pp) ==> o.code == 0
  ensures var o := Compute(pp, H); o.Done? ==> o.headings + 2 * o.tables + o.code <= |Md(pp)| + 1
{
  reveal Compute();
  var md := Md(pp); var L := Lines(md);
  var ids := OptField(pp, U("heading_ids")) == Some(JBool(true));
  var tbl := OptField(pp, U("table_support")) != Some(JBool(false));
  var st0 := St([], [], 0, 0, 0, 0, []);
  LinesFacts(md);
  BlocksH(L, 0, ids, tbl, st0);
  BL(L, 0, ids, tbl, st0);
  var res := Blocks(L, 0, ids, tbl, st0);
  if res.RStuck? { var j, c :| 0 <= j < |L| && c in L[j] && IsLT(c); assert L[j] in L; }
  else {
    var st := res.st;
    var html := Join(st.html, [10]); var plain := Join(st.plain, [10, 10]);
    JoinFacts(st.html, [10]);
    WFacts(plain, |plain|);
    assert (W(plain, |plain|) == 0) <==> forall c :: c in plain ==> IsWS(c) by {
      if forall j :: 0 <= j < |plain| ==> IsWS(plain[j]) { forall c | c in plain ensures IsWS(c) { var j :| 0 <= j < |plain| && plain[j] == c; } }
    }
    if forall c :: c in md ==> IsWS(c) {
      forall j | 0 <= j < |L| ensures Blank(L[j]) { assert L[j] in L; forall k | 0 <= k < |L[j]| ensures IsWS(L[j][k]) { assert L[j][k] in L[j]; } }
    }
    if html == [] {
      assert forall j :: 0 <= j < |L| ==> Blank(L[j]);
      forall c | c in md ensures IsWS(c) {
        if c != 13 && c != 10 { var l :| l in L && c in l; var j :| 0 <= j < |L| && L[j] == l; var k :| 0 <= k < |l| && l[k] == c; }
      }
    }
    forall j | 0 <= j < |L| ensures (124 in md || 124 !in L[j]) && (35 in md || 35 !in L[j]) && (96 in md || 96 !in L[j]) && (126 in md || 126 !in L[j]) { assert L[j] in L; }
  }
}

method TwinCompute(pp: Opt<J>, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Hang? ==> 8232 in Md(pp) || 8233 in Md(pp)
  ensures o.Hang? <==> SHang(Lines(Md(pp)), 0, OptField(pp, U("table_support")) != Some(JBool(false)), MN)
  ensures o.Done? ==> o.basis == U("utf8-bytes-no-normalization")
  ensures o.Done? ==> o.inSha == Hex(H(Utf8(Md(pp), 0, [])))
  ensures o.Done? ==> o.htmlSha == Hex(H(Utf8(o.html, 0, [])))
  ensures o.Done? ==> o.plainSha == Hex(H(Utf8(o.plain, 0, [])))
  ensures o.Done? ==> (o.html == [] <==> forall c :: c in Md(pp) ==> IsWS(c))
  ensures o.Done? && o.html == [] ==> o.plain == [] && o.headings == 0 && o.links == 0 && o.code == 0 && o.tables == 0 && o.words == 0
  ensures o.Done? && o.html != [] ==> o.html[0] == 60
  ensures o.Done? ==> (o.words == 0 <==> forall c :: c in o.plain ==> IsWS(c))
  ensures o.Done? ==> 2 * o.words <= |o.plain| + 1
  ensures o.Done? && OptField(pp, U("table_support")) == Some(JBool(false)) ==> o.tables == 0
  ensures o.Done? && 124 !in Md(pp) ==> o.tables == 0
  ensures o.Done? && 35 !in Md(pp) ==> o.headings == 0
  ensures o.Done? && 96 !in Md(pp) && 126 !in Md(pp) ==> o.code == 0
  ensures o.Done? ==> o.headings + 2 * o.tables + o.code <= |Md(pp)| + 1
{
  o := Compute(pp, H);
  Props(pp, H);
}

method TwinComputeFull(pp: Opt<J>, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt<J>, H: seq<int> -> seq<int>)
{
  var o := TwinCompute(pp, H);
  assert o.Hang? ==> 8232 in Md(pp) || 8233 in Md(pp);
  assert o.Hang? <==> SHang(Lines(Md(pp)), 0, OptField(pp, U("table_support")) != Some(JBool(false)), MN);
  assert o.Done? ==> o.basis == U("utf8-bytes-no-normalization");
  assert o.Done? ==> o.inSha == Hex(H(Utf8(Md(pp), 0, [])));
  assert o.Done? ==> o.htmlSha == Hex(H(Utf8(o.html, 0, [])));
  assert o.Done? ==> o.plainSha == Hex(H(Utf8(o.plain, 0, [])));
  assert o.Done? ==> (o.html == [] <==> forall c :: c in Md(pp) ==> IsWS(c));
  assert o.Done? && o.html == [] ==> o.plain == [] && o.headings == 0 && o.links == 0 && o.code == 0 && o.tables == 0 && o.words == 0;
  assert o.Done? && o.html != [] ==> o.html[0] == 60;
  assert o.Done? ==> (o.words == 0 <==> forall c :: c in o.plain ==> IsWS(c));
  assert o.Done? ==> 2 * o.words <= |o.plain| + 1;
  assert o.Done? && OptField(pp, U("table_support")) == Some(JBool(false)) ==> o.tables == 0;
  assert o.Done? && 124 !in Md(pp) ==> o.tables == 0;
  assert o.Done? && 35 !in Md(pp) ==> o.headings == 0;
  assert o.Done? && 96 !in Md(pp) && 126 !in Md(pp) ==> o.code == 0;
  assert o.Done? ==> o.headings + 2 * o.tables + o.code <= |Md(pp)| + 1;
}

// Witness: a line that stops a paragraph but is not a heading (it holds U+2028), the case on which
// the kernel never returns.
lemma WitnessHangLine()
  ensures HeadPre([35, 32, 97, 8232, 98]) && !Heading([35, 32, 97, 8232, 98])
{
  var s := [35, 32, 97, 8232, 98];
  assert LeadFrom(s, 0) == 0;
  assert RunC(s, 1, 35) == 1; assert RunC(s, 0, 35) == 1;
  assert LeadFrom(s, 2) == 2; assert LeadFrom(s, 1) == 2;
  assert BackWS(s, 5) == 5; assert BackC(s, 5, 35) == 5;
  assert Lead(s) == 0;
  assert HeadText(s) == s[2..5];
  assert s[2..5][1] == 8232;
  assert 8232 in HeadText(s);
}

// Witness: UTF-8 bytes of a two-byte letter and of a lone high surrogate at the end.
lemma WitnessUtf8()
  ensures Utf8([233], 0, []) == [195, 169] && Utf8([55357], 0, []) == [240, 128, 128, 128]
{
}

// Witness: two words separated by a tab, and a text of whitespace only.
lemma WitnessWords()
  ensures W([97, 9, 98], 3) == 2 && W([32, 12288], 2) == 0
{
}
