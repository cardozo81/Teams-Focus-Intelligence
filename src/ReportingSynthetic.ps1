Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Persistence/TFI.Persistence.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Insights/TFI.Insights.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Metrics/TFI.Metrics.psd1') -ErrorAction Stop

function Get-TfiSyntheticInsights($Store,[string]$Instance,[int]$PageSize=250) {
    $queryCommand=Get-Command 'TFI.Persistence\Get-TfiPersistenceIndicators'
    $diagnosticCommand=Get-Command 'TFI.Persistence\Get-TfiPersistenceDiagnostics'
    $read={ param($query) & $queryCommand -Store $Store @query }.GetNewClosure()
    $diagnostics={ & $diagnosticCommand -Store $Store }.GetNewClosure()
    Get-TfiInsightsSnapshot -ReadPage $read -ReadDiagnostics $diagnostics -Catalog (Get-TfiMetricCatalog) -Instance $Instance -PageSize $PageSize
}
