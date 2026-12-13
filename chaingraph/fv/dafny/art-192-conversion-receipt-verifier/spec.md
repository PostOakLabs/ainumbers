# Proven properties

1. The model guarantees `!structOk ==> (o.verdict == "malformed" && o.binding_ok == false && |o.checks| == 1 && o.checks[0] == false)`.
2. The model guarantees `structOk ==> (o.binding_ok == bindingOk && |o.checks| >= 5 && o.checks[1] == inHexOk && o.checks[2] == outHexOk && o.checks[3] == identityOk && o.checks[4] == bindingOk)`.
3. The model guarantees `structOk ==> o.digest_ok == ((!recInPresent || recInOk) && (!recOutPresent || recOutOk))`.
4. The model guarantees `structOk && !bindingOk ==> o.verdict == "binding_mismatch"`.
5. The model guarantees `structOk && bindingOk && !o.digest_ok ==> o.verdict == "digest_mismatch"`.
6. The model guarantees `structOk && bindingOk && o.digest_ok ==> o.verdict == "valid"`.
7. The model guarantees `o.verdict == "valid" ==> (o.binding_ok && o.digest_ok)`.
8. The model guarantees `o.verdict == "binding_mismatch" ==> !o.binding_ok`.
9. The model guarantees `o.verdict == "digest_mismatch" ==> (o.binding_ok && !o.digest_ok)`.
10. The model guarantees `o.verdict == "malformed" || o.verdict == "valid" || o.verdict == "binding_mismatch" || o.verdict == "digest_mismatch"`.
11. The model guarantees `structOk ==> |o.checks| == 5 + (if recInPresent then 1 else 0) + (if recOutPresent then 1 else 0)`.
12. The model guarantees `structOk && recInPresent ==> o.checks[5] == recInOk`.
13. The model guarantees `structOk && recOutPresent ==> o.checks[|o.checks|-1] == recOutOk`.
14. The model guarantees `structOk ==> o.checks[0] == true`.
