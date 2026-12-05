// M8D: navegação local, sem fetch, servidor, armazenamento persistente ou relaxamento da CSP.
(function () {
    const seconds = model.RefreshSeconds;
    if (!Number.isInteger(seconds) || seconds < 5 || seconds > 600 || location.protocol !== 'file:') return;
    const keys = Object.keys(fieldNames);
    const presets = new Set(['available','today','yesterday','7','30','week','month']);
    const validDay = value => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value);
    const validGroup = value => typeof value === 'string' && /^[A-Za-z0-9_.:-]{1,160}$/.test(value);
    let paused = false;
    let blocked = false;
    let timer;
    const controls = element('div');
    const status = element('p','small-note');
    status.id = 'tfi-refresh-status';
    status.setAttribute('role','status');
    const pause = action('Pausar atualização',() => {
        paused = !paused;
        syncControls();
        schedule();
    });
    pause.id = 'tfi-refresh-pause';
    const now = action('Atualizar agora',() => refresh(true));
    now.id = 'tfi-refresh-now';
    pause.type = now.type = 'button';
    controls.append(status,pause,now);
    byId('asof').parentElement.append(controls);

    function capture() {
        const filters = {};
        for (const key of keys) filters[key] = byId(key).value;
        return {schema:'TFI.Refresh/1.0',page:state.page,basis:state.basis,preset:state.preset,
            start:byId('start').value,end:byId('end').value,filters,
            groupDetail:state.groupDetail,collapsed:byId('shell').classList.contains('collapsed'),
            checked:Array.from(state.checked),paused,
            scroll:Math.max(0,Math.min(1000000,Math.round(window.scrollY))),
            focus:document.activeElement?.id || ''};
    }
    function restore(saved) {
        if (!saved || saved.schema !== 'TFI.Refresh/1.0' || !Object.hasOwn(panels,saved.page)) return;
        paused = saved.paused === true;
        navigate(saved.page,false);
        if (saved.basis === 'stock' && !globalPages.has(saved.page)) state.basis = 'stock';
        for (const key of keys) {
            const value = saved.filters?.[key];
            if (typeof value !== 'string' || !value) continue;
            const select = byId(key);
            if (!Array.from(select.options).some(option=>option.value===value)) {
                // Grupo desaparecido não deve virar Todos: manter recorte sem dados.
                if (!['group','cfg','cat'].includes(key) || !validGroup(value)) continue;
                const option = element('option',null,(key==='group'?'Grupo':key==='cfg'?'Configuração':'Categoria')+' sem dados no snapshot atual');
                option.value = value;
                option.disabled = true;
                select.append(option);
            }
            select.value = value;
        }
        if (presets.has(saved.preset) && model.SnapshotUtc) {
            setPreset(saved.preset);
        } else {
            if (validDay(saved.start)) byId('start').value = saved.start;
            if (validDay(saved.end)) byId('end').value = saved.end;
            state.preset = presets.has(saved.preset) ? saved.preset : '';
        }
        if (validGroup(saved.groupDetail)) state.groupDetail = saved.groupDetail;
        if (Array.isArray(saved.checked)) {
            state.checked = new Set(saved.checked.filter(i=>Number.isInteger(i) && i>=0 && i<checklist.length));
        }
        if (saved.collapsed === true && !byId('shell').classList.contains('collapsed')) byId('collapse').click();
        render();
        if (['title','collapse','tfi-refresh-pause','tfi-refresh-now',...keys,'start','end','reset'].includes(saved.focus)) {
            const target=byId(saved.focus);
            if (target && !target.hidden && target.getClientRects().length) target.focus({preventScroll:true});
        }
        if (Number.isFinite(saved.scroll) && saved.scroll>=0 && saved.scroll<=1000000) window.scrollTo(0,saved.scroll);
    }
    function freshness() {
        if (model.State === 'Unavailable') return 'Snapshot indisponível';
        const generated = Date.parse(model.SnapshotUtc);
        if (!Number.isFinite(generated) || generated > Date.now()+5000) return 'Idade do snapshot desconhecida';
        return Date.now()-generated > seconds*2000 ? 'Snapshot desatualizado' : 'Snapshot recente';
    }
    function syncControls() {
        const message = freshness()+' · '+(blocked ? 'atualização automática indisponível' : paused ? 'atualização pausada' : 'verificação a cada '+seconds+' s');
        if (status.textContent !== message) status.textContent = message;
        pause.textContent = paused ? 'Retomar atualização' : 'Pausar atualização';
        pause.setAttribute('aria-pressed',String(paused));
        pause.disabled = blocked;
        now.disabled = blocked;
    }
    function schedule() {
        clearTimeout(timer);
        timer = setTimeout(() => {
            syncControls();
            if (!paused && !blocked) refresh(false);
            else schedule();
        }, seconds*1000);
    }
    function refresh(manual) {
        if (blocked || (!manual && (paused || document.hidden || /^(INPUT|SELECT|TEXTAREA)$/.test(document.activeElement?.tagName ?? '')))) {
            schedule();
            return;
        }
        try {
            // Estado da mesma entrada de histórico, não localStorage nem parâmetros na URL.
            window.history.replaceState(capture(),'','#'+state.page);
            location.reload();
        } catch (error) {
            blocked = true;
            paused = true;
            syncControls();
            schedule();
        }
    }
    restore(tfiRefreshSaved);
    syncControls();
    schedule();
}());
