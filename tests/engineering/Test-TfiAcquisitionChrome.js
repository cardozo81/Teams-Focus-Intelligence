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
    const wave='TFI_ALT04';
    assert(evidenceDir&&fs.statSync(evidenceDir).isDirectory(),'Diretório exclusivo do gate obrigatório');
    const editorHtml=fs.readFileSync(editor,'utf8');
    verifyCsp(editorHtml);
    const started=Date.now();
    let phase='conexao';
    const mark=(event,details='')=>console.log(wave+'_CDP phase='+phase+' event='+event+' ms='+(Date.now()-started)+(details?' '+details:''));
    const temp=fs.realpathSync(os.tmpdir());
    const profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-alt04-'));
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
        await go('central-link',editor,'#draft-state');
        await click('[data-page=channels]');
        await exactly('document.querySelector("[data-panel=channels] a[href=\\"acquisition.html\\"]")!==null',true);
        const acquisition=path.join(path.dirname(editor),'acquisition.html');
        verifyCsp(fs.readFileSync(acquisition,'utf8'));
        await go('acquisition',acquisition,'#acq-validity');
        await waitFor('document.querySelectorAll("#acq-routes tr").length===4');
        await exactly('document.querySelectorAll("#acq-fields .field").length',28);
        await exactly('document.querySelectorAll("#acq-fields details.helper").length',28);
        await exactly('document.getElementById("acq-preference").value','Auto');
        await exactly('[...document.querySelectorAll("#acq-routes tr")].every(r=>r.cells[1].textContent==="Local"&&r.cells[2].textContent==="Desabilitado"&&r.cells[8].textContent==="Bloqueada")',true);
        await exactly('document.querySelectorAll("#acq-fields [aria-describedby]").length',28);
        await exactly('[...document.querySelectorAll("#acq-fields [aria-describedby]")].every(e=>!!document.getElementById(e.getAttribute("aria-describedby"))?.textContent)',true);
        const actual=fs.readFileSync(path.join(evidenceDir,'inspection.json'),'utf8');
        const fileInput=async (id,text)=>{
            await value('(()=>{const dt=new DataTransfer();dt.items.add(new File(['+JSON.stringify(text)+'],"proof.json"));const e=document.getElementById('+JSON.stringify(id)+');e.files=dt.files;e.dispatchEvent(new Event("change",{bubbles:true}));})()');
        };
        await fileInput('acq-import-evidence',actual);
        await waitFor('document.getElementById("acq-evidence-state").textContent.includes("Evidência compatível")');
        await exactly('document.getElementById("acq-inventory").textContent.includes("Seleção:")',true);
        await change('acq-preference','Classic');
        await exactly('document.getElementById("acq-evidence-state").textContent','Nenhuma evidência associada');
        await fileInput('acq-import-evidence',actual);
        await waitFor('document.getElementById("acq-message").textContent.includes("Importação recusada")');
        await exactly('document.getElementById("acq-evidence-state").textContent','Nenhuma evidência associada');
        const row='acq-OutlookEmail-';
        const input=async(id,v)=>value('(()=>{const e=document.getElementById('+JSON.stringify(id)+');if(e.type==="checkbox")e.checked='+JSON.stringify(v)+';else e.value='+JSON.stringify(v)+';e.dispatchEvent(new Event("input",{bubbles:true}));})()');
        await input(row+'Enabled',true);
        await input(row+'TenantId','11111111-1111-4111-8111-111111111111');
        await exactly('document.getElementById("acq-export-config").disabled',true);
        await input(row+'ClientId','22222222-2222-4222-8222-222222222222');
        await exactly('document.getElementById("acq-export-config").disabled',false);
        await exactly('document.querySelectorAll("#acq-routes tr")[1].cells[1].textContent','Microsoft Graph');
        await exactly('document.querySelectorAll("#acq-routes tr")[1].cells[2].textContent','Aguardando gate Graph');
        await value('window.tfiAcqBlob=null;URL.createObjectURL=b=>{window.tfiAcqBlob=b;return "blob:mock"};URL.revokeObjectURL=()=>{};HTMLAnchorElement.prototype.click=function(){}');
        await click('#acq-export-config');
        const exported=JSON.parse(await value('window.tfiAcqBlob.text()',true));
        assert.equal(exported.Schema,'TFI.Acquisition.Config/1.0');assert.equal(exported.Sources[1].TenantId,'11111111-1111-4111-8111-111111111111');checks+=2;
        await click('#acq-export-policy');
        assert.equal(JSON.parse(await value('window.tfiAcqBlob.text()',true)).Preference,'Classic');checks++;
        await value('window.confirm=()=>true');
        await click('#acq-reset');
        await exactly('document.getElementById("acq-preference").value','Auto');
        await exactly('document.getElementById("acq-OutlookEmail-TenantId").value','');
        await fileInput('acq-import-evidence',actual);
        await waitFor('document.getElementById("acq-evidence-state").textContent.includes("Evidência compatível")');
        const shot=async name=>{const s=await send('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});fs.writeFileSync(path.join(evidenceDir,name+'.png'),Buffer.from(s.data,'base64'),{flag:'wx'});};
        await shot('acquisition-desktop');
        await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:false});
        await exactly('document.documentElement.scrollWidth<=window.innerWidth',true);
        await shot('acquisition-mobile');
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
if(!editor||!browser||!evidenceDir||typeof WebSocket==='undefined')throw Error('Uso: node Test-TfiAcquisitionChrome.js Editor Chrome DiretorioExclusivo');
run(editor,browser,evidenceDir).catch(error=>{console.error(error);process.exitCode=1;});
