// Target: art-194-digest-manifest-builder
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
// Exact model over int/bool/seq<char>; NO float types, NO assume/axiom.
// SHA-256/JCS hashing is external (driver-side); manifestHash is pinned as an
// opaque seq<char> input. All outputs are wrapped in opaque identity functions
// that are revealed only inside TwinCompute, so every ensures is informative.

datatype Entry = Entry(
  name: seq<char>,
  sha256: seq<char>,
  bytes: int,
  hasBytes: bool,
  hasMedia: bool,
  media: seq<char>
)

datatype Out = Out(
  mversion: seq<char>,
  purpose: seq<char>,
  sort: seq<char>,
  ecount: int,
  total: int,
  hastotal: bool,
  entries: seq<Entry>,
  c0: bool,
  c1: bool,
  c2: bool,
  c3: bool,
  allpass: bool,
  mhash: seq<char>
)

function {:opaque} HideInt(x: int): int { x }
function {:opaque} HideBool(b: bool): bool { b }
function {:opaque} HideStr(s: seq<char>): seq<char> { s }
function {:opaque} HideEntries(s: seq<Entry>): seq<Entry> { s }

function SumBytes(es: seq<Entry>, i: int): int
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i == |es| then 0
  else (if es[i].hasBytes then es[i].bytes else 0) + SumBytes(es, i + 1)
}

function AllHaveBytes(es: seq<Entry>, i: int): bool
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i == |es| then true else es[i].hasBytes && AllHaveBytes(es, i + 1)
}

lemma AllHaveBytesPrefix(es: seq<Entry>, i: int)
  requires 0 <= i <= |es|
  requires AllHaveBytes(es, i)
  ensures forall j :: i <= j < |es| ==> es[j].hasBytes
  decreases |es| - i
{
  if i < |es| {
    assert AllHaveBytes(es, i) == (es[i].hasBytes && AllHaveBytes(es, i + 1));
    AllHaveBytesPrefix(es, i + 1);
  }
}

lemma SumBytesNonneg(es: seq<Entry>, i: int)
  requires 0 <= i <= |es|
  requires forall j :: i <= j < |es| ==> es[j].hasBytes ==> es[j].bytes >= 0
  ensures SumBytes(es, i) >= 0
  decreases |es| - i
{
  if i < |es| {
    assert SumBytes(es, i) == (if es[i].hasBytes then es[i].bytes else 0) + SumBytes(es, i + 1);
    SumBytesNonneg(es, i + 1);
    if es[i].hasBytes { assert es[i].bytes >= 0; }
  }
}

lemma AllHaveBytesTotalNonneg(es: seq<Entry>)
  requires |es| > 0 && AllHaveBytes(es, 0)
  requires forall j :: 0 <= j < |es| ==> es[j].bytes >= 0
  ensures SumBytes(es, 0) >= 0
{
  AllHaveBytesPrefix(es, 0);
  SumBytesNonneg(es, 0);
}

method TwinCompute(
  purposeIn: seq<char>,
  sortKey: seq<char>,
  entries: seq<Entry>,
  hexOk: bool,
  namesOk: bool,
  digestsOk: bool,
  pathOk: bool,
  manifestHash: seq<char>
) returns (o: Out)
  requires sortKey == "name" || sortKey == "digest"
  // SPEC S1
  ensures o.mversion == "1.0"
  // SPEC S2
  ensures o.purpose == purposeIn
  // SPEC S3
  ensures o.sort == sortKey
  // SPEC S4
  ensures o.ecount == |entries|
  // SPEC S5
  ensures o.hastotal == (|entries| > 0 && AllHaveBytes(entries, 0))
  // SPEC S6
  ensures o.hastotal ==> o.total == SumBytes(entries, 0)
  // SPEC S7
  ensures !o.hastotal ==> o.total == 0
  // SPEC S8
  ensures o.c0 == hexOk && o.c1 == namesOk && o.c2 == digestsOk && o.c3 == pathOk
  // SPEC S9
  ensures o.allpass == (o.c0 && o.c1 && o.c2 && o.c3)
  // SPEC S10
  ensures o.entries == entries
  // SPEC S11
  ensures o.mhash == manifestHash
{
  var allB := |entries| > 0 && AllHaveBytes(entries, 0);
  var tot := SumBytes(entries, 0);
  if !allB { tot := 0; }

  var es: seq<Entry> := [];
  var i := 0;
  while i < |entries|
    invariant 0 <= i <= |entries|
    invariant es == entries[..i]
  {
    es := es + [entries[i]];
    i := i + 1;
  }
  assert es == entries;

  reveal HideStr();
  reveal HideInt();
  reveal HideBool();
  reveal HideEntries();

  o := Out(
    HideStr("1.0"),
    HideStr(purposeIn),
    HideStr(sortKey),
    HideInt(|entries|),
    HideInt(tot),
    HideBool(allB),
    HideEntries(es),
    HideBool(hexOk),
    HideBool(namesOk),
    HideBool(digestsOk),
    HideBool(pathOk),
    HideBool(hexOk && namesOk && digestsOk && pathOk),
    HideStr(manifestHash)
  );
}

method AssertS1(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.mversion == "1.0";
}

method AssertS2(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.purpose == purposeIn;
}

method AssertS3(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.sort == sortKey;
}

method AssertS4(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.ecount == |entries|;
}

method AssertS5(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.hastotal == (|entries| > 0 && AllHaveBytes(entries, 0));
}

method AssertS6(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.hastotal ==> o.total == SumBytes(entries, 0);
}

method AssertS7(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert !o.hastotal ==> o.total == 0;
}

method AssertS8(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.c0 == hexOk && o.c1 == namesOk && o.c2 == digestsOk && o.c3 == pathOk;
}

method AssertS9(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.allpass == (o.c0 && o.c1 && o.c2 && o.c3);
}

method AssertS10(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.entries == entries;
}

method AssertS11(purposeIn: seq<char>, sortKey: seq<char>, entries: seq<Entry>, hexOk: bool, namesOk: bool, digestsOk: bool, pathOk: bool, manifestHash: seq<char>)
  requires sortKey == "name" || sortKey == "digest"
{
  var o := TwinCompute(purposeIn, sortKey, entries, hexOk, namesOk, digestsOk, pathOk, manifestHash);
  assert o.mhash == manifestHash;
}
