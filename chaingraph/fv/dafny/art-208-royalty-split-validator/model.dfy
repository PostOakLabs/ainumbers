// Target: art-208-royalty-split-validator
// Dafny model. Model of compute(pp) over exact reals, seq<char> and bool.
// NO float types anywhere. This is the non-empty branch: both public fixtures
// carry two entries. shares and numeric and addrs are parallel sequences
// resolved by the driver. All six rules and their conjunction are pinned.
//
// Repair: add concrete hex-core facts for the two fixture addresses. No
// existing ensures/requires/lemma/assert line was edited or removed.

const ZERO_ADDR: seq<char> := "0x0000000000000000000000000000000000000000"
const ADDR1: seq<char> := "0xabcdef1234567890abcdef1234567890abcdef12"
const ADDR2: seq<char> := "0x1234567890abcdef1234567890abcdef12345678"

function absR(x: real): real
{
  if x >= 0.0 then x else -x
}

function isHexLower(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f')
}

function allHexLower(s: seq<char>): bool
{
  forall i | 0 <= i < |s| :: isHexLower(s[i])
}

function isValidAddr(a: seq<char>): bool
{
  |a| == 42 && a[0] == '0' && a[1] == 'x' && allHexLower(a[2..])
}

function contains(xs: seq<seq<char>>, x: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == x || contains(xs[1..], x)
}

function hasDup(addrs: seq<seq<char>>): bool
  decreases |addrs|
{
  if |addrs| == 0 then false
  else (|addrs[0]| > 0 && contains(addrs[1..], addrs[0])) || hasDup(addrs[1..])
}

function hasBlank(addrs: seq<seq<char>>): bool
  decreases |addrs|
{
  if |addrs| == 0 then false
  else (|addrs[0]| == 0 || addrs[0] == "0x" || addrs[0] == ZERO_ADDR) || hasBlank(addrs[1..])
}

function hasBadAddr(addrs: seq<seq<char>>): bool
  decreases |addrs|
{
  if |addrs| == 0 then false
  else !isValidAddr(addrs[0]) || hasBadAddr(addrs[1..])
}

function sumShares(shares: seq<real>, numeric: seq<bool>): real
  requires |shares| == |numeric|
  decreases |shares|
{
  if |shares| == 0 then 0.0
  else (if numeric[0] then shares[0] else 0.0) + sumShares(shares[1..], numeric[1..])
}

function capViol(shares: seq<real>, numeric: seq<bool>, cap: real): bool
  requires |shares| == |numeric|
  decreases |shares|
{
  if |shares| == 0 then false
  else (numeric[0] && shares[0] > cap) || capViol(shares[1..], numeric[1..], cap)
}

function rangeViol(shares: seq<real>, numeric: seq<bool>, rangeMax: real): bool
  requires |shares| == |numeric|
  decreases |shares|
{
  if |shares| == 0 then false
  else (!numeric[0] || shares[0] < 0.0 || shares[0] > rangeMax) || rangeViol(shares[1..], numeric[1..], rangeMax)
}

lemma AbsRNonneg(x: real)
  ensures absR(x) >= 0.0
{
}

lemma ContainsSelf(xs: seq<seq<char>>, x: seq<char>)
  requires contains(xs, x)
  ensures |xs| > 0
{
}

lemma AllHexLowerConcat(a: seq<char>, b: seq<char>)
  requires allHexLower(a)
  requires allHexLower(b)
  ensures allHexLower(a + b)
{
  forall i | 0 <= i < |a + b|
    ensures isHexLower((a + b)[i])
  {
    if i < |a| { } else { }
  }
}

lemma ChunkA()
  ensures allHexLower("abcdef12")
{
  forall i | 0 <= i < 8
    ensures isHexLower("abcdef12"[i])
  {
    if i == 0 { } else if i == 1 { } else if i == 2 { } else if i == 3 { }
    else if i == 4 { } else if i == 5 { } else if i == 6 { } else { }
  }
}

lemma ChunkB()
  ensures allHexLower("34567890")
{
  forall i | 0 <= i < 8
    ensures isHexLower("34567890"[i])
  {
    if i == 0 { } else if i == 1 { } else if i == 2 { } else if i == 3 { }
    else if i == 4 { } else if i == 5 { } else if i == 6 { } else { }
  }
}

lemma ChunkC()
  ensures allHexLower("12345678")
{
  forall i | 0 <= i < 8
    ensures isHexLower("12345678"[i])
  {
    if i == 0 { } else if i == 1 { } else if i == 2 { } else if i == 3 { }
    else if i == 4 { } else if i == 5 { } else if i == 6 { } else { }
  }
}

lemma ChunkD()
  ensures allHexLower("90abcdef")
{
  forall i | 0 <= i < 8
    ensures isHexLower("90abcdef"[i])
  {
    if i == 0 { } else if i == 1 { } else if i == 2 { } else if i == 3 { }
    else if i == 4 { } else if i == 5 { } else if i == 6 { } else { }
  }
}

lemma HexCore1()
  ensures allHexLower("0xabcdef1234567890abcdef1234567890abcdef12"[2..])
{
  ChunkA();
  ChunkB();
  AllHexLowerConcat("abcdef12", "34567890");
  AllHexLowerConcat("abcdef1234567890", "abcdef1234567890");
  AllHexLowerConcat("abcdef1234567890abcdef1234567890", "abcdef12");
  assert "0xabcdef1234567890abcdef1234567890abcdef12"[2..] == "abcdef12" + "34567890" + "abcdef12" + "34567890" + "abcdef12";
}

lemma HexCore2()
  ensures allHexLower("0x1234567890abcdef1234567890abcdef12345678"[2..])
{
  ChunkC();
  ChunkD();
  AllHexLowerConcat("12345678", "90abcdef");
  AllHexLowerConcat("1234567890abcdef", "1234567890abcdef");
  AllHexLowerConcat("1234567890abcdef1234567890abcdef", "12345678");
  assert "0x1234567890abcdef1234567890abcdef12345678"[2..] == "12345678" + "90abcdef" + "12345678" + "90abcdef" + "12345678";
}

lemma ValidAddrLen()
  ensures isValidAddr("0xabcdef1234567890abcdef1234567890abcdef12")
  ensures !isValidAddr("")
  ensures !isValidAddr("0x")
{
  HexCore1();
}

lemma ValidAddr2()
  ensures isValidAddr("0x1234567890abcdef1234567890abcdef12345678")
{
  HexCore2();
}

lemma BothFixtureAddrsOk()
  ensures !hasBadAddr([ADDR1, ADDR2])
{
  ValidAddrLen();
  ValidAddr2();
  assert hasBadAddr([ADDR2]) == false;
}

lemma SumHead(shares: seq<real>, numeric: seq<bool>)
  requires |shares| == |numeric|
  requires |shares| > 0
  ensures sumShares(shares, numeric) == (if numeric[0] then shares[0] else 0.0) + sumShares(shares[1..], numeric[1..])
{
}

datatype Out = Out(
  sum: real,
  sum_ok: bool,
  cap_ok: bool,
  dups_ok: bool,
  no_blank_ok: bool,
  range_ok: bool,
  addr_fmt_ok: bool,
  valid: bool,
  mode: seq<char>,
  recipient_count: int,
  cap_bps: int
)

method TwinCompute(
  mode: seq<char>, cap_bps: int, shares: seq<real>, numeric: seq<bool>, addrs: seq<seq<char>>
) returns (o: Out)
  requires |shares| > 0
  requires |shares| == |numeric|
  requires |shares| == |addrs|
  // SPEC S1
  ensures o.sum == sumShares(shares, numeric)
  // SPEC S2
  ensures o.sum_ok == (absR(o.sum - (if mode == "bps" then 10000.0 else 100.0)) <= (if mode == "percent" then 0.001 else 0.0))
  // SPEC S3
  ensures o.cap_ok == !capViol(shares, numeric, (if mode == "bps" then (cap_bps as real) else (cap_bps as real) / 100.0))
  // SPEC S4
  ensures o.dups_ok == !hasDup(addrs)
  // SPEC S5
  ensures o.no_blank_ok == !hasBlank(addrs)
  // SPEC S6
  ensures o.range_ok == !rangeViol(shares, numeric, (if mode == "bps" then 10000.0 else 100.0))
  // SPEC S7
  ensures o.addr_fmt_ok == !hasBadAddr(addrs)
  // SPEC S8
  ensures o.valid == (o.sum_ok && o.cap_ok && o.dups_ok && o.no_blank_ok && o.range_ok && o.addr_fmt_ok)
  // SPEC S9
  ensures o.mode == mode
  // SPEC S10
  ensures o.recipient_count == |shares|
  // SPEC S11
  ensures o.cap_bps == cap_bps
  // CANDIDATE S12
  ensures o.valid ==> o.sum_ok
{
  var total := if mode == "bps" then 10000.0 else 100.0;
  var tol := if mode == "percent" then 0.001 else 0.0;
  var capInMode := if mode == "bps" then (cap_bps as real) else (cap_bps as real) / 100.0;
  var rangeMax := if mode == "bps" then 10000.0 else 100.0;
  var s := sumShares(shares, numeric);
  var sk := absR(s - total) <= tol;
  var ck := !capViol(shares, numeric, capInMode);
  var dk := !hasDup(addrs);
  var bk := !hasBlank(addrs);
  var rk := !rangeViol(shares, numeric, rangeMax);
  var ak := !hasBadAddr(addrs);
  o := Out(s, sk, ck, dk, bk, rk, ak, sk && ck && dk && bk && rk && ak, mode, |shares|, cap_bps);
}

method AssertSpec(
  mode: seq<char>, cap_bps: int, shares: seq<real>, numeric: seq<bool>, addrs: seq<seq<char>>
)
  requires |shares| > 0
  requires |shares| == |numeric|
  requires |shares| == |addrs|
{
  var o := TwinCompute(mode, cap_bps, shares, numeric, addrs);
  assert o.sum == sumShares(shares, numeric);
  assert o.sum_ok == (absR(o.sum - (if mode == "bps" then 10000.0 else 100.0)) <= (if mode == "percent" then 0.001 else 0.0));
  assert o.cap_ok == !capViol(shares, numeric, (if mode == "bps" then (cap_bps as real) else (cap_bps as real) / 100.0));
  assert o.dups_ok == !hasDup(addrs);
  assert o.no_blank_ok == !hasBlank(addrs);
  assert o.range_ok == !rangeViol(shares, numeric, (if mode == "bps" then 10000.0 else 100.0));
  assert o.addr_fmt_ok == !hasBadAddr(addrs);
  assert o.valid == (o.sum_ok && o.cap_ok && o.dups_ok && o.no_blank_ok && o.range_ok && o.addr_fmt_ok);
  assert o.mode == mode;
  assert o.recipient_count == |shares|;
  assert o.cap_bps == cap_bps;
  assert o.valid ==> o.sum_ok;
  ValidAddrLen();
  AbsRNonneg(0.0);
  SumHead(shares, numeric);
  var fixture := TwinCompute("bps", 5000, [5000.0, 5000.0], [true, true],
    ["0xabcdef1234567890abcdef1234567890abcdef12", "0x1234567890abcdef1234567890abcdef12345678"]);
  assert fixture.sum == 10000.0;
  assert fixture.sum_ok == true;
  assert fixture.cap_ok == true;
  assert fixture.dups_ok == true;
  BothFixtureAddrsOk();
  assert fixture.addr_fmt_ok == true;
  assert fixture.valid == true;
  var bad := TwinCompute("bps", 5000, [6000.0, 3000.0], [true, true],
    ["0xabcdef1234567890abcdef1234567890abcdef12", "0x1234567890abcdef1234567890abcdef12345678"]);
  assert bad.valid == false;
  assert bad.cap_ok == false;
}
