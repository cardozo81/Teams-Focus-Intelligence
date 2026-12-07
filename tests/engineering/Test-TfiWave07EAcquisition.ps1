#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedSha,
    [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{40}\z')][string]$ExpectedTree,
    [ValidateSet('Contracts','Acquisition','All')][string]$Phase='All',
    [ValidateSet(1000,5000,10000,25000)][int[]]$Sizes=@(1000,5000),
    [ValidateRange(30,300)][int]$BudgetSeconds=120
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
Push-Location $root
try {
    $base='4c8ce40bc32929c8a7187be8a9a9978e10d6179d'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or
        (git rev-parse 'HEAD^') -cne $base -or @(git status --porcelain -uall).Count) {throw 'TFI_7E_IDENTITY'}
    $changed=@(git diff --name-only $base HEAD)
    if ($LASTEXITCODE -ne 0 -or $changed.Count -ne 4 -or
        @($changed|Where-Object {$_ -cnotin @('src/modules/TFI.Contracts/TFI.Contracts.psm1','src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psm1','tests/engineering/Test-TfiWave07EAcquisition.ps1','docs/engineering/TFI-WAVE-07E-ACQUISITION.md')}).Count) {throw 'TFI_7E_DELTA'}
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    foreach ($file in $changed) {
        $path=Join-Path $root $file
        $bytes=[IO.File]::ReadAllBytes($path);$null=$utf8.GetString($bytes)
        $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
        if ($bom -ne ($file -clike '*.psm1' -or $file -clike '*.ps1')) {throw 'TFI_7E_ENCODING'}
        if ($bom) {
            $tokens=$null;$errors=$null
            $null=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
            if (@($errors).Count) {$errors|Format-List|Out-Host;throw 'TFI_7E_PARSER'}
        }
    }
    $dir=Join-Path ([IO.Path]::GetTempPath()) ('tfi-wave07e-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($dir)
    Write-Host "TFI_7E_ENV SHA=$ExpectedSha TREE=$ExpectedTree PS=$($PSVersionTable.PSVersion) OS=$([Environment]::OSVersion.Version)"
    Write-Host "TFI_7E_EVIDENCE $dir"
    Import-Module (Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1') -Force
    Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -Force
    $script:checks=0
    function Assert-7E([bool]$Pass,[string]$Name) {
        if (-not $Pass) {throw "TFI_7E_FAIL $Name"}
        $script:checks++;Write-Host "TFI_7E_CHECK $Name"
    }
    function Write-7EJson($Value,[string]$Name) {
        $file=Join-Path $dir $Name
        $bytes=$utf8.GetBytes((ConvertTo-Json -InputObject $Value -Depth 12 -Compress))
        $fd=[IO.File]::Open($file,'CreateNew','Write','None')
        try {$fd.Write($bytes,0,$bytes.Length);$fd.Flush($true)} finally {$fd.Dispose()}
        Write-Host "TFI_7E_ARTIFACT $Name SHA256=$((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)"
    }
    function New-7EConfig([string]$Id,[string[]]$Scenarios,[int]$Cycles,[int]$Burst) {
        [pscustomobject]@{CatalogVersion='1.0';InstanceId=$Id;Seed=17;StartUtc='2026-12-02T12:00:00Z';IntervalSeconds=1;Cycles=$Cycles;BurstCount=$Burst;ScenarioIds=$Scenarios}
    }
    function Get-7EJson($Value) {ConvertTo-Json -InputObject $Value -Depth 16 -Compress}
    function Test-7EParity([object[]]$Rows,[string]$Name) {
        $first=$null;$expected=@()
        for ($k=0;$k -lt $Rows.Count;$k++) {
            $one=TFI.Contracts\Test-TfiContract -Contract SourceEvent -Value $Rows[$k]
            if (-not $one.IsValid) {$first=$k;$expected=$one.Errors;break}
        }
        $actual=TFI.Contracts\Test-TfiContract -Contract SourceEvent -SourceRows $Rows
        Assert-7E ($actual.IsValid -eq ($null -eq $first) -and $actual.InvalidIndex -ceq $first -and
            (Get-7EJson $actual.Errors) -ceq (Get-7EJson $expected)) $Name
    }
    if ($Phase -cin @('Contracts','All')) {
        # Suite do adaptador diretamente afetado; não executar gates 7A–7D.
        & (Join-Path $root 'tests/synthetic/Test-TfiSynthetic.ps1')
        Import-Module (Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1') -Force
        Import-Module (Join-Path $root 'src/adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -Force
        $all=New-7EConfig 'wave07e-contract' @(1..25|ForEach-Object {'SIM-{0:000}' -f $_}) 1 10
        $cursor='';$rows=[Collections.Generic.List[object]]::new()
        for ($poll=0;$poll -lt 50;$poll++) {
            $batch=Get-TfiSyntheticBatch -Configuration $all -Cursor $cursor -BatchSize 100
            Assert-7E ($null -eq $batch.Error) 'mixed scenarios acquisition'
            foreach ($r in $batch.Events) {$rows.Add($r)}
            if ($batch.IsComplete) {break}
            Assert-7E ($cursor -cne $batch.NextCursor) 'mixed cursor advances'
            $cursor=$batch.NextCursor
        }
        Assert-7E ($batch.IsComplete -and $rows.Count -gt 0 -and $rows.Count -le 100) 'mixed corpus complete'
        Test-7EParity $rows.ToArray() 'mixed source parity'
        $burst=Get-TfiSyntheticBatch -Configuration (New-7EConfig 'wave07e-burst' @('SIM-024') 1 100) -BatchSize 100
        Assert-7E ($null -eq $burst.Error -and $burst.Events.Count -eq 100) 'maximum source batch'
        Test-7EParity $burst.Events '100-row source parity'
        $seed=$burst.Events[0]
        $mutations=@(
            @{Field='SchemaVersion';Value='2.0'},
            @{Field='EventId';Value='bad id'},
            @{Field='EventRevision';Value=0},
            @{Field='Direction';Value='received'},
            @{Field='OccurredAtUtc';Value='2026-02-30T00:00:00Z'},
            @{Field='ObservedAtUtc';Value=$null},
            @{Field='TextStatus';Value='Unavailable'},
            @{Field='Text';Value=$null},
            @{Field='EventKind';Value='Deleted'},
            @{Field='Text';Value=('x'*16385)},
            @{Field='SourceMode';Value=1}
        )
        foreach ($m in $mutations) {
            $copy=ConvertFrom-Json -InputObject (Get-7EJson $seed)
            $copy.($m.Field)=$m.Value
            Test-7EParity @($seed,$copy,$seed) ('first invalid row and diagnostics '+$m.Field)
        }
        $copy=ConvertFrom-Json -InputObject (Get-7EJson $seed)
        $copy.PSObject.Properties.Remove('Text')
        Test-7EParity @($seed,$copy) 'missing required property'
        $copy=ConvertFrom-Json -InputObject (Get-7EJson $seed)
        $copy|Add-Member -NotePropertyName 'Unexpected' -NotePropertyValue 'not allowed'
        Test-7EParity @($seed,$copy) 'unknown property'
        $dict=[ordered]@{};foreach ($p in $seed.PSObject.Properties) {$dict.Add($p.Name,$p.Value)}
        Test-7EParity @($seed,$dict) 'dictionary fallback parity'
        $copy=ConvertFrom-Json -InputObject (Get-7EJson $seed)
        $copy.PSObject.Properties.Remove('Text')
        $copy|Add-Member -MemberType ScriptProperty -Name Text -Value {'fixture'}
        Test-7EParity @($seed,$copy) 'non-note fallback parity'
        Assert-7E (-not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -MetricRows @($seed)).IsValid) 'metric batch boundary preserved'
        Assert-7E (-not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -SourceRows @($burst.Capabilities)).IsValid) 'source batch contract boundary'
        Assert-7E (-not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -SourceRows @()).IsValid) 'empty source batch refused'
        Assert-7E (-not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -SourceRows @($burst.Events+$seed)).IsValid) '101 source rows refused'
        $timings=[Collections.Generic.List[object]]::new()
        for ($i=0;$i -le 5;$i++) {
            # Alternar ordem; primeira rodada é aquecimento. Medir validação, não aquisição.
            $modes=if ($i%2 -eq 0) {@('Scalar','Batch')} else {@('Batch','Scalar')}
            foreach ($mode in $modes) {
                $timer=[Diagnostics.Stopwatch]::StartNew()
                if ($mode -ceq 'Scalar') {
                    foreach ($event in $burst.Events) {if (-not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -Value $event).IsValid) {throw 'TFI_7E_SCALAR'}}
                } else {
                    if (-not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -SourceRows $burst.Events).IsValid) {throw 'TFI_7E_BATCH'}
                }
                $timer.Stop()
                if ($i -gt 0) {$timings.Add([pscustomobject]@{Round=$i;Mode=$mode;Rows=100;Ms=$timer.Elapsed.TotalMilliseconds})}
            }
        }
        Write-7EJson $timings.ToArray() 'validation-profile.json'
        Write-Host "TFI_7E_CONTRACTS_OK checks=$script:checks"
    }
    if ($Phase -cin @('Acquisition','All')) {
        $complete=$true
        foreach ($size in $Sizes) {
            $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $deliveries=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $samples=[Collections.Generic.List[double]]::new()
            $proc=[Diagnostics.Process]::GetCurrentProcess()
            try {
                $cpu0=$proc.TotalProcessorTime.TotalMilliseconds
                $timer=[Diagnostics.Stopwatch]::StartNew()
                $parts=0;$state='Complete'
                :partitions for ($left=$size;$left -gt 0;$left-=10000) {
                    $parts++;$count=[math]::Min($left,10000)
                    $cfg=New-7EConfig "wave07e-acq-$size-$parts" @('SIM-024') ([int]($count/100)) 100
                    $cursor='';$done=$false
                    while (-not $done) {
                        if ($timer.Elapsed.TotalSeconds -ge $BudgetSeconds) {$state='TimeBudget';break partitions}
                        $tick=[Diagnostics.Stopwatch]::StartNew()
                        $batch=Get-TfiSyntheticBatch -Configuration $cfg -Cursor $cursor -BatchSize 100
                        $samples.Add($tick.Elapsed.TotalMilliseconds)
                        if ($batch.Error -or $batch.Events.Count -ne 100 -or $cursor -ceq $batch.NextCursor) {throw 'TFI_7E_ACQUISITION_ADVANCE'}
                        foreach ($event in $batch.Events) {
                            if (-not $seen.Add($event.EventId+'|'+$event.EventRevision) -or -not $deliveries.Add($event.DeliveryId)) {throw 'TFI_7E_DUPLICATE'}
                        }
                        $cursor=$batch.NextCursor;$done=$batch.IsComplete
                    }
                }
                if ($state -ceq 'Complete' -and $seen.Count -ne $size) {throw 'TFI_7E_COUNT'}
                $sorted=@($samples|Sort-Object)
                $p50=$null;$p95=$null
                if ($sorted.Count) {$p50=$sorted[[int][math]::Ceiling(.5*$sorted.Count)-1]}
                if ($sorted.Count -ge 20) {$p95=$sorted[[int][math]::Ceiling(.95*$sorted.Count)-1]}
                $proc.Refresh()
                $result=[pscustomobject]@{Requested=$size;Revisions=$seen.Count;Deliveries=$deliveries.Count;State=$state;Partitions=$parts;Acquisitions=$samples.Count
                    P50Ms=$p50;P95Ms=$p95;WallMs=$timer.Elapsed.TotalMilliseconds;CpuMs=($proc.TotalProcessorTime.TotalMilliseconds-$cpu0)
                    PrivateBytes=$proc.PrivateMemorySize64;BudgetSeconds=$BudgetSeconds;SamplesMs=$samples.ToArray()}
                Write-7EJson $result "acquisition-$size.json"
                Write-Host ('TFI_7E_ACQUISITION_PROFILE '+(Get-7EJson ($result|Select-Object -ExcludeProperty SamplesMs -Property *)))
                if ($state -cne 'Complete') {$complete=$false;break}
            } finally {$proc.Dispose()}
        }
        if (-not $complete) {throw 'TFI_7E_ACQUISITION_BUDGET'}
        Write-Host 'TFI_7E_ACQUISITION_OK'
    }
    if ((git rev-parse HEAD) -cne $ExpectedSha -or @(git status --porcelain -uall).Count) {throw 'TFI_7E_PRESERVATION'}
    Write-Host "TFI_7E_GATE_OK phase=$Phase SHA=$ExpectedSha TREE=$ExpectedTree"
} finally {Pop-Location}
