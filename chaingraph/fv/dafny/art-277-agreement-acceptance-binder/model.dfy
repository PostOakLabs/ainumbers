// Model of the agreement acceptance record: the five input checks and, when all
// pass, the template, body hash, referenced hash, accepting role, previous proof
// hash and statement that are recorded.
//
// The raw parameter object is tagged by value kind; a value that is not a string
// counts as empty. Strings are trimmed and hashes lower-cased; lower-casing
// covers the ASCII letters, which decides the hexadecimal test.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

predicate IsSpace(c: char)
{
  c == '\t' || c == '\n' || c == '\U{B}' || c == '\U{C}' || c == '\r' || c == ' ' || c == '\U{A0}' || c == '\U{1680}' ||
  '\U{2000}' <= c <= '\U{200A}' || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimEnd(TrimStart(s))
}

predicate IsHexDigit(c: char)
{
  ('0' <= c && c <= '9') || ('a' <= c && c <= 'f')
}

predicate IsHex64(s: seq<char>)
{
  |s| == 64 && forall i :: 0 <= i < |s| ==> IsHexDigit(s[i])
}

predicate RoleValid(s: seq<char>)
{
  s == "party_a" || s == "party_b"
}

predicate PrevOk(s: seq<char>)
{
  |s| == 0 || IsHex64(s)
}

function AllValidOf(refHash: seq<char>, templateId: seq<char>, bodyHash: seq<char>, role: seq<char>, prev: seq<char>): bool
{
  IsHex64(refHash) && IsHex64(bodyHash) && |templateId| > 0 && RoleValid(role) && PrevOk(prev)
}

function Str(pp: J, k: seq<char>): seq<char>
{
  var v := Get(pp, k);
  if v.JStr? then Trim(v.s) else ""
}

function RefHash(pp: J): seq<char> { Lower(Str(pp, "referenced_execution_hash")) }

function TemplateId(pp: J): seq<char> { Str(pp, "template_id") }

function BodyHash(pp: J): seq<char> { Lower(Str(pp, "body_sha256")) }

function Role(pp: J): seq<char> { Str(pp, "accepting_party_role") }

function PrevHash(pp: J): seq<char> { Lower(Str(pp, "previous_proof_hash")) }

function Statement(pp: J): seq<char>
{
  if Str(pp, "acceptance_statement") != "" then Str(pp, "acceptance_statement")
  else "I accept the referenced agreement at the exact template, body hash, and variable map identified below."
}

datatype Opt = None | Some(value: seq<char>)

datatype Check = Check(name: seq<char>, pass: bool, detail: seq<char>)

datatype Out = Out(
  checkRef: Check,
  checkBody: Check,
  checkTemplate: Check,
  checkRole: Check,
  checkPrev: Check,
  allValid: bool,
  templateId: Opt,
  bodyHash: Opt,
  refHash: Opt,
  role: Opt,
  prevHash: Opt,
  statement: Opt,
  notice: seq<char>,
  disclaimer: seq<char>
)

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures o.checkRef == Check("referenced_execution_hash_valid", IsHex64(RefHash(pp)), if IsHex64(RefHash(pp)) then "ok" else "referenced_execution_hash must be a 64-char lowercase hex SHA-256")
  // SPEC S2
  ensures o.checkBody == Check("body_sha256_valid", IsHex64(BodyHash(pp)), if IsHex64(BodyHash(pp)) then "ok" else "body_sha256 must be a 64-char lowercase hex SHA-256")
  // SPEC S3
  ensures o.checkTemplate == Check("template_id_present", |TemplateId(pp)| > 0, if |TemplateId(pp)| > 0 then TemplateId(pp) else "template_id is required")
  // SPEC S4
  ensures o.checkRole == Check("accepting_party_role_valid", Role(pp) == "party_a" || Role(pp) == "party_b", if Role(pp) == "party_a" || Role(pp) == "party_b" then Role(pp) else "accepting_party_role must be one of: party_a, party_b")
  // SPEC S5
  ensures o.checkPrev == Check("previous_proof_hash_valid_if_present", |PrevHash(pp)| == 0 || IsHex64(PrevHash(pp)), if |PrevHash(pp)| == 0 || IsHex64(PrevHash(pp)) then "ok" else "previous_proof_hash, if provided, must be a 64-char lowercase hex SHA-256")
  // SPEC S6
  ensures o.allValid == (IsHex64(RefHash(pp)) && IsHex64(BodyHash(pp)) && |TemplateId(pp)| > 0 && (Role(pp) == "party_a" || Role(pp) == "party_b") && (|PrevHash(pp)| == 0 || IsHex64(PrevHash(pp))))
  // SPEC S7
  ensures o.templateId == (if o.allValid then Some(TemplateId(pp)) else None)
  // SPEC S8
  ensures o.bodyHash == (if o.allValid then Some(BodyHash(pp)) else None)
  // SPEC S9
  ensures o.refHash == (if o.allValid then Some(RefHash(pp)) else None)
  // SPEC S10
  ensures o.role == (if o.allValid then Some(Role(pp)) else None)
  // SPEC S11
  ensures o.prevHash == (if o.allValid && |PrevHash(pp)| > 0 then Some(PrevHash(pp)) else None)
  // SPEC S12
  ensures o.statement == (if o.allValid then Some(Statement(pp)) else None)
  // CANDIDATE C1
  ensures o.refHash.Some? ==> |o.refHash.value| == 64
  ensures o.notice == "This receipt carries no party identity, only the accepting role and the referenced artifact hashes. Real signer identity stays off-platform."
  ensures o.disclaimer == "Not legal advice. Records a stated acceptance of a specific referenced artifact; it does not itself establish legal effect, identity, or enforceability. An OPTIONAL \U{A7}16 eddsa-jcs-2022 signature on this artifact turns it into a countersignable receipt."
{
  var refHash := RefHash(pp);
  var templateId := TemplateId(pp);
  var bodyHash := BodyHash(pp);
  var role := Role(pp);
  var prev := PrevHash(pp);
  var refOk := IsHex64(refHash);
  var bodyOk := IsHex64(bodyHash);
  var templOk := |templateId| > 0;
  var roleOk := RoleValid(role);
  var prevOk := PrevOk(prev);
  var all := AllValidOf(refHash, templateId, bodyHash, role, prev);
  var c1 := Check("referenced_execution_hash_valid", refOk, if refOk then "ok" else "referenced_execution_hash must be a 64-char lowercase hex SHA-256");
  var c2 := Check("body_sha256_valid", bodyOk, if bodyOk then "ok" else "body_sha256 must be a 64-char lowercase hex SHA-256");
  var c3 := Check("template_id_present", templOk, if templOk then templateId else "template_id is required");
  var c4 := Check("accepting_party_role_valid", roleOk, if roleOk then role else "accepting_party_role must be one of: party_a, party_b");
  var c5 := Check("previous_proof_hash_valid_if_present", prevOk, if prevOk then "ok" else "previous_proof_hash, if provided, must be a 64-char lowercase hex SHA-256");
  var notice := "This receipt carries no party identity, only the accepting role and the referenced artifact hashes. Real signer identity stays off-platform.";
  var disclaimer := "Not legal advice. Records a stated acceptance of a specific referenced artifact; it does not itself establish legal effect, identity, or enforceability. An OPTIONAL \U{A7}16 eddsa-jcs-2022 signature on this artifact turns it into a countersignable receipt.";
  if all {
    o := Out(c1, c2, c3, c4, c5, all, Some(templateId), Some(bodyHash), Some(refHash), Some(role), if |prev| > 0 then Some(prev) else None, Some(Statement(pp)), notice, disclaimer);
  } else {
    o := Out(c1, c2, c3, c4, c5, all, None, None, None, None, None, None, notice, disclaimer);
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

lemma Hex64Length(s: seq<char>)
  requires IsHex64(s)
  ensures |s| == 64
{
}

lemma AllValidImpliesChecks(refHash: seq<char>, templateId: seq<char>, bodyHash: seq<char>, role: seq<char>, prev: seq<char>)
  requires AllValidOf(refHash, templateId, bodyHash, role, prev)
  ensures IsHex64(refHash) && IsHex64(bodyHash) && |templateId| > 0 && RoleValid(role) && PrevOk(prev)
{
}

lemma PrevOkBounded(prev: seq<char>)
  requires PrevOk(prev)
  ensures |prev| == 0 || |prev| == 64
{
  if |prev| > 0 {
    Hex64Length(prev);
  }
}

lemma AllValidOutputShape(refHash: seq<char>, templateId: seq<char>, bodyHash: seq<char>, role: seq<char>, prev: seq<char>)
  requires AllValidOf(refHash, templateId, bodyHash, role, prev)
  ensures |templateId| > 0 && (role == "party_a" || role == "party_b") && |bodyHash| == 64
{
  AllValidImpliesChecks(refHash, templateId, bodyHash, role, prev);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.checkRef == Check("referenced_execution_hash_valid", IsHex64(RefHash(pp)), if IsHex64(RefHash(pp)) then "ok" else "referenced_execution_hash must be a 64-char lowercase hex SHA-256");
  assert o.checkBody == Check("body_sha256_valid", IsHex64(BodyHash(pp)), if IsHex64(BodyHash(pp)) then "ok" else "body_sha256 must be a 64-char lowercase hex SHA-256");
  assert o.checkTemplate == Check("template_id_present", |TemplateId(pp)| > 0, if |TemplateId(pp)| > 0 then TemplateId(pp) else "template_id is required");
  assert o.checkRole == Check("accepting_party_role_valid", Role(pp) == "party_a" || Role(pp) == "party_b", if Role(pp) == "party_a" || Role(pp) == "party_b" then Role(pp) else "accepting_party_role must be one of: party_a, party_b");
  assert o.checkPrev == Check("previous_proof_hash_valid_if_present", |PrevHash(pp)| == 0 || IsHex64(PrevHash(pp)), if |PrevHash(pp)| == 0 || IsHex64(PrevHash(pp)) then "ok" else "previous_proof_hash, if provided, must be a 64-char lowercase hex SHA-256");
  assert o.allValid == (IsHex64(RefHash(pp)) && IsHex64(BodyHash(pp)) && |TemplateId(pp)| > 0 && (Role(pp) == "party_a" || Role(pp) == "party_b") && (|PrevHash(pp)| == 0 || IsHex64(PrevHash(pp))));
  assert o.templateId == (if o.allValid then Some(TemplateId(pp)) else None);
  assert o.bodyHash == (if o.allValid then Some(BodyHash(pp)) else None);
  assert o.refHash == (if o.allValid then Some(RefHash(pp)) else None);
  assert o.role == (if o.allValid then Some(Role(pp)) else None);
  assert o.prevHash == (if o.allValid && |PrevHash(pp)| > 0 then Some(PrevHash(pp)) else None);
  assert o.statement == (if o.allValid then Some(Statement(pp)) else None);
  assert o.refHash.Some? ==> |o.refHash.value| == 64;
  assert o.notice == "This receipt carries no party identity, only the accepting role and the referenced artifact hashes. Real signer identity stays off-platform.";
  assert o.disclaimer == "Not legal advice. Records a stated acceptance of a specific referenced artifact; it does not itself establish legal effect, identity, or enforceability. An OPTIONAL \U{A7}16 eddsa-jcs-2022 signature on this artifact turns it into a countersignable receipt.";
}
