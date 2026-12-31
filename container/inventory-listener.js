// muse-netboot — inventory report listener (:8099).
// Carried over behavior-identical from the live service (was run as a
// docker-exec'd process inside netbootxyz-; here it is a first-class
// supervised service). Install/inventory environments POST their report
// bodies here; each POST lands as a timestamped per-source file plus
// per-source and global "latest" files under the served tree's
// muse/reports/ directory, where the operator tooling reads them.
const http = require('http'), fs = require('fs');
const dir = '/config/menus/muse/reports';
fs.mkdirSync(dir, { recursive: true });
http.createServer((req, res) => {
  if (req.method === 'POST') {
    const chunks = [];
    req.on('data', c => chunks.push(c));
    req.on('end', () => {
      const body = Buffer.concat(chunks);
      const ts = new Date().toISOString().replace(/[:.]/g, '-');
      const src = (req.socket.remoteAddress || 'unknown').replace(/[^0-9a-fA-F.:]/g, '');
      const data = Buffer.concat([Buffer.from('=== POST ' + ts + ' from ' + src + ' ===\n'), body]);
      try {
        fs.writeFileSync(dir + '/inventory-' + ts + '-from-' + src + '.txt', data);
        fs.writeFileSync(dir + '/inventory-latest.txt', data);
        fs.writeFileSync(dir + '/inventory-from-' + src + '-latest.txt', data);
      } catch (e) {}
      res.writeHead(200); res.end('ok');
    });
  } else { res.writeHead(200); res.end('listener up'); }
}).listen(8099, '0.0.0.0');
console.log('inventory listener on 8099');
