(()=>{
 'use strict';
 const root=document.getElementById('ai-probe-panel');
 if(!root)return;
 const M=TfiAiProbeEditor,by=id=>document.getElementById('ai-probe-'+id);
 const sample=M.parse(by('sample').textContent);
 const status=(msg)=>{by('status').textContent=msg;};
 let rows=[],importGeneration=0,diagnosticGeneration=0,diagnostics=[];
 function field(container,labelText,name,value,index,type,help){
  const wrap=document.createElement('div');wrap.className='field';
  const label=document.createElement('label'),input=document.createElement(type==='select'?'select':'input'),hint=document.createElement('small');
  const id='ai-probe-'+index+'-'+name;
  label.htmlFor=id;label.textContent=labelText;input.id=id;hint.id='hint_'+id;hint.textContent=help;input.setAttribute('aria-describedby',hint.id);
  if(type==='select'){for(const p of M.providers){const option=document.createElement('option');option.value=p;option.textContent=p;input.append(option);}}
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
 function readUnchecked(){return {Schema:M.schema,Connections:rows.map(r=>({ConnectionId:r.ConnectionId.value,Provider:r.Provider.value,Enabled:r.Enabled.checked,Model:r.Model.value,ApiKey:r.ApiKey.value,TimeoutMs:r.TimeoutMs.valueAsNumber,MaxOutputTokens:r.MaxOutputTokens.valueAsNumber}))};}
 function refresh(){
  try{M.validate(readUnchecked());by('private').disabled=false;by('sanitized').disabled=false;status('Estrutura preliminar válida. Nenhuma conexão comprovada.');}
  catch{by('private').disabled=true;by('sanitized').disabled=true;status('Revise IDs únicos, modelo, chave e faixas numéricas.');}
  by('add').disabled=rows.length>=32;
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
    ApiKey:field(grid,'API Key local','ApiKey',c.ApiKey,index,'password','Credencial privada. O arquivo exportado com chave em texto simples pode ser lido por quem tiver acesso.'),
    TimeoutMs:field(grid,'Timeout (ms)','TimeoutMs',c.TimeoutMs,index,'number','Tempo limite local de espera: 1.000 a 120.000 ms; padrão 30.000. Não garante cancelamento remoto.'),
    MaxOutputTokens:field(grid,'Limite de saída (tokens)','MaxOutputTokens',c.MaxOutputTokens,index,'number','64 a 1.024, padrão 256. Limite por prova, não orçamento financeiro.')
   };
   const dest=document.createElement('p');dest.className='note';const update=()=>{dest.textContent='Endpoint oficial: '+(M.endpoint(r.Provider.value,r.Model.value)??'modelo inválido')+' · sem redirecionamento';};
   r.Provider.addEventListener('change',update);r.Model.addEventListener('input',update);update();box.append(dest);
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
 by('clear').addEventListener('click',()=>{if(confirm('Descartar rascunho de conexões e credenciais desta página?'))render(sample);});
 by('import').addEventListener('change',async e=>{
  const file=e.target.files[0],token=++importGeneration;if(!file)return;
  try{
   if(file.size>262144)throw Error('TFI_AI_PROBE_CONFIG');
   const v=M.parse(await file.text());if(token!==importGeneration)return;
   if(!confirm('Substituir o rascunho privado de conexões desta página?'))return;
   render(v);status('Configuração importada. Nenhuma conexão comprovada.');
  }catch{if(token===importGeneration)status('Importação recusada. Formato inválido ou incompatível.');}
  finally{if(token===importGeneration||token+1===importGeneration)e.target.value='';}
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
 render(sample);
})();
