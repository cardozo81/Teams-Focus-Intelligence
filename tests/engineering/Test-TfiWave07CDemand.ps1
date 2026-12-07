# Contrastes separados da fixture operacional. Dados mínimos, sem observações de origem reais.
function New-7CRow([string]$Channel,[string]$Item,[string]$Role,[string]$At,[int]$Revision=1,[string]$Kind='Created') {
    [pscustomobject]@{Channel=$Channel;Scope='lab';Item=$Item;Revision=$Revision;Fingerprint=(Get-TfiOutlookHash "$Channel|$Item|$Revision");Kind=$Kind;AtUtc=$At
        Role=$Role;Priority='P2';Context='Group';TextStatus='Known';Deadline=$null;Precision='None';Parent=$null;ParentRevision=$null
        ResponseSeconds=$null;Conflict=0;Partition='fixture';GroupKey='synthetic-group'}
}
function New-7CRef($Row) {
    [pscustomobject]@{Channel=$Row.Channel;Scope=$Row.Scope;Item=$Row.Item;Revision=$Row.Revision;Fingerprint=$Row.Fingerprint}
}
function New-7CLink($From,$To,[string]$Kind,[string]$Proof='Explicit') {
    [pscustomobject]@{Source=(New-7CRef $From);Target=(New-7CRef $To);Kind=$Kind;Proof=$Proof}
}
function Invoke-7CDemandContrasts($Profile) {
    $at=[datetimeoffset]::Parse('2026-12-06T03:00:00Z').UtcDateTime
    $open='2026-12-02T12:00:00Z';$later='2026-12-02T12:01:00Z'
    $a=New-7CRow 'OutlookEmail' 'same-id' 'Identified' $open
    $b=New-7CRow 'TeamsMessage' 'same-id' 'Identified' $open
    $c=New-7CRow 'OutlookEmail' 'potential' 'Potential' $open
    $reply=New-7CRow 'OutlookEmail' 'reply' 'None' $later
    $reply.Parent=$a.Item;$reply.ParentRevision=1;$reply.ResponseSeconds=60
    $resolution=New-7CRow 'TeamsMessage' 'resolution' 'None' $later
    $edit=New-7CRow 'OutlookEmail' 'same-id' 'Identified' $later 2 'Edited'
    $edit.Deadline='05/12/2026';$edit.Precision='Date'
    $calA=New-7CRow 'TeamsAgenda' 'occurrence' 'None' $later
    $calB=New-7CRow 'OutlookAgenda' 'occurrence' 'None' $later
    $heads=@($a,$b,$c,$reply,$resolution,$edit,$calA,$calB)
    $coverage=@(foreach ($channel in @('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')) {
        [pscustomobject]@{Channel=$channel;Availability='Available';Coverage='Unknown';Frontier=8;Observations=8}
    })
    $snap=[pscustomobject]@{Rows=$heads;Coverage=$coverage}
    $empty=[pscustomobject]@{Schema='TFI.Demand.SyntheticEvidence/1.0';Topics=@();Links=@()}
    $without=New-TfiDemandProjection $snap $Profile $empty $null $null $at
    Assert-7C ($without.Entities.Count -eq 3) 'mesmo identificador e dia em canais diferentes não fundem solicitações'
    $response=@($without.Entities | Where-Object Response)
    Assert-7C ($response.Count -eq 1 -and $response[0].ResponseSeconds[0] -eq 60 -and -not $response[0].Completion) 'resposta com revisão pai e latência não prova conclusão'
    Assert-7C ($response[0].Changed -and $response[0].DeadlineElapsed -and $response[0].FollowUp) 'edição e prazo civil no limite de meia-noite'
    $before=New-TfiDemandProjection $snap $Profile $empty $null $null ($at.AddSeconds(-1))
    Assert-7C (-not @($before.Entities | Where-Object DeadlineElapsed).Count) 'prazo de data permanece aberto antes do início do dia seguinte'
    Assert-7C (@($without.Entities | Where-Object Phase -CEQ 'Potential').Count -eq 1) 'sinal legado entra como demanda potencial'
    $merge=New-7CLink $b $a 'SameWork'
    $complete=New-7CLink $resolution $a 'Completion'
    $ev=[pscustomobject]@{Schema=$empty.Schema;Topics=@([pscustomobject]@{Ref=(New-7CRef $b);Topic='Coordination'})
        Links=@($merge,$complete,(New-7CLink $calA $a 'Association'),(New-7CLink $calB $a 'Association'))}
    $one=New-TfiDemandProjection $snap $Profile (ConvertTo-TfiDemandEvidence $ev) $null $null $at
    $joined=@($one.Entities | Where-Object {$_.Channels.Count -eq 2})
    Assert-7C ($one.Entities.Count -eq 2 -and $joined.Count -eq 1) 'relação explícita funde apenas a duplicata de trabalho'
    Assert-7C ($joined[0].Completion -and -not $joined[0].FollowUp -and $joined[0].Phase -ceq 'CompletedEvidence') 'conclusão explícita independente da resposta'
    Assert-7C ($joined[0].LinkedOccurrences -eq 1 -and $joined[0].Evidence.Count -eq 4) 'agenda compartilhada conserva duas representações e uma ocorrência'
    Assert-7C (@($one.Topics | Where-Object Topic -CEQ 'Coordination').Count -eq 1) 'tema Teams exige referência com fingerprint'
    $ev.Links=@($merge,(New-7CLink $a $b 'SameWork'))
    $cycle=New-TfiDemandProjection $snap $Profile $ev $null $null $at
    Assert-7C ($cycle.Entities.Count -eq 3 -and @($cycle.Review | Where-Object State -CEQ 'Multiple').Count -eq 2) 'ciclo de identidade requer revisão'
    $ev.Links=@($complete,(New-7CLink $calB $c 'Association' 'Contextual'))
    $plainCandidate=New-TfiDemandProjection $snap $Profile $ev $null $null $at
    Assert-7C (@($plainCandidate.Review | Where-Object State -CEQ 'Candidate').Count -eq 1) 'associação contextual isolada permanece candidata'
    $ev.Links=@($complete,(New-7CLink $resolution $a 'Completion' 'Contradictory'),(New-7CLink $calB $c 'Association' 'Contextual'),
        (New-7CLink $calB $b 'Association' 'Contextual'))
    $disputed=New-TfiDemandProjection $snap $Profile $ev $null $null $at
    Assert-7C (-not @($disputed.Entities | Where-Object Completion).Count -and
        @($disputed.Review | Where-Object State -CEQ 'Contradictory').Count -eq 2 -and
        @($disputed.Review | Where-Object State -CEQ 'Multiple').Count -eq 2) 'contradição impede conclusão e alternativas ficam explícitas'
    $missing=New-7CRow 'OutlookEmail' 'not-observed' 'Identified' $open
    $ev.Links=@((New-7CLink $calA $missing 'Association'))
    $ev.Topics[0].Ref.Fingerprint='0'*64
    $unverified=New-TfiDemandProjection $snap $Profile $ev $null $null $at
    Assert-7C (@($unverified.Review | Where-Object State -CEQ 'NoEvidence').Count -eq 1 -and
        -not @($unverified.Topics | Where-Object Topic -CEQ 'Coordination').Count) 'alvo ausente e hash temático trocado não recebem evidência'
    $deleted=New-7CRow 'OutlookEmail' 'same-id' 'None' $later 3 'Deleted'
    $snap.Rows=$heads+@($deleted)
    $deletedView=New-TfiDemandProjection $snap $Profile $empty $null $null $at
    Assert-7C (@($deletedView.Entities | Where-Object {$_.Response -and $_.Phase -ceq 'Inconclusive' -and $_.Changed}).Count -eq 1) 'exclusão preserva histórico e deixa situação inconclusiva'
    $raw=Read-TfiSyntheticFixture 'config/demand.synthetic.v1.json'
    $raw.WindowDays=0
    $invalid=$false
    try {$null=ConvertTo-TfiDemandProfile $raw} catch {$invalid=$true}
    Assert-7C $invalid 'autoridade nativa recusa janela inválida'
    $tooMany=[pscustomobject]@{Rows=[object[]]::new(6001);Coverage=$coverage}
    $limited=New-TfiDemandProjection $tooMany $Profile $empty $null $null $at
    Assert-7C ($limited.State -ceq 'Capacity' -and $limited.Entities.Count -eq 0) 'capacidade recusa o snapshot completo sem amostragem'
}
function Measure-7CDemandNative($Profile) {
    $at=[datetimeoffset]::Parse('2026-12-07T03:00:00Z').UtcDateTime
    $coverage=@([pscustomobject]@{Channel='TeamsMessage';Availability='Available';Coverage='Unknown';Frontier=6000;Observations=6000})
    foreach ($size in @(600,3000,6000)) {
        $rows=[Collections.Generic.List[object]]::new()
        $links=[Collections.Generic.List[object]]::new()
        for ($i=0;$i -lt $size/3;$i++) {
            $a=New-7CRow 'TeamsMessage' ('a-'+$i) 'Identified' '2026-12-01T12:00:00Z'
            $b=New-7CRow 'TeamsMessage' ('a-'+$i) 'Identified' '2026-12-02T12:00:00Z' 2 'Edited'
            $c=New-7CRow 'OutlookEmail' ('b-'+$i) 'Identified' '2026-12-03T12:00:00Z'
            $rows.Add($a);$rows.Add($b);$rows.Add($c)
            if ($i -lt 256) {$links.Add((New-7CLink $c $b 'SameWork'))}
        }
        $data=[pscustomobject]@{Rows=$rows;Coverage=$coverage}
        $e=[pscustomobject]@{Topics=@();Links=$links.ToArray()}
        $expected=2*($size/3)-$links.Count
        $null=New-TfiDemandProjection $data $Profile $e $null $null $at
        $proc=[Diagnostics.Process]::GetCurrentProcess()
        try {
            $cpu0=$proc.TotalProcessorTime.TotalMilliseconds
            $peak=0
            $samples=@(for ($j=0;$j -lt 5;$j++) {
                $watch=[Diagnostics.Stopwatch]::StartNew()
                $last=New-TfiDemandProjection $data $Profile $e $null $null $at
                $watch.Stop()
                if ($last.State -cne 'Available' -or $last.Entities.Count -ne $expected) {throw 'TFI_7C_BENCH_EQUIVALENCE'}
                $proc.Refresh()
                $peak=[math]::Max($peak,$proc.PrivateMemorySize64)
                $watch.Elapsed.TotalMilliseconds
            })
            $cpu=$proc.TotalProcessorTime.TotalMilliseconds-$cpu0
        } finally {$proc.Dispose()}
        $sorted=@($samples | Sort-Object)
        [pscustomobject]@{Rows=$size;Entities=$expected;Links=$links.Count;Warmups=1;Rounds=$samples.Count
            P50Ms=[math]::Round($sorted[2],2);P95Ms=[math]::Round($sorted[-1],2);CpuMs=[math]::Round($cpu,2);SampledProcessPrivateBytes=$peak}
    }
}
