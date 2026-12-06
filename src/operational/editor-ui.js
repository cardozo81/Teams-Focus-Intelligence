(()=>{
 const $=id=>document.getElementById(id), E=TfiOperationalEditor;
 const original=E.parse($('initial').textContent);
 let current=E.clone(original),dirty=false,loading=false;
 const paths=[
 ['revision',['Revision'],'text'],['mode',['Configuration','Mode'],'text'],['workers',['Configuration','Workers'],'number'],['batch',['Configuration','BatchSize'],'number'],['poll',['Configuration','PollMilliseconds'],'number'],['backlog',['Configuration','MaxBacklog'],'number'],['timeout',['Configuration','TimeoutMilliseconds'],'number'],['teams',['Configuration','Teams','Enabled'],'bool'],['outlook',['Configuration','Outlook','Enabled'],'bool'],['calendar',['Configuration','Calendar','Enabled'],'bool'],['teams-from',['Configuration','Teams','FromUtc'],'utc'],['outlook-from',['Configuration','Outlook','FromUtc'],'utc'],['calendar-from',['Configuration','Calendar','FromUtc'],'utc'],['start',['Configuration','Calendar','WindowStart'],'text'],['end',['Configuration','Calendar','WindowEnd'],'text'],['tentative',['Configuration','Calendar','IncludeTentative'],'bool'],['ai',['Configuration','Ai','Enabled'],'bool'],['disk',['Runtime','MaxDiskMiB'],'number'],['polls',['Runtime','MaxPolls'],'number']];
 function status(s,error=false){$('status').textContent=s;$('status').className=error?'error':'note';}
 function valueAt(b,p){return p.reduce((n,k)=>n[k],b);}
 function timeOf(minute){return [Math.floor(minute/60),minute%60].map(n=>String(n).padStart(2,'0')).join(':');}
 function minuteOf(input){
  if(!input.value)return NaN;
  const [h,m]=input.value.split(':').map(Number);
  return h*60+m;
 }
 function render(){
  for(const [id,p,type] of paths){const v=valueAt(current,p);if(type==='bool')$(id).checked=v;else $(id).value=v??'';}
  for(const [id,key] of [['shared','cal-shared'],['independent','cal-independent']])$(id).checked=current.Configuration.Calendar.Sources.find(s=>s.Id===key).Enabled;
  const p=current.Preferences;
  $('prefs-enable').hidden=!!p;
  $('prefs').hidden=!p;
  if(p){
   for(const channel of E.channels)$('pref-'+channel).value=p.Channels[channel];
   for(const priority of ['P1','P2'])$('pref-'+priority).checked=p.Priorities.includes(priority);
   $('quiet-enabled').checked=p.QuietHours!==null;
   $('quiet-from').value=timeOf(p.QuietHours?.StartMinute??1320);
   $('quiet-to').value=timeOf(p.QuietHours?.EndMinute??420);
   $('quiet-from').disabled=$('quiet-to').disabled=!$('quiet-enabled').checked;
  }
  const s=E.summarize(current);
  $('summary').textContent=s.physical+' fonte(s) física(s) · '+s.workers+' trabalhador(es) efetivo(s) · '+['Teams Mensagens','Outlook E-mail','Teams Agenda','Outlook Agenda'].filter((_,i)=>s.channels[i]).join(', ');
  $('json').value=JSON.stringify(current,null,2);
  dirty=false;$('basic').disabled=false;$('prefs').disabled=false;$('prefs-enable').disabled=false;$('export').disabled=false;
 }
 function replace(candidate){E.check(candidate);current=candidate;render();status('Rascunho consistente nas verificações preliminares. Validação nativa ainda necessária.');}
 function fromBasic(){
  const candidate=E.clone(current);
  for(const [id,p,type] of paths){
   let n=candidate;for(const k of p.slice(0,-1))n=n[k];
   const el=$(id);n[p.at(-1)]=type==='bool'?el.checked:type==='number'?Number(el.value):type==='utc'?(el.value.trim()||null):el.value;
  }
  for(const [id,key] of [['shared','cal-shared'],['independent','cal-independent']])candidate.Configuration.Calendar.Sources.find(s=>s.Id===key).Enabled=$(id).checked;
  try{replace(candidate)}catch(e){status(e.message,true);$('export').disabled=true;}
 }
 $('basic').addEventListener('change',fromBasic);
 $('prefs-enable').addEventListener('click',()=>replace(E.enablePreferences(current)));
 $('prefs').addEventListener('change',()=>{
  const candidate=E.clone(current),p=candidate.Preferences;
  for(const channel of E.channels)p.Channels[channel]=$('pref-'+channel).value;
  p.Priorities=['P1','P2'].filter(priority=>$('pref-'+priority).checked);
  const quiet=$('quiet-enabled').checked;
  $('quiet-from').disabled=$('quiet-to').disabled=!quiet;
  p.QuietHours=quiet?{StartMinute:minuteOf($('quiet-from')),EndMinute:minuteOf($('quiet-to'))}:null;
  try{replace(candidate)}catch(e){status(e.message,true);$('export').disabled=true;}
 });
 $('json').addEventListener('input',()=>{dirty=true;$('basic').disabled=true;$('prefs').disabled=true;$('prefs-enable').disabled=true;$('export').disabled=true;status('JSON editado: aplique ou descarte antes de exportar.');});
 $('apply').addEventListener('click',()=>{try{replace(E.parse($('json').value))}catch(e){status('JSON inválido ou incompatível: revise os campos.',true);}});
 $('discard').addEventListener('click',()=>{render();status('Edições não aplicadas descartadas.');});
 $('reset').addEventListener('click',()=>{if(confirm('Restaurar o modelo sintético nesta sessão?'))replace(E.clone(original));});
 $('import').addEventListener('change',async()=>{
  if(loading)return;const f=$('import').files[0];if(!f)return;
  loading=true;$('import').disabled=true;
  try{if(f.size>262144)throw Error('size');if(dirty&&!confirm('Substituir o rascunho JSON não aplicado?'))return;replace(E.parse(await f.text()));}
  catch(e){status('Arquivo inválido ou maior que o limite; configuração anterior preservada.',true);}
  finally{loading=false;$('import').disabled=false;$('import').value='';}
 });
 $('export').addEventListener('click',()=>{
  if(dirty||$('export').disabled)return;
  try{E.check(current);const text=JSON.stringify(current,null,2)+'\n';if(new TextEncoder().encode(text).length>262144)throw Error('size');const url=URL.createObjectURL(new Blob([text],{type:'application/json'}));const a=document.createElement('a');a.href=url;a.download='TFI-'+current.Revision+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);status('Pacote exportado. Execute Inspect antes de Run.');}catch(e){status('Exportação recusada.',true);}
 });
 render();status('Modelo sintético carregado. Nenhum dado real, rede ou execução automática.');
})();
