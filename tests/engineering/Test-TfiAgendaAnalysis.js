'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {performance}=require('node:perf_hooks');
const agenda=require('../../src/modules/TFI.Reporting/assets/agenda-analysis.js');
const fixture=require('../../synthetic-data/calendar/contrasts.6b.json');

function seed(count=0,days=2) {
    const start=Date.parse(fixture.CivilDay+'T03:00:00Z')/1000;
    const events=[];
    const rows=Array.from({length:days},(_,index)=>{
        const utc=start+index*86400;
        const calendar=new Date(utc*1000);
        const weekday=calendar.getUTCDay();
        const monday=new Date((utc-((weekday+6)%7)*86400)*1000).toISOString().slice(0,10);
        const Day=calendar.toISOString().slice(0,10);
        return {Day,Week:monday,Month:Day.slice(0,7),Hours:Array.from({length:25},(_,i)=>utc+i*3600),Weekday:weekday,
            Work:weekday===0||weekday===6?[]:[[utc+9*3600,utc+12*3600],[utc+13*3600,utc+18*3600]],Holiday:false,
            SourceComplete:true,RepresentationConflict:false};
    });
    for(let i=0;i<count;i++){
        const day=Math.floor(i/Math.ceil(count/days)),hour=9*3600+(i*413)%28800;
        const left=start+day*86400+hour;
        events.push(event(left,left+900+(i*113)%4600,{Category:i%3===0?'Project':i%3===1?'Focus':'Routine'}));
    }
    return {Schema:'TFI.Calendar.Analysis/1.0',Zone:'America/Sao_Paulo',Days:rows,Events:events,Projection:[],
        ProjectionUnresolved:0,ProjectionState:'Available',IncludeTentative:false,Workdays:[1,2,3,4,5],WorkIntervals:[{Start:'09:00',End:'12:00'},{Start:'13:00',End:'18:00'}]};
}

function event(start,end,fields={}) {
    return {Start:start,End:end,Category:'Project',Response:'Accepted',Organizer:'Internal',Source:'Shared',Eligibility:'Eligible',
        Modality:'Online',Role:'Required',ParticipantScope:'Mixed',Status:'Created',Availability:'Busy',Recurring:false,
        Exception:false,AllDay:false,Active:true,Tentative:false,RepresentationConflict:false,TeamsSeen:true,OutlookSeen:true,Series:null,...fields};
}

function extract(file) {
    const html=fs.readFileSync(file,'utf8');
    const match=html.match(/<script type="application\/json" id="agenda-projection">([^<]*)<\/script>/);
    if(!match)throw Error('Projeção ausente no HTML normal');
    const data=agenda.publish(JSON.parse(match[1]));
    for(const row of data.Events) {
        for(const key of ['Occurrence','Calendar','PurposeText','Fingerprint','Participants','Id','Delivery'])assert(!Object.hasOwn(row,key));
    }
    return data;
}

function run(file,knownFile,fallbackFile) {
    let checks=0;
    function equal(actual,expected,label){assert.deepEqual(actual,expected,label);checks++;}
    function rejects(action,label){assert.throws(action,RangeError,label);checks++;}
    const start=seed().Days[0].Hours[0];
    for(const entry of fixture.Cases){
        const rows=entry.Spans.map(([a,b])=>event(start+a,start+b));
        const result=agenda.sweep(rows,start,start+(entry.Name==='corte no segundo'?92:86400));
        equal([result.gross,result.unique,result.conflict,result.overload,result.peak],entry.Expected,entry.Name);
    }
    const raw=seed(),h=3600;
    raw.Events.push(event(start+9*h,start+10*h),
        event(start+9.5*h,start+10.5*h,{Category:'Focus',Source:'Independent',OutlookSeen:false,Modality:'Individual'}),
        event(start+13*h,start+14*h,{Tentative:true,Eligibility:'TentativeExcluded',Availability:'Tentative'}),
        event(start+23.5*h,start+24.5*h,{Role:'Organizer',Recurring:true,Series:1,Exception:true}),
        event(start,start+24*h,{AllDay:true,Availability:'Free',Eligibility:'Excluded'}),
        event(start+15*h,start+16*h,{Status:'Cancelled',Active:false,Eligibility:'Excluded'}),
        event(start+16*h,start+17*h,{Status:'Deleted',Active:false,Eligibility:'Excluded'}));
    const normal=agenda.publish(raw);
    const end=start+86400;
    const all=agenda.analyse(normal,start,end);
    equal([all.total.gross,all.total.unique,all.total.conflict,all.inside,all.outside,all.work],
        [9000,7200,1800,5400,1800,28800],'união, jornada e recorte meia-noite');
    equal([all.availability.free,all.availability.blocks,all.availability.largest,all.availability.long,all.availability.buckets],
        [23400,2,18000,2,[0,0,0,2]],'livre global não atravessa pausa');
    equal(agenda.analyse(normal,start,end,{bucketLimits:[60,90,120],longThreshold:240}).availability.buckets,
        [0,0,1,1],'faixas personalizadas dos blocos livres');
    rejects(()=>agenda.analyse(normal,start,end,{bucketLimits:[30,15,60]}),'faixas fora de ordem');
    const filters={Category:'Focus',Surface:'Teams',Source:'Independent',ParticipantScope:'Mixed'};
    const focus=agenda.analyse(normal,start,end,{filters});
    equal([focus.observed.length,focus.total.unique,focus.inside,focus.percent,focus.globalPercent,focus.availability.free],
        [1,3600,3600,0.125,0.1875,23400],'filtro não libera compromissos de fora');
    equal(agenda.analyse(normal,start,end,{filters:{...filters,Surface:'Outlook'}}).observed.length,0,'canal observado explícito');
    equal(agenda.analyse(normal,start,end,{filters:{Source:'Shared'}}).observed.length,4,'calendário compartilhado uma vez por ocorrência');
    equal(agenda.analyse(normal,start,end,{includeTentative:true}).total.unique,10800,'provisório apenas opt-in');
    equal(all.entries.filter(row=>!row.Active).length,2,'cancelado e excluído ficam no histórico');
    const sliced=agenda.analyse(normal,end-120,end+120,{filters:{Recurrence:'Exception'}});
    equal([sliced.observed.length,sliced.mean,sliced.median,sliced.total.unique,sliced.rec.unique,sliced.series,sliced.exceptions],
        [1,240,240,240,240,1,1],'exceção cruza meia-noite como uma ocorrência');
    const partial=structuredClone(normal);
    partial.Events.push(event(start+16*h,start+17*h,{Eligibility:'Unknown',Availability:'Unknown'}));
    const partialResult=agenda.analyse(agenda.publish(partial),start,end,{filters});
    equal([partialResult.known,partialResult.percent,partialResult.availability.free,partialResult.total.unique],
        [false,null,null,3600],'desconhecido não desaparece por filtro');
    const conflict=structuredClone(normal);
    conflict.Days[0].RepresentationConflict=true;
    equal(agenda.analyse(agenda.publish(conflict),start,end,{filters}).availability.free,null,'divergência de representação suspende disponibilidade');
    const cut=structuredClone(normal);
    cut.Days[0].SourceComplete=false;
    equal(agenda.analyse(agenda.publish(cut),start,end).globalPercent,null,'corte de fonte suspende denominador');
    const holiday=agenda.analyse(normal,start,end,{policy:{weekdays:[1],holidays:[fixture.CivilDay],intervals:[[540,720]]}});
    equal([holiday.work,holiday.inside,holiday.outside,holiday.percent],[0,0,7200,null],'feriado e jornada zero');
    rejects(()=>agenda.atLocal({...normal.Days[0],Hours:[start,start+1800]},123),'offset intradiário não uniforme');
    rejects(()=>agenda.analyse(normal,start,end,{policy:{weekdays:[1],holidays:[],intervals:[[540,720],[690,800]]}}),'jornada sobreposta');
    rejects(()=>agenda.analyse(normal,start,end,{filters:{Subject:'ignorado'}}),'campo fora da projeção');
    rejects(()=>agenda.publish({...seed(),Events:seed(401,31).Events}),'teto de publicação');
    rejects(()=>agenda.publish({...seed(),Days:[...seed(0,31).Days,seed().Days[0]]}),'teto de dias');
    if(file){
        const data=extract(file);
        const observed=agenda.analyse(data,data.Days[0].Hours[0],data.Days.at(-1).Hours[24]);
        equal([observed.total.gross,observed.total.unique,observed.total.conflict,observed.inside,observed.outside,observed.work,
            observed.percent,observed.availability.free,observed.observed.length],[50400,48600,1800,23400,25200,144000,null,null,15],
            'janela histórica canônica');
        const day=data.Days[0];
        const first=agenda.analyse(data,day.Hours[0],day.Hours[24]);
        equal([first.total.gross,first.total.unique,first.total.conflict,sumMeters(first.daily[0].meters)],
            [7200,5400,1800,5400],'dia e mapa horários conservam a união');
        equal(data.Projection.length,8,'projeções em contagem separada');
    }
    if(knownFile){
        const data=extract(knownFile),{Hours:h}=data.Days[0];
        const result=agenda.analyse(data,h[0],h[24]);
        equal([result.known,result.percent,result.total.unique,result.availability.free],
            [true,0.125,3600,25200],'recorte canônico de cobertura completa');
    }
    if(file&&fallbackFile)compareCanonical(file,fallbackFile,equal);
    console.log('TFI_6B_ENGINE_OK checks='+checks);
}
function compareCanonical(file,fallbackFile,equal=assert.deepEqual){
    const data=extract(file),legacy=fs.readFileSync(fallbackFile,'utf8');
    const heat=legacy.match(/<tbody id="cal-heat">([\s\S]*?)<\/tbody>/)[1];
    const expected=new Map([...legacy.matchAll(/<tr (data-day="[^"]+" data-gross="[^"]+"[^>]+)>/g)].map(([,row])=>{
        const fields=Object.fromEntries([...row.matchAll(/data-([\w-]+)="([^"]*)"/g)].map(([,key,value])=>[key,value]));
        return [fields.day,fields];
    }));
    equal(expected.size,data.Days.length,'dias canônicos e dias da projeção');
    for(const day of data.Days){
        const fallback=expected.get(day.Day);
        const expectedFields=['gross','occupied','conflict','work','within','outside','meeting-gross','meeting-occupied','meeting-conflict','focus','recurring'];
        const m=agenda.analyse(data,day.Hours[0],day.Hours[24]);
        equal([m.total.gross,m.total.unique,m.total.conflict,m.work,m.inside,m.outside,m.meeting.gross,m.meeting.unique,m.meeting.conflict,m.focus.unique,m.rec.unique],
            expectedFields.map(key=>Math.round(Number(fallback[key])*60)),'agregados diários equivalentes em '+day.Day);
        const legacyRow=[...heat.matchAll(/<tr data-day="([^"]+)"[^>]*>(.*?)<\/tr>/g)].find(row=>row[1]===day.Day)[2];
        const hours=[...legacyRow.matchAll(/<td [^>]+>([\d.]+)<\/td>/g)].map(([,minutes])=>Number(minutes));
        equal(m.daily[0].meters.map(value=>Math.round(value/60*100)/100),hours,'24 faixas de hora equivalentes em '+day.Day);
    }
}

function sumMeters(values){return values.reduce((a,b)=>a+b,0);}

function benchmark() {
    for(const count of [34,120,400]){
        const data=agenda.publish(seed(count,31)),left=data.Days[0].Hours[0],right=data.Days.at(-1).Hours[24];
        const samples=[];
        const run=i=>agenda.analyse(data,left,right,{filters:i%2?{Category:'Project'}:{},dimension:i%3?'Category':'Role'});
        for(let i=0;i<12;i++)run(i);
        const t0=process.cpuUsage(),memory=process.memoryUsage();
        for(let i=0;i<60;i++){
            const start=performance.now();
            run(i);
            samples.push(performance.now()-start);
        }
        samples.sort((a,b)=>a-b);
        console.log('TFI_6B_BENCH_ENGINE '+JSON.stringify({days:31,count,measured:60,warmup:12,p50Ms:samples[29],p95Ms:samples[56],
            cpuMicros:process.cpuUsage(t0),heapUsedBeforeBytes:memory.heapUsed,heapUsedAfterBytes:process.memoryUsage().heapUsed}));
    }
}

if(require.main===module){
    const args=process.argv.slice(2);
    run(...args.filter(value=>value!=='--bench'));
    if(args.includes('--bench'))benchmark();
}
module.exports={seed,compareCanonical};
