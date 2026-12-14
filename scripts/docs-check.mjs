// Checks that each AR file and its CR twin carry the same `rev:` date.
// Pairs come from AR/pairs.json. Usage: node scripts/docs-check.mjs [projectDir]
// With --bump, sets every pair's rev to today first (run after you mirrored the content).
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join, resolve } from 'node:path';

const args = process.argv.slice(2);
const bump = args.includes('--bump');
const root = resolve(args.find((a) => !a.startsWith('--')) ?? '.');
const pairs = JSON.parse(readFileSync(join(root, 'AR/pairs.json'), 'utf8'));
const REV = /rev:\s*\d{4}-\d{2}-\d{2}/;

const read = (file) => (existsSync(join(root, file)) ? readFileSync(join(root, file), 'utf8') : null);
const rev = (file) => /rev:\s*(\d{4}-\d{2}-\d{2})/.exec(read(file) ?? '')?.[1] ?? null;

if (bump) {
  const today = new Date().toISOString().slice(0, 10);
  for (const file of new Set(pairs.flat())) {
    const text = read(file);
    if (text && REV.test(text)) writeFileSync(join(root, file), text.replace(REV, `rev: ${today}`));
  }
}

let bad = 0;
for (const [a, c] of pairs) {
  const ra = rev(a);
  const rc = rev(c);
  if (!ra || !rc || ra !== rc) {
    bad++;
    console.error(`OUT OF SYNC  ${a} (${ra ?? 'missing'})  <->  ${c} (${rc ?? 'missing'})`);
  }
}
if (bad) process.exit(1);
console.log(`docs in sync (${pairs.length} pairs)`);
