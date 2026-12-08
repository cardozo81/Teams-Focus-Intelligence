'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../..');
const M=new Function(fs.readFileSync(path.join(root,'src/operational/editor-ai-probe-model.js'),'utf8')+'\nreturn TfiAiProbeEditor;')();
const sample=JSON.parse(fs.readFileSync(path.join(root,'config/ai/probe.example.json'),'utf8'));
const clone=v=>JSON.parse(JSON.stringify(v));let checks=0;
const ok=(v)=>{assert.ok(v);checks++},reject=fn=>{assert.throws(fn);checks++};
const prepared=M.validate(sample);ok(prepared.Connections.length===4);
for(const c of prepared.Connections){ok(c.Endpoint.startsWith('https://'));ok(c.ApiKey==='');}
const priv=clone(sample);priv.Connections[0].ApiKey='TEST_ONLY_NOT_A_SECRET';ok(M.exportConfig(priv,true).includes('TEST_ONLY_NOT_A_SECRET'));ok(!M.exportConfig(priv,false).includes('TEST_ONLY_NOT_A_SECRET'));ok(priv.Connections[0].ApiKey==='TEST_ONLY_NOT_A_SECRET');
for(const [field,value] of [['ConnectionId','../bad'],['Model','x/../bad'],['TimeoutMs','30000'],['TimeoutMs',999],['MaxOutputTokens',1025],['ApiKey','line\nbreak'],['Provider','Custom'],['Enabled','true'],['Endpoint','https://evil.invalid/']]){const v=clone(sample);v.Connections[0][field]=value;reject(()=>M.validate(v));}
let d=clone(sample);d.Connections[1].ConnectionId='OPENAI';reject(()=>M.validate(d));
let extra=clone(sample);extra.Connections[0].Extra=true;reject(()=>M.validate(extra));
ok(M.parse('\ufeff'+JSON.stringify(sample)).Connections.length===4);reject(()=>M.parse(' '.repeat(262145)));
const diag={"Schema":"TFI.Ai.ProbeResult/1.0","AttemptId":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","Mode":"ExternalSyntheticProbe","Provider":"OpenAI","State":"Succeeded","StartedUtc":"2026-12-08T23:00:00.0000000Z","CompletedUtc":"2026-12-08T23:00:01.0000000Z","LatencyMs":1000,"NetworkAttempted":true,"HttpStatus":200,"InputTokens":null,"OutputTokens":4,"Retries":0};
ok(M.result(diag).InputTokens===null);reject(()=>M.result({...diag,ApiKey:'secret'}));reject(()=>M.result({...diag,NetworkAttempted:false}));reject(()=>M.result({...diag,State:'untrusted'}));ok(M.result({Schema:diag.Schema,State:'ConfigurationInvalid',NetworkAttempted:false}).State==='ConfigurationInvalid');
new Function(fs.readFileSync(path.join(root,'src/operational/editor-ai-probe-ui.js'),'utf8'));
console.log('TFI_AI_PROBE_EDITOR_OK checks='+checks);
