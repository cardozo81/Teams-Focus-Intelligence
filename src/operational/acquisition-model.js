'use strict';
const TfiAcquisitionModel=(()=>{
 const surfaces=['TeamsMessages','OutlookEmail','TeamsAgenda','OutlookAgenda'];
 const fields=['Surface','InstanceId','Enabled','Mode','TenantId','ClientId','LocalDirectory','LocalFormat'];
 const uuid=s=>typeof s==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s)&&s!=='00000000-0000-0000-0000-000000000000';
 const exact=(v,keys)=>v!==null&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.prototype.hasOwnProperty.call(v,k));
 const formats=['Unspecified','ApprovedFeed','NativePending'];
 function route(s){
  if(!exact(s,fields)||!surfaces.includes(s.Surface)||typeof s.InstanceId!=='string'||!/^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$/.test(s.InstanceId)||typeof s.Enabled!=='boolean'||!['Auto','Local','Graph','Synthetic'].includes(s.Mode)||typeof s.TenantId!=='string'||typeof s.ClientId!=='string'||typeof s.LocalDirectory!=='string'||s.LocalDirectory.length>260||/[\x00-\x1f\x7f]/.test(s.LocalDirectory)||!formats.includes(s.LocalFormat))throw Error('TFI_LOCAL_CONFIG');
  const has=!!s.TenantId;
  if(has!==!!s.ClientId||(has&&(!uuid(s.TenantId)||!uuid(s.ClientId)))||(s.Mode==='Graph'&&!has))throw Error('TFI_LOCAL_GRAPH_CONFIG');
  const mode=s.Mode==='Auto'?(has?'Graph':'Local'):s.Mode;
  const state=!s.Enabled?'Disabled':mode==='Local'&&(!s.LocalDirectory.trim()||s.LocalFormat==='Unspecified')?'NeedsConfiguration':mode==='Synthetic'?'SyntheticExplicit':mode==='Graph'?'GraphApprovalRequired':s.LocalFormat==='NativePending'?'NativeDecoderUnqualified':'LocalApprovalRequired';
  return {Surface:s.Surface,SelectedMode:mode,ConfigurationState:state,CanAcquire:false,Coverage:'Unknown',FallbackOnDenied:false};
 }
 function configuration(v){
  if(!exact(v,['Schema','Sources'])||v.Schema!=='TFI.Acquisition.Config/1.0'||!Array.isArray(v.Sources)||v.Sources.length!==4||surfaces.some(s=>v.Sources.filter(x=>x&&x.Surface===s).length!==1))throw Error('TFI_ACQ_CONFIG_SHAPE');
  return {Schema:v.Schema,Sources:surfaces.map(s=>{const x=v.Sources.find(x=>x.Surface===s);route(x);return Object.fromEntries(fields.map(k=>[k,x[k]]));})};
 }
 function policy(v){
  if(!exact(v,['Schema','Preference'])||v.Schema!=='TFI.OutlookClient.Policy/1.0'||!['Auto','New','Classic'].includes(v.Preference))throw Error('TFI_ACQ_OUTLOOK_POLICY');
  return {Schema:v.Schema,Preference:v.Preference};
 }
 const serialize=v=>JSON.stringify(v,null,2)+'\n';
 function evidence(v,hashes,config,pref){
  if(!v||v.Schema!=='TFI.Acquisition.Inspection/1.2'||v.ConfigurationValid!==true||v.OperationalReady!==false||v.Error!==null||
      !v.InputFingerprint||v.InputFingerprint.ConfigurationSha256!==hashes.config||v.InputFingerprint.OutlookPolicySha256!==hashes.policy||
      typeof v.ObservedUtc!=='string'||!Number.isFinite(Date.parse(v.ObservedUtc))||!Array.isArray(v.Sources)||v.Sources.length!==4)throw Error('TFI_ACQ_EVIDENCE_MISMATCH');
  const sel=v.OutlookClient, inv=v.OutlookInventory;
  if(!sel||!inv||inv.Schema!=='TFI.OutlookClient.Inventory/1.0'||!['Present','NotDetected','Unknown'].includes(inv.New)||!['Present','NotDetected','Unknown'].includes(inv.Classic)||![true,false,null].includes(inv.NewRunning)||![true,false,null].includes(inv.ClassicRunning)||inv.NewRunning===true&&inv.New!=='Present'||inv.ClassicRunning===true&&inv.Classic!=='Present'||sel.Preference!==pref.Preference||sel.CanAcquire!==false||sel.FallbackOnFailure!==false||sel.Authorization!=='NotEstablished'||sel.Coverage!=='Unknown')throw Error('TFI_ACQ_EVIDENCE_SELECTION');
  const selected=pref.Preference==='Auto'?(inv.New==='Present'?'New':inv.New==='NotDetected'&&inv.Classic==='Present'?'Classic':null):pref.Preference;
  const state=selected===null?(inv.New==='Unknown'||inv.Classic==='Unknown'?'InventoryIncomplete':'NoClientDetected'):(inv[selected]==='Present'?'Selected':inv[selected]==='Unknown'?'InventoryIncomplete':'SelectedClientNotDetected');
  if(sel.SelectedClient!==selected||sel.State!==state)throw Error('TFI_ACQ_EVIDENCE_SELECTION');
  const qualification=selected==='New'?'NativeInterfaceUnproven':selected==='Classic'?'NativeLabPending':'Unknown';
  if(sel.Qualification!==qualification)throw Error('TFI_ACQ_EVIDENCE_SELECTION');
  const rows=config.Sources.map(s=>{
   const local=route(s),matches=v.Sources.filter(x=>x&&x.Surface===s.Surface);
   if(matches.length!==1)throw Error('TFI_ACQ_EVIDENCE_ROUTE');
   const x=matches[0], outlook=local.SelectedMode==='Local'&&s.Surface.startsWith('Outlook');
   const q=outlook?qualification:local.SelectedMode==='Graph'?'InstitutionalGateRequired':local.SelectedMode==='Synthetic'?'LaboratoryOnly':'NativeInterfaceUnproven';
   if(x.SelectedMode!==local.SelectedMode||x.ConfigurationState!==local.ConfigurationState||x.Qualification!==q||x.Authorization!=='NotEstablished'||x.Availability!=='NotProbed'||x.Coverage!=='Unknown'||x.CanAcquire!==false||x.FallbackOnDenied!==false||x.Error!==null||
     (outlook&&(x.SelectedClient!==selected||x.ClientSelectionState!==state)))throw Error('TFI_ACQ_EVIDENCE_ROUTE');
   return {...local,Qualification:q,Authorization:'NotEstablished',Availability:'NotProbed',SelectedClient:outlook?selected:null};
  });
  return {ObservedUtc:v.ObservedUtc,New:inv.New,Classic:inv.Classic,NewRunning:inv.NewRunning,ClassicRunning:inv.ClassicRunning,SelectedClient:selected,State:state,Rows:rows};
 }
 return {surfaces,fields,formats,route,configuration,policy,serialize,evidence};
})();
if(typeof module!=='undefined'&&module.exports)module.exports=TfiAcquisitionModel;
