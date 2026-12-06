'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
async function runTests(assets,template,bundle,html,css,encode,decode,independentHash){
 const checks=[];function ok(x,label){if(!x)throw Error(label);checks.push(label);}
 const eq=(a,b,label)=>ok(JSON.stringify(a)===JSON.stringify(b),label+' ('+JSON.stringify(a)+' vs '+JSON.stringify(b)+')');
 const [E,D,V]=Function(assets.slice(0,-1).join('\n')+'\nreturn [TfiOperationalEditor,TfiOperationalStructured,TfiOperationalEvidence]')();
 const original=JSON.parse(bundle),clone=x=>JSON.parse(JSON.stringify(x)),validate=b=>D.check(E.check(b));
 const reject=(label,mut)=>{let rejected=false;const b=clone(original);mut(b);try{validate(b)}catch(e){rejected=true}ok(rejected,label)};
 validate(original);validate(E.enablePreferences(original));ok(true,'bundles 1.0/1.1');
 ok(html.includes('<script>'+assets.join('\n')+'</script>')&&html.includes('<style>'+css+'</style>'),'ativos embutidos');
 eq(D.specs.reduce((n,s)=>n+s.fields.filter(f=>f.type!=='fixed').length,0),68,'tipos de campo estruturado');
 ok(D.specs.every(s=>s.reference&&s.fields.every(f=>f.short&&f.detail)),'catálogo e helpers');
 for(const str of ['','abc','São Paulo 😀',bundle,html]){
  const hash=V.digest(encode(str));if(independentHash)eq(hash,independentHash(str),'SHA-256 independente '+str.length);
  else if(str==='abc')eq(hash,'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad','SHA-256 abc');
  else if(str==='')eq(hash,'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855','SHA-256 vazio');
 }
 reject('esforço incompatível',b=>b.Configuration.Ai.Profiles[0].Effort='Minimal');
 reject('temperatura incompatível',b=>b.Configuration.Ai.Profiles[1].Temperature=1);
 reject('entrada acima da capacidade',b=>b.Configuration.Ai.Profiles[0].InputLimit=9999);
 reject('perfil padrão de outro provedor',b=>b.Configuration.Ai.Providers[0].DefaultProfile='careful');
 reject('versão inexistente',b=>b.Configuration.Ai.Routing[0].PromptVersion='999.0');
 reject('tarefa prospectiva',b=>b.Configuration.Ai.Routing[0].Task='Insights');
 reject('credencial real',b=>b.Configuration.Ai.Profiles[0].CredentialRef='real');
 reject('fallback externo',b=>b.Configuration.Ai.Security.AllowProviderFallback=true);
 reject('cooldown',b=>b.Configuration.Ai.Limits.CooldownSeconds=86401);
 reject('orçamento zero',b=>b.Configuration.Ai.Limits.PerRun=0);
 reject('jornada sobreposta',b=>b.Configuration.Calendar.WorkIntervals[1].Start='11:00');
 reject('feriado duplicado',b=>b.Configuration.Calendar.Holidays=['2026-12-07','2026-12-07']);
 reject('categoria repetida',b=>b.Configuration.Calendar.Classification.Rules[1].Category=b.Configuration.Calendar.Classification.Rules[0].Category);
 reject('alias real',b=>b.Configuration.Outlook.SemanticProfile.Aliases=['real@example.com']);
 reject('prompt duplicado',b=>b.PromptCatalog.Prompts.push(b.PromptCatalog.Prompts[0]));
 reject('canal de prompt inválido',b=>b.PromptCatalog.Prompts[0].Channels=['TeamsAgenda']);
 reject('cenário inexistente',b=>b.Configuration.Teams.ScenarioIds=['SIM-999']);
 reject('identidade física duplicada',b=>b.Configuration.Outlook.InstanceId=b.Configuration.Teams.InstanceId.toUpperCase());
 const nullable=clone(original);nullable.Configuration.Outlook.SemanticProfile=null;validate(nullable);ok(true,'perfil nulo Outlook');
 // DOM simulado; não prova renderização, CSP aplicada ou acessibilidade.
 class El{
  constructor(id='',tag='',attrs=''){this.id=id;this.tag=tag;this.type=attrs.match(/type="([^"]+)"/)?.[1]??'';this.checked=/\bchecked\b/.test(attrs);this.disabled=false;this.hidden=/\bhidden\b/.test(attrs);this.validity={badInput:false};this.children=[];this.events={};this.dataset={};this.attributes={};this.className='';this.textContent='';this._value='';this.files=[];this.parent=null;this.selected=false;this.multiple=false;this.classList={toggle:n=>{const a=this.className.split(' ').filter(Boolean);const yes=a.includes(n);this.className=yes?a.filter(v=>v!==n).join(' '):a.concat(n).join(' ');return !yes;}};}
  get options(){return this.children.filter(c=>c.tag==='option')}
  get value(){return this.tag==='select'?this.options.find(o=>o.selected)?.value??'':this._value}
  set value(v){v=String(v??'');if(this.tag==='select'){for(const o of this.options)o.selected=o.value===v;}else this._value=v;}
  addEventListener(name,fn){(this.events[name]??=[]).push(fn)}
  async dispatch(name){for(const fn of this.events[name]??[])await fn({target:this,preventDefault(){}})}
  async click(){if(this.disabled)return;if(this.type==='checkbox'){this.checked=!this.checked;await this.dispatch('input');await this.dispatch('change');}await this.dispatch('click')}
  setAttribute(k,v){this.attributes[k]=String(v)} removeAttribute(k){delete this.attributes[k]}
  append(...xs){for(const x of xs){x.parent=this;this.children.push(x);if(this.tag==='select'&&!this.multiple){if(x.selected){for(const prior of this.options)if(prior!==x)prior.selected=false;}else if(!this.options.some(o=>o.selected))x.selected=true;}}}
  replaceChildren(...xs){for(const x of this.children)x.parent=null;this.children=[];this.append(...xs)}
  remove(){if(this.parent){this.parent.children=this.parent.children.filter(x=>x!==this);this.parent=null;}}
  contains(el){return this.id==='basic'&&['overview','channels','monitor','classification','groups','agenda','ai','performance','storage'].includes(el.dataset.panel)}
  querySelector(){return {textContent:this.label??''}} focus(){} select(){}
 }
 const els={};
 for(const [,tag,pre,id,post] of template.matchAll(/<([a-z][a-z0-9-]*)\b([^<>]*?)\bid="([^"]+)"([^<>]*)>/gi))els[id]=new El(id,tag,pre+post);
 for(const [,id,body] of template.matchAll(/<select[^>]*\bid="([^"]+)"[^>]*>([\s\S]*?)<\/select>/g))for(const [,attrs,label] of body.matchAll(/<option([^>]*)>([^<]*)<\/option>/g)){const o=new El('','option');o.textContent=label;o.value=attrs.match(/value="([^"]*)"/)?.[1]??label;els[id].append(o);}
 const buttons=[...template.matchAll(/<button class="nav" data-page="([^"]+)"[^>]*>[\s\S]*?<span class="navtext">([^<]+)<\/span>/g)].map(([,id,label])=>{const x=new El();x.dataset.page=id;x.label=label;return x});
 const panels=[...template.matchAll(/<section[^>]+data-panel="([^"]+)"[^>]*>/g)].map(([,id])=>{const x=new El();x.dataset.panel=id;return x});
 const links=[...template.matchAll(/<button[^>]+data-go="([^"]+)"/g)].map(([,id])=>{const x=new El();x.dataset.go=id;return x});
 const walk=x=>[x,...x.children.flatMap(walk)],all=()=>Object.values(els).flatMap(walk);
 const doc={getElementById:id=>els[id]??all().find(e=>e.id===id),querySelectorAll:q=>q==='[data-panel]'?panels:q==='[data-page]'?buttons:q==='[data-go]'?links:[],createElement:tag=>new El('',tag)};
 els.initial.textContent=bundle;els.commands.textContent=template.match(/<pre id="commands">([\s\S]*?)<\/pre>/)[1];
 let confirmation=true,confirmCount=0,exported;
 Function('document','window','confirm','TextEncoder','TextDecoder','Blob','URL','setTimeout','navigator',assets.join('\n'))(doc,{addEventListener(){}},()=>{confirmCount++;return confirmation;},class{encode(s){return encode(s)}},class{decode(a){return decode(a)}},class{constructor(parts){exported=parts[0]}},{createObjectURL:()=>'blob:test',revokeObjectURL(){}},()=>{},{});
 const $=id=>els[id],b=()=>JSON.parse($('json').value);
 const change=async(e,v)=>{if(typeof e==='string')e=$(e);e.value=v;await e.dispatch('change');};
 const block=id=>$('structured-'+id),rows=id=>walk(block(id)).filter(x=>x.attributes['data-structured-row']===id),field=(id,i,key)=>walk(rows(id)[i]).find(x=>x.attributes['data-key']===key);
 const action=(id,text,i)=>walk(i===undefined?block(id):rows(id)[i]).find(x=>x.tag==='button'&&x.textContent===text);
 const file=raw=>({size:encode(raw).length,text:async()=>raw,arrayBuffer:async()=>encode(raw).buffer});
 async function importBundle(raw){$('import').files=[file(raw)];await $('import').dispatch('change');}
 async function importEvidence(kind,raw){$('evidence-kind').value=kind;$('evidence-file').files=[file(raw)];await $('evidence-file').dispatch('change');}
 eq(b(),original,'estado inicial JSON preservado');
 ok($('workers').disabled&&!$('shared').checked&&$('shared').disabled,'dependências iniciais');
 const instances=all().filter(x=>x.attributes['data-structured']==='true');
 eq(instances.length,175,'instâncias estruturadas iniciais');
 ok(instances.every(x=>doc.getElementById('hint_'+x.id)?.textContent&&doc.getElementById('error_'+x.id)),'cobertura de instâncias');
 await change('mode','Concurrent');ok(!$('workers').disabled,'modo concorrente');
 await change('polls','');await change('batch','4');ok($('export').disabled&&$('polls').value===''&&$('batch').value==='4','inválido preservado');
 await change('polls','0');eq(b().Configuration.BatchSize,4,'aplicação conjunta');
 await change('teams-from','07/12/2026 09:00:00');eq(b().Configuration.Teams.FromUtc,'2026-12-07T12:00:00Z','São Paulo UTC');
 await change('teams-from','04/11/2018 00:30:00');ok($('export').disabled,'hora inexistente');
 await change('teams-from','16/02/2019 23:30:00');ok($('export').disabled,'hora ambígua');
 await change('teams-from','07/12/2026 09:00:00');
 await $('calendar').click();await $('shared').click();ok(!b().Configuration.Calendar.Sources.find(s=>s.Id==='cal-shared').Enabled,'fontes preservadas');
 await field('calendar-health',0,'Unavailable').click();ok(!b().Configuration.Calendar.Sources[0].Enabled&&b().Configuration.Calendar.Sources[0].Unavailable,'falha simulada separada');
 await change(field('profiles',0,'Effort'),'Deep');eq(b().Configuration.Ai.Profiles[0].Effort,'Deep','esforço guiado');
 await change(field('profiles',0,'InputLimit'),'9999');ok($('export').disabled&&field('profiles',0,'InputLimit').attributes['aria-invalid']==='true','capacidade bloqueia');
 await change(field('ai-limits',0,'PerRun'),'50000');ok($('export').disabled&&field('profiles',0,'InputLimit').value==='9999','inválido IA preservado');
 await change(field('profiles',0,'InputLimit'),'64');eq(b().Configuration.Ai.Limits.PerRun,50000,'correção aplica orçamento');
 await change(field('routes',0,'ExplicitProfile'),'deep');eq(b().Configuration.Ai.Routing[0].ExplicitProfile,'deep','rota editável');
 await change(field('routes',0,'PromptVersion'),'1.1');eq(b().Configuration.Ai.Routing[0].PromptVersion,'1.1','prompt versionado');
 await action('prompts','Duplicar como nova versão',0).click();ok($('export').disabled,'duplicação exige versão');
 const last=rows('prompts').length-1;await change(field('prompts',last,'Version'),'2.0');ok(!$('export').disabled,'nova versão');
 await change(field('routes',0,'PromptVersion'),'2.0');eq(b().Configuration.Ai.Routing[0].PromptVersion,'2.0','nova versão disponível');
 await change(field('outlook-profile',0,'DemandPhrases'),'favor revisar\nsolicito que revise');eq(b().Configuration.Outlook.SemanticProfile.DemandPhrases,['favor revisar','solicito que revise'],'termos Outlook');
 await change(field('calendar-rules',0,'Phrases'),'operação\ntriagem');eq(b().Configuration.Calendar.Classification.Rules[0].Phrases,['operação','triagem'],'regras agenda');
 const wd=field('workdays',0,'Workdays');for(const o of wd.options)o.selected=['1','2','3','4'].includes(o.value);await wd.dispatch('change');eq(b().Configuration.Calendar.Workdays,[1,2,3,4],'dias úteis');
 await change(field('holidays',0,'Holidays'),'08/12/2026');eq(b().Configuration.Calendar.Holidays,['2026-12-08'],'feriado');
 await change(field('workintervals',1,'Start'),'11:00');ok($('export').disabled,'jornada sobreposta bloqueia');
 await change(field('workintervals',1,'Start'),'13:30');eq(b().Configuration.Calendar.WorkIntervals[1].Start,'13:30','jornada ajustada');
 await $('prefs-enable').click();eq(b().Schema,'TFI.Operational.Bundle/1.1','opt-in');
 await action('group-rules','Adicionar registro').click();eq(b().Preferences.Groups.length,1,'grupo adicionado');
 await action('group-rules','Adicionar registro').click();ok($('export').disabled,'vigência sobreposta');
 await change(field('group-rules',1,'Group'),'grupo-sintetico-2');ok(!$('export').disabled,'grupo distinto');
 await change(field('group-rules',1,'FromUtc'),'08/12/2026 09:00:00');eq(b().Preferences.Groups[1].FromUtc,'2026-12-08T12:00:00Z','vigência UTC');
 await change(field('teams-profile',0,'ProductProfile'),'sem03h2-product-1.0');eq(b().Configuration.Teams.ProductProfile,'sem03h2-product-1.0','perfil Teams');
 await change(field('teams-corpus',0,'ScenarioIds'),'SIM-003\nSIM-001\nSIM-003');eq(b().Configuration.Teams.ScenarioIds,['SIM-003','SIM-001','SIM-003'],'ordem e repetição corpus');
 const candidate11=b();validate(candidate11);
 await $('export').click();eq(JSON.parse(exported),candidate11,'exportação equivalente 1.1');
 const hash=V.digest(encode(exported)),plan={Schema:'TFI.Operational.Plan/1.1',Revision:candidate11.Revision,Fingerprint:hash,State:'ValidatedSyntheticConfiguration',RealSources:'Prohibited',Sound:'Disabled'};
 await importEvidence('plan',JSON.stringify(plan));ok($('native-state').textContent.includes('hash compatível')&&!$('registered-state').textContent.includes('declara'),'plano não prova registro');
 await importEvidence('history',JSON.stringify([{Revision:plan.Revision,Fingerprint:hash,RegisteredUtc:'2026-12-06T12:00:00Z'}]));ok($('registered-state').textContent.includes('declara registro'),'histórico associado');
 await importEvidence('status',JSON.stringify({Plan:plan,ActiveFingerprint:hash,Name:'wave05-ai-'+'a'.repeat(32),DatabaseId:'b'.repeat(32)}));ok($('registered-state').textContent.includes('declara vínculo'),'status associado');
 await change('revision','changed');ok(!$('native-state').textContent.includes('hash compatível')&&!$('registered-state').textContent.includes('declara'),'evidência não transferida');
 confirmation=false;await importBundle(bundle);ok(b().Revision==='changed'&&confirmCount>0,'importação cancelada');
 confirmation=true;await importBundle(bundle);eq(b(),original,'importação integral');
 const candidate10=clone(original);candidate10.Configuration.Ai.Limits.PerCall=1000;candidate10.Configuration.Calendar.Workdays=[5,1,3];candidate10.Configuration.Ai.Models[0].Efforts=['Deep','Standard'];
 await importBundle(JSON.stringify(candidate10));await change('revision','gate-7a-v10');candidate10.Revision='gate-7a-v10';eq(b(),candidate10,'ordem multiseleção preservada');
 $('json').value='{';await $('json').dispatch('input');await $('apply').click();ok($('export').disabled,'JSON inválido bloqueado');confirmation=true;await $('discard').click();ok(!$('export').disabled,'descarte explícito');
 for(const x of buttons){await x.click();ok(panels.filter(p=>!p.hidden).length===1&&panels.find(p=>!p.hidden).dataset.panel===x.dataset.page,'navegação '+x.dataset.page);}
 return {checks,instances:instances.length,candidate10,candidate11};
}

const root=path.resolve(__dirname,'../..'),dir=path.join(root,'src/operational');
const read=p=>fs.readFileSync(p,'utf8').replace(/\r\n/g,'\n');
const assets=["editor-model.js","editor-fields.js","editor-structured-fields.js","editor-structured.js","editor-evidence.js","editor-ui.js"].map(n=>read(path.join(dir,n)));
runTests(assets,read(path.join(dir,'editor.template.html')),read(path.join(root,'config/operational.bundle.synthetic.example.json')),read(path.join(dir,'editor.html')),read(path.join(dir,'editor.css')),s=>new TextEncoder().encode(s),b=>new TextDecoder('utf-8',{fatal:true}).decode(b),s=>crypto.createHash('sha256').update(s).digest('hex')).then(r=>{
 console.log('TFI_7A_JS_OK checks='+r.checks.length+' helpersInstancias='+r.instances);
 if(process.argv[2]){for(const [name,value] of [['bundle10.json',r.candidate10],['bundle11.json',r.candidate11]])fs.writeFileSync(path.join(process.argv[2],name),JSON.stringify(value,null,2)+'\n',{encoding:'utf8',flag:'wx'});}
}).catch(e=>{console.error(e);process.exitCode=1;});
