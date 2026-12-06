'use strict';

// Segundo UTC inteiro, intervalos [início,fim) e fronteiras simultâneas agrupadas.
const TfiAgenda = (() => {
    const limit = 400;
    const defaultBuckets = Object.freeze([15,30,60]);
    const overlaps = (a, b, left, right) => a < right && b > left;
    const clip = (a, b, left, right) => [Math.max(a, left), Math.min(b, right)];
    const sum = values => values.reduce((total, item) => total + item, 0);
    const dayPattern = /^\d{4}-\d{2}-\d{2}$/;
    const epoch = value => Number.isSafeInteger(value) && value >= 946684800 && value < 4165516800;
    const domains = Object.freeze({
        Category: ['Operational','Strategic','Project','Governance','Leadership','Customer','Training','Routine','Individual','Focus','Personal','Inconclusive'],
        Response: ['Accepted','Tentative','Declined','Pending','Unknown','NotApplicable'],
        Organizer: ['Internal','External','Unknown'],
        Source: ['Shared','Independent'],
        Eligibility: ['Eligible','Excluded','TentativeExcluded','Unknown'],
        Modality: ['Online','InPerson','Hybrid','Individual','Unknown'],
        Role: ['Organizer','Required','Optional','Unknown'],
        ParticipantScope: ['Internal','External','Mixed','Unknown'],
        Status: ['Created','Updated','Cancelled','Deleted'],
        Recurrence: ['Recurring','Single','Exception'],
        Surface: ['Teams','Outlook'],
        Availability: ['Busy','Tentative','Free','OutOfOffice','Unknown']
    });
    const boolKeys = ['Recurring','Exception','AllDay','Active','Tentative','RepresentationConflict','TeamsSeen','OutlookSeen'];
    const range = (start, end, min, max) => epoch(start) && epoch(end) && start < end && min <= start && end <= max;

    function publish(raw) {
        if (!raw || raw.Schema !== 'TFI.Calendar.Analysis/1.0' || raw.Zone !== 'America/Sao_Paulo' ||
            !Array.isArray(raw.Days) || raw.Days.length < 1 || raw.Days.length > 31 ||
            !Array.isArray(raw.Events) || raw.Events.length > limit || !Array.isArray(raw.Projection) ||
            raw.Projection.length > 512 || !Number.isSafeInteger(raw.ProjectionUnresolved) || raw.ProjectionUnresolved < 0 ||
            !['Available','Unavailable'].includes(raw.ProjectionState) || typeof raw.IncludeTentative !== 'boolean' ||
            !Array.isArray(raw.Workdays) || raw.Workdays.length>7 || new Set(raw.Workdays).size!==raw.Workdays.length ||
            raw.Workdays.some(d=>!Number.isInteger(d)||d<0||d>6) ||
            !Array.isArray(raw.WorkIntervals) || raw.WorkIntervals.length>4 ||
            raw.WorkIntervals.some((slot,i)=>!slot||!/^([01]\d|2[0-3]):[0-5]\d$/.test(slot.Start)||
                !/^([01]\d|2[0-3]):[0-5]\d$/.test(slot.End)||slot.Start>=slot.End||(i>0&&slot.Start<raw.WorkIntervals[i-1].End))) throw new RangeError('agenda-payload');
        let previous;
        for (const day of raw.Days) {
            if (!day || !dayPattern.test(day.Day) || !dayPattern.test(day.Week) || day.Month !== day.Day.slice(0,7) ||
                !Array.isArray(day.Hours) || day.Hours.length !== 25 || !day.Hours.every(epoch) ||
                day.Hours.some((value,i) => i > 0 && value <= day.Hours[i-1]) ||
                (previous && (previous.Hours[24] !== day.Hours[0] || previous.Day >= day.Day)) ||
                !Array.isArray(day.Work) || day.Work.length > 4 || !Number.isInteger(day.Weekday) ||
                day.Weekday < 0 || day.Weekday > 6 ||
                !['Holiday','SourceComplete','RepresentationConflict'].every(k=>typeof day[k]==='boolean') ||
                day.Work.some((item,i) => !Array.isArray(item) || item.length!==2 ||
                    !range(item[0],item[1],day.Hours[0],day.Hours[24]) || (i>0 && item[0]<day.Work[i-1][1]))) throw new RangeError('agenda-day');
            previous=day;
        }
        const left=raw.Days[0].Hours[0],right=raw.Days.at(-1).Hours[24];
        for (const event of raw.Events) {
            if (!event || !range(event.Start,event.End,946684800,4165516799) || !overlaps(event.Start,event.End,left,right) ||
                !boolKeys.every(k=>typeof event[k]==='boolean') ||
                (event.Recurring ? !Number.isInteger(event.Series)||event.Series<1||event.Series>limit : event.Series!==null) ||
                !Object.keys(domains).filter(k=>k!=='Recurrence'&&k!=='Surface').every(k=>domains[k].includes(event[k]))) throw new RangeError('agenda-event');
        }
        for (const event of raw.Projection) {
            if (!event || !range(event.Start,event.End,946684800,4165516799) || !overlaps(event.Start,event.End,left,right) ||
                !Number.isInteger(event.Series) || event.Series<1 || event.Series>16 || !Number.isInteger(event.Version) ||
                event.Version<1 || !['Routine','Project','Focus'].includes(event.Category) ||
                typeof event.Exception!=='boolean' || typeof event.AllDay!=='boolean') throw new RangeError('agenda-plan');
        }
        function freeze(value) {
            if (value && typeof value==='object' && !Object.isFrozen(value)) {
                Object.values(value).forEach(freeze);
                Object.freeze(value);
            }
            return value;
        }
        return freeze(raw);
    }

    function sweep(rows,left,right) {
        const points=new Map([[left,0],[right,0]]);
        let gross=0,unique=0,conflict=0,peak=0,active=0,previous=left;
        const multiples=[],spans=[];
        for (const row of rows) {
            const [a,b]=clip(row.Start,row.End,left,right);
            if (a>=b) continue;
            gross+=b-a;
            points.set(a,(points.get(a)||0)+1);
            points.set(b,(points.get(b)||0)-1);
        }
        for (const [at,delta] of [...points].sort((a,b)=>a[0]-b[0])) {
            if (at>previous && active>0) {
                const dt=at-previous;
                unique+=dt;
                if (active>=2) conflict+=dt;
                peak=Math.max(peak,active);
                multiples[active]=(multiples[active]||0)+dt;
                const last=spans.at(-1);
                if (last && last[2]===active && last[1]===previous) last[1]=at;
                else spans.push([previous,at,active]);
            }
            active+=delta;
            previous=at;
        }
        return {gross,unique,conflict,overload:gross-unique,peak,multiples,spans};
    }

    // Busca a primeira faixa com fim > limite. O sweep roda uma vez por conjunto, não por hora.
    function windowSpans(spans,left,right) {
        if(left>=right)return [];
        let lo=0,hi=spans.length;
        while (lo<hi) {
            const mid=(lo+hi)>>1;
            if (spans[mid][1]<=left) lo=mid+1; else hi=mid;
        }
        const result=[];
        for (let i=lo;i<spans.length&&spans[i][0]<right;i++) {
            const [a,b,n]=spans[i];
            result.push([...clip(a,b,left,right),n]);
        }
        return result;
    }

    function uniqueIn(spans,left,right) {
        return sum(windowSpans(spans,left,right).map(([a,b])=>b-a));
    }

    function workFor(day,policy) {
        if (!policy) return day.Work;
        if (!policy.weekdays.includes(day.Weekday) || policy.holidays.includes(day.Day)) return [];
        return policy.intervals.map(([from,to])=>[atLocal(day,from*60),atLocal(day,to*60)]);
    }
    function atLocal(day,second) {
        if (!Number.isInteger(second)||second<0||second>86400 ||
            day.Hours.some((time,i)=>i>0&&time-day.Hours[i-1]!==3600)) throw new RangeError('agenda-local-boundary');
        return day.Hours[0]+second;
    }
    function validatePolicy(policy,days) {
        if (!policy || !Array.isArray(policy.weekdays) || policy.weekdays.length>7 ||
            new Set(policy.weekdays).size!==policy.weekdays.length ||
            policy.weekdays.some(value=>!Number.isInteger(value)||value<0||value>6) ||
            !Array.isArray(policy.holidays) || policy.holidays.length>days.length ||
            new Set(policy.holidays).size!==policy.holidays.length ||
            policy.holidays.some(value=>!days.some(day=>day.Day===value)) ||
            !Array.isArray(policy.intervals) || policy.intervals.length>4 ||
            policy.intervals.some((slot,i)=>!Array.isArray(slot)||slot.length!==2||!slot.every(Number.isInteger)||
                slot[0]<0||slot[1]>1440||slot[0]>=slot[1]||(i>0&&slot[0]<policy.intervals[i-1][1]))) throw new RangeError('agenda-policy');
        for(const day of days) workFor(day,policy);
        return policy;
    }

    function field(event,key) {
        if (key==='Recurrence') return event.Exception?'Exception':event.Recurring?'Recurring':'Single';
        return event[key];
    }

    function match(event,filters) {
        return Object.entries(filters).every(([key,value])=>{
            if (!value) return true;
            if (key==='Surface') return value==='Teams'?event.TeamsSeen:event.OutlookSeen;
            if (key==='Recurrence'&&value==='Recurring') return event.Recurring;
            return field(event,key)===value;
        });
    }

    function availability(dayStats,known,longThreshold,bucketLimits) {
        if (!known) return {free:null,largest:null,blocks:null,long:null,buckets:null};
        const blocks=dayStats.flatMap(day=>day.blocks);
        const buckets=[0,0,0,0];
        for (const length of blocks) {
            const bucket=bucketLimits.findIndex(minutes=>length<minutes*60);
            buckets[bucket<0?bucketLimits.length:bucket]++;
        }
        return {free:sum(blocks),largest:Math.max(0,...blocks),blocks:blocks.length,long:blocks.filter(value=>value>=longThreshold*60).length,buckets};
    }

    function dayMetrics(day,work,selectedSpans,globalSpans,left,right,known) {
        const a=Math.max(left,day.Hours[0]),b=Math.min(right,day.Hours[24]);
        const blocks=[];
        let workSeconds=0,inside=0,globalInside=0;
        for (const [from,to] of work) {
            const [x,y]=clip(from,to,a,b);
            if (x>=y) continue;
            workSeconds+=y-x;
            inside+=uniqueIn(selectedSpans,x,y);
            const busy=windowSpans(globalSpans,x,y);
            let cursor=x;
            for (const [start,end] of busy) {
                if (start>cursor) blocks.push(start-cursor);
                cursor=end;
                globalInside+=end-start;
            }
            if (cursor<y) blocks.push(y-cursor);
        }
        const meters=day.Hours.slice(0,-1).map((from,i)=>{
            const [x,y]=clip(from,day.Hours[i+1],a,b);
            return x<y?uniqueIn(selectedSpans,x,y):null;
        });
        return {day:day.Day,work:workSeconds,inside,globalInside,blocks,meters,known,
            occupied:uniqueIn(selectedSpans,a,b),globalOccupied:uniqueIn(globalSpans,a,b)};
    }

    function analyse(data,left,right,options={}) {
        const first=data.Days[0].Hours[0],last=data.Days.at(-1).Hours[24];
        const {filters={},includeTentative=data.IncludeTentative,policy=null,longThreshold=60,bucketLimits=defaultBuckets,dimension='Category'}=options;
        if (!Array.isArray(bucketLimits)||bucketLimits.length!==3||
            bucketLimits.some((value,i)=>!Number.isInteger(value)||value<1||value>1440||(i>0&&value<=bucketLimits[i-1]))) throw new RangeError('agenda-buckets');
        if (!range(left,right,first,last) || !Number.isInteger(longThreshold) || longThreshold<1||longThreshold>1440 ||
            typeof includeTentative!=='boolean' || !Object.hasOwn(domains,dimension) || dimension==='Surface' ||
            Object.entries(filters).some(([key,value])=>!Object.hasOwn(domains,key)||(value&&!domains[key].includes(value)))) throw new RangeError('agenda-selection');
        if (policy) validatePolicy(policy,data.Days);
        const eligible=event=>event.Active && (event.Eligibility==='Eligible'||event.Eligibility==='TentativeExcluded') && (!event.Tentative||includeTentative);
        const status=event=>event.Active&&(event.Eligibility==='Eligible'||event.Eligibility==='TentativeExcluded')
            ?(eligible(event)?'Eligible':'TentativeExcluded'):event.Eligibility;
        const global=data.Events.filter(event=>eligible(event)&&overlaps(event.Start,event.End,left,right));
        const entries=data.Events.map((event,index)=>({...event,Index:index,Eligibility:status(event)}))
            .filter(event=>overlaps(event.Start,event.End,left,right)&&match(event,filters));
        const observed=entries.filter(event=>event.Active);
        const selected=observed.filter(eligible);
        const all=sweep(global,left,right),total=sweep(selected,left,right);
        const unknown=data.Events.filter(event=>event.Active&&event.Eligibility==='Unknown');
        const daily=data.Days.filter(day=>overlaps(day.Hours[0],day.Hours[24],left,right)).map(day=>{
            const known=day.SourceComplete&&!day.RepresentationConflict&&
                !unknown.some(event=>overlaps(event.Start,event.End,day.Hours[0],day.Hours[24]));
            return dayMetrics(day,workFor(day,policy),total.spans,all.spans,left,right,known);
        });
        const known=daily.length>0&&daily.every(day=>day.known);
        const work=sum(daily.map(day=>day.work)),inside=sum(daily.map(day=>day.inside)),globalInside=sum(daily.map(day=>day.globalInside));
        const durations=observed.map(event=>{const [a,b]=clip(event.Start,event.End,left,right);return b-a;}).sort((a,b)=>a-b);
        const middle=durations.length>>1;
        const recurring=selected.filter(event=>event.Recurring);
        const single=selected.filter(event=>!event.Recurring);
        const rec=sweep(recurring,left,right),sing=sweep(single,left,right);
        const recInside=sum(data.Days.filter(day=>overlaps(day.Hours[0],day.Hours[24],left,right)).flatMap(day=>workFor(day,policy))
            .map(([a,b])=>uniqueIn(rec.spans,Math.max(a,left),Math.min(b,right))));
        const grouped=new Map();
        for (const event of dimension==='Status'?entries:observed) {
            const key=field(event,dimension);
            if (!grouped.has(key)) grouped.set(key,[]);
            grouped.get(key).push(event);
        }
        const composition=[...grouped].map(([value,items])=>{
            const metrics=sweep(items.filter(eligible),left,right);
            return {value,count:items.length,gross:metrics.gross,unique:metrics.unique};
        });
        return {left,right,total,entries,observed,all,daily,known,work,inside,outside:total.unique-inside,globalInside,
            percent:known&&work>0?inside/work:null,globalPercent:known&&work>0?globalInside/work:null,
            mean:durations.length?sum(durations)/durations.length:null,
            median:durations.length?(durations.length%2?durations[middle]:(durations[middle-1]+durations[middle])/2):null,
            meeting:sweep(selected.filter(event=>['Online','InPerson','Hybrid'].includes(event.Modality)),left,right),
            focus:sweep(selected.filter(event=>event.Category==='Focus'),left,right),rec,sing,recInside,
            recurrenceOverlap:rec.unique+sing.unique-total.unique,
            recPercent:known&&work>0?recInside/work:null,
            series:new Set(observed.filter(event=>event.Series!==null).map(event=>event.Series)).size,
            recurringCount:observed.filter(event=>event.Recurring).length,
            exceptions:observed.filter(event=>event.Exception).length,
            composition,availability:availability(daily,known,longThreshold,bucketLimits)};
    }

    return Object.freeze({publish,sweep,analyse,atLocal,validatePolicy,domains,clip,overlaps,defaultBuckets});
})();

if (typeof module==='object'&&module.exports) module.exports=TfiAgenda;
