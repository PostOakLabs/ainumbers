// Target: art-559-attest-calc-agent-independence
// Dafny model. Model of compute(pp)'s output_payload over exact values.
// NO float types anywhere. Strings are seq<char>, nullable strings are OptStr,
// counters are int. The driver resolves safeStr/nonEmpty and passes the
// normalised inputs. Dafny decides declaration gating, the tool allowlist,
// party labels, effective party_id under the commitment-scheme rules, and the
// commitment and rejection counts. Detail strings are built in the driver.

datatype OptStr = NoStr | Str(s: seq<char>)

datatype PartyIn = PartyIn(role: OptStr, party_id: OptStr, scheme: OptStr)

datatype PartyOut = PartyOut(
  party_role: OptStr,
  party_id: OptStr,
  tag: seq<char>,
  has_scheme: bool,
  scheme: OptStr,
  is_commitment: bool
)

datatype Out = Out(
  calc_agent_id: OptStr,
  relationship_declaration: OptStr,
  disclosure_note: OptStr,
  trigger_execution_hash: OptStr,
  trigger_tool_id: OptStr,
  independence_asserted: bool,
  parties: seq<PartyOut>,
  commitment_count: int,
  rejected_count: int
)

const NONE_DECL: seq<char> := "none"
const DISCLOSED_DECL: seq<char> := "disclosed"
const SHA256_SALTED_SCHEME: seq<char> := "sha256-salted@1"
const TOOL_251: seq<char> := "art-251-compute-parametric-trigger-payout"
const TOOL_252: seq<char> := "art-252-validate-cat-bond-trigger-terms"
const TOOL_309: seq<char> := "art-309-parametric-index-deriver"

function isHex(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f')
}

function allHexFrom(s: seq<char>, i: int): bool
  requires 0 <= i
  decreases |s| - i
{
  if i >= |s| then true else isHex(s[i]) && allHexFrom(s, i + 1)
}

function validCommitment(s: seq<char>): bool
{
  if |s| != 71 then false
  else if s[0..7] != "sha256:" then false
  else allHexFrom(s, 7)
}

predicate validRole(r: OptStr)
{
  r == Str("cedant") || r == Str("sponsor") || r == Str("reinsurer") || r == Str("other")
}

predicate validTool(t: OptStr)
{
  t == Str(TOOL_251) || t == Str(TOOL_252) || t == Str(TOOL_309)
}

function isCommitment(p: PartyIn): bool
{
  match p.party_id {
    case NoStr => false
    case Str(pid) => match p.scheme {
      case NoStr => false
      case Str(sc) => sc == SHA256_SALTED_SCHEME && validCommitment(pid)
    }
  }
}

function partyIdOut(p: PartyIn): OptStr
{
  match p.party_id {
    case NoStr => NoStr
    case Str(pid) => match p.scheme {
      case NoStr => Str(pid)
      case Str(sc) =>
        if sc != SHA256_SALTED_SCHEME then NoStr
        else if !validCommitment(pid) then NoStr
        else Str(pid)
    }
  }
}

function labelFor(p: PartyIn): seq<char>
{
  if isCommitment(p) then "private-commitment" else "asserted"
}

function schemeRejects(p: PartyIn): int
{
  match p.scheme {
    case NoStr => 0
    case Str(sc) => match p.party_id {
      case NoStr => 0
      case Str(pid) => if sc != SHA256_SALTED_SCHEME || !validCommitment(pid) then 1 else 0
    }
  }
}

function partyRejects(p: PartyIn): int
{
  (if !validRole(p.role) then 1 else 0)
  + (if p.party_id == NoStr then 1 else 0)
  + schemeRejects(p)
}

function countRejects(ps: seq<PartyIn>): int
  decreases |ps|
{
  if |ps| == 0 then 0 else partyRejects(ps[0]) + countRejects(ps[1..])
}

function totalRejects(calc_ok: bool, rel_ok: bool, hash_ok: bool, tool_ok: bool, ps: seq<PartyIn>): int
{
  (if !calc_ok then 1 else 0)
  + (if !rel_ok then 1 else 0)
  + (if !hash_ok then 1 else 0)
  + (if !tool_ok then 1 else 0)
  + countRejects(ps)
  + (if |ps| == 0 then 1 else 0)
}

function countCommitments(ps: seq<PartyIn>): int
  decreases |ps|
{
  if |ps| == 0 then 0
  else (if isCommitment(ps[0]) then 1 else 0) + countCommitments(ps[1..])
}

function partiesOut(ps: seq<PartyIn>): seq<PartyOut>
  decreases |ps|
{
  if |ps| == 0 then []
  else [PartyOut(ps[0].role, partyIdOut(ps[0]), labelFor(ps[0]),
                 ps[0].scheme != NoStr, ps[0].scheme, isCommitment(ps[0]))]
       + partiesOut(ps[1..])
}

lemma CommitmentCountBound(ps: seq<PartyIn>)
  ensures countCommitments(ps) <= |ps|
  decreases |ps|
{
  if |ps| > 0 {
    CommitmentCountBound(ps[1..]);
  }
}

lemma Facts()
  ensures !validCommitment("")
  ensures !validCommitment("sha256:abc")
  ensures validTool(Str(TOOL_251))
  ensures validTool(Str(TOOL_309))
  ensures !validTool(Str("art-000"))
  ensures validRole(Str("cedant"))
  ensures !validRole(Str("other-party"))
  ensures isCommitment(PartyIn(Str("cedant"), Str("cedant-example-co"), NoStr)) == false
  ensures labelFor(PartyIn(Str("cedant"), Str("cedant-example-co"), NoStr)) == "asserted"
  ensures partyRejects(PartyIn(Str("cedant"), Str("cedant-example-co"), NoStr)) == 0
{
}

method TwinCompute(
  calc_agent_id: OptStr,
  declaration: OptStr,
  disclosure_note_in: OptStr,
  trigger_execution_hash: OptStr,
  tool_raw: OptStr,
  parties_in: seq<PartyIn>
) returns (o: Out)
  // SPEC S1
  ensures o.independence_asserted == (declaration == Str(NONE_DECL))
  // SPEC S2
  ensures o.relationship_declaration == (if declaration == Str(NONE_DECL) || declaration == Str(DISCLOSED_DECL) then declaration else NoStr)
  // SPEC S3
  ensures o.disclosure_note == (if declaration == Str(DISCLOSED_DECL) then disclosure_note_in else NoStr)
  // SPEC S4
  ensures o.trigger_tool_id == (if validTool(tool_raw) then tool_raw else NoStr)
  // SPEC S5
  ensures o.trigger_execution_hash == trigger_execution_hash
  // SPEC S6
  ensures o.calc_agent_id == calc_agent_id
  // SPEC S7
  ensures o.parties == partiesOut(parties_in)
  // SPEC S8
  ensures o.commitment_count == countCommitments(parties_in)
  // SPEC S9
  ensures o.rejected_count == totalRejects(calc_agent_id != NoStr, declaration == Str(NONE_DECL) || declaration == Str(DISCLOSED_DECL), trigger_execution_hash != NoStr, validTool(tool_raw), parties_in)
  // CANDIDATE S10
  ensures o.commitment_count <= |parties_in|
{
  var relOk: bool := declaration == Str(NONE_DECL) || declaration == Str(DISCLOSED_DECL);
  var toolOk: bool := validTool(tool_raw);
  CommitmentCountBound(parties_in);
  o := Out(calc_agent_id,
           if relOk then declaration else NoStr,
           if declaration == Str(DISCLOSED_DECL) then disclosure_note_in else NoStr,
           trigger_execution_hash,
           if toolOk then tool_raw else NoStr,
           declaration == Str(NONE_DECL),
           partiesOut(parties_in),
           countCommitments(parties_in),
           totalRejects(calc_agent_id != NoStr, relOk, trigger_execution_hash != NoStr, toolOk, parties_in));
}

method AssertSpec(
  calc_agent_id: OptStr,
  declaration: OptStr,
  disclosure_note_in: OptStr,
  trigger_execution_hash: OptStr,
  tool_raw: OptStr,
  parties_in: seq<PartyIn>
)
{
  var o := TwinCompute(calc_agent_id, declaration, disclosure_note_in,
                       trigger_execution_hash, tool_raw, parties_in);
  assert o.independence_asserted == (declaration == Str(NONE_DECL));
  assert o.relationship_declaration == (if declaration == Str(NONE_DECL) || declaration == Str(DISCLOSED_DECL) then declaration else NoStr);
  assert o.disclosure_note == (if declaration == Str(DISCLOSED_DECL) then disclosure_note_in else NoStr);
  assert o.trigger_tool_id == (if validTool(tool_raw) then tool_raw else NoStr);
  assert o.trigger_execution_hash == trigger_execution_hash;
  assert o.calc_agent_id == calc_agent_id;
  assert o.parties == partiesOut(parties_in);
  assert o.commitment_count == countCommitments(parties_in);
  assert o.rejected_count == totalRejects(calc_agent_id != NoStr, declaration == Str(NONE_DECL) || declaration == Str(DISCLOSED_DECL), trigger_execution_hash != NoStr, validTool(tool_raw), parties_in);
  assert o.commitment_count <= |parties_in|;
  Facts();
}
