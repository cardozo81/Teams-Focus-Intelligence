# Visão executiva independente por origem, sem somas interorigens.
. (Join-Path $PSScriptRoot 'ReportingSynthetic.ps1')
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Reporting/TFI.Reporting.psd1') -ErrorAction Stop
function ConvertTo-TfiMultiHtmlText($Value) {
    [Net.WebUtility]::HtmlEncode([string]$Value)
}
function Write-TfiMultisourceReport($Store,[string]$Name,$Result) {
    $cards=[Text.StringBuilder]::new()
    $frames=[Text.StringBuilder]::new()
    $hashes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($source in $Result.Sources) {
        $id=ConvertTo-TfiMultiHtmlText $source.Instance
        $snapshot=$null
        try { $snapshot=Get-TfiSyntheticInsights $Store $source.Instance } catch { }
        $coverage=ConvertTo-TfiMultiHtmlText $source.Coverage
        $state=ConvertTo-TfiMultiHtmlText $source.State
        $availability=ConvertTo-TfiMultiHtmlText $source.Availability
        $insightState=if ($null -eq $snapshot) {'Unavailable'} else {$snapshot.State}
        $state=($state+' · disponibilidade '+$availability+' · snapshot '+(ConvertTo-TfiMultiHtmlText $insightState))
        $stamp='Indisponível'
        if ($null -ne $snapshot -and $snapshot.State -cne 'Unavailable') {
            $at=[datetimeoffset]::Parse($snapshot.SnapshotUtc,[Globalization.CultureInfo]::InvariantCulture)
            $stamp=[TimeZoneInfo]::ConvertTime($at,[TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')).ToString('dd/MM/yyyy HH:mm:ss')
        }
        $p95=if ($null -eq $source.Latency.Acquisition.P95) {'—'} else {$source.Latency.Acquisition.P95.ToString('N0')}
        $p95Processing=if ($null -eq $source.Latency.Processing.P95) {'—'} else {$source.Latency.Processing.P95.ToString('N0')}
        $null=$cards.Append(('<article><h2>{0}</h2><p>Teams · {1} · cobertura {2}</p><strong>{3} / {4}</strong><p>Analítica / crítica · fila {5} · geração {6}</p><p>Snapshot: {7}</p><p>Aquisição {8:N0} ms · processamento {9:N0} ms · commit {10:N0} ms · projeção {11:N0} ms</p><p>Falhas {12} · timeouts {13}</p><p>P95 por lote: aquisição {14} ms · processamento {15} ms</p><p>Retornos tardios {16} · rodadas bloqueadas {17}</p></article>' -f $id,$state,$coverage,$source.Analytical,$source.Critical,$source.Backlog,$source.Generation,$stamp,$source.AcquisitionMs,$source.ProcessingMs,$source.CommitMs,$source.ProjectionMs,$source.Failures,$source.Timeouts,$p95,$p95Processing,$source.LateReturns,$source.BlockedRounds))
        if ($null -eq $snapshot) { $null=$frames.Append(('<details><summary>{0}</summary><p>Consulta indisponível; nenhum zero presumido.</p></details>' -f $id)); continue }
        # Reutilizar o relatório aprovado. O documento incorporado é isolado e não recebe acesso à origem do pai.
        $child=ConvertTo-TfiReportHtml $snapshot
        $scriptMatch=[regex]::Match($child,'(?s)<script>(.*?)</script>')
        if (-not $scriptMatch.Success) { throw 'TFI_MULTI_REPORT_SCRIPT' }
        $oldScript=$scriptMatch.Groups[1].Value
        $newScript=$oldScript.Replace("if (location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);","if (window.parent===window && location.hash!=='#'+page) window.history.replaceState(null,'','#'+page);")
        $sha=[Security.Cryptography.SHA256]::Create()
        try {
            $oldHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($oldScript)))
            $newHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($newScript)))
        } finally { $sha.Dispose() }
        $child=$child.Replace($oldScript,$newScript).Replace("'sha256-$oldHash'","'sha256-$newHash'")
        foreach ($m in [regex]::Matches($child,"'sha256-[A-Za-z0-9+/=]+'")) { $null=$hashes.Add($m.Value) }
        $null=$frames.Append(('<details><summary>Investigar {0} — período, grupos, métodos e histórico</summary><iframe title="{0}" sandbox="allow-scripts" loading="lazy" srcdoc="{1}"></iframe></details>' -f $id,(ConvertTo-TfiMultiHtmlText $child)))
    }
    $css='body{margin:0;background:#edf2f7;color:#18324b;font:16px Segoe UI,Arial,sans-serif}main{max-width:1500px;margin:auto;padding:32px}header{background:#18324b;color:white;padding:30px;border-radius:16px}h1{margin:6px 0;font-size:34px}h2{font-size:22px}p{line-height:1.5}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px;margin:24px 0}article,details{background:white;border:1px solid #d4e0eb;border-radius:12px;padding:18px;margin-bottom:12px}strong{font-size:32px;color:#246a73}summary{cursor:pointer;font-weight:600}iframe{border:0;width:100%;height:900px;margin-top:16px}small{color:#cad9e8}'
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $cssHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($css))) } finally { $sha.Dispose() }
    $allowed=@($hashes | Sort-Object) -join ' '
    if (-not $allowed) { $allowed="'none'" }
    $csp="default-src 'none'; script-src $allowed; style-src 'sha256-$cssHash' $allowed; frame-src 'self' about:; connect-src 'none'; base-uri 'none'; form-action 'none'; object-src 'none'"
    $html=('<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="{0}"><title>TFI | Multifonte</title><style>{1}</style></head><body><main><header><small>TFI · INTELIGÊNCIA DE COMUNICAÇÃO · LABORATÓRIO SINTÉTICO</small><h1>Todas as fontes</h1><p>Canal Teams · modo {2} · máximo de slots {3} · máximo de créditos {4}</p><p>Throughput observado: {7:N2} obs/s · CPU {8:N0} ms · memória privada amostrada {9:N1} MiB · fila durável amostrada máxima {10}</p><p>Atualização: recarregue a página (F5) para consultar o snapshot mais recente. A publicação ocorre periodicamente durante a execução.</p><p>As fronteiras são independentes. Não há soma de mensagens ou métricas entre fontes. Áudio e IA desabilitados.</p></header><section class="grid">{5}</section><h2>Investigação por instância</h2>{6}</main></body></html>' -f (ConvertTo-TfiMultiHtmlText $csp),$css,(ConvertTo-TfiMultiHtmlText $Result.Mode),$Result.PeakSlots,$Result.PeakCredits,$cards.ToString(),$frames.ToString(),$Result.Throughput,$Result.Resources.CpuMs,($Result.Resources.SampledPeakPrivateBytes/1MB),$Result.Resources.PeakDurableBacklog)
    # Publicação atômica em diretório privado já validado pela persistência.
    & (Get-Module TFI.Persistence) {
        param($lab,$expected,$document)
        $directory=Get-TfiDbRoot $lab $false
        if ($directory -ine $expected) { throw 'TFI_MULTI_REPORT_ROOT' }
        $directory=Join-Path $directory 'reports'
        if (-not (Test-Path -LiteralPath $directory)) { New-TfiPrivateDirectory $directory }
        Assert-TfiPrivateAcl $directory $true
        $target=Join-Path $directory 'report.html'
        Assert-TfiDbFiles $target
        $temporary=Join-Path $directory ('report-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $stream=[IO.File]::Open($temporary,'CreateNew','Write','None')
        try {
            try {
                $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($document)
                $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true)
            } finally { $stream.Dispose() }
            if ([IO.File]::Exists($target)) { [IO.File]::Replace($temporary,$target,[System.Management.Automation.Language.NullString]::Value) }
            else { [IO.File]::Move($temporary,$target) }
        } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
        $target
    } $Name $Store.Directory $html
}
