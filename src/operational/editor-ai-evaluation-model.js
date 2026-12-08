'use strict';
const TfiAiExternalEvaluationEditor=(()=>{
 const schema='TFI.Ai.ExternalEvaluation/1.0',channels=['TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda'];
 const obj=v=>v!==null&&typeof v==='object'&&!Array.isArray(v);
 const exact=(v,keys)=>obj(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
 const integer=(v,min,max)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
 const id=v=>typeof v==='string'&&/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/.test(v)&&!/\s/.test(v);
 function validate(v){
  if(!exact(v,['Schema','Revision','ConnectionConfiguration','Routes','Limits'])||v.Schema!==schema||!id(v.Revision)||
    !Array.isArray(v.Routes)||v.Routes.length<1||v.Routes.length>4)throw Error('TFI_AI_EXTERNAL_CONFIG');
  const l=v.Limits;
  if(!exact(l,['MaxCalls','MaxCallsPerConnection','MaxCallsPerMinute','BudgetMicroUsd','FailureThreshold'])||
    !integer(l.MaxCalls,1,32)||!integer(l.MaxCallsPerConnection,1,l.MaxCalls)||!integer(l.MaxCallsPerMinute,1,l.MaxCalls)||
    !integer(l.BudgetMicroUsd,1,100000000)||!integer(l.FailureThreshold,1,5))throw Error('TFI_AI_EXTERNAL_CONFIG');
  const c=TfiAiProbeEditor.validate(v.ConnectionConfiguration),seen=new Set();
  const routes=v.Routes.map(r=>{
   if(!exact(r,['Channel','ConnectionId','ReservationMicroUsd'])||!channels.includes(r.Channel)||seen.has(r.Channel)||
      !integer(r.ReservationMicroUsd,1,l.BudgetMicroUsd)||!id(r.ConnectionId))throw Error('TFI_AI_EXTERNAL_CONFIG');
   const connection=c.Connections.find(x=>x.ConnectionId===r.ConnectionId);
   if(!connection||(connection.Enabled&&connection.Model==='REPLACE_WITH_MODEL_ID'))throw Error('TFI_AI_EXTERNAL_CONFIG');
   seen.add(r.Channel);return {...r};
  });
  return {Schema:schema,Revision:v.Revision,ConnectionConfiguration:c,Routes:routes,Limits:{...l}};
 }
 function parse(raw){
  if(typeof raw!=='string'||raw.length>262144)throw Error('TFI_AI_EXTERNAL_CONFIG');
  return validate(JSON.parse(raw.replace(/^\ufeff/,'')));
 }
 function serialize(v,includeSecrets=false){
  const result=validate(v);
  if(!includeSecrets)for(const c of result.ConnectionConfiguration.Connections)c.ApiKey='';
  return JSON.stringify(result,null,2)+'\n';
 }
 return {schema,channels,validate,parse,serialize};
})();
