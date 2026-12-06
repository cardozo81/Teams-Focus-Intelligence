'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {spawn}=require('node:child_process');
const {createHash}=require('node:crypto');
const {pathToFileURL}=require('node:url');
const {setTimeout:delay}=require('node:timers/promises');
const {seed}=require('./Test-TfiAgendaAnalysis');
const {trackChrome,ownedProfile,finishChrome,withTeardown}=require('./TfiChromeTeardown');

async function run(report,browser,empty,standalone,fallback,screenshot) {
    const html=fs.readFileSync(report,'utf8');
    const [,policy]=html.match(/http-equiv="Content-Security-Policy" content="([^"]+)"/);
    assert(policy.includes("connect-src 'none'")&&!policy.includes('unsafe-inline'));
    assert(!/<iframe\b|<(?:script[^>]+src|link[^>]+href)\s*=/i.test(html));
    for(const tag of ['script','style']){
        const [,asset]=html.match(new RegExp('<'+tag+'>([\\s\\S]*?)</'+tag+'>'));
        assert(policy.includes('sha256-'+createHash('sha256').update(asset).digest('base64')));
    }
    const temp=fs.realpathSync(os.tmpdir());
    const profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-'));
    const remove=ownedProfile(temp,profile);
    const chrome=spawn(browser,['--headless','--no-first-run','--disable-sync','--disable-background-networking',
        '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost','--remote-debugging-port=0','--user-data-dir='+profile,'about:blank'],
        {windowsHide:true,stdio:['ignore','ignore','pipe']});
    const process=trackChrome(chrome);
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
        };
        const send=(method,params={})=>new Promise((resolve,reject)=>{
            const id=++seq;
            const timer=setTimeout(()=>{pending.delete(id);reject(Error(method));},10000);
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
        async function go(file,selector){
            await value('window.tfiBeforeNavigation=true');
            await send('Page.navigate',{url:pathToFileURL(path.resolve(file)).href});
            await waitFor('!window.tfiBeforeNavigation&&!!document.querySelector('+JSON.stringify(selector)+')');
        }
        async function click(selector){
            await value('document.querySelector('+JSON.stringify(selector)+').click()');
        }
        async function change(name,newValue){
            await value('(()=>{const el=document.getElementById('+JSON.stringify(name)+');el.value='+JSON.stringify(newValue)+';el.dispatchEvent(new Event("change"));})()');
        }
        async function exactly(expr,expected){
            assert.deepEqual(await value(expr),expected,expr+'\n'+errors.join('\n'));checks++;
        }
        async function contains(expr,expected){
            assert.match(await value(expr),expected,expr+'\n'+errors.join('\n'));checks++;
        }
        for(const domain of ['Page','Runtime','Log','Network','Performance'])await send(domain+'.enable');
        await send('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
        await go(report,'#agenda-filter-category');
        await exactly('document.querySelectorAll("#nav button").length',13);
        await click('[data-page=calendar]');
        await contains('document.getElementById("agenda-kpis").textContent',/840 min.*810 min.*30 min.*Não aferido/);
        await contains('document.getElementById("agenda-extra").textContent',/390 min \/ 420 min/);
        await contains('document.getElementById("agenda-periods").textContent',/Semana de 07\/12\/2026.*810.*100%.*Mês 12\/2026.*810.*100%/);
        await exactly('document.querySelectorAll("#agenda-grid .agenda-grid-day").length',7);
        await click('#agenda-whole');
        await change('agenda-mode','day');
        await exactly('document.querySelectorAll("#agenda-grid .agenda-grid-day").length',1);
        await contains('document.getElementById("agenda-kpis").textContent',/120 min.*90 min.*30 min/);
        await value('document.querySelector("#agenda-grid .agenda-slot").focus()');
        await send('Input.dispatchKeyEvent',{type:'keyDown',key:'Enter',code:'Enter',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13,text:'\r'});
        await send('Input.dispatchKeyEvent',{type:'keyUp',key:'Enter',code:'Enter',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13});
        await exactly('document.activeElement.id','agenda-selected-title');
        await click('#agenda-close-detail');
        await exactly('document.activeElement.classList.contains("agenda-slot")',true);
        await change('agenda-mode','month');
        await exactly('document.querySelectorAll("#agenda-grid .unobserved").length>0',true);
        await click('#agenda-grid .agenda-month-day button');
        await exactly('document.getElementById("agenda-mode").value','day');
        await click('#agenda-next');
        await exactly('document.getElementById("agenda-anchor").value','2026-12-08');
        await click('#agenda-prev');
        await change('agenda-filter-category','Project');
        await change('agenda-filter-source','Shared');
        await value('window.tfiBeforeNavigation=true');
        await send('Page.reload');
        await waitFor('!window.tfiBeforeNavigation&&document.querySelector("[aria-current=page]")?.dataset.page==="calendar"');
        await exactly('document.getElementById("agenda-filter-category").value','Project');
        await exactly('document.getElementById("agenda-filter-source").value','Shared');
        await exactly('document.getElementById("agenda-mode").value','day');
        await click('#agenda-reset');
        await change('agenda-from-day','2026-12-07');
        await change('agenda-from-time','09:00:01');
        await change('agenda-to-day','2026-12-07');
        await change('agenda-to-time','10:00:00');
        await contains('document.getElementById("agenda-coverage").textContent',/09:00:01.*10:00:00/);
        await contains('document.getElementById("agenda-kpis").textContent',/59,98 min/);
        await click('#agenda-clear-range');
        await click('#agenda-policy-details summary');
        await click('#agenda-tentative');
        await click('#agenda-policy [type=submit]');
        await contains('document.getElementById("agenda-kpis").textContent',/900 min.*870 min/);
        await click('#agenda-default-policy');
        await change('agenda-buckets','20, 45, 90');
        await click('#agenda-policy [type=submit]');
        await exactly('TfiAgendaUi.capture().bucketLimits',[20,45,90]);
        await click('#agenda-custom');
        await change('agenda-work','09:00-12:00, 11:00-15:00');
        await click('#agenda-policy [type=submit]');
        await contains('document.getElementById("agenda-error").textContent',/limites da jornada/);
        await click('#agenda-default-policy');
        await click('#agenda-plan-details summary');
        await contains('document.getElementById("agenda-plans").textContent',/8 projeção/);
        await click('[data-page=complementary-ai]');
        await exactly('[...document.querySelector("#complementary-ai .cards").querySelectorAll("strong")].map(el=>el.textContent)',['38','16','22']);
        await click('[data-page=outlook]');
        await change('mail-basis','History');
        await contains('document.getElementById("mail-chart-basis").textContent',/revisões/);
        await click('[data-page=calendar]');
        if(screenshot){
            const result=await send('Page.captureScreenshot',{format:'png'});
            fs.writeFileSync(screenshot,Buffer.from(result.data,'base64'));
        }
        await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:true});
        await exactly('document.documentElement.scrollWidth<=document.documentElement.clientWidth',true);
        await go(fallback,'#cal-current-period');
        await click('[data-page=calendar]');
        await contains('document.getElementById("calendar").textContent',/excede o limite de publicação/);
        await exactly('document.getElementById("agenda-projection")',null);
        await exactly('document.querySelectorAll("#cal-detail tr").length',0);
        await contains('document.getElementById("cal-cards").textContent',/Tempo ocupado \(min\)810.*Sobreposição de compromissos \(min\)30/);
        await contains('document.getElementById("cal-secondary-cards").textContent',/Tempo bruto \(min\)840/);
        await go(empty,'[data-page=calendar]');
        await click('[data-page=calendar]');
        await contains('document.getElementById("calendar").textContent',/não foi disponibilizada/);
        await go(standalone,'[data-page=analysis]');
        await exactly('document.querySelectorAll("#nav button").length',10);
        await exactly('document.getElementById("agenda-projection")',null);
        await send('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
        const crossed=seed(1,31),original=crossed.Events[0];
        const monday=crossed.Days[7].Hours[0],jan=crossed.Days[25].Hours[9];
        crossed.Events=[{...original,Start:monday-1800,End:monday+1800,Category:'Focus'},
            {...original,Start:jan,End:jan+3600,Category:'Project'}];
        const pathCrossed=path.join(profile,'concentracao.html');
        fs.writeFileSync(pathCrossed,html.replace(/(<script type="application\/json" id="agenda-projection">)[^<]*(<\/script>)/,
            (_,start,end)=>start+JSON.stringify(crossed)+end));
        await go(pathCrossed,'#agenda-filter-category');
        await click('[data-page=calendar]');
        const cells='[...document.querySelectorAll("#agenda-periods tbody tr")].map(r=>[...r.cells].map(c=>c.textContent))';
        const chooseRows=from=>cells+'.filter(r=>'+JSON.stringify(from)+'.includes(r[0])).map(r=>[r[0],r[3],r[4]])';
        await exactly(chooseRows(['Semana de 07/12/2026','Semana de 14/12/2026','Semana de 28/12/2026','Mês 12/2026','Mês 01/2027']),
            [['Semana de 07/12/2026','30','25%'],['Mês 12/2026','60','50%'],['Semana de 14/12/2026','30','25%'],['Semana de 28/12/2026','60','50%'],['Mês 01/2027','60','50%']]);
        await change('agenda-filter-category','Focus');
        await exactly(chooseRows(['Mês 12/2026','Mês 01/2027']),
            [['Mês 12/2026','60','100%'],['Mês 01/2027','0','0%']]);
        await change('agenda-filter-category','Routine');
        await exactly(chooseRows(['Mês 12/2026']),[['Mês 12/2026','0','Não aplicável']]);
        await click('#agenda-policy-details summary');
        await change('agenda-buckets','20, 45, 90');
        await click('#agenda-policy [type=submit]');
        await contains('document.getElementById("agenda-extra").textContent',/20 a <45 min.*45 a <90 min.*≥90 min/);
        await value('window.tfiBeforeNavigation=true');
        await send('Page.reload');
        await waitFor('!window.tfiBeforeNavigation&&document.querySelector("[aria-current=page]")?.dataset.page==="calendar"');
        await exactly('TfiAgendaUi.capture().bucketLimits',[20,45,90]);
        await change('agenda-buckets','45, 20, 90');
        await click('#agenda-policy [type=submit]');
        await contains('document.getElementById("agenda-error").textContent',/três limites inteiros/);
        await exactly('TfiAgendaUi.capture().bucketLimits',[20,45,90]);
        await click('#agenda-default-policy');
        await exactly('TfiAgendaUi.capture().bucketLimits',[15,30,60]);
        for(const count of [34,120,400]){
            const file=path.join(profile,'agenda-'+count+'.html');
            const mocked=html.replace(/(<script type="application\/json" id="agenda-projection">)[^<]*(<\/script>)/,
                (_,start,end)=>start+JSON.stringify(seed(count,31))+end);
            fs.writeFileSync(file,mocked);
            await go(file,'#agenda-filter-category');
            await click('[data-page=calendar]');
            const before=await send('Performance.getMetrics');
            const samples=await value('(async()=>{const select=document.getElementById("agenda-filter-category");const response=[];'+
                'for(let i=0;i<26;i++){await new Promise(requestAnimationFrame);const start=performance.now();select.value=i%2?"Project":"";'+
                'select.dispatchEvent(new Event("change"));document.getElementById("agenda-grid").getBoundingClientRect();'+
                'if(i>=6)response.push(performance.now()-start);}return response.sort((a,b)=>a-b);})()',true);
            const after=await send('Performance.getMetrics');
            const get=(sample,name)=>sample.metrics.find(entry=>entry.name===name)?.value;
            console.log('TFI_6B_BENCH_CHROME '+JSON.stringify({count,days:31,warmup:6,measured:20,p50Ms:samples[9],p95Ms:samples[18],
                taskSeconds:get(after,'TaskDuration')-get(before,'TaskDuration'),heapUsedBytes:get(after,'JSHeapUsedSize')}));
        }
        assert.deepEqual(errors,[]);
        assert.deepEqual(http,[]);
    },async ()=>{
        const requestClose=browserAddress?()=>new Promise((resolve,reject)=>{
            browserSocket=new WebSocket(browserAddress);
            const timer=setTimeout(()=>reject(Error('Canal de encerramento do Chrome indisponível')),2000);
            browserSocket.onopen=()=>{
                clearTimeout(timer);
                try{browserSocket.send(JSON.stringify({id:1,method:'Browser.close'}));resolve();}
                catch(error){reject(error);}
            };
            browserSocket.onerror=()=>{clearTimeout(timer);reject(Error('Canal de encerramento do Chrome falhou'));};
        }):null;
        try{await finishChrome(process,requestClose,remove);}
        finally{
            chrome.stderr.destroy();
            chrome.unref();
            browserSocket?.close();
            socket?.close();
        }
    },(marker,error)=>console.error(marker,error));
    console.log('TFI_6B_BROWSER_OK checks='+checks+' CSP=ok HTTP=0');
    console.log('TFI_6B_TEARDOWN_OK');
}
const [report,browser,empty,standalone,fallback,screenshot]=process.argv.slice(2);
if(!report||!browser||!empty||!standalone||!fallback||typeof WebSocket==='undefined')throw Error('Uso: node Test-TfiWave06BChrome.js HTML Chrome HTML-sem-dados HTML-Teams HTML-legado [captura]');
run(report,browser,empty,standalone,fallback,screenshot).catch(error=>{console.error(error);process.exitCode=1;});
