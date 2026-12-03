#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Name,[switch]$Create,[switch]$AcknowledgeSyntheticGap,[switch]$DrainOnly,
    [ValidateSet('WindowsNative','Embedded')][string]$Provider='WindowsNative',
    [string]$VerifiedBackup,[ValidateRange(32,1024)][int]$MaxDiskMiB=512,[ValidateRange(1,7)][int]$BatchSize=7,[ValidateRange(1,100)][int]$Batches=1)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'PersistentSynthetic.ps1')
$store=Open-TfiPersistence -Name $Name -Create:$Create -Provider $Provider -VerifiedBackup $VerifiedBackup -MaxDiskMiB $MaxDiskMiB
try {
    $session=New-TfiSyntheticPersistenceSession $store
    $instance=$session.Snapshot.SourceIdentity.InstanceId
    # Drenar trabalho que possa ter sido confirmado em uma execução interrompida.
    do { $projection=Invoke-TfiPersistenceProjection $store $instance } while ($projection.Backlog -gt 0)
    $result=[pscustomobject]@{State='Drained';Complete=$false}
    for ($i=0; -not $DrainOnly -and $i -lt $Batches; $i++) {
        $result=Invoke-TfiPersistentBatch $session -ProcessedAtUtc '2026-12-02T13:00:00Z' -BatchSize $BatchSize -AcknowledgeSyntheticGap:$AcknowledgeSyntheticGap
        $projection=Invoke-TfiPersistenceProjection $store $instance
        if ($result.Complete -or $result.State -ceq 'Unavailable') { break }
    }
    $report=Get-TfiPersistenceIndicators $store $instance -PageSize 100
    [pscustomobject]@{Source=$result.State;Complete=$result.Complete;Critical=$report.Critical;Analytical=$report.Analytical
        Backlog=$report.Backlog;Capacity=(Get-TfiPersistenceDiagnostics $store).Capacity;Coverage=$report.CoverageStatus;SourceCoverage=$report.SourceCoverage;Sample=@(
            $report.Rows | Where-Object metric -CIn @('DELIVERY_COUNT','CURRENT_MESSAGE_COUNT','CURRENT_GREETING_COUNT',
                'CURRENT_DEMAND_COUNT','CURRENT_EXCLUSIVE_GREETING_RATE','CURRENT_INCONCLUSIVE_COUNT','DELETE_COUNT') |
            Select-Object metric,scope,value_status,metric_value,metric_numerator,metric_denominator,population,first_utc,last_utc
        )} | ConvertTo-Json -Depth 6
} finally { Close-TfiPersistence $store }
