'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {EventEmitter}=require('node:events');
const {finishChrome,ownedProfile,trackChrome,withTeardown}=require('./TfiChromeTeardown');

async function verify(){
    const child=new EventEmitter();
    child.pid=101;
    child.kill=()=>assert.fail('encerramento cooperativo não deve sinalizar');
    const chrome=trackChrome(child);
    const order=[];
    await finishChrome(chrome,async ()=>{
        order.push('close');
        setTimeout(()=>{order.push('exit');child.emit('exit',0);},40);
        throw Error('conexão fechada pelo navegador');
    },async ()=>{assert(chrome.stopped);order.push('remoção');});
    assert.deepEqual(order,['close','exit','remoção']);

    let attempts=0;
    const waits=[];
    await finishChrome(chrome,null,async ()=>{
        const code=['EBUSY','EPERM','ENOTEMPTY'][attempts++];
        if(code)throw Object.assign(Error('bloqueado'),{code});
    },async ms=>waits.push(ms));
    assert.equal(attempts,4);
    assert.deepEqual(waits,[250,250,250]);

    let removals=0, signals=0;
    const stuck={stopped:false,terminate(){signals++;},wait:async ms=>{assert.equal(ms,15000);return false;}};
    await assert.rejects(finishChrome(stuck,null,async ()=>{removals++;}),/não encerrou/);
    assert.deepEqual([signals,removals],[1,0]);

    const denied=Object.assign(Error('permissão'),{code:'EACCES'});
    await assert.rejects(finishChrome(chrome,null,async ()=>{throw denied;},()=>assert.fail('erro permanente')),e=>e===denied);
    attempts=0;
    const busy=Object.assign(Error('bloqueio persistente'),{code:'EBUSY'});
    await assert.rejects(finishChrome(chrome,null,async ()=>{attempts++;throw busy;},async ()=>{}),e=>e===busy);
    assert.equal(attempts,15);

    const original=new Error('falha funcional');
    const markers=[];
    const report=(marker,error)=>markers.push([marker,error]);
    await assert.rejects(withTeardown(async ()=>{throw original;},async ()=>{throw busy;},report),e=>e===original);
    await assert.rejects(withTeardown(async ()=>42,async ()=>{throw busy;},report),e=>e===busy);
    assert.deepEqual(markers,[['TFI_6B_BROWSER_FAIL',original],['TFI_6B_TEARDOWN_FAIL',busy],['TFI_6B_TEARDOWN_FAIL',busy]]);
    assert.equal(await withTeardown(async ()=>42,async ()=>{},()=>assert.fail('marcador de falha')),42);
    const temp=fs.realpathSync(os.tmpdir());
    assert.throws(()=>ownedProfile(path.join(temp,'outra-raiz'),temp),/fora da raiz/);
    const profile=fs.mkdtempSync(path.join(temp,'tfi-agenda-'));
    const remove=ownedProfile(temp,profile);
    await remove();
    assert(!fs.existsSync(profile));
    await remove();

    console.log('TFI_6B_TEARDOWN_TEST_OK cases=8');
}
verify().catch(error=>{console.error(error);process.exitCode=1;});
