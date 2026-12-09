(()=>{
 'use strict';
 const root=document.getElementById('ai-probe-panel');
 if(!root)return;
 const M=TfiAiProbeEditor,by=id=>document.getElementById('ai-probe-'+id);
 const sample=M.parse(by('sample').textContent);
 const X=TfiAiExternalEvaluationEditor,evalSample=X.parse(by('eval-sample').textContent);
 const status=(msg)=>{by('status').textContent=msg;};
 let rows=[],importGeneration=0,diagnosticGeneration=0,diagnostics=[];
 let routeInputs={};
 function field(container,labelText,name,value,index,type,help){
  const wrap=document.createElement('div');wrap.className='field';
  const label=document.createElement('label'),input=document.createElement(type==='select'?'select':'input'),hint=document.createElement('small');
  const id='ai-probe-'+index+'-'+name;
  label.htmlFor=id;label.textContent=labelText;input.id=id;hint.id='hint_'+id;hint.textContent=help;input.setAttribute('aria-describedby',hint.id);
  if(type==='select'){for(const p of M.providers){const option=document.createElement('option');option.value=p;option.textContent=M.provider(p).Label;input.append(option);}}
  else input.type=type;
  if(type==='checkbox')input.checked=value;
  else input.value=value;
  if(type==='password'){input.autocomplete='off';input.spellcheck=false;input.maxLength=4096;}
  if(type==='number'){input.min=name==='TimeoutMs'?'1000':'64';input.max=name==='TimeoutMs'?'120000':'1024';input.step='1';}
  if(name==='ConnectionId')input.maxLength=64;
  if(name==='Model')input.maxLength=128;
  wrap.append(label,input,hint);container.append(wrap);
  if(type==='password'){
   const b=document.createElement('button');b.type='button';b.textContent='Revelar chave';b.setAttribute('aria-pressed','false');
   b.addEventListener('click',()=>{const reveal=input.type==='password';input.type=reveal?'text':'password';b.textContent=reveal?'Ocultar chave':'Revelar chave';b.setAttribute('aria-pressed',String(reveal));});
   wrap.append(b);
  }
  return input;
 }
 function readUnchecked(){return {Schema:M.schema,Connections:rows.map(r=>({ConnectionId:r.ConnectionId.value,Provider:r.Provider.value,Enabled:r.Enabled.checked,Model:r.Model.value,ApiKey:r.ApiKey.value,TimeoutMs:r.TimeoutMs.valueAsNumber,MaxOutputTokens:r.MaxOutputTokens.valueAsNumber,...(!M.provider(r.Provider.value).Endpoint?{Endpoint:r.Endpoint.value}:{})}))};}

 const labels={TeamsMessage:'Teams Mensagens',OutlookEmail:'Outlook E-mail',TeamsAgenda:'Teams Agenda',OutlookAgenda:'Outlook Agenda'};
 const limitFields={MaxCalls:'eval-calls',MaxCallsPerConnection:'eval-per-connection',MaxCallsPerMinute:'eval-per-minute',BudgetMicroUsd:'eval-budget',FailureThreshold:'eval-failures'};
 for(const channel of X.channels){
  const wrap=document.createElement('div');wrap.className='field';
  const label=document.createElement('label'),select=document.createElement('select'),costLabel=document.createElement('label'),cost=document.createElement('input'),hint=document.createElement('small');
  select.id='ai-probe-route-'+channel;label.htmlFor=select.id;label.textContent=labels[channel];
  cost.id=select.id+'-reserve';costLabel.htmlFor=cost.id;costLabel.textContent='Reserva por tentativa (micro-USD)';
  cost.type='number';cost.min='1';cost.max='100000000';cost.step='1';cost.value='10000';
  hint.id='hint_'+select.id;hint.textContent='Escolha uma conexão existente ou nenhuma. A reserva é um limite local declarado, não uma tarifa. 10.000 micro-USD = USD 0,01.';
  select.setAttribute('aria-describedby',hint.id);cost.setAttribute('aria-describedby',hint.id);
  wrap.append(label,select,costLabel,cost,hint);by('eval-routes').append(wrap);routeInputs[channel]={select,cost};
  select.addEventListener('change',()=>{cost.disabled=!select.value;refreshEvaluation();});
  cost.addEventListener('input',refreshEvaluation);
 }
 function setRouteOptions(){
  const ids=[...new Set(rows.map(r=>r.ConnectionId.value).filter(v=>/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/.test(v)&&!/\s/.test(v)))];
  for(const {select,cost} of Object.values(routeInputs)){
   const old=select.value;select.replaceChildren();
   const blank=document.createElement('option');blank.value='';blank.textContent='Sem rota';select.append(blank);
   for(const id of ids){const option=document.createElement('option');option.value=id;option.textContent=id;select.append(option);}
   if(old&&!ids.includes(old)){const missing=document.createElement('option');missing.value=old;missing.textContent='Conexão não localizada: '+old;select.append(missing);}
   select.value=old;cost.disabled=!old;
  }
 }
 function readEvaluation(){
  const Limits=Object.fromEntries(Object.entries(limitFields).map(([key,id])=>[key,by(id).valueAsNumber]));
  return {Schema:X.schema,Revision:by('eval-revision').value,ConnectionConfiguration:readUnchecked(),
    Routes:X.channels.filter(ch=>routeInputs[ch].select.value).map(Channel=>({Channel,ConnectionId:routeInputs[Channel].select.value,ReservationMicroUsd:routeInputs[Channel].cost.valueAsNumber})),Limits};
 }
 function refreshEvaluation(){
  try{X.validate(readEvaluation());by('eval-private').disabled=false;by('eval-sanitized').disabled=false;by('eval-state').textContent='Estrutura preliminar válida; requer InspectExternalAi e execução finita explícita.';}
  catch{by('eval-private').disabled=true;by('eval-sanitized').disabled=true;by('eval-state').textContent='Configuração inválida ou incompleta: revise rotas, IDs, modelos e limites.';}
 }
 function setEvaluation(v){
  by('eval-revision').value=v.Revision;
  for(const [key,id] of Object.entries(limitFields))by(id).value=v.Limits[key];
  setRouteOptions();
  for(const ch of X.channels){const r=v.Routes.find(r=>r.Channel===ch),fields=routeInputs[ch];
   fields.select.value=r?.ConnectionId??'';fields.cost.value=r?.ReservationMicroUsd??10000;fields.cost.disabled=!fields.select.value;
  }
  refreshEvaluation();
 }
 function downloadEvaluation(includeSecrets){
  try{
   if(includeSecrets&&!confirm('Exportar avaliação com API Keys em texto simples? Guarde o JSON em diretório privado fora do Git.'))return;
   const bytes=X.serialize(readEvaluation(),includeSecrets);if(new TextEncoder().encode(bytes).length>262144)throw Error('TFI_AI_EXTERNAL_CONFIG');
   const url=URL.createObjectURL(new Blob([bytes],{type:'application/json'})),a=document.createElement('a');
   a.href=url;a.download=includeSecrets?'tfi-ai-evaluation.private.json':'tfi-ai-evaluation.sanitized.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
   by('eval-state').textContent='Download solicitado. O arquivo não foi aplicado ao monitor; valide no componente nativo.';
  }catch{by('eval-state').textContent='Exportação recusada.';}
 }
 by('eval-private').addEventListener('click',()=>downloadEvaluation(true));
 by('eval-sanitized').addEventListener('click',()=>downloadEvaluation(false));
 by('eval-revision').addEventListener('input',refreshEvaluation);
 for(const id of Object.values(limitFields))by(id).addEventListener('input',refreshEvaluation);
 by('eval-import').addEventListener('change',async e=>{
  const file=e.target.files[0],token=++importGeneration;if(!file)return;
  try{
   if(file.size>262144)throw Error('TFI_AI_EXTERNAL_CONFIG');
   const value=X.parse(await file.text());if(token!==importGeneration)return;
   if(!confirm('Substituir conexões, credenciais, rotas e limites da avaliação?'))return;
   render(value.ConnectionConfiguration);setEvaluation(value);by('eval-state').textContent='Importado. Validação nativa pendente.';
  }catch{if(token===importGeneration)by('eval-state').textContent='Importação recusada.';}
  finally{if(token===importGeneration||token+1===importGeneration)e.target.value='';}
 });

 function refresh(){
  try{M.validate(readUnchecked());by('private').disabled=false;by('sanitized').disabled=false;status('Estrutura preliminar válida. Nenhuma conexão comprovada.');}
  catch{by('private').disabled=true;by('sanitized').disabled=true;status('Revise IDs únicos, modelo, chave e faixas numéricas.');}
  by('add').disabled=rows.length>=32;
  setRouteOptions();refreshEvaluation();
 }
 function render(value){
  ++importGeneration;
  rows=[];by('rows').replaceChildren();
  value.Connections.forEach((c,index)=>{
   const box=document.createElement('fieldset'),legend=document.createElement('legend'),grid=document.createElement('div');
   legend.textContent='Conexão '+(index+1);grid.className='grid';box.append(legend,grid);
   const r={
    ConnectionId:field(grid,'ID da conexão','ConnectionId',c.ConnectionId,index,'text','Identificador único local (1–64 caracteres). Usado no diagnóstico nativo.'),
    Provider:field(grid,'Provedor','Provider',c.Provider,index,'select','Determina o protocolo oficial e a autenticação.'),
    Enabled:field(grid,'Habilitar prova de conexão','Enabled',c.Enabled,index,'checkbox','Permite testar somente quando o comando nativo também autorizar consumo. Não habilita o monitor.'),
    Model:field(grid,'ID oficial do modelo','Model',c.Model,index,'text','Informe o ID disponível na sua conta de API. Não é uma lista de modelos homologados.'),
    ApiKey:field(grid,'API Key local','ApiKey',c.ApiKey,index,'password','Credencial privada. Opcional para Ollama e LM Studio locais. O arquivo com chave em texto simples pode ser lido por quem tiver acesso.'),
    Endpoint:field(grid,'Endpoint do recurso (Azure / Qwen)','Endpoint',M.provider(c.Provider).Endpoint?'':(c.Endpoint??''),index,'text','Somente endpoint HTTPS completo do recurso Azure OpenAI ou workspace Qwen autorizado. Não aceita hosts arbitrários, parâmetros, portas ou caminhos alternativos.'),
    TimeoutMs:field(grid,'Timeout (ms)','TimeoutMs',c.TimeoutMs,index,'number','Tempo limite local de espera: 1.000 a 120.000 ms; padrão 30.000. Não garante cancelamento remoto.'),
    MaxOutputTokens:field(grid,'Limite de saída (tokens)','MaxOutputTokens',c.MaxOutputTokens,index,'number','64 a 1.024, padrão 256. Limite por prova, não orçamento financeiro.')
   };
   const dest=document.createElement('p');dest.className='note';
   const update=()=>{const p=M.provider(r.Provider.value),custom=!p.Endpoint;
    r.Endpoint.disabled=!custom;r.Endpoint.parentElement.hidden=!custom;
    const endpoint=M.endpoint(p.Id,r.Model.value,custom?r.Endpoint.value:'',r.Enabled.checked);
    dest.textContent='Protocolo: '+p.Protocol+' · destino: '+(endpoint===null?'inválido':endpoint||'informe o endpoint do recurso')+' · sem redirecionamento. '+(p.Auth==='OptionalBearer'?'Loopback sem proxy; o serviço local pode encaminhar para nuvem.':'Credencial específica desta API.');
   };
   r.Provider.addEventListener('change',()=>{r.Endpoint.value='';update();refresh();});for(const input of [r.Model,r.Endpoint,r.Enabled])input.addEventListener('input',update);
   r.Enabled.addEventListener('change',update);update();box.append(dest);
   const remove=document.createElement('button');remove.type='button';remove.textContent='Remover conexão';remove.disabled=value.Connections.length===1;
   remove.addEventListener('click',()=>{const v=readUnchecked();v.Connections.splice(index,1);render(v);});
   box.append(remove);by('rows').append(box);rows.push(r);
   for(const input of Object.values(r)){input.addEventListener('input',refresh);input.addEventListener('change',refresh);}
  });
  refresh();
 }
 function download(privateExport){
  try{
   const v=readUnchecked();
   if(privateExport&&!confirm('Exportar JSON privado com API Keys em texto simples? Guarde fora do Git, em diretório pessoal protegido.'))return;
   const bytes=M.exportConfig(v,privateExport);
   if(new TextEncoder().encode(bytes).length>262144)throw Error('TFI_AI_PROBE_CONFIG');
   const url=URL.createObjectURL(new Blob([bytes],{type:'application/json'})),a=document.createElement('a');
   a.href=url;a.download=privateExport?'tfi-ai-probe.private.json':'tfi-ai-probe.sanitized.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
   status('Download solicitado. Confirme o arquivo e execute a validação nativa. Não foi aplicado ao monitor.');
  }catch{status('Exportação recusada. Revise o rascunho.');}
 }
 by('private').addEventListener('click',()=>download(true));
 by('sanitized').addEventListener('click',()=>download(false));
 by('add').addEventListener('click',()=>{
  const v=readUnchecked(),used=new Set(v.Connections.map(c=>c.ConnectionId.toLowerCase()));
  if(v.Connections.length>=32)return;
  let n=1;while(used.has('connection-'+n))n++;
  v.Connections.push({ConnectionId:'connection-'+n,Provider:'OpenAI',Enabled:false,Model:'REPLACE_WITH_MODEL_ID',ApiKey:'',TimeoutMs:30000,MaxOutputTokens:256});render(v);
 });
 by('clear').addEventListener('click',()=>{if(confirm('Descartar conexões, credenciais, rotas e limites desta página?')){render(sample);setEvaluation(evalSample);}});
 by('catalog').addEventListener('click',()=>{const v=readUnchecked();const used=new Set(v.Connections.map(c=>c.ConnectionId.toLowerCase()));for(const c of sample.Connections){if(v.Connections.some(x=>x.Provider===c.Provider))continue;if(v.Connections.length>=32)break;let id=c.ConnectionId,n=1;while(used.has(id.toLowerCase()))id=c.ConnectionId+'-'+n++;used.add(id.toLowerCase());v.Connections.push({...c,ConnectionId:id});}render(v);status('Catálogo adicionado sem substituir conexões existentes. Revise rotas e modelos.');});
 by('import').addEventListener('change',async e=>{
  const file=e.target.files[0],token=++importGeneration;if(!file)return;
  try{
   if(file.size>262144)throw Error('TFI_AI_PROBE_CONFIG');
   const v=M.parse(await file.text());if(token!==importGeneration)return;
   if(!confirm('Substituir o rascunho privado de conexões desta página?'))return;
   render(v);status('Conexões importadas. Revise as rotas da avaliação; nenhuma conexão comprovada.');
  }catch{if(token===importGeneration)status('Importação recusada. Formato inválido ou incompatível.');}
  finally{if(token===importGeneration||token+1===importGeneration)e.target.value='';}
 });

 let modelList=null,modelGeneration=0;
 by('model-list-import').addEventListener('change',async e=>{
  const f=e.target.files[0],token=++modelGeneration;if(!f)return;
  try{
   if(f.size>262144)throw Error('TFI_AI_MODELS_RESULT');
   const v=M.discovery(JSON.parse((await f.text()).replace(/^\ufeff/,'')));
   if(token!==modelGeneration)return;
   modelList=v;by('model-list-select').replaceChildren();
   for(const id of v.Models){const opt=document.createElement('option');opt.value=id;opt.textContent=id;by('model-list-select').append(opt);}
   by('model-list-apply').disabled=v.State!=='Succeeded'||!v.Models.length;
   by('model-list-status').textContent=v.State==='Succeeded'?v.Provider+' / '+v.ConnectionId+' · '+v.Models.length+' IDs'+(v.Partial?' (lista parcial)':'')+' · origem importada, não autenticada; modelo listado não comprova inferência.':'Consulta: '+v.State;
  }catch{if(token===modelGeneration){modelList=null;by('model-list-select').replaceChildren();by('model-list-apply').disabled=true;by('model-list-status').textContent='Resultado recusado.';}}
  finally{if(token===modelGeneration)e.target.value='';}
 });
 by('model-list-apply').addEventListener('click',()=>{
  if(!modelList||modelList.State!=='Succeeded')return;
  const matches=rows.filter(r=>r.Provider.value===modelList.Provider&&r.ConnectionId.value===modelList.ConnectionId);
  if(matches.length!==1){by('model-list-status').textContent='Conexão correspondente não localizada ou ambígua. Selecione o ID manualmente.';return;}
  const selected=by('model-list-select').value;
  if(!modelList.Models.includes(selected))return;
  if(!confirm('Substituir apenas o modelo da conexão '+modelList.ConnectionId+' por '+selected+'?'))return;
  matches[0].Model.value=selected;matches[0].Model.dispatchEvent(new Event('input',{bubbles:true}));
  by('model-list-status').textContent='Modelo aplicado ao rascunho. Exporte e valide novamente; nenhuma conexão comprovada.';
 });

 function renderDiagnostics(){
  const body=by('diagnostics');body.replaceChildren();
  for(const d of diagnostics){
   const row=document.createElement('tr');
   for(const val of [d.StartedUtc,d.AttemptId,d.Provider,d.State,d.HttpStatus,d.LatencyMs,d.InputTokens,d.OutputTokens,d.NetworkAttempted?'Sim':'Não']){
    const cell=document.createElement('td');cell.textContent=val==null?'—':String(val);row.append(cell);
   }
   body.append(row);
  }
 }
 by('result').addEventListener('change',async e=>{
  const f=e.target.files[0],token=++diagnosticGeneration;if(!f)return;
  try{
   if(f.size>16384)throw Error('TFI_AI_PROBE_RESULT');
   const d=M.result(JSON.parse((await f.text()).replace(/^\ufeff/,'')));
   if(token!==diagnosticGeneration)return;
   if(d.AttemptId&&diagnostics.some(x=>x.AttemptId===d.AttemptId)){status('Tentativa já apresentada.');return;}
   diagnostics=[d,...diagnostics].slice(0,100);renderDiagnostics();status('Diagnóstico importado; origem não autenticada. Não comprova a configuração ativa.');
  }catch{if(token===diagnosticGeneration)status('Diagnóstico recusado. Utilize somente o resultado sanitizado da prova nativa.');}
  finally{if(token===diagnosticGeneration)e.target.value='';}
 });
 by('clear-results').addEventListener('click',()=>{++diagnosticGeneration;diagnostics=[];by('result').value='';renderDiagnostics();status('Diagnósticos removidos da sessão.');});
 render(sample);setEvaluation(evalSample);
})();
