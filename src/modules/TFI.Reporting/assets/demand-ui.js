(()=> {
    'use strict';
    const payload=document.getElementById('demand-projection');
    if(!payload)return;
    const by=id=>document.getElementById('demand-'+id);
    const panel=by('panel'),output=by('results'),status=by('status');
    const labels={
        TeamsMessage:'Teams Mensagens',OutlookEmail:'Outlook E-mail',TeamsAgenda:'Teams Agenda',OutlookAgenda:'Outlook Agenda',
        Available:'Disponível',Partial:'Parcial',ControlledComplete:'Completa no corpus',SeeCalendar:'Ver agenda',
        Unavailable:'Indisponível',ProjectionPending:'Projeção pendente',Unknown:'Desconhecido',NoEvidence:'Sem evidência verificável',
        Identified:'Demanda identificada',Potential:'Demanda potencial',Inconclusive:'Situação inconclusiva',CompletedEvidence:'Conclusão explícita',
        FollowUp:'Acompanhamento necessário',Response:'Resposta observada',Changed:'Alteração observada',Deadline:'Prazo identificado',
        DeadlineElapsed:'Prazo transcorrido',Completion:'Evidência de conclusão',Recurring:'Recorrência por referência explícita',
        Reports:'Relatórios',Documents:'Documentos',Deliveries:'Entregas',Data:'Dados',Projects:'Projetos',Incidents:'Incidentes',
        Finance:'Finanças',Coordination:'Coordenação',Ambiguous:'Temas múltiplos',UnknownText:'Texto desconhecido',UncertainText:'Separação incerta',
        ExcludedNature:'Natureza excluída',UnverifiedRevision:'Revisão não verificada',Unclassified:'Sem termo reconhecido',
        Direct:'Conversa direta',Group:'Grupo',Channel:'Canal',Email:'E-mail',Proven:'Comprovado no corpus',
        Candidate:'Candidato',Multiple:'Múltiplas relações',Contradictory:'Contradição',Association:'Associação',SameWork:'Mesmo trabalho',
        Recurrence:'Recorrência',Created:'Criação',Edited:'Edição',Moved:'Movimentação',Deleted:'Exclusão',None:'Sem classificação de demanda',PX:'Inconclusiva'
    };
    const dateFmt=new Intl.DateTimeFormat('pt-BR',{timeZone:'America/Sao_Paulo',day:'2-digit',month:'2-digit',year:'numeric',
        hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'});
    const numbers=new Intl.NumberFormat('pt-BR',{maximumFractionDigits:2});
    const date=s=>s.split('-').reverse().join('/');
    function timestamp(utc){
        const parts=Object.fromEntries(dateFmt.formatToParts(new Date(utc)).map(p=>[p.type,p.value]));
        return parts.day+'/'+parts.month+'/'+parts.year+' '+parts.hour+':'+parts.minute+':'+parts.second;
    }
    const fmt=value=>value==null||typeof value==='object'?'Não aferido':typeof value==='number'?numbers.format(value):typeof value==='boolean'?(value?'Sim':'—'):(labels[value]||value);
    function element(tag,text){
        const node=document.createElement(tag);
        if(text!==undefined)node.textContent=String(text);
        return node;
    }
    function table(title,headers,rows){
        const section=element('details');section.className='card';section.open=true;
        section.append(element('summary',title));
        if(!rows.length){section.append(element('p','Sem registros no recorte.'));return section;}
        const region=element('div');region.className='table';region.tabIndex=0;region.setAttribute('role','region');region.setAttribute('aria-label',title);
        const t=element('table'),head=element('thead'),tr=element('tr'),body=element('tbody');
        for(const h of headers){const th=element('th',h);th.scope='col';tr.append(th);}
        head.append(tr);t.append(head,body);region.append(t);section.append(region);
        const size=25,controls=element('div'),prev=element('button','Anterior'),next=element('button','Próxima'),caption=element('span');
        controls.className='demand-pages';prev.type=next.type='button';caption.setAttribute('role','status');
        let page=0;
        function draw(){
            body.replaceChildren();
            for(const row of rows.slice(page*size,(page+1)*size)){
                const line=element('tr');
                const cells=typeof row==='function'?row():row;
                for(const value of cells){const td=element('td');if(value instanceof Node)td.append(value);else td.textContent=fmt(value);line.append(td);}
                body.append(line);
            }
            prev.disabled=page===0;next.disabled=(page+1)*size>=rows.length;
            caption.textContent=(page+1)+' de '+Math.ceil(rows.length/size)+' páginas';
        }
        if(rows.length>size){
            controls.append(prev,caption,next);section.append(controls);
            prev.addEventListener('click',()=>{page--;draw();});
            next.addEventListener('click',()=>{page++;draw();});
        }
        draw();return section;
    }
    function detail(row){
        const box=element('details');box.append(element('summary','Evidências de '+row.Id));
        box.append(element('p','Abertura em '+timestamp(row.Opened)+' · '+fmt(row.AgeSeconds/86400)+' dias de idade · '+fmt(row.SinceLastSeconds/3600)+' h desde a última evidência.'));
        if(row.LinkedOccurrences)box.append(element('p',fmt(row.LinkedOccurrences)+(row.LinkedOccurrences===1?' ocorrência vinculada na agenda.':' ocorrências vinculadas na agenda.')));
        box.append(table('Revisões e respostas',['Canal','Revisão','Ocorrência','Data e hora','Evidência'],
            row.History.map(r=>[r.Channel,r.Revision,r.Kind,timestamp(r.At),r.Role])));
        box.append(table('Associações',['Origem','Tipo','Estado','Revisão','Data e hora'],
            row.Evidence.map(r=>[r.Channel,r.Kind,r.State,r.Revision,timestamp(r.At)])));
        return box;
    }
    function cards(v){
        const grid=element('div');grid.className='grid demand-cards';
        for(const [name,value] of [['Entidades no recorte',v.entities.length],...Object.entries(v.indicators)]){
            const item=element('article');item.className='card kpi';
            const label=element('div',fmt(name));label.className='label';
            const n=element('p',fmt(value));n.className='value';item.append(label,n);grid.append(item);
        }
        return grid;
    }
    try {
        const p=JSON.parse(payload.textContent);
        const filters=['from','until','channel','priority','phase','period'];
        const f=()=>Object.fromEntries(filters.map(k=>[k,by(k).value]));
        by('period').value=p.Period;
        function render(){
            if(!panel.open)return;
            output.replaceChildren();
            if(p.State!=='Available'){status.textContent=p.State==='Capacity'?'Projeção indisponível. O limite de revisões foi excedido.':'Projeção indisponível. Nenhuma fronteira observada.';return;}
            let v;
            try {v=TfiDemandAnalysis.summarize(p,f());}catch{status.textContent='Recorte inválido. Confira as datas.';return;}
            status.textContent=timestamp(p.AsOf)+' · Perfil '+p.ProfileVersion+' · janela de '+p.WindowDays+' dias · triagem após '+p.FollowUpHours+' h.';
            output.append(cards(v));
            const avg=v.responseAverage==null?'Não aferido':fmt(v.responseAverage/60)+' min';
            output.append(element('p','Tempo médio de resposta vinculada · '+avg+' · '+v.responseCount+(v.responseCount===1?' vínculo no recorte.':' vínculos no recorte.')));
            const rows=v.entities.map(row=>()=>{
                const inspect=element('button',row.Id);inspect.type='button';inspect.setAttribute('aria-label','Ver evidências de '+row.Id);
                inspect.addEventListener('click',()=>{
                    const target=by('detail');target.replaceChildren(detail(row));target.firstElementChild.open=true;
                    target.firstElementChild.querySelector('summary').focus();target.scrollIntoView({block:'nearest'});
                });
                return [inspect,row.Channels.map(fmt).join(' · '),row.Phase,row.Priority,timestamp(row.Last),
                    row.Deadline??'Sem prazo observado',row.DeadlineElapsed,row.FollowUp];
            });
            const selected=element('div');selected.id='demand-detail';
            const listing=table('Entidades e pendências',['Entidade','Canais','Situação','Prioridade','Última evidência','Prazo em São Paulo','Prazo transcorrido','Acompanhar'],rows);
            listing.classList.add('demand-entities');
            output.append(listing,selected,
                table('Evolução de aberturas',['Início do período','Entidades'],v.periods.map(r=>[date(r[0]),r[1]])),
                table('Distribuição por prioridade',['Prioridade','Entidades'],v.priorities),
                table('Temas por canal',['Dia','Canal','Contexto','Grupo ou canal no snapshot','Tema ou abstenção','Partição','Mensagens'],v.topics.map(r=>[date(r.Day),r.Channel,r.Context,r.Group,r.Topic,r.Partition,r.Count])),
                table('Coexistência por dia civil',['Dia','Entidades com última evidência','Ocupação única (min)','Ocupação na jornada (%)','Cobertura da agenda'],
                    v.coexisting.map(r=>[date(r.Day),r.Evidence,r.Occupied,r.Percent,r.Coverage])),
                table('Cobertura das fontes no snapshot',['Canal','Disponibilidade','Cobertura','Fronteira','Observações','Mensagens vigentes','Mensagens inconclusivas'],
                    p.Coverage.map(r=>[r.Channel,r.Availability,r.Coverage,r.Frontier,r.Observations,r.Messages,r.Inconclusive])),
                table('Associações no snapshot',['Estado','Evidências'],p.Relations.map(r=>[r.State,r.Count])));
            if(p.ShowReview)output.append(table('Fila de revisão no snapshot',['Origem','Tipo','Estado','Revisão','Data e hora'],
                p.Review.map(r=>[r.Channel,r.Kind,r.State,r.Revision,timestamp(r.At)])));
            const op=p.Operations;
            if(op?.Schema==='TFI.Demand.Operations/1.0'){
                output.append(table('Capacidade e publicação',['Métrica','Valor'],[
                    ['Revisões lidas',op.Rows],['Limite de revisões',op.RevisionLimit],['Limite do payload (bytes)',op.PayloadLimitBytes],
                    ['Banco (bytes)',op.DatabaseBytes],['WAL (bytes)',op.WalBytes],['Backlog persistido',op.Pending],
                    ['Admissão bloqueada',op.AdmissionBlocked],['Memória privada, pico amostrado (bytes)',op.PrivateBytes],
                    ['Leitura SQLite (ms)',op.SqliteReadMs],['Análise de demandas (ms)',op.AnalysisMs],
                    ['Última publicação anterior (ms)',op.PriorPublicationMs]
                ]));
                output.append(table('Aquisição por origem física',['Origem','Estado','Aquisições','Observações','Falhas','Timeouts','Rodadas bloqueadas'],
                    op.Sources.map(s=>[({Teams:'Teams Mensagens',Outlook:'Outlook E-mail',SharedCalendar:'Agenda compartilhada',IndependentCalendar:'Agenda Teams independente'})[s.Source],
                        s.State,s.Acquisitions,s.Observations,s.Failures,s.Timeouts,s.BlockedRounds])));
                output.append(table('Latências da execução',['Origem','Etapa','Amostras','P50 (ms)','P95 (ms)'],
                    op.Sources.flatMap(s=>s.Stages.map(t=>[s.Source,t.Stage,t.Samples,t.P50Ms,t.P95Ms]))));
                const h=op.HumanReview;
                if(h)output.append(table('Validade das decisões humanas',['Situação','Vigentes','Obsoletas','Confirmadas','Rejeitadas','Abstenções'],
                    [[h.State==='Pending'?'Pendente':'Observada',h.Current,h.Stale,h.Confirmed,h.Rejected,h.Abstained]]));
                output.append(element('p','Qualidade de associação avaliada em referência sintética separada. A revisão cega requer participação humana.'));
            }
        }
        for(const id of filters)by(id).addEventListener('change',render);
        by('reset').addEventListener('click',()=>{for(const id of filters)by(id).value=id==='period'?p.Period:'';render();});
        panel.addEventListener('toggle',render);render();
    } catch {
        output.replaceChildren();
        status.textContent='Projeção de demandas indisponível.';
    }
})();
