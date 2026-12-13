import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { withClient } from './catalog.mjs';

const assets = new Map([
  ['/', ['web/index.html', 'text/html; charset=utf-8']],
  ['/demo.mjs', ['demo/model.mjs', 'text/javascript']],
  ['/app.js', ['web/app.js', 'text/javascript']],
  ['/themes.js', ['web/themes.js', 'text/javascript']],
  ['/style.css', ['web/style.css', 'text/css']],
  ['/mark.svg', ['web/mark.svg', 'image/svg+xml']],
  ['/assets/symbols.json', ['web/assets/symbols.json', 'application/json']],
  ...['google-sans-flex','material-symbols-rounded'].map(font=>
    ['/assets/'+font+'.woff2', ['web/assets/'+font+'.woff2','font/woff2']])
]);

export function demoServer(tools) {
  const catalog=JSON.stringify(tools);
  return createServer(async (req,res)=>{
    res.setHeader('Cache-Control','no-store');
    res.setHeader('X-Content-Type-Options','nosniff');
    res.setHeader('Content-Security-Policy',
      "default-src 'self'; img-src 'self' blob: data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; form-action 'none'; base-uri 'none'");
    if(req.headers.host!=='127.0.0.1:'+res.socket.localPort) return res.writeHead(403).end();
    if(req.method!=='GET') return res.writeHead(405,{Allow:'GET'}).end();
    if(req.url==='/tools.json') return res.writeHead(200,{'Content-Type':'application/json'}).end(catalog);
    if(!assets.has(req.url)) return res.writeHead(404).end();
    const [path,mime]=assets.get(req.url);
    try {
      let data=await readFile(new URL('../'+path,import.meta.url));
      if(req.url==='/') data=data.toString().replace('<html ', '<html data-demo ');
      res.writeHead(200,{'Content-Type':mime}).end(data);
    } catch {
      res.writeHead(500).end('Could not load a bundled asset');
    }
  });
}

if(process.argv[1]===fileURLToPath(import.meta.url)){
  // Close the discovery client before starting HTTP. Nothing can invoke a tool.
  const {tools}=await withClient(client=>client.listTools());
  const demo=demoServer(tools);
  demo.listen(0,'127.0.0.1',()=>{
    console.log('Pixel Flight Deck demo · sample data only · Ctrl+C to stop');
    console.log('http://127.0.0.1:'+demo.address().port);
  });
}
