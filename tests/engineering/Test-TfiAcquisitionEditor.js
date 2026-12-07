'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const M=require('../../src/operational/acquisition-model.js'),root=path.resolve(__dirname,'../..');
const read=f=>JSON.parse(fs.readFileSync(path.join(root,'config',f),'utf8'));
const sample=read('acquisition.example.json'),pol=read('outlook-client.example.json');
let checks=0;
const eq=(a,b)=>{assert.deepEqual(a,b);checks++};
const bad=f=>{assert.throws(f);checks++};
const clone=v=>JSON.parse(JSON.stringify(v));
const tenant='11111111-1111-4111-8111-111111111111',client='22222222-2222-4222-8222-222222222222';
eq(M.configuration(sample),sample);eq(M.policy(pol),pol);
for(const row of sample.Sources){
 eq(M.route(row).SelectedMode,'Local');eq(M.route(row).ConfigurationState,'Disabled');
 const enabled={...row,Enabled:true};
 eq(M.route(enabled).ConfigurationState,'NeedsConfiguration');
 eq(M.route({...enabled,LocalDirectory:'C:\\approved',LocalFormat:'NativePending'}).ConfigurationState,'NativeDecoderUnqualified');
 eq(M.route({...enabled,LocalDirectory:'C:\\approved',LocalFormat:'ApprovedFeed'}).ConfigurationState,'LocalApprovalRequired');
 eq(M.route({...enabled,TenantId:tenant,ClientId:client}).SelectedMode,'Graph');
 eq(M.route({...enabled,TenantId:tenant,ClientId:client}).ConfigurationState,'GraphApprovalRequired');
 eq(M.route({...enabled,TenantId:tenant,ClientId:client,Mode:'Local'}).SelectedMode,'Local');
 eq(M.route({...enabled,Mode:'Synthetic'}).ConfigurationState,'SyntheticExplicit');
 bad(()=>M.route({...enabled,TenantId:tenant}));bad(()=>M.route({...enabled,Mode:'Graph'}));
 bad(()=>M.route({...enabled,Enabled:'true'}));bad(()=>M.route({...enabled,LocalDirectory:'C:\\a\nb'}));
 bad(()=>M.route({...enabled,Token:'secret'}));
}
for(const p of ['Auto','New','Classic'])eq(M.policy({...pol,Preference:p}).Preference,p);
bad(()=>M.policy({...pol,Preference:'ClassicFallback'}));
const dup=clone(sample);dup.Sources[1].Surface=dup.Sources[0].Surface;bad(()=>M.configuration(dup));
bad(()=>M.configuration({...sample,Extra:true}));
const hashes={config:'a'.repeat(64),policy:'b'.repeat(64)};
function fixture(n,c,p){
 const selected=p.Preference==='Auto'?(n==='Present'?'New':n==='NotDetected'&&c==='Present'?'Classic':null):p.Preference;
 const state=selected===null?(n==='Unknown'||c==='Unknown'?'InventoryIncomplete':'NoClientDetected'):({New:n,Classic:c}[selected]==='Present'?'Selected':{New:n,Classic:c}[selected]==='Unknown'?'InventoryIncomplete':'SelectedClientNotDetected');
 const q=selected==='New'?'NativeInterfaceUnproven':selected==='Classic'?'NativeLabPending':'Unknown';
 return {Schema:'TFI.Acquisition.Inspection/1.2',ConfigurationValid:true,OperationalReady:false,Error:null,InputFingerprint:{ConfigurationSha256:hashes.config,OutlookPolicySha256:hashes.policy},ObservedUtc:'2026-12-07T12:00:00Z',OutlookInventory:{Schema:'TFI.OutlookClient.Inventory/1.0',New:n,Classic:c,NewRunning:false,ClassicRunning:false},OutlookClient:{Preference:p.Preference,SelectedClient:selected,State:state,Qualification:q,CanAcquire:false,FallbackOnFailure:false,Authorization:'NotEstablished',Coverage:'Unknown'},Sources:sample.Sources.map(s=>({...M.route(s),Qualification:s.Surface.startsWith('Outlook')?q:'NativeInterfaceUnproven',Authorization:'NotEstablished',Availability:'NotProbed',Error:null,...(s.Surface.startsWith('Outlook')?{SelectedClient:selected,ClientSelectionState:state}:{})}))};
}
for(const n of ['Present','NotDetected','Unknown'])for(const c of ['Present','NotDetected','Unknown'])for(const pref of ['Auto','New','Classic']){
 const p={...pol,Preference:pref},v=fixture(n,c,p),r=M.evidence(v,hashes,sample,p);eq(r.SelectedClient,v.OutlookClient.SelectedClient);
}
const e=fixture('Present','Present',pol);
eq(M.evidence(e,hashes,sample,pol).SelectedClient,'New');
for(const mutate of [v=>v.InputFingerprint.ConfigurationSha256='wrong',v=>v.OperationalReady=true,v=>v.OutlookClient.SelectedClient='Classic',v=>v.Sources[0].Coverage='Complete',v=>v.Sources[0].CanAcquire=true,v=>v.Sources[0].SelectedMode='Graph',v=>v.OutlookInventory.NewRunning='true',v=>v.Sources[1].SelectedClient='Classic']){const v=clone(e);mutate(v);bad(()=>M.evidence(v,hashes,sample,pol));}
console.log('TFI_ACQ_EDITOR_OK checks='+checks);
