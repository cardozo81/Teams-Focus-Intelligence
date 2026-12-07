'use strict';
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {parseLabEml,MAX_FILE}=require('./eml-lab.js');
function fail(code){throw Error(code)}
function readLab(file){
 if(process.platform!=='win32'||!path.isAbsolute(file)||!/^[a-z]:\\/i.test(file)||file.includes('..'))fail('TFI_EML_SCOPE');
 const full=path.resolve(file),dir=path.dirname(full),temp=fs.realpathSync.native(os.tmpdir());
 if(path.basename(full)!=='tfi-lab.eml'||!/^tfi-outlook-export-[a-f0-9]{32}$/.test(path.basename(dir))||path.dirname(dir).toLowerCase()!==temp.toLowerCase())fail('TFI_EML_SCOPE');
 // Não enumerar diretórios, não seguir redirecionamentos ou abrir arquivos de perfil.
 let current=dir;
 while(true){const st=fs.lstatSync(current);if(!st.isDirectory()||st.isSymbolicLink())fail('TFI_EML_SCOPE');const up=path.dirname(current);if(up===current)break;current=up;}
 if(fs.realpathSync.native(full).toLowerCase()!==full.toLowerCase())fail('TFI_EML_SCOPE');
 const before=fs.lstatSync(full);if(!before.isFile()||before.isSymbolicLink()||before.nlink!==1)fail('TFI_EML_SCOPE');
 if(before.size<1||before.size>MAX_FILE)fail('TFI_EML_LIMIT');
 const fd=fs.openSync(full,'r');
 try{
  const initial=fs.fstatSync(fd);
  const same=(a,b)=>a.ino===b.ino&&a.dev===b.dev&&a.size===b.size&&a.mtimeMs===b.mtimeMs&&a.ctimeMs===b.ctimeMs&&b.nlink===1;
  if(!same(before,initial))fail('TFI_EML_UNSTABLE');
  const buf=Buffer.alloc(initial.size);let offset=0;
  while(offset<buf.length){const n=fs.readSync(fd,buf,offset,buf.length-offset,offset);if(n<=0)fail('TFI_EML_UNSTABLE');offset+=n;}
  if(!same(initial,fs.fstatSync(fd))||!same(initial,fs.lstatSync(full)))fail('TFI_EML_UNSTABLE');
  return parseLabEml(buf.toString('latin1'));
 }finally{fs.closeSync(fd);}
}
try{
 if(process.argv.length!==4||process.argv[2]!=='--authorized-fictional-lab')fail('TFI_EML_AUTHORIZATION');
 const proof=readLab(process.argv[3]);
 console.log(JSON.stringify(proof));
}catch(e){
 const code=/^TFI_EML_[A-Z_]+$/.test(e?.message)?e.message:'TFI_EML_UNAVAILABLE';
 console.log(JSON.stringify({Schema:'TFI.OutlookExportLab.Proof/1.0',State:'Unavailable',SourceMode:'LocalExportLab',Surface:'OutlookEmail',Coverage:'Unknown',CanMonitorMailbox:false,Error:code}));process.exitCode=1;
}
