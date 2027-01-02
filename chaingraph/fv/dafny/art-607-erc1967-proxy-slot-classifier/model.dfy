datatype Given = Missing | Text(text:string) | Other(repr:string)
datatype OptionText = None | Some(text:string)
datatype Slots = Slots(implementation:string,admin:string,beacon:string,rollback:string)
datatype Finding = Finding(check:string,verdict:string,detail:string)
datatype Output = Output(determination:string, findings:seq<Finding>, slot:OptionText, word:OptionText, role:OptionText,
  summary:string, embedded:OptionText, checksum:OptionText, known:Slots, notProven:seq<(string,string)>, scope:string,
  hashOrder:seq<string>)

const Impl := "eip1967.proxy.implementation"
const Admin := "eip1967.proxy.admin"
const Beacon := "eip1967.proxy.beacon"
const Rollback := "eip1967.proxy.rollback"
const FixedCalls:seq<string> := [Impl, Admin, Beacon, Rollback]
const Hex: string := "0123456789abcdef"
const Z24:string := "000000000000000000000000"
const Z64:string := "0000000000000000000000000000000000000000000000000000000000000000"
const Z62:string := "00000000000000000000000000000000000000000000000000000000000000"
const Bad := "INCONSISTENT"
const Yes := "CONSISTENT"
const Und := "INDETERMINATE"
const WrongSlot := "declared_slot does not match any of the four canonical EIP-1967 slots (implementation, admin, beacon, rollback)."
const EmptyWord := "storage_value is the zero word -- this slot is unset (a legitimate un-initialized or unused state); there is no address to extract."
const AddressWord := "storage_value is a zero-padded 20-byte address, as EIP-1967 mandates for this slot family."
const BadWord := "storage_value has non-zero bytes in the leading 12-byte padding region -- it does not look like a zero-padded 20-byte address. Either this is not an address-holding EIP-1967 slot, or the pasted value is not what was intended."
const InvalidSummary := "Input validation failed -- see finding detail."
const OtherSummary := "Non-standard slot: declared_slot is not one of the four canonical EIP-1967 slots."

const Scope := "Recomputes the four canonical EIP-1967 storage slots (bytes32(uint256(keccak256(label)) - 1)) fresh on every call, then classifies a caller-supplied (declared_slot, storage_value) pair: which role declared_slot matches, if any, and whether storage_value looks like the zero-padded 20-byte address EIP-1967 expects. Zero network calls -- this tool never reads live chain state. Address/slot-level fact only: it renders no upgrade-safety, admin-trustworthiness, or implementation-safety judgment."
const NotProven:seq<(string,string)> := [("Current on-chain storage","declared_slot and storage_value are both caller-supplied, read by the caller from their own eth_getStorageAt call or a block explorer. This tool never fetches them and cannot confirm they are current."), ("Upgrade safety","A recognized slot with an address-shaped value says nothing about whether that implementation, admin, or beacon address is safe, audited, or behaves correctly."), ("Proxy pattern correctness","A non-standard (unrecognized) declared_slot does not prove the contract is not a proxy -- only that this particular slot is not one of the four canonical EIP-1967 slots. Some proxies use EIP-1967 for one role and a custom slot for another.")]

predicate WS(c:char) {
  var n := c as int;
  9 <= n <= 13 || n in {32,160,5760,8232,8233,8239,8287,12288,65279} || 8192<=n<=8202
}
function L(s:string):string { if |s|>0 && WS(s[0]) then L(s[1..]) else s }
function R(s:string):string { if |s|>0 && WS(s[|s|-1]) then R(s[..|s|-1]) else s }
function Lower(c:char):char { if 'A'<=c<='Z' then ((c as int)+32) as char else c }
function Upper(c:char):char { if 'a'<=c<='z' then ((c as int)-32) as char else c }
function Strip(s:string):string {
  var t := L(R(s));
  var lower := seq(|t|, i requires 0<=i<|t| => Lower(t[i]));
  if |lower|>=2 && lower[..2]=="0x" then lower[2..] else lower
}
function Normalize(n:Given):OptionText {
  if !n.Text? then None else
  var h := Strip(n.text);
  if |h|==64 && (forall i | 0<=i<64 :: h[i] in Hex) then Some(h) else None
}
function Detail(n:Given, v:OptionText, name:string):string {
  if n.Missing? || (n.Text? && L(R(n.text))=="") || (n.Other? && L(R(n.repr))=="") then name+" is required"
  else if v.None? then name+" must be a 32-byte hex value (64 hex digits, optional 0x prefix)" else ""
}
function Join(a:string,b:string):string { if a=="" then b else if b=="" then a else a+"; "+b }
function Pad(n:nat, width:nat):string
  ensures |Pad(n,width)|==width
  decreases width
{ if width==0 then "" else Pad(n/16,width-1)+[Hex[n%16]] }
function SlotFromDigest(d:bv256):string {
  if d==0 then "0x"+Z62+"-1" else "0x"+Pad((d as int)-1,64)
}
function CaseAt(x:char,h:char):char { if ('8'<=h && h<='9') || ('a'<=h && h<='f') then Upper(x) else x }
function AsChecksum(a:string,d:bv256):string requires |a|==40 {
  var h := Pad(d as int,64);
  "0x" + seq(40,i requires 0<=i<40 => CaseAt(a[i],h[i]))
}
function Match(s:OptionText,k:Slots):OptionText {
  if s.None? then None else
    var h:="0x"+s.text;
    if h==k.implementation then Some("implementation") else if h==k.admin then Some("admin") else
    if h==k.beacon then Some("beacon") else if h==k.rollback then Some("rollback") else None
}
function BareAddr(v:OptionText):OptionText {
  if v.Some? && |v.text|==64 && v.text[..24]==Z24 && v.text!=Z64 then Some(v.text[24..]) else None
}
function PresentHex(v:OptionText):OptionText { if v.Some? then Some("0x"+v.text) else None }

method TwinCompute(p:Given,v:Given,H:string->bv256) returns(o:Output)
  ensures o.known.implementation==SlotFromDigest(H(Impl)) && o.known.admin==SlotFromDigest(H(Admin)) && o.known.beacon==SlotFromDigest(H(Beacon)) && o.known.rollback==SlotFromDigest(H(Rollback))
  ensures o.slot==PresentHex(Normalize(p)) && o.word==PresentHex(Normalize(v))
  ensures o.notProven==NotProven && o.scope==Scope
  ensures var d:=Join(Detail(p,Normalize(p),"declared_slot"),Detail(v,Normalize(v),"storage_value")); d!="" ==> o.determination==Und && o.summary==InvalidSummary && o.findings==[Finding("input_validation",Und,d)] && o.role.None? && o.embedded.None? && o.checksum.None? && o.hashOrder==FixedCalls
  ensures Normalize(p).Some? && Normalize(v).Some? ==> o.role==(if o.slot==Some(o.known.implementation) then Some("implementation") else if o.slot==Some(o.known.admin) then Some("admin") else if o.slot==Some(o.known.beacon) then Some("beacon") else if o.slot==Some(o.known.rollback) then Some("rollback") else None) && (var w:=Normalize(v).text; o.embedded==(if |w|==64 && w[..24]==Z24 && w!=Z64 then Some("0x"+w[24..]) else None))
  ensures Normalize(p).Some? && Normalize(v).Some? ==> (var a:=BareAddr(Normalize(v)); if a.Some? && |a.text|==40 then o.checksum==Some(AsChecksum(a.text,H(a.text))) && o.hashOrder==FixedCalls+[a.text] else o.checksum.None? && o.hashOrder==FixedCalls)
  ensures Normalize(p).Some? && Normalize(v).Some? ==> (var w:=Normalize(v).text; o.determination==(if o.role.None? || (w!=Z64 && BareAddr(Normalize(v)).None?) then Bad else if w==Z64 then Und else Yes))
  ensures Normalize(p).Some? && Normalize(v).Some? ==> o.findings==[Finding("slot_classification",if o.role.Some? then Yes else Bad, if o.role.Some? then "declared_slot matches the canonical EIP-1967 \""+o.role.text+"\" slot." else WrongSlot), Finding("storage_value_shape", if Normalize(v).text==Z64 then Und else if o.embedded.Some? then Yes else Bad, if Normalize(v).text==Z64 then EmptyWord else if o.embedded.Some? then AddressWord else BadWord)]
  ensures Normalize(p).Some? && Normalize(v).Some? ==> o.summary==(if o.role.None? then OtherSummary else "EIP-1967 \""+o.role.text+"\" slot"+(if o.checksum.Some? then ", holding address "+o.checksum.text+"." else if Normalize(v).text==Z64 then ", currently unset (zero word)." else ", but storage_value is not address-shaped."))
{
  var k:=Slots(SlotFromDigest(H(Impl)),SlotFromDigest(H(Admin)),SlotFromDigest(H(Beacon)),SlotFromDigest(H(Rollback)));
  var s:=Normalize(p); var w:=Normalize(v);
  var d:=Join(Detail(p,s,"declared_slot"),Detail(v,w,"storage_value"));
  if d!="" || s.None? || w.None? {
    o:=Output(Und,[Finding("input_validation",Und,d)],PresentHex(s),PresentHex(w),None,InvalidSummary,None,None,k,NotProven,Scope,FixedCalls);
    return;
  }
  var role := Match(s,k);
  var a:=BareAddr(w);
  var check:=None;
  var trace:=FixedCalls;
  if a.Some? && |a.text|==40 { check:=Some(AsChecksum(a.text,H(a.text))); trace:=trace+[a.text]; }
  var slot:=if role.Some? then Finding("slot_classification",Yes,"declared_slot matches the canonical EIP-1967 \""+role.text+"\" slot.") else Finding("slot_classification",Bad,WrongSlot);
  var shape:=if w.text==Z64 then Finding("storage_value_shape",Und,EmptyWord) else if a.Some? then Finding("storage_value_shape",Yes,AddressWord) else Finding("storage_value_shape",Bad,BadWord);
  var verdict:=if slot.verdict==Bad || shape.verdict==Bad then Bad else if shape.verdict==Und then Und else Yes;
  var summary:=if role.None? then OtherSummary else "EIP-1967 \""+role.text+"\" slot"+(if check.Some? then ", holding address "+check.text+"." else if w.text==Z64 then ", currently unset (zero word)." else ", but storage_value is not address-shaped.");
  o:=Output(verdict,[slot,shape],PresentHex(s),PresentHex(w),role,summary,PresentHex(a),check,k,NotProven,Scope,trace);
}
method TwinComputeFull(p:Given,v:Given,H:string->bv256) returns(o:Output) { o:=TwinCompute(p,v,H); }
lemma EmptyWordDoesNotYieldAddress() ensures BareAddr(Some(Z64))==None {}
lemma KnownRoleTieIsFirst(k:string) requires |k|==64 ensures Match(Some(k),Slots("0x"+k,"0x"+k,"0x"+k,"0x"+k))==Some("implementation") {}
method AssertSpec(p:Given,v:Given,H:string->bv256) {
  var o:=TwinCompute(p,v,H);
  assert o.known.implementation==SlotFromDigest(H(Impl)) && o.known.admin==SlotFromDigest(H(Admin)) && o.known.beacon==SlotFromDigest(H(Beacon)) && o.known.rollback==SlotFromDigest(H(Rollback));
  assert o.slot==PresentHex(Normalize(p)) && o.word==PresentHex(Normalize(v));
  assert o.notProven==NotProven && o.scope==Scope;
  assert var d:=Join(Detail(p,Normalize(p),"declared_slot"),Detail(v,Normalize(v),"storage_value")); d!="" ==> o.determination==Und && o.summary==InvalidSummary && o.findings==[Finding("input_validation",Und,d)] && o.role.None? && o.embedded.None? && o.checksum.None? && o.hashOrder==FixedCalls;
  assert Normalize(p).Some? && Normalize(v).Some? ==> o.role==(if o.slot==Some(o.known.implementation) then Some("implementation") else if o.slot==Some(o.known.admin) then Some("admin") else if o.slot==Some(o.known.beacon) then Some("beacon") else if o.slot==Some(o.known.rollback) then Some("rollback") else None) && (var w:=Normalize(v).text; o.embedded==(if |w|==64 && w[..24]==Z24 && w!=Z64 then Some("0x"+w[24..]) else None));
  assert Normalize(p).Some? && Normalize(v).Some? ==> (var a:=BareAddr(Normalize(v)); if a.Some? && |a.text|==40 then o.checksum==Some(AsChecksum(a.text,H(a.text))) && o.hashOrder==FixedCalls+[a.text] else o.checksum.None? && o.hashOrder==FixedCalls);
  assert Normalize(p).Some? && Normalize(v).Some? ==> (var w:=Normalize(v).text; o.determination==(if o.role.None? || (w!=Z64 && BareAddr(Normalize(v)).None?) then Bad else if w==Z64 then Und else Yes));
  assert Normalize(p).Some? && Normalize(v).Some? ==> o.findings==[Finding("slot_classification",if o.role.Some? then Yes else Bad, if o.role.Some? then "declared_slot matches the canonical EIP-1967 \""+o.role.text+"\" slot." else WrongSlot), Finding("storage_value_shape", if Normalize(v).text==Z64 then Und else if o.embedded.Some? then Yes else Bad, if Normalize(v).text==Z64 then EmptyWord else if o.embedded.Some? then AddressWord else BadWord)];
  assert Normalize(p).Some? && Normalize(v).Some? ==> o.summary==(if o.role.None? then OtherSummary else "EIP-1967 \""+o.role.text+"\" slot"+(if o.checksum.Some? then ", holding address "+o.checksum.text+"." else if Normalize(v).text==Z64 then ", currently unset (zero word)." else ", but storage_value is not address-shaped."));
}
