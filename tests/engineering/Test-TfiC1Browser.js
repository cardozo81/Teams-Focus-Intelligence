'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { spawn } = require('node:child_process');
const { pathToFileURL } = require('node:url');
const assert = require('node:assert/strict');

const [browser, directory, baseline, report, updated, empty, partial, offline, poison] = process.argv.slice(2);
const stage = baseline === 'M8D' ? 'M8D' : baseline === 'C1Fix' ? 'Fix' : baseline === 'UX10' ? 'UX10' : (report ? 'M7B' : 'M7A');
const checks = [];
const external = new Set();
const errors = [];
const profile = path.join(directory, 'browser-profile');
const processHandle = spawn(browser, [
    '--headless=new', '--disable-background-networking', '--disable-component-update',
    '--disable-sync', '--disable-default-apps', '--disable-extensions', '--no-first-run',
    '--no-default-browser-check', '--remote-debugging-address=127.0.0.1', '--remote-debugging-port=0',
    '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost', '--user-data-dir=' + profile,
    'about:blank'
], { stdio: 'ignore', windowsHide: true });

function check(condition, label) {
    assert.ok(condition, label);
    checks.push(label);
}

async function waitFor(action) {
    for (let attempt = 0; attempt < 120; attempt++) {
        const result = await action();
        if (result) return result;
        await new Promise(resolve => setTimeout(resolve, 100));
    }
    throw new Error('Tempo esgotado no navegador.');
}

async function main() {
    const endpointFile = path.join(profile, 'DevToolsActivePort');
    const port = await waitFor(() => {
        if (processHandle.exitCode !== null) throw new Error('Navegador encerrou antes da validação.');
        if (!fs.existsSync(endpointFile)) return null;
        return Number(fs.readFileSync(endpointFile, 'utf8').split(/\r?\n/)[0]) || null;
    });
    const tabs = await (await fetch('http://127.0.0.1:' + port + '/json/list')).json();
    const page = tabs.find(item => item.type === 'page');
    const socket = new WebSocket(page.webSocketDebuggerUrl);
    await new Promise((resolve, reject) => {
        socket.addEventListener('open', resolve, { once: true });
        socket.addEventListener('error', reject, { once: true });
    });
    const pending = new Map();
    let sequence = 0;
    socket.addEventListener('message', ({data}) => {
        const message = JSON.parse(data);
        if (pending.has(message.id)) {
            const {resolve, reject, timer} = pending.get(message.id);
            clearTimeout(timer);
            pending.delete(message.id);
            if (message.error) reject(new Error(message.error.message));
            else resolve(message.result);
        }
        if (message.method === 'Network.requestWillBeSent' && /^(https?|wss?):/.test(message.params.request.url)) {
            external.add(message.params.request.url);
        }
        if (message.method === 'Runtime.exceptionThrown') errors.push(message.params.exceptionDetails.text);
        if (message.method === 'Log.entryAdded' && message.params.entry.source === 'security' &&
            message.params.entry.level === 'error') errors.push(message.params.entry.text);
    });
    function call(method, params = {}) {
        return new Promise((resolve, reject) => {
            const id = ++sequence;
            const timer = setTimeout(() => {
                pending.delete(id);
                reject(new Error('Tempo esgotado em ' + method));
            }, 12000);
            pending.set(id, {resolve, reject, timer});
            socket.send(JSON.stringify({id, method, params}));
        });
    }
    async function evaluate(expression) {
        const result = await call('Runtime.evaluate', {expression, returnByValue: true});
        if (result.exceptionDetails) throw new Error(result.exceptionDetails.exception.description);
        return result.result.value;
    }
    async function navigate(file) {
        await call('Page.navigate', {url: pathToFileURL(file).href});
        await waitFor(() => evaluate("document.readyState === 'complete' && document.querySelectorAll('#nav [data-page]').length === 10"));
    }
    async function screenshot(prefix, width, height, file, comparePage) {
        await call('Emulation.setDeviceMetricsOverride', {width, height, deviceScaleFactor: 1, mobile: false});
        await navigate(file);
        if (comparePage) await evaluate("document.querySelector('#nav [data-page=groups]').click()");
        const result = await call('Page.captureScreenshot', {format: 'png'});
        fs.writeFileSync(path.join(directory, prefix + '-' + width + 'x' + height + '.png'), Buffer.from(result.data, 'base64'), {flag:'wx'});
    }
    try {
        await call('Page.enable');
        await call('Runtime.enable');
        await call('Log.enable');
        await call('Network.enable');
        await call('Network.emulateNetworkConditions', {offline: true, latency: 0, downloadThroughput: 0, uploadThroughput: 0});
        if (stage === 'M8D') {
            await navigate(report);
            await validateRefresh({check, evaluate, navigate, updated, empty, partial, offline});
        } else if (stage === 'Fix') {
            await navigate(report);
            await validateFix({check, evaluate, navigate, updated});
        } else if (stage === 'UX10') {
            await validateUx10({check,evaluate,call,navigate,report,baselineFile:updated,gapFile:empty,refreshFile:partial});
        } else if (stage === 'M7A') {
            for (const [width, height] of [[1366, 768], [1920, 1080]]) {
                await screenshot('baseline-executiva', width, height, baseline, false);
                await screenshot('baseline-grupos', width, height, baseline, true);
            }
            const inventory = await evaluate("Array.from(document.querySelectorAll('#nav [data-page]'), e => e.dataset.page)");
            check(inventory.join(',') === 'exec,analysis,groups,attention,history,ops,quality,ai,future,accept', 'dez visões da baseline');
            check(await evaluate("document.querySelectorAll('#presets button').length === 6"), 'seis presets da baseline');
            check(await evaluate("document.querySelector('#collapse').click(); document.querySelector('#shell').classList.contains('collapsed')"), 'sidebar original retrátil');
        } else {
            for (const [width, height] of [[1366, 768], [1920, 1080]]) {
                await screenshot('operacional-executiva', width, height, report, false);
                await screenshot('operacional-grupos', width, height, report, true);
            }
            await navigate(report);
            await validateReport({check, evaluate, call, navigate, report, updated, empty, partial, offline, poison});
        }
        check(external.size === 0, 'nenhuma solicitação HTTP, HTTPS ou WebSocket da página');
        check(errors.length === 0, 'nenhum erro JavaScript ou de CSP');
        fs.writeFileSync(path.join(directory, 'resultado.json'), JSON.stringify({stage, checks}, null, 2), {flag:'wx'});
        console.log(stage + '_BROWSER_OK verificações=' + checks.length);
    } finally {
        try { await call('Browser.close'); } catch (error) {
            if (processHandle.exitCode === null) processHandle.kill();
        }
        socket.close();
    }
}

async function validateReport({check, evaluate, call, navigate, report, updated, empty, partial, offline, poison}) {
    const click = selector => evaluate('document.querySelector('+JSON.stringify(selector)+').click(); true');
    const value = metric => evaluate('document.querySelector("[data-metric='+metric+']")?.dataset.value ?? null');
    const choose = (id,key) => evaluate('document.getElementById('+JSON.stringify(id)+').value='+JSON.stringify(key)+
        '; document.getElementById('+JSON.stringify(id)+').dispatchEvent(new Event("change")); true');
    check(await value('REV_CLASSIFIED_COUNT') === '35', 'histórico de classificações da base');
    check(await value('REV_GREETING_COUNT') === '1', 'saudação reconciliada no card');
    check(await evaluate("model.Summary.Deliveries === 36 && model.Frontier.Critical === 37 && model.Frontier.Analytical === 37"), 'snapshot reconciliado');
    check(await evaluate("stamp('2018-11-04T03:30:00Z') === '04/11/2018 01:30:00' && stamp('2026-12-03T02:59:59Z') === '02/12/2026 23:59:59'"), 'horário civil com horário de verão histórico');
    const points = await evaluate("document.querySelectorAll('svg[aria-label=\"Evolução diária\"] circle').length");
    check(points === 2, 'série usa dois valores no único dia observado');
    await click('.ringlegend button:nth-child(2)');
    check(await value('REV_CLASSIFIED_COUNT') === '1', 'drill-down da composição reconcilia card');
    await choose('pri','P4');
    check(await value('REV_GREETING_COUNT') === '1', 'categoria e prioridade coordenadas');
    await choose('direction','RECEIVED_COUNT');
    check(await evaluate("document.querySelector('[data-metric=REV_CLASSIFIED_COUNT]').dataset.status === 'Incompatible'"), 'cruzamento sem suporte explicitado');
    await click('#reset');
    check(await value('REV_CLASSIFIED_COUNT') === '35', 'reset da seleção');
    await click('[data-preset="7"]');
    check(await evaluate("Boolean(document.querySelector('[data-preset=\"7\"].active')) && document.querySelector('#end').value >= document.querySelector('#start').value"), 'preset de período civil');
    await choose('start','2090-01-01');
    check(await evaluate("document.querySelector('#banner').textContent.includes('Intervalo inválido')"), 'intervalo invertido explícito');
    await click('#reset');
    await click('#nav [data-page=history]');
    await click('[data-basis=stock]');
    check(await value('CURRENT_CLASSIFIED_COUNT') === '33', 'estoque vigente após exclusão e edição');
    check(await evaluate("document.querySelector('#view').textContent.includes('A comparação requer janelas e universos compatíveis.')"), 'comparação indeterminada');
    await click('#nav [data-page=groups]');
    await click('tbody button');
    check(await evaluate("document.activeElement.id === 'groupdetail' && document.getElementById('groupdetail').textContent.includes('Demandas:')"), 'drill-down por grupo e foco');
    await click('th button:nth-child(1)');
    check(await evaluate("document.querySelector('th[aria-sort]')?.getAttribute('aria-sort') === 'ascending'"), 'tabela ordenável');
    const navigation = await evaluate("Array.from(document.querySelectorAll('#nav [data-page]'), e=>e.dataset.page)");
    for (const page of navigation) {
        await click('#nav [data-page='+page+']');
        check(await evaluate("document.activeElement.id === 'title' && Boolean(document.querySelector('#title').textContent)"), 'navegação com foco em '+page);
    }
    await click('#view .check input');
    check(await evaluate("Boolean(document.querySelector('#view input:checked'))"), 'marcação técnica de aceite');
    await click('#view button');
    check(await evaluate("!document.querySelector('#view input:checked')"), 'limpeza do aceite local');
    await evaluate("document.getElementById('collapse').focus()");
    await call('Input.dispatchKeyEvent',{type:'keyDown',key:' ',text:' ',code:'Space',windowsVirtualKeyCode:32});
    await call('Input.dispatchKeyEvent',{type:'keyUp',key:' ',code:'Space',windowsVirtualKeyCode:32});
    check(await evaluate("document.getElementById('collapse').getAttribute('aria-expanded') === 'false'"), 'sidebar acionada por teclado');
    await call('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:false});
    await navigate(report);
    check(await evaluate("document.documentElement.scrollWidth <= innerWidth"), 'reflow sem rolagem horizontal da página');
    await navigate(updated);
    check(await evaluate("model.Summary.Deliveries === 2 && model.Frontier.Backlog === 0"), 'relatório após reabertura e atualização manual');
    await click('#nav [data-page=groups]');
    check(await evaluate("Boolean(document.querySelector('svg[aria-label=\"Pareto de demandas por grupo\"] polyline')) && model.Summary.SimulatedIntents === 1"), 'demanda P2 persistida alimenta Pareto de grupo');
    await navigate(empty);
    check(await evaluate("model.State === 'Empty' && document.querySelector('#view').textContent.includes('Nenhuma janela')"), 'estado vazio');
    await navigate(partial);
    check(await evaluate("model.State === 'Partial' && model.Frontier.Backlog === 1 && document.querySelector('#banner').textContent.includes('aguardam projeção')"), 'snapshot parcial com atraso explícito');
    await navigate(offline);
    check(await evaluate("model.State === 'Unavailable' && document.querySelector('#banner').textContent.includes('indisponível')"), 'estado indisponível');
    await navigate(poison);
    await click('#nav [data-page=analysis]');
    check(await evaluate("!document.querySelector('img') && !document.documentElement.outerHTML.includes('TFI_EXCLUIR_CONTEUDO_TESTE')"), 'entrada maliciosa fica inerte e campo bruto excluído');
}

async function validateFix({check, evaluate, navigate, updated}) {
    const status = () => evaluate("document.querySelector('[data-group-activity]').dataset.groupActivity");
    const label = () => evaluate("document.querySelector('[data-group-activity] .value').textContent");
    const click = selector => evaluate('document.querySelector('+JSON.stringify(selector)+').click(); true');
    async function day(number) {
        const date = '2026-12-'+String(number).padStart(2,'0');
        await evaluate('for (const id of ["start","end"]) document.getElementById(id).value='+JSON.stringify(date)+
            '; document.getElementById("end").dispatchEvent(new Event("change")); true');
    }
    await click('#nav [data-page=groups]');
    check(await status() === 'Observed' && Number(await label()) > 0, 'grupo ativo observado no SQLite');
    await day(3);
    check(await status() === 'Unavailable' && await label() === 'Sem linhas no recorte', 'dia sem linhas não vira zero');
    await click('#reset');
    await evaluate("document.getElementById('direction').value='RECEIVED_COUNT'; document.getElementById('direction').dispatchEvent(new Event('change')); true");
    check(await status() === 'Incompatible' && await label() === 'Recorte indisponível', 'recorte incompatível');
    await navigate(updated);
    const gap = await evaluate("({points:document.querySelectorAll('.chart circle').length,segments:document.querySelectorAll('.chart line[stroke-width]').length})");
    check(gap.points === 5 && gap.segments === 2, 'dias descontínuos não são conectados nem preenchidos');
    const positions=await evaluate("Array.from(document.querySelectorAll('.chart circle')).filter(p=>p.getAttribute('aria-label').includes('Classificações')).map(p=>Number(p.getAttribute('cx')))");
    check(positions.length===4 && Math.abs((positions[2]-positions[1])-3*(positions[1]-positions[0]))<0.001,'hiato de três dias tem largura três vezes maior que um dia');
    console.log('SÉRIE: escala proporcional a dias civis; hiatos sem preenchimento.');
    await evaluate("byId('start').value='2026-12-09';byId('end').value='2026-12-09';byId('end').dispatchEvent(new Event('change'));true");
    check(await evaluate("byId('banner').textContent.includes('Sem dados sintéticos no período') && byId('banner').textContent.includes('não significa zero mensagens')"),'ausência de dados no período explicitada');
    await click('[data-preset=available]');
    check(await evaluate("byId('start').value==='2026-12-02' && byId('end').value==='2026-12-07' && state.preset==='available'"),'atalho para janela materializada');
    await click('#nav [data-page=groups]');
    await day(3);
    check(await status() === 'Observed' && await label() === '0', 'zero de grupo materializado');
    await day(6);
    check(await status() === 'Unknown' && await label() === 'Desconhecido', 'informação desconhecida');
    await day(7);
    check(await status() === 'Partial' && await label() === 'Cobertura parcial', 'cobertura parcial sem contagem conhecida');
}

main().catch(error => {
    console.error(error.message);
    console.error(JSON.stringify({external: [...external], errors}));
    if (processHandle.exitCode === null) processHandle.kill();
    process.exitCode = 1;
});

async function validateRefresh({check, evaluate, navigate, updated: powershell, empty: entry, partial: lab, offline: manualFile}) {
    const { execFile } = require('node:child_process');
    const { promisify } = require('node:util');
    const run = promisify(execFile);
    const click = selector => evaluate('document.querySelector('+JSON.stringify(selector)+').click(); true');
    const getState = () => evaluate("({n:model.Frontier.Critical,page:state.page,basis:state.basis,start:byId('start').value,end:byId('end').value,group:byId('group').value,type:byId('type').value,collapsed:byId('shell').classList.contains('collapsed')})");
    check(await evaluate("model.RefreshSeconds===5 && model.Frontier.Critical===7 && byId('tfi-refresh-status').textContent.includes('5 s')"), 'refresh habilitado apenas no relatório operacional');
    await click('#tfi-refresh-pause');
    await click('#nav [data-page=history]');
    await click('[data-basis=stock]');
    await evaluate("byId('group').selectedIndex=1; byId('group').dispatchEvent(new Event('change')); byId('type').value='GROUP_COUNT'; byId('type').dispatchEvent(new Event('change')); true");
    await click('#collapse');
    const prior = await getState();
    check(prior.group.length>0 && prior.basis==='stock' && prior.collapsed && prior.start && prior.end, 'seleções antes da atualização');
    await run(powershell,['-NoProfile','-NonInteractive','-File',entry,'-Name',lab,'-MaxPolls','1'],{timeout:120000,windowsHide:true,maxBuffer:1024*1024});
    check((await getState()).n===7, 'pausa preserva a versão exibida enquanto TFI atualiza arquivo');
    await click('#tfi-refresh-pause');
    await waitFor(async () => {
        try { return (await getState()).n===14; } catch (error) { return false; }
    });
    const next = await getState();
    check(next.n===14, 'reload automático leu a nova geração persistida');
    check(next.page===prior.page && next.basis===prior.basis && next.collapsed===prior.collapsed, 'navegação, base e sidebar preservadas');
    check(next.start===prior.start && next.end===prior.end && next.group===prior.group && next.type===prior.type, 'período e filtros preservados');
    await click('#tfi-refresh-pause');
    const manualOrigin = await evaluate('performance.timeOrigin');
    await click('#tfi-refresh-now');
    await waitFor(async () => {
        try { return await evaluate("document.readyState==='complete' && performance.timeOrigin > "+manualOrigin+" && history.state?.paused===true && byId('tfi-refresh-pause').getAttribute('aria-pressed')==='true'"); }
        catch (error) { return false; }
    });
    check(await evaluate("byId('tfi-refresh-status').textContent.includes('pausada')"), 'refresh manual real conserva pausa');
    // Caso negativo controlado: identificador sintético válido, ausente no snapshot.
    const absentOrigin = await evaluate('performance.timeOrigin');
    await evaluate("const saved=history.state; saved.filters.group='grupo-sintetico-ausente'; history.replaceState(saved,'','#history'); location.reload(); true");
    await waitFor(async () => {
        try { return await evaluate("document.readyState==='complete' && performance.timeOrigin > "+absentOrigin+" && byId('group').value==='grupo-sintetico-ausente'"); }
        catch (error) { return false; }
    });
    check(await evaluate("byId('group').value==='grupo-sintetico-ausente' && byId('group').selectedOptions[0].disabled"), 'grupo ausente não amplia recorte para Todos');
    await navigate(manualFile);
    check(await evaluate("!byId('tfi-refresh-now') && !Object.hasOwn(model,'RefreshSeconds')"), 'modo manual C1 permanece sem atualização automática');
}

async function validateUx10({check,evaluate,call,navigate,report,baselineFile,gapFile,refreshFile}) {
    const pages=['exec','analysis','groups','attention','history','ops','quality','ai','future','accept'];
    const click=selector=>evaluate('document.querySelector('+JSON.stringify(selector)+').click(); true');
    const choose=(id,value)=>evaluate('document.getElementById('+JSON.stringify(id)+').value='+JSON.stringify(value)+
        ';document.getElementById('+JSON.stringify(id)+').dispatchEvent(new Event("change"));true');
    const day=async value=>{await choose('start',value);await choose('end',value);};
    const files=[];
    const sizes=[[1366,768],[1920,1080]];
    for (const [width,height] of sizes) {
        await call('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:1,mobile:false});
        for (const [kind,file] of [['baseline',baselineFile],['operacional',report]]) {
            await navigate(file);
            await click('#reset');
            await day('2026-12-02');
            check(await evaluate("document.querySelector('#start').value==='2026-12-02' && document.querySelector('#end').value==='2026-12-02'"),kind+' recorte civil comum '+width);
            for (const page of pages) {
                await click('#nav [data-page='+page+']');
                await evaluate('window.scrollTo(0,0);true');
                const info=await evaluate("({page:document.querySelector('#nav [aria-current=page]')?.dataset.page,title:document.querySelector('#title').textContent,bodyHeight:document.documentElement.scrollHeight,bodyWidth:document.documentElement.scrollWidth,width:innerWidth,height:innerHeight})");
                if (kind==='operacional') check(info.page===page && !!info.title && info.bodyWidth<=width,page+' navegação e largura '+width);
                else check(info.page===page && !!info.title,'baseline '+page+' '+width);
                const name=kind+'-'+page+'-'+width+'x'+height;
                const viewport=await call('Page.captureScreenshot',{format:'png'});
                fs.writeFileSync(path.join(directory,name+'.png'),Buffer.from(viewport.data,'base64'),{flag:'wx'});
                files.push({...info,file:name+'.png',kind,capture:'viewport'});
                // Capturar conteúdo abaixo da dobra, sem alterar viewport ou escalas.
                if (info.bodyHeight>height) {
                    const metrics=await call('Page.getLayoutMetrics');
                    const fullHeight=Math.ceil(metrics.cssContentSize.height);
                    if (fullHeight>16000) throw new Error('TFI_UX10_CAPTURE_LIMIT');
                    const full=await call('Page.captureScreenshot',{format:'png',captureBeyondViewport:true,clip:{x:0,y:0,width,height:fullHeight,scale:1}});
                    fs.writeFileSync(path.join(directory,name+'-completo.png'),Buffer.from(full.data,'base64'),{flag:'wx'});
                    files.push({...info,file:name+'-completo.png',kind,capture:'full',fullHeight});
                }
            }
        }
    }
    fs.writeFileSync(path.join(directory,'capturas.json'),JSON.stringify(files,null,2),{flag:'wx'});
    check(files.filter(x=>x.capture==='viewport').length===40,'40 capturas de viewport pareadas');
    await navigate(report);
    await click('#nav [data-page=exec]');
    await day('2026-12-04');
    check(await evaluate("byId('banner').textContent.includes('Sem dados sintéticos no período') && byId('banner').textContent.includes('não significa zero mensagens')"),'aviso de período vazio');
    await choose('cat','ExclusiveGreeting');
    await click('[data-preset=available]');
    check(await evaluate("byId('start').value==='2026-12-02' && byId('end').value==='2026-12-02' && byId('cat').value==='ExclusiveGreeting'"),'preset não apaga dimensão');
    await click('#reset');
    const chartData=await evaluate("(()=>{const d=document.querySelector('.chart-data');d.open=true;return {rows:d.querySelectorAll('tbody tr').length,label:d.querySelector('[role=region]').getAttribute('aria-label'),text:d.textContent}})()");
    check(chartData.rows===1 && chartData.label==='Dados da evolução diária' && chartData.text.includes('35'),'alternativa tabular da série');
    await click('#nav [data-page=history]');
    await click('[data-basis=stock]');
    check(await evaluate("document.activeElement.dataset.basis==='stock' && document.activeElement.getAttribute('aria-pressed')==='true'"),'foco após alternância de base');
    await click('#nav [data-page=accept]');
    await click('#check-0');
    await click('#view button');
    check(await evaluate("document.activeElement.id==='check-0' && !byId('check-0').checked"),'foco após limpar marcações');
    await click('#nav [data-page=exec]');
    await evaluate("byId('collapse').focus();true");
    await call('Input.dispatchKeyEvent',{type:'keyDown',key:' ',text:' ',code:'Space',windowsVirtualKeyCode:32});
    await call('Input.dispatchKeyEvent',{type:'keyUp',key:' ',code:'Space',windowsVirtualKeyCode:32});
    check(await evaluate("byId('shell').classList.contains('collapsed') && byId('collapse').getAttribute('aria-expanded')==='false'"),'sidebar desktop por teclado');
    await click('#collapse');
    for (const width of [390,320]) {
        await call('Emulation.setDeviceMetricsOverride',{width,height:844,deviceScaleFactor:1,mobile:false});
        for (const page of pages) {
            await click('#nav [data-page='+page+']');
            check(await evaluate("document.documentElement.scrollWidth<=innerWidth && byId('collapse').hidden && Array.from(byId('nav').querySelectorAll('.navtext')).every(e=>getComputedStyle(e).display!=='none')"),'reflow '+width+' '+page);
        }
    }
    await call('Emulation.setDeviceMetricsOverride',{width:1366,height:768,deviceScaleFactor:1,mobile:false});
    await navigate(gapFile);
    await click('#nav [data-page=exec]');
    await click('[data-preset=available]');
    const gap=await evaluate("({points:Array.from(document.querySelectorAll('.chart circle')).filter(p=>p.getAttribute('aria-label').includes('Classificações')).map(p=>Number(p.getAttribute('cx'))),segments:document.querySelectorAll('.chart line[stroke-width]').length})");
    check(gap.points.length===4 && gap.segments===2 && Math.abs((gap.points[2]-gap.points[1])-3*(gap.points[1]-gap.points[0]))<0.001,'hiato civil proporcional sem interpolação');
    await navigate(refreshFile);
    await click('#tfi-refresh-pause');
    await click('#nav [data-page=history]');
    await click('[data-basis=stock]');
    await click('[data-preset=available]');
    await choose('cat','ExclusiveGreeting');
    const origin=await evaluate('performance.timeOrigin');
    await click('#tfi-refresh-now');
    await waitFor(async()=>{try{return await evaluate("performance.timeOrigin>"+origin+" && byId('tfi-refresh-pause')?.getAttribute('aria-pressed')==='true'");}catch{return false;}});
    check(await evaluate("state.page==='history' && state.basis==='stock' && state.preset==='available' && byId('cat').value==='ExclusiveGreeting' && byId('start').value===days[0] && byId('end').value===days[days.length-1]"),'reload conserva preset, dimensão, página e base');
    await click('#nav [data-page=ops]');
    check(await evaluate("model.MonitorTelemetry?.Poll===2 && typeof model.MonitorTelemetry.CpuPercent==='number' && byId('view').textContent.includes('CPU normalizada') && byId('view').textContent.includes('Memória residente') && byId('view').textContent.includes('Janela de CPU')"),'medição nativa exibida em Operação');
    const actual=await call('Page.captureScreenshot',{format:'png'});
    fs.writeFileSync(path.join(directory,'operacional-ops-amostra-nativa-1366x768.png'),Buffer.from(actual.data,'base64'),{flag:'wx'});
}
