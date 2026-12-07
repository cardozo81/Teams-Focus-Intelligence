# Contrastes da trilha de decisão sobre o laboratório contínuo, com origem SyntheticTest.
function Invoke-7DReviewGovernance($Recovery,$Profile) {
    $lab=$Recovery.ControlLab
    $binding=Read-TfiOperationalBinding $lab
    $bundle=Read-TfiRegisteredBundle $binding.Fingerprint
    $settings=ConvertTo-TfiMultichannelSettings $bundle.Value.Configuration $bundle.Value.PromptCatalog
    $store=Open-TfiPersistence -Name $lab -ReadOnly -Multichannel -OutlookSemantic -Calendar -Ai -ExpectedDatabaseId $binding.DatabaseId
    try {
        $snapshot=Read-TfiDemandSnapshot $store $settings
        $pair=@($snapshot.Rows | Where-Object {$_.Channel -ceq 'OutlookEmail' -and $_.Role -ceq 'Identified' -and $_.Kind -cne 'Deleted'} |
            Group-Object {$_.Item} | ForEach-Object {
                $name=$_.Name
                $_.Group | Where-Object { $_.Revision -eq (($snapshot.Rows | Where-Object {$_.Channel -ceq 'OutlookEmail' -and $_.Item -ceq $name} |
                        ForEach-Object {$_.Revision} | Measure-Object -Maximum).Maximum)}
            } | Select-Object -First 2)
        $team=@($snapshot.Rows | Where-Object {$_.Channel -ceq 'TeamsMessage' -and $_.Role -ceq 'Identified'})
        Assert-7D ($pair.Count -eq 2 -and $team.Count -eq 1) 'extremos sintéticos vigentes para contrastar decisões'
        $catalog=[pscustomobject]@{Schema='TFI.Demand.SyntheticEvidence/1.0';Topics=@();Links=@(
            (New-7CLink $team[0] $pair[0] 'Association' 'Contextual'),(New-7CLink $team[0] $pair[1] 'Association' 'Contextual'))}
        $catalog=ConvertTo-TfiDemandEvidence $catalog
        $pin=Get-TfiOutlookHash (ConvertTo-Json -InputObject $catalog -Depth 8 -Compress)
        $context=Get-TfiDemandReviewContext $snapshot $Profile $catalog $binding.DatabaseId $binding.Fingerprint $pin
        Assert-7D ($context.Candidates.Count -eq 2) 'snapshots fixam revisões, perfil, corpus e configuração'
        $one=$context.Candidates[0].Id;$two=$context.Candidates[1].Id
        $existing=@(Read-TfiDemandReviewRecords $store)
        $head=if ($existing.Count) {$existing[-1].Hash} else {'0'*64}
        $reason=if (@($existing | Where-Object {$_.Record.Association -ceq $one}).Count) {'Correction'} else {'EvidenceSufficient'}
        $saved=Save-TfiDemandReviewDecision $store $context $one $head 'Confirm' $reason 'gate-synthetic' SyntheticTest
        $refused=$false
        try {$null=Save-TfiDemandReviewDecision $store $context $two $saved.Hash 'Confirm' 'EvidenceSufficient' 'gate-synthetic' SyntheticTest}
        catch {if ($_.Exception.Message -cne 'TFI_REVIEW_COMPETING_CONFIRMATION') {throw};$refused=$true}
        Assert-7D $refused 'recusa confirmação concorrente de outro alvo para a mesma origem'
        $refused=$false
        try {$null=Save-TfiDemandReviewDecision $store $context $one $head 'Reject' 'Correction' 'gate-synthetic' SyntheticTest}
        catch {if ($_.Exception.Message -cne 'TFI_REVIEW_HEAD') {throw};$refused=$true}
        Assert-7D $refused 'recusa CAS desatualizado'
        $corrected=Save-TfiDemandReviewDecision $store $context $one $saved.Hash 'Abstain' 'Correction' 'gate-synthetic' SyntheticTest
        $records=@(Read-TfiDemandReviewRecords $store)
        Assert-7D ($records[-1].Record.Supersedes -ceq $saved.Hash -and $records[-1].Hash -ceq $corrected.Hash -and
            $records[-2].Record.Decision -ceq 'Confirm') 'correção é um registro imutável encadeado'
        $stale=$context.PSObject.Copy();$stale.Snapshot='0'*64
        Assert-7D ((Test-TfiCurrentDemandDecision $records[-1].Record $context) -and
            -not (Test-TfiCurrentDemandDecision $records[-1].Record $stale)) 'snapshot trocado torna decisão obsoleta'
        $summary=Get-TfiDemandReviewSummary $records $context
        Assert-7D ($summary.State -ceq 'Pending' -and $summary.Current -eq 0) 'contrastes sintéticos ficam fora da revisão humana'
        [pscustomobject]@{SyntheticRecords=$records.Count;Head=$corrected.Hash;Human=$summary.State}
    } finally {Close-TfiPersistence $store}
}
