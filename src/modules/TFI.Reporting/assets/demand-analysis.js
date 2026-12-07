/* TFI.Demand.Projection/1.0. Presentation only, no access to sources. */
const TfiDemandAnalysis=(()=>{
    'use strict';
    const boundedDay=s=>typeof s==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(s)&&Number(s.slice(0,4))>=1900&&Number.isFinite(Date.parse(s))&&new Date(s).toISOString().slice(0,10)===s;
    const inRange=(day,f)=>(!f.from||day>=f.from)&&(!f.until||day<=f.until);
    const month=day=>day.slice(0,7)+'-01';
    function week(day){
        const utc=new Date(day+'T00:00:00Z');
        utc.setUTCDate(utc.getUTCDate()-(utc.getUTCDay()+6)%7);
        return utc.toISOString().slice(0,10);
    }
    function summarize(p,f){
        if(p?.Schema!=='TFI.Demand.Projection/1.0'||p.Zone!=='America/Sao_Paulo'||!Array.isArray(p.Entities)||p.Entities.length>6000||
            !['Day','Week','Month'].includes(f.period)||(f.from&&!boundedDay(f.from))||(f.until&&!boundedDay(f.until))||
            (f.from&&f.until&&f.from>f.until))throw Error('TFI_DEMAND_FILTER');
        const entities=p.Entities.filter(r=>(inRange(r.Day,f)||inRange(r.LastDay,f))&&(!f.channel||r.Channels.includes(f.channel))&&
            (!f.priority||(r.Priority||'Unknown')===f.priority)&&(!f.phase||(f.phase==='Inconclusive'?r.Phase==='Inconclusive':r[f.phase]===true)));
        const periods=new Map(),daily=new Map();
        const add=(map,key,value)=>map.set(key,(map.get(key)||0)+value);
        const key=f.period==='Week'?week:f.period==='Month'?month:day=>day;
        const indicators={Identified:0,Potential:0,FollowUp:0,Response:0,Changed:0,Deadline:0,DeadlineElapsed:0,Completion:0,Recurring:0,Inconclusive:0};
        const priorities=new Map();
        let responseSum=0,responseCount=0;
        for(const r of entities){
            if(inRange(r.Day,f))add(periods,key(r.Day),1);
            if(inRange(r.LastDay,f))add(daily,r.LastDay,1);
            if(Object.hasOwn(indicators,r.Phase)&&['Identified','Potential','Inconclusive'].includes(r.Phase))indicators[r.Phase]++;
            for(const field of ['FollowUp','Response','Changed','Deadline','DeadlineElapsed','Completion','Recurring'])if(r[field])indicators[field]++;
            add(priorities,r.Priority||'Unknown',1);
            for(const elapsed of r.ResponseSeconds){responseSum+=elapsed;responseCount++;}
        }
        const agenda=new Map(p.CalendarDays.filter(row=>inRange(row.Day,f)).map(row=>[row.Day,row]));
        const coexisting=[...new Set([...daily.keys(),...agenda.keys()])].sort().map(day=>{
            const a=agenda.get(day);
            return {Day:day,Evidence:daily.get(day)??null,Occupied:a?.Occupied??null,Percent:a?.Percent??null,Coverage:a?.Coverage??'Unknown'};
        });
        const topics=p.Topics.filter(r=>inRange(r.Day,f)&&(!f.channel||r.Channel===f.channel));
        return {entities,indicators,priorities:[...priorities].sort(),periods:[...periods].sort(),coexisting,topics,responseCount,
            responseAverage:responseCount?responseSum/responseCount:null};
    }
    return {summarize};
})();
if(typeof module!=='undefined')module.exports=TfiDemandAnalysis;
