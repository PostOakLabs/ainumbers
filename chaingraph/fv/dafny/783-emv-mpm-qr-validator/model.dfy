// Model of compute().output_payload for 783-emv-mpm-qr-validator.
// Text is a sequence of UTF-16 code units. The CRC, the UTF-8 encoder and the
// case tables are written out below TwinCompute with the specification.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype OStr = NoS | S(s: seq<int>)
datatype Sev = Error | Advisory
datatype Viol = Viol(path: seq<int>, rule: seq<int>, src: seq<int>, sev: Sev)
datatype Verdict = VPass | VAdv | VFail
datatype Row = Row(tag: seq<int>, len: int, verdict: Verdict, value: OStr)
datatype Ref = NotRefused | Ref(because: seq<int>, detail: seq<int>)
datatype Out = Out(valid: bool, profile: OStr, mode: OStr, tags: seq<Row>, viols: seq<Viol>, errors: seq<(seq<int>, seq<int>)>, warnings: seq<(seq<int>, seq<int>)>, crcExp: OStr, crcFound: OStr, rules: int, refused: Ref)
datatype Obj = Obj(id: int, idt: seq<int>, len: int, value: seq<int>, start: int)
datatype OObj = NoO | O(o: Obj)
datatype PR = PR(objs: seq<Obj>, err: bool, viols: seq<Viol>, count: int)
datatype Env = NoEnv | Env(e: J)
datatype Gate = Go(P: seq<int>, key: seq<int>, expct: OStr, env: Env) | Stop(because: seq<int>, detail: seq<int>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---------------------------------------------------------------- the model, written as the kernel runs

method GateImpl(pp: Opt) returns (g: Gate)
  ensures g == SGate(pp)
  ensures g.Go? ==> g.key in {U("generic"), U("fjqr"), U("pix_brcode")}
{
  reveal SGate();
  var pl := SGet(pp, U("payload"));
  var pr := SGet(pp, U("profile"));
  if !(pl.Some? && pl.v.JStr?) { return Stop(U("payload_not_string"), U("payload must be the QR code string")); }
  if |pl.v.s| == 0 { return Stop(U("payload_empty"), U("payload must be non-empty")); }
  if |pl.v.s| > 2048 { return Stop(U("payload_bound_exceeded"), U("payload exceeds the bounded-input guard of 2048 characters")); }
  if pr.Some? && pr.v != JNull && !pr.v.JStr? { return Stop(U("profile_not_string"), U("profile must be a string")); }
  if pr.None? || pr.v == JNull || pr.v.s == [] { return Stop(U("profile_required"), U("profile is a required input: use one of generic, fjqr, pix_brcode")); }
  var key := pr.v.s;
  if key != U("generic") && key != U("fjqr") && key != U("pix_brcode") { return Stop(U("profile_unknown"), U("unknown profile: use one of generic, fjqr, pix_brcode")); }
  var ex := SGet(pp, U("expect"));
  if ex.Some? {
    if !ex.v.JStr? || (ex.v.s != U("static") && ex.v.s != U("dynamic")) { return Stop(U("expect_invalid"), U("expect must be \"static\" or \"dynamic\"")); }
  }
  var en := SGet(pp, U("dynamic_envelope"));
  var env := NoEnv;
  if en.Some? && en.v != JNull {
    if !en.v.JObj? { return Stop(U("dynamic_envelope_not_object"), U("dynamic_envelope must be an object (JWS protected-header skeleton: alg, typ, kid, jku)")); }
    env := Env(en.v);
  }
  g := Go(pl.v.s, key, if ex.Some? then S(ex.v.s) else NoS, env);
}

method ParseImpl(raw: seq<int>, prefix: seq<int>) returns (r: PR)
  ensures r == SParse(raw, prefix)
{
  var objs: seq<Obj> := [];
  var vs: seq<Viol> := [];
  var n := 0;
  var seen: set<seq<int>> := {};
  var i := 0;
  while i < |raw|
    invariant 0 <= i <= |raw|
    invariant SPF(raw, 0, prefix, {}) == Join(objs, vs, n, SPF(raw, i, prefix, seen))
    decreases |raw| - i
  {
    n := n + 1;
    if i + 4 > |raw| {
      vs := vs + [VE(prefix, "TLV_TRUNCATED_HEADER", EMV + U("4.3.1.1,4.4.1.1"))];
      return PR(objs, true, vs, n);
    }
    if !(Dig(raw[i]) && Dig(raw[i + 1])) || !(Dig(raw[i + 2]) && Dig(raw[i + 3])) {
      vs := vs + [VE(prefix, "TLV_NON_NUMERIC_ID_OR_LENGTH", EMV + U("4.3.1.1,4.4.1.1"))];
      return PR(objs, true, vs, n);
    }
    var id := raw[i..i + 2];
    var len := (raw[i + 2] - 48) * 10 + (raw[i + 3] - 48);
    if i + 4 + len > |raw| {
      vs := vs + [VE(if prefix != [] then prefix else id, "TLV_LENGTH_OVERRUN", EMV + U("4.4.1.1"))];
      return PR(objs, true, vs, n);
    }
    var path := if prefix == [] then id else prefix + [46] + id;
    if id in seen { vs := vs + [VE(path, "DUPLICATE_TAG", EMV + U("4.3.1.2"))]; }
    seen := seen + {id};
    objs := objs + [Obj((raw[i] - 48) * 10 + (raw[i + 1] - 48), id, len, raw[i + 4..i + 4 + len], i)];
    i := i + 4 + len;
  }
  r := PR(objs, false, vs, n);
}

// Root-level checks: trailing data, payload format indicator, CRC.
method RootAImpl(P: seq<int>, root: PR) returns (vs: seq<Viol>)
  requires root == SParse(P, [])
  ensures vs == SRootA(P)
{
  reveal SRootA();
  var objs := root.objs;
  vs := root.viols;
  if root.err { vs := vs + [VE(U("63"), "TRAILING_DATA_AFTER_CRC", EMV + U("4.6.1.2"))]; }
  if |objs| > 0 && objs[0].id != 0 { vs := vs + [VE(U("00"), "PFI_NOT_FIRST", EMV + U("4.6.1.1"))]; }
  var pfi := SLast(objs, 0);
  if pfi.NoO? { vs := vs + [VE(U("00"), "PFI_MISSING", EMV + U("4.2.1.1"))]; }
  else if pfi.o.value != U("01") { vs := vs + [VE(U("00"), "PFI_VALUE_NOT_01", EMV + U("4.7.1.1"))]; }
  var c := SLast(objs, 63);
  var pos := |P|;
  if c.NoO? {
    vs := vs + [VE(U("63"), "CRC_MISSING", EMV + U("4.6.1.2"))];
  } else {
    assert exists q | 0 <= q < |objs| :: objs[q].id == 63 && objs[q].len == c.o.len;
    pos := SFirstWith(objs, 63, c.o.len).o.start;
    SPFBounds(P, 0, [], {});
    if objs[|objs| - 1].id != 63 { vs := vs + [VE(U("63"), "CRC_NOT_LAST", EMV + U("4.6.1.2"))]; }
    if c.o.len != 4 { vs := vs + [VE(U("63"), "CRC_LENGTH_NOT_04", EMV + U("4.7.3.2"))]; }
    if !Hex4Text(c.o.value) { vs := vs + [VE(U("63"), "CRC_VALUE_NOT_HEX", EMV + U("4.7.3.2"))]; }
  }
  var expHex := Hex4(Crc(Utf8(P[..pos] + U("6304"))));
  var altHex := Hex4(Crc(Utf8(P[..pos])));
  if c.O? && Hex4Text(c.o.value) {
    if Upper(c.o.value) == expHex { }
    else if Upper(c.o.value) == altHex { vs := vs + [VE(U("63"), "CRC_EXCLUDED_6304_LITERAL", EMV + U("4.7.3.1"))]; }
    else { vs := vs + [VE(U("63"), "CRC_MISMATCH", EMV + U("4.7.3.1"))]; }
  } else if c.O? {
    vs := vs + [VE(U("63"), "CRC_MISMATCH", EMV + U("4.7.3.1"))];
  }
}

// Length advisory, mode, merchant account.
method RootBImpl(P: seq<int>, objs: seq<Obj>, expct: OStr) returns (vs: seq<Viol>)
  ensures vs == SRootB(P, objs, expct)
{
  reveal SRootB();
  vs := [];
  if |P| > 512 { vs := vs + [VA([], "PAYLOAD_LEN_EXCEEDS_512", EMV + U("4.1"))]; }
  var pim := SLast(objs, 1);
  var mode := U("static");
  if pim.O? {
    if pim.o.value != U("11") && pim.o.value != U("12") { vs := vs + [VE(U("01"), "PIM_VALUE_INVALID", EMV + U("4.7.2.1"))]; }
    if pim.o.value == U("12") { mode := U("dynamic"); }
  }
  if expct.S? && expct.s != mode { vs := vs + [VE(U("01"), "EXPECT_MODE_MISMATCH", U("kernel-input-contract"))]; }
  var acct := false;
  var k := 0;
  while k < |objs|
    invariant 0 <= k <= |objs|
    invariant acct == exists q | 0 <= q < k :: 2 <= objs[q].id <= 51
  {
    if 2 <= objs[k].id && objs[k].id <= 51 { acct := true; }
    k := k + 1;
  }
  if !acct { vs := vs + [VE(U("26"), "MERCHANT_ACCOUNT_MISSING", EMV + U("4.7.9.1"))]; }
}

// Merchant account templates 26-51: their own parse, trailing data and GUID; returns the GUIDs and the count.
method TplImpl(ts: seq<Obj>) returns (vs: seq<Viol>, guids: seq<seq<int>>, n: int)
  ensures vs == STplV(ts) && guids == SGuids(ts) && n == STplCount(ts)
{
  reveal STplV(); reveal STplOne(); reveal SGuids(); reveal STplCount();
  vs := []; guids := []; n := 0;
  var i := 0;
  while i < |ts|
    invariant 0 <= i <= |ts|
    invariant vs == STplV(ts[..i]) && guids == SGuids(ts[..i]) && n == STplCount(ts[..i])
  {
    var t := ts[i];
    n := n + 1;
    var sp := ParseImpl(t.value, t.idt);
    n := n + sp.count;
    vs := vs + sp.viols;
    if sp.err { vs := vs + [VE(t.idt, "TEMPLATE_TRAILING_DATA", EMV + U("4.3.1.2"))]; }
    var g := SLast(sp.objs, 0);
    if g.NoO? { vs := vs + [VE(t.idt + U(".00"), "ACCOUNT_TEMPLATE_NO_GUID", EMV + U("4.7.11.2"))]; }
    else {
      if !GuidOk(g.o.value) { vs := vs + [VE(t.idt + U(".00"), "GUID_SHAPE_INVALID", EMV + U("4.7.11.2"))]; }
      guids := guids + [g.o.value];
    }
    assert ts[..i + 1][..i] == ts[..i];
    i := i + 1;
  }
  assert ts[..|ts|] == ts;
}

// Profile GUID check.
method GuidProfImpl(key: seq<int>, objs: seq<Obj>, guids: seq<seq<int>>) returns (vs: seq<Viol>)
  ensures vs == SGuidProfV(key, objs, guids)
{
  reveal SGuidProfV();
  vs := [];
  if key == U("pix_brcode") {
    var hit := false;
    var k := 0;
    while k < |guids|
      invariant 0 <= k <= |guids|
      invariant hit == exists q | 0 <= q < k :: Lower(guids[q]) == U("br.gov.bcb.pix")
    {
      if Lower(guids[k]) == U("br.gov.bcb.pix") { hit := true; }
      k := k + 1;
    }
    if !hit && SHasAcct(objs) { vs := vs + [VE(U("26"), "PROFILE_GUID_NOT_RECOGNISED", U("BCB-BRCode-2.0.0/T1;EMV-MPM-v1.1/4.7.11.2"))]; }
  } else if key == U("fjqr") && |guids| > 0 {
    vs := vs + [VA(U("26.00"), "PROFILE_GUID_UNVERIFIABLE", U("RBF-FJQR-2026-05/1.2"))];
  }
}

// MCC, currency, amount.
method FmtImpl(key: seq<int>, objs: seq<Obj>) returns (vs: seq<Viol>)
  requires key in {U("generic"), U("fjqr"), U("pix_brcode")}
  ensures vs == SFmtV(key, objs)
{
  reveal SFmtV();
  vs := [];
  var mcc := SLast(objs, 52);
  if mcc.NoO? { vs := vs + [VE(U("52"), "MCC_MISSING", EMV + U("4.2.1.1"))]; }
  else if !(|mcc.o.value| == 4 && AllDig(mcc.o.value)) { vs := vs + [VE(U("52"), "MCC_FORMAT", EMV + U("4.7.12.1"))]; }
  var ccy := SLast(objs, 53);
  if ccy.NoO? { vs := vs + [VE(U("53"), "CCY_MISSING", EMV + U("4.2.1.1"))]; }
  else if !(|ccy.o.value| == 3 && AllDig(ccy.o.value)) { vs := vs + [VE(U("53"), "CCY_FORMAT", EMV + U("4.7.5.1"))]; }
  else if key != U("generic") && ccy.o.value != (if key == U("fjqr") then U("242") else U("986")) { vs := vs + [VE(U("53"), "CCY_PROFILE_MISMATCH", EMV + U("4.7.5.1"))]; }
  var amount := SLast(objs, 54);
  if amount.O? && !AmountOk(amount.o.value) { vs := vs + [VE(U("54"), "AMOUNT_FORMAT", EMV + U("4.7.4.1"))]; }
}

// Tip indicator and convenience fees.
method TipImpl(objs: seq<Obj>) returns (vs: seq<Viol>)
  ensures vs == STipV(objs)
{
  reveal STipV();
  assert U("02")[1] != U("03")[1] && U("01")[1] != U("03")[1] && U("01")[1] != U("02")[1];
  vs := [];
  var tip := SLast(objs, 55);
  var ff := SLast(objs, 56);
  var fp := SLast(objs, 57);
  if tip.O? {
    var tv := tip.o.value;
    if tv != U("01") && tv != U("02") && tv != U("03") {
      vs := vs + [VE(U("55"), "TIP_INDICATOR_INVALID", EMV + U("4.7.6.1"))];
    } else {
      if tv == U("02") {
        if ff.NoO? { vs := vs + [VE(U("56"), "CONVENIENCE_FEE_FIXED_MISSING", EMV + U("4.7.7.1"))]; }
        else if !AmountOk(ff.o.value) { vs := vs + [VE(U("56"), "CONVENIENCE_FEE_FIXED_FORMAT", EMV + U("4.7.7.2"))]; }
        if fp.O? { vs := vs + [VE(U("57"), "CONVENIENCE_FEE_PCT_PRESENT", EMV + U("4.7.8.1"))]; }
      } else if ff.O? {
        vs := vs + [VE(U("56"), "CONVENIENCE_FEE_FIXED_PRESENT", EMV + U("4.7.7.1"))];
      }
      if tv == U("03") {
        if fp.NoO? { vs := vs + [VE(U("57"), "CONVENIENCE_FEE_PCT_MISSING", EMV + U("4.7.8.1"))]; }
        else if !DecShape(fp.o.value) || !PctInRange(fp.o.value) { vs := vs + [VE(U("57"), "CONVENIENCE_FEE_PCT_RANGE", EMV + U("4.7.8.1"))]; }
      } else if fp.O? {
        vs := vs + [VE(U("57"), "CONVENIENCE_FEE_PCT_PRESENT", EMV + U("4.7.8.1"))];
      }
    }
  } else {
    if ff.O? { vs := vs + [VE(U("56"), "CONVENIENCE_FEE_FIXED_PRESENT", EMV + U("4.7.7.1"))]; }
    if fp.O? { vs := vs + [VE(U("57"), "CONVENIENCE_FEE_PCT_PRESENT", EMV + U("4.7.8.1"))]; }
  }
}

// Country, merchant name, city and postal code.
method PlaceImpl(key: seq<int>, objs: seq<Obj>) returns (vs: seq<Viol>)
  ensures vs == SPlaceV(key, objs)
{
  reveal SPlaceV();
  vs := [];
  var country := SLast(objs, 58);
  if country.NoO? { vs := vs + [VE(U("58"), "COUNTRY_MISSING", EMV + U("4.2.1.1"))]; }
  else if !(|country.o.value| == 2 && AllAlpha(country.o.value)) { vs := vs + [VE(U("58"), "COUNTRY_FORMAT", EMV + U("4.7.13.1"))]; }
  else if key == U("pix_brcode") && Upper(country.o.value) != U("BR") { vs := vs + [VE(U("58"), "COUNTRY_PROFILE_MISMATCH", U("BCB-BRCode-2.0.0/T1"))]; }
  var name := SLast(objs, 59);
  if name.NoO? { vs := vs + [VE(U("59"), "MERCHANT_NAME_MISSING", EMV + U("4.2.1.1"))]; }
  else if name.o.len < 1 || name.o.len > 25 { vs := vs + [VE(U("59"), "MERCHANT_NAME_LENGTH", EMV + U("4.7;T3.6"))]; }
  var city := SLast(objs, 60);
  if city.NoO? { vs := vs + [VE(U("60"), "MERCHANT_CITY_MISSING", EMV + U("4.2.1.1"))]; }
  else if city.o.len < 1 || city.o.len > 15 { vs := vs + [VE(U("60"), "MERCHANT_CITY_LENGTH", EMV + U("4.7;T3.6"))]; }
  var postal := SLast(objs, 61);
  if postal.O? && postal.o.len > 10 { vs := vs + [VE(U("61"), "POSTAL_LENGTH", EMV + U("T3.6"))]; }
}

// Additional data (62) and its subfields.
method AddlImpl(objs: seq<Obj>) returns (vs: seq<Viol>, n: int)
  ensures vs == SAddlV(objs) && n == SAddlCount(objs)
{
  reveal SAddlV(); reveal SAddlSubV(); reveal SAddlCount();
  vs := []; n := 0;
  var a := SLast(objs, 62);
  if a.O? {
    n := n + 1;
    if a.o.len > 99 { vs := vs + [VE(U("62"), "ADDL_TEMPLATE_LENGTH", EMV + U("T3.6"))]; }
    var sp := ParseImpl(a.o.value, U("62"));
    n := n + sp.count;
    vs := vs + sp.viols;
    if sp.err { vs := vs + [VE(U("62"), "TEMPLATE_TRAILING_DATA", EMV + U("4.3.1.2"))]; }
    var ss := sp.objs;
    SPFBounds(a.o.value, 0, U("62"), {});
    var sv: seq<Viol> := [];
    var i := 0;
    while i < |ss|
      invariant 0 <= i <= |ss|
      invariant sv == SAddlSubV(ss[..i])
    {
      var s := ss[i];
      if 1 <= s.id && s.id <= 11 && s.len > (if s.id <= 8 then 25 else if s.id == 10 then 20 else 3) { sv := sv + [VE(U("62.") + s.idt, "ADDL_SUB_LENGTH", EMV + U("T3.7"))]; }
      if s.id == 9 && !AmeOk(s.value) { sv := sv + [VA(U("62.09"), "ADDL_CONSUMER_REQUEST_SHAPE", EMV + U("4.8;T3.7"))]; }
      assert ss[..i + 1][..i] == ss[..i];
      i := i + 1;
    }
    assert ss[..|ss|] == ss;
    vs := vs + sv;
  }
}

// Language template (64) and the unreserved templates 80-99.
method LangImpl(objs: seq<Obj>) returns (vs: seq<Viol>, n: int)
  ensures vs == SLangV(objs) + SUnresV(objs) && n == SLangCount(objs) + SUnresCount(objs)
{
  reveal SLangV(); reveal SUnresV(); reveal SLangCount(); reveal SUnresCount();
  vs := []; n := 0;
  var l := SLast(objs, 64);
  if l.O? {
    n := n + 1;
    var sp := ParseImpl(l.o.value, U("64"));
    n := n + sp.count;
    vs := vs + sp.viols;
    var lp := SLast(sp.objs, 0);
    if lp.NoO? { vs := vs + [VE(U("64.00"), "LANGUAGE_PREFERENCE_MISSING", EMV + U("4.2.1.3;T3.8"))]; }
    else if lp.o.len != 2 { vs := vs + [VE(U("64.00"), "LANGUAGE_PREFERENCE_LENGTH", EMV + U("T3.8"))]; }
    var an := SLast(sp.objs, 1);
    if an.NoO? { vs := vs + [VE(U("64.01"), "ALT_MERCHANT_NAME_MISSING", EMV + U("4.2.1.3;T3.8"))]; }
    else if an.o.len > 25 { vs := vs + [VE(U("64.01"), "ALT_MERCHANT_NAME_LENGTH", EMV + U("T3.8"))]; }
    var ac := SLast(sp.objs, 2);
    if ac.O? && ac.o.len > 15 { vs := vs + [VE(U("64.02"), "ALT_MERCHANT_CITY_LENGTH", EMV + U("T3.8"))]; }
  }
  var uv: seq<Viol> := [];
  var un := 0;
  var i := 0;
  while i < |objs|
    invariant 0 <= i <= |objs|
    invariant uv == SUnresV(objs[..i]) && un == SUnresCount(objs[..i])
  {
    var o := objs[i];
    if 80 <= o.id && o.id <= 99 {
      un := un + 1;
      var sp := ParseImpl(o.value, o.idt);
      un := un + sp.count;
      uv := uv + sp.viols;
      if SFirst(sp.objs, 0).NoO? { uv := uv + [VE(o.idt + U(".00"), "UNRESERVED_TEMPLATE_NO_GUID", EMV + U("4.11"))]; }
    }
    assert objs[..i + 1][..i] == objs[..i];
    i := i + 1;
  }
  assert objs[..|objs|] == objs;
  vs := vs + uv;
  n := n + un;
}

// Profile rules for fjqr.
method FjImpl(key: seq<int>, objs: seq<Obj>) returns (vs: seq<Viol>)
  ensures vs == SFjV(key, objs)
{
  reveal SFjV();
  vs := [];
  var dyn := SDyn(objs);
  var amount := SLast(objs, 54);
  var addl := SLast(objs, 62);
  var txid := addl.O? && SLast(SParse(addl.o.value, U("62")).objs, 5).O?;
  if key == U("fjqr") {
    if dyn {
      vs := vs + [VA(U("01"), "FJQR_DYNAMIC_BEYOND_LAUNCH_SCOPE", U("RBF-FJQR-2026-05/1.2fn2,fn5"))];
      if amount.NoO? { vs := vs + [VE(U("54"), "FJQR_DYNAMIC_AMOUNT_MISSING", U("RBF-FJQR-2026-05/2.2"))]; }
      if !txid { vs := vs + [VE(U("62.05"), "FJQR_DYNAMIC_TXREF_MISSING", U("RBF-FJQR-2026-05/2.2"))]; }
    } else if amount.O? {
      vs := vs + [VA(U("54"), "FJQR_STATIC_AMOUNT_UNEXPECTED", U("RBF-FJQR-2026-05/2.2"))];
    }
  }
}

// Profile rules for pix_brcode, the envelope skeleton, and the envelope on other profiles.
method PixImpl(key: seq<int>, objs: seq<Obj>, env: Env) returns (vs: seq<Viol>, n: int)
  ensures vs == SPixV(key, objs, env) && n == SPixCount(key, STpl(objs))
{
  reveal SPixV(); reveal SPixCount(); reveal SParseSum();
  vs := []; n := 0;
  var dyn := SDyn(objs);
  var addl := SLast(objs, 62);
  var txid := addl.O? && SLast(SParse(addl.o.value, U("62")).objs, 5).O?;
  if key == U("pix_brcode") {
    if addl.NoO? { vs := vs + [VE(U("62"), "PIX_ADDL_DATA_MISSING", U("BCB-BRCode-2.0.0/T1"))]; }
    else if !txid { vs := vs + [VE(U("62.05"), "PIX_TXID_MISSING", U("BCB-BRCode-2.0.0/T1"))]; }
    var ts := STpl(objs);
    var i := 0;
    while i < |ts|
      invariant 0 <= i <= |ts|
      invariant n == SParseSum(ts[..i])
    {
      var sp := ParseImpl(ts[i].value, ts[i].idt);
      n := n + sp.count;
      assert ts[..i + 1][..i] == ts[..i];
      i := i + 1;
    }
    assert ts[..|ts|] == ts;
    var loc := SPixLoc(ts, ts);
    var lv := LocImpl(dyn, loc);
    vs := vs + lv;
    if env.Env? {
      var ev := EnvImpl(dyn, env.e);
      vs := vs + ev;
    }
  } else if env.Env? {
    vs := vs + [VA(U("jws"), "ENVELOPE_NOT_APPLICABLE", U("kernel-input-contract"))];
  }
}

// Pix location shape.
method LocImpl(dyn: bool, loc: OStr) returns (vs: seq<Viol>)
  ensures vs == SLocV(dyn, loc)
{
  reveal SLocV();
  vs := [];
  if dyn {
    if loc.NoS? {
      vs := vs + [VE(U("26.25"), "PIX_LOCATION_MISSING", U("BCB-Pix-Iniciacao/2.5.2,2.7.2"))];
    } else {
      var l := loc.s;
      if Contains(l, U("://")) || StartsWith(Lower(l), U("http://")) || StartsWith(Lower(l), U("https://")) { vs := vs + [VE(U("26.25"), "PIX_LOCATION_PROTOCOL_PREFIX", U("BCB-Pix-Iniciacao/2.5.2"))]; }
      if |l| > 77 { vs := vs + [VE(U("26.25"), "PIX_LOCATION_LENGTH", U("BCB-Pix-Iniciacao/2.5.2"))]; }
      var slash := IndexOf(l, 47);
      IndexOfBound(l, 47);
      var host := if slash == -1 then l else l[..slash];
      if slash == -1 || IndexOf(host, 46) == -1 || |host| == 0 || slash == |l| - 1 { vs := vs + [VE(U("26.25"), "PIX_LOCATION_SHAPE", U("BCB-Pix-Iniciacao/2.5.2"))]; }
    }
  } else if loc.S? {
    vs := vs + [VE(U("26.25"), "PIX_LOCATION_IN_STATIC", U("BCB-Pix-Iniciacao/2.5.2"))];
  }
}

// JWS protected-header skeleton (never verified).
method EnvImpl(dyn: bool, e: J) returns (vs: seq<Viol>)
  ensures vs == SEnvV(dyn, e)
{
  reveal SEnvV();
  vs := [];
  if !dyn { vs := vs + [VA(U("26.25"), "ENVELOPE_NOT_APPLICABLE", U("kernel-input-contract"))]; }
  var alg := SGet(Some(e), U("alg"));
    if !(alg.Some? && alg.v.JStr? && |alg.v.s| > 0) { vs := vs + [VE(U("jws.alg"), "JWS_ALG_MISSING", SFN)]; }
    else if Lower(alg.v.s) == U("none") || StartsWith(Upper(alg.v.s), U("HS")) { vs := vs + [VE(U("jws.alg"), "JWS_ALG_PROHIBITED", SFN)]; }
    else if Upper(alg.v.s) !in ALGS { vs := vs + [VE(U("jws.alg"), "JWS_ALG_NOT_ALLOWED", SFN)]; }
    else if Upper(alg.v.s) != U("PS256") && Upper(alg.v.s) != U("PS512") { vs := vs + [VA(U("jws.alg"), "JWS_ALG_NOT_RECOMMENDED", SFN)]; }
    var kid := SGet(Some(e), U("kid"));
    if !(kid.Some? && kid.v.JStr? && |kid.v.s| > 0) { vs := vs + [VE(U("jws.kid"), "JWS_KID_MISSING", SFN)]; }
    var jku := SGet(Some(e), U("jku"));
    if !(jku.Some? && jku.v.JStr? && |jku.v.s| > 0) { vs := vs + [VE(U("jws.jku"), "JWS_JKU_MISSING", SFN)]; }
    else if !StartsWith(jku.v.s, U("https://")) { vs := vs + [VE(U("jws.jku"), "JWS_JKU_NOT_HTTPS", SFN)]; }
}

// Tag rows in parse order, children after their template; values only where the kernel echoes them.
method TagsImpl(objs: seq<Obj>, vs: seq<Viol>) returns (rows: seq<Row>, n: int)
  ensures rows == STags(objs, vs) && n == STagCount(objs)
{
  reveal STags(); reveal SSubRows(); reveal STagParse();
  rows := []; n := 0;
  var i := 0;
  while i < |objs|
    invariant 0 <= i <= |objs|
    invariant rows == STags(objs[..i], vs) && n == STagCount(objs[..i])
  {
    var o := objs[i];
    rows := rows + [Row(o.idt, o.len, SVerdictPre(vs, o.idt), if o.id in {0, 1, 52, 53, 54, 58, 63} then S(o.value) else NoS)];
    if (26 <= o.id && o.id <= 51) || o.id == 62 || o.id == 64 {
      var sp := ParseImpl(o.value, o.idt);
      n := n + sp.count;
      var ss := sp.objs;
      var sub: seq<Row> := [];
      var j := 0;
      while j < |ss|
        invariant 0 <= j <= |ss|
        invariant sub == SSubRows(ss[..j], o.idt, vs, o.id <= 51)
      {
        var s := ss[j];
        sub := sub + [Row(o.idt + [46] + s.idt, s.len, SVerdictEq(vs, o.idt + [46] + s.idt), if o.id <= 51 && s.id == 0 then S(s.value) else NoS)];
        assert ss[..j + 1][..j] == ss[..j];
        j := j + 1;
      }
      assert ss[..|ss|] == ss;
      rows := rows + sub;
    }
    assert objs[..i + 1][..i] == objs[..i];
    i := i + 1;
  }
  assert objs[..|objs|] == objs;
}

// The kernel's comparator: tag path, then rule id, as JavaScript compares strings.
function Cmp(a: Viol, b: Viol): int
{
  if LexLt(a.path, b.path) then -1
  else if LexLt(b.path, a.path) then 1
  else if LexLt(a.rule, b.rule) then -1
  else if LexLt(b.rule, a.rule) then 1
  else 0
}

method SortImpl(vs: seq<Viol>) returns (s: seq<Viol>)
  ensures SSorted(s) && multiset(s) == multiset(vs)
{
  s := [];
  var i := 0;
  while i < |vs|
    invariant 0 <= i <= |vs|
    invariant SSorted(s) && multiset(s) == multiset(vs[..i])
  {
    var x := vs[i];
    var j := 0;
    while j < |s| && Cmp(s[j], x) <= 0
      invariant 0 <= j <= |s|
      invariant j > 0 ==> SLe(s[j - 1], x)
    {
      CmpLe(s[j], x);
      j := j + 1;
    }
    if j < |s| { CmpLe(s[j], x); NotLe(s[j], x); }
    InsertSorted(s, j, x);
    s := s[..j] + [x] + s[j..];
    assert vs[..i + 1] == vs[..i] + [x];
    i := i + 1;
  }
  assert vs[..|vs|] == vs;
}

method PairsImpl(vs: seq<Viol>, sev: Sev) returns (r: seq<(seq<int>, seq<int>)>)
  ensures r == SPairs(vs, sev)
{
  reveal SPairs();
  r := [];
  var i := 0;
  while i < |vs|
    invariant 0 <= i <= |vs|
    invariant r == SPairs(vs[..i], sev)
  {
    if vs[i].sev == sev { r := r + [(vs[i].path, vs[i].rule)]; }
    assert vs[..i + 1][..i] == vs[..i];
    i := i + 1;
  }
  assert vs[..|vs|] == vs;
}

method ValidImpl(vs: seq<Viol>) returns (valid: bool)
  ensures valid == (forall v | v in vs :: v.sev != Error)
{
  var hasError := false;
  var i := 0;
  while i < |vs|
    invariant 0 <= i <= |vs|
    invariant hasError == exists q | 0 <= q < i :: vs[q].sev == Error
  {
    if vs[i].sev == Error { hasError := true; }
    i := i + 1;
  }
  valid := !hasError;
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures SGate(pp).Stop? ==> o == Out(false, SProfEcho(pp), NoS, [], [Viol([], U("INPUT_REFUSED_") + Upper(SGate(pp).because), U("kernel-input-contract"), Error)], [([], U("INPUT_REFUSED_") + Upper(SGate(pp).because))], [], NoS, NoS, 0, Ref(SGate(pp).because, SGate(pp).detail))
  ensures o.refused.NotRefused? <==> SGate(pp).Go?
  ensures SGate(pp).Go? ==> o.profile == S(SGate(pp).key) && o.mode == S(if SDyn(SRoot(SGate(pp).P)) then U("dynamic") else U("static"))
  ensures SGate(pp).Go? ==> SSorted(o.viols) && multiset(o.viols) == multiset(SRaw(SGate(pp)))
  ensures o.valid == (forall v | v in o.viols :: v.sev != Error)
  ensures o.errors == SPairs(o.viols, Error) && o.warnings == SPairs(o.viols, Advisory)
  ensures SGate(pp).Go? ==> o.crcExp == S(Hex4(Crc(Utf8(SGate(pp).P[..SCrcPos(SGate(pp).P)] + U("6304")))))
  ensures SGate(pp).Go? ==> o.crcFound == (if SLast(SRoot(SGate(pp).P), 63).O? then S(Upper(SLast(SRoot(SGate(pp).P), 63).o.value)) else NoS)
  ensures SGate(pp).Go? ==> o.tags == STags(SRoot(SGate(pp).P), SRaw(SGate(pp)))
  ensures SGate(pp).Go? ==> o.rules == SCount(SGate(pp).P, SGate(pp).key)
{
  var g := GateImpl(pp);
  reveal SPairs();
  if g.Stop? {
    var rule := U("INPUT_REFUSED_") + Upper(g.because);
    o := Out(false, SProfEcho(pp), NoS, [], [Viol([], rule, U("kernel-input-contract"), Error)], [([], rule)], [], NoS, NoS, 0, Ref(g.because, g.detail));
    return;
  }
  var P := g.P;
  var root := ParseImpl(P, []);
  var objs := root.objs;
  var va := RootAImpl(P, root);
  var vb := RootBImpl(P, objs, g.expct);
  var ts := STpl(objs);
  var v2, guids, n2 := TplImpl(ts);
  var vg := GuidProfImpl(g.key, objs, guids);
  var vf := FmtImpl(g.key, objs);
  var vt := TipImpl(objs);
  var vp := PlaceImpl(g.key, objs);
  var v4, n4 := AddlImpl(objs);
  var v5, n5 := LangImpl(objs);
  var vj := FjImpl(g.key, objs);
  var v6, n6 := PixImpl(g.key, objs, g.env);
  var raw := va + vb + v2 + vg + vf + vt + vp + v4 + v5 + vj + v6;
  reveal SRaw(); reveal SCount();
  var rows, n7 := TagsImpl(objs, raw);
  var sorted := SortImpl(raw);
  var errs := PairsImpl(sorted, Error);
  var warns := PairsImpl(sorted, Advisory);
  var valid := ValidImpl(sorted);
  var c := SLast(objs, 63);
  var pos := SCrcPos(P);
  var n := root.count + n2 + (if SLast(objs, 54).O? then 1 else 0) + (if SLast(objs, 55).O? then 1 else 0) + n4 + n5 + n6 + n7;
  o := Out(valid, S(g.key), S(if SDyn(objs) then U("dynamic") else U("static")), rows, sorted, errs, warns, S(Hex4(Crc(Utf8(P[..pos] + U("6304"))))), if c.O? then S(Upper(c.o.value)) else NoS, n, NotRefused);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert SGate(pp).Stop? ==> o == Out(false, SProfEcho(pp), NoS, [], [Viol([], U("INPUT_REFUSED_") + Upper(SGate(pp).because), U("kernel-input-contract"), Error)], [([], U("INPUT_REFUSED_") + Upper(SGate(pp).because))], [], NoS, NoS, 0, Ref(SGate(pp).because, SGate(pp).detail));
  assert o.refused.NotRefused? <==> SGate(pp).Go?;
  assert SGate(pp).Go? ==> o.profile == S(SGate(pp).key) && o.mode == S(if SDyn(SRoot(SGate(pp).P)) then U("dynamic") else U("static"));
  assert SGate(pp).Go? ==> SSorted(o.viols) && multiset(o.viols) == multiset(SRaw(SGate(pp)));
  assert o.valid == (forall v | v in o.viols :: v.sev != Error);
  assert o.errors == SPairs(o.viols, Error) && o.warnings == SPairs(o.viols, Advisory);
  assert SGate(pp).Go? ==> o.crcExp == S(Hex4(Crc(Utf8(SGate(pp).P[..SCrcPos(SGate(pp).P)] + U("6304")))));
  assert SGate(pp).Go? ==> o.crcFound == (if SLast(SRoot(SGate(pp).P), 63).O? then S(Upper(SLast(SRoot(SGate(pp).P), 63).o.value)) else NoS);
  assert SGate(pp).Go? ==> o.tags == STags(SRoot(SGate(pp).P), SRaw(SGate(pp)));
  assert SGate(pp).Go? ==> o.rules == SCount(SGate(pp).P, SGate(pp).key);
}

// ---------------------------------------------------------------- specification

const EMV := U("EMV-MPM-v1.1/")
const SFN := U("BCB-SFN-Seg-Vol2/5")
const ALGS := {U("RS256"), U("RS384"), U("RS512"), U("ES256"), U("ES384"), U("ES512"), U("PS256"), U("PS384"), U("PS512")}

function VE(p: seq<int>, r: string, s: seq<int>): Viol { Viol(p, U(r), s, Error) }
function VA(p: seq<int>, r: string, s: seq<int>): Viol { Viol(p, U(r), s, Advisory) }

// Member lookup on a JSON object; anything that is not an object has no members.
function SFind(kv: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |kv| { if kv == [] then None else if kv[0].0 == k then Some(kv[0].1) else SFind(kv[1..], k) }
function SGet(pp: Opt, k: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, k) else None }
function SProfEcho(pp: Opt): OStr { var p := SGet(pp, U("profile")); if p.Some? && p.v.JStr? then S(p.v.s) else NoS }

// The refusal stages in the kernel's order, then the accepted inputs.
opaque function SGate(pp: Opt): Gate
{
  var pl := SGet(pp, U("payload")); var pr := SGet(pp, U("profile")); var ex := SGet(pp, U("expect")); var en := SGet(pp, U("dynamic_envelope"));
  if !(pl.Some? && pl.v.JStr?) then Stop(U("payload_not_string"), U("payload must be the QR code string"))
  else if pl.v.s == [] then Stop(U("payload_empty"), U("payload must be non-empty"))
  else if |pl.v.s| > 2048 then Stop(U("payload_bound_exceeded"), U("payload exceeds the bounded-input guard of 2048 characters"))
  else if pr.Some? && !pr.v.JNull? && !pr.v.JStr? then Stop(U("profile_not_string"), U("profile must be a string"))
  else if !(pr.Some? && pr.v.JStr? && pr.v.s != []) then Stop(U("profile_required"), U("profile is a required input: use one of generic, fjqr, pix_brcode"))
  else if pr.v.s !in {U("generic"), U("fjqr"), U("pix_brcode")} then Stop(U("profile_unknown"), U("unknown profile: use one of generic, fjqr, pix_brcode"))
  else if ex.Some? && ex.v != JStr(U("static")) && ex.v != JStr(U("dynamic")) then Stop(U("expect_invalid"), U("expect must be \"static\" or \"dynamic\""))
  else if en.Some? && !en.v.JNull? && !en.v.JObj? then Stop(U("dynamic_envelope_not_object"), U("dynamic_envelope must be an object (JWS protected-header skeleton: alg, typ, kid, jku)"))
  else Go(pl.v.s, pr.v.s, if ex.Some? then S(ex.v.s) else NoS, if en.Some? && en.v.JObj? then Env(en.v) else NoEnv)
}

// Character classes of the kernel's tests.
predicate Dig(c: int) { 48 <= c <= 57 }
predicate AllDig(s: seq<int>) { forall i | 0 <= i < |s| :: Dig(s[i]) }
predicate AllAlpha(s: seq<int>) { forall i | 0 <= i < |s| :: 65 <= s[i] <= 90 || 97 <= s[i] <= 122 }
opaque predicate Hex4Text(s: seq<int>) { |s| == 4 && forall i | 0 <= i < 4 :: Dig(s[i]) || 65 <= s[i] <= 70 || 97 <= s[i] <= 102 }
opaque predicate AmeOk(s: seq<int>) { 1 <= |s| <= 3 && forall i | 0 <= i < |s| :: s[i] in {65, 77, 69} }
opaque predicate GuidOk(s: seq<int>) { 1 <= |s| <= 32 && forall i | 0 <= i < |s| :: 33 <= s[i] <= 126 }
function IndexOf(s: seq<int>, c: int): int decreases |s| { if s == [] then -1 else if s[0] == c then 0 else (var r := IndexOf(s[1..], c); if r == -1 then -1 else r + 1) }
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if s != [] { IndexOfBound(s[1..], c); } }
opaque predicate StartsWith(s: seq<int>, p: seq<int>) { |p| <= |s| && s[..|p|] == p }
opaque predicate Contains(s: seq<int>, p: seq<int>) decreases |s| { StartsWith(s, p) || (s != [] && Contains(s[1..], p)) }

// Amount shape: 1 to 13 characters, digits with at most one dot, both sides non-empty, not all zero.
opaque predicate AmountOk(v: seq<int>)
{
  1 <= |v| <= 13 && (forall i | 0 <= i < |v| :: Dig(v[i]) || v[i] == 46) && !(forall i | 0 <= i < |v| :: v[i] == 48 || v[i] == 46)
  && (forall i, j | 0 <= i < j < |v| :: !(v[i] == 46 && v[j] == 46)) && v[0] != 46 && v[|v| - 1] != 46
}
// Percentage: digits, optionally a dot and digits; its exact value lies in [0.01, 99.99].
opaque predicate DecShape(v: seq<int>) { |v| > 0 && (AllDig(v) || (var d := IndexOf(v, 46); 0 < d < |v| - 1 && AllDig(v[..d]) && AllDig(v[d + 1..]))) }
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
function DigVal(s: seq<int>): nat decreases |s| { if s == [] then 0 else 10 * DigVal(s[..|s| - 1]) + (if Dig(s[|s| - 1]) then s[|s| - 1] - 48 else 0) }
opaque predicate PctInRange(v: seq<int>)
{
  var d := IndexOf(v, 46); IndexOfBound(v, 46); var n := if d == -1 then DigVal(v) else DigVal(v[..d] + v[d + 1..]); var k := if d == -1 then 0 else |v| - d - 1; Pow10(k) <= 100 * n <= 9999 * Pow10(k)
}

// TLV parse: two-digit numeric ID and length; duplicates reported, first error stops the parse.
function SPath(prefix: seq<int>, idt: seq<int>): seq<int> { if prefix == [] then idt else prefix + [46] + idt }
function SPF(raw: seq<int>, i: int, prefix: seq<int>, seen: set<seq<int>>): (r: PR)
  requires 0 <= i <= |raw|
  decreases |raw| - i
{
  if i == |raw| then PR([], false, [], 0)
  else if i + 4 > |raw| then PR([], true, [VE(prefix, "TLV_TRUNCATED_HEADER", EMV + U("4.3.1.1,4.4.1.1"))], 1)
  else if !Dig(raw[i]) || !Dig(raw[i + 1]) || !Dig(raw[i + 2]) || !Dig(raw[i + 3]) then PR([], true, [VE(prefix, "TLV_NON_NUMERIC_ID_OR_LENGTH", EMV + U("4.3.1.1,4.4.1.1"))], 1)
  else
    var len := 10 * (raw[i + 2] - 48) + raw[i + 3] - 48;
    if i + 4 + len > |raw| then PR([], true, [VE(if prefix == [] then raw[i..i + 2] else prefix, "TLV_LENGTH_OVERRUN", EMV + U("4.4.1.1"))], 1)
    else
      var rest := SPF(raw, i + 4 + len, prefix, seen + {raw[i..i + 2]});
      PR([Obj(10 * (raw[i] - 48) + raw[i + 1] - 48, raw[i..i + 2], len, raw[i + 4..i + 4 + len], i)] + rest.objs, rest.err,
         (if raw[i..i + 2] in seen then [VE(SPath(prefix, raw[i..i + 2]), "DUPLICATE_TAG", EMV + U("4.3.1.2"))] else []) + rest.viols, 1 + rest.count)
}
lemma SPFBounds(raw: seq<int>, i: int, prefix: seq<int>, seen: set<seq<int>>)
  requires 0 <= i <= |raw|
  ensures forall o | o in SPF(raw, i, prefix, seen).objs :: 0 <= o.len <= 99 && i <= o.start && o.start + 4 + o.len <= |raw|
  decreases |raw| - i
{
  if i + 4 <= |raw| && Dig(raw[i]) && Dig(raw[i + 1]) && Dig(raw[i + 2]) && Dig(raw[i + 3]) {
    var len := 10 * (raw[i + 2] - 48) + raw[i + 3] - 48;
    if i + 4 + len <= |raw| { SPFBounds(raw, i + 4 + len, prefix, seen + {raw[i..i + 2]}); }
  }
}
function Join(objs: seq<Obj>, vs: seq<Viol>, n: int, r: PR): PR { PR(objs + r.objs, r.err, vs + r.viols, n + r.count) }
function SParse(raw: seq<int>, prefix: seq<int>): PR { SPF(raw, 0, prefix, {}) }
function SRoot(P: seq<int>): seq<Obj> { SParse(P, []).objs }

// Lookups: the kernel's maps keep the last object with an ID; find() keeps the first.
function SLast(objs: seq<Obj>, id: int): (r: OObj) ensures r.O? ==> r.o in objs && r.o.id == id decreases |objs|
{ if objs == [] then NoO else if objs[|objs| - 1].id == id then O(objs[|objs| - 1]) else SLast(objs[..|objs| - 1], id) }
function SFirst(objs: seq<Obj>, id: int): (r: OObj) ensures r.O? ==> r.o in objs && r.o.id == id ensures (exists q | 0 <= q < |objs| :: objs[q].id == id) ==> r.O? decreases |objs|
{ if objs == [] then NoO else if objs[0].id == id then O(objs[0]) else (assert forall q | 1 <= q < |objs| :: objs[1..][q - 1] == objs[q]; SFirst(objs[1..], id)) }
function SFirstWith(objs: seq<Obj>, id: int, len: int): (r: OObj) ensures r.O? ==> r.o in objs ensures (exists q | 0 <= q < |objs| :: objs[q].id == id && objs[q].len == len) ==> r.O? decreases |objs|
{ if objs == [] then NoO else if objs[0].id == id && objs[0].len == len then O(objs[0]) else (assert forall q | 1 <= q < |objs| :: objs[1..][q - 1] == objs[q]; SFirstWith(objs[1..], id, len)) }
function STpl(objs: seq<Obj>): seq<Obj> decreases |objs| { if objs == [] then [] else STpl(objs[..|objs| - 1]) + (if 26 <= objs[|objs| - 1].id <= 51 then [objs[|objs| - 1]] else []) }
predicate SHasAcct(objs: seq<Obj>) { exists q | 0 <= q < |objs| :: 2 <= objs[q].id <= 51 }
predicate SDyn(objs: seq<Obj>) { SLast(objs, 1).O? && SLast(objs, 1).o.value == U("12") }

// CRC position: the first object with ID 63 and the same length as the last one, else the payload end.
function SCrcPos(P: seq<int>): (r: int) ensures 0 <= r <= |P|
{
  var c := SLast(SRoot(P), 63);
  SPFBounds(P, 0, [], {});
  if c.NoO? then |P| else (assert exists q | 0 <= q < |SRoot(P)| :: SRoot(P)[q].id == 63 && SRoot(P)[q].len == c.o.len; SFirstWith(SRoot(P), 63, c.o.len).o.start)
}

opaque function SRootA(P: seq<int>): seq<Viol>
{
  var root := SParse(P, []); var objs := root.objs; var pfi := SLast(objs, 0); var c := SLast(objs, 63); var pos := SCrcPos(P);
  var expHex := Hex4(Crc(Utf8(P[..pos] + U("6304")))); var altHex := Hex4(Crc(Utf8(P[..pos])));
  root.viols
  + (if root.err then [VE(U("63"), "TRAILING_DATA_AFTER_CRC", EMV + U("4.6.1.2"))] else [])
  + (if |objs| > 0 && objs[0].id != 0 then [VE(U("00"), "PFI_NOT_FIRST", EMV + U("4.6.1.1"))] else [])
  + (if pfi.NoO? then [VE(U("00"), "PFI_MISSING", EMV + U("4.2.1.1"))] else if pfi.o.value != U("01") then [VE(U("00"), "PFI_VALUE_NOT_01", EMV + U("4.7.1.1"))] else [])
  + (if c.NoO? then [VE(U("63"), "CRC_MISSING", EMV + U("4.6.1.2"))]
     else ((if objs[|objs| - 1].id != 63 then [VE(U("63"), "CRC_NOT_LAST", EMV + U("4.6.1.2"))] else [])
        + (if c.o.len != 4 then [VE(U("63"), "CRC_LENGTH_NOT_04", EMV + U("4.7.3.2"))] else [])
        + (if !Hex4Text(c.o.value) then [VE(U("63"), "CRC_VALUE_NOT_HEX", EMV + U("4.7.3.2"))] else [])))
  + (if c.NoO? || (Hex4Text(c.o.value) && Upper(c.o.value) == expHex) then []
     else if Hex4Text(c.o.value) && Upper(c.o.value) == altHex then [VE(U("63"), "CRC_EXCLUDED_6304_LITERAL", EMV + U("4.7.3.1"))]
     else [VE(U("63"), "CRC_MISMATCH", EMV + U("4.7.3.1"))])
}
opaque function SRootB(P: seq<int>, objs: seq<Obj>, expct: OStr): seq<Viol>
{
  var pim := SLast(objs, 1);
  (if |P| > 512 then [VA([], "PAYLOAD_LEN_EXCEEDS_512", EMV + U("4.1"))] else [])
  + (if pim.O? && pim.o.value != U("11") && pim.o.value != U("12") then [VE(U("01"), "PIM_VALUE_INVALID", EMV + U("4.7.2.1"))] else [])
  + (if expct.S? && expct.s != (if SDyn(objs) then U("dynamic") else U("static")) then [VE(U("01"), "EXPECT_MODE_MISMATCH", U("kernel-input-contract"))] else [])
  + (if !SHasAcct(objs) then [VE(U("26"), "MERCHANT_ACCOUNT_MISSING", EMV + U("4.7.9.1"))] else [])
}

opaque function STplOne(t: Obj): seq<Viol>
{
  var sp := SParse(t.value, t.idt); var g := SLast(sp.objs, 0);
  sp.viols + (if sp.err then [VE(t.idt, "TEMPLATE_TRAILING_DATA", EMV + U("4.3.1.2"))] else [])
  + (if g.NoO? then [VE(t.idt + U(".00"), "ACCOUNT_TEMPLATE_NO_GUID", EMV + U("4.7.11.2"))] else if !GuidOk(g.o.value) then [VE(t.idt + U(".00"), "GUID_SHAPE_INVALID", EMV + U("4.7.11.2"))] else [])
}
opaque function STplV(ts: seq<Obj>): seq<Viol> decreases |ts| { if ts == [] then [] else STplV(ts[..|ts| - 1]) + STplOne(ts[|ts| - 1]) }
opaque function SGuids(ts: seq<Obj>): seq<seq<int>> decreases |ts|
{ if ts == [] then [] else SGuids(ts[..|ts| - 1]) + (var g := SLast(SParse(ts[|ts| - 1].value, ts[|ts| - 1].idt).objs, 0); if g.O? then [g.o.value] else []) }
opaque function STplCount(ts: seq<Obj>): int decreases |ts| { if ts == [] then 0 else STplCount(ts[..|ts| - 1]) + 1 + SParse(ts[|ts| - 1].value, ts[|ts| - 1].idt).count }

opaque function STipV(objs: seq<Obj>): seq<Viol>
{
  var tip := SLast(objs, 55); var ff := SLast(objs, 56); var fp := SLast(objs, 57);
  if tip.NoO? then (if ff.O? then [VE(U("56"), "CONVENIENCE_FEE_FIXED_PRESENT", EMV + U("4.7.7.1"))] else []) + (if fp.O? then [VE(U("57"), "CONVENIENCE_FEE_PCT_PRESENT", EMV + U("4.7.8.1"))] else [])
  else if tip.o.value !in {U("01"), U("02"), U("03")} then [VE(U("55"), "TIP_INDICATOR_INVALID", EMV + U("4.7.6.1"))]
  else if tip.o.value == U("02") then
    (if ff.NoO? then [VE(U("56"), "CONVENIENCE_FEE_FIXED_MISSING", EMV + U("4.7.7.1"))] else if !AmountOk(ff.o.value) then [VE(U("56"), "CONVENIENCE_FEE_FIXED_FORMAT", EMV + U("4.7.7.2"))] else [])
    + (if fp.O? then [VE(U("57"), "CONVENIENCE_FEE_PCT_PRESENT", EMV + U("4.7.8.1")), VE(U("57"), "CONVENIENCE_FEE_PCT_PRESENT", EMV + U("4.7.8.1"))] else [])
  else
    (if ff.O? then [VE(U("56"), "CONVENIENCE_FEE_FIXED_PRESENT", EMV + U("4.7.7.1"))] else [])
    + (if tip.o.value == U("03") then (if fp.NoO? then [VE(U("57"), "CONVENIENCE_FEE_PCT_MISSING", EMV + U("4.7.8.1"))] else if !DecShape(fp.o.value) || !PctInRange(fp.o.value) then [VE(U("57"), "CONVENIENCE_FEE_PCT_RANGE", EMV + U("4.7.8.1"))] else [])
       else if fp.O? then [VE(U("57"), "CONVENIENCE_FEE_PCT_PRESENT", EMV + U("4.7.8.1"))] else [])
}

opaque function SGuidProfV(key: seq<int>, objs: seq<Obj>, guids: seq<seq<int>>): seq<Viol>
{
  if key == U("pix_brcode") then (if !(exists q | 0 <= q < |guids| :: Lower(guids[q]) == U("br.gov.bcb.pix")) && SHasAcct(objs) then [VE(U("26"), "PROFILE_GUID_NOT_RECOGNISED", U("BCB-BRCode-2.0.0/T1;EMV-MPM-v1.1/4.7.11.2"))] else [])
  else if key == U("fjqr") && guids != [] then [VA(U("26.00"), "PROFILE_GUID_UNVERIFIABLE", U("RBF-FJQR-2026-05/1.2"))] else []
}
opaque function SFmtV(key: seq<int>, objs: seq<Obj>): seq<Viol>
{
  var mcc := SLast(objs, 52); var ccy := SLast(objs, 53); var amount := SLast(objs, 54);
  (if mcc.NoO? then [VE(U("52"), "MCC_MISSING", EMV + U("4.2.1.1"))] else if |mcc.o.value| != 4 || !AllDig(mcc.o.value) then [VE(U("52"), "MCC_FORMAT", EMV + U("4.7.12.1"))] else [])
  + (if ccy.NoO? then [VE(U("53"), "CCY_MISSING", EMV + U("4.2.1.1"))] else if |ccy.o.value| != 3 || !AllDig(ccy.o.value) then [VE(U("53"), "CCY_FORMAT", EMV + U("4.7.5.1"))]
     else if (key == U("fjqr") && ccy.o.value != U("242")) || (key == U("pix_brcode") && ccy.o.value != U("986")) then [VE(U("53"), "CCY_PROFILE_MISMATCH", EMV + U("4.7.5.1"))] else [])
  + (if amount.O? && !AmountOk(amount.o.value) then [VE(U("54"), "AMOUNT_FORMAT", EMV + U("4.7.4.1"))] else [])
}
opaque function SPlaceV(key: seq<int>, objs: seq<Obj>): seq<Viol>
{
  var country := SLast(objs, 58); var name := SLast(objs, 59); var city := SLast(objs, 60); var postal := SLast(objs, 61);
  (if country.NoO? then [VE(U("58"), "COUNTRY_MISSING", EMV + U("4.2.1.1"))] else if |country.o.value| != 2 || !AllAlpha(country.o.value) then [VE(U("58"), "COUNTRY_FORMAT", EMV + U("4.7.13.1"))]
     else if key == U("pix_brcode") && Upper(country.o.value) != U("BR") then [VE(U("58"), "COUNTRY_PROFILE_MISMATCH", U("BCB-BRCode-2.0.0/T1"))] else [])
  + (if name.NoO? then [VE(U("59"), "MERCHANT_NAME_MISSING", EMV + U("4.2.1.1"))] else if !(1 <= name.o.len <= 25) then [VE(U("59"), "MERCHANT_NAME_LENGTH", EMV + U("4.7;T3.6"))] else [])
  + (if city.NoO? then [VE(U("60"), "MERCHANT_CITY_MISSING", EMV + U("4.2.1.1"))] else if !(1 <= city.o.len <= 15) then [VE(U("60"), "MERCHANT_CITY_LENGTH", EMV + U("4.7;T3.6"))] else [])
  + (if postal.O? && postal.o.len > 10 then [VE(U("61"), "POSTAL_LENGTH", EMV + U("T3.6"))] else [])
}

function SCap(id: int): int { if 1 <= id <= 8 then 25 else if id == 9 || id == 11 then 3 else if id == 10 then 20 else 100 }
opaque function SAddlSubV(ss: seq<Obj>): seq<Viol> decreases |ss|
{
  if ss == [] then [] else var s := ss[|ss| - 1];
  SAddlSubV(ss[..|ss| - 1]) + (if s.len > SCap(s.id) then [VE(U("62.") + s.idt, "ADDL_SUB_LENGTH", EMV + U("T3.7"))] else []) + (if s.id == 9 && !AmeOk(s.value) then [VA(U("62.09"), "ADDL_CONSUMER_REQUEST_SHAPE", EMV + U("4.8;T3.7"))] else [])
}
opaque function SAddlV(objs: seq<Obj>): seq<Viol>
{
  var a := SLast(objs, 62);
  if a.NoO? then [] else var sp := SParse(a.o.value, U("62"));
  (if a.o.len > 99 then [VE(U("62"), "ADDL_TEMPLATE_LENGTH", EMV + U("T3.6"))] else []) + sp.viols + (if sp.err then [VE(U("62"), "TEMPLATE_TRAILING_DATA", EMV + U("4.3.1.2"))] else []) + SAddlSubV(sp.objs)
}
opaque function SAddlCount(objs: seq<Obj>): int { var a := SLast(objs, 62); if a.NoO? then 0 else 1 + SParse(a.o.value, U("62")).count }

opaque function SLangV(objs: seq<Obj>): seq<Viol>
{
  var l := SLast(objs, 64);
  if l.NoO? then [] else var sp := SParse(l.o.value, U("64")); var lp := SLast(sp.objs, 0); var an := SLast(sp.objs, 1); var ac := SLast(sp.objs, 2);
  sp.viols
  + (if lp.NoO? then [VE(U("64.00"), "LANGUAGE_PREFERENCE_MISSING", EMV + U("4.2.1.3;T3.8"))] else if lp.o.len != 2 then [VE(U("64.00"), "LANGUAGE_PREFERENCE_LENGTH", EMV + U("T3.8"))] else [])
  + (if an.NoO? then [VE(U("64.01"), "ALT_MERCHANT_NAME_MISSING", EMV + U("4.2.1.3;T3.8"))] else if an.o.len > 25 then [VE(U("64.01"), "ALT_MERCHANT_NAME_LENGTH", EMV + U("T3.8"))] else [])
  + (if ac.O? && ac.o.len > 15 then [VE(U("64.02"), "ALT_MERCHANT_CITY_LENGTH", EMV + U("T3.8"))] else [])
}
opaque function SLangCount(objs: seq<Obj>): int { var l := SLast(objs, 64); if l.NoO? then 0 else 1 + SParse(l.o.value, U("64")).count }
opaque function SUnresV(objs: seq<Obj>): seq<Viol> decreases |objs|
{
  if objs == [] then [] else var o := objs[|objs| - 1];
  SUnresV(objs[..|objs| - 1]) + (if 80 <= o.id <= 99 then SParse(o.value, o.idt).viols + (if !(exists q | 0 <= q < |SParse(o.value, o.idt).objs| :: SParse(o.value, o.idt).objs[q].id == 0) then [VE(o.idt + U(".00"), "UNRESERVED_TEMPLATE_NO_GUID", EMV + U("4.11"))] else []) else [])
}
opaque function SUnresCount(objs: seq<Obj>): int decreases |objs| { if objs == [] then 0 else SUnresCount(objs[..|objs| - 1]) + (var o := objs[|objs| - 1]; if 80 <= o.id <= 99 then 1 + SParse(o.value, o.idt).count else 0) }

// Pix location: the location kept for a template ID is the last template with that ID that has a sub-ID 25.
function SLocOf(ts: seq<Obj>, id: int): OStr decreases |ts|
{ if ts == [] then NoS else var t := ts[|ts| - 1]; var l := SLast(SParse(t.value, t.idt).objs, 25); if t.id == id && l.O? then S(l.o.value) else SLocOf(ts[..|ts| - 1], id) }
predicate SIsPix(t: Obj) { var g := SFirst(SParse(t.value, t.idt).objs, 0); g.O? && Lower(g.o.value) == U("br.gov.bcb.pix") }
function SPixLoc(rest: seq<Obj>, ts: seq<Obj>): OStr decreases |rest|
{ if rest == [] then NoS else if SIsPix(rest[0]) && SLocOf(ts, rest[0].id).S? then SLocOf(ts, rest[0].id) else SPixLoc(rest[1..], ts) }
opaque function SParseSum(ts: seq<Obj>): int decreases |ts| { if ts == [] then 0 else SParseSum(ts[..|ts| - 1]) + SParse(ts[|ts| - 1].value, ts[|ts| - 1].idt).count }
opaque function SPixCount(key: seq<int>, ts: seq<Obj>): int { if key == U("pix_brcode") then SParseSum(ts) else 0 }

opaque function SLocV(dyn: bool, loc: OStr): seq<Viol>
{
  if !dyn then (if loc.S? then [VE(U("26.25"), "PIX_LOCATION_IN_STATIC", U("BCB-Pix-Iniciacao/2.5.2"))] else [])
  else if loc.NoS? then [VE(U("26.25"), "PIX_LOCATION_MISSING", U("BCB-Pix-Iniciacao/2.5.2,2.7.2"))]
  else var l := loc.s; var slash := IndexOf(l, 47); IndexOfBound(l, 47); var host := if slash == -1 then l else l[..slash];
  (if Contains(l, U("://")) || StartsWith(Lower(l), U("http://")) || StartsWith(Lower(l), U("https://")) then [VE(U("26.25"), "PIX_LOCATION_PROTOCOL_PREFIX", U("BCB-Pix-Iniciacao/2.5.2"))] else [])
  + (if |l| > 77 then [VE(U("26.25"), "PIX_LOCATION_LENGTH", U("BCB-Pix-Iniciacao/2.5.2"))] else [])
  + (if slash == -1 || IndexOf(host, 46) == -1 || host == [] || slash == |l| - 1 then [VE(U("26.25"), "PIX_LOCATION_SHAPE", U("BCB-Pix-Iniciacao/2.5.2"))] else [])
}
predicate SText(x: Opt) { x.Some? && x.v.JStr? && x.v.s != [] }
opaque function SEnvV(dyn: bool, e: J): seq<Viol>
{
  var alg := SGet(Some(e), U("alg")); var kid := SGet(Some(e), U("kid")); var jku := SGet(Some(e), U("jku"));
  (if !dyn then [VA(U("26.25"), "ENVELOPE_NOT_APPLICABLE", U("kernel-input-contract"))] else [])
  + (if !SText(alg) then [VE(U("jws.alg"), "JWS_ALG_MISSING", SFN)]
     else if Lower(alg.v.s) == U("none") || StartsWith(Upper(alg.v.s), U("HS")) then [VE(U("jws.alg"), "JWS_ALG_PROHIBITED", SFN)]
     else if Upper(alg.v.s) !in ALGS then [VE(U("jws.alg"), "JWS_ALG_NOT_ALLOWED", SFN)]
     else if Upper(alg.v.s) !in {U("PS256"), U("PS512")} then [VA(U("jws.alg"), "JWS_ALG_NOT_RECOMMENDED", SFN)] else [])
  + (if !SText(kid) then [VE(U("jws.kid"), "JWS_KID_MISSING", SFN)] else [])
  + (if !SText(jku) then [VE(U("jws.jku"), "JWS_JKU_MISSING", SFN)] else if !StartsWith(jku.v.s, U("https://")) then [VE(U("jws.jku"), "JWS_JKU_NOT_HTTPS", SFN)] else [])
}
opaque function SFjV(key: seq<int>, objs: seq<Obj>): seq<Viol>
{
  var dyn := SDyn(objs); var amount := SLast(objs, 54); var addl := SLast(objs, 62);
  var txid := addl.O? && SLast(SParse(addl.o.value, U("62")).objs, 5).O?;
  if key != U("fjqr") then []
  else if dyn then [VA(U("01"), "FJQR_DYNAMIC_BEYOND_LAUNCH_SCOPE", U("RBF-FJQR-2026-05/1.2fn2,fn5"))] + (if amount.NoO? then [VE(U("54"), "FJQR_DYNAMIC_AMOUNT_MISSING", U("RBF-FJQR-2026-05/2.2"))] else []) + (if !txid then [VE(U("62.05"), "FJQR_DYNAMIC_TXREF_MISSING", U("RBF-FJQR-2026-05/2.2"))] else [])
  else if amount.O? then [VA(U("54"), "FJQR_STATIC_AMOUNT_UNEXPECTED", U("RBF-FJQR-2026-05/2.2"))] else []
}
opaque function SPixV(key: seq<int>, objs: seq<Obj>, env: Env): seq<Viol>
{
  var dyn := SDyn(objs); var addl := SLast(objs, 62);
  var txid := addl.O? && SLast(SParse(addl.o.value, U("62")).objs, 5).O?;
  if key == U("pix_brcode") then
    (if addl.NoO? then [VE(U("62"), "PIX_ADDL_DATA_MISSING", U("BCB-BRCode-2.0.0/T1"))] else if !txid then [VE(U("62.05"), "PIX_TXID_MISSING", U("BCB-BRCode-2.0.0/T1"))] else [])
    + SLocV(dyn, SPixLoc(STpl(objs), STpl(objs))) + (if env.Env? then SEnvV(dyn, env.e) else [])
  else if env.Env? then [VA(U("jws"), "ENVELOPE_NOT_APPLICABLE", U("kernel-input-contract"))] else []
}

// All violations before sorting, and the rule counter.
opaque function SRaw(g: Gate): seq<Viol> requires g.Go?
{
  var objs := SRoot(g.P); var ts := STpl(objs);
  SRootA(g.P) + SRootB(g.P, objs, g.expct) + STplV(ts) + SGuidProfV(g.key, objs, SGuids(ts)) + SFmtV(g.key, objs) + STipV(objs) + SPlaceV(g.key, objs) + SAddlV(objs) + (SLangV(objs) + SUnresV(objs)) + SFjV(g.key, objs) + SPixV(g.key, objs, g.env)
}
opaque function STagParse(objs: seq<Obj>): int decreases |objs|
{ if objs == [] then 0 else STagParse(objs[..|objs| - 1]) + (var o := objs[|objs| - 1]; if 26 <= o.id <= 51 || o.id == 62 || o.id == 64 then SParse(o.value, o.idt).count else 0) }
function STagCount(objs: seq<Obj>): int { STagParse(objs) }
opaque function SCount(P: seq<int>, key: seq<int>): int
{
  var objs := SRoot(P); var ts := STpl(objs);
  SParse(P, []).count + STplCount(ts) + (if SLast(objs, 54).O? then 1 else 0) + (if SLast(objs, 55).O? then 1 else 0) + SAddlCount(objs) + (SLangCount(objs) + SUnresCount(objs)) + SPixCount(key, ts) + STagCount(objs)
}

// Tag rows: a root row is fail if any error has its path or a path under it, else advisory if any advisory does.
function SVerdictPre(vs: seq<Viol>, idt: seq<int>): Verdict
{
  if exists v | v in vs :: v.sev == Error && (v.path == idt || StartsWith(v.path, idt + [46])) then VFail
  else if exists v | v in vs :: v.sev == Advisory && (v.path == idt || StartsWith(v.path, idt + [46])) then VAdv else VPass
}
function SVerdictEq(vs: seq<Viol>, path: seq<int>): Verdict
{ if exists v | v in vs :: v.sev == Error && v.path == path then VFail else if exists v | v in vs :: v.sev == Advisory && v.path == path then VAdv else VPass }
opaque function SSubRows(ss: seq<Obj>, pre: seq<int>, vs: seq<Viol>, guid: bool): seq<Row> decreases |ss|
{ if ss == [] then [] else var s := ss[|ss| - 1]; SSubRows(ss[..|ss| - 1], pre, vs, guid) + [Row(pre + [46] + s.idt, s.len, SVerdictEq(vs, pre + [46] + s.idt), if guid && s.id == 0 then S(s.value) else NoS)] }
opaque function STags(objs: seq<Obj>, vs: seq<Viol>): seq<Row> decreases |objs|
{
  if objs == [] then [] else var o := objs[|objs| - 1];
  STags(objs[..|objs| - 1], vs) + [Row(o.idt, o.len, SVerdictPre(vs, o.idt), if o.id in {0, 1, 52, 53, 54, 58, 63} then S(o.value) else NoS)]
  + (if 26 <= o.id <= 51 || o.id == 62 || o.id == 64 then SSubRows(SParse(o.value, o.idt).objs, o.idt, vs, o.id <= 51) else [])
}

// Sorting: JavaScript string order (UTF-16 code units, a prefix first), by path then rule.
predicate LexLt(a: seq<int>, b: seq<int>) decreases |a| { if a == [] then b != [] else if b == [] then false else if a[0] != b[0] then a[0] < b[0] else LexLt(a[1..], b[1..]) }
predicate SLe(a: Viol, b: Viol) { LexLt(a.path, b.path) || (a.path == b.path && !LexLt(b.rule, a.rule)) }
predicate SSorted(s: seq<Viol>) { forall i | 0 < i < |s| :: SLe(s[i - 1], s[i]) }
opaque function SPairs(vs: seq<Viol>, sev: Sev): seq<(seq<int>, seq<int>)> decreases |vs|
{ if vs == [] then [] else SPairs(vs[..|vs| - 1], sev) + (if vs[|vs| - 1].sev == sev then [(vs[|vs| - 1].path, vs[|vs| - 1].rule)] else []) }

lemma LexIrr(a: seq<int>) ensures !LexLt(a, a) decreases |a| { if a != [] { LexIrr(a[1..]); } }
lemma LexAsym(a: seq<int>, b: seq<int>) ensures LexLt(a, b) ==> !LexLt(b, a) decreases |a| { if a != [] && b != [] && a[0] == b[0] { LexAsym(a[1..], b[1..]); } }
lemma LexTotal(a: seq<int>, b: seq<int>) ensures a != b ==> LexLt(a, b) || LexLt(b, a) decreases |a|
{ if a != [] && b != [] && a[0] == b[0] { LexTotal(a[1..], b[1..]); assert a == [a[0]] + a[1..] && b == [b[0]] + b[1..]; } }
lemma CmpLe(a: Viol, b: Viol) ensures Cmp(a, b) <= 0 <==> SLe(a, b)
{ LexAsym(a.path, b.path); LexAsym(a.rule, b.rule); LexTotal(a.path, b.path); LexIrr(a.path); LexAsym(b.rule, a.rule); }
lemma NotLe(a: Viol, b: Viol) ensures !SLe(a, b) ==> SLe(b, a)
{ LexTotal(a.path, b.path); LexAsym(a.path, b.path); LexAsym(a.rule, b.rule); LexTotal(a.rule, b.rule); LexIrr(a.rule); }
lemma InsertSorted(s: seq<Viol>, j: int, x: Viol)
  requires SSorted(s) && 0 <= j <= |s| && (j > 0 ==> SLe(s[j - 1], x)) && (j < |s| ==> SLe(x, s[j]))
  ensures SSorted(s[..j] + [x] + s[j..]) && multiset(s[..j] + [x] + s[j..]) == multiset(s) + multiset{x}
{
  var t := s[..j] + [x] + s[j..];
  forall i | 0 < i < |t| ensures SLe(t[i - 1], t[i]) { if i < j { assert t[i - 1] == s[i - 1] && t[i] == s[i]; } else if i == j { } else if i == j + 1 { } else { assert t[i - 1] == s[i - 2] && t[i] == s[i - 1]; } }
  assert s == s[..j] + s[j..];
}

// ---------------------------------------------------------------- text helpers shared by the model and the clauses

// Lower case: ASCII letters and the Kelvin sign (the only non-ASCII character whose lower case is ASCII);
// every other character's lower case keeps a non-ASCII unit, so it can never match the ASCII texts compared.
function LowerC(c: int): int { if 65 <= c <= 90 then c + 32 else if c == 0x212A then 107 else c }
opaque function Lower(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => LowerC(s[i])) }
// Upper case of a code point, from the Unicode tables JavaScript uses (single mappings as runs, then the special expansions).
function UpRun(cp: int, rs: seq<(int, int, int, int)>): int decreases |rs|
{ if rs == [] then cp else var r := rs[0]; if r.0 <= cp <= r.1 && (r.3 == 0 || (cp - r.0) % r.3 == 0) then cp + r.2 else UpRun(cp, rs[1..]) }
function UpMulti(cp: int, ms: seq<(int, seq<int>)>): seq<int> decreases |ms| { if ms == [] then [UpRun(cp, UPR)] else if ms[0].0 == cp then ms[0].1 else UpMulti(cp, ms[1..]) }
function Enc(cps: seq<int>): seq<int> decreases |cps|
{ if cps == [] then [] else (if cps[0] >= 0x10000 then [0xD800 + (cps[0] - 0x10000) / 0x400, 0xDC00 + (cps[0] - 0x10000) % 0x400] else [cps[0]]) + Enc(cps[1..]) }
opaque function Upper(s: seq<int>): seq<int> decreases |s|
{
  if s == [] then []
  else if |s| >= 2 && 0xD800 <= s[0] <= 0xDBFF && 0xDC00 <= s[1] <= 0xDFFF then Enc(UpMulti(0x10000 + (s[0] - 0xD800) * 0x400 + (s[1] - 0xDC00), UPM)) + Upper(s[2..])
  else (if 0xD800 <= s[0] <= 0xDFFF then [s[0]] else Enc(UpMulti(s[0], UPM))) + Upper(s[1..])
}
// UTF-8 as the kernel's encoder writes it (a lone surrogate becomes U+FFFD).
function Utf8Cp(c: int): seq<int>
{
  if c < 0x80 then [c] else if c < 0x800 then [0xC0 + c / 64, 0x80 + c % 64]
  else if c < 0x10000 then [0xE0 + c / 4096, 0x80 + c / 64 % 64, 0x80 + c % 64]
  else [0xF0 + c / 262144, 0x80 + c / 4096 % 64, 0x80 + c / 64 % 64, 0x80 + c % 64]
}
opaque function Utf8(s: seq<int>): seq<int> decreases |s|
{
  if s == [] then []
  else if 0xD800 <= s[0] <= 0xDBFF && |s| >= 2 && 0xDC00 <= s[1] <= 0xDFFF then Utf8Cp((s[0] - 0xD800) * 0x400 + (s[1] - 0xDC00) + 0x10000) + Utf8(s[2..])
  else Utf8Cp(if 0xD800 <= s[0] <= 0xDFFF then 0xFFFD else s[0]) + Utf8(s[1..])
}
// CRC-16/CCITT-FALSE: polynomial 0x1021, initial value 0xFFFF, no reflection.
function Rounds(c: bv16, k: nat): bv16 decreases k { if k == 0 then c else Rounds(if (c & 0x8000) != 0 then (c << 1) ^ 0x1021 else c << 1, k - 1) }
function CrcFrom(c: bv16, bs: seq<int>): bv16 decreases |bs| { if bs == [] then c else CrcFrom(Rounds(c ^ (((bs[0] % 256) as bv16) << 8), 8), bs[1..]) }
opaque function Crc(bs: seq<int>): bv16 { CrcFrom(0xFFFF, bs) }
function HexD(n: int): int { if n < 10 then 48 + n else 55 + n }
opaque function Hex4(c: bv16): seq<int> { var n := c as int; [HexD(n / 4096), HexD(n / 256 % 16), HexD(n / 16 % 16), HexD(n % 16)] }

const UPR: seq<(int, int, int, int)> := [(97, 122, -32, 1), (181, 181, 743, 0), (224, 246, -32, 1), (248, 254, -32, 1), (255, 255, 121, 0), (257, 303, -1, 2), (305, 305, -232, 0), (307, 311, -1, 2), (314, 328, -1, 2), (331, 375, -1, 2), (378, 382, -1, 2), (383, 383, -300, 0), (384, 384, 195, 0), (387, 389, -1, 2), (392, 392, -1, 0), (396, 396, -1, 0), (402, 402, -1, 0), (405, 405, 97, 0), (409, 409, -1, 0), (410, 410, 163, 0), (411, 411, 42561, 0), (414, 414, 130, 0), (417, 421, -1, 2), (424, 424, -1, 0), (429, 429, -1, 0), (432, 432, -1, 0), (436, 438, -1, 2), (441, 441, -1, 0), (445, 445, -1, 0), (447, 447, 56, 0), (453, 453, -1, 0), (454, 454, -2, 0), (456, 456, -1, 0), (457, 457, -2, 0), (459, 459, -1, 0), (460, 460, -2, 0), (462, 476, -1, 2), (477, 477, -79, 0), (479, 495, -1, 2), (498, 498, -1, 0), (499, 499, -2, 0), (501, 501, -1, 0), (505, 543, -1, 2), (547, 563, -1, 2), (572, 572, -1, 0), (575, 576, 10815, 1), (578, 578, -1, 0), (583, 591, -1, 2), (592, 592, 10783, 0), (593, 593, 10780, 0), (594, 594, 10782, 0), (595, 595, -210, 0), (596, 596, -206, 0), (598, 599, -205, 1), (601, 601, -202, 0), (603, 603, -203, 0), (604, 604, 42319, 0), (608, 608, -205, 0), (609, 609, 42315, 0), (611, 611, -207, 0), (612, 612, 42343, 0), (613, 613, 42280, 0), (614, 614, 42308, 0), (616, 616, -209, 0), (617, 617, -211, 0), (618, 618, 42308, 0), (619, 619, 10743, 0), (620, 620, 42305, 0), (623, 623, -211, 0), (625, 625, 10749, 0), (626, 626, -213, 0), (629, 629, -214, 0), (637, 637, 10727, 0), (640, 640, -218, 0), (642, 642, 42307, 0), (643, 643, -218, 0), (647, 647, 42282, 0), (648, 648, -218, 0), (649, 649, -69, 0), (650, 651, -217, 1), (652, 652, -71, 0), (658, 658, -219, 0), (669, 669, 42261, 0), (670, 670, 42258, 0), (837, 837, 84, 0), (881, 883, -1, 2), (887, 887, -1, 0), (891, 893, 130, 1), (940, 940, -38, 0), (941, 943, -37, 1), (945, 961, -32, 1), (962, 962, -31, 0), (963, 971, -32, 1), (972, 972, -64, 0), (973, 974, -63, 1), (976, 976, -62, 0), (977, 977, -57, 0), (981, 981, -47, 0), (982, 982, -54, 0), (983, 983, -8, 0), (985, 1007, -1, 2), (1008, 1008, -86, 0), (1009, 1009, -80, 0), (1010, 1010, 7, 0), (1011, 1011, -116, 0), (1013, 1013, -96, 0), (1016, 1016, -1, 0), (1019, 1019, -1, 0), (1072, 1103, -32, 1), (1104, 1119, -80, 1), (1121, 1153, -1, 2), (1163, 1215, -1, 2), (1218, 1230, -1, 2), (1231, 1231, -15, 0), (1233, 1327, -1, 2), (1377, 1414, -48, 1), (4304, 4346, 3008, 1), (4349, 4351, 3008, 1), (5112, 5117, -8, 1), (7296, 7296, -6254, 0), (7297, 7297, -6253, 0), (7298, 7298, -6244, 0), (7299, 7300, -6242, 1), (7301, 7301, -6243, 0), (7302, 7302, -6236, 0), (7303, 7303, -6181, 0), (7304, 7304, 35266, 0), (7306, 7306, -1, 0), (7545, 7545, 35332, 0), (7549, 7549, 3814, 0), (7566, 7566, 35384, 0), (7681, 7829, -1, 2), (7835, 7835, -59, 0), (7841, 7935, -1, 2), (7936, 7943, 8, 1), (7952, 7957, 8, 1), (7968, 7975, 8, 1), (7984, 7991, 8, 1), (8000, 8005, 8, 1), (8017, 8023, 8, 2), (8032, 8039, 8, 1), (8048, 8049, 74, 1), (8050, 8053, 86, 1), (8054, 8055, 100, 1), (8056, 8057, 128, 1), (8058, 8059, 112, 1), (8060, 8061, 126, 1), (8112, 8113, 8, 1), (8126, 8126, -7205, 0), (8144, 8145, 8, 1), (8160, 8161, 8, 1), (8165, 8165, 7, 0), (8526, 8526, -28, 0), (8560, 8575, -16, 1), (8580, 8580, -1, 0), (9424, 9449, -26, 1), (11312, 11359, -48, 1), (11361, 11361, -1, 0), (11365, 11365, -10795, 0), (11366, 11366, -10792, 0), (11368, 11372, -1, 2), (11379, 11379, -1, 0), (11382, 11382, -1, 0), (11393, 11491, -1, 2), (11500, 11502, -1, 2), (11507, 11507, -1, 0), (11520, 11557, -7264, 1), (11559, 11559, -7264, 0), (11565, 11565, -7264, 0), (42561, 42605, -1, 2), (42625, 42651, -1, 2), (42787, 42799, -1, 2), (42803, 42863, -1, 2), (42874, 42876, -1, 2), (42879, 42887, -1, 2), (42892, 42892, -1, 0), (42897, 42899, -1, 2), (42900, 42900, 48, 0), (42903, 42921, -1, 2), (42933, 42947, -1, 2), (42952, 42954, -1, 2), (42957, 42971, -1, 2), (42998, 42998, -1, 0), (43859, 43859, -928, 0), (43888, 43967, -38864, 1), (65345, 65370, -32, 1), (66600, 66639, -40, 1), (66776, 66811, -40, 1), (66967, 66977, -39, 1), (66979, 66993, -39, 1), (66995, 67001, -39, 1), (67003, 67004, -39, 1), (68800, 68850, -64, 1), (68976, 68997, -32, 1), (71872, 71903, -32, 1), (93792, 93823, -32, 1), (93883, 93907, -27, 1), (125218, 125251, -34, 1)]
const UPM: seq<(int, seq<int>)> := [(223, [83, 83]), (329, [700, 78]), (496, [74, 780]), (912, [921, 776, 769]), (944, [933, 776, 769]), (1415, [1333, 1362]), (7830, [72, 817]), (7831, [84, 776]), (7832, [87, 778]), (7833, [89, 778]), (7834, [65, 702]), (8016, [933, 787]), (8018, [933, 787, 768]), (8020, [933, 787, 769]), (8022, [933, 787, 834]), (8064, [7944, 921]), (8065, [7945, 921]), (8066, [7946, 921]), (8067, [7947, 921]), (8068, [7948, 921]), (8069, [7949, 921]), (8070, [7950, 921]), (8071, [7951, 921]), (8072, [7944, 921]), (8073, [7945, 921]), (8074, [7946, 921]), (8075, [7947, 921]), (8076, [7948, 921]), (8077, [7949, 921]), (8078, [7950, 921]), (8079, [7951, 921]), (8080, [7976, 921]), (8081, [7977, 921]), (8082, [7978, 921]), (8083, [7979, 921]), (8084, [7980, 921]), (8085, [7981, 921]), (8086, [7982, 921]), (8087, [7983, 921]), (8088, [7976, 921]), (8089, [7977, 921]), (8090, [7978, 921]), (8091, [7979, 921]), (8092, [7980, 921]), (8093, [7981, 921]), (8094, [7982, 921]), (8095, [7983, 921]), (8096, [8040, 921]), (8097, [8041, 921]), (8098, [8042, 921]), (8099, [8043, 921]), (8100, [8044, 921]), (8101, [8045, 921]), (8102, [8046, 921]), (8103, [8047, 921]), (8104, [8040, 921]), (8105, [8041, 921]), (8106, [8042, 921]), (8107, [8043, 921]), (8108, [8044, 921]), (8109, [8045, 921]), (8110, [8046, 921]), (8111, [8047, 921]), (8114, [8122, 921]), (8115, [913, 921]), (8116, [902, 921]), (8118, [913, 834]), (8119, [913, 834, 921]), (8124, [913, 921]), (8130, [8138, 921]), (8131, [919, 921]), (8132, [905, 921]), (8134, [919, 834]), (8135, [919, 834, 921]), (8140, [919, 921]), (8146, [921, 776, 768]), (8147, [921, 776, 769]), (8150, [921, 834]), (8151, [921, 776, 834]), (8162, [933, 776, 768]), (8163, [933, 776, 769]), (8164, [929, 787]), (8166, [933, 834]), (8167, [933, 776, 834]), (8178, [8186, 921]), (8179, [937, 921]), (8180, [911, 921]), (8182, [937, 834]), (8183, [937, 834, 921]), (8188, [937, 921]), (64256, [70, 70]), (64257, [70, 73]), (64258, [70, 76]), (64259, [70, 70, 73]), (64260, [70, 70, 76]), (64261, [83, 84]), (64262, [83, 84]), (64275, [1348, 1350]), (64276, [1348, 1333]), (64277, [1348, 1339]), (64278, [1358, 1350]), (64279, [1348, 1341])]

// ---------------------------------------------------------------- witness lemmas

// A payload format indicator alone parses as one object with ID 0, length 2 and value 01.
lemma WitnessParse()
  ensures SParse(U("000201"), []).objs == [Obj(0, U("00"), 2, U("01"), 0)] && !SParse(U("000201"), []).err && SParse(U("000201"), []).count == 1
{
  assert U("000201")[..2] == U("00") && U("000201")[4..6] == U("01");
}

// The lower percentage limit is exact: 0.01 is in range and 0.009 is not; the GUID comparison ignores ASCII case.
lemma WitnessLimits()
  ensures PctInRange(U("0.01")) && !PctInRange(U("0.009"))
  ensures Lower(U("BR.Gov.BCB.pix")) == U("br.gov.bcb.pix")
{
  reveal PctInRange(); reveal Lower();
  assert IndexOf(U("0.009"), 46) == 1 && IndexOf(U("0.01"), 46) == 1;
  assert U("0.009")[..1] + U("0.009")[2..] == [48, 48, 48, 57];
  assert U("0.01")[..1] + U("0.01")[2..] == [48, 48, 49];
  assert [48, 48, 48, 57][..3] == [48, 48, 48] && [48, 48, 48][..2] == [48, 48] && [48, 48][..1] == [48] && [48][..0] == [];
  assert [48, 48, 49][..2] == [48, 48];
  assert DigVal([48]) == 0 && DigVal([48, 48]) == 0 && DigVal([48, 48, 48]) == 0 && DigVal([48, 48, 48, 57]) == 9 && DigVal([48, 48, 49]) == 1;
}
