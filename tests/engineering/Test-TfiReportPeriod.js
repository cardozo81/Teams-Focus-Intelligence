'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const source = fs.readFileSync(path.resolve(__dirname,'../../src/modules/TFI.Reporting/assets/components.js'),'utf8');
const checks = [
    ["calendarAxis('2026-12-02','2026-12-07').position('2026-12-03')",0.2],
    ["calendarAxis('2026-12-02','2026-12-07').position('2026-12-06')",0.8],
    ["calendarAxis('2026-12-02','2026-12-02').position('2026-12-02')",0.5],
    ["calendarAxis('2026-12-02','2026-12-02').ticks.join(',')",'2026-12-02'],
    ["calendarAxis('2026-12-31','2027-01-02').showYear",true],
    ["calendarAxis('2024-02-28','2024-03-01').position('2024-02-29')",0.5],
    ["calendarAxis('2026-01-01','2027-01-01').ticks.length",5],
    ["calendarAxis('2026-01-01','2027-01-01').ticks.at(-1)",'2027-01-01'],
    ["periodNotice(['2026-12-02'],'2026-12-04','2026-12-04',true).includes('Sem dados sintéticos no período')",true],
    ["periodNotice(['2026-12-02'],'2026-12-04','2026-12-04',true).includes('02/12/2026 a 02/12/2026')",true],
    ["periodNotice(['2026-12-02'],'2026-12-04','2026-12-04',true).includes('não significa zero mensagens')",true],
    ["periodNotice(['2026-12-02'],'2026-12-02','2026-12-02',true)",''],
    ["periodNotice([],'2026-12-02','2026-12-03',true).includes('Nenhuma janela analítica materializada')",true],
    ["periodNotice([],'2026-12-03','2026-12-02',true)",''],
    ["monitorValue(0,'%')",'0 %'],
    ["monitorValue(12.345,'MiB')",'12,35 MiB'],
    ["monitorValue(null,'ms')",'Indisponível'],
    ["monitorValue(Infinity,'ms')",'Indisponível'],
    ["monitorValue(-1,'%')",'Indisponível'],
    ["monitorValue('12','%')",'Indisponível']
];
const context = vm.createContext({document:{getElementById:()=>({textContent:'{}'})}});
vm.runInContext(source,context);
for (const [expression,expected] of checks) assert.equal(vm.runInContext(expression,context),expected,expression);
console.log('TFI_REPORT_PERIOD_OK casos='+checks.length);
