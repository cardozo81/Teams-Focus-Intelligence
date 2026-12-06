'use strict';
const TfiOperationalStructured=(()=>{
 const {specs,tasks,scenarioIds}=TfiOperationalStructuredCatalog;
 const clone=x=>JSON.parse(JSON.stringify(x)), get=(b,p)=>p.reduce((o,k)=>o?.[k],b);
 function set(b,p,v){let n=b;for(const k of p.slice(0,-1))n=n[k];n[p.at(-1)]=v;}
 const exact=(v,ks)=>v!==null&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===ks.length&&ks.every(k=>Object.hasOwn(v,k));
 const unique=xs=>new Set(xs).size===xs.length;
 const date=s=>typeof s==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(s)&&+s.slice(0,4)>=2000&&+s.slice(0,4)<=2100&&Number.isFinite(Date.parse(s))&&new Date(s).toISOString().slice(0,10)===s;
 const utc=s=>typeof s==='string'&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(s)&&Number.isFinite(Date.parse(s))&&new Date(s).toISOString()===s.slice(0,-1)+'.000Z';
 const isoToDay=s=>s.split('-').reverse().join('/');
 function dayToIso(s){if(!/^\d{2}\/\d{2}\/\d{4}$/.test(s))throw Error('Informe dd/MM/yyyy.');const iso=s.split('/').reverse().join('-');if(!date(iso))throw Error('Data civil inválida (2000–2100).');return iso;}
 const normalize=xs=>xs.map(v=>Array.isArray(v)?[String(v[0]),v[1]]:[String(v),String(v)]);
 function options(f,row,b){
  const a=b.Configuration.Ai;
  if(Array.isArray(f.choices))return normalize(f.choices);
  const r=f.choices;
  if(r==='providers')return normalize(a.Providers.map(x=>x.Id));
  if(r==='models')return normalize(a.Models.map(x=>[x.Id,x.Id+' · '+x.Provider]));
  if(r==='profiles')return normalize(a.Profiles.map(x=>[x.Id,x.Id+' · '+x.Model]));
  if(r==='efforts')return normalize(a.Models.find(x=>x.Id===row.Model)?.Efforts??[]);
  if(r==='taskChannels')return normalize(tasks[row.Task]?.[2]??[]);
  if(r==='promptVersions')return normalize(b.PromptCatalog.Prompts.filter(p=>p.Task===row.Task&&p.Locale===a.PromptLocale&&p.Channels.includes(row.Channel)).map(p=>p.Version));
  return [];
 }
 function fieldError(f,v,row,b){
  const t=f.type;
  if(t==='fixed')return '';
  if(v===null)return f.nullable?'':'Campo obrigatório.';
  if(t==='bool')return typeof v==='boolean'?'':'Valor booleano inválido.';
  if(t==='int'||t==='decimal')return typeof v==='number'&&Number.isFinite(v)&&(t!=='int'||Number.isSafeInteger(v))&&v>=f.min&&v<=f.max?'':'Informe '+(t==='int'?'inteiro':'número')+' entre '+f.min+' e '+f.max+'.';
  if(t==='choice')return typeof v==='string'&&options(f,row,b).some(([x])=>x===v)?'':'Seleção incompatível com o catálogo ou contrato.';
  if(t==='utc')return utc(v)?'':'Data/hora UTC inválida ou ausente.';
  if(t==='time')return typeof v==='string'&&/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(v)?'':'Informe HH:mm entre 00:00 e 23:59.';
  if(['multi','lines','dates'].includes(t)){
   if(!Array.isArray(v)||v.length<f.min||v.length>f.max)return 'Quantidade permitida: '+f.min+'–'+f.max+'.';
   if(t==='multi')return unique(v)&&v.every(x=>(f.numeric?Number.isInteger(x):typeof x==='string')&&options(f,row,b).some(([k])=>k===String(x)))?'':'Lista contém seleção incompatível ou repetida.';
   if(t==='dates')return unique(v)&&v.every(date)?'':'Datas inválidas ou repetidas.';
   if(!v.every(x=>typeof x==='string'&&x.length>=1&&x.length<=f.length&&x===x.trim()&&!/[\x00-\x1f]/.test(x)&&(!f.pattern||new RegExp(f.pattern).test(x))))return 'Uma entrada válida por linha, até '+f.length+' caracteres; sem espaços externos ou controles.';
   return f.unique&&!unique(v.map(x=>x.toLowerCase()))?'Entradas repetidas.':'';
  }
  if(typeof v!=='string')return 'Texto inválido.';
  if(t==='id')return /^[a-z][a-z0-9-]{0,31}$/.test(v)?'':'Use 1–32 caracteres: letra minúscula inicial, números ou hífen.';
  if(t==='version')return /^\d{1,4}\.\d{1,4}$/.test(v)?'':'Use número.número, até quatro dígitos por parte.';
  if(v.length<(f.min??1)||v.length>(f.length??4096)||(f.pattern&&!new RegExp(f.pattern).test(v)))return 'Texto fora do formato ou tamanho permitido.';
  return '';
 }
 function errors(b){
  const err=[],add=(id,index,key,msg)=>err.push({id,index,key,msg});
  const a=b.Configuration.Ai,cal=b.Configuration.Calendar,pr=b.PromptCatalog;
  if(!exact(b.Configuration.Teams,['InstanceId','Enabled','FromUtc','ProductProfile','Seed','ScenarioIds'])||!exact(b.Configuration.Outlook,['InstanceId','Enabled','FromUtc','SemanticProfile']))return [{id:'teams-identity',index:0,key:'',msg:'Formato das fontes de comunicação incompatível.'}];
  // Formatos estruturais são verificados antes das referências para impedir leitura de objetos inesperados.
  if(!exact(a,['Schema','Enabled','PromptLocale','PresentationLocale','Security','Providers','Models','Profiles','Routing','Limits'])||!exact(pr,['Schema','Guard','Prompts']))return [{id:'providers',index:0,key:'',msg:'Formato de IA ou catálogo incompatível.'}];
  if(!exact(cal,['Enabled','FromUtc','WindowStart','WindowEnd','Workdays','WorkIntervals','Holidays','IncludeTentative','Sources','Classification'])||!exact(cal.Classification,['Schema','Rules'])||cal.Classification.Schema!=='TFI.Calendar.Classification/1.0')return [{id:'calendar-rules',index:0,key:'',msg:'Formato de agenda incompatível.'}];
  if(typeof pr.Guard!=='string'||pr.Guard.length<1||pr.Guard.length>4096)add('prompts',0,'','Guard fora do limite nativo.');
  for(const s of specs){
   if(s.requiresPreferences&&!b.Preferences)continue;
   const v=get(b,s.path);
   if(s.mode==='nullable'&&v===null)continue;
   if(s.mode==='array'&&(!Array.isArray(v)||v.length<s.min||v.length>s.max)){add(s.id,0,'','Quantidade permitida: '+s.min+'–'+s.max+'.');continue;}
   const rows=s.mode==='array'?v:[v];
   for(const [i,row] of rows.entries()){
    if(!row||typeof row!=='object'||Array.isArray(row)){add(s.id,i,'','Registro inválido.');continue;}
    const keys=s.fields.map(f=>f.key);
    const exactKeys=s.mode==='array'&&!s.locked?s.id==='prompts'?[...keys,'Parameters','Restrictions']:keys:s.mode==='nullable'?[...keys,...Object.keys(s.fixed)]:s.id==='routes'?keys:null;
    if(exactKeys&&!exact(row,exactKeys))add(s.id,i,'','Campos do registro incompatíveis.');
    if(s.fixed&&Object.entries(s.fixed).some(([k,v])=>row[k]!==v))add(s.id,i,'','Identidade do perfil incompatível.');
    for(const f of s.fields)if(!Object.hasOwn(row,f.key))add(s.id,i,f.key,'Campo ausente.');
   }
   if(s.unique&&rows.every(r=>r&&typeof r==='object')&&!unique(rows.map(r=>r[s.unique])))add(s.id,0,s.unique,'Identidade repetida.');
  }
  if(err.length)return err;
  if(!exact(a.Limits,specs.find(s=>s.id==='ai-limits').fields.map(f=>f.key)))add('ai-limits',0,'','Formato de limites incompatível.');
  for(const s of specs){
   if(s.requiresPreferences&&!b.Preferences)continue;
   const v=get(b,s.path);if(s.mode==='nullable'&&v===null)continue;
   for(const [i,row] of (s.mode==='array'?v:[v]).entries())for(const f of s.fields){
    let m;try{m=fieldError(f,row[f.key],row,b);}catch(e){m='Dependência do catálogo inválida.';}
    if(m)add(s.id,i,f.key,m);
   }
  }
  if(err.length)return err;
  const c=b.Configuration,tId=c.Teams.InstanceId,oId=c.Outlook.InstanceId;
  if(tId.toLowerCase()===oId.toLowerCase()||['cal-shared','cal-independent'].includes(tId.toLowerCase())||['cal-shared','cal-independent'].includes(oId.toLowerCase()))add('outlook-identity',0,'InstanceId','Identidade física duplicada ou reservada.');
  if(c.Teams.ScenarioIds.some(id=>!scenarioIds.includes(id)))add('teams-corpus',0,'ScenarioIds','Cenário fora do catálogo sintético fechado.');
  let last='';
  for(const [i,r] of cal.WorkIntervals.entries()){if(r.Start<last||r.End<=r.Start)add('workintervals',i,'End','Intervalos em ordem crescente, sem sobreposição; fim posterior ao início.');last=r.End;}
  for(const [i,p] of a.Providers.entries()){const prof=a.Profiles.find(x=>x.Id===p.DefaultProfile),model=a.Models.find(x=>x.Id===prof?.Model);if(model?.Provider!==p.Id)add('providers',i,'DefaultProfile','Perfil padrão precisa pertencer ao próprio provedor.');}
  for(const [i,p] of a.Profiles.entries()){
   const m=a.Models.find(x=>x.Id===p.Model);
   if(!m)continue;
   if(p.Temperature!==null&&!m.Temperature)add('profiles',i,'Temperature','Modelo não suporta temperatura; deixe vazio.');
   if(p.InputLimit>m.MaxInput)add('profiles',i,'InputLimit','Máximo do modelo: '+m.MaxInput+'.');
   if(p.OutputLimit>m.MaxOutput)add('profiles',i,'OutputLimit','Máximo do modelo: '+m.MaxOutput+'.');
  }
  const seen=new Set();
  for(const [i,p] of pr.Prompts.entries()){
   const t=Object.hasOwn(tasks,p.Task)?tasks[p.Task]:null,key=[p.Task,p.Version,p.Locale].join('|');
   if(!t||p.Id!==t[0]||p.Output!==t[1]||p.Restrictions!=='OpaqueEvidenceOnly'||JSON.stringify(p.Parameters)!=='["Signal","Baseline","References"]')add('prompts',i,'Task','Contrato de tarefa/saída/restrições incompatível.');
   if(seen.has(key))add('prompts',i,'Version','Tarefa, versão e idioma repetidos.');seen.add(key);
  }
  for(const task of Object.keys(tasks))if(!pr.Prompts.some(p=>p.Task===task))add('prompts',0,'Task','Catálogo deve preservar ao menos um prompt da tarefa '+task+'.');
  for(const [i,r] of a.Routing.entries()){
   if(r.Task!==(r.Channel.endsWith('Agenda')?'CalendarSemantics':'MessageSemantics'))add('routes',i,'Task','Tarefa incompatível com canal.');
   const p=pr.Prompts.find(p=>p.Task===r.Task&&p.Version===r.PromptVersion&&p.Locale===a.PromptLocale&&p.Channels.includes(r.Channel));
   if(p&&r.ExplicitProfile===null&&r.Profile===null&&p.PreferredProfile===null&&a.Providers.length!==1)add('routes',i,'Profile','Selecione perfil; sem seleção, é necessário provedor único.');
  }
  if(b.Preferences){
   const groups=b.Preferences.Groups;
   for(const [i,g] of groups.entries()){
    if(g.UntilUtc!==null&&g.UntilUtc<=g.FromUtc)add('group-rules',i,'UntilUtc','Fim deve ser posterior ao início.');
    if(groups.slice(0,i).some(p=>p.Group===g.Group&&(p.UntilUtc===null||g.FromUtc<p.UntilUtc)&&(g.UntilUtc===null||p.FromUtc<g.UntilUtc)))add('group-rules',i,'FromUtc','Vigências sobrepostas para a mesma identidade.');
   }
  }
  return err;
 }
 function check(b){const e=errors(b);if(e.length)throw Error(e[0].id+' / '+(e[0].index+1)+' / '+e[0].key+': '+e[0].msg);return b;}
 function readValue(f,el,dates){
  const t=f.type,raw=el.value;
  if(t==='fixed')return el._fixed;
  if(t==='bool')return el.checked;
  if(t==='multi'){const selected=[...el.options].filter(x=>x.selected).map(x=>x.value);const old=el._order??[];el._order=[...old.filter(x=>selected.includes(x)),...selected.filter(x=>!old.includes(x))];return el._order.map(x=>f.numeric?Number(x):x);}
  if(t==='choice')return raw===''&&f.nullable?null:raw;
  if(t==='int'||t==='decimal'){if(raw===''&&f.nullable)return null;if(raw.trim()===''||el.validity?.badInput)throw Error('Campo numérico vazio ou inválido.');const n=Number(raw);if(!Number.isFinite(n))throw Error('Número inválido.');return n;}
  if(t==='utc'){if(raw===''&&f.nullable)return null;const v=dates.toUtc(raw);if(v===null)throw Error('Informe a vigência inicial.');return v;}
  if(t==='lines'||t==='dates'){const lines=raw===''?[]:raw.split(/\r?\n/);return t==='dates'?lines.map(dayToIso):lines;}
  return raw;
 }
 function mount(document,initial,onChange,dates){
  const groups=new Map();let serial=0,blocked=false,rendering=false;
  const el=(tag,txt)=>{const x=document.createElement(tag);if(txt!==undefined)x.textContent=txt;return x;};
  const button=(label,cb)=>{const x=el('button',label);x.type='button';x.addEventListener('click',cb);return x;};
  function choices(input,values,selected,multiple,nullable){
   const chosen=multiple?selected:[selected];
   const list=nullable?[['','Sem seleção explícita'],...values]:values.slice();
   for(const k of chosen)if(k!==undefined&&k!==null&&!list.some(([v])=>v===String(k)))list.push([String(k),String(k)+' · incompatível']);
   if(input.options.length===list.length&&list.every(([v,label],i)=>input.options[i].value===v&&input.options[i].textContent===label))return;
   input.replaceChildren();
   for(const [v,label] of list){const o=el('option',label);o.value=v;o.selected=chosen.some(k=>String(k??'')===v);input.append(o);}
   if(!multiple)input.value=String(selected??'');
  }
  function rowControls(s,holder,data,b){
   const row=el('div');row.className='structured-row card';row.setAttribute('data-structured-row',s.id);const grid=el('div');grid.className='grid';const refs={};const inputs={};
   const top=el('div');top.className='actions';row.append(top,grid);
   const title=el('strong',s.mode==='array'?'Registro · '+String(data.Id??data.Channel??data.Category??data.Group??(holder.items.length+1)):'Parâmetros');top.append(title);
   const item={row,title,inputs,refs,data:clone(data)};
   for(const f of s.fields){
    const id='guided_'+s.id+'_'+(++serial),box=el('div');box.className='field';
    const label=el('label',f.label+(f.unit?' ('+f.unit+')':''));label.htmlFor=id;
    const t=f.type,input=el(t==='fixed'?'output':t==='choice'||t==='multi'?'select':t==='lines'||t==='dates'||t==='long'?'textarea':'input');input.id=id;input.setAttribute('data-key',f.key);
    if(t==='fixed'){input._fixed=data[f.key];input.textContent=String(data[f.key]);}
    else{
     input.setAttribute('data-structured','true');input.setAttribute('aria-describedby','hint_'+id+' error_'+id);
     if(t==='bool'){input.type='checkbox';input.checked=data[f.key];}
     else if(t==='choice'||t==='multi'){input.multiple=t==='multi';if(t==='multi')input._order=data[f.key].map(String);if(t==='multi')input.size=Math.min(7,Math.max(3,options(f,data,b).length));choices(input,options(f,data,b),data[f.key],t==='multi',f.nullable);}
     else if(t==='int'||t==='decimal'){input.type='number';input.min=f.min;input.max=f.max;input.step=t==='int'?'1':'any';input.value=data[f.key]??'';}
     else if(t==='lines'||t==='dates'){input.rows=4;input.value=(data[f.key]??[]).map(x=>t==='dates'?isoToDay(x):x).join('\n');}
     else if(t==='long'){input.rows=5;input.maxLength=f.length;input.value=data[f.key]??'';}
     else{input.type=t==='time'?'time':'text';input.value=t==='utc'?dates.fromUtc(data[f.key]):data[f.key]??'';if(t==='utc')input.placeholder='dd/MM/yyyy HH:mm:ss';if(f.length)input.maxLength=f.length;}
     input.addEventListener('input',changed);input.addEventListener('change',changed);
    }
    const hint=el('small',f.short);hint.id='hint_'+id;
    const d=el('details');d.className='helper';const sum=el('summary','ⓘ Saiba mais');sum.setAttribute('aria-label','Ajuda: '+f.label);
    const detail=el('p',f.detail+'\nCaminho: '+s.path.join('.')+(s.mode==='array'?'[].':'.')+f.key+'\nConsumidor / referência: '+s.reference+'\n'+(f.min!==undefined?'Faixa/quantidade: '+f.min+'–'+(f.max??f.length)+'\n':'')+'Referência do modelo sintético (primeiro registro, se coleção): '+JSON.stringify(Array.isArray(get(initial,s.path))?get(initial,s.path)[0]?.[f.key]??null:get(initial,s.path)?.[f.key]??null)+'\nAlterar pacote exige novo laboratório; Inspect é a autoridade.');
    d.append(sum,detail);
    const error=el('small');error.id='error_'+id;error.className='field-error';error.setAttribute('aria-live','polite');box.append(label,input,hint,d,error);grid.append(box);inputs[f.key]=input;refs[f.key]=error;
   }
   if(s.mode==='array'&&!s.locked){
    if(s.cloneOnly)top.append(button('Duplicar como nova versão',()=>{if(blocked||holder.items.length>=s.max)return;const data=readRow(s,item,dates,[]);data.Version='';insert(s,holder,data,holder.lastBundle);changed();}));
    top.append(button('Remover registro',()=>{if(blocked||holder.items.length<=s.min)return;if(!confirm('Remover este registro do rascunho?'))return;holder.items.splice(holder.items.indexOf(item),1);row.remove();changed();}));
   }
   holder.items.push(item);holder.rows.append(row);return item;
  }
  function insert(s,h,data,b){rowControls(s,h,data,b);}
  function readRow(s,item,dates,err){
   const row=clone(item.data);
   for(const f of s.fields){try{const input=item.inputs[f.key];row[f.key]=f.type==='utc'&&input.value===dates.fromUtc(item.data[f.key])?item.data[f.key]:readValue(f,input,dates);}catch(e){err.push({id:s.id,index:0,key:f.key,msg:e.message});row[f.key]=null;}}
   return row;
  }
  function clear(){for(const h of groups.values()){if(!h.box.hidden)h.message.textContent='';for(const item of h.items)for(const key of Object.keys(item.inputs)){item.inputs[key].removeAttribute('aria-invalid');item.refs[key].textContent='';}}}
  function showErrors(err){
   for(const e of err){const h=groups.get(e.id);if(!h)continue;const item=h.items[e.index];if(item?.refs[e.key]){item.refs[e.key].textContent=e.msg;item.inputs[e.key].setAttribute('aria-invalid','true');}h.message.textContent=(h.message.textContent?h.message.textContent+' | ':'')+e.msg;}
  }
  function changed(){if(!rendering&&!blocked)onChange();}
  function render(b){
   rendering=true;
   for(const s of specs){
    const host=document.getElementById('structured-'+s.id);host.replaceChildren();
    const section=el('details');section.className='structured-block';if(s.id==='routes'||s.id==='workdays'||s.id==='group-rules')section.open=true;
    section.append(el('summary',s.title));
    const message=el('p');message.className='error';message.setAttribute('role','status');
    const box=el('fieldset');box.className='group';const rows=el('div');const actions=el('div');actions.className='actions';box.append(actions,rows);section.append(message,box);host.append(section);
    const h={s,box,rows,actions,message,items:[],lastBundle:b,section};groups.set(s.id,h);
    if(s.requiresPreferences&&!b.Preferences){message.textContent='Adicione preferências 1.1 na área Atenção e alertas.';box.hidden=true;continue;}
    const v=get(b,s.path);
    if(s.mode==='nullable'){
     const toggle=button(v===null?'Ativar perfil candidato':'Remover perfil candidato',()=>{
      if(blocked)return;
      if(h.items.length){if(!confirm('Remover o perfil semântico do rascunho? A remoção seleciona o método anterior do motor.'))return;h.items=[];rows.replaceChildren();toggle.textContent='Ativar perfil candidato';}
      else{insert(s,h,clone(get(initial,s.path)),h.lastBundle);toggle.textContent='Remover perfil candidato';}changed();
     });actions.append(toggle,el('small',s.nullableHelp));if(v!==null)insert(s,h,v,b);
    }else if(s.mode==='array'){
     for(const r of v)insert(s,h,r,b);
     if(!s.locked&&!s.cloneOnly)actions.append(button('Adicionar registro',()=>{if(blocked||h.items.length>=s.max)return;const seed=clone(s.seed??get(initial,s.path)[0]);if(s.id==='calendar-rules'){const used=h.items.map(x=>x.inputs.Category.value);const free=s.fields[0].choices.find(x=>!used.includes(x[0]));if(!free)return;seed.Category=free[0];seed.Phrases=[];}insert(s,h,seed,h.lastBundle);changed();}));
     actions.append(el('small',s.min+'–'+s.max+' registros conforme contrato.'));
    }else insert(s,h,v,b);
   }
   rendering=false;setBlocked(blocked);
  }
  function read(b){
   clear();const err=[];
   for(const h of groups.values()){
    const s=h.s;if(s.requiresPreferences&&!b.Preferences)continue;
    const list=h.items.map((item,index)=>{const rowErr=[],row=readRow(s,item,dates,rowErr);err.push(...rowErr.map(e=>({...e,index})));return row;});
    if(s.id==='calendar-health'){const existing=get(b,s.path);for(const row of list){const target=existing.find(x=>x.Id===row.Id);if(target)target.Unavailable=row.Unavailable;}}
    else if(s.mode==='array')set(b,s.path,list);else if(s.mode==='nullable')set(b,s.path,list[0]??null);else Object.assign(get(b,s.path),Object.fromEntries(s.fields.map(f=>[f.key,list[0][f.key]])));
   }
   for(const h of groups.values()){
    h.lastBundle=b;
    for(const [i,item] of h.items.entries()){
     const s=h.s,row=s.mode==='array'?get(b,s.path)[i]:get(b,s.path);
     if(s.mode==='array')item.title.textContent='Registro · '+String(row.Id??row.Channel??row.Category??row.Group??(i+1));
     for(const f of s.fields)if(f.type==='choice'||f.type==='multi'){
      const input=item.inputs[f.key];
      let opts=[];try{opts=options(f,row,b);}catch(e){}
      const selected=f.type==='multi'?[...input.options].filter(o=>o.selected).map(o=>o.value):input.value;
      choices(input,opts,selected,f.type==='multi',f.nullable);
     }
    }
   }
   if(!err.length){try{err.push(...errors(b));}catch(e){err.push({id:'providers',index:0,key:'',msg:'Dependências estruturais inválidas.'});}}
   showErrors(err);return err.map(e=>groups.get(e.id).s.title+' · registro '+(e.index+1)+(e.key?' · '+e.key:'')+': '+e.msg);
  }
  function setBlocked(value){blocked=value;for(const h of groups.values())h.box.disabled=value;}
  return {render,read,setBlocked};
 }
 return {check,errors,options,mount,dayToIso,isoToDay,specs};
})();
