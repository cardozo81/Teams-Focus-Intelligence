# Painel único por domínio, sem cruzar denominadores.
. (Join-Path $PSScriptRoot 'MultisourceReporting.ps1')
function Get-TfiMultichannelLabel([string]$Value) {
    $labels=@{Disabled='Desabilitado';Pending='Aguardando';Available='Disponível';Completed='Concluído';Unavailable='Indisponível';Failed='Falha';RetryExhausted='Retentativas esgotadas';Backpressure='Admissão bloqueada';
        Inbox='Caixa de entrada';Sent='Enviados';Archive='Arquivo';Unknown='Desconhecido';Received='Recebido';To='Para';Cc='Cc';Sender='Remetente';
        Internal='Interno';External='Externo';OperationalDemand='Demanda operacional';Informational='Informativo';Inconclusive='Inconclusivo';Greeting='Saudação';Deleted='Excluído';
        Alert='Alertar (simulado)';Defer='Adiar';Suppress='Suprimir';None='Nenhuma';Invite='Convite';Update='Atualização';Cancel='Cancelamento';Reminder='Lembrete';Forward='Encaminhamento';Response='Resposta';Share='Compartilhamento';
        Accepted='Aceita';Correction='Correção';Duplicate='Duplicata';Replay='Repetição de entrega';LateRevision='Revisão tardia';OrphanRevision='Sem criação conhecida'}
    if ($labels.ContainsKey($Value)) { $labels[$Value] } else { $Value }
}
function Write-TfiMultichannelReport($Store,[string]$Name,$Teams,$Outlook,[string]$TeamsState,[string]$OutlookState) {
    $hashes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $body=[Text.StringBuilder]::new()
    $null=$body.Append('<section id="teams"><h2>Microsoft Teams · Mensagens</h2>')
    $null=$body.Append(('<p>Estado do processamento: {0}</p>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $TeamsState))))
    if ($null -ne $Teams) {
        $child=ConvertTo-TfiReportHtml $Teams
        $match=[regex]::Match($child,'(?s)<script>(.*?)</script>')
        if (-not $match.Success) { throw 'TFI_MC_REPORT_SCRIPT' }
        $before=$match.Groups[1].Value
        $after=$before.Replace("if (location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);","if (window.parent===window && location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);")
        $sha=[Security.Cryptography.SHA256]::Create()
        try {
            $old=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($before)))
            $new=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($after)))
        } finally { $sha.Dispose() }
        $child=$child.Replace($before,$after).Replace("'sha256-$old'","'sha256-$new'")
        foreach ($h in [regex]::Matches($child,"'sha256-[A-Za-z0-9+/=]+'")) { $null=$hashes.Add($h.Value) }
        $null=$body.Append(('<details><summary>Abrir relatório Teams</summary><iframe title="Teams" sandbox="allow-scripts" loading="lazy" srcdoc="{0}"></iframe></details>' -f (ConvertTo-TfiMultiHtmlText $child)))
    } else { $null=$body.Append('<p>Canal desabilitado ou sem consulta disponível.</p>') }
    $null=$body.Append('</section><section id="outlook"><h2>Microsoft Outlook · E-mail</h2>')
    $null=$body.Append(('<p>Estado do processamento: {0}</p>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $OutlookState))))
    if ($null -ne $Outlook) {
        $s=$Outlook.Summary
        $null=$body.Append(('<p>Instância {0} · método {1} · cobertura independente desconhecida. Posição {2}; geração {3}.</p><div class="cards"><article>Observações<strong>{4}</strong></article><article>Entregas distintas<strong>{5}</strong></article><article>Identidades<strong>{6}</strong></article><article>Revisões<strong>{7}</strong></article><article>Estoque vigente<strong>{8}</strong></article></div>' -f (ConvertTo-TfiMultiHtmlText $Outlook.Instance),$Outlook.Method,$Outlook.Position,$Outlook.Generation,$s.Observations,$s.Deliveries,$s.Identities,$s.Revisions,$s.CurrentMessages))
        $null=$body.Append('<p>Histórico: revisões distintas, inclusive exclusões. Estoque: última revisão conhecida não excluída. Intenções simuladas não são alertas emitidos.</p><div class="filters"><label>Base <select id="basis"><option value="Current">Estoque</option><option value="History">Histórico</option></select></label><label>Direção <select id="direction"><option value="">Todas</option><option value="Received">Recebidos</option><option value="Sent">Enviados</option><option value="Unknown">Desconhecida</option></select></label><label>Pasta <select id="folder"><option value="">Todas</option><option value="Inbox">Caixa de entrada</option><option value="Sent">Enviados</option><option value="Archive">Arquivo</option><option value="Unknown">Desconhecida</option></select></label><label>Categoria <select id="category"><option value="">Todas</option><option value="OperationalDemand">Demanda operacional</option><option value="Informational">Informativo</option><option value="Inconclusive">Inconclusivo</option><option value="Greeting">Saudação</option><option value="Deleted">Excluído</option></select></label><label>Prioridade <select id="priority"><option value="">Todas</option><option>P1</option><option>P2</option><option>P3</option><option>P4</option><option>PX</option></select></label><label>De (dd/mm/aaaa) <input id="from" type="text" inputmode="numeric" maxlength="10" placeholder="dd/mm/aaaa"></label><label>Até (dd/mm/aaaa) <input id="until" type="text" inputmode="numeric" maxlength="10" placeholder="dd/mm/aaaa"></label><button type="button" id="reset">Limpar filtros</button></div><p id="total" role="status"></p><div id="distribution" aria-label="Distribuição por categoria"></div><div class="table"><table><thead><tr><th>Dia</th><th>Direção</th><th>Pasta</th><th>Envolvimento</th><th>Origem</th><th>Categoria</th><th>Prioridade</th><th>Atenção</th><th>Agenda (natureza)</th><th>Quantidade</th></tr></thead><tbody id="outrows">')
        foreach ($row in $Outlook.Rows) {
            $day=[datetime]::ParseExact($row.business_day,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture).ToString('dd/MM/yyyy')
            $cells=@($day,(Get-TfiMultichannelLabel $row.direction),(Get-TfiMultichannelLabel $row.folder),(Get-TfiMultichannelLabel $row.involvement),(Get-TfiMultichannelLabel $row.party_scope),(Get-TfiMultichannelLabel $row.category),$row.priority,(Get-TfiMultichannelLabel $row.attention),(Get-TfiMultichannelLabel $row.meeting_notice),$row.value)
            $encoded=@($cells | ForEach-Object { ConvertTo-TfiMultiHtmlText $_ })
            $null=$body.Append(('<tr data-basis="{0}" data-direction="{1}" data-folder="{2}" data-value="{3}" data-day="{5}" data-category="{6}" data-priority="{7}"><td>{4}</td></tr>' -f (ConvertTo-TfiMultiHtmlText $row.basis),(ConvertTo-TfiMultiHtmlText $row.direction),(ConvertTo-TfiMultiHtmlText $row.folder),$row.value,($encoded -join '</td><td>'),$row.business_day,(ConvertTo-TfiMultiHtmlText $row.category),(ConvertTo-TfiMultiHtmlText $row.priority)))
        }
        $null=$body.Append('</tbody></table></div><h3>Integridade das observações</h3><table><thead><tr><th>Disposição</th><th>Quantidade</th></tr></thead><tbody>')
        foreach ($row in $Outlook.Dispositions) { $null=$body.Append(('<tr><td>{0}</td><td>{1}</td></tr>' -f (ConvertTo-TfiMultiHtmlText (Get-TfiMultichannelLabel $row.disposition)),$row.value)) }
        $null=$body.Append('</tbody></table>')
    } else { $null=$body.Append('<p>Canal desabilitado ou sem consulta disponível; nenhum zero presumido.</p>') }
    $null=$body.Append('</section>')
    $js=@'
(function(){
 const by=id=>document.getElementById(id);
 const basis=by('basis'),direction=by('direction'),folder=by('folder'),category=by('category'),priority=by('priority'),from=by('from'),until=by('until');
 if(!basis)return;
 const labels={OperationalDemand:'Demanda operacional',Informational:'Informativo',Inconclusive:'Inconclusivo',Greeting:'Saudação',Deleted:'Excluído'};
 function day(value){
  if(!value)return '';
  const m=/^(\d{2})\/(\d{2})\/(\d{4})$/.exec(value);
  if(!m||Number(m[3])<1900)return null;
  const iso=m[3]+'-'+m[2]+'-'+m[1],d=new Date(iso+'T00:00:00Z');
  return Number.isFinite(d.getTime())&&d.toISOString().slice(0,10)===iso?iso:null;
 }
 function render(){
  const a=day(from.value),b=day(until.value),valid=a!==null&&b!==null&&(!a||!b||a<=b);
  let n=0;const groups=new Map();
  for(const row of document.querySelectorAll('#outrows tr')){
   const d=row.dataset;
   const show=valid&&d.basis===basis.value&&(!direction.value||d.direction===direction.value)&&(!folder.value||d.folder===folder.value)&&(!category.value||d.category===category.value)&&(!priority.value||d.priority===priority.value)&&(!a||d.day>=a)&&(!b||d.day<=b);
   row.hidden=!show;
   if(show){const v=Number(d.value);n+=v;groups.set(d.category,(groups.get(d.category)||0)+v);}
  }
  by('total').textContent=!valid?'Período inválido. Use dd/mm/aaaa.':n+' revisões no recorte observado (não é cobertura completa).';
  const chart=by('distribution');chart.replaceChildren();
  for(const [k,v] of [...groups].sort((x,y)=>y[1]-x[1])){
   const label=document.createElement('div'),text=document.createElement('span'),meter=document.createElement('meter');
   text.textContent=(labels[k]||k)+' · '+v;meter.min=0;meter.max=Math.max(n,1);meter.value=v;meter.setAttribute('aria-label',text.textContent);label.append(text,meter);chart.append(label);
  }
 }
 for(const x of [basis,direction,folder,category,priority,from,until])x.addEventListener('change',render);
 by('reset').addEventListener('click',()=>{basis.value='Current';for(const x of [direction,folder,category,priority,from,until])x.value='';render();});
 render();
}());
'@
    $css='body{margin:0;background:#edf2f7;color:#18324b;font:15px Segoe UI,Arial,sans-serif}main{max-width:1500px;margin:auto;padding:24px}header{background:#18324b;color:white;padding:24px;border-radius:14px}section{background:white;border:1px solid #d4e0eb;border-radius:12px;padding:20px;margin:20px 0}h1{font-size:30px;margin:8px 0}h2{font-size:22px}p{line-height:1.5}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:12px}article{border:1px solid #d4e0eb;border-radius:8px;padding:16px}strong{display:block;font-size:30px;color:#246a73}summary{cursor:pointer;font-weight:600}iframe{border:0;width:100%;height:900px}.filters{display:flex;gap:12px;flex-wrap:wrap;margin:18px 0}select,input,button{padding:8px;font:inherit;border:1px solid #aebdcc;border-radius:6px;background:white;color:#18324b}label{display:flex;flex-direction:column;gap:4px}button{cursor:pointer}#distribution{display:grid;gap:8px;margin:16px 0}#distribution div{display:grid;grid-template-columns:minmax(130px,1fr) 2fr;gap:12px}meter{width:100%;height:18px}nav{display:flex;gap:18px;margin:16px 0}nav a{color:#18324b;font-weight:600}.table{overflow:auto}table{border-collapse:collapse;width:100%;font-size:13px}td,th{padding:8px;border-bottom:1px solid #d4e0eb;text-align:left}th{background:#edf2f7}[hidden]{display:none!important}'
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        $jsHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($js)))
        $cssHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($css)))
    } finally { $sha.Dispose() }
    $allowed=@($hashes | Sort-Object) -join ' '
    $csp="default-src 'none'; script-src 'sha256-$jsHash' $allowed; style-src 'sha256-$cssHash' $allowed; frame-src 'self' about:; connect-src 'none'; base-uri 'none'; form-action 'none'; object-src 'none'"
    $html=('<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="{0}"><title>TFI | Multicanal</title><style>{1}</style></head><body><main><header><small>TFI · LABORATÓRIO SINTÉTICO · SEQUENCIAL</small><h1>Inteligência de comunicação</h1><p>Visões segregadas por canal. Sem soma de e-mails e chats. IA e som desligados. F5 consulta a publicação mais recente.</p></header><nav aria-label="Canais"><a href="#teams">Teams · Mensagens</a><a href="#outlook">Outlook · E-mail</a></nav>{2}</main><script>{3}</script></body></html>' -f (ConvertTo-TfiMultiHtmlText $csp),$css,$body.ToString(),$js)
    & (Get-Module TFI.Persistence) {
        param($lab,$expected,$document)
        $directory=Get-TfiDbRoot $lab $false
        if ($directory -ine $expected) { throw 'TFI_MC_REPORT_ROOT' }
        $directory=Join-Path $directory 'reports'
        if (-not (Test-Path -LiteralPath $directory)) { New-TfiPrivateDirectory $directory }
        Assert-TfiPrivateAcl $directory $true
        $target=Join-Path $directory 'multichannel.html'
        Assert-TfiDbFiles $target
        $temporary=Join-Path $directory ('report-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
        try {
            try {
                $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($document)
                $stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)
            } finally { $stream.Dispose() }
            if ([IO.File]::Exists($target)) { [IO.File]::Replace($temporary,$target,[System.Management.Automation.Language.NullString]::Value) }
            else { [IO.File]::Move($temporary,$target) }
        } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
        $target
    } $Name $Store.Directory $html
}
