# Composição local M8; não é uma nova porta de coleta ou motor de configuração.
function Get-TfiMonitorDictionaries($Store,[string]$Name,[string]$Repository) {
    $module=Get-Module TFI.Persistence
    $directory=& $module {
        param($lab,$expected)
        $root=Get-TfiDbRoot $lab $false
        if ($root -ine $expected) { throw 'TFI_MON_ROOT' }
        $folder=Join-Path $root 'dictionaries'
        if (-not (Test-Path -LiteralPath $folder)) { New-TfiPrivateDirectory $folder }
        Assert-TfiPrivateAcl $folder $true
        $folder
    } $Name $Store.Directory
    $layers=@{}
    foreach ($kind in @('general','teams')) {
        $template=Join-Path $Repository ('config/dictionaries/personal.'+$kind+'.example.json')
        $path=& $module {
            param($folder,$kind,$templatePath)
            Assert-TfiPrivateAcl $folder $true
            $file=Join-Path $folder ('personal.'+$kind+'.json')
            Assert-TfiDbFiles $file
            if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
                $bytes=[IO.File]::ReadAllBytes($templatePath)
                $stream=[IO.File]::Open($file,'CreateNew','Write','None')
                try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
            }
            Assert-TfiDbFiles $file
            $file
        } $directory $kind $template
        try {
            # Abrir uma única vez, negar escritor durante a leitura e limitar alocação.
            $stream=[IO.File]::Open($path,'Open','Read','Read')
            try {
                if ($stream.Length -lt 1 -or $stream.Length -gt 262144) { throw 'TFI_MON_DICTIONARY_SIZE' }
                $reader=[IO.BinaryReader]::new($stream)
                $bytes=$reader.ReadBytes([int]$stream.Length)
                if ($bytes.Length -ne $stream.Length) { throw 'TFI_MON_DICTIONARY_SIZE' }
                $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
            } finally { $stream.Dispose() }
            if ($text.Length -eq 0 -or $text[0] -eq [char]0xfeff) { throw 'TFI_MON_DICTIONARY_ENCODING' }
            $layer=ConvertFrom-Json -InputObject $text -ErrorAction Stop
            if ($layer -isnot [pscustomobject]) { throw 'TFI_MON_DICTIONARY_SHAPE' }
            $layers[$kind]=$layer
        } catch {
            # Jamais divulgar termos, aliases, conteúdo JSON ou exceções livres.
            $code=$_.Exception.GetBaseException().Message
            if ($code -cnotin @('TFI_MON_DICTIONARY_SIZE','TFI_MON_DICTIONARY_ENCODING','TFI_MON_DICTIONARY_SHAPE')) { $code='TFI_MON_DICTIONARY_PARSE' }
            throw ($code+'_'+$kind.ToUpperInvariant())
        }
    }
    [pscustomobject]@{Directory=$directory;General=$layers.general;Teams=$layers.teams}
}
function Get-TfiMonitorShortcut($Store,[string]$Name,[ValidateSet('H','R','C','D')][string]$Key) {
    & (Get-Module TFI.Persistence) {
        param($lab,$expected,$key)
        $root=Get-TfiDbRoot $lab $false
        if ($root -ine $expected) { throw 'TFI_MON_ROOT' }
        $target=switch ($key) {
            'C' { $root }
            'D' { Join-Path $root 'dictionaries' }
            'R' { Join-Path $root 'reports' }
            'H' { Join-Path $root 'reports' }
        }
        Assert-TfiPrivateAcl $target $true
        $file=$null
        if ($key -ceq 'H') {
            $file=Join-Path $target 'report.html'
            Assert-TfiDbFiles $file
            if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw 'TFI_MON_REPORT_MISSING' }
        }
        [pscustomobject]@{Directory=$target;File=$file}
    } $Name $Store.Directory $Key
}
function Open-TfiMonitorShortcut($Store,[string]$Name,[ValidateSet('H','R','C','D')][string]$Key) {
    $target=Get-TfiMonitorShortcut $Store $Name $Key
    # Apenas Explorer do Windows, em caminho fixo, somente após tecla explícita.
    $windows=[Environment]::GetFolderPath('Windows')
    $exe=Join-Path $windows 'explorer.exe'
    & (Get-Module TFI.Persistence) { param($path) Assert-TfiLocalPath $path } $exe
    $signature=Get-AuthenticodeSignature -LiteralPath $exe
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '(?i)(^|,\s*)O=Microsoft Corporation(,|$)') { throw 'TFI_MON_SHORTCUT_SIGNATURE' }
    $arguments=if ($target.File) { '/select,"'+$target.File+'"' } else { '"'+$target.Directory+'"' }
    Start-Process -FilePath $exe -ArgumentList $arguments -ErrorAction Stop
}
