Set-StrictMode -Version Latest

function New-TfiAnalysisError([string]$Code,[string]$Path) {
    return [pscustomobject]@{State='Error';Analysis=$null;Error=[pscustomobject]@{
        SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Análise rejeitada; nenhuma evidência foi entregue.'}}
}
function Test-TfiAnalysisShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $members=@($Value.PSObject.Properties)
    if ($members.Count -ne $Fields.Count) { return $false }
    foreach ($m in $members) {
        if ($m.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $m.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function Get-TfiAnalysisHash([string]$Text) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Text))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function ConvertTo-TfiAnalysisUtc($Value) {
    if ($Value -is [datetime]) {
        if ($Value.Kind -ne [DateTimeKind]::Utc) { throw 'UTC inválido.' }
        return $Value
    }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,7})?Z\z') { throw 'UTC inválido.' }
    return [datetimeoffset]::Parse($Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
}
function Test-TfiAnalysisTerm($Term,[bool]$H3=$false) {
    $categories=@('Greeting','Farewell','Thanks','Acknowledgment','Demand','Urgency','PersonalAlias','CollectiveAlias','Interest','Technical','NeutralComplement')
    if ($H3) { $categories+=@('Informational','Social','NonWork') }
    if (-not (Test-TfiAnalysisShape $Term @('Id','Category','Mode','Pattern','IgnoreCase','IgnoreAccents','IgnorePunctuation','Enabled'))) { return $false }
    if ($Term.Id -isnot [string] -or $Term.Id -cnotmatch '\A[a-z0-9][a-z0-9_.-]{0,95}\z' -or
        $Term.Category -isnot [string] -or $Term.Category -cnotin $categories -or
        $Term.Mode -isnot [string] -or $Term.Mode -cnotin @('Exact','Phrase','Glob') -or
        $Term.Pattern -isnot [string] -or $Term.Pattern.Length -lt 1 -or $Term.Pattern.Length -gt 128 -or
        $Term.Pattern -cne $Term.Pattern.Trim() -or $Term.Pattern -cmatch '[\p{Cc}\p{Cf}]' -or $Term.Pattern -cnotmatch '[\p{L}\p{N}]' -or
        $Term.IgnoreCase -isnot [bool] -or $Term.IgnoreAccents -isnot [bool] -or $Term.IgnorePunctuation -isnot [bool] -or $Term.Enabled -isnot [bool]) { return $false }
    if ($Term.Mode -ceq 'Glob') {
        if ($Term.Category -cin @('PersonalAlias','CollectiveAlias','NeutralComplement') -or $Term.Pattern -cnotmatch '\A\*?[^*?]+\*?\z' -or -not $Term.Pattern.Contains('*')) { return $false }
    } elseif ($Term.Pattern.Contains('*')) { return $false }
    if ($Term.Category -cin @('Informational','Social','NonWork') -and ($Term.Mode -cne 'Exact' -or $Term.IgnorePunctuation)) { return $false }
    if ($Term.Category -ceq 'Informational' -and $Term.Pattern -notmatch '\A(?:o|a) [\p{L}\p{M}]{2,40} (?:está disponível|foi cancelad[ao]|foi publicad[ao])\z') { return $false }
    if ($Term.Category -ceq 'Social' -and $Term.Pattern -notmatch '\A(?:feliz aniversário|parabéns pelo aniversário)\z') { return $false }
    if ($Term.Category -ceq 'NonWork' -and $Term.Pattern -notmatch '\Aassunto pessoal: [\p{L}\p{M} ]+\z') { return $false }
    if ($Term.Category -cin @('PersonalAlias','CollectiveAlias') -and $Term.IgnorePunctuation) { return $false }
    return $true
}
function ConvertTo-TfiAnalysisText([string]$Text,$Term) {
    $s=$Text.Normalize([Text.NormalizationForm]::FormC)
    if ($Term.IgnoreAccents) {
        $s=[regex]::Replace($s.Normalize([Text.NormalizationForm]::FormD),'\p{Mn}','').Normalize([Text.NormalizationForm]::FormC)
    }
    if ($Term.IgnoreCase) { $s=$s.ToLowerInvariant() }
    if ($Term.IgnorePunctuation) {
        # Separar, nunca colar palavras; preservar @ e _.
        $s=[regex]::Replace($s,'(?![@_])\p{P}',' ')
    }
    return ([regex]::Replace($s,'\s+',' ').Trim())
}
function New-TfiAnalysisRegex([string]$Pattern) {
    return [regex]::new($Pattern,[Text.RegularExpressions.RegexOptions]::CultureInvariant,[timespan]::FromMilliseconds(100))
}
function Get-TfiAnalysisPattern($Term,[string]$Core,[bool]$ForCoverage) {
    $literal=[regex]::Escape($Core)
    $left='(?<![\p{L}\p{M}\p{N}_])'; $right='(?![\p{L}\p{M}\p{N}_])'
    if ($Core.StartsWith('@')) { $left='(?<![\p{L}\p{M}\p{N}_@])' }
    if ($Term.Mode -ceq 'Exact') { return ('\A'+$literal+'\z') }
    if ($Term.Mode -ceq 'Phrase') { return ($left+$literal+$right) }
    $leading=$Term.Pattern.StartsWith('*'); $trailing=$Term.Pattern.EndsWith('*')
    if ($ForCoverage) {
        # O curinga não é prova de conteúdo neutro. Cobrir só a parte literal.
        if (-not $leading) { $left='\A' }
        if (-not $trailing) { $right='\z' }
        return ($left+$literal+$right)
    }
    $a='\A'; $b='\z'
    if ($leading) {
        $a='\A.*'
        if ($Term.Pattern.Length -gt 1 -and [char]::IsWhiteSpace($Term.Pattern[1])) { $a='\A(?:.* )?' }
    }
    if ($trailing) {
        $b='.*\z'
        if ($Term.Pattern.Length -gt 1 -and [char]::IsWhiteSpace($Term.Pattern[$Term.Pattern.Length-2])) { $b='(?: .*)?\z' }
    }
    return ($a+$literal+$b)
}
function Test-TfiAnalysisAliasMatch([string]$Text,$Match) {
    # Não interpretar partes de endereços eletrônicos ou cadeias com @ interno como referência.
    $start=$Match.Index; $end=$start+$Match.Length
    $l=$start; $h=$end
    while ($l -gt 0 -and $Text[$l-1] -cmatch '[\p{L}\p{M}\p{N}_.+@%-]') {
        if ($start-$l -ge 256) { return $false }
        $l--
    }
    while ($h -lt $Text.Length -and $Text[$h] -cmatch '[\p{L}\p{M}\p{N}_.+@%-]') {
        if ($h-$end -ge 256) { return $false }
        $h++
    }
    $token=$Text.Substring($l,$h-$l)
    if ($token -cmatch '[^@]+@[^@]+' -or $token.IndexOf('@') -ne $token.LastIndexOf('@')) { return $false }
    return $true
}
function Test-TfiAnalysisNeutral($Group) {
    # Caminho de cobertura por segmentos literais, sem sobreposição nem consumo pelo curinga.
    $n=$Group.Text.Length
    if ($n -eq 0) { return $false }
    $plain=[bool[]]::new($n+1); $greet=[bool[]]::new($n+1); $plain[0]=$true
    for ($i=0;$i -lt $n;$i++) {
        if (-not $plain[$i] -and -not $greet[$i]) { continue }
        if ($Group.Text[$i] -eq ' ') {
            if ($plain[$i]) { $plain[$i+1]=$true }
            if ($greet[$i]) { $greet[$i+1]=$true }
        }
        if (-not $Group.Spans.ContainsKey($i)) { continue }
        foreach ($span in $Group.Spans[$i]) {
            if ($span.Greeting -and ($plain[$i] -or $greet[$i])) { $greet[$span.End]=$true }
            elseif (-not $span.Greeting) {
                if ($plain[$i]) { $plain[$span.End]=$true }
                if ($greet[$i]) { $greet[$span.End]=$true }
            }
        }
    }
    return $greet[$n]
}
function Get-TfiMessageAnalysis {
    [CmdletBinding()]
    param($CanonicalEvent,$IntegrityRecord,$SnapshotJson)
    $ErrorActionPreference='Stop'
    try {
        $e=$CanonicalEvent
        $common=@('SchemaVersion','CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','EventId','EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','ProcessedAtUtc')
        $eventFields=$common+@('DeliveryId','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','EventKind','FormalMention','TextStatus','Text')
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        if (-not (Test-TfiAnalysisShape $e $eventFields) -or -not (TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $e).IsValid -or
            -not (Test-TfiAnalysisShape $IntegrityRecord @('DeliveryId','Decision','Previous')) -or
            -not (Test-TfiAnalysisShape $IntegrityRecord.Decision ($common+@('Decision','ReasonCode'))) -or
            -not (TFI.Contracts\Test-TfiContract -Contract IntegrityDecision -Value $IntegrityRecord.Decision).IsValid) {
            return (New-TfiAnalysisError 'TFI_ANL_CONTRACT' '$.Input')
        }
        $d=$IntegrityRecord.Decision
        if ($IntegrityRecord.DeliveryId -isnot [string] -or $IntegrityRecord.DeliveryId -cne $e.DeliveryId) { return (New-TfiAnalysisError 'TFI_ANL_LINEAGE' '$.Integrity') }
        foreach ($name in $common) {
            if ($name -ceq 'ProcessedAtUtc') {
                if ((ConvertTo-TfiAnalysisUtc $e.$name) -ne (ConvertTo-TfiAnalysisUtc $d.$name)) { return (New-TfiAnalysisError 'TFI_ANL_LINEAGE' '$.Integrity') }
            } elseif ($e.$name -cne $d.$name) { return (New-TfiAnalysisError 'TFI_ANL_LINEAGE' '$.Integrity') }
        }
        if ($e.CommunicationChannel -cne 'Teams' -or $e.SourceMode -cne 'Synthetic' -or $e.ClientSurface -cne 'Synthetic' -or $e.PolicyVersion -cne 'poc-synthetic-01') {
            return (New-TfiAnalysisError 'TFI_ANL_POLICY' '$.Input')
        }
        if ($SnapshotJson -isnot [string] -or $SnapshotJson.Length -lt 1 -or $SnapshotJson.Length -gt 1048576 -or $e.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z') {
            return (New-TfiAnalysisError 'TFI_ANL_SNAPSHOT' '$.Snapshot')
        }
        $needle='"ConfigurationVersion":"'+$e.ConfigurationVersion+'"'; $marker='"ConfigurationVersion":"pending"'
        $original=$SnapshotJson.Replace($needle,$marker)
        if (($SnapshotJson.Length-$original.Length) -ne (2*($needle.Length-$marker.Length)) -or $e.ConfigurationVersion -cne ('cfg-'+(Get-TfiAnalysisHash $original))) {
            return (New-TfiAnalysisError 'TFI_ANL_SNAPSHOT' '$.Snapshot')
        }
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $s=ConvertFrom-Json -InputObject $SnapshotJson -DateKind String }
        else { $s=ConvertFrom-Json -InputObject $SnapshotJson }
        if (-not (Test-TfiAnalysisShape $s @('SnapshotVersion','BaseConfigurationVersion','LayerVersions','EffectiveConfiguration','ApplicationConfiguration','ChannelProfile','SourceIdentity','DictionaryDigest','RuleDigest','Terms','Rules')) -or
            $s.SnapshotVersion -isnot [string] -or $s.SnapshotVersion -cne '1.0' -or $s.Terms -isnot [array] -or $s.Terms.Rank -ne 1 -or $s.Terms.Count -gt 256) { return (New-TfiAnalysisError 'TFI_ANL_SNAPSHOT' '$.Snapshot') }
        $cfg=$s.EffectiveConfiguration; $app=$s.ApplicationConfiguration; $profile=$s.ChannelProfile
        if (-not (TFI.Contracts\Test-TfiContract -Contract EffectiveConfiguration -Value $cfg).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ChannelProfile -Value $profile).IsValid) { return (New-TfiAnalysisError 'TFI_ANL_CONTRACT' '$.Snapshot') }
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','PolicyVersion','ConfigurationVersion','ChannelProfileVersion')) {
            if ($cfg.$name -cne $e.$name) { return (New-TfiAnalysisError 'TFI_ANL_LINEAGE' '$.Snapshot') }
        }
        foreach ($name in @('CommunicationChannel','SourceMode','ConfigurationVersion','ChannelProfileVersion')) {
            if ($app.$name -cne $e.$name) { return (New-TfiAnalysisError 'TFI_ANL_LINEAGE' '$.Snapshot') }
        }
        if (-not (Test-TfiAnalysisShape $s.SourceIdentity @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','PortVersion','MaxBatchSize','ReadOnly','RequiresAuthorization','SupportsResume','ObservableEventKinds','SupportedFields','LimitationCodes')) -or
            $s.SourceIdentity.PortVersion -cne '1.0' -or $s.SourceIdentity.ReadOnly -isnot [bool] -or $s.SourceIdentity.RequiresAuthorization -isnot [bool] -or
            $s.SourceIdentity.SupportsResume -isnot [bool] -or -not $s.SourceIdentity.SupportsResume -or
            ($s.SourceIdentity.MaxBatchSize -isnot [int] -and $s.SourceIdentity.MaxBatchSize -isnot [long]) -or
            $s.SourceIdentity.MaxBatchSize -lt 1 -or $s.SourceIdentity.MaxBatchSize -gt 1000 -or $app.MaxBatchSize -gt $s.SourceIdentity.MaxBatchSize) {
            return (New-TfiAnalysisError 'TFI_ANL_SNAPSHOT' '$.Snapshot.SourceIdentity')
        }
        $declared=[ordered]@{SchemaVersion='1.0';Availability='Unknown';CoverageStatus='Unknown'}
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','ReadOnly','RequiresAuthorization','SupportsResume','ObservableEventKinds','SupportedFields','LimitationCodes')) { $declared[$name]=$s.SourceIdentity.$name }
        if (-not (TFI.Contracts\Test-TfiContract -Contract SourceCapabilities -Value ([pscustomobject]$declared)).IsValid) {
            return (New-TfiAnalysisError 'TFI_ANL_CONTRACT' '$.Snapshot.SourceIdentity')
        }
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')) {
            if ($s.SourceIdentity.$name -cne $e.$name) { return (New-TfiAnalysisError 'TFI_ANL_LINEAGE' '$.Snapshot') }
        }
        if ($cfg.AiEnabled -or $cfg.RealCollectionEnabled -or $app.AiEnabled -or $app.RealCollectionEnabled -or
            $cfg.RuleVersion -cne '1.0' -or -not $profile.Enabled -or $profile.CommunicationChannel -cne 'Teams' -or
            $profile.ChannelProfileVersion -cne $e.ChannelProfileVersion -or 'Synthetic' -cnotin $profile.AllowedSourceModes -or
            $profile.GreetingScope -cne 'WholeMessage' -or $s.SourceIdentity.ReadOnly -ne $true -or $s.SourceIdentity.RequiresAuthorization -ne $false) {
            return (New-TfiAnalysisError 'TFI_ANL_POLICY' '$.Snapshot')
        }
        $at=ConvertTo-TfiAnalysisUtc $e.ProcessedAtUtc
        if ($at -lt (ConvertTo-TfiAnalysisUtc $e.ObservedAtUtc) -or $at -lt (ConvertTo-TfiAnalysisUtc $cfg.EffectiveFromUtc) -or
            ($null -ne $cfg.EffectiveUntilUtc -and $at -ge (ConvertTo-TfiAnalysisUtc $cfg.EffectiveUntilUtc))) {
            return (New-TfiAnalysisError 'TFI_ANL_VIGENCY' '$.Input')
        }
        $h3=$null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h3-product-1.0'
        $h2=$h3 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h2-product-1.0')
        $h1=$h2 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h1-product-1.0')
        $terms=[Collections.Generic.List[object]]::new()
        $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($entry in $s.Terms) {
            if (-not (Test-TfiAnalysisShape $entry @('Definition','Origin')) -or $entry.Origin -cnotin @('ProductDefault','ChannelDefault','UserGeneral','UserChannel') -or
                -not (Test-TfiAnalysisTerm $entry.Definition $h3) -or ($entry.Definition.Category -ceq 'NonWork' -and $entry.Origin -cnotin @('UserGeneral','UserChannel')) -or -not $ids.Add($entry.Definition.Id)) { return (New-TfiAnalysisError 'TFI_ANL_TERM' '$.Snapshot.Terms') }
            if ($entry.Definition.Enabled) { $terms.Add($entry.Definition) }
        }
        if ($d.Decision -cin @('Duplicate','Rejected','Inconclusive')) { return [pscustomobject]@{State=$d.Decision;Analysis=$null;Error=$null} }
        if ($d.Decision -ceq 'Accepted') {
            if ($e.EventKind -cne 'Created' -or $e.EventRevision -ne 1 -or $d.ReasonCode -cne 'NewEvent' -or $null -ne $IntegrityRecord.Previous) {
                return (New-TfiAnalysisError 'TFI_ANL_ELIGIBILITY' '$.Integrity')
            }
        } elseif ($d.Decision -ceq 'Correction') {
            $previous=$IntegrityRecord.Previous
            if (-not (Test-TfiAnalysisShape $previous @('EventRevision','EventKind','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','Applied')) -or
                $previous.Applied -isnot [bool] -or -not $previous.Applied -or $previous.EventKind -cnotin @('Created','Edited') -or
                ($previous.EventRevision -isnot [int] -and $previous.EventRevision -isnot [long]) -or $previous.EventRevision -lt 1 -or
                $previous.EventRevision -ge $e.EventRevision -or $previous.PolicyVersion -cne 'poc-synthetic-01' -or
                $previous.ConfigurationVersion -isnot [string] -or $previous.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z' -or
                $previous.ChannelProfileVersion -isnot [string] -or $previous.ChannelProfileVersion -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z' -or
                ($previous.EventKind -ceq 'Created' -and $previous.EventRevision -ne 1) -or
                ($previous.EventKind -ceq 'Edited' -and $previous.EventRevision -lt 2) -or $e.EventKind -cnotin @('Edited','Deleted')) {
                return (New-TfiAnalysisError 'TFI_ANL_ELIGIBILITY' '$.Integrity')
            }
            $reason=if ($e.EventKind -ceq 'Edited') {'EditedRevision'} else {'DeletedRevision'}
            if ($e.EventRevision -gt ($previous.EventRevision+1)) { $reason+='Gap' }
            if ($d.ReasonCode -cne $reason) { return (New-TfiAnalysisError 'TFI_ANL_ELIGIBILITY' '$.Integrity') }
            if ($e.EventKind -ceq 'Deleted') { return [pscustomobject]@{State='Deleted';Analysis=$null;Error=$null} }
        } else { return (New-TfiAnalysisError 'TFI_ANL_ELIGIBILITY' '$.Integrity') }
        $evidence=[Collections.Generic.List[string]]::new(); $limits=[Collections.Generic.List[string]]::new()
        $evidence.Add($(if ($h3) {'LexicalMethodV1_3'} elseif ($h2) {'LexicalMethodV1_2'} elseif ($h1) {'LexicalMethodV1_1'} else {'LexicalMethodV1'})); $limits.Add('LexicalNotSemantic')
        if ($e.FormalMention -cne 'No') { $limits.Add('FormalTargetNotObservable') }
        $reference='Unknown'; $exclusive='Unknown'; $demand='Unknown'
        if ($e.TextStatus -cne 'Known') {
            $limits.Add('Text'+$e.TextStatus)
        } else {
            if ($e.Text -isnot [string] -or $e.Text.Length -gt 16384) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Text') }
            $null=[Text.UTF8Encoding]::new($false,$true).GetByteCount($e.Text)
            $clock=[Diagnostics.Stopwatch]::StartNew()
            # Opt-in por versão da camada de produto; snapshots legados não mudam.
            $guard=$false; $imperativeGuard=$false
            if ($null -ne $s.LayerVersions) {
                $productLayer=$s.LayerVersions.PSObject.Properties['ProductDefault']
                $guard=$null -ne $productLayer -and $productLayer.Value -cin @('sem02-product-1.0','sem03-product-1.0','sem03h1-product-1.0','sem03h2-product-1.0','sem03h3-product-1.0')
                $imperativeGuard=$null -ne $productLayer -and $productLayer.Value -cin @('sem03-product-1.0','sem03h1-product-1.0','sem03h2-product-1.0','sem03h3-product-1.0')
            }
            $demandOutside=$false; $implicitProven=$false; $optionalH2=$false
            $outsideGroups=@{}
            $outsideText=$e.Text
            $meta=$null; $optional=$null; $objectStart=$null
            if ($imperativeGuard) {
                # Restrição apenas às novas expressões de imperativo; não altera as regras SEM-02.
                $optional=New-TfiAnalysisRegex '(?<![\p{L}\p{M}\p{N}_])(?:se\s+(?:quiser|desejar|preferir)|caso\s+(?:queira|deseje|prefira)|opcional(?:mente)?)(?![\p{L}\p{M}\p{N}_])'
                $objectStart=New-TfiAnalysisRegex '\A\s+[\p{L}\p{N}]'
            }
            if ($guard) {
                # Máscara com símbolo não removido pela normalização, sem unir palavras.
                $quotes=New-TfiAnalysisRegex '\u0022[^\u0022]*(?:\u0022|\z)|\u201c[^\u201d]*(?:\u201d|\z)|\u00ab[^\u00bb]*(?:\u00bb|\z)|\u2018[^\u2019]*(?:\u2019|\z)|(?<![\p{L}\p{M}\p{N}_])\u0027[^\u0027]*(?:\u0027|\z)'
                $outsideText=$quotes.Replace($e.Text,[string][char]0xFFFC)
                $meta=New-TfiAnalysisRegex '(?<![\p{L}\p{M}\p{N}_])(?:expressão|expressao|termo|frase|palavras?|comando|instrução|instrucao|exemplo)\s*[:=]?\s*\z'
            }
            if ($h2) {
                $raw=$e.Text.Normalize([Text.NormalizationForm]::FormC).ToLowerInvariant()
                $optionalH2=$optional.IsMatch($raw) -or $raw -cmatch '(?<![\p{L}\p{M}\p{N}_])se\s+voc(?:ê|e)\s+(?:quiser|desejar|preferir)(?![\p{L}\p{M}\p{N}_])'
                # Uma formulação integral curta, objeto nominal unitário e sem metadados incertos.
                # Termos configuráveis são necessários, mas não suficientes para a prova.
                $implicitText=[regex]::Replace($raw,'[ ]+',' ').Trim()
                $vague='(?:isso|isto|aquilo|algo|nada|tudo|hoje|amanhã|urgente|qualquer|outro|outra)'
                $noun='(?!(?:'+$vague+')(?:[ .!]|$))[\p{L}\p{M}]{2,40}'
                $waitRx=New-TfiAnalysisRegex ('\A(?:(?:ainda )?estamos aguardando|aguardamos) seu retorno sobre (?:a|o|as|os) '+$noun+'[.!]?\z')
                $dependencyRx=New-TfiAnalysisRegex ('\A(?:a|o) (?:autorização|aprovação|liberação|fechamento) (?:do|da|dos|das|de) '+$noun+' depende da sua análise[.!]?\z')
                $implicitEligible=$e.ConversationKind -ceq 'Direct' -and $e.Direction -cin @('Received','Sent') -and $e.FormalMention -ceq 'No' -and
                    -not $optionalH2 -and [string]::Equals($outsideText,$e.Text,[StringComparison]::Ordinal)
            }
            $groups=@{}; $hits=@{}; $available=@{}; $protocolGroups=@{}
            $protocolFamilies=@('Thanks','Farewell','Acknowledgment')
            $coverageWork=0
            foreach ($term in $terms) {
                if ($clock.ElapsedMilliseconds -gt 5000) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
                $available[$term.Category]=$true
                $key='{0}:{1}:{2}' -f $term.IgnoreCase,$term.IgnoreAccents,$term.IgnorePunctuation
                if (-not $groups.ContainsKey($key)) {
                    $groups[$key]=[pscustomobject]@{Text=(ConvertTo-TfiAnalysisText $e.Text $term);Spans=@{}}
                }
                $group=$groups[$key]
                $core=ConvertTo-TfiAnalysisText ($term.Pattern.Trim('*')) $term
                if ($core.Length -eq 0) { return (New-TfiAnalysisError 'TFI_ANL_TERM' '$.Snapshot.Terms') }
                $rx=New-TfiAnalysisRegex (Get-TfiAnalysisPattern $term $core $false)
                $matched=$false
                foreach ($m in $rx.Matches($group.Text)) {
                    if ($clock.ElapsedMilliseconds -gt 5000) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
                    if ($term.Category -cin @('PersonalAlias','CollectiveAlias') -and -not (Test-TfiAnalysisAliasMatch $group.Text $m)) { continue }
                    $matched=$true; break
                }
                if (-not $matched) { continue }
                $hits[$term.Category]=$true
                if ($guard -and $term.Category -ceq 'Demand' -and -not $demandOutside) {
                    if (-not $outsideGroups.ContainsKey($key)) { $outsideGroups[$key]=ConvertTo-TfiAnalysisText $outsideText $term }
                    $outside=$outsideGroups[$key]
                    if ($term.Mode -cne 'Glob' -or [string]::Equals($outsideText,$e.Text,[StringComparison]::Ordinal)) {
                        # No Glob, conferir posição do núcleo literal, não a área coberta pelo curinga.
                        $outsideRx=if ($term.Mode -ceq 'Glob') { New-TfiAnalysisRegex (Get-TfiAnalysisPattern $term $core $true) } else { $rx }
                        foreach ($m in $outsideRx.Matches($outside)) {
                            if ($clock.ElapsedMilliseconds -gt 5000) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
                            if ($meta.IsMatch($outside.Substring(0,$m.Index).ToLowerInvariant())) { continue }
                            if ($h2 -and $term.Id -clike 'h2-implicit-*') {
                                if (-not $implicitEligible -or $term.Mode -cne 'Phrase') { continue }
                                $proof=($term.Id -cin @('h2-implicit-wait-01','h2-implicit-wait-02') -and $waitRx.IsMatch($implicitText)) -or
                                    ($term.Id -ceq 'h2-implicit-dependency-01' -and $dependencyRx.IsMatch($implicitText))
                                if (-not $proof) { continue }
                                $implicitProven=$true
                            }
                            if ($imperativeGuard -and $term.Id -clike 'sem03-imp-*') {
                                # Glob deve conter objeto textual após o prefixo; escolhas opcionais não geram demanda nova.
                                if ($term.Mode -cne 'Glob' -or -not $objectStart.IsMatch($outside.Substring($m.Index+$m.Length)) -or
                                    $optional.IsMatch($outside.ToLowerInvariant())) { continue }
                            }
                            $demandOutside=$true; break
                        }
                    }
                }
                if ($h1 -and $term.Category -cin ($protocolFamilies+@('NeutralComplement')) -and $term.Mode -cne 'Glob') {
                    # Cobertura separada por família e pela mesma normalização; nunca consome o curinga.
                    foreach ($family in $protocolFamilies) {
                        if ($term.Category -cne $family -and $term.Category -cne 'NeutralComplement') { continue }
                        $proofKey=$family+':'+$key
                        if (-not $protocolGroups.ContainsKey($proofKey)) {
                            $protocolGroups[$proofKey]=[pscustomobject]@{Family=$family;Text=$group.Text;Spans=@{}}
                        }
                        $proofGroup=$protocolGroups[$proofKey]
                        $cover=New-TfiAnalysisRegex (Get-TfiAnalysisPattern $term $core $true)
                        foreach ($m in $cover.Matches($proofGroup.Text)) {
                            $coverageWork++
                            if ($coverageWork -gt 65536 -or $clock.ElapsedMilliseconds -gt 5000) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
                            if (-not $proofGroup.Spans.ContainsKey($m.Index)) { $proofGroup.Spans[$m.Index]=[Collections.Generic.List[object]]::new() }
                            $proofGroup.Spans[$m.Index].Add([pscustomobject]@{End=($m.Index+$m.Length);Greeting=($term.Category -ceq $family)})
                        }
                    }
                }
                if ($term.Category -cin @('Greeting','NeutralComplement')) {
                    $cover=New-TfiAnalysisRegex (Get-TfiAnalysisPattern $term $core $true)
                    foreach ($m in $cover.Matches($group.Text)) {
                        $coverageWork++
                        if ($coverageWork -gt 65536 -or $clock.ElapsedMilliseconds -gt 5000) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
                        if (-not $group.Spans.ContainsKey($m.Index)) { $group.Spans[$m.Index]=[Collections.Generic.List[object]]::new() }
                        $group.Spans[$m.Index].Add([pscustomobject]@{End=($m.Index+$m.Length);Greeting=($term.Category -ceq 'Greeting')})
                    }
                }
            }
            $map=[ordered]@{Greeting='GreetingDetected';Farewell='FarewellDetected';Thanks='ThanksDetected';Acknowledgment='AcknowledgmentDetected';Demand='DemandTermMatched';Urgency='UrgencyDetected';PersonalAlias='PersonalAlias';CollectiveAlias='CollectiveReference';Interest='RelevantSubject';Technical='TechnicalDetected';NeutralComplement='NeutralComplementDetected'}
            foreach ($category in $map.Keys) { if ($hits.ContainsKey($category)) { $evidence.Add($map[$category]) } }
            $addressed=$hits.ContainsKey('PersonalAlias') -or $hits.ContainsKey('CollectiveAlias')
            if ($addressed) { $reference='Yes'; $limits.Add('AliasNotIdentity') }
            elseif ($available.ContainsKey('PersonalAlias') -and $available.ContainsKey('CollectiveAlias')) { $reference='No' }
            else { $limits.Add('ReferenceTermsAbsent') }
            if ($hits.ContainsKey('PersonalAlias') -and $hits.ContainsKey('CollectiveAlias')) { $limits.Add('ReferenceAmbiguous') }
            $scopedDemand=$false
            if ($h3 -and $optionalH2 -and $hits.ContainsKey('Demand') -and $e.ConversationKind -ceq 'Direct' -and $e.Direction -cin @('Received','Sent') -and $e.FormalMention -ceq 'No' -and
                $raw -cmatch '\A[\p{L}\p{M} ]+\. [\p{L}\p{M} ]+\.?\z' -and
                $raw -cnotmatch '(?<![\p{L}\p{M}\p{N}_])(?:não|nao|nunca|sem)(?![\p{L}\p{M}\p{N}_])') {
                $parts=@([regex]::Split($raw.TrimEnd([char[]]@('.')),'\. '))
                $optRx=New-TfiAnalysisRegex '\A(?:pode|poderia|consegue) (?:revisar|conferir|enviar|validar)(?: urgente)? (?:se (?:quiser|desejar|preferir)|caso (?:queira|deseje|prefira))\z'
                $indRx=New-TfiAnalysisRegex '\A(favor (?:verificar|revisar|encaminhar|atualizar)) (?:o|a|os|as) (?!(?:isso|isto|aquilo|nada|tudo|hoje|amanhã|qualquer|outro|outra|urgente)\z)[\p{L}\p{M}]{2,40}\z'
                if ($parts.Count -eq 2) {
                    for ($i=0;$i -lt 2;$i++) {
                        $m=$indRx.Match($parts[$i])
                        if (-not $m.Success -or -not $optRx.IsMatch($parts[1-$i])) { continue }
                        foreach ($term in $terms) {
                            if ($term.Category -ceq 'Demand' -and $term.Mode -ceq 'Phrase' -and
                                (ConvertTo-TfiAnalysisText $term.Pattern $term) -ceq (ConvertTo-TfiAnalysisText $m.Groups[1].Value $term)) {
                                $scopedDemand=$true; break
                            }
                        }
                    }
                }
            }
            if ($hits.ContainsKey('Demand')) {
                $negation=New-TfiAnalysisRegex '(?<![\p{L}\p{M}\p{N}_])(?:não|nao|nunca|sem)(?![\p{L}\p{M}\p{N}_])'
                if ($h3 -and $scopedDemand) { $demand='Yes'; $evidence.Add('DemandDetected'); $evidence.Add('IndependentDemandProven') }
                elseif ($h2 -and $optionalH2) { $limits.Add('DemandOptionalAmbiguous'); $limits.Add('DemandContextAmbiguous') }
                elseif (($guard -and -not $demandOutside) -or $negation.IsMatch($e.Text.Normalize([Text.NormalizationForm]::FormC).ToLowerInvariant())) { $limits.Add('DemandContextAmbiguous') }
                else { $demand='Yes'; $evidence.Add('DemandDetected'); if ($h2 -and $implicitProven) { $evidence.Add('ImplicitDemandProven') } }
            } else { $limits.Add('DemandAbsenceNotProven') }
            $neutral=$false
            if ($hits.ContainsKey('Greeting')) {
                foreach ($group in $groups.Values) {
                    if (Test-TfiAnalysisNeutral $group) { $neutral=$true; break }
                }
                if ($neutral) { $evidence.Add('NeutralRemainder') }
            }
            if ($clock.ElapsedMilliseconds -gt 5000) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
            $mixed=$addressed -or $e.FormalMention -ceq 'Yes'
            foreach ($cat in @('Demand','Urgency','Interest','Technical','Farewell','Thanks','Acknowledgment')) {
                if ($hits.ContainsKey($cat)) { $mixed=$true }
            }
            if ($mixed) { $exclusive='No' }
            elseif (-not $available.ContainsKey('Greeting')) { $limits.Add('GreetingTermsAbsent') }
            elseif (-not $hits.ContainsKey('Greeting')) { $exclusive='No' }
            elseif (-not $neutral) { $exclusive='No'; $limits.Add('NeutralRemainderNotProven') }
            elseif ($e.FormalMention -ceq 'No' -and $reference -ceq 'No') { $exclusive='Yes'; $demand='No' }
            else { $limits.Add('AddressingUnknown') }
            if ($h1) {
                # Antes de normalizar: aspas, interrogação, @, controles, símbolos e negação não são neutros.
                $safe=$e.Text -cnotmatch '[^\p{L}\p{M}\p{N}\p{Zs},.!]' -and
                    $e.Text.Normalize([Text.NormalizationForm]::FormC).ToLowerInvariant() -cnotmatch '(?<![\p{L}\p{M}\p{N}_])(?:não|nao|nunca|sem)(?![\p{L}\p{M}\p{N}_])'
                if (-not $safe -and $exclusive -ceq 'Yes') { $exclusive='No'; $demand='Unknown' }
                $families=@(@('Greeting')+$protocolFamilies | Where-Object { $hits.ContainsKey($_) })
                $veto=$addressed -or $e.FormalMention -cne 'No' -or $reference -cne 'No'
                foreach ($cat in @('Demand','Urgency','Interest','Technical')) { if ($hits.ContainsKey($cat)) { $veto=$true } }
                if ($safe -and -not $veto -and $families.Count -eq 1 -and $families[0] -cin $protocolFamilies) {
                    $family=$families[0]
                    foreach ($pg in $protocolGroups.Values) {
                        if ($pg.Family -ceq $family -and (Test-TfiAnalysisNeutral $pg)) {
                            $proof=@{Thanks='ExclusiveThanksProven';Farewell='ExclusiveFarewellProven';Acknowledgment='SimpleAcknowledgmentProven'}
                            $evidence.Add($proof[$family]); $exclusive='No'; $demand='No'
                            $null=$limits.Remove('DemandAbsenceNotProven'); break
                        }
                    }
                }
                if ($h3 -and $demand -ceq 'Unknown' -and -not $veto -and $e.Direction -cin @('Received','Sent') -and
                    -not $optionalH2 -and ($safe -or $raw -cmatch '\Aassunto pessoal: [\p{L}\p{M} ]+[.!]?\z')) {
                    # Frases integrais, sem consumir resíduos ou usar curinga como prova.
                    $segments=@([regex]::Split($e.Text.Trim().TrimEnd([char[]]@('.','!')),'[.!] +'))
                    $contentFamilies=[Collections.Generic.List[string]]::new()
                    $valid=$segments.Count -ge 1 -and $segments.Count -le 2
                    if ($valid) {
                        foreach ($segment in $segments) {
                            $segmentFamilies=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                            foreach ($term in $terms) {
                                if ($term.Category -cnotin @('Informational','Social','NonWork','Greeting','Thanks','Farewell','Acknowledgment') -or $term.Mode -ceq 'Glob') { continue }
                                if ($term.Category -cin @('Informational','Social','NonWork') -and $term.Mode -cne 'Exact') { continue }
                                $literal=ConvertTo-TfiAnalysisText $term.Pattern $term
                                if ((ConvertTo-TfiAnalysisText $segment $term) -ceq $literal) { $null=$segmentFamilies.Add($term.Category) }
                            }
                            if ($segmentFamilies.Count -ne 1) { $valid=$false; break }
                            foreach ($family in $segmentFamilies) { $contentFamilies.Add($family) }
                        }
                    }
                    if ($valid -and $contentFamilies.Count -eq $segments.Count) {
                        $distinct=@($contentFamilies | Sort-Object -Unique)
                        $content=$null
                        if ($distinct.Count -eq 1 -and $distinct[0] -cin @('Informational','Social')) { $content=$distinct[0] }
                        elseif ($segments.Count -eq 1 -and $distinct[0] -ceq 'NonWork') { $content='NonWork' }
                        elseif ($distinct.Count -eq 2 -and 'NonWork' -cnotin $distinct -and @($distinct | Where-Object { $_ -cin @('Informational','Social') }).Count -gt 0) { $content='Mixed' }
                        if ($null -ne $content) {
                            $contentProof=@{Informational='InformationalProven';Mixed='MixedProven';Social='SocialProven';NonWork='NonWorkProven'}
                            $evidence.Add($contentProof[$content]); $exclusive='No'
                        }
                    }
                }
                if ($clock.ElapsedMilliseconds -gt 5000) { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
            }
        }
        $row=[ordered]@{}
        foreach ($name in $common) { $row[$name]=$e.$name }
        $row.ProcessedAtUtc=$at.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
        $row.FormalMention=$e.FormalMention; $row.TextReference=$reference; $row.ExclusiveGreeting=$exclusive; $row.DemandSignal=$demand
        $row.EvidenceCodes=$evidence.ToArray(); $row.LimitationCodes=$limits.ToArray()
        $analysis=[pscustomobject]$row
        if (-not (TFI.Contracts\Test-TfiContract -Contract MessageAnalysis -Value $analysis).IsValid) { return (New-TfiAnalysisError 'TFI_ANL_CONTRACT' '$.Analysis') }
        return [pscustomobject]@{State='Available';Analysis=$analysis;Error=$null}
    } catch [Text.RegularExpressions.RegexMatchTimeoutException] { return (New-TfiAnalysisError 'TFI_ANL_LIMIT' '$.Matching') }
      catch { return (New-TfiAnalysisError 'TFI_ANL_INTERNAL' '$') }
}
Export-ModuleMember -Function Get-TfiMessageAnalysis
