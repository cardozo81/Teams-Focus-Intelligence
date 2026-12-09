'use strict';
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../..');
const read=p=>fs.readFileSync(path.join(root,p),'utf8');
const source=read('src/operational/editor-ai-probe-model.js'),uiSource=read('src/operational/editor-ai-probe-ui.js');
const sample=JSON.parse(read('config/ai/probe.international.example.json')),catalog=JSON.parse(read('config/ai/providers.v1.json')).Providers;

const M=new Function(source+'\nreturn TfiAiProbeEditor;')();
let n=0;const ok=(v,label)=>{if(!v)throw Error('TFI_AI_INTERNATIONAL '+label);n++};const reject=(fn,label)=>{let b=false;try{fn()}catch{b=true}ok(b,label)};
const validated=M.validate(sample);
ok(validated.Connections.length===16,'catalog');
ok(JSON.stringify(M.catalog)===JSON.stringify(catalog),'parity');
for(const c of validated.Connections){
 ok(!c.Enabled&&!c.ApiKey,'default disabled');ok(M.provider(c.Provider).Endpoint?c.Endpoint===M.provider(c.Provider).Endpoint.replace('{model}',c.Model):c.Endpoint==='','endpoint');
 reject(()=>M.validate({Schema:sample.Schema,Connections:[{...c,Endpoint:'https://example.invalid'}]}),'foreign host');
}
const make=(id,mid,Endpoint,Enabled=true)=>({Schema:sample.Schema,Connections:[{...sample.Connections.find(c=>c.Provider===id),Model:mid,Enabled,...(Endpoint===undefined?{}:{Endpoint})}]});
for(const [id,mid] of [['MiMo','mimo-v2.6-pro'],['Perplexity','openai/gpt-6.2-sol'],['Ollama','qwen3:8b'],['OpenRouter','anthropic/claude-test'],['OpenRouter','meta-llama/test:free'],['Fireworks','accounts/fireworks/models/test']])ok(M.validate(make(id,mid)).Connections[0].Model===mid,'qualified model');
for(const [id,mid] of [['Gemini','x/y'],['OpenAI','x/../y'],['OpenRouter','openrouter/auto'],['OpenRouter','OpenRouter/free'],['OpenRouter','a/b:ONLINE'],['OpenRouter','model'],['Groq','groq/compound-mini'],['Ollama','../bad'],['Perplexity','x//y'],['Perplexity','sonar'],['MiMo','a:b']])reject(()=>M.validate(make(id,mid)),'unsafe model');
ok(M.validate(make('AzureOpenAI','deployment','https://demo.openai.azure.com/openai/v1/responses')).Connections[0].Enabled,'azure');
ok(M.validate(make('Qwen','qwen','https://llm-test.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1/chat/completions')).Connections[0].Enabled,'qwen');
for(const [id,uri] of [['AzureOpenAI',''],['AzureOpenAI','https://demo.openai.azure.com.evil.test/openai/v1/responses'],['AzureOpenAI','https://demo.openai.azure.com/openai/v1/responses?x=1'],['Qwen','https://demo.ap-southeast-1.maas.aliyuncs.com:443/compatible-mode/v1/chat/completions'],['Ollama','http://192.168.1.2:11434/v1/chat/completions']])reject(()=>M.validate(make(id,'model',uri)),'bad endpoint');
const priv=make('MiMo','mimo-v2.6-pro');priv.Connections[0].ApiKey='TEST_ONLY';ok(!M.exportConfig(priv).includes('TEST_ONLY'),'redact');ok(M.exportConfig(priv,true).includes('TEST_ONLY'),'private');
const discovery={Schema:'TFI.Ai.ModelDiscovery/1.0',Provider:'MiMo',ConnectionId:'mimo',State:'Succeeded',ObservedUtc:'2026-12-08T23:00:01.0000000Z',NetworkAttempted:true,HttpStatus:200,Models:['mimo-v2.6-pro'],Partial:false,Rejected:0};
ok(M.discovery(discovery).Models[0]==='mimo-v2.6-pro','model discovery');
for(const v of [{...discovery,ApiKey:'SECRET'},{...discovery,Models:['x/../y']},{...discovery,Models:['x','x']},{...discovery,Models:Array.from({length:501},(_,i)=>'m'+i)},{...discovery,NetworkAttempted:false},{...discovery,Partial:null},{...discovery,State:'InvalidResponse'}])reject(()=>M.discovery(v),'invalid discovery');
ok(M.discovery({...discovery,State:'NotAuthorized',Models:[],NetworkAttempted:false,HttpStatus:null,Partial:null,Rejected:null}).Models.length===0,'dry discovery');
new Function(uiSource);

console.log('TFI_AI_INTERNATIONAL_EDITOR_OK checks='+n);
