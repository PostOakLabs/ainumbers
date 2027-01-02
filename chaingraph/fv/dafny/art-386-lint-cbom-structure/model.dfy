// Model of the structural CBOM lint: which components are algorithm assets,
// which required fields are missing, pattern matching on the upper-cased name,
// primitive and parameter set, the counts, findings, verdict and flags.
// It reads what the file asserts and scans nothing.

datatype OptStr = NoStr | Str(s: seq<char>)

const DATA_VERSION: seq<char> := "cnsa2-targets-2026-07-18"

function patternStr(v: OptStr): seq<char>
{
  match v
  case NoStr => ""
  case Str(s) => s
}

function containsStr(h: seq<char>, p: seq<char>): bool
  decreases |h|
{
  if |p| == 0 then true
  else if |h| < |p| then false
  else if h[0..|p|] == p then true
  else containsStr(h[1..], p)
}

lemma ContainsStrSkip(h: seq<char>, p: seq<char>)
  requires |p| > 0
  requires |h| > 0
  requires h[0] != p[0]
  ensures containsStr(h, p) == containsStr(h[1..], p)
{
  if |h| >= |p| {
    assert h[0..|p|][0] == h[0];
    assert h[0..|p|] != p;
  }
}

lemma ContainsStrSkipWrong(h: seq<char>, p: seq<char>)
  requires |p| > 0
  requires |h| >= |p|
  requires h[0..|p|] != p
  ensures containsStr(h, p) == containsStr(h[1..], p)
{
}

predicate noChar(h: seq<char>, c: char)
  decreases |h|
{
  |h| == 0 || (h[0] != c && noChar(h[1..], c))
}

predicate noCharFrom(h: seq<char>, c: char, k: int)
  decreases |h| - k
{
  0 <= k && (k >= |h| || (h[k] != c && noCharFrom(h, c, k + 1)))
}

lemma NoCharNoElem(h: seq<char>, c: char, i: int)
  requires noChar(h, c)
  requires 0 <= i < |h|
  ensures h[i] != c
  decreases i
{
  if i > 0 {
    assert noChar(h[1..], c);
    NoCharNoElem(h[1..], c, i - 1);
  }
}

lemma NoCharNotIn(h: seq<char>, c: char)
  requires c !in h
  ensures noChar(h, c)
  decreases |h|
{
  if |h| > 0 {
    NoCharNotIn(h[1..], c);
  }
}

lemma NoCharFromNoElem(h: seq<char>, c: char, k: int, i: int)
  requires noCharFrom(h, c, k)
  requires 0 <= k <= i < |h|
  ensures h[i] != c
  decreases i - k
{
  if i > k {
    assert noCharFrom(h, c, k + 1);
    NoCharFromNoElem(h, c, k + 1, i);
  } else {
    assert h[k] != c;
  }
}

lemma NoCharInPattern(h: seq<char>, p: seq<char>, c: char)
  requires |p| > 0
  requires c in p
  requires noChar(h, c)
  ensures !containsStr(h, p)
  decreases |h|
{
  if |h| >= |p| {
    if h[0..|p|] == p {
      var j :| 0 <= j < |p| && p[j] == c;
      assert h[j] == p[j];
      NoCharNoElem(h, c, j);
    }
    assert h[0..|p|] != p;
    ContainsStrSkipWrong(h, p);
    assert noChar(h[1..], c);
    NoCharInPattern(h[1..], p, c);
  }
}

lemma NoCharFromImpliesNoPattern(h: seq<char>, p: seq<char>, c: char, k: int)
  requires |p| > 0
  requires c in p
  requires 0 <= k <= |h|
  requires noCharFrom(h, c, k)
  ensures !containsStr(h[k..], p)
  decreases |h| - k
{
  if k + |p| <= |h| {
    if h[k..][0..|p|] == p {
      var j :| 0 <= j < |p| && p[j] == c;
      assert h[k..][j] == p[j];
      assert h[k + j] == p[j];
      NoCharFromNoElem(h, c, k, k + j);
    }
    assert h[k..][0..|p|] != p;
    ContainsStrSkipWrong(h[k..], p);
    assert h[k..][1..] == h[k + 1..];
    assert noCharFrom(h, c, k + 1);
    NoCharFromImpliesNoPattern(h, p, c, k + 1);
  }
}

function vulnMatch(h: seq<char>): OptStr
{
  if containsStr(h, "RSA") then Str("RSA")
  else if containsStr(h, "ECDSA") then Str("ECDSA")
  else if containsStr(h, "ECDH") then Str("ECDH")
  else if containsStr(h, "DH") then Str("DH")
  else if containsStr(h, "SHA-1") then Str("SHA-1")
  else if containsStr(h, "SHA1") then Str("SHA1")
  else NoStr
}

function cnsa2Match(h: seq<char>): OptStr
{
  if containsStr(h, "ML-KEM-1024") then Str("ML-KEM-1024")
  else if containsStr(h, "ML-DSA-87") then Str("ML-DSA-87")
  else if containsStr(h, "AES-256") then Str("AES-256")
  else if containsStr(h, "SHA-384") then Str("SHA-384")
  else if containsStr(h, "SHA-512") then Str("SHA-512")
  else NoStr
}

function classification(h: seq<char>): seq<char>
{
  if vulnMatch(h) != NoStr then "quantum_vulnerable"
  else if cnsa2Match(h) != NoStr then "cnsa2_ready"
  else "unclassified"
}

function statusesFor(valid: seq<bool>): seq<seq<char>>
  decreases |valid|
{
  if |valid| == 0 then []
  else (if valid[0] then ["STRUCTURAL_VALID"] else ["STRUCTURAL_INVALID"]) + statusesFor(valid[1..])
}

function classesFor(hay: seq<seq<char>>, valid: seq<bool>): seq<seq<char>>
  requires |hay| == |valid|
  decreases |hay|
{
  if |hay| == 0 then []
  else (if valid[0] then [classification(hay[0])] else ["STRUCTURAL_INVALID"]) + classesFor(hay[1..], valid[1..])
}

function countStatus(sts: seq<seq<char>>, t: seq<char>): int
  decreases |sts|
{
  if |sts| == 0 then 0 else (if sts[0] == t then 1 else 0) + countStatus(sts[1..], t)
}

function issuesFor(
  invalid_json: bool, not_object: bool, bad_format: bool,
  bad_version: bool, no_components: bool := false
): seq<seq<char>>
{
  if invalid_json then ["CBOM_NOT_VALID_JSON"]
  else (if not_object then ["CBOM_NOT_AN_OBJECT"] else [])
       + (if bad_format then ["MISSING_OR_INVALID_bomFormat"] else [])
       + (if bad_version then ["MISSING_OR_UNEXPECTED_specVersion"] else [])
       + (if no_components then ["NO_COMPONENTS_FOUND"] else [])
}

function verdictFor(struct_valid: bool, assets: int, vuln: int): seq<char>
{
  if !struct_valid then "INVALID_CBOM"
  else if assets == 0 then "NO_ALGORITHM_ASSETS_FOUND"
  else if vuln > 0 then "QUANTUM_VULNERABLE_PRIMITIVES_ASSERTED"
  else "NO_VULNERABLE_PRIMITIVES_ASSERTED"
}

// A parsed JSON value. Numbers carry their decimal text.
datatype J = JNull | JBool(b: bool) | JNum(n: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(members: seq<Member>)
datatype Member = Member(key: seq<char>, val: J)
datatype Field = Missing | Found(v: J)
// The cbom argument: absent or null, a string that is not JSON, or a value.
datatype Raw = Absent | Unparsable | Given(v: J)
datatype Finding =
  | Invalid(index: int, name: J, missing: seq<seq<char>>)
  | Valid(index: int, name: J, primitive: J, parameterSet: J, classification: seq<char>, matched: OptStr)

function DefaultCbom(): J
{
  JObj([Member("bomFormat", JStr("CycloneDX")), Member("specVersion", JStr("1.6")), Member("components", JArr(DefaultComponents()))])
}

function DefaultComponents(): seq<J>
{
  [
    JObj([Member("type", JStr("cryptographic-asset")), Member("name", JStr("RSA-2048")), Member("cryptoProperties", JObj([Member("assetType", JStr("algorithm")), Member("algorithmProperties", JObj([Member("primitive", JStr("signature")), Member("parameterSetIdentifier", JStr("2048")), Member("certificationLevel", JArr([JStr("none")])), Member("cryptoFunctions", JArr([JStr("sign"), JStr("verify")]))]))]))]),
    JObj([Member("type", JStr("cryptographic-asset")), Member("name", JStr("ML-KEM-1024")), Member("cryptoProperties", JObj([Member("assetType", JStr("algorithm")), Member("algorithmProperties", JObj([Member("primitive", JStr("key-encapsulation")), Member("parameterSetIdentifier", JStr("ML-KEM-1024")), Member("certificationLevel", JArr([JStr("fips140-3")])), Member("cryptoFunctions", JArr([JStr("encapsulate"), JStr("decapsulate")]))]))]))]),
    JObj([Member("type", JStr("cryptographic-asset")), Member("name", JStr("SHA-1")), Member("cryptoProperties", JObj([Member("assetType", JStr("algorithm")), Member("algorithmProperties", JObj([Member("primitive", JStr("hash")), Member("parameterSetIdentifier", JStr("SHA-1")), Member("certificationLevel", JArr([JStr("none")])), Member("cryptoFunctions", JArr([JStr("digest")]))]))]))]),
    JObj([Member("type", JStr("cryptographic-asset")), Member("name", JStr("AES-256-GCM")), Member("cryptoProperties", JObj([Member("assetType", JStr("algorithm")), Member("algorithmProperties", JObj([Member("primitive", JStr("ae")), Member("parameterSetIdentifier", JStr("AES-256")), Member("cryptoFunctions", JArr([JStr("encrypt"), JStr("decrypt")]))]))]))])
  ]
}

function lookup(ms: seq<Member>, k: seq<char>): Field
  decreases |ms|
{
  if |ms| == 0 then Missing else if ms[0].key == k then Found(ms[0].val) else lookup(ms[1..], k)
}

function get(f: Field, k: seq<char>): Field
{
  if f.Found? && f.v.JObj? then lookup(f.v.members, k) else Missing
}

function cbomOf(r: Raw): Field
{
  match r
  case Absent => Found(DefaultCbom())
  case Unparsable => Missing
  case Given(v) => Found(v)
}

predicate invalidOf(r: Raw)
{
  r.Unparsable?
}

predicate notObjectOf(r: Raw)
{
  !cbomOf(r).Found? || !cbomOf(r).v.JObj?
}

predicate badFormatOf(r: Raw)
{
  !notObjectOf(r) && get(cbomOf(r), "bomFormat") != Found(JStr("CycloneDX"))
}

predicate badVersionOf(r: Raw)
{
  !notObjectOf(r) && get(cbomOf(r), "specVersion") != Found(JStr("1.6"))
}

function componentsOf(r: Raw): seq<J>
{
  var f := get(cbomOf(r), "components");
  if f.Found? && f.v.JArr? then f.v.items else []
}

function cryptoOf(c: J): Field
{
  get(Found(c), "cryptoProperties")
}

predicate isAlgorithm(c: J)
{
  get(cryptoOf(c), "assetType") == Found(JStr("algorithm"))
}

function algoProp(c: J, k: seq<char>): Field
{
  get(get(cryptoOf(c), "algorithmProperties"), k)
}

predicate blank(f: Field)
{
  !f.Found? || f.v.JNull? || f.v == JStr("")
}

predicate notArray(f: Field)
{
  !f.Found? || !f.v.JArr?
}

function missingOf(c: J): seq<seq<char>>
{
  (if blank(get(Found(c), "name")) then ["name"] else [])
  + (if blank(algoProp(c, "primitive")) then ["cryptoProperties.algorithmProperties.primitive"] else [])
  + (if blank(algoProp(c, "parameterSetIdentifier")) then ["cryptoProperties.algorithmProperties.parameterSetIdentifier"] else [])
  + (if notArray(algoProp(c, "certificationLevel")) then ["cryptoProperties.algorithmProperties.certificationLevel"] else [])
  + (if notArray(algoProp(c, "cryptoFunctions")) then ["cryptoProperties.algorithmProperties.cryptoFunctions"] else [])
}

predicate truthy(f: Field)
{
  f.Found? &&
  match f.v
  case JNull => false
  case JBool(b) => b
  case JNum(n) => n != "0" && n != "NaN"
  case JStr(s) => s != ""
  case JArr(_) => true
  case JObj(_) => true
}

// String conversion as Array.prototype.join applies it.
function jsText(j: J): seq<char>
  decreases j
{
  match j
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(n) => n
  case JStr(s) => s
  case JArr(items) => joinElems(items)
  case JObj(_) => "[object Object]"
}

function joinElems(items: seq<J>): seq<char>
  decreases items
{
  if |items| == 0 then ""
  else if |items| == 1 then jsText(items[0])
  else jsText(items[0]) + "," + joinElems(items[1..])
}

// An object with its own toString and valueOf members cannot be converted.
predicate unprintable(j: J)
  decreases j
{
  match j
  case JArr(items) => exists i :: 0 <= i < |items| && unprintable(items[i])
  case JObj(ms) => lookup(ms, "toString").Found?
  case _ => false
}

// Upper case, for every character whose upper case contains a letter A to Z.
function upperChar(c: char): seq<char>
{
  var n := c as int;
  if 97 <= n <= 122 then [(n - 32) as char]
  else if n == 223 then "SS"
  else if n == 305 then "I"
  else if n == 383 then "S"
  else if n == 329 then [700 as char, 'N']
  else if n == 496 then ['J', 780 as char]
  else if n == 7830 then ['H', 817 as char]
  else if n == 7831 then ['T', 776 as char]
  else if n == 7832 then ['W', 778 as char]
  else if n == 7833 then ['Y', 778 as char]
  else if n == 7834 then ['A', 702 as char]
  else if n == 64256 then "FF"
  else if n == 64257 then "FI"
  else if n == 64258 then "FL"
  else if n == 64259 then "FFI"
  else if n == 64260 then "FFL"
  else if n == 64261 || n == 64262 then "ST"
  else [c]
}

function upper(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else upperChar(s[0]) + upper(s[1..])
}

function fieldOf(f: Field): J
{
  if f.Found? then f.v else JNull
}

function part(f: Field): seq<seq<char>>
{
  if truthy(f) then [jsText(f.v)] else []
}

function joinSpace(parts: seq<seq<char>>): seq<char>
  decreases |parts|
{
  if |parts| == 0 then "" else if |parts| == 1 then parts[0] else parts[0] + " " + joinSpace(parts[1..])
}

function haystackOf(c: J): seq<char>
{
  upper(joinSpace(part(get(Found(c), "name")) + part(algoProp(c, "primitive")) + part(algoProp(c, "parameterSetIdentifier"))))
}

function validFrom(cs: seq<J>): seq<bool>
  decreases |cs|
{
  if |cs| == 0 then [] else (if isAlgorithm(cs[0]) then [missingOf(cs[0]) == []] else []) + validFrom(cs[1..])
}

function hayFrom(cs: seq<J>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then [] else (if isAlgorithm(cs[0]) then [haystackOf(cs[0])] else []) + hayFrom(cs[1..])
}

lemma SameLength(cs: seq<J>)
  ensures |hayFrom(cs)| == |validFrom(cs)|
  decreases |cs|
{
  if |cs| > 0 {
    SameLength(cs[1..]);
  }
}

function findingOf(c: J, i: int): Finding
{
  var name := get(Found(c), "name");
  if missingOf(c) != [] then
    Invalid(i, if !name.Found? || name.v.JNull? then JStr("(unnamed)") else name.v, missingOf(c))
  else
    var h := haystackOf(c);
    Valid(i, fieldOf(name), fieldOf(algoProp(c, "primitive")), fieldOf(algoProp(c, "parameterSetIdentifier")), "asserted:" + classification(h),
          if vulnMatch(h) != NoStr then vulnMatch(h) else cnsa2Match(h))
}

function findingsFrom(cs: seq<J>, i: int): seq<Finding>
  decreases |cs|
{
  if |cs| == 0 then [] else (if isAlgorithm(cs[0]) then [findingOf(cs[0], i)] else []) + findingsFrom(cs[1..], i + 1)
}

function first50(f: seq<Finding>): seq<Finding>
{
  if |f| > 50 then f[..50] else f
}

predicate outOfDomainOf(r: Raw)
{
  exists i :: 0 <= i < |componentsOf(r)| && badText(componentsOf(r)[i])
}

predicate badText(c: J)
{
  isAlgorithm(c) && missingOf(c) == [] &&
  (unprintable(fieldOf(get(Found(c), "name"))) || unprintable(fieldOf(algoProp(c, "primitive"))) || unprintable(fieldOf(algoProp(c, "parameterSetIdentifier"))))
}

datatype Out = Out(
  verdict: seq<char>,
  data_version: seq<char>,
  structurally_valid: bool,
  issues: seq<seq<char>>,
  total_components: int,
  total_algorithm_assets: int,
  vulnerable_count: int,
  cnsa2_ready_count: int,
  unclassified_count: int,
  structurally_invalid_count: int,
  statuses: seq<seq<char>>,
  classifications: seq<seq<char>>,
  findings: seq<Finding>,
  compliance_flags: seq<seq<char>>,
  out_of_domain: bool
)

lemma LintContainsRsa()
  ensures containsStr("RSA-2048 SIGNATURE 2048", "RSA")
{
}

lemma LintNoRsaInMlKem()
  ensures !containsStr("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024", "RSA")
{
  var h := "ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024";
  NoCharNotIn(h, 'R');
  NoCharInPattern(h, "RSA", 'R');
}

lemma LintVulnMatchRsa()
  ensures vulnMatch("RSA-2048 SIGNATURE 2048") == Str("RSA")
{
  LintContainsRsa();
}

lemma LintVulnMatchSha()
  ensures vulnMatch("SHA-1 HASH SHA-1") == Str("SHA-1")
{
  var h := "SHA-1 HASH SHA-1";
  NoCharNotIn(h, 'R');
  NoCharNotIn(h, 'E');
  NoCharNotIn(h, 'D');
  NoCharInPattern(h, "RSA", 'R');
  NoCharInPattern(h, "ECDSA", 'E');
  NoCharInPattern(h, "ECDH", 'E');
  NoCharInPattern(h, "DH", 'D');
  assert containsStr(h, "SHA-1");
}

lemma LintCnsa2Match()
  ensures cnsa2Match("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024") == Str("ML-KEM-1024")
{
  assert containsStr("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024", "ML-KEM-1024");
}

lemma LintClassRsa()
  ensures classification("RSA-2048 SIGNATURE 2048") == "quantum_vulnerable"
{
  LintVulnMatchRsa();
}

lemma LintMlKemAbsA(h: seq<char>)
  requires noChar(h, 'R') && noChar(h, 'D')
  ensures !containsStr(h, "RSA") && !containsStr(h, "ECDSA") && !containsStr(h, "ECDH")
{
  NoCharInPattern(h, "RSA", 'R');
  NoCharInPattern(h, "ECDSA", 'D');
  NoCharInPattern(h, "ECDH", 'D');
}

lemma LintMlKemAbsB(h: seq<char>)
  requires noChar(h, 'D') && noChar(h, 'H')
  ensures !containsStr(h, "DH") && !containsStr(h, "SHA-1") && !containsStr(h, "SHA1")
{
  NoCharInPattern(h, "DH", 'D');
  NoCharInPattern(h, "SHA-1", 'H');
  NoCharInPattern(h, "SHA1", 'H');
}

lemma LintMlKemClass()
  ensures classification("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024") == "cnsa2_ready"
{
  var h := "ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024";
  NoCharNotIn(h, 'R');
  NoCharNotIn(h, 'D');
  NoCharNotIn(h, 'H');
  LintMlKemAbsA(h);
  LintMlKemAbsB(h);
  LintCnsa2Match();
  assert vulnMatch(h) == NoStr;
  assert cnsa2Match(h) == Str("ML-KEM-1024");
  assert classification(h) == "cnsa2_ready";
}

lemma LintClassMlKem()
  ensures classification("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024") == "cnsa2_ready"
{
  LintMlKemClass();
}

lemma LintClassOther()
  ensures classification("SOMETHING ELSE") == "unclassified"
{
  var h := "SOMETHING ELSE";
  NoCharNotIn(h, 'R');
  NoCharNotIn(h, 'C');
  NoCharNotIn(h, 'D');
  NoCharNotIn(h, 'A');
  NoCharNotIn(h, 'K');
  NoCharInPattern(h, "RSA", 'R');
  NoCharInPattern(h, "ECDSA", 'C');
  NoCharInPattern(h, "ECDH", 'C');
  NoCharInPattern(h, "DH", 'D');
  NoCharInPattern(h, "SHA-1", 'A');
  NoCharInPattern(h, "SHA1", 'A');
  NoCharInPattern(h, "ML-KEM-1024", 'K');
  NoCharInPattern(h, "ML-DSA-87", 'D');
  NoCharInPattern(h, "AES-256", 'A');
  NoCharInPattern(h, "SHA-384", 'A');
  NoCharInPattern(h, "SHA-512", 'A');
}

lemma LintHelpers()
  ensures containsStr("RSA-2048 SIGNATURE 2048", "RSA")
  ensures !containsStr("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024", "RSA")
  ensures vulnMatch("RSA-2048 SIGNATURE 2048") == Str("RSA")
  ensures vulnMatch("SHA-1 HASH SHA-1") == Str("SHA-1")
  ensures cnsa2Match("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024") == Str("ML-KEM-1024")
  ensures classification("RSA-2048 SIGNATURE 2048") == "quantum_vulnerable"
  ensures classification("ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024") == "cnsa2_ready"
  ensures classification("SOMETHING ELSE") == "unclassified"
  ensures statusesFor([true, false]) == ["STRUCTURAL_VALID", "STRUCTURAL_INVALID"]
  ensures countStatus(["a", "a", "b"], "a") == 2
  ensures issuesFor(true, false, false, false) == ["CBOM_NOT_VALID_JSON"]
  ensures verdictFor(false, 4, 2) == "INVALID_CBOM"
  ensures patternStr(NoStr) == ""
{
  LintContainsRsa();
  LintNoRsaInMlKem();
  LintVulnMatchRsa();
  LintVulnMatchSha();
  LintCnsa2Match();
  LintClassRsa();
  LintClassMlKem();
  LintClassOther();
  var h := "ML-KEM-1024 KEY-ENCAPSULATION ML-KEM-1024";
  assert !containsStr(h, "RSA");
}

method TwinCompute(r: Raw) returns (o: Out)
  ensures o.issues == issuesFor(invalidOf(r), notObjectOf(r), badFormatOf(r), badVersionOf(r), |componentsOf(r)| == 0)
  ensures o.statuses == statusesFor(validFrom(componentsOf(r)))
  ensures (SameLength(componentsOf(r)); o.classifications == classesFor(hayFrom(componentsOf(r)), validFrom(componentsOf(r))))
  ensures o.total_components == |componentsOf(r)|
  ensures o.total_algorithm_assets == |validFrom(componentsOf(r))|
  ensures o.structurally_invalid_count == countStatus(o.statuses, "STRUCTURAL_INVALID")
  ensures o.vulnerable_count == countStatus(o.classifications, "quantum_vulnerable")
  ensures o.cnsa2_ready_count == countStatus(o.classifications, "cnsa2_ready")
  ensures o.unclassified_count == countStatus(o.classifications, "unclassified")
  ensures o.structurally_valid == (o.issues == [] && o.structurally_invalid_count == 0)
  ensures o.verdict == verdictFor(o.structurally_valid, o.total_algorithm_assets, o.vulnerable_count)
  ensures o.data_version == DATA_VERSION
  ensures o.verdict == "INVALID_CBOM" ==> !o.structurally_valid
  ensures o.findings == first50(findingsFrom(componentsOf(r), 0))
  ensures o.compliance_flags == ComplianceFlags(invalidOf(r), o.structurally_valid, o.vulnerable_count, o.total_algorithm_assets, o.cnsa2_ready_count)
  ensures o.out_of_domain == outOfDomainOf(r)
  ensures |o.findings| <= 50
{
  var cs := componentsOf(r);
  SameLength(cs);
  var valid := validFrom(cs);
  var hay := hayFrom(cs);
  var issues := issuesFor(invalidOf(r), notObjectOf(r), badFormatOf(r), badVersionOf(r), |cs| == 0);
  var sts := statusesFor(valid);
  var cls := classesFor(hay, valid);
  var inv := countStatus(sts, "STRUCTURAL_INVALID");
  var vul := countStatus(cls, "quantum_vulnerable");
  var cns := countStatus(cls, "cnsa2_ready");
  var unc := countStatus(cls, "unclassified");
  var sv := issues == [] && inv == 0;
  o := Out(verdictFor(sv, |valid|, vul), DATA_VERSION, sv, issues, |cs|, |valid|, vul, cns, unc, inv,
           sts, cls, first50(findingsFrom(cs, 0)),
           ComplianceFlags(invalidOf(r), sv, vul, |valid|, cns), outOfDomainOf(r));
}

method TwinComputeFull(r: Raw) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: Raw)
{
  var o := TwinCompute(r);
  assert o.issues == issuesFor(invalidOf(r), notObjectOf(r), badFormatOf(r), badVersionOf(r), |componentsOf(r)| == 0);
  assert o.statuses == statusesFor(validFrom(componentsOf(r)));
  assert (SameLength(componentsOf(r)); o.classifications == classesFor(hayFrom(componentsOf(r)), validFrom(componentsOf(r))));
  assert o.total_components == |componentsOf(r)|;
  assert o.total_algorithm_assets == |validFrom(componentsOf(r))|;
  assert o.structurally_invalid_count == countStatus(o.statuses, "STRUCTURAL_INVALID");
  assert o.vulnerable_count == countStatus(o.classifications, "quantum_vulnerable");
  assert o.cnsa2_ready_count == countStatus(o.classifications, "cnsa2_ready");
  assert o.unclassified_count == countStatus(o.classifications, "unclassified");
  assert o.structurally_valid == (o.issues == [] && o.structurally_invalid_count == 0);
  assert o.verdict == verdictFor(o.structurally_valid, o.total_algorithm_assets, o.vulnerable_count);
  assert o.data_version == DATA_VERSION;
  assert o.verdict == "INVALID_CBOM" ==> !o.structurally_valid;
  assert o.findings == first50(findingsFrom(componentsOf(r), 0));
  assert o.compliance_flags == ComplianceFlags(invalidOf(r), o.structurally_valid, o.vulnerable_count, o.total_algorithm_assets, o.cnsa2_ready_count);
  assert o.out_of_domain == outOfDomainOf(r);
  assert |o.findings| <= 50;
  LintHelpers();
}

// Compliance flags, both return paths.
function ComplianceFlags(invalidJson: bool, structurallyValid: bool, vulnerable: int, total: int, cnsa2: int): seq<seq<char>>
  ensures invalidJson ==> ComplianceFlags(invalidJson, structurallyValid, vulnerable, total, cnsa2) == ["CBOM_STRUCTURAL_ISSUES_FOUND", "STRUCTURAL_LINT_ONLY_NOT_A_SCANNER"]
  ensures !invalidJson ==> |ComplianceFlags(invalidJson, structurallyValid, vulnerable, total, cnsa2)| >= 1 && ComplianceFlags(invalidJson, structurallyValid, vulnerable, total, cnsa2)[0] == "STRUCTURAL_LINT_ONLY_NOT_A_SCANNER"
  ensures !invalidJson ==> ComplianceFlags(invalidJson, structurallyValid, vulnerable, total, cnsa2) == ["STRUCTURAL_LINT_ONLY_NOT_A_SCANNER"] + (if !structurallyValid then ["CBOM_STRUCTURAL_ISSUES_FOUND"] else []) + (if vulnerable > 0 then ["QUANTUM_VULNERABLE_PRIMITIVES_ASSERTED"] else []) + (if total > 0 && cnsa2 == total then ["ALL_ASSERTED_CNSA2_READY"] else [])
{
  if invalidJson then ["CBOM_STRUCTURAL_ISSUES_FOUND", "STRUCTURAL_LINT_ONLY_NOT_A_SCANNER"]
  else
    ["STRUCTURAL_LINT_ONLY_NOT_A_SCANNER"]
    + (if !structurallyValid then ["CBOM_STRUCTURAL_ISSUES_FOUND"] else [])
    + (if vulnerable > 0 then ["QUANTUM_VULNERABLE_PRIMITIVES_ASSERTED"] else [])
    + (if total > 0 && cnsa2 == total then ["ALL_ASSERTED_CNSA2_READY"] else [])
}

lemma ComplianceFlagsWitness()
  ensures ComplianceFlags(false, false, 1, 2, 0) == ["STRUCTURAL_LINT_ONLY_NOT_A_SCANNER", "CBOM_STRUCTURAL_ISSUES_FOUND", "QUANTUM_VULNERABLE_PRIMITIVES_ASSERTED"]
  ensures ComplianceFlags(false, true, 0, 2, 2) == ["STRUCTURAL_LINT_ONLY_NOT_A_SCANNER", "ALL_ASSERTED_CNSA2_READY"]
  ensures ComplianceFlags(false, true, 0, 0, 0) == ["STRUCTURAL_LINT_ONLY_NOT_A_SCANNER"]
{
}
