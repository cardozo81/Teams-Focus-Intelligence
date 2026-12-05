# Composição explícita de laboratório, compartilhada com os gates operacionais.
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.Persistence/TFI.Persistence.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSScriptRoot 'modules/TFI.PersistentPipeline/TFI.PersistentPipeline.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSScriptRoot 'adapters/input/TFI.Source.Synthetic/TFI.Source.Synthetic.psd1') -ErrorAction Stop
$script:tfiSyntheticRoot=Split-Path $PSScriptRoot -Parent

function Read-TfiSyntheticFixture([string]$Relative) {
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $script:tfiSyntheticRoot $Relative),[Text.UTF8Encoding]::new($false,$true)))
}
function New-TfiSyntheticPersistenceSession($Store,$SourceConfiguration=$null,[object[]]$AdditionalTerms=@(),
    [string]$InitialCursor='',$InitialUtc=$null,[scriptblock]$SourceReader=$null,
    $UserGeneral=$null,$UserChannel=$null,$AsOfUtc='2026-12-02T12:00:00Z',[string]$ProductProfile='product-01') {
    # Catálogo fechado: não interpretar o parâmetro como caminho, comando ou expressão.
    $productPath=switch -CaseSensitive ($ProductProfile) {
        'product-01' { 'config/dictionaries/product.default.json' }
        'sem02-product-1.0' { 'config/dictionaries/product.sem02.synthetic.json' }
        'sem03-product-1.0' { 'config/dictionaries/product.sem03.synthetic.json' }
        'sem03h1-product-1.0' { 'config/dictionaries/product.sem03h1.synthetic.json' }
        'sem03h2-product-1.0' { 'config/dictionaries/product.sem03h2.synthetic.json' }
        'sem03h3-product-1.0' { 'config/dictionaries/product.sem03h3.synthetic.json' }
        default { throw 'TFI_PIPELINE_PRODUCT_PROFILE' }
    }
    $product=Read-TfiSyntheticFixture $productPath
    if ($product.Version -cne $ProductProfile -or $product.Scope -cne 'ProductDefault') { throw 'TFI_PIPELINE_PRODUCT_PROFILE' }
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
    # As chamadas históricas conservam as camadas e o relógio de laboratório originais.
    $general=if ($null -eq $UserGeneral) { Read-TfiSyntheticFixture 'config/dictionaries/personal.general.example.json' } else { $UserGeneral.PSObject.Copy() }
    $channel=if ($null -eq $UserChannel) { Read-TfiSyntheticFixture 'config/dictionaries/personal.teams.example.json' } else { $UserChannel }
    $general.Terms+=@($AdditionalTerms)
    $settings=@{
        ApplicationConfiguration=(Read-TfiSyntheticFixture 'config/application.example.json')
        ChannelProfile=(Read-TfiSyntheticFixture 'config/channel-profiles/teams.synthetic.json')
        ProductDefaults=$product
        ChannelDefaults=(Read-TfiSyntheticFixture 'config/dictionaries/teams.default.json')
        UserGeneral=$general
        UserChannel=$channel
        AsOfUtc=$AsOfUtc
    }
    New-TfiPersistentSession -Store $Store -Configuration $settings -SourcePort $port -ReadBatch $SourceReader -InitialCursor $InitialCursor -InitialUtc $InitialUtc
}
