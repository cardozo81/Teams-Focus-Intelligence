'use strict';
const TfiOperationalEditor=(()=>{
 const clone=x=>JSON.parse(JSON.stringify(x));
 const obj=x=>x!==null&&typeof x==='object'&&!Array.isArray(x);
 const exact=(x,keys)=>obj(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
 const integer=(x,min,max)=>Number.isSafeInteger(x)&&x>=min&&x<=max;
 const bool=x=>typeof x==='boolean';
 const utc=x=>x===null||(typeof x==='string'&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(x)&&Number.isFinite(Date.parse(x))&&new Date(x).toISOString()===x.slice(0,-1)+'.000Z');
 const day=x=>typeof x==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(x)&&Number.isFinite(Date.parse(x))&&new Date(x).toISOString().slice(0,10)===x&&+x.slice(0,4)>=2000&&+x.slice(0,4)<=2100;
 const channels=['TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda'];
 function checkPreferences(p){
  if(!exact(p,['Channels','Groups','Priorities','QuietHours'])||!exact(p.Channels,channels)||channels.some(k=>!['Observe','Prioritize','Mute'].includes(p.Channels[k])))throw Error('Preferências de canal inválidas.');
  if(!Array.isArray(p.Priorities)||new Set(p.Priorities).size!==p.Priorities.length||p.Priorities.some(x=>!['P1','P2'].includes(x)))throw Error('Prioridades inválidas.');
  const quiet=p.QuietHours;
  if(quiet!==null&&(!exact(quiet,['StartMinute','EndMinute'])||!integer(quiet.StartMinute,0,1439)||!integer(quiet.EndMinute,0,1439)||quiet.StartMinute===quiet.EndMinute))throw Error('Horário de silêncio inválido.');
  if(!Array.isArray(p.Groups)||p.Groups.length>256)throw Error('Preferências de grupos inválidas.');
  for(const [i,g] of p.Groups.entries()){
   if(!exact(g,['Group','Preference','FromUtc','UntilUtc'])||typeof g.Group!=='string'||!/^[a-zA-Z0-9][a-zA-Z0-9_.:-]{0,127}$/.test(g.Group)||!['Follow','DoNotFollow'].includes(g.Preference)||g.FromUtc===null||!utc(g.FromUtc)||!utc(g.UntilUtc)||(g.UntilUtc!==null&&g.UntilUtc<=g.FromUtc))throw Error('Preferência de grupo inválida.');
   if(p.Groups.slice(0,i).some(prior=>prior.Group===g.Group&&(prior.UntilUtc===null||g.FromUtc<prior.UntilUtc)&&(g.UntilUtc===null||prior.FromUtc<g.UntilUtc)))throw Error('Períodos de grupo sobrepostos.');
  }
 }
 function check(b){
  const extended=b?.Schema==='TFI.Operational.Bundle/1.1';
  const fields=['Schema','Revision','Configuration','PromptCatalog','Runtime'];
  if(extended)fields.push('Preferences');
  if(!exact(b,fields)||(!extended&&b.Schema!=='TFI.Operational.Bundle/1.0')||typeof b.Revision!=='string'||!/^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$/.test(b.Revision))throw Error('Identidade do pacote inválida.');
  if(extended)checkPreferences(b.Preferences);
  const c=b.Configuration,r=b.Runtime;
  if(!exact(c,['Schema','BatchSize','PollMilliseconds','MaxBacklog','Teams','Outlook','Mode','Workers','TimeoutMilliseconds','TeamsDelayMilliseconds','OutlookDelayMilliseconds','OutlookUnavailable','Calendar','Ai'])||c.Schema!=='TFI.Multichannel/1.4')throw Error('Configuração multicanal 1.4 requerida.');
  if(!exact(r,['MaxDiskMiB','MaxPolls'])||!integer(r.MaxDiskMiB,32,1024)||!integer(r.MaxPolls,0,10000))throw Error('Limites de execução inválidos.');
  if(!['Sequential','Concurrent'].includes(c.Mode)||!integer(c.Workers,1,2)||!integer(c.BatchSize,1,7)||!integer(c.PollMilliseconds,50,5000)||!integer(c.MaxBacklog,7,500)||c.Workers*c.BatchSize>c.MaxBacklog||!integer(c.TimeoutMilliseconds,100,60000)||!integer(c.TeamsDelayMilliseconds,0,10000)||!integer(c.OutlookDelayMilliseconds,0,10000)||!bool(c.OutlookUnavailable))throw Error('Parâmetros de supervisão inválidos.');
  if(!obj(c.Teams)||!obj(c.Outlook)||!obj(c.Calendar)||!obj(c.Ai))throw Error('Domínios ausentes.');
  for(const k of ['Teams','Outlook','Calendar'])if(!bool(c[k].Enabled)||!utc(c[k].FromUtc))throw Error('Habilitação ou início UTC inválido em '+k+'.');
  const cal=c.Calendar;
  if(!day(cal.WindowStart)||!day(cal.WindowEnd)||!integer((Date.parse(cal.WindowEnd)-Date.parse(cal.WindowStart))/86400000,1,31)||!bool(cal.IncludeTentative))throw Error('Janela de agenda inválida (1–31 dias, fim exclusivo).');
  if(!Array.isArray(cal.Sources)||cal.Sources.length!==2||!['cal-shared','cal-independent'].every(id=>cal.Sources.filter(s=>exact(s,['Id','Enabled','Unavailable'])&&s.Id===id&&bool(s.Enabled)&&bool(s.Unavailable)).length===1))throw Error('Fontes de agenda inválidas.');
  if(cal.Enabled&&!cal.Sources.some(s=>s.Enabled))throw Error('Habilite uma fonte física de agenda.');
  if(!c.Teams.Enabled&&!c.Outlook.Enabled&&!cal.Enabled)throw Error('Habilite ao menos um domínio.');
  const a=c.Ai;
  if(a.Schema!=='TFI.Ai.Configuration/1.0'||!bool(a.Enabled)||!exact(a.Security,['Mode','AllowExternal','AllowTools','AllowProviderFallback'])||a.Security.Mode!=='SyntheticOnly'||a.Security.AllowExternal!==false||a.Security.AllowTools!==false||a.Security.AllowProviderFallback!==false)throw Error('Política sintética obrigatória.');
  if(!Array.isArray(a.Profiles)||a.Profiles.some(p=>!obj(p)||!['sim:present','sim:missing','sim:invalid'].includes(p.CredentialRef)))throw Error('Somente referências de credencial simuladas.');
  if(!Array.isArray(a.Routing)||a.Routing.length!==4||!['TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda'].every(ch=>a.Routing.filter(r=>r.Channel===ch).length===1))throw Error('Quatro rotas lógicas obrigatórias.');
  if(!obj(b.PromptCatalog)||b.PromptCatalog.Schema!=='TFI.Ai.Prompts/1.0')throw Error('Catálogo de prompts inválido.');
  return b;
 }
 function summarize(b){
  check(b);
  const c=b.Configuration,cal=c.Calendar;
  const shared=cal.Enabled&&cal.Sources.find(s=>s.Id==='cal-shared').Enabled;
  const independent=cal.Enabled&&cal.Sources.find(s=>s.Id==='cal-independent').Enabled;
  return {channels:[c.Teams.Enabled,c.Outlook.Enabled,shared||independent,shared],physical:+c.Teams.Enabled+ +c.Outlook.Enabled+ +shared+ +independent,workers:c.Mode==='Sequential'?1:c.Workers};
 }
 function update(b,path,value){
  const copy=clone(b);let node=copy;
  for(const key of path.slice(0,-1)){if(!Object.hasOwn(node,key))throw Error('Campo inexistente.');node=node[key];}
  const last=path[path.length-1];if(!Object.hasOwn(node,last))throw Error('Campo inexistente.');
  node[last]=value;return check(copy);
 }
 function parse(raw){if(typeof raw!=='string'||raw.length>262144)throw Error('Pacote excede o limite.');return check(JSON.parse(raw));}
 function enablePreferences(b){
  check(b);
  if(b.Preferences)return clone(b);
  return check({...clone(b),Schema:'TFI.Operational.Bundle/1.1',Preferences:{
   Channels:Object.fromEntries(channels.map(id=>[id,'Observe'])),Groups:[],Priorities:['P1','P2'],QuietHours:null}});
 }
 return {clone,check,summarize,update,parse,enablePreferences,channels};
})();
