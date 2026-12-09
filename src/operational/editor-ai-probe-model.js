'use strict';
const TfiAiProbeEditor=(()=>{
 const schema='TFI.Ai.ProbeConfiguration/1.0';
 // Generated from config/ai/providers.v1.json; build verifies equality.
 const catalog=Object.freeze([{"Id":"OpenAI","Label":"ChatGPT / OpenAI","Protocol":"Responses","Endpoint":"https://api.openai.com/v1/responses","Auth":"Bearer","OutputParameter":"max_output_tokens","ModelKind":"Simple","Documentation":"https://developers.openai.com/api/reference/resources/responses/methods/create"},{"Id":"Anthropic","Label":"Claude / Anthropic","Protocol":"Messages","Endpoint":"https://api.anthropic.com/v1/messages","Auth":"Anthropic","OutputParameter":"max_tokens","ModelKind":"Simple","Documentation":"https://platform.claude.com/docs/en/api/messages/create"},{"Id":"MiMo","Label":"Xiaomi MiMo","Protocol":"Chat","Endpoint":"https://api.xiaomimimo.com/v1/chat/completions","Auth":"ApiKey","OutputParameter":"max_completion_tokens","ModelKind":"Simple","Documentation":"https://mimo.mi.com/docs/en-US/api/chat/openai-api-post"},{"Id":"DeepSeek","Label":"DeepSeek","Protocol":"Chat","Endpoint":"https://api.deepseek.com/chat/completions","Auth":"Bearer","OutputParameter":"max_tokens","ModelKind":"Simple","Documentation":"https://api-docs.deepseek.com/api/create-chat-completion/"},{"Id":"Perplexity","Label":"Perplexity Agent API","Protocol":"Responses","Endpoint":"https://api.perplexity.ai/v1/responses","Auth":"Bearer","OutputParameter":"max_output_tokens","ModelKind":"Qualified","Documentation":"https://docs.perplexity.ai/docs/agent-api/openai-compatibility"},{"Id":"Gemini","Label":"Google Gemini","Protocol":"Gemini","Endpoint":"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent","Auth":"Google","OutputParameter":"maxOutputTokens","ModelKind":"Simple","Documentation":"https://ai.google.dev/api/generate-content"},{"Id":"xAI","Label":"Grok / xAI","Protocol":"Chat","Endpoint":"https://api.x.ai/v1/chat/completions","Auth":"Bearer","OutputParameter":"max_tokens","ModelKind":"Simple","Documentation":"https://docs.grok.com/developers/rest-api-reference/inference/chat-completions"},{"Id":"Mistral","Label":"Mistral AI / Le Chat","Protocol":"Chat","Endpoint":"https://api.mistral.ai/v1/chat/completions","Auth":"Bearer","OutputParameter":"max_tokens","ModelKind":"Simple","Documentation":"https://docs.mistral.ai/api/endpoint/chat"},{"Id":"Groq","Label":"Groq","Protocol":"Chat","Endpoint":"https://api.groq.com/openai/v1/chat/completions","Auth":"Bearer","OutputParameter":"max_completion_tokens","ModelKind":"Qualified","Documentation":"https://console.groq.com/docs/api-reference"},{"Id":"OpenRouter","Label":"OpenRouter (gateway)","Protocol":"Chat","Endpoint":"https://openrouter.ai/api/v1/chat/completions","Auth":"Bearer","OutputParameter":"max_tokens","ModelKind":"Qualified","Documentation":"https://openrouter.ai/docs/api/api-reference/chat/send-chat-completion-request"},{"Id":"Together","Label":"Together AI","Protocol":"Chat","Endpoint":"https://api.together.ai/v1/chat/completions","Auth":"Bearer","OutputParameter":"max_tokens","ModelKind":"Qualified","Documentation":"https://docs.together.ai/reference/chat-completions"},{"Id":"Fireworks","Label":"Fireworks AI","Protocol":"Chat","Endpoint":"https://api.fireworks.ai/inference/v1/chat/completions","Auth":"Bearer","OutputParameter":"max_tokens","ModelKind":"Qualified","Documentation":"https://fireworksai.readme.io/reference/createchatcompletion"},{"Id":"AzureOpenAI","Label":"Azure OpenAI / Microsoft Foundry","Protocol":"Responses","Endpoint":"","Auth":"ApiKey","OutputParameter":"max_output_tokens","ModelKind":"Simple","Documentation":"https://learn.microsoft.com/en-us/azure/foundry/openai/how-to/responses"},{"Id":"Qwen","Label":"Qwen / Alibaba Cloud Model Studio","Protocol":"Chat","Endpoint":"","Auth":"Bearer","OutputParameter":"max_tokens","ModelKind":"Simple","Documentation":"https://www.alibabacloud.com/help/en/model-studio/compatibility-of-openai-with-dashscope"},{"Id":"Ollama","Label":"Ollama (loopback)","Protocol":"Chat","Endpoint":"http://127.0.0.1:11434/v1/chat/completions","Auth":"OptionalBearer","OutputParameter":"max_tokens","ModelKind":"Qualified","Documentation":"https://docs.ollama.com/api/openai-compatibility"},{"Id":"LMStudio","Label":"LM Studio (loopback)","Protocol":"Chat","Endpoint":"http://127.0.0.1:1234/v1/chat/completions","Auth":"OptionalBearer","OutputParameter":"max_tokens","ModelKind":"Qualified","Documentation":"https://lmstudio.ai/docs/developer/openai-compat"}].map(Object.freeze));
 const providers=Object.freeze(catalog.map(p=>p.Id));
 const provider=id=>catalog.find(p=>p.Id===id);
 const fields=['ConnectionId','Provider','Enabled','Model','ApiKey','TimeoutMs','MaxOutputTokens'];
 const states=['ConfigurationInvalid','ConfigurationOrRuntimeError','Disabled','CredentialMissing','ConfigurationValidNotTested','Succeeded','InvalidResponse','IncompleteOrInvalidResponse','ConfigurationRejected','AuthenticationFailed','PaymentRequired','AuthorizationDenied','EndpointOrModelUnavailable','Timeout','RateLimitedOrQuotaExceeded','RedirectBlocked','ProviderError','HttpError','TransportOrResponseError'];
 const obj=x=>x!==null&&typeof x==='object'&&!Array.isArray(x);
 const exact=(x,required,optional=[])=>obj(x)&&required.every(k=>Object.hasOwn(x,k))&&Object.keys(x).every(k=>required.includes(k)||optional.includes(k));
 const id=x=>typeof x==='string'&&/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/.test(x)&&!/\s/.test(x);
 function model(x,p){
  if(typeof x!=='string'||x.length>128||x.includes('..')||/\s/.test(x)||!p)return false;
  if(p.ModelKind==='Simple')return /^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$/.test(x);
  if(!/^[A-Za-z0-9][A-Za-z0-9_.-]*(?:\/[A-Za-z0-9][A-Za-z0-9_.-]*)*(?::[A-Za-z0-9][A-Za-z0-9_.-]*)?$/.test(x))return false;
  if(p.Id==='OpenRouter'&&(/^openrouter\//i.test(x)||/:(?:online|nitro|floor)$/i.test(x)))return false;
  if(p.Id==='Groq'&&/^groq\/compound/i.test(x))return false;
  if(['OpenRouter','Perplexity'].includes(p.Id)&&x!=='REPLACE_WITH_MODEL_ID'&&!x.includes('/'))return false;
  return true;
 }
 const key=x=>typeof x==='string'&&x.length<=4096&&!/[^\x21-\x7e]/.test(x);
 const integer=(x,min,max)=>Number.isSafeInteger(x)&&x>=min&&x<=max;
 function endpoint(providerId,modelId,declared='',enabled=false){
  const p=provider(providerId);
  if(!model(modelId,p)||typeof declared!=='string'||/\s/.test(declared))return null;
  if(!p.Endpoint){
   if(!declared&&!enabled)return '';
   const pattern=p.Id==='AzureOpenAI'?/^https:\/\/[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.openai\.azure\.com\/openai\/v1\/responses$/:/^https:\/\/[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.(?:ap-southeast-1|cn-beijing|cn-hongkong|us-east-1|ap-northeast-1)\.maas\.aliyuncs\.com\/compatible-mode\/v1\/chat\/completions$/;
   return pattern.test(declared)?declared:null;
  }
  const uri=p.Endpoint.replace('{model}',modelId);
  return !declared||declared===uri?uri:null;
 }
 function validate(v){
  if(!exact(v,['Schema','Connections'])||v.Schema!==schema||!Array.isArray(v.Connections)||v.Connections.length<1||v.Connections.length>32)throw Error('TFI_AI_PROBE_CONFIG');
  const seen=new Set();
  const connections=v.Connections.map(c=>{
   if(!exact(c,fields,['Endpoint'])||!id(c.ConnectionId)||seen.has(c.ConnectionId.toLowerCase())||
      !providers.includes(c.Provider)||typeof c.Enabled!=='boolean'||!model(c.Model,provider(c.Provider))||!key(c.ApiKey)||
      !integer(c.TimeoutMs,1000,120000)||!integer(c.MaxOutputTokens,64,1024)||
      endpoint(c.Provider,c.Model,Object.hasOwn(c,'Endpoint')?c.Endpoint:'',c.Enabled)===null)throw Error('TFI_AI_PROBE_CONFIG');
   seen.add(c.ConnectionId.toLowerCase());
   return Object.fromEntries([...fields.map(k=>[k,c[k]]),['Endpoint',endpoint(c.Provider,c.Model,Object.hasOwn(c,'Endpoint')?c.Endpoint:'',c.Enabled)]]);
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
 function discovery(v){
  const names=['Schema','Provider','ConnectionId','State','ObservedUtc','NetworkAttempted','HttpStatus','Models','Partial','Rejected'];
  if(!obj(v)||v.Schema!=='TFI.Ai.ModelDiscovery/1.0')throw Error('TFI_AI_MODELS_RESULT');
  if(exact(v,['Schema','State','NetworkAttempted'])&&v.State==='ConfigurationInvalid'&&v.NetworkAttempted===false)return {State:v.State,Models:[]};
  if(!exact(v,names)||!providers.includes(v.Provider)||!id(v.ConnectionId)||![...states,'NotAuthorized','NotSupported'].includes(v.State)||
    !utc(v.ObservedUtc)||typeof v.NetworkAttempted!=='boolean'||!(v.HttpStatus===null||integer(v.HttpStatus,100,599))||
    !Array.isArray(v.Models)||v.Models.length>500||new Set(v.Models).size!==v.Models.length||
    v.Models.some(m=>m==='REPLACE_WITH_MODEL_ID'||!model(m,provider(v.Provider)))||
    !(v.Partial===null||typeof v.Partial==='boolean')||!count(v.Rejected))throw Error('TFI_AI_MODELS_RESULT');
  if(v.State==='Succeeded'){
    if(!v.NetworkAttempted||v.HttpStatus===null||v.HttpStatus<200||v.HttpStatus>=300||typeof v.Partial!=='boolean'||v.Rejected===null)throw Error('TFI_AI_MODELS_RESULT');
  }else if(v.Models.length||v.Partial!==null||v.Rejected!==null)throw Error('TFI_AI_MODELS_RESULT');
  if(!v.NetworkAttempted&&v.HttpStatus!==null)throw Error('TFI_AI_MODELS_RESULT');
  return Object.fromEntries(names.map(k=>[k,v[k]]));
 }
 return {schema,catalog,providers,provider,endpoint,validate,parse,exportConfig,result,discovery};
})();
