function classificationCards() {
    const root = prefix();
    const total = filtered(root+'CLASSIFIED_COUNT');
    return container('div','grid kpis',
        metricCard('Classificações',root+'CLASSIFIED_COUNT','blue','Revisões elegíveis no recorte'),
        metricCard('Demandas operacionais',root+'DEMAND_COUNT','blue','Classificadas pelo método',total),
        metricCard('Prioridade P1',root+'PRIORITY_P1_COUNT','red','Decisão de classificação',total),
        metricCard('Saudações exclusivas',root+'GREETING_COUNT','green','Comprovadas por regras',total),
        metricCard('Inconclusivas',root+'INCONCLUSIVE_COUNT','gray','Classificações com evidência limitada',total));
}
function getGroups() {
    const code = prefix()+'CLASSIFIED_COUNT';
    const total = filtered(code);
    if (total.status === 'Incompatible') return {items:[], status:'Incompatible'};
    const group = byId('group').value;
    const category = byId('cat').value;
    const priority = byId('pri').value;
    const classified = rangeRows(detail).filter(row => row.Metric === code && row.Group &&
        (!group || row.Group === group) && (!category || row.Category === category) && (!priority || row.Priority === priority));
    const measured = groupStatistics();
    const observed = measured.filter(item => item.volume.status === 'Observed');
    const items = observed.filter(item => item.volume.value > 0);
    if (measured.some(item => item.volume.status === 'Incompatible')) return {items:[], status:'Incompatible'};
    const partial = model.State === 'Partial' || model.Quality.SourceCoverage === 'Partial' ||
        classified.some(row => row.Completeness === 'Partial') ||
        (observed.length > 0 && observed.length < measured.length);
    if (partial) return {items, status:'Partial'};
    if (measured.some(item => item.volume.status === 'Unknown') || (!measured.length && !group && total.status === 'Observed')) {
        return {items, status:'Unknown'};
    }
    if (!observed.length) return {items, status:'Unavailable'};
    return {items, status:'Observed'};
}
function groupActivityCard(activity) {
    const labels = {Incompatible:'Recorte indisponível', Unknown:'Desconhecido',
        Unavailable:'Sem linhas no recorte', Partial:'Cobertura parcial'};
    let value = labels[activity.status];
    if (activity.status === 'Observed') value = numeric(activity.items.length);
    if (activity.status === 'Partial' && activity.items.length) value = '≥ '+numeric(activity.items.length);
    const card = infoCard('Ativos no recorte',value,activity.status === 'Partial' ?
        'Cobertura parcial dos grupos com classificações' : 'Grupos com classificações observadas','green');
    card.dataset.groupActivity = activity.status;
    return card;
}
function groupTable(groups, limit) {
    return table(['Grupo conhecido','Classificações','Recebidas','Enviadas','Demandas','Prioridade P1','Menções formais','Sinais relevantes','Alertar (sim.)','Preferência vigente'],groups.slice(0,limit ?? groups.length).map(item => {
        const button = action(groupLabel(item.id),() => openGroup(item.id));
        button.title = item.id;
        return [{node:button,sort:item.id},tableValue(item.volume),tableValue(item.received),tableValue(item.sent),tableValue(item.demand),tableValue(item.priority),tableValue(item.mention),tableValue(item.relevance),tableValue(item.alert),item.preference];
    }));
}
function openGroup(id) {
    state.groupDetail = id;
    if (state.page !== 'groups') navigate('groups',false);
    else render();
    byId('groupdetail')?.focus();
}
function executive() {
    const total = filtered(prefix()+'CLASSIFIED_COUNT');
    const demand = filtered(prefix()+'DEMAND_COUNT');
    const inconclusive = filtered(prefix()+'INCONCLUSIVE_COUNT');
    const alert = filtered(prefix()+'ATTENTION_ALERT_SIM_COUNT');
    return container('div',null,classificationCards(),
        container('div','grid wide',
            panel('Evolução da comunicação','Histórico de revisões classificadas por dia',seriesChart()),
            panel('Composição das classificações','Categorias primárias exclusivas',ringChart())),
        section('Atenção e acompanhamento','Indicadores derivados'),
        container('div','grid wide',
            panel('Grupos e canais em atividade','Grupos com identidade conhecida e atividade no recorte',groupTable(getGroups().items,5),
                container('div','note',action('Explorar grupos e canais',() => navigate('groups',true)))),
            panel('Leituras sustentadas','ENG-10 · evidência determinística',
                insight('Demandas classificadas',demand.status === 'Observed' && total.status === 'Observed' ?
                    numeric(demand.value)+' de '+numeric(total.value)+' classificações indicam demanda.' : 'Indisponíveis no recorte.','▥'),
                insight('Incerteza preservada',inconclusive.status === 'Observed' && total.status === 'Observed' ?
                    numeric(inconclusive.value)+' de '+numeric(total.value)+' classificações permanecem inconclusivas.' : 'Cobertura insuficiente no recorte.','◉'),
                insight('Decisões de atenção',alert.status === 'Observed' ? numeric(alert.value)+' decisões simuladas de alertar.' : 'Indisponíveis no recorte.','◆'))));
}
function analysis() {
    const entries = (byId('cat').value || byId('pri').value || byId('group').value ? rangeRows(detail) : rangeRows(rows))
        .filter(row => row.Scope !== 'Current' &&
            (!byId('cat').value || row.Category === byId('cat').value) &&
            (!byId('pri').value || row.Priority === byId('pri').value) &&
            (!byId('group').value || row.Group === byId('group').value) &&
            filtered(row.Metric,row.Day).status !== 'Incompatible');
    return container('div',null,classificationCards(),
        container('div','grid half',
            panel('Prioridade da classificação','P0 fora do método de decisão; PX é desconhecida',
                bars(priorities.map(p => [p,filtered(prefix()+'PRIORITY_'+p+'_COUNT'),p]),'pri')),
            panel('Direção da comunicação','Marginais do catálogo sem cruzamento com a classificação',
                bars(directions.map(([code,label]) => [label,filtered(code),code]),'direction')),
            panel('Tipo de conversação no Teams','Contagens marginais do catálogo',
                bars(types.map(([code,label]) => [label,filtered(code),code]),'type')),
            panel('Categorias e limites do método','Composição das classificações disponíveis',ringChart())),
        section('Composição por tipo de conversa'),
        panel('Cruzamento agregado','Categoria por subtipo',unavailable('O catálogo atual fornece marginais de subtipo. O cruzamento permanece indisponível.')),
        section('Indicadores consolidados','Método, população e período de cada valor'),
        panel('Indicadores do catálogo','Linhas detalhadas ou resumidas conforme os filtros',table(
            ['Indicador','Período civil','Valor','Numerador / denominador','População','Qualidade','Base / versão'],
            entries.map(row => [catalog.get(row.Metric)?.Label ?? row.Metric,{node:element('span',null,date(row.Day)),sort:row.Day},
                tableValue({status:row.Status,value:row.Value},row.Unit==="Ratio"),numeric(row.Numerator)+' / '+numeric(row.Denominator),row.Population,
                row.Status==='Observed' ? 'Observado' : statuses[row.Status],
                row.Scope+' · '+row.MetricVersion+' · '+(row.Method ?? catalog.get(row.Metric)?.Method ?? '—')]))));
}
function groupCharts(groups) {
    const known = groups.filter(item => item.demand.status === 'Observed');
    if (!known.length) return [unavailable('Sem volume e demanda compatíveis por grupo.'),unavailable('Sem demanda observada por grupo.')];
    const maximumX = Math.max(1,...known.map(item => item.volume.value));
    const maximumY = Math.max(1,...known.map(item => item.demand.value));
    const drawing = svg('svg',{class:'chart',viewBox:'0 0 620 235',role:'group','aria-label':'Volume e demanda por grupo'});
    drawing.append(svg('path',{d:'M46 18V187H610',fill:'none',stroke:'#596775'}),
        svgText('Classificações', {x:330,y:220}),svgText('Demandas', {x:48,y:15}),
        svgText('0',{x:39,y:203}),svgText(numeric(maximumX),{x:602,y:203}),svgText(numeric(maximumY),{x:30,y:35}));
    for (const item of known) {
        drawing.append(chartPoint({cx:46+560*item.volume.value/maximumX,cy:187-152*item.demand.value/maximumY,r:6,fill:palette[0]},
            groupLabel(item.id)+' · '+numeric(item.volume.value)+' classificações · '+numeric(item.demand.value)+' demandas',()=>openGroup(item.id)));
    }
    const ordered = [...known].sort((a,b)=>b.demand.value-a.demand.value);
    const sum = ordered.reduce((total,item)=>total+item.demand.value,0);
    let running = 0;
    const pareto = sum ? table(['Grupo','Demandas','Parcela acumulada'],ordered.map(item=>{
        running += item.demand.value;
        return [{node:action(groupLabel(item.id),()=>openGroup(item.id)),sort:item.id},item.demand.value,
            {node:element('span',null,percent.format(running/sum)),sort:running/sum}];
    })) : unavailable('A demanda observada nestes grupos é zero. Parcela acumulada não aplicável.');
    if (!sum) return [drawing,pareto];
    const cumulative=svg('svg',{class:'chart',viewBox:'0 0 620 180',role:'group','aria-label':'Pareto de demandas por grupo'});
    const width=550/ordered.length;
    let count=0;
    const points=[];
    ordered.forEach((item,index)=>{
        const x=44+index*width;
        const height=130*item.demand.value/maximumY;
        const bar=svg('rect',{x,y:148-height,width:Math.max(2,width-3),height,fill:palette[0]});
        const title=svg('title',{});
        title.textContent=groupLabel(item.id)+': '+numeric(item.demand.value)+' demandas';
        bar.append(title);
        cumulative.append(bar);
        count+=item.demand.value;
        points.push((x+(width/2))+','+(148-130*count/sum));
    });
    cumulative.append(svg('polyline',{points:points.join(' '),fill:'none',stroke:palette[1],'stroke-width':2.5}),
        svgText('100%',{x:598,y:19}),svgText('0%',{x:601,y:148}),svgText('Grupos ordenados por demanda',{x:225,y:172}));
    return [drawing,container('div',null,cumulative,legend([['Demandas',palette[0]],['Parcela acumulada',palette[1]]]),pareto)];
}
function relevanceMatrix(items) {
    const known=items.filter(x=>x.volume.status==='Observed'&&x.relevance.status==='Observed');
    if (!known.length) return unavailable('Sem evidência compatível de volume e sinal lexical por grupo.');
    const mx=Math.max(1,...known.map(x=>x.volume.value)),my=Math.max(1,...known.map(x=>x.relevance.value));
    const drawing=svg('svg',{class:'chart',viewBox:'0 0 620 235',role:'group','aria-label':'Volume e sinal lexical de assunto relevante'});
    drawing.append(svg('path',{d:'M46 18V187H610',fill:'none',stroke:'#596775'}),svgText('Classificações',{x:330,y:220}),
        svgText('Sinais relevantes',{x:65,y:15}),svgText('0',{x:39,y:203}),svgText(numeric(mx),{x:602,y:203}),svgText(numeric(my),{x:30,y:35}));
    for (const item of known) drawing.append(chartPoint({cx:46+560*item.volume.value/mx,cy:187-152*item.relevance.value/my,r:6,fill:palette[1]},
        groupLabel(item.id)+' · '+numeric(item.volume.value)+' classificações · '+numeric(item.relevance.value)+' sinais',()=>openGroup(item.id)));
    return container('div',null,drawing,note('Sinal lexical não comprova relevância contextual ou responsabilidade. A tabela de grupos é a alternativa numérica.'));
}
function partitionView() {
    const partitions=partitionStatistics();
    const basisButtons=['history','stock'].map((basis,i)=>{
        const button=action(['Histórico de revisões','Estoque vigente'][i],()=>{state.basis=basis;render();document.querySelector('[data-partition-basis="'+basis+'"]')?.focus();},state.basis===basis?'active':null);
        button.dataset.partitionBasis=basis;button.setAttribute('aria-pressed',String(state.basis===basis));return button;
    });
    return container('div',null,container('div','toggle',...basisButtons),
        panel('Todos os métodos — partições de evidência','Configurações diferentes não são somadas automaticamente.',
            note('Selecione uma configuração para investigar categorias, tendências, grupos e atenção. Cobertura independente: '+(bodyStatus[model.Quality?.Coverage]??'Desconhecida')+'.'),
            table(['Configuração / método','Classificações','Demandas','Alertar (sim.)','Demanda / classificações','Grupos observados'],partitions.map(p=>[
                {node:action(configurationLabel(p.id),()=>selectFilter('cfg',p.id)),sort:p.id},
                tableValue(p.total),tableValue(p.demand),tableValue(p.alert),
                p.total.status==='Observed'&&p.demand.status==='Observed'&&p.total.value>0&&p.demand.value<=p.total.value
                    ?percent.format(p.demand.value/p.total.value)+' ('+numeric(p.demand.value)+' / '+numeric(p.total.value)+')':'Indisponível',
                p.total.status==='Observed'&&p.groups.some(g=>g.volume.status==='Observed'&&g.volume.value>0)?'≥ '+numeric(p.groups.filter(g=>g.volume.status==='Observed'&&g.volume.value>0).length):'Desconhecido'
            ])),
            note('Denominadores observados por configuração. Não há prova de cobertura/comparabilidade global; não somar percentuais, categorias ou grupos de partições distintas.')),
        ...partitions.map(p=>panel(configurationLabel(p.id),'Atividade de grupos na partição — selecione a configuração para navegar.',
            p.groups.length?table(['Grupo','Classificações','Recebidas','Enviadas','Demandas','Menções','Sinais relevantes','Alertar (sim.)','Preferência vigente'],p.groups.map(g=>[
                {node:action(groupLabel(g.id),()=>{byId('cfg').value=p.id;byId('group').value=g.id;state.groupDetail=null;render();byId('group').focus();}),sort:g.id},tableValue(g.volume),tableValue(g.received),tableValue(g.sent),tableValue(g.demand),tableValue(g.mention),tableValue(g.relevance),tableValue(g.alert),g.preference
            ])):unavailable('Nenhum grupo com identidade materializada neste recorte.'))));
}
function groupCadence(item,records) {
    const unknown={days:null,peak:null,demandDays:null};
    if(item.volume.status!=='Observed'||!Number.isSafeInteger(item.volume.value)||item.volume.value<=0)return unknown;
    const summarize=(code,metric)=>{
        if(metric.status!=='Observed'||!Number.isSafeInteger(metric.value)||metric.value<0)return null;
        const selected=records.filter(r=>r.Group===item.id&&r.Metric===code);
        const all=measure(selected);
        if(all.status!=='Observed'||all.value!==metric.value)return null;
        const daily=new Map();
        for(const row of selected){
            if(!daily.has(row.Day))daily.set(row.Day,[]);
            daily.get(row.Day).push(row);
        }
        let active=0,peak=0,total=0;
        for(const rr of daily.values()){
            const d=measure(rr);
            if(d.status!=='Observed'||!Number.isSafeInteger(d.value)||d.value<0)return null;
            if(d.value>0)active++;
            peak=Math.max(peak,d.value);total+=d.value;
        }
        return total===metric.value?{active,peak}:null;
    };
    const v=summarize(prefix()+'CLASSIFIED_COUNT',item.volume);
    if(!v)return unknown;
    const d=summarize(prefix()+'DEMAND_COUNT',item.demand);
    return {days:v.active,peak:v.peak,demandDays:d&&d.active<=v.active&&item.demand.value<=item.volume.value?d.active:null};
}
function groupCadencePanel(items) {
    const category=byId('cat').value,priority=byId('pri').value;
    const records=rangeRows(detail).filter(r=>(!category||r.Category===category)&&(!priority||r.Priority===priority));
    return panel('Cadência observada de acompanhamento','Dias civis com atividade, não frequência recomendada.',
        note('Somente classificações materializadas no recorte. Dias sem registros não provam ausência de comunicação. Volume ou frequência não demonstram relevância nem responsabilidade; preferências humanas permanecem independentes.'),
        table(['Grupo','Dias com classificações','Pico diário de classificações','Dias com demandas','Preferência vigente'],items.map(item=>{
            const c=groupCadence(item,records);
            return [groupLabel(item.id),c.days===null?'Não aferido':c.days,c.peak===null?'Não aferido':c.peak,c.demandDays===null?'Não aferido':c.demandDays,item.preference];
        }),'Cadência de grupos observados'));
}
function groups() {
    const activity = getGroups();
    const items = activity.items;
    const [scatter,pareto] = groupCharts(items);
    const selection = items.find(item=>item.id===state.groupDetail);
    const box = element('div','detail info-group');
    box.id = 'groupdetail';
    box.tabIndex = -1;
    if (selection) {
        box.append(element('h3',null,groupLabel(selection.id)),element('p',null,selection.id),
            element('p',null,'Classificações: '+shown(selection.volume)+' · Demandas: '+shown(selection.demand)+' · P1: '+shown(selection.priority)),
            element('p',null,'Menções: '+shown(selection.mention)+' · Sinais relevantes: '+shown(selection.relevance)+' · Alertar (sim.): '+shown(selection.alert)+' · Preferência: '+selection.preference),
            action('Aplicar grupo às visões',()=>selectFilter('group',selection.id)),
            action('Fechar detalhe',()=>{state.groupDetail=null;render();byId('groupdetail')?.focus();}));
    } else box.textContent='Selecione um grupo para ver os indicadores agregados.';
    return container('div',null,
        container('div','grid kpis',infoCard('Grupos cadastrados','Indisponível','Universo completo desconhecido'),
            groupActivityCard(activity),
            infoCard('Preferência declarada',model.Followup?numeric((model.Followup.Groups??[]).filter(g=>g.Preference==='Follow').length):'Indisponível','Grupos declarados para acompanhar na configuração vigente'),infoCard('Sinal de relevância',items.some(x=>x.relevance.status==='Observed')?'Observado por grupo':'Indisponível','Sinal lexical; não é relevância contextual'),
            infoCard('Recomendação por IA','Não avaliada','IA desabilitada')),
        container('div','grid half',panel('Matriz de volume × demanda','Indicadores conhecidos no mesmo recorte',scatter),
            panel('Pareto de demandas','Participação acumulada na demanda observada dos grupos',pareto)),
        panel('Matriz de volume × relevância lexical','Sinais observados; sem inferência de produtividade',relevanceMatrix(items)),
        document.body?.classList.contains('multichannel')?groupCadencePanel(items):null,
        section('Inventário de acompanhamento'),panel('Grupos e canais do Teams','A porta atual identifica grupos internos.',groupTable(items),box),
        panel('Preferências pessoais vigentes',model.Followup?'Versão '+model.Followup.Version+' · '+stamp(model.Followup.AsOfUtc)+' · declaradas pelo usuário, não retroativas':'Sem configuração pessoal disponível',
            model.Followup?table(['Grupo','Preferência','Início (SP)','Fim (SP)'],(model.Followup.Groups??[]).map(g=>[groupLabel(g.Group),groupPreference(g.Group),stamp(g.FromUtc),g.UntilUtc?stamp(g.UntilUtc):'Sem término'])):unavailable('Preferências não disponíveis.')));
}
function attentionView() {
    const metric = name=>prefix()+'ATTENTION_'+name+'_SIM_COUNT';
    const total = filtered(prefix()+'CLASSIFIED_COUNT');
    const breakdown = priorities.filter(priority=>!byId('pri').value || priority===byId('pri').value).map(priority => {
        const saved = byId('pri').value;
        byId('pri').value = priority;
        const values = attention.map(([decision])=>filtered(metric(decision)));
        byId('pri').value = saved;
        return [priority,...values.map(tableValue)];
    });
    return container('div',null,
        container('div','grid kpis',...attention.map(([key,label],i)=>metricCard(label+' (simulado)',metric(key),['red','amber','green','gray'][i],'Decisão do ENG-07',total)),
            infoCard('Intenções simuladas',numeric(model.Summary.SimulatedIntents),'Total da instância na fronteira analítica','purple')),
        container('div','grid half',
            panel('Decisões simuladas por prioridade','Combinações observadas',table(['Prioridade',...attention.map(x=>x[1])],breakdown)),
            panel('Política de atenção','Estados distintos na porta operacional',statusList([['Decisão','ENG-07'],['Intenção','Registro simulado'],['Som local',model.Followup?(model.Followup.SoundEnabled?'Habilitado no laboratório':'Desabilitado'):'Indisponível'],['Foco declarado para som',model.Followup?({Inactive:'Inativo',Active:'Ativo',Unknown:'Desconhecido'}[model.Followup.SoundFocus]??'Desconhecido'):'Indisponível'],['Silêncio declarado',model.Followup?(model.Followup.SoundQuiet?'Ativo':'Inativo'):'Indisponível']]))),
        model.Followup?.AudioAudit?panel('Saída sonora local — acumulado do laboratório','Tentativa técnica separada de decisão e audição humana',statusList([['Intenções elegíveis',numeric(model.Followup.AudioAudit.Eligible)],['Suprimidas pela saída',numeric(model.Followup.AudioAudit.Suppressed)],['Tentativas reservadas',numeric(model.Followup.AudioAudit.Attempts)],['Solicitações concluídas',numeric(model.Followup.AudioAudit.Requested)],['Falhas',numeric(model.Followup.AudioAudit.Failed)],['Resultado incerto',numeric(model.Followup.AudioAudit.Attempts-model.Followup.AudioAudit.Requested-model.Followup.AudioAudit.Failed)]])):null,
        section('Distribuição diária de decisões'),
        panel('Histórico de decisões simuladas','Janelas civis do recorte',table(['Dia',...attention.map(x=>x[1])],visibleDays().map(day=>
            [{node:action(date(day),()=>selectDay(day)),sort:day},...attention.map(([key])=>tableValue(filtered(metric(key),day)))]))));
}
function historyView() {
    const buttons = ['history','stock'].map((basis,i)=>{
        const a = action(['Histórico de revisões','Estoque vigente no snapshot'][i],()=>{state.basis=basis;render();document.querySelector('[data-basis="'+basis+'"]')?.focus();},state.basis===basis?'active':null);
        a.dataset.basis=basis;
        a.setAttribute('aria-pressed',String(state.basis===basis));
        return a;
    });
    const codes=['CLASSIFIED_COUNT','DEMAND_COUNT','GREETING_COUNT','INCONCLUSIVE_COUNT','PRIORITY_P1_COUNT'];
    return container('div',null,
        container('div','section',element('h2',null,'Base de observação'),container('div','toggle',...buttons)),
        note(state.basis==='stock'?'Últimas revisões vigentes agrupadas pela data da revisão.':'Revisões históricas elegíveis, incluindo edições.'),
        classificationCards(),
        container('div','grid half',panel('Evolução diária','Classificações e demandas da base escolhida',seriesChart()),
            panel('Comparação de períodos','Cobertura independente desconhecida',unavailable('A comparação requer janelas e universos compatíveis.'))),
        hasH1 ? panel('Composição da base escolhida','Categorias primárias e denominador reconciliado',ringChart()) : null,
        section('Relatório diário','Janelas civis semiabertas internamente'),
        panel('Janelas civis de São Paulo','Selecione um dia para investigar nas visões',table(['Dia','Classificações','Demandas','Saudações','Inconclusivas','P1'],
            visibleDays().map(day=>[{node:action(date(day),()=>selectDay(day)),sort:day},...codes.map(code=>tableValue(filtered(prefix()+code,day)))]))));
}
function ops() {
    const sample=model.MonitorTelemetry;
    const stepStates={Available:'Disponível',Completed:'Catálogo concluído',Unavailable:'Indisponível',GapAcknowledged:'Lacuna sintética reconhecida',
        Idle:'Ocioso',Draining:'Drenando fila',AdmissionBlocked:'Admissão bloqueada',RecoveryBlocked:'Recuperação bloqueada'};
    return container('div',null,container('div','grid third',
        panel('Origem de dados','Instância ativa',statusList([['Canal',model.Origin.Channel],['Modo','Sintético'],
            ['Adaptador',model.Origin.Adapter+' '+model.Origin.AdapterVersion],['Instância',model.Origin.Instance],
            ['Coleta real','Desabilitada'],['IA','Desabilitada'],['Disponibilidade da fonte',bodyStatus[model.Quality.Availability]??'Desconhecida']])),
        panel('Atualização','Snapshot local',statusList([['Geração',numeric(model.Frontier.Generation)],['Captura crítica',numeric(model.Frontier.Critical)],
            ['Fronteira analítica',numeric(model.Frontier.Analytical)],['Fila pendente',numeric(model.Frontier.Backlog)],['Idade da pendência mais antiga',model.Frontier.Backlog===0?'Sem pendências':numeric(Math.round(model.Frontier.DelayMs))+' ms']])),
        panel('Configuração efetiva','Adaptador de persistência',statusList([['SQLite',model.Diagnostics.Provider+' '+model.Diagnostics.Version],
            ['Journal',model.Diagnostics.Journal],['Schema',numeric(model.Diagnostics.Schema)],['Banco',numeric(model.Diagnostics.DatabaseBytes)+' B'],
            ['WAL',numeric(model.Diagnostics.WalBytes)+' B'],['Admissão',model.Diagnostics.AdmissionBlocked?'Bloqueada':'Disponível']]))),
        section('Recursos locais','Amostra do próprio processo TFI · não é estado ao vivo'),
        container('div','grid third',
            infoCard('CPU normalizada',monitorValue(sample?.CpuPercent,'%'),'Média entre duas amostras consecutivas','blue'),
            infoCard('Memória residente',monitorValue(sample?.WorkingSetMiB,'MiB'),'Working set do processo, não RAM total do computador','teal'),
            infoCard('Duração da etapa',monitorValue(sample?.StepMs,'ms'),'Monitoramento e projeção; exclui espera e geração HTML','purple')),
        panel('Origem e janela das medições','Métricas operacionais independentes do filtro de mensagens',
            statusList([['Amostra em São Paulo',sample?.SampleUtc?stamp(sample.SampleUtc):'Indisponível'],
                ['Ciclo na sessão',monitorValue(sample?.Poll,'')],['Estado na etapa',stepStates[sample?.StepState]??'Indisponível'],
                ['Janela de CPU',monitorValue(sample?.CpuWindowMs,'ms')],['Processadores lógicos reportados',monitorValue(sample?.LogicalProcessors,'')]]),
            note('CPU: tempo de processador do TFI dividido pelo intervalo entre amostras e pelos processadores lógicos reportados pelo runtime. Inclui espera e eventual geração anterior de HTML. Sem duas amostras válidas, CPU indisponível; relatório avulso não inventa medições. A idade da fila não mede a duração da etapa. Banco e WAL são bytes dos arquivos no snapshot.')),
        section('Pipeline modular'),panel('Motores e fronteiras','Da base confirmada à apresentação',
            table(['Motor','Responsabilidade','Evidência'],[['ENG-01 a ENG-07','Processamento sintético','Fronteira crítica'],
                ['ENG-08 e ENG-09','Contribuições e consolidação','Fronteira analítica'],['ENG-10 e ENG-13','Insights e apresentação','Snapshot']])),
        section('Temporalidade e ambiente'),panel('Registro dos relógios','Exibição em São Paulo',
            statusList([['Última ocorrência conhecida',stamp(model.Times.LastKnownOccurredUtc)],['Última observação analisada',stamp(model.Times.LastObservedUtc)],
                ['Último processamento analisado',stamp(model.Times.LastProcessedUtc)],['Última transição da fonte',stamp(model.Times.LastTransitionUtc)],
                ['Geração do HTML',stamp(model.SnapshotUtc)]])));
}
function quality() {
    const names=[['Observations','Observações'],['Deliveries','Entregas distintas'],['Identities','Identidades lógicas'],['Revisions','Revisões distintas']];
    return container('div',null,
        container('div','grid kpis',...names.map(([key,label])=>infoCard(label,numeric(model.Summary[key]),'Total da fronteira analítica','blue')),
            infoCard('Cobertura independente','Desconhecida','Universo não observado')),
        container('div','grid half',
            panel('Reconciliação por unidade','Contagens independentes da porta de consulta',table(['Unidade','Valor'],names.map(([key,label])=>[label,model.Summary[key]]))),
            panel('Qualidade e lacunas','Escopo da instância e posição da fonte',statusList([['Lacunas reconhecidas',numeric(model.Quality.AcknowledgedGaps)],
                ['Disponibilidade atual',bodyStatus[model.Quality.Availability]],['Cobertura da fonte',bodyStatus[model.Quality.SourceCoverage]],
                ['Observações aguardando análise',numeric(model.Frontier.Backlog)]]))),
        section('Governança e privacidade'),panel('Controles de apresentação','Dados derivados e composição local',
            statusList([['Dados','Sintéticos'],['Texto de mensagens','Fora do contrato de apresentação'],['Rede da página','Bloqueada por CSP'],
                ['Versão do catálogo',model.CatalogVersion]])));
}
function ai() {
    return container('div',null,container('div','grid kpis',infoCard('Estado do motor',model.Quality.Ai==='Disabled'?'Desabilitado':'Indisponível','ENG-11 opcional','green'),
        infoCard('Provedor / modelo','Indisponível','Perfil inativo'),infoCard('Custo / latência','Não aplicável','Sem execução'),
        infoCard('Qualidade de IA',model.Quality.AiQuality==='NotEvaluated'?'Não avaliada':'Indisponível','ENG-12'),
        infoCard('Confiança calibrada','Não avaliada','Avaliação independente requerida')),
        panel('Tarefas e prompts','Catálogo documental',statusList([['Uso operacional','Desabilitado'],['Fallback','Regras determinísticas']])),
        section('Governança de inferências'),panel('Evidências','Estado observado',unavailable('Nenhuma inferência de IA avaliada neste snapshot.')));
}
function future() {
    if(document.body?.classList.contains('multichannel')){
        return container('div','grid half',
            panel('Fontes reais','Integração condicionada a autorização e evidência próprias',
                statusList([['Operação real','Não autorizada neste laboratório'],['Canais disponíveis','Conforme o snapshot sintético']])),
            panel('Agenda e correlações','Capacidades em avaliação',
                statusList([['Correlação entre mensagens e compromissos','Pendente'],['Recorrências e recomposição por outros recortes','Pendente']])),
            panel('Alertas sonoros','Emissão fora deste perímetro',
                statusList([['Relatório atual','Intenções simuladas'],['Emissão real','Pendente']])),
            panel('Gestão e compartilhamento','Capacidades em avaliação',
                statusList([['Relatório atual','Local'],['Acesso central','Pendente']])));
    }
    return container('div','grid half',
        panel('Outlook e outras fontes','Ampliação multicanal sujeita a autorização',statusList([['Teams','Sintético ativo'],['Outlook','Futuro'],['Outras origens','Futuro']])),
        panel('Agenda e correlações','Evolução futura',unavailable('Disponibilidade e vínculos ainda não avaliados.')),
        panel('Alertas sonoros','Adaptador de saída futuro',statusList([['Emissão','Futura'],['Fallback atual','Intenção simulada']])),
        panel('Gestão e compartilhamento','Evolução futura',statusList([['Relatório atual','Local'],['Acesso central','Futuro']])));
}
const checklist=['Identidade visual e hierarquia','Navegação e sidebar','Filtros e reset','Gráficos e denominadores',
    'Reconciliação de histórico e estoque','Estados indisponíveis','Operação offline','Teclado e reflow'];
function accept() {
    const progress=element('p','small-note',state.checked.size+' de '+checklist.length+' itens marcados');
    progress.setAttribute('role','status');
    const items=checklist.map((label,index)=>{
        const checkbox=element('input');
        checkbox.type='checkbox';
        checkbox.id='check-'+index;
        checkbox.checked=state.checked.has(index);
        checkbox.addEventListener('change',()=>{
            if (checkbox.checked) state.checked.add(index); else state.checked.delete(index);
            progress.textContent=state.checked.size+' de '+checklist.length+' itens marcados';
        });
        const text=element('label',null,label);
        text.htmlFor=checkbox.id;
        return container('div','check',checkbox,text);
    });
    return container('div','grid wide',panel('Requisitos a validar','Marcações desta sessão',progress,...items,
        action('Limpar marcações',()=>{state.checked.clear();render();byId('check-0')?.focus();})),
        panel('Limites e decisão de aceite','Revisão humana',insight('Ambiente','Dados sintéticos persistidos.','▦'),
            insight('Granularidade','Janelas civis e dimensões sustentadas pelo catálogo.','◷'),
            insight('Decisão','A homologação é uma decisão do responsável.','✓')));
}
