'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const dir=__dirname,root=path.resolve(dir,'../..');
const read=p=>fs.readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const hash=s=>crypto.createHash('sha256').update(s,'utf8').digest('base64');
const script=['editor-evidence.js','acquisition-model.js','acquisition-ui.js'].map(p=>read(path.join(dir,p))).join('\n');
const style=['editor.css','acquisition.css'].map(p=>read(path.join(dir,p))).join('\n');
const json=p=>read(path.join(root,'config',p)).replace(/</g,'\\u003c').replace(/>/g,'\\u003e').replace(/&/g,'\\u0026');
const esc=s=>s.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
const hints=json('acquisition.hints.json');
if(/<\/script/i.test(script)||/<\/style/i.test(style))throw Error('TFI_ACQ_BUILD');
const values={SCRIPT_HASH:hash(script),STYLE_HASH:hash(style),STYLE:style,SCRIPT:script,CONFIG:json('acquisition.example.json'),POLICY:json('outlook-client.example.json'),HINTS:hints,PREFERENCE_HINT:esc(JSON.parse(hints).Fields.hint_OutlookClientPreference)};
const html=read(path.join(dir,'acquisition.template.html')).replace(/@@([A-Z_]+)@@/g,(_,key)=>{if(!Object.hasOwn(values,key))throw Error('TFI_ACQ_BUILD');return values[key];});
const target=path.join(dir,'acquisition.html');
if(process.argv[2]==='--verify'){if(read(target)!==html)throw Error('Aquisição fora do build reproduzível.');console.log('TFI_ACQ_BUILD_OK');}
else if(process.argv[2]==='--build')fs.writeFileSync(target,html,'utf8');
else throw Error('Use --verify ou --build.');
