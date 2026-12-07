'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');

const [output]=process.argv.slice(2);
if(!output)throw Error('Informe o arquivo HTML de saída');
const source=fs.readFileSync(path.join(__dirname,'../../synthetic-data/demand/review/cases.v1.json'));
const corpus=createHash('sha256').update(source).digest('hex');
if(corpus!=='55299b29ad2f6bfc139b9939ecadf13a6957d822a5679502a4d08e33b04bdb4e')throw Error('Referência divergente');
const {Version,Cases}=JSON.parse(source);
const model=JSON.stringify({Version,Corpus:corpus,Cases}).replace(/[<>&]/g,c=>'\\u'+c.charCodeAt(0).toString(16).padStart(4,'0'));
function run(){
    const input=JSON.parse(document.getElementById('review-data').textContent);
    const form=document.getElementById('review-form'),container=document.getElementById('cases'),status=document.getElementById('review-status');
    const links=[['Proven','Comprovado'],['Candidate','Candidato'],['Multiple','Múltiplo'],['Contradictory','Contraditório'],['NoEvidence','Sem evidência verificável']];
    function element(tag,text){
        const node=document.createElement(tag);
        if(text!==undefined)node.textContent=text;
        return node;
    }
    const controls=[];
    for(const row of input.Cases){
        const card=element('fieldset'),title=element('legend','Caso '+row.Id);
        card.append(title,element('p',row.Evidence));
        const selects=[];
        for(const [key,label,options] of [
            ['Link','Estado da associação',links],
            ['Merge','Há evidência para consolidar solicitações?', [['yes','Sim'],['no','Não']]],
            ['Completion','Há conclusão explícita vigente?', [['yes','Sim'],['no','Não']]]
        ]){
            const field=element('label',label),select=element('select'),desc=element('small',
                key==='Link'?'Use a opção sem evidência quando falta base verificável.':key==='Merge'?'Considere apenas identidade direta do trabalho.':'Resposta ou prazo transcorrido são evidências distintas.');
            select.required=true;
            desc.id='hint_'+row.Id+'_'+key;select.setAttribute('aria-describedby',desc.id);
            const blank=element('option','Selecione');blank.value='';select.append(blank);
            for(const [value,text] of options){const opt=element('option',text);opt.value=value;select.append(opt);}
            field.append(select,desc);card.append(field);selects.push(select);
        }
        controls.push({id:row.Id,selects});container.append(card);
    }
    form.addEventListener('submit',event=>{
        event.preventDefault();
        if(!form.reportValidity())return;
        const label=controls.map(({id,selects:[link,merge,completion]})=>({Id:id,Link:link.value,Merge:merge.value==='yes',Completion:completion.value==='yes'}));
        const reviewer=document.getElementById('reviewer').value;
        const value={Schema:'TFI.Demand.BlindReview/1.0',Version:input.Version,Corpus:input.Corpus,Reviewer:reviewer,Labels:label};
        const objectUrl=URL.createObjectURL(new Blob([JSON.stringify(value,null,2)+'\n'],{type:'application/json'}));
        const a=element('a');a.href=objectUrl;a.download='tfi-labels-'+reviewer+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(objectUrl),0);
        status.textContent='Rótulos prontos para conferência nativa.';
    });
}
const script='('+run.toString()+')();';
const css=':root{font:16px/1.5 Segoe UI,Arial,sans-serif;color:#202b38;background:#f5f6f8}body{margin:0}main{max-width:960px;margin:auto;padding:24px}fieldset{margin:0 0 18px;padding:16px;background:white;border:1px solid #ccd4dc;border-radius:8px}label{display:block;margin:7px 0}input,select,button{font:inherit;max-width:100%;padding:5px;color:inherit}small{display:block;color:#596775}legend,h1{color:#345882}code{overflow-wrap:anywhere}button{background:white;border:1px solid #466a9b;border-radius:6px}';
const hash=s=>createHash('sha256').update(s,'utf8').digest('base64');
const html='<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'+
    '<meta http-equiv="Content-Security-Policy" content="default-src \'none\';connect-src \'none\';script-src \'sha256-'+hash(script)+'\';style-src \'sha256-'+hash(css)+'\';base-uri \'none\';form-action \'none\'">'+
    '<title>TFI · Revisão cega de associações</title><style>'+css+'</style><main><h1>Revisão cega de associações</h1>'+
    '<p>Leia cada cenário sintético e registre três decisões. Use a referência direta de revisão para confirmação, preserve alternativas e sinalize evidência insuficiente.</p>'+
    '<p>Versão <code>'+Version+'</code> · <code>'+corpus+'</code></p>'+
    '<form id="review-form"><label for="reviewer">Alias do revisor</label><input id="reviewer" required pattern="[a-z0-9][a-z0-9-]{0,31}" maxlength="32" aria-describedby="hint_reviewer"><small id="hint_reviewer">Use um alias sem nome pessoal. Cada revisor exporta seu próprio arquivo, associado à referência acima.</small>'+
    '<div id="cases"></div><button type="submit">Exportar rótulos</button><p id="review-status" role="status"></p></form></main>'+
    '<script type="application/json" id="review-data">'+model+'</script><script>'+script+'</script></html>';
fs.writeFileSync(output,html,{encoding:'utf8',flag:'wx'});
console.log('TFI_7D_BLIND_INSTRUMENT '+corpus);
