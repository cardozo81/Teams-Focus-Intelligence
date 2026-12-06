'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {execFileSync,spawn}=require('node:child_process');
const {createHash}=require('node:crypto');
const {pathToFileURL}=require('node:url');
const {setTimeout:delay}=require('node:timers/promises');
const {trackChrome,ownedProfile,finishChrome,withTeardown}=require('./TfiChromeTeardown');

function verifyCsp(html) {
    const [,policy]=html.match(/http-equiv="Content-Security-Policy" content="([^"]+)"/);
    assert(policy.includes("connect-src 'none'")&&!policy.includes('unsafe-inline'));
    assert(!/<iframe\b|<(?:script[^>]+src|link[^>]+href)\s*=/i.test(html));
    for(const tag of ['script','style']){
        const [,asset]=html.match(new RegExp('<'+tag+'>([\\s\\S]*?)</'+tag+'>'));
        assert(policy.includes('sha256-'+createHash('sha256').update(asset).digest('base64')));
    }
}

function candidateEditor(reportHtml) {
    const candidate='d71d3a8fe3d8fbcf20b1d392903f15fe19bc4c92';
    const repo=path.resolve(__dirname,'../..');
    const blob=file=>execFileSync('git',['show',candidate+':'+file],{cwd:repo,encoding:'utf8'});
    const bytes=createHash('sha256').update(reportHtml).digest('hex');
    assert.equal(bytes,'0d0f933e956ebe62a48fe2138e271db8e5ac7058e7314282e827722de3cf1acb');
    const assets='src/modules/TFI.Reporting/assets/';
    const script=['components.js','views.js','agenda-analysis.js','agenda-ui.js','multichannel.js','navigation.js'];
    const style=['report.css','multichannel.css','agenda.css'];
    for(const [tag,files] of [['script',script],['style',style]]){
        const [,embedded]=reportHtml.match(new RegExp('<'+tag+'>([\\s\\S]*?)</'+tag+'>'));
        assert.equal(embedded,files.map(file=>blob(assets+file).replace(/\r\n/g,'\n')).join('\n'),'ativos candidatos '+tag);
    }
    console.log('TFI_6C_ARTIFACT SHA='+candidate+' SHA256='+bytes+' ASSETS=match');
    return blob('src/operational/editor.html');
}

async function run(report,browser,editor,wave06f) {
    const wave=wave06f?'TFI_6F':'TFI_6C';
    const reportBytes=fs.readFileSync(report);
    const reportHtml=reportBytes.toString('utf8');
    const editorHtml=editor==='--residual'?candidateEditor(reportHtml):fs.readFileSync(editor,'utf8');
    verifyCsp(reportHtml);
    verifyCsp(editorHtml);
    const started=Date.now();
    let phase='conexao';
    const mark=(event,details='')=>console.log(wave+'_CDP phase='+phase+' event='+event+' ms='+(Date.now()-started)+(details?' '+details:''));
    const temp=fs.realpathSync(os.tmpdir());
    const profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-'));
    const remove=ownedProfile(temp,profile);
    const chrome=spawn(browser,['--headless','--no-first-run','--disable-sync','--disable-background-networking','--no-proxy-server',
        '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost','--remote-debugging-port=0','--user-data-dir='+profile,'about:blank'],
        {windowsHide:true,stdio:['ignore','ignore','pipe']});
    const process=trackChrome(chrome);
    chrome.once('exit',(code,signal)=>mark('processo-encerrado','code='+code+' signal='+signal));
    let socket,browserSocket,browserAddress,seq=0,checks=0;
    const pending=new Map(),errors=[],http=[];
    await withTeardown(async ()=>{
        if(wave06f){
            // Testar os bytes publicados em um caminho fixo do perfil isolado.
            const copy=path.join(profile,'report-6f.html');
            fs.writeFileSync(copy,reportBytes,{flag:'wx'});
            const hash=createHash('sha256').update(reportBytes).digest('hex');
            assert.equal(createHash('sha256').update(fs.readFileSync(copy)).digest('hex'),hash);
            console.log(wave+'_ARTIFACT SHA256='+hash+' COPY=match');
            report=copy;
        }
        if(editor==='--residual'){
            editor=path.join(profile,'editor-6e.html');
            fs.writeFileSync(editor,editorHtml,{encoding:'utf8',flag:'wx'});
        }
        let stderr='';
        chrome.stderr.on('data',data=>{
            if(browserAddress)return;
            stderr=(stderr+data).slice(-4096);
            browserAddress=stderr.match(/ws:\/\/127\.0\.0\.1:\d+\/devtools\/browser\/[a-f0-9-]+/)?.[0];
        });
        for(let i=0;!browserAddress&&!process.stopped&&i<100;i++)await delay(50);
        if(process.launchError)throw process.launchError;
        assert(browserAddress,'endereço local do Chrome');
        mark('porta-local');
        const local=new URL(browserAddress);
        const targets=await (await fetch('http://'+local.host+'/json/list',{signal:AbortSignal.timeout(12000)})).json();
        socket=new WebSocket(targets.find(target=>target.type==='page').webSocketDebuggerUrl);
        await new Promise((resolve,reject)=>{
            const timer=setTimeout(()=>reject(Error('Conexão local com o Chrome indisponível')),12000);
            socket.onopen=()=>{clearTimeout(timer);resolve();};
            socket.onerror=()=>{clearTimeout(timer);reject(Error('Falha no canal local do Chrome'));};
        });
        socket.onmessage=({data})=>{
            const reply=JSON.parse(data);
            if(reply.id){pending.get(reply.id)?.(reply);pending.delete(reply.id);}
            else if(reply.method==='Runtime.exceptionThrown')errors.push(reply.params.exceptionDetails.exception?.description??reply.params.exceptionDetails.text);
            else if(reply.method==='Log.entryAdded'&&reply.params.entry.level==='error')errors.push(reply.params.entry.text);
            else if(reply.method==='Network.requestWillBeSent'&&/^https?:/.test(reply.params.request.url))http.push(reply.params.request.url);
            else if(reply.method==='Network.requestWillBeSent'&&reply.params.type==='Document')mark('requisicao-documento');
            else if(reply.method==='Network.responseReceived'&&reply.params.type==='Document')mark('resposta-documento');
            else if(reply.method==='Page.frameNavigated'&&!reply.params.frame.parentId)mark('documento-navegado');
            else if(reply.method==='Page.loadEventFired')mark('documento-carregado');
        };
        socket.onclose=({code})=>mark('conexao-pagina-fechada','code='+code);
        mark('conexao-pagina-aberta');
        const send=(method,params={})=>new Promise((resolve,reject)=>{
            const id=++seq;
            const timer=setTimeout(()=>{pending.delete(id);reject(Error(phase+' '+method+' sem resposta CDP'));},10000);
            pending.set(id,reply=>{clearTimeout(timer);if(reply.error)reject(Error(reply.error.message));else resolve(reply.result);});
            socket.send(JSON.stringify({id,method,params}));
        });
        async function value(expression,awaitPromise=false){
            const result=await send('Runtime.evaluate',{expression,returnByValue:true,awaitPromise});
            if(result.exceptionDetails)throw Error(result.exceptionDetails.exception?.description??result.exceptionDetails.text);
            return result.result.value;
        }
        async function waitFor(expression){
            for(let i=0;i<80;i++){if(await value(expression))return;await delay(75);}
            assert.fail(expression+'\n'+errors.join('\n'));
        }
        async function go(label,file,selector){
            phase=label;
            await value('window.tfiBeforeNavigation=true');
            mark('navegacao-enviada');
            const navigation=await send('Page.navigate',{url:pathToFileURL(path.resolve(file)).href});
            assert(!navigation.errorText&&!navigation.isDownload,phase+' '+JSON.stringify(navigation));
            mark('navegacao-confirmada');
            await waitFor('!window.tfiBeforeNavigation&&document.readyState==="complete"&&!!document.querySelector('+JSON.stringify(selector)+')');
            mark('javascript-confirmado');
        }
        async function click(selector){
            await value('document.querySelector('+JSON.stringify(selector)+').click()');
        }
        async function change(name,newValue){
            const event=wave06f?'new Event("change",{bubbles:true})':'new Event("change")';
            await value('(()=>{const el=document.getElementById('+JSON.stringify(name)+');el.value='+JSON.stringify(newValue)+';el.dispatchEvent('+event+');})()');
        }
        async function exactly(expr,expected){
            assert.deepEqual(await value(expr),expected,expr+'\n'+errors.join('\n'));checks++;
        }
        async function contains(expr,expected){
            assert.match(await value(expr),expected,expr+'\n'+errors.join('\n'));checks++;
        }
        for(const domain of ['Page','Runtime','Log','Network'])await send(domain+'.enable');
        await send('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
        if(wave06f){
            await go('relatorio-6f',report,'#operational-health');
            await exactly('document.querySelectorAll("#nav button").length',13);
            await exactly('document.querySelector("#operational-health").hidden',true);
            await click('[data-page=ops]');
            await exactly('document.querySelector("#operational-health").hidden',false);
            await contains('document.querySelector("#operational-health").textContent',/Corpus sintético concluído/);
            await contains('document.querySelector("#operational-health").textContent',/Não aferido/);
            await exactly('document.querySelector("#operational-health [aria-label=\'Saúde por fonte física\'] tbody").rows.length',4);
            await click('#operational-simulation summary');
            await exactly('document.querySelector("#operational-simulation").open',true);
            await contains('document.querySelector("#operational-simulation").textContent',/Nenhum alerta emitido/);
            await contains('document.querySelector("#operational-health").textContent',/Orçamento de IA do laboratório/);
            await click('[data-page=exec]');
            await exactly('document.querySelector("#operational-health").hidden',true);
            await click('[data-page=groups]');
            const groupCfg=await value('[...document.querySelector("#cfg").options].find(o=>o.value)?.value');
            assert(groupCfg,'partição de grupos disponível na onda 6F');
            await change('cfg',groupCfg);
            await contains('document.querySelector("#view").textContent',/01\/01\/2026 00:00:00/);
            await go('editor-6f',editor,'#prefs-enable');
            await click('#prefs-enable');
            await exactly('document.querySelector("#prefs").hidden',false);
            await change('pref-OutlookEmail','Prioritize');
            await click('#quiet-enabled');
            await change('quiet-from','23:00');
            await exactly('JSON.parse(document.querySelector("#json").value).Configuration.Schema','TFI.Multichannel/1.4');
            await exactly('JSON.parse(document.querySelector("#json").value).Preferences.Channels.OutlookEmail','Prioritize');
            await exactly('JSON.parse(document.querySelector("#json").value).Preferences.QuietHours.StartMinute',1380);
            await change('quiet-to','23:00');
            await exactly('document.querySelector("#export").disabled',true);
            await change('quiet-to','06:30');
            await exactly('document.querySelector("#export").disabled',false);
        }else{
        await go('relatorio',report,'#mail-action-state');
        await exactly('document.querySelectorAll("#nav button").length',13);
        await exactly('document.querySelectorAll("[id]").length===new Set([...document.querySelectorAll("[id]")].map(e=>e.id)).size',true);
        await click('[data-page=outlook]');
        await exactly('document.getElementById("outlook").hidden',false);
        const sum=selector=>'[...document.querySelectorAll('+JSON.stringify(selector)+')].filter(e=>!e.hidden).reduce((n,e)=>n+Number(e.dataset.value),0)';
        const actionSum=sum('#mail-action-outrows tr');
        const mailSum=sum('#mail-outrows tr');
        const selected=await value('[...document.querySelectorAll("#mail-action-outrows tr")].find(e=>e.dataset.basis==="Current"&&e.dataset.actionState==="PotentialAction")?.dataset.partition');
        assert(selected,'o corpus aprovado precisa materializar pedido explícito vigente');
        await change('mail-partition',selected);
        await exactly(actionSum,await value(mailSum));
        await contains('document.getElementById("mail-action-total").textContent',/mensagens vigentes no recorte/);
        if(!await value('document.getElementById("mail-action-details").open'))await click('#mail-action-details summary');
        await change('mail-action-state','PotentialAction');
        await exactly('[...document.querySelectorAll("#mail-action-outrows tr")].filter(e=>!e.hidden).every(e=>e.dataset.actionState==="PotentialAction")',true);
        assert(await value(actionSum)>0);
        const first=await value('(()=>{const {day,priority}=[...document.querySelectorAll("#mail-action-outrows tr")].find(e=>!e.hidden).dataset;return {day,priority};})()');
        await change('mail-priority',first.priority);
        const date=first.day.split('-').reverse().join('/');
        await change('mail-from',date);await change('mail-until',date);
        await exactly('[...document.querySelectorAll("#mail-action-outrows tr")].filter(e=>!e.hidden).every(e=>e.dataset.actionState==="PotentialAction"&&e.dataset.priority==='+JSON.stringify(first.priority)+'&&e.dataset.day==='+JSON.stringify(first.day)+')',true);
        const before=await value(actionSum);assert(before>0);
        phase='relatorio-reload';
        await value('window.tfiBeforeNavigation=true');
        mark('reload-enviado');
        await send('Page.reload');
        await waitFor('!window.tfiBeforeNavigation&&document.readyState==="complete"&&document.querySelector("[aria-current=page]")?.dataset.page==="outlook"');
        mark('javascript-confirmado');
        await exactly('document.getElementById("mail-action-state").value','PotentialAction');
        await exactly('document.getElementById("mail-priority").value',first.priority);
        await exactly('document.getElementById("mail-from").value',date);
        await exactly(actionSum,before);
        await change('mail-from','31/02/2026');
        await exactly(actionSum,0);
        await exactly('document.getElementById("mail-action-recap").children.length',0);
        await contains('document.getElementById("mail-action-total").textContent',/Período inválido/);
        await click('#mail-reset');
        await exactly('document.getElementById("mail-action-state").value','');
        await exactly(actionSum,await value(mailSum));
        await change('mail-basis','History');
        await exactly(actionSum,await value(mailSum));
        await contains('document.getElementById("mail-action-total").textContent',/revisões históricas/);
        const legacy=await value('[...document.getElementById("mail-partition").options].find(o=>o.value.startsWith("outlook-rules-1.0:"))?.value');
        assert(legacy,'partição legada do corpus aprovado');
        await change('mail-partition',legacy);await change('mail-basis','Current');
        await contains('document.getElementById("mail-action-recap").textContent',/Não avaliado/);
        await exactly(actionSum,await value(mailSum));
        await click('[data-page=exec]');
        await contains('document.getElementById("communication-action-overview").textContent',/Teams Mensagens/);
        await contains('document.getElementById("communication-action-overview").textContent',/Outlook E-mail/);
        await click('[data-page=calendar]');
        await exactly('document.getElementById("calendar").hidden',false);
        await contains('document.getElementById("cal-notice-evidence").textContent',/9 notificações observadas e 9 relações candidatas/);
        await exactly('[...document.querySelectorAll("#cal-notice-evidence-rows tr")].reduce((n,e)=>n+Number(e.dataset.notices),0)',9);
        await exactly('[...document.querySelectorAll("#cal-notice-evidence-rows tr")].reduce((n,e)=>n+Number(e.dataset.candidates),0)',9);
        await click('[data-page=groups]');
        const groupConfig=await value('[...document.getElementById("cfg").options].find(o=>o.value)?.value');
        assert(groupConfig,'configuração de grupos materializada no relatório');
        await change('cfg',groupConfig);
        await contains('document.getElementById("view").textContent',/Cadência observada de acompanhamento/);
        await contains('document.getElementById("view").textContent',/Dias civis com atividade, não frequência recomendada/);
        const cadence='document.querySelector(\'[aria-label="Cadência de grupos observados"] table\')';
        await exactly('!!'+cadence,true);
        await exactly('[...'+cadence+'.tBodies[0].rows].some(row=>Number(row.cells[1]?.textContent)>0&&Number(row.cells[2]?.textContent)>0)',true);
        await click('[data-page=outlook]');
        await exactly('document.getElementById("mail-partition").value',legacy);
        {
            await go('editor',editor,'#basic');
            await waitFor('document.getElementById("summary")?.textContent.includes("1 fonte(s)")');
            await click('#calendar');
            await exactly('document.getElementById("summary").textContent.includes("3 fonte(s) física(s)")',true);
            await click('#shared');
            await exactly('document.getElementById("summary").textContent.includes("2 fonte(s) física(s)")',true);
            await exactly('document.getElementById("summary").textContent.includes("Outlook Agenda")',false);
            await value('(()=>{const e=document.getElementById("json");e.value="{";e.dispatchEvent(new Event("input"));})()');
            await exactly('document.getElementById("export").disabled',true);
            await click('#apply');
            await exactly('document.getElementById("export").disabled',true);
            await click('#discard');
            await exactly('document.getElementById("export").disabled',false);
        }
        }
        assert.deepEqual(errors,[]);
        assert.deepEqual(http,[]);
    },async ()=>{
        phase='encerramento';
        const requestClose=browserAddress?()=>new Promise((resolve,reject)=>{
            browserSocket=new WebSocket(browserAddress);
            browserSocket.onclose=({code})=>mark('conexao-browser-fechada','code='+code);
            const timer=setTimeout(()=>reject(Error('Canal de encerramento do Chrome indisponível')),2000);
            browserSocket.onopen=()=>{
                clearTimeout(timer);
                try{browserSocket.send(JSON.stringify({id:1,method:'Browser.close'}));mark('browser-close-enviado');resolve();}
                catch(error){reject(error);}
            };
            browserSocket.onerror=()=>{clearTimeout(timer);reject(Error('Canal de encerramento do Chrome falhou'));};
        }):null;
        try{await finishChrome(process,requestClose,remove);mark('perfil-removido');}
        finally{
            chrome.stderr.destroy();
            chrome.unref();
            browserSocket?.close();
            socket?.close();
        }
    },(marker,error)=>console.error(marker.replace('TFI_6B',wave),error));
    console.log(wave+'_BROWSER_OK checks='+checks+' CSP=ok JS_ERRORS=0 HTTP=0');
    console.log(wave+'_TEARDOWN_OK');
}
const [report,browser,editor,mode]=process.argv.slice(2);
if(!report||!browser||!editor||typeof WebSocket==='undefined')throw Error('Uso: node Test-TfiWave06CChrome.js HTML Chrome Editor');
run(report,browser,editor,mode==='--wave06f').catch(error=>{console.error(error);process.exitCode=1;});
