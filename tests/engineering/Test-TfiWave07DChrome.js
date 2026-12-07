'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {spawn}=require('node:child_process');
const {createHash}=require('node:crypto');
const {pathToFileURL}=require('node:url');
const {setTimeout:delay}=require('node:timers/promises');
const {trackChrome,ownedProfile,finishChrome,withTeardown}=require('./TfiChromeTeardown');

function verifyCsp(file){
    const html=fs.readFileSync(file,'utf8');
    const policy=html.match(/http-equiv="Content-Security-Policy" content="([^"]+)"/)?.[1];
    assert(policy?.includes("connect-src 'none'")&&!policy.includes('unsafe-inline'));
    for(const tag of ['script','style']){
        const asset=html.match(new RegExp('<'+tag+'>([\\s\\S]*?)</'+tag+'>'))?.[1];
        assert(asset&&policy.includes('sha256-'+createHash('sha256').update(asset).digest('base64')));
    }
}
async function connect(url){
    const socket=new WebSocket(url);
    await new Promise((resolve,reject)=>{
        const timer=setTimeout(()=>reject(Error('CDP indisponível')),12000);
        socket.onopen=()=>{clearTimeout(timer);resolve();};
        socket.onerror=()=>{clearTimeout(timer);reject(Error('CDP sem conexão'));};
    });
    return socket;
}
async function main(report,editor,review,pages,dir,chrome,mode){
    const reportOnly=mode==='--report-only';
    const scaled=[1000,5000,10000,25000].map(n=>[n,path.join(pages,'scale-'+n+'.html')]);
    for(const file of reportOnly?[report]:[report,editor,review,...scaled.map(x=>x[1])])verifyCsp(file);
    const temp=fs.realpathSync(os.tmpdir()),profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-7d-'));
    const remove=ownedProfile(temp,profile);
    const child=spawn(chrome,['--headless','--no-first-run','--disable-sync','--disable-background-networking','--no-proxy-server',
        '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost','--remote-debugging-port=0','--user-data-dir='+profile,'about:blank'],
        {windowsHide:true,stdio:['ignore','ignore','pipe']});
    const tracked=trackChrome(child);
    let address,tab,browser,sequence=0,checks=0,label='';
    const inflight=new Map(),errors=[],http=[],timings=[];
    await withTeardown(async()=>{
        let stderr='';
        child.stderr.on('data',chunk=>{
            if(address)return;
            stderr=(stderr+chunk).slice(-4096);
            address=stderr.match(/ws:\/\/127\.0\.0\.1:\d+\/devtools\/browser\/[a-f0-9-]+/)?.[0];
        });
        for(let i=0;!address&&!tracked.stopped&&i<120;i++)await delay(50);
        if(tracked.launchError)throw tracked.launchError;
        assert(address,'Chrome CDP local');
        const targets=await (await fetch('http://'+new URL(address).host+'/json/list',{signal:AbortSignal.timeout(12000)})).json();
        tab=await connect(targets.find(t=>t.type==='page').webSocketDebuggerUrl);
        tab.onmessage=({data})=>{
            const m=JSON.parse(data);
            if(m.id){inflight.get(m.id)?.(m);inflight.delete(m.id);}
            else if(m.method==='Runtime.exceptionThrown')errors.push(label+': '+m.params.exceptionDetails.text+' '+m.params.exceptionDetails.exception?.description);
            else if(m.method==='Log.entryAdded'&&m.params.entry.level==='error')errors.push(label+': '+m.params.entry.text);
            else if(m.method==='Network.requestWillBeSent'&&/^https?:/.test(m.params.request.url))http.push(m.params.request.url);
        };
        const send=(method,params={})=>new Promise((resolve,reject)=>{
            const id=++sequence;
            const timer=setTimeout(()=>{inflight.delete(id);reject(Error(label+' '+method+' expirou'));},12000);
            inflight.set(id,m=>{clearTimeout(timer);if(m.error)reject(Error(m.error.message));else resolve(m.result);});
            tab.send(JSON.stringify({id,method,params}));
        });
        async function js(expression){
            const r=await send('Runtime.evaluate',{expression,returnByValue:true});
            if(r.exceptionDetails)throw Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text);
            return r.result.value;
        }
        async function wait(expr){
            for(let i=0;i<100;i++){if(await js(expr)){checks++;return;}await delay(50);}
            assert.fail(label+' '+expr+' '+errors.join(' | '));
        }
        async function go(file,stage,selector){
            label=stage;
            const t=performance.now();
            await js('window.tfiBeforeNavigation=true');
            const nav=await send('Page.navigate',{url:pathToFileURL(path.resolve(file)).href});
            assert(!nav.errorText&&!nav.isDownload);
            await wait('!window.tfiBeforeNavigation&&document.readyState==="complete"&&!!document.querySelector('+JSON.stringify(selector)+')');
            return Number((performance.now()-t).toFixed(2));
        }
        async function viewport(width,height){
            await send('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:1,mobile:false});
        }
        async function shot(name,selector){
            await js('document.querySelector('+JSON.stringify(selector)+').scrollIntoView({block:"start"})');
            await delay(90);
            const png=await send('Page.captureScreenshot',{format:'png'});
            fs.writeFileSync(path.join(dir,name),Buffer.from(png.data,'base64'),{flag:'wx'});
        }
        async function pressEnter(selector){
            await js('document.querySelector('+JSON.stringify(selector)+').focus()');
            await wait('document.activeElement===document.querySelector('+JSON.stringify(selector)+')');
            const key={key:'Enter',code:'Enter',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13};
            await send('Input.dispatchKeyEvent',{type:'keyDown',...key,text:'\r',unmodifiedText:'\r'});
            await send('Input.dispatchKeyEvent',{type:'keyUp',...key});
        }
        async function openDemand(){
            await js('document.querySelector("[data-page=exec]").click()');
            await pressEnter('#demand-panel>summary');
            await wait('document.querySelector("#demand-panel").open&&document.querySelectorAll("#demand-results .kpi").length>=10');
        }
        for(const domain of ['Page','Runtime','Log','Network','DOM'])await send(domain+'.enable');
        await viewport(1440,1000);
        const reportMs=await go(report,'relatório governado','#demand-panel');
        const reportStart=performance.now();
        await openDemand();
        const reportInteraction=performance.now()-reportStart;
        await wait('document.querySelector("#demand-results").textContent.includes("Capacidade e publicação")&&document.querySelector("#demand-results").textContent.includes("Validade das decisões humanas")');
        await wait('JSON.parse(document.querySelector("#demand-projection").textContent).Operations.Sources.length===4');
        await wait('!document.querySelector("#demand-results").textContent.includes("[object Object]")');
        await shot('01-operacao-7d.png','#demand-results>details:nth-last-of-type(4)');
        await viewport(390,844);
        await wait('(()=>{const p=document.querySelector("#demand-panel");return p.scrollWidth<=p.clientWidth+1})()');
        await shot('02-operacao-mobile-7d.png','#demand-panel');
        timings.push({Page:'GovernedReport',LoadMs:reportMs,InteractionMs:Number(reportInteraction.toFixed(2))});
        if(reportOnly){
            await wait('JSON.parse(document.querySelector("#demand-projection").textContent).Operations.Sources.every(s=>s.Stages.every(t=>t.Samples>=20||t.P95Ms===null))');
            assert.deepEqual(errors,[]);assert.deepEqual(http,[]);
            fs.writeFileSync(path.join(dir,'chrome-report.json'),JSON.stringify({checks,timings,JS_ERRORS:0,HTTP:0}),{flag:'wx'});
            return;
        }
        await viewport(1440,1000);
        for(const [n,file] of scaled){
            const load=await go(file,'escala '+n,n===25000?'#workspace-overview':'#demand-panel');
            const start=performance.now();
            if(n!==25000){
                await openDemand();
                await wait('document.querySelector(".demand-entities tbody").rows.length===25');
                await js('document.querySelector(".demand-entities .demand-pages button:last-child").click()');
                await wait('document.querySelector(".demand-entities .demand-pages").textContent.includes("2 de")');
            }else{
                await js('document.querySelector("[data-page=exec]").click()');
                await wait('document.querySelector("#workspace-overview").textContent.includes("limite do relatório foi excedido")&&!document.querySelector("#demand-projection")');
            }
            timings.push({Page:'Scale',Revisions:n,LoadMs:load,InteractionMs:Number((performance.now()-start).toFixed(2)),Degraded:n===25000});
        }

        await go(editor,'Central','#demand-profile-model');
        const bundleState=await js('document.querySelector("#json").value');
        await js('document.querySelector("[data-page=demand]").click()');
        await wait('!document.querySelector("[data-panel=demand]").hidden&&document.querySelector("#dprof-hash").textContent.length>60');
        await wait('[...document.querySelectorAll("[data-panel=demand] input,[data-panel=demand] select")].every(e=>document.getElementById(e.getAttribute("aria-describedby")))');
        const profileValue=await js('JSON.parse(document.querySelector("#demand-profile-model").textContent)');
        profileValue.Version='wave07d-chrome';profileValue.WindowDays=45;profileValue.TeamsTopics=['Coordination','Reports'];
        const imported=path.join(dir,'profile-import.json');
        fs.writeFileSync(imported,JSON.stringify(profileValue),{flag:'wx'});
        const root=await send('DOM.getDocument');
        const file=await send('DOM.querySelector',{nodeId:root.root.nodeId,selector:'#dprof-import'});
        await send('DOM.setFileInputFiles',{files:[imported],nodeId:file.nodeId});
        await wait('document.querySelector("#dprof-version").value==="wave07d-chrome"&&!document.querySelector("#dprof-export").disabled');
        await js('(()=>{const el=document.querySelector("#dprof-hours");el.value=96;el.dispatchEvent(new Event("input",{bubbles:true}));})()');
        await wait('document.querySelector("#dprof-hours").value==="96"&&!document.querySelector("#dprof-export").disabled');
        await wait('document.querySelector("#json").value==='+JSON.stringify(bundleState));
        const fingerprint=await js('document.querySelector("#dprof-hash").textContent.split(" ").at(-1)');
        await send('Page.setDownloadBehavior',{behavior:'allow',downloadPath:dir});
        await pressEnter('#dprof-export');
        const exported=path.join(dir,'tfi-demand-profile.json');
        for(let i=0;!fs.existsSync(exported)&&i<100;i++)await delay(50);
        const value=JSON.parse(fs.readFileSync(exported,'utf8'));
        assert.equal(value.FollowUpHours,96);assert.equal(value.WindowDays,45);assert.equal(value.Version,'wave07d-chrome');
        assert.equal(fingerprint,createHash('sha256').update(JSON.stringify(value)).digest('hex'));checks++;
        await shot('03-central-demandas.png','[data-panel=demand]');
        await viewport(390,844);
        await wait('(()=>{const p=document.querySelector("[data-panel=demand]");return p.scrollWidth<=p.clientWidth+1})()');

        await go(review,'instrumento cego','#review-form');
        await wait('document.querySelectorAll("#cases fieldset").length===18&&document.querySelectorAll("#cases select").length===54');
        await wait('JSON.parse(document.querySelector("#review-data").textContent).Cases.every(c=>Object.keys(c).sort().join(",")==="Evidence,Id")');
        await wait('[...document.querySelectorAll("#cases select")].every(e=>e.value==="")');
        assert.deepEqual(errors,[]);assert.deepEqual(http,[]);
        fs.writeFileSync(path.join(dir,'chrome.json'),JSON.stringify({checks,fingerprint,timings,JS_ERRORS:0,HTTP:0}),{flag:'wx'});
    },async()=>{
        const close=address?async()=>{
            browser=await connect(address);
            browser.send(JSON.stringify({id:1,method:'Browser.close'}));
        }:null;
        try {await finishChrome(tracked,close,remove);}finally{tab?.close();browser?.close();}
    },(event,error)=>console.error(event.replace('TFI_6B','TFI_7D'),label,error));
    console.log('TFI_7D_BROWSER_OK checks='+checks+' CSP=ok JS_ERRORS=0 HTTP=0');
    console.log('TFI_7D_TEARDOWN_OK');
}
const args=process.argv.slice(2);
if(args.length!==6&&!(args.length===7&&args[6]==='--report-only'))throw Error('Informe relatório, Central, instrumento, diretório dos perfis de escala, evidências e Chrome.');
main(...args).catch(e=>{console.error(e);process.exitCode=1;});
