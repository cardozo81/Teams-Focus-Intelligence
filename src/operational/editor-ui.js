(()=>{
'use strict';
const $=id=>document.getElementById(id),E=TfiOperationalEditor,F=TfiOperationalFields;
const original=E.parse($('initial').textContent);
let current=E.clone(original),checkpoint=JSON.stringify(current),checkpointKind='Modelo inicial',jsonDirty=false,invalid=false,loading=false,sourceIntent={},active='overview';
const sourceIds=['shared','independent'],channels=['Teams Mensagens','Outlook E-mail','Teams Agenda','Outlook Agenda'];
const format=new Intl.DateTimeFormat('en-CA',{timeZone:'America/Sao_Paulo',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'});
function localParts(ms){const p=Object.fromEntries(format.formatToParts(new Date(ms)).map(x=>[x.type,x.value]));return p.year+'-'+p.month+'-'+p.day+'T'+p.hour+':'+p.minute+':'+p.second;}
function utcToLocal(s){return s===null?'':localParts(Date.parse(s));}
function localToUtc(raw){
 if(!raw)return null;
 const s=raw.length===16?raw+':00':raw;
 if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$/.test(s))throw Error('Data/hora local inválida.');
 const target=Date.parse(s+'Z');
 if(!Number.isFinite(target)||new Date(target).toISOString().slice(0,19)!==s)throw Error('Data/hora local inválida.');
 const offsets=new Set();
 for(const delta of [-172800000,0,172800000]){const t=target+delta;offsets.add(Date.parse(localParts(t)+'Z')-t);}
 const hits=[...offsets].map(o=>target-o).filter(t=>localParts(t)===s);
 if(hits.length!==1)throw Error('Horário inexistente ou ambíguo em São Paulo.');
 return new Date(hits[0]).toISOString().replace('.000Z','Z');
}
function lookup(b,f){
 if(f.type==='source')return b.Configuration.Calendar.Sources.find(s=>s.Id===f.path[3]).Enabled;
 if(f.type==='priority')return b.Preferences?.Priorities.includes(f.path[2]);
 if(f.type==='quiet')return !!b.Preferences?.QuietHours;
 if(f.type==='minute')return b.Preferences?.QuietHours?.[f.path[2]];
 return f.path.reduce((v,k)=>v?.[k],b);
}
function assign(b,f,v){let n=b;for(const k of f.path.slice(0,-1))n=n[k];n[f.path.at(-1)]=v;}
function timeOf(n){return [Math.floor(n/60),n%60].map(v=>String(v).padStart(2,'0')).join(':');}
function minuteOf(s){if(!/^\d{2}:\d{2}$/.test(s))throw Error('Informe uma hora válida.');const [h,m]=s.split(':').map(Number);return h*60+m;}
function text(id,s){$(id).textContent=s;}
function status(s,error=false){text('status',s);$('status').className=error?'error':'note';}
function pending(){return invalid||jsonDirty||JSON.stringify(current)!==checkpoint;}
function controls(){
 const blocked=jsonDirty||loading;
 $('basic').disabled=blocked;
 $('prefs').disabled=blocked;
 $('prefs-enable').disabled=blocked||invalid;
 $('import').disabled=loading;
 $('json').disabled=invalid||loading;
 $('apply').disabled=invalid||loading||!jsonDirty;
 $('discard').disabled=loading||(!invalid&&!jsonDirty);
 $('reset').disabled=loading;
 $('export').disabled=blocked||invalid;
 $('workers').disabled=$('mode').value==='Sequential';
 for(const id of sourceIds)$(id).disabled=!$('calendar').checked;
 $('quiet-from').disabled=$('quiet-to').disabled=!$('quiet-enabled').checked;
 text('worker-note',$('mode').value==='Sequential'?'Modo sequencial: 1 trabalhador efetivo. O valor configurado é preservado para concorrência.':'Modo concorrente: trabalhadores limitados pela configuração, sem garantia de ganho.');
 text('calendar-note',$('calendar').checked?'Fontes selecionadas compõem o plano declarado da agenda.':'Agenda desabilitada: nenhuma fonte efetiva. Seleções declaradas preservadas: '+sourceIds.filter(id=>sourceIntent[id]).map(id=>F.find(f=>f.id===id).label).join(', ')+'.');
 const state=invalid?'Alteração guiada inválida':jsonDirty?'JSON pendente de aplicação':JSON.stringify(current)!==checkpoint?'Rascunho consistente · não exportado':checkpointKind;
 text('draft-state',state);$('draft-state').className='badge '+(invalid?'red':pending()?'amber':'green');
}
function clearErrors(){for(const f of F){$(f.id).removeAttribute('aria-invalid');text('error_'+f.id,'');}}
function fieldError(id,msg){$(id).setAttribute('aria-invalid','true');text('error_'+id,msg);}
function appendCell(row,val){const td=document.createElement('td');td.textContent=val==null?'—':String(val);row.append(td);}
function summaries(){
 const s=E.summarize(current),c=current.Configuration,cal=c.Calendar;
 text('summary',s.physical+' fonte(s) física(s) · '+s.workers+' trabalhador(es) efetivo(s) · '+channels.filter((_,i)=>s.channels[i]).join(', ')+' · IA '+(c.Ai.Enabled?'simulada habilitada':'desabilitada'));
 const cards=$('channel-cards');cards.replaceChildren();
 const physical=['Teams','Outlook','Compartilhada e/ou independente','Compartilhada'];
 for(let i=0;i<4;i++){const card=document.createElement('div'),title=document.createElement('strong'),badge=document.createElement('span'),detail=document.createElement('small');card.className='kpi';title.textContent=channels[i];badge.className='badge '+(s.channels[i]?'green':'');badge.textContent=s.channels[i]?'Habilitado no plano':'Desabilitado no plano';detail.textContent='Fonte: '+physical[i]+' · disponibilidade não observada';card.append(title,badge,detail);cards.append(card);}
 text('classification-summary','Teams: '+String(c.Teams.ProductProfile??'não informado')+'\nOutlook: '+String(c.Outlook.SemanticProfile?.Version??'perfil não informado')+'\nAgenda: '+String(cal.Classification?.Schema??'não informado'));
 text('groups-summary',current.Preferences?current.Preferences.Groups.length+' preferências de grupo declaradas (não são grupos observados).':'Preferências ainda não adicionadas (bundle 1.0).');
 text('agenda-summary','Dias úteis declarados: '+JSON.stringify(cal.Workdays??[])+'\nIntervalos: '+JSON.stringify(cal.WorkIntervals??[])+'\nFeriados: '+JSON.stringify(cal.Holidays??[]));
 const rows=$('ai-routes');rows.replaceChildren();
 for(const route of c.Ai.Routing){const row=document.createElement('tr'),p=c.Ai.Profiles.find(x=>x.Id===(route.ExplicitProfile??route.Profile));for(const v of [channels[E.channels.indexOf(route.Channel)]??route.Channel,route.Task,route.PromptVersion,route.Profile,p?String(p.Model)+' / '+String(p.Effort):'Não determinado'])appendCell(row,v);rows.append(row);}
}
function render(){
 clearErrors();invalid=false;jsonDirty=false;
 for(const f of F){
  const el=$(f.id),v=lookup(current,f);
  if(f.type==='source'){sourceIntent[f.id]=v;el.checked=current.Configuration.Calendar.Enabled&&v;}
  else if(['bool','priority','quiet'].includes(f.type))el.checked=!!v;
  else if(f.type==='utc')el.value=utcToLocal(v);
  else if(f.type==='minute')el.value=timeOf(v??(f.id==='quiet-from'?1320:420));
  else el.value=v??'';
 }
 $('prefs-enable').hidden=!!current.Preferences;$('prefs').hidden=!current.Preferences;
 $('json').value=JSON.stringify(current,null,2);summaries();controls();
}
function replace(candidate,kind){
 E.check(candidate);current=E.clone(candidate);
 if(kind){checkpoint=JSON.stringify(current);checkpointKind=kind;}
 render();
}
function validateGuided(){
 if(jsonDirty||loading)return;
 clearErrors();const b=E.clone(current),errors=[];
 const fail=(id,msg)=>{fieldError(id,msg);errors.push(F.find(f=>f.id===id).label+': '+msg);};
 for(const f of F){
  if(f.section==='prefs'&&!b.Preferences)continue;
  const el=$(f.id);
  try{
   if(f.type==='source'){if($('calendar').checked)sourceIntent[f.id]=el.checked; b.Configuration.Calendar.Sources.find(s=>s.Id===f.path[3]).Enabled=sourceIntent[f.id];continue;}
   if(f.type==='priority'||f.type==='quiet'||f.type==='minute')continue;
   let v;
   if(f.type==='bool')v=el.checked;
   else if(f.type==='number'){if(el.value.trim()===''||el.validity.badInput)throw Error('Informe um número inteiro; vazio não é zero.');v=Number(el.value);if(!Number.isSafeInteger(v)||v<f.min||v>f.max)throw Error('Informe inteiro entre '+f.min+' e '+f.max+'.');}
   else if(f.type==='utc'){if(el.validity.badInput)throw Error('Data/hora inválida.');v=localToUtc(el.value);}
   else {v=el.value;if(f.type==='date'&&!v)throw Error('Informe a data.');if(f.id==='revision'&&!/^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$/.test(v))throw Error('Identificador inválido.');}
   assign(b,f,v);
  }catch(e){fail(f.id,e.message);}
 }
 if(b.Preferences){
  b.Preferences.Priorities=['P1','P2'].filter(x=>$('pref-'+x).checked);
  if($('quiet-enabled').checked){
   let from,to;
   try{from=minuteOf($('quiet-from').value);}catch(e){fail('quiet-from',e.message);}
   try{to=minuteOf($('quiet-to').value);}catch(e){fail('quiet-to',e.message);}
   if(from!==undefined&&to!==undefined){if(from===to)fail('quiet-to','Fim deve ser diferente do início.');b.Preferences.QuietHours={StartMinute:from,EndMinute:to};}
  }else b.Preferences.QuietHours=null;
 }
 const c=b.Configuration,cal=c.Calendar;
 if(!errors.length){
  if(c.Workers*c.BatchSize>c.MaxBacklog)fail('backlog','Deve comportar trabalhadores × lote ('+c.Workers*c.BatchSize+').');
  if(!c.Teams.Enabled&&!c.Outlook.Enabled&&!cal.Enabled)fail('calendar','Habilite pelo menos um domínio (Teams, Outlook ou agenda).');
  if(cal.Enabled&&!cal.Sources.some(s=>s.Enabled))fail('shared','Habilite pelo menos uma fonte física da agenda.');
  const span=(Date.parse(cal.WindowEnd)-Date.parse(cal.WindowStart))/86400000;
  if(!Number.isInteger(span)||span<1||span>31||![cal.WindowStart,cal.WindowEnd].every(s=>/^\d{4}-\d{2}-\d{2}$/.test(s)&&+s.slice(0,4)>=2000&&+s.slice(0,4)<=2100))fail('end','Janela de 1 a 31 dias, anos 2000–2100, fim exclusivo.');
 }
 if(!errors.length){try{E.check(b);}catch(e){errors.push(e.message+' Revise a seção indicada ou o JSON integral.');}}
 invalid=errors.length>0;
 if(invalid){status('Corrija os campos: '+errors.join(' | ')+' As edições guiadas foram preservadas; os resumos exibem o último rascunho consistente.',true);}
 else{current=b;$('json').value=JSON.stringify(current,null,2);summaries();status('Rascunho preliminarmente consistente. Validação nativa ainda necessária.');}
 controls();
}
function updateSourcePresentation(){
 for(const id of sourceIds)$(id).checked=$('calendar').checked&&sourceIntent[id];
}
for(const f of F){
 const el=$(f.id);
 const changed=()=>{if(f.id==='calendar')updateSourcePresentation();validateGuided();};
 el.addEventListener('input',changed);el.addEventListener('change',changed);
 const sample=f.sample!==undefined?f.sample:lookup(original,f);
 const sampleText=sample===null?'sem corte explícito':sample===undefined?'não aplicável':typeof sample==='boolean'?(sample?'sim':'não'):String(sample);
 text('meta_'+f.id,'Caminho: '+f.path.join('.')+'\nConsumidor: '+f.consumer+'\nValor no modelo sintético: '+sampleText+(f.min!==undefined?'\nFaixa: '+f.min+'–'+f.max+' '+f.unit:'')+(f.example?'\nExemplo: '+f.example:'')+'\nAlterar o pacote requer novo laboratório; não altera o vínculo de retomada.\nReferência: '+f.reference);
}
function navigate(id){
 const target=[...document.querySelectorAll('[data-panel]')].find(el=>el.dataset.panel===id);if(!target)return;
 active=id;
 for(const el of document.querySelectorAll('[data-panel]'))el.hidden=el!==target;
 for(const button of document.querySelectorAll('[data-page]')){if(button.dataset.page===id){button.setAttribute('aria-current','page');text('page-title',button.querySelector('.navtext').textContent);}else button.removeAttribute('aria-current');}
 $('basic').hidden=!$('basic').contains(target);
}
for(const button of document.querySelectorAll('[data-page]')){button.setAttribute('aria-label',button.querySelector('.navtext').textContent);button.addEventListener('click',()=>navigate(button.dataset.page));}
for(const button of document.querySelectorAll('[data-go]'))button.addEventListener('click',()=>navigate(button.dataset.go));
$('toggle-nav').addEventListener('click',()=>{const compact=$('shell').classList.toggle('compact');$('toggle-nav').setAttribute('aria-expanded',String(!compact));$('toggle-nav').setAttribute('aria-label',compact?'Expandir menu':'Recolher menu');});
$('prefs-enable').addEventListener('click',()=>{if(invalid||jsonDirty||loading)return;replace(E.enablePreferences(current));status('Preferências 1.1 adicionadas ao rascunho.');});
$('json').addEventListener('input',()=>{if(invalid||loading)return;jsonDirty=true;status('JSON editado: aplique ou descarte antes de editar campos guiados ou exportar.');controls();});
$('apply').addEventListener('click',()=>{if(invalid||loading||!jsonDirty)return;try{replace(E.parse($('json').value));status('JSON aplicado ao rascunho. Validação nativa ainda necessária.');}catch(e){status('JSON inválido ou incompatível: '+e.message,true);controls();}});
$('discard').addEventListener('click',()=>{if((invalid||jsonDirty)&&!loading&&confirm('Descartar as edições inválidas ou o JSON ainda não aplicado? O último rascunho consistente será preservado.')){render();status('Edições não aplicadas descartadas; último rascunho consistente preservado.');}});
$('reset').addEventListener('click',()=>{if(!loading&&confirm('Substituir todo o rascunho pelo modelo sintético?')){replace(E.clone(original));status('Modelo sintético restaurado no rascunho.');}});
$('import').addEventListener('change',async()=>{
 if(loading)return;const f=$('import').files[0];if(!f)return;
 loading=true;controls();
 try{if(f.size>262144)throw Error('Arquivo excede 256 KiB.');const candidate=E.parse(await f.text());if(pending()&&!confirm('Substituir todo o rascunho, incluindo alterações válidas ainda não exportadas e edições pendentes?'))return;replace(candidate,'Pacote importado · preliminar');status('Pacote importado. Validação nativa ainda necessária.');}
 catch(e){status('Importação recusada; rascunho anterior preservado. '+e.message,true);}
 finally{loading=false;$('import').value='';controls();}
});
$('export').addEventListener('click',()=>{
 if(jsonDirty||invalid||loading)return;
 validateGuided();if(invalid)return;
 try{E.check(current);const data=JSON.stringify(current,null,2)+'\n';if(new TextEncoder().encode(data).length>262144)throw Error('Arquivo excede 256 KiB.');const url=URL.createObjectURL(new Blob([data],{type:'application/json'})),a=document.createElement('a');a.href=url;a.download='TFI-'+current.Revision+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);checkpoint=JSON.stringify(current);checkpointKind='Exportação solicitada · confirme o arquivo';status('Download solicitado. Confirme o arquivo e execute Inspect. O editor não comprova a gravação no disco.');controls();}catch(e){status('Exportação recusada. '+e.message,true);}
});
window.addEventListener('beforeunload',event=>{if(pending()){event.preventDefault();event.returnValue='';}});
render();navigate('overview');status('Modelo sintético carregado. Nenhum acesso real ou execução automática.');
})();
