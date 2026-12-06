'use strict';
const fs=require('node:fs');const path=require('node:path');
function contrasts(v,c){
 const slice=(s,a,b)=>{const x=s.indexOf(a),y=s.indexOf(b,x);if(x<0||y<=x)throw Error(a);return s.slice(x,y)};
 const make=new Function('prefix',slice(c,'function versionKey(','function filtered(')+slice(v,'function groupCadence(','function groupCadencePanel(')+'return groupCadence;');
 let basis='REV_';const f=make(()=>basis);
 const row=(metric,Day,Numerator,extras={})=>({Metric:metric,Day,Numerator,Population:Numerator,Unit:'Count',Status:'Observed',Group:'g',Configuration:'a',Policy:'p',Profile:'p',Catalog:'c',MetricVersion:'1',Scope:'Group',Basis:'Observed',Zone:'z',...extras});
 const observed=value=>({status:'Observed',value});
 const group={id:'g',volume:observed(5),demand:observed(3)};
 const rows=[row('REV_CLASSIFIED_COUNT','2026-12-01',2),row('REV_CLASSIFIED_COUNT','2026-12-01',1),row('REV_CLASSIFIED_COUNT','2026-12-03',2),row('REV_DEMAND_COUNT','2026-12-01',2),row('REV_DEMAND_COUNT','2026-12-03',1),row('REV_CLASSIFIED_COUNT','2026-12-02',12,{Group:'other'})];
 let n=0;const eq=(a,b,label)=>{if(JSON.stringify(a)!==JSON.stringify(b))throw Error(label+JSON.stringify(a));n++};
 const none={days:null,peak:null,demandDays:null};
 eq(f(group,rows),{days:2,peak:3,demandDays:2},'day grouping');
 eq(f({...group,volume:observed(6)},rows),none,'volume mismatch');
 eq(f({...group,volume:{status:'Incompatible',value:null}},rows),none,'incompatible');
 eq(f({...group,demand:{status:'Unknown',value:null}},rows),{days:2,peak:3,demandDays:null},'unknown demand');
 eq(f({...group,demand:observed(4)},rows),{days:2,peak:3,demandDays:null},'demand mismatch');
 eq(f(group,rows.map((r,i)=>i===1?{...r,Configuration:'b'}:r)),none,'different configuration');
 eq(f(group,rows.map((r,i)=>i===1?{...r,Status:'Unknown'}:r)),none,'unknown day');
 eq(f(group,rows.map((r,i)=>i===4?{...r,Policy:'different'}:r)),{days:2,peak:3,demandDays:null},'different policy');
 eq(f({...group,volume:observed(0)},[]),none,'zero materialization');
 basis='CURRENT_';eq(f(group,rows),none,'stock separate');
 eq(f(group,rows.map(r=>({...r,Metric:r.Metric.replace('REV_','CURRENT_')}))),{days:2,peak:3,demandDays:2},'stock present');
 return n;
}
const dir=path.join(__dirname,'../../src/modules/TFI.Reporting/assets');
console.log('TFI_6C_CADENCE_OK checks='+contrasts(fs.readFileSync(path.join(dir,'views.js'),'utf8'),fs.readFileSync(path.join(dir,'components.js'),'utf8')));
