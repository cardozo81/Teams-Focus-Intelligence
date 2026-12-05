const views = [
    ['exec','▦','Visão executiva','Panorama de atenção e comunicação','Volume, composição e tendências da comunicação observada.'],
    ['analysis','▥','Análise detalhada','Investigar padrões de comunicação','Explore as dimensões disponíveis e os denominadores de cada recorte.'],
    ['groups','◉','Grupos e canais','Acompanhamento de grupos e canais','Atividade e demanda de grupos com identidade conhecida.'],
    ['attention','◆','Atenção e alertas','Decisões de atenção','Decisões dos motores e intenções de alerta simuladas.'],
    ['history','◷','Histórico e períodos','Histórico de indicadores','Janelas civis, revisões históricas e estoque vigente.'],
    ['ops','⚙','Operação','Estado operacional','Origem, atualização e fronteiras do snapshot.'],
    ['quality','✓','Qualidade e governança','Integridade e governança','Reconciliação por unidade, cobertura e lacunas.'],
    ['ai','✦','IA e confiabilidade','IA e confiabilidade','Disponibilidade e avaliação da camada opcional.'],
    ['future','↗','Evoluções previstas','Evoluções previstas','Ampliações condicionadas à autorização do responsável.'],
    ['accept','☑','Validação e aceite','Checklist de validação','Registre nesta sessão os itens que você examinou.']
];
const globalPages = new Set(['ops','quality','ai','future','accept']);
const panels = {exec:executive,analysis,groups,attention:attentionView,history:historyView,ops,quality,ai,future,accept};

function render() {
    const current = views.find(view=>view[0]===state.page) ?? views[0];
    byId('crumb').textContent = current[2];
    byId('title').textContent = current[3];
    byId('subtitle').textContent = current[4];
    byId('eyebrow').textContent = globalPages.has(state.page)?'CONFIABILIDADE E EVOLUÇÃO':'INTELIGÊNCIA DE COMUNICAÇÃO CORPORATIVA';
    for (const item of byId('nav').children) {
        const active = item.dataset.page===current[0];
        item.classList.toggle('active',active);
        if (active) item.setAttribute('aria-current','page'); else item.removeAttribute('aria-current');
    }
    for (const item of byId('presets').querySelectorAll('button')) {
        const active = item.dataset.preset===state.preset;
        item.classList.toggle('active',active);
        item.setAttribute('aria-pressed',String(active));
    }
    const global = globalPages.has(state.page);
    byId('filters').hidden = global || model.State==='Unavailable';
    const selections = Object.keys(fieldNames).filter(k=>byId(k).value).map(k=>byId(k).selectedOptions[0].text);
    byId('scope').textContent = periodValid() ? date(byId('start').value)+' – '+date(byId('end').value)+' · '+
        (selections.join(' / ') || 'Todos os recortes') : 'Sem período disponível';
    const backlog = model.Frontier?.Backlog;
    let banner;
    if (model.State==='Unavailable') banner='Snapshot indisponível. Gere uma nova versão após a estabilização da fronteira.';
    else if (global) banner='Indicadores de instância na fronteira analítica, independentes dos filtros.';
    else if (!periodValid() && days.length) banner='Intervalo inválido. Confira as datas ou limpe o filtro.';
    else {
        banner=(backlog ? numeric(backlog)+' observações aguardam projeção. ' : '')+
            (model.Quality?.Availability==='Unavailable'?'Fonte indisponível no último estado. ':'')+
            'Cobertura independente desconhecida. '+(state.basis==='stock'?'Estoque vigente.':'Histórico de revisões.');
        const missing=periodNotice(days,byId('start').value,byId('end').value,model.Origin?.Mode==='Synthetic');
        if (missing) banner=missing+' '+banner;
        if (model.Origin?.Mode==='Synthetic') banner+=' Demonstração: mensagens reais do Teams não são coletadas.';
        if (!byId('cfg').value && availablePartitions().length>1) banner+=' Todos: indicadores separados por configuração; selecione uma para investigar.';
        if (byId('type').value || byId('direction').value) banner+=' Subtipo e direção só se aplicam às marginais correspondentes.';
    }
    byId('banner').textContent=banner;
    byId('view').replaceChildren(model.State==='Unavailable' ? unavailable('A consulta não produziu um snapshot consistente.') :
        !global && !periodValid() ? unavailable(days.length?'Escolha um intervalo válido.':'Nenhuma janela analítica materializada.') :
        !global && !byId('cfg').value && availablePartitions().length>1 ? partitionView() : panels[state.page]());
}
function navigate(page, focus) {
    if (!Object.hasOwn(panels,page)) page='exec';
    state.page=page;
    if (page!=='history') state.basis='history';
    if (location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);
    render();
    window.scrollTo(0,0);
    if (focus) byId('title').focus();
}
function options(id, choices) {
    const select=byId(id);
    for (const [key,label] of [['','Todos'],...choices]) {
        const option=element('option',null,label);
        option.value=key;
        select.append(option);
    }
    select.addEventListener('change',()=>{state.groupDetail=null;render();});
}
function reset() {
    byId('start').value=days[0]??'';
    byId('end').value=days[days.length-1]??'';
    for (const id of Object.keys(fieldNames)) byId(id).value='';
    state.preset='';
    state.groupDetail=null;
    render();
}
function setPreset(name) {
    if (name==='available') {
        byId('start').value=days[0]??'';
        byId('end').value=days[days.length-1]??'';
        state.preset=name;
        render();
        return;
    }
    const today=snapshotDay();
    let start=today;
    let end=today;
    if (name==='yesterday') start=end=addDay(today,-1);
    if (name==='7' || name==='30') start=addDay(today,1-Number(name));
    if (name==='week') start=addDay(today,-((new Date(today+'T00:00:00Z').getUTCDay()+6)%7));
    if (name==='month') start=today.slice(0,7)+'-01';
    byId('start').value=start;
    byId('end').value=end;
    state.preset=name;
    render();
}
for (const [page,icon,label] of views) {
    const item=action('',()=>navigate(page,true),'nav');
    const glyph=element('span','ico',icon);
    glyph.setAttribute('aria-hidden','true');
    item.append(glyph,element('span','navtext',label));
    item.setAttribute('aria-label',label);
    item.title=label;
    item.dataset.page=page;
    byId('nav').append(item);
}
// Em larguras compactas a barra vira navegação horizontal com rótulos completos.
const compactNavigation=window.matchMedia('(max-width: 920px)');
function syncNavigationControl() {
    const collapsed=byId('shell').classList.contains('collapsed');
    byId('collapse').hidden=compactNavigation.matches;
    byId('collapse').setAttribute('aria-expanded',String(compactNavigation.matches || !collapsed));
    byId('collapse').querySelector('.navtext').textContent=collapsed?'Expandir menu':'Recolher menu';
}
byId('collapse').addEventListener('click',()=>{
    byId('shell').classList.toggle('collapsed');
    syncNavigationControl();
});
compactNavigation.addEventListener('change',syncNavigationControl);
syncNavigationControl();
options('type',types);
options('direction',directions);
options('group',groupIds.map(id=>[id,groupLabel(id)]));
options('cat',categories.map(([id,label])=>[id,label]));
options('cfg',configurations.map(id=>[id,configurationLabel(id)]));
options('pri',priorities.map(id=>[id,id]));
for (const key of ['start','end']) byId(key).addEventListener('change',()=>{state.preset='';render();});
byId('reset').addEventListener('click',reset);
for (const item of byId('presets').querySelectorAll('button')) item.addEventListener('click',()=>setPreset(item.dataset.preset));
document.querySelector('.skip').addEventListener('click',event=>{event.preventDefault();byId('content').focus();});
window.addEventListener('hashchange',()=>navigate(location.hash.slice(1),false));
byId('asof').textContent=stamp(model.SnapshotUtc);
byId('instance').textContent=model.Origin?'Instância '+model.Origin.Instance+' · '+model.Origin.Adapter:'Origem indisponível';
reset();
navigate(location.hash.slice(1)||'exec',false);
