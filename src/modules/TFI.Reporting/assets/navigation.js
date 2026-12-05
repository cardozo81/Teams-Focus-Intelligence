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
const channelExtension=typeof tfiChannelExtension==='undefined'?null:tfiChannelExtension;
const menuGroups=channelExtension?[
    ['Visão executiva',['exec']],
    ['Comunicação',['analysis','outlook','groups','attention','history']],
    ['Agenda',['calendar']],
    ['Confiabilidade',['quality','complementary-ai','ai']],
    ['Configurações',['ops']],
    ['Evolução e aceite',['future','accept']]
]:[['',views.map(view=>view[0])]];
if(channelExtension){
    views.push(...channelExtension.views);
    const title=(page,labels)=>views.find(view=>view[0]===page).splice(2,3,...labels);
    title('exec',['Panorama','Visão executiva do TFI','Acompanhe a comunicação, a ocupação observada e o estado das evidências neste laboratório.']);
    title('ops',['Operação e preferências','Operação e configurações','Consulte o estado do relatório e ajuste as preferências de visualização disponíveis.']);
    title('quality',['Qualidade e governança','Qualidade do processamento','Confira a cobertura, as lacunas e as contagens da análise determinística de mensagens do Teams.']);
    views.find(view=>view[0]==='ai')[2]='IA no Teams';
    views.find(view=>view[0]==='ai')[3]='IA nas mensagens do Teams';
    views.find(view=>view[0]==='ai')[4]='Consulte o estado de avaliação associado à análise de mensagens do Teams.';
}
const globalPages = new Set(['ops','quality','ai','future','accept']);
const panels = {exec:executive,analysis,groups,attention:attentionView,history:historyView,ops,quality,ai,future,accept};

function render() {
    const current = views.find(view=>view[0]===state.page) ?? views[0];
    byId('crumb').textContent = current[2];
    byId('title').textContent = current[3];
    byId('subtitle').textContent = current[4];
    const channelView=channelExtension?.has(state.page)??false;
    byId('eyebrow').textContent = channelView?'':channelExtension&&state.page==='exec'?'INTELIGÊNCIA MULTICANAL':
        globalPages.has(state.page)?'CONFIABILIDADE E EVOLUÇÃO':'INTELIGÊNCIA DE COMUNICAÇÃO CORPORATIVA';
    for (const item of byId('nav').children) {
        if(!item.dataset.page)continue;
        const active = item.dataset.page===current[0];
        item.classList.toggle('active',active);
        if (active) item.setAttribute('aria-current','page'); else item.removeAttribute('aria-current');
    }
    if(channelExtension){
        channelExtension.show(state.page);
        channelExtension.rememberTeams();
        for(const id of ['view','banner','teams-channelbar'])byId(id).hidden=channelView;
        byId('shell').classList.toggle('channel-view',channelView);
        if(channelView){byId('filters').hidden=true;return;}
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
    const informational=channelExtension&&(state.page==='future'||state.page==='accept');
    byId('view').replaceChildren(model.State==='Unavailable'&&!informational ? unavailable('A consulta não produziu um snapshot consistente.') :
        !global && !periodValid() ? unavailable(days.length?'Escolha um intervalo válido.':'Nenhuma janela analítica materializada.') :
        !global && !byId('cfg').value && availablePartitions().length>1 ? partitionView() : panels[state.page]());
}
function navigate(page, focus) {
    if (!Object.hasOwn(panels,page) && !channelExtension?.has(page)) page='exec';
    state.page=page;
    if(channelExtension)channelExtension.selectTeamsBasis(page);
    else if (page!=='history') state.basis='history';
    if(channelExtension)channelExtension.save(page);
    else if (location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);
    render();
    if(focus||!channelExtension)window.scrollTo(0,0);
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
for(const [group,pages] of menuGroups){
    const entries=pages.map(page=>views.find(view=>view[0]===page)).filter(Boolean);
    if(!entries.length)continue;
    if(group)byId('nav').append(element('div','navlabel',group));
    for(const [page,icon,label] of entries){
        const item=action('',()=>navigate(page,true),'nav');
        const glyph=element('span','ico',icon);
        glyph.setAttribute('aria-hidden','true');
        item.append(glyph,element('span','navtext',label));
        item.setAttribute('aria-label',label);
        item.title=label;
        item.dataset.page=page;
        if(channelExtension?.has(page))item.dataset.channel=page==='complementary-ai'?'ai':page;
        byId('nav').append(item);
    }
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
    channelExtension?.rememberTeams();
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
window.addEventListener('hashchange',()=>navigate(channelExtension?channelExtension.restore():location.hash.slice(1),false));
byId('asof').textContent=stamp(model.SnapshotUtc);
byId('instance').textContent=model.Origin?'Instância '+model.Origin.Instance+' · '+model.Origin.Adapter:'Origem indisponível';
reset();
const startPage=channelExtension?channelExtension.restore():location.hash.slice(1);
if(channelExtension){
    channelExtension.initialize();
    channelExtension.restoreTeams();
    syncNavigationControl();
}
navigate(startPage||'exec',false);
