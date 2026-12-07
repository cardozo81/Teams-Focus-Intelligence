'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {spawn}=require('node:child_process');
const {createHash}=require('node:crypto');
const {pathToFileURL}=require('node:url');
const {setTimeout:delay}=require('node:timers/promises');
const {trackChrome,ownedProfile,finishChrome,withTeardown}=require('./TfiChromeTeardown');
const {summarize}=require('../../src/modules/TFI.Reporting/assets/demand-analysis');

async function run(report,chromePath,evidenceDir){
    const html=fs.readFileSync(report,'utf8');
    const csp=html.match(/http-equiv="Content-Security-Policy" content="([^"]+)"/)?.[1];
    assert(csp?.includes("connect-src 'none'")&&!csp.includes('unsafe-inline'));
    for(const asset of ['script','style']){
        const body=html.match(new RegExp('<'+asset+'>([\\s\\S]*?)</'+asset+'>'))?.[1];
        assert(body&&csp.includes('sha256-'+createHash('sha256').update(body).digest('base64')));
    }
    assert(!/<(?:script[^>]+src|link[^>]+href)\s*=/i.test(html));
    const raw=html.match(/id="demand-projection">([^<]*)<\/script>/)?.[1];
    assert(raw&&!/(?:wave04-|s-m[0-9]+|shared-calendar|replyto|body|@empresa)/i.test(raw),'projeção minimizada');
    const projection=JSON.parse(raw);
    const all={from:'',until:'',period:'Week',priority:'',channel:'',phase:''};
    const summary=summarize(projection,all);
    assert(summary.entities.length>0&&summary.responseCount>0&&summary.responseAverage>0);
    const team=summarize(projection,{...all,channel:'TeamsMessage'});
    const outlook=summarize(projection,{...all,channel:'OutlookEmail'});
    assert(team.entities.length+outlook.entities.length>summary.entities.length,'filtros por origem sem duplicar total');
    assert(summary.coexisting.some(d=>d.Coverage==='Partial'&&d.Percent===null));
    assert.throws(()=>summarize(projection,{...all,from:'2026-02-31'}));
    for(const period of ['Day','Week','Month']){
        const periods=summarize(projection,{...all,period}).periods;
        assert.equal(periods.reduce((total,[,n])=>total+n,0),summary.entities.length);
    }
    console.log('TFI_7C_PAYLOAD_OK entities='+summary.entities.length+' responses='+summary.responseCount);
    if(process.argv.includes('--payload-only'))return;

    const temp=fs.realpathSync(os.tmpdir());
    const profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-7c-'));
    const remove=ownedProfile(temp,profile);
    const child=spawn(chromePath,['--headless','--no-first-run','--disable-sync','--disable-background-networking','--no-proxy-server',
        '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost','--remote-debugging-port=0','--user-data-dir='+profile,'about:blank'],
        {windowsHide:true,stdio:['ignore','ignore','pipe']});
    const chromeState=trackChrome(child);
    let address,page,browser,sequence=0,checks=0;
    const pending=new Map(),errors=[],http=[];
    function connected(socket){
        return new Promise((resolve,reject)=>{
            const timer=setTimeout(()=>reject(Error('Chrome CDP não conectou')),12000);
            socket.onopen=()=>{clearTimeout(timer);resolve();};
            socket.onerror=()=>{clearTimeout(timer);reject(Error('Falha em Chrome CDP'));};
        });
    }
    await withTeardown(async()=>{
        let stderr='';
        child.stderr.on('data',chunk=>{
            if(address)return;
            stderr=(stderr+chunk).slice(-4096);
            address=stderr.match(/ws:\/\/127\.0\.0\.1:\d+\/devtools\/browser\/[a-f0-9-]+/)?.[0];
        });
        for(let i=0;!address&&!chromeState.stopped&&i<120;i++)await delay(50);
        if(chromeState.launchError)throw chromeState.launchError;
        assert(address,'Chrome CDP local');
        const targets=await (await fetch('http://'+new URL(address).host+'/json/list',{signal:AbortSignal.timeout(12000)})).json();
        page=new WebSocket(targets.find(target=>target.type==='page').webSocketDebuggerUrl);
        await connected(page);
        page.onmessage=({data})=>{
            const message=JSON.parse(data);
            if(message.id){pending.get(message.id)?.(message);pending.delete(message.id);}
            else if(message.method==='Runtime.exceptionThrown')errors.push(message.params.exceptionDetails.text+' '+message.params.exceptionDetails.exception?.description);
            else if(message.method==='Log.entryAdded'&&message.params.entry.level==='error')errors.push(message.params.entry.text);
            else if(message.method==='Network.requestWillBeSent'&&/^https?:/.test(message.params.request.url))http.push(message.params.request.url);
        };
        const call=(method,params={})=>new Promise((resolve,reject)=>{
            const id=++sequence;
            const timer=setTimeout(()=>{pending.delete(id);reject(Error(method+' expirou'));},10000);
            pending.set(id,m=>{clearTimeout(timer);if(m.error)reject(Error(m.error.message));else resolve(m.result);});
            page.send(JSON.stringify({id,method,params}));
        });
        async function js(expression){
            const m=await call('Runtime.evaluate',{expression,returnByValue:true});
            if(m.exceptionDetails)throw Error(m.exceptionDetails.exception?.description||m.exceptionDetails.text);
            return m.result.value;
        }
        async function wait(expression){
            for(let i=0;i<100;i++){if(await js(expression)){checks++;return;}await delay(50);}
            assert.fail(expression+' | '+errors.join(' | '));
        }
        async function screenshot(name){
            await delay(100);
            const shot=await call('Page.captureScreenshot',{format:'png'});
            fs.writeFileSync(path.join(evidenceDir,name),Buffer.from(shot.data,'base64'),{flag:'wx'});
        }
        for(const domain of ['Page','Runtime','Log','Network'])await call(domain+'.enable');
        await call('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
        const nav=await call('Page.navigate',{url:pathToFileURL(path.resolve(report)).href});
        assert(!nav.errorText&&!nav.isDownload);
        await wait('document.readyState==="complete"&&!!document.querySelector("#demand-panel")');
        await js('document.querySelector("[data-page=exec]").click()');
        await wait('!document.querySelector("#workspace-overview").hidden');
        await js('document.querySelector("#demand-panel>summary").focus()');
        await wait('document.activeElement===document.querySelector("#demand-panel>summary")');
        const enter={key:'Enter',code:'Enter',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13};
        await call('Input.dispatchKeyEvent',{type:'keyDown',...enter,text:'\r',unmodifiedText:'\r'});
        await call('Input.dispatchKeyEvent',{type:'keyUp',...enter});
        await wait('document.querySelector("#demand-panel").open&&document.querySelectorAll("#demand-results .kpi").length===11');
        await wait('Array.from(document.querySelectorAll("#demand-panel input,#demand-panel select")).every(e=>document.getElementById(e.getAttribute("aria-describedby")))');
        await wait('/\\d{2}\\/\\d{2}\\/\\d{4} \\d{2}:\\d{2}:\\d{2}/.test(document.querySelector("#demand-status").textContent)');
        await js('document.querySelector("#demand-panel").scrollIntoView({block:"start"})');
        await screenshot('01-demandas.png');
        await js('document.querySelector("#demand-results button[aria-label^=\\"Ver evidências\\"]").click()');
        await wait('document.querySelector("#demand-detail details").open');
        await js('document.querySelector("#demand-detail").scrollIntoView({block:"start"})');
        await screenshot('02-evidencias.png');
        await js('(()=>{const s=document.querySelector("#demand-channel");s.value="TeamsMessage";s.dispatchEvent(new Event("change",{bubbles:true}));})()');
        await wait('document.querySelector("#demand-results .kpi .value").textContent==='+JSON.stringify(String(team.entities.length)));
        await js('document.querySelector("#demand-reset").click()');
        await wait('document.querySelector("#demand-results .kpi .value").textContent==='+JSON.stringify(String(summary.entities.length)));
        const px=summarize(projection,{...all,priority:'PX'}).entities.length;
        await js('(()=>{const s=document.querySelector("#demand-priority");s.value="PX";s.dispatchEvent(new Event("change",{bubbles:true}));})()');
        await wait('document.querySelector("#demand-priority").value==="PX"&&document.querySelector("#demand-results .kpi .value").textContent==='+JSON.stringify(String(px)));
        await js('document.querySelector("#demand-reset").click()');
        await call('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:false});
        await wait('(()=>{const p=document.querySelector("#demand-panel");return p.scrollWidth<=p.clientWidth+1})()');
        await js('document.querySelector("#demand-panel").scrollIntoView({block:"start"})');
        await screenshot('03-demandas-mobile.png');
        assert.deepEqual(errors,[]);assert.deepEqual(http,[]);
    },async()=>{
        const close=address?async()=>{
            browser=new WebSocket(address);
            await connected(browser);
            browser.send(JSON.stringify({id:1,method:'Browser.close'}));
        }:null;
        try {await finishChrome(chromeState,close,remove);}finally{page?.close();browser?.close();}
    });
    console.log('TFI_7C_BROWSER_OK checks='+checks+' CSP=ok JS_ERRORS=0 HTTP=0');
    console.log('TFI_7C_TEARDOWN_OK');
}
const [report,chrome,evidence]=process.argv.slice(2);
if(!report||!chrome||!evidence)throw Error('Uso: node Test-TfiWave07CChrome.js HTML Chrome Evidências');
run(report,chrome,evidence).catch(e=>{console.error(e);process.exitCode=1;});
