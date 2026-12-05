'use strict';

// Contraste do delta visual. Usa o HTML publicado a partir do corpus aprovado, sem nova aquisição.
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { setTimeout: delay } = require('node:timers/promises');

function verifyDocument(report) {
    const html = fs.readFileSync(report, 'utf8');
    const [, policy] = html.match(/http-equiv="Content-Security-Policy" content="([^"]+)"/);
    for (const tag of ['script', 'style']) {
        const [, content] = html.match(new RegExp('<' + tag + '>([\\s\\S]*?)</' + tag + '>'));
        assert(policy.includes('sha256-' + createHash('sha256').update(content).digest('base64')), 'hash de ' + tag);
    }
    assert(policy.includes("connect-src 'none'"));
    assert(!/<iframe\b/i.test(html), 'as visões precisam compartilhar o documento');
    assert(!/<(?:script[^>]+src|link[^>]+href)\s*=/i.test(html), 'assets são locais e incorporados');
}

async function run(report, browser, screenshot, unavailable, standalone) {
    verifyDocument(report);
    const temp = fs.realpathSync(os.tmpdir());
    const profile = fs.mkdtempSync(path.join(temp, 'tfi-report-test-'));
    const process = spawn(browser, [
        '--headless', '--no-first-run', '--disable-sync', '--disable-background-networking',
        '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost', '--remote-debugging-port=0',
        '--user-data-dir=' + profile, 'about:blank'
    ], { windowsHide: true, stdio: ['ignore', 'ignore', 'pipe'] });
    let socket;
    try {
        let port;
        let launchError;
        process.on('error', error => { launchError = error; });
        process.stderr.on('data', data => {
            port ??= String(data).match(/127\.0\.0\.1:(\d+)\/devtools\/browser/)?.[1];
        });
        for (let i = 0; !port && !launchError && i < 100; i++) await delay(50);
        if (launchError) throw launchError;
        assert(port, 'Chrome não disponibilizou a porta de testes');
        const targets = await (await fetch('http://127.0.0.1:' + port + '/json/list')).json();
        socket = new WebSocket(targets.find(target => target.type === 'page').webSocketDebuggerUrl);
        await new Promise((resolve, reject) => {
            socket.onopen = resolve;
            socket.onerror = reject;
        });

        let seq = 0;
        const pending = new Map();
        const errors = [];
        const requests = [];
        socket.onmessage = event => {
            const message = JSON.parse(event.data);
            if (message.id) {
                pending.get(message.id)?.(message);
                pending.delete(message.id);
            } else if (message.method === 'Runtime.exceptionThrown') {
                errors.push(message.params.exceptionDetails.exception?.description ?? message.params.exceptionDetails.text);
            } else if (message.method === 'Log.entryAdded' && message.params.entry.level === 'error') {
                errors.push(message.params.entry.text);
            } else if (message.method === 'Network.requestWillBeSent' && /^https?:/.test(message.params.request.url)) {
                requests.push(message.params.request.url);
            }
        };
        function send(method, params = {}) {
            return new Promise((resolve, reject) => {
                const id = ++seq;
                const timeout = setTimeout(() => {
                    pending.delete(id);
                    reject(new Error('Tempo excedido: ' + method));
                }, 10000);
                pending.set(id, reply => {
                    clearTimeout(timeout);
                    if (reply.error) reject(new Error(reply.error.message));
                    else resolve(reply.result);
                });
                socket.send(JSON.stringify({ id, method, params }));
            });
        }
        async function value(expression) {
            const result = await send('Runtime.evaluate', { expression, returnByValue: true });
            if (result.exceptionDetails) throw new Error(result.exceptionDetails.exception?.description ?? result.exceptionDetails.text);
            return result.result.value;
        }
        async function waitFor(expression) {
            for (let i = 0; i < 80; i++) {
                if (await value(expression)) return;
                await delay(75);
            }
            assert.fail(expression + '\n' + errors.join('\n'));
        }
        async function click(page) {
            await value('document.querySelector("[data-page=' + page + ']").click()');
            assert.equal(await value('document.querySelector("[aria-current=page]").dataset.page'), page);
        }
        async function change(id, input) {
            await value('(()=>{const el=document.getElementById(' + JSON.stringify(id) +
                ');el.value=' + JSON.stringify(input) + ';el.dispatchEvent(new Event("change"));})()');
        }
        for (const domain of ['Runtime', 'Log', 'Network', 'Page']) await send(domain + '.enable');
        await send('Emulation.setDeviceMetricsOverride', { width: 1440, height: 980, deviceScaleFactor: 1, mobile: false });
        await send('Page.navigate', { url: pathToFileURL(report).href });
        await waitFor('!!document.querySelector("[data-page=outlook]")');

        assert.deepEqual(errors, []);
        assert.equal(await value('document.title'), 'Teams Focus Intelligence — TFI');
        assert.equal(await value('document.querySelectorAll("nav").length'), 1);
        const groups = await value('[...document.querySelectorAll("#nav > .navlabel")].map(el=>el.textContent)');
        assert.deepEqual(groups, ['Visão executiva', 'Comunicação', 'Agenda', 'Confiabilidade', 'Configurações', 'Evolução e aceite']);
        const pages = await value('[...document.querySelectorAll("#nav button")].map(el=>el.dataset.page)');
        assert.deepEqual(pages, ['exec', 'analysis', 'outlook', 'groups', 'attention', 'history', 'calendar',
            'quality', 'complementary-ai', 'ai', 'ops', 'future', 'accept']);
        assert.equal(await value('document.querySelectorAll("[id]").length===new Set([...document.querySelectorAll("[id]")].map(el=>el.id)).size'), true);
        assert.deepEqual(await value('[...document.querySelectorAll("#workspace-overview .value")].map(el=>el.textContent)'),
            ['8', '43', '810 min', '38']);

        for (const page of pages) {
            await click(page);
            assert.equal(await value('document.activeElement.id'), 'title');
            const visible = await value('[...document.querySelectorAll("#multichannel-views > section")].filter(el=>!el.hidden).length');
            assert.equal(visible, ['outlook', 'calendar', 'complementary-ai'].includes(page) ? 1 : 0);
            assert.equal(await value('document.getElementById("report-settings").hidden'), page !== 'ops');
        }

        await value('document.querySelector("[data-page=analysis]").focus()');
        assert.equal(await value('document.activeElement.dataset.page'), 'analysis');
        const enter = { key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13, nativeVirtualKeyCode: 13 };
        await send('Input.dispatchKeyEvent', { type: 'keyDown', text: '\r', unmodifiedText: '\r', ...enter });
        await send('Input.dispatchKeyEvent', { type: 'keyUp', ...enter });
        await waitFor('document.querySelector("[aria-current=page]")?.dataset.page==="analysis"');
        assert.equal(await value('document.querySelector("[aria-current=page]").dataset.page'), 'analysis');
        await value('document.getElementById("collapse").click()');
        const teamsDay = await value('document.getElementById("end").value');
        await change('start', teamsDay);
        await change('direction', 'SENT_COUNT');
        await click('history');
        await value('(document.querySelector("[data-basis=stock]") ?? document.querySelector("[data-partition-basis=stock]"))?.click()');
        await click('outlook');
        await change('mail-basis', 'History');
        assert.match(await value('document.getElementById("mail-chart-basis").textContent'), /revisão|revisões/);
        assert.deepEqual(await value('[...document.querySelectorAll("#outlook .cards strong")].map(el=>el.textContent)'),
            ['58', '55', '45', '52', '43']);

        await click('calendar');
        const minutes = await value('["gross","occupied","conflict"].map(key=>[...document.querySelectorAll("#cal-days tr")].reduce((sum,row)=>sum+Number(row.dataset[key]),0))');
        assert.deepEqual(minutes, [840, 810, 30]);
        assert.match(await value('document.getElementById("cal-cards").textContent'), /Não aferido/);
        assert.equal(await value('document.querySelector(".cal-heat").closest(".table").tabIndex'), 0);
        await change('cal-period', '2026-12-07');
        await value('document.querySelector("#cal-duration-details summary").click()');
        assert.match(await value('document.getElementById("cal-current-period").textContent'), /07\/12\/2026/);
        assert.match(await value('document.getElementById("cal-cards").textContent'), /90/);
        await value('window.tfiBeforeReload=true');
        await send('Page.reload');
        await waitFor('!window.tfiBeforeReload&&document.querySelector("[aria-current=page]")?.dataset.page==="calendar"');
        assert.equal(await value('document.getElementById("cal-period").value'), '2026-12-07');
        assert.equal(await value('document.getElementById("cal-duration-details").open'), true);
        assert.equal(await value('document.getElementById("mail-basis").value'), 'History');
        assert.equal(await value('document.getElementById("start").value'), teamsDay);
        assert.equal(await value('document.getElementById("direction").value'), 'SENT_COUNT');
        assert.equal(await value('document.getElementById("shell").classList.contains("collapsed")'), true);
        await click('history');
        assert.equal(await value('state.basis'), 'stock');
        await click('complementary-ai');
        assert.deepEqual(await value('[...document.querySelector("#complementary-ai .cards").querySelectorAll("strong")].map(el=>el.textContent)'),
            ['38', '16', '22']);
        const byChannel = await value(
            '[...document.querySelectorAll("#complementary-ai details > h4")]' +
            '.filter(title=>title.nextElementSibling?.classList.contains("charts")).map(title=>{' +
            'const rows=title.nextElementSibling.nextElementSibling.querySelectorAll("tbody tr");' +
            'return [...rows].reduce((totals,row)=>{' +
            'totals[0]+=Number(row.cells[2].textContent);' +
            'if(row.cells[0].textContent.startsWith("Evidência validada"))totals[1]+=Number(row.cells[1].textContent);' +
            'if(row.cells[0].textContent.startsWith("Abstenção"))totals[2]+=Number(row.cells[1].textContent);' +
            'return totals;},[0,0,0]);})');
        assert.deepEqual(byChannel, [[9,8,1],[25,7,18],[1,1,0],[3,0,3]]);

        await click('ops');
        const preferences = await value('[...document.querySelectorAll("#report-settings input,#report-settings button")].map(el=>el.id)');
        assert.deepEqual(preferences, ['auto-refresh', 'workspace-refresh-now']);
        await value('document.getElementById("auto-refresh").click();window.tfiBeforeReload=true;document.getElementById("workspace-refresh-now").click()');
        await waitFor('!window.tfiBeforeReload&&document.querySelector("[aria-current=page]")?.dataset.page==="ops"');
        assert.equal(await value('document.getElementById("auto-refresh").checked'), true);
        await value('document.getElementById("auto-refresh").click()');

        await click('future');
        assert.match(await value('document.getElementById("view").textContent'), /Operação realNão autorizada/);
        await click('calendar');
        await change('cal-period', '');
        await value('document.getElementById("cal-duration-details").open=false; if(document.getElementById("shell").classList.contains("collapsed")) document.getElementById("collapse").click()');
        if (screenshot) {
            await click('exec');
            await value('document.getElementById("reset").click()');
            const capture = await send('Page.captureScreenshot', { format: 'png' });
            fs.writeFileSync(screenshot, Buffer.from(capture.data, 'base64'));
        }
        await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 1, mobile: true });
        for (const page of ['exec', 'outlook', 'calendar', 'complementary-ai', 'ops']) {
            await click(page);
            const viewport = await value('({width:document.documentElement.clientWidth,scroll:document.documentElement.scrollWidth})');
            assert(viewport.scroll<=viewport.width, page + ' ultrapassa a largura disponível: ' +
                JSON.stringify(viewport) + JSON.stringify(await value(
                    '[...document.querySelectorAll("section,article,.filters,label,input,select,.main,.content,.table")].filter(el=>el.getBoundingClientRect().right>document.documentElement.clientWidth+1)' +
                    '.slice(0,12).map(el=>[el.id||el.className||el.tagName,Math.round(el.getBoundingClientRect().right)])')));
        }
        if (unavailable) {
            await send('Page.navigate', { url: pathToFileURL(path.resolve(unavailable)).href });
            await waitFor('document.querySelector("#workspace-overview .value")?.textContent==="Indisponível"');
            assert.equal(await value('document.querySelectorAll("#nav button").length'), 13);
            assert.deepEqual(await value('[...document.querySelectorAll("#workspace-overview .value")].map(el=>el.textContent)'),
                ['Indisponível', 'Indisponível', 'Indisponível', 'Não avaliado']);
            await click('calendar');
            assert.match(await value('document.getElementById("calendar").textContent'), /não foi disponibilizada/);
            await click('complementary-ai');
            assert.match(await value('document.getElementById("complementary-ai").textContent'), /Não há avaliação/);
            await click('accept');
            assert.equal(await value('!!document.getElementById("check-0")'), true);
        }
        if (standalone) {
            await send('Page.navigate', { url: pathToFileURL(path.resolve(standalone)).href });
            await waitFor('document.title==="TFI | Focus Intelligence"&&document.querySelectorAll("#nav button").length===10');
            assert.equal(await value('document.getElementById("multichannel-views")'), null);
            await click('history');
            assert.equal(await value('document.getElementById("filters").hidden'), false);
        }
        assert.deepEqual(errors, []);
        assert.deepEqual(requests, []);
        console.log('TFI_UI_OK 13 visões, seis áreas, indicadores reconciliados, teclado, F5, reflow a 390 px, CSP e zero requisições HTTP.');
        await send('Browser.close').catch(() => {});
    } finally {
        socket?.close();
        if (process.exitCode === null) process.kill();
        const absolute = fs.realpathSync(profile);
        if (path.dirname(absolute) === temp && path.basename(absolute).startsWith('tfi-report-test-')) {
            await fs.promises.rm(absolute, { recursive: true, force: true, maxRetries: 10, retryDelay: 150 });
        }
    }
}

const [report, browser, screenshot, unavailable, standalone] = process.argv.slice(2);
if (!report || !browser || typeof WebSocket === 'undefined') {
    throw new Error('Uso com Node.js 22+ e Chrome local: node Test-TfiMultichannelReporting.js relatório.html chrome.exe [captura.png] [sem-dados.html] [teams.html]');
}
run(path.resolve(report), path.resolve(browser), screenshot, unavailable, standalone).catch(error => {
    console.error(error);
    process.exitCode = 1;
});
