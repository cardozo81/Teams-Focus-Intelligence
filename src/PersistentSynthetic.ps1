# Composição explícita de laboratório, compartilhada com os gates operacionais.
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Persistence/TFI.Persistence.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.PersistentPipeline/TFI.PersistentPipeline.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSScriptRoot 'adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -ErrorAction Stop
$script:tfiSyntheticRoot=Split-Path $PSScriptRoot -Parent

function Read-TfiSyntheticFixture([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot $Relative),[Text.UTF8Encoding]::new($false,$true)))
}
function New-TfiSyntheticPersistenceSession($Store,$SourceConfiguration=$null,[object[]]$AdditionalTerms=@(),
    [string]$InitialCursor='',$InitialUtc=$null,[scriptblock]$SourceReader=$null) {
    if ($null -eq $SourceConfiguration) { $SourceConfiguration=Read-TfiSyntheticFixture 'config/synthetic.example.json' }
    $command=Get-Command 'TFI.Source.Synthetic\Get-TfiSyntheticBatch'
    $probe=& $command -Configuration $SourceConfiguration -BatchSize 1
    if ($probe.Error) { throw 'TFI_PIPELINE_SOURCE_CONFIGURATION' }
    $cap=$probe.Capabilities
    $cap.Availability='Unknown'; $cap.CoverageStatus='Unknown'; $cap.LimitationCodes=@()
    $port=[pscustomobject]@{PortVersion='1.0';MaxBatchSize=100;Capabilities=$cap}
    if ($null -eq $SourceReader) {
        $SourceReader={
            param($Cursor,$Size)
            & $command -Configuration $SourceConfiguration -Cursor $Cursor -BatchSize $Size
        }.GetNewClosure()
    }
    $general=Read-TfiSyntheticFixture 'config/dictionaries/personal.general.example.json'
    $general.Terms+=@($AdditionalTerms)
    $settings=@{
        ApplicationConfiguration=(Read-TfiSyntheticFixture 'config/application.example.json')
        ChannelProfile=(Read-TfiSyntheticFixture 'config/channel-profiles/teams.synthetic.json')
        ProductDefaults=(Read-TfiSyntheticFixture 'config/dictionaries/product.default.json')
        ChannelDefaults=(Read-TfiSyntheticFixture 'config/dictionaries/teams.default.json')
        UserGeneral=$general
        UserChannel=(Read-TfiSyntheticFixture 'config/dictionaries/personal.teams.example.json')
        AsOfUtc='2026-12-02T12:00:00Z'
    }
    New-TfiPersistentSession -Store $Store -Configuration $settings -SourcePort $port -ReadBatch $SourceReader -InitialCursor $InitialCursor -InitialUtc $InitialUtc
}
