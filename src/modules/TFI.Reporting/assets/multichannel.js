const tfiChannelExtension = (()=>{
 'use strict';
 const root=document.getElementById('multichannel-views');
 const agenda=typeof TfiAgendaUi==='undefined'?null:TfiAgendaUi;
 const mailIds=new Set(['partition', 'basis', 'direction', 'folder', 'category', 'priority', 'involvement', 'party', 'attention', 'notice', 'from', 'until', 'reset', 'total', 'recap', 'distribution', 'involvement-chart', 'party-chart', 'priority-chart', 'attention-chart', 'notice-chart', 'occurred-day-chart', 'occurred-week-chart', 'occurred-month-chart', 'occurred-hour-chart', 'responsibility-chart', 'deadline-chart', 'response-chart', 'reason-chart', 'outrows', 'lineage', 'chart-basis', 'action-state', 'action-total', 'action-recap', 'action-state-chart', 'action-deadline-chart', 'action-age-chart']);
 const by=id=>root.querySelector('#'+(mailIds.has(id)?'mail-'+id:id));
 const partition=by('partition'),autoRefresh=byId('auto-refresh');
 const keys=['basis','direction','folder','category','priority','involvement','party','attention','notice','from','until'];
 if(partition)keys.push('partition');
 const actionKeys=by('action-state')?['action-state']:[];
 const filters=keys.map(by).filter(Boolean);
 const calKeys=['cal-period','cal-category','cal-response','cal-organizer','cal-source','cal-eligibility'].filter(k=>by(k));
 const channelViews=[
  ['outlook','▤','E-mails do Outlook','Comunicação por e-mail','Canal Outlook E-mail. Investigue mensagens, revisões e decisões de atenção.'],
  ['calendar','◷','Agenda e ocupação','Agenda e ocupação','Domínio de agenda. Veja a duração dos compromissos e as sobreposições nos canais Outlook Agenda e Teams Agenda.'],
  ['complementary-ai','✦','IA multicanal','Simulação de IA','Consulte as tentativas e a avaliação de evidências na configuração sintética.']
 ].filter(view=>by(view[0]));
 const has=view=>channelViews.some(item=>item[0]===view);
 const labels={OperationalDemand:'Demanda operacional',Informational:'Informativo',Inconclusive:'Inconclusivo',Greeting:'Saudação',Deleted:'Excluído',To:'Para',Cc:'Cc',Sender:'Remetente',Unknown:'Desconhecido',Internal:'Interno',External:'Externo',Alert:'Alertar (simulado)',Defer:'Adiar',Suppress:'Suprimir',None:'Nenhuma',Invite:'Convite',Update:'Atualização',Cancel:'Cancelamento',Reminder:'Lembrete',Forward:'Encaminhamento',Response:'Resposta',Share:'Compartilhamento'};
 const dimensions={category:'distribution',involvement:'involvement-chart',party:'party-chart',priority:'priority-chart',attention:'attention-chart',notice:'notice-chart'};
 if(partition)Object.assign(dimensions,{occurredDay:'occurred-day-chart',occurredWeek:'occurred-week-chart',occurredMonth:'occurred-month-chart',occurredHour:'occurred-hour-chart',responsibility:'responsibility-chart',deadline:'deadline-chart',response:'response-chart',reason:'reason-chart'});
 const semanticLabels={NotEvaluated:'Não avaliado',NotEstablished:'Não estabelecida',ExplicitRequestEvidence:'Pedido explícito',Date:'Data',Minute:'Data e minuto',Verified:'Vínculo verificado',Unverified:'Vínculo não verificado',Legacy:'Método legado',TextUnknown:'Texto desconhecido',RecipientUnknown:'Destinatário desconhecido',SeparationUncertain:'Separação incerta',Automation:'Automação',MeetingNotice:'Notificação de agenda',Sent:'Enviado',CopyOnly:'Em cópia',NegationOrAmbiguity:'Negação ou ambiguidade',MultipleRecipients:'Vários destinatários',DeadlineUncertain:'Prazo incerto',ExplicitRequest:'Pedido explícito',NoRequest:'Sem padrão reconhecido'};
 Object.assign(labels,semanticLabels,{PotentialAction:'Ação potencial',ResponseObserved:'Resposta observada',NoActionEvidence:'Sem evidência de ação',RemovedRevision:'Revisão excluída',NoExplicitDeadline:'Sem prazo explícito',PastCivilDay:'Dia do prazo transcorrido',SameCivilDay:'Dia da fronteira',FutureCivilDay:'Dia futuro'});
 function dimensionLabel(id,k){
  if(id==='occurred-day-chart'||id==='occurred-week-chart')return k.split('-').reverse().join('/');
  if(id==='occurred-month-chart')return k.split('-').reverse().join('/');
  if(id==='occurred-hour-chart')return k.padStart(2,'0')+'h';
  if(id==='deadline-chart'&&k==='None')return 'Sem prazo explícito';
  return labels[k]||k;
 }
 const isDate=k=>k==='from'||k==='until';
 const workspaceStateKey='tfiWorkspace';
 const presets=new Set(['available','today','yesterday','7','30','week','month']);
 const savedWorkspace=history.state?.[workspaceStateKey];
 let currentPage='exec',teamsReady=false,historyBasis='history';
 function selectTeamsBasis(page){
  state.basis=page==='history'?historyBasis:'history';
 }
 function readTeams(){
  return {
   start:byId('start').value,end:byId('end').value,
   filters:Object.fromEntries(Object.keys(fieldNames).map(key=>[key,byId(key).value])),
   preset:state.preset,historyBasis,groupDetail:state.groupDetail,checked:[...state.checked],
   agenda:agenda?.capture(),
   collapsed:byId('shell').classList.contains('collapsed'),
   details:[...root.querySelectorAll('details[id][open]')].map(el=>el.id)
  };
 }
 function rememberTeams(){
  if(!teamsReady)return;
  if(state.page==='history')historyBasis=state.basis;
  // O estado da aba fica na mesma entrada de histórico. Identidades de grupo não entram no endereço.
  const next=readTeams();
  if(JSON.stringify(next)!==JSON.stringify(history.state?.[workspaceStateKey]))history.replaceState({[workspaceStateKey]:next},'');
 }
 function restoreTeams(){
  if(savedWorkspace){
   for(const key of ['start','end']){
    const value=savedWorkspace[key];
    if(typeof value==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(value)&&Number.isFinite(Date.parse(value+'T00:00:00Z')))byId(key).value=value;
   }
   for(const key of Object.keys(fieldNames)){
    const el=byId(key),value=savedWorkspace.filters?.[key];
    if(typeof value!=='string')continue;
    if(!Array.from(el.options).some(option=>option.value===value)){
     if(!['group','cfg','cat'].includes(key)||!/^[A-Za-z0-9_.:-]{1,160}$/.test(value))continue;
     const unavailableOption=element('option',null,'Seleção sem dados na publicação atual');
     unavailableOption.value=value;unavailableOption.disabled=true;el.append(unavailableOption);
    }
    el.value=value;
   }
   if(presets.has(savedWorkspace.preset))state.preset=savedWorkspace.preset;
   if(savedWorkspace.historyBasis==='stock')historyBasis='stock';
   if(groupIds.includes(savedWorkspace.groupDetail))state.groupDetail=savedWorkspace.groupDetail;
   if(Array.isArray(savedWorkspace.checked))state.checked=new Set(savedWorkspace.checked.filter(i=>Number.isInteger(i)&&i>=0&&i<checklist.length));
   byId('shell').classList.toggle('collapsed',savedWorkspace.collapsed===true);
   agenda?.restore(savedWorkspace.agenda);
   if(Array.isArray(savedWorkspace.details)){
    for(const el of root.querySelectorAll('details[id]'))el.open=savedWorkspace.details.includes(el.id);
   }
  }
  teamsReady=true;
 }
 function day(value){
  if(!value)return '';
  const m=/^(\d{2})\/(\d{2})\/(\d{4})$/.exec(value);
  if(!m||Number(m[3])<1900)return null;
  const iso=m[3]+'-'+m[2]+'-'+m[1],d=new Date(iso+'T00:00:00Z');
  return Number.isFinite(d.getTime())&&d.toISOString().slice(0,10)===iso?iso:null;
 }
 function validValue(k,v){
  const el=by(k);
  return !!el&&(isDate(k)?day(v)!==null:Array.from(el.options).some(o=>o.value===v));
 }
 // Fragmento local contém somente valores enumerados e datas válidas, nunca conteúdo, IDs ou credenciais.
 function save(page=currentPage){
  currentPage=page;
  const p=new URLSearchParams();
  p.set('view',page);
  for(const k of keys.concat(calKeys,actionKeys)){const el=by(k);if(el&&validValue(k,el.value))p.set(k,el.value);}
  if(autoRefresh)p.set('refresh',autoRefresh.checked?'1':'0');
  const hash='#tfi-v1?'+p.toString();
  if(location.hash!==hash)history.replaceState(history.state,'',hash);
 }
 function restore(){
  const raw=location.hash;
  const legacy=page=>page==='teams'?'exec':page==='ai'?'complementary-ai':page;
  if(!raw.startsWith('#tfi-v1?')||raw.length>1200)return legacy(raw.slice(1));
  const p=new URLSearchParams(raw.slice(8));
  if(autoRefresh)autoRefresh.checked=p.get('refresh')==='1';
  for(const k of keys.concat(calKeys,actionKeys)){const v=p.get(k);if(v!==null&&validValue(k,v))by(k).value=v;}
  return p.get('view')||legacy(p.get('channel'));
 }
 function show(page){
  root.hidden=!has(page);
  byId('workspace-overview').hidden=page!=='exec';
  const health=byId('operational-health');
  if(health)health.hidden=page!=='ops';
  byId('report-settings').hidden=page!=='ops';
  for(const [id] of channelViews)by(id).hidden=id!==page;
 }
 function barChart(id,map,total){
  const chart=by(id);chart.replaceChildren();
  if(!map.size){const note=document.createElement('p');note.textContent='Sem registros no recorte';chart.append(note);return;}
  for(const [k,v] of [...map].sort((x,y)=>y[1]-x[1]||x[0].localeCompare(y[0]))){
   const line=document.createElement('div'),text=document.createElement('span'),meter=document.createElement('meter');
   text.textContent=dimensionLabel(id,k)+' · '+v+' ('+(100*v/total).toLocaleString('pt-BR',{maximumFractionDigits:1})+'%)';
   meter.min=0;meter.max=total;meter.value=v;meter.setAttribute('aria-label',text.textContent);line.append(text,meter);chart.append(line);
  }
 }
 function kpi(label,value){
  const card=document.createElement('article'),heading=document.createElement('div'),number=document.createElement('strong');
  card.className='card kpi';heading.className='label';number.className='value';
  heading.textContent=label;number.textContent=value;
  if(value==='Não aferido')number.classList.add('unavailable');
  card.append(heading,number);
  return card;
 }
 function renderAction(valid,partitionValid,a,b){
  const pick=by('action-state');if(!pick)return;
  const states=new Map(),deadlines=new Map(),ages=new Map();
  const add=(map,key,n)=>map.set(key,(map.get(key)||0)+n);
  let total=0,requests=0,past=0;
  for(const row of document.querySelectorAll('#mail-action-outrows tr')){
   const d=row.dataset;
   const show=valid&&partitionValid&&d.basis===by('basis').value&&keys.filter(k=>k!=='basis'&&!isDate(k)).every(k=>!by(k).value||d[k]===by(k).value)&&(!a||d.day>=a)&&(!b||d.day<=b)&&(!pick.value||d.actionState===pick.value);
   row.hidden=!show;if(!show)continue;
   const v=Number(d.value);total+=v;add(states,d.actionState,v);
   if(d.actionState==='PotentialAction'||d.actionState==='ResponseObserved'){
    requests+=v;add(deadlines,d.deadlineState,v);
    const age=d.age===''?null:Number(d.age);
    const band=age===null||!Number.isInteger(age)||age<0?'Desconhecido':age===0?'0 dia':age<=2?'1–2 dias':age<=7?'3–7 dias':age<=30?'8–30 dias':'Mais de 30 dias';
    add(ages,band,v);
    if(d.actionState==='PotentialAction'&&d.deadlineState==='PastCivilDay')past+=v;
   }
  }
  const recap=by('action-recap');recap.replaceChildren();
  const caption=by('basis').value==='Current'?'mensagens vigentes':'revisões históricas';
  by('action-total').textContent=!valid?'Período inválido.':!partitionValid?'Partição indisponível.':number.format(total)+' '+caption+' no recorte; '+number.format(requests)+' com evidência explícita. Gráficos de prazo e idade usam apenas esse último denominador.';
  if(valid&&partitionValid){
   const evaluated=partition?.value.startsWith('outlook-rules-2.0:');
   const shownCount=key=>evaluated?number.format(states.get(key)||0):'Não avaliado';
   for(const [label,v] of [['Registros no recorte',number.format(total)],['Ação potencial',shownCount('PotentialAction')],['Resposta observada',shownCount('ResponseObserved')],['Ação potencial com dia do prazo transcorrido',evaluated?number.format(past):'Não avaliado'],['Inconclusivos',shownCount('Inconclusive')],['Não avaliados',number.format(states.get('NotEvaluated')||0)]])recap.append(kpi(label,v));
  }
  barChart('action-state-chart',states,total);
  barChart('action-deadline-chart',deadlines,requests);
  barChart('action-age-chart',ages,requests);
 }
 function render(){
  if(!by('basis'))return;
  const a=day(by('from').value),b=day(by('until').value),valid=a!==null&&b!==null&&(!a||!b||a<=b);
  let n=0,received=0,sent=0,demand=0,uncertain=0,alerts=0,deadlines=0,responseCount=0,responseSeconds=0;
  const partitionValid=!partition||validValue('partition',partition.value);
  const evidenceEvaluated=!!partition&&partition.value.startsWith('outlook-rules-2.0:');
  const groups=Object.fromEntries(Object.keys(dimensions).map(k=>[k,new Map()]));
  for(const row of document.querySelectorAll('#mail-outrows tr')){
   const d=row.dataset;
   const show=valid&&partitionValid&&d.basis===by('basis').value&&keys.filter(k=>k!=='basis'&&!isDate(k)).every(k=>!by(k).value||d[k]===by(k).value)&&(!a||d.day>=a)&&(!b||d.day<=b);
   row.hidden=!show;
   if(!show)continue;
   const v=Number(d.value);n+=v;
   if(d.direction==='Received')received+=v;if(d.direction==='Sent')sent+=v;
   if(d.category==='OperationalDemand')demand+=v;if(d.category==='Inconclusive')uncertain+=v;
   if(d.attention==='Alert')alerts+=v;
   if(partition){if(d.deadline==='Date'||d.deadline==='Minute')deadlines+=v;responseCount+=Number(d.responseCount);responseSeconds+=Number(d.responseSeconds);}
   for(const k of Object.keys(dimensions))groups[k].set(d[k],(groups[k].get(d[k])||0)+v);
  }
  const basis=by('basis').value;
  const displayed=(basis==='Current'?(n===1?' mensagem vigente':' mensagens vigentes'):(n===1?' revisão distinta':' revisões distintas'));
  const boundary=a&&b?' de '+date(a)+' a '+date(b):a?' a partir de '+date(a):b?' até '+date(b):' no período observado disponível';
  const total=by('total');total.textContent=!valid?'Período inválido. Use dd/mm/aaaa.':!partitionValid?'Nenhuma partição disponível.':number.format(n)+displayed+boundary+'. Cobertura independente desconhecida.';
  const recap=by('recap');recap.replaceChildren();
  by('chart-basis').textContent=valid&&partitionValid?'Cada distribuição usa o total do recorte como denominador ('+number.format(n)+displayed+').':'';
  if(partition)by('lineage').textContent=partitionValid?'Indicadores do método/configuração selecionados. Data do filtro: observação da revisão. Gráficos temporais: ocorrência em São Paulo. Vínculo não prova conclusão.':'Nenhuma partição disponível.';
  if(valid&&partitionValid){
   const cards=[['Recebidos',received],['Enviados',sent],['Demandas',demand],['Inconclusivos',uncertain],['Intenções de alerta',alerts]];
   if(partition)cards.push(['Prazos explícitos',evidenceEvaluated?deadlines:'Não avaliado'],['Respostas vinculadas',evidenceEvaluated?responseCount:'Não avaliado'],['Intervalo médio das respostas vinculadas',evidenceEvaluated&&responseCount?(responseSeconds/responseCount).toLocaleString('pt-BR',{maximumFractionDigits:1})+' s':'Não aferido']);
   for(const [label,v] of cards){
    recap.append(kpi(label,String(v)));
   }
  }
  for(const [k,id] of Object.entries(dimensions))barChart(id,groups[k],n);
  renderAction(valid,partitionValid,a,b);
 }
 function renderCalendar(){
  if(!by('cal-period'))return;
  const chosen=by('cal-period').value,days=[...document.querySelectorAll('#cal-days tr')];
  const matchDay=d=>!chosen||(chosen.startsWith('w:')?d.week===chosen.slice(2):chosen.startsWith('m:')?d.month===chosen.slice(2):d.day===chosen);
  const visibleDays=days.filter(row=>matchDay(row.dataset)).map(row=>row.dataset.day).sort();
  const totals={gross:0,occupied:0,conflict:0,work:0,within:0,outside:0,meetingGross:0,meetingOccupied:0,meetingConflict:0,focus:0,recurring:0,free:0,blocks:0};
  let known=true,longest=0,selected=0;
  const trend=by('cal-trend');trend.replaceChildren();
  for(const row of days){
   const d=row.dataset;row.hidden=!matchDay(d);if(row.hidden)continue;selected++;
   if(d.coverage!=='ControlledComplete')known=false;
   for(const k of Object.keys(totals)){const v=Number(d[k]);if(Number.isFinite(v))totals[k]+=v;}
   if(Number.isFinite(Number(d.longest)))longest=Math.max(longest,Number(d.longest));
   const line=document.createElement('div'),label=document.createElement('span'),meter=document.createElement('meter');
   label.textContent=d.day.split('-').reverse().join('/')+' · '+Number(d.occupied).toLocaleString('pt-BR')+' min observados';
   meter.min=0;meter.max=Math.max(1440,Number(d.occupied));meter.value=Number(d.occupied);meter.setAttribute('aria-label',label.textContent);line.append(label,meter);trend.append(line);
  }
  for(const row of document.querySelectorAll('#cal-heat tr'))row.hidden=!matchDay(row.dataset);
  const num=n=>n.toLocaleString('pt-BR',{maximumFractionDigits:2});
  known=known&&selected>0;
  by('cal-current-period').textContent=selected
   ?(selected===1?date(visibleDays[0]):date(visibleDays[0])+' a '+date(visibleDays[visibleDays.length-1]))
       +' · '+selected+(selected===1?' dia':' dias')+' · '+(known?'Cobertura completa neste recorte.':'Percentual da jornada e tempo livre não aferidos neste recorte.')
   :'Sem dias observados no recorte.';
  const cards=by('cal-cards'),secondary=by('cal-secondary-cards');
  cards.replaceChildren();secondary.replaceChildren();
  const mainMetrics=[
   ['Tempo ocupado (min)',num(totals.occupied)],
   ['Sobreposição de compromissos (min)',num(totals.conflict)],
   ['Ocupação da jornada',known&&totals.work>0?num(100*totals.within/totals.work)+'%':'Não aferido'],
   ['Tempo livre estimado (min)',known?num(totals.free):'Não aferido']
  ];
  const otherMetrics=[
   ['Tempo bruto (min)',num(totals.gross)],['Reuniões brutas (min)',num(totals.meetingGross)],
   ['Reuniões únicas (min)',num(totals.meetingOccupied)],['Conflito de reuniões (min)',num(totals.meetingConflict)],
   ['Foco protegido (min)',num(totals.focus)],['Recorrência (min)',num(totals.recurring)],
   ['Jornada (min)',num(totals.work)],['Dentro da jornada (min)',num(totals.within)],['Fora da jornada (min)',num(totals.outside)],
   ['Blocos livres',known?num(totals.blocks):'Não aferido'],['Maior bloco livre (min)',known?num(longest):'Não aferido']
  ];
  for(const [label,result] of mainMetrics)cards.append(kpi(label,result));
  for(const [label,result] of otherMetrics)secondary.append(kpi(label,result));
  const group=new Map(),durations=[];
  for(const row of document.querySelectorAll('#cal-detail tr')){
   const d=row.dataset;row.hidden=!visibleDays.some(day=>day>=d.first&&day<=d.last)||calKeys.slice(1).some(k=>by(k).value&&by(k).value!==d[k.slice(4)]);
   if(!row.hidden){group.set(d.category,(group.get(d.category)||0)+1);durations.push(Number(d.minutes));}
  }
  durations.sort((a,b)=>a-b);const n=durations.length,median=n?(durations[Math.floor((n-1)/2)]+durations[Math.floor(n/2)])/2:null;
  by('cal-detail-total').textContent=n+(n===1?' ocorrência na lista':' ocorrências na lista')+' · duração média na janela: '+(n?num(durations.reduce((a,b)=>a+b,0)/n)+' min':'não aferida')+' · mediana: '+(n?num(median)+' min':'não aferida')+'.';
  const chart=by('cal-composition');chart.replaceChildren();
  const options=Array.from(by('cal-category').options);
  for(const [k,v] of [...group].sort((a,b)=>b[1]-a[1])){
   const line=document.createElement('div'),label=document.createElement('span'),meter=document.createElement('meter');
   label.textContent=((options.find(o=>o.value===k)||{}).textContent||k)+' · '+v;
   meter.min=0;meter.max=n;meter.value=v;meter.setAttribute('aria-label',label.textContent);line.append(label,meter);chart.append(line);
  }
 }

 function initializeExternalAi(){
  const body=by('external-ai-rows');if(!body)return;
  const rows=[...body.rows],fields=[['external-ai-provider',5],['external-ai-channel',3],['external-ai-state',8],['external-ai-connection',6],['external-ai-model',7]];
  const controls=fields.map(([id,index])=>[by(id),index]);
  if(controls.some(([el])=>!el))return;
  for(const [el,index] of controls){
   const values=[...new Set(rows.map(row=>row.cells[index]?.textContent??'').filter(Boolean))].sort((a,b)=>a.localeCompare(b,'pt-BR'));
   for(const val of values){const option=document.createElement('option');option.value=val;option.textContent=val;el.append(option);}
  }
  const render=()=>{let n=0;for(const row of rows){row.hidden=controls.some(([el,index])=>el.value&&el.value!==row.cells[index]?.textContent);if(!row.hidden)n++;}
   by('external-ai-filter-count').textContent=n+' de '+rows.length+' registros apresentados; os cartões acima representam toda a sessão.';};
  for(const [el] of controls)el.addEventListener('change',render);
  by('external-ai-reset').addEventListener('click',()=>{for(const [el] of controls)el.value='';render();});
  render();
 }
 function initialize(){
  initializeExternalAi();
  render();renderCalendar();
  agenda?.initialize(rememberTeams);
  for(const el of filters.concat(actionKeys.map(by)))el.addEventListener('change',()=>{render();save();});
  for(const k of calKeys)by(k).addEventListener('change',()=>{renderCalendar();save();});
  if(by('reset'))by('reset').addEventListener('click',()=>{
   for(const el of filters.concat(actionKeys.map(by))){
    if(el.id==='mail-partition')el.selectedIndex=0;else el.value=el.id==='mail-basis'?'Current':'';
   }
   render();save();
  });
  byId('view').addEventListener('change',event=>{if(/^check-\d+$/.test(event.target.id))rememberTeams();});
  root.addEventListener('toggle',event=>{if(event.target.matches('details[id]'))rememberTeams();},true);
  if(autoRefresh){
   const reload=()=>{rememberTeams();save();location.reload();};
   byId('workspace-refresh-now').addEventListener('click',reload);
   autoRefresh.addEventListener('change',()=>save());
   setInterval(()=>{
    const active=document.activeElement;
    if(!autoRefresh.checked||document.hidden||(active&&['INPUT','SELECT','TEXTAREA'].includes(active.tagName)))return;
    reload();
   },30000);
  }
 }
 return {views:channelViews,has,show,save,restore,initialize,rememberTeams,restoreTeams,selectTeamsBasis};
})();
