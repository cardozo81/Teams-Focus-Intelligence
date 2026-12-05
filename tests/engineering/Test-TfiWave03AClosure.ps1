#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    $prior='fbd935c89326cf7b08065eaf7f05e77c3fffd01a'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    git merge-base --is-ancestor $prior HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $prior HEAD)
    $allowed=@('AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md','docs/engineering/TFI-WAVE-03A-ACEITE-PARCIAL.md','tests/engineering/Test-TfiWave03AClosure.ps1')
    if (@($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    $tokens=$null;$errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile($PSCommandPath,[ref]$tokens,[ref]$errors)
    if ($errors.Count -gt 0) { $errors | Format-List | Out-Host; throw 'TFI_GATE_PARSER' }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha"
    Write-Host 'PRESERVADO: runtime e benchmark no SHA anterior; nenhum reteste integral.'
    . (Join-Path $root 'src/MultisourceSynthetic.ps1')
    . (Join-Path $root 'src/MultisourceReporting.ps1')
    $script:checks=0
    function Assert-C($Condition,[string]$Label) {
        if (-not $Condition) { throw ('WAVE03_CLOSURE_FAILED '+$Label) }
        $script:checks++; Write-Host ('APROVADO: '+$Label)
    }
    function Assert-CFault([scriptblock]$Action,[string]$Expected) {
        $caught=$null
        try { $null=& $Action } catch { $caught=$_.Exception.GetBaseException().Message }
        Assert-C ($caught -ceq $Expected) ('recusa '+$Expected)
    }
    function Get-CDomain($Store,[string]$Instance) {
        $x=Get-TfiSyntheticInsights $Store $Instance
        ConvertTo-Json -InputObject ([pscustomobject]@{Summary=$x.Summary;Rows=$x.Rows;Detail=$x.Detail;ClassificationVersions=$x.ClassificationVersions}) -Depth 12 -Compress
    }
    function Invoke-CDirectBatch($Store,$Entry) {
        $sourceCfg=New-TfiSupervisorSourceConfiguration $Entry
        $session=New-TfiSyntheticPersistenceSession -Store $Store -SourceConfiguration $sourceCfg -InitialUtc $Entry.FromUtc -ProductProfile $Entry.ProductProfile
        $at=[datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        $result=Invoke-TfiPersistentBatch -Session $session -ProcessedAtUtc $at -BatchSize 1
        $null=Invoke-TfiPersistenceProjection $Store $Entry.InstanceId -Limit 1
        $result
    }
    function Get-CHash([string]$Content) {
        $sha=[Security.Cryptography.SHA256]::Create()
        try { [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Content))) }
        finally { $sha.Dispose() }
    }

    # Dois eventos por fonte, um excluído pela fronteira inicial B.
    # A inicia em H2 e muda prospectivamente para H3; B permanece H3.
    $cfg=Read-TfiSyntheticFixture 'config/supervisor.synthetic.example.json'
    $cfg.Mode='Sequential';$cfg.BatchSize=1;$cfg.TimeoutMilliseconds=30000
    $cfg.Sources[0].ScenarioIds=@('SIM-001','SIM-003')
    $cfg.Sources[0].ProductProfile='sem03h2-product-1.0'
    $cfg.Sources[1].Enabled=$true
    $cfg.Sources[1].ScenarioIds=@('SIM-001','SIM-003')
    $cfg.Sources[1].ProductProfile='sem03h3-product-1.0'
    $cfg.Sources[1].FromUtc='2026-12-02T12:00:01Z'
    $settings=ConvertTo-TfiSupervisorSettings $cfg
    $expected=@{}
    foreach ($entry in $cfg.Sources) {
        $lab='wave03-'+[guid]::NewGuid().ToString('N')
        $single=Open-TfiPersistence -Name $lab -Create -MaxBatch 1
        try {
            $first=Invoke-CDirectBatch $single $entry
            $nextEntry=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $entry -Depth 8 -Compress)
            $nextEntry.ProductProfile='sem03h3-product-1.0'
            $second=Invoke-CDirectBatch $single $nextEntry
            $want=if ($entry.InstanceId -ceq 'wave03-a') {2} else {1}
            Assert-C ($second.Complete -and $second.Confirmed -eq $want) ('baseline direto '+$entry.InstanceId)
            $expected[$entry.InstanceId]=Get-CDomain $single $entry.InstanceId
        } finally { Close-TfiPersistence $single }
    }
    $lab='wave03-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -MaxBatch 1
    try {
        $prefix=Invoke-TfiSupervisor $store $settings 1
        Assert-C ($prefix.Sources[0].Critical -eq 1 -and $prefix.Sources[1].Critical -eq 0) 'MC01-05 fronteiras independentes'
        $a=Get-TfiPersistenceIndicators -Store $store -Instance 'wave03-a' -PageSize 1
        Assert-C ($null -ne $a.NextPage) 'MC03-03 token de página no prefixo'
        $prefixA=Get-TfiSyntheticInsights $store 'wave03-a'
        Assert-C (@($prefixA.ClassificationVersions | Where-Object { $_.ClassificationVersion -ceq '1.2' }).Count -eq 1) 'MC01-05 linhagem inicial 1.2'
        $cfg.Sources[0].ProductProfile='sem03h3-product-1.0'
        $settings=ConvertTo-TfiSupervisorSettings $cfg
        $run=Invoke-TfiSupervisor $store $settings 100
        Assert-C ($run.Sources[0].Complete -and $run.Sources[1].Complete -and $run.Sources[0].Critical -eq 2 -and $run.Sources[1].Critical -eq 1) 'MC01-05 conclusão com limite inicial distinto'
        foreach ($source in $run.Sources) {
            Assert-C ($source.Backlog -eq 0 -and (Get-CDomain $store $source.Instance) -ceq $expected[$source.Instance]) ('MC01-07 equivalência baseline direto '+$source.Instance)
        }
        $currentA=Get-TfiSyntheticInsights $store 'wave03-a'
        $currentB=Get-TfiSyntheticInsights $store 'wave03-b'
        Assert-C ((@($currentA.ClassificationVersions.ClassificationVersion | Sort-Object) -join ',') -ceq '1.2,1.3' -and
            (@($currentB.ClassificationVersions.ClassificationVersion) -join ',') -ceq '1.3') 'MC01-05 troca prospectiva sem reclassificar prefixo'
        Assert-CFault { Get-TfiPersistenceIndicators -Store $store -Instance 'wave03-a' -PageSize 1 -PageToken $a.NextPage } 'TFI_DB_QUERY_STALE_PAGE'
        Assert-CFault { Get-TfiPersistenceIndicators -Store $store -Instance 'wave03-b' -PageSize 1 -PageToken $a.NextPage } 'TFI_DB_QUERY_STALE_PAGE'
        $changed=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $cfg -Depth 8 -Compress)
        $changed.Sources[0].Seed++
        $bad=ConvertTo-TfiSupervisorSettings $changed
        Assert-CFault { @(New-TfiSupervisorSessions $store $bad) } 'TFI_MULTI_SOURCE_CONFIGURATION'

        # Reduzir apenas o orçamento em memória do laboratório; não encher o disco nem modificar limites do SO.
        $savedBytes=$store.MaxBytes
        try {
            $store.MaxBytes=1L
            $blocked=Invoke-TfiSupervisor $store $settings 1
            Assert-C (@($blocked.Sources | Where-Object { $_.State -cne 'Backpressure' -or $_.BlockedRounds -ne 1 -or $_.Acquisitions -ne 0 }).Count -eq 0) 'MC02-10 bloqueio global por orçamento reduzido'
        } finally { $store.MaxBytes=$savedBytes }
        foreach ($source in $run.Sources) {
            Assert-C ((Get-CDomain $store $source.Instance) -ceq $expected[$source.Instance]) ('estado preservado sob bloqueio '+$source.Instance)
        }
        $report=Write-TfiMultisourceReport $store $lab $run
        $html=[IO.File]::ReadAllText($report)
        $frames=[regex]::Matches($html,'<iframe title="([^"]+)" sandbox="allow-scripts" loading="lazy" srcdoc="([^"]*)"></iframe>')
        Assert-C ($frames.Count -eq 2) 'MC03-04 dois frames com sandbox restrito'
        $parentCsp=[Net.WebUtility]::HtmlDecode([regex]::Match($html,'http-equiv="Content-Security-Policy" content="([^"]+)"').Groups[1].Value)
        Assert-C ($parentCsp.Contains("connect-src 'none'") -and $parentCsp.Contains("default-src 'none'") -and -not $parentCsp.Contains("'unsafe-inline'")) 'MC03-04 CSP do pai restritiva'
        foreach ($frame in $frames) {
            $child=[Net.WebUtility]::HtmlDecode($frame.Groups[2].Value)
            $childCsp=[regex]::Match($child,'http-equiv="Content-Security-Policy" content="([^"]+)"').Groups[1].Value
            $script=[regex]::Match($child,'(?s)<script>(.*?)</script>')
            $style=[regex]::Match($child,'(?s)<style>(.*?)</style>')
            $scriptHash="'sha256-"+(Get-CHash $script.Groups[1].Value)+"'"
            $styleHash="'sha256-"+(Get-CHash $style.Groups[1].Value)+"'"
            Assert-C ($script.Success -and $style.Success -and $parentCsp.Contains($scriptHash) -and $parentCsp.Contains($styleHash) -and
                $childCsp.Contains($scriptHash) -and $childCsp.Contains($styleHash) -and $childCsp.Contains("connect-src 'none'")) ('MC03-04 hashes CSP '+$frame.Groups[1].Value)
            $modelMatch=[regex]::Match($child,'(?s)<script type="application/json" id="model">(.*?)</script>')
            $model=ConvertFrom-Json -InputObject $modelMatch.Groups[1].Value
            Assert-C ($model.Origin.Instance -ceq $frame.Groups[1].Value -and $model.Quality.ComparisonAllowed -eq $false) ('MC03-01 modelo por origem '+$frame.Groups[1].Value)
            Assert-C (-not ($modelMatch.Groups[1].Value -match '"(?:Text|DeliveryId|EventId|Cursor)"\s*:')) ('MC03-04 minimização do modelo '+$frame.Groups[1].Value)
        }
        & (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection } $store
        Write-Host "RELATORIO_ACEITE $report"
    } finally { Close-TfiPersistence $store }

    # Barreira controlada exclusiva do teste: A aguarda sinal após confirmação de B.
    # O worker de produção é restaurado em finally; não há entrada dinâmica pelo produto.
    $cfg=Read-TfiSyntheticFixture 'config/supervisor.synthetic.example.json'
    $cfg.Mode='Concurrent';$cfg.BatchSize=1;$cfg.Sources[1].Enabled=$true
    $cfg.Sources[0].ScenarioIds=@('SIM-001');$cfg.Sources[1].ScenarioIds=@('SIM-003')
    $cfg.TimeoutMilliseconds=60000;$cfg.PollMilliseconds=100;$cfg.MaxFailures=1
    $settings=ConvertTo-TfiSupervisorSettings $cfg
    $lab='wave03-'+[guid]::NewGuid().ToString('N')
    $store=Open-TfiPersistence -Name $lab -Create -MaxBatch 1
    $originalWorker=$script:TfiAcquisitionWorker
    $ready=$null;$release=$null
    try {
        $key='Local\TFI-Wave03-'+[guid]::NewGuid().ToString('N')
        $ready=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,$key+'-ready')
        $release=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,$key+'-release')
        $insert=@'
    if ($req.Instance -ceq 'wave03-a') {
        $readyGate=[Threading.EventWaitHandle]::OpenExisting('__KEY__-ready')
        $releaseGate=[Threading.EventWaitHandle]::OpenExisting('__KEY__-release')
        try {
            $null=$readyGate.Set()
            if (-not $releaseGate.WaitOne(45000)) { throw 'TFI_TEST_BARRIER_TIMEOUT' }
        } finally { $releaseGate.Dispose();$readyGate.Dispose() }
    }
'@
        $needle='$req=ConvertFrom-Json -InputObject $RequestJson'
        $body=$originalWorker.ToString()
        if (-not $body.Contains($needle)) { throw 'TFI_TEST_BARRIER_SEAM' }
        $script:TfiAcquisitionWorker=[scriptblock]::Create($body.Replace($needle,$needle+[char]10+$insert.Replace('__KEY__',$key)))
        $proof=@{Released=$false}
        $publisher={
            param($snapshot)
            if (-not $proof.Released -and $ready.WaitOne(0) -and $snapshot.Sources[0].Critical -eq 0 -and $snapshot.Sources[1].Critical -eq 1) {
                $proof.Released=$true
                $null=$release.Set()
            }
        }.GetNewClosure()
        $run=Invoke-TfiSupervisor $store $settings 450 -ReportSeconds 5 -Publish $publisher
        Assert-C ($proof.Released -and $run.Sources[0].Complete -and $run.Sources[1].Complete -and
            $run.Sources[0].Critical -eq 1 -and $run.Sources[1].Critical -eq 1) 'MC02-02 B confirma enquanto A retida em barreira'
        Assert-C ($run.PeakSlots -eq 2 -and $run.PeakCredits -eq 2 -and $run.Sources[0].Failures -eq 0 -and $run.Sources[1].Failures -eq 0) 'MC02-02 limites e conclusão após liberar barreira'
        & (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection } $store
    } finally {
        $script:TfiAcquisitionWorker=$originalWorker
        if ($null -ne $release) { $null=$release.Set();$release.Dispose() }
        if ($null -ne $ready) { $ready.Dispose() }
        Close-TfiPersistence $store
    }
    Assert-C (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host "WAVE03_CLOSURE_OK checks=$script:checks SHA=$ExpectedSha"
} finally { Pop-Location }
