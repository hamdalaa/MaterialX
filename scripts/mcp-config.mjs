import { fileURLToPath } from 'node:url';
import { withClient } from './catalog.mjs';

export function config(format,command=process.execPath,server=fileURLToPath(new URL('../server.mjs',import.meta.url))){
  const entry={command,args:[server]};
  if(format==='json')return JSON.stringify({mcpServers:{'pixel-flight-deck':entry}},null,2);
  if(format==='toml')return [
    '[mcp_servers.pixel-flight-deck]',
    'command = '+JSON.stringify(command),
    'args = '+JSON.stringify(entry.args)
  ].join('\n');
  throw new Error('Choose json or toml');
}

if(process.argv[1]===fileURLToPath(import.meta.url)){
  try {
    const output=config(process.argv[2]??'json');
    const {tools}=await withClient(client=>client.listTools());
    if(!tools.some(tool=>tool.name==='avo_status'))throw Error('Missing avo_status');
    console.error('Verified '+tools.length+' MCP tools over stdio. No device actions performed.');
    console.log(output);
  } catch(error) {
    console.error(error.message);
    process.exitCode=1;
  }
}
