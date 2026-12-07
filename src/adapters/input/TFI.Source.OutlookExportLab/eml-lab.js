'use strict';
// Prova de exportação explícita fictícia, não leitor de cache, caixa ou agenda.
const MAX_FILE=4194304,MAX_TEXT=65536;
const fail=code=>{throw Error(code)};
const bad=(code='TFI_EML_FORMAT')=>fail(code);
function headerBlock(raw){
 const i=raw.indexOf('\n\n');if(i<0||i>65536)bad();
 const lines=raw.slice(0,i).split('\n');if(lines.length>512)bad('TFI_EML_LIMIT');
 const h=new Map();let current=null;
 for(const line of lines){
  if(line.length>8192||/[\x00-\x08\x0b-\x1f\x7f]/.test(line))bad();
  if(/^[ \t]/.test(line)){if(!current)bad();const vals=h.get(current);vals[vals.length-1]+=' '+line.trim();continue;}
  const m=/^([!-9;-~]+):[ \t]*(.*)$/.exec(line);if(!m)bad();
  current=m[1].toLowerCase();const list=h.get(current)||[];list.push(m[2]);h.set(current,list);
 }
 return {h,body:raw.slice(i+2)};
}
function single(h,k,def=''){
 const list=h.get(k);if(!list)return def;if(list.length!==1||list[0].length>16384)bad();return list[0];
}
function media(raw){
 const m=/^\s*([a-z0-9!#$%&'*+.^_\x60|~-]+(?:\/[a-z0-9!#$%&'*+.^_\x60|~-]+)?)/i.exec(raw);
 if(!m)bad();let rest=raw.slice(m[0].length),params=Object.create(null);
 while(rest.trim()){
  const p=/^\s*;\s*([a-z0-9!#$%&'*+.^_\x60|~-]+)\s*=\s*(?:"((?:[^"\\\r\n]|\\.)*)"|([a-z0-9!#$%&'*+.^_\x60|~-]+))/i.exec(rest);
  if(!p)bad();const k=p[1].toLowerCase();if(Object.prototype.hasOwnProperty.call(params,k))bad();
  params[k]=p[2]!==undefined?p[2].replace(/\\(.)/g,'$1'):p[3];rest=rest.slice(p[0].length);
 }
 return {type:m[1].toLowerCase(),params};
}
function base64(raw){
 const s=raw.replace(/[ \t\n]/g,'');
 if(!/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(s))bad('TFI_EML_ENCODING');
 const a='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';let out='';
 for(let i=0;i<s.length;i+=4){
  const n=(a.indexOf(s[i])<<18)|(a.indexOf(s[i+1])<<12)|((s[i+2]==='='?0:a.indexOf(s[i+2]))<<6)|(s[i+3]==='='?0:a.indexOf(s[i+3]));
  out+=String.fromCharCode((n>>>16)&255);if(s[i+2]!=='=')out+=String.fromCharCode((n>>>8)&255);if(s[i+3]!=='=')out+=String.fromCharCode(n&255);
 }
 return out;
}
function qp(raw,header=false){
 let s=header?raw.replace(/_/g,' '):raw.replace(/=\n/g,'');
 if(/=(?![a-f0-9]{2})/i.test(s))bad('TFI_EML_ENCODING');
 return s.replace(/=([a-f0-9]{2})/gi,(_,v)=>String.fromCharCode(parseInt(v,16)));
}
const cp1252=[8364,129,8218,402,8222,8230,8224,8225,710,8240,352,8249,338,141,381,143,144,8216,8217,8220,8221,8226,8211,8212,732,8482,353,8250,339,157,382,376];
function text(raw,charset){
 if(raw.length>MAX_TEXT)bad('TFI_EML_LIMIT');
 const c=charset.toLowerCase();
 if(c==='us-ascii'||c==='ascii'){if(/[^\x00-\x7f]/.test(raw))bad('TFI_EML_ENCODING');return raw;}
 if(c==='iso-8859-1'||c==='latin1')return raw;
 if(c==='windows-1252'||c==='cp1252')return raw.replace(/[\x80-\x9f]/g,x=>String.fromCharCode(cp1252[x.charCodeAt(0)-128]));
 if(c==='utf-8'||c==='utf8'){
  try{return decodeURIComponent(Array.from(raw,x=>'%'+x.charCodeAt(0).toString(16).padStart(2,'0')).join(''));}catch{bad('TFI_EML_ENCODING');}
 }
 bad('TFI_EML_CHARSET');
}
function subject(raw){
 if(raw.length>4096)bad('TFI_EML_LIMIT');
 const s=raw.replace(/(\?=)[ \t]+(?==\?)/g,'$1').replace(/=\?([^? \t]+)\?([bq])\?([^?]*)\?=/gi,(_,cs,enc,v)=>text(enc.toLowerCase()==='b'?base64(v):qp(v,true),cs));
 if(s.includes('=?'))bad('TFI_EML_ENCODING');
 // Raw non-ASCII header is accepted only as strict UTF-8 when no encoded words were used.
 return !raw.includes('=?')&&/[^\x00-\x7f]/.test(s)?text(s,'utf-8'):s;
}
function decodePlain(body,enc,charset){
 if(body.length>262144)bad('TFI_EML_LIMIT');
 let raw=body;
 switch(enc.toLowerCase()){
 case 'base64':raw=base64(body);break;
 case 'quoted-printable':raw=qp(body);break;
 case '7bit':if(/[^\x00-\x7f]/.test(body))bad('TFI_EML_ENCODING');break;
 case '8bit':break;
 default:bad('TFI_EML_ENCODING');
 }
 const decoded=text(raw,charset);if(/[\x00-\x08\x0b-\x0c\x0e-\x1f\x7f]/.test(decoded))bad('TFI_EML_ENCODING');return decoded;
}
function splitMultipart(body,boundary){
 if(typeof boundary!=='string'||!/^[\x20-\x7e]{1,70}$/.test(boundary)||boundary.endsWith(' '))bad();
 const start='--'+boundary,end=start+'--',lines=body.split('\n');
 if(lines.length>100000)bad('TFI_EML_LIMIT');
 let chunk=null,closed=false,parts=[];
 for(const l of lines){
  const line=l.replace(/[ \t]+$/,'');
  if(line===start||line===end){
   if(chunk!==null){parts.push(chunk.join('\n'));if(parts.length>32)bad('TFI_EML_LIMIT');}
   if(line===end){closed=true;break;}
   chunk=[];
  }else if(chunk!==null)chunk.push(l);
 }
 if(!closed||!parts.length)bad('TFI_EML_MULTIPART');return parts;
}
function parseLabEml(raw){
 if(typeof raw!=='string'||!raw.length||raw.length>MAX_FILE||/[^\x00-\xff]/.test(raw))bad('TFI_EML_LIMIT');
 raw=raw.replace(/\r\n/g,'\n');if(raw.includes('\r'))bad();
 const root=headerBlock(raw),sub=subject(single(root.h,'subject'));
 if(!sub.startsWith('TFI-LAB-'))bad('TFI_EML_FIXTURE');
 let count=0,ignored=0;const plain=[];
 function visit(part,depth){
  if(++count>32||depth>4)bad('TFI_EML_LIMIT');
  const ct=media(single(part.h,'content-type','text/plain; charset=us-ascii'));
  const disp=single(part.h,'content-disposition');const d=disp?media(disp):null;
  if((d&&(d.type!=='inline'||Object.keys(d.params).some(k=>k.startsWith('filename'))))||Object.keys(ct.params).some(k=>k.startsWith('name'))){ignored++;return;}
  const encoding=single(part.h,'content-transfer-encoding','7bit').trim();
  if(ct.type.startsWith('multipart/')){
   if(!['multipart/mixed','multipart/alternative','multipart/related'].includes(ct.type)||!['7bit','8bit','binary'].includes(encoding.toLowerCase()))bad('TFI_EML_MULTIPART');
   for(const p of splitMultipart(part.body,ct.params.boundary))visit(headerBlock(p),depth+1);
  }else if(ct.type==='text/plain')plain.push(decodePlain(part.body,encoding,ct.params.charset||'us-ascii'));
  else ignored++;
 }
 visit(root,0);
 if(plain.length!==1)bad(plain.length?'TFI_EML_AMBIGUOUS':'TFI_EML_NO_PLAIN_TEXT');
 if(!plain[0].includes('TFI-LAB-BODY'))bad('TFI_EML_FIXTURE');
 const messageId=single(root.h,'message-id'),date=single(root.h,'date');
 return {Schema:'TFI.OutlookExportLab.Proof/1.0',State:'TextVerified',SourceMode:'LocalExportLab',Surface:'OutlookEmail',Coverage:'Unknown',
  SubjectMarkerVerified:true,BodyMarkerVerified:true,MessageIdPresent:/^<[^<>\s@]+@[^<>\s@]+>$/.test(messageId),DateOffsetExplicit:/(?:[+-]\d{4}|GMT|UT)(?:\s*\([^()\r\n]*\))?$/i.test(date),
  PlainTextParts:plain.length,IgnoredParts:ignored,CanMonitorMailbox:false,Error:null};
}
module.exports={parseLabEml,MAX_FILE};
