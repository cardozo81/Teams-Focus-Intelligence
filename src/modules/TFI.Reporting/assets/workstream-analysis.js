/* TFI.Workstream/1.0 — read-only analysis of retained evidence, no text/identity linkage. */
const TfiWorkstream=(()=>{
'use strict';
const metrics=['CURRENT_CLASSIFIED_COUNT','CURRENT_DEMAND_COUNT','CURRENT_INCONCLUSIVE_COUNT'];
const states=['Available','Empty','Partial','Unavailable'];
const actions=['PotentialAction','ResponseObserved','Inconclusive','NotEvaluated','NoActionEvidence','RemovedRevision'];
const deadlines=['PastCivilDay','SameCivilDay','FutureCivilDay','NoExplicitDeadline','Unknown','NotEvaluated'];
const relations=['NoCandidate','Contradictory','MultipleCandidates','StableObserved','ContextualOnly','Unknown'];
const topicStates=['Candidate','Ambiguous','Unclassified','UnknownText','UncertainText','ExcludedNature','UnverifiedRevision'];
const topicNames=['Reports','Documents','Deliveries','Data','Projects','Incidents','Finance'];
const targets=['TargetUnknown','TargetConflict','TargetCancelled','TargetDeleted','TargetObserved','NotEstablished'];
const key=s=>typeof s==='string'&&/^[A-Za-z0-9_.:-]{1,160}$/.test(s);
const count=n=>Number.isSafeInteger(n)&&n>=0;
const num=n=>typeof n==='number'&&Number.isFinite(n)&&n>=0;
const day=s=>typeof s==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(s)&&Number(s.slice(0,4))>=1900&&Number.isFinite(Date.parse(s+'T00:00:00Z'))&&new Date(s+'T00:00:00Z').toISOString().slice(0,10)===s;
const fail=()=>{throw Error('TFI_WS_CONTRACT');};
const need=v=>{if(!v)fail();};
const rows=(v,cap=12000)=>{need(Array.isArray(v)&&v.length<=cap);return v;};
const tuple=r=>JSON.stringify([r.Partition,r.Policy,r.Profile,r.Catalog]);
function validate(p){
 need(p?.Schema==='TFI.Workstream/1.0'&&p.Zone==='America/Sao_Paulo');
 for(const x of [p.Teams,p.Outlook,p.Calendar])need(x&&states.includes(x.State)&&typeof x.Reason==='string');
 need(['Available','Unavailable','Capacity'].includes(p.Teams.GroupState));
 for(const [list,group] of [[p.Teams.Rows,false],[p.Teams.Groups,true]]){
  for(const r of rows(list)){
   need(day(r.Day)&&key(r.Partition)&&key(r.Policy)&&key(r.Profile)&&key(r.Catalog)&&metrics.includes(r.Metric));
   need(['Observed','Unknown','Unavailable','NotApplicable'].includes(r.Status)&&(r.Status==='Observed'?count(r.Value):r.Value===null));
   if(group)need(count(r.Group)&&r.Group<=12000&&(r.Category===null||key(r.Category))&&(r.Priority===null||key(r.Priority)));
  }
 }
 for(const r of rows(p.Outlook.Rows)){
  need(day(r.Day)&&/^outlook-rules-[12]\.0:[a-f0-9]{64}$/.test(r.Partition)&&r.Partition.startsWith(r.Method+':')&&actions.includes(r.State)&&deadlines.includes(r.Deadline)&&key(r.Category)&&key(r.Priority)&&count(r.Count)&&r.Count>0);
  need(r.State!=='RemovedRevision'); // Current projection never includes deleted revisions.
  if(r.Method==='outlook-rules-1.0')need(r.State==='NotEvaluated');
  if(!['PotentialAction','ResponseObserved'].includes(r.State))need(r.Deadline==='NotEvaluated');
 }
 need(['Available','Empty','Unavailable'].includes(p.Outlook.TopicState));
 need(p.Outlook.TopicState==='Unavailable'?p.Outlook.TopicFingerprint===null&&p.Outlook.Topics.length===0:/^[a-f0-9]{64}$/.test(p.Outlook.TopicFingerprint));
 for(const r of rows(p.Outlook.Topics,300)){
  need(day(r.Day)&&/^outlook-rules-[12]\.0:[a-f0-9]{64}$/.test(r.Partition)&&topicStates.includes(r.State)&&count(r.Count)&&r.Count>0&&count(r.Demand)&&r.Demand<=r.Count);
  need(r.State==='Candidate'?topicNames.includes(r.Topic):r.Topic===null);
 }
 const seen=new Set();
 for(const r of rows(p.Calendar.Days,366)){
  need(day(r.Day)&&!seen.has(r.Day)&&['ControlledComplete','Partial'].includes(r.Coverage));seen.add(r.Day);
  need([r.Occupied,r.Meeting,r.Work,r.Within].every(num)&&r.Meeting<=r.Occupied+1e-7&&r.Within<=Math.min(r.Work,r.Occupied)+1e-7);
  if(r.Coverage==='Partial')need(r.Free===null&&r.Percent===null);
  else {need(num(r.Free)&&Math.abs(r.Free+r.Within-r.Work)<1e-6);need(r.Work===0?r.Percent===null:num(r.Percent)&&Math.abs(r.Percent-100*r.Within/r.Work)<1e-6);}
 }
 need(['Available','Empty','Unavailable','Capacity'].includes(p.Calendar.NoticeState));
 for(const r of rows(p.Calendar.Notices)){
   need(['TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda'].includes(r.Surface)&&relations.includes(r.Relation)&&targets.includes(r.Target)&&count(r.Notices)&&r.Notices>0&&count(r.Candidates));
  if(r.Relation==='StableObserved')need(r.Candidates===r.Notices&&r.Target!=='NotEstablished');
  else need(r.Target==='NotEstablished');
  if(r.Relation==='NoCandidate')need(r.Candidates===0);
 }
 for(const [x,lists] of [[p.Teams,[p.Teams.Rows,p.Teams.Groups]],[p.Outlook,[p.Outlook.Rows,p.Outlook.Topics]],[p.Calendar,[p.Calendar.Days,p.Calendar.Notices]]])if(x.State==='Unavailable')need(lists.every(a=>a.length===0));
 return p;
}
function partitions(p){
 const t=new Map();
 for(const r of p.Teams.Rows)t.set(tuple(r),[r.Partition,r.Policy,r.Profile,r.Catalog].join(' · '));
 const o=new Set(p.Outlook.Rows.map(r=>r.Partition));
 return {Teams:[...t].sort((a,b)=>a[0].localeCompare(b[0])),Outlook:[...o].sort().map(v=>[v,v])};
}
function opts(p,f){
 const parts=partitions(p);
 need(f&&(!f.from||day(f.from))&&(!f.until||day(f.until))&&(!f.from||!f.until||f.from<=f.until)&&count(f.demand)&&f.demand>=1&&f.demand<=10000&&count(f.occupancy)&&f.occupancy<=100);
 need((f.teams===''||parts.Teams.some(r=>r[0]===f.teams))&&(f.outlook===''||parts.Outlook.some(r=>r[0]===f.outlook)));
 return parts;
}
const range=(r,f)=>(!f.from||r.Day>=f.from)&&(!f.until||r.Day<=f.until);
const safeAdd=(a,b)=>{const v=a+b;need(count(v));return v;};
function add(m,k,v){m.set(k,safeAdd(m.get(k)||0,v));}
function teamTotals(list){
 const x=new Map();
 for(const r of list){
  const a=x.get(r.Metric)||{n:0,unknown:false};
  if(r.Status!=='Observed')a.unknown=true;else a.n=safeAdd(a.n,r.Value);
  x.set(r.Metric,a);
 }
 const v=metrics.map(k=>x.has(k)&&!x.get(k).unknown?x.get(k).n:null);
 if(v[0]!==null&&(v[1]!==null&&v[1]>v[0]||v[2]!==null&&v[2]>v[0]||v[1]!==null&&v[2]!==null&&v[1]+v[2]>v[0]))return {Base:null,Demand:null,Uncertain:null,Valid:false};
 return {Base:v[0],Demand:v[1],Uncertain:v[2],Valid:true};
}
function mailTotals(list,partition){
 const by=new Map(),dead=new Map(),cats=new Map(),pri=new Map();let total=0;
 for(const r of list){total=safeAdd(total,r.Count);add(by,r.State,r.Count);add(cats,r.Category,r.Count);add(pri,r.Priority,r.Count);
  if(r.State==='PotentialAction')add(dead,r.Deadline,r.Count);
 }
 const known=list.length>0&&partition.startsWith('outlook-rules-2.0:');
 const n=k=>known?(by.get(k)||0):null;
 return {Base:list.length?total:null,Potential:n('PotentialAction'),Response:n('ResponseObserved'),Uncertain:n('Inconclusive'),
  Explicit:known?safeAdd(n('PotentialAction'),n('ResponseObserved')):null,Past:known?(dead.get('PastCivilDay')||0):null,States:[...by],Deadlines:[...dead],Categories:[...cats],Priorities:[...pri]};
}
function bucket(list,k){const m=new Map();for(const r of list){const v=k(r);if(!m.has(v))m.set(v,[]);m.get(v).push(r);}return m;}
function reconcile(base,detail){
 // Compare every day and metric, not just net totals; unknown cannot become zero.
 const b=bucket(base,r=>r.Day),d=bucket(detail,r=>r.Day);
 if(b.size!==d.size)return false;
 for(const [k,rr] of b){if(!d.has(k))return false;const a=teamTotals(rr),c=teamTotals(d.get(k));
  if(!a.Valid||!c.Valid||[a.Base,a.Demand,a.Uncertain].some(v=>v===null)||JSON.stringify(a)!==JSON.stringify(c))return false;
  for(const segment of bucket(d.get(k),r=>JSON.stringify([r.Group,r.Category,r.Priority])).values()){
   const x=teamTotals(segment);if(!x.Valid||[x.Base,x.Demand,x.Uncertain].some(v=>v===null))return false;
  }
 }
 return b.size>0;
}
function topicTotals(p,list,partition,f){
 const empty={State:'Unavailable',Rows:[],Fingerprint:null};
 if(!partition||!['Available','Empty'].includes(p.TopicState))return empty;
 const topics=p.Topics.filter(r=>r.Partition===partition&&range(r,f));
 const a=bucket(list,r=>r.Day),b=bucket(topics,r=>r.Day);
 if(!a.size||a.size!==b.size)return empty;
 for(const [k,rr] of a){
  const other=b.get(k);if(!other)return empty;
  const n=rr.reduce((s,r)=>safeAdd(s,r.Count),0),d=rr.filter(r=>r.Category==='OperationalDemand').reduce((s,r)=>safeAdd(s,r.Count),0);
  if(n!==other.reduce((s,r)=>safeAdd(s,r.Count),0)||d!==other.reduce((s,r)=>safeAdd(s,r.Demand),0))return empty;
 }
 const groups=bucket(topics,r=>JSON.stringify([r.State,r.Topic]));
 const values=[...groups.values()].map(rr=>({State:rr[0].State,Topic:rr[0].Topic,Count:rr.reduce((n,r)=>safeAdd(n,r.Count),0),Demand:rr.reduce((n,r)=>safeAdd(n,r.Demand),0)})).sort((a,b)=>b.Count-a.Count||a.State.localeCompare(b.State)||(a.Topic||'').localeCompare(b.Topic||''));
 return {State:'Reconciled',Rows:values,Fingerprint:p.TopicFingerprint};
}
function evaluate(p,f){
 validate(p);opts(p,f);
 const t=p.Teams.Rows.filter(r=>f.teams&&tuple(r)===f.teams&&range(r,f)),g=p.Teams.Groups.filter(r=>f.teams&&tuple(r)===f.teams&&range(r,f));
 const o=p.Outlook.Rows.filter(r=>f.outlook&&r.Partition===f.outlook&&range(r,f)),c=p.Calendar.Days.filter(r=>range(r,f));
 const tb=bucket(t,r=>r.Day),ob=bucket(o,r=>r.Day),cb=new Map(c.map(r=>[r.Day,r]));
 const dates=[...new Set([...tb.keys(),...ob.keys(),...cb.keys()])].sort();
 need(dates.length<=4000);
 const daily=dates.map(Day=>{
  const Teams=teamTotals(tb.get(Day)||[]),Outlook=mailTotals(ob.get(Day)||[],f.outlook),Calendar=cb.get(Day)||null;
  const tHit=Teams.Demand===null?null:Teams.Demand>=f.demand,oHit=Outlook.Potential===null?null:Outlook.Potential>=f.demand;
  const occupied=Calendar?.Coverage==='ControlledComplete'&&Calendar.Percent!==null?Calendar.Percent>=f.occupancy:null;
  // Positive evidence in a single channel suffices; absence/unknown never implies a negative for the other.
  const pressure=tHit===true||oHit===true?true:tHit===false&&oHit===false?false:null;
  const Signal=pressure===true&&occupied===true?'Coexistence':pressure===false||occupied===false?'ThresholdNotMet':'NotEvaluated';
  return {Day,Teams,Outlook,Calendar,Signal};
 });
 const groupState=p.Teams.GroupState==='Available'&&reconcile(t,g)?'Reconciled':'Unavailable';
 const groups=groupState==='Reconciled'?[...bucket(g,r=>r.Group)].map(([Group,rr])=>({Group,...teamTotals(rr)})).sort((a,b)=>(b.Demand??-1)-(a.Demand??-1)||a.Group-b.Group):[];
 const families=groupState==='Reconciled'?[...bucket(g,r=>r.Category??'Unknown')].map(([Category,rr])=>({Category,...teamTotals(rr)})).sort((a,b)=>a.Category.localeCompare(b.Category)):[];
 const priorities=groupState==='Reconciled'?[...bucket(g,r=>r.Priority??'Unknown')].map(([Priority,rr])=>({Priority,...teamTotals(rr)})).sort((a,b)=>a.Priority.localeCompare(b.Priority)):[];
 const notice=bucket(p.Calendar.Notices,r=>JSON.stringify([r.Surface,r.Relation,r.Target]));
 const notices=[...notice.values()].map(rr=>({Surface:rr[0].Surface,Relation:rr[0].Relation,Target:rr[0].Target,Notices:rr.reduce((n,r)=>safeAdd(n,r.Notices),0),Candidates:rr.reduce((n,r)=>safeAdd(n,r.Candidates),0)}));
 return {Teams:daily.some(r=>!r.Teams.Valid)?{Base:null,Demand:null,Uncertain:null,Valid:false}:teamTotals(t),Outlook:mailTotals(o,f.outlook),Topics:topicTotals(p.Outlook,o,f.outlook,f),GroupState:groupState,Groups:groups,Families:families,Priorities:priorities,Daily:daily,Notices:notices,NoticeState:p.Calendar.NoticeState};
}
return Object.freeze({validate,partitions,evaluate,day,tuple});
})();
if(typeof module!=='undefined'&&module.exports)module.exports=TfiWorkstream;
