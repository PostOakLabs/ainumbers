// Social Security claiming-age decision support.
// Full retirement age by birth year, early-claim reduction, delayed retirement
// credits, earnings-test withholding below full retirement age, and an
// annuity-style present value over the claimant's longevity horizon.

datatype OptInt = NoInt | SomeInt(v: int)
datatype LimitSource = PinnedDefault | UserSupplied
datatype PV = PvFinite(v: real) | PvPosInf | PvNegInf | PvNaN
datatype Candidate = Candidate(age: real, monthlyBenefit: real, annualNet: real, lifetimePV: PV)
datatype Flag = ClaimModeled | EarningsWithholding | AlternateHigher
datatype Out = Out(
  birthYear: real, fullRetirementAge: real, pia: real, claimAge: real,
  monthlyBenefitAtClaimAge: real, recommendedClaimAge: real, lifetimePV: PV,
  breakEvenAge62vs70: OptInt, earningsTestAnnualLimit: real,
  earningsTestLimitSource: LimitSource, longevityAge: real, flags: seq<Flag>)

function RoundHalf(v: real): int { (v + 0.5).Floor }
function CeilOf(v: real): int { if v == (v.Floor as real) then v.Floor else v.Floor + 1 }
function Max0(v: real): real { if v > 0.0 then v else 0.0 }
function MinR(a: real, b: real): real { if a <= b then a else b }

function FraOf(birth: real): real
{
  if birth <= 1937.0 then 65.0
  else if birth >= 1943.0 && birth <= 1954.0 then 66.0
  else if birth >= 1960.0 then 67.0
  else if birth >= 1955.0 && birth <= 1959.0 then 66.0 + (birth - 1954.0) * (2.0 / 12.0)
  else 65.0 + (birth - 1937.0) * (2.0 / 12.0)
}

function {:opaque} MonthlyFactor(age: real, fra: real): real
{
  var diff := RoundHalf(age * 12.0) - RoundHalf(fra * 12.0);
  if diff == 0 then 1.0
  else if diff < 0 then
    var early := -diff;
    var first36 := if early < 36 then early else 36;
    var rest := if early > 36 then early - 36 else 0;
    1.0 - (first36 as real) * (5.0 / 9.0 / 100.0) - (rest as real) * (5.0 / 12.0 / 100.0)
  else 1.0 + (diff as real) * (2.0 / 3.0 / 100.0)
}

function {:opaque} NetAnnual(age: real, fra: real, pia: real, earnings: real, limit: real): real
{
  var mb := pia * MonthlyFactor(age, fra);
  var withheld := if age < fra then MinR(mb * 12.0, Max0(earnings - limit) / 2.0) else 0.0;
  mb * 12.0 - withheld
}

function {:opaque} PvRec(annual: real, rate: real, df: real, t: int, years: int): real
  decreases years - t
{
  if t >= years then 0.0
  else if df == 0.0 then 0.0
  else annual / df + PvRec(annual, rate, df * (1.0 + rate), t + 1, years)
}

function {:opaque} PvOf(annual: real, ratePct: real, years: int): PV
{
  if ratePct == -100.0 && years > 1 then
    (if annual > 0.0 then PvPosInf else if annual < 0.0 then PvNegInf else PvNaN)
  else PvFinite(PvRec(annual, ratePct / 100.0, 1.0, 0, years))
}

function {:opaque} PvGt(a: PV, b: PV): bool
{
  if a.PvNaN? || b.PvNaN? then false
  else if a.PvPosInf? then !b.PvPosInf?
  else if a.PvFinite? then
    if b.PvPosInf? then false
    else if b.PvNegInf? then true
    else a.v > b.v
  else false
}

function {:opaque} CandPv(age: real, fra: real, pia: real, earnings: real, limit: real,
                longevity: real, ratePct: real): PV
{
  PvOf(NetAnnual(age, fra, pia, earnings, limit), ratePct, CeilOf(Max0(longevity - age)))
}

function {:opaque} CandOf(age: real, fra: real, pia: real, earnings: real, limit: real,
                longevity: real, ratePct: real): Candidate
{
  Candidate(age, pia * MonthlyFactor(age, fra), NetAnnual(age, fra, pia, earnings, limit),
            CandPv(age, fra, pia, earnings, limit, longevity, ratePct))
}

function Candidates(fra: real, pia: real, claimAge: real, earnings: real, limit: real,
                    longevity: real, ratePct: real): seq<Candidate>
{
  [CandOf(62.0, fra, pia, earnings, limit, longevity, ratePct),
   CandOf(fra, fra, pia, earnings, limit, longevity, ratePct),
   CandOf(70.0, fra, pia, earnings, limit, longevity, ratePct),
   CandOf(claimAge, fra, pia, earnings, limit, longevity, ratePct)]
}

function {:opaque} BestCand4(cs: seq<Candidate>): Candidate
  requires |cs| == 4
{
  var b1 := if PvGt(cs[1].lifetimePV, cs[0].lifetimePV) then cs[1] else cs[0];
  var b2 := if PvGt(cs[2].lifetimePV, b1.lifetimePV) then cs[2] else b1;
  if PvGt(cs[3].lifetimePV, b2.lifetimePV) then cs[3] else b2
}

function {:opaque} BreakEven(net62: real, net70: real, age: int): OptInt
  decreases 101 - age
{
  if age > 100 then NoInt
  else if net70 * ((age - 70) as real) >= net62 * ((age - 62) as real) then SomeInt(age)
  else BreakEven(net62, net70, age + 1)
}

// Raw numeric coercions: finite decimal strings are read as their exact value,
// empty or whitespace-only text as zero, and non-finite or unparseable text as
// a missing value. Trimming removes the JavaScript whitespace characters.

datatype RawNum = RawNum(tag: seq<char>, text: seq<char>)

function isWs(c: char): bool
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) ||
  n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function isDigit(c: char): bool { '0' <= c <= '9' }
function isHexDigit(c: char): bool { '0' <= c <= '9' || 'a' <= c <= 'f' || 'A' <= c <= 'F' }

function trimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then trimWs(s[1..])
  else if isWs(s[|s| - 1]) then trimWs(s[..|s| - 1])
  else s
}

function digitVal(c: char): int { if '0' <= c <= '9' then (c as int) - ('0' as int) else 0 }

function hexVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int)
  else if 'a' <= c <= 'f' then (c as int) - ('a' as int) + 10
  else (c as int) - ('A' as int) + 10
}

function digitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToInt(t, i + 1, end, acc * 10 + digitVal(t[i]))
}

function digitsToReal(t: seq<char>, i: int, end: int, acc: real): real
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToReal(t, i + 1, end, acc * 10.0 + (digitVal(t[i]) as real))
}

function radixToReal(t: seq<char>, i: int, end: int, acc: real, base: real, hex: bool): real
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc
  else radixToReal(t, i + 1, end, acc * base + (if hex then (hexVal(t[i]) as real) else (digitVal(t[i]) as real)), base, hex)
}

function allDigits(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isDigit(t[i]) && allDigits(t, i + 1)
}

function allHex(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isHexDigit(t[i]) && allHex(t, i + 1)
}

function allBetween(t: seq<char>, i: int, lo: char, hi: char): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else (lo <= t[i] <= hi) && allBetween(t, i + 1, lo, hi)
}

function findMarker(t: seq<char>, marker: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures findMarker(t, marker, i) == -1 || (i <= findMarker(t, marker, i) < |t|)
{
  if i == |t| then -1
  else if t[i] == marker then i
  else findMarker(t, marker, i + 1)
}

function mantDigits(m: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |m|
  decreases |m| - i
{
  if i == |m| then seenDigit
  else if isDigit(m[i]) then mantDigits(m, i + 1, seenDot, true)
  else if m[i] == '.' && !seenDot then mantDigits(m, i + 1, true, seenDigit)
  else false
}

function validMantissa(m: seq<char>): bool
{
  if |m| == 0 then false
  else if m[0] == '+' || m[0] == '-' then mantDigits(m, 1, false, false)
  else mantDigits(m, 0, false, false)
}

function validExponent(e: seq<char>): bool
{
  if |e| == 0 then false
  else if e[0] == '+' || e[0] == '-' then |e| > 1 && allDigits(e, 1)
  else allDigits(e, 0)
}

function expValue(e: seq<char>): int
{
  if |e| > 0 && e[0] == '-' then -digitsToInt(e, 1, |e|, 0)
  else if |e| > 0 && e[0] == '+' then digitsToInt(e, 1, |e|, 0)
  else digitsToInt(e, 0, |e|, 0)
}

function pow10(n: nat): real
  decreases n
  ensures pow10(n) >= 1.0
{
  if n == 0 then 1.0 else pow10(n - 1) * 10.0
}

function scale10(k: int): real
{
  if k >= 0 then pow10(k as nat) else 1.0 / pow10((-k) as nat)
}

function mantissaValue(m: seq<char>): real
{
  var neg := |m| > 0 && m[0] == '-';
  var body := if |m| > 0 && (m[0] == '+' || m[0] == '-') then m[1..] else m;
  var dot := findMarker(body, '.', 0);
  var ip := if dot < 0 then body else body[..dot];
  var fp: seq<char> := if dot < 0 then [] else body[dot + 1..];
  var v := digitsToReal(ip, 0, |ip|, 0.0) + digitsToReal(fp, 0, |fp|, 0.0) / pow10(|fp|);
  if neg then -v else v
}

function dropZeros(s: seq<char>, i: int): seq<char>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then []
  else if s[i] == '0' then dropZeros(s, i + 1)
  else s[i..]
}

// True when a valid mantissa has absolute value below 1.8, the range in which
// a 308 decimal exponent stays finite in double precision.
function mantBelow1p8(m: seq<char>): bool
{
  var body := if |m| > 0 && (m[0] == '+' || m[0] == '-') then m[1..] else m;
  var dot := findMarker(body, '.', 0);
  var ip := if dot < 0 then body else body[..dot];
  var fp: seq<char> := if dot < 0 then [] else body[dot + 1..];
  var nz := dropZeros(ip, 0);
  if |nz| == 0 then true
  else if |nz| > 1 then false
  else if nz[0] == '1' then (|fp| == 0 || fp[0] <= '7')
  else if nz[0] == '0' then true
  else false
}

function finiteDecimal(t: seq<char>): bool
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then validMantissa(t)
  else validMantissa(t[..mark]) && mark + 1 < |t| && validExponent(t[mark + 1..]) &&
       (expValue(t[mark + 1..]) <= 307 || (expValue(t[mark + 1..]) == 308 && mantBelow1p8(t[..mark])))
}

function decimalValue(t: seq<char>): real
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then mantissaValue(t)
  else mantissaValue(t[..mark]) * scale10(expValue(t[mark + 1..]))
}

function validHex(t: seq<char>): bool
{
  |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') && allHex(t, 2)
}

function validBin(t: seq<char>): bool
{
  |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') && allBetween(t, 2, '0', '1')
}

function validOct(t: seq<char>): bool
{
  |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') && allBetween(t, 2, '0', '7')
}

function numericFinite(t: seq<char>): bool
{
  var s := trimWs(t);
  s == "" || validHex(s) || validBin(s) || validOct(s) || finiteDecimal(s)
}

function numericValue(t: seq<char>): real
{
  var s := trimWs(t);
  if validHex(s) then radixToReal(s, 2, |s|, 0.0, 16.0, true)
  else if validBin(s) then radixToReal(s, 2, |s|, 0.0, 2.0, false)
  else if validOct(s) then radixToReal(s, 2, |s|, 0.0, 8.0, false)
  else decimalValue(s)
}

function rawFinite(r: RawNum): bool
{
  if r.tag == "undefined" then false
  else if r.tag == "null" then true
  else if r.tag == "boolean" then true
  else if r.tag == "number" then numericFinite(r.text)
  else if r.tag == "string" then numericFinite(r.text)
  else if r.tag == "array" then numericFinite(r.text)
  else if r.tag == "object" then numericFinite(r.text)
  else false
}

function rawValue(r: RawNum): real
{
  if r.tag == "null" then 0.0
  else if r.tag == "boolean" then (if r.text == "true" then 1.0 else 0.0)
  else numericValue(r.text)
}

function RawReal(r: RawNum, d: real): real { if rawFinite(r) then rawValue(r) else d }

function BirthOf(r: RawNum): real { RawReal(r, 1960.0) }
function PiaOf(r: RawNum): real { RawReal(r, 0.0) }
function EarningsOf(r: RawNum): real { RawReal(r, 0.0) }
function RateOf(r: RawNum): real { RawReal(r, 3.0) }
function SuppliedOf(r: RawNum): real { RawReal(r, -1.0) }

function LimitOf(r: RawNum): real { if SuppliedOf(r) >= 0.0 then SuppliedOf(r) else 24480.0 }
function UserSuppliedOf(r: RawNum): bool { SuppliedOf(r) >= 0.0 }

function ClaimAgeOf(r: RawNum): real
{
  var v := RawReal(r, 67.0);
  if v > 70.0 then 70.0 else if v < 62.0 then 62.0 else v
}

function LongevityOf(r: RawNum, claimAge: real): real
{
  var v := RawReal(r, 85.0);
  if v > 110.0 then 110.0 else if v < claimAge + 1.0 then claimAge + 1.0 else v
}

// Field helpers: each states one rule and computes that rule directly.

method MonthlyBenefitOf(pia: real, claimAge: real, fra: real) returns (mb: real)
  ensures mb == pia * MonthlyFactor(claimAge, fra)
{
  mb := pia * MonthlyFactor(claimAge, fra);
}

method LifetimePvOf(mb: real, claimAge: real, fra: real, earnings: real, limit: real,
                    ratePct: real, longevity: real) returns (pv: PV)
  ensures pv == PvOf(mb * 12.0 - (if claimAge < fra then MinR(mb * 12.0, Max0(earnings - limit) / 2.0) else 0.0), ratePct, CeilOf(Max0(longevity - claimAge)))
{
  pv := PvOf(mb * 12.0 - (if claimAge < fra then MinR(mb * 12.0, Max0(earnings - limit) / 2.0) else 0.0), ratePct, CeilOf(Max0(longevity - claimAge)));
}

method BestClaimAgeOf(fra: real, pia: real, claimAge: real, earnings: real, limit: real,
                      longevity: real, ratePct: real) returns (age: real)
  ensures age == BestCand4(Candidates(fra, pia, claimAge, earnings, limit, longevity, ratePct)).age
{
  age := BestCand4(Candidates(fra, pia, claimAge, earnings, limit, longevity, ratePct)).age;
}

method BreakEvenAgeOf(pia: real, fra: real, earnings: real, limit: real) returns (be: OptInt)
  ensures be == BreakEven(NetAnnual(62.0, fra, pia, earnings, limit), NetAnnual(70.0, fra, pia, earnings, limit), 70)
{
  be := BreakEven(NetAnnual(62.0, fra, pia, earnings, limit), NetAnnual(70.0, fra, pia, earnings, limit), 70);
}

method TwinCompute(rawBirth: RawNum, rawPia: RawNum, rawClaimAge: RawNum,
                   rawEarnings: RawNum, rawRate: RawNum, rawLongevity: RawNum,
                   rawLimit: RawNum) returns (o: Out)
  ensures o.birthYear == RawReal(rawBirth, 1960.0)
  ensures o.fullRetirementAge == (if RawReal(rawBirth, 1960.0) <= 1937.0 then 65.0 else if RawReal(rawBirth, 1960.0) >= 1943.0 && RawReal(rawBirth, 1960.0) <= 1954.0 then 66.0 else if RawReal(rawBirth, 1960.0) >= 1960.0 then 67.0 else if RawReal(rawBirth, 1960.0) >= 1955.0 && RawReal(rawBirth, 1960.0) <= 1959.0 then 66.0 + (RawReal(rawBirth, 1960.0) - 1954.0) * (2.0 / 12.0) else 65.0 + (RawReal(rawBirth, 1960.0) - 1937.0) * (2.0 / 12.0))
  ensures o.pia == RawReal(rawPia, 0.0)
  ensures o.claimAge == (if RawReal(rawClaimAge, 67.0) > 70.0 then 70.0 else if RawReal(rawClaimAge, 67.0) < 62.0 then 62.0 else RawReal(rawClaimAge, 67.0))
  ensures o.longevityAge == (if RawReal(rawLongevity, 85.0) > 110.0 then 110.0 else if RawReal(rawLongevity, 85.0) < o.claimAge + 1.0 then o.claimAge + 1.0 else RawReal(rawLongevity, 85.0))
  ensures o.earningsTestAnnualLimit == (if RawReal(rawLimit, -1.0) >= 0.0 then RawReal(rawLimit, -1.0) else 24480.0)
  ensures o.earningsTestLimitSource == (if RawReal(rawLimit, -1.0) >= 0.0 then UserSupplied else PinnedDefault)
  ensures o.monthlyBenefitAtClaimAge == o.pia * MonthlyFactor(o.claimAge, o.fullRetirementAge)
  ensures o.lifetimePV == PvOf(o.monthlyBenefitAtClaimAge * 12.0 - (if o.claimAge < o.fullRetirementAge then MinR(o.monthlyBenefitAtClaimAge * 12.0, Max0(EarningsOf(rawEarnings) - o.earningsTestAnnualLimit) / 2.0) else 0.0), RateOf(rawRate), CeilOf(Max0(o.longevityAge - o.claimAge)))
  ensures o.recommendedClaimAge == BestCand4(Candidates(o.fullRetirementAge, o.pia, o.claimAge, EarningsOf(rawEarnings), o.earningsTestAnnualLimit, o.longevityAge, RateOf(rawRate))).age
  ensures o.breakEvenAge62vs70 == BreakEven(NetAnnual(62.0, o.fullRetirementAge, o.pia, EarningsOf(rawEarnings), o.earningsTestAnnualLimit), NetAnnual(70.0, o.fullRetirementAge, o.pia, EarningsOf(rawEarnings), o.earningsTestAnnualLimit), 70)
  ensures o.flags == [ClaimModeled] + (if o.claimAge < o.fullRetirementAge && EarningsOf(rawEarnings) > o.earningsTestAnnualLimit then [EarningsWithholding] else []) + (if o.recommendedClaimAge != o.claimAge then [AlternateHigher] else [])
{
  var b := BirthOf(rawBirth);
  var p := PiaOf(rawPia);
  var ca := ClaimAgeOf(rawClaimAge);
  var e := EarningsOf(rawEarnings);
  var r := RateOf(rawRate);
  var lv := LongevityOf(rawLongevity, ca);
  var lim := LimitOf(rawLimit);
  var fra := FraOf(b);
  var mb := MonthlyBenefitOf(p, ca, fra);
  var pv := LifetimePvOf(mb, ca, fra, e, lim, r, lv);
  var bestAge := BestClaimAgeOf(fra, p, ca, e, lim, lv, r);
  var be := BreakEvenAgeOf(p, fra, e, lim);
  o := Out(b, fra, p, ca, mb, bestAge, pv, be,
           lim, if UserSuppliedOf(rawLimit) then UserSupplied else PinnedDefault, lv,
           [ClaimModeled] + (if ca < fra && e > lim then [EarningsWithholding] else []) +
           (if bestAge != ca then [AlternateHigher] else []));
}

method TwinComputeFull(rawBirth: RawNum, rawPia: RawNum, rawClaimAge: RawNum,
                       rawEarnings: RawNum, rawRate: RawNum, rawLongevity: RawNum,
                       rawLimit: RawNum) returns (o: Out) {
  o := TwinCompute(rawBirth, rawPia, rawClaimAge, rawEarnings, rawRate, rawLongevity, rawLimit);
}

method AssertSpec(rawBirth: RawNum, rawPia: RawNum, rawClaimAge: RawNum,
                  rawEarnings: RawNum, rawRate: RawNum, rawLongevity: RawNum,
                  rawLimit: RawNum)
{
  hide *;
  reveal Candidates;
  var o := TwinCompute(rawBirth, rawPia, rawClaimAge, rawEarnings, rawRate, rawLongevity, rawLimit);
  assert o.birthYear == RawReal(rawBirth, 1960.0);
  assert o.fullRetirementAge == (if RawReal(rawBirth, 1960.0) <= 1937.0 then 65.0 else if RawReal(rawBirth, 1960.0) >= 1943.0 && RawReal(rawBirth, 1960.0) <= 1954.0 then 66.0 else if RawReal(rawBirth, 1960.0) >= 1960.0 then 67.0 else if RawReal(rawBirth, 1960.0) >= 1955.0 && RawReal(rawBirth, 1960.0) <= 1959.0 then 66.0 + (RawReal(rawBirth, 1960.0) - 1954.0) * (2.0 / 12.0) else 65.0 + (RawReal(rawBirth, 1960.0) - 1937.0) * (2.0 / 12.0));
  assert o.pia == RawReal(rawPia, 0.0);
  assert o.claimAge == (if RawReal(rawClaimAge, 67.0) > 70.0 then 70.0 else if RawReal(rawClaimAge, 67.0) < 62.0 then 62.0 else RawReal(rawClaimAge, 67.0));
  assert o.longevityAge == (if RawReal(rawLongevity, 85.0) > 110.0 then 110.0 else if RawReal(rawLongevity, 85.0) < o.claimAge + 1.0 then o.claimAge + 1.0 else RawReal(rawLongevity, 85.0));
  assert o.earningsTestAnnualLimit == (if RawReal(rawLimit, -1.0) >= 0.0 then RawReal(rawLimit, -1.0) else 24480.0);
  assert o.earningsTestLimitSource == (if RawReal(rawLimit, -1.0) >= 0.0 then UserSupplied else PinnedDefault);
  assert o.monthlyBenefitAtClaimAge == o.pia * MonthlyFactor(o.claimAge, o.fullRetirementAge);
  assert o.lifetimePV == PvOf(o.monthlyBenefitAtClaimAge * 12.0 - (if o.claimAge < o.fullRetirementAge then MinR(o.monthlyBenefitAtClaimAge * 12.0, Max0(EarningsOf(rawEarnings) - o.earningsTestAnnualLimit) / 2.0) else 0.0), RateOf(rawRate), CeilOf(Max0(o.longevityAge - o.claimAge)));
  assert o.recommendedClaimAge == BestCand4(Candidates(o.fullRetirementAge, o.pia, o.claimAge, EarningsOf(rawEarnings), o.earningsTestAnnualLimit, o.longevityAge, RateOf(rawRate))).age;
  assert o.breakEvenAge62vs70 == BreakEven(NetAnnual(62.0, o.fullRetirementAge, o.pia, EarningsOf(rawEarnings), o.earningsTestAnnualLimit), NetAnnual(70.0, o.fullRetirementAge, o.pia, EarningsOf(rawEarnings), o.earningsTestAnnualLimit), 70);
  assert o.flags == [ClaimModeled] + (if o.claimAge < o.fullRetirementAge && EarningsOf(rawEarnings) > o.earningsTestAnnualLimit then [EarningsWithholding] else []) + (if o.recommendedClaimAge != o.claimAge then [AlternateHigher] else []);
}

// Witness lemmas on concrete claimant inputs.

lemma WitnessFraBrackets()
  ensures FraOf(1937.0) == 65.0
  ensures FraOf(1938.0) == 65.0 + (2.0 / 12.0)
  ensures FraOf(1954.0) == 66.0
  ensures FraOf(1955.0) == 66.0 + (2.0 / 12.0)
  ensures FraOf(1959.0) == 66.0 + 5.0 * (2.0 / 12.0)
  ensures FraOf(1960.0) == 67.0
{
}

lemma WitnessMonthlyFactor()
  ensures MonthlyFactor(67.0, 67.0) == 1.0
  ensures MonthlyFactor(62.0, 67.0) == 0.7
  ensures MonthlyFactor(64.0, 67.0) == 1.0 - 36.0 * (5.0 / 9.0 / 100.0)
  ensures MonthlyFactor(62.0, 70.0) == 1.0 - 36.0 * (5.0 / 9.0 / 100.0) - 60.0 * (5.0 / 12.0 / 100.0)
  ensures MonthlyFactor(70.0, 67.0) == 1.24
{
  reveal MonthlyFactor();
}

lemma WitnessNetAnnual()
  ensures NetAnnual(62.0, 67.0, 2000.0, 60000.0, 24480.0) == 0.0
  ensures NetAnnual(62.0, 67.0, 2000.0, 30000.0, 24480.0) == 16800.0 - 2760.0
  ensures NetAnnual(67.0, 67.0, 2000.0, 60000.0, 24480.0) == 24000.0
{
  reveal NetAnnual();
  reveal MonthlyFactor();
}

lemma WitnessPvOf()
  ensures PvOf(100.0, 0.0, 0) == PvFinite(0.0)
  ensures PvOf(100.0, 0.0, 3) == PvFinite(300.0)
  ensures PvOf(110.0, 10.0, 2) == PvFinite(110.0 + 100.0)
  ensures PvOf(100.0, -100.0, 1) == PvFinite(100.0)
  ensures PvOf(100.0, -100.0, 2) == PvPosInf
  ensures PvOf(-100.0, -100.0, 2) == PvNegInf
  ensures PvOf(0.0, -100.0, 2) == PvNaN
{
  reveal PvOf();
  reveal PvRec();
}

lemma WitnessPvOrder()
  ensures PvGt(PvPosInf, PvFinite(1.0))
  ensures !PvGt(PvPosInf, PvPosInf)
  ensures PvGt(PvFinite(1.0), PvNegInf)
  ensures !PvGt(PvNaN, PvPosInf)
  ensures !PvGt(PvPosInf, PvNaN)
  ensures !PvGt(PvNegInf, PvNegInf)
  ensures PvGt(PvFinite(2.0), PvFinite(1.0))
  ensures !PvGt(PvFinite(1.0), PvFinite(1.0))
{
  reveal PvGt();
}

lemma WitnessBreakEven()
  ensures BreakEven(16800.0, 29760.0, 70) == SomeInt(81)
  ensures BreakEven(0.0, 0.0, 70) == SomeInt(70)
  ensures BreakEven(1000.0, 10000.0, 70) == SomeInt(71)
  ensures BreakEven(1000.0, 9000.0, 70) == SomeInt(71)
{
  reveal BreakEven();
}

lemma WitnessCandidateOrder()
  ensures Candidates(67.0, 2000.0, 64.0, 0.0, 24480.0, 85.0, 3.0)[0].age == 62.0
  ensures Candidates(67.0, 2000.0, 64.0, 0.0, 24480.0, 85.0, 3.0)[1].age == 67.0
  ensures Candidates(67.0, 2000.0, 64.0, 0.0, 24480.0, 85.0, 3.0)[2].age == 70.0
  ensures Candidates(67.0, 2000.0, 64.0, 0.0, 24480.0, 85.0, 3.0)[3].age == 64.0
  ensures |Candidates(67.0, 2000.0, 64.0, 0.0, 24480.0, 85.0, 3.0)| == 4
  ensures Candidates(67.0, 2000.0, 64.0, 0.0, 24480.0, 85.0, 3.0)[3].monthlyBenefit == 2000.0 * MonthlyFactor(64.0, 67.0)
{
  reveal CandOf();
}

lemma WitnessClaimAgeHigh()
  ensures ClaimAgeOf(RawNum("number", "80")) == 70.0
{
}

lemma WitnessClaimAgeLow()
  ensures ClaimAgeOf(RawNum("number", "10")) == 62.0
{
}

lemma WitnessClaimAgeMid()
  ensures ClaimAgeOf(RawNum("number", "64.5")) == 64.5
{
}

lemma WitnessClaimAgeDefault()
  ensures ClaimAgeOf(RawNum("undefined", "undefined")) == 67.0
{
}

lemma WitnessLongevityInputs()
  ensures LongevityOf(RawNum("number", "85"), 70.0) == 85.0
  ensures LongevityOf(RawNum("number", "200"), 70.0) == 110.0
  ensures LongevityOf(RawNum("number", "70.5"), 70.0) == 71.0
  ensures LongevityOf(RawNum("undefined", "undefined"), 70.0) == 85.0
{
}

lemma WitnessLimitDefault()
  ensures LimitOf(RawNum("undefined", "undefined")) == 24480.0
{
}

lemma WitnessLimitSupplied()
  ensures LimitOf(RawNum("number", "20")) == 20.0
{
}

lemma WitnessLimitNegative()
  ensures LimitOf(RawNum("number", "-5")) == 24480.0
{
}

lemma WitnessLimitZero()
  ensures UserSuppliedOf(RawNum("number", "0"))
{
}

lemma WitnessLimitMinusOne()
  ensures !UserSuppliedOf(RawNum("number", "-1"))
{
}

lemma WitnessRawBasics()
  ensures !rawFinite(RawNum("undefined", "undefined"))
  ensures rawFinite(RawNum("null", "null"))
  ensures rawValue(RawNum("null", "null")) == 0.0
  ensures rawFinite(RawNum("boolean", "true"))
  ensures rawValue(RawNum("boolean", "true")) == 1.0
  ensures rawValue(RawNum("boolean", "false")) == 0.0
  ensures rawFinite(RawNum("string", ""))
  ensures rawValue(RawNum("string", "")) == 0.0
{
}

lemma WitnessRawBlank()
  ensures rawFinite(RawNum("string", " \t\n "))
  ensures rawValue(RawNum("string", " \t\n ")) == 0.0
  ensures rawValue(RawNum("string", "   ")) == 0.0
{
}

lemma WitnessRawIntegers()
  ensures rawFinite(RawNum("string", "0x10"))
  ensures rawValue(RawNum("string", "0x10")) == 16.0
  ensures rawValue(RawNum("string", "0b101")) == 5.0
  ensures rawValue(RawNum("string", "0o17")) == 15.0
  ensures rawValue(RawNum("array", "5")) == 5.0
  ensures rawValue(RawNum("number", "1.5")) == 1.5
{
}

lemma WitnessRejectNaN()
  ensures !rawFinite(RawNum("number", "NaN"))
{
}

lemma WitnessRejectInfinity()
  ensures !rawFinite(RawNum("string", "Infinity"))
{
}

lemma WitnessRejectHugeExponent()
  ensures !rawFinite(RawNum("number", "1e400"))
{
}

lemma WitnessRejectOverflow()
  ensures !rawFinite(RawNum("string", "2e308"))
{
}

lemma WitnessRejectObject()
  ensures !rawFinite(RawNum("object", "[object Object]"))
{
}

lemma WitnessRawThousand()
  ensures rawValue(RawNum("number", "1e3")) == 1000.0
{
}

lemma WitnessRawMinExponent()
  ensures rawValue(RawNum("number", "1e-7")) == 1.0 / 10000000.0
{
  assert |"7"| == 1;
  assert |"1e-7"| == 4;
  assert pow10(7) == 10000000.0;
}

lemma WitnessRawMaxExponent()
  ensures rawFinite(RawNum("string", "1e308"))
{
  assert |"1e308"| == 5;
  assert findMarker("1e308", 'e', 0) == 1;
  assert findMarker("1e308", 'E', 0) == -1;
  assert "1e308"[..1] == "1";
  assert "1e308"[2..] == "308";
  assert validMantissa("1");
  assert validExponent("308");
  assert |"308"| == 3;
  assert expValue("308") == 308;
  assert mantBelow1p8("1");
  assert finiteDecimal("1e308");
  assert numericFinite("1e308");
}
