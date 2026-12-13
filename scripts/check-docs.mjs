import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import assert from 'node:assert/strict';
import { withClient } from './catalog.mjs';

const files = new Set(execFileSync('git',['ls-files','-z'],{encoding:'utf8'}).split('\0'));
const docs = [...files].filter(file=>file.endsWith('.md'));
let count=0;
for(const file of docs){
  const source=await readFile(file,'utf8');
  const targets=[...source.matchAll(/\]\(([^)]+)\)/g), ...source.matchAll(/\bsrc(?:set)?="([^"]+)"/g)];
  for(const [,target] of targets){
    if(/^https?:/.test(target))continue;
    const [path,fragment]=target.split('#');
    const resolved=path?join(dirname(file),path):file;
    assert(files.has(resolved),file+' links to a missing file '+target);
    if(fragment&&resolved.endsWith('.md')){
      const text=await readFile(resolved,'utf8');
      const anchors=Array.from(text.matchAll(/^#+ (.+)$/gm),m=>m[1].toLowerCase().replace(/[^a-z0-9 -]/g,'').replaceAll(' ','-'));
      assert(anchors.includes(fragment),file+' links to a missing section '+target);
    }
    count++;
  }
}
const {tools}=await withClient(client=>client.listTools());
const readme=await readFile('README.md','utf8');
for(const [,n] of readme.matchAll(/(\d+) (?:MCP )?tools/g)){
  assert.equal(Number(n),tools.length,'Refresh README tool count');
}
console.log(count+' local links checked across '+docs.length+' Markdown files');
