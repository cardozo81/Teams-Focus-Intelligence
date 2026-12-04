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
const rows=[row(root,'cfg-old',null,1),row(root,'cfg-h1',null,4),row(stock,'cfg-h1',null,2)];
const detail=[row(root,'cfg-old','ExclusiveGreeting',1),row(root,'cfg-h1','ExclusiveThanks',1),row(root,'cfg-h1','ExclusiveFarewell',1),row(root,'cfg-h1','SimpleAcknowledgment',2),row(stock,'cfg-h1','ExclusiveThanks',0),row(stock,'cfg-h1','ExclusiveFarewell',0),row(stock,'cfg-h1','SimpleAcknowledgment',2)];
const inputs={start:{value:'2026-12-02'},end:{value:'2026-12-02'},type:{value:''},direction:{value:''},cat:{value:''},pri:{value:''},group:{value:''},cfg:{value:''}};
const model={Rows:rows,Detail:detail,ClassificationVersions:[{Configuration:'cfg-old',ClassificationVersion:'1.0'},{Configuration:'cfg-h1',ClassificationVersion:'1.1'}]};
const ctx=vm.createContext({document:{getElementById:id=>id==='model'?{textContent:JSON.stringify(model)}:inputs[id]},inputs});
vm.runInContext(source,ctx);
const checks=[
 ["primaryComposition().total.status","Incompatible"],
 ["inputs.cfg.value='cfg-h1';primaryComposition().values.join(',')","0,0,1,1,2,0"],
 ["primaryComposition().total.value",4],
 ["inputs.cat.value='ExclusiveThanks';primaryComposition().values.join(',')","0,0,1,0,0,0"],
 ["inputs.cat.value='';state.basis='stock';primaryComposition().values.join(',')","0,0,0,0,2,0"],
 ["state.basis='history';inputs.cfg.value='cfg-old';primaryComposition().values.join(',')","0,1,0,0,0,0"],
 ["inputs.cfg.value='cfg-h1';inputs.type.value='DIRECT_COUNT';primaryComposition().total.status","Incompatible"],
 ["inputs.type.value='';inputs.start.value='2026-12-03';inputs.end.value='2026-12-03';primaryComposition().total.status","Unavailable"],
 ["inputs.start.value='2026-12-02';inputs.end.value='2026-12-02';detail[1].Numerator=9;primaryComposition().values",null],
 ["detail[1].Numerator=1;detail[1].Status='Unknown';primaryComposition().values",null],
 ["detail[1].Status='Observed';classificationVersions.get('cfg-h1')","1.1"]
];
for(const [expression,expected] of checks)assert.equal(vm.runInContext(expression,ctx),expected,expression);
console.log('SEM03H1_JS_OK casos='+checks.length);
