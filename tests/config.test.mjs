import test from 'node:test';
import assert from 'node:assert/strict';
import { config } from '../scripts/mcp-config.mjs';

test('MCP snippets preserve spaces and escape quotes in absolute paths',()=>{
  const command='/Program Files/node', server='/My "Project"/server.mjs';
  const json=JSON.parse(config('json',command,server));
  assert.deepEqual(json.mcpServers['pixel-flight-deck'],{command,args:[server]});
  const toml=config('toml',command,server).split('\n');
  assert.equal(toml[0],'[mcp_servers.pixel-flight-deck]');
  assert.equal(JSON.parse(toml[1].split(' = ')[1]),command);
  assert.deepEqual(JSON.parse(toml[2].split(' = ')[1]),[server]);
  assert.throws(()=>config(''),/json or toml/);
});
