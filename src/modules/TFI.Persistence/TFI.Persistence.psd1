@{
    RootModule = 'TFI.Persistence.psm1'
    ModuleVersion = '0.1.0'
    GUID = 'b992c466-f678-44b7-bfdc-e7445f74da23'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop')
    FunctionsToExport = @(
        'Open-TfiPersistence','Close-TfiPersistence','Get-TfiPersistenceState','Get-TfiPersistenceHistory',
        'Initialize-TfiPersistenceInstance','Save-TfiPersistenceBatch','Invoke-TfiPersistenceProjection',
        'Get-TfiPersistenceIndicators','Get-TfiPersistenceDiagnostics','Backup-TfiPersistence',
        'Restore-TfiPersistence','Clear-TfiPersistenceTelemetry'
    )
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
}
