/* Isolated UI, no persistence or network; render only text nodes. */
(()=>{
'use strict';
const payload=document.getElementById('workstream-projection');
if(!payload)return;
const $=id=>document.getElementById('ws-'+id),box=$('results'),status=$('status');
const labels={Reports:'Relatórios',Documents:'Documentos',Deliveries:'Entregas',Data:'Dados',Projects:'Projetos',Incidents:'Incidentes',Finance:'Finanças',Candidate:'Candidato lexical',Ambiguous:'Vários temas candidatos',Unclassified:'Sem termo reconhecido',UnknownText:'Texto desconhecido',UncertainText:'Separação incerta',ExcludedNature:'Natureza excluída',UnverifiedRevision:'Revisão não verificada',Available:'Disponível',Empty:'Sem registros materializados',Partial:'Parcial',Unavailable:'Indisponível',Capacity:'Limite de apresentação',Reconciled:'Reconciliado',PotentialAction:'Ação potencial',ResponseObserved:'Resposta observada',Inconclusive:'Inconclusivo',NotEvaluated:'Não avaliado',NoActionEvidence:'Sem evidência de ação',PastCivilDay:'Dia do prazo transcorrido',SameCivilDay:'Dia da fronteira',FutureCivilDay:'Dia futuro',NoExplicitDeadline:'Sem prazo explícito',Unknown:'Desconhecido',OperationalDemand:'Demanda operacional',Informational:'Informativo',Greeting:'Saudação',ControlledComplete:'Completa no corpus',TeamsAgenda:'Teams Agenda',OutlookAgenda:'Outlook Agenda',NoCandidate:'Sem candidato',Contradictory:'Contraditório',MultipleCandidates:'Múltiplos candidatos',StableObserved:'Vínculo estável observado',ContextualOnly:'Somente contextual',TargetUnknown:'Alvo desconhecido',TargetConflict:'Alvo em conflito',TargetCancelled:'Alvo cancelado',TargetDeleted:'Alvo excluído',TargetObserved:'Alvo observado',NotEstablished:'Não estabelecido',Coexistence:'Coexistência de sinais',ThresholdNotMet:'Limiar não atendido'};
Object.assign(labels,{TeamsMessage:'Teams Mensagens',OutlookEmail:'Outlook E-mail'});
const el=(tag,text)=>{const x=document.createElement(tag);if(text!==undefined)x.textContent=String(text);return x;};
const fmt=n=>n===null||n===undefined?'Não aferido':typeof n==='number'?n.toLocaleString('pt-BR',{maximumFractionDigits:2}):(labels[n]||n);
const date=s=>s.split('-').reverse().join('/');
function cards(v){
 const grid=el('div');grid.className='grid ws-cards';
 const observed=v.Daily.filter(r=>r.Signal!=='NotEvaluated');
 const values=[['Demandas Teams',v.Teams.Demand,'Classificações vigentes; não tarefas'],['Ações potenciais Outlook',v.Outlook.Potential,'Sem resposta vinculada à revisão'],['Respostas observadas Outlook',v.Outlook.Response,'Não provam conclusão'],['Dias com coexistência',observed.length?v.Daily.filter(r=>r.Signal==='Coexistence').length:null,v.Daily.length-observed.length+' dias indeterminados no recorte'],['Mensagens com tema candidato',v.Topics.State==='Reconciled'?v.Topics.Rows.filter(r=>r.State==='Candidate').reduce((n,r)=>n+r.Count,0):null,'Outlook; taxonomia lexical, não identidade']];
 for(const [label,value,note] of values){const card=el('article');card.className='card kpi';const a=el('div',label),b=el('p',fmt(value)),c=el('p',note);a.className='label';b.className='value';c.className='sub';card.append(a,b,c);grid.append(card);}
 return grid;
}
function readDate(s){if(!s)return '';const m=/^(\d{2})\/(\d{2})\/(\d{4})$/.exec(s);return m?m[3]+'-'+m[2]+'-'+m[1]:'invalid';}
function table(title,headers,rows,limit=100){
 const d=el('details');d.className='card';d.open=true;d.append(el('summary',title+' · '+rows.length+' linhas'));
 const wrap=el('div');wrap.className='table';wrap.tabIndex=0;wrap.setAttribute('role','region');wrap.setAttribute('aria-label',title);
 const t=el('table'),h=el('thead'),hr=el('tr'),b=el('tbody');for(const a of headers){const th=el('th',a);th.scope='col';hr.append(th);}h.append(hr);t.append(h,b);wrap.append(t);d.append(wrap);
 if(!rows.length){d.append(el('p','Sem linhas reconciliadas no recorte.'));return d;}
 let page=0;const nav=el('div');nav.className='actions';const prev=el('button','Anterior'),next=el('button','Próxima'),caption=el('span');prev.type=next.type='button';caption.setAttribute('role','status');nav.append(prev,caption,next);d.append(nav);
 const render=()=>{b.replaceChildren();for(const row of rows.slice(page*limit,(page+1)*limit)){const tr=el('tr');for(const v of row)tr.append(el('td',fmt(v)));b.append(tr);}prev.disabled=page===0;next.disabled=(page+1)*limit>=rows.length;caption.textContent=(page+1)+' / '+Math.ceil(rows.length/limit);};
 prev.addEventListener('click',()=>{if(page>0){page--;render();}});next.addEventListener('click',()=>{if((page+1)*limit<rows.length){page++;render();}});render();return d;
}
try{
 const p=TfiWorkstream.validate(JSON.parse(payload.textContent)),parts=TfiWorkstream.partitions(p);
 for(const [id,items] of [['teams',parts.Teams],['outlook',parts.Outlook]]){
  const s=$(id);const blank=el('option','Não selecionado');blank.value='';s.append(blank);
  for(const [value,name] of items){const caption=name.split(' · ').map(x=>x.length>40?x.slice(0,24)+'…'+x.slice(-8):x).join(' · ');const op=el('option',caption);op.value=value;op.title=name;s.append(op);}if(items.length===1)s.value=items[0][0];
 }
 const render=()=>{
  try{
   const f={from:readDate($('from').value),until:readDate($('until').value),teams:$('teams').value,outlook:$('outlook').value,demand:$('demand').value===''?NaN:Number($('demand').value),occupancy:$('occupancy').value===''?NaN:Number($('occupancy').value)};
   const v=TfiWorkstream.evaluate(p,f);
   status.textContent='Teams: '+fmt(p.Teams.State)+' · Outlook: '+fmt(p.Outlook.State)+' · Agenda: '+fmt(p.Calendar.State)+' · '+v.Daily.length+' dias materializados no recorte. Sem cobertura independente da comunicação.';
   const t=v.Teams,o=v.Outlook;
   box.replaceChildren(cards(v),table('Atuação por canal',['Canal','Unidade','Base','Sinal de demanda','Ação potencial sem resposta vinculada','Resposta observada','Inconclusivos','Dia do prazo transcorrido'],
    [['Teams Mensagens','Classificações vigentes',t.Base,t.Demand,null,null,t.Uncertain,null],['Outlook E-mail','Mensagens vigentes',o.Base,o.Explicit,o.Potential,o.Response,o.Uncertain,o.Past]]),
    table('Grupos Teams · '+fmt(v.GroupState),['Grupo no snapshot','Classificações','Demandas','Inconclusivos'],v.Groups.map(r=>[r.Group===0?'Sem grupo identificado':'Grupo '+r.Group,r.Base,r.Demand,r.Uncertain])),
    table('Teams · famílias classificatórias (não assuntos)',['Categoria','Classificações','Demandas','Inconclusivos'],v.Families.map(r=>[r.Category,r.Base,r.Demand,r.Uncertain])),
    table('Teams · prioridade',['Prioridade','Classificações','Demandas','Inconclusivos'],v.Priorities.map(r=>[r.Priority,r.Base,r.Demand,r.Uncertain])),
    table('Outlook · evidências de atuação',['Estado','Mensagens vigentes'],o.States),
    table('Outlook · prazos de ações potenciais',['Dia do prazo','Mensagens vigentes'],o.Deadlines),
    table('Outlook · famílias classificatórias (não assuntos)',['Categoria','Mensagens vigentes'],o.Categories),
    el('p','Temas Outlook: apenas candidatos lexicais, não tarefas. A projeção verifica hash do corpus e da revisão, exclui texto citado/assinatura quando a separação é conhecida, e conserva abstenções. Perfil SHA-256: '+(v.Topics.Fingerprint||'não aferido')+'.'),
    table('Outlook · temas sintéticos · '+fmt(v.Topics.State),['Estado','Tema','Mensagens vigentes','Classificações de demanda'],v.Topics.Rows.map(r=>[r.State,r.Topic,r.Count,r.Demand])),
    table('Outlook · prioridade',['Prioridade','Mensagens vigentes'],o.Priorities),
    table('Coexistência por dia civil',['Dia SP','Classificações Teams','Demandas Teams','E-mails vigentes','Ações potenciais Outlook','Ocupação única (min)','Reuniões únicas (min)','Jornada (min)','Ocupação na jornada (%)','Cobertura agenda','Sinal de triagem'],v.Daily.map(r=>[date(r.Day),r.Teams.Base,r.Teams.Demand,r.Outlook.Base,r.Outlook.Potential,r.Calendar?.Occupied,r.Calendar?.Meeting,r.Calendar?.Work,r.Calendar?.Percent,r.Calendar?.Coverage,r.Signal])),
    el('p','Notificações de agenda: snapshot inteiro, não submetido ao recorte civil acima. Notificações e candidatos são unidades distintas; vínculo estável não vincula a revisão de e-mail ou mensagem Teams.'),
    table('Evidência de relação da agenda · '+fmt(v.NoticeState),['Superfície','Relação','Estado do alvo','Notificações','Candidatos'],v.Notices.map(r=>[r.Surface,r.Relation,r.Target,r.Notices,r.Candidates])));
  }catch(e){box.replaceChildren();status.textContent='Recorte inválido ou projeção incompatível. Nenhum indicador calculado.';}
 };
 for(const id of ['from','until','teams','outlook','demand','occupancy'])$(id).addEventListener('change',render);
 $('reset').addEventListener('click',()=>{$('from').value=$('until').value='';$('teams').value=parts.Teams.length===1?parts.Teams[0][0]:'';$('outlook').value=parts.Outlook.length===1?parts.Outlook[0][0]:'';$('demand').value='3';$('occupancy').value='75';render();});
 // Do not rebuild large tables until the user opens the panel.
 document.getElementById('workstream-panel').addEventListener('toggle',e=>{if(e.target.open)render();});
 status.textContent='Abra o painel para calcular os indicadores locais.';
}catch(e){box.replaceChildren();status.textContent='Projeção indisponível ou incompatível. Os demais painéis permanecem disponíveis.';}
})();
