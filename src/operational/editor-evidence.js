'use strict';
const TfiOperationalEvidence=(()=>{
 // SHA-256 dos bytes exatos; associação de conteúdo, não assinatura de origem.
 function digest(bytes){
  const b=Array.from(bytes),bits=b.length*8;b.push(128);while(b.length%64!==56)b.push(0);
  for(let i=7;i>=0;i--)b.push(Math.floor(bits/2**(i*8))&255);
  const h=[],k=[];for(let n=2;k.length<64;n++){let prime=true;for(let d=2;d*d<=n;d++)if(n%d===0){prime=false;break;}if(!prime)continue;if(h.length<8)h.push((Math.sqrt(n)%1*2**32)>>>0);k.push((Math.cbrt(n)%1*2**32)>>>0);}
  const rr=(x,n)=>(x>>>n)|(x<<(32-n));
  for(let j=0;j<b.length;j+=64){const w=[];for(let i=0;i<16;i++)w.push((b[j+4*i]<<24)|(b[j+4*i+1]<<16)|(b[j+4*i+2]<<8)|b[j+4*i+3]);for(let i=16;i<64;i++){const x=w[i-15],y=w[i-2];w.push(((rr(x,7)^rr(x,18)^(x>>>3))+(rr(y,17)^rr(y,19)^(y>>>10))+w[i-16]+w[i-7])|0);}
   let [a,c,d,e,f,g,l,q]=h;for(let i=0;i<64;i++){const t=(q+(rr(f,6)^rr(f,11)^rr(f,25))+((f&g)^(~f&l))+k[i]+w[i])|0,u=((rr(a,2)^rr(a,13)^rr(a,22))+((a&c)^(a&d)^(c&d)))|0;q=l;l=g;g=f;f=(e+t)|0;e=d;d=c;c=a;a=(t+u)|0;}[a,c,d,e,f,g,l,q].forEach((v,i)=>h[i]=(h[i]+v)|0);
  }return h.map(v=>(v>>>0).toString(16).padStart(8,'0')).join('');
 }
 const fingerprint=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
 const revision=v=>typeof v==='string'&&/^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$/.test(v);
 function plan(v){
  if(!v||!['TFI.Operational.Plan/1.0','TFI.Operational.Plan/1.1'].includes(v.Schema)||v.State!=='ValidatedSyntheticConfiguration'||v.RealSources!=='Prohibited'||v.Sound!=='Disabled'||!fingerprint(v.Fingerprint)||!revision(v.Revision))throw Error('Plano sintético nativo esperado.');
  return {revision:v.Revision,fingerprint:v.Fingerprint,schema:v.Schema};
 }
 function history(v){
  const list=Array.isArray(v)?v:[v];
  if(!list.length||list.length>4096||list.some(x=>!x||!revision(x.Revision)||!fingerprint(x.Fingerprint)||typeof x.RegisteredUtc!=='string'||x.RegisteredUtc.length>64))throw Error('Histórico de revisões esperado.');
  return list.map(x=>({revision:x.Revision,fingerprint:x.Fingerprint}));
 }
 function parse(kind,raw){
  if(typeof raw!=='string'||raw.length>262144)throw Error('Evidência acima do limite.');
  const v=JSON.parse(raw.replace(/^\ufeff/,''));
  if(kind==='plan')return plan(v);
  if(kind==='history')return history(v);
  if(kind==='status'){
   const p=plan(v?.Plan);
   if(v.ActiveFingerprint!==p.fingerprint||typeof v.Name!=='string'||!/^wave05-ai-[a-f0-9]{32}$/.test(v.Name)||typeof v.DatabaseId!=='string'||!/^[a-f0-9]{32}$/.test(v.DatabaseId))throw Error('Status sem vínculo coerente.');
   return {...p,lab:v.Name,databaseId:v.DatabaseId};
  }
  throw Error('Tipo de evidência desconhecido.');
 }
 function match(payload,bundle,evidence){
  if(!payload||payload.snapshot!==JSON.stringify(bundle))return {plan:false,history:false,status:false};
  const matches=v=>v?.fingerprint===payload.fingerprint&&v.revision===bundle.Revision;
  const validPlan=v=>matches(v)&&v.schema===(bundle.Schema==='TFI.Operational.Bundle/1.1'?'TFI.Operational.Plan/1.1':'TFI.Operational.Plan/1.0');
  return {plan:validPlan(evidence.plan)||validPlan(evidence.status),history:(evidence.history??[]).some(matches),status:validPlan(evidence.status)};
 }
 return {digest,parse,match};
})();
