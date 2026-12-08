'use strict';
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../..');
const read=p=>fs.readFileSync(path.join(root,p),'utf8');
const X=new Function(read('src/operational/editor-ai-probe-model.js')+'\n'+read('src/operational/editor-ai-evaluation-model.js')+'\nreturn TfiAiExternalEvaluationEditor;')();
const sample=JSON.parse(read('config/ai/external-evaluation.example.json'));
const clone=v=>JSON.parse(JSON.stringify(v));let checks=0;
const ok=(v)=>{if(!v)throw Error('TFI_AI_EVAL_TEST '+checks);checks++};
const reject=fn=>{let threw=false;try{fn()}catch{threw=true}ok(threw)};
ok(X.validate(sample).Routes.length===4);
ok(X.validate(sample).ConnectionConfiguration.Connections.length===4);
const privateValue=clone(sample);privateValue.ConnectionConfiguration.Connections[0].ApiKey='TEST_ONLY_NOT_A_SECRET';
ok(X.serialize(privateValue,true).includes('TEST_ONLY_NOT_A_SECRET'));
ok(!X.serialize(privateValue,false).includes('TEST_ONLY_NOT_A_SECRET'));
ok(privateValue.ConnectionConfiguration.Connections[0].ApiKey==='TEST_ONLY_NOT_A_SECRET');
for(const [key,value] of [['MaxCalls',33],['MaxCalls',0],['MaxCallsPerConnection',5],['MaxCallsPerMinute',5],['BudgetMicroUsd',0],['BudgetMicroUsd','40000'],['FailureThreshold',6]]){const v=clone(sample);v.Limits[key]=value;reject(()=>X.validate(v));}
for(const [key,value] of [['Channel','Other'],['ConnectionId','not-there'],['ReservationMicroUsd',40001],['ReservationMicroUsd',0]]){const v=clone(sample);v.Routes[0][key]=value;reject(()=>X.validate(v));}
let v=clone(sample);v.Routes[1].Channel=v.Routes[0].Channel;reject(()=>X.validate(v));
v=clone(sample);v.Routes=[];reject(()=>X.validate(v));
v=clone(sample);v.ConnectionConfiguration.Connections[0].Enabled=true;reject(()=>X.validate(v));
v.ConnectionConfiguration.Connections[0].Model='valid-model';ok(X.validate(v).Routes.length===4);
v=clone(sample);v.ConnectionConfiguration.Connections[0].Endpoint='https://unapproved.invalid';reject(()=>X.validate(v));
ok(X.parse('\ufeff'+JSON.stringify(sample)).Revision===sample.Revision);reject(()=>X.parse(' '.repeat(262145)));
v=clone(sample);v.Extra=true;reject(()=>X.validate(v));

new Function(read('src/operational/editor-ai-probe-ui.js'));
console.log('TFI_AI_EXTERNAL_EVAL_EDITOR_OK checks='+checks);
