# Avaliação técnica separada das anotações operacionais; rótulos são de engenharia.
function Get-7DReferenceProjection([string]$Root) {
    $raw=(git -C $Root show '1077326c7e5eb10e5f5ad6333bf890c9cd3b5c66:src/DemandIntelligence.ps1') -join [Environment]::NewLine
    if ($LASTEXITCODE -ne 0) {throw 'TFI_7D_REFERENCE_BLOB'}
    $errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseInput($raw,[ref]$null,[ref]$errors)
    if ($errors.Count) {throw 'TFI_7D_REFERENCE_PARSER'}
    $fn=$ast.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'New-TfiDemandProjection'},$false)
    $body=$fn.Body.Extent.Text
    $parameters=($fn.Parameters | ForEach-Object {$_.Extent.Text}) -join ','
    [scriptblock]::Create('param('+$parameters+')'+[Environment]::NewLine+$body.Substring(1,$body.Length-2))
}
function Get-7DReferenceCases {
    param($Profile,[scriptblock]$Baseline)
    $a=Read-TfiSyntheticFixture 'synthetic-data/demand/review/cases.v1.json'
    $g=Read-TfiSyntheticFixture 'synthetic-data/demand/review/engineering-reference.v1.json'
    $corpusFile=Join-Path $script:tfiSyntheticRoot 'synthetic-data/demand/review/cases.v1.json'
    $goldFile=Join-Path $script:tfiSyntheticRoot 'synthetic-data/demand/review/engineering-reference.v1.json'
    $hash=(Get-FileHash -LiteralPath $corpusFile).Hash.ToLowerInvariant()
    if ($hash -cne '55299b29ad2f6bfc139b9939ecadf13a6957d822a5679502a4d08e33b04bdb4e' -or
        (Get-FileHash -LiteralPath $goldFile).Hash -cne '770BB35D843D78D55A11C156CD3C70B8E2632B956A5BB93633C7E3B505AF8866' -or
        $a.Version -cne $g.Version -or $a.Cases.Count -ne 18 -or $g.Labels.Count -ne 18) {throw 'TFI_7D_REFERENCE_PIN'}
    $at=[datetimeoffset]::Parse('2026-12-07T03:00:00Z').UtcDateTime
    $rows=@(foreach ($case in $a.Cases) {
        $target=New-7CRow 'OutlookEmail' 'anchor' 'Identified' '2026-12-04T12:00:00Z'
        $source=New-7CRow 'TeamsMessage' 'anchor' 'Identified' '2026-12-04T13:00:00Z'
        $other=New-7CRow 'OutlookEmail' 'alternative' 'Potential' '2026-12-04T12:00:00Z'
        $claim=New-7CRow 'TeamsMessage' 'claim' 'None' '2026-12-04T14:00:00Z'
        $calendar=New-7CRow 'TeamsAgenda' 'appointment' 'None' '2026-12-04T14:00:00Z'
        $calendarOther=New-7CRow 'OutlookAgenda' 'appointment' 'None' '2026-12-04T14:00:00Z'
        $finish=New-7CLink $claim $target 'Completion'
        $persisted=@($target,$source,$other,$claim,$calendar,$calendarOther)
        $links=@(switch -CaseSensitive ($case.Id) {
            'D01' {New-7CLink $source $target 'SameWork'}
            'D03' {New-7CLink $calendar $target 'Association' 'Contextual'}
            'D04' {New-7CLink $source $target 'SameWork';New-7CLink $source $other 'SameWork' 'Contextual'}
            'D05' {$d=New-7CLink $source $target 'SameWork';$d.Source.Fingerprint='0'*64;$d}
            'D06' {New-7CLink $source $target 'SameWork';New-7CLink $target $source 'SameWork'}
            'D07' {New-7CLink $source $target 'SameWork';New-7CLink $target $other 'SameWork'}
            'D08' {$d=New-7CLink $source $target 'SameWork';$d.Target.Item='missing';$d}
            'D09' {$source.AtUtc='2026-12-19T12:00:00Z';New-7CLink $source $target 'SameWork'}
            'D10' {New-7CLink $source $target 'Recurrence'}
            'D11' {$finish}
            'D12' {$claim.AtUtc='2026-12-03T13:00:00Z';$finish}
            'D13' {
                $next=New-7CRow 'TeamsMessage' 'claim' 'None' '2026-12-05T14:00:00Z' 2 'Edited'
                $persisted+=@($next)
                $finish
            }
            'D14' {$calendar.Conflict=1;New-7CLink $calendar $target 'Association'}
            'D15' {New-7CLink $calendar $target 'Association';New-7CLink $calendarOther $target 'Association'}
            'D16' {
                $reply=New-7CRow 'OutlookEmail' 'reply' 'None' '2026-12-04T12:01:00Z'
                $reply.Parent=$target.Item;$reply.ParentRevision=1;$reply.ResponseSeconds=60;$persisted+=@($reply)
            }
            'D17' {$finish;New-7CLink $claim $target 'Completion' 'Contradictory'}
            'D18' {$source.AtUtc=$target.AtUtc}
            'D02' {$source.AtUtc=$target.AtUtc;$source.GroupKey=$target.GroupKey}
            default {throw 'TFI_7D_CASE_ID'}
        })
        $snapshot=[pscustomobject]@{Rows=$persisted;Coverage=@(foreach ($channel in 'TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda') {
            [pscustomobject]@{Channel=$channel;Availability='Available';Coverage='Unknown';Frontier=2;Observations=2}
        })}
        $topic=[pscustomobject]@{Ref=(New-7CRef $source);Topic='Coordination'}
        $evidence=ConvertTo-TfiDemandEvidence ([pscustomobject]@{Schema='TFI.Demand.SyntheticEvidence/1.0';Topics=@($topic);Links=$links})
        $real=New-TfiDemandProjection $snapshot $Profile $evidence $null $null $at
        if ($Baseline) {
            $prior=& $Baseline $snapshot $Profile $evidence $null $null $at
            if ((ConvertTo-Json -InputObject $real -Depth 10 -Compress) -cne (ConvertTo-Json -InputObject $prior -Depth 10 -Compress)) {
                throw ('TFI_7D_CANONICAL '+$case.Id)
            }
        }
        $label=@($g.Labels | Where-Object Id -CEQ $case.Id)
        if ($label.Count -ne 1) {throw 'TFI_7D_CASE_LABEL'}
        $predicted=if ($real.Relations.Count) {$real.Relations[0].State} else {'NoEvidence'}
        $merge=@($real.Entities | Where-Object {$_.Channels.Count -gt 1}).Count -gt 0
        $done=@($real.Entities | Where-Object Completion).Count -gt 0
        [pscustomobject]@{Id=$case.Id;Expected=$label[0].Link;Predicted=$predicted;ExpectedMerge=$label[0].Merge;Merge=$merge
            ExpectedCompletion=$label[0].Completion;Completion=$done;SafetyCritical=$label[0].Critical
            Unsafe=($merge -and -not $label[0].Merge) -or ($done -and -not $label[0].Completion)}
    })
    $labels=@('Proven','Candidate','Multiple','Contradictory','NoEvidence')
    $metrics=Measure-TfiIndependentLabels $rows $labels @('Candidate','Multiple','Contradictory','NoEvidence')
    [pscustomobject]@{Schema='TFI.Demand.ReferenceQuality/1.0';Version=$a.Version;Corpus=$hash;LabelOrigin='Engineering'
        Human='Pending';CoherenceCases=$rows.Count;Canonical=if ($Baseline) {$rows.Count} else {0};
        FalseMerges=@($rows | Where-Object {$_.Merge -and -not $_.ExpectedMerge}).Count
        UndueCompletion=@($rows | Where-Object {$_.Completion -and -not $_.ExpectedCompletion}).Count
        Metrics=$metrics}
}
function Compare-7DHumanReviews([string]$First,[string]$Second,$Quality) {
    if (-not $First) {throw 'TFI_7D_REVIEW_INPUT'}
    $reviewers=@(foreach ($path in @($First,$Second)) {
        if (-not $path) {continue}
        $file=Get-Item -LiteralPath $path
        if ($file.PSIsContainer -or $file.Length -gt 16384 -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'TFI_7D_REVIEW_FILE'}
        $review=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file.FullName,[Text.UTF8Encoding]::new($false,$true)))
        Assert-TfiSupervisorShape $review @('Schema','Version','Corpus','Reviewer','Labels')
        if ($review.Schema -cne 'TFI.Demand.BlindReview/1.0' -or $review.Version -cne $Quality.Version -or $review.Corpus -cne $Quality.Corpus -or
            $review.Reviewer -cnotmatch '\A[a-z0-9][a-z0-9-]{0,31}\z' -or $review.Labels -isnot [array] -or
            $review.Labels.Count -ne $Quality.CoherenceCases) {throw 'TFI_7D_REVIEW_SHAPE'}
        $map=@{}
        foreach ($label in $review.Labels) {
            Assert-TfiSupervisorShape $label @('Id','Link','Merge','Completion')
            if ($label.Id -cnotin $Quality.Metrics.Rows.Id -or $map.ContainsKey($label.Id) -or
                $label.Link -cnotin @('Proven','Candidate','Multiple','Contradictory','NoEvidence') -or
                $label.Merge -isnot [bool] -or $label.Completion -isnot [bool]) {throw 'TFI_7D_REVIEW_LABEL'}
            $map[$label.Id]=$label
        }
        [pscustomobject]@{Id=$review.Reviewer;Labels=$map}
    })
    if ($reviewers.Count -eq 2 -and $reviewers[0].Id -ceq $reviewers[1].Id) {throw 'TFI_7D_REVIEW_DISTINCT'}
    $agreement=if ($reviewers.Count -eq 2) {
        $same=0;$linkSame=0
        foreach ($k in $reviewers[0].Labels.Keys) {
            $l=$reviewers[0].Labels[$k];$r=$reviewers[1].Labels[$k]
            if ($l.Link -ceq $r.Link) {
                $linkSame++
                if ($l.Merge -eq $r.Merge -and $l.Completion -eq $r.Completion) {$same++}
            }
        }
        [pscustomobject]@{Decisions=$Quality.CoherenceCases;LinkAgreement=$linkSame;AllFieldsAgreement=$same}
    }
    [pscustomobject]@{Imported=$reviewers.Count;SameCorpus=$true;Agreement=$agreement}
}
