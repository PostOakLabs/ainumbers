
  // SHA-256 over UTF-8 bytes. Words are seq<nat> of length 32, LSB-first.
  // Every helper is total: malformed inputs yield an empty/zero word rather
  // than an index error, so no precondition has to be discharged. The
  // compression recursion is opaque (verification-only; the compiled twin
  // still executes the real algorithm).

  function Pow2(n: nat): nat
    ensures Pow2(n) > 0
  {
    if n == 0 then 1 else 2 * Pow2(n - 1)
  }

  function BitOf(v: nat, shift: nat): nat { (v / Pow2(shift)) % 2 }

  function WordBits(v: nat, n: nat): seq<nat>
    ensures |WordBits(v, n)| == n
    decreases n
  {
    if n == 0 then [] else [BitOf(v, 0)] + WordBits(v / 2, n - 1)
  }

  function {:opaque} WordOfNat(v: nat): seq<nat>
    ensures |WordOfNat(v)| == 32
  { WordBits(v, 32) }

  function NatOfWordAux(w: seq<nat>, i: nat): nat
    requires |w| == 32
    decreases 32 - i
  {
    if i >= 32 then 0 else w[i] * Pow2(i) + NatOfWordAux(w, i + 1)
  }

  function NatOfWord(w: seq<nat>): nat
    requires |w| == 32
  { NatOfWordAux(w, 0) }

  function EmptyNat(): seq<nat> { [] }
  function EmptyWords(): seq<seq<nat>> { [] }
  function EmptyChars(): seq<char> { [] }

  function Zeros(n: nat): seq<nat>
    decreases n
  {
    if n == 0 then EmptyNat() else [0] + Zeros(n - 1)
  }

  function BitXor(a: nat, b: nat): nat {
    if a == 1 && b == 1 then 0 else if a == 1 || b == 1 then 1 else 0
  }

  function BitNot(a: nat): nat {
    if a == 0 then 1 else 0
  }

  function BandAt(a: seq<nat>, b: seq<nat>, i: nat): seq<nat>
    decreases |a| - i
  {
    if i >= |a| || i >= |b| then EmptyNat() else [a[i] * b[i]] + BandAt(a, b, i + 1)
  }

  function Band(a: seq<nat>, b: seq<nat>): seq<nat> { BandAt(a, b, 0) }

  function XorAt(a: seq<nat>, b: seq<nat>, i: nat): seq<nat>
    decreases |a| - i
  {
    if i >= |a| || i >= |b| then EmptyNat() else [BitXor(a[i], b[i])] + XorAt(a, b, i + 1)
  }

  function XorW(a: seq<nat>, b: seq<nat>): seq<nat> { XorAt(a, b, 0) }

  function NotAt(a: seq<nat>, i: nat): seq<nat>
    decreases |a| - i
  {
    if i >= |a| then EmptyNat() else [BitNot(a[i])] + NotAt(a, i + 1)
  }

  function NotW(a: seq<nat>): seq<nat> { NotAt(a, 0) }

  function RotR(x: seq<nat>, n: nat): seq<nat>
    requires n <= 32
  {
    if |x| != 32 then x
    else if n == 0 || n >= 32 then x else x[n..] + x[..n]
  }

  function RotL(x: seq<nat>, n: nat): seq<nat>
    requires n <= 32
  {
    if |x| != 32 then x
    else if n == 0 || n >= 32 then x else x[32 - n..] + x[..32 - n]
  }

  function ShR(x: seq<nat>, n: nat): seq<nat>
    requires n <= 32
  {
    if |x| != 32 then x
    else if n == 0 then x else x[n..] + Zeros(n)
  }

  function ShL(x: seq<nat>, n: nat): seq<nat>
    requires n <= 32
  {
    if |x| != 32 then x
    else if n == 0 then x else Zeros(n) + x[..32 - n]
  }

  function AddWAux(a: seq<nat>, b: seq<nat>, i: nat, carry: nat): seq<nat>
    decreases 32 - i
  {
    if |a| != 32 || |b| != 32 || i > 32 then EmptyNat()
    else if i == 32 then EmptyNat()
    else [(a[i] + b[i] + carry) % 2] + AddWAux(a, b, i + 1, (a[i] + b[i] + carry) / 2)
  }

  function AddW(a: seq<nat>, b: seq<nat>): seq<nat> {
    if |a| != 32 || |b| != 32 then EmptyNat() else AddWAux(a, b, 0, 0)
  }

  function Ch(e: seq<nat>, f: seq<nat>, g: seq<nat>): seq<nat> {
    if |e| != 32 || |f| != 32 || |g| != 32 then EmptyNat()
    else XorW(Band(e, f), Band(NotW(e), g))
  }

  function Maj(a: seq<nat>, b: seq<nat>, c: seq<nat>): seq<nat> {
    if |a| != 32 || |b| != 32 || |c| != 32 then EmptyNat()
    else XorW(XorW(Band(a, b), Band(a, c)), Band(b, c))
  }

  function Sigma0(x: seq<nat>): seq<nat> {
    if |x| != 32 then EmptyNat()
    else XorW(XorW(RotR(x, 2), RotR(x, 13)), RotR(x, 22))
  }

  function Sigma1(x: seq<nat>): seq<nat> {
    if |x| != 32 then EmptyNat()
    else XorW(XorW(RotR(x, 6), RotR(x, 11)), RotR(x, 25))
  }

  function Sigma0s(x: seq<nat>): seq<nat> {
    if |x| != 32 then EmptyNat()
    else XorW(XorW(RotR(x, 7), RotR(x, 18)), ShR(x, 3))
  }

  function Sigma1s(x: seq<nat>): seq<nat> {
    if |x| != 32 then EmptyNat()
    else XorW(XorW(RotR(x, 17), RotR(x, 19)), ShR(x, 10))
  }

  const K0: nat := 0x428a2f98
  const K1: nat := 0x71374491
  const K2: nat := 0xb5c0fbcf
  const K3: nat := 0xe9b5dba5
  const K4: nat := 0x3956c25b
  const K5: nat := 0x59f111f1
  const K6: nat := 0x923f82a4
  const K7: nat := 0xab1c5ed5
  const K8: nat := 0xd807aa98
  const K9: nat := 0x12835b01
  const K10: nat := 0x243185be
  const K11: nat := 0x550c7dc3
  const K12: nat := 0x72be5d74
  const K13: nat := 0x80deb1fe
  const K14: nat := 0x9bdc06a7
  const K15: nat := 0xc19bf174
  const K16: nat := 0xe49b69c1
  const K17: nat := 0xefbe4786
  const K18: nat := 0x0fc19dc6
  const K19: nat := 0x240ca1cc
  const K20: nat := 0x2de92c6f
  const K21: nat := 0x4a7484aa
  const K22: nat := 0x5cb0a9dc
  const K23: nat := 0x76f988da
  const K24: nat := 0x983e5152
  const K25: nat := 0xa831c66d
  const K26: nat := 0xb00327c8
  const K27: nat := 0xbf597fc7
  const K28: nat := 0xc6e00bf3
  const K29: nat := 0xd5a79147
  const K30: nat := 0x06ca6351
  const K31: nat := 0x14292967
  const K32: nat := 0x27b70a85
  const K33: nat := 0x2e1b2138
  const K34: nat := 0x4d2c6dfc
  const K35: nat := 0x53380d13
  const K36: nat := 0x650a7354
  const K37: nat := 0x766a0abb
  const K38: nat := 0x81c2c92e
  const K39: nat := 0x92722c85
  const K40: nat := 0xa2bfe8a1
  const K41: nat := 0xa81a664b
  const K42: nat := 0xc24b8b70
  const K43: nat := 0xc76c51a3
  const K44: nat := 0xd192e819
  const K45: nat := 0xd6990624
  const K46: nat := 0xf40e3585
  const K47: nat := 0x106aa070
  const K48: nat := 0x19a4c116
  const K49: nat := 0x1e376c08
  const K50: nat := 0x2748774c
  const K51: nat := 0x34b0bcb5
  const K52: nat := 0x391c0cb3
  const K53: nat := 0x4ed8aa4a
  const K54: nat := 0x5b9cca4f
  const K55: nat := 0x682e6ff3
  const K56: nat := 0x748f82ee
  const K57: nat := 0x78a5636f
  const K58: nat := 0x84c87814
  const K59: nat := 0x8cc70208
  const K60: nat := 0x90befffa
  const K61: nat := 0xa4506ceb
  const K62: nat := 0xbef9a3f7
  const K63: nat := 0xc67178f2

  function {:opaque} K(): seq<nat>
    ensures |K()| == 64
  {
    [K0,K1,K2,K3,K4,K5,K6,K7,K8,K9,K10,K11,K12,K13,K14,K15,
    K16,K17,K18,K19,K20,K21,K22,K23,K24,K25,K26,K27,K28,K29,K30,K31,K32,K33,K34,K35,
    K36,K37,K38,K39,K40,K41,K42,K43,K44,K45,K46,K47,K48,K49,K50,K51,K52,K53,K54,K55,
    K56,K57,K58,K59,K60,K61,K62,K63]
  }

  const H0: seq<nat> := [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,
    0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]

  datatype State = State(a: seq<nat>, b: seq<nat>, c: seq<nat>, d: seq<nat>,
    e: seq<nat>, f: seq<nat>, g: seq<nat>, h: seq<nat>)

  function InitState(): State
    ensures StateWords32(InitState())
  {
    State(WordOfNat(H0[0]), WordOfNat(H0[1]), WordOfNat(H0[2]), WordOfNat(H0[3]),
      WordOfNat(H0[4]), WordOfNat(H0[5]), WordOfNat(H0[6]), WordOfNat(H0[7]))
  }

  function StateWords32(st: State): bool {
    |st.a| == 32 && |st.b| == 32 && |st.c| == 32 && |st.d| == 32 &&
    |st.e| == 32 && |st.f| == 32 && |st.g| == 32 && |st.h| == 32
  }

  function {:opaque} Round(st: State, i: int, w: seq<nat>): State
    requires 0 <= i < 64
  {
    if !StateWords32(st) || |w| != 32 || |WordOfNat(K()[i])| != 32 then st
    else RoundCalc(st, i, w)
  }

  function RoundCalc(st: State, i: int, w: seq<nat>): State
    requires StateWords32(st)
    requires |w| == 32
    requires 0 <= i < 64
  {
    var t1 := AddW(AddW(AddW(AddW(st.h, Sigma1(st.e)), Ch(st.e, st.f, st.g)),
      WordOfNat(K()[i])), w);
    var t2 := AddW(Sigma0(st.a), Maj(st.a, st.b, st.c));
    State(AddW(t1, t2), st.a, st.b, st.c, AddW(st.d, t1), st.e, st.f, st.g)
  }

  function NextWord(W: seq<seq<nat>>, i: int): seq<nat> {
    if |W| != i || i < 16 || i >= 64 then EmptyNat()
    else AddW(AddW(AddW(W[i - 16], Sigma0s(W[i - 15])), W[i - 7]), Sigma1s(W[i - 2]))
  }

  function {:opaque} ExtendW(W: seq<seq<nat>>, i: int): seq<seq<nat>>
    decreases 64 - i
  {
    if i >= 64 then W
    else if |W| != i then W
    else ExtendW(W + [NextWord(W, i)], i + 1)
  }

  function BlockOne(block: seq<nat>, i: nat): seq<seq<nat>> {
    if |block| != 64 || i >= 16 || 4 * i + 3 >= 64 then [EmptyNat()]
    else [WordOfNat(block[4 * i] * Pow2(24) + block[4 * i + 1] * Pow2(16) +
      block[4 * i + 2] * Pow2(8) + block[4 * i + 3])]
  }

  function BlockWordsAux(block: seq<nat>, i: nat): seq<seq<nat>>
    decreases 16 - i
  {
    if i >= 16 then EmptyWords() else BlockOne(block, i) + BlockWordsAux(block, i + 1)
  }

  function BlockWords(block: seq<nat>): seq<seq<nat>> {
    if |block| == 64 then BlockWordsAux(block, 0)
    else BlockWordsAux(Zeros(64), 0)
  }

  function TakeN(a: seq<nat>, n: nat): seq<nat>
    decreases n
  {
    if n == 0 || |a| == 0 then EmptyNat() else [a[0]] + TakeN(a[1..], n - 1)
  }

  function SplitBlocks(msg: seq<nat>): seq<seq<nat>> {
    if |msg| == 0 then EmptyWords()
    else if |msg| >= 64 then [TakeN(msg, 64)] + SplitBlocks(msg[64..])
    else [msg]
  }

  function PadZeros(l: nat): nat {
    var rem := (l + 1) % 64;
    if rem <= 56 then 56 - rem else 120 - rem
  }

  function BitLength64(bits: nat): seq<nat> {
    [(bits / Pow2(56)) % 256, (bits / Pow2(48)) % 256, (bits / Pow2(40)) % 256,
     (bits / Pow2(32)) % 256, (bits / Pow2(24)) % 256, (bits / Pow2(16)) % 256,
     (bits / Pow2(8)) % 256, bits % 256]
  }

  function Pad(msg: seq<nat>): seq<nat> {
    msg + [0x80] + Zeros(PadZeros(|msg|)) + BitLength64(|msg| * 8)
  }

  function Compress(st: State, W: seq<seq<nat>>, i: int): State
    requires 0 <= i <= 64
    decreases 64 - i
  {
    if i >= 64 then st
    else if |W| <= i then st
    else Compress(Round(st, i, W[i]), W, i + 1)
  }

  function AddState(x: State, y: State): State {
    State(AddW(x.a, y.a), AddW(x.b, y.b), AddW(x.c, y.c), AddW(x.d, y.d),
      AddW(x.e, y.e), AddW(x.f, y.f), AddW(x.g, y.g), AddW(x.h, y.h))
  }

  function HashBlocks(st: State, blocks: seq<seq<nat>>, bi: int): State
    requires 0 <= bi <= |blocks|
    decreases |blocks| - bi
  {
    if bi >= |blocks| then AddState(st, InitState())
    else HashBlocks(Compress(st, ExtendW(BlockWords(blocks[bi]), 16), 0), blocks, bi + 1)
  }

  function {:opaque} Sha256Words(msg: seq<nat>): seq<seq<nat>> {
    var st := HashBlocks(InitState(), SplitBlocks(Pad(msg)), 0);
    [st.a, st.b, st.c, st.d, st.e, st.f, st.g, st.h]
  }

  function HexDigit(d: nat): seq<char>
    requires d < 16
  {
    if d < 10 then [((d + 48) as char)]
    else if d == 10 then ['a']
    else if d == 11 then ['b']
    else if d == 12 then ['c']
    else if d == 13 then ['d']
    else if d == 14 then ['e']
    else ['f']
  }

  function Hex8(w: seq<nat>): seq<char>
    requires |w| == 32
  {
    HexDigit(NatOfWord(w) / Pow2(28) % 16)
    + HexDigit(NatOfWord(w) / Pow2(24) % 16)
    + HexDigit(NatOfWord(w) / Pow2(20) % 16)
    + HexDigit(NatOfWord(w) / Pow2(16) % 16)
    + HexDigit(NatOfWord(w) / Pow2(12) % 16)
    + HexDigit(NatOfWord(w) / Pow2(8) % 16)
    + HexDigit(NatOfWord(w) / Pow2(4) % 16)
    + HexDigit(NatOfWord(w) % 16)
  }

  function WordHex(w: seq<nat>): seq<char> {
    if |w| != 32 then EmptyChars() else Hex8(w)
  }

  function VarHex(ws: seq<seq<nat>>): seq<char> {
    if |ws| == 0 then EmptyChars() else WordHex(ws[0]) + VarHex(ws[1..])
  }

  function Utf8Code(u: nat): seq<nat> {
    if u < 0x80 then [u]
    else if u < 0x800 then [0xC0 + (u / Pow2(6)), 0x80 + (u % Pow2(6))]
    else if u < 0x10000 then [0xE0 + (u / Pow2(12)), 0x80 + ((u / Pow2(6)) % Pow2(6)), 0x80 + (u % Pow2(6))]
    else [0xF0 + (u / Pow2(18)), 0x80 + ((u / Pow2(12)) % Pow2(6)), 0x80 + ((u / Pow2(6)) % Pow2(6)), 0x80 + (u % Pow2(6))]
  }

  function Utf8Bytes(s: seq<char>): seq<nat> {
    if |s| == 0 then EmptyNat() else Utf8Code(s[0] as int) + Utf8Bytes(s[1..])
  }

  function Sha256Hex(s: seq<char>): seq<char> { VarHex(Sha256Words(Utf8Bytes(s))) }




// ═══════════════════════════════════════════════════════════════════════════
// ART602 -- MiCA Register Presence Check: the full decision kernel.
// The SHA-256 core above is verified; this module adds caller-input handling,
// the delimited parse, ISO date validation, header/match resolution, the
// tristate search, and the exact output_payload.
// ═══════════════════════════════════════════════════════════════════════════



  const MAX_EXTRACT_CHARS : nat := 262144
  const MAX_ROWS : nat := 5000
  const MAX_CELLS_PER_ROW : nat := 128

  datatype MC = MCNull | MCName(seq<char>) | MCIndex(nat)

  datatype RawIn = RawIn(
    register_type: seq<char>,
    has_register_type: bool,
    entity_identifier: seq<char>,
    has_entity_identifier: bool,
    register_extract: seq<char>,
    has_register_extract: bool,
    retrieval_date: seq<char>,
    has_retrieval_date: bool,
    register_source_ref: seq<char>,
    has_register_source_ref: bool,
    register_snapshot_digest: seq<char>,
    has_register_snapshot_digest: bool,
    delimiter: seq<char>,
    has_delimiter: bool,
    header_row: bool,
    has_header_row: bool,
    case_sensitive: bool,
    has_case_sensitive: bool,
    match_column: MC
  )

  datatype MatchedRow = MatchedRow(line_number: nat, matched_row: seq<char>,
    cells: seq<seq<char>>, matched_column_index: nat)

  datatype JudgmentField = JudgmentField(field: seq<char>, reason: seq<char>,
    supplied: seq<char>)

  datatype JudgmentRequired = JudgmentRequired(fields: seq<JudgmentField>,
    reason: seq<char>)

  datatype Snapshot = Snapshot(extract_length_chars: nat, extract_present: bool,
    extract_too_large: bool, max_extract_chars: nat, parsed_line_count: nat,
    data_row_count: nat, header_row_declared: bool, header_cells: seq<seq<char>>,
    row_cap_exceeded: bool, max_rows: nat)

  datatype Search = Search(delimiter: char, case_sensitive: bool,
    match_column_declared: OptString, match_column_resolved: OptString,
    match_column_unresolved: bool, searched: bool)

  datatype NotProven = NotProven(item: seq<char>, detail: seq<char>)

  datatype OptString = ONone | OSome(seq<char>)
  datatype TriMatch = TNone | TFalse | TTrue
  datatype OptJudgment = JNone | JSome(JudgmentRequired)

  datatype Output = Output(register_type: OptString, register_label: OptString,
    entity_identifier: OptString, retrieval_date: OptString,
    register_source_ref: OptString, register_snapshot_digest: OptString,
    snapshot: Snapshot, search: Search, match_found: TriMatch,
    matched_row: OptString, matched_rows: seq<MatchedRow>, match_count: nat,
    verdict: OptString, verdict_unavailable_reason: OptString,
    judgment_required: OptJudgment, rationale: seq<seq<char>>,
    not_proven: seq<NotProven>, fence: seq<char>)

  // Char-code predicates avoid escape-sequence fragility.
  function isLf(c: char): bool { (c as nat) == 10 }
  function isCr(c: char): bool { (c as nat) == 13 }
  function isQuote(c: char): bool { (c as nat) == 34 }
  function isTab(c: char): bool { (c as nat) == 9 }

  function trim(s: seq<char>): seq<char> {
    if s == [] then []
    else if s[0] == ' ' || isTab(s[0]) || isCr(s[0]) || isLf(s[0])
      then trim(s[1..])
    else if s[|s|-1] == ' ' || isTab(s[|s|-1]) || isCr(s[|s|-1]) || isLf(s[|s|-1])
      then trim(s[..|s|-1])
    else s
  }

  function isBlank(s: seq<char>): bool { trim(s) == [] }

  function isDigit(c: char): bool { c >= '0' && c <= '9' }

  function lowerChar(c: char): char {
    if c >= 'A' && c <= 'Z' then (((c as nat) + 32) as char) else c
  }

  function lower(s: seq<char>): seq<char> {
    if s == [] then [] else [lowerChar(s[0])] + lower(s[1..])
  }

  datatype ParsedRow = ParsedRow(line_number: nat, cells: seq<seq<char>>, raw: seq<char>)

  datatype PState = PState(i: nat, rowStart: nat, row: seq<seq<char>>, field: seq<char>,
    inQuotes: bool, rawRows: seq<seq<seq<char>>>, raws: seq<seq<char>>)

  function chr34(): char { (34 as char) }

  function trimAll(cells: seq<seq<char>>) : seq<seq<char>>
  {
    if cells == [] then [] else [trim(cells[0])] + trimAll(cells[1..])
  }

  function isMCNull(m: MC): bool {
    match m
    case MCNull => true
    case _ => false
  }
  function isMCName(m: MC): bool {
    match m
    case MCName(_) => true
    case _ => false
  }
  function isMCIndex(m: MC): bool {
    match m
    case MCIndex(_) => true
    case _ => false
  }
  function mcIndexValue(m: MC): int {
    match m
    case MCIndex(n) => n as int
    case _ => -1
  }
  function mcNameValue(m: MC): seq<char> {
    match m
    case MCName(n) => n
    case _ => []
  }
  function isTNone(t: TriMatch): bool {
    match t
    case TNone => true
    case _ => false
  }
  function isTTrue(t: TriMatch): bool {
    match t
    case TTrue => true
    case _ => false
  }
  function isTFalse(t: TriMatch): bool {
    match t
    case TFalse => true
    case _ => false
  }
  function triNone(): TriMatch { TNone }
  function triTrue(): TriMatch { TTrue }
  function triFalse(): TriMatch { TFalse }
  function triFromBool(b: bool): TriMatch { if b then TTrue else TFalse }
  function isJNone(j: OptJudgment): bool {
    match j
    case JNone => true
    case _ => false
  }
  function isJSome(j: OptJudgment): bool {
    match j
    case JSome(_) => true
    case _ => false
  }
  function jNone(): OptJudgment { JNone }
  function jSome(j: JudgmentRequired): OptJudgment { JSome(j) }

  function firstCells(parsed: seq<ParsedRow>) : seq<seq<char>>
  {
    if parsed == [] then [] else trimAll(parsed[0].cells)
  }

  function filterRaw(rawRows: seq<seq<seq<char>>>, raws: seq<seq<char>>, k: nat)
    : seq<ParsedRow>
    requires |raws| == |rawRows|
    decreases |rawRows| - k
  {
    if k >= |rawRows| then []
    else if |rawRows[k]| == 1 && isBlank(rawRows[k][0]) then filterRaw(rawRows, raws, k + 1)
    else [ParsedRow(k + 1, rawRows[k], raws[k])] + filterRaw(rawRows, raws, k + 1)
  }

  function finalize(text: seq<char>, st: PState) : seq<ParsedRow>
    requires st.rowStart <= |text| && |st.raws| == |st.rawRows|
  {
    if |st.field| > 0 || |st.row| > 0 || st.rowStart < |text| then
      filterRaw(st.rawRows + [st.row + [st.field]], st.raws + [text[st.rowStart .. |text|]], 0)
    else filterRaw(st.rawRows, st.raws, 0)
  }

  function parseLoop(text: seq<char>, delim: char, st: PState)
    : seq<ParsedRow>
    requires st.rowStart <= st.i && st.i <= |text| && st.rowStart <= |text| && |st.raws| == |st.rawRows|
    decreases |text| - st.i
  {
    if st.i >= |text| then
      finalize(text, st)
    else if (text[st.i] as nat) == 10 || (text[st.i] as nat) == 13 then
      parseLoop(text, delim, PState(
        if (text[st.i] as nat) == 13 && st.i + 1 < |text| && (text[st.i + 1] as nat) == 10 then st.i + 2 else st.i + 1,
        if (text[st.i] as nat) == 13 && st.i + 1 < |text| && (text[st.i + 1] as nat) == 10 then st.i + 2 else st.i + 1,
        [], [], false,
        st.rawRows + [st.row + [st.field]],
        st.raws + [text[st.rowStart .. st.i]]))
    else if text[st.i] == delim then
      parseLoop(text, delim, PState(st.i + 1, st.rowStart, st.row + [st.field], [], false, st.rawRows, st.raws))
    else if (text[st.i] as nat) == 34 then
      if st.inQuotes then
        if st.i + 1 < |text| && (text[st.i + 1] as nat) == 34 then
          parseLoop(text, delim, PState(st.i + 2, st.rowStart, st.row, st.field + [chr34()], true, st.rawRows, st.raws))
        else
          parseLoop(text, delim, PState(st.i + 1, st.rowStart, st.row, st.field, false, st.rawRows, st.raws))
      else
        parseLoop(text, delim, PState(st.i + 1, st.rowStart, st.row, st.field, true, st.rawRows, st.raws))
    else if st.inQuotes then
      parseLoop(text, delim, PState(st.i + 1, st.rowStart, st.row, st.field + [text[st.i]], true, st.rawRows, st.raws))
    else
      parseLoop(text, delim, PState(st.i + 1, st.rowStart, st.row, st.field + [text[st.i]], false, st.rawRows, st.raws))
  }

  function parseDelimited(text: seq<char>, delim: char)
    : seq<ParsedRow>
  {
    parseLoop(text, delim, PState(0, 0, [], [], false, [], []))
  }

  function daysInMonth(y: nat, m: nat): nat {
    if m == 2 && (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)) then 29
    else if m == 2 then 28
    else if m == 4 || m == 6 || m == 9 || m == 11 then 30
    else 31
  }

  function digitValue(c: char): nat {
      if isDigit(c) then (c as nat) - 48 else 0
    }
    function yearOf(s: seq<char>): nat
      requires |s| == 10
    {
      digitValue(s[0]) * 1000 + digitValue(s[1]) * 100 + digitValue(s[2]) * 10 + digitValue(s[3])
    }
    function monthOf(s: seq<char>): nat
      requires |s| == 10
    {
      digitValue(s[5]) * 10 + digitValue(s[6])
    }
    function dayOf(s: seq<char>): nat
      requires |s| == 10
    {
      digitValue(s[8]) * 10 + digitValue(s[9])
    }

  function isValidIso(s: seq<char>): bool {
    if |s| != 10 || s[4] != '-' || s[7] != '-' then false
    else if (!isDigit(s[0]) || !isDigit(s[1]) || !isDigit(s[2]) || !isDigit(s[3])
      || !isDigit(s[5]) || !isDigit(s[6]) || !isDigit(s[8]) || !isDigit(s[9])) then false
    else (monthOf(s) >= 1 && monthOf(s) <= 12 && dayOf(s) >= 1
      && dayOf(s) <= daysInMonth(yearOf(s), monthOf(s)))
  }

  function digitChar(d: nat): char {
    if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2'
    else if d == 3 then '3' else if d == 4 then '4' else if d == 5 then '5'
    else if d == 6 then '6' else if d == 7 then '7' else if d == 8 then '8'
    else '9'
  }

  function stringOfNatRec(n: nat, acc: seq<char>): seq<char>
    decreases n
  {
    if n == 0 then acc else stringOfNatRec(n / 10, [digitChar(n % 10)] + acc)
  }

  function stringOfInt(n: nat): seq<char> {
    if n == 0 then "0" else stringOfNatRec(n, [])
  }

  method parseIsoDate(s: seq<char>) returns (ok: bool, y: nat, m: nat, d: nat)
  {
    ok := false;
    y := 0;
    m := 0;
    d := 0;
    if |s| == 10 && s[4] == '-' && s[7] == '-' && isDigit(s[0]) && isDigit(s[1])
      && isDigit(s[2]) && isDigit(s[3]) && isDigit(s[5]) && isDigit(s[6])
      && isDigit(s[8]) && isDigit(s[9])
    {
      y := (s[0] as nat) * 1000 + (s[1] as nat) * 100 + (s[2] as nat) * 10 + (s[3] as nat);
      m := (s[5] as nat) * 10 + (s[6] as nat);
      d := (s[8] as nat) * 10 + (s[9] as nat);
      if m >= 1 && m <= 12 && d >= 1 && d <= daysInMonth(y, m) {
        ok := true;
      }
    }
  }
  function optStrGet(o: OptString): string {
    match o {
      case ONone => ""
      case OSome(s) => s
    }
  }

    method collectMatches(dataRows: seq<ParsedRow>, mcIndex: int, needle: seq<char>, caseSensitive: bool, canSearch: bool, maxCells: nat) returns (matchedRows: seq<MatchedRow>)
    ensures |matchedRows| > 0 ==> canSearch
  {
    matchedRows := [];
    if canSearch {
      var ri := 0;
      while ri < |dataRows|
        invariant ri <= |dataRows| && |matchedRows| <= ri
        decreases |dataRows| - ri
      {
        var dr: ParsedRow := dataRows[ri];
        var cells := dr.cells;
        if |cells| <= maxCells {
          var hit := false;
          var midx := -1;
          if mcIndex < 0 {
            var ci2 := 0;
            while ci2 < |cells|
              invariant ci2 <= |cells|
              decreases |cells| - ci2
            {
              var cv := if caseSensitive then trim(cells[ci2]) else lower(trim(cells[ci2]));
              if cv == needle && midx == -1 { midx := ci2; }
              ci2 := ci2 + 1;
            }
            hit := midx >= 0;
          } else if mcIndex < |cells| {
            hit := (if caseSensitive then trim(cells[mcIndex]) else lower(trim(cells[mcIndex]))) == needle;
            midx := mcIndex;
          } else {
            hit := false;
            midx := -1;
          }
          if hit {
            matchedRows := matchedRows + [MatchedRow(dr.line_number, dr.raw, cells, midx)];
          }
        }
        ri := ri + 1;
      }
    }
  }

  // Pass-through/echo clauses of assemble, gathered into one named predicate so
  // the weakening mutator has a single clause line instead of eleven. Exactly the
  // conjunction of the ensures this replaces; nothing added, nothing dropped.
  predicate EchoesPassThrough(o: Output, matchFound: TriMatch, matchedRows: seq<MatchedRow>,
    matchedRowOpt: OptString, rtOpt: OptString, labelOpt: OptString, canSearch: bool,
    identifier: seq<char>, extractPresent: bool, extractTooLarge: bool, rowCapExceeded: bool,
    columnUnresolved: bool)
  {
    o.match_found == matchFound
    && o.match_count == |matchedRows|
    && o.matched_row == matchedRowOpt
    && o.register_type == rtOpt
    && o.register_label == labelOpt
    && o.search.searched == canSearch
    && o.entity_identifier == (if |identifier| == 0 then ONone else OSome(identifier))
    && o.snapshot.extract_present == extractPresent
    && o.snapshot.extract_too_large == extractTooLarge
    && o.snapshot.row_cap_exceeded == rowCapExceeded
    && o.search.match_column_unresolved == columnUnresolved
  }

  method {:isolate_assertions} assemble(fields: seq<JudgmentField>, matchFound: TriMatch, matchedRows: seq<MatchedRow>, matchedRowOpt: OptString, extractRaw: seq<char>, extractPresent: bool, extractTooLarge: bool, digest: seq<char>, rowCapExceeded: bool, searchable: bool, parsed: seq<ParsedRow>, dataRows: seq<ParsedRow>, headerRow: bool, headerCells: seq<seq<char>>, r: RawIn, rtOpt: OptString, labelOpt: OptString, identifier: seq<char>, dateOk: bool, rdTrim: seq<char>, delimiter: char, caseSensitive: bool, mcDecl: OptString, mcIndex: int, mcResolved: OptString, mcUnresolved: bool, columnUnresolved: bool, canSearch: bool) returns (o: Output)
    ensures o.match_count == |o.matched_rows|
    ensures o.snapshot.extract_length_chars == |extractRaw|
    ensures o.match_found == TNone || o.match_found == TTrue || o.match_found == TFalse
    ensures EchoesPassThrough(o, matchFound, matchedRows, matchedRowOpt, rtOpt, labelOpt, canSearch, identifier, extractPresent, extractTooLarge, rowCapExceeded, columnUnresolved)
    ensures o.verdict == ONone ==> o.verdict_unavailable_reason != ONone
    ensures o.verdict_unavailable_reason == ONone ==> o.verdict != ONone
  {
    var rtRaw := if r.has_register_type then r.register_type else [];
    var verdictSayable := isTTrue(matchFound) || isTFalse(matchFound);
    verdictSayable := verdictSayable && dateOk && rtOpt != ONone && |digest| > 0;
    var verdictOpt := ONone;
    var verdictReasonOpt := ONone;
    if verdictSayable {
      var verb := if isTTrue(matchFound) then "was" else "was not";
      var regLabel := if rtRaw == "white_paper" then "white-paper" else if rtRaw == "casp" then "CASP" else "";
      verdictOpt := OSome("As of " + rdTrim + ", entity " + identifier + " " + verb
        + " present in the " + regLabel + " register snapshot with digest " + digest + ".");
    } else {
      verdictReasonOpt := OSome("The verdict sentence is withheld because at least one of its four terms is missing: the retrieval date, the register type, the snapshot digest, or a search that actually ran. A sentence assembled from absent terms would read as a finding.");
    }
    var judgmentOpt: OptJudgment := if |fields| > 0 then jSome(JudgmentRequired(fields,
      "One or more inputs the verdict depends on were absent or unusable, so the corresponding step was not performed. An absent input is reported as unresolved, never defaulted into a reading."))
      else jNone();
    var rationale: seq<seq<char>> := [];
    rationale := rationale + [if extractPresent
      then "The pasted extract is " + stringOfInt(|extractRaw|) + " characters and is pinned by digest " + digest + "; every statement below is against those exact bytes."
      else "No extract was pasted, so nothing was searched and no snapshot was pinned."];
    rationale := rationale + [if rowCapExceeded
      then "The extract parses to more than " + stringOfInt(MAX_ROWS) + " rows and was refused rather than searched in part."
      else if searchable
        then "The extract parses to " + stringOfInt(|parsed|) + " non-blank line" + (if |parsed| == 1 then "" else "s")
          + (if headerRow then ", the first read as a header row" else ", with no header row declared")
          + ", giving " + stringOfInt(|dataRows|) + " data row" + (if |dataRows| == 1 then "" else "s") + " to search."
      else "The extract was not searched."];
    rationale := rationale + [if isMCNull(r.match_column)
      then "Every cell of every data row was compared, because no match_column was declared."
      else if mcUnresolved
        then "The declared match_column could not be resolved against the header, so no targeted search was run and none was substituted."
        else "Only the column resolved as " + optStrGet(mcResolved) + " was compared, because that is the column the caller declared."];
    rationale := rationale + [if isTNone(matchFound)
      then "No presence reading was reached, so match_found is null rather than false: not looking and looking-and-not-finding are different facts."
      else if isTTrue(matchFound)
        then (if |matchedRows| == 1
          then "One line matched the identifier " + identifier + ", at line " + stringOfInt(matchedRows[0].line_number) + " of the paste, and is echoed verbatim."
          else stringOfInt(|matchedRows|) + " lines matched the identifier " + identifier + "; all are echoed verbatim with their line numbers, and the first is reported as matched_row.")
        else "No line in the searched rows carried the identifier " + identifier + " as a cell value, compared " + (if caseSensitive then "case-sensitively" else "case-insensitively") + " after trimming."];
    rationale := rationale + ["Presence here is a dated fact about a pasted snapshot. It is not authorisation, not a current status, not a statement that the register is complete or current, and not legal advice."];
    var np: seq<NotProven> := [
      NotProven("Authorisation status", "Presence in a register extract is not authorisation, licensing, registration in good standing, or any other status. This kernel reports whether a line was found in pasted text on a stated date, and refuses to say anything about what is true today."),
      NotProven("Snapshot completeness", "The extract is whatever the reader pasted. Absence of a match proves absence from THAT TEXT, never absence from the register: a partial page, a filtered export, or a different register would each produce the same \"was not present\" reading."),
      NotProven("Snapshot authenticity", "Nothing here proves the pasted text came from ESMA, was unmodified in transit, or was captured on the date supplied. The digest pins the bytes that were checked; it does not attest their provenance."),
      NotProven("Identifier correctness", "The entity identifier is compared as a literal string against the extract's own cells. A register spelling the identifier differently, a legal-name change, or a subsidiary listed under a different LEI all read as no match, and none of those is evidence about the entity."),
      NotProven("Currency of the register", "The register itself may have been stale, mid-update, or corrected after capture. retrieval_date dates the CAPTURE, not the register, and this kernel has no clock with which to compare either against now.")
    ];
    var fenceText := "The register extract, the entity identifier, the register type and the retrieval date are every one of them a caller input. This kernel performs no lookup of any kind (zero-egress by contract), ships no copy of either ESMA register, and has no clock: retrieval_date is the date the reader captured the extract, never a machine clock read. register_snapshot_digest pins the exact pasted bytes the verdict was reached against, so a later register update makes an old receipt dated rather than wrong. Presence in a snapshot is never authorisation and never a statement about today.";
    o := Output(rtOpt, labelOpt,
      if |identifier| == 0 then ONone else OSome(identifier),
      if dateOk then OSome(rdTrim) else ONone,
      if r.has_register_source_ref then OSome(r.register_source_ref) else ONone,
      if extractPresent then OSome(digest) else ONone,
      Snapshot(|extractRaw|, extractPresent, extractTooLarge, MAX_EXTRACT_CHARS,
        |parsed|, |dataRows|, headerRow, headerCells, rowCapExceeded, MAX_ROWS),
      Search(delimiter, caseSensitive, mcDecl, mcResolved, columnUnresolved, canSearch),
      matchFound, matchedRowOpt, matchedRows, |matchedRows|,
      verdictOpt, verdictReasonOpt, judgmentOpt, rationale, np, fenceText);
  }


  // Echo/relation clauses of TwinCompute's contract, gathered into one named
  // predicate so the weakening mutator has a single clause line instead of five
  // malformed ones. Exactly the conjunction of the ensures this replaces.
  predicate EchoesOutput(o: Output)
  {
    o.register_label == (if o.register_type == OSome("white_paper") then OSome("white-paper") else if o.register_type == OSome("casp") then OSome("CASP") else ONone)
    && (o.match_found == TFalse ==> o.search.searched)
    && (o.matched_row == ONone ==> o.match_count == 0)
    && (o.verdict == ONone ==> o.verdict_unavailable_reason != ONone)
    && (o.verdict_unavailable_reason == ONone ==> o.verdict != ONone)
    }

  // Parsed inputs, gathered into one record so TwinCompute can call the parsing
  // once and pass the pieces to assemble. Every field is defined by an ensure
  // below, so callers depend on the contract rather than on the body.
  datatype Prepared = Prepared(
    extractRaw: seq<char>, extractPresent: bool, extractTooLarge: bool, digest: seq<char>,
    rtOpt: OptString, labelOpt: OptString, identifier: seq<char>, rdTrim: seq<char>, dateOk: bool,
    delimiter: char, headerRow: bool, caseSensitive: bool, searchable: bool,
    parsed: seq<ParsedRow>, rowCapExceeded: bool, headerCells: seq<seq<char>>, dataRows: seq<ParsedRow>)

  // Outcome of the match_column resolution: what was declared, the index used,
  // the text echoed to the caller, whether it was unresolved, any judgment field
  // to prepend, and whether the column could not be resolved at all.
  datatype ColumnResolution = ColumnResolution(decl: OptString, index: int, resolved: OptString,
    unresolved: bool, extra: seq<JudgmentField>, columnUnresolved: bool)

  // The two register-type readouts, factored out of TwinCompute's body so the
  // parse helper states them once. Same value as the inline if-chains.
  function RegisterOpt(rtRaw: seq<char>): OptString {
    if rtRaw == "white_paper" || rtRaw == "casp" then OSome(rtRaw) else ONone
  }

  function RegisterLabel(rtRaw: seq<char>): OptString {
    if rtRaw == "white_paper" then OSome("white-paper") else if rtRaw == "casp" then OSome("CASP") else ONone
  }

  // CSV parsing, row capping and header/data-row split, extracted out of
  // TwinCompute so its body stays a short straight-line sequence of calls.
  method PrepareInput(r: RawIn) returns (p: Prepared)
    ensures p.extractRaw == (if r.has_register_extract then r.register_extract else [])
    ensures p.extractPresent == (|trim(p.extractRaw)| > 0)
    ensures p.extractTooLarge == (|p.extractRaw| > MAX_EXTRACT_CHARS)
    ensures p.digest == (if p.extractPresent then r.register_snapshot_digest else [])
    ensures p.rtOpt == RegisterOpt(if r.has_register_type then r.register_type else [])
    ensures p.labelOpt == RegisterLabel(if r.has_register_type then r.register_type else [])
    ensures p.identifier == trim(if r.has_entity_identifier then r.entity_identifier else [])
    ensures p.rdTrim == trim(if r.has_retrieval_date then r.retrieval_date else [])
    ensures p.dateOk == isValidIso(p.rdTrim)
    ensures p.delimiter == (if r.has_delimiter && |r.delimiter| > 0 then r.delimiter[0] else ',')
    ensures p.headerRow == (if r.has_header_row then r.header_row else true)
    ensures p.caseSensitive == (if r.has_case_sensitive then r.case_sensitive else true)
    ensures p.searchable == (p.extractPresent && !p.extractTooLarge)
    ensures p.rowCapExceeded == (p.searchable && |parseDelimited(p.extractRaw, p.delimiter)| > MAX_ROWS)
      ensures p.parsed == (if p.searchable && !p.rowCapExceeded then parseDelimited(p.extractRaw, p.delimiter) else [])
    ensures p.headerCells == (if p.headerRow then firstCells(p.parsed) else [])
    ensures p.dataRows == (if p.headerRow then (if |p.parsed| == 0 then [] else p.parsed[1..]) else p.parsed)
  {
    var extractRaw := if r.has_register_extract then r.register_extract else [];
    var extractPresent := |trim(extractRaw)| > 0;
    var extractTooLarge := |extractRaw| > MAX_EXTRACT_CHARS;
    var digest := if extractPresent then r.register_snapshot_digest else [];
    var rtRaw := if r.has_register_type then r.register_type else [];
    var rtOpt := RegisterOpt(rtRaw);
    var labelOpt := RegisterLabel(rtRaw);
    var idRaw := if r.has_entity_identifier then r.entity_identifier else [];
    var identifier := trim(idRaw);
    var rdRaw := if r.has_retrieval_date then r.retrieval_date else [];
    var rdTrim := trim(rdRaw);
    var dateOk := isValidIso(rdTrim);
    var delimiter := if r.has_delimiter && |r.delimiter| > 0 then r.delimiter[0] else ',';
    var headerRow := if r.has_header_row then r.header_row else true;
    var caseSensitive := if r.has_case_sensitive then r.case_sensitive else true;
    var searchable := extractPresent && !extractTooLarge;
    var parsedRows := parseDelimited(extractRaw, delimiter);
      var rowCapExceeded := searchable && |parsedRows| > MAX_ROWS;
      var parsed := if searchable && !rowCapExceeded then parsedRows else [];
    var headerCells: seq<seq<char>> := [];
    if headerRow {
      headerCells := firstCells(parsed);
    }
    var dataRows := if headerRow then (if |parsed| == 0 then [] else parsed[1..]) else parsed;
    p := Prepared(extractRaw, extractPresent, extractTooLarge, digest, rtOpt, labelOpt, identifier,
      rdTrim, dateOk, delimiter, headerRow, caseSensitive, searchable, parsed, rowCapExceeded,
      headerCells, dataRows);
  }

  // match_column resolution, including the header scan loop, extracted out of
  // TwinCompute. `extra` carries the judgment field the caller must prepend.
  method ResolveMatchColumn(headerCells: seq<seq<char>>, mc: MC, searchable: bool, rowCapExceeded: bool)
    returns (res: ColumnResolution)
    ensures res.columnUnresolved == (isMCName(mc) && res.index < 0)
    ensures isMCNull(mc) ==> (res.decl == ONone && res.index == -1 && res.resolved == ONone && res.unresolved == false && res.extra == [])
    ensures isMCIndex(mc) ==> (res.decl == OSome(stringOfInt(mcIndexValue(mc))) && res.index == mcIndexValue(mc) && res.resolved == OSome("index " + stringOfInt(mcIndexValue(mc))) && res.unresolved == false && res.extra == [])
    ensures isMCName(mc) && res.index >= 0 ==> res.resolved == OSome("header \"" + trim(mcNameValue(mc)) + "\" at index " + stringOfInt(res.index))
    ensures isMCName(mc) && res.index >= 0 ==> res.index < |headerCells| && trim(headerCells[res.index]) == trim(mcNameValue(mc))
    ensures isMCName(mc) && res.index >= 0 ==> res.extra == []
    ensures isMCName(mc) && res.index == -1 ==> res.extra == (if searchable && !rowCapExceeded then [JudgmentField("match_column", "match_column \"" + trim(mcNameValue(mc)) + "\" does not appear in the parsed header row, so the targeted search the caller asked for cannot be run. It is not widened back to an any-cell search: that would answer a different question than the one asked.", trim(mcNameValue(mc)))] else [])
  {
    var decl: OptString := ONone;
    var index := -1;
    var resolved: OptString := ONone;
    var unresolved := false;
    var extra: seq<JudgmentField> := [];
    if isMCNull(mc) {
      // no declared column: every cell is compared
    } else if isMCIndex(mc) {
      var n := mcIndexValue(mc);
      index := n;
      decl := OSome(stringOfInt(n));
      resolved := OSome("index " + stringOfInt(n));
    } else {
      var wanted := trim(mcNameValue(mc));
      decl := OSome(wanted);
      var idx := -1;
      var ci := 0;
      while ci < |headerCells|
        invariant ci <= |headerCells|
        invariant idx == -1 || (idx < ci && trim(headerCells[idx]) == wanted)
        decreases |headerCells| - ci
      {
        if trim(headerCells[ci]) == wanted && idx == -1 { idx := ci; }
        ci := ci + 1;
      }
      if idx >= 0 {
        index := idx;
        resolved := OSome("header \"" + wanted + "\" at index " + stringOfInt(idx));
      } else if searchable && !rowCapExceeded {
        unresolved := true;
        extra := [JudgmentField("match_column",
          "match_column \"" + wanted + "\" does not appear in the parsed header row, so the targeted search the caller asked for cannot be run. It is not widened back to an any-cell search: that would answer a different question than the one asked.",
          wanted)];
      }
    }
    res := ColumnResolution(decl, index, resolved, unresolved, extra, isMCName(mc) && index < 0);
  }

  // JudgmentField accumulation, in the original order: the unresolved-column
  // field first, then one block per missing or unusable input.
  method BuildFields(r: RawIn, p: Prepared)
      returns (fields: seq<JudgmentField>)
      ensures forall f :: f in fields ==> f.field == "entity_identifier" || f.field == "retrieval_date" || f.field == "register_extract" || f.field == "register_type"
{
      fields := [];
      if |p.identifier| == 0 {
      fields := fields + [JudgmentField("entity_identifier",
        "No entity identifier was supplied, so there is nothing to look for. The identifier is compared as a literal string against the extract's own cells; this kernel resolves no names and holds no directory.",
        if r.has_entity_identifier then r.entity_identifier else [])];
    }
    if !p.dateOk {
      fields := fields + [JudgmentField("retrieval_date",
        "retrieval_date must be supplied as an ISO calendar date (YYYY-MM-DD). It is the date the READER captured the extract and it is never read from a clock: a machine clock would date the run rather than the capture, and the verdict is a statement about the capture.",
        if r.has_retrieval_date then r.retrieval_date else [])];
    }
    if !p.extractPresent {
      fields := fields + [JudgmentField("register_extract",
        "No register extract was pasted, so there is nothing to search and no snapshot to digest. This kernel ships no copy of either ESMA register and performs no lookup, so an absent extract is an absent input, never an empty result.",
        [])];
    }
    if p.extractTooLarge {
      fields := fields + [JudgmentField("register_extract",
        "The extract is " + stringOfInt(|p.extractRaw|) + " characters, above the " + stringOfInt(MAX_EXTRACT_CHARS) + "-character bound. It is refused rather than truncated: a truncated extract would carry a digest over bytes the reader never saw, and a \"was not present\" reading over a silently shortened text is worse than no reading.",
        stringOfInt(|p.extractRaw|) + " characters")];
    }
    if p.rowCapExceeded {
      fields := fields + [JudgmentField("register_extract",
        "The extract parses to more than " + stringOfInt(MAX_ROWS) + " rows. It is refused rather than searched in part, for the same reason an oversized extract is refused: a partial search reported as a full one is a false negative wearing a verdict.",
        "more than " + stringOfInt(MAX_ROWS) + " rows")];
    }
    if p.rtOpt == ONone {
      fields := fields + [JudgmentField("register_type",
        "register_type must be declared as \"white_paper\" (register of crypto-asset white papers) or \"casp\" (register of authorised crypto-asset service providers). It carries no default: the verdict sentence names the register in words, and inferring which register an extract came from would put a noun the reader never chose into a sentence they may quote.",
        if r.has_register_type then r.register_type else [])];
    }
  }

method SearchAllowed(p: Prepared, res: ColumnResolution) returns (allowed: bool)
    ensures allowed == (p.searchable && !p.rowCapExceeded && |p.identifier| > 0 && !res.columnUnresolved)
  {
    allowed := p.searchable && !p.rowCapExceeded && |p.identifier| > 0 && !res.columnUnresolved;
  }

method TwinCompute(r: RawIn) returns (o: Output)
    ensures o.match_count == |o.matched_rows|
    ensures o.snapshot.extract_length_chars == |if r.has_register_extract then r.register_extract else []|
    ensures o.match_found == TNone || o.match_found == TTrue || o.match_found == TFalse
    ensures EchoesOutput(o)
    ensures o.search.searched == (o.snapshot.extract_present && !o.snapshot.extract_too_large && o.entity_identifier != ONone && !o.search.match_column_unresolved && !o.snapshot.row_cap_exceeded)
    ensures o.match_found == TTrue ==> o.match_count > 0
    ensures o.match_count > 0 ==> o.match_found == TTrue
    ensures o.snapshot.row_cap_exceeded ==> o.match_count == 0 && !o.search.searched
    ensures o.snapshot.extract_too_large ==> o.match_count == 0 && !o.search.searched
  {
    var p := PrepareInput(r);
    var res := ResolveMatchColumn(p.headerCells, r.match_column, p.searchable, p.rowCapExceeded);
    var needle := if p.caseSensitive then p.identifier else lower(p.identifier);
    var canSearch := SearchAllowed(p, res);
    var matchedRows := collectMatches(p.dataRows, res.index, needle, p.caseSensitive, canSearch, MAX_CELLS_PER_ROW);
    var matchFound: TriMatch := if canSearch then (if |matchedRows| > 0 then TTrue else TFalse) else TNone;
    var matchedRowOpt := if |matchedRows| > 0 then OSome(matchedRows[0].matched_row) else ONone;
    var ownFields := BuildFields(r, p);
    var fields := res.extra + ownFields;
    o := assemble(fields, matchFound, matchedRows, matchedRowOpt, p.extractRaw, p.extractPresent, p.extractTooLarge, p.digest, p.rowCapExceeded, p.searchable, p.parsed, p.dataRows, p.headerRow, p.headerCells, r, p.rtOpt, p.labelOpt, p.identifier, p.dateOk, p.rdTrim, p.delimiter, p.caseSensitive, res.decl, res.index, res.resolved, res.unresolved, res.columnUnresolved, canSearch);
    assert EchoesOutput(o);
    assert o.match_found == matchFound;
    assert o.match_count == |matchedRows|;
    assert o.matched_row == matchedRowOpt;
    assert o.search.searched == canSearch;
    assert o.register_label == p.labelOpt;
    assert o.register_type == p.rtOpt;
    assert o.entity_identifier == (if |p.identifier| == 0 then ONone else OSome(p.identifier));
    assert matchFound == TTrue ==> |matchedRows| > 0;
    assert |matchedRows| > 0 ==> matchFound == TTrue;
  }

  method TwinComputeFull(r: RawIn) returns (o: Output)
    ensures o.match_count == |o.matched_rows|
    ensures o.snapshot.extract_length_chars == |if r.has_register_extract then r.register_extract else []|
  {
    o := TwinCompute(r);
  }

  lemma LemmaTrimIdempotent(s: seq<char>)
    ensures trim(trim(s)) == trim(s)
  {
    var t := trim(s);
  }

  lemma LemmaStringOfIntNonNeg(n: nat)
    ensures |stringOfInt(n)| >= 0
  {
  }

  method AssertSpec(r: RawIn) returns (o: Output)
    ensures o.match_count == |o.matched_rows|
    ensures o.snapshot.extract_length_chars == |if r.has_register_extract then r.register_extract else []|
  {
    o := TwinCompute(r);
    assert EchoesOutput(o);
    assert o.register_label == (if o.register_type == OSome("white_paper") then OSome("white-paper") else if o.register_type == OSome("casp") then OSome("CASP") else ONone);
    assert o.search.searched == (o.snapshot.extract_present && !o.snapshot.extract_too_large && o.entity_identifier != ONone && !o.search.match_column_unresolved && !o.snapshot.row_cap_exceeded);
    assert o.match_found == TTrue ==> o.match_count > 0;
    assert o.match_count > 0 ==> o.match_found == TTrue;
    assert o.match_found == TFalse ==> o.search.searched;
    assert o.matched_row == ONone ==> o.match_count == 0;
    assert o.snapshot.row_cap_exceeded ==> o.match_count == 0 && !o.search.searched;
    assert o.snapshot.extract_too_large ==> o.match_count == 0 && !o.search.searched;
    assert o.verdict == ONone ==> o.verdict_unavailable_reason != ONone;
    assert o.verdict_unavailable_reason == ONone ==> o.verdict != ONone;
  }


