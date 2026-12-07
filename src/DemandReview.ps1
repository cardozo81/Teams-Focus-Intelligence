# Livro privado e imutável, separado do banco. Chamadores mantêm o lease do laboratório.
function Get-TfiDemandReviewContext($Snapshot,$Profile,$Catalog,[string]$DatabaseId,[string]$Configuration,[string]$CatalogHash) {
    if ($Snapshot.Rows.Count -gt 6000) {return}
    $heads=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $parts=[Collections.Generic.List[object]]::new()
    foreach ($r in $Snapshot.Rows) {
        $key='{0}|{1}|{2}' -f $r.Channel,$r.Scope,$r.Item
        if (-not $heads.ContainsKey($key) -or $heads[$key].Revision -lt $r.Revision) {$heads[$key]=$r}
        $parts.Add(@($r.Channel,$r.Scope,$r.Item,$r.Revision,$r.Fingerprint,$r.Kind,$r.AtUtc,$r.Role,
            $r.Priority,$r.Context,$r.TextStatus,$r.Deadline,$r.Precision,$r.Parent,$r.ParentRevision,$r.ResponseSeconds,$r.Conflict,$r.Partition,$r.GroupKey))
    }
    $boundaries=@(foreach ($r in $Snapshot.Coverage) {
        [pscustomobject][ordered]@{Channel=$r.Channel;Coverage=$r.Coverage;Availability=$r.Availability;Frontier=$r.Frontier;Observations=$r.Observations}
    })
    $snapshotHash=Get-TfiOutlookHash (ConvertTo-Json -InputObject ([ordered]@{Rows=$parts.ToArray();Boundaries=$boundaries}) -Depth 6 -Compress)
    $rules=(Get-FileHash -LiteralPath (Join-Path $PSScriptRoot 'DemandIntelligence.ps1') -Algorithm SHA256).Hash.ToLowerInvariant()
    $candidates=@(foreach ($r in $Catalog.Links) {
        $source='{0}|{1}|{2}' -f $r.Source.Channel,$r.Source.Scope,$r.Source.Item
        $target='{0}|{1}|{2}' -f $r.Target.Channel,$r.Target.Scope,$r.Target.Item
        if (-not $heads.ContainsKey($source) -or -not $heads.ContainsKey($target)) {continue}
        $a=$heads[$source];$b=$heads[$target]
        if ($a.Revision -ne $r.Source.Revision -or $b.Revision -ne $r.Target.Revision -or
            $a.Fingerprint -cne $r.Source.Fingerprint -or $b.Fingerprint -cne $r.Target.Fingerprint -or
            $a.Kind -cin @('Cancelled','Deleted') -or $b.Kind -ceq 'Deleted' -or $b.Role -cnotin @('Identified','Potential')) {continue}
        $token=Get-TfiOutlookHash ((Get-TfiDemandKey $r.Source)+'|'+$r.Source.Fingerprint+'|'+
            (Get-TfiDemandKey $r.Target)+'|'+$r.Target.Fingerprint+'|'+$r.Kind)
        [pscustomobject]@{Id=$token;Source=$r.Source;Target=$r.Target;Kind=$r.Kind
            Contradicted=($a.Conflict -eq 1 -or $b.Conflict -eq 1 -or $r.Proof -ceq 'Contradictory')}
    })
    $matches=@(foreach ($g in ($candidates | Group-Object Id)) {
        $first=$g.Group[0]
        if (@($g.Group | Where-Object Contradicted).Count) {$first.Contradicted=$true}
        $first
    })
    [pscustomobject][ordered]@{Schema='TFI.Demand.ReviewContext/1.0';DatabaseId=$DatabaseId;Snapshot=$snapshotHash
        Profile=$Profile.Fingerprint;Rule=$rules;Configuration=$Configuration;Catalog=$CatalogHash;Candidates=$matches}
}
function Get-TfiDemandReviewDirectory($Store,[bool]$Create) {
    if ($Store.Closed -or [IO.Path]::GetFileName($Store.Directory) -cnotmatch '\Awave05-ai-[a-f0-9]{32}\z') {throw 'TFI_REVIEW_SCOPE'}
    & (Get-Module TFI.Persistence) {
        param($store,$make)
        if ((Get-TfiDbRoot ([IO.Path]::GetFileName($store.Directory)) $false) -ine $store.Directory) {throw 'TFI_REVIEW_DIRECTORY'}
        $path=Join-Path $store.Directory 'demand-review'
        if (-not [IO.Directory]::Exists($path)) {
            if (-not $make) {return}
            New-TfiPrivateDirectory $path
        }
        Assert-TfiPrivateAcl $path $true
        $path
    } $Store $Create
}
function Read-TfiDemandReviewRecords($Store) {
    $dir=Get-TfiDemandReviewDirectory $Store $false
    if (-not $dir) {return}
    $files=@(Get-ChildItem -LiteralPath $dir -File -Filter 'decision-*.json' | Sort-Object Name | Select-Object -First 513)
    if ($files.Count -gt 512) {throw 'TFI_REVIEW_CAPACITY'}
    $prev='0'*64;$seq=0
    foreach ($file in $files) {
        $seq++
        if ($file.Name -cne ('decision-{0:D4}.json' -f $seq) -or $file.Length -gt 8192 -or
            ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'TFI_REVIEW_CHAIN'}
        $contents=[IO.File]::ReadAllText($file.FullName,[Text.UTF8Encoding]::new($false,$true))
        $record=ConvertFrom-Json -InputObject $contents
        Assert-TfiSupervisorShape $record @('Schema','Sequence','Previous','Supersedes','DatabaseId','Configuration','Profile','Rule',
            'Catalog','Snapshot','Association','Source','Target','Kind','Decision','Reason','Reviewer','Origin','AtUtc')
        if ($record.Schema -cne 'TFI.Demand.ReviewDecision/1.0' -or $record.Sequence -ne $seq -or $record.Previous -cne $prev -or
            $record.Decision -cnotin @('Confirm','Reject','Abstain') -or $record.Origin -cnotin @('Human','SyntheticTest')) {throw 'TFI_REVIEW_CHAIN'}
        $prev=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        [pscustomobject]@{Record=$record;Hash=$prev}
    }
}
function Test-TfiCurrentDemandDecision($Record,$Context) {
    if ($null -eq $Context -or $Record.DatabaseId -cne $Context.DatabaseId -or $Record.Configuration -cne $Context.Configuration -or
        $Record.Profile -cne $Context.Profile -or $Record.Snapshot -cne $Context.Snapshot -or $Record.Rule -cne $Context.Rule -or
        $Record.Catalog -cne $Context.Catalog) {return $false}
    $candidate=@($Context.Candidates | Where-Object Id -CEQ $Record.Association)
    $candidate.Count -eq 1 -and $candidate[0].Kind -ceq $Record.Kind -and
        (Get-TfiDemandKey $candidate[0].Source) -ceq (Get-TfiDemandKey $Record.Source) -and
        (Get-TfiDemandKey $candidate[0].Target) -ceq (Get-TfiDemandKey $Record.Target) -and
        $candidate[0].Source.Fingerprint -ceq $Record.Source.Fingerprint -and $candidate[0].Target.Fingerprint -ceq $Record.Target.Fingerprint
}
function Get-TfiDemandReviewSourceIdentity($Reference) {
    if ($Reference.Channel -clike '*Agenda') {
        return ('Agenda|{0}|{1}|{2}' -f $Reference.Scope,$Reference.Item,$Reference.Revision)
    }
    Get-TfiDemandKey $Reference
}
function Save-TfiDemandReviewDecision($Store,$Context,[string]$Association,[string]$ExpectedHead,[string]$Decision,
    [string]$Reason,[string]$Reviewer,[ValidateSet('Human','SyntheticTest')][string]$Origin='Human') {
    if (-not $Store.ReadOnly -or $null -eq $Context -or $ExpectedHead -cnotmatch '\A[a-f0-9]{64}\z' -or $Association -cnotmatch '\A[a-f0-9]{64}\z' -or
        $Decision -cnotin @('Confirm','Reject','Abstain') -or $Reason -cnotin @('EvidenceSufficient','EvidenceContrary','EvidenceInsufficient','Correction') -or
        $Reviewer -cnotmatch '\A[a-z0-9][a-z0-9-]{0,31}\z') {throw 'TFI_REVIEW_OPTIONS'}
    $candidate=@($Context.Candidates | Where-Object Id -CEQ $Association)
    if ($candidate.Count -ne 1 -or ($Decision -ceq 'Confirm' -and $candidate[0].Contradicted)) {throw 'TFI_REVIEW_STALE_OR_CONFLICT'}
    $history=@(Read-TfiDemandReviewRecords $Store)
    $head=if ($history.Count) {$history[-1].Hash} else {'0'*64}
    if ($head -cne $ExpectedHead -or $history.Count -ge 512) {throw 'TFI_REVIEW_HEAD'}
    $prior=@($history | Where-Object {$_.Record.Association -ceq $Association -and $_.Record.Origin -ceq $Origin} | Select-Object -Last 1)
    if ($prior.Count -and $Reason -cne 'Correction') {throw 'TFI_REVIEW_CORRECTION_REQUIRED'}
    if (-not $prior.Count -and $Reason -ceq 'Correction') {throw 'TFI_REVIEW_CORRECTION_WITHOUT_PRIOR'}
    if ($Decision -ceq 'Confirm') {
        $sourceIdentity=Get-TfiDemandReviewSourceIdentity $candidate[0].Source
        $heads=@($history | Where-Object {$_.Record.Origin -ceq $Origin} | Group-Object {$_.Record.Association} | ForEach-Object {$_.Group[-1]})
        foreach ($other in $heads) {
            if ($other.Record.Association -cne $Association -and $other.Record.Decision -ceq 'Confirm' -and
                (Get-TfiDemandReviewSourceIdentity $other.Record.Source) -ceq $sourceIdentity -and
                (Test-TfiCurrentDemandDecision $other.Record $Context)) {throw 'TFI_REVIEW_COMPETING_CONFIRMATION'}
        }
    }
    $next=[ordered]@{Schema='TFI.Demand.ReviewDecision/1.0';Sequence=$history.Count+1;Previous=$head
        Supersedes=if ($prior.Count) {$prior[0].Hash} else {$null}
        DatabaseId=$Context.DatabaseId;Configuration=$Context.Configuration;Profile=$Context.Profile;Rule=$Context.Rule
        Catalog=$Context.Catalog;Snapshot=$Context.Snapshot;Association=$Association;Source=$candidate[0].Source;Target=$candidate[0].Target
        Kind=$candidate[0].Kind;Decision=$Decision;Reason=$Reason;Reviewer=$Reviewer;Origin=$Origin;AtUtc=[datetime]::UtcNow.ToString('o')}
    $dir=Get-TfiDemandReviewDirectory $Store $true
    $target=Join-Path $dir ('decision-{0:D4}.json' -f $next.Sequence)
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $next -Depth 7 -Compress))
    Write-TfiOperationalImmutable $target $bytes
    $actual=(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -cne (Get-TfiOperationalHash $bytes)) {throw 'TFI_REVIEW_PUBLISH_COLLISION'}
    [pscustomobject]@{Sequence=$next.Sequence;Hash=$actual;Decision=$Decision;Origin=$Origin}
}
function Get-TfiDemandReviewSummary($Records,$Context) {
    $current=@($Records | Where-Object {$_.Record.Origin -ceq 'Human'} | Group-Object {$_.Record.Association} | ForEach-Object {$_.Group[-1].Record})
    $active=@($current | Where-Object {Test-TfiCurrentDemandDecision $_ $Context})
    [pscustomobject]@{State=if ($current.Count) {'Observed'} else {'Pending'};Current=$active.Count;Stale=$current.Count-$active.Count
        Confirmed=@($active | Where-Object Decision -CEQ 'Confirm').Count;Rejected=@($active | Where-Object Decision -CEQ 'Reject').Count
        Abstained=@($active | Where-Object Decision -CEQ 'Abstain').Count}
}
