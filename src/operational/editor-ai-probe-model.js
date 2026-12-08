'use strict';
const TfiAiProbeEditor=(()=>{
 const schema='TFI.Ai.ProbeConfiguration/1.0';
 const providers=['OpenAI','Anthropic','DeepSeek','Gemini'];
 const fields=['ConnectionId','Provider','Enabled','Model','ApiKey','TimeoutMs','MaxOutputTokens'];
 const states=['ConfigurationInvalid','ConfigurationOrRuntimeError','Disabled','CredentialMissing','ConfigurationValidNotTested','Succeeded','InvalidResponse','IncompleteOrInvalidResponse','ConfigurationRejected','AuthenticationFailed','PaymentRequired','AuthorizationDenied','EndpointOrModelUnavailable','Timeout','RateLimitedOrQuotaExceeded','RedirectBlocked','ProviderError','HttpError','TransportOrResponseError'];
 const obj=x=>x!==null&&typeof x==='object'&&!Array.isArray(x);
 const exact=(x,required,optional=[])=>obj(x)&&required.every(k=>Object.hasOwn(x,k))&&Object.keys(x).every(k=>required.includes(k)||optional.includes(k));
 const id=x=>typeof x==='string'&&/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/.test(x)&&!/\s/.test(x);
 const model=x=>typeof x==='string'&&/^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$/.test(x)&&!/\s/.test(x);
 const key=x=>typeof x==='string'&&x.length<=4096&&!/[^\x21-\x7e]/.test(x);
 const integer=(x,min,max)=>Number.isSafeInteger(x)&&x>=min&&x<=max;
 function endpoint(provider,modelId){
  if(!model(modelId)||!providers.includes(provider))return null;
  return {OpenAI:'https://api.openai.com/v1/responses',Anthropic:'https://api.anthropic.com/v1/messages',DeepSeek:'https://api.deepseek.com/chat/completions',Gemini:'https://generativelanguage.googleapis.com/v1beta/models/'+modelId+':generateContent'}[provider];
 }
 function validate(v){
  if(!exact(v,['Schema','Connections'])||v.Schema!==schema||!Array.isArray(v.Connections)||v.Connections.length<1||v.Connections.length>32)throw Error('TFI_AI_PROBE_CONFIG');
  const seen=new Set();
  const connections=v.Connections.map(c=>{
   if(!exact(c,fields,['Endpoint'])||!id(c.ConnectionId)||seen.has(c.ConnectionId.toLowerCase())||
      !providers.includes(c.Provider)||typeof c.Enabled!=='boolean'||!model(c.Model)||!key(c.ApiKey)||
      !integer(c.TimeoutMs,1000,120000)||!integer(c.MaxOutputTokens,64,1024)||
      (Object.hasOwn(c,'Endpoint')&&c.Endpoint!==endpoint(c.Provider,c.Model)))throw Error('TFI_AI_PROBE_CONFIG');
   seen.add(c.ConnectionId.toLowerCase());
   return Object.fromEntries([...fields.map(k=>[k,c[k]]),['Endpoint',endpoint(c.Provider,c.Model)]]);
  });
  return {Schema:schema,Connections:connections};
 }
 function parse(raw){
  if(typeof raw!=='string'||raw.length>262144)throw Error('TFI_AI_PROBE_CONFIG');
  return validate(JSON.parse(raw.replace(/^\ufeff/,'')));
 }
 function exportConfig(value,includeSecrets=false){
  const v=validate(value);
  if(!includeSecrets)for(const c of v.Connections)c.ApiKey='';
  return JSON.stringify(v,null,2)+'\n';
 }
 const utc=x=>typeof x==='string'&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,7})?Z$/.test(x)&&Number.isFinite(Date.parse(x));
 const count=x=>x===null||integer(x,0,Number.MAX_SAFE_INTEGER);
 function result(v){
  const names=['Schema','AttemptId','Mode','Provider','State','StartedUtc','CompletedUtc','LatencyMs','NetworkAttempted','HttpStatus','InputTokens','OutputTokens','Retries'];
  if(!obj(v)||v.Schema!=='TFI.Ai.ProbeResult/1.0')throw Error('TFI_AI_PROBE_RESULT');
  if(exact(v,['Schema','State','NetworkAttempted'])&&v.State==='ConfigurationInvalid'&&v.NetworkAttempted===false)return {State:v.State,NetworkAttempted:false};
  if(!exact(v,names)||v.Mode!=='ExternalSyntheticProbe'||!providers.includes(v.Provider)||!states.includes(v.State)||
     typeof v.AttemptId!=='string'||!/^[a-f0-9]{32}$/.test(v.AttemptId)||!utc(v.StartedUtc)||!utc(v.CompletedUtc)||
     Date.parse(v.CompletedUtc)<Date.parse(v.StartedUtc)||!count(v.LatencyMs)||typeof v.NetworkAttempted!=='boolean'||
     !(v.HttpStatus===null||integer(v.HttpStatus,100,599))||!count(v.InputTokens)||!count(v.OutputTokens)||v.Retries!==0||
     (!v.NetworkAttempted&&(v.HttpStatus!==null||v.LatencyMs!==null||v.InputTokens!==null||v.OutputTokens!==null))||
     (v.State==='Succeeded'&&(!v.NetworkAttempted||v.HttpStatus===null||v.HttpStatus<200||v.HttpStatus>=300)))throw Error('TFI_AI_PROBE_RESULT');
  return Object.fromEntries(names.map(k=>[k,v[k]]));
 }
 return {schema,providers,endpoint,validate,parse,exportConfig,result};
})();
