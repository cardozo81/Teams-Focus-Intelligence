'use strict';
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const engine=require('../../src/modules/TFI.Reporting/assets/workstream-analysis.js');
function runTests(E,now=()=>Date.now()){
 const checks=[];
 const eq=(a,b,label)=>{if(JSON.stringify(a)!==JSON.stringify(b))throw Error(label+' expected='+JSON.stringify(b)+' actual='+JSON.stringify(a));checks.push(label);};
 const reject=(fn,label)=>{let rejected=false;try{fn();}catch{rejected=true;}eq(rejected,true,label);};
 const clone=x=>JSON.parse(JSON.stringify(x));
 const days=['2026-12-07','2026-12-08','2026-12-09','2026-12-10','2026-12-11'];
 const t=(Day,Metric,Value,Partition='cfg-1',Status='Observed')=>({Day,Partition,Policy:'policy-1',Profile:'profile-1',Catalog:'catalog-1',Metric,Status,Value});
 const three=(d,n,a,u,c='cfg-1')=>['CURRENT_CLASSIFIED_COUNT','CURRENT_DEMAND_COUNT','CURRENT_INCONCLUSIVE_COUNT'].map((m,i)=>t(d,m,[n,a,u][i],c));
 const legacy='outlook-rules-1.0:'+'a'.repeat(64),modern='outlook-rules-2.0:'+'b'.repeat(64);
 const mail=(Day,State,Count,Deadline='NotEvaluated',Partition=modern)=>({Day,Partition,Method:Partition.split(':')[0],State,Deadline,Category:State==='Inconclusive'?'Inconclusive':State==='NotEvaluated'?'Informational':'OperationalDemand',Priority:'P2',Count});
 const cal=(Day,Coverage,Work,Within,Occupied=Within)=>({Day,Coverage,Work,Within,Occupied,Meeting:Occupied,Free:Coverage==='Partial'?null:Work-Within,Percent:Coverage==='Partial'||Work===0?null:100*Within/Work});
 const data={Schema:'TFI.Workstream/1.0',Zone:'America/Sao_Paulo',
 Teams:{State:'Available',Reason:'None',Rows:[...three(days[0],8,4,1),...three(days[1],2,0,1),...three(days[2],5,3,0),...three(days[0],50,40,0,'cfg-2')],Groups:[],GroupState:'Available'},
 Outlook:{State:'Available',Reason:'None',Rows:[mail(days[0],'PotentialAction',2,'PastCivilDay'),mail(days[0],'ResponseObserved',1,'FutureCivilDay'),mail(days[0],'Inconclusive',1),mail(days[1],'NoActionEvidence',2),mail(days[2],'PotentialAction',3,'SameCivilDay'),mail(days[3],'NotEvaluated',10,'NotEvaluated',legacy)],TopicState:'Available',TopicFingerprint:'c'.repeat(64),Topics:[{Day:days[0],Partition:modern,State:'Candidate',Topic:'Reports',Count:3,Demand:3},{Day:days[0],Partition:modern,State:'Ambiguous',Topic:null,Count:1,Demand:0},{Day:days[1],Partition:modern,State:'Unclassified',Topic:null,Count:2,Demand:2},{Day:days[2],Partition:modern,State:'Candidate',Topic:'Documents',Count:3,Demand:3},{Day:days[3],Partition:legacy,State:'UnknownText',Topic:null,Count:10,Demand:0}]},
 Calendar:{State:'Partial',Reason:'None',Days:[cal(days[0],'ControlledComplete',480,420),cal(days[1],'ControlledComplete',480,400),cal(days[2],'Partial',480,470),cal(days[3],'ControlledComplete',0,0,50),cal(days[4],'ControlledComplete',480,100)],
 Notices:[{Surface:'TeamsAgenda',Relation:'StableObserved',Target:'TargetObserved',Notices:2,Candidates:2},{Surface:'TeamsAgenda',Relation:'StableObserved',Target:'TargetObserved',Notices:1,Candidates:1},{Surface:'OutlookAgenda',Relation:'MultipleCandidates',Target:'NotEstablished',Notices:1,Candidates:2}],NoticeState:'Available'}};
 const detail=(r,g,cat='OperationalDemand',pri='P2')=>({...r,Group:g,Category:cat,Priority:pri});
 data.Teams.Groups=[...three(days[0],5,4,1).map(r=>detail(r,1)),...three(days[0],3,0,0).map(r=>detail(r,0,'Informational','P4')),...three(days[1],2,0,1).map(r=>detail(r,1,'Inconclusive','PX')),...three(days[2],5,3,0).map(r=>detail(r,2)),...three(days[0],50,40,0,'cfg-2').map(r=>detail(r,3))];
 const f={from:'',until:'',teams:E.tuple(data.Teams.Rows[0]),outlook:modern,demand:3,occupancy:75};
 let a=E.evaluate(data,f);
 eq(a.Teams,{Base:15,Demand:7,Uncertain:2,Valid:true},'Teams isolated partition');
 eq(a.Outlook.Base,9,'mail isolated partition');
 eq(a.Outlook.Explicit,6,'explicit requests with and without observed reply');
 eq(a.Outlook.Potential,5,'potential action distinct from reply');
 eq(a.Outlook.Response,1,'reply evidence not task closure');
 eq(a.Outlook.Past,2,'past day only for potential action');
 eq(a.Topics.State,'Reconciled','topic counts reconcile with action population');
 eq(a.Topics.Rows.map(x=>[x.Topic,x.Count]),[['Documents',3],['Reports',3],[null,2],[null,1]],'topic groups and abstentions separate');
 eq(a.GroupState,'Reconciled','detail reconciles daily and metric');
 eq(a.Groups.map(x=>[x.Group,x.Base,x.Demand]),[[1,7,4],[2,5,3],[0,3,0]],'group ordinal and unknown group retained');
 eq(a.Families.map(x=>[x.Category,x.Base]),[['Inconclusive',2],['Informational',3],['OperationalDemand',10]],'families use detail counts');
 eq(a.Priorities.map(x=>[x.Priority,x.Base]),[['P2',10],['P4',3],['PX',2]],'priorities separate from family');
 eq(a.Daily.map(x=>x.Signal),['Coexistence','ThresholdNotMet','NotEvaluated','NotEvaluated','ThresholdNotMet'],'independently specified daily reference');
 eq(a.Daily[3].Calendar.Percent,null,'non-working day not zero percent');
 eq(a.Daily[4].Teams.Base,null,'missing day not zero');
 eq(a.Notices.map(x=>[x.Notices,x.Candidates]),[[3,3],[1,2]],'notice candidates separate unit');
 a=E.evaluate(data,{...f,from:days[1],until:days[1]});
 eq(a.Teams.Base,2,'inclusive one-day Teams');
 eq(a.Outlook.Base,2,'inclusive one-day Outlook');
 eq(a.Daily.length,1,'calendar same civil day');
 eq(a.Notices.length,2,'notice snapshot unaffected by daily window');
 a=E.evaluate(data,{...f,teams:'',outlook:legacy});
 eq(a.Teams.Base,null,'unselected Teams not combined');
 eq(a.Outlook.Base,10,'legacy volume available');
 eq(a.Outlook.Potential,null,'legacy explicit action unknown');
 eq(a.Topics.Rows[0].State,'UnknownText','legacy topic evidence independent of action classification');
 const topicMismatch=clone(data);topicMismatch.Outlook.Topics[0].Count++;
 eq(E.evaluate(topicMismatch,f).Topics.State,'Unavailable','topic population mismatch fails closed');
 const demandMismatch=clone(data);demandMismatch.Outlook.Topics[0].Demand--;
 eq(E.evaluate(demandMismatch,f).Topics.State,'Unavailable','topic demand reconciliation');
 a=E.evaluate(data,{...f,teams:E.tuple(data.Teams.Rows.at(-1))});
 eq(a.Teams.Base,50,'other Teams partition');
 const wrong=clone(data);wrong.Teams.Groups[0].Value++;
 a=E.evaluate(wrong,f);eq(a.GroupState,'Unavailable','detail mismatch withholds grouping');eq(a.Teams.Base,15,'detail mismatch preserves independent total');
 const unknown=clone(data);unknown.Teams.Rows[1].Status='Unknown';unknown.Teams.Rows[1].Value=null;
 a=E.evaluate(unknown,f);eq(a.Teams.Demand,null,'unknown metric does not become zero');eq(a.GroupState,'Unavailable','unknown cannot reconcile');
 const invalid=clone(data);invalid.Teams.Rows[1].Value=900;
 a=E.evaluate(invalid,f);eq(a.Daily[0].Teams.Valid,false,'impossible demand invalidates daily partition');eq(a.Teams.Base,null,'invalid day withholds aggregate');
 const offset=clone(data);offset.Teams.Groups[0].Value++;offset.Teams.Groups[6].Value--;
 eq(E.evaluate(offset,f).GroupState,'Unavailable','offsetting discrepancies cannot net away');
 const partial=clone(data);partial.Teams.State='Unavailable';partial.Teams.Rows=[];partial.Teams.Groups=[];partial.Teams.GroupState='Unavailable';
 eq(E.evaluate(partial,{...f,teams:''}).Teams.Base,null,'absent source remains null');
 const no=clone(data);for(const x of [no.Teams,no.Outlook,no.Calendar]){x.State='Unavailable';x.Reason='NotPublished';}no.Teams.Rows=[];no.Teams.Groups=[];no.Teams.GroupState='Unavailable';no.Outlook.Rows=[];no.Outlook.Topics=[];no.Outlook.TopicState='Unavailable';no.Outlook.TopicFingerprint=null;no.Calendar.Days=[];no.Calendar.Notices=[];no.Calendar.NoticeState='Unavailable';
 eq(E.evaluate(no,{...f,teams:'',outlook:''}).Daily.length,0,'all unavailable');
 for(const [patch,label] of [[{from:'2026-02-30'},'invalid civil date'],[{from:days[2],until:days[0]},'inverted range'],[{demand:0},'zero demand threshold'],[{occupancy:101},'invalid percent'],[{teams:'unknown'},'unknown partition'],[{outlook:'unknown'},'unknown mail partition']])reject(()=>E.evaluate(data,{...f,...patch}),label);
 for(const [change,label] of [[p=>p.Calendar.Days[2].Percent=99,'partial coverage percent rejected'],[p=>p.Calendar.Days.push(p.Calendar.Days[0]),'duplicate calendar day rejected'],[p=>p.Calendar.Notices[0].Candidates=3,'stable target count rejected'],[p=>p.Outlook.Rows[0].State='RemovedRevision','deleted stock rejected'],[p=>p.Outlook.Rows.at(-1).State='PotentialAction','legacy demand rejected'],[p=>p.Teams.Rows[0].Value=-1,'negative metric rejected'],[p=>p.Teams.Rows[0].Partition='<script>','invalid partition rejected'],[p=>p.Teams.Groups[0].Group=-1,'invalid ordinal rejected'],[p=>p.Outlook.Rows[0].Count=1.5,'fractional mail count rejected']]){const q=clone(data);change(q);reject(()=>E.evaluate(q,f),label);}
 // Stress projection only. Does not measure acquisition, SQLite or representative operational performance.
 const scale=clone(no);scale.Teams.State='Available';scale.Teams.Reason='None';scale.Teams.GroupState='Available';scale.Outlook.State='Available';scale.Outlook.Reason='None';
 for(let i=0;i<4000;i++){const day=new Date(Date.UTC(2020,0,1+i)).toISOString().slice(0,10);const rr=three(day,3,1,1);scale.Teams.Rows.push(...rr);scale.Teams.Groups.push(...rr.map(r=>detail(r,i%20+1)));for(let j=0;j<3;j++)scale.Outlook.Rows.push(mail(day,'PotentialAction',1,'NoExplicitDeadline'));}
 const start=now();const v=E.evaluate(scale,{...f,occupancy:75});const elapsed=now()-start;
 eq(v.Teams.Base,12000,'stress base');eq(v.Teams.Demand,4000,'stress demand');eq(v.Outlook.Base,12000,'stress mail');eq(v.Daily.length,4000,'stress dates');eq(v.Groups.length,20,'stress grouping');eq(v.GroupState,'Reconciled','stress reconciliation');
 scale.Teams.Rows.push(scale.Teams.Rows[0]);reject(()=>E.evaluate(scale,f),'capacity fails closed');
 return {checks,elapsed,stressRows:36000,fixture:data};
}
function runUiTests(E,source,data){
 const checks=[];
 const eq=(a,b,label)=>{if(JSON.stringify(a)!==JSON.stringify(b))throw Error(label+' expected='+JSON.stringify(b)+' actual='+JSON.stringify(a));checks.push(label);};
 class Node {
  constructor(tag){this.tag=tag;this.children=[];this.attrs={};this.events={};this.value='';this.open=false;this.disabled=false;this._text='';}
  get textContent(){return this._text+this.children.map(x=>x.textContent).join('');}
  set textContent(v){this.children=[];this._text=String(v);}
  append(...nodes){this.children.push(...nodes);}
  replaceChildren(...nodes){this._text='';this.children=[...nodes];}
  setAttribute(k,v){this.attrs[k]=String(v);}
  addEventListener(k,fn){(this.events[k]??=[]).push(fn);}
  fire(k){for(const fn of this.events[k]||[])fn({target:this});}
 }
 const ids=new Map();
 for(const id of ['workstream-projection','workstream-panel','ws-results','ws-status','ws-from','ws-until','ws-teams','ws-outlook','ws-demand','ws-occupancy','ws-reset'])ids.set(id,new Node(id));
 const $=id=>ids.get(id),find=(root,tag)=>[...(root.tag===tag?[root]:[]),...root.children.flatMap(n=>find(n,tag))];
 $('workstream-projection').textContent=JSON.stringify(data);$('ws-demand').value='3';$('ws-occupancy').value='75';
 Function('document','TfiWorkstream',source)({getElementById:$,createElement:tag=>new Node(tag)},E);
 eq($('ws-results').children.length,0,'deferred rendering while closed');
 eq($('ws-teams').children.length,3,'partition options');
 eq($('ws-outlook').children.length,3,'mail options');
 $('ws-teams').value=E.tuple(data.Teams.Rows[0]);$('ws-outlook').value=data.Outlook.Rows[0].Partition;
 $('workstream-panel').open=true;$('workstream-panel').fire('toggle');
 const box=$('ws-results');
 eq(find(box,'table').length,11,'eleven distinct detail tables');
 eq(find(box,'article').length,5,'five summary cards');
 eq(box.textContent.includes('Relatórios'),true,'topic label rendered');
 eq(box.textContent.includes('Coexistência de sinais'),true,'signal rendered');
 eq(box.textContent.includes('Resposta observada'),true,'response distinct');
 eq(find(box,'th').every(x=>x.scope==='col'),true,'column header scope');
 $('ws-from').value='31/02/2026';$('ws-from').fire('change');
 eq(box.children.length,0,'invalid recorte clears stale output');
 eq($('ws-status').textContent.includes('Recorte inválido'),true,'invalid recorte announced');
 $('ws-reset').fire('click');
 eq($('ws-from').value,'','reset date');
 eq($('ws-teams').value,'','reset does not merge partitions');
 eq($('ws-outlook').value,'','reset does not merge mail partitions');
 eq($('ws-demand').value,'3','reset demand threshold');
 eq($('ws-occupancy').value,'75','reset occupation threshold');
 eq(find(box,'table').length,11,'reset restores valid presentation');
 return checks;
}
function verifyPublishedHtml(E,file){
 const html=fs.readFileSync(file,'utf8');
 const match=html.match(/<script type="application\/json" id="workstream-projection">([^<]*)<\/script>/);
 assert(match,'missing projection');
 const p=E.validate(JSON.parse(match[1]));
 const parts=E.partitions(p);
 assert(parts.Teams.length>0&&parts.Outlook.length>0&&p.Calendar.Days.length>0,'all source projections');
 assert(p.Teams.State!=='Unavailable'&&p.Outlook.State!=='Unavailable'&&p.Calendar.State!=='Unavailable');
 for(const [part] of parts.Teams){
  const v=E.evaluate(p,{from:'',until:'',teams:part,outlook:'',demand:3,occupancy:75});
  assert(v.Teams.Valid&&v.Teams.Base!==null&&v.Teams.Base>0);
  assert.equal(v.GroupState,'Reconciled');
 }
 assert(p.Calendar.NoticeState==='Available');
 const modern=parts.Outlook.find(x=>x[0].startsWith('outlook-rules-2.0:'));
 assert(modern,'modern semantic partition');
 const v=E.evaluate(p,{from:'',until:'',teams:parts.Teams[0][0],outlook:modern[0],demand:3,occupancy:75});
 assert(v.Outlook.Base>0&&v.Outlook.Potential!==null&&v.Notices.length>0);
 assert.equal(v.Topics.State,'Reconciled','topic corpus and revision projection reconciled');
 assert(v.Topics.Rows.some(r=>r.State==='Candidate'),'known lexical topics');
 console.log('TFI_7B_PAYLOAD_OK teamsPartitions='+parts.Teams.length+' outlookPartitions='+parts.Outlook.length+' days='+v.Daily.length+' groups='+v.Groups.length);
}
if(require.main===module&&process.argv[2]==='--payload-only'){
 verifyPublishedHtml(engine,process.argv[3]);
}else if(require.main===module){
 const r=runTests(engine);
 const ui=fs.readFileSync(path.resolve(__dirname,'../../src/modules/TFI.Reporting/assets/workstream-ui.js'),'utf8');
 const uiChecks=runUiTests(engine,ui,r.fixture);
 console.log('TFI_7B_JS_OK checks='+r.checks.length+' UI_SIM='+uiChecks.length+' stressRows='+r.stressRows+' analyticMs='+r.elapsed);
 if(process.argv[2])verifyPublishedHtml(engine,process.argv[2]);
}
