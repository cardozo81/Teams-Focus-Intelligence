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

async function run(editor,browser,evidenceDir) {
    const wave='TFI_7A';
    assert(evidenceDir&&fs.statSync(evidenceDir).isDirectory(),'Diretório exclusivo do gate obrigatório');
    const editorHtml=fs.readFileSync(editor,'utf8');
    verifyCsp(editorHtml);
    const started=Date.now();
    let phase='conexao';
    const mark=(event,details='')=>console.log(wave+'_CDP phase='+phase+' event='+event+' ms='+(Date.now()-started)+(details?' '+details:''));
    const temp=fs.realpathSync(os.tmpdir());
    const profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-7a-'));
    const remove=ownedProfile(temp,profile);
    const chrome=spawn(browser,['--headless','--no-first-run','--disable-sync','--disable-background-networking','--no-proxy-server',
        '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost','--remote-debugging-port=0','--user-data-dir='+profile,'about:blank'],
        {windowsHide:true,stdio:['ignore','ignore','pipe']});
    const process=trackChrome(chrome);
    chrome.once('exit',(code,signal)=>mark('processo-encerrado','code='+code+' signal='+signal));
    let socket,browserSocket,browserAddress,seq=0,checks=0;
    const pending=new Map(),errors=[],http=[];
    await withTeardown(async ()=>{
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
            const event='new Event("change",{bubbles:true})';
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
        await go('central',editor,'#draft-state');
        await waitFor('document.getElementById("summary")?.textContent.includes("1 fonte(s)")');
        await exactly('document.querySelectorAll("#nav button").length',13);
        await exactly('document.querySelectorAll("[data-guided]").length',30);
        await exactly('document.querySelectorAll("[data-structured]").length',175);
        await exactly('[...document.querySelectorAll("[data-structured]")].every(e=>document.getElementById("hint_"+e.id)?.textContent&&document.getElementById("error_"+e.id))',true);
        await exactly('new Set([...document.querySelectorAll("[id]")].map(e=>e.id)).size===document.querySelectorAll("[id]").length',true);
        await exactly('[...document.querySelectorAll("[data-guided]")].every(e=>document.getElementById("hint_"+e.id)?.textContent&&document.getElementById("meta_"+e.id)?.textContent)',true);
        for(const page of ['overview','channels','monitor','classification','groups','prefs','agenda','ai','performance','storage','history','security','advanced']){
            await click('[data-page='+page+']');
            await exactly('document.querySelector("[data-panel='+page+']").hidden',false);
            await exactly('document.querySelectorAll("[data-panel]:not([hidden])").length',1);
        }
        async function changeStructured(block,row,key,v){
            const selector='[data-structured-row="'+block+'"]';
            await value('(()=>{const e=document.querySelectorAll('+JSON.stringify(selector)+')['+row+'].querySelector('+JSON.stringify('[data-key="'+key+'"]')+');e.value='+JSON.stringify(v)+';e.dispatchEvent(new Event("change",{bubbles:true}));})()');
        }
        async function shot(name){
            const s=await send('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});
            fs.writeFileSync(path.join(evidenceDir,name+'.png'),Buffer.from(s.data,'base64'),{flag:'wx'});
        }
        await click('[data-page=overview]');
        await shot('01-visao-geral');
        await click('[data-page=performance]');
        await exactly('document.getElementById("workers").disabled',true);
        await change('mode','Concurrent');
        await exactly('document.getElementById("workers").disabled',false);
        await click('[data-page=monitor]');
        await change('polls','');
        await exactly('document.getElementById("export").disabled',true);
        await exactly('document.getElementById("polls").getAttribute("aria-invalid")','true');
        await click('[data-page=performance]');
        await change('batch','4');
        await exactly('document.getElementById("polls").value','');
        await exactly('document.getElementById("batch").value','4');
        await click('[data-page=monitor]');
        await change('polls','0');
        await exactly('document.getElementById("export").disabled',false);
        await change('teams-from','07/12/2026 09:00:00');
        await exactly('JSON.parse(document.getElementById("json").value).Configuration.Teams.FromUtc','2026-12-07T12:00:00Z');
        await click('[data-page=channels]');
        await exactly('document.getElementById("shared").disabled',true);
        await exactly('document.getElementById("shared").checked',false);
        await click('#calendar');
        await exactly('document.getElementById("shared").checked',true);
        await click('#shared');
        await exactly('document.getElementById("summary").textContent.includes("Outlook Agenda")',false);
        await click('#calendar');await click('#calendar');
        await exactly('document.getElementById("shared").checked',false);
        await click('[data-page=prefs]');
        await click('#prefs-enable');await click('#quiet-enabled');
        await change('quiet-from','23:00');await change('quiet-to','23:00');
        await exactly('document.getElementById("export").disabled',true);
        await change('quiet-to','06:30');
        await exactly('JSON.parse(document.getElementById("json").value).Preferences.QuietHours.StartMinute',1380);
        await exactly('document.getElementById("export").disabled',false);
        await click('[data-page=ai]');
        await value('document.querySelector("#structured-profiles details").open=true');
        await changeStructured('profiles',0,'Effort','Deep');
        await exactly('JSON.parse(document.getElementById("json").value).Configuration.Ai.Profiles[0].Effort','Deep');
        await changeStructured('profiles',0,'InputLimit','9999');
        await exactly('document.getElementById("export").disabled',true);
        await changeStructured('ai-limits',0,'PerRun','50000');
        await exactly('document.querySelector("[data-structured-row=profiles] [data-key=InputLimit]").value','9999');
        await changeStructured('profiles',0,'InputLimit','64');
        await exactly('JSON.parse(document.getElementById("json").value).Configuration.Ai.Limits.PerRun',50000);
        await changeStructured('routes',0,'ExplicitProfile','deep');
        await changeStructured('routes',0,'PromptVersion','1.1');
        await exactly('JSON.parse(document.getElementById("json").value).Configuration.Ai.Routing[0].ExplicitProfile','deep');
        await exactly('JSON.parse(document.getElementById("json").value).Configuration.Ai.Routing[0].PromptVersion','1.1');
        await click('#ai');
        await value('document.getElementById("structured-routes").scrollIntoView({block:"start"})');
        await shot('04-rotas-ia');
        await value('document.getElementById("structured-profiles").scrollIntoView({block:"start"})');
        await shot('05-perfis-ia');
        await click('[data-page=classification]');
        await value('document.querySelector("#structured-outlook-profile details").open=true');
        await changeStructured('outlook-profile',0,'DemandPhrases','favor revisar\nsolicito que revise');
        await exactly('JSON.parse(document.getElementById("json").value).Configuration.Outlook.SemanticProfile.DemandPhrases.length',2);
        await value('document.getElementById("structured-outlook-profile").scrollIntoView({block:"start"})');
        await shot('02-classificacao');
        await click('[data-page=agenda]');
        await changeStructured('workintervals',1,'Start','11:00');
        await exactly('document.getElementById("export").disabled',true);
        await changeStructured('workintervals',1,'Start','13:30');
        await changeStructured('holidays',0,'Holidays','08/12/2026');
        await exactly('JSON.parse(document.getElementById("json").value).Configuration.Calendar.Holidays[0]','2026-12-08');
        await value('document.querySelector("#structured-workintervals details").open=true;document.getElementById("structured-workintervals").scrollIntoView({block:"start"})');
        await shot('03-jornada');
        await click('[data-page=groups]');
        await value('[...document.querySelectorAll("#structured-group-rules button")].find(b=>b.textContent==="Adicionar registro").click()');
        await exactly('JSON.parse(document.getElementById("json").value).Preferences.Groups.length',1);
        await changeStructured('group-rules',0,'FromUtc','08/12/2026 09:00:00');
        await exactly('JSON.parse(document.getElementById("json").value).Preferences.Groups[0].FromUtc','2026-12-08T12:00:00Z');
        // Capturar os bytes do Blob gerado pelo clique real, sem enviar download à pasta do usuário.
        await value('(()=>{const original=URL.createObjectURL.bind(URL);URL.createObjectURL=blob=>{window.tfiExportBlob=blob;return original(blob)};const click=HTMLAnchorElement.prototype.click;HTMLAnchorElement.prototype.click=function(){if(this.download){window.tfiExportName=this.download;return;}return click.call(this);};})()');
        await click('#export');
        const exported=await value('window.tfiExportBlob.text()',true);
        const filename=await value('window.tfiExportName');
        assert(/^TFI-[A-Za-z0-9_.-]+\.json$/.test(filename));
        const exportBundle=JSON.parse(exported);
        assert.equal(exportBundle.Schema,'TFI.Operational.Bundle/1.1');
        const exportHash=createHash('sha256').update(exported,'utf8').digest('hex');
        fs.writeFileSync(path.join(evidenceDir,'chrome-bundle11.json'),exported,{encoding:'utf8',flag:'wx'});
        await exactly('document.getElementById("payload-hash").textContent.includes('+JSON.stringify(exportHash)+')',true);
        await click('[data-page=history]');
        const testPlan={Schema:'TFI.Operational.Plan/1.1',Revision:exportBundle.Revision,Fingerprint:exportHash,State:'ValidatedSyntheticConfiguration',RealSources:'Prohibited',Sound:'Disabled'};
        await value('(()=>{const dt=new DataTransfer();dt.items.add(new File(['+JSON.stringify(JSON.stringify(testPlan))+'],"plan.json"));const e=document.getElementById("evidence-file");e.files=dt.files;e.dispatchEvent(new Event("change"));})()');
        await waitFor('document.getElementById("native-state").textContent.includes("hash compatível")');
        await exactly('document.getElementById("registered-state").textContent.includes("declara")',false);
        await change('command-select','Resume');
        await exactly('document.getElementById("command-copy").value.includes("-ExpectedDatabaseId")&&document.getElementById("command-copy").value.includes("-ExpectedFingerprint")',true);
        await value('document.getElementById("payload-hash").scrollIntoView({block:"center"})');
        await shot('06-governanca');
        await click('[data-page=overview]');
        await change('revision','alterada-apos-evidencia');
        await exactly('document.getElementById("native-state").textContent.includes("hash compatível")',false);
        await click('[data-page=advanced]');
        await value('(()=>{const e=document.getElementById("json");e.value="{";e.dispatchEvent(new Event("input"));})()');
        await click('#apply');await exactly('document.getElementById("export").disabled',true);
        await value('window.confirm=()=>true');await click('#discard');
        await exactly('document.getElementById("export").disabled',false);
        await click('[data-page=overview]');
        await change('revision','candidate-7a');
        await value('window.confirm=()=>false');
        await value('(()=>{const dt=new DataTransfer();dt.items.add(new File([document.getElementById("initial").textContent],"import.json"));const el=document.getElementById("import");el.files=dt.files;el.dispatchEvent(new Event("change"));})()');
        await waitFor('!document.getElementById("import").disabled');
        await exactly('document.getElementById("revision").value','candidate-7a');
        await value('window.confirm=()=>true');
        await value('(()=>{const dt=new DataTransfer();dt.items.add(new File([document.getElementById("initial").textContent],"import.json"));const el=document.getElementById("import");el.files=dt.files;el.dispatchEvent(new Event("change"));})()');
        await waitFor('!document.getElementById("import").disabled');
        await exactly('document.getElementById("revision").value','synthetic-001');
        await exactly('JSON.parse(document.getElementById("json").value).Schema','TFI.Operational.Bundle/1.0');
        await click('#export');
        const exported10=await value('window.tfiExportBlob.text()',true);
        assert.equal(JSON.parse(exported10).Schema,'TFI.Operational.Bundle/1.0');
        fs.writeFileSync(path.join(evidenceDir,'chrome-bundle10.json'),exported10,{encoding:'utf8',flag:'wx'});
        await click('#toggle-nav');
        await exactly('document.getElementById("toggle-nav").getAttribute("aria-expanded")','false');
        await click('#toggle-nav');
        await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:false});
        await exactly('document.documentElement.scrollWidth<=window.innerWidth',true);
        await click('[data-page=ai]');
        await exactly('document.getElementById("ai-routes").rows.length',4);
        await exactly('document.documentElement.scrollWidth<=window.innerWidth',true);
        await shot('07-mobile-ia');
        await click('[data-page=performance]');
        phase='helper-teclado';
        const helper='document.querySelector("[data-field=workers] details")';
        const summary='document.querySelector("[data-field=workers] summary")';
        await exactly(helper+'.open',false);
        await value(summary+'.focus()');
        await exactly('document.activeElement==='+summary,true);
        // CDP keyDown sem text não emite keypress para Enter em summary nativo.
        const enter={key:'Enter',code:'Enter',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13};
        await send('Input.dispatchKeyEvent',{type:'keyDown',...enter,text:'\r',unmodifiedText:'\r'});
        await send('Input.dispatchKeyEvent',{type:'keyUp',...enter});
        await waitFor(helper+'.open===true');
        await exactly(helper+'.open',true);
        await exactly('document.activeElement==='+summary,true);
        const space={key:' ',code:'Space',windowsVirtualKeyCode:32,nativeVirtualKeyCode:32};
        await send('Input.dispatchKeyEvent',{type:'keyDown',...space});
        await send('Input.dispatchKeyEvent',{type:'keyUp',...space});
        await waitFor(helper+'.open===false');
        await exactly(helper+'.open',false);
        mark('helper-teclado-ok','Enter=abriu Space=fechou');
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
const [editor,browser,evidenceDir]=process.argv.slice(2);
if(!editor||!browser||!evidenceDir||typeof WebSocket==='undefined')throw Error('Uso: node Test-TfiWave07AChrome.js Editor Chrome DiretorioExclusivo');
run(editor,browser,evidenceDir).catch(error=>{console.error(error);process.exitCode=1;});
