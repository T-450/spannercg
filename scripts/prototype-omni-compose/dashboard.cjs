// PROTOTYPE - run the dashboard and make it publishable. It binds 127.0.0.1
// only, which Docker port publishing cannot reach, so forward 0.0.0.0:7318
// (inside the container network) to it. A real version would add `--host`.
const net = require('net');
const { spawn } = require('child_process');

const child = spawn(process.execPath,
  ['--liftoff-only', '/app/dist/bin/codegraph.js', 'status', '--dashboard', '--port', '7317'],
  { stdio: 'inherit', cwd: '/tmp' });
child.on('exit', (code) => process.exit(code ?? 1));
for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => child.kill(s));

net.createServer((client) => {
  const upstream = net.connect(7317, '127.0.0.1');
  client.pipe(upstream).pipe(client);
  client.on('error', () => upstream.destroy());
  upstream.on('error', () => client.destroy());
}).listen(7318, '0.0.0.0');
