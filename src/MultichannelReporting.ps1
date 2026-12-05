# Painel único por domínio, sem cruzar denominadores.
. (Join-Path $PSScriptRoot 'MultisourceReporting.ps1')
. (Join-Path $PSScriptRoot 'CalendarReporting.ps1')
. (Join-Path $PSScriptRoot 'AiReporting.ps1')
function Get-TfiMultichannelLabel([string]$Value) {
    $labels=@{Disabled='Desabilitado';Pending='Aguardando';Available='Disponível';Completed='Concluído';Unavailable='Indisponível';Failed='Falha';RetryExhausted='Retentativas esgotadas';Backpressure='Admissão bloqueada';Acquiring='Adquirindo';Quarantined='Retorno em quarentena';Timeout='Tempo limite';AcquisitionFailed='Falha de aquisição';ProjectionFailed='Falha de projeção';ProjectionPending='Projeção pendente';StoppedPending='Parado com aquisição descartada';
        Inbox='Caixa de entrada';Sent='Enviados';Archive='Arquivo';Unknown='Desconhecido';Received='Recebido';To='Para';Cc='Cc';Sender='Remetente';
        Internal='Interno';External='Externo';OperationalDemand='Demanda operacional';Informational='Informativo';Inconclusive='Inconclusivo';Greeting='Saudação';Deleted='Excluído';
        Alert='Alertar (simulado)';Defer='Adiar';Suppress='Suprimir';None='Nenhuma';Invite='Convite';Update='Atualização';Cancel='Cancelamento';Reminder='Lembrete';Forward='Encaminhamento';Response='Resposta';Share='Compartilhamento';
        NotEvaluated='Não avaliado';NotEstablished='Não estabelecida';ExplicitRequestEvidence='Evidência de pedido explícito';Verified='Vínculo verificado';Unverified='Vínculo não verificado';
        Accepted='Aceita';Correction='Correção';Duplicate='Duplicata';Replay='Repetição de entrega';LateRevision='Revisão tardia';OrphanRevision='Sem criação conhecida'}
    if ($labels.ContainsKey($Value)) { $labels[$Value] } else { $Value }
}
function Write-TfiMultichannelReport($Store,[string]$Name,$Teams,$Outlook,[string]$TeamsState,[string]$OutlookState,[ValidateSet('Sequential','Concurrent')][string]$Mode='Sequential',$Calendar=$null,$Ai=$null) {
    $semantic=$null -ne $Outlook -and $Outlook.Schema -ceq 'TFI.Outlook.Insights/1.1'
    $hashes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $body=[Text.StringBuilder]::new()
    $null=$body.Append('<section id="teams"><h2>Microsoft Teams · Mensagens</h2>')
    $null=$body.Append(('<p>Estado do processamento: {0}</p>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $TeamsState))))
    if ($null -ne $Teams) {
        $child=ConvertTo-TfiReportHtml $Teams
        $match=[regex]::Match($child,'(?s)<script>(.*?)</script>')
        if (-not $match.Success) { throw 'TFI_MC_REPORT_SCRIPT' }
        $before=$match.Groups[1].Value
        $after=$before.Replace("if (location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);","if (window.parent===window && location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);")
        $sha=[Security.Cryptography.SHA256]::Create()
        try {
            $old=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($before)))
            $new=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($after)))
        } finally { $sha.Dispose() }
        $child=$child.Replace($before,$after).Replace("'sha256-$old'","'sha256-$new'")
        foreach ($h in [regex]::Matches($child,"'sha256-[A-Za-z0-9+/=]+'")) { $null=$hashes.Add($h.Value) }
        $null=$body.Append(('<details id="teams-panel"><summary>Abrir relatório Teams</summary><iframe title="Teams" sandbox="allow-scripts" loading="lazy" srcdoc="{0}"></iframe></details>' -f (ConvertTo-TfiMultiHtmlText $child)))
    } else { $null=$body.Append('<p>Canal desabilitado ou sem consulta disponível.</p>') }
    $null=$body.Append('</section><section id="outlook"><h2>Microsoft Outlook · E-mail</h2>')
    $null=$body.Append(('<p>Estado do processamento: {0}</p>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $OutlookState))))
    if ($null -ne $Outlook) {
        $s=$Outlook.Summary
        if ($semantic) {
            $null=$body.Append('<div class="quality"><h3>Linhagem semântica</h3><p>Selecione um método e uma configuração. Os cartões globais contam observações, identidades e revisões; as distribuições classificatórias não misturam métodos/configurações.</p><label>Partição classificatória <select id="partition">')
            foreach ($partition in $Outlook.Partitions) {
                $null=$body.Append(('<option value="{0}">{1} · {2} · {3} revisões / {4} vigentes</option>' -f (ConvertTo-TfiMultiHtmlText $partition.Key),(ConvertTo-TfiMultiHtmlText $partition.Method),$partition.Configuration.Substring(0,12),$partition.History,$partition.Current))
            }
            $null=$body.Append('</select></label><p id="lineage"></p><label class="refresh"><input id="auto-refresh" type="checkbox"> Recarregar publicação local a cada 30 segundos</label><p>Atualização opt-in. Pausada com painel Teams aberto, campo em edição ou aba oculta. Filtros Outlook e navegação persistem no fragmento local; filtros internos Teams são independentes.</p></div>')
        }
        $null=$body.Append(('<p>Instância {0} · método {1} · cobertura independente desconhecida. Posição {2}; geração {3}.</p><div class="cards"><article>Observações<strong>{4}</strong></article><article>Entregas distintas<strong>{5}</strong></article><article>Identidades<strong>{6}</strong></article><article>Revisões<strong>{7}</strong></article><article>Estoque vigente<strong>{8}</strong></article></div>' -f (ConvertTo-TfiMultiHtmlText $Outlook.Instance),$Outlook.Method,$Outlook.Position,$Outlook.Generation,$s.Observations,$s.Deliveries,$s.Identities,$s.Revisions,$s.CurrentMessages))
        $null=$body.Append('<p>Histórico: revisões distintas, inclusive exclusões. Estoque: última revisão conhecida não excluída. Período pela data de observação da revisão, em São Paulo. Intenções simuladas não são alertas emitidos.</p><div class="filters"><label>Base <select id="basis"><option value="Current">Estoque</option><option value="History">Histórico</option></select></label><label>Direção <select id="direction"><option value="">Todas</option><option value="Received">Recebidos</option><option value="Sent">Enviados</option><option value="Unknown">Desconhecida</option></select></label><label>Pasta <select id="folder"><option value="">Todas</option><option value="Inbox">Caixa de entrada</option><option value="Sent">Enviados</option><option value="Archive">Arquivo</option><option value="Unknown">Desconhecida</option></select></label><label>Categoria <select id="category"><option value="">Todas</option><option value="OperationalDemand">Demanda operacional</option><option value="Informational">Informativo</option><option value="Inconclusive">Inconclusivo</option><option value="Greeting">Saudação</option><option value="Deleted">Excluído</option></select></label><label>Prioridade <select id="priority"><option value="">Todas</option><option>P1</option><option>P2</option><option>P3</option><option>P4</option><option>PX</option></select></label><label>Envolvimento <select id="involvement"><option value="">Todos</option><option value="To">Para</option><option value="Cc">Cc</option><option value="Sender">Remetente</option><option value="Unknown">Desconhecido</option></select></label><label>Origem <select id="party"><option value="">Todas</option><option value="Internal">Interno</option><option value="External">Externo</option><option value="Unknown">Desconhecida</option></select></label><label>Atenção <select id="attention"><option value="">Todas</option><option value="Alert">Alertar (simulado)</option><option value="Defer">Adiar</option><option value="Suppress">Suprimir</option><option value="Inconclusive">Inconclusiva</option></select></label><label>Notificação de agenda <select id="notice"><option value="">Todas</option><option value="None">Nenhuma</option><option value="Invite">Convite</option><option value="Update">Atualização</option><option value="Cancel">Cancelamento</option><option value="Reminder">Lembrete</option><option value="Forward">Encaminhamento</option><option value="Response">Resposta</option><option value="Share">Compartilhamento</option></select></label><label>De (dd/mm/aaaa) <input id="from" type="text" inputmode="numeric" maxlength="10" placeholder="dd/mm/aaaa"></label><label>Até (dd/mm/aaaa) <input id="until" type="text" inputmode="numeric" maxlength="10" placeholder="dd/mm/aaaa"></label><button type="button" id="reset">Limpar filtros</button></div><p id="total" role="status"></p><div class="recap" id="recap" aria-label="Indicadores do recorte"></div><div class="charts"><article><h3>Relevância</h3><div id="distribution" class="bars" aria-label="Distribuição por categoria"></div></article><article><h3>Direcionamento</h3><div id="involvement-chart" class="bars"></div></article><article><h3>Origem</h3><div id="party-chart" class="bars"></div></article><article><h3>Prioridade</h3><div id="priority-chart" class="bars"></div></article><article><h3>Atenção calculada</h3><div id="attention-chart" class="bars"></div></article><article><h3>Notificações de agenda</h3><div id="notice-chart" class="bars"></div></article></div><div class="table"><table><thead><tr><th>Dia</th><th>Direção</th><th>Pasta</th><th>Envolvimento</th><th>Origem</th><th>Categoria</th><th>Prioridade</th><th>Atenção</th><th>Agenda (natureza)</th><th>Quantidade</th></tr></thead><tbody id="outrows">')
        if ($semantic) {
            $marker='<div class="table"><table><thead>'
            $semanticCharts='<div class="charts"><article><h3>Ocorrências por dia</h3><div class="bars" id="occurred-day-chart"></div></article><article><h3>Semana de ocorrência (segunda-feira)</h3><div class="bars" id="occurred-week-chart"></div></article><article><h3>Mês de ocorrência</h3><div class="bars" id="occurred-month-chart"></div></article><article><h3>Hora de ocorrência</h3><div class="bars" id="occurred-hour-chart"></div></article><article><h3>Evidência de responsabilidade</h3><div class="bars" id="responsibility-chart"></div></article><article><h3>Precisão de prazo</h3><div class="bars" id="deadline-chart"></div></article><article><h3>Vínculo de resposta</h3><div class="bars" id="response-chart"></div></article><article><h3>Razão classificatória</h3><div class="bars" id="reason-chart"></div></article></div>'
            $null=$body.Replace($marker,$semanticCharts+$marker)
            $null=$body.Replace('<th>Quantidade</th></tr></thead><tbody id="outrows">','<th>Quantidade</th><th>Ocorrência (SP)</th><th>Evidência</th><th>Prazo explícito (SP)</th><th>Vínculo de resposta</th></tr></thead><tbody id="outrows">')
        }
        foreach ($row in $Outlook.Rows) {
            $day=[datetime]::ParseExact($row.business_day,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture).ToString('dd/MM/yyyy')
            $cells=@($day,(Get-TfiMultichannelLabel $row.direction),(Get-TfiMultichannelLabel $row.folder),(Get-TfiMultichannelLabel $row.involvement),(Get-TfiMultichannelLabel $row.party_scope),(Get-TfiMultichannelLabel $row.category),$row.priority,(Get-TfiMultichannelLabel $row.attention),(Get-TfiMultichannelLabel $row.meeting_notice),$row.value)
            $encoded=@($cells | ForEach-Object { ConvertTo-TfiMultiHtmlText $_ })
            $attributes=''
            if ($semantic) {
                $occurrence=[datetime]::ParseExact($row.occurred_day,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture).ToString('dd/MM/yyyy')
                $deadlineLabel=if ($row.method -ceq 'outlook-rules-1.0') {'Não avaliado'} elseif ($null -eq $row.deadline_local) {'—'} else {$row.deadline_local}
                $deadlineDimension=if ($row.method -ceq 'outlook-rules-1.0') {'NotEvaluated'} else {$row.deadline_precision}
                $cells+=@(($occurrence+' · '+('{0:00}h' -f $row.occurred_hour)),(Get-TfiMultichannelLabel $row.responsibility),$deadlineLabel,(Get-TfiMultichannelLabel $row.response_link))
                $encoded=@($cells | ForEach-Object { ConvertTo-TfiMultiHtmlText $_ })
                $attributes=(' data-partition="{0}" data-occurred-day="{1}" data-occurred-week="{2}" data-occurred-month="{3}" data-occurred-hour="{4}" data-responsibility="{5}" data-deadline="{6}" data-response="{7}" data-reason="{8}" data-response-count="{9}" data-response-seconds="{10}"' -f (ConvertTo-TfiMultiHtmlText $row.partition),$row.occurred_day,$row.occurred_week,$row.occurred_month,$row.occurred_hour,(ConvertTo-TfiMultiHtmlText $row.responsibility),(ConvertTo-TfiMultiHtmlText $deadlineDimension),(ConvertTo-TfiMultiHtmlText $row.response_link),(ConvertTo-TfiMultiHtmlText $row.reason),$row.response_count,$row.response_seconds)
            }
            $null=$body.Append(('<tr data-basis="{0}" data-direction="{1}" data-folder="{2}" data-value="{3}" data-day="{5}" data-category="{6}" data-priority="{7}" data-involvement="{8}" data-party="{9}" data-attention="{10}" data-notice="{11}"{12}><td>{4}</td></tr>' -f (ConvertTo-TfiMultiHtmlText $row.basis),(ConvertTo-TfiMultiHtmlText $row.direction),(ConvertTo-TfiMultiHtmlText $row.folder),$row.value,($encoded -join '</td><td>'),$row.business_day,(ConvertTo-TfiMultiHtmlText $row.category),(ConvertTo-TfiMultiHtmlText $row.priority),(ConvertTo-TfiMultiHtmlText $row.involvement),(ConvertTo-TfiMultiHtmlText $row.party_scope),(ConvertTo-TfiMultiHtmlText $row.attention),(ConvertTo-TfiMultiHtmlText $row.meeting_notice),$attributes))
        }
        $null=$body.Append('</tbody></table></div><h3>Integridade das observações</h3><table><thead><tr><th>Disposição</th><th>Quantidade</th></tr></thead><tbody>')
        foreach ($row in $Outlook.Dispositions) { $null=$body.Append(('<tr><td>{0}</td><td>{1}</td></tr>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $row.disposition)),$row.value)) }
        $null=$body.Append('</tbody></table>')
    } else { $null=$body.Append('<p>Canal desabilitado ou sem consulta disponível; nenhum zero presumido.</p>') }
    $null=$body.Append('</section>')
    $calNav=''
    if ($null -ne $Calendar) {
        $null=$body.Append((ConvertTo-TfiCalendarSection $Calendar (-not $semantic)))
        $calNav='<a href="#calendar" data-channel="calendar">Agenda · Ocupação</a>'
    }
    $aiLabel='IA e som desligados.'
    if ($null -ne $Ai) {
        $null=$body.Append((ConvertTo-TfiAiSection $Ai))
        $calNav+='<a href="#ai" data-channel="ai">Inteligência artificial</a>'
        if ($Ai.State -ceq 'Simulated') { $aiLabel='IA simulada. Som desligado.' }
        elseif ($Ai.State -ceq 'Unavailable') { $aiLabel='IA indisponível. Som desligado.' }
    }
    $js=@'
(function(){
 'use strict';
 const by=id=>document.getElementById(id),panel=by('teams-panel');
 const partition=by('partition'),autoRefresh=by('auto-refresh');
 const keys=['basis','direction','folder','category','priority','involvement','party','attention','notice','from','until'];
 if(partition)keys.push('partition');
 const filters=keys.map(by).filter(Boolean);
 const calKeys=['cal-period','cal-category','cal-response','cal-organizer','cal-source','cal-eligibility'].filter(k=>by(k));
 const channels=['teams','outlook','calendar','ai'].filter(by);
 const labels={OperationalDemand:'Demanda operacional',Informational:'Informativo',Inconclusive:'Inconclusivo',Greeting:'Saudação',Deleted:'Excluído',To:'Para',Cc:'Cc',Sender:'Remetente',Unknown:'Desconhecido',Internal:'Interno',External:'Externo',Alert:'Alertar (simulado)',Defer:'Adiar',Suppress:'Suprimir',None:'Nenhuma',Invite:'Convite',Update:'Atualização',Cancel:'Cancelamento',Reminder:'Lembrete',Forward:'Encaminhamento',Response:'Resposta',Share:'Compartilhamento'};
 const dimensions={category:'distribution',involvement:'involvement-chart',party:'party-chart',priority:'priority-chart',attention:'attention-chart',notice:'notice-chart'};
 if(partition)Object.assign(dimensions,{occurredDay:'occurred-day-chart',occurredWeek:'occurred-week-chart',occurredMonth:'occurred-month-chart',occurredHour:'occurred-hour-chart',responsibility:'responsibility-chart',deadline:'deadline-chart',response:'response-chart',reason:'reason-chart'});
 const semanticLabels={NotEvaluated:'Não avaliado',NotEstablished:'Não estabelecida',ExplicitRequestEvidence:'Pedido explícito',Date:'Data',Minute:'Data e minuto',Verified:'Vínculo verificado',Unverified:'Vínculo não verificado',Legacy:'Método legado',TextUnknown:'Texto desconhecido',RecipientUnknown:'Destinatário desconhecido',SeparationUncertain:'Separação incerta',Automation:'Automação',MeetingNotice:'Notificação de agenda',Sent:'Enviado',CopyOnly:'Em cópia',NegationOrAmbiguity:'Negação ou ambiguidade',MultipleRecipients:'Vários destinatários',DeadlineUncertain:'Prazo incerto',ExplicitRequest:'Pedido explícito',NoRequest:'Sem padrão reconhecido'};
 Object.assign(labels,semanticLabels);
 function dimensionLabel(id,k){
  if(id==='occurred-day-chart'||id==='occurred-week-chart')return k.split('-').reverse().join('/');
  if(id==='occurred-month-chart')return k.split('-').reverse().join('/');
  if(id==='occurred-hour-chart')return k.padStart(2,'0')+'h';
  if(id==='deadline-chart'&&k==='None')return 'Sem prazo explícito';
  return labels[k]||k;
 }
 const isDate=k=>k==='from'||k==='until';
 let selectedChannel=by('calendar')?'calendar':by('basis')?'outlook':'teams',restoring=true;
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
 function save(){
  if(restoring)return;
  const p=new URLSearchParams();p.set('channel',selectedChannel);p.set('teamsOpen',panel&&panel.open?'1':'0');
  for(const k of keys.concat(calKeys)){const el=by(k);if(el&&validValue(k,el.value))p.set(k,el.value);}
  if(autoRefresh)p.set('refresh',autoRefresh.checked?'1':'0');
  const hash='#tfi-v1?'+p.toString();
  try{history.replaceState(null,'',hash);}catch(e){try{if(location.hash!==hash)location.hash=hash;}catch(_){}}
 }
 function restore(){
  const raw=location.hash;
  if(channels.some(c=>raw==='#'+c)){selectedChannel=raw.slice(1);return;}
  if(!raw.startsWith('#tfi-v1?')||raw.length>1200)return;
  const p=new URLSearchParams(raw.slice(8));
  if(channels.includes(p.get('channel')))selectedChannel=p.get('channel');
  if(panel)panel.open=p.get('teamsOpen')==='1';
  if(autoRefresh)autoRefresh.checked=p.get('refresh')==='1';
  for(const k of keys.concat(calKeys)){const v=p.get(k);if(v!==null&&validValue(k,v))by(k).value=v;}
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
 function render(){
  if(!by('basis'))return;
  const a=day(by('from').value),b=day(by('until').value),valid=a!==null&&b!==null&&(!a||!b||a<=b);
  let n=0,received=0,sent=0,demand=0,uncertain=0,alerts=0,deadlines=0,responseCount=0,responseSeconds=0;
  const partitionValid=!partition||validValue('partition',partition.value);
  const evidenceEvaluated=!!partition&&partition.value.startsWith('outlook-rules-2.0:');
  const groups=Object.fromEntries(Object.keys(dimensions).map(k=>[k,new Map()]));
  for(const row of document.querySelectorAll('#outrows tr')){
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
  const total=by('total');total.textContent=!valid?'Período inválido. Use dd/mm/aaaa.':!partitionValid?'Nenhuma partição disponível.':n+(by('basis').value==='Current'?(n===1?' mensagem vigente':' mensagens vigentes'):(n===1?' revisão distinta':' revisões distintas'))+' no recorte observado; cobertura independente desconhecida.';
  const recap=by('recap');recap.replaceChildren();
  if(partition)by('lineage').textContent=partitionValid?'Indicadores do método/configuração selecionados. Data do filtro: observação da revisão. Gráficos temporais: ocorrência em São Paulo. Vínculo não prova conclusão.':'Nenhuma partição disponível.';
  if(valid&&partitionValid){
   const cards=[['Recebidos',received],['Enviados',sent],['Demandas',demand],['Inconclusivos',uncertain],['Intenções de alerta',alerts]];
   if(partition)cards.push(['Prazos explícitos',evidenceEvaluated?deadlines:'Não avaliado'],['Respostas vinculadas',evidenceEvaluated?responseCount:'Não avaliado'],['Intervalo médio entre ocorrências',evidenceEvaluated&&responseCount?(responseSeconds/responseCount).toLocaleString('pt-BR',{maximumFractionDigits:1})+' s':'Não aferido']);
   for(const [label,v] of cards){
    const card=document.createElement('article'),value=document.createElement('strong');
    card.textContent=label;value.textContent=String(v);card.append(value);recap.append(card);
   }
  }
  for(const [k,id] of Object.entries(dimensions))barChart(id,groups[k],n);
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
  const num=n=>n.toLocaleString('pt-BR',{maximumFractionDigits:2}),cards=by('cal-cards');cards.replaceChildren();
  known=known&&selected>0;
  for(const [label,value] of [['Bruto (min)',num(totals.gross)],['Único ocupado (min)',num(totals.occupied)],['Conflito (min)',num(totals.conflict)],['Reuniões brutas (min)',num(totals.meetingGross)],['Reuniões únicas (min)',num(totals.meetingOccupied)],['Conflito de reuniões (min)',num(totals.meetingConflict)],['Foco protegido (min)',num(totals.focus)],['Recorrência (min)',num(totals.recurring)],['Jornada (min)',num(totals.work)],['Ocupação da jornada',known&&totals.work>0?num(100*totals.within/totals.work)+'%':'Não aferido'],['Fora da jornada (min)',num(totals.outside)],['Livre teórico (min)',known?num(totals.free):'Não aferido'],['Blocos livres',known?num(totals.blocks):'Não aferido'],['Maior bloco livre (min)',known?num(longest):'Não aferido']]){
   const card=document.createElement('article'),v=document.createElement('strong');card.textContent=label;v.textContent=value;card.append(v);cards.append(card);
  }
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
 function focusChannel(channel,scroll){
  selectedChannel=channel;
  const node=by(channel);
  if(scroll&&node)node.scrollIntoView({block:'start'});
  for(const link of document.querySelectorAll('nav a[data-channel]')){
   if(link.dataset.channel===channel)link.setAttribute('aria-current','location');else link.removeAttribute('aria-current');
  }
 }
 restore();render();renderCalendar();focusChannel(selectedChannel,location.hash.startsWith('#tfi-v1?'));restoring=false;
 for(const el of filters)el.addEventListener('change',()=>{render();save();});
 for(const k of calKeys)by(k).addEventListener('change',()=>{renderCalendar();save();});
 if(by('reset'))by('reset').addEventListener('click',()=>{for(const el of filters){if(el.id==='partition')el.selectedIndex=0;else el.value=el.id==='basis'?'Current':'';}render();save();});
 if(panel)panel.addEventListener('toggle',save);
 if(autoRefresh){
  autoRefresh.addEventListener('change',save);
  setInterval(()=>{
   const active=document.activeElement;
   if(!autoRefresh.checked||document.hidden||(panel&&panel.open)||(active&&['INPUT','SELECT','TEXTAREA','IFRAME'].includes(active.tagName)))return;
   save();location.reload();
  },30000);
 }
 for(const link of document.querySelectorAll('nav a[data-channel]'))link.addEventListener('click',e=>{e.preventDefault();focusChannel(link.dataset.channel,true);save();});
}());
'@
    $css='body{margin:0;background:#edf2f7;color:#18324b;font:15px Segoe UI,Arial,sans-serif}main{max-width:1500px;margin:auto;padding:24px}header{background:#18324b;color:white;padding:24px;border-radius:14px}section{background:white;border:1px solid #d4e0eb;border-radius:12px;padding:20px;margin:20px 0}h1{font-size:30px;margin:8px 0}h2{font-size:22px}p{line-height:1.5}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:12px}article{border:1px solid #d4e0eb;border-radius:8px;padding:16px}strong{display:block;font-size:30px;color:#246a73}summary{cursor:pointer;font-weight:600}iframe{border:0;width:100%;height:900px}.filters{display:flex;gap:12px;flex-wrap:wrap;margin:18px 0}select,input,button{padding:8px;font:inherit;border:1px solid #aebdcc;border-radius:6px;background:white;color:#18324b}label{display:flex;flex-direction:column;gap:4px}button{cursor:pointer} .recap,.charts{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px;margin:16px 0}.charts article{min-width:0}.charts h3{margin-top:0}.bars{display:grid;gap:8px}.bars div{display:grid;grid-template-columns:1fr;gap:4px}nav a[aria-current]{border-bottom:3px solid #246a73}.quality{background:#f4f8fc;border:1px solid #d4e0eb;border-radius:10px;padding:16px;margin:12px 0}.quality label.refresh{flex-direction:row;align-items:center;margin-top:12px}.quality select{max-width:100%}meter{width:100%;height:18px}nav{display:flex;gap:18px;margin:16px 0}nav a{color:#18324b;font-weight:600}.table{overflow:auto}table{border-collapse:collapse;width:100%;font-size:13px}td,th{padding:8px;border-bottom:1px solid #d4e0eb;text-align:left}th{background:#edf2f7}[hidden]{display:none!important}.cal-heat td{text-align:center;min-width:30px;font-variant-numeric:tabular-nums}.heat-0{background:#f1f5f9}.heat-1{background:#d5ece9}.heat-2{background:#9bcfc8}.heat-3{background:#4d9a92;color:#102b37}.heat-4{background:#246a73;color:white}'
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        $jsHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($js)))
        $cssHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($css)))
    } finally { $sha.Dispose() }
    $allowed=@($hashes | Sort-Object) -join ' '
    $csp="default-src 'none'; script-src 'sha256-$jsHash' $allowed; style-src 'sha256-$cssHash' $allowed; frame-src 'self' about:; connect-src 'none'; base-uri 'none'; form-action 'none'; object-src 'none'"
    $html=('<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="{0}"><title>TFI | Multicanal</title><style>{1}</style></head><body><main><header><small>TFI · LABORATÓRIO SINTÉTICO · {4}</small><h1>Inteligência de comunicação{6}</h1><p>Visões segregadas por canal. Sem soma de e-mails e chats. {7} F5 consulta a publicação mais recente e restaura os filtros Outlook e o painel Teams pelo fragmento local. Os filtros internos do iframe Teams são independentes.</p></header><nav aria-label="Canais"><a href="#teams" data-channel="teams">Teams · Mensagens</a><a href="#outlook" data-channel="outlook">Outlook · E-mail</a>{5}</nav>{2}</main><script>{3}</script></body></html>' -f (ConvertTo-TfiMultiHtmlText $csp),$css,$body.ToString(),$js,(ConvertTo-TfiMultiHtmlText $(if ($Mode -ceq 'Concurrent') {'AQUISIÇÃO CONCORRENTE'} else {'SEQUENCIAL'})),$calNav,$(if ($null -ne $Calendar) {' e agenda'} else {''}),(ConvertTo-TfiMultiHtmlText $aiLabel))
    & (Get-Module TFI.Persistence) {
        param($lab,$expected,$document)
        $directory=Get-TfiDbRoot $lab $false
        if ($directory -ine $expected) { throw 'TFI_MC_REPORT_ROOT' }
        $directory=Join-Path $directory 'reports'
        if (-not (Test-Path -LiteralPath $directory)) { New-TfiPrivateDirectory $directory }
        Assert-TfiPrivateAcl $directory $true
        $target=Join-Path $directory 'multichannel.html'
        Assert-TfiDbFiles $target
        $temporary=Join-Path $directory ('report-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
        try {
            try {
                $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($document)
                $stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)
            } finally { $stream.Dispose() }
            if ([IO.File]::Exists($target)) { [IO.File]::Replace($temporary,$target,[System.Management.Automation.Language.NullString]::Value) }
            else { [IO.File]::Move($temporary,$target) }
        } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
        $target
    } $Name $Store.Directory $html
}
