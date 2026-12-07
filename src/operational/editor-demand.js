(()=>{
    'use strict';
    const model=document.getElementById('demand-profile-model');
    if(!model)return;
    const by=id=>document.getElementById('dprof-'+id);
    const sample=JSON.parse(model.textContent);
    const names={Reports:'Relatórios',Documents:'Documentos',Deliveries:'Entregas',Data:'Dados',Projects:'Projetos',
        Incidents:'Incidentes',Finance:'Finanças',Coordination:'Coordenação'};
    const topics=Object.keys(names);
    const fields=['Schema','Version','WindowDays','FollowUpHours','DefaultPeriod','ShowReview','TeamsTopics'];
    function validate(p){
        if(!p||Object.keys(p).length!==fields.length||!fields.every(k=>Object.hasOwn(p,k))||
            p.Schema!==sample.Schema||typeof p.Version!=='string'||!/^[a-z0-9][a-z0-9.-]{0,47}$/.test(p.Version)||
            !Number.isInteger(p.WindowDays)||p.WindowDays<1||p.WindowDays>366||
            !Number.isInteger(p.FollowUpHours)||p.FollowUpHours<1||p.FollowUpHours>8760||
            !['Day','Week','Month'].includes(p.DefaultPeriod)||typeof p.ShowReview!=='boolean'||
            !Array.isArray(p.TeamsTopics)||new Set(p.TeamsTopics).size!==p.TeamsTopics.length||p.TeamsTopics.some(t=>!topics.includes(t)))
            throw Error('Perfil incompatível ou campo fora da faixa.');
        return Object.fromEntries(fields.map(k=>[k,k==='TeamsTopics'?[...p[k]].sort((a,b)=>a.localeCompare(b,'en-US')):p[k]]));
    }
    for(const t of topics){
        const label=document.createElement('label'),box=document.createElement('input');
        box.type='checkbox';box.id='dprof-topic-'+t;box.setAttribute('aria-describedby','hint_dprof-topics');
        label.append(box,' '+names[t]);by('topics').append(label);
    }
    function set(p){
        by('version').value=p.Version;by('window').value=p.WindowDays;by('hours').value=p.FollowUpHours;
        by('period').value=p.DefaultPeriod;by('review').checked=p.ShowReview;
        for(const t of topics)by('topic-'+t).checked=p.TeamsTopics.includes(t);
    }
    const read=()=>validate({Schema:sample.Schema,Version:by('version').value,WindowDays:by('window').valueAsNumber,
        FollowUpHours:by('hours').valueAsNumber,DefaultPeriod:by('period').value,ShowReview:by('review').checked,
        TeamsTopics:topics.filter(t=>by('topic-'+t).checked)});
    let generation=0;
    async function refresh(message=''){
        const revision=++generation;
        by('export').disabled=true;by('hash').textContent='';by('status').textContent=message;
        try{
            const value=read(),bytes=new TextEncoder().encode(JSON.stringify(value));
            const hash=await window.crypto.subtle.digest('SHA-256',bytes);
            if(revision!==generation)return;
            by('hash').textContent='SHA-256 efetivo · '+Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,'0')).join('');
            by('export').disabled=false;
        }catch(e){if(revision===generation)by('status').textContent=e.message;}
    }
    document.querySelector('[data-panel=demand]').addEventListener('input',e=>{if(e.target!==by('import'))void refresh();});
    by('import').addEventListener('change',async e=>{
        const file=e.target.files[0];if(!file)return;
        try{
            if(file.size>4096)throw Error('Perfil excede 4 KiB.');
            const parsed=validate(JSON.parse(await file.text()));
            set(parsed);await refresh('Perfil importado. Validação nativa ainda pendente.');
        }catch(err){by('status').textContent='Importação recusada. '+err.message;}
        finally{e.target.value='';}
    });
    by('export').addEventListener('click',()=>{
        const bytes=JSON.stringify(read(),null,2)+'\n';
        const url=URL.createObjectURL(new Blob([bytes],{type:'application/json'}));
        const a=document.createElement('a');a.href=url;a.download='tfi-demand-profile.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),0);
        by('status').textContent='Exporte e confira o perfil com InspectDemandProfile no PowerShell.';
    });
    by('reset').addEventListener('click',()=>{set(sample);void refresh('Perfil sintético restaurado.');});
    set(sample);void refresh();
})();
