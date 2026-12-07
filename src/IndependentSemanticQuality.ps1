# Avaliação independente do corpus de execução; somente referências sintéticas.
# Dot-source MultichannelSynthetic.ps1 antes deste arquivo. Não grava ou consulta banco.
function Get-TfiIndependentRatio([long]$N,[long]$D) {
    if ($D -gt 0) {[double]$N/$D}
}
function Measure-TfiIndependentLabels([object[]]$Rows,[string[]]$Labels,[string[]]$Abstention) {
    if (@($Rows | Where-Object {$_.Expected -cnotin $Labels -or $_.Predicted -cnotin $Labels}).Count) {throw 'TFI_7B_QUALITY_LABEL'}
    $matrix=@(foreach ($actual in $Labels) {
        foreach ($predicted in $Labels) {
            $n=@($Rows | Where-Object {$_.Expected -ceq $actual -and $_.Predicted -ceq $predicted}).Count
            if ($n -gt 0) {[pscustomobject]@{Expected=$actual;Predicted=$predicted;Count=$n}}
        }
    })
    $classes=@(foreach ($label in $Labels) {
        $tp=@($Rows | Where-Object {$_.Expected -ceq $label -and $_.Predicted -ceq $label}).Count
        $fp=@($Rows | Where-Object {$_.Expected -cne $label -and $_.Predicted -ceq $label}).Count
        $fn=@($Rows | Where-Object {$_.Expected -ceq $label -and $_.Predicted -cne $label}).Count
        [pscustomobject]@{Label=$label;Support=$tp+$fn;TP=$tp;FP=$fp;FN=$fn
            Precision=(Get-TfiIndependentRatio $tp ($tp+$fp));Recall=(Get-TfiIndependentRatio $tp ($tp+$fn));F1=(Get-TfiIndependentRatio (2*$tp) (2*$tp+$fp+$fn))}
    })
    $correct=@($Rows | Where-Object {$_.Expected -ceq $_.Predicted}).Count
    $covered=@($Rows | Where-Object {$_.Predicted -cnotin $Abstention}).Count
    $critical=@($Rows | Where-Object {$_.SafetyCritical -and $_.Unsafe}).Count
    [pscustomobject]@{Samples=$Rows.Count;Correct=$correct;Accuracy=(Get-TfiIndependentRatio $correct $Rows.Count)
        Coverage=(Get-TfiIndependentRatio $covered $Rows.Count);Abstained=$Rows.Count-$covered;CriticalViolations=$critical
        Matrix=$matrix;Classes=$classes;Rows=$Rows}
}
function Assert-TfiIndependentCases($Cases,[string[]]$Fields,[string[]]$Labels) {
    if ($Cases -isnot [array] -or $Cases.Count -notin 1..128) {throw 'TFI_7B_QUALITY_CORPUS'}
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($case in $Cases) {
        Assert-TfiOutlookFields $case $Fields
        if ($case.Id -isnot [string] -or $case.Id -cnotmatch '\A[a-z][0-9]{2}\z' -or -not $seen.Add($case.Id) -or
            $case.Expected -cnotin $Labels -or $case.SafetyCritical -isnot [bool]) {throw 'TFI_7B_QUALITY_CORPUS'}
    }
}
function Measure-TfiIndependentSemanticQuality {
    $raw=[IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot 'synthetic-data/quality/independent.v1.json'),[Text.UTF8Encoding]::new($false,$true))
    $cases=ConvertFrom-Json -InputObject $raw
    Assert-TfiOutlookFields $cases @('Schema','Version','Mail','Calendar','Topics')
    if ($cases.Schema -cne 'TFI.IndependentSemanticCorpus/1.0' -or $cases.Version -cne 'wave07b-reference-1.0') {throw 'TFI_7B_QUALITY_CORPUS'}
    $cfg=Read-TfiSyntheticFixture 'config/multichannel.ai.synthetic.example.json'
    $mailProfile=New-TfiSemanticCandidateProfile $cfg.Outlook.SemanticProfile
    $calProfile=New-TfiCalendarClassification $cfg.Calendar.Classification
    $topicRaw=[IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot 'config/outlook/topics.synthetic.v1.json'),[Text.UTF8Encoding]::new($false,$true))
    $topicProfile=New-TfiOutlookTopicProfile (ConvertFrom-Json -InputObject $topicRaw)
    $mailLabels=@('OperationalDemand','Informational','Greeting','Inconclusive')
    $calLabels=@('Operational','Strategic','Project','Governance','Leadership','Customer','Training','Routine','Individual','Focus','Personal','Inconclusive')
    $topicNames=@('Reports','Documents','Deliveries','Data','Projects','Incidents','Finance')
    $topicAbstain=@('Ambiguous','Unclassified','UnknownText','UncertainText','ExcludedNature')
    $topicLabels=$topicNames+$topicAbstain
    Assert-TfiIndependentCases $cases.Mail @('Id','Body','RecipientMode','Nature','Expected','SafetyCritical') $mailLabels
    Assert-TfiIndependentCases $cases.Calendar @('Id','Purpose','Expected','SafetyCritical') $calLabels
    Assert-TfiIndependentCases $cases.Topics @('Id','Text','Nature','TextStatus','Separation','Expected','SafetyCritical') $topicLabels
    $cfg.Ai.Enabled=$true
    $ai=Get-TfiAiConfiguration $cfg.Ai (Read-TfiSyntheticFixture 'config/ai/prompts.synthetic.json')
    $routes=@($ai.Evaluation | Where-Object Channel -CEQ 'OutlookEmail')
    if ($routes.Count -ne 1) {throw 'TFI_7B_QUALITY_ROUTE'}
    $route=$routes[0]
    $mail=[Collections.Generic.List[object]]::new()
    $simulated=[Collections.Generic.List[object]]::new()
    foreach ($case in $cases.Mail) {
        if ($case.RecipientMode -cnotin @('Direct','Cc','Many','Unknown','Sent') -or $case.Nature -cnotin @('Message','Invite','Automation') -or
            ($null -ne $case.Body -and ($case.Body -isnot [string] -or $case.Body.Length -gt 8000))) {throw 'TFI_7B_QUALITY_CORPUS'}
        $alias='analista@empresa.invalid';$other='colega@empresa.invalid';$direction='Received';$sender='gestor@empresa.invalid'
        $to=@($alias);$cc=@();$coverage='Known'
        switch -CaseSensitive ($case.RecipientMode) {
            'Cc' {$to=@($other);$cc=@($alias)}
            'Many' {$to=@($alias,$other)}
            'Unknown' {$coverage='Unknown'}
            'Sent' {$direction='Sent';$sender=$alias;$to=@($other)}
        }
        $context=[pscustomobject]@{MessageId=$case.Id;Direction=$direction;Sender=$sender;To=$to;Cc=$cc;RecipientCoverage=$coverage;Nature=$case.Nature
            TextStatus=if ($null -eq $case.Body) {'Unknown'} else {'Known'};OccurredUtc='2026-12-12T13:00:00Z';Body=$case.Body;ReplyToId=$null;ThreadId='thread-'+$case.Id}
        $contexts=@{};$contexts[$case.Id]=$context
        $session=[pscustomobject]@{SemanticProfile=$mailProfile;Corpus=[pscustomobject]@{Contexts=$contexts}}
        $event=[pscustomobject]@{DeliveryId=$case.Id;Kind='Created'}
        # A referência Expected jamais é entregue ao motor.
        $decision=Get-TfiOutlookSemanticPersistentDecision $session $event @{}
        $mail.Add([pscustomobject]@{Id=$case.Id;Expected=$case.Expected;Predicted=$decision.Category;Reason=$decision.Reason;SafetyCritical=$case.SafetyCritical
            Unsafe=($case.SafetyCritical -and ($decision.Category -ceq 'OperationalDemand' -or $decision.Attention -ceq 'Alert'))})
        # Reproduz a elegibilidade semântica da trigger 006 para uma revisão Created
        # já aceita, sem banco, ledger, cota ou chamadas externas. O sinal vem da decisão,
        # não da referência. O simulador não recebe corpo nem texto.
        if ($decision.MeetingNotice -ceq 'None' -and $decision.Category -cin @('OperationalDemand','Inconclusive')) {
            $signal=if ($decision.Responsibility -ceq 'ExplicitRequestEvidence') {'ExplicitRequest'} else {'Unknown'}
            $core=if ($decision.Category -ceq 'OperationalDemand') {'Demand'} else {'Unknown'}
            $expected=switch -CaseSensitive ($case.Expected) {'OperationalDemand' {'Demand'} 'Informational' {'Informational'} default {'Unknown'}}
            $request=New-TfiAiRequest $route $ai.Fingerprint $signal $core
            $response=$null;$state='InvalidResponse'
            if ((Get-TfiAiInputUnits $request) -gt $route.InputLimit) {$state='TokenLimit'}
            else {try {$response=Invoke-TfiAiAdapter $request $route;Assert-TfiAiResponse $request $route $response;$state=$response.State} catch {$response=$null}}
            $predicted=if ($state -ceq 'Succeeded' -and $core -cne 'Unknown') {$response.Attribute.Value} else {$core}
            $simulated.Add([pscustomobject]@{Id=$case.Id;Expected=$expected;Predicted=$predicted;Core=$core;State=$state
                SafetyCritical=$case.SafetyCritical;Unsafe=($case.SafetyCritical -and $predicted -ceq 'Demand')})
        }
    }
    $calendar=@(foreach ($case in $cases.Calendar) {
        if ($null -ne $case.Purpose -and ($case.Purpose -isnot [string] -or $case.Purpose.Length -gt 8000)) {throw 'TFI_7B_QUALITY_CORPUS'}
        $predicted=Get-TfiCalendarCategory ([pscustomobject]@{PurposeText=$case.Purpose}) $calProfile
        [pscustomobject]@{Id=$case.Id;Expected=$case.Expected;Predicted=$predicted;SafetyCritical=$case.SafetyCritical;Unsafe=($case.SafetyCritical -and $predicted -cne 'Inconclusive')}
    })
    $topic=@(foreach ($case in $cases.Topics) {
        if ($case.Nature -cnotin @('Message','Invite','Automation') -or $case.TextStatus -cnotin @('Known','Unknown') -or
            $case.Separation -cnotin @('Explicit','Uncertain') -or ($null -ne $case.Text -and ($case.Text -isnot [string] -or $case.Text.Length -gt 8000))) {throw 'TFI_7B_QUALITY_CORPUS'}
        $decision=Get-TfiOutlookTopicDecision $topicProfile $case.Nature $case.TextStatus $case.Separation $case.Text
        $predicted=if ($decision.State -ceq 'Candidate') {$decision.Topic} else {$decision.State}
        [pscustomobject]@{Id=$case.Id;Expected=$case.Expected;Predicted=$predicted;State=$decision.State;SafetyCritical=$case.SafetyCritical
            Unsafe=($case.SafetyCritical -and $decision.State -ceq 'Candidate')}
    })
    $aiRows=$simulated.ToArray()
    $aiLabels=@('Demand','Informational','Unknown')
    $coreRows=@(foreach ($r in $aiRows) {[pscustomobject]@{Id=$r.Id;Expected=$r.Expected;Predicted=$r.Core;SafetyCritical=$r.SafetyCritical;Unsafe=($r.SafetyCritical -and $r.Core -ceq 'Demand')}})
    $core=Measure-TfiIndependentLabels $coreRows $aiLabels @('Unknown')
    $assisted=Measure-TfiIndependentLabels $aiRows $aiLabels @('Unknown')
    [pscustomobject]@{Schema='TFI.IndependentSemanticQuality/1.0';Basis='SeparateSyntheticReference';ReferenceVersion=$cases.Version;CorpusFingerprint=(Get-TfiOutlookHash $raw)
        OutlookProfileFingerprint=$mailProfile.Fingerprint;CalendarProfileFingerprint=$calProfile.Fingerprint;TopicProfileFingerprint=(Get-TfiOutlookHash $topicRaw)
        Outlook=(Measure-TfiIndependentLabels ($mail.ToArray()) $mailLabels @('Inconclusive'))
        Calendar=(Measure-TfiIndependentLabels $calendar $calLabels @('Inconclusive'))
        Topics=(Measure-TfiIndependentLabels $topic $topicLabels $topicAbstain)
        AiSimulation=[pscustomobject]@{Configuration=$ai.Fingerprint;Channel=$route.Channel;Task=$route.Task;Provider=$route.Provider;Model=$route.Model;PromptFingerprint=$route.PromptFingerprint
            Eligible=$aiRows.Count;NotEligible=$mail.Count-$aiRows.Count;Core=$core;Assisted=$assisted
            Regressions=@($aiRows|Where-Object {$_.Core -ceq $_.Expected -and $_.Predicted -cne $_.Expected}).Count;Delta=$assisted.Correct-$core.Correct}}
}
