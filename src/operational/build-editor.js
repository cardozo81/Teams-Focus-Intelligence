'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'../..');
const dir=path.join(root,'src/operational');
const read=p=>fs.readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const hash=s=>crypto.createHash('sha256').update(s,'utf8').digest('base64');
const script=['editor-model.js','editor-fields.js','editor-structured-fields.js','editor-structured.js','editor-evidence.js','editor-ui.js','editor-demand.js','editor-ai-probe-model.js','editor-ai-probe-ui.js'].map(f=>read(path.join(dir,f))).join('\n');
const style=read(path.join(dir,'editor.css'));
const bundle=read(path.join(root,'config/operational.bundle.synthetic.example.json')).replace(/</g,'\\u003c').replace(/>/g,'\\u003e').replace(/&/g,'\\u0026');
const demand=read(path.join(root,'config/demand.synthetic.v1.json')).replace(/</g,'\\u003c').replace(/>/g,'\\u003e').replace(/&/g,'\\u0026');
const aiProbe=read(path.join(root,'config/ai/probe.example.json')).replace(/</g,'\\u003c').replace(/>/g,'\\u003e').replace(/&/g,'\\u0026');
if(/<\/script/i.test(script)||/<\/style/i.test(style))throw Error('TFI_OP_BUILD');
const html=read(path.join(dir,'editor.template.html')).replace(/@@(SCRIPT_HASH|STYLE_HASH|STYLE|BUNDLE|SCRIPT|DEMAND_PROFILE|AI_PROBE_SAMPLE)@@/g,(_,k)=>({SCRIPT_HASH:hash(script),STYLE_HASH:hash(style),STYLE:style,BUNDLE:bundle,SCRIPT:script,DEMAND_PROFILE:demand,AI_PROBE_SAMPLE:aiProbe})[k]);
const target=path.join(dir,'editor.html');
if(process.argv[2]==='--verify'){
 if(read(target)!==html)throw Error('Editor fora do build reproduzível.');
 console.log('TFI_6E_BUILD_OK');
}else if(process.argv[2]==='--build')fs.writeFileSync(target,html,'utf8');
else throw Error('Use --verify ou --build.');
