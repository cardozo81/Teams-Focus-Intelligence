'use strict';
(()=>{
 const M=TfiAcquisitionModel,by=id=>document.getElementById(id), clone=x=>JSON.parse(JSON.stringify(x));
 const configDefault=JSON.parse(by('acq-default').textContent),policyDefault=JSON.parse(by('acq-policy-default').textContent),hints=JSON.parse(by('acq-hints').textContent);
 const names={TeamsMessages:'Teams · Mensagens',TeamsAgenda:'Teams · Agenda',OutlookEmail:'Outlook · E-mail',OutlookAgenda:'Outlook · Agenda'};
 const labels={Enabled:'Habilitar intenção de uso',Mode:'Provedor de aquisição',InstanceId:'Identidade da fonte',TenantId:'Tenant ID',ClientId:'Client ID',LocalDirectory:'Diretório local qualificado',LocalFormat:'Formato local'};
 const modes={Auto:'Automático',Local:'Local',Graph:'Microsoft Graph',Synthetic:'Sintético'};
 const formats={Unspecified:'Não definido',ApprovedFeed:'Feed aprovado (pendente de liberação)',NativePending:'Interface nativa não qualificada'};
 const statusLabels={Disabled:'Desabilitado',NeedsConfiguration:'Configuração incompleta',GraphApprovalRequired:'Aguardando gate Graph',NativeDecoderUnqualified:'Interface não qualificada',LocalApprovalRequired:'Aguardando autorização local',SyntheticExplicit:'Laboratório sintético',Invalid:'Inválido',NotProbed:'Não consultada',Unknown:'Desconhecida',NotEstablished:'Não comprovada',NativeLabPending:'Laboratório clássico pendente',NativeInterfaceUnproven:'Interface local não comprovada',InstitutionalGateRequired:'Gate institucional',LaboratoryOnly:'Somente laboratório',Present:'Detectado',NotDetected:'Não detectado',InventoryIncomplete:'Inventário inconclusivo',NoClientDetected:'Nenhum cliente detectado',Selected:'Selecionado',SelectedClientNotDetected:'Cliente selecionado não detectado',New:'Novo Outlook',Classic:'Outlook clássico'};
 const label=v=>statusLabels[v]||modes[v]||'Não definido';
 let config=clone(configDefault),policy=clone(policyDefault),evidence=null,epoch=0;
 const controls=new Map();
 const enc=new TextEncoder();
 const digest=s=>TfiOperationalEvidence.digest(enc.encode(s));
 const snapshot=()=>{const c=M.configuration(config),p=M.policy(policy);return {c,p,configText:M.serialize(c),policyText:M.serialize(p)}};
 const hashes=s=>({config:digest(s.configText),policy:digest(s.policyText)});
 function node(tag,txt,cls){const el=document.createElement(tag);if(txt!==undefined)el.textContent=txt;if(cls)el.className=cls;return el;}
 function option(value,txt){const el=node('option',txt);el.value=value;return el;}
 function message(txt){by('acq-message').textContent=txt;}
 function invalidate(){epoch++;evidence=null;}
 function drawFields(){
  const root=by('acq-fields');root.replaceChildren();controls.clear();
  for(const s of config.Sources){
   const section=node('section',undefined,'card');section.append(node('h2',names[s.Surface]));const grid=node('div',undefined,'grid');
   for(const k of ['Enabled','Mode','InstanceId','TenantId','ClientId','LocalDirectory','LocalFormat']){
    const id='acq-'+s.Surface+'-'+k,helpId='hint_'+id,field=node('div',undefined,'field'),lab=node('label',labels[k]);lab.htmlFor=id;
    let input;if(k==='Mode'||k==='LocalFormat'){input=node('select');for(const [value,txt] of Object.entries(k==='Mode'?modes:formats))input.append(option(value,txt));}
    else{input=node('input');input.type=k==='Enabled'?'checkbox':'text';if(k!=='Enabled')input.maxLength=k==='LocalDirectory'?260:k==='InstanceId'?128:36;input.autocomplete='off';input.spellcheck=false;}
    input.id=id;input.setAttribute('aria-describedby',helpId);if(k==='Enabled')input.checked=s[k];else input.value=s[k];
    const detail=node('details',undefined,'helper');const summary=node('summary','Saiba mais');summary.setAttribute('aria-label','Ajuda: '+labels[k]);const help=node('p',hints.Fields['hint_'+k]);help.id=helpId;detail.append(summary,help);
    input.addEventListener('input',()=>{s[k]=k==='Enabled'?input.checked:input.value;invalidate();refresh();});
    field.append(lab,input,detail);grid.append(field);controls.set(id,input);
   }
   section.append(grid);root.append(section);
  }
  by('acq-preference').value=policy.Preference;
 }
 function refresh(){
  const body=by('acq-routes');body.replaceChildren();
  let valid=true;
  for(const s of config.Sources){
   let route;try{route=M.route(s);}catch{valid=false;route={Surface:s.Surface,SelectedMode:null,ConfigurationState:'Invalid'};}
   const ev=evidence?.Rows.find(x=>x.Surface===s.Surface),row=node('tr');
   for(const t of [names[s.Surface],label(route.SelectedMode),label(route.ConfigurationState),ev?label(ev.Qualification):'Não comprovada',ev?label(ev.SelectedClient):s.Surface.startsWith('Outlook')&&route.SelectedMode==='Local'?'Aguardando inventário':'Não aplicável','Não comprovada','Não consultada','Desconhecida','Bloqueada'])row.append(node('td',t));
   body.append(row);
  }
  let s;try{s=snapshot();}catch{valid=false;}
  by('acq-export-config').disabled=!valid;by('acq-export-policy').disabled=!valid;by('acq-import-evidence').disabled=!valid;
  by('acq-validity').textContent=valid?'Configuração consistente para inspeção':'Configuração inválida — revise IDs e campos';
  by('acq-validity').className='badge '+(valid?'green':'red');
  by('acq-hash-config').textContent=s?hashes(s).config:'Indisponível';
  by('acq-hash-policy').textContent=s?hashes(s).policy:'Indisponível';
  by('acq-inventory').textContent=evidence?'Novo: '+label(evidence.New)+' · Clássico: '+label(evidence.Classic)+' · Seleção: '+label(evidence.SelectedClient)+' · '+label(evidence.State):'Inventário não associado ao rascunho. Exporte os dois arquivos e importe a inspeção nativa.';
  by('acq-evidence-state').textContent=evidence?'Evidência compatível por hash (não autenticada) · '+evidence.ObservedUtc:'Nenhuma evidência associada';
 }
 async function readFile(input,limit){
  const file=input.files?.[0];input.value='';if(!file||file.size<1||file.size>limit)throw Error('Arquivo ausente ou acima do limite.');
  const bytes=await file.arrayBuffer();if(bytes.byteLength>limit)throw Error('Limite.');
  return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));
 }
 function download(name,text){const url=URL.createObjectURL(new Blob([text],{type:'application/json'}));const a=node('a');a.href=url;a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(url),0);message('Download solicitado. Confirme os arquivos gravados localmente; nenhum dado foi aplicado.');}
 by('acq-preference').addEventListener('change',e=>{policy.Preference=e.target.value;invalidate();refresh();});
 by('acq-export-config').addEventListener('click',()=>download('tfi-acquisition.json',snapshot().configText));
 by('acq-export-policy').addEventListener('click',()=>download('tfi-outlook-client.json',snapshot().policyText));
 for(const [id,kind] of [['acq-import-config','config'],['acq-import-policy','policy'],['acq-import-evidence','evidence']]){
  by(id).addEventListener('change',async e=>{
   const started=epoch;
   try{
    const data=await readFile(e.target,kind==='policy'?4096:262144);
    if(epoch!==started)throw Error('Rascunho mudou durante a leitura; importe novamente.');
    if(kind==='config'){const next=M.configuration(data);invalidate();config=next;drawFields();message('Configuração carregada. Exporte os bytes canônicos antes da inspeção.');}
    else if(kind==='policy'){const next=M.policy(data);invalidate();policy=next;drawFields();message('Preferência carregada. Exporte os bytes canônicos antes da inspeção.');}
    else{const s=snapshot();evidence=M.evidence(data,hashes(s),s.c,s.p);epoch++;message('Evidência associada por hash. Não comprova autorização nem coleta.');}
    refresh();
   }catch{message('Importação recusada: formato, conteúdo ou vínculo incompatível. Rascunho preservado.');}
  });
 }
 by('acq-reset').addEventListener('click',()=>{if(!window.confirm('Restaurar o exemplo e descartar o rascunho local?'))return;invalidate();config=clone(configDefault);policy=clone(policyDefault);drawFields();refresh();message('Modelo restaurado.');});
 drawFields();refresh();
})();
