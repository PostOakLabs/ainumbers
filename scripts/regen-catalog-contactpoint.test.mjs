// ORA-INDEX-CONTACTPOINT-GEN-1 selftest: runs regen_catalog.py's contactPoint
// self-test (idempotence, convergence with/without an existing contactPoint,
// refusal on a missing or duplicated anchor). Writes nothing.
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const script = path.join(path.dirname(fileURLToPath(import.meta.url)), 'regen_catalog.py');
let r;
for (const py of ['python3', 'python']) {
  r = spawnSync(py, [script, '--self-test-contactpoint'], { encoding: 'utf8' });
  if (!r.error) break;
}
if (r.error || r.status !== 0) {
  console.error('FAIL regen-catalog contactPoint self-test', r.error || r.stderr || r.stdout);
  process.exit(1);
}
process.stdout.write(r.stdout);
