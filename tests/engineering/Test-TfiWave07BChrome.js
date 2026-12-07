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

async function run(report,browser,evidenceDir) {
    const wave='TFI_7B';
    assert(evidenceDir&&fs.statSync(evidenceDir).isDirectory(),'Diretório exclusivo do gate obrigatório');
    const reportHtml=fs.readFileSync(report,'utf8');
    verifyCsp(reportHtml);
    const started=Date.now();
    let phase='conexao';
    const mark=(event,details='')=>console.log(wave+'_CDP phase='+phase+' event='+event+' ms='+(Date.now()-started)+(details?' '+details:''));
    const temp=fs.realpathSync(os.tmpdir());
    const profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-7b-'));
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
        await go('atuacao',report,'#workstream-panel');
        await click('[data-page=exec]');
        await waitFor('!document.getElementById("workspace-overview").hidden');
        await exactly('document.querySelectorAll("#workstream-panel").length',1);
        await exactly('[...document.querySelectorAll("#workstream-panel input,#workstream-panel select")].every(e=>!!document.getElementById(e.getAttribute("aria-describedby"))?.textContent)',true);
        const details='document.getElementById("workstream-panel")',summary=details+'.querySelector("summary")';
        await exactly(details+'.open',false);
        await value(summary+'.focus()');
        await exactly('document.activeElement==='+summary,true);
        const enter={key:'Enter',code:'Enter',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13};
        await send('Input.dispatchKeyEvent',{type:'keyDown',...enter,text:'\r',unmodifiedText:'\r'});
        await send('Input.dispatchKeyEvent',{type:'keyUp',...enter});
        await waitFor(details+'.open===true&&document.querySelectorAll("#ws-results table").length===11');
        await exactly('document.querySelectorAll("#ws-results .ws-cards article").length',5);
        const teamPart=await value('document.querySelector("#ws-teams option:nth-child(2)").value');
        const mailPart=await value('[...document.querySelectorAll("#ws-outlook option")].find(e=>e.value.startsWith("outlook-rules-2.0:"))?.value');
        assert(teamPart&&mailPart,'partições observadas');
        await change('ws-teams',teamPart);await change('ws-outlook',mailPart);
        await contains('document.getElementById("ws-results").textContent',/Outlook · temas sintéticos · Reconciliado/);
        await contains('document.getElementById("ws-results").textContent',/Famílias|famílias/);
        await contains('document.getElementById("ws-results").textContent',/Coexistência por dia civil/);
        await contains('document.getElementById("ws-status").textContent',/dias materializados/);
        await exactly('[...document.querySelectorAll("#ws-results th")].every(e=>e.scope==="col")',true);
        await exactly('[...document.querySelectorAll("#ws-results .table")].every(e=>e.tabIndex===0&&e.getAttribute("aria-label"))',true);
        async function shot(name,selector){
            await value('document.querySelector('+JSON.stringify(selector)+').scrollIntoView({block:"start"})');
            await delay(100);
            const png=await send('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});
            fs.writeFileSync(path.join(evidenceDir,name+'.png'),Buffer.from(png.data,'base64'),{flag:'wx'});
        }
        await shot('01-atuacao','#workstream-panel');
        await shot('02-temas','#ws-results details:nth-of-type(8)');
        await change('ws-from','31/02/2026');
        await exactly('document.getElementById("ws-results").children.length',0);
        await contains('document.getElementById("ws-status").textContent',/Recorte inválido/);
        await click('#ws-reset');
        await exactly('document.getElementById("ws-from").value','');
        await exactly('document.getElementById("ws-demand").value','3');
        await exactly('document.getElementById("ws-occupancy").value','75');
        await exactly('document.querySelectorAll("#ws-results table").length',11);
        await change('ws-teams',teamPart);await change('ws-outlook',mailPart);
        await change('ws-demand','0');
        await exactly('document.getElementById("ws-results").children.length',0);
        await change('ws-demand','1');await change('ws-occupancy','0');
        await exactly('document.querySelectorAll("#ws-results table").length',11);
        await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:false});
        await exactly('document.getElementById("workstream-panel").scrollWidth<=document.getElementById("workstream-panel").clientWidth+1',true);
        await shot('03-atuacao-mobile','#workstream-panel');
        await value(summary+'.focus()');
        await exactly('document.activeElement==='+summary,true);
        const space={key:' ',code:'Space',windowsVirtualKeyCode:32,nativeVirtualKeyCode:32};
        await send('Input.dispatchKeyEvent',{type:'keyDown',...space});
        await send('Input.dispatchKeyEvent',{type:'keyUp',...space});
        await waitFor(details+'.open===false');
        await exactly(details+'.open',false);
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
const [report,browser,evidenceDir]=process.argv.slice(2);
if(!report||!browser||!evidenceDir||typeof WebSocket==='undefined')throw Error('Uso: node Test-TfiWave07BChrome.js Relatorio Chrome DiretorioExclusivo');
run(report,browser,evidenceDir).catch(error=>{console.error(error);process.exitCode=1;});
