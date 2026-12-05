Set-StrictMode -Version Latest

function ConvertTo-TfiMonitorSettings {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Value)
    $fields=@('Schema','FromUtc','PollSeconds','MaxBackoffSeconds','ReportSeconds','BatchSize','AcknowledgeSyntheticGap')
    if ($Value -isnot [pscustomobject]) { throw 'TFI_MON_SETTINGS' }
    $names=@($Value.PSObject.Properties.Name)
    $allowed=$fields+@('ProductProfile')
    if (@($fields | Where-Object { $_ -cnotin $names }).Count -ne 0 -or
        @($names | Where-Object { $_ -cnotin $allowed }).Count -ne 0) { throw 'TFI_MON_SETTINGS' }
    # Ausência do campo novo mantém identidade e comportamento dos arquivos 1.0 anteriores.
    $productProfile='product-01'
    if ('ProductProfile' -cin $names) {
        if ($Value.ProductProfile -isnot [string] -or $Value.ProductProfile -cnotin @('product-01','sem02-product-1.0','sem03-product-1.0','sem03h1-product-1.0','sem03h2-product-1.0','sem03h3-product-1.0')) { throw 'TFI_MON_SETTINGS' }
        $productProfile=$Value.ProductProfile
    }
    if ($Value.Schema -cne 'TFI.Monitor/1.0' -or $Value.AcknowledgeSyntheticGap -isnot [bool]) { throw 'TFI_MON_SETTINGS' }
    foreach ($name in @('PollSeconds','MaxBackoffSeconds','ReportSeconds','BatchSize')) {
        if ($Value.$name -isnot [int] -and $Value.$name -isnot [long]) { throw 'TFI_MON_SETTINGS' }
    }
    if ($Value.PollSeconds -lt 1 -or $Value.PollSeconds -gt 60 -or
        $Value.MaxBackoffSeconds -lt $Value.PollSeconds -or $Value.MaxBackoffSeconds -gt 300 -or
        $Value.ReportSeconds -lt 5 -or $Value.ReportSeconds -gt 600 -or
        $Value.BatchSize -lt 1 -or $Value.BatchSize -gt 7) { throw 'TFI_MON_SETTINGS' }
    $start=$null
    if ($null -ne $Value.FromUtc) {
        $at=[datetimeoffset]::MinValue
        if ($Value.FromUtc -isnot [string] -or $Value.FromUtc -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z' -or
            -not [datetimeoffset]::TryParseExact($Value.FromUtc,"yyyy-MM-dd'T'HH:mm:ss'Z'",[Globalization.CultureInfo]::InvariantCulture,
                [Globalization.DateTimeStyles]::AssumeUniversal,[ref]$at) -or $at.Year -lt 2000 -or $at.Year -gt 2090) { throw 'TFI_MON_FROM_UTC' }
        $start=$at.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",[Globalization.CultureInfo]::InvariantCulture)
    }
    [pscustomobject]@{Schema=$Value.Schema;FromUtc=$start;PollSeconds=[int]$Value.PollSeconds
        MaxBackoffSeconds=[int]$Value.MaxBackoffSeconds;ReportSeconds=[int]$Value.ReportSeconds
        BatchSize=[int]$Value.BatchSize;AcknowledgeSyntheticGap=$Value.AcknowledgeSyntheticGap;ProductProfile=$productProfile}
}

function New-TfiMonitorResult($Status,[string]$State,[bool]$Completed,[int]$PreviousFailures,[int]$PollSeconds,[int]$MaxBackoffSeconds) {
    $failures=0
    $delay=$PollSeconds
    if ($State -cin @('Unavailable','AdmissionBlocked','RecoveryBlocked')) {
        $failures=[Math]::Min(16,$PreviousFailures+1)
        $delay=[int][Math]::Min($MaxBackoffSeconds,$PollSeconds*[Math]::Pow(2,[Math]::Min(8,$failures)))
    }
    [pscustomobject]@{State=$State;Completed=$Completed;Failures=$failures;DelaySeconds=$delay
        Critical=$Status.Critical;Analytical=$Status.Analytical;Generation=$Status.Generation
        Backlog=$Status.Critical-$Status.Analytical;Availability=$Status.Availability}
}

function Invoke-TfiMonitorStep {
    [CmdletBinding()]
    param([Parameter(Mandatory)][scriptblock]$ReadStatus,[Parameter(Mandatory)][scriptblock]$Drain,
        [Parameter(Mandatory)][scriptblock]$Collect,[bool]$Completed=$false,
        [ValidateRange(0,16)][int]$PreviousFailures=0,[ValidateRange(1,60)][int]$PollSeconds=2,
        [ValidateRange(1,300)][int]$MaxBackoffSeconds=30)
    $ErrorActionPreference='Stop'
    if ($MaxBackoffSeconds -lt $PollSeconds) { throw 'TFI_MON_SETTINGS' }
    $status=& $ReadStatus
    $state='Idle'
    try {
        if ($status.RecoveryBlocked) { $state='RecoveryBlocked' }
        else {
            # Drenar primeiro; uma unidade limitada por rodada. Não coletar se a fila anterior não terminou.
            if ($status.Critical -gt $status.Analytical) {
                $null=& $Drain
                $status=& $ReadStatus
                $state='Draining'
            }
            if ($status.RecoveryBlocked) { $state='RecoveryBlocked' }
            elseif ($status.Critical -gt $status.Analytical) { $state='Draining' }
            elseif ($Completed) { $state='Completed' }
            elseif ($status.AdmissionBlocked) { $state='AdmissionBlocked' }
            else {
                $batch=& $Collect
                $Completed=[bool]$batch.Complete
                $state=$batch.State
                if ($state -cnotin @('Available','Completed','Unavailable','GapAcknowledged')) { throw 'TFI_MON_BATCH_STATE' }
                $status=& $ReadStatus
                if ($status.Critical -gt $status.Analytical -and -not $status.RecoveryBlocked) {
                    $null=& $Drain
                    $status=& $ReadStatus
                }
                if ($status.RecoveryBlocked) { $state='RecoveryBlocked' }
            }
        }
    } catch {
        $code=$_.Exception.GetBaseException().Message
        switch -CaseSensitive ($code) {
            'TFI_DB_DISK_PRESSURE' { $state='AdmissionBlocked' }
            'TFI_DB_BACKLOG' { $state='AdmissionBlocked' }
            'TFI_DB_DISK_RECOVERY_BLOCKED' { $state='RecoveryBlocked' }
            default { throw }
        }
        $status=& $ReadStatus
    }
    New-TfiMonitorResult $status $state $Completed $PreviousFailures $PollSeconds $MaxBackoffSeconds
}
Export-ModuleMember -Function Invoke-TfiMonitorStep,ConvertTo-TfiMonitorSettings
