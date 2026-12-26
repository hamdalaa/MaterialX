import test from 'node:test';
import assert from 'node:assert/strict';
import { createSampler } from '../machine-stats.mjs';

const line = cpu => ` ${cpu}  2048 /Applications/Avo.app/Contents/MacOS/avo-vmm`;

test('idle dashboards do no work and simultaneous readers share a single scan', async () => {
  let now = 0, calls = 0;
  const sample = createSampler(async () => line(++calls), () => now);
  now += 86400000;
  assert.equal(calls, 0);
  const results = await Promise.all(Array.from({length:10}, () => sample()));
  assert.equal(calls, 1);
  for (const stats of results) assert.deepEqual(stats, [[1, 2]]);
  now += 3499;
  assert.deepEqual(await sample(), [[1, 2]]);
  assert.equal(calls, 1);
  now++;
  assert.deepEqual(await sample(), [[1, 2], [2, 2]]);
  assert.equal(calls, 2);
  now += 86400000;
  assert.deepEqual(await sample(), [[3, 2]]);
});

test('keep 31 readings, drop stopped VMs and recover from a failed scan', async () => {
  let now = 0, calls = 0;
  const sample = createSampler(async () => {
    calls++;
    if (calls === 33) throw Error('ps unavailable');
    if (calls === 34) return '1 2048 /bin/not-a-vm';
    return line(calls);
  }, () => now);
  for (let i = 0; i < 32; i++) {
    await sample();
    now += 3500;
  }
  const readings = await sample();
  assert.equal(readings.length, 31);
  assert.deepEqual(readings[0], [2, 2]);
  assert.deepEqual(readings.at(-1), [32, 2]);
  assert.deepEqual(await sample(), readings);
  assert.equal(calls, 33);
  now += 3500;
  assert.deepEqual(await sample(), []);
  now += 3500;
  assert.deepEqual(await sample(), [[35, 2]]);
});
