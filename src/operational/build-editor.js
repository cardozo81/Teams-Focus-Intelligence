'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'../..');
const dir=path.join(root,'src/operational');
const read=p=>fs.readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const hash=s=>crypto.createHash('sha256').update(s,'utf8').digest('base64');
const script=read(path.join(dir,'editor-model.js'))+'\n'+read(path.join(dir,'editor-fields.js'))+'\n'+read(path.join(dir,'editor-structured-fields.js'))+'\n'+read(path.join(dir,'editor-structured.js'))+'\n'+read(path.join(dir,'editor-evidence.js'))+'\n'+read(path.join(dir,'editor-ui.js'));
const style=read(path.join(dir,'editor.css'));
const bundle=read(path.join(root,'config/operational.bundle.synthetic.example.json')).replace(/</g,'\\u003c').replace(/>/g,'\\u003e').replace(/&/g,'\\u0026');
if(/<\/script/i.test(script)||/<\/style/i.test(style))throw Error('TFI_OP_BUILD');
const html=read(path.join(dir,'editor.template.html')).replace(/@@(SCRIPT_HASH|STYLE_HASH|STYLE|BUNDLE|SCRIPT)@@/g,(_,k)=>({SCRIPT_HASH:hash(script),STYLE_HASH:hash(style),STYLE:style,BUNDLE:bundle,SCRIPT:script})[k]);
const target=path.join(dir,'editor.html');
if(process.argv[2]==='--verify'){
 if(read(target)!==html)throw Error('Editor fora do build reproduzível.');
 console.log('TFI_6E_BUILD_OK');
}else if(process.argv[2]==='--build')fs.writeFileSync(target,html,'utf8');
else throw Error('Use --verify ou --build.');
