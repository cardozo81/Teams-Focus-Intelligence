'use strict';
const TfiAgendaUi = (() => {
    const {publish,analyse,atLocal,validatePolicy,domains,clip,overlaps,defaultBuckets}=TfiAgenda;
    const names={Category:'Finalidade',Response:'Resposta',Organizer:'Organizador',Source:'Origem canônica',
        Eligibility:'Elegibilidade',Modality:'Modalidade',Role:'Papel',ParticipantScope:'Participantes',
        Status:'Status',Recurrence:'Recorrência',Surface:'Canal observado',Availability:'Disponibilidade'};
    const labels={Operational:'Operacional',Strategic:'Estratégico',Project:'Projeto',Governance:'Governança',Leadership:'Liderança',
        Customer:'Cliente/fornecedor',Training:'Treinamento',Routine:'Rotina',Individual:'Individual',Focus:'Foco',Personal:'Pessoal',
        Inconclusive:'Inconclusivo',Accepted:'Aceito',Tentative:'Provisório',Declined:'Recusado',Pending:'Pendente',Unknown:'Desconhecido',
        NotApplicable:'Não aplicável',Internal:'Interno',External:'Externo',Mixed:'Misto',Shared:'Calendário compartilhado',
        Independent:'Calendário independente',Eligible:'Elegível',Excluded:'Excluído',TentativeExcluded:'Provisório excluído',
        Online:'On-line',InPerson:'Presencial',Hybrid:'Híbrido',Organizer:'Organizador',Required:'Obrigatório',Optional:'Opcional',
        Created:'Publicado',Updated:'Atualizado',Cancelled:'Cancelado',Deleted:'Excluído',Recurring:'Recorrente',
        Single:'Avulso',Exception:'Exceção',Teams:'Teams Agenda',Outlook:'Outlook Agenda',Busy:'Ocupado',Free:'Livre',OutOfOffice:'Fora do escritório'};
    const formats={timeZone:'America/Sao_Paulo',hourCycle:'h23'};
    const stamp=new Intl.DateTimeFormat('pt-BR',{...formats,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit'});
    const shortTime=new Intl.DateTimeFormat('pt-BR',{...formats,hour:'2-digit',minute:'2-digit'});
    const number=new Intl.NumberFormat('pt-BR',{maximumFractionDigits:2});
    const civilFormat=new Intl.DateTimeFormat('pt-BR',{timeZone:'UTC',weekday:'short',day:'2-digit',month:'2-digit'});
    const tones=['blue','teal','purple','amber','gray','red'];
    const by=id=>document.getElementById('agenda-'+id);
    const label=value=>labels[value]||value;
    const isoDay=value=>value.toISOString().slice(0,10);
    const civil=day=>new Date(day+'T00:00:00Z');
    const plus=(day,amount)=>isoDay(new Date(civil(day).getTime()+amount*86400000));
    const minute=value=>value===null?'Não aferido':number.format(value/60)+' min';
    const pct=value=>value===null?'Não aferido':number.format(value*100)+'%';
    const valueOf=seconds=>stamp.format(new Date(seconds*1000)).replace(', ',' ');
    const timeText=seconds=>shortTime.format(new Date(seconds*1000));
    const option=(key,text)=>{const o=element('option',null,text);o.value=key;return o;};
    const MAX_GRID=160;
    const PAGE=24;
    let data,state,notify,current,detailTrigger,activeListPage=0;
    const controls=new Map();
    let map=new Map();

    function calendarDays(mode,anchor) {
        if(mode==='day')return [anchor];
        if(mode==='week'){
            const monday=plus(anchor,-((civil(anchor).getUTCDay()+6)%7));
            return Array.from({length:7},(_,i)=>plus(monday,i));
        }
        const first=anchor.slice(0,7)+'-01';
        const end=civil(first);
        end.setUTCMonth(end.getUTCMonth()+1,0);
        const padding=(civil(first).getUTCDay()+6)%7;
        return Array.from({length:Math.ceil((padding+end.getUTCDate())/7)*7},(_,i)=>plus(first,i-padding));
    }

    function periodKey(mode,day) {
        return mode==='month'?day.slice(0,7):calendarDays(mode,day)[0];
    }

    function shiftAnchor(step) {
        let target;
        if(state.mode==='month'){
            target=civil(state.anchor.slice(0,7)+'-01');
            target.setUTCMonth(target.getUTCMonth()+step);
            target=isoDay(target);
        }else target=plus(state.anchor,step*(state.mode==='week'?7:1));
        const key=periodKey(state.mode,target);
        const candidates=data.Days.filter(day=>periodKey(state.mode,day.Day)===key);
        return candidates.some(day=>day.Day===target)?target:candidates[0]?.Day;
    }

    function parseClock(text) {
        const match=/^([01]\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?$/.exec(text);
        if(!match)throw new RangeError('agenda-time');
        return Number(match[1])*3600+Number(match[2])*60+Number(match[3]||0);
    }

    function rangeFor(value) {
        const left=data.Days[0].Hours[0],right=data.Days.at(-1).Hours[24];
        if(value.range){
            const [a,at,b,bt]=value.range;
            const start=map.get(a),end=map.get(b),from=parseClock(at),until=parseClock(bt);
            if(!start||(!end&&(b!==plus(data.Days.at(-1).Day,1)||until!==0)))throw new RangeError('agenda-boundary');
            return [atLocal(start,from),end?atLocal(end,until):right];
        }
        if(value.whole)return [left,right];
        const key=periodKey(value.mode,value.anchor);
        const local=data.Days.filter(day=>periodKey(value.mode,day.Day)===key);
        return [local[0].Hours[0],local.at(-1).Hours[24]];
    }

    function defaults() {
        return {mode:'week',anchor:data.Days[0].Day,whole:true,range:null,filters:{},dimension:'Category',
            includeTentative:data.IncludeTentative,longThreshold:60,bucketLimits:defaultBuckets,policy:null};
    }

    function apply(next,shouldNotify=true) {
        if(!['day','week','month'].includes(next.mode)||!map.has(next.anchor)||typeof next.whole!=='boolean'||
            (next.range!==null&&(!Array.isArray(next.range)||next.range.length!==4)) ||
            !next.filters||typeof next.filters!=='object'||Array.isArray(next.filters))throw new RangeError('agenda-state');
        const [left,right]=rangeFor(next);
        const metrics=analyse(data,left,right,next);
        state=next;current=metrics;activeListPage=0;
        by('selected').hidden=true;
        sync();
        draw();
        by('error').hidden=true;
        by('error').textContent='';
        if(shouldNotify)notify();
    }

    function message(error) {
        by('error').hidden=false;
        const messages={
            'agenda-buckets':'Informe três limites inteiros, em ordem crescente, entre 1 e 1.440 minutos. As faixas anteriores continuam em vigor.'
        };
        by('error').textContent=messages[error.message]||(error instanceof RangeError
            ?'Confira datas, horas e limites da jornada. Horários ambíguos não são aceitos. O último recorte válido continua na tela.'
            :'A consulta analítica não pôde ser exibida.');
    }
    function tryApply(next) {
        try { apply(next); } catch(error) { message(error); }
    }

    function sync() {
        by('mode').value=state.mode;
        by('anchor').value=state.anchor;
        by('whole').checked=state.whole;
        by('prev').disabled=!shiftAnchor(-1);
        by('next').disabled=!shiftAnchor(1);
        for(const [key,select] of controls)select.value=state.filters[key]||'';
        by('dimension').value=state.dimension;
        const range=state.range||['','00:00:00','','00:00:00'];
        ['from-day','from-time','to-day','to-time'].forEach((id,i)=>{by(id).value=range[i];});
        by('tentative').checked=state.includeTentative;
        by('long').value=state.longThreshold;
        by('buckets').value=state.bucketLimits.join(', ');
        by('custom').checked=state.policy!==null;
        by('policy-custom').hidden=state.policy===null;
        if(state.policy){
            const {weekdays,intervals,holidays}=state.policy;
            const format=value=>String(Math.floor(value/60)).padStart(2,'0')+':'+String(value%60).padStart(2,'0');
            by('weekdays').value=weekdays.join(',');
            by('work').value=intervals.map(([a,b])=>format(a)+'-'+format(b)).join(',');
            by('holidays').value=holidays.join(',');
        }else{
            by('weekdays').value=data.Workdays.join(',');
            by('work').value=data.WorkIntervals.map(slot=>slot.Start+'-'+slot.End).join(',');
            by('holidays').value=data.Days.filter(day=>day.Holiday).map(day=>day.Day).join(',');
        }
        by('effective').textContent=(state.policy?'Jornada ajustada nesta aba':'Jornada do publicador')+' · provisórios '+
            (state.includeTentative?'incluídos':'excluídos')+' · janela longa a partir de '+state.longThreshold+' min.';
    }

    function drawMetrics(m) {
        const {total,all,work,availability}=m;
        const coverage=m.known?'Cobertura controlada completa no recorte.':'Cobertura parcial. Percentuais e tempo livre ficam não aferidos mesmo se o filtro ocultar ocorrências problemáticas.';
        by('coverage').textContent=valueOf(m.left)+' → '+valueOf(m.right)+' (fim exclusivo) · São Paulo. '+coverage;
        by('kpis').replaceChildren(
            infoCard('Bruto selecionado',minute(total.gross),'Compromissos elegíveis recortados','blue'),
            infoCard('Único selecionado',minute(total.unique),'União temporal do recorte','teal'),
            infoCard('Sobreposição selecionada',minute(total.conflict),'Tempo com dois ou mais compromissos','amber'),
            infoCard('Ocupação na jornada · recorte',m.known&&!work?'Não aplicável':pct(m.percent),'Único selecionado dentro / jornada','purple'),
            infoCard('Livre global na jornada',m.known&&!work?'Não aplicável':minute(availability.free),'Todos os eventos elegíveis, sem filtro temático','green')
        );
        const limits=state.bucketLimits;
        const bands=['<'+limits[0],limits[0]+' a <'+limits[1],limits[1]+' a <'+limits[2],'≥'+limits[2]];
        const blockValue=value=>m.known&&!work?'Não aplicável':value;
        const details=[
            ['Compromissos vigentes filtrados',number.format(m.observed.length)],
            ['Duração média / mediana dos vigentes',minute(m.mean)+' / '+minute(m.median)],
            ['Pico simultâneo selecionado',number.format(total.peak)+' compromissos'],
            ['Sobrecarga · bruto menos único',minute(total.overload)],
            ['Jornada dentro do recorte',minute(work)],
            ['Tempo selecionado dentro / fora',minute(m.inside)+' / '+minute(m.outside)],
            ['Tempo global ocupado dentro da jornada',minute(m.globalInside)],
            ['Ocupação global da jornada',m.known&&!work?'Não aplicável':pct(m.globalPercent)],
            ['Tempo ocupado global no recorte',minute(all.unique)],
            ['Maior bloco livre global',m.known&&!work?'Não aplicável':minute(availability.largest)],
            ['Blocos livres globais / janelas longas',blockValue(availability.blocks===null?'Não aferido':number.format(availability.blocks)+' / '+number.format(availability.long))],
            ['Blocos livres por duração',blockValue(availability.buckets===null?'Não aferido':availability.buckets.map((n,i)=>bands[i]+' min · '+n).join(' | '))],
            ['Reuniões · bruto / único',minute(m.meeting.gross)+' / '+minute(m.meeting.unique)],
            ['Foco protegido · único',minute(m.focus.unique)],
            ['Recorrentes · ocorrências / séries / exceções',m.recurringCount+' / '+m.series+' / '+m.exceptions],
            ['Recorrentes · bruto / único',minute(m.rec.gross)+' / '+minute(m.rec.unique)],
            ['Recorrentes · único dentro / percentual da jornada',minute(m.recInside)+' / '+(m.known&&!work?'Não aplicável':pct(m.recPercent))],
            ['Avulsos · bruto / único',minute(m.sing.gross)+' / '+minute(m.sing.unique)],
            ['Interseção temporal entre recorrentes e avulsos',minute(m.recurrenceOverlap)]
        ];
        const parts=total.multiples.flatMap((seconds,index)=>seconds?[index+'×: '+minute(seconds)]:[]);
        details.push(['Tempo por multiplicidade',parts.join(' · ')||'Nenhum tempo ocupado observado']);
        by('extra').replaceChildren(statusList(details));
        const conflicts=total.spans.filter(span=>span[2]>=2);
        by('conflicts').replaceChildren(conflicts.length?table(['Início','Fim exclusivo','Duração','Simultâneos'],
            conflicts.map(([a,b,n])=>[valueOf(a),valueOf(b),minute(b-a),number.format(n)])):note('Nenhuma faixa de sobreposição observada.'));
    }
    function eventCaption(event) {
        return label(event.Category)+' · '+label(event.Source)+' · '+label(event.Status)+
            (event.RepresentationConflict?' · conflito de representação':'')+(!event.Active?' · histórico':'');
    }

    function detailsFor(event,trigger) {
        detailTrigger=trigger;
        const fields=[['Base',event.Active?'Observado no universo sintético':'Registro histórico'],
            ['Intervalo original',valueOf(event.Start)+' → '+valueOf(event.End)],
            ['Duração no recorte',minute(Math.min(event.End,current.right)-Math.max(event.Start,current.left))],
            ['Finalidade e estado',label(event.Category)+' · '+label(event.Status)],['Origem canônica',label(event.Source)],
            ['Superfícies observadas',[event.TeamsSeen&&'Teams Agenda',event.OutlookSeen&&'Outlook Agenda'].filter(Boolean).join(' / ')||'Desconhecidas'],
            ['Disponibilidade / elegibilidade',label(event.Availability)+' / '+label(event.Eligibility)],
            ['Resposta e papel',label(event.Response)+' · '+label(event.Role)],['Organizador e participantes',label(event.Organizer)+' · '+label(event.ParticipantScope)],
            ['Modalidade',label(event.Modality)],['Recorrência',event.Exception?'Exceção observada':event.Recurring?'Recorrente':'Avulso'],
            ['Dia inteiro',event.AllDay?'Sim':'Não'],['Representações',event.RepresentationConflict?'Conflito de representação observado':'Sem conflito de representação registrado']];
        by('selected-body').replaceChildren(statusList(fields));
        by('selected').hidden=false;
        by('selected-title').focus();
    }

    function eventButton(event) {
        const button=action(eventCaption(event),()=>detailsFor(event,button),'agenda-event');
        return button;
    }

    // Fila por fim exclusivo. Recicla a faixa assim que ela deixa de estar ocupada.
    function lanes(items) {
        const heap=[],free=[];
        const before=(a,b)=>a.end<b.end || (a.end===b.end&&a.lane<b.lane);
        function push(entry) {
            heap.push(entry);
            let i=heap.length-1;
            while(i>0){
                const p=(i-1)>>1;
                if(!before(heap[i],heap[p]))break;
                [heap[i],heap[p]]=[heap[p],heap[i]];
                i=p;
            }
        }
        function release() {
            free.push(heap[0].lane);
            const last=heap.pop();
            if(!heap.length)return;
            heap[0]=last;
            let i=0;
            for(;;){
                let next=2*i+1;
                if(next>=heap.length)break;
                if(next+1<heap.length&&before(heap[next+1],heap[next]))next++;
                if(!before(heap[next],heap[i]))break;
                [heap[i],heap[next]]=[heap[next],heap[i]];
                i=next;
            }
        }
        let width=0;
        for(const item of items.sort((a,b)=>a.start-b.start||a.end-b.end||a.event.Index-b.event.Index)){
            while(heap.length&&heap[0].end<=item.start)release();
            item.lane=free.length?free.pop():width++;
            push(item);
        }
        return Math.max(width,1);
    }

    function svg(tag,attrs,text) {
        const node=document.createElementNS('http://www.w3.org/2000/svg',tag);
        for(const [key,value] of Object.entries(attrs))node.setAttribute(key,String(value));
        if(text!==undefined)node.textContent=text;
        return node;
    }

    function dayGrid(day,items,m,stats) {
        const [left,right]=[day.Hours[0],day.Hours[24]];
        const heading=civilFormat.format(civil(day.Day));
        const card=container('article','agenda-grid-day',element('h3',null,heading));
        if(!stats.known)card.append(note('Cobertura parcial · disponibilidade não aferida'));
        const full=items.filter(event=>event.AllDay);
        const allDay=container('div','agenda-all-day',element('strong',null,'Dia inteiro'));
        if(!full.length)allDay.append(note('Sem item observado neste recorte.'));
        for(const event of full)allDay.append(eventButton(event));
        card.append(allDay);
        const timed=items.filter(event=>!event.AllDay).map(event=>{
            const [start,end]=clip(event.Start,event.End,Math.max(left,m.left),Math.min(right,m.right));
            return {event,start,end};
        });
        const laneCount=lanes(timed);
        const width=220,height=600,leftGutter=39,fieldWidth=width-leftGutter-3;
        const y=second=>((second-left)/(right-left))*height;
        const graphic=svg('svg',{viewBox:'0 0 '+width+' '+(height+12),class:'agenda-day-svg',role:'group','aria-label':'Escala horária de '+heading});
        for(let h=0;h<24;h++){
            const line=y(day.Hours[h]);
            graphic.append(svg('line',{x1:leftGutter,x2:width,y1:line,y2:line,class:'agenda-guide'}),
                svg('text',{x:2,y:line+10,class:'agenda-time'},String(h).padStart(2,'0')+'h'));
        }
        for(const [a,b,n] of m.total.spans){
            if(n>=2&&overlaps(a,b,left,right))graphic.append(svg('rect',{x:leftGutter,y:y(Math.max(a,left)),width:fieldWidth,
                height:y(Math.min(b,right))-y(Math.max(a,left)),class:'agenda-conflict-band'}));
        }
        timed.forEach(({event,start,end,lane},i)=>{
            const space=fieldWidth/laneCount,x=leftGutter+lane*space,top=y(start),box=Math.max(1,y(end)-top);
            const caption=timeText(start)+'–'+timeText(end)+' · '+eventCaption(event);
            const group=svg('g',{class:'agenda-slot '+tones[domains.Category.indexOf(event.Category)%tones.length],tabindex:0,role:'button','aria-label':caption,
                'data-conflicted':event.RepresentationConflict?'true':'false'});
            const slotId='tfi-slot-'+day.Day+'-'+i;
            const clipBox=svg('clipPath',{id:slotId});
            clipBox.append(svg('rect',{x:x+2,y:top,width:Math.max(0,space-2),height:box}));
            group.append(svg('title',{},caption),svg('rect',{x,y:top,width:Math.max(0.1,space-0.4),height:box,rx:2}),clipBox);
            if(box>=11&&space>=22)group.append(svg('text',{x:x+3,y:top+10,'clip-path':'url(#'+slotId+')'},caption));
            group.addEventListener('click',()=>detailsFor(event,group));
            group.addEventListener('keydown',e=>{
                if(e.key==='Enter'||e.key===' '){e.preventDefault();detailsFor(event,group);}
            });
            graphic.append(group);
        });
        card.append(graphic);
        return card;
    }

    function monthGrid(days,m) {
        const grid=container('div','agenda-month');
        const stats=new Map(m.daily.map(day=>[day.day,day]));
        for(const day of days){
            const copy=element('strong',null,civilFormat.format(civil(day)));
            if(!map.has(day)){
                grid.append(container('div','agenda-month-day unobserved',copy,note('Não observado')));
                continue;
            }
            const s=stats.get(day),entry=map.get(day);
            const count=m.observed.filter(event=>overlaps(event.Start,event.End,Math.max(entry.Hours[0],m.left),Math.min(entry.Hours[24],m.right))).length;
            const display=s?count+' compromisso(s) · '+minute(s.occupied)+(s.known?'':' · cobertura parcial'):'Fora do recorte analítico';
            const cell=container('div','agenda-month-day',copy,note(display));
            const button=action('Abrir dia',()=>tryApply({...state,mode:'day',anchor:day,whole:false,range:null}));
            button.setAttribute('aria-label','Abrir dia '+date(day));
            cell.append(button);
            grid.append(cell);
        }
        return grid;
    }

    function drawGrid(m) {
        const days=calendarDays(state.mode,state.anchor);
        by('grid-caption').textContent=date(days[0])+' a '+date(days.at(-1))+
            ' · semana começa na segunda-feira. Áreas fora da publicação estão marcadas como não observadas.';
        if(state.mode==='month'){by('grid').replaceChildren(monthGrid(days,m));return;}
        const candidates=days.map(day=>{
            const d=map.get(day);
            return {day:d,iso:day,items:d?m.entries.filter(event=>overlaps(event.Start,event.End,Math.max(d.Hours[0],m.left),Math.min(d.Hours[24],m.right))):[]};
        });
        if(candidates.reduce((total,item)=>total+item.items.length,0)>MAX_GRID){
            by('grid').replaceChildren(note('O número de faixas excede o limite da grade. Consulte a lista paginada no mesmo recorte.'));
            return;
        }
        const grid=container('div','agenda-days');
        for(const part of candidates){
            const s=m.daily.find(item=>item.day===part.iso);
            if(!part.day||!s){
                grid.append(container('article','agenda-grid-day unobserved',element('h3',null,civilFormat.format(civil(part.iso))),
                    note(part.day?'Fora do recorte analítico':'Não observado')));
            }else grid.append(dayGrid(part.day,part.items,m,s));
        }
        by('grid').replaceChildren(grid);
    }

    function drawList(m) {
        const ordered=[...m.entries].sort((a,b)=>a.Start-b.Start||a.End-b.End||a.Index-b.Index);
        const pages=Math.max(1,Math.ceil(ordered.length/PAGE));
        const rows=ordered.slice(activeListPage*PAGE,(activeListPage+1)*PAGE).map(event=>{
            const [a,b]=clip(event.Start,event.End,m.left,m.right);
            return [valueOf(a),valueOf(b),minute(b-a),{node:eventButton(event),sort:label(event.Category)},label(event.Eligibility)];
        });
        by('list-caption').textContent=ordered.length+' entradas · página '+(activeListPage+1)+' de '+pages+'. Cancelamentos e exclusões, quando observados, aparecem como histórico.';
        by('list-body').replaceChildren(rows.length?table(['Início no recorte','Fim no recorte','Duração','Compromisso','Elegibilidade'],rows):note('Nenhum compromisso observado com os filtros atuais.'));
        function pageButton(text,offset,disabled) {
            const button=action(text,()=>{activeListPage+=offset;drawList(m);by('list-pages').querySelector('button:not([disabled])')?.focus();});
            button.disabled=disabled;
            return button;
        }
        by('list-pages').replaceChildren(...(pages>1?[pageButton('Página anterior',-1,activeListPage===0),pageButton('Próxima página',1,activeListPage+1===pages)]:[]));
    }

    function drawCharts(m) {
        const rows=m.composition.sort((a,b)=>b.count-a.count).map(item=>{
            const button=action(label(item.value),()=>{
                tryApply({...state,filters:{...state.filters,[state.dimension]:item.value}});
                by('grid').focus();
            });
            button.setAttribute('aria-label','Filtrar por '+label(item.value)+' e abrir grade');
            return [{node:button,sort:label(item.value)},number.format(item.count),minute(item.gross),minute(item.unique)];
        });
        by('composition').replaceChildren(rows.length?table(['Grupo','Ocorrências','Bruto','Único'],rows):note('Sem dados para agrupar no recorte.'));
        const chart=container('div','bars');
        for(const item of m.daily){
            const caption=date(item.day)+' · '+minute(item.occupied)+(item.known?'':' · cobertura parcial');
            const gauge=element('meter');
            gauge.min=0;gauge.max=map.get(item.day).Hours[24]-map.get(item.day).Hours[0];gauge.value=item.occupied;gauge.setAttribute('aria-label',caption);
            chart.append(container('div',null,element('span',null,caption),gauge));
        }
        by('trend').replaceChildren(chart);
        const groups=new Map();
        for(const item of m.daily){
            const day=map.get(item.day);
            for(const [kind,key] of [['Semana',day.Week],['Mês',day.Month]]){
                const title=kind==='Semana'?'Semana de '+date(key):'Mês '+key.slice(5)+'/'+key.slice(0,4);
                if(!groups.has(title))groups.set(title,{days:0,partial:0,total:0});
                const group=groups.get(title);
                group.days++;
                group.partial+=Number(!item.known);
                group.total+=item.occupied;
            }
        }
        by('periods').replaceChildren(table(['Período','Dias no recorte','Dias com cobertura parcial','Minutos únicos','Parcela do tempo no recorte'],
            [...groups].map(([title,g])=>[title,g.days,g.partial,number.format(g.total/60),m.total.unique?pct(g.total/m.total.unique):'Não aplicável'])));
        const headers=['Dia',...Array.from({length:24},(_,i)=>String(i).padStart(2,'0')+'h')];
        const heat=table(headers,m.daily.map(item=>[date(item.day),...item.meters.map(value=>value===null?'—':number.format(value/60))]));
        heat.querySelectorAll('tbody tr').forEach((row,r)=>[...row.cells].slice(1).forEach((cell,h)=>{
            const value=m.daily[r].meters[h];
            if(value!==null)cell.classList.add('heat-'+Math.min(4,Math.ceil(value/900)));
        }));
        by('heat').replaceChildren(note('Minutos por hora; — indica faixa fora do intervalo.'),heat);
    }
    function drawPlans(m) {
        if(data.ProjectionState==='Unavailable'){
            by('plans').replaceChildren(note('As regras sintéticas não puderam ser avaliadas nesta publicação.'));
            return;
        }
        const projected=data.Projection.filter(event=>overlaps(event.Start,event.End,m.left,m.right));
        const rows=projected.map(event=>[valueOf(event.Start),valueOf(event.End),label(event.Category),
            'Série projetada '+event.Series+' · v'+event.Version,event.Exception?'Reagendamento':'Projeção regular']);
        const caption=note(projected.length+' projeção(ões) no período; '+data.ProjectionUnresolved+
            ' limites ambíguos ou inexistentes omitidos na publicação. Filtros temáticos se aplicam apenas aos observados.');
        by('plans').replaceChildren(caption,...(rows.length?[table(['Início projetado','Fim exclusivo','Finalidade','Regra','Natureza'],rows)]:[]));
    }

    function draw() {
        drawMetrics(current);drawGrid(current);drawCharts(current);drawList(current);drawPlans(current);
    }

    function bindRange() {
        const ids=['from-day','from-time','to-day','to-time'];
        for(const id of ids)by(id).addEventListener('change',()=>{
            const values=ids.map(key=>by(key).value);
            if(values.every(Boolean))tryApply({...state,range:values});
            else if(values[0]||values[2]){by('error').textContent='Preencha os dois limites do intervalo personalizado.';by('error').hidden=false;}
            else tryApply({...state,range:null});
        });
        by('clear-range').addEventListener('click',()=>tryApply({...state,range:null}));
    }

    function readPolicy() {
        const split=id=>by(id).value.split(',').map(value=>value.trim()).filter(Boolean);
        const clock=value=>{
            if(value==='24:00')return 1440;
            if(!/^\d{2}:\d{2}$/.test(value))throw new RangeError('agenda-work-minutes');
            return parseClock(value)/60;
        };
        const weekdays=split('weekdays').map(value=>{
            if(!/^[0-6]$/.test(value))throw new RangeError('agenda-weekday');
            return Number(value);
        });
        return validatePolicy({weekdays,intervals:split('work').map(value=>value.split('-').map(clock)),
            holidays:split('holidays')},data.Days);
    }

    function bind() {
        by('period').addEventListener('submit',event=>event.preventDefault());
        by('mode').addEventListener('change',()=>tryApply({...state,mode:by('mode').value}));
        by('anchor').addEventListener('change',()=>tryApply({...state,anchor:by('anchor').value}));
        by('prev').addEventListener('click',()=>tryApply({...state,anchor:shiftAnchor(-1)}));
        by('next').addEventListener('click',()=>tryApply({...state,anchor:shiftAnchor(1)}));
        by('whole').addEventListener('change',()=>tryApply({...state,whole:by('whole').checked}));
        by('reset').addEventListener('click',()=>tryApply({...defaults(),policy:state.policy,includeTentative:state.includeTentative,longThreshold:state.longThreshold,bucketLimits:state.bucketLimits}));
        by('dimension').addEventListener('change',()=>tryApply({...state,dimension:by('dimension').value}));
        by('close-detail').addEventListener('click',()=>{
            by('selected').hidden=true;
            if(detailTrigger?.isConnected)detailTrigger.focus();else by('grid').focus();
        });
        bindRange();
        by('custom').addEventListener('change',()=>{by('policy-custom').hidden=!by('custom').checked;});
        by('policy').addEventListener('submit',event=>{
            event.preventDefault();
            try {
                apply({...state,policy:by('custom').checked?readPolicy():null,
                    includeTentative:by('tentative').checked,longThreshold:Number(by('long').value),
                    bucketLimits:by('buckets').value.split(',').map(value=>Number(value.trim()))});
            }catch(error){message(error);}
        });
        by('default-policy').addEventListener('click',()=>tryApply({...state,policy:null,longThreshold:60,bucketLimits:defaultBuckets,includeTentative:data.IncludeTentative}));
    }

    function initialize(change) {
        try { data=publish(JSON.parse(by('projection').textContent)); }
        catch { by('coverage').textContent='Projeção analítica indisponível. Consulte abaixo o histórico e as fronteiras de captura.';return; }
        notify=change;
        map=new Map(data.Days.map(day=>[day.Day,day]));
        by('anchor').min=data.Days[0].Day;
        by('anchor').max=data.Days.at(-1).Day;
        by('window').textContent='Publicação de '+date(data.Days[0].Day)+' até antes de '+date(plus(data.Days.at(-1).Day,1))+' · São Paulo.';
        for(const [key,values] of Object.entries(domains)){
            const select=element('select');
            select.id='agenda-filter-'+key.toLowerCase();
            select.append(option('','Todos'),...values.map(value=>option(value,label(value))));
            select.addEventListener('change',()=>tryApply({...state,filters:{...state.filters,[key]:select.value}}));
            controls.set(key,select);
            by('filters').append(container('label','field',element('span',null,names[key]),select));
            if(key!=='Surface')by('dimension').append(option(key,names[key]));
        }
        bind();
        apply(defaults(),false);
    }

    function restore(saved) {
        if(!data||!saved)return;
        try { apply(saved,false); }catch { apply(defaults(),false); }
    }

    return Object.freeze({initialize,restore,capture:()=>state});
})();
