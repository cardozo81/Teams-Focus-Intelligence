'use strict';

const model = JSON.parse(document.getElementById('model').textContent);
const byId = id => document.getElementById(id);
const fieldNames = {type: 'Subtipo Teams', group: 'Grupo', direction: 'Direção', cat: 'Categoria', pri: 'Prioridade', cfg: 'Configuração'};
const primaryCategories = [
    ['OperationalDemand', 'Demanda operacional', 'DEMAND_COUNT', '#466a9b'],
    ['ExclusiveGreeting', 'Saudação exclusiva', 'GREETING_COUNT', '#397d70'],
    ['ExclusiveThanks', 'Agradecimento exclusivo', null, '#7866a4'],
    ['ExclusiveFarewell', 'Despedida exclusiva', null, '#a36b24'],
    ['SimpleAcknowledgment', 'Confirmação simples', null, '#ac4e51'],
    ['Informational', 'Informativa', null, '#247f9d'],
    ['Mixed', 'Conteúdo misto', null, '#856a42'],
    ['Social', 'Social', null, '#607e42'],
    ['NonWork', 'Escopo pessoal declarado', null, '#896e87'],
    ['Inconclusive', 'Inconclusiva', 'INCONCLUSIVE_COUNT', '#8894a4']
];
const priorities = ['P0', 'P1', 'P2', 'P3', 'P4', 'PX'];
const types = [['DIRECT_COUNT', 'Direta'], ['GROUP_COUNT', 'Grupo'], ['CHANNEL_COUNT', 'Canal'], ['CONVERSATION_UNKNOWN_COUNT', 'Desconhecido']];
const directions = [['RECEIVED_COUNT', 'Recebida'], ['SENT_COUNT', 'Enviada'], ['DIRECTION_UNKNOWN_COUNT', 'Desconhecida']];
const attention = [['ALERT', 'Alertar'], ['DEFER', 'Adiar'], ['SUPPRESS', 'Suprimir'], ['INCONCLUSIVE', 'Inconclusiva']];
const palette = ['#466a9b', '#397d70', '#7866a4', '#a36b24', '#ac4e51', '#8894a4'];
const number = new Intl.NumberFormat('pt-BR');
const percent = new Intl.NumberFormat('pt-BR', {style: 'percent', maximumFractionDigits: 1});
const clock = new Intl.DateTimeFormat('pt-BR', {timeZone: 'America/Sao_Paulo', day: '2-digit', month: '2-digit',
    year: 'numeric', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23'});
const rows = model.Rows ?? [];
const detail = model.Detail ?? [];
const classificationVersions = new Map((model.ClassificationVersions ?? []).map(v=>[v.Configuration,v.ClassificationVersion]));
const h3Categories = new Set(['Informational','Mixed','Social','NonWork']);
const hasH3 = Array.from(classificationVersions.values()).includes('1.3') || detail.some(row=>h3Categories.has(row.Category));
const hasH1 = hasH3 || Array.from(classificationVersions.values()).some(v=>v==='1.1'||v==='1.2') || detail.some(row=>primaryCategories.some(c=>c[2]===null && c[0]===row.Category));
const categories = primaryCategories.filter(c=>(hasH1 || c[2]!==null) && (hasH3 || !h3Categories.has(c[0])));
const configurations = Array.from(new Set(rows.map(row=>row.Configuration).filter(Boolean))).sort();
const configurationLabel = id => (classificationVersions.get(id) ? 'Método '+classificationVersions.get(id) : 'Método não identificado')+' · '+id.slice(0,16)+'…'+id.slice(-8);
const catalog = new Map((model.Catalog ?? []).map(item => [item.Metric, item]));
const days = Array.from(new Set(rows.map(row => row.Day))).sort();
const groupIds = Array.from(new Set(detail.map(row => row.Group).filter(Boolean))).sort();
const state = {page: 'exec', basis: 'history', preset: '', checked: new Set(), groupDetail: null};
const statuses = {Unknown: 'Desconhecido', Unavailable: 'Indisponível', NotApplicable: 'Não aplicável', Incompatible: 'Recorte indisponível'};
const bodyStatus = {Available:'Disponível', Unknown:'Desconhecida', Unavailable:'Indisponível', Known:'Conhecida na fonte', Partial:'Parcial'};

function element(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined && text !== null) node.textContent = text;
    return node;
}
function container(tag, className, ...children) {
    const node = element(tag, className);
    for (const item of children) if (item !== null && item !== undefined) node.append(item);
    return node;
}
function action(label, callback, className) {
    const button = element('button', className, label);
    button.type = 'button';
    button.addEventListener('click', callback);
    return button;
}
function badge(label, tone) { return element('span', 'badge' + (tone ? ' ' + tone : ''), label); }
function note(text) { return element('p', 'note', text); }
function section(title, caption) { return container('div', 'section', element('h2', null, title), element('span', null, caption)); }
function panel(title, description, ...children) {
    const head = container('div', 'charthead', container('div', null, element('h2', null, title), element('p', null, description)));
    return container('section', 'card', head, ...children);
}
function statusList(items) {
    const node = element('div', 'statuslist');
    for (const [label, value] of items) node.append(container('div', null, element('span', null, label), container('b', null, value)));
    return node;
}
function insight(title, content, icon) {
    return container('div', 'insight', element('div', 'tag', icon),
        container('div', null, element('strong', null, title), element('p', null, content)));
}
function unavailable(reason) { return element('div', 'empty', reason || 'Nenhuma linha materializada no recorte.'); }
function date(day) { return day ? day.slice(8, 10) + '/' + day.slice(5, 7) + '/' + day.slice(0, 4) : '—'; }
function stamp(utc) { return utc ? clock.format(new Date(utc)).replace(', ', ' ') : 'Desconhecido'; }
function numeric(value) { return value === null || value === undefined ? '—' : number.format(value); }
function monitorValue(value, unit) {
    return typeof value==='number' && Number.isFinite(value) && value>=0 ?
        new Intl.NumberFormat('pt-BR',{maximumFractionDigits:2}).format(value)+(unit?' '+unit:'') : 'Indisponível';
}
function groupLabel(id) { return id.length > 24 ? 'Grupo · ' + id.slice(-13) : id; }

function periodValid() {
    const low = byId('start').value;
    const high = byId('end').value;
    return Boolean(low && high && low <= high);
}
function rangeRows(source, configurationOverride) {
    const configuration = configurationOverride ?? (byId('cfg')?.value || '');
    return source.filter(row => periodValid() && row.Day >= byId('start').value && row.Day <= byId('end').value && (!configuration || row.Configuration===configuration));
}
function versionKey(row) {
    return [row.Metric, row.MetricVersion, row.Scope, row.Unit, row.Basis, row.Zone,
        row.Configuration, row.Policy, row.Profile, row.Catalog].join('|');
}
function measure(records) {
    const first = records[0];
    if (!first) return {status:'Unavailable', value:null};
    if (records.some(row => versionKey(row) !== versionKey(first))) return {status:'Incompatible', value:null};
    for (const status of ['Unknown', 'Unavailable']) {
        if (records.some(row => row.Status === status)) return {status, value:null};
    }
    const sum = field => records.reduce((total, row) => total + (row[field] ?? 0), 0);
    const numerator = sum('Numerator');
    const denominator = sum('Denominator');
    if (first.Unit === 'Ratio' && denominator === 0) return {status:'NotApplicable', value:null};
    return {status:'Observed', value:first.Unit === 'Ratio' ? numerator / denominator : numerator,
        count:sum('Population'), numerator, denominator:first.Unit === 'Ratio' ? denominator : null};
}
function filtered(code, day, selectedGroup, configurationOverride) {
    const type = byId('type').value;
    const direction = byId('direction').value;
    const category = byId('cat').value;
    const priority = byId('pri').value;
    const group = selectedGroup ?? byId('group').value;
    const joints = Boolean(category || priority || group);
    if ((type && direction) || ((type || direction) && joints)) return {status:'Incompatible', value:null};
    if (type || direction) {
        const allowedCode = (state.basis === 'stock' ? 'CURRENT_' : '') + (type || direction);
        if (code !== allowedCode) return {status:'Incompatible', value:null};
    }
    const selected = rangeRows(joints ? detail : rows, configurationOverride).filter(row => row.Metric === code && (!day || row.Day === day) &&
        (!category || row.Category === category) && (!priority || row.Priority === priority) &&
        (!group || row.Group === group));
    return measure(selected);
}
// A barreira de versão continua intacta. Partições usam a mesma função de recorte.
function availablePartitions() {
    return Array.from(new Set(rangeRows(rows).map(row=>row.Configuration).filter(Boolean))).sort();
}
function partitionStatistics() {
    const code=prefix()+'CLASSIFIED_COUNT';
    return availablePartitions().map(id=>({
        id, total:filtered(code,null,undefined,id), demand:filtered(prefix()+'DEMAND_COUNT',null,undefined,id),
        alert:filtered(prefix()+'ATTENTION_ALERT_SIM_COUNT',null,undefined,id),
        groups:groupStatistics(id)
    }));
}
function groupPreference(id) {
    if (!model.Followup) return 'Indisponível';
    const item=(model.Followup.Groups??[]).find(g=>g.Group===id);
    return item?.Preference==='Follow'?'Acompanhar':item?.Preference==='DoNotFollow'?'Não acompanhar':'Não declarada';
}
function groupStatistics(configurationOverride) {
    const code=prefix()+'CLASSIFIED_COUNT';
    const group=byId('group').value, category=byId('cat').value, priority=byId('pri').value;
    const eligible=rangeRows(detail,configurationOverride).filter(row=>row.Metric===code && row.Group &&
        (!group||row.Group===group)&&(!category||row.Category===category)&&(!priority||row.Priority===priority));
    return Array.from(new Set(eligible.map(row=>row.Group))).sort().map(id=>({
        id, preference:groupPreference(id), volume:filtered(code,null,id,configurationOverride),
        demand:filtered(prefix()+'DEMAND_COUNT',null,id,configurationOverride),
        priority:filtered(prefix()+'PRIORITY_P1_COUNT',null,id,configurationOverride),
        mention:filtered(prefix()+'FORMAL_MENTION_COUNT',null,id,configurationOverride),
        relevance:filtered(prefix()+'RELEVANT_SUBJECT_SIGNAL_COUNT',null,id,configurationOverride),
        alert:filtered(prefix()+'ATTENTION_ALERT_SIM_COUNT',null,id,configurationOverride),
        received:filtered((state.basis==='stock'?'CURRENT_':'')+'RECEIVED_COUNT',null,id,configurationOverride),
        sent:filtered((state.basis==='stock'?'CURRENT_':'')+'SENT_COUNT',null,id,configurationOverride)
    }));
}
function visibleDays() { return days.filter(day => periodValid() && day >= byId('start').value && day <= byId('end').value); }
function prefix() { return state.basis === 'stock' ? 'CURRENT_' : 'REV_'; }
function shown(value, isRatio) {
    return value.status === 'Observed' ? (isRatio ? percent.format(value.value) : numeric(value.value)) : statuses[value.status];
}
function metricCard(label, code, tone, description, population) {
    const value = filtered(code);
    const ratio = catalog.get(code)?.Unit === 'Ratio';
    const text = shown(value, ratio);
    const card = container('div', 'card kpi', element('div', 'label', label),
        element('div', 'value' + (value.status !== 'Observed' ? ' unavailable' : ''), text),
        element('div', 'sub', description || catalog.get(code)?.Label || ''),
        element('div', 'metric', value.status !== 'Observed' ? 'Confira o recorte e a disponibilidade' :
            ratio ? numeric(value.numerator) + ' / ' + numeric(value.denominator) :
                population?.status === 'Observed' ? numeric(value.value) + ' de ' + numeric(population.value) :
                    numeric(value.count) + ' na população do indicador'));
    card.dataset.metric = code;
    card.dataset.status = value.status;
    card.dataset.tone = tone;
    if (value.status === 'Observed') card.dataset.value = String(value.value);
    return card;
}
function infoCard(label, text, description, tone = 'gray') {
    const card = container('div', 'card kpi', element('div', 'label', label),
        element('div', 'value' + (String(text).length > 11 ? ' unavailable' : ''), text), element('div', 'sub', description));
    card.dataset.tone = tone;
    return card;
}
function table(headers, records, accessibleName = 'Tabela ordenável') {
    const head = element('tr');
    const body = element('tbody');
    let current = -1;
    let descending = false;
    function display(items) {
        body.replaceChildren();
        if (!items.length) {
            const cell = element('td', null, 'Nenhum registro no recorte.');
            cell.colSpan = headers.length;
            body.append(container('tr', null, cell));
            return;
        }
        for (const record of items) {
            const tr = element('tr');
            for (const cell of record) {
                const td = element('td');
                if (cell?.node instanceof Node) td.append(cell.node);
                else td.textContent = cell === null || cell === undefined ? '—' : cell;
                tr.append(td);
            }
            body.append(tr);
        }
    }
    function compare(a, b, index) {
        const left = a[index]?.sort ?? a[index] ?? '';
        const right = b[index]?.sort ?? b[index] ?? '';
        return (typeof left === 'number' && typeof right === 'number' ? left - right :
            String(left).localeCompare(String(right), 'pt-BR', {numeric:true})) * (descending ? -1 : 1);
    }
    headers.forEach((label, index) => {
        const th = element('th');
        th.scope = 'col';
        th.append(action(label, () => {
            descending = current === index && !descending;
            current = index;
            for (const other of head.children) other.removeAttribute('aria-sort');
            th.setAttribute('aria-sort', descending ? 'descending' : 'ascending');
            display([...records].sort((a,b) => compare(a,b,index)));
        }));
        head.append(th);
    });
    display(records);
    const wrapped = container('div', 'tablewrap', container('table', null, container('thead', null, head), body));
    wrapped.tabIndex = 0;
    wrapped.setAttribute('role', 'region');
    wrapped.setAttribute('aria-label', accessibleName);
    return wrapped;
}
function tableValue(value, ratio = false) { return {node: element('span', null, shown(value, ratio)), sort: value.value ?? ''}; }
function selectFilter(field, value) {
    const pick = byId(field);
    pick.value = pick.value === value ? '' : value;
    state.groupDetail = null;
    render();
    pick.focus();
}
function selectDay(day) {
    byId('start').value = day;
    byId('end').value = day;
    state.preset = '';
    render();
    byId('start').focus();
}
function svg(tag, attributes) {
    const node = document.createElementNS('http://www.w3.org/2000/svg', tag);
    for (const [key, value] of Object.entries(attributes)) node.setAttribute(key,value);
    return node;
}
function svgText(text, attributes) {
    const node = svg('text', attributes);
    node.textContent = text;
    return node;
}
function chartPoint(attributes, label, onChoose) {
    const dot = svg('circle', {...attributes, tabindex:0, role:'button', 'aria-label':label});
    const tooltip = svg('title', {});
    tooltip.textContent = label;
    dot.append(tooltip);
    dot.addEventListener('click', onChoose);
    dot.addEventListener('keydown', event => {
        if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); onChoose(); }
    });
    return dot;
}
function legend(labels) {
    return container('div', 'legend', ...labels.map(([label,color]) => {
        const marker = element('i','key');
        marker.style.backgroundColor = color;
        return container('span', null, marker, label);
    }));
}
// Escala por dia civil: UTC serve apenas para aritmética de datas, não como fuso de exibição.
function calendarAxis(low, high) {
    const span = Math.round((Date.parse(high+'T00:00:00Z')-Date.parse(low+'T00:00:00Z'))/86400000);
    const count = Math.min(span,span >= 365 ? 4 : 6);
    const ticks = count === 0 ? [low] : Array.from({length:count+1},(_,i)=>addDay(low,Math.round(span*i/count)));
    return {ticks, showYear:low.slice(0,4)!==high.slice(0,4),
        position:day=>span===0?0.5:(Date.parse(day+'T00:00:00Z')-Date.parse(low+'T00:00:00Z'))/(span*86400000)};
}
function periodNotice(availableDays, low, high, synthetic) {
    if (!low || !high || low>high) return '';
    if (availableDays.some(day=>day>=low && day<=high)) return '';
    const prefix = synthetic?'Sem dados sintéticos no período. ':'Sem observações materializadas no período. ';
    return prefix+(availableDays.length?'Período disponível: '+date(availableDays[0])+' a '+date(availableDays[availableDays.length-1])+'. Use Período disponível para ajustar as datas. ':'Nenhuma janela analítica materializada. ')+
        'Ausência de dados não significa zero mensagens.';
}
function seriesChart() {
    const selected = visibleDays();
    const indicators = [[prefix()+'CLASSIFIED_COUNT', 'Classificações'], [prefix()+'DEMAND_COUNT', 'Demandas operacionais']];
    const measurements = indicators.map(([code]) => selected.map(day => filtered(code,day)));
    const series = measurements.map(values => values.map(value => value.value));
    const available = series.flat().filter(value => value !== null);
    if (!available.length) return unavailable('A série está indisponível no recorte.');
    const scope = rangeRows(rows).filter(row => row.Metric === indicators[0][0]);
    if (new Set(scope.map(versionKey)).size > 1) return unavailable('Versões e métodos precisam ser compatíveis para formar a série.');
    const maximum = Math.max(4, Math.ceil(Math.max(...available) / 4) * 4);
    const drawing = svg('svg', {class:'chart',viewBox:'0 0 690 205',role:'group','aria-label':'Evolução diária'});
    const axis = calendarAxis(byId('start').value,byId('end').value);
    const x = i => 45 + 620 * axis.position(selected[i]);
    const y = v => 18 + 146 * (1-v/maximum);
    for (const step of [0,1,2,3,4]) {
        const value = maximum*step/4;
        drawing.append(svg('line',{x1:45,x2:678,y1:y(value),y2:y(value),stroke:'#e4e9ee'}),
            svgText(numeric(value),{x:38,y:y(value)+4,'text-anchor':'end'}));
    }
    series.forEach((values,k) => values.forEach((value,i) => {
        if (value === null) return;
        if (i > 0 && values[i-1] !== null && addDay(selected[i-1],1) === selected[i]) {
            drawing.append(svg('line',{x1:x(i-1),x2:x(i),y1:y(values[i-1]),y2:y(value),stroke:palette[k],'stroke-width':2.6,
                'stroke-dasharray':k===1?'6 4':'none'}));
        }
        drawing.append(chartPoint({cx:x(i),cy:y(value),r:4,fill:palette[k]},
            date(selected[i])+' · '+indicators[k][1]+': '+numeric(value), () => selectDay(selected[i])));
    }));
    axis.ticks.forEach((day,i) => {
        const anchor = axis.ticks.length===1?'middle':i===0?'start':i===axis.ticks.length-1?'end':'middle';
        drawing.append(svgText(axis.showYear?date(day):date(day).slice(0,5),{x:45+620*axis.position(day),y:195,'text-anchor':anchor}));
    });
    const alternative = container('details','chart-data',element('summary',null,'Dados da série (tabela)'),
        table(['Dia',...indicators.map(entry=>entry[1])],selected.map((day,i)=>[
            {node:action(date(day),()=>selectDay(day)),sort:day},...measurements.map(values=>tableValue(values[i]))
        ]),'Dados da evolução diária'));
    return container('div',null,drawing,legend(indicators.map((entry,i) => [entry[1]+(i===1?' (tracejado)':''),palette[i]])),
        note('Eixo em dias civis do período selecionado; dias sem medição ficam sem ponto. Selecione um ponto para abrir o dia.'),alternative);
}
function primaryComposition(day) {
    const code=prefix()+'CLASSIFIED_COUNT';
    const total=filtered(code,day);
    if (total.status!=='Observed' || total.value<=0) return {total,values:null};
    const category=byId('cat').value, priority=byId('pri').value, group=byId('group').value;
    const selected=rangeRows(detail).filter(row=>row.Metric===code && (!day || row.Day===day) && (!category || row.Category===category) && (!priority || row.Priority===priority) && (!group || row.Group===group));
    const combined=measure(selected);
    if (combined.status!=='Observed' || combined.value!==total.value || selected.some(row=>!primaryCategories.some(c=>c[0]===row.Category))) return {total,values:null};
    const version=classificationVersions.get(byId('cfg')?.value || '');
    const display=hasH3 && ['1.0','1.1','1.2'].includes(version) ? categories.filter(c=>!h3Categories.has(c[0]) && (version!=='1.0' || c[2]!==null)) : categories;
    const values=display.map(([key])=>selected.filter(row=>row.Category===key).reduce((n,row)=>n+row.Numerator,0));
    return {total,categories:display,values:values.reduce((a,b)=>a+b,0)===total.value?values:null};
}
function ringChart() {
    const composition=primaryComposition();
    const total=composition.total;
    if (total.status !== 'Observed' || total.value <= 0) return unavailable('Composição sem denominador observado.');
    let offset = 0;
    const values = composition.values;
    if (!values) return unavailable('Composição incompatível com o total do recorte.');
    const ring = container('div','ring',container('div','ringtext',numeric(total.value),element('small',null,'classificações')));
    const stops = values.map((v,i) => {
        const begin = offset;
        offset += v/total.value*100;
        return composition.categories[i][3]+' '+begin+'% '+offset+'%';
    });
    ring.style.backgroundImage = 'conic-gradient('+stops.join(',')+')';
    ring.setAttribute('role','img');
    ring.setAttribute('aria-label','Composição das '+numeric(total.value)+' classificações');
    const links = composition.categories.map(([key,label,,color], i) => {
        const link = action('', () => selectFilter('cat',key));
        const marker = element('i');
        marker.style.backgroundColor = color;
        link.append(container('span',null,marker,label),element('b',null,numeric(values[i])+' · '+percent.format(values[i]/total.value)));
        link.title = numeric(values[i])+' de '+numeric(total.value);
        return link;
    });
    return container('div',null,container('div','ringlayout',ring,container('div','ringlegend',...links)),
        note('Cada percentual usa o total de classificações no recorte compatível. Categorias são exclusivas; sinais lexicais são independentes. Selecione uma categoria na legenda.'));
}
function bars(items, field) {
    const maximum = Math.max(1,...items.map(i => i[1].value ?? 0));
    return container('div',null,...items.map(([label,result,key], index) => {
        const fill = element('div','barfill');
        fill.style.width = (result.value ?? 0) * 100 / maximum+'%';
        fill.style.backgroundColor = palette[index % palette.length];
        const track=container('div','bartrack',fill);
        track.title=shown(result);
        return container('div','barrow',action(label,() => selectFilter(field,key)),track,element('b',null,shown(result)));
    }));
}
function addDay(day, count) {
    const instant = new Date(day+'T00:00:00Z');
    instant.setUTCDate(instant.getUTCDate()+count);
    return instant.toISOString().slice(0,10);
}
function snapshotDay() {
    const parts = clock.formatToParts(new Date(model.SnapshotUtc));
    const part = type => parts.find(p => p.type === type).value;
    return [part('year'),part('month'),part('day')].join('-');
}
