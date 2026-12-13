import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';
import { fileURLToPath } from 'node:url';
import { writeFile } from 'node:fs/promises';

export async function withClient(run) {
  const client = new Client({name:'catalog', version:'1.0.0'});
  try {
    await client.connect(new StdioClientTransport({
      command:process.execPath,
      args:[fileURLToPath(new URL('../server.mjs',import.meta.url))]
    }));
    return await run(client);
  } finally {
    await client.close();
  }
}

export function catalog(tools) {
  const rows = tools.toSorted((a,b)=>a.name.localeCompare(b.name)).map(tool=>{
    const fields = Object.keys(tool.inputSchema.properties ?? {}).map(key=>
      '`'+key+'`'+(tool.inputSchema.required?.includes(key) ? '' : '?'));
    return '| `'+tool.name+'` | '+(fields.join(', ') || '—')+' | '+tool.description.replaceAll('|','\\|')+' |';
  });
  return [
    '# Pixel Flight Deck MCP tools', '',
    'The local server exposes '+tools.length+' tools. A question mark marks an optional argument. Read the live schema for allowed values and ranges.', '',
    'Regenerate this file with `npm run tools` after changing the server.', '',
    '| Tool | Inputs | Purpose |','| --- | --- | --- |', ...rows, ''
  ].join('\n');
}

if (process.argv.includes('--write')) {
  await withClient(async client => writeFile(new URL('../docs/tools.md',import.meta.url),
    catalog((await client.listTools()).tools)));
}
