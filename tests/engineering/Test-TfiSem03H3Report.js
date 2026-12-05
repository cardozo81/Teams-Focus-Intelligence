'use strict';
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const vm=require('node:vm');
const source=fs.readFileSync(path.resolve(__dirname,'../../src/modules/TFI.Reporting/assets/components.js'),'utf8');
const root='REV_CLASSIFIED_COUNT';
const stock='CURRENT_CLASSIFIED_COUNT';
function row(metric,configuration,category,numerator,day='2026-12-02',status='Observed'){
    return {Metric:metric,MetricVersion:'1.0',Scope:metric.startsWith('REV')?'RevisionHistory':'Current',Unit:'Count',Basis:'Observed',Zone:'E. South America Standard Time',Configuration:configuration,Policy:'poc-synthetic-01',Profile:'teams-01',Catalog:'1.0',Day:day,Category:category,Priority:'P4',Group:'group-one',Status:status,Population:numerator,Numerator:numerator,Denominator:null};
}
const rows=[row(root,'cfg-old',null,1),row(root,'cfg-h2',null,1),row(root,'cfg-h3',null,5),row(stock,'cfg-h3',null,3)];
const detail=[row(root,'cfg-old','ExclusiveGreeting',1),row(root,'cfg-h2','ExclusiveThanks',1),row(root,'cfg-h3','OperationalDemand',1),row(root,'cfg-h3','Informational',1),row(root,'cfg-h3','Mixed',1),row(root,'cfg-h3','Social',1),row(root,'cfg-h3','NonWork',1),row(stock,'cfg-h3','Informational',1),row(stock,'cfg-h3','Social',1),row(stock,'cfg-h3','NonWork',1)];
const inputs={start:{value:'2026-12-02'},end:{value:'2026-12-02'},type:{value:''},direction:{value:''},cat:{value:''},pri:{value:''},group:{value:''},cfg:{value:''}};
const model={Rows:rows,Detail:detail,ClassificationVersions:[{Configuration:'cfg-old',ClassificationVersion:'1.0'},{Configuration:'cfg-h2',ClassificationVersion:'1.2'},{Configuration:'cfg-h3',ClassificationVersion:'1.3'}]};
const ctx=vm.createContext({document:{getElementById:id=>id==='model'?{textContent:JSON.stringify(model)}:inputs[id]},inputs});
vm.runInContext(source,ctx);
const checks=[
 ["primaryComposition().total.status","Incompatible"],
 ["inputs.cfg.value='cfg-h3';primaryComposition().values.join(',')","1,0,0,0,0,1,1,1,1,0"],
 ["primaryComposition().total.value",5],
 ["primaryComposition().categories.length",10],
 ["inputs.cat.value='Mixed';primaryComposition().values.join(',')","0,0,0,0,0,0,1,0,0,0"],
 ["inputs.cat.value='';state.basis='stock';primaryComposition().values.join(',')","0,0,0,0,0,1,0,1,1,0"],
 ["state.basis='history';inputs.cfg.value='cfg-h2';primaryComposition().values.join(',')","0,0,1,0,0,0"],
 ["primaryComposition().categories.length",6],
 ["inputs.cfg.value='cfg-old';primaryComposition().values.join(',')","0,1,0"],
 ["primaryComposition().categories.length",3],
 ["inputs.cfg.value='cfg-h3';inputs.type.value='DIRECT_COUNT';primaryComposition().total.status","Incompatible"],
 ["inputs.type.value='';inputs.start.value='2026-12-03';inputs.end.value='2026-12-03';primaryComposition().total.status","Unavailable"],
 ["inputs.start.value='2026-12-02';inputs.end.value='2026-12-02';detail[3].Numerator=9;primaryComposition().values",null],
 ["detail[3].Numerator=1;detail[3].Status='Unknown';primaryComposition().values",null],
 ["detail[3].Status='Observed';classificationVersions.get('cfg-h3')","1.3"]
];
for(const [expression,expected] of checks)assert.equal(vm.runInContext(expression,ctx),expected,expression);
console.log('SEM03H3_JS_OK casos='+checks.length);
