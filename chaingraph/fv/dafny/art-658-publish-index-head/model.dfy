// Dafny model of compute() for art-658-publish-index-head.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the Basic Multilingual Plane).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype Out = Out(stream: J, signer: J, seq_no: J, prev_head_hash: J, root: J, timestamp: J, rotates_to: J, structural_error: J, is_genesis: bool, head_hash: J, signature_valid: J, signature_verified_by: J, chain_valid: J, chain_verified_by: J, chain_errors: J, errors: J, not_proven: J, fence: J, regulatory_framework: J)

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == key then Some(ps[0].1)
  else LookupPairs(ps[1..], key)
}

// Property read x.key: only an object has the fields read here (none of them is a built-in property).
function Get(x: Opt, key: seq<int>): Opt {
  if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None
}

// !x || typeof x !== 'object' (arrays are objects; null is not)
predicate NotObject(x: Opt) {
  x.None? || !(x.v.JObj? || x.v.JArr?)
}

// typeof x === 'string' && x !== ''
predicate NonEmptyText(x: Opt) {
  x.Some? && x.v.JStr? && |x.v.s| > 0
}

predicate StartsDidKey(x: Opt) {
  x.Some? && x.v.JStr? && |x.v.s| >= 8 && x.v.s[..8] == U("did:key:")
}

predicate IsLowerHex(c: int) {
  ('0' as int <= c <= '9' as int) || ('a' as int <= c <= 'f' as int)
}

// /^sha256:[0-9a-f]{64}$/
predicate IsDigest(x: Opt) {
  x.Some? && x.v.JStr? && |x.v.s| == 71 && x.v.s[..7] == U("sha256:") && forall i :: 7 <= i < 71 ==> IsLowerHex(x.v.s[i])
}

predicate IsDigit(c: int) {
  '0' as int <= c <= '9' as int
}

// /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}/ (a prefix test)
predicate IsTimestamp(x: Opt) {
  x.Some? && x.v.JStr? && |x.v.s| >= 19
  && IsDigit(x.v.s[0]) && IsDigit(x.v.s[1]) && IsDigit(x.v.s[2]) && IsDigit(x.v.s[3]) && x.v.s[4] == '-' as int
  && IsDigit(x.v.s[5]) && IsDigit(x.v.s[6]) && x.v.s[7] == '-' as int && IsDigit(x.v.s[8]) && IsDigit(x.v.s[9])
  && x.v.s[10] == 'T' as int && IsDigit(x.v.s[11]) && IsDigit(x.v.s[12]) && x.v.s[13] == ':' as int
  && IsDigit(x.v.s[14]) && IsDigit(x.v.s[15]) && x.v.s[16] == ':' as int && IsDigit(x.v.s[17]) && IsDigit(x.v.s[18])
}

// Number.isInteger(x) && x >= 0
predicate IsSeq(x: Opt) {
  x.Some? && x.v.JNum? && x.v.r.Floor as real == x.v.r && x.v.r >= 0.0
}

// x === "text" for a property read
predicate IsText(x: Opt, t: seq<int>) {
  x == Some(JStr(t))
}

function HeadError(head: Opt, lbl: seq<int>): Opt {
  var proof := Get(head, U("proof"));
  if NotObject(head) then Some(JStr(lbl + U(" is required.")))
  else if !NonEmptyText(Get(head, U("stream"))) then Some(JStr(lbl + U(".stream is required.")))
  else if !StartsDidKey(Get(head, U("signer"))) then Some(JStr(lbl + U(".signer must be a did:key.")))
  else if !IsSeq(Get(head, U("seq"))) then Some(JStr(lbl + U(".seq must be a non-negative integer.")))
  else if Get(head, U("prev_head_hash")) != Some(JNull) && !IsDigest(Get(head, U("prev_head_hash"))) then Some(JStr(lbl + U(".prev_head_hash must be null (genesis) or a \"sha256:\"-prefixed digest.")))
  else if !IsDigest(Get(head, U("root"))) then Some(JStr(lbl + U(".root must be a \"sha256:\"-prefixed digest.")))
  else if !IsTimestamp(Get(head, U("timestamp"))) then Some(JStr(lbl + U(".timestamp must be an RFC3339 timestamp.")))
  else if Get(head, U("rotates_to")).Some? && !StartsDidKey(Get(head, U("rotates_to"))) then Some(JStr(lbl + U(".rotates_to, when present, must be a did:key.")))
  else if NotObject(proof) then Some(JStr(lbl + U(".proof is required (the head must already be signed).")))
  else if !IsText(Get(proof, U("type")), U("DataIntegrityProof")) || !IsText(Get(proof, U("cryptosuite")), U("eddsa-jcs-2022")) then Some(JStr(lbl + U(".proof must carry type \"DataIntegrityProof\" and cryptosuite \"eddsa-jcs-2022\".")))
  else if !IsText(Get(proof, U("proofPurpose")), U("assertionMethod")) then Some(JStr(lbl + U(".proof.proofPurpose must be \"assertionMethod\".")))
  else if !(Get(proof, U("proofValue")).Some? && Get(proof, U("proofValue")).v.JStr? && |Get(proof, U("proofValue")).v.s| > 0 && Get(proof, U("proofValue")).v.s[0] == 'z' as int) then Some(JStr(lbl + U(".proof.proofValue is required (multibase, base58btc).")))
  else if Get(proof, U("verificationMethod")) != Get(head, U("signer")) then Some(JStr(lbl + U(".proof.verificationMethod must equal ") + lbl + U(".signer (a head is self-attesting).")))
  else None
}

function ClaimError(claim: Opt, lbl: seq<int>): Opt {
  if NotObject(claim) then Some(JStr(lbl + U(" is required (the caller's own verification result).")))
  else if !(Get(claim, U("verified")).Some? && Get(claim, U("verified")).v.JBool?) then Some(JStr(lbl + U(".verified must be a boolean.")))
  else if !NonEmptyText(Get(claim, U("verified_by"))) then Some(JStr(lbl + U(".verified_by is required (free text naming the tool/method used to verify).")))
  else None
}

function Seq(head: Opt): real
  requires Get(head, U("seq")).Some? && Get(head, U("seq")).v.JNum?
{
  Get(head, U("seq")).v.r
}

// The structural error, as compute() builds it step by step.
function StructuralError(pp: Opt): Opt {
  var head := Get(pp, U("head"));
  var e1 := HeadError(head, U("head"));
  if e1.Some? then e1
  else if ClaimError(Get(pp, U("signature_verification")), U("signature_verification")).Some? then ClaimError(Get(pp, U("signature_verification")), U("signature_verification"))
  else if Seq(head) > 0.0 && Get(pp, U("prior_head")).Some? && HeadError(Get(pp, U("prior_head")), U("prior_head")).Some? then HeadError(Get(pp, U("prior_head")), U("prior_head"))
  else if Seq(head) > 0.0 && Get(pp, U("prior_head")).Some? && ClaimError(Get(pp, U("chain_verification")), U("chain_verification")).Some? then ClaimError(Get(pp, U("chain_verification")), U("chain_verification"))
  else if Seq(head) == 0.0 && Get(head, U("prev_head_hash")) != Some(JNull) then Some(JStr(U("head.seq is 0 (genesis) but head.prev_head_hash is not null.")))
  else if Seq(head) > 0.0 && Get(head, U("prev_head_hash")) == Some(JNull) then Some(JStr(U("head.seq is greater than 0 but head.prev_head_hash is null (only a genesis head may omit prev_head_hash).")))
  else None
}

// JavaScript truthiness of a JSON value.
predicate Truthy(v: J) {
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(r) => r != 0.0
  case JStr(s) => |s| > 0
  case _ => true
}

// (pp.head && pp.head.rotates_to) ?? null
function RotatesTo(head: Opt): J {
  if head.None? then JNull
  else if !Truthy(head.v) then head.v
  else if Get(head, U("rotates_to")).Some? then Get(head, U("rotates_to")).v
  else JNull
}

function Field(head: Opt, key: seq<int>): J {
  if Get(head, key).Some? then Get(head, key).v else JNull
}

const NOT_PROVEN: J := JArr([JObj([(U("item"), JStr(U("Signature / chain verification"))), (U("detail"), JStr(U("signature_valid and chain_valid are the CALLER's own verification claim (e.g. from running _head.mjs's verifyHeadProof/verifyChain, or chaingraph/standard/head-commit.test.mjs, off-node before calling this node), asserted and digested into this receipt -- exactly like art-562's stage-reference citations. This node does not itself execute Ed25519 verification (the real zkVM guest has no WebCrypto at all; an in-kernel verify() result would not be reproducible across this repo's required execution environments).")))]), JObj([(U("item"), JStr(U("Equivocation detection"))), (U("detail"), JStr(U("A head-file tip proves the signer's claimed index-stream tip at this seq; it does not itself detect the same signer publishing a different, conflicting index level or weight set for the same (stream, seq) elsewhere. That needs the ocg-head-tlog@1 witness backing (a later WU), not this node.")))]), JObj([(U("item"), JStr(U("Rebalance / correction-cycle enforcement"))), (U("detail"), JStr(U("This node publishes one head-commit event citing a rebalance-evidence-pack (art-646) or correction (art-647) artifact. It does not itself schedule, trigger, or verify that a rebalance or correction cycle was executed correctly -- those artifacts, and the administrator's own methodology document, are out of scope for this node.")))]), JObj([(U("item"), JStr(U("Root-artifact authenticity"))), (U("detail"), JStr(U("root is a caller-supplied execution_hash citing the period's art-646 rebalance-evidence-pack or art-647 correction artifact, asserted and digested into this receipt. This node performs no lookup against a live artifact store and does not itself verify that the cited hash corresponds to a real, still-valid upstream artifact.")))]), JObj([(U("item"), JStr(U("BMR / SEBI compliance"))), (U("detail"), JStr(U("This receipt evidences one head-commit publication event for an index-level stream. It has no bearing on whether the underlying rebalance or correction was correctly executed and does not itself satisfy EU Benchmark Regulation 2016/1011 (as amended by Regulation (EU) 2025/914, which narrowed BMR scope to critical/significant benchmarks) or SEBI's benchmark-administrator framework -- those are administrator-level oversight-function obligations this document evidences a piece of, never fulfills. This node makes no determination of whether the citing administrator is itself in BMR/SEBI scope.")))])])

const FENCE: J := JStr(U("This node never accepts or handles private key material and never itself runs an Ed25519 verify. signature_valid/chain_valid are the CALLER's own verification claim, asserted and digested into this receipt, never independently re-derived. head_hash is the one field this node DOES independently recompute (pure SHA-256 over the caller-supplied head, never trusted as a caller-asserted value)."))

const REGULATORY: J := JStr(U("SPEC.md §HEAD-1 (this estate's own head-commit primitive, PROV-HEAD-1, DONE/merged) applied to an index/benchmark administrator's publication stream (INDEX-LINEAGE-BUILD-SPEC.md §5); not itself a determination of BMR/SEBI scope or an RDARR-style compliance requirement."))

function Compute(pp: Opt): Out {
  var head := Get(pp, U("head"));
  var err := StructuralError(pp);
  var ok := err.None?;
  var chained := ok && Seq(head) > 0.0 && Get(pp, U("prior_head")).Some?;
  var sig := Get(pp, U("signature_verification"));
  var chain := Get(pp, U("chain_verification"));
  Out(
    if ok then Field(head, U("stream")) else JNull,
    if ok then Field(head, U("signer")) else JNull,
    if ok then Field(head, U("seq")) else JNull,
    if ok then Field(head, U("prev_head_hash")) else JNull,
    if ok then Field(head, U("root")) else JNull,
    if ok then Field(head, U("timestamp")) else JNull,
    RotatesTo(head),
    if ok then JNull else err.v,
    ok && Seq(head) == 0.0,
    JNull,
    if ok then Field(sig, U("verified")) else JNull,
    if ok then Field(sig, U("verified_by")) else JNull,
    if chained then Field(chain, U("verified")) else JNull,
    if chained then Field(chain, U("verified_by")) else JNull,
    if chained && Get(chain, U("errors")).Some? && Get(chain, U("errors")).v.JArr? then Get(chain, U("errors")).v else JArr([]), if ok then JArr([]) else JArr([err.v]),
    NOT_PROVEN, FENCE, REGULATORY)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures SHeadFault(SHead(pp), U("head")) != SNone ==> o.structural_error == SHeadFault(SHead(pp), U("head"))
  ensures (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) != SNone) ==> o.structural_error == SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification"))
  ensures (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && (SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SPrior(pp) != SAbsent && SHeadFault(SPrior(pp), U("prior_head")) != SNone) ==> o.structural_error == SHeadFault(SPrior(pp), U("prior_head"))
  ensures (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && (SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SPrior(pp) != SAbsent && SHeadFault(SPrior(pp), U("prior_head")) == SNone && SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification")) != SNone) ==> o.structural_error == SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification"))
  ensures (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && SField(SHeadJ(pp), U("seq")) == JNum(0.0) && SField(SHeadJ(pp), U("prev_head_hash")) != JNull) ==> o.structural_error == JStr(U("head.seq is 0 (genesis) but head.prev_head_hash is not null."))
  ensures (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && !(SPrior(pp) != SAbsent && (SHeadFault(SPrior(pp), U("prior_head")) != SNone || SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification")) != SNone)) && (SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SField(SHeadJ(pp), U("prev_head_hash")) == JNull && SHas(SHeadJ(pp), U("prev_head_hash"))) ==> o.structural_error == JStr(U("head.seq is greater than 0 but head.prev_head_hash is null (only a genesis head may omit prev_head_hash)."))
  ensures (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && !((SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SPrior(pp) != SAbsent && (SHeadFault(SPrior(pp), U("prior_head")) != SNone || SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification")) != SNone)) && !(SField(SHeadJ(pp), U("seq")) == JNum(0.0) && SField(SHeadJ(pp), U("prev_head_hash")) != JNull) && !((SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SField(SHeadJ(pp), U("prev_head_hash")) == JNull)) ==> o.structural_error == JNull
  ensures o.structural_error != JNull ==> o.stream == JNull && o.signer == JNull && o.seq_no == JNull
  ensures o.structural_error != JNull ==> o.prev_head_hash == JNull && o.root == JNull && o.timestamp == JNull
  ensures o.structural_error == JNull ==> o.stream == SField(SHeadJ(pp), U("stream")) && o.signer == SField(SHeadJ(pp), U("signer")) && o.seq_no == SField(SHeadJ(pp), U("seq"))
  ensures o.structural_error == JNull ==> o.prev_head_hash == SField(SHeadJ(pp), U("prev_head_hash")) && o.root == SField(SHeadJ(pp), U("root")) && o.timestamp == SField(SHeadJ(pp), U("timestamp"))
  ensures o.is_genesis <==> (o.structural_error == JNull && o.seq_no == JNum(0.0))
  ensures o.structural_error != JNull ==> o.signature_valid == JNull && o.signature_verified_by == JNull
  ensures o.structural_error == JNull ==> o.signature_valid == SField(SClaimObj(pp, U("signature_verification")), U("verified")) && o.signature_verified_by == SField(SClaimObj(pp, U("signature_verification")), U("verified_by"))
  ensures (o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent) ==> o.chain_valid == SField(SClaimObj(pp, U("chain_verification")), U("verified")) && o.chain_verified_by == SField(SClaimObj(pp, U("chain_verification")), U("verified_by"))
  ensures !(o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent) ==> o.chain_valid == JNull && o.chain_verified_by == JNull && o.chain_errors == JArr([])
  ensures (o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent && SField(SClaimObj(pp, U("chain_verification")), U("errors")).JArr?) ==> o.chain_errors == SField(SClaimObj(pp, U("chain_verification")), U("errors"))
  ensures (o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent && !SField(SClaimObj(pp, U("chain_verification")), U("errors")).JArr?) ==> o.chain_errors == JArr([])
  ensures SHead(pp) == SAbsent ==> o.rotates_to == JNull
  ensures (SHead(pp) != SAbsent && (SHead(pp).v == JNull || SHead(pp).v == JBool(false) || SHead(pp).v == JNum(0.0) || SHead(pp).v == JStr([]))) ==> o.rotates_to == SHead(pp).v
  ensures (SHead(pp) != SAbsent && !(SHead(pp).v == JNull || SHead(pp).v == JBool(false) || SHead(pp).v == JNum(0.0) || SHead(pp).v == JStr([]))) ==> o.rotates_to == SField(SHeadJ(pp), U("rotates_to"))
  ensures o.head_hash == JNull
  ensures o.not_proven == JArr([JObj([(U("item"), JStr(U("Signature / chain verification"))), (U("detail"), JStr(U("signature_valid and chain_valid are the CALLER's own verification claim (e.g. from running _head.mjs's verifyHeadProof/verifyChain, or chaingraph/standard/head-commit.test.mjs, off-node before calling this node), asserted and digested into this receipt -- exactly like art-562's stage-reference citations. This node does not itself execute Ed25519 verification (the real zkVM guest has no WebCrypto at all; an in-kernel verify() result would not be reproducible across this repo's required execution environments).")))]), JObj([(U("item"), JStr(U("Equivocation detection"))), (U("detail"), JStr(U("A head-file tip proves the signer's claimed index-stream tip at this seq; it does not itself detect the same signer publishing a different, conflicting index level or weight set for the same (stream, seq) elsewhere. That needs the ocg-head-tlog@1 witness backing (a later WU), not this node.")))]), JObj([(U("item"), JStr(U("Rebalance / correction-cycle enforcement"))), (U("detail"), JStr(U("This node publishes one head-commit event citing a rebalance-evidence-pack (art-646) or correction (art-647) artifact. It does not itself schedule, trigger, or verify that a rebalance or correction cycle was executed correctly -- those artifacts, and the administrator's own methodology document, are out of scope for this node.")))]), JObj([(U("item"), JStr(U("Root-artifact authenticity"))), (U("detail"), JStr(U("root is a caller-supplied execution_hash citing the period's art-646 rebalance-evidence-pack or art-647 correction artifact, asserted and digested into this receipt. This node performs no lookup against a live artifact store and does not itself verify that the cited hash corresponds to a real, still-valid upstream artifact.")))]), JObj([(U("item"), JStr(U("BMR / SEBI compliance"))), (U("detail"), JStr(U("This receipt evidences one head-commit publication event for an index-level stream. It has no bearing on whether the underlying rebalance or correction was correctly executed and does not itself satisfy EU Benchmark Regulation 2016/1011 (as amended by Regulation (EU) 2025/914, which narrowed BMR scope to critical/significant benchmarks) or SEBI's benchmark-administrator framework -- those are administrator-level oversight-function obligations this document evidences a piece of, never fulfills. This node makes no determination of whether the citing administrator is itself in BMR/SEBI scope.")))])])
  ensures o.fence == JStr(U("This node never accepts or handles private key material and never itself runs an Ed25519 verify. signature_valid/chain_valid are the CALLER's own verification claim, asserted and digested into this receipt, never independently re-derived. head_hash is the one field this node DOES independently recompute (pure SHA-256 over the caller-supplied head, never trusted as a caller-asserted value)."))
  ensures o.regulatory_framework == JStr(U("SPEC.md §HEAD-1 (this estate's own head-commit primitive, PROV-HEAD-1, DONE/merged) applied to an index/benchmark administrator's publication stream (INDEX-LINEAGE-BUILD-SPEC.md §5); not itself a determination of BMR/SEBI scope or an RDARR-style compliance requirement."))
  ensures o.structural_error == JNull ==> o.errors == JArr([])
  ensures o.structural_error != JNull ==> o.errors == JArr([o.structural_error])
{
  SameAsSpec(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert SHeadFault(SHead(pp), U("head")) != SNone ==> o.structural_error == SHeadFault(SHead(pp), U("head"));
  assert (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) != SNone) ==> o.structural_error == SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification"));
  assert (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && (SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SPrior(pp) != SAbsent && SHeadFault(SPrior(pp), U("prior_head")) != SNone) ==> o.structural_error == SHeadFault(SPrior(pp), U("prior_head"));
  assert (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && (SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SPrior(pp) != SAbsent && SHeadFault(SPrior(pp), U("prior_head")) == SNone && SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification")) != SNone) ==> o.structural_error == SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification"));
  assert (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && SField(SHeadJ(pp), U("seq")) == JNum(0.0) && SField(SHeadJ(pp), U("prev_head_hash")) != JNull) ==> o.structural_error == JStr(U("head.seq is 0 (genesis) but head.prev_head_hash is not null."));
  assert (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && !(SPrior(pp) != SAbsent && (SHeadFault(SPrior(pp), U("prior_head")) != SNone || SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification")) != SNone)) && (SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SField(SHeadJ(pp), U("prev_head_hash")) == JNull && SHas(SHeadJ(pp), U("prev_head_hash"))) ==> o.structural_error == JStr(U("head.seq is greater than 0 but head.prev_head_hash is null (only a genesis head may omit prev_head_hash)."));
  assert (SHeadFault(SHead(pp), U("head")) == SNone && SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone && !((SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SPrior(pp) != SAbsent && (SHeadFault(SPrior(pp), U("prior_head")) != SNone || SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification")) != SNone)) && !(SField(SHeadJ(pp), U("seq")) == JNum(0.0) && SField(SHeadJ(pp), U("prev_head_hash")) != JNull) && !((SField(SHeadJ(pp), U("seq")).JNum? && SField(SHeadJ(pp), U("seq")).r > 0.0) && SField(SHeadJ(pp), U("prev_head_hash")) == JNull)) ==> o.structural_error == JNull;
  assert o.structural_error != JNull ==> o.stream == JNull && o.signer == JNull && o.seq_no == JNull;
  assert o.structural_error != JNull ==> o.prev_head_hash == JNull && o.root == JNull && o.timestamp == JNull;
  assert o.structural_error == JNull ==> o.stream == SField(SHeadJ(pp), U("stream")) && o.signer == SField(SHeadJ(pp), U("signer")) && o.seq_no == SField(SHeadJ(pp), U("seq"));
  assert o.structural_error == JNull ==> o.prev_head_hash == SField(SHeadJ(pp), U("prev_head_hash")) && o.root == SField(SHeadJ(pp), U("root")) && o.timestamp == SField(SHeadJ(pp), U("timestamp"));
  assert o.is_genesis <==> (o.structural_error == JNull && o.seq_no == JNum(0.0));
  assert o.structural_error != JNull ==> o.signature_valid == JNull && o.signature_verified_by == JNull;
  assert o.structural_error == JNull ==> o.signature_valid == SField(SClaimObj(pp, U("signature_verification")), U("verified")) && o.signature_verified_by == SField(SClaimObj(pp, U("signature_verification")), U("verified_by"));
  assert (o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent) ==> o.chain_valid == SField(SClaimObj(pp, U("chain_verification")), U("verified")) && o.chain_verified_by == SField(SClaimObj(pp, U("chain_verification")), U("verified_by"));
  assert !(o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent) ==> o.chain_valid == JNull && o.chain_verified_by == JNull && o.chain_errors == JArr([]);
  assert (o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent && SField(SClaimObj(pp, U("chain_verification")), U("errors")).JArr?) ==> o.chain_errors == SField(SClaimObj(pp, U("chain_verification")), U("errors"));
  assert (o.structural_error == JNull && !o.is_genesis && SPrior(pp) != SAbsent && !SField(SClaimObj(pp, U("chain_verification")), U("errors")).JArr?) ==> o.chain_errors == JArr([]);
  assert SHead(pp) == SAbsent ==> o.rotates_to == JNull;
  assert (SHead(pp) != SAbsent && (SHead(pp).v == JNull || SHead(pp).v == JBool(false) || SHead(pp).v == JNum(0.0) || SHead(pp).v == JStr([]))) ==> o.rotates_to == SHead(pp).v;
  assert (SHead(pp) != SAbsent && !(SHead(pp).v == JNull || SHead(pp).v == JBool(false) || SHead(pp).v == JNum(0.0) || SHead(pp).v == JStr([]))) ==> o.rotates_to == SField(SHeadJ(pp), U("rotates_to"));
  assert o.head_hash == JNull;
  assert o.not_proven == JArr([JObj([(U("item"), JStr(U("Signature / chain verification"))), (U("detail"), JStr(U("signature_valid and chain_valid are the CALLER's own verification claim (e.g. from running _head.mjs's verifyHeadProof/verifyChain, or chaingraph/standard/head-commit.test.mjs, off-node before calling this node), asserted and digested into this receipt -- exactly like art-562's stage-reference citations. This node does not itself execute Ed25519 verification (the real zkVM guest has no WebCrypto at all; an in-kernel verify() result would not be reproducible across this repo's required execution environments).")))]), JObj([(U("item"), JStr(U("Equivocation detection"))), (U("detail"), JStr(U("A head-file tip proves the signer's claimed index-stream tip at this seq; it does not itself detect the same signer publishing a different, conflicting index level or weight set for the same (stream, seq) elsewhere. That needs the ocg-head-tlog@1 witness backing (a later WU), not this node.")))]), JObj([(U("item"), JStr(U("Rebalance / correction-cycle enforcement"))), (U("detail"), JStr(U("This node publishes one head-commit event citing a rebalance-evidence-pack (art-646) or correction (art-647) artifact. It does not itself schedule, trigger, or verify that a rebalance or correction cycle was executed correctly -- those artifacts, and the administrator's own methodology document, are out of scope for this node.")))]), JObj([(U("item"), JStr(U("Root-artifact authenticity"))), (U("detail"), JStr(U("root is a caller-supplied execution_hash citing the period's art-646 rebalance-evidence-pack or art-647 correction artifact, asserted and digested into this receipt. This node performs no lookup against a live artifact store and does not itself verify that the cited hash corresponds to a real, still-valid upstream artifact.")))]), JObj([(U("item"), JStr(U("BMR / SEBI compliance"))), (U("detail"), JStr(U("This receipt evidences one head-commit publication event for an index-level stream. It has no bearing on whether the underlying rebalance or correction was correctly executed and does not itself satisfy EU Benchmark Regulation 2016/1011 (as amended by Regulation (EU) 2025/914, which narrowed BMR scope to critical/significant benchmarks) or SEBI's benchmark-administrator framework -- those are administrator-level oversight-function obligations this document evidences a piece of, never fulfills. This node makes no determination of whether the citing administrator is itself in BMR/SEBI scope.")))])]);
  assert o.fence == JStr(U("This node never accepts or handles private key material and never itself runs an Ed25519 verify. signature_valid/chain_valid are the CALLER's own verification claim, asserted and digested into this receipt, never independently re-derived. head_hash is the one field this node DOES independently recompute (pure SHA-256 over the caller-supplied head, never trusted as a caller-asserted value)."));
  assert o.regulatory_framework == JStr(U("SPEC.md §HEAD-1 (this estate's own head-commit primitive, PROV-HEAD-1, DONE/merged) applied to an index/benchmark administrator's publication stream (INDEX-LINEAGE-BUILD-SPEC.md §5); not itself a determination of BMR/SEBI scope or an RDARR-style compliance requirement."));
  assert o.structural_error == JNull ==> o.errors == JArr([]);
  assert o.structural_error != JNull ==> o.errors == JArr([o.structural_error]);
}

// ---- Specification helpers, written independently of the functions above ----

const SNone: J := JNull

const SAbsent: Opt := None

function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 != key then SFind(ps[1..], key)
  else Some(ps[0].1)
}

// x.key as a JSON value, with undefined shown as JNull
function SField(x: J, key: seq<int>): J {
  match x
  case JObj(ps) => (match SFind(ps, key) case Some(v) => v case None => JNull)
  case _ => JNull
}

predicate SHas(x: J, key: seq<int>) {
  x.JObj? && SFind(x.o, key).Some?
}

function SRead(x: J, key: seq<int>): Opt {
  if x.JObj? then SFind(x.o, key) else None
}

function SHead(pp: Opt): Opt {
  match pp
  case Some(JObj(ps)) => SFind(ps, U("head"))
  case _ => None
}

function SHeadJ(pp: Opt): J {
  match SHead(pp)
  case Some(v) => v
  case None => JNull
}

function SPrior(pp: Opt): Opt {
  match pp
  case Some(JObj(ps)) => SFind(ps, U("prior_head"))
  case _ => None
}

// The claim object as a JSON value (JNull when absent; both fail the object test alike).
function SClaimObj(pp: Opt, key: seq<int>): J {
  match pp
  case Some(JObj(ps)) => (match SFind(ps, key) case Some(v) => v case None => JNull)
  case _ => JNull
}

predicate SDid(x: Opt) {
  match x
  case Some(JStr(t)) => |t| >= 8 && t[0] == 'd' as int && t[1] == 'i' as int && t[2] == 'd' as int && t[3] == ':' as int && t[4] == 'k' as int && t[5] == 'e' as int && t[6] == 'y' as int && t[7] == ':' as int
  case _ => false
}

predicate SHex(x: Opt) {
  match x
  case Some(JStr(t)) => |t| == 71 && t[..7] == [115, 104, 97, 50, 53, 54, 58] && (forall c :: c in t[7..] ==> (48 <= c <= 57 || 97 <= c <= 102))
  case _ => false
}

predicate STime(x: Opt) {
  match x
  case Some(JStr(t)) => |t| >= 19 && (forall i :: i in {0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18} ==> 48 <= t[i] <= 57) && t[4] == 45 && t[7] == 45 && t[10] == 84 && t[13] == 58 && t[16] == 58
  case _ => false
}

function SHeadFault(h: Opt, lbl: seq<int>): J {
  if h.None? || h.v.JNull? || h.v.JBool? || h.v.JNum? || h.v.JStr? then JStr(lbl + U(" is required."))
  else if !(SRead(h.v, U("stream")).Some? && SRead(h.v, U("stream")).v.JStr? && SRead(h.v, U("stream")).v.s != []) then JStr(lbl + U(".stream is required."))
  else if !SDid(SRead(h.v, U("signer"))) then JStr(lbl + U(".signer must be a did:key."))
  else if !(SField(h.v, U("seq")).JNum? && SField(h.v, U("seq")).r >= 0.0 && SField(h.v, U("seq")).r == (SField(h.v, U("seq")).r.Floor) as real) then JStr(lbl + U(".seq must be a non-negative integer."))
  else if !(SRead(h.v, U("prev_head_hash")) == Some(JNull) || SHex(SRead(h.v, U("prev_head_hash")))) then JStr(lbl + U(".prev_head_hash must be null (genesis) or a \"sha256:\"-prefixed digest."))
  else if !SHex(SRead(h.v, U("root"))) then JStr(lbl + U(".root must be a \"sha256:\"-prefixed digest."))
  else if !STime(SRead(h.v, U("timestamp"))) then JStr(lbl + U(".timestamp must be an RFC3339 timestamp."))
  else if !(SRead(h.v, U("rotates_to")).None? || SDid(SRead(h.v, U("rotates_to")))) then JStr(lbl + U(".rotates_to, when present, must be a did:key."))
  else if !(SField(h.v, U("proof")).JObj? || SField(h.v, U("proof")).JArr?) then JStr(lbl + U(".proof is required (the head must already be signed)."))
  else if SField(SField(h.v, U("proof")), U("type")) != JStr(U("DataIntegrityProof")) || SField(SField(h.v, U("proof")), U("cryptosuite")) != JStr(U("eddsa-jcs-2022")) then JStr(lbl + U(".proof must carry type \"DataIntegrityProof\" and cryptosuite \"eddsa-jcs-2022\"."))
  else if SField(SField(h.v, U("proof")), U("proofPurpose")) != JStr(U("assertionMethod")) then JStr(lbl + U(".proof.proofPurpose must be \"assertionMethod\"."))
  else if !(SField(SField(h.v, U("proof")), U("proofValue")).JStr? && SField(SField(h.v, U("proof")), U("proofValue")).s != [] && SField(SField(h.v, U("proof")), U("proofValue")).s[0] == 122) then JStr(lbl + U(".proof.proofValue is required (multibase, base58btc)."))
  else if SRead(SField(h.v, U("proof")), U("verificationMethod")) != SRead(h.v, U("signer")) then JStr(lbl + U(".proof.verificationMethod must equal ") + lbl + U(".signer (a head is self-attesting)."))
  else SNone
}

function SClaimFault(c: J, lbl: seq<int>): J {
  if !(c.JObj? || c.JArr?) then JStr(lbl + U(" is required (the caller's own verification result)."))
  else if !SField(c, U("verified")).JBool? then JStr(lbl + U(".verified must be a boolean."))
  else if !(SField(c, U("verified_by")).JStr? && |SField(c, U("verified_by")).s| >= 1) then JStr(lbl + U(".verified_by is required (free text naming the tool/method used to verify)."))
  else SNone
}

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SFind(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{
  if |ps| > 0 && ps[0].0 != key { FindSame(ps[1..], key); }
}

lemma GetField(x: Opt, k: seq<int>)
  ensures x.Some? ==> SRead(x.v, k) == Get(x, k)
  ensures (if x.Some? then SField(x.v, k) else JNull) == (if Get(x, k).Some? then Get(x, k).v else JNull)
{
  if x.Some? && x.v.JObj? { FindSame(x.v.o, k); }
}

lemma DidSame(x: Opt)
  ensures SDid(x) <==> StartsDidKey(x)
{
  if x.Some? && x.v.JStr? && |x.v.s| >= 8 {
    var t := x.v.s;
    assert U("did:key:") == ['d' as int, 'i' as int, 'd' as int, ':' as int, 'k' as int, 'e' as int, 'y' as int, ':' as int];
    assert t[..8] == [t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7]];
  }
}

lemma HexSame(x: Opt)
  ensures SHex(x) <==> IsDigest(x)
{
  if x.Some? && x.v.JStr? && |x.v.s| == 71 {
    var t := x.v.s;
    assert U("sha256:") == [115, 104, 97, 50, 53, 54, 58];
    assert (forall c :: c in t[7..] ==> (48 <= c <= 57 || 97 <= c <= 102)) <==> (forall i :: 7 <= i < 71 ==> IsLowerHex(t[i])) by {
      if forall i :: 7 <= i < 71 ==> IsLowerHex(t[i]) {
        forall c | c in t[7..] ensures 48 <= c <= 57 || 97 <= c <= 102 { var j :| 0 <= j < 64 && t[7..][j] == c; assert IsLowerHex(t[7 + j]); }
      }
      if forall c :: c in t[7..] ==> (48 <= c <= 57 || 97 <= c <= 102) {
        forall i | 7 <= i < 71 ensures IsLowerHex(t[i]) { assert t[7..][i - 7] == t[i]; assert t[i] in t[7..]; }
      }
    }
  }
}

lemma TimeSame(x: Opt)
  ensures STime(x) <==> IsTimestamp(x)
{
  if x.Some? && x.v.JStr? && |x.v.s| >= 19 {
    var t := x.v.s;
    if IsTimestamp(x) {
      forall i | i in {0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18} ensures 48 <= t[i] <= 57 { assert IsDigit(t[i]); }
    }
    if STime(x) {
      assert forall i :: i in {0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18} ==> 48 <= t[i] <= 57;
      assert 0 in {0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18};
    }
  }
}

lemma HeadSame(h: Opt, lbl: seq<int>)
  ensures HeadError(h, lbl).None? <==> SHeadFault(h, lbl) == SNone
  ensures HeadError(h, lbl).Some? ==> HeadError(h, lbl).v == SHeadFault(h, lbl)
{
  var keys := [U("stream"), U("signer"), U("seq"), U("prev_head_hash"), U("root"), U("timestamp"), U("rotates_to"), U("proof")];
  GetField(h, U("stream")); GetField(h, U("signer")); GetField(h, U("seq")); GetField(h, U("prev_head_hash"));
  GetField(h, U("root")); GetField(h, U("timestamp")); GetField(h, U("rotates_to")); GetField(h, U("proof"));
  DidSame(Get(h, U("signer"))); DidSame(Get(h, U("rotates_to")));
  HexSame(Get(h, U("prev_head_hash"))); HexSame(Get(h, U("root"))); TimeSame(Get(h, U("timestamp")));
  var p := Get(h, U("proof"));
  GetField(p, U("type")); GetField(p, U("cryptosuite")); GetField(p, U("proofPurpose")); GetField(p, U("proofValue")); GetField(p, U("verificationMethod"));
  if h.Some? {
    var pv := SField(h.v, U("proof"));
    assert pv == (if p.Some? then p.v else JNull);
    GetField(Some(pv), U("verificationMethod"));
  }
}

lemma ClaimSame(pp: Opt, key: seq<int>, lbl: seq<int>)
  ensures ClaimError(Get(pp, key), lbl).None? <==> SClaimFault(SClaimObj(pp, key), lbl) == SNone
  ensures ClaimError(Get(pp, key), lbl).Some? ==> ClaimError(Get(pp, key), lbl).v == SClaimFault(SClaimObj(pp, key), lbl)
{
  if pp.Some? && pp.v.JObj? {
    FindSame(pp.v.o, key);
    var c := Get(pp, key);
    if c.Some? && c.v.JObj? { forall k { FindSame(c.v.o, k); } }
  }
}

lemma SameAsSpec(pp: Opt)
  ensures Get(pp, U("head")) == SHead(pp) && Get(pp, U("prior_head")) == SPrior(pp)
  ensures HeadError(SHead(pp), U("head")).None? <==> SHeadFault(SHead(pp), U("head")) == SNone
  ensures HeadError(SHead(pp), U("head")).Some? ==> HeadError(SHead(pp), U("head")).v == SHeadFault(SHead(pp), U("head"))
  ensures HeadError(SPrior(pp), U("prior_head")).None? <==> SHeadFault(SPrior(pp), U("prior_head")) == SNone
  ensures HeadError(SPrior(pp), U("prior_head")).Some? ==> HeadError(SPrior(pp), U("prior_head")).v == SHeadFault(SPrior(pp), U("prior_head"))
  ensures ClaimError(Get(pp, U("signature_verification")), U("signature_verification")).None? <==> SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification")) == SNone
  ensures ClaimError(Get(pp, U("signature_verification")), U("signature_verification")).Some? ==> ClaimError(Get(pp, U("signature_verification")), U("signature_verification")).v == SClaimFault(SClaimObj(pp, U("signature_verification")), U("signature_verification"))
  ensures ClaimError(Get(pp, U("chain_verification")), U("chain_verification")).None? <==> SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification")) == SNone
  ensures ClaimError(Get(pp, U("chain_verification")), U("chain_verification")).Some? ==> ClaimError(Get(pp, U("chain_verification")), U("chain_verification")).v == SClaimFault(SClaimObj(pp, U("chain_verification")), U("chain_verification"))
  ensures forall k :: SField(SHeadJ(pp), k) == Field(Get(pp, U("head")), k)
  ensures forall k :: SField(SClaimObj(pp, U("signature_verification")), k) == Field(Get(pp, U("signature_verification")), k)
  ensures forall k :: SField(SClaimObj(pp, U("chain_verification")), k) == Field(Get(pp, U("chain_verification")), k)
{
  if pp.Some? && pp.v.JObj? { forall k { FindSame(pp.v.o, k); } }
  HeadSame(SHead(pp), U("head"));
  HeadSame(SPrior(pp), U("prior_head"));
  ClaimSame(pp, U("signature_verification"), U("signature_verification"));
  ClaimSame(pp, U("chain_verification"), U("chain_verification"));
  var h := SHead(pp);
  if h.Some? && h.v.JObj? { forall k { FindSame(h.v.o, k); } }
  var c := Get(pp, U("chain_verification"));
  if c.Some? && c.v.JObj? { forall k { FindSame(c.v.o, k); } }
  var s := Get(pp, U("signature_verification"));
  if s.Some? && s.v.JObj? { forall k { FindSame(s.v.o, k); } }
  forall k ensures SField(SHeadJ(pp), k) == Field(Get(pp, U("head")), k) { GetField(Get(pp, U("head")), k); }
  forall k ensures SField(SClaimObj(pp, U("signature_verification")), k) == Field(Get(pp, U("signature_verification")), k) { GetField(Get(pp, U("signature_verification")), k); }
  forall k ensures SField(SClaimObj(pp, U("chain_verification")), k) == Field(Get(pp, U("chain_verification")), k) { GetField(Get(pp, U("chain_verification")), k); }
}

// Witness: no head at all.
lemma WitnessNoHead()
  ensures var o := Compute(Some(JObj([]))); o.structural_error == JStr(U("head is required.")) && o.stream == JNull && !o.is_genesis && o.rotates_to == JNull
{
}

// Witness: a head of 0 fails the object test, but (pp.head && pp.head.rotates_to) ?? null gives 0.
lemma WitnessZeroHead()
  ensures var o := Compute(Some(JObj([(U("head"), JNum(0.0))]))); o.rotates_to == JNum(0.0) && o.structural_error == JStr(U("head is required.")) && o.signature_valid == JNull
{
}

// Witness: a head with a stream but a signer that is not a did:key.
lemma WitnessBadSigner()
  ensures var o := Compute(Some(JObj([(U("head"), JObj([(U("stream"), JStr(U("s"))), (U("signer"), JStr(U("key:x")))]))]))); o.structural_error == JStr(U("head.signer must be a did:key.")) && o.chain_errors == JArr([])
{
}
