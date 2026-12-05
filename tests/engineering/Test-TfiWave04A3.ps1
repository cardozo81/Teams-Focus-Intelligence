#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ExpectedSha,[Parameter(Mandatory)][string]$ExpectedTree)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
    $prior='94c2e1331b10c8a78f565cb9626151ec4c3317cb'
    if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or -not [Environment]::Is64BitProcess -or
        (git rev-parse HEAD) -cne $ExpectedSha -or (git rev-parse 'HEAD^{tree}') -cne $ExpectedTree -or @(git status --porcelain).Count -ne 0) { throw 'TFI_GATE_IDENTITY' }
    git merge-base --is-ancestor $prior HEAD
    if ($LASTEXITCODE -ne 0) { throw 'TFI_GATE_ANCESTRY' }
    $delta=@(git diff --name-only $prior HEAD)
    $allowed=@('AGENTS.md','CHANGELOG.md','docs/project/PROJECT-STATUS.md','docs/project/ROADMAP.md','docs/engineering/TFI-WAVE-04A3.md',
        'src/modules/TFI.Persistence/Storage.ps1','src/modules/TFI.Persistence/Lifecycle.ps1','src/modules/TFI.Persistence/migrations/004.sql',
        'src/OutlookSynthetic.ps1','src/OutlookSemanticPersistent.ps1','src/HeterogeneousSynthetic.ps1','src/MultichannelSynthetic.ps1',
        'src/Start-TfiMultichannelMonitor.ps1','src/MultichannelReporting.ps1','config/multichannel.semantic.synthetic.example.json',
        'synthetic-data/outlook/stream.v2.json','synthetic-data/outlook/stream.v2.expected.json','tests/engineering/Test-TfiWave04A3.ps1')
    if (@($delta | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_GATE_DELTA' }
    foreach ($file in @($delta | Where-Object { $_ -like '*.ps1' })) {
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $file))
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191) { throw 'TFI_GATE_ENCODING' }
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $file),[ref]$tokens,[ref]$errors)
        if ($errors.Count -gt 0) { $errors | Format-List | Out-Host;throw 'TFI_GATE_PARSER' }
    }
    Write-Host "AMBIENTE: $([Environment]::OSVersion.Version); PS $($PSVersionTable.PSVersion); x64; SHA $ExpectedSha; árvore $ExpectedTree"
    Write-Host 'PRESERVADO: 4A.1 e 4A.2 concluídas; apenas contraste novo schema 4, linhagem, integração e UX afetada. Sem repetir benchmarks e suites dos motores.'
    . (Join-Path $root 'src/MultichannelSynthetic.ps1')
    . (Join-Path $root 'src/MultichannelReporting.ps1')
    [int]$script:Wave04A3AssertionCount=0
    function Assert-W43($Condition,[string]$Label) {
        if (-not $Condition) { throw ('WAVE04A3_FAILED '+$Label) }
        $script:Wave04A3AssertionCount++;Write-Host ('APROVADO: '+$Label)
    }
    function Assert-W43Fault([scriptblock]$Action,[string]$Expected) {
        $caught=$null
        try { $null=& $Action } catch { $caught=$_.Exception.GetBaseException().Message }
        if ($caught -cne $Expected) { Write-Host "WAVE04A3_FAULT_DIAG esperado=$Expected obtido=$caught" }
        Assert-W43 ($caught -ceq $Expected) ('recusa '+$Expected)
    }
    function New-W43Lab { 'wave04-sem-'+[guid]::NewGuid().ToString('N') }
    function New-W43Config {
        $cfg=Read-TfiSyntheticFixture 'config/multichannel.semantic.synthetic.example.json'
        $cfg.Outlook.Enabled=$true;$cfg.Teams.ScenarioIds=@('SIM-001');$cfg.PollMilliseconds=100
        $cfg
    }
    function Invoke-W43Until($Session,[int]$Target) {
        for ($i=0;$i -lt 60;$i++) {
            $state=Get-TfiOutlookState $Session
            if ($state.position -eq $Target) { return }
            if ($state.position -gt $Target) { throw 'TFI_W43_PREFIX' }
            $result=Invoke-TfiOutlookBatch $Session ([Math]::Min(3,$Target-$state.position))
            if ($result.Position -le $state.position -or $result.Position -gt $Target) { throw 'TFI_W43_PREFIX' }
        }
        throw 'TFI_W43_PREFIX'
    }
    function Get-W43LegacyDigest($Store,[string]$Instance) {
        $data=& (Get-Module TFI.Persistence) {
            param($s,$id)
            Invoke-TfiSql $s.Connection @'
SELECT json_group_array(json_array(message,revision,fingerprint,kind,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,method,config_fingerprint,reason,responsibility,deadline_local,response_link))
FROM (SELECT * FROM outlook_revision WHERE instance=@instance AND message NOT LIKE 's-%' ORDER BY message,revision)
'@ @{instance=$id} Scalar
        } $Store $Instance
        Get-TfiOutlookHash ([string]$data)
    }
    function Get-W43RevisionRows($Store,[string]$Instance) {
        & (Get-Module TFI.Persistence) {
            param($s,$id)
            ,(Invoke-TfiSql $s.Connection 'SELECT * FROM outlook_revision WHERE instance=@instance ORDER BY message,revision' @{instance=$id} Rows)
        } $Store $Instance
    }
    function Assert-W43Integrity($Store) {
        & (Get-Module TFI.Persistence) { param($s) Assert-TfiIntegrity $s.Connection } $Store
    }
    $default=Read-TfiSyntheticFixture 'config/multichannel.semantic.synthetic.example.json'
    $settings=ConvertTo-TfiMultichannelSettings $default
    Assert-W43 ($settings.Schema -ceq 'TFI.Multichannel/1.2' -and $settings.Mode -ceq 'Sequential' -and -not $settings.Outlook.Enabled) '1.2 opt-in e sequencial padrão'
    $bad=New-W43Config;$bad.Outlook.SemanticProfile.Aliases=@('pessoa@example.com')
    Assert-W43Fault { ConvertTo-TfiMultichannelSettings $bad } 'TFI_SEM_CANDIDATE_ADDRESS'

    # A fronteira de schema deve recusar bancos anteriores, inclusive com -Create.
    foreach ($version in @(2,3)) {
        $legacyLab=New-W43Lab
        $legacyStore=Open-TfiPersistence -Name $legacyLab -Create -Multichannel:($version -eq 3) -MaxBatch 3
        try {
            Assert-W43 ((Get-TfiPersistenceDiagnostics $legacyStore).Schema -eq $version) ("schema $version preservado")
            if ($version -eq 3) {
                $oldCfg=Read-TfiSyntheticFixture 'config/multichannel.concurrent.synthetic.example.json'
                $oldCfg.Outlook.Enabled=$true;$oldSettings=ConvertTo-TfiMultichannelSettings $oldCfg
                $old=New-TfiOutlookSession $legacyStore $oldSettings.Outlook
                $null=Invoke-TfiOutlookBatch $old 1
                $oldInsights=Get-TfiOutlookInsights $old
                Assert-W43 ($oldInsights.Schema -ceq 'TFI.Outlook.Insights/1.0' -and $oldInsights.Summary.Observations -eq 1 -and
                    $null -eq $oldInsights.PSObject.Properties['Partitions']) 'contrato legado schema 3 sem partições'
                $oldHtml=Write-TfiMultichannelReport $legacyStore $legacyLab $null $oldInsights 'Disabled' 'Available'
                Assert-W43 (-not ([IO.File]::ReadAllText($oldHtml).Contains('id="partition"'))) 'renderer legado sem controles semânticos'
            }
        } finally { Close-TfiPersistence $legacyStore }
        Assert-W43Fault { Open-TfiPersistence -Name $legacyLab -Create -Multichannel -OutlookSemantic } 'TFI_DB_MULTI_NEW_LAB_REQUIRED'
        $legacyStore=Open-TfiPersistence -Name $legacyLab -Multichannel:($version -eq 3) -ReadOnly
        try { Assert-W43 ((Get-TfiPersistenceDiagnostics $legacyStore).Schema -eq $version) ("recusa não altera schema $version") }
        finally { Close-TfiPersistence $legacyStore }
    }

    $cfg=New-W43Config
    $originalProfile=$cfg.Outlook.SemanticProfile
    $cfg.Outlook.SemanticProfile=$null
    $settings=ConvertTo-TfiMultichannelSettings $cfg
    $lab=New-W43Lab
    Write-Host "WAVE04A3_LAB $lab"
    $store=Open-TfiPersistence -Name $lab -Create -Multichannel -OutlookSemantic -MaxBatch 3
    $backup='wave04-sem-backup-'+[guid]::NewGuid().ToString('N')
    $savedDomain=$null
    try {
        Assert-W43 ((Get-TfiPersistenceDiagnostics $store).Schema -eq 4) 'schema 4 exclusivo de laboratório novo'
        $session=New-TfiOutlookSession $store $settings.Outlook
        Assert-W43 ($session.Variant -ceq '2.0' -and $session.Corpus.Events.Count -eq 58) 'stream fechado: 19 observações legadas e 39 ampliadas'
        Invoke-W43Until $session 19
        $prefix=Get-TfiOutlookInsights $session
        $legacyDigest=Get-W43LegacyDigest $store $session.Instance
        Assert-W43 ($prefix.Summary.Observations -eq 19 -and $prefix.Summary.Revisions -eq 17 -and $prefix.Summary.CurrentMessages -eq 12 -and
            $prefix.Partitions.Count -eq 1 -and $prefix.Partitions[0].Method -ceq 'outlook-rules-1.0') 'prefixo legado com linhagem própria'
        $cfg.Outlook.SemanticProfile=$originalProfile
        $settings=ConvertTo-TfiMultichannelSettings $cfg
        $session=New-TfiOutlookSession $store $settings.Outlook
        $defaultFingerprint=$session.SemanticProfile.Fingerprint
        # O fingerprint da configuração deve integrar a resposta, sem alterar o fingerprint do corpus.
        $probeSource=[pscustomobject]@{Entry=[pscustomobject]@{Channel='Outlook';InstanceId=$session.Instance};Session=$session;Sequence=0L}
        $request=New-TfiHeterogeneousRequest $store $probeSource $settings
        $response=& $script:TfiHeterogeneousWorker $root (ConvertTo-Json -InputObject $request -Depth 8 -Compress)
        $tampered=ConvertFrom-Json -InputObject $response
        $tampered.SemanticFingerprint='0'*64
        Assert-W43Fault { Complete-TfiHeterogeneousAcquisition $store $probeSource $settings $request (ConvertTo-Json -InputObject $tampered -Depth 12 -Compress) } 'TFI_HET_STALE'
        Assert-W43 ((Get-TfiOutlookState $session).position -eq 19) 'token de configuração divergente não avança cursor'
        $oldState=Get-TfiOutlookState $session
        $oldBatch=Get-TfiOutlookBatch $session $oldState 3
        Assert-W43Fault { Invoke-TfiOutlookBatch $session 3 -Fault BeforeCommit } 'TFI_OUT_BEFORE_COMMIT'
        Assert-W43 ((Get-TfiOutlookState $session).position -eq 19 -and (Get-TfiOutlookInsights $session).Summary.Revisions -eq 17) 'rollback atômico de evidências e cursor'
        Assert-W43Fault { Invoke-TfiOutlookBatch $session 3 -Fault AfterCommit } 'TFI_OUT_AFTER_COMMIT'
        Assert-W43 ((Get-TfiOutlookState $session).position -eq 22 -and (Get-TfiOutlookInsights $session).Summary.Revisions -eq 20) 'commit recuperável após falha de retorno'
        Assert-W43Fault { Invoke-TfiOutlookBatch $session 3 -AcquiredBatch $oldBatch } 'TFI_OUT_STALE'
        Invoke-W43Until $session 47
        Assert-W43 ((Get-W43LegacyDigest $store $session.Instance) -ceq $legacyDigest) 'ativação prospectiva não altera prefixo legado'
        $cfg.Outlook.SemanticProfile=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $originalProfile -Depth 8 -Compress)
        $cfg.Outlook.SemanticProfile.DemandPhrases=@($cfg.Outlook.SemanticProfile.DemandPhrases)+@('gentileza avaliar')
        $settings=ConvertTo-TfiMultichannelSettings $cfg
        $session=New-TfiOutlookSession $store $settings.Outlook
        $customFingerprint=$session.SemanticProfile.Fingerprint
        Assert-W43 ($customFingerprint -cne $defaultFingerprint) 'alteração literal gera nova linhagem'
        Invoke-W43Until $session 56

        # Rollback prospectivo do método sem rebaixar schema nem reclassificar revisões.
        $cfg.Outlook.SemanticProfile=$null;$cfg.Mode='Concurrent'
        $settings=ConvertTo-TfiMultichannelSettings $cfg
        $run=Invoke-TfiMultichannel $store $settings 600
        Assert-W43 ($run.TeamsComplete -and $run.Teams.Frontier.Critical -eq 1 -and $run.Teams.Frontier.Analytical -eq 1 -and
            $run.OutlookComplete -and $run.Outlook.Summary.Observations -eq 58 -and $run.Outlook.Summary.Deliveries -eq 55 -and
            $run.Outlook.Summary.Identities -eq 45 -and $run.Outlook.Summary.Revisions -eq 52 -and $run.Outlook.Summary.CurrentMessages -eq 43) 'conclusão heterogênea e rollback prospectivo'
        $insights=$run.Outlook
        Assert-W43 ((Get-W43LegacyDigest $store $settings.Outlook.InstanceId) -ceq $legacyDigest) 'prefixo preservado após mudança e rollback'
        $byMethod=@{}
        foreach ($partition in $insights.Partitions) { $byMethod[$partition.Configuration]=$partition }
        $legacyFingerprint=Get-TfiOutlookHash 'outlook-rules-1.0'
        Assert-W43 ($insights.Partitions.Count -eq 3 -and $byMethod[$legacyFingerprint].History -eq 18 -and $byMethod[$legacyFingerprint].Current -eq 13 -and
            $byMethod[$defaultFingerprint].History -eq 28 -and $byMethod[$defaultFingerprint].Current -eq 25 -and
            $byMethod[$customFingerprint].History -eq 6 -and $byMethod[$customFingerprint].Current -eq 5) 'partições históricas 18/28/6 e estoque 13/25/5'
        $dispositions=@{}
        foreach ($row in $insights.Dispositions) { $dispositions[$row.disposition]=$row.value }
        Assert-W43 ($dispositions.Accepted -eq 44 -and $dispositions.Correction -eq 6 -and $dispositions.Duplicate -eq 3 -and
            $dispositions.Replay -eq 3 -and $dispositions.LateRevision -eq 1 -and $dispositions.OrphanRevision -eq 1) 'replay e duplicata não reclassificam após mudança de perfil'

        $dbRows=Get-W43RevisionRows $store $settings.Outlook.InstanceId
        $byRevision=@{}
        foreach ($row in $dbRows) { $byRevision[$row.message+'|'+$row.revision]=$row }
        $fixture=Read-TfiSyntheticFixture 'synthetic-data/outlook/stream.v2.expected.json'
        Assert-TfiOutlookFields $fixture @('Schema','Rows')
        Assert-W43 ($fixture.Schema -ceq 'TFI.Outlook.StreamExpected/2.0' -and $fixture.Rows.Count -eq 39) 'expectativas separadas do stream de aquisição'
        $mapping=[ordered]@{Category='category';Priority='priority';Attention='attention';Reason='reason';Involvement='involvement';DeadlineLocal='deadline_local';ResponseLink='response_link';PartyScope='party_scope'}
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $matrix=@{}
        foreach ($case in $fixture.Rows) {
            $key=$case.MessageId+'|'+$case.Revision
            $row=$byRevision[$key]
            if ($null -eq $row) { throw 'TFI_W43_EXPECTED_REVISION' }
            foreach ($field in $mapping.Keys) {
                if ([string]$row[$mapping[$field]] -cne [string]$case.$field) {
                    Write-Host ('WAVE04A3_SEM_DIAG '+(ConvertTo-Json -InputObject ([pscustomobject]@{Revision=$key;Field=$field;Expected=$case.$field;Actual=$row[$mapping[$field]]}) -Compress))
                    throw 'TFI_W43_SEM_LABEL'
                }
            }
            if ($seen.Add($key)) {
                Assert-W43 $true ('persistência semântica '+$key)
                $matrixKey=$case.Category+'|'+$row.category
                if (-not $matrix.ContainsKey($matrixKey)) { $matrix[$matrixKey]=0 }
                $matrix[$matrixKey]++
            }
        }
        Assert-W43 ($seen.Count -eq 35) '35 revisões únicas ampliadas, 39 observações'
        Write-Host ('WAVE04A3_SEM_MATRIX '+(ConvertTo-Json -InputObject $matrix -Compress))
        $reply=$byRevision['s-m16|1']
        Assert-W43 ($reply.response_link -ceq 'Verified' -and $reply.response_parent -ceq 's-m01' -and $reply.response_parent_revision -eq 1 -and
            $reply.response_seconds -eq 60 -and $byRevision['s-m31|1'].response_link -ceq 'Unverified') 'vínculo durável, cronologia e ausência de inferência futura'
        Assert-W43 ($byRevision['s-m29|1'].config_fingerprint -ceq $customFingerprint -and $byRevision['s-m29|1'].category -ceq 'OperationalDemand' -and
            $byRevision['s-m32|1'].method -ceq 'outlook-rules-1.0' -and $byRevision['s-m01|1'].config_fingerprint -ceq $defaultFingerprint) 'configuração por revisão e rollback sem promoção retroativa'
        Assert-W43 ($byRevision['s-m07|1'].deadline_precision -ceq 'Minute' -and $byRevision['s-m20|1'].deadline_precision -ceq 'Date' -and
            $byRevision['s-m27|1'].deadline_precision -ceq 'None' -and $byRevision['s-m28|1'].deadline_precision -ceq 'None') 'prazo explícito, precisão e abstenção de zona/segundos'
        $history=@($insights.Rows | Where-Object basis -CEQ 'History')
        $current=@($insights.Rows | Where-Object basis -CEQ 'Current')
        Assert-W43 (($history | Measure-Object -Property value -Sum).Sum -eq 52 -and ($current | Measure-Object -Property value -Sum).Sum -eq 43 -and
            ($history | Measure-Object -Property response_count -Sum).Sum -eq 1 -and ($history | Measure-Object -Property response_seconds -Sum).Sum -eq 60) 'reconciliação analítica e denominador da resposta'
        $columns=& (Get-Module TFI.Persistence) { param($s) ,(Invoke-TfiSql $s.Connection "PRAGMA table_info('outlook_revision')" @{} Rows) } $store
        Assert-W43 (@($columns | Where-Object { $_.name -match '(?i)body|text|subject|sender|thread|recipient|address' }).Count -eq 0) 'minimização: nenhum campo de conteúdo original'
        Assert-W43Integrity $store
        $report=Write-TfiMultichannelReport $store $lab $run.Teams $insights $run.TeamsState $run.OutlookState $run.Mode
        $html=[IO.File]::ReadAllText($report)
        $csp=[Net.WebUtility]::HtmlDecode([regex]::Match($html,'http-equiv="Content-Security-Policy" content="([^"]+)"').Groups[1].Value)
        $scriptMatch=[regex]::Match($html,'(?s)<script>(.*?)</script>')
        $styleMatch=[regex]::Match($html,'(?s)<style>(.*?)</style>')
        $sha=[Security.Cryptography.SHA256]::Create()
        try {
            $jsHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($scriptMatch.Groups[1].Value)))
            $cssHash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($styleMatch.Groups[1].Value)))
        } finally { $sha.Dispose() }
        Assert-W43 ($scriptMatch.Success -and $styleMatch.Success -and $csp.Contains("'sha256-$jsHash'") -and $csp.Contains("'sha256-$cssHash'") -and
            $csp.Contains("connect-src 'none'") -and -not $csp.Contains("'unsafe-inline'")) 'CSP do HTML ampliado'
        Assert-W43 ($html.Contains('id="partition"') -and $html.Contains('id="auto-refresh"') -and $html.Contains('id="occurred-week-chart"') -and
            $html.Contains('id="response-chart"') -and $html.Contains('sandbox="allow-scripts"') -and
            -not $html.Contains('analista@empresa.invalid') -and -not $html.Contains('s-m16') -and -not $html.Contains('Gentileza avaliar o documento.')) 'painel por linhagem e sem conteúdo original'
        $htmlRows=[regex]::Matches($html,'<tr data-basis="(History|Current)"[^>]*?data-value="([0-9]+)"[^>]*?data-partition="([^"]+)"[^>]*>')
        $htmlTotals=@{}
        foreach ($m in $htmlRows) {
            $key=$m.Groups[1].Value+'|'+$m.Groups[3].Value
            if (-not $htmlTotals.ContainsKey($key)) { $htmlTotals[$key]=0L }
            $htmlTotals[$key]+=[long]$m.Groups[2].Value
        }
        foreach ($partition in $insights.Partitions) {
            Assert-W43 ($htmlTotals['History|'+$partition.Key] -eq $partition.History -and $htmlTotals['Current|'+$partition.Key] -eq $partition.Current) ('HTML reconciliado '+$partition.Method+' '+$partition.Configuration.Substring(0,12))
        }
        Assert-W43 ($htmlRows.Count -eq $insights.Rows.Count) 'todas as linhas HTML reconciliadas'
        Write-Host "RELATORIO_ACEITE $report"
        $savedDomain=ConvertTo-Json -InputObject $insights -Depth 12 -Compress
        $null=Backup-TfiPersistence $store $backup
        Write-Host ('WAVE04A3_RESULT '+(ConvertTo-Json -InputObject ([pscustomobject]@{Teams=$run.Teams.Summary;Outlook=$insights.Summary;Partitions=$insights.Partitions;Dispositions=$insights.Dispositions}) -Depth 8 -Compress))
    } finally { Close-TfiPersistence $store }
    Assert-W43Fault { Open-TfiPersistence -Name $lab -Multichannel } 'TFI_DB_SCHEMA_INCOMPATIBLE'
    $restoredLab=New-W43Lab
    $null=Restore-TfiPersistence -BackupName $backup -Name $restoredLab -Multichannel -OutlookSemantic
    $restored=Open-TfiPersistence -Name $restoredLab -Multichannel -OutlookSemantic
    try {
        $session=New-TfiOutlookSession $restored $settings.Outlook
        Assert-W43 ((ConvertTo-Json -InputObject (Get-TfiOutlookInsights $session) -Depth 12 -Compress) -ceq $savedDomain) 'backup/restauração preserva evidências, versões e indicadores'
        Assert-W43 ((Get-TfiPersistenceState $restored $settings.TeamsSettings.Sources[0].InstanceId).confirmed -eq 1) 'backup/restauração preserva Teams'
        Assert-W43Integrity $restored
    } finally { Close-TfiPersistence $restored }

    # Contraste de porta 1.2 com perfil ativo, corte inicial e resposta sem pai observado.
    $cfg=New-W43Config;$cfg.Mode='Concurrent';$cfg.Outlook.FromUtc='2026-12-03T12:00:16Z'
    $cutLab=New-W43Lab
    Write-Host "WAVE04A3_CUT_LAB $cutLab"
    $smoke=& (Join-Path $root 'Start-TFI.ps1') -Multichannel -Name $cutLab -MultichannelConfiguration $cfg -MaxPolls 900
    Assert-W43 ($smoke.TeamsComplete -and $smoke.OutlookComplete -and $smoke.Outlook.Summary.Observations -eq 24 -and
        $smoke.Outlook.Partitions.Count -eq 1 -and $smoke.Outlook.Partitions[0].Method -ceq 'outlook-rules-2.0' -and
        $smoke.ReportFailures -eq 0 -and [IO.File]::Exists($smoke.ReportPath)) 'entrada única 1.2, aquisição concorrente com perfil ativo e corte inclusivo'
    $read=Open-TfiPersistence -Name $cutLab -Multichannel -OutlookSemantic -ReadOnly
    try {
        $cutRows=Get-W43RevisionRows $read $cfg.Outlook.InstanceId
        $candidate=@($cutRows | Where-Object { $_.message -ceq 's-m16' -and $_.revision -eq 1 })
        Assert-W43 ($candidate.Count -eq 1 -and $candidate[0].response_link -ceq 'Unverified' -and $null -eq $candidate[0].response_parent) 'pai excluído pelo corte não gera vínculo retroativo'
        Assert-W43Integrity $read
    } finally { Close-TfiPersistence $read }
    Assert-W43 (@(git status --porcelain).Count -eq 0) 'workspace preservado'
    Write-Host "WAVE04A3_OK checks=$script:Wave04A3AssertionCount SHA=$ExpectedSha"
} finally { Pop-Location }
