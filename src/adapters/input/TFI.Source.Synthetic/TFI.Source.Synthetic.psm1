Set-StrictMode -Version Latest

$script:syntheticCatalogText=$null
$script:syntheticCatalogSnapshot=$null

function Read-TfiSyntheticText {
    param([string]$Path)
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -gt 65536) { throw 'Limite de catálogo/configuração.' }
    $s = [Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    if ($s.Length -eq 0 -or $s[0] -eq [char]0xFEFF) { throw 'Codificação inválida.' }
    return $s
}
function ConvertFrom-TfiSyntheticText([string]$s) {
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
        return (ConvertFrom-Json -InputObject $s -DateKind String -ErrorAction Stop)
    }
    return (ConvertFrom-Json -InputObject $s -ErrorAction Stop)
}
function Read-TfiSyntheticJson([string]$Path) {
    ConvertFrom-TfiSyntheticText (Read-TfiSyntheticText $Path)
}
function Get-TfiSyntheticHash {
    param([string]$Value)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Value))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
# Uma leitura estrita por abertura; cache privado apenas de texto integral idêntico.
# O hash e o catálogo representam exatamente a mesma leitura. Nunca devolver cache
# anterior quando a leitura ou a desserialização atual falhar.
function Get-TfiSyntheticCatalogSnapshot([string]$Path) {
    $text=Read-TfiSyntheticText $Path
    if ($null -ne $script:syntheticCatalogSnapshot -and
        [string]::Equals($text,$script:syntheticCatalogText,[StringComparison]::Ordinal)) {
        return $script:syntheticCatalogSnapshot
    }
    $parsed=ConvertFrom-TfiSyntheticText $text
    $snapshot=[pscustomobject]@{Catalog=$parsed;Hash=(Get-TfiSyntheticHash $text);Text=$text}
    $script:syntheticCatalogText=$text
    $script:syntheticCatalogSnapshot=$snapshot
    return $snapshot
}
function Get-TfiSyntheticField {
    param($Step,[string]$Name,$Default)
    $p = $Step.PSObject.Properties[$Name]
    if ($null -ne $p) { return $p.Value }
    return $Default
}
function Test-TfiSyntheticInt {
    param($Value,[long]$Min,[long]$Max)
    return (($Value -is [int] -or $Value -is [long]) -and $Value -ge $Min -and $Value -le $Max)
}
function New-TfiSyntheticFailure {
    param([string]$Code,[string]$Path)
    return [pscustomobject]@{
        State = 'Error'; Capabilities = $null; Events = @(); NextCursor = $null; IsComplete = $false
        Error = [pscustomobject]@{ SchemaVersion='1.0'; Code=$Code; Path=$Path; Message='Não foi possível processar a solicitação sintética.' }
    }
}
function Get-TfiSyntheticBatch {
    [CmdletBinding()]
    param($Configuration, $Cursor = '', $BatchSize = 100)
    $ErrorActionPreference = 'Stop'
    try {
        $root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../..'))
        Import-Module (Join-Path $root 'src/modules/TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        $catalogPath=Join-Path $root 'synthetic-data/scenarios/catalog.v1.json'
        $catalogSnapshot=Get-TfiSyntheticCatalogSnapshot $catalogPath
        $catalog=$catalogSnapshot.Catalog
        if (-not $PSBoundParameters.ContainsKey('Configuration')) {
            $Configuration = Read-TfiSyntheticJson (Join-Path $root 'config/synthetic.example.json')
        }
        $code = 'TFI_SYN_CONFIG'
        $fields = @('CatalogVersion','InstanceId','Seed','StartUtc','IntervalSeconds','Cycles','BurstCount','ScenarioIds')
        if ($Configuration -isnot [pscustomobject]) { return (New-TfiSyntheticFailure $code '$.Configuration') }
        $names = @($Configuration.PSObject.Properties.Name)
        if ($names.Count -ne $fields.Count -or @($fields | Where-Object { $_ -cnotin $names }).Count -ne 0) {
            return (New-TfiSyntheticFailure $code '$.Configuration')
        }
        $c = $Configuration
        if ($c.CatalogVersion -isnot [string] -or $c.CatalogVersion -cne $catalog.Version -or
            $c.InstanceId -isnot [string] -or $c.InstanceId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or
            -not (Test-TfiSyntheticInt $c.Seed 0 2147483647) -or
            -not (Test-TfiSyntheticInt $c.IntervalSeconds 1 3600) -or
            -not (Test-TfiSyntheticInt $c.Cycles 1 100) -or
            -not (Test-TfiSyntheticInt $c.BurstCount 1 100) -or
            $c.StartUtc -isnot [string] -or $c.StartUtc -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z' -or
            $c.ScenarioIds -isnot [array] -or $c.ScenarioIds.Count -lt 1 -or $c.ScenarioIds.Count -gt 100) {
            return (New-TfiSyntheticFailure $code '$.Configuration')
        }
        $start = [datetimeoffset]::MinValue
        if (-not [datetimeoffset]::TryParseExact($c.StartUtc,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$start) -or $start.Year -lt 2000 -or $start.Year -gt 2090) {
            return (New-TfiSyntheticFailure $code '$.Configuration.StartUtc')
        }
        if (-not (Test-TfiSyntheticInt $BatchSize 1 100)) { return (New-TfiSyntheticFailure 'TFI_SYN_BATCH' '$.BatchSize') }
        $selected = [Collections.Generic.List[object]]::new()
        $perCycle = 0
        foreach ($id in $c.ScenarioIds) {
            if ($id -isnot [string]) { return (New-TfiSyntheticFailure $code '$.Configuration.ScenarioIds') }
            $matches = @($catalog.Scenarios | Where-Object { $_.Id -ceq $id })
            if ($matches.Count -ne 1) { return (New-TfiSyntheticFailure $code '$.Configuration.ScenarioIds') }
            $span = 0
            foreach ($step in $matches[0].Steps) {
                if ((Get-TfiSyntheticField $step 'Action' 'Event') -ceq 'Burst') { $span += $c.BurstCount }
                else { $span++ }
            }
            $selected.Add([pscustomobject]@{Steps=$matches[0].Steps; Span=$span})
            $perCycle += $span
        }
        $total = $perCycle * $c.Cycles
        if ($total -gt 10000) { return (New-TfiSyntheticFailure 'TFI_SYN_VOLUME' '$.Configuration') }
        $catalogHash = $catalogSnapshot.Hash
        $fingerprint = Get-TfiSyntheticHash (@('0.1.0',$catalogHash,$c.InstanceId,$c.Seed,$c.StartUtc,$c.IntervalSeconds,$c.Cycles,$c.BurstCount,($c.ScenarioIds -join ',')) -join '|')
        $offset = 0
        if ($Cursor -isnot [string]) { return (New-TfiSyntheticFailure 'TFI_SYN_CURSOR' '$.Cursor') }
        if ($Cursor -cne '') {
            if ($Cursor -cnotmatch '\A([a-f0-9]{64}):([0-9]{1,5})\z' -or $Matches[1] -cne $fingerprint) { return (New-TfiSyntheticFailure 'TFI_SYN_CURSOR' '$.Cursor') }
            $offset = [int]$Matches[2]
            if ($offset -gt $total) { return (New-TfiSyntheticFailure 'TFI_SYN_CURSOR' '$.Cursor') }
        }
        # O cursor é interno à fonte: saltar ciclos e cenários completos sem reconstituir o prefixo.
        $sequence = [Collections.Generic.List[object]]::new()
        $firstCycle = [int][Math]::Floor($offset / $perCycle)
        $group = $firstCycle * $selected.Count
        $position = $firstCycle * $perCycle
        $limit = [Math]::Min($total,$offset+$BatchSize)
        $culture = [Globalization.CultureInfo]::InvariantCulture
        $format = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        for ($cycle = $firstCycle; $cycle -lt $c.Cycles -and $position -lt $limit; $cycle++) {
            foreach ($scenario in $selected) {
                if ($position -ge $limit) { break }
                $group++
                if ($position + $scenario.Span -le $offset) {
                    $position += $scenario.Span
                    continue
                }
                $last = $null
                $groupTime = $start.AddSeconds($position * $c.IntervalSeconds)
                foreach ($step in $scenario.Steps) {
                    if ($position -ge $limit) { break }
                    $action = Get-TfiSyntheticField $step 'Action' 'Event'
                    if ($action -cin @('Outage','Repeat')) {
                        if ($position -ge $offset) {
                            if ($action -ceq 'Outage') { $sequence.Add($null) }
                            else { $sequence.Add($last) }
                        }
                        $position++
                        continue
                    }
                    $count = 1
                    if ($action -ceq 'Burst') { $count = $c.BurstCount }
                    $stepPlan=$null
                    for ($b = 0; $b -lt $count -and $position -lt $limit; $b++) {
                        $n = $position
                        $position++
                        # Só o último evento pode ser referenciado pelo próximo passo Repeat.
                        if ($position -lt $offset -and $b -lt $count-1) { continue }
                        # Só preparar depois do salto de prefixo. Uma rajada compartilha
                        # relógio e campos literais, mas cada evento/entrega continua único.
                        if ($null -eq $stepPlan) {
                            $observed = if ($action -ceq 'Burst') {$groupTime} else {$start.AddSeconds($n * $c.IntervalSeconds)}
                            $occurred = $observed.AddSeconds([int](Get-TfiSyntheticField $step 'OccurredDelta' 0) * $c.IntervalSeconds).UtcDateTime.ToString($format,$culture)
                            if (Get-TfiSyntheticField $step 'UnknownTime' $false) { $occurred = $null }
                            $stepPlan=[pscustomobject]@{
                                KeyProperty=$step.PSObject.Properties['Key']
                                Revision=[int](Get-TfiSyntheticField $step 'Revision' 1)
                                Occurred=$occurred;Observed=$observed.UtcDateTime.ToString($format,$culture)
                                Direction=(Get-TfiSyntheticField $step 'Direction' 'Received')
                                ConversationKind=(Get-TfiSyntheticField $step 'ConversationKind' 'Direct')
                                EventKind=(Get-TfiSyntheticField $step 'EventKind' 'Created')
                                FormalMention=(Get-TfiSyntheticField $step 'FormalMention' 'No')
                                TextStatus=(Get-TfiSyntheticField $step 'TextStatus' 'Known')
                                Text=(Get-TfiSyntheticField $step 'Text' $null)
                            }
                        }
                        $key = if ($null -ne $stepPlan.KeyProperty) {$stepPlan.KeyProperty.Value} else {'n'+$n}
                        $event = [pscustomobject]@{
                            SchemaVersion='1.0'; CommunicationChannel='Teams'; SourceMode='Synthetic'
                            InstanceId=$c.InstanceId; SourceAdapterId='Synthetic'; SourceAdapterVersion='0.1.0'; ClientSurface='Synthetic'
                            EventId=('e-' + $fingerprint + '-' + $group + '-' + $key)
                            EventRevision=$stepPlan.Revision
                            DeliveryId=('d-' + $fingerprint + '-' + $n)
                            OccurredAtUtc=$stepPlan.Occurred; ObservedAtUtc=$stepPlan.Observed
                            Direction=$stepPlan.Direction
                            ConversationKind=$stepPlan.ConversationKind
                            ConversationId=('c-' + $fingerprint + '-' + $group)
                            EventKind=$stepPlan.EventKind
                            FormalMention=$stepPlan.FormalMention
                            TextStatus=$stepPlan.TextStatus
                            Text=$stepPlan.Text
                        }
                        if ($n -ge $offset) { $sequence.Add($event) }
                        $last = $event
                    }
                }
            }
        }
        $events = [Collections.Generic.List[object]]::new()
        $availability = 'Available'
        $state = 'Available'
        $i = $offset
        while ($i -lt ($offset+$sequence.Count) -and $events.Count -lt $BatchSize) {
            $event = $sequence[$i-$offset]
            if ($null -eq $event) {
                if ($events.Count -eq 0) { $i++; $availability='Unavailable'; $state='Unavailable' }
                break
            }
            $events.Add($event)
            $i++
        }
        # Validar o lote integral antes de expor eventos/cursor; sem cache entre chamadas.
        if ($events.Count -gt 0 -and -not (TFI.Contracts\Test-TfiContract -Contract SourceEvent -SourceRows ($events.ToArray())).IsValid) {
            return (New-TfiSyntheticFailure 'TFI_SYN_CONTRACT' '$.Events')
        }
        $complete = ($i -eq $total)
        if ($complete -and $state -ceq 'Available') { $state = 'Completed' }
        $coverage = 'Known'
        if ($availability -ceq 'Unavailable') { $coverage='Unavailable' }
        $cap = [pscustomobject]@{
            SchemaVersion='1.0'; CommunicationChannel='Teams'; SourceMode='Synthetic'
            InstanceId=$c.InstanceId; SourceAdapterId='Synthetic'; SourceAdapterVersion='0.1.0'; ClientSurface='Synthetic'
            Availability=$availability; ObservableEventKinds=@('Created','Edited','Deleted')
            SupportedFields=@('Text','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','FormalMention','EventId','EventRevision','DeliveryId','EventKind','TextStatus')
            SupportsResume=$true; ReadOnly=$true; RequiresAuthorization=$false; CoverageStatus=$coverage; LimitationCodes=@('SyntheticOnly')
        }
        if (-not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -Value $cap).IsValid) { return (New-TfiSyntheticFailure 'TFI_SYN_CONTRACT' '$.Capabilities') }
        if (-not [string]::Equals($catalogSnapshot.Text,(Read-TfiSyntheticText $catalogPath),[StringComparison]::Ordinal)) {
            return (New-TfiSyntheticFailure 'TFI_SYN_INTERNAL' '$')
        }
        return [pscustomobject]@{ State=$state; Capabilities=$cap; Events=$events.ToArray(); NextCursor=($fingerprint + ':' + $i); IsComplete=$complete; Error=$null }
    }
    catch {
        return (New-TfiSyntheticFailure 'TFI_SYN_INTERNAL' '$')
    }
}
Export-ModuleMember -Function Get-TfiSyntheticBatch
