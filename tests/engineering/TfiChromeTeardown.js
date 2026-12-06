'use strict';

const fs=require('node:fs');
const path=require('node:path');
const {setTimeout:delay}=require('node:timers/promises');

function trackChrome(child) {
    let stopped=false,launchError,resolveExit;
    const exit=new Promise(resolve=>{resolveExit=resolve;});
    function ended() { stopped=true;resolveExit(); }
    child.once('exit',ended);
    child.on('error',error=>{
        if(!child.pid){launchError=error;ended();}
    });
    return {
        get stopped(){return stopped;},
        get launchError(){return launchError;},
        async wait(ms){
            let timer;
            try {
                return await Promise.race([exit.then(()=>true),new Promise(resolve=>{timer=setTimeout(resolve,ms,false);})]);
            } finally { clearTimeout(timer); }
        },
        terminate(){if(!stopped&&child.pid)child.kill();}
    };
}

function ownedProfile(temp,profile) {
    function identify(){
        const actual=fs.realpathSync(profile);
        if(actual!==profile||path.dirname(actual)!==temp||!path.basename(actual).startsWith('tfi-agenda-')){
            throw Error('Perfil temporário fora da raiz autorizada');
        }
        const info=fs.lstatSync(actual);
        if(!info.isDirectory()||info.isSymbolicLink())throw Error('Perfil temporário inválido');
        return info;
    }
    const original=identify();
    return async ()=>{
        let current;
        try{current=identify();}catch(error){if(error.code==='ENOENT')return;throw error;}
        if(current.dev!==original.dev||current.ino!==original.ino)throw Error('Identidade do perfil temporário alterada');
        await fs.promises.rm(profile,{recursive:true,force:true,maxRetries:0});
    };
}

async function finishChrome(process,requestClose,remove,wait=delay) {
    if(!process.stopped&&requestClose){
        // Browser.close pode derrubar a conexão antes da resposta. O evento exit confirma o encerramento.
        try{await requestClose();}catch{}
        await process.wait(10000);
    }
    if(!process.stopped){
        process.terminate();
        if(!await process.wait(15000))throw Error('Processo Chrome do teste não encerrou no prazo');
    }
    for(let attempt=0;attempt<15;attempt++){
        try{await remove();return;}
        catch(error){
            if(attempt===14||!['EBUSY','EPERM','ENOTEMPTY'].includes(error.code))throw error;
            await wait(250);
        }
    }
}

async function withTeardown(verify,teardown,report) {
    let result,failed=false,original;
    try{result=await verify();}catch(error){failed=true;original=error;report('TFI_6B_BROWSER_FAIL',error);}
    try{await teardown();}catch(error){
        report('TFI_6B_TEARDOWN_FAIL',error);
        if(!failed)throw error;
    }
    if(failed)throw original;
    return result;
}

module.exports={trackChrome,ownedProfile,finishChrome,withTeardown};
