'use strict';
// Contrastes do renderizador efetivamente versionado, DOM mínimo simulado.
const fs=require('node:fs');
const path=require('node:path');
function runActionContrasts(source) {
    const start=source.indexOf(' function renderAction(');
    const end=source.indexOf(' function render(){',start);
    if(start<0||end<=start)throw Error('renderAction ausente');
    const actionCode=source.slice(start,end);
    const make=new Function('by','document','keys','isDate','number','kpi','barChart','partition',actionCode+'\nreturn renderAction;');
    let checks=0;
    function check(ok,label){if(!ok)throw Error(label);checks++;}
    const inputs={basis:{value:'Current'},partition:{value:'outlook-rules-2.0:a'},priority:{value:''},from:{value:''},until:{value:''},'action-state':{value:''},
        'action-total':{textContent:''},'action-recap':{children:[],replaceChildren(){this.children=[]},append(v){this.children.push(v)}}};
    function row(opts={}){return {hidden:false,dataset:{basis:'Current',partition:'outlook-rules-2.0:a',day:'2026-12-01',priority:'P2',
        actionState:'PotentialAction',deadlineState:'PastCivilDay',age:'5',value:'2',...opts}}}
    const list=[row(),row({actionState:'ResponseObserved',deadlineState:'SameCivilDay',age:'0',priority:'P1',value:'1'}),
        row({actionState:'Inconclusive',deadlineState:'NotEvaluated',age:'',value:'3'}),
        row({basis:'History',value:'4'}),row({partition:'outlook-rules-1.0:b',actionState:'NotEvaluated',deadlineState:'NotEvaluated',age:'',value:'6'}),
        row({actionState:'PotentialAction',deadlineState:'NoExplicitDeadline',age:'',day:'2026-12-03',value:'1'}),
        row({actionState:'NoActionEvidence',deadlineState:'NotEvaluated',age:'',value:'5'})];
    const charts={};
    const render=make(id=>inputs[id],{querySelectorAll:selector=>selector==='#mail-action-outrows tr'?list:[]},
        ['basis','partition','priority','from','until'],k=>k==='from'||k==='until',new Intl.NumberFormat('pt-BR'),(label,v)=>({label,v}),
        (id,map,total)=>{charts[id]={values:Object.fromEntries(map),total}},inputs.partition);
    const card=label=>inputs['action-recap'].children.find(x=>x.label===label)?.v;
    render(true,true,'','');
    check(card('Registros no recorte')==='12','denominador ponderado por quantidade');
    check(card('Ação potencial')==='3'&&card('Resposta observada')==='1','resposta não soma pendência potencial');
    check(card('Ação potencial com dia do prazo transcorrido')==='2','dia transcorrido apenas para ação potencial');
    check(charts['action-state-chart'].total===12&&charts['action-deadline-chart'].total===4&&charts['action-age-chart'].total===4,'denominadores distintos e explícitos');
    check(charts['action-age-chart'].values.Desconhecido===1&&charts['action-age-chart'].values['3–7 dias']===2,'idade nula não vira zero');
    check(list[3].hidden&&list[4].hidden,'separação de estoque e partições');
    inputs['action-state'].value='ResponseObserved';render(true,true,'','');
    check(card('Registros no recorte')==='1'&&card('Ação potencial')==='0'&&card('Resposta observada')==='1','filtro de estado');
    inputs['action-state'].value='';inputs.priority.value='P1';render(true,true,'','');
    check(card('Registros no recorte')==='1'&&list[0].hidden,'filtro combinado de prioridade');
    inputs.priority.value='';render(true,true,'2026-12-03','2026-12-03');
    check(card('Registros no recorte')==='1'&&charts['action-age-chart'].values.Desconhecido===1,'corte civil inclusivo');
    inputs.basis.value='History';render(true,true,'','');
    check(card('Registros no recorte')==='4'&&list[0].hidden,'histórico não mistura estoque');
    inputs.basis.value='Current';inputs.partition.value='outlook-rules-1.0:b';render(true,true,'','');
    check(card('Registros no recorte')==='6'&&card('Ação potencial')==='Não avaliado'&&card('Não avaliados')==='6','legado não aferido');
    render(false,true,'','');
    check(inputs['action-recap'].children.length===0&&list.every(r=>r.hidden)&&charts['action-state-chart'].total===0,'data inválida não apresenta zeros de negócio');
    render(true,false,'','');
    check(inputs['action-recap'].children.length===0&&inputs['action-total'].textContent==='Partição indisponível.','partição indisponível');
    delete inputs['action-state'];render(true,true,'','');check(true,'compatibilidade sem painel opcional');
    return checks;
}
const source=fs.readFileSync(path.join(__dirname,'../../src/modules/TFI.Reporting/assets/multichannel.js'),'utf8');
console.log('TFI_6C_DOM_OK checks='+runActionContrasts(source));
