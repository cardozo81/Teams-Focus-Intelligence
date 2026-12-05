'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),vm=require('node:vm');
const components=fs.readFileSync(path.resolve(__dirname,'../../src/modules/TFI.Reporting/assets/components.js'),'utf8');
const views=fs.readFileSync(path.resolve(__dirname,'../../src/modules/TFI.Reporting/assets/views.js'),'utf8');
const root='REV_CLASSIFIED_COUNT',stock='CURRENT_CLASSIFIED_COUNT';
function row(metric,cfg,group,n,category='OperationalDemand',status='Observed'){
    return {Metric:metric,MetricVersion:'1.0',Scope:metric.startsWith('CURRENT')?'Current':'RevisionHistory',Unit:'Count',Basis:'Observed',Zone:'E. South America Standard Time',Configuration:cfg,Policy:'poc-synthetic-01',Profile:'teams-01',Catalog:'1.0',Day:'2026-12-02',Category:category,Priority:'P2',Group:group,Status:status,Population:n,Numerator:n,Denominator:null};
}
const rows=[row(root,'cfg-h2',null,4),row(root,'cfg-h3',null,3),row(stock,'cfg-h2',null,4),row(stock,'cfg-h3',null,2),
    row('REV_DEMAND_COUNT','cfg-h2',null,0),row('REV_DEMAND_COUNT','cfg-h3',null,2)];
const detail=[row(root,'cfg-h2','busy',3,'ExclusiveGreeting'),row(root,'cfg-h2','relevant',1,'Inconclusive'),row(root,'cfg-h3','relevant',1,'Inconclusive'),
    row(root,'cfg-h3',null,2),row(stock,'cfg-h2','busy',3,'ExclusiveGreeting'),row(stock,'cfg-h2','relevant',1,'Inconclusive'),
    row(stock,'cfg-h3','relevant',1,'Inconclusive'),row(stock,'cfg-h3',null,1),
    row('REV_DEMAND_COUNT','cfg-h2','busy',0,'ExclusiveGreeting'),row('REV_DEMAND_COUNT','cfg-h2','relevant',0,'Inconclusive'),
    row('REV_RELEVANT_SUBJECT_SIGNAL_COUNT','cfg-h2','busy',0,'ExclusiveGreeting'),
    row('REV_RELEVANT_SUBJECT_SIGNAL_COUNT','cfg-h2','relevant',1,'Inconclusive'),
    row('REV_FORMAL_MENTION_COUNT','cfg-h2','relevant',0,'Inconclusive','Unknown'),
    row('RECEIVED_COUNT','cfg-h2','busy',3,'ExclusiveGreeting')];
const inputs={start:{value:'2026-12-02'},end:{value:'2026-12-02'},type:{value:''},direction:{value:''},cat:{value:''},pri:{value:''},group:{value:''},cfg:{value:''}};
for(const input of Object.values(inputs))input.focus=()=>{};
const model={State:'Available',Rows:rows,Detail:detail,Quality:{Coverage:'Unknown',SourceCoverage:'Unknown'},ClassificationVersions:[
    {Configuration:'cfg-h2',ClassificationVersion:'1.2'},{Configuration:'cfg-h3',ClassificationVersion:'1.3'}],
    Followup:{Version:'test',Groups:[{Group:'busy',Preference:'DoNotFollow'},{Group:'relevant',Preference:'Follow'}]}};
class FakeNode {
    constructor(tag){this.tag=tag;this.children=[];this.textContent='';this.dataset={};this.attributes={};this.events={};}
    append(...children){this.children.push(...children);}
    replaceChildren(...children){this.children=children;}
    addEventListener(key,fn){this.events[key]=fn;}
    setAttribute(key,value){this.attributes[key]=value;}
    removeAttribute(key){delete this.attributes[key];}
    focus(){}
}
function walk(node){return node instanceof FakeNode?[node,...node.children.flatMap(walk)]:[];}
const document={getElementById:id=>id==='model'?{textContent:JSON.stringify(model)}:inputs[id],createElement:tag=>new FakeNode(tag),querySelector:()=>null};
const ctx=vm.createContext({document,inputs,Node:FakeNode,render:()=>{},walk});
vm.runInContext(components+'\n'+views,ctx);
const checks=[
 ["availablePartitions().join(',')",'cfg-h2,cfg-h3'],
 ["filtered(prefix()+'CLASSIFIED_COUNT').status",'Incompatible'],
 ["partitionStatistics().map(p=>p.total.value).join(',')",'4,3'],
 ["partitionStatistics().map(p=>p.demand.value).join(',')",'0,2'],
 ["partitionStatistics()[0].groups.map(g=>g.id).join(',')",'busy,relevant'],
 ["partitionStatistics()[0].groups[0].volume.value",3],
 ["partitionStatistics()[0].groups[1].relevance.value",1],
 ["partitionStatistics()[0].groups[0].relevance.value",0],
 ["partitionStatistics()[0].groups[1].mention.status",'Unknown'],
 ["partitionStatistics()[0].groups[0].received.value",3],
 ["partitionStatistics()[0].groups[0].sent.status",'Unavailable'],
 ["groupPreference('busy')",'Não acompanhar'],
 ["groupPreference('relevant')",'Acompanhar'],
 ["groupPreference('unseen')",'Não declarada'],
 ["walk(partitionView()).some(n=>n.textContent==='Todos os métodos — partições de evidência')",true],
 ["walk(partitionView()).filter(n=>n.tag==='button'&&String(n.textContent).startsWith('Método ')).length",2],
 ["walk(partitionView()).find(n=>n.tag==='button'&&String(n.textContent).startsWith('Método 1.3')).events.click();inputs.cfg.value",'cfg-h3'],
 ["inputs.cfg.value='';state.basis='stock';partitionStatistics().map(p=>p.total.value).join(',')",'4,2'],
 ["state.basis='history';inputs.group.value='relevant';partitionStatistics().map(p=>p.total.value).join(',')",'1,1'],
 ["inputs.group.value='';inputs.cat.value='ExclusiveGreeting';partitionStatistics()[1].total.status",'Unavailable'],
 ["inputs.cat.value='';inputs.type.value='DIRECT_COUNT';partitionStatistics()[0].total.status",'Incompatible'],
 ["inputs.type.value='';inputs.cfg.value='cfg-h2';getGroups().items.length",2],
 ["getGroups().items[1].preference",'Acompanhar'],
 ["inputs.cfg.value='';inputs.start.value='2026-12-03';inputs.end.value='2026-12-03';availablePartitions().length",0],
 ["inputs.start.value='2026-12-02';inputs.end.value='2026-12-02';delete model.Followup;groupPreference('busy')",'Indisponível']
];
for(const [expression,expected] of checks)assert.equal(vm.runInContext(expression,ctx),expected,expression);
console.log('WAVE02_JS_OK casos='+checks.length);
