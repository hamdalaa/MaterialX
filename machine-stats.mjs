// The dashboard polls every 3.5 seconds while visible. Share one process
// scan across tabs and stop sampling entirely when there are no readers.
export function createSampler(readProcesses, now = () => performance.now()) {
  const interval = 3500;
  let readings = [], last = -Infinity, pending;
  return async function sample() {
    if (pending) return pending;
    const time = now();
    if (time - last < interval) return readings;
    // Do not join old readings to a new graph after a long idle period.
    if (time - last > 2 * interval) readings = [];
    last = time;
    pending = readProcesses().then(output => {
      const line = output.split('\n').find(s => s.endsWith('/Avo.app/Contents/MacOS/avo-vmm'));
      if (!line) return readings = [];
      const [cpu, rss] = line.trim().split(/\s+/, 2).map(Number);
      readings = [...readings.slice(-30), [cpu, rss / 1024]];
      return readings;
    }).catch(() => readings).finally(() => { pending = undefined; });
    return pending;
  };
}
