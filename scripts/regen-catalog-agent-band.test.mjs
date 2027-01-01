// HOMEPAGE-AGENT-BAND-1231 selftest: runs regen_catalog.py's agent-band
// self-test (idempotence, stale band converges, missing or duplicated anchor
// refuses). Writes nothing.
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const script = path.join(path.dirname(fileURLToPath(import.meta.url)), 'regen_catalog.py');
let r;
for (const py of ['python3', 'python']) {
  r = spawnSync(py, [script, '--self-test-agent-band'], { encoding: 'utf8' });
  if (!r.error) break;
}
if (r.error || r.status !== 0) {
  console.error('FAIL regen-catalog agent-band self-test', r.error || r.stderr || r.stdout);
  process.exit(1);
}
process.stdout.write(r.stdout);
