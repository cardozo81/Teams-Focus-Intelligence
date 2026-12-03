Set-StrictMode -Version Latest
$script:provider=$null
$script:leases=@{}
$script:utf8=[Text.UTF8Encoding]::new($false,$true)
. (Join-Path $PSScriptRoot 'Storage.ps1')
. (Join-Path $PSScriptRoot 'Lifecycle.ps1')
. (Join-Path $PSScriptRoot 'Journal.ps1')
. (Join-Path $PSScriptRoot 'Projection.ps1')

Export-ModuleMember -Function Open-TfiPersistence,Close-TfiPersistence,Get-TfiPersistenceState,Get-TfiPersistenceHistory,
    Initialize-TfiPersistenceInstance,Save-TfiPersistenceBatch,Invoke-TfiPersistenceProjection,Get-TfiPersistenceIndicators,
    Get-TfiPersistenceDiagnostics,Backup-TfiPersistence,Restore-TfiPersistence,Clear-TfiPersistenceTelemetry
