// Model of the licence compatibility check: table lookup of the two licence
// identifiers, the derivative, share-alike, reciprocal, non-commercial and
// personal-tier rules, the checks list and the sources.

datatype Check = Check(check: seq<char>, pass: bool, detail: seq<char>)
datatype OptStr = NoStr | Str(s: seq<char>)


function textOf(v: OptStr): seq<char> { if v.Str? then v.s else "" }
predicate isSpace(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}
function trimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[0]) then trimStart(s[1..]) else s
}
function trimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[|s| - 1]) then trimEnd(s[..|s| - 1]) else s
}
function idOf(v: OptStr): seq<char> { trimEnd(trimStart(textOf(v))) }
datatype Out = Out(
  empty: bool,
  parentKnown: bool,
  childKnown: bool,
  compatible: bool,
  requiredChild: seq<char>,
  spdxApplicable: bool,
  spdxValue: bool,
  reasonCodes: seq<seq<char>>,
  checks: seq<Check>,
  parentText: seq<char>,
  childText: seq<char>,
  parentSource: seq<char>,
  childSource: seq<char>,
  disclaimer: seq<char>
)
predicate isCC(id: seq<char>) {
  id == "CC0-1.0" || id == "CC-BY-4.0" || id == "CC-BY-SA-4.0" ||
  id == "CC-BY-ND-4.0" || id == "CC-BY-NC-4.0" || id == "CC-BY-NC-SA-4.0" ||
  id == "CC-BY-NC-ND-4.0"
}
predicate isPIL(id: seq<char>) {
  id == "PIL-NC-SOCIAL" || id == "PIL-COMMERCIAL" || id == "PIL-COMMERCIAL-REMIX"
}
predicate isCBE(id: seq<char>) {
  id == "CBE-CC0" || id == "CBE-ECR" || id == "CBE-NECR" || id == "CBE-NECR-HS" ||
  id == "CBE-PR" || id == "CBE-PR-HS"
}
predicate isEmbedded(id: seq<char>) {
  id == "EMBEDDED-PRIVATE-NC" || id == "EMBEDDED-PERSONAL-NC" ||
  id == "EMBEDDED-PUBLIC-NC" || id == "EMBEDDED-REPRODUCTION-COMMERCIAL"
}
predicate known(id: seq<char>) {
  isCC(id) || isPIL(id) || isCBE(id) || isEmbedded(id)
}
predicate nd(id: seq<char>) {
  id == "CC-BY-ND-4.0" || id == "CC-BY-NC-ND-4.0" ||
  id == "CBE-PR" || id == "CBE-PR-HS" || id == "EMBEDDED-PRIVATE-NC"
}
predicate sa(id: seq<char>) {
  id == "CC-BY-SA-4.0" || id == "CC-BY-NC-SA-4.0"
}
predicate nc(id: seq<char>) {
  id == "CC-BY-NC-4.0" || id == "CC-BY-NC-SA-4.0" || id == "CC-BY-NC-ND-4.0" ||
  id == "PIL-NC-SOCIAL" || id == "CBE-PR" || id == "CBE-PR-HS" ||
  id == "EMBEDDED-PRIVATE-NC" || id == "EMBEDDED-PERSONAL-NC" || id == "EMBEDDED-PUBLIC-NC"
}
predicate reciprocal(id: seq<char>) {
  id == "CC-BY-SA-4.0" || id == "CC-BY-NC-SA-4.0" ||
  id == "PIL-NC-SOCIAL" || id == "PIL-COMMERCIAL-REMIX"
}
predicate personal(id: seq<char>) {
  id == "CBE-PR" || id == "CBE-PR-HS"
}
predicate listed(id: seq<char>) { known(id) }
function familyOf(id: seq<char>): seq<char> {
  if id == "CC0-1.0" || id == "CC-BY-4.0" || id == "CC-BY-SA-4.0" || id == "CC-BY-ND-4.0" || id == "CC-BY-NC-4.0" || id == "CC-BY-NC-SA-4.0" || id == "CC-BY-NC-ND-4.0" then "cc"
  else if id == "PIL-NC-SOCIAL" || id == "PIL-COMMERCIAL" || id == "PIL-COMMERCIAL-REMIX" then "pil"
  else if id == "CBE-CC0" || id == "CBE-ECR" || id == "CBE-NECR" || id == "CBE-NECR-HS" || id == "CBE-PR" || id == "CBE-PR-HS" then "cbe"
  else if id == "EMBEDDED-PRIVATE-NC" || id == "EMBEDDED-PERSONAL-NC" || id == "EMBEDDED-PUBLIC-NC" || id == "EMBEDDED-REPRODUCTION-COMMERCIAL" then "embedded"
  else "undefined"
}
function sourceOf(id: seq<char>): seq<char> {
  if id == "CC0-1.0" then "https://creativecommons.org/publicdomain/zero/1.0/"
  else if id == "CC-BY-4.0" then "https://creativecommons.org/licenses/by/4.0/"
  else if id == "CC-BY-SA-4.0" then "https://creativecommons.org/licenses/by-sa/4.0/"
  else if id == "CC-BY-ND-4.0" then "https://creativecommons.org/licenses/by-nd/4.0/"
  else if id == "CC-BY-NC-4.0" then "https://creativecommons.org/licenses/by-nc/4.0/"
  else if id == "CC-BY-NC-SA-4.0" then "https://creativecommons.org/licenses/by-nc-sa/4.0/"
  else if id == "CC-BY-NC-ND-4.0" then "https://creativecommons.org/licenses/by-nc-nd/4.0/"
  else if id == "PIL-NC-SOCIAL" || id == "PIL-COMMERCIAL" || id == "PIL-COMMERCIAL-REMIX" then "https://docs.story.foundation/concepts/programmable-ip-license"
  else if id == "CBE-CC0" || id == "CBE-ECR" || id == "CBE-NECR" || id == "CBE-NECR-HS" || id == "CBE-PR" || id == "CBE-PR-HS" then "https://github.com/a16z/a16z-contracts"
  else if id == "EMBEDDED-PRIVATE-NC" || id == "EMBEDDED-PERSONAL-NC" || id == "EMBEDDED-PUBLIC-NC" || id == "EMBEDDED-REPRODUCTION-COMMERCIAL" then "https://solsea.io/license"
  else ""
}
function spdxSatisfies(a: seq<char>, b: seq<char>): bool {
  if !listed(a) || !listed(b) then false
  else if !isCC(a) || !isCC(b) then false
  else if nc(a) && !nc(b) then false
  else if sa(a) && a != b then false
  else if nd(a) then false
  else true
}
predicate commercial(id: seq<char>) {
  known(id) && !nc(id)
}
predicate derivs(id: seq<char>) {
  known(id) && !nd(id) && id != "PIL-COMMERCIAL"
}
function compatibleOf(a: seq<char>, b: seq<char>): bool {
  if !listed(a) || !listed(b) then false
  else if nd(a) then false
  else if sa(a) && a != b then false
  else if !sa(a) && isPIL(a) && reciprocal(a) && a != b then false
  else if nc(a) && commercial(b) then false
  else if personal(a) && derivs(b) then false
  else true
}
function requiredOf(a: seq<char>, b: seq<char>): seq<char> {
  if !listed(a) || !listed(b) then ""
  else if sa(a) && a != b then a
  else if !sa(a) && isPIL(a) && reciprocal(a) && a != b then a
  else ""
}
predicate bothListed(a: seq<char>, b: seq<char>) { listed(a) && listed(b) }
predicate pilRule(a: seq<char>, b: seq<char>) { !sa(a) && isPIL(a) && reciprocal(a) && a != b }
function reasonsOf(a: seq<char>, b: seq<char>): seq<seq<char>>
{
  if !bothListed(a, b) then []
  else ((if nd(a) then ["ND_BLOCKS_DERIVATIVE"] else [])
     + (if sa(a) && a != b then ["SA_REQUIRES_SAME_LICENSE"] else [])
     + (if pilRule(a, b) then ["PIL_RECIPROCAL_MISMATCH"] else [])
     + (if nc(a) && commercial(b) then ["NC_BLOCKS_COMMERCIAL"] else [])
     + (if personal(a) && derivs(b) then ["CBE_PERSONAL_NO_DERIVATIVE"] else []))
}
function knownCheck(name: seq<char>, side: seq<char>, id: seq<char>): Check
{
  Check(name, listed(id), if listed(id) then side + ": " + id + " (" + familyOf(id) + ")" else "unknown " + side + " license: " + id)
}
function pairChecks(a: seq<char>, b: seq<char>): seq<Check>
{
  [if nd(a) then Check("nd_allows_derivative", false, "ND_BLOCKS_DERIVATIVE: parent " + a + " has NoDerivatives; no derivative works allowed")
   else Check("nd_allows_derivative", true, "parent allows derivatives"),
   if sa(a) then (if a != b then Check("sa_same_license", false, "SA_REQUIRES_SAME_LICENSE: parent is ShareAlike; child must use " + a + ", got " + b)
                  else Check("sa_same_license", true, "ShareAlike satisfied: child uses same license " + b))
   else if isPIL(a) && reciprocal(a) then (if a != b then Check("pil_reciprocal", false, "PIL_RECIPROCAL_MISMATCH: PIL reciprocal requires same flavor; expected " + a + ", got " + b)
                  else Check("pil_reciprocal", true, "PIL reciprocal satisfied"))
   else Check("sa_same_license", true, "No ShareAlike/reciprocal constraint on parent"),
   if nc(a) && commercial(b) then Check("nc_commercial_allowed", false, "NC_BLOCKS_COMMERCIAL: parent " + a + " is NonCommercial; child " + b + " allows commercial use")
   else Check("nc_commercial_allowed", true, "No NC/commercial conflict"),
   if personal(a) && derivs(b) then Check("cbe_personal_derivative", false, "CBE_PERSONAL_NO_DERIVATIVE: CBE PERSONAL tier does not permit derivatives; child " + b + " allows them")
   else Check("cbe_personal_derivative", true, "No CBE PERSONAL derivative block")]
}
function checksOf(a: seq<char>, b: seq<char>): seq<Check>
{
  if a == "" && b == "" then [Check("input_present", false, "parent_license and child_license are required")]
  else [knownCheck("parent_license_known", "parent", a), knownCheck("child_license_known", "child", b)] + (if bothListed(a, b) then pairChecks(a, b) else [])
}

method TwinCompute(p: OptStr, c: OptStr) returns (o: Out)
  ensures o.parentKnown == listed(idOf(p))
  ensures o.childKnown == listed(idOf(c))
  ensures o.empty == (idOf(p) == "" && idOf(c) == "")
  ensures o.compatible == compatibleOf(idOf(p), idOf(c))
  ensures o.requiredChild == requiredOf(idOf(p), idOf(c))
  ensures o.spdxApplicable == (o.parentKnown && o.childKnown && isCC(idOf(p)) && isCC(idOf(c)))
  ensures o.spdxValue == (if o.spdxApplicable then spdxSatisfies(idOf(p), idOf(c)) else false)
  ensures o.reasonCodes == reasonsOf(idOf(p), idOf(c))
  ensures o.checks == checksOf(idOf(p), idOf(c))
  ensures o.parentText == idOf(p) && o.childText == idOf(c)
  ensures o.parentSource == sourceOf(idOf(p)) && o.childSource == sourceOf(idOf(c))
  ensures o.disclaimer == "Not legal advice. Selection only. The published license terms govern. Consult a licensed attorney for your jurisdiction."
{
  var a := idOf(p);
  var b := idOf(c);
  var pk := listed(a);
  var ck := listed(b);
  var both := pk && ck;
  var spa := both && isCC(a) && isCC(b);
  o := Out(a == "" && b == "", pk, ck, compatibleOf(a, b), requiredOf(a, b), spa, if spa then spdxSatisfies(a, b) else false,
           reasonsOf(a, b), checksOf(a, b), a, b, sourceOf(a), sourceOf(b), "Not legal advice. Selection only. The published license terms govern. Consult a licensed attorney for your jurisdiction.");
}

method TwinComputeFull(p: OptStr, c: OptStr) returns (o: Out)
{
  o := TwinCompute(p, c);
}

method AssertSpec(p: OptStr, c: OptStr)
{
  var o := TwinCompute(p, c);
  assert o.parentKnown == listed(idOf(p));
  assert o.childKnown == listed(idOf(c));
  assert o.empty == (idOf(p) == "" && idOf(c) == "");
  assert o.compatible == compatibleOf(idOf(p), idOf(c));
  assert o.requiredChild == requiredOf(idOf(p), idOf(c));
  assert o.spdxApplicable == (o.parentKnown && o.childKnown && isCC(idOf(p)) && isCC(idOf(c)));
  assert o.spdxValue == (if o.spdxApplicable then spdxSatisfies(idOf(p), idOf(c)) else false);
  assert o.reasonCodes == reasonsOf(idOf(p), idOf(c));
  assert o.checks == checksOf(idOf(p), idOf(c));
  assert o.parentText == idOf(p) && o.childText == idOf(c);
  assert o.parentSource == sourceOf(idOf(p)) && o.childSource == sourceOf(idOf(c));
  assert o.disclaimer == "Not legal advice. Selection only. The published license terms govern. Consult a licensed attorney for your jurisdiction.";
}

lemma NDImpliesIncompatible(a: seq<char>, b: seq<char>)
  requires known(a) && known(b) && nd(a)
  ensures !compatibleOf(a, b)
{
}
lemma SAConflictImpliesRequired(a: seq<char>, b: seq<char>)
  requires known(a) && known(b) && sa(a) && a != b
  ensures requiredOf(a, b) == a
{
}
lemma SpdxImpliesNoConflict(a: seq<char>, b: seq<char>)
  requires known(a) && known(b) && isCC(a) && isCC(b)
  ensures spdxSatisfies(a, b) ==> (!nd(a) && !(sa(a) && a != b) && !(nc(a) && !nc(b)))
{
  if (nc(a) && !nc(b)) {
  } else if (sa(a) && a != b) {
  } else if (nd(a)) {
  }
}
lemma SpdxImpliesCompatible(a: seq<char>, b: seq<char>)
  requires known(a) && known(b) && isCC(a) && isCC(b) && spdxSatisfies(a, b)
  ensures compatibleOf(a, b)
{
  SpdxImpliesNoConflict(a, b);
  if (isPIL(a)) {
  }
  if (personal(a)) {
  }
}

