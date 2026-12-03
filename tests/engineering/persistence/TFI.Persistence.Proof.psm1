#requires -Version 5.1
# Prova isolada. Não importar no fluxo operacional.
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$script:proofProvider='Embedded'
$script:proofVersion='3.54.1'

function Set-PersistProofProvider {
    param([ValidateSet('WindowsNative','Embedded')][string]$Provider,[string]$EffectiveVersion)
    if ($EffectiveVersion -notmatch '^3\.\d+\.\d+$') { throw 'Versão efetiva inválida.' }
    $script:proofProvider=$Provider
    $script:proofVersion=$EffectiveVersion
}

function Invoke-PersistSql {
    param($Connection,$Transaction,[string]$Sql,[hashtable]$Values=@{},
        [ValidateSet('Exec','Scalar','Row')][string]$Mode='Exec')
    if ($Connection.GetType().FullName -ceq 'Tfi.Persistence.Proof.NativeConnection') {
        # Hashtable pode reter PSObject criado por cmdlets (ex.: Join-Path).
        # Desembrulhar somente a representação CLR, sem converter tipos ou valores.
        $nativeValues=[Collections.Hashtable]::new($Values.Count,[StringComparer]::Ordinal)
        foreach ($key in $Values.Keys) {
            $item=$Values[$key]
            $nativeValues.Add([string]$key,$null)
            if ($null -ne $item) {
                $nativeValues[[string]$key]=$item.PSObject.BaseObject
            }
        }
        $value=$Connection.Execute($Sql,$nativeValues,$Mode,$Transaction)
        if ($null -ne $value) { return $value }
        return
    }
    $command=$Connection.CreateCommand()
    try {
        $command.CommandText=$Sql
        if ($null -ne $Transaction) { $command.Transaction=$Transaction }
        foreach ($key in $Values.Keys) {
            if ($Sql -cnotmatch ('@'+[regex]::Escape([string]$key)+'(?![A-Za-z0-9_])')) { continue }
            $p=$command.CreateParameter()
            $p.ParameterName='@'+$key
            $p.Value=if ($null -eq $Values[$key]) { [DBNull]::Value } else { $Values[$key] }
            $null=$command.Parameters.Add($p)
        }
        switch ($Mode) {
            'Exec' { $null=$command.ExecuteNonQuery() }
            'Scalar' {
                $v=$command.ExecuteScalar()
                if ($null -ne $v -and $v -ne [DBNull]::Value) { return $v }
            }
            'Row' {
                $reader=$command.ExecuteReader()
                try {
                    if ($reader.Read()) {
                        $row=@{}
                        for ($i=0;$i -lt $reader.FieldCount;$i++) {
                            $row[$reader.GetName($i)]=if ($reader.IsDBNull($i)) { $null } else { $reader.GetValue($i) }
                        }
                        if ($reader.Read()) { throw 'Consulta focal retornou mais de uma linha.' }
                        return $row
                    }
                } finally { $reader.Dispose() }
            }
        }
    } finally { $command.Dispose() }
}

function Open-PersistLab {
    param([string]$Path,[switch]$Initialize,[ValidateSet('WAL','DELETE')][string]$Journal='WAL')
    if ($script:proofProvider -ceq 'WindowsNative') {
        if ($Initialize -and (Test-Path -LiteralPath $Path)) { throw 'Inicialização exige caminho novo.' }
        $c=[Tfi.Persistence.Proof.NativeConnection]::new($Path,[bool]$Initialize)
    } else {
    $builder=[System.Data.SQLite.SQLiteConnectionStringBuilder]::new()
    $builder.DataSource=$Path
    $builder.Pooling=$false
    $builder.DefaultTimeout=2
    if (-not $Initialize) { $builder.FailIfMissing=$true }
    $c=[System.Data.SQLite.SQLiteConnection]::new($builder.ConnectionString)
    }
    try {
        if ($script:proofProvider -ceq 'Embedded') { $c.Open() }
        if ((Invoke-PersistSql $c $null 'SELECT sqlite_version()' @{} Scalar) -cne $script:proofVersion) { throw 'Versão nativa diferente da fixada.' }
        Invoke-PersistSql $c $null 'PRAGMA foreign_keys=ON'
        if ((Invoke-PersistSql $c $null 'PRAGMA foreign_keys' @{} Scalar) -ne 1) { throw 'FK não habilitada.' }
        Invoke-PersistSql $c $null 'PRAGMA busy_timeout=1000'
        $v=Invoke-PersistSql $c $null 'PRAGMA user_version' @{} Scalar
        if ($Initialize) {
            if ($v -ne 0 -or (Invoke-PersistSql $c $null "SELECT count(*) FROM sqlite_master WHERE type='table'" @{} Scalar) -ne 0) { throw 'Inicialização exige base vazia.' }
            if ((Invoke-PersistSql $c $null ('PRAGMA journal_mode='+$Journal) @{} Scalar) -ine $Journal) { throw 'Journal solicitado indisponível.' }
        } elseif ($v -ne 1) { throw 'Versão de esquema incompatível.' }
        Invoke-PersistSql $c $null 'PRAGMA synchronous=FULL'
        if ((Invoke-PersistSql $c $null 'PRAGMA synchronous' @{} Scalar) -ne 2) { throw 'Durabilidade FULL não confirmada.' }
        if ($Initialize) {
            $tx=$c.BeginTransaction()
            try {
                $schema=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'schema-v1.sql'),[Text.UTF8Encoding]::new($false,$true))
                Invoke-PersistSql $c $tx $schema
                $tx.Commit()
            } finally { $tx.Dispose() }
        }
        if ((Invoke-PersistSql $c $null 'PRAGMA user_version' @{} Scalar) -ne 1) { throw 'Esquema não confirmado.' }
        return $c
    } catch { $c.Dispose(); throw }
}

function Add-PersistInstance($C,[string]$Instance) {
    $tx=$C.BeginTransaction()
    try {
        $p=@{i=$Instance}
        Invoke-PersistSql $C $tx "INSERT INTO channel_instance VALUES(@i,'Teams','Synthetic','Synthetic','0.1.0','Synthetic')" $p
        Invoke-PersistSql $C $tx 'INSERT INTO channel_cursor VALUES(@i,0)' $p
        Invoke-PersistSql $C $tx 'INSERT INTO projection_cursor VALUES(@i,0)' $p
        $tx.Commit()
    } finally { $tx.Dispose() }
}

function New-PersistInput {
    param([string]$Instance,[long]$Seq,[string]$Delivery,[string]$Event,[long]$Revision,
        [ValidateSet('Replace','Retract','None')][string]$Action='Replace',$Previous=$null,
        [string]$Group='group-01',[string]$Config='cfg-01',[string]$Period='2026-12-02T03:00:00Z',
        [ValidateSet('Observed','Unknown','Unavailable')][string]$Status='Observed',$Greeting=0,[int]$Alert=0)
    if ($Seq -lt 1 -or $Revision -lt 1 -or @(@($Instance,$Delivery,$Event,$Group,$Config) | Where-Object { [string]::IsNullOrEmpty($_) }).Count) { throw 'Identidade sintética inválida.' }
    if ($Period -cnotmatch '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$') { throw 'Período UTC explícito exigido.' }
    $null=[DateTime]::ParseExact($Period,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture)
    if ($Action -cne 'Replace') { $Status='Unavailable';$Greeting=$null;$Alert=0 }
    if ($Status -cne 'Observed') { $Greeting=$null }
    $fields=[ordered]@{i=$Instance;d=$Delivery;e=$Event;r=$Revision;a=$Action;prev=$Previous;g=$Group;cfg=$Config;day=$Period;vs=$Status;gr=$Greeting;al=$Alert}
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $digest=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $fields -Compress)))).Replace('-','').ToLowerInvariant()) } finally { $sha.Dispose() }
    $p=@{}
    foreach ($k in $fields.Keys) { $p[$k]=$fields[$k] }
    $p.seq=$Seq
    $p.hash=$digest
    return $p
}

function Add-PersistArrival {
    param($C,[hashtable]$P,[switch]$AbortBeforeCommit)
    $P=$P.Clone()
    $tx=$C.BeginTransaction()
    try {
        $cursor=Invoke-PersistSql $C $tx 'SELECT confirmed_seq FROM channel_cursor WHERE instance=@i' $P Scalar
        if ($null -eq $cursor) { throw 'Instância inexistente.' }
        $existing=Invoke-PersistSql $C $tx 'SELECT digest FROM delivery WHERE instance=@i AND delivery_id=@d' $P Scalar
        if ($null -ne $existing -and $existing -cne $P.hash) { throw 'Entrega contraditória.' }
        if ($P.seq -le $cursor) {
            $seen=Invoke-PersistSql $C $tx 'SELECT delivery_id FROM projection_work WHERE instance=@i AND seq=@seq' $P Scalar
            if ($seen -cne $P.d -or $null -eq $existing) { throw 'Replay de posição contraditória.' }
            return 'Replay'
        }
        if ($P.seq -ne ($cursor+1)) { throw 'Lacuna no cursor sintético.' }
        $new=0
        if ($null -eq $existing) {
            $new=1
            Invoke-PersistSql $C $tx 'INSERT INTO logical_event VALUES(@i,@e) ON CONFLICT(instance,event_id) DO NOTHING' $P
            $rev=Invoke-PersistSql $C $tx 'SELECT revision FROM event_revision WHERE instance=@i AND event_id=@e AND revision=@r' $P Scalar
            if ($P.a -cne 'None') {
                if ($null -ne $rev) { throw 'Revisão repetida não pode reaplicar estoque.' }
                $head=Invoke-PersistSql $C $tx 'SELECT revision FROM event_head WHERE instance=@i AND event_id=@e' $P Scalar
                if ($head -ne $P.prev -or ($null -ne $head -and $P.r -le $head) -or ($P.a -ceq 'Retract' -and $null -eq $head)) { throw 'Revisão anterior incompatível.' }
            }
            if ($null -eq $rev) {
                Invoke-PersistSql $C $tx 'INSERT INTO event_revision VALUES(@i,@e,@r,@a,@g,@cfg,@day,@vs,@gr,@al)' $P
            }
            if ($P.a -cne 'None') {
                $P.tomb=[int]($P.a -ceq 'Retract')
                Invoke-PersistSql $C $tx 'INSERT INTO event_head VALUES(@i,@e,@r,@tomb) ON CONFLICT(instance,event_id) DO UPDATE SET revision=excluded.revision,tombstone=excluded.tombstone' $P
                if ($P.al -eq 1) {
                    Invoke-PersistSql $C $tx "INSERT INTO attention_outbox VALUES(@i,@e,@r,'SimulatedPending')" $P
                }
            }
            Invoke-PersistSql $C $tx 'INSERT INTO delivery VALUES(@i,@d,@e,@r,@hash,@a,@g,@cfg,@day)' $P
        }
        $P.new=$new
        Invoke-PersistSql $C $tx 'INSERT INTO projection_work VALUES(@i,@seq,@d,@new)' $P
        Invoke-PersistSql $C $tx 'UPDATE channel_cursor SET confirmed_seq=@seq WHERE instance=@i' $P
        if ($AbortBeforeCommit) { throw 'TFI_PERSIST_ABORT_CRITICAL' }
        $tx.Commit()
        if ($new -eq 1) { return 'Accepted' }
        return 'Replay'
    } finally { $tx.Dispose() }
}

function Add-PersistBalance($C,$Tx,[hashtable]$Row,[int]$DeliveryDelta,[int]$StockDelta) {
    $p=@{i=$Row.instance;g=$Row.group_id;cfg=$Row.config_version;day=$Row.period_utc;d=$DeliveryDelta;n=$StockDelta;o=0;u=0;x=0;gr=0;al=0}
    if ($StockDelta -ne 0) {
        switch -CaseSensitive ($Row.value_status) {
            'Observed' {$p.o=$StockDelta;$p.gr=$StockDelta*[int]$Row.greeting}
            'Unknown' {$p.u=$StockDelta}
            'Unavailable' {$p.x=$StockDelta}
            default {throw 'Estado de valor inválido.'}
        }
        $p.al=$StockDelta*[int]$Row.alert
    }
    Invoke-PersistSql $C $Tx 'INSERT INTO consolidated_metric VALUES(@i,@g,@cfg,@day,0,0,0,0,0,0,0) ON CONFLICT(instance,group_id,config_version,period_utc) DO NOTHING' $p
    Invoke-PersistSql $C $Tx 'UPDATE consolidated_metric SET deliveries=deliveries+@d,current_count=current_count+@n,observed=observed+@o,unknown_count=unknown_count+@u,unavailable=unavailable+@x,greetings=greetings+@gr,alerts=alerts+@al WHERE instance=@i AND group_id=@g AND config_version=@cfg AND period_utc=@day' $p
}

function Invoke-PersistProjection {
    param($C,[string]$Instance,[switch]$AbortBeforeCommit)
    $tx=$C.BeginTransaction()
    try {
        $p=@{i=$Instance}
        $cursor=Invoke-PersistSql $C $tx 'SELECT projected_seq FROM projection_cursor WHERE instance=@i' $p Scalar
        if ($null -eq $cursor) { throw 'Projeção sem instância.' }
        $p.seq=[long]$cursor+1
        $work=Invoke-PersistSql $C $tx 'SELECT w.new_delivery,d.* FROM projection_work w JOIN delivery d USING(instance,delivery_id) WHERE w.instance=@i AND w.seq=@seq' $p Row
        if ($null -eq $work) { return $false }
        if ($work.new_delivery -eq 1) {
            Add-PersistBalance $C $tx $work 1 0
            if ($work.action -cne 'None') {
                $key=@{i=$Instance;e=$work.event_id;r=$work.revision}
                $old=Invoke-PersistSql $C $tx 'SELECT * FROM metric_contribution WHERE instance=@i AND event_id=@e' $key Row
                if ($null -ne $old) {
                    Add-PersistBalance $C $tx $old 0 -1
                    Invoke-PersistSql $C $tx 'DELETE FROM metric_contribution WHERE instance=@i AND event_id=@e' $key
                }
                if ($work.action -ceq 'Replace') {
                    $row=Invoke-PersistSql $C $tx 'SELECT * FROM event_revision WHERE instance=@i AND event_id=@e AND revision=@r' $key Row
                    if ($null -eq $row) { throw 'Revisão ausente.' }
                    Invoke-PersistSql $C $tx 'INSERT INTO metric_contribution SELECT instance,event_id,revision,group_id,config_version,period_utc,value_status,greeting,alert FROM event_revision WHERE instance=@i AND event_id=@e AND revision=@r' $key
                    Add-PersistBalance $C $tx $row 0 1
                }
            }
        }
        Invoke-PersistSql $C $tx 'UPDATE projection_cursor SET projected_seq=@seq WHERE instance=@i' $p
        if ($AbortBeforeCommit) { throw 'TFI_PERSIST_ABORT_PROJECTION' }
        $tx.Commit()
        return $true
    } finally { $tx.Dispose() }
}

Export-ModuleMember -Function Set-PersistProofProvider,Invoke-PersistSql,Open-PersistLab,Add-PersistInstance,New-PersistInput,Add-PersistArrival,Invoke-PersistProjection
