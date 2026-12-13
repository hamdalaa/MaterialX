// A private pair of pipes connects the native window to the verified guest.
import {stream} from '../live.mjs';
process.stdout.on('error',()=>process.stdin.destroy());
try {
 await stream(Number(process.argv[2]),process.stdout,process.argv[3]!=='compact',process.stdin);
} catch {
 process.stderr.write('Display unavailable\n');
 process.exitCode=1;
}
process.stdin.destroy();
