// Model of compute() for art-466-dora-roi-builder (output_payload only).
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)
// A text that the kernel writes as null when it is empty.
datatype OS = SNull | SText(t: seq<int>)
datatype Chk = Lei | Ref | Mand
datatype RT = REntity | RProvider | RFunction | RContract
// flag: the compliance flag the kernel pushes when this finding fails (not part of the output).
datatype Finding = Finding(rt: RT, rid: seq<int>, chk: Chk, pass: bool, msg: seq<int>, flag: seq<int>)
datatype Prov = Prov(id: seq<int>, name: seq<int>, lei: OS, country: OS, stype: OS)
datatype Fn = Fn(id: seq<int>, pid: OS, name: seq<int>, critical: bool, ftype: OS)
datatype Ct = Ct(id: seq<int>, fid: OS, pid: OS, cref: seq<int>, start: seq<int>, end: OS, law: seq<int>)
datatype Out = Out(ename: OS, elei: OS, provs: seq<Prov>, fns: seq<Fn>, cts: seq<Ct>, findings: seq<Finding>,
  leiP: int, leiF: int, refP: int, refF: int, manP: int, manF: int, overall: bool, flags: seq<seq<int>>)

opaque function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---------------- text primitives ----------------
predicate IsWS(c: int) { c in {9, 10, 11, 12, 13, 32, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279} }
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWS(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWS(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
opaque function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

// Unicode upper-case mapping used by toUpperCase, as data, checked against JavaScript for every code point:
// (first, last, step, shift) runs of one-code-point results, and the code points whose upper case is longer.
const UPPER_RUNS: seq<(int, int, int, int)> := [(181, 181, 1, 743), (224, 246, 1, -32), (248, 254, 1, -32), (255, 255, 1, 121), (257, 303, 2, -1), (305, 305, 1, -232), (307, 311, 2, -1), (314, 328, 2, -1), (331, 375, 2, -1), (378, 382, 2, -1), (383, 383, 1, -300), (384, 384, 1, 195), (387, 389, 2, -1), (392, 392, 1, -1), (396, 396, 1, -1), (402, 402, 1, -1), (405, 405, 1, 97), (409, 409, 1, -1), (410, 410, 1, 163), (411, 411, 1, 42561), (414, 414, 1, 130), (417, 421, 2, -1), (424, 424, 1, -1), (429, 429, 1, -1), (432, 432, 1, -1), (436, 438, 2, -1), (441, 441, 1, -1), (445, 445, 1, -1), (447, 447, 1, 56), (453, 453, 1, -1), (454, 454, 1, -2), (456, 456, 1, -1), (457, 457, 1, -2), (459, 459, 1, -1), (460, 460, 1, -2), (462, 476, 2, -1), (477, 477, 1, -79), (479, 495, 2, -1), (498, 498, 1, -1), (499, 499, 1, -2), (501, 501, 1, -1), (505, 543, 2, -1), (547, 563, 2, -1), (572, 572, 1, -1), (575, 576, 1, 10815), (578, 578, 1, -1), (583, 591, 2, -1), (592, 592, 1, 10783), (593, 593, 1, 10780), (594, 594, 1, 10782), (595, 595, 1, -210), (596, 596, 1, -206), (598, 599, 1, -205), (601, 601, 1, -202), (603, 603, 1, -203), (604, 604, 1, 42319), (608, 608, 1, -205), (609, 609, 1, 42315), (611, 611, 1, -207), (612, 612, 1, 42343), (613, 613, 1, 42280), (614, 614, 1, 42308), (616, 616, 1, -209), (617, 617, 1, -211), (618, 618, 1, 42308), (619, 619, 1, 10743), (620, 620, 1, 42305), (623, 623, 1, -211), (625, 625, 1, 10749), (626, 626, 1, -213), (629, 629, 1, -214), (637, 637, 1, 10727), (640, 640, 1, -218), (642, 642, 1, 42307), (643, 643, 1, -218), (647, 647, 1, 42282), (648, 648, 1, -218), (649, 649, 1, -69), (650, 651, 1, -217), (652, 652, 1, -71), (658, 658, 1, -219), (669, 669, 1, 42261), (670, 670, 1, 42258), (837, 837, 1, 84), (881, 883, 2, -1), (887, 887, 1, -1), (891, 893, 1, 130), (940, 940, 1, -38), (941, 943, 1, -37), (945, 961, 1, -32), (962, 962, 1, -31), (963, 971, 1, -32), (972, 972, 1, -64), (973, 974, 1, -63), (976, 976, 1, -62), (977, 977, 1, -57), (981, 981, 1, -47), (982, 982, 1, -54), (983, 983, 1, -8), (985, 1007, 2, -1), (1008, 1008, 1, -86), (1009, 1009, 1, -80), (1010, 1010, 1, 7), (1011, 1011, 1, -116), (1013, 1013, 1, -96), (1016, 1016, 1, -1), (1019, 1019, 1, -1), (1072, 1103, 1, -32), (1104, 1119, 1, -80), (1121, 1153, 2, -1), (1163, 1215, 2, -1), (1218, 1230, 2, -1), (1231, 1231, 1, -15), (1233, 1327, 2, -1), (1377, 1414, 1, -48), (4304, 4346, 1, 3008), (4349, 4351, 1, 3008), (5112, 5117, 1, -8), (7296, 7296, 1, -6254), (7297, 7297, 1, -6253), (7298, 7298, 1, -6244), (7299, 7300, 1, -6242), (7301, 7301, 1, -6243), (7302, 7302, 1, -6236), (7303, 7303, 1, -6181), (7304, 7304, 1, 35266), (7306, 7306, 1, -1), (7545, 7545, 1, 35332), (7549, 7549, 1, 3814), (7566, 7566, 1, 35384), (7681, 7829, 2, -1), (7835, 7835, 1, -59), (7841, 7935, 2, -1), (7936, 7943, 1, 8), (7952, 7957, 1, 8), (7968, 7975, 1, 8), (7984, 7991, 1, 8), (8000, 8005, 1, 8), (8017, 8023, 2, 8), (8032, 8039, 1, 8), (8048, 8049, 1, 74), (8050, 8053, 1, 86), (8054, 8055, 1, 100), (8056, 8057, 1, 128), (8058, 8059, 1, 112), (8060, 8061, 1, 126), (8112, 8113, 1, 8), (8126, 8126, 1, -7205), (8144, 8145, 1, 8), (8160, 8161, 1, 8), (8165, 8165, 1, 7), (8526, 8526, 1, -28), (8560, 8575, 1, -16), (8580, 8580, 1, -1), (9424, 9449, 1, -26), (11312, 11359, 1, -48), (11361, 11361, 1, -1), (11365, 11365, 1, -10795), (11366, 11366, 1, -10792), (11368, 11372, 2, -1), (11379, 11379, 1, -1), (11382, 11382, 1, -1), (11393, 11491, 2, -1), (11500, 11502, 2, -1), (11507, 11507, 1, -1), (11520, 11557, 1, -7264), (11559, 11559, 1, -7264), (11565, 11565, 1, -7264), (42561, 42605, 2, -1), (42625, 42651, 2, -1), (42787, 42799, 2, -1), (42803, 42863, 2, -1), (42874, 42876, 2, -1), (42879, 42887, 2, -1), (42892, 42892, 1, -1), (42897, 42899, 2, -1), (42900, 42900, 1, 48), (42903, 42921, 2, -1), (42933, 42947, 2, -1), (42952, 42954, 2, -1), (42957, 42971, 2, -1), (42998, 42998, 1, -1), (43859, 43859, 1, -928), (43888, 43967, 1, -38864), (65345, 65370, 1, -32), (66600, 66639, 1, -40), (66776, 66811, 1, -40), (66967, 66977, 1, -39), (66979, 66993, 1, -39), (66995, 67001, 1, -39), (67003, 67004, 1, -39), (68800, 68850, 1, -64), (68976, 68997, 1, -32), (71872, 71903, 1, -32), (93792, 93823, 1, -32), (93883, 93907, 1, -27), (125218, 125251, 1, -34)]
const UPPER_MULTI: seq<(int, seq<int>)> := [(223, [83, 83]), (329, [700, 78]), (496, [74, 780]), (912, [921, 776, 769]), (944, [933, 776, 769]), (1415, [1333, 1362]), (7830, [72, 817]), (7831, [84, 776]), (7832, [87, 778]), (7833, [89, 778]), (7834, [65, 702]), (8016, [933, 787]), (8018, [933, 787, 768]), (8020, [933, 787, 769]), (8022, [933, 787, 834]), (8064, [7944, 921]), (8065, [7945, 921]), (8066, [7946, 921]), (8067, [7947, 921]), (8068, [7948, 921]), (8069, [7949, 921]), (8070, [7950, 921]), (8071, [7951, 921]), (8072, [7944, 921]), (8073, [7945, 921]), (8074, [7946, 921]), (8075, [7947, 921]), (8076, [7948, 921]), (8077, [7949, 921]), (8078, [7950, 921]), (8079, [7951, 921]), (8080, [7976, 921]), (8081, [7977, 921]), (8082, [7978, 921]), (8083, [7979, 921]), (8084, [7980, 921]), (8085, [7981, 921]), (8086, [7982, 921]), (8087, [7983, 921]), (8088, [7976, 921]), (8089, [7977, 921]), (8090, [7978, 921]), (8091, [7979, 921]), (8092, [7980, 921]), (8093, [7981, 921]), (8094, [7982, 921]), (8095, [7983, 921]), (8096, [8040, 921]), (8097, [8041, 921]), (8098, [8042, 921]), (8099, [8043, 921]), (8100, [8044, 921]), (8101, [8045, 921]), (8102, [8046, 921]), (8103, [8047, 921]), (8104, [8040, 921]), (8105, [8041, 921]), (8106, [8042, 921]), (8107, [8043, 921]), (8108, [8044, 921]), (8109, [8045, 921]), (8110, [8046, 921]), (8111, [8047, 921]), (8114, [8122, 921]), (8115, [913, 921]), (8116, [902, 921]), (8118, [913, 834]), (8119, [913, 834, 921]), (8124, [913, 921]), (8130, [8138, 921]), (8131, [919, 921]), (8132, [905, 921]), (8134, [919, 834]), (8135, [919, 834, 921]), (8140, [919, 921]), (8146, [921, 776, 768]), (8147, [921, 776, 769]), (8150, [921, 834]), (8151, [921, 776, 834]), (8162, [933, 776, 768]), (8163, [933, 776, 769]), (8164, [929, 787]), (8166, [933, 834]), (8167, [933, 776, 834]), (8178, [8186, 921]), (8179, [937, 921]), (8180, [911, 921]), (8182, [937, 834]), (8183, [937, 834, 921]), (8188, [937, 921]), (64256, [70, 70]), (64257, [70, 73]), (64258, [70, 76]), (64259, [70, 70, 73]), (64260, [70, 70, 76]), (64261, [83, 84]), (64262, [83, 84]), (64275, [1348, 1350]), (64276, [1348, 1333]), (64277, [1348, 1339]), (64278, [1358, 1350]), (64279, [1348, 1341])]
function UpRun(cp: int, t: seq<(int, int, int, int)>): seq<int> decreases |t|
{ if |t| == 0 then [cp] else if t[0].0 <= cp <= t[0].1 && t[0].2 > 0 && (cp - t[0].0) % t[0].2 == 0 then [cp + t[0].3] else UpRun(cp, t[1..]) }
function UpMulti(cp: int, m: seq<(int, seq<int>)>): Opt<seq<int>> decreases |m|
{ if |m| == 0 then None else if m[0].0 == cp then Some(m[0].1) else UpMulti(cp, m[1..]) }
function UpperCp(cp: int): seq<int>
{
  if 97 <= cp <= 122 then [cp - 32] else if cp < 181 then [cp]
  else match UpMulti(cp, UPPER_MULTI) { case Some(r) => r case None => UpRun(cp, UPPER_RUNS) }
}
function Utf16(cp: int): seq<int> { if cp < 0x10000 then [cp] else [0xD800 + (cp - 0x10000) / 1024, 0xDC00 + (cp - 0x10000) % 1024] }
function Flat(cps: seq<int>): seq<int> decreases |cps| { if |cps| == 0 then [] else Utf16(cps[0]) + Flat(cps[1..]) }
// String.prototype.toUpperCase on code units: a surrogate pair is one code point, a lone surrogate stays.
opaque function Upper(s: seq<int>): seq<int> decreases |s|
{
  if |s| == 0 then []
  else if |s| >= 2 && 0xD800 <= s[0] <= 0xDBFF && 0xDC00 <= s[1] <= 0xDFFF then Flat(UpperCp((s[0] - 0xD800) * 1024 + (s[1] - 0xDC00) + 0x10000)) + Upper(s[2..])
  else if 0xD800 <= s[0] <= 0xDFFF then [s[0]] + Upper(s[1..])
  else Flat(UpperCp(s[0])) + Upper(s[1..])
}
function Dec(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Dec(n / 10) + [48 + n % 10] }
function Join(xs: seq<seq<int>>): seq<int> decreases |xs| { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + U(", ") + Join(xs[1..]) }
function Q(s: seq<int>): seq<int> { [34] + s + [34] }

// ---------------- JSON access ----------------
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function Field(v: J, k: seq<int>): Opt<J> { if v.JObj? then Get(v.o, k) else None }
// pp = pp || {}; a value that is not an object has none of the members read.
function Fld(pp: Opt<J>, k: seq<int>): Opt<J> { if pp.Some? then Field(pp.v, k) else None }
function FldO(v: Opt<J>, k: seq<int>): Opt<J> { if v.Some? then Field(v.v, k) else None }
function Arr(j: Opt<J>): seq<J> { if j.Some? && j.v.JArr? then j.v.a else [] }
// safeStr
function SS(j: Opt<J>): seq<int> { if j.Some? && j.v.JStr? then Trim(j.v.s) else [] }
function OrNull(s: seq<int>): OS { if |s| == 0 then SNull else SText(s) }
function Raw(o: OS): seq<int> { if o.SText? then o.t else [] }

// ---------------- LEI check (ISO 17442 shape, ISO 7064 mod 97-10) ----------------
datatype LR = LNone | LBad(e: seq<int>) | LOk
predicate AZ09(c: int) { 48 <= c <= 57 || 65 <= c <= 90 }
predicate LeiShape(t: seq<int>) { |t| == 20 && forall i | 0 <= i < |t| :: AZ09(t[i]) }
function DigitsOf(c: int): seq<nat> { if 48 <= c <= 57 then [c - 48] else if 65 <= c <= 90 then [(c - 55) / 10, (c - 55) % 10] else [] }
function Digits(t: seq<int>): seq<nat> decreases |t| { if |t| == 0 then [] else DigitsOf(t[0]) + Digits(t[1..]) }
function Mod97(ds: seq<nat>, r: nat): nat decreases |ds| { if |ds| == 0 then r else Mod97(ds[1..], (r * 10 + ds[0]) % 97) }
opaque function Validate(x: seq<int>): LR
{
  var clean := Upper(Trim(x));
  if |clean| == 0 then LNone
  else if !LeiShape(clean) then LBad(U("LEI must be exactly 20 alphanumeric characters (ISO 17442 format). Got ") + Dec(|clean|) + U(" chars."))
  else var rem := Mod97(Digits(clean), 0);
    if rem != 1 then LBad(U("ISO 17442 mod-97 check failed (remainder ") + Dec(rem) + U(", expected 1). LEI has invalid check digits.")) else LOk
}

const MF := U("MANDATORY_FIELD_MISSING")
const LF := U("LEI_INVALID")
const DF := U("DANGLING_FUNCTION_REFERENCE")
const DC := U("DANGLING_CONTRACT_REFERENCE")
const MM := U("CONTRACT_FUNCTION_PROVIDER_MISMATCH")
const LEI_OK := U(" LEI passes ISO 17442 format + mod-97 check.")

// checkMandatory: a field is missing when it is empty after trim().
function Miss(names: seq<seq<int>>, vals: seq<seq<int>>): seq<seq<int>> requires |names| == |vals| decreases |names|
{ if |names| == 0 then [] else (if |Trim(vals[0])| == 0 then [names[0]] else []) + Miss(names[1..], vals[1..]) }

// ---------------- entity ----------------
opaque function EntF(name: seq<int>, lei: seq<int>): seq<Finding>
{
  var miss := Miss([U("entity_name"), U("entity_lei")], [name, lei]);
  var v := Validate(lei);
  [Finding(REntity, U("entity"), Mand, |miss| == 0, if |miss| == 0 then U("Entity mandatory fields present.") else U("Entity missing: ") + Join(miss) + U("."), MF),
   Finding(REntity, U("entity"), Lei, v.LOk?, if v.LOk? then U("Entity") + LEI_OK else if v.LBad? then U("Entity LEI invalid: ") + v.e else U("Entity LEI not provided."), LF)]
}

// ---------------- providers ----------------
function ProvO(p: J, i: nat): Prov
{
  var id := SS(Field(p, U("provider_id")));
  Prov(if |id| > 0 then id else U("provider-") + Dec(i), SS(Field(p, U("name"))), OrNull(Upper(SS(Field(p, U("lei"))))),
    OrNull(SS(Field(p, U("country")))), OrNull(SS(Field(p, U("service_type")))))
}
opaque function ProvF(o: Prov): seq<Finding>
{
  var miss := Miss([U("provider_id"), U("name"), U("lei")], [o.id, o.name, Raw(o.lei)]);
  var v := Validate(Raw(o.lei));
  [Finding(RProvider, o.id, Mand, |miss| == 0, if |miss| == 0 then U("Provider mandatory fields present.") else U("Provider ") + o.id + U(" missing: ") + Join(miss) + U("."), MF),
   Finding(RProvider, o.id, Lei, v.LOk?, if v.LOk? then U("Provider ") + o.id + LEI_OK else U("Provider ") + o.id + U(" LEI invalid: ") + (if v.LBad? then v.e else U("Not provided")) + U("."), LF)]
}

// ---------------- functions ----------------
function FnO(f: J, i: nat): Fn
{
  var id := SS(Field(f, U("function_id")));
  Fn(if |id| > 0 then id else U("function-") + Dec(i), OrNull(SS(Field(f, U("provider_id")))), SS(Field(f, U("name"))),
    Field(f, U("critical")) == Some(JBool(true)), OrNull(SS(Field(f, U("function_type")))))
}
opaque function FnF(o: Fn, pids: seq<seq<int>>): seq<Finding>
{
  var pid := Raw(o.pid);
  var miss := Miss([U("function_id"), U("provider_id"), U("name")], [o.id, pid, o.name]);
  var res := pid != [] && pid in pids;
  [Finding(RFunction, o.id, Mand, |miss| == 0, if |miss| == 0 then U("Function mandatory fields present.") else U("Function ") + o.id + U(" missing: ") + Join(miss) + U("."), MF),
   Finding(RFunction, o.id, Ref, res, if res then U("Function ") + o.id + U(" provider_id resolves.") else U("Function ") + o.id + U(" provider_id ") + Q(pid) + U(" does not resolve to a declared provider."), DF)]
}

// ---------------- contracts ----------------
function CtO(c: J, i: nat): Ct
{
  var id := SS(Field(c, U("contract_id")));
  Ct(if |id| > 0 then id else U("contract-") + Dec(i), OrNull(SS(Field(c, U("function_id")))), OrNull(SS(Field(c, U("provider_id")))),
    SS(Field(c, U("contract_reference"))), SS(Field(c, U("start_date"))), OrNull(SS(Field(c, U("end_date")))), SS(Field(c, U("governing_law"))))
}
// functionProviderById.get: the provider_id of the last function with this id.
function LastPid(fns: seq<Fn>, id: seq<int>): seq<int> decreases |fns|
{ if |fns| == 0 then [] else if fns[|fns| - 1].id == id then Raw(fns[|fns| - 1].pid) else LastPid(fns[..|fns| - 1], id) }
opaque function CtF(o: Ct, pids: seq<seq<int>>, fids: seq<seq<int>>, fns: seq<Fn>): seq<Finding>
{
  var fid := Raw(o.fid); var pid := Raw(o.pid);
  var miss := Miss([U("contract_id"), U("function_id"), U("provider_id"), U("contract_reference"), U("start_date"), U("governing_law")], [o.id, fid, pid, o.cref, o.start, o.law]);
  var fres := fid != [] && fid in fids;
  var pres := pid != [] && pid in pids;
  var pre := U("Contract ") + o.id;
  [Finding(RContract, o.id, Mand, |miss| == 0, if |miss| == 0 then U("Contract mandatory fields present.") else pre + U(" missing: ") + Join(miss) + U("."), MF),
   Finding(RContract, o.id, Ref, fres, if fres then pre + U(" function_id resolves.") else pre + U(" function_id ") + Q(fid) + U(" does not resolve to a declared function."), DC),
   Finding(RContract, o.id, Ref, pres, if pres then pre + U(" provider_id resolves.") else pre + U(" provider_id ") + Q(pid) + U(" does not resolve to a declared provider."), DC)]
  + (if fres && pres then
      var linked := LastPid(fns, fid);
      [Finding(RContract, o.id, Ref, linked == pid, if linked == pid then pre + U(" provider_id agrees with function ") + fid + U("'s provider.")
        else pre + U(" declares provider_id ") + Q(pid) + U(" but its function ") + fid + U(" links to provider ") + Q(linked) + U("."), MM)]
    else [])
}

// ---------------- assembly ----------------
function FlatF(ss: seq<seq<Finding>>): seq<Finding> decreases |ss| { if |ss| == 0 then [] else FlatF(ss[..|ss| - 1]) + ss[|ss| - 1] }
opaque function Cnt(fs: seq<Finding>, c: Chk, p: bool): nat decreases |fs| { if |fs| == 0 then 0 else (if fs[0].chk == c && fs[0].pass == p then 1 else 0) + Cnt(fs[1..], c, p) }
function RawFlags(fs: seq<Finding>): seq<seq<int>> decreases |fs| { if |fs| == 0 then [] else (if fs[0].pass then [] else [fs[0].flag]) + RawFlags(fs[1..]) }
function Dedup(s: seq<seq<int>>, acc: seq<seq<int>>): seq<seq<int>> decreases |s| { if |s| == 0 then acc else Dedup(s[1..], if s[0] in acc then acc else acc + [s[0]]) }
predicate AllPass(fs: seq<Finding>) { forall i | 0 <= i < |fs| :: fs[i].pass }

const ENTITY_COUNT := 1
const TABLE_VERSION := U("DORA-ROI-TEMPLATES-STRUCTURAL-2027")
const TABLE_SOURCE := U("DORA (EU) 2022/2554 Art. 28/30 (Register of Information); Commission Implementing Regulation (EU) 2024/2956 (OJ L, 2024/2956, 2.12.2024) on standard templates for the register of information, as corrected by OJ L, 2025/90725, 19.9.2025 (in force, no amending act on EUR-Lex as of 2026-11-25); ISO 17442 (2020) + ISO 7064 (2003) Mod 97-10 for LEI check-digit validation.")
const NOTE := U("Form-shaped internal representation of the DORA Register of Information core template relationships (entity / ICT third-party providers / functions / contractual arrangements), OIM-report-model-shaped. This kernel does NOT emit xBRL-CSV (the RoI's official submission format); it validates LEI format, referential integrity across templates, and mandatory-field completeness only. Criticality designation of functions/providers is a caller-supplied input, not computed here, and is not an approval or sign-off record.")
function PidsF(provs: seq<Prov>): seq<seq<int>> { seq(|provs|, i requires 0 <= i < |provs| => provs[i].id) }
function FidsF(fns: seq<Fn>): seq<seq<int>> { seq(|fns|, i requires 0 <= i < |fns| => fns[i].id) }
function PSf(provs: seq<Prov>): seq<seq<Finding>> { seq(|provs|, i requires 0 <= i < |provs| => ProvF(provs[i])) }
function FSf(fns: seq<Fn>, pids: seq<seq<int>>): seq<seq<Finding>> { seq(|fns|, k requires 0 <= k < |fns| => FnF(fns[k], pids)) }
function CSf(cts: seq<Ct>, pids: seq<seq<int>>, fids: seq<seq<int>>, fns: seq<Fn>): seq<seq<Finding>> { seq(|cts|, k requires 0 <= k < |cts| => CtF(cts[k], pids, fids, fns)) }
// The findings in the kernel's order: entity, each provider, each function, each contract.
function AllF(en: OS, el: OS, provs: seq<Prov>, fns: seq<Fn>, cts: seq<Ct>): seq<Finding>
{ EntF(Raw(en), Raw(el)) + FlatF(PSf(provs)) + FlatF(FSf(fns, PidsF(provs))) + FlatF(CSf(cts, PidsF(provs), FidsF(fns), fns)) }

function InP(pp: Opt<J>): seq<J> { Arr(Fld(pp, U("providers"))) }
function InF(pp: Opt<J>): seq<J> { Arr(Fld(pp, U("functions"))) }
function InC(pp: Opt<J>): seq<J> { Arr(Fld(pp, U("contracts"))) }

opaque function Compute(pp: Opt<J>): Out
{
  var ent := Fld(pp, U("entity"));
  var en := OrNull(SS(FldO(ent, U("entity_name"))));
  var el := OrNull(Upper(SS(FldO(ent, U("entity_lei")))));
  var P := InP(pp); var F := InF(pp); var C := InC(pp);
  var provs := seq(|P|, i requires 0 <= i < |P| => ProvO(P[i], i));
  var fns := seq(|F|, k requires 0 <= k < |F| => FnO(F[k], k));
  var cts := seq(|C|, k requires 0 <= k < |C| => CtO(C[k], k));
  var fs := AllF(en, el, provs, fns, cts);
  Out(en, el, provs, fns, cts, fs, Cnt(fs, Lei, true), Cnt(fs, Lei, false), Cnt(fs, Ref, true), Cnt(fs, Ref, false), Cnt(fs, Mand, true), Cnt(fs, Mand, false),
    AllPass(fs), Dedup(RawFlags(fs), []))
}

// ---------------- specification helpers ----------------
ghost function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
// The value of a digit string as one number.
opaque ghost function NumVal(ds: seq<nat>): nat decreases |ds| { if |ds| == 0 then 0 else ds[0] * Pow10(|ds| - 1) + NumVal(ds[1..]) }
opaque ghost predicate SpecLei(t: seq<int>) { LeiShape(t) && NumVal(Digits(t)) % 97 == 1 }
opaque ghost predicate Blank(t: seq<int>) { forall i | 0 <= i < |t| :: IsWS(t[i]) }
opaque ghost predicate HasProv(o: Out, id: seq<int>) { exists j | 0 <= j < |o.provs| :: o.provs[j].id == id }
opaque ghost predicate HasFn(o: Out, id: seq<int>) { exists j | 0 <= j < |o.fns| :: o.fns[j].id == id }
opaque ghost predicate FRes(o: Out, k: int) { 0 <= k < |o.cts| && o.cts[k].fid.SText? && HasFn(o, o.cts[k].fid.t) }
opaque ghost predicate PRes(o: Out, k: int) { 0 <= k < |o.cts| && o.cts[k].pid.SText? && HasProv(o, o.cts[k].pid.t) }
// Where contract k's findings start: three each, four when both of its references resolve.
opaque ghost function CtStart(o: Out, k: nat): int requires k <= |o.cts| { if k == 0 then 2 + 2 * |o.provs| + 2 * |o.fns| else CtStart(o, k - 1) + 3 + (if FRes(o, k - 1) && PRes(o, k - 1) then 1 else 0) }
opaque ghost predicate LastFn(o: Out, j: int, id: seq<int>) { 0 <= j < |o.fns| && o.fns[j].id == id && forall m | j < m < |o.fns| :: o.fns[m].id != id }
opaque ghost function At(fs: seq<Finding>, i: int): Finding { if 0 <= i < |fs| then fs[i] else Finding(REntity, [], Lei, false, [], []) }
opaque ghost function FirstFail(fs: seq<Finding>, t: seq<int>): nat decreases |fs| { if |fs| == 0 then 0 else if !fs[0].pass && fs[0].flag == t then 0 else 1 + FirstFail(fs[1..], t) }
ghost function EntIn(pp: Opt<J>, k: string): Opt<J> { FldO(Fld(pp, U("entity")), U(k)) }
opaque ghost function Clean(t: OS): seq<int> { Upper(Trim(Raw(t))) }
opaque ghost function ModMsg(rem: nat): seq<int> { U("ISO 17442 mod-97 check failed (remainder ") + Dec(rem) + U(", expected 1). LEI has invalid check digits.") }
ghost predicate NN(t: OS) { t.SText? ==> t.t != [] }
// ---------------- lemmas: text ----------------
lemma BlankTail(s: seq<int>) requires |s| > 0 ensures Blank(s) <==> IsWS(s[0]) && Blank(s[1..]) { reveal Blank(); assert forall i | 1 <= i < |s| :: s[i] == s[1..][i - 1]; }
lemma BlankInit(s: seq<int>) requires |s| > 0 ensures Blank(s) <==> IsWS(s[|s| - 1]) && Blank(s[..|s| - 1]) { reveal Blank(); assert forall i | 0 <= i < |s| - 1 :: s[i] == s[..|s| - 1][i]; }
lemma TrimLL(s: seq<int>) ensures (TrimL(s) == [] <==> Blank(s)) && (TrimL(s) != [] ==> !IsWS(TrimL(s)[0])) decreases |s|
{ reveal Blank(); if |s| > 0 { BlankTail(s); if IsWS(s[0]) { TrimLL(s[1..]); } } }
lemma TrimRL(s: seq<int>) ensures TrimR(s) == [] <==> Blank(s) decreases |s|
{ reveal Blank(); if |s| > 0 { BlankInit(s); if IsWS(s[|s| - 1]) { TrimRL(s[..|s| - 1]); } } }
lemma TrimBlank(s: seq<int>) ensures |Trim(s)| == 0 <==> Blank(s)
{ reveal Trim(); reveal Blank(); TrimLL(s); TrimRL(TrimL(s)); if TrimL(s) != [] { assert !Blank(TrimL(s)); } }
lemma MissEmpty(names: seq<seq<int>>, vals: seq<seq<int>>) requires |names| == |vals|
  ensures |Miss(names, vals)| == 0 <==> forall i | 0 <= i < |vals| :: !Blank(vals[i]) decreases |names|
{
  if |names| > 0 {
    MissEmpty(names[1..], vals[1..]); TrimBlank(vals[0]);
    assert forall i | 1 <= i < |vals| :: vals[i] == vals[1..][i - 1];
  }
}

lemma NB3(vs: seq<seq<int>>) requires |vs| == 3 ensures (forall i | 0 <= i < |vs| :: !Blank(vs[i])) <==> !Blank(vs[0]) && !Blank(vs[1]) && !Blank(vs[2])
{ if !Blank(vs[0]) && !Blank(vs[1]) && !Blank(vs[2]) { forall i | 0 <= i < |vs| ensures !Blank(vs[i]) { if i == 0 { } else if i == 1 { } else { } } } }
lemma NB6(vs: seq<seq<int>>) requires |vs| == 6 ensures (forall i | 0 <= i < |vs| :: !Blank(vs[i])) <==> !Blank(vs[0]) && !Blank(vs[1]) && !Blank(vs[2]) && !Blank(vs[3]) && !Blank(vs[4]) && !Blank(vs[5])
{ if !Blank(vs[0]) && !Blank(vs[1]) && !Blank(vs[2]) && !Blank(vs[3]) && !Blank(vs[4]) && !Blank(vs[5]) { forall i | 0 <= i < |vs| ensures !Blank(vs[i]) { if i == 0 { } else if i == 1 { } else if i == 2 { } else if i == 3 { } else if i == 4 { } else { } } } }

// ---------------- lemmas: mod 97 ----------------
lemma ModAdd(a: int, b: int) ensures (a + 97 * b) % 97 == a % 97 {}
lemma ModMul(x: nat, y: nat, z: nat) ensures ((x % 97) * y + z) % 97 == (x * y + z) % 97
{
  var q := x / 97; var m := x % 97;
  assert x * y == 97 * (q * y) + m * y by { assert x == 97 * q + m; }
  ModAdd(m * y + z, q * y);
}
lemma Mod97L(ds: seq<nat>, r: nat) requires r < 97 ensures Mod97(ds, r) == (r * Pow10(|ds|) + NumVal(ds)) % 97 decreases |ds|
{ reveal NumVal();
  if |ds| > 0 {
    var p := Pow10(|ds| - 1);
    Mod97L(ds[1..], (r * 10 + ds[0]) % 97);
    ModMul(r * 10 + ds[0], p, NumVal(ds[1..]));
    assert (r * 10 + ds[0]) * p == r * (10 * p) + ds[0] * p;
  }
}
lemma ValL(x: seq<int>)
  ensures (Validate(x).LOk? <==> SpecLei(Upper(Trim(x))))
  ensures LeiShape(Upper(Trim(x))) && !Validate(x).LOk? ==> Validate(x) == LBad(ModMsg(NumVal(Digits(Upper(Trim(x)))) % 97))
{ reveal Validate(), ModMsg(), SpecLei(); Mod97L(Digits(Upper(Trim(x))), 0); }

// ---------------- lemmas: counts and flattening ----------------
ghost function S(fs: seq<Finding>, c: Chk): nat { Cnt(fs, c, true) + Cnt(fs, c, false) }
lemma CntCat(a: seq<Finding>, b: seq<Finding>, c: Chk, p: bool) ensures Cnt(a + b, c, p) == Cnt(a, c, p) + Cnt(b, c, p) decreases |a|
{ reveal Cnt(); if |a| == 0 { assert a + b == b; } else { assert (a + b)[1..] == a[1..] + b; CntCat(a[1..], b, c, p); } }
lemma SCat(a: seq<Finding>, b: seq<Finding>, c: Chk) ensures S(a + b, c) == S(a, c) + S(b, c) { CntCat(a, b, c, true); CntCat(a, b, c, false); }
lemma S1(x: Finding, c: Chk) ensures S([x], c) == if x.chk == c then 1 else 0
{ reveal Cnt(); assert [x][1..] == []; assert Cnt([x], c, true) == (if x.chk == c && x.pass then 1 else 0) + Cnt([], c, true); assert Cnt([x], c, false) == (if x.chk == c && !x.pass then 1 else 0) + Cnt([], c, false); }
lemma S2(x: Finding, y: Finding, c: Chk) ensures S([x, y], c) == (if x.chk == c then 1 else 0) + (if y.chk == c then 1 else 0) { assert [x, y] == [x] + [y]; SCat([x], [y], c); S1(x, c); S1(y, c); }
lemma SFlat(ss: seq<seq<Finding>>, c: Chk, n: nat) requires n <= 1 && forall m | 0 <= m < |ss| :: S(ss[m], c) == n ensures S(FlatF(ss), c) == if n == 0 then 0 else |ss| decreases |ss|
{ if |ss| > 0 { var a := ss[..|ss| - 1]; assert forall m | 0 <= m < |a| :: a[m] == ss[m]; SFlat(a, c, n); SCat(FlatF(a), ss[|ss| - 1], c); } else { reveal Cnt(); } }
lemma FlatPre(ss: seq<seq<Finding>>, k: nat) requires k <= |ss|
  ensures |FlatF(ss[..k])| <= |FlatF(ss)| && FlatF(ss)[..|FlatF(ss[..k])|] == FlatF(ss[..k]) decreases |ss|
{ if k < |ss| { assert ss[..|ss| - 1][..k] == ss[..k]; FlatPre(ss[..|ss| - 1], k); } else { assert ss[..k] == ss; } }
lemma FlatAt(ss: seq<seq<Finding>>, k: nat, j: nat) requires k < |ss| && j < |ss[k]|
  ensures |FlatF(ss[..k])| + j < |FlatF(ss)| && FlatF(ss)[|FlatF(ss[..k])| + j] == ss[k][j]
{ FlatPre(ss, k + 1); assert ss[..k + 1][..k] == ss[..k]; assert FlatF(ss[..k + 1]) == FlatF(ss[..k]) + ss[k]; }
lemma FlatLen2(ss: seq<seq<Finding>>, k: nat) requires k <= |ss| && forall m | 0 <= m < |ss| :: |ss[m]| == 2 ensures |FlatF(ss[..k])| == 2 * k
{ if k > 0 { assert ss[..k][..k - 1] == ss[..k - 1]; FlatLen2(ss, k - 1); } }
lemma FlatAll(ss: seq<seq<Finding>>, P: Finding -> bool) requires forall m, j | 0 <= m < |ss| && 0 <= j < |ss[m]| :: P(ss[m][j]) ensures forall i | 0 <= i < |FlatF(ss)| :: P(FlatF(ss)[i]) decreases |ss|
{ if |ss| > 0 { FlatAll(ss[..|ss| - 1], P); var a := FlatF(ss[..|ss| - 1]); assert forall i | |a| <= i < |FlatF(ss)| :: FlatF(ss)[i] == ss[|ss| - 1][i - |a|]; } }
lemma PassCnt(fs: seq<Finding>) ensures AllPass(fs) <==> Cnt(fs, Lei, false) + Cnt(fs, Ref, false) + Cnt(fs, Mand, false) == 0 decreases |fs|
{ reveal Cnt(); if |fs| > 0 { PassCnt(fs[1..]); assert forall i | 1 <= i < |fs| :: fs[i] == fs[1..][i - 1]; } }

// ---------------- lemmas: flags ----------------
ghost predicate NoDup(s: seq<seq<int>>) { forall i, j | 0 <= i < j < |s| :: s[i] != s[j] }
ghost function FirstIn(s: seq<seq<int>>, t: seq<int>): nat decreases |s| { if |s| == 0 then 0 else if s[0] == t then 0 else 1 + FirstIn(s[1..], t) }
lemma FirstInCat(a: seq<seq<int>>, b: seq<seq<int>>, t: seq<int>) ensures FirstIn(a + b, t) == if t in a then FirstIn(a, t) else |a| + FirstIn(b, t) ensures t in a ==> FirstIn(a, t) < |a| decreases |a|
{ if |a| > 0 { assert (a + b)[1..] == a[1..] + b; assert a[0] != t && t in a ==> t in a[1..]; FirstInCat(a[1..], b, t); } else { assert a + b == b; } }
lemma FirstInNoDup(a: seq<seq<int>>, i: nat) requires NoDup(a) && i < |a| ensures FirstIn(a, a[i]) == i decreases i
{ if i > 0 { assert NoDup(a[1..]) by { assert forall m | 0 <= m < |a| - 1 :: a[1..][m] == a[m + 1]; } FirstInNoDup(a[1..], i - 1); } }
lemma DedupL(s: seq<seq<int>>, acc: seq<seq<int>>) requires NoDup(acc)
  ensures NoDup(Dedup(s, acc)) && (forall t :: t in Dedup(s, acc) <==> t in acc || t in s)
  ensures forall i, j | 0 <= i < j < |Dedup(s, acc)| :: FirstIn(acc + s, Dedup(s, acc)[i]) < FirstIn(acc + s, Dedup(s, acc)[j])
  decreases |s|
{
  var r := Dedup(s, acc);
  if |s| == 0 {
    assert acc + s == acc;
    forall i, j | 0 <= i < j < |r| ensures FirstIn(acc + s, r[i]) < FirstIn(acc + s, r[j]) { FirstInNoDup(acc, i); FirstInNoDup(acc, j); }
  } else if s[0] in acc {
    DedupL(s[1..], acc);
    assert s == [s[0]] + s[1..];
    forall i, j | 0 <= i < j < |r| ensures FirstIn(acc + s, r[i]) < FirstIn(acc + s, r[j]) {
      assert acc + s == acc + ([s[0]] + s[1..]);
      FirstInCat(acc, s[1..], r[i]); FirstInCat(acc, s[1..], r[j]);
      FirstInCat(acc, [s[0]] + s[1..], r[i]); FirstInCat(acc, [s[0]] + s[1..], r[j]);
      assert ([s[0]] + s[1..])[1..] == s[1..];
    }
  } else {
    var acc2 := acc + [s[0]];
    assert NoDup(acc2);
    DedupL(s[1..], acc2);
    assert acc2 + s[1..] == acc + s;
  }
}
lemma RawMem(fs: seq<Finding>, t: seq<int>) ensures t in RawFlags(fs) <==> exists i | 0 <= i < |fs| :: !fs[i].pass && fs[i].flag == t decreases |fs|
{ if |fs| > 0 { RawMem(fs[1..], t); assert forall i | 1 <= i < |fs| :: fs[i] == fs[1..][i - 1]; } }
lemma RawOrder(fs: seq<Finding>, t: seq<int>, u: seq<int>) requires t in RawFlags(fs) && u in RawFlags(fs) && FirstIn(RawFlags(fs), t) < FirstIn(RawFlags(fs), u)
  ensures FirstFail(fs, t) < FirstFail(fs, u) decreases |fs|
{ reveal FirstFail();
  if fs[0].pass { assert RawFlags(fs) == RawFlags(fs[1..]); RawOrder(fs[1..], t, u); }
  else {
    var R := RawFlags(fs); assert R == [fs[0].flag] + RawFlags(fs[1..]); assert R[1..] == RawFlags(fs[1..]);
    if t != fs[0].flag { RawOrder(fs[1..], t, u); }
  }
}

// ---------------- lemmas: the assembled output ----------------
opaque ghost predicate Built(o: Out)
{
  o.findings == AllF(o.ename, o.elei, o.provs, o.fns, o.cts) && NN(o.ename) && NN(o.elei)
  && (forall i | 0 <= i < |o.provs| :: NN(o.provs[i].lei)) && (forall k | 0 <= k < |o.fns| :: NN(o.fns[k].pid)) && (forall k | 0 <= k < |o.cts| :: NN(o.cts[k].fid) && NN(o.cts[k].pid))
  && o.leiP == Cnt(o.findings, Lei, true) && o.leiF == Cnt(o.findings, Lei, false) && o.refP == Cnt(o.findings, Ref, true) && o.refF == Cnt(o.findings, Ref, false)
  && o.manP == Cnt(o.findings, Mand, true) && o.manF == Cnt(o.findings, Mand, false) && o.overall == AllPass(o.findings) && o.flags == Dedup(RawFlags(o.findings), [])
}
lemma Shape(pp: Opt<J>) ensures Built(Compute(pp))
  ensures var o := Compute(pp); |o.provs| == |InP(pp)| && |o.fns| == |InF(pp)| && |o.cts| == |InC(pp)|
  ensures var o := Compute(pp); o.ename == OrNull(SS(EntIn(pp, "entity_name"))) && o.elei == OrNull(Upper(SS(EntIn(pp, "entity_lei"))))
  ensures var o := Compute(pp); forall i | 0 <= i < |o.provs| :: o.provs[i] == ProvO(InP(pp)[i], i)
  ensures var o := Compute(pp); forall k | 0 <= k < |o.fns| :: o.fns[k] == FnO(InF(pp)[k], k)
  ensures var o := Compute(pp); forall k | 0 <= k < |o.cts| :: o.cts[k] == CtO(InC(pp)[k], k)
{ reveal Compute(), Built(); }

lemma InIds(o: Out, x: seq<int>) ensures (x in PidsF(o.provs) <==> HasProv(o, x)) && (x in FidsF(o.fns) <==> HasFn(o, x))
{
  reveal HasProv(), HasFn();
  if HasProv(o, x) { var j :| 0 <= j < |o.provs| && o.provs[j].id == x; assert PidsF(o.provs)[j] == x; }
  if HasFn(o, x) { var j :| 0 <= j < |o.fns| && o.fns[j].id == x; assert FidsF(o.fns)[j] == x; }
}
lemma EntFL(name: seq<int>, lei: seq<int>)
  ensures |EntF(name, lei)| == 2
  ensures var f := EntF(name, lei)[0]; f.rt == REntity && f.rid == U("entity") && f.chk == Mand && f.flag == MF && (f.pass <==> !Blank(name) && !Blank(lei))
  ensures var f := EntF(name, lei)[1]; f.rt == REntity && f.rid == U("entity") && f.chk == Lei && f.flag == LF && (f.pass <==> SpecLei(Upper(Trim(lei)))) && (LeiShape(Upper(Trim(lei))) && !f.pass ==> f.msg == U("Entity LEI invalid: ") + ModMsg(NumVal(Digits(Upper(Trim(lei)))) % 97))
{ reveal EntF(); MissEmpty([U("entity_name"), U("entity_lei")], [name, lei]); ValL(lei); }
lemma ProvFL(p: Prov)
  ensures |ProvF(p)| == 2
  ensures var f := ProvF(p)[0]; f.rt == RProvider && f.rid == p.id && f.chk == Mand && f.flag == MF && (f.pass <==> !Blank(p.id) && !Blank(p.name) && !Blank(Raw(p.lei)))
  ensures var f := ProvF(p)[1]; f.rt == RProvider && f.rid == p.id && f.chk == Lei && f.flag == LF && (f.pass <==> SpecLei(Upper(Trim(Raw(p.lei))))) && (LeiShape(Upper(Trim(Raw(p.lei)))) && !f.pass ==> f.msg == U("Provider ") + p.id + U(" LEI invalid: ") + ModMsg(NumVal(Digits(Upper(Trim(Raw(p.lei))))) % 97) + U("."))
{ reveal ProvF(); MissEmpty([U("provider_id"), U("name"), U("lei")], [p.id, p.name, Raw(p.lei)]); NB3([p.id, p.name, Raw(p.lei)]); ValL(Raw(p.lei)); }
lemma FnFL(f: Fn, pids: seq<seq<int>>)
  ensures |FnF(f, pids)| == 2
  ensures var g := FnF(f, pids)[0]; g.rt == RFunction && g.rid == f.id && g.chk == Mand && g.flag == MF && (g.pass <==> !Blank(f.id) && !Blank(Raw(f.pid)) && !Blank(f.name))
  ensures var g := FnF(f, pids)[1]; g.rt == RFunction && g.rid == f.id && g.chk == Ref && g.flag == DF && (g.pass <==> Raw(f.pid) != [] && Raw(f.pid) in pids) && (!g.pass ==> g.msg == U("Function ") + f.id + U(" provider_id ") + Q(Raw(f.pid)) + U(" does not resolve to a declared provider."))
{ reveal FnF(); MissEmpty([U("function_id"), U("provider_id"), U("name")], [f.id, Raw(f.pid), f.name]); NB3([f.id, Raw(f.pid), f.name]); }
lemma CtFL0(c: Ct, pids: seq<seq<int>>, fids: seq<seq<int>>, fns: seq<Fn>)
  ensures var g := CtF(c, pids, fids, fns); var fres := Raw(c.fid) != [] && Raw(c.fid) in fids; var pres := Raw(c.pid) != [] && Raw(c.pid) in pids; |g| == 3 + (if fres && pres then 1 else 0) && g[1].pass == fres && g[2].pass == pres
  ensures var g := CtF(c, pids, fids, fns); g[0].rt == RContract && g[0].rid == c.id && g[0].chk == Mand && g[0].flag == MF && (g[0].pass <==> !Blank(c.id) && !Blank(Raw(c.fid)) && !Blank(Raw(c.pid)) && !Blank(c.cref) && !Blank(c.start) && !Blank(c.law))
  ensures var g := CtF(c, pids, fids, fns); g[1].rt == RContract && g[1].rid == c.id && g[1].chk == Ref && g[1].flag == DC && g[2].rt == RContract && g[2].rid == c.id && g[2].chk == Ref && g[2].flag == DC
  ensures var g := CtF(c, pids, fids, fns); |g| == 4 ==> g[3].rt == RContract && g[3].rid == c.id && g[3].chk == Ref && g[3].flag == MM && (g[3].pass <==> LastPid(fns, Raw(c.fid)) == Raw(c.pid)) && (!g[3].pass ==> g[3].msg == U("Contract ") + c.id + U(" declares provider_id ") + Q(Raw(c.pid)) + U(" but its function ") + Raw(c.fid) + U(" links to provider ") + Q(LastPid(fns, Raw(c.fid))) + U("."))
{ reveal CtF(); MissEmpty([U("contract_id"), U("function_id"), U("provider_id"), U("contract_reference"), U("start_date"), U("governing_law")], [c.id, Raw(c.fid), Raw(c.pid), c.cref, c.start, c.law]); NB6([c.id, Raw(c.fid), Raw(c.pid), c.cref, c.start, c.law]); }
lemma CtFL(o: Out, k: nat) requires Built(o) && k < |o.cts|
  ensures var f := CtF(o.cts[k], PidsF(o.provs), FidsF(o.fns), o.fns); |f| == 3 + (if FRes(o, k) && PRes(o, k) then 1 else 0) && S(f, Lei) == 0 && S(f, Mand) == 1
  ensures var f := CtF(o.cts[k], PidsF(o.provs), FidsF(o.fns), o.fns); f[1].pass == FRes(o, k) && f[2].pass == PRes(o, k) && forall j | 0 <= j < |f| :: GoodF(f[j])
{ reveal Built();
  reveal FRes(), PRes();
  var c := o.cts[k]; InIds(o, Raw(c.fid)); InIds(o, Raw(c.pid));
  var f := CtF(c, PidsF(o.provs), FidsF(o.fns), o.fns);
  CtFL0(c, PidsF(o.provs), FidsF(o.fns), o.fns);
  reveal U();
  assert |MF| == 23 && |LF| == 11 && |DC| == 27 && |MM| == 35;
  assert f == [f[0], f[1]] + ([f[2]] + f[3..]);
  S2(f[0], f[1], Lei); S2(f[0], f[1], Mand); S1(f[2], Lei); S1(f[2], Mand);
  if |f| == 4 { S1(f[3], Lei); S1(f[3], Mand); assert f[3..] == [f[3]]; } else { assert f[3..] == []; reveal Cnt(); }
  SCat([f[2]], f[3..], Lei); SCat([f[2]], f[3..], Mand); SCat([f[0], f[1]], [f[2]] + f[3..], Lei); SCat([f[0], f[1]], [f[2]] + f[3..], Mand);
}
lemma CtLen(o: Out, k: nat) requires Built(o) && k <= |o.cts|
  ensures 2 + 2 * |o.provs| + 2 * |o.fns| + |FlatF(CSf(o.cts, PidsF(o.provs), FidsF(o.fns), o.fns)[..k])| == CtStart(o, k)
{ reveal Built();
  reveal CtStart();
  var cs := CSf(o.cts, PidsF(o.provs), FidsF(o.fns), o.fns);
  if k > 0 { CtLen(o, k - 1); assert cs[..k][..k - 1] == cs[..k - 1]; CtFL(o, k - 1); }
}
// Positions of the sections.
lemma Sections(o: Out) requires Built(o)
  ensures var E := EntF(Raw(o.ename), Raw(o.elei)); var PS := PSf(o.provs); var FS := FSf(o.fns, PidsF(o.provs)); var CS := CSf(o.cts, PidsF(o.provs), FidsF(o.fns), o.fns); |E| == 2 && |FlatF(PS)| == 2 * |o.provs| && |FlatF(FS)| == 2 * |o.fns| && |o.findings| == CtStart(o, |o.cts|) && o.findings == E + FlatF(PS) + FlatF(FS) + FlatF(CS)
{ reveal Built();
  var PS := PSf(o.provs); var FS := FSf(o.fns, PidsF(o.provs)); var CS := CSf(o.cts, PidsF(o.provs), FidsF(o.fns), o.fns);
  EntFL(Raw(o.ename), Raw(o.elei));
  forall m | 0 <= m < |PS| ensures |PS[m]| == 2 { ProvFL(o.provs[m]); }
  forall m | 0 <= m < |FS| ensures |FS[m]| == 2 { FnFL(o.fns[m], PidsF(o.provs)); }
  FlatLen2(PS, |PS|); assert PS[..|PS|] == PS; FlatLen2(FS, |FS|); assert FS[..|FS|] == FS;
  CtLen(o, |o.cts|); assert CS[..|CS|] == CS;
}
lemma Counts(o: Out) requires Built(o)
  ensures o.leiP == Cnt(o.findings, Lei, true) && o.leiF == Cnt(o.findings, Lei, false) && o.refP == Cnt(o.findings, Ref, true) && o.refF == Cnt(o.findings, Ref, false) && o.manP == Cnt(o.findings, Mand, true) && o.manF == Cnt(o.findings, Mand, false)
  ensures o.leiP + o.leiF == 1 + |o.provs|
  ensures o.manP + o.manF == 1 + |o.provs| + |o.fns| + |o.cts|
  ensures o.overall <==> o.leiF + o.refF + o.manF == 0
{ reveal Built();
  Sections(o);
  var E := EntF(Raw(o.ename), Raw(o.elei)); var PS := PSf(o.provs); var FS := FSf(o.fns, PidsF(o.provs)); var CS := CSf(o.cts, PidsF(o.provs), FidsF(o.fns), o.fns);
  forall c: Chk ensures S(o.findings, c) == S(E, c) + S(FlatF(PS), c) + S(FlatF(FS), c) + S(FlatF(CS), c) {
    SCat(E, FlatF(PS), c); SCat(E + FlatF(PS), FlatF(FS), c); SCat(E + FlatF(PS) + FlatF(FS), FlatF(CS), c);
  }
  EntFL(Raw(o.ename), Raw(o.elei)); assert E == [E[0], E[1]]; S2(E[0], E[1], Lei); S2(E[0], E[1], Mand);
  forall m | 0 <= m < |PS| ensures S(PS[m], Lei) == 1 && S(PS[m], Mand) == 1 { ProvFL(o.provs[m]); assert PS[m] == [PS[m][0], PS[m][1]]; S2(PS[m][0], PS[m][1], Lei); S2(PS[m][0], PS[m][1], Mand); }
  forall m | 0 <= m < |FS| ensures S(FS[m], Lei) == 0 && S(FS[m], Mand) == 1 { FnFL(o.fns[m], PidsF(o.provs)); assert FS[m] == [FS[m][0], FS[m][1]]; S2(FS[m][0], FS[m][1], Lei); S2(FS[m][0], FS[m][1], Mand); }
  forall m | 0 <= m < |CS| ensures S(CS[m], Lei) == 0 && S(CS[m], Mand) == 1 { CtFL(o, m); }
  SFlat(PS, Lei, 1); SFlat(PS, Mand, 1); SFlat(FS, Lei, 0); SFlat(FS, Mand, 1); SFlat(CS, Lei, 0); SFlat(CS, Mand, 1);
  PassCnt(o.findings);
}
lemma Flags(o: Out) requires Built(o)
  ensures forall i, j | 0 <= i < j < |o.flags| :: o.flags[i] != o.flags[j]
  ensures forall t :: t in o.flags <==> exists i | 0 <= i < |o.findings| :: !o.findings[i].pass && o.findings[i].flag == t
  ensures forall i, j | 0 <= i < j < |o.flags| :: FirstFail(o.findings, o.flags[i]) < FirstFail(o.findings, o.flags[j])
{ reveal Built();
  var R := RawFlags(o.findings);
  DedupL(R, []); assert [] + R == R;
  forall t ensures t in o.flags <==> exists i | 0 <= i < |o.findings| :: !o.findings[i].pass && o.findings[i].flag == t { RawMem(o.findings, t); }
  forall i, j | 0 <= i < j < |o.flags| ensures FirstFail(o.findings, o.flags[i]) < FirstFail(o.findings, o.flags[j]) { RawOrder(o.findings, o.flags[i], o.flags[j]); }
}
ghost predicate GoodF(f: Finding) { (f.chk == Mand <==> f.flag == MF) && (f.chk == Lei <==> f.flag == LF) }
lemma FlagKinds(o: Out) requires Built(o)
  ensures forall i | 0 <= i < |o.findings| :: (o.findings[i].chk == Mand <==> o.findings[i].flag == MF) && (o.findings[i].chk == Lei <==> o.findings[i].flag == LF)
{ reveal Built();
  Sections(o);
  var E := EntF(Raw(o.ename), Raw(o.elei)); var PS := PSf(o.provs); var FS := FSf(o.fns, PidsF(o.provs)); var CS := CSf(o.cts, PidsF(o.provs), FidsF(o.fns), o.fns);
  var G := (f: Finding) => GoodF(f);
  reveal U();
  assert |MF| == 23 && |LF| == 11 && |DF| == 27;
  EntFL(Raw(o.ename), Raw(o.elei));
  forall m, j | 0 <= m < |PS| && 0 <= j < |PS[m]| ensures G(PS[m][j]) { ProvFL(o.provs[m]); }
  forall m, j | 0 <= m < |FS| && 0 <= j < |FS[m]| ensures G(FS[m][j]) { FnFL(o.fns[m], PidsF(o.provs)); }
  forall m, j | 0 <= m < |CS| && 0 <= j < |CS[m]| ensures G(CS[m][j]) { CtFL(o, m); }
  FlatAll(PS, G); FlatAll(FS, G); FlatAll(CS, G);
  var a := |FlatF(PS)|; var b := |FlatF(FS)|;
  forall i | 0 <= i < |o.findings| ensures GoodF(o.findings[i]) {
    if i < 2 { } else if i < 2 + a { assert o.findings[i] == FlatF(PS)[i - 2]; } else if i < 2 + a + b { assert o.findings[i] == FlatF(FS)[i - 2 - a]; }
    else { assert o.findings[i] == FlatF(CS)[i - 2 - a - b]; }
  }
}
lemma Entity(o: Out) requires Built(o)
  ensures At(o.findings, 0).rt == REntity && At(o.findings, 0).rid == U("entity") && At(o.findings, 0).chk == Mand && (At(o.findings, 0).pass <==> !Blank(Raw(o.ename)) && !Blank(Raw(o.elei)))
  ensures At(o.findings, 1).rt == REntity && At(o.findings, 1).rid == U("entity") && At(o.findings, 1).chk == Lei && (At(o.findings, 1).pass <==> SpecLei(Clean(o.elei)))
  ensures LeiShape(Clean(o.elei)) && !At(o.findings, 1).pass ==> At(o.findings, 1).msg == U("Entity LEI invalid: ") + ModMsg(NumVal(Digits(Clean(o.elei))) % 97)
{ reveal Built(), At(), Clean(); Sections(o); EntFL(Raw(o.ename), Raw(o.elei)); }
lemma Providers(o: Out, i: nat) requires Built(o) && i < |o.provs|
  ensures At(o.findings, 2 + 2 * i).rt == RProvider && At(o.findings, 2 + 2 * i).rid == o.provs[i].id && At(o.findings, 2 + 2 * i).chk == Mand && (At(o.findings, 2 + 2 * i).pass <==> !Blank(o.provs[i].id) && !Blank(o.provs[i].name) && !Blank(Raw(o.provs[i].lei)))
  ensures At(o.findings, 3 + 2 * i).rt == RProvider && At(o.findings, 3 + 2 * i).rid == o.provs[i].id && At(o.findings, 3 + 2 * i).chk == Lei && (At(o.findings, 3 + 2 * i).pass <==> SpecLei(Clean(o.provs[i].lei)))
  ensures LeiShape(Clean(o.provs[i].lei)) && !At(o.findings, 3 + 2 * i).pass ==> At(o.findings, 3 + 2 * i).msg == U("Provider ") + o.provs[i].id + U(" LEI invalid: ") + ModMsg(NumVal(Digits(Clean(o.provs[i].lei))) % 97) + U(".")
{ reveal Built(), At(), Clean();
  Sections(o); var PS := PSf(o.provs);
  forall m | 0 <= m < |PS| ensures |PS[m]| == 2 { ProvFL(o.provs[m]); }
  FlatLen2(PS, i); FlatAt(PS, i, 0); FlatAt(PS, i, 1); ProvFL(o.provs[i]);
  assert o.findings[2 + 2 * i] == PS[i][0] && o.findings[3 + 2 * i] == PS[i][1];
}
lemma Functions(o: Out, k: nat) requires Built(o) && k < |o.fns|
  ensures At(o.findings, 2 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 2 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 2 + 2 * |o.provs| + 2 * k).chk == Mand && (At(o.findings, 2 + 2 * |o.provs| + 2 * k).pass <==> !Blank(o.fns[k].id) && !Blank(Raw(o.fns[k].pid)) && !Blank(o.fns[k].name))
  ensures At(o.findings, 3 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 3 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 3 + 2 * |o.provs| + 2 * k).chk == Ref && At(o.findings, 3 + 2 * |o.provs| + 2 * k).flag == DF && (At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass <==> o.fns[k].pid.SText? && HasProv(o, Raw(o.fns[k].pid)))
  ensures !At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass ==> At(o.findings, 3 + 2 * |o.provs| + 2 * k).msg == U("Function ") + o.fns[k].id + U(" provider_id ") + Q(Raw(o.fns[k].pid)) + U(" does not resolve to a declared provider.")
{ reveal Built(), At(), Clean();
  Sections(o); var FS := FSf(o.fns, PidsF(o.provs));
  forall m | 0 <= m < |FS| ensures |FS[m]| == 2 { FnFL(o.fns[m], PidsF(o.provs)); }
  FlatLen2(FS, k); FlatAt(FS, k, 0); FlatAt(FS, k, 1); FnFL(o.fns[k], PidsF(o.provs)); InIds(o, Raw(o.fns[k].pid));
  var b := 2 + 2 * |o.provs|;
  assert o.findings[b + 2 * k] == FS[k][0] && o.findings[b + 2 * k + 1] == FS[k][1];
}
lemma LastPidL(fns: seq<Fn>, id: seq<int>) requires exists j | 0 <= j < |fns| :: fns[j].id == id
  ensures exists j | 0 <= j < |fns| :: fns[j].id == id && (forall m | j < m < |fns| :: fns[m].id != id) && LastPid(fns, id) == Raw(fns[j].pid) decreases |fns|
{
  var n := |fns|;
  if fns[n - 1].id != id {
    var fp := fns[..n - 1];
    var j :| 0 <= j < n && fns[j].id == id; assert j < n - 1 && fp[j].id == id;
    LastPidL(fp, id);
    var j2 :| 0 <= j2 < n - 1 && fp[j2].id == id && (forall m | j2 < m < n - 1 :: fp[m].id != id) && LastPid(fp, id) == Raw(fp[j2].pid);
    assert fns[j2].id == id && (forall m | j2 < m < n :: fns[m].id != id) && LastPid(fns, id) == Raw(fns[j2].pid);
  }
}
lemma Contracts(o: Out, k: nat) requires Built(o) && k < |o.cts|
  ensures At(o.findings, CtStart(o, k)).rt == RContract && At(o.findings, CtStart(o, k)).rid == o.cts[k].id && At(o.findings, CtStart(o, k)).chk == Mand && (At(o.findings, CtStart(o, k)).pass <==> !Blank(o.cts[k].id) && !Blank(Raw(o.cts[k].fid)) && !Blank(Raw(o.cts[k].pid)) && !Blank(o.cts[k].cref) && !Blank(o.cts[k].start) && !Blank(o.cts[k].law))
  ensures At(o.findings, CtStart(o, k) + 1).rt == RContract && At(o.findings, CtStart(o, k) + 1).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 1).chk == Ref && At(o.findings, CtStart(o, k) + 1).flag == DC && (At(o.findings, CtStart(o, k) + 1).pass <==> FRes(o, k))
  ensures At(o.findings, CtStart(o, k) + 2).rt == RContract && At(o.findings, CtStart(o, k) + 2).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 2).chk == Ref && At(o.findings, CtStart(o, k) + 2).flag == DC && (At(o.findings, CtStart(o, k) + 2).pass <==> PRes(o, k))
  ensures FRes(o, k) && PRes(o, k) ==> At(o.findings, CtStart(o, k) + 3).rt == RContract && At(o.findings, CtStart(o, k) + 3).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 3).chk == Ref && At(o.findings, CtStart(o, k) + 3).flag == MM && (At(o.findings, CtStart(o, k) + 3).pass <==> exists j | 0 <= j < |o.fns| :: LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) == Raw(o.cts[k].pid))
  ensures forall j | 0 <= j < |o.fns| && FRes(o, k) && PRes(o, k) && LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) != Raw(o.cts[k].pid) :: At(o.findings, CtStart(o, k) + 3).msg == U("Contract ") + o.cts[k].id + U(" declares provider_id ") + Q(Raw(o.cts[k].pid)) + U(" but its function ") + Raw(o.cts[k].fid) + U(" links to provider ") + Q(Raw(o.fns[j].pid)) + U(".")
{ reveal Built(), At(), Clean();
  Sections(o); var CS := CSf(o.cts, PidsF(o.provs), FidsF(o.fns), o.fns);
  CtLen(o, k); CtFL(o, k); var c := o.cts[k]; CtFL0(c, PidsF(o.provs), FidsF(o.fns), o.fns);
  var s := CtStart(o, k); var base := 2 + 2 * |o.provs| + 2 * |o.fns|; var off := |FlatF(CS[..k])|;
  assert s == base + off;
  FlatAt(CS, k, 0); FlatAt(CS, k, 1); FlatAt(CS, k, 2);
  assert o.findings[s] == CS[k][0] && o.findings[s + 1] == CS[k][1] && o.findings[s + 2] == CS[k][2];
  if FRes(o, k) && PRes(o, k) {
    reveal FRes(), HasFn(), LastFn();
    FlatAt(CS, k, 3); assert o.findings[s + 3] == CS[k][3];
    LastPidL(o.fns, Raw(c.fid));
    var j0 :| 0 <= j0 < |o.fns| && o.fns[j0].id == Raw(c.fid) && (forall m | j0 < m < |o.fns| :: o.fns[m].id != Raw(c.fid)) && LastPid(o.fns, Raw(c.fid)) == Raw(o.fns[j0].pid);
    forall j | LastFn(o, j, Raw(c.fid)) ensures j == j0 { if j < j0 { assert o.fns[j0].id != Raw(c.fid); } if j0 < j { assert o.fns[j].id != Raw(c.fid); } }
    assert LastFn(o, j0, Raw(c.fid));
  }
}
lemma ProvidersAll(o: Out) requires Built(o)
  ensures forall i | 0 <= i < |o.provs| :: At(o.findings, 2 + 2 * i).rt == RProvider && At(o.findings, 2 + 2 * i).rid == o.provs[i].id && At(o.findings, 2 + 2 * i).chk == Mand && (At(o.findings, 2 + 2 * i).pass <==> !Blank(o.provs[i].id) && !Blank(o.provs[i].name) && !Blank(Raw(o.provs[i].lei)))
  ensures forall i | 0 <= i < |o.provs| :: At(o.findings, 3 + 2 * i).rt == RProvider && At(o.findings, 3 + 2 * i).rid == o.provs[i].id && At(o.findings, 3 + 2 * i).chk == Lei && (At(o.findings, 3 + 2 * i).pass <==> SpecLei(Clean(o.provs[i].lei)))
  ensures forall i | 0 <= i < |o.provs| :: LeiShape(Clean(o.provs[i].lei)) && !At(o.findings, 3 + 2 * i).pass ==> At(o.findings, 3 + 2 * i).msg == U("Provider ") + o.provs[i].id + U(" LEI invalid: ") + ModMsg(NumVal(Digits(Clean(o.provs[i].lei))) % 97) + U(".")
{ forall i | 0 <= i < |o.provs| { Providers(o, i); } }
lemma FunctionsAll(o: Out) requires Built(o)
  ensures forall k | 0 <= k < |o.fns| :: At(o.findings, 2 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 2 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 2 + 2 * |o.provs| + 2 * k).chk == Mand && (At(o.findings, 2 + 2 * |o.provs| + 2 * k).pass <==> !Blank(o.fns[k].id) && !Blank(Raw(o.fns[k].pid)) && !Blank(o.fns[k].name))
  ensures forall k | 0 <= k < |o.fns| :: At(o.findings, 3 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 3 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 3 + 2 * |o.provs| + 2 * k).chk == Ref && At(o.findings, 3 + 2 * |o.provs| + 2 * k).flag == DF && (At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass <==> o.fns[k].pid.SText? && HasProv(o, Raw(o.fns[k].pid)))
  ensures forall k | 0 <= k < |o.fns| :: !At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass ==> At(o.findings, 3 + 2 * |o.provs| + 2 * k).msg == U("Function ") + o.fns[k].id + U(" provider_id ") + Q(Raw(o.fns[k].pid)) + U(" does not resolve to a declared provider.")
{ forall k | 0 <= k < |o.fns| { Functions(o, k); } }
lemma ContractsAll(o: Out) requires Built(o)
  ensures forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k)).rt == RContract && At(o.findings, CtStart(o, k)).rid == o.cts[k].id && At(o.findings, CtStart(o, k)).chk == Mand && (At(o.findings, CtStart(o, k)).pass <==> !Blank(o.cts[k].id) && !Blank(Raw(o.cts[k].fid)) && !Blank(Raw(o.cts[k].pid)) && !Blank(o.cts[k].cref) && !Blank(o.cts[k].start) && !Blank(o.cts[k].law))
  ensures forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k) + 1).rt == RContract && At(o.findings, CtStart(o, k) + 1).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 1).chk == Ref && At(o.findings, CtStart(o, k) + 1).flag == DC && (At(o.findings, CtStart(o, k) + 1).pass <==> FRes(o, k))
  ensures forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k) + 2).rt == RContract && At(o.findings, CtStart(o, k) + 2).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 2).chk == Ref && At(o.findings, CtStart(o, k) + 2).flag == DC && (At(o.findings, CtStart(o, k) + 2).pass <==> PRes(o, k))
  ensures forall k | 0 <= k < |o.cts| && FRes(o, k) && PRes(o, k) :: At(o.findings, CtStart(o, k) + 3).rt == RContract && At(o.findings, CtStart(o, k) + 3).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 3).chk == Ref && At(o.findings, CtStart(o, k) + 3).flag == MM && (At(o.findings, CtStart(o, k) + 3).pass <==> exists j | 0 <= j < |o.fns| :: LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) == Raw(o.cts[k].pid))
  ensures forall k, j | 0 <= k < |o.cts| && 0 <= j < |o.fns| && FRes(o, k) && PRes(o, k) && LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) != Raw(o.cts[k].pid) :: At(o.findings, CtStart(o, k) + 3).msg == U("Contract ") + o.cts[k].id + U(" declares provider_id ") + Q(Raw(o.cts[k].pid)) + U(" but its function ") + Raw(o.cts[k].fid) + U(" links to provider ") + Q(Raw(o.fns[j].pid)) + U(".")
{ forall k | 0 <= k < |o.cts| { Contracts(o, k); } }

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures |o.provs| == |InP(pp)| && |o.fns| == |InF(pp)| && |o.cts| == |InC(pp)|
  ensures |o.findings| == CtStart(o, |o.cts|)
  ensures o.leiP + o.leiF == 1 + |o.provs|
  ensures o.manP + o.manF == 1 + |o.provs| + |o.fns| + |o.cts|
  ensures o.leiP == Cnt(o.findings, Lei, true) && o.leiF == Cnt(o.findings, Lei, false) && o.refP == Cnt(o.findings, Ref, true) && o.refF == Cnt(o.findings, Ref, false) && o.manP == Cnt(o.findings, Mand, true) && o.manF == Cnt(o.findings, Mand, false)
  ensures o.overall <==> o.leiF + o.refF + o.manF == 0
  ensures forall t :: t in o.flags <==> exists i | 0 <= i < |o.findings| :: !o.findings[i].pass && o.findings[i].flag == t
  ensures forall i, j | 0 <= i < j < |o.flags| :: FirstFail(o.findings, o.flags[i]) < FirstFail(o.findings, o.flags[j])
  ensures forall i | 0 <= i < |o.findings| :: (o.findings[i].chk == Mand <==> o.findings[i].flag == MF) && (o.findings[i].chk == Lei <==> o.findings[i].flag == LF)
  ensures o.ename == OrNull(SS(EntIn(pp, "entity_name"))) && o.elei == OrNull(Upper(SS(EntIn(pp, "entity_lei"))))
  ensures At(o.findings, 0).rt == REntity && At(o.findings, 0).rid == U("entity") && At(o.findings, 0).chk == Mand && (At(o.findings, 0).pass <==> !Blank(Raw(o.ename)) && !Blank(Raw(o.elei)))
  ensures At(o.findings, 1).rt == REntity && At(o.findings, 1).rid == U("entity") && At(o.findings, 1).chk == Lei && (At(o.findings, 1).pass <==> SpecLei(Clean(o.elei)))
  ensures LeiShape(Clean(o.elei)) && !At(o.findings, 1).pass ==> At(o.findings, 1).msg == U("Entity LEI invalid: ") + ModMsg(NumVal(Digits(Clean(o.elei))) % 97)
  ensures forall i | 0 <= i < |o.provs| :: o.provs[i] == Prov(if SS(Field(InP(pp)[i], U("provider_id"))) != [] then SS(Field(InP(pp)[i], U("provider_id"))) else U("provider-") + Dec(i), SS(Field(InP(pp)[i], U("name"))), OrNull(Upper(SS(Field(InP(pp)[i], U("lei"))))), OrNull(SS(Field(InP(pp)[i], U("country")))), OrNull(SS(Field(InP(pp)[i], U("service_type")))))
  ensures forall i | 0 <= i < |o.provs| :: At(o.findings, 2 + 2 * i).rt == RProvider && At(o.findings, 2 + 2 * i).rid == o.provs[i].id && At(o.findings, 2 + 2 * i).chk == Mand && (At(o.findings, 2 + 2 * i).pass <==> !Blank(o.provs[i].id) && !Blank(o.provs[i].name) && !Blank(Raw(o.provs[i].lei)))
  ensures forall i | 0 <= i < |o.provs| :: At(o.findings, 3 + 2 * i).rt == RProvider && At(o.findings, 3 + 2 * i).rid == o.provs[i].id && At(o.findings, 3 + 2 * i).chk == Lei && (At(o.findings, 3 + 2 * i).pass <==> SpecLei(Clean(o.provs[i].lei)))
  ensures forall i | 0 <= i < |o.provs| :: LeiShape(Clean(o.provs[i].lei)) && !At(o.findings, 3 + 2 * i).pass ==> At(o.findings, 3 + 2 * i).msg == U("Provider ") + o.provs[i].id + U(" LEI invalid: ") + ModMsg(NumVal(Digits(Clean(o.provs[i].lei))) % 97) + U(".")
  ensures forall k | 0 <= k < |o.fns| :: o.fns[k] == Fn(if SS(Field(InF(pp)[k], U("function_id"))) != [] then SS(Field(InF(pp)[k], U("function_id"))) else U("function-") + Dec(k), OrNull(SS(Field(InF(pp)[k], U("provider_id")))), SS(Field(InF(pp)[k], U("name"))), Field(InF(pp)[k], U("critical")) == Some(JBool(true)), OrNull(SS(Field(InF(pp)[k], U("function_type")))))
  ensures forall k | 0 <= k < |o.fns| :: At(o.findings, 2 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 2 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 2 + 2 * |o.provs| + 2 * k).chk == Mand && (At(o.findings, 2 + 2 * |o.provs| + 2 * k).pass <==> !Blank(o.fns[k].id) && !Blank(Raw(o.fns[k].pid)) && !Blank(o.fns[k].name))
  ensures forall k | 0 <= k < |o.fns| :: At(o.findings, 3 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 3 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 3 + 2 * |o.provs| + 2 * k).chk == Ref && At(o.findings, 3 + 2 * |o.provs| + 2 * k).flag == DF && (At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass <==> o.fns[k].pid.SText? && HasProv(o, Raw(o.fns[k].pid)))
  ensures forall k | 0 <= k < |o.fns| :: !At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass ==> At(o.findings, 3 + 2 * |o.provs| + 2 * k).msg == U("Function ") + o.fns[k].id + U(" provider_id ") + Q(Raw(o.fns[k].pid)) + U(" does not resolve to a declared provider.")
  ensures forall k | 0 <= k < |o.cts| :: o.cts[k] == Ct(if SS(Field(InC(pp)[k], U("contract_id"))) != [] then SS(Field(InC(pp)[k], U("contract_id"))) else U("contract-") + Dec(k), OrNull(SS(Field(InC(pp)[k], U("function_id")))), OrNull(SS(Field(InC(pp)[k], U("provider_id")))), SS(Field(InC(pp)[k], U("contract_reference"))), SS(Field(InC(pp)[k], U("start_date"))), OrNull(SS(Field(InC(pp)[k], U("end_date")))), SS(Field(InC(pp)[k], U("governing_law"))))
  ensures forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k)).rt == RContract && At(o.findings, CtStart(o, k)).rid == o.cts[k].id && At(o.findings, CtStart(o, k)).chk == Mand && (At(o.findings, CtStart(o, k)).pass <==> !Blank(o.cts[k].id) && !Blank(Raw(o.cts[k].fid)) && !Blank(Raw(o.cts[k].pid)) && !Blank(o.cts[k].cref) && !Blank(o.cts[k].start) && !Blank(o.cts[k].law))
  ensures forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k) + 1).rt == RContract && At(o.findings, CtStart(o, k) + 1).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 1).chk == Ref && At(o.findings, CtStart(o, k) + 1).flag == DC && (At(o.findings, CtStart(o, k) + 1).pass <==> FRes(o, k))
  ensures forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k) + 2).rt == RContract && At(o.findings, CtStart(o, k) + 2).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 2).chk == Ref && At(o.findings, CtStart(o, k) + 2).flag == DC && (At(o.findings, CtStart(o, k) + 2).pass <==> PRes(o, k))
  ensures forall k | 0 <= k < |o.cts| && FRes(o, k) && PRes(o, k) :: At(o.findings, CtStart(o, k) + 3).rt == RContract && At(o.findings, CtStart(o, k) + 3).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 3).chk == Ref && At(o.findings, CtStart(o, k) + 3).flag == MM && (At(o.findings, CtStart(o, k) + 3).pass <==> exists j | 0 <= j < |o.fns| :: LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) == Raw(o.cts[k].pid))
  ensures forall k, j | 0 <= k < |o.cts| && 0 <= j < |o.fns| && FRes(o, k) && PRes(o, k) && LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) != Raw(o.cts[k].pid) :: At(o.findings, CtStart(o, k) + 3).msg == U("Contract ") + o.cts[k].id + U(" declares provider_id ") + Q(Raw(o.cts[k].pid)) + U(" but its function ") + Raw(o.cts[k].fid) + U(" links to provider ") + Q(Raw(o.fns[j].pid)) + U(".")
{
  o := Compute(pp);
  Shape(pp); Sections(o); Counts(o); Flags(o); FlagKinds(o); Entity(o); ProvidersAll(o); FunctionsAll(o); ContractsAll(o);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt<J>)
{
  var o := TwinCompute(pp);
  assert |o.provs| == |InP(pp)| && |o.fns| == |InF(pp)| && |o.cts| == |InC(pp)|;
  assert |o.findings| == CtStart(o, |o.cts|);
  assert o.leiP + o.leiF == 1 + |o.provs|;
  assert o.manP + o.manF == 1 + |o.provs| + |o.fns| + |o.cts|;
  assert o.leiP == Cnt(o.findings, Lei, true) && o.leiF == Cnt(o.findings, Lei, false) && o.refP == Cnt(o.findings, Ref, true) && o.refF == Cnt(o.findings, Ref, false) && o.manP == Cnt(o.findings, Mand, true) && o.manF == Cnt(o.findings, Mand, false);
  assert o.overall <==> o.leiF + o.refF + o.manF == 0;
  assert forall t :: t in o.flags <==> exists i | 0 <= i < |o.findings| :: !o.findings[i].pass && o.findings[i].flag == t;
  assert forall i, j | 0 <= i < j < |o.flags| :: FirstFail(o.findings, o.flags[i]) < FirstFail(o.findings, o.flags[j]);
  assert forall i | 0 <= i < |o.findings| :: (o.findings[i].chk == Mand <==> o.findings[i].flag == MF) && (o.findings[i].chk == Lei <==> o.findings[i].flag == LF);
  assert o.ename == OrNull(SS(EntIn(pp, "entity_name"))) && o.elei == OrNull(Upper(SS(EntIn(pp, "entity_lei"))));
  assert At(o.findings, 0).rt == REntity && At(o.findings, 0).rid == U("entity") && At(o.findings, 0).chk == Mand && (At(o.findings, 0).pass <==> !Blank(Raw(o.ename)) && !Blank(Raw(o.elei)));
  assert At(o.findings, 1).rt == REntity && At(o.findings, 1).rid == U("entity") && At(o.findings, 1).chk == Lei && (At(o.findings, 1).pass <==> SpecLei(Clean(o.elei)));
  assert LeiShape(Clean(o.elei)) && !At(o.findings, 1).pass ==> At(o.findings, 1).msg == U("Entity LEI invalid: ") + ModMsg(NumVal(Digits(Clean(o.elei))) % 97);
  assert forall i | 0 <= i < |o.provs| :: o.provs[i] == Prov(if SS(Field(InP(pp)[i], U("provider_id"))) != [] then SS(Field(InP(pp)[i], U("provider_id"))) else U("provider-") + Dec(i), SS(Field(InP(pp)[i], U("name"))), OrNull(Upper(SS(Field(InP(pp)[i], U("lei"))))), OrNull(SS(Field(InP(pp)[i], U("country")))), OrNull(SS(Field(InP(pp)[i], U("service_type")))));
  assert forall i | 0 <= i < |o.provs| :: At(o.findings, 2 + 2 * i).rt == RProvider && At(o.findings, 2 + 2 * i).rid == o.provs[i].id && At(o.findings, 2 + 2 * i).chk == Mand && (At(o.findings, 2 + 2 * i).pass <==> !Blank(o.provs[i].id) && !Blank(o.provs[i].name) && !Blank(Raw(o.provs[i].lei)));
  assert forall i | 0 <= i < |o.provs| :: At(o.findings, 3 + 2 * i).rt == RProvider && At(o.findings, 3 + 2 * i).rid == o.provs[i].id && At(o.findings, 3 + 2 * i).chk == Lei && (At(o.findings, 3 + 2 * i).pass <==> SpecLei(Clean(o.provs[i].lei)));
  assert forall i | 0 <= i < |o.provs| :: LeiShape(Clean(o.provs[i].lei)) && !At(o.findings, 3 + 2 * i).pass ==> At(o.findings, 3 + 2 * i).msg == U("Provider ") + o.provs[i].id + U(" LEI invalid: ") + ModMsg(NumVal(Digits(Clean(o.provs[i].lei))) % 97) + U(".");
  assert forall k | 0 <= k < |o.fns| :: o.fns[k] == Fn(if SS(Field(InF(pp)[k], U("function_id"))) != [] then SS(Field(InF(pp)[k], U("function_id"))) else U("function-") + Dec(k), OrNull(SS(Field(InF(pp)[k], U("provider_id")))), SS(Field(InF(pp)[k], U("name"))), Field(InF(pp)[k], U("critical")) == Some(JBool(true)), OrNull(SS(Field(InF(pp)[k], U("function_type")))));
  assert forall k | 0 <= k < |o.fns| :: At(o.findings, 2 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 2 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 2 + 2 * |o.provs| + 2 * k).chk == Mand && (At(o.findings, 2 + 2 * |o.provs| + 2 * k).pass <==> !Blank(o.fns[k].id) && !Blank(Raw(o.fns[k].pid)) && !Blank(o.fns[k].name));
  assert forall k | 0 <= k < |o.fns| :: At(o.findings, 3 + 2 * |o.provs| + 2 * k).rt == RFunction && At(o.findings, 3 + 2 * |o.provs| + 2 * k).rid == o.fns[k].id && At(o.findings, 3 + 2 * |o.provs| + 2 * k).chk == Ref && At(o.findings, 3 + 2 * |o.provs| + 2 * k).flag == DF && (At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass <==> o.fns[k].pid.SText? && HasProv(o, Raw(o.fns[k].pid)));
  assert forall k | 0 <= k < |o.fns| :: !At(o.findings, 3 + 2 * |o.provs| + 2 * k).pass ==> At(o.findings, 3 + 2 * |o.provs| + 2 * k).msg == U("Function ") + o.fns[k].id + U(" provider_id ") + Q(Raw(o.fns[k].pid)) + U(" does not resolve to a declared provider.");
  assert forall k | 0 <= k < |o.cts| :: o.cts[k] == Ct(if SS(Field(InC(pp)[k], U("contract_id"))) != [] then SS(Field(InC(pp)[k], U("contract_id"))) else U("contract-") + Dec(k), OrNull(SS(Field(InC(pp)[k], U("function_id")))), OrNull(SS(Field(InC(pp)[k], U("provider_id")))), SS(Field(InC(pp)[k], U("contract_reference"))), SS(Field(InC(pp)[k], U("start_date"))), OrNull(SS(Field(InC(pp)[k], U("end_date")))), SS(Field(InC(pp)[k], U("governing_law"))));
  assert forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k)).rt == RContract && At(o.findings, CtStart(o, k)).rid == o.cts[k].id && At(o.findings, CtStart(o, k)).chk == Mand && (At(o.findings, CtStart(o, k)).pass <==> !Blank(o.cts[k].id) && !Blank(Raw(o.cts[k].fid)) && !Blank(Raw(o.cts[k].pid)) && !Blank(o.cts[k].cref) && !Blank(o.cts[k].start) && !Blank(o.cts[k].law));
  assert forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k) + 1).rt == RContract && At(o.findings, CtStart(o, k) + 1).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 1).chk == Ref && At(o.findings, CtStart(o, k) + 1).flag == DC && (At(o.findings, CtStart(o, k) + 1).pass <==> FRes(o, k));
  assert forall k | 0 <= k < |o.cts| :: At(o.findings, CtStart(o, k) + 2).rt == RContract && At(o.findings, CtStart(o, k) + 2).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 2).chk == Ref && At(o.findings, CtStart(o, k) + 2).flag == DC && (At(o.findings, CtStart(o, k) + 2).pass <==> PRes(o, k));
  assert forall k | 0 <= k < |o.cts| && FRes(o, k) && PRes(o, k) :: At(o.findings, CtStart(o, k) + 3).rt == RContract && At(o.findings, CtStart(o, k) + 3).rid == o.cts[k].id && At(o.findings, CtStart(o, k) + 3).chk == Ref && At(o.findings, CtStart(o, k) + 3).flag == MM && (At(o.findings, CtStart(o, k) + 3).pass <==> exists j | 0 <= j < |o.fns| :: LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) == Raw(o.cts[k].pid));
  assert forall k, j | 0 <= k < |o.cts| && 0 <= j < |o.fns| && FRes(o, k) && PRes(o, k) && LastFn(o, j, Raw(o.cts[k].fid)) && Raw(o.fns[j].pid) != Raw(o.cts[k].pid) :: At(o.findings, CtStart(o, k) + 3).msg == U("Contract ") + o.cts[k].id + U(" declares provider_id ") + Q(Raw(o.cts[k].pid)) + U(" but its function ") + Raw(o.cts[k].fid) + U(" links to provider ") + Q(Raw(o.fns[j].pid)) + U(".");
}

// ---------------- witness lemmas ----------------
// Lower-case a upper-cases to A; 100 leaves remainder 3 by both mod-97 routes.
lemma WitnessText()
  ensures Upper([97, 49]) == [65, 49]
  ensures Mod97([1, 0, 0], 0) == 3 && NumVal([1, 0, 0]) % 97 == 3
{
  reveal Upper(), NumVal();
  assert UpperCp(97) == [65] && UpperCp(49) == [49];
  assert Flat([65]) == [65] by { assert Flat([65]) == Utf16(65) + Flat([]); }
  assert Flat([49]) == [49] by { assert Flat([49]) == Utf16(49) + Flat([]); }
  assert Upper([49]) == [49] by { assert [49][1..] == []; assert Upper([49]) == Flat(UpperCp(49)) + Upper([]); }
  assert Upper([97, 49]) == Flat(UpperCp(97)) + Upper([49]) by { assert [97, 49][1..] == [49]; }
  assert NumVal([1, 0, 0]) == 100 by { assert [1, 0, 0][1..] == [0, 0]; assert [0, 0][1..] == [0]; assert [0][1..] == []; assert Pow10(2) == 100; }
  assert Mod97([1, 0, 0], 0) == Mod97([0, 0], 1) by { assert [1, 0, 0][1..] == [0, 0]; }
  assert Mod97([0, 0], 1) == Mod97([0], 10) by { assert [0, 0][1..] == [0]; }
  assert Mod97([0], 10) == 3 by { assert [0][1..] == []; }
}
// Flags keep their first-seen order and appear once.
lemma WitnessDedup() ensures Dedup([LF, MF, LF], []) == [LF, MF]
{
  assert LF != MF by { reveal U(); assert |LF| == 11 && |MF| == 23; }
  var s := [LF, MF, LF];
  assert s[1..] == [MF, LF] && s[1..][1..] == [LF] && s[1..][1..][1..] == [];
  assert [] + [LF] == [LF] && [LF] + [MF] == [LF, MF] && MF !in [LF] && LF in [LF, MF];
  assert Dedup(s, []) == Dedup([MF, LF], [LF]);
  assert Dedup([MF, LF], [LF]) == Dedup([LF], [LF, MF]);
  assert Dedup([LF], [LF, MF]) == Dedup([], [LF, MF]);
}
// An empty input fails both entity checks and nothing else is checked.
lemma WitnessEmpty()
  ensures var o := Compute(None); |o.findings| == 2 && !o.findings[0].pass && !o.findings[1].pass && !o.overall && MF in o.flags && LF in o.flags
{
  reveal CtStart(), Blank(), At(), SpecLei(), Clean(), Upper(), Trim(), Built();
  var o := Compute(None); Shape(None); Sections(o); Counts(o); Flags(o); FlagKinds(o); Entity(o);
  assert o.ename == SNull && o.elei == SNull by { assert SS(None) == []; assert Upper([]) == []; }
  assert Clean(o.elei) == [] by { assert Trim([]) == []; }
  assert !o.findings[0].pass && !o.findings[1].pass;
}
