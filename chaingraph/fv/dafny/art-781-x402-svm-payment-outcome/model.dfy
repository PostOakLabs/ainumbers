// Model of an x402 exact-scheme Solana payment outcome verifier.
// Text is a sequence of UTF-16 code units. Numbers carry their exact value.
// The sha256 hash, the Ed25519 on-curve test and Ed25519 signature verification are function parameters.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype SOpt = SNone | SSome(s: str)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>) | ONaN | OInf | ONegInf

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function At(s: seq<int>, i: int): int { if 0 <= i < |s| then s[i] else 0 }
function Zeros(n: int): seq<int> decreases n { if n <= 0 then [] else [0] + Zeros(n - 1) }
function Ones(n: int): seq<int> decreases n { if n <= 0 then [] else [49] + Ones(n - 1) }
function PairSeq(ks: seq<str>, vs: seq<J>): seq<(str, J)> { seq(|ks|, i requires 0 <= i < |ks| => (ks[i], if i < |vs| then vs[i] else JNull)) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Has(m: seq<(str, J)>, k: str): bool { Find(m, k).Some? }
function HasField(v: J, k: str): bool { match v case JObj(ks, vs) => Has(PairSeq(ks, vs), k) case _ => false }
function P(v: J, k: str): J {
  match v
  case JObj(ks, vs) => var f := Find(PairSeq(ks, vs), k); if f.Some? then f.v else JNull
  case _ => JNull
}
function IsObj(v: J): bool { v.JObj? }
function IsArr(v: J): bool { v.JArr? }
function Stri(v: J): str { match v case JStr(s) => s case _ => [] }
function SO(o: Opt): str { match o case None => [] case Some(v) => match v case JStr(s) => s case _ => [] }
function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }

// ---- integer and string helpers ----
function DecPos(n: int): str requires n >= 0 decreases n { if n < 10 then [48 + n] else DecPos(n / 10) + [48 + (n % 10)] }
function DecInt(n: int): str { if n < 0 then U("-") + DecPos(-n) else DecPos(n) }
function DigVal(c: int): int { if 48 <= c <= 57 then c - 48 else -1 }
function DecAll(s: seq<int>, i: int): bool requires 0 <= i decreases |s| - i {
  if i >= |s| then true
  else if 48 <= s[i] <= 57 then
    if i == 0 && |s| > 1 && s[0] == 48 then false else DecAll(s, i + 1)
  else false
}
function DecNum(s: seq<int>, i: int): int requires 0 <= i decreases |s| - i {
  if i >= |s| then 0 else DigVal(s[i]) * Pow10(|s| - 1 - i) + DecNum(s, i + 1)
}
function Pow10(n: int): int decreases n { if n <= 0 then 1 else 10 * Pow10(n - 1) }
datatype IntOpt = INone | ISome(v: int)
function ParseU64(v: J): IntOpt {
  match v
  case JStr(s) => if |s| == 0 || |s| > 20 || !DecAll(s, 0) then INone else var n := DecNum(s, 0); if n <= 18446744073709551615 then ISome(n) else INone
  case _ => INone
}
function ParseU16(v: J): IntOpt {
  match v
  case JStr(s) => if |s| == 0 || !DecAll(s, 0) then INone else var n := DecNum(s, 0); if n <= 65535 then ISome(n) else INone
  case _ => INone
}
// JavaScript trim set.
function Space(c: int): bool { c == 9 || (10 <= c <= 13) || c == 32 || c == 160 || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF }
function TrimFrom(s: str, i: int): int requires 0 <= i decreases |s| - i { if i < |s| && Space(s[i]) then TrimFrom(s, i + 1) else i }
function TrimEnd(s: str, i: int): int requires 0 <= i <= |s| decreases i { if i > 0 && Space(s[i - 1]) then TrimEnd(s, i - 1) else i }
function TrimCount(s: str, i: int): int requires 0 <= i decreases |s| - i { if i < |s| && Space(s[i]) then 1 + TrimCount(s, i + 1) else 0 }

// ---- base58 and hashing/address helpers ----
function B58S(): str { U("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz") }
function B58IdxFrom(s: str, c: int, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then -1 else if s[i] == c then i else B58IdxFrom(s, c, i + 1) }
function B58Idx(c: int): int { if c < 0 || c > 127 then -1 else B58IdxFrom(B58S(), c, 0) }
function B58ValidAll(s: seq<int>, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else B58Idx(s[i]) >= 0 && B58ValidAll(s, i + 1) }
function Pow58(n: int): int decreases n { if n <= 0 then 1 else 58 * Pow58(n - 1) }
function B58Num(s: seq<int>, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else B58Idx(s[i]) * Pow58(|s| - 1 - i) + B58Num(s, i + 1) }
function LeadOnes(s: seq<int>, i: int): int requires 0 <= i decreases |s| - i { if i < |s| && s[i] == 49 then 1 + LeadOnes(s, i + 1) else 0 }
function IntToBE(n: int): seq<int> decreases n { if n <= 0 then [] else IntToBE(n / 256) + [n % 256] }
datatype BytesRes = Bad | Good(b: seq<int>)
function B58Dec(s: seq<int>): BytesRes {
  if !B58ValidAll(s, 0) then Bad
  else var z := LeadOnes(s, 0); var n := B58Num(s, 0);
    Good(Zeros(z) + IntToBE(n))
}
function LeadZeroBytes(b: seq<int>, i: int): int requires 0 <= i decreases |b| - i { if i < |b| && b[i] == 0 then 1 + LeadZeroBytes(b, i + 1) else 0 }
function Pow256(n: int): int decreases n { if n <= 0 then 1 else 256 * Pow256(n - 1) }
function BytesNum(b: seq<int>, i: int): int requires 0 <= i decreases |b| - i { if i >= |b| then 0 else b[i] * Pow256(|b| - 1 - i) + BytesNum(b, i + 1) }
function B58Char(d: int): int { if 0 <= d < 58 then At(B58S(), d) else 0 }
function B58Dig(n: int): seq<int> decreases n { if n <= 0 then [] else B58Dig(n / 58) + [B58Char(n % 58)] }
function B58Enc(b: seq<int>): seq<int> {
  var z := LeadZeroBytes(b, 0); var n := BytesNum(b, 0);
  if n == 0 then Ones(z + 1)
  else Ones(z) + B58Dig(n)
}
datatype BytesOpt = BNone | BSome(b: seq<int>)
function ParseAddr(v: J): BytesOpt {
  match v
  case JStr(s) =>
    if |s| == 0 || |s| > 64 then BNone
    else (match B58Dec(s) case Bad => BNone case Good(b) => if |b| == 32 then BSome(b) else BNone)
  case _ => BNone
}
function HexVal(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
function HexValid(s: seq<int>, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else HexVal(s[i]) >= 0 && HexValid(s, i + 1) }
function HexLoop(s: seq<int>, i: int, acc: seq<int>): seq<int> requires 0 <= i decreases |s| - i { if i + 1 >= |s| then acc else HexLoop(s, i + 2, acc + [HexVal(s[i]) * 16 + HexVal(s[i + 1])]) }
function HexToBytes(s: seq<int>): BytesOpt { if |s| % 2 != 0 || !HexValid(s, 0) then BNone else BSome(HexLoop(s, 0, [])) }
function HexField(v: J): BytesOpt { match v case JStr(s) => HexToBytes(s) case _ => BNone }
function HexOf(b: seq<int>, i: int, acc: str): str requires 0 <= i decreases |b| - i {
  if i >= |b| then acc
  else var lo := b[i] % 16; var hi := b[i] / 16;
    HexOf(b, i + 1, acc + [if hi < 10 then 48 + hi else 87 + hi, if lo < 10 then 48 + lo else 87 + lo])
}
function Hex(b: seq<int>): str { HexOf(b, 0, []) }
function Utf8LenFrom(s: str, i: int): int requires 0 <= i decreases |s| - i {
  if i >= |s| then 0 else
  var c := s[i];
  if c < 0x80 then 1 + Utf8LenFrom(s, i + 1)
  else if c < 0x800 then 2 + Utf8LenFrom(s, i + 1)
  else if 0xD800 <= c <= 0xDBFF && i + 1 < |s| then
    if 0xDC00 <= s[i + 1] <= 0xDFFF then 4 + Utf8LenFrom(s, i + 2) else 3 + Utf8LenFrom(s, i + 1)
  else if 0xD800 <= c <= 0xDFFF then 3 + Utf8LenFrom(s, i + 1)
  else 3 + Utf8LenFrom(s, i + 1)
}
function Utf8Len(s: str): int { Utf8LenFrom(s, 0) }
function ABytes(): seq<int> { match B58Dec(U("ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL")) case Good(b) => b case Bad => [] }
function ClassicAddr(): str { U("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA") }
function Token22Addr(): str { U("TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb") }
function TPAddr(tp: str): str { if tp == U("spl-token") then ClassicAddr() else if tp == U("token-2022") then Token22Addr() else [] }
function TPBytes(tp: str): seq<int> { match B58Dec(TPAddr(tp)) case Good(b) => b case Bad => [] }
function HasConcat(parts: seq<seq<int>>): seq<int> decreases |parts| { if |parts| == 0 then [] else parts[0] + HasConcat(parts[1..]) }
function Marker(): seq<int> { U("ProgramDerivedAddress") }
function DeriveAt(seed: seq<seq<int>>, bump: int, prog: seq<int>, Hs: seq<int> -> seq<int>): seq<int> {
  Hs(HasConcat(seed + [[bump] + prog + Marker()]))
}
datatype AtaRes = ANone | AOk(bytes: seq<int>, bump: int)
function FindBump(seed: seq<seq<int>>, prog: seq<int>, bump: int, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): AtaRes decreases bump {
  if bump < 1 then ANone
  else var h := DeriveAt(seed, bump, prog, Hs); if !OC(h) then AOk(h, bump) else FindBump(seed, prog, bump - 1, Hs, OC)
}
function AtaFor(wallet: seq<int>, tp: str, mint: seq<int>, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): AtaRes {
  FindBump([wallet, TPBytes(tp), mint], ABytes(), 255, Hs, OC)
}
function AtaAddr(r: AtaRes): SOpt { match r case ANone => SNone case AOk(b, _) => SSome(B58Enc(b)) }
function AtaBump(r: AtaRes): int { match r case ANone => 0 case AOk(_, n) => n }

// ---- parsed instructions ----
function ValidKind(k: J): bool {
  match k
  case JStr(s) => s == U("transfer_checked") || s == U("memo") || s == U("compute_unit_limit") || s == U("compute_unit_price") || s == U("create_idempotent") || s == U("other")
  case _ => false
}
function ValidTP(v: J): bool { match v case JStr(s) => s == U("spl-token") || s == U("token-2022") case _ => false }
function AsIntIn(v: J, lo: int, hi: int): IntOpt {
  match v
  case JNum(r, t) => if r < (lo as real) || r > (hi as real) then INone else var n := r.Floor; if r == (n as real) then ISome(n) else INone
  case _ => INone
}
datatype StrSeqOpt = SSSNone | SSSSome(s: seq<str>)
function ExtractAddrs(a: seq<J>, i: int): seq<str> requires 0 <= i decreases |a| - i { if i >= |a| then [] else [Stri(a[i])] + ExtractAddrs(a, i + 1) }
function AllAddrs(a: seq<J>, i: int): bool requires 0 <= i decreases |a| - i { if i >= |a| then true else ParseAddr(a[i]).BSome? && AllAddrs(a, i + 1) }
function ParseAddrArr(v: J): StrSeqOpt { match v case JArr(a) => if AllAddrs(a, 0) then SSSSome(ExtractAddrs(a, 0)) else SSSNone case _ => SSSNone }
datatype Inst =
  ITransfer(index: int, tp: str, source: str, mint: str, dest: str, auth: str, amount: int, amountS: str, decimals: int, isInner: bool)
| IMemo(index: int, text: str, isInner: bool)
| IComputeLimit(index: int, units: int, isInner: bool)
| IComputePrice(index: int, micro: int, microS: str, isInner: bool)
| ICreateIdem(index: int, accounts: seq<str>, isInner: bool)
| IOther(index: int, program: str, accounts: seq<str>, isInner: bool)
datatype InstRes = IROk(x: Inst) | IRErr(code: str)
function ParseInst(raw: J, idx: int): InstRes {
  if !raw.JObj? then IRErr(U("instruction_malformed"))
  else
    var kind := P(raw, U("kind"));
    if !ValidKind(kind) then IRErr(U("instruction_malformed"))
    else
      var isInField := Find(PairSeq(raw.ks, raw.vs), U("is_inner"));
      if isInField.Some? && !(isInField.v.JBool?) then IRErr(U("instruction_malformed"))
      else
        var isInner := isInField.Some? && isInField.v.JBool? && isInField.v.b;
        if Stri(kind) == U("transfer_checked") then
          if !ValidTP(P(raw, U("token_program"))) then IRErr(U("instruction_malformed")) else
          if !ParseAddr(P(raw, U("source"))).BSome? then IRErr(U("instruction_malformed")) else
          if !ParseAddr(P(raw, U("mint"))).BSome? then IRErr(U("instruction_malformed")) else
          if !ParseAddr(P(raw, U("destination"))).BSome? then IRErr(U("instruction_malformed")) else
          if !ParseAddr(P(raw, U("authority"))).BSome? then IRErr(U("instruction_malformed")) else
          match ParseU64(P(raw, U("amount"))) case INone => IRErr(U("instruction_malformed")) case ISome(amt) =>
          match AsIntIn(P(raw, U("decimals")), 0, 9) case INone => IRErr(U("instruction_malformed")) case ISome(dec) =>
            IROk(ITransfer(idx, Stri(P(raw, U("token_program"))), Stri(P(raw, U("source"))), Stri(P(raw, U("mint"))), Stri(P(raw, U("destination"))), Stri(P(raw, U("authority"))), amt, Stri(P(raw, U("amount"))), dec, isInner))
        else if Stri(kind) == U("memo") then
          match P(raw, U("text")) case JStr(t) => IROk(IMemo(idx, t, isInner)) case _ => IRErr(U("instruction_malformed"))
        else if Stri(kind) == U("compute_unit_limit") then
          match AsIntIn(P(raw, U("units")), 0, 4294967295) case ISome(u) => IROk(IComputeLimit(idx, u, isInner)) case INone => IRErr(U("instruction_malformed"))
        else if Stri(kind) == U("compute_unit_price") then
          match ParseU64(P(raw, U("micro_lamports"))) case ISome(m) => IROk(IComputePrice(idx, m, Stri(P(raw, U("micro_lamports"))), isInner)) case INone => IRErr(U("instruction_malformed"))
        else if Stri(kind) == U("create_idempotent") then
          match ParseAddrArr(P(raw, U("accounts"))) case SSSSome(accs) => IROk(ICreateIdem(idx, accs, isInner)) case SSSNone => IRErr(U("instruction_malformed"))
        else
          if !ParseAddr(P(raw, U("program_id"))).BSome? then IRErr(U("instruction_malformed")) else
          match ParseAddrArr(P(raw, U("accounts"))) case SSSSome(accs) => IROk(IOther(idx, Stri(P(raw, U("program_id"))), accs, isInner)) case SSSNone => IRErr(U("instruction_malformed"))
}
datatype InstsRes = IListOk(xs: seq<Inst>) | IListErr(code: str)
function ParseInsts(a: seq<J>, i: int): InstsRes requires 0 <= i decreases |a| - i {
  if i >= |a| then IListOk([])
  else match ParseInst(a[i], i) case IRErr(e) => IListErr(e) case IROk(x) => match ParseInsts(a, i + 1) case IListErr(e) => IListErr(e) case IListOk(rest) => IListOk([x] + rest)
}

// ---- parsed package ----
datatype ValidPkg = ValidPkg(assetS: str, assetB: seq<int>, reqAmt: int, payToS: str, payToB: seq<int>, feeS: str, memo: SOpt, vers: seq<int>, txLegacy: bool, txVer: int, insts: seq<Inst>, declTP: str, mintDec: int, feeDecl: bool, feeBps: int, feeMax: int, sig: SOptSeq)
datatype SOptSeq = SQNone | SQSome(items: seq<SigCheck>)
datatype SigCheck = SigCheck(pkS: str, msgS: str, sigS: str, valid: bool)
datatype PkgRes = PkgOk(p: ValidPkg) | PkgErr(code: str)
function ValidVersions(v: J): IntsOpt {
  match v
  case JArr(a) => if AllVers(a, 0) then IVSome(ExtractVers(a, 0)) else IVNone
  case _ => IVNone
}
datatype IntsOpt = IVNone | IVSome(xs: seq<int>)
function AllVers(a: seq<J>, i: int): bool requires 0 <= i decreases |a| - i {
  if i >= |a| then true else match a[i] case JNum(r, _) => (r == 0.0 || r == 1.0) && (r as int) as real == r && AllVers(a, i + 1) case _ => false
}
function ExtractVers(a: seq<J>, i: int): seq<int> requires 0 <= i decreases |a| - i { if i >= |a| then [] else (match a[i] case JNum(r, _) => [r.Floor] case _ => [0]) + ExtractVers(a, i + 1) }
// signature parsing
datatype SigRes = SROk(items: seq<SigCheck>) | SRErr(code: str)
function ParseSigs(v: J, VS: (seq<int>, seq<int>, seq<int>) -> bool, i: int): SigRes requires 0 <= i decreases if v.JArr? then |v.a| - i else 0 {
  match v
  case JArr(a) =>
    if i >= |a| then SROk([]) else
    (match ParseSig1(a[i], VS, i) case SRErr(e) => SRErr(e) case SROk(one) => (match ParseSigs(v, VS, i + 1) case SRErr(e) => SRErr(e) case SROk(rest) => SROk(one + rest)))
  case _ => SRErr(U("signature_check_malformed"))
}
function ParseSig1(sc: J, VS: (seq<int>, seq<int>, seq<int>) -> bool, i: int): SigRes {
  if !sc.JObj? then SRErr(U("signature_check_malformed")) else
  if !ParseAddr(P(sc, U("public_key"))).BSome? then SRErr(U("signature_check_malformed")) else
  match HexField(P(sc, U("message_hex"))) case BNone => SRErr(U("signature_check_malformed")) case BSome(msg) =>
  match HexField(P(sc, U("signature_hex"))) case BNone => SRErr(U("signature_check_malformed")) case BSome(sig) =>
  if |sig| != 64 then SRErr(U("signature_check_malformed"))
  else
    match ParseAddr(P(sc, U("public_key"))) case BSome(pk) =>
      var ok := VS(sig, msg, pk);
      SROk([SigCheck(Stri(P(sc, U("public_key"))), Stri(P(sc, U("message_hex"))), Stri(P(sc, U("signature_hex"))), ok)])
    case BNone => SRErr(U("signature_check_malformed"))
}

// ---- top-level validation (refusal codes) ----
function ParseAll(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool): PkgRes {
  var rq := P(pp, U("requirements"));
  if !rq.JObj? then PkgErr(U("requirements_malformed")) else
  var assetV := ParseAddr(P(rq, U("asset")));
  if !assetV.BSome? then PkgErr(U("requirements_malformed")) else
  var amtV := ParseU64(P(rq, U("amount")));
  if !amtV.ISome? then PkgErr(U("amount_invalid")) else
  var payV := ParseAddr(P(rq, U("pay_to")));
  if !payV.BSome? then PkgErr(U("requirements_malformed")) else
  var exj := P(rq, U("extra"));
  var ex := if exj.JObj? then exj else JObj([], []);
  if HasField(ex, U("splits")) then PkgErr(U("splits_not_supported")) else
  if HasField(ex, U("transaction_url")) || HasField(ex, U("max_fee_sponsored")) then PkgErr(U("extra_malformed")) else
  var feeV := ParseAddr(P(ex, U("fee_payer")));
  if !feeV.BSome? then PkgErr(U("extra_malformed")) else
  if HasField(ex, U("memo")) && !P(ex, U("memo")).JStr? then PkgErr(U("extra_malformed")) else
  var versj := if HasField(ex, U("transaction_versions")) then P(ex, U("transaction_versions")) else JArr([JNum(0.0, U("0"))]);
  var vv := ValidVersions(versj);
  if !vv.IVSome? then PkgErr(U("extra_malformed")) else
  var txn := P(pp, U("transaction"));
  if !txn.JObj? then PkgErr(U("transaction_malformed")) else
  var tv := P(txn, U("version"));
  var txLegacy := tv.JStr? && tv.s == U("legacy");
  var txOk := txLegacy || (tv.JNum? && (tv.r == 0.0 || tv.r == 1.0));
  var txVer := if tv.JNum? && (tv.r == 0.0 || tv.r == 1.0) then tv.r.Floor else -1;
  if !txOk then PkgErr(U("transaction_malformed")) else
  var instrJ := P(txn, U("instructions"));
  if !instrJ.JArr? then PkgErr(U("transaction_malformed")) else
  var ir := ParseInsts(instrJ.a, 0);
  if ir.IListErr? then PkgErr(ir.code) else
  var insts := ir.xs;
  var mint := P(pp, U("mint"));
  if !mint.JObj? then PkgErr(U("mint_config_malformed")) else
  if !ValidTP(P(mint, U("token_program"))) then PkgErr(U("mint_config_malformed")) else
  var decV := AsIntIn(P(mint, U("decimals")), 0, 9);
  if !decV.ISome? then PkgErr(U("mint_config_malformed")) else
  var feeDecl := HasField(mint, U("transfer_fee"));
  if feeDecl && !P(mint, U("transfer_fee")).JObj? then PkgErr(U("mint_config_malformed")) else
  var bpsV := if feeDecl then ParseU16(P(P(mint, U("transfer_fee")), U("transfer_fee_basis_points"))) else ISome(0);
  if !bpsV.ISome? then PkgErr(U("mint_config_malformed")) else
  var maxV := if feeDecl then ParseU64(P(P(mint, U("transfer_fee")), U("maximum_fee"))) else ISome(0);
  if !maxV.ISome? then PkgErr(U("mint_config_malformed")) else
  if HasField(pp, U("signature_checks")) && !P(pp, U("signature_checks")).JNull? then
    var sr := ParseSigs(P(pp, U("signature_checks")), VS, 0);
    if sr.SRErr? then PkgErr(sr.code)
    else PkgOk(ValidPkg(Stri(P(rq, U("asset"))), assetV.b, amtV.v, Stri(P(rq, U("pay_to"))), payV.b, Stri(P(ex, U("fee_payer"))), (if HasField(ex, U("memo")) then SSome(Stri(P(ex, U("memo")))) else SNone), vv.xs, txLegacy, txVer, insts, Stri(P(mint, U("token_program"))), decV.v, feeDecl, bpsV.v, maxV.v, SQSome(sr.items)))
  else PkgOk(ValidPkg(Stri(P(rq, U("asset"))), assetV.b, amtV.v, Stri(P(rq, U("pay_to"))), payV.b, Stri(P(ex, U("fee_payer"))), (if HasField(ex, U("memo")) then SSome(Stri(P(ex, U("memo")))) else SNone), vv.xs, txLegacy, txVer, insts, Stri(P(mint, U("token_program"))), decV.v, feeDecl, bpsV.v, maxV.v, SQNone))
}

// ---- computation result ----
datatype Core = Core(sel: int, err: str,
  asset: str, amount: int, payTo: str, feePayer: str, memo: SOpt, vers: seq<int>,
  txLegacy: bool, txVer: int, txAccepted: bool, declTP: str,
  ataDecl: AtaAddrRes, ataClassic: AtaAddrRes, atasDiffer: bool, wrongAta: bool,
  transferCount: int, matchCount: int, unique: bool, matchedIdx: int,
  hasNet: bool, gross: int, feeDecl: bool, feeBps: int, feeMax: int, withheld: int, net: int,
  vAmount: str, vSingle: str, vDest: str, vIso: str, vNet: str, vMemo: str, vVer: str, vSig: str,
  passN: int, failN: int, divN: int, specN: int)
function EmptyCore(err: str): Core {
  Core(1, err, [], 0, [], [], SNone, [], false, -1, false, [], AANone, AANone, false, false, 0, 0, false, -1, false, 0, false, 0, 0, 0, 0, [], [], [], [], [], [], [], [], 0, 0, 0, 0)
}
datatype AtaAddrRes = AANone | AAOk(bytes: seq<int>, bump: int)

function TransferFee(amount: int, bps: int, maxFee: int): int {
  if bps == 0 || amount == 0 then 0 else
  var raw := amount * bps;
  var ceiled := (raw + 9999) / 10000;
  if ceiled > maxFee then maxFee else ceiled
}
function IsTransfer(x: Inst): bool { x.ITransfer? }
function IsInner(x: Inst): bool { match x case ITransfer(_, _, _, _, _, _, _, _, _, b) => b case IMemo(_, _, b) => b case IComputeLimit(_, _, b) => b case IComputePrice(_, _, _, b) => b case ICreateIdem(_, _, b) => b case IOther(_, _, _, b) => b }
function InstTP(x: Inst): str { match x case ITransfer(_, tp, _, _, _, _, _, _, _, _) => tp case _ => [] }
function InstAmt(x: Inst): int { match x case ITransfer(_, _, _, _, _, _, amt, _, _, _) => amt case _ => 0 }
function InstMintS(x: Inst): str { match x case ITransfer(_, _, _, m, _, _, _, _, _, _) => m case _ => [] }
function InstDestS(x: Inst): str { match x case ITransfer(_, _, _, _, d, _, _, _, _, _) => d case _ => [] }
function InstIdx(x: Inst): int { match x case ITransfer(_, _, _, _, _, _, _, _, _, _) => 0 case _ => 0 }
function InstIndex(x: Inst): int { match x case ITransfer(i, _, _, _, _, _, _, _, _, _) => i case IMemo(i, _, _) => i case IComputeLimit(i, _, _) => i case IComputePrice(i, _, _, _) => i case ICreateIdem(i, _, _) => i case IOther(i, _, _, _) => i }
function CountTransfers(xs: seq<Inst>, i: int): int requires 0 <= i decreases |xs| - i { if i >= |xs| then 0 else (if xs[i].ITransfer? then 1 else 0) + CountTransfers(xs, i + 1) }
function IsMatching(x: Inst, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): bool {
  x.ITransfer? && InstMintS(x) == pkg.assetS &&
  (match AtaFor(pkg.payToB, InstTP(x), pkg.assetB, Hs, OC) case AOk(b, _) => B58Enc(b) == InstDestS(x) case ANone => false)
}
function CountMatch(xs: seq<Inst>, i: int, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): int requires 0 <= i decreases |xs| - i {
  if i >= |xs| then 0 else (if IsMatching(xs[i], pkg, Hs, OC) then 1 else 0) + CountMatch(xs, i + 1, pkg, Hs, OC)
}
function MatchIdx(xs: seq<Inst>, i: int, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): int requires 0 <= i decreases |xs| - i {
  if i >= |xs| then -1 else if IsMatching(xs[i], pkg, Hs, OC) then i else MatchIdx(xs, i + 1, pkg, Hs, OC)
}
function FirstMatching(xs: seq<Inst>, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): Inst {
  if |xs| == 0 then IMemo(0, [], false)
  else if IsMatching(xs[0], pkg, Hs, OC) then xs[0]
  else FirstMatching(xs[1..], pkg, Hs, OC)
}
function AnyWrongAta(xs: seq<Inst>, i: int, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): bool requires 0 <= i decreases |xs| - i {
  if i >= |xs| then false
  else if xs[i].ITransfer? && InstMintS(xs[i]) == pkg.assetS then
    var other := if InstTP(xs[i]) == U("token-2022") then U("spl-token") else U("token-2022");
    var otherA := AtaAddr(AtaFor(pkg.payToB, other, pkg.assetB, Hs, OC));
    var ownA := AtaAddr(AtaFor(pkg.payToB, InstTP(xs[i]), pkg.assetB, Hs, OC));
    (otherA.SSome? && InstDestS(xs[i]) == otherA.s && (!ownA.SSome? || InstDestS(xs[i]) != ownA.s)) || AnyWrongAta(xs, i + 1, pkg, Hs, OC)
  else AnyWrongAta(xs, i + 1, pkg, Hs, OC)
}
function HasViolationFrom(s: seq<Inst>, i: int, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): bool requires 0 <= i decreases |s| - i {
  if i >= |s| then false else
  match s[i]
  case ITransfer(_, _, src, _, dest, auth, _, _, _, _) =>
    src == pkg.feeS || auth == pkg.feeS ||
    (dest == pkg.feeS && !(pkg.feeS == pkg.payToS)) || HasViolationFrom(s, i + 1, pkg, Hs, OC)
  case ICreateIdem(idx, accs, isIn) =>
    var creates := !isIn && 1 < |accs| && 3 < |accs| && accs[2] == pkg.payToS && accs[3] == pkg.assetS;
    var ad := AtaAddr(AtaFor(pkg.payToB, pkg.declTP, pkg.assetB, Hs, OC));
    var ac := AtaAddr(AtaFor(pkg.payToB, U("spl-token"), pkg.assetB, Hs, OC));
    var okAta := creates && ((ad.SSome? && ad.s == accs[1]) || (ac.SSome? && ac.s == accs[1]));
    var bad := exists k | 0 <= k < |accs| :: accs[k] == pkg.feeS && !(okAta && (k == 0 || k == 2));
    bad || HasViolationFrom(s, i + 1, pkg, Hs, OC)
  case IOther(_, prog, accs, _) =>
    prog == pkg.feeS || (exists k | 0 <= k < |accs| :: accs[k] == pkg.feeS) || HasViolationFrom(s, i + 1, pkg, Hs, OC)
  case _ => HasViolationFrom(s, i + 1, pkg, Hs, OC)
}
function AnyMemoTop(xs: seq<Inst>, i: int): bool requires 0 <= i decreases |xs| - i { if i >= |xs| then false else (match xs[i] case IMemo(_, _, b) => !b case _ => false) || AnyMemoTop(xs, i + 1) }
function MemoTopCount(xs: seq<Inst>, i: int): int requires 0 <= i decreases |xs| - i { if i >= |xs| then 0 else (match xs[i] case IMemo(_, _, b) => if !b then 1 else 0 case _ => 0) + MemoTopCount(xs, i + 1) }
function MemoMatchCount(xs: seq<Inst>, i: int, m: str): int requires 0 <= i decreases |xs| - i { if i >= |xs| then 0 else (match xs[i] case IMemo(_, t, b) => if !b && Utf8Len(t) == Utf8Len(m) && t == m then 1 else 0 case _ => 0) + MemoMatchCount(xs, i + 1, m) }
function AnySigBad(items: seq<SigCheck>, i: int): bool requires 0 <= i decreases |items| - i { if i >= |items| then false else !items[i].valid || AnySigBad(items, i + 1) }
function SigCount(items: seq<SigCheck>, i: int): int requires 0 <= i decreases |items| - i { if i >= |items| then 0 else (if items[i].valid then 1 else 0) + SigCount(items, i + 1) }
function InSeq(xs: seq<int>, v: int): bool { exists k | 0 <= k < |xs| :: xs[k] == v }
function HasIntermediate(xs: seq<Inst>, i: int, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): bool {
  // instruction decimals/token-program guard against declared mint
  exists k | 0 <= k < |xs| :: IsMatching(xs[k], pkg, Hs, OC) &&
    (match xs[k] case ITransfer(_, tp, _, _, _, _, _, _, dec, _) => dec != pkg.mintDec || tp != pkg.declTP case _ => false)
}
function BadGuard(xs: seq<Inst>, pkg: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, i: int): str requires 0 <= i decreases |xs| - i {
  if i >= |xs| then [] else
  if IsMatching(xs[i], pkg, Hs, OC) then
    match xs[i] case ITransfer(_, tp, _, _, _, _, _, _, dec, _) =>
      if dec != pkg.mintDec then U("transfer_decimals_mismatch")
      else if tp != pkg.declTP then U("token_program_mismatch") else BadGuard(xs, pkg, Hs, OC, i + 1)
    case _ => BadGuard(xs, pkg, Hs, OC, i + 1)
  else BadGuard(xs, pkg, Hs, OC, i + 1)
}
function GuardOf(p: ValidPkg, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool): str { if CountMatch(p.insts, 0, p, Hs, OC) == 1 then BadGuard(p.insts, p, Hs, OC, 0) else [] }
function MemoRequiredFail(pkg: ValidPkg): bool {
  match pkg.memo
  case SNone => false
  case SSome(m) => !(MemoTopCount(pkg.insts, 0) == 1 && MemoMatchCount(pkg.insts, 0, m) == 1)
}
// helper booleans usable in specs
function ReqMalformed(pp: J): bool { !P(pp, U("requirements")).JObj? }
function AllWellFormed(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool): bool { ParseAll(pp, Hs, OC, VS).PkgOk? }

// final computation
function Compute(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool): Core {
  match ParseAll(pp, Hs, OC, VS)
  case PkgErr(e) => EmptyCore(e)
  case PkgOk(pkg) =>
    var ataD := AtaFor(pkg.payToB, pkg.declTP, pkg.assetB, Hs, OC);
    var ataC := if pkg.declTP == U("spl-token") then ataD else AtaFor(pkg.payToB, U("spl-token"), pkg.assetB, Hs, OC);
    var dd := AtaAddr(ataD); var cc := AtaAddr(ataC);
    var differ := dd.SSome? && cc.SSome? && dd.s != cc.s;
    var wrong := AnyWrongAta(pkg.insts, 0, pkg, Hs, OC);
    var tcnt := CountTransfers(pkg.insts, 0);
    var mcnt := CountMatch(pkg.insts, 0, pkg, Hs, OC);
    var uniq := mcnt == 1;
    var midx := if uniq then MatchIdx(pkg.insts, 0, pkg, Hs, OC) else -1;
    var m := if uniq then FirstMatching(pkg.insts, pkg, Hs, OC) else IMemo(0, [], false);
    var guard := GuardOf(pkg, Hs, OC);
    if guard != [] then EmptyCore(guard)
    else
      var gross := if uniq then InstAmt(m) else 0;
      var withheld := if uniq then TransferFee(gross, pkg.feeBps, pkg.feeMax) else 0;
      var net := gross - withheld;
      var amountV := if !uniq then U("FAIL") else if InstAmt(m) < pkg.reqAmt then U("FAIL") else if InstAmt(m) > pkg.reqAmt then U("DIVERGES") else U("PASS");
      var singleV := if uniq then U("PASS") else U("FAIL");
      var destV := if wrong && !uniq then U("FAIL") else if uniq then U("PASS") else U("FAIL");
      var isoV := if HasViolationFrom(pkg.insts, 0, pkg, Hs, OC) then U("FAIL") else U("PASS");
      var netV := if !uniq then U("FAIL") else
        var staticA := InstAmt(m) == pkg.reqAmt;
        var netA := net >= pkg.reqAmt;
        if staticA && netA then U("PASS") else if !staticA && !netA then U("FAIL") else U("DIVERGES");
      var memoV := if MemoRequiredFail(pkg) then U("FAIL") else U("PASS");
      var verV := if pkg.txLegacy then U("FAIL") else if InSeq(pkg.vers, pkg.txVer) then U("PASS") else U("FAIL");
      var hasSig := pkg.sig.SQSome?;
      var sigV := match pkg.sig case SQSome(items) => if AnySigBad(items, 0) then U("FAIL") else U("PASS") case SQNone => [];
      var passN := (if amountV == U("PASS") then 1 else 0) + (if singleV == U("PASS") then 1 else 0) + (if destV == U("PASS") then 1 else 0) + (if isoV == U("PASS") then 1 else 0) + (if netV == U("PASS") then 1 else 0) + (if memoV == U("PASS") then 1 else 0) + (if verV == U("PASS") then 1 else 0) + (if hasSig && sigV == U("PASS") then 1 else 0);
      var failN := (if amountV == U("FAIL") then 1 else 0) + (if singleV == U("FAIL") then 1 else 0) + (if destV == U("FAIL") then 1 else 0) + (if isoV == U("FAIL") then 1 else 0) + (if netV == U("FAIL") then 1 else 0) + (if memoV == U("FAIL") then 1 else 0) + (if verV == U("FAIL") then 1 else 0) + (if hasSig && sigV == U("FAIL") then 1 else 0);
      var divN := (if amountV == U("DIVERGES") then 1 else 0) + (if singleV == U("DIVERGES") then 1 else 0) + (if destV == U("DIVERGES") then 1 else 0) + (if isoV == U("DIVERGES") then 1 else 0) + (if netV == U("DIVERGES") then 1 else 0) + (if memoV == U("DIVERGES") then 1 else 0) + (if verV == U("DIVERGES") then 1 else 0) + (if hasSig && sigV == U("DIVERGES") then 1 else 0);
      var specN := 0;
      var acc := if pkg.txLegacy then false else InSeq(pkg.vers, pkg.txVer);
      Core(0, [], pkg.assetS, pkg.reqAmt, pkg.payToS, pkg.feeS, pkg.memo, pkg.vers, pkg.txLegacy, pkg.txVer, acc,
        pkg.declTP,
        (match ataD case ANone => AANone case AOk(b, n) => AAOk(b, n)),
        (match ataC case ANone => AANone case AOk(b, n) => AAOk(b, n)),
        differ, wrong, tcnt, mcnt, uniq, midx, uniq, gross, pkg.feeDecl, pkg.feeBps, pkg.feeMax, withheld, net,
        amountV, singleV, destV, isoV, netV, memoV, verV, sigV,
        passN, failN, divN, specN)
}
function F(k: string, v: O): (str, O) { (U(k), v) }
function SOO(o: SOpt): O { match o case SNone => ONull case SSome(s) => OStr(s) }
function AtaObj(r: AtaAddrRes): O { match r case AANone => ONull case AAOk(b, n) => OObj([F("address", OStr(B58Enc(b))), F("bump", OInt(n))]) }
function IntArr(xs: seq<int>): O { OArr(seq(|xs|, i requires 0 <= i < |xs| => OInt(xs[i]))) }
function ReqEcho(c: Core): O {
  OObj([F("asset", OStr(c.asset)), F("amount", OStr(DecInt(c.amount))), F("pay_to", OStr(c.payTo)), F("fee_payer", OStr(c.feePayer)),
    F("memo", SOO(c.memo)), F("transaction_versions", IntArr(c.vers)), F("splits_present", OBool(false))])
}
function TxVerO(c: Core): O {
  OObj([F("pasted", if c.txLegacy then OStr(U("legacy")) else OInt(c.txVer)), F("accepted_set", IntArr(c.vers)), F("accepted", OBool(c.txAccepted))])
}
function AtaListO(c: Core): O {
  OObj([F("declared_token_program", OStr(c.declTP)),
    F("ata_under_declared_token_program", AtaObj(c.ataDecl)),
    F("ata_under_classic_token_program", AtaObj(c.ataClassic)),
    F("ata_addresses_differ", OBool(c.atasDiffer)),
    F("wrong_program_ata", OBool(c.wrongAta))])
}
function MatchO(c: Core): O {
  OObj([F("transfer_checked_count", OInt(c.transferCount)), F("matching_count", OInt(c.matchCount)), F("unique", OBool(c.unique)), F("matched_instruction_index", if c.matchedIdx < 0 then ONull else OInt(c.matchedIdx))])
}
function NetO(c: Core): O {
  if !c.hasNet then ONull else
  OObj([F("gross_amount", OStr(DecInt(c.gross))), F("transfer_fee_declared", OBool(c.feeDecl)), F("transfer_fee_basis_points", OStr(DecInt(c.feeBps))), F("maximum_fee", OStr(DecInt(c.feeMax))), F("withheld", OStr(DecInt(c.withheld))), F("net_amount", OStr(DecInt(c.net)))])
}
function SumO(c: Core): O {
  OObj([F("pass", OInt(c.passN)), F("fail", OInt(c.failN)), F("diverges", OInt(c.divN)), F("spec_undefined", OInt(c.specN))])
}
// The per-clause results, in the tool's order. The signature clause is listed only when signatures were supplied.
function VerdictO(clause: string, v: str): O { OObj([F("clause", OStr(U(clause))), F("verdict", OStr(v))]) }
function VerdictsO(c: Core): O {
  OArr([VerdictO("amount_rule", c.vAmount), VerdictO("single_matching_transfer", c.vSingle), VerdictO("destination_ata", c.vDest),
    VerdictO("fee_payer_isolation", c.vIso), VerdictO("net_amount_on_fee_mint", c.vNet), VerdictO("memo_rule", c.vMemo),
    VerdictO("transaction_version", c.vVer)] + (if c.vSig == [] then [] else [VerdictO("client_signature", c.vSig)]))
}
function Nulls(err: str): O {
  OObj([F("error", OStr(Lower(err))), F("requirements_echo", ONull), F("transaction_version", ONull), F("recipient_atas", ONull), F("matching_transfers", ONull), F("net_received", ONull), F("verdicts", ONull), F("clause_summary", ONull)])
}
function Render(c: Core): O {
  if c.sel == 1 then Nulls(c.err)
  else OObj([F("requirements_echo", ReqEcho(c)), F("transaction_version", TxVerO(c)), F("recipient_atas", AtaListO(c)), F("matching_transfers", MatchO(c)), F("net_received", NetO(c)), F("verdicts", VerdictsO(c)), F("clause_summary", SumO(c))])
}

// ---- properties ----
lemma OutsideProps(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 1 <==> (match ParseAll(pp, Hs, OC, VS) case PkgErr(_) => true case PkgOk(p) => GuardOf(p, Hs, OC) != [])
  ensures Compute(pp, Hs, OC, VS).sel == 0 || Compute(pp, Hs, OC, VS).sel == 1
{
}
lemma CoreProps(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).err == []
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).txAccepted == (if Compute(pp, Hs, OC, VS).txLegacy then false else InSeq(Compute(pp, Hs, OC, VS).vers, Compute(pp, Hs, OC, VS).txVer))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).unique == (Compute(pp, Hs, OC, VS).matchCount == 1)
{
}
lemma ProofRefusal(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures (match ParseAll(pp, Hs, OC, VS) case PkgErr(e) => Compute(pp, Hs, OC, VS).sel == 1 && Compute(pp, Hs, OC, VS).err == e case PkgOk(p) => GuardOf(p, Hs, OC) != [] ==> Compute(pp, Hs, OC, VS).sel == 1 && Compute(pp, Hs, OC, VS).err == GuardOf(p, Hs, OC))
  ensures (match ParseAll(pp, Hs, OC, VS) case PkgErr(_) => true case PkgOk(p) => GuardOf(p, Hs, OC) == [] ==> Compute(pp, Hs, OC, VS).sel == 0)
{
}
lemma ProofEcho(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => Compute(pp, Hs, OC, VS).asset == p.assetS && Compute(pp, Hs, OC, VS).amount == p.reqAmt && Compute(pp, Hs, OC, VS).payTo == p.payToS && Compute(pp, Hs, OC, VS).feePayer == p.feeS && Compute(pp, Hs, OC, VS).memo == p.memo && Compute(pp, Hs, OC, VS).vers == p.vers && Compute(pp, Hs, OC, VS).txLegacy == p.txLegacy && Compute(pp, Hs, OC, VS).txVer == p.txVer && Compute(pp, Hs, OC, VS).declTP == p.declTP && Compute(pp, Hs, OC, VS).feeDecl == p.feeDecl && Compute(pp, Hs, OC, VS).feeBps == p.feeBps && Compute(pp, Hs, OC, VS).feeMax == p.feeMax case PkgErr(_) => false)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).txAccepted == (if Compute(pp, Hs, OC, VS).txLegacy then false else InSeq(Compute(pp, Hs, OC, VS).vers, Compute(pp, Hs, OC, VS).txVer))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).unique == (Compute(pp, Hs, OC, VS).matchCount == 1)
{
}
lemma ProofScan(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => Compute(pp, Hs, OC, VS).transferCount == CountTransfers(p.insts, 0) && Compute(pp, Hs, OC, VS).matchCount == CountMatch(p.insts, 0, p, Hs, OC) && Compute(pp, Hs, OC, VS).matchedIdx == (if Compute(pp, Hs, OC, VS).unique then MatchIdx(p.insts, 0, p, Hs, OC) else -1) && Compute(pp, Hs, OC, VS).wrongAta == AnyWrongAta(p.insts, 0, p, Hs, OC) && Compute(pp, Hs, OC, VS).ataDecl == (match AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) case ANone => AANone case AOk(b, n) => AAOk(b, n)) && Compute(pp, Hs, OC, VS).ataClassic == (match (if p.declTP == U("spl-token") then AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) else AtaFor(p.payToB, U("spl-token"), p.assetB, Hs, OC)) case ANone => AANone case AOk(b, n) => AAOk(b, n)) && (var ad := AtaAddr(AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC)); var ac := AtaAddr(if p.declTP == U("spl-token") then AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) else AtaFor(p.payToB, U("spl-token"), p.assetB, Hs, OC)); Compute(pp, Hs, OC, VS).atasDiffer == (ad.SSome? && ac.SSome? && ad.s != ac.s)) case PkgErr(_) => false)
{
}
lemma ProofNet(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => Compute(pp, Hs, OC, VS).hasNet == Compute(pp, Hs, OC, VS).unique && (if Compute(pp, Hs, OC, VS).unique then Compute(pp, Hs, OC, VS).gross == InstAmt(FirstMatching(p.insts, p, Hs, OC)) else Compute(pp, Hs, OC, VS).gross == 0) && (if Compute(pp, Hs, OC, VS).unique then Compute(pp, Hs, OC, VS).withheld == TransferFee(Compute(pp, Hs, OC, VS).gross, Compute(pp, Hs, OC, VS).feeBps, Compute(pp, Hs, OC, VS).feeMax) else Compute(pp, Hs, OC, VS).withheld == 0) && Compute(pp, Hs, OC, VS).net == Compute(pp, Hs, OC, VS).gross - Compute(pp, Hs, OC, VS).withheld case PkgErr(_) => false)
{
}
lemma ProofVerdicts(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vAmount == (if !Compute(pp, Hs, OC, VS).unique then U("FAIL") else if Compute(pp, Hs, OC, VS).gross < Compute(pp, Hs, OC, VS).amount then U("FAIL") else if Compute(pp, Hs, OC, VS).gross > Compute(pp, Hs, OC, VS).amount then U("DIVERGES") else U("PASS"))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vSingle == (if Compute(pp, Hs, OC, VS).unique then U("PASS") else U("FAIL"))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vDest == (if Compute(pp, Hs, OC, VS).unique then U("PASS") else U("FAIL"))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vIso == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => if HasViolationFrom(p.insts, 0, p, Hs, OC) then U("FAIL") else U("PASS") case PkgErr(_) => U("PASS"))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vNet == (if !Compute(pp, Hs, OC, VS).unique then U("FAIL") else if Compute(pp, Hs, OC, VS).gross == Compute(pp, Hs, OC, VS).amount && Compute(pp, Hs, OC, VS).net >= Compute(pp, Hs, OC, VS).amount then U("PASS") else if Compute(pp, Hs, OC, VS).gross != Compute(pp, Hs, OC, VS).amount && Compute(pp, Hs, OC, VS).net < Compute(pp, Hs, OC, VS).amount then U("FAIL") else U("DIVERGES"))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vMemo == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => (match p.memo case SNone => U("PASS") case SSome(m) => if MemoTopCount(p.insts, 0) == 1 && MemoMatchCount(p.insts, 0, m) == 1 then U("PASS") else U("FAIL")) case PkgErr(_) => U("PASS"))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vVer == (if Compute(pp, Hs, OC, VS).txLegacy then U("FAIL") else if InSeq(Compute(pp, Hs, OC, VS).vers, Compute(pp, Hs, OC, VS).txVer) then U("PASS") else U("FAIL"))
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).vSig == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => (match p.sig case SQSome(items) => if AnySigBad(items, 0) then U("FAIL") else U("PASS") case SQNone => []) case PkgErr(_) => U("PASS"))
{
}
lemma ProofPass(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).passN == (if Compute(pp, Hs, OC, VS).vAmount == U("PASS") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vSingle == U("PASS") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vDest == U("PASS") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vIso == U("PASS") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vNet == U("PASS") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vMemo == U("PASS") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vVer == U("PASS") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && Compute(pp, Hs, OC, VS).vSig == U("PASS") then 1 else 0)
{
}
lemma ProofFail(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).failN == (if Compute(pp, Hs, OC, VS).vAmount == U("FAIL") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vSingle == U("FAIL") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vDest == U("FAIL") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vIso == U("FAIL") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vNet == U("FAIL") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vMemo == U("FAIL") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vVer == U("FAIL") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && Compute(pp, Hs, OC, VS).vSig == U("FAIL") then 1 else 0)
{
}
lemma ProofDiv(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).divN == (if Compute(pp, Hs, OC, VS).vAmount == U("DIVERGES") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vSingle == U("DIVERGES") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vDest == U("DIVERGES") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vIso == U("DIVERGES") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vNet == U("DIVERGES") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vMemo == U("DIVERGES") then 1 else 0) + (if Compute(pp, Hs, OC, VS).vVer == U("DIVERGES") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && Compute(pp, Hs, OC, VS).vSig == U("DIVERGES") then 1 else 0)
  ensures Compute(pp, Hs, OC, VS).sel == 0 ==> Compute(pp, Hs, OC, VS).specN == 0
{
}

// True when the tool gives an answer rather than a refusal.
predicate Answered(c: Core) { c.sel == 0 }
method TwinCompute(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool) returns (c: Core)
  ensures (match ParseAll(pp, Hs, OC, VS) case PkgErr(e) => c.sel == 1 && c.err == e case PkgOk(p) => GuardOf(p, Hs, OC) != [] ==> c.sel == 1 && c.err == GuardOf(p, Hs, OC))
  ensures (match ParseAll(pp, Hs, OC, VS) case PkgErr(_) => true case PkgOk(p) => GuardOf(p, Hs, OC) == [] ==> Answered(c))
  ensures Answered(c) ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => c.asset == p.assetS && c.amount == p.reqAmt && c.payTo == p.payToS && c.feePayer == p.feeS && c.memo == p.memo && c.vers == p.vers && c.txLegacy == p.txLegacy && c.txVer == p.txVer && c.declTP == p.declTP && c.feeDecl == p.feeDecl && c.feeBps == p.feeBps && c.feeMax == p.feeMax case PkgErr(_) => false)
  ensures Answered(c) ==> c.txAccepted == (if c.txLegacy then false else InSeq(c.vers, c.txVer))
  ensures Answered(c) ==> c.unique == (c.matchCount == 1)
  ensures Answered(c) ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => c.transferCount == CountTransfers(p.insts, 0) && c.matchCount == CountMatch(p.insts, 0, p, Hs, OC) && c.matchedIdx == (if c.unique then MatchIdx(p.insts, 0, p, Hs, OC) else -1) && c.wrongAta == AnyWrongAta(p.insts, 0, p, Hs, OC) && c.ataDecl == (match AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) case ANone => AANone case AOk(b, n) => AAOk(b, n)) && c.ataClassic == (match (if p.declTP == U("spl-token") then AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) else AtaFor(p.payToB, U("spl-token"), p.assetB, Hs, OC)) case ANone => AANone case AOk(b, n) => AAOk(b, n)) && (var ad := AtaAddr(AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC)); var ac := AtaAddr(if p.declTP == U("spl-token") then AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) else AtaFor(p.payToB, U("spl-token"), p.assetB, Hs, OC)); c.atasDiffer == (ad.SSome? && ac.SSome? && ad.s != ac.s)) case PkgErr(_) => false)
  ensures Answered(c) ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => c.hasNet == c.unique && (if c.unique then c.gross == InstAmt(FirstMatching(p.insts, p, Hs, OC)) else c.gross == 0) && (if c.unique then c.withheld == TransferFee(c.gross, c.feeBps, c.feeMax) else c.withheld == 0) && c.net == c.gross - c.withheld case PkgErr(_) => false)
  ensures Answered(c) ==> c.vAmount == (if !c.unique then U("FAIL") else if c.gross < c.amount then U("FAIL") else if c.gross > c.amount then U("DIVERGES") else U("PASS"))
  ensures Answered(c) ==> c.vSingle == (if c.unique then U("PASS") else U("FAIL"))
  ensures Answered(c) ==> c.vDest == (if c.unique then U("PASS") else U("FAIL"))
  ensures Answered(c) ==> c.vIso == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => if HasViolationFrom(p.insts, 0, p, Hs, OC) then U("FAIL") else U("PASS") case PkgErr(_) => U("PASS"))
  ensures Answered(c) ==> c.vNet == (if !c.unique then U("FAIL") else if c.gross == c.amount && c.net >= c.amount then U("PASS") else if c.gross != c.amount && c.net < c.amount then U("FAIL") else U("DIVERGES"))
  ensures Answered(c) ==> c.vMemo == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => (match p.memo case SNone => U("PASS") case SSome(m) => if MemoTopCount(p.insts, 0) == 1 && MemoMatchCount(p.insts, 0, m) == 1 then U("PASS") else U("FAIL")) case PkgErr(_) => U("PASS"))
  ensures Answered(c) ==> c.vVer == (if c.txLegacy then U("FAIL") else if InSeq(c.vers, c.txVer) then U("PASS") else U("FAIL"))
  ensures Answered(c) ==> c.vSig == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => (match p.sig case SQSome(items) => if AnySigBad(items, 0) then U("FAIL") else U("PASS") case SQNone => []) case PkgErr(_) => U("PASS"))
  ensures Answered(c) ==> c.passN == (if c.vAmount == U("PASS") then 1 else 0) + (if c.vSingle == U("PASS") then 1 else 0) + (if c.vDest == U("PASS") then 1 else 0) + (if c.vIso == U("PASS") then 1 else 0) + (if c.vNet == U("PASS") then 1 else 0) + (if c.vMemo == U("PASS") then 1 else 0) + (if c.vVer == U("PASS") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && c.vSig == U("PASS") then 1 else 0)
  ensures Answered(c) ==> c.failN == (if c.vAmount == U("FAIL") then 1 else 0) + (if c.vSingle == U("FAIL") then 1 else 0) + (if c.vDest == U("FAIL") then 1 else 0) + (if c.vIso == U("FAIL") then 1 else 0) + (if c.vNet == U("FAIL") then 1 else 0) + (if c.vMemo == U("FAIL") then 1 else 0) + (if c.vVer == U("FAIL") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && c.vSig == U("FAIL") then 1 else 0)
  ensures Answered(c) ==> c.divN == (if c.vAmount == U("DIVERGES") then 1 else 0) + (if c.vSingle == U("DIVERGES") then 1 else 0) + (if c.vDest == U("DIVERGES") then 1 else 0) + (if c.vIso == U("DIVERGES") then 1 else 0) + (if c.vNet == U("DIVERGES") then 1 else 0) + (if c.vMemo == U("DIVERGES") then 1 else 0) + (if c.vVer == U("DIVERGES") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && c.vSig == U("DIVERGES") then 1 else 0)
  ensures Answered(c) ==> c.specN == 0
{
  c := Compute(pp, Hs, OC, VS);
  ProofRefusal(pp, Hs, OC, VS);
  ProofEcho(pp, Hs, OC, VS);
  ProofScan(pp, Hs, OC, VS);
  ProofNet(pp, Hs, OC, VS);
  ProofVerdicts(pp, Hs, OC, VS);
  ProofPass(pp, Hs, OC, VS);
  ProofFail(pp, Hs, OC, VS);
  ProofDiv(pp, Hs, OC, VS);
}
method TwinComputeFull(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool) returns (o: O) {
  var c := TwinCompute(pp, Hs, OC, VS);
  o := Render(c);
}
method AssertSpec(pp: J, Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool) {
  hide *;
  var c := TwinCompute(pp, Hs, OC, VS);
  assert (match ParseAll(pp, Hs, OC, VS) case PkgErr(e) => c.sel == 1 && c.err == e case PkgOk(p) => GuardOf(p, Hs, OC) != [] ==> c.sel == 1 && c.err == GuardOf(p, Hs, OC));
  assert (match ParseAll(pp, Hs, OC, VS) case PkgErr(_) => true case PkgOk(p) => GuardOf(p, Hs, OC) == [] ==> Answered(c));
  assert Answered(c) ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => c.asset == p.assetS && c.amount == p.reqAmt && c.payTo == p.payToS && c.feePayer == p.feeS && c.memo == p.memo && c.vers == p.vers && c.txLegacy == p.txLegacy && c.txVer == p.txVer && c.declTP == p.declTP && c.feeDecl == p.feeDecl && c.feeBps == p.feeBps && c.feeMax == p.feeMax case PkgErr(_) => false);
  assert Answered(c) ==> c.txAccepted == (if c.txLegacy then false else InSeq(c.vers, c.txVer));
  assert Answered(c) ==> c.unique == (c.matchCount == 1);
  assert Answered(c) ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => c.transferCount == CountTransfers(p.insts, 0) && c.matchCount == CountMatch(p.insts, 0, p, Hs, OC) && c.matchedIdx == (if c.unique then MatchIdx(p.insts, 0, p, Hs, OC) else -1) && c.wrongAta == AnyWrongAta(p.insts, 0, p, Hs, OC) && c.ataDecl == (match AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) case ANone => AANone case AOk(b, n) => AAOk(b, n)) && c.ataClassic == (match (if p.declTP == U("spl-token") then AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) else AtaFor(p.payToB, U("spl-token"), p.assetB, Hs, OC)) case ANone => AANone case AOk(b, n) => AAOk(b, n)) && (var ad := AtaAddr(AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC)); var ac := AtaAddr(if p.declTP == U("spl-token") then AtaFor(p.payToB, p.declTP, p.assetB, Hs, OC) else AtaFor(p.payToB, U("spl-token"), p.assetB, Hs, OC)); c.atasDiffer == (ad.SSome? && ac.SSome? && ad.s != ac.s)) case PkgErr(_) => false);
  assert Answered(c) ==> (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => c.hasNet == c.unique && (if c.unique then c.gross == InstAmt(FirstMatching(p.insts, p, Hs, OC)) else c.gross == 0) && (if c.unique then c.withheld == TransferFee(c.gross, c.feeBps, c.feeMax) else c.withheld == 0) && c.net == c.gross - c.withheld case PkgErr(_) => false);
  assert Answered(c) ==> c.vAmount == (if !c.unique then U("FAIL") else if c.gross < c.amount then U("FAIL") else if c.gross > c.amount then U("DIVERGES") else U("PASS"));
  assert Answered(c) ==> c.vSingle == (if c.unique then U("PASS") else U("FAIL"));
  assert Answered(c) ==> c.vDest == (if c.unique then U("PASS") else U("FAIL"));
  assert Answered(c) ==> c.vIso == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => if HasViolationFrom(p.insts, 0, p, Hs, OC) then U("FAIL") else U("PASS") case PkgErr(_) => U("PASS"));
  assert Answered(c) ==> c.vNet == (if !c.unique then U("FAIL") else if c.gross == c.amount && c.net >= c.amount then U("PASS") else if c.gross != c.amount && c.net < c.amount then U("FAIL") else U("DIVERGES"));
  assert Answered(c) ==> c.vMemo == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => (match p.memo case SNone => U("PASS") case SSome(m) => if MemoTopCount(p.insts, 0) == 1 && MemoMatchCount(p.insts, 0, m) == 1 then U("PASS") else U("FAIL")) case PkgErr(_) => U("PASS"));
  assert Answered(c) ==> c.vVer == (if c.txLegacy then U("FAIL") else if InSeq(c.vers, c.txVer) then U("PASS") else U("FAIL"));
  assert Answered(c) ==> c.vSig == (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => (match p.sig case SQSome(items) => if AnySigBad(items, 0) then U("FAIL") else U("PASS") case SQNone => []) case PkgErr(_) => U("PASS"));
  assert Answered(c) ==> c.passN == (if c.vAmount == U("PASS") then 1 else 0) + (if c.vSingle == U("PASS") then 1 else 0) + (if c.vDest == U("PASS") then 1 else 0) + (if c.vIso == U("PASS") then 1 else 0) + (if c.vNet == U("PASS") then 1 else 0) + (if c.vMemo == U("PASS") then 1 else 0) + (if c.vVer == U("PASS") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && c.vSig == U("PASS") then 1 else 0);
  assert Answered(c) ==> c.failN == (if c.vAmount == U("FAIL") then 1 else 0) + (if c.vSingle == U("FAIL") then 1 else 0) + (if c.vDest == U("FAIL") then 1 else 0) + (if c.vIso == U("FAIL") then 1 else 0) + (if c.vNet == U("FAIL") then 1 else 0) + (if c.vMemo == U("FAIL") then 1 else 0) + (if c.vVer == U("FAIL") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && c.vSig == U("FAIL") then 1 else 0);
  assert Answered(c) ==> c.divN == (if c.vAmount == U("DIVERGES") then 1 else 0) + (if c.vSingle == U("DIVERGES") then 1 else 0) + (if c.vDest == U("DIVERGES") then 1 else 0) + (if c.vIso == U("DIVERGES") then 1 else 0) + (if c.vNet == U("DIVERGES") then 1 else 0) + (if c.vMemo == U("DIVERGES") then 1 else 0) + (if c.vVer == U("DIVERGES") then 1 else 0) + (if (match ParseAll(pp, Hs, OC, VS) case PkgOk(p) => p.sig.SQSome? case PkgErr(_) => false) && c.vSig == U("DIVERGES") then 1 else 0);
  assert Answered(c) ==> c.specN == 0;
}

// ---- witness lemmas ----
lemma WitnessText()
  ensures U("abc") == [97, 98, 99] && Space(160) && !Space(97) && DigVal(53) == 5 && HexVal(97) == 10
{
}
lemma WitnessLimits()
  ensures ParseU64(JNull) == INone && ParseU64(JStr(U(""))) == INone && ParseU64(JArr([])) == INone
  ensures ParseU16(JStr(U(""))) == INone && ParseU16(JNum(1.0, U("1"))) == INone
  ensures DecPos(5) == [53] && DecInt(0) == [48] && Hex([]) == []
{
}
lemma WitnessFee()
  ensures TransferFee(0, 100, 500) == 0 && TransferFee(1000000, 0, 500) == 0
  ensures TransferFee(1000000, 100, 10000) == 10000 && TransferFee(1, 1, 500) == 1
  ensures TransferFee(1000000, 100, 5000) == 5000
{
}
lemma WitnessRefusal(Hs: seq<int> -> seq<int>, OC: seq<int> -> bool, VS: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures Compute(JNull, Hs, OC, VS).sel == 1
  ensures Compute(JNull, Hs, OC, VS).err == U("requirements_malformed")
  ensures Lower(U("REQUIREMENTS_MALFORMED")) == U("requirements_malformed")
{
  assert P(JNull, U("requirements")) == JNull;
  assert !P(JNull, U("requirements")).JObj?;
  assert ParseAll(JNull, Hs, OC, VS) == PkgErr(U("requirements_malformed"));
  var c := Compute(JNull, Hs, OC, VS);
  assert c.sel == 1;
  assert c.err == U("requirements_malformed");
}
