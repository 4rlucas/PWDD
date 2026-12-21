# PWDD - preparacao e recuperacao pre/pos-formatacao
[CmdletBinding()]
param(
    [ValidateSet('Menu','Diagnostico','Backup','Validar','Comparar','Restaurar')]
    [string]$Modo = 'Menu',
    [string]$Caminho
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'PWDD.Core.psm1') -Force

function Assert-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Abra o PWDD como administrador para esta operacao.'
    }
}
function Read-PwddPath([string]$Prompt, [string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { $Value = Read-Host $Prompt }
    if ([string]::IsNullOrWhiteSpace($Value)) { throw 'Nenhum caminho informado.' }
    $item = Get-Item -LiteralPath ($Value.Trim().Trim('"')) -ErrorAction Stop
    if ($item.PSProvider.Name -ne 'FileSystem') { throw 'Selecione um caminho do sistema de arquivos.' }
    return $item
}
function Get-PwddInventory {
    $devices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop)
    if ($devices.Count -eq 0) { throw 'Nenhum dispositivo presente foi retornado.' }
    $drivers = @{}
    Get-CimInstance Win32_PnPSignedDriver | ForEach-Object { if ($_.DeviceID) { $drivers[$_.DeviceID] = $_ } }
    $entities = @{}
    Get-CimInstance Win32_PnPEntity | ForEach-Object { if ($_.PNPDeviceID) { $entities[$_.PNPDeviceID] = $_ } }
    foreach ($dev in $devices) {
        $d = $drivers[$dev.InstanceId]
        $e = $entities[$dev.InstanceId]
        $code = $dev.ConfigManagerErrorCode
        if ($null -eq $code -and $e) { $code = $e.ConfigManagerErrorCode }
        [pscustomobject][ordered]@{
            DeviceName = $(if ($dev.FriendlyName) { $dev.FriendlyName } elseif ($e) { $e.Name } else { '(sem nome)' })
            Class = $dev.Class
            Manufacturer = $d.Manufacturer
            DriverProviderName = $d.DriverProviderName
            DriverVersion = $d.DriverVersion
            DriverDate = $d.DriverDate
            InfName = $d.InfName
            DeviceID = $dev.InstanceId
            HardwareIDs = $(if ($e) { $e.HardwareID -join ' | ' } else { '' })
            PnpStatus = $dev.Status
            PnpCode = $code
        }
    }
}
function Get-OptionalInfo([string]$Name, [scriptblock]$Query) {
    try { & $Query } catch { Write-Warning "Consulta indisponivel: $Name ($($_.Exception.Message))" }
}
function Get-PwddHardware {
    [ordered]@{
        Data = (Get-Date -Format 'o')
        Computador = @(Get-OptionalInfo 'Computador' { Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer,Model,SystemType,TotalPhysicalMemory })
        PlacaMae = @(Get-OptionalInfo 'Placa-mae' { Get-CimInstance Win32_BaseBoard | Select-Object Manufacturer,Product,Version })
        CPU = @(Get-OptionalInfo 'CPU' { Get-CimInstance Win32_Processor | Select-Object Name })
        GPU = @(Get-OptionalInfo 'GPU' { Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion })
        Windows = @(Get-OptionalInfo 'Windows' { Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,OSArchitecture })
        BIOS = @(Get-OptionalInfo 'BIOS' { Get-CimInstance Win32_BIOS | Select-Object Manufacturer,SMBIOSBIOSVersion })
        Discos = @(Get-OptionalInfo 'Discos' { Get-Disk | Select-Object Number,FriendlyName,Size,BusType,PartitionStyle,IsBoot,IsSystem,OperationalStatus })
        Rede = @(Get-OptionalInfo 'Rede' { Get-NetAdapter -Physical | Select-Object Name,InterfaceDescription,Status })
        Audio = @(Get-OptionalInfo 'Audio' { Get-PnpDevice -PresentOnly -Class AudioEndpoint | Select-Object FriendlyName,Status })
        TPM = @(Get-OptionalInfo 'TPM' { Get-Tpm | Select-Object TpmPresent,TpmReady,TpmEnabled,TpmActivated })
        SecureBoot = @(Get-OptionalInfo 'Secure Boot' { Confirm-SecureBootUEFI })
        LicencaWindows = @(Get-OptionalInfo 'Ativacao' {
            Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f'" |
                Where-Object PartialProductKey | Select-Object Name,Description,LicenseStatus
        })
    }
}
function Save-PwddSnapshot([string]$Folder) {
    $inventory = @(Get-PwddInventory)
    $inventory | Export-Csv -LiteralPath (Join-Path $Folder 'Inventario.csv') -NoTypeInformation -Encoding UTF8
    Get-PwddHardware | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $Folder 'Hardware.json') -Encoding UTF8
}
function New-PwddReportFolder {
    $name = 'PWDD_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff')
    foreach ($base in @($PSScriptRoot,$env:TEMP)) {
        try {
            $dest = Join-Path (Join-Path $base 'Relatorios') $name
            New-Item -ItemType Directory -Path $dest -Force | Out-Null
            return $dest
        } catch { Write-Warning "Falha ao gravar em $base. Tentando alternativa." }
    }
    throw 'Nao foi possivel criar a pasta de relatorios.'
}
function Invoke-PwddBackup([string]$Path) {
    Assert-Admin
    $target = Read-PwddPath 'Pasta ou unidade de destino (ex.: E:\)' $Path
    if (-not $target.PSIsContainer) { throw 'O destino deve ser uma pasta existente.' }
    if ([IO.Path]::GetPathRoot($target.FullName).TrimEnd('\') -eq $env:SystemDrive) {
        Write-Warning 'Destino na unidade do Windows. Copie o backup para outro dispositivo antes de formatar.'
    }
    $folder = Join-Path $target.FullName ('PWDD-Backup_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff'))
    $driverFolder = Join-Path $folder 'Drivers'
    New-Item -ItemType Directory -Path $folder | Out-Null
    New-Item -ItemType Directory -Path $driverFolder | Out-Null
    Save-PwddSnapshot $folder
    Write-Host 'Exportando os pacotes de drivers de terceiros...' -ForegroundColor Cyan
    & pnputil.exe /export-driver '*' "$driverFolder"
    $rc = $LASTEXITCODE
    if ($rc -ne 0) { throw "Exportacao retornou codigo $rc. Backup incompleto ou com falha. Nao formate." }
    $infs = @(Get-ChildItem -LiteralPath $driverFolder -Recurse -File -Filter '*.inf')
    if ($infs.Count -eq 0) { throw 'Nenhum INF encontrado. Confira a exportacao antes de formatar.' }

    Write-Host 'Criando manifesto SHA-256 dos arquivos...'
    $files = @(Get-ChildItem -LiteralPath $folder -Recurse -File)
    $hashes = @(foreach ($file in $files) {
        [pscustomobject]@{
            Caminho = $file.FullName.Substring($folder.Length).TrimStart('\')
            Bytes = $file.Length
            SHA256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
    })
    $hashes | Export-Csv -LiteralPath (Join-Path $folder 'Manifesto_SHA256.csv') -NoTypeInformation -Encoding UTF8
    Write-Host "Backup criado em: $folder" -ForegroundColor Green
    Write-Host "Arquivos: $($files.Count) | Arquivos INF: $($infs.Count)"
    Write-Host 'Copie a pasta para outro computador e valide a copia antes de formatar.'
    Write-Host 'O backup nao inclui arquivos pessoais, aplicativos, chaves de licenca ou todos os instaladores OEM.'
}
function Test-PwddBackup([string]$Path) {
    $folder = Read-PwddPath 'Pasta do backup EXTRAIDO (contendo Drivers e Inventario.csv)' $Path
    if (-not $folder.PSIsContainer) { throw 'Selecione uma pasta extraida, nao um ZIP.' }
    $driverFolder = Join-Path $folder.FullName 'Drivers'
    $csv = Join-Path $folder.FullName 'Inventario.csv'
    if (-not (Test-Path -LiteralPath $driverFolder -PathType Container) -or -not (Test-Path -LiteralPath $csv -PathType Leaf)) {
        throw 'Estrutura incompleta: esperado Drivers/ e Inventario.csv.'
    }
    $rows = @(Import-PwddInventory $csv)
    $infs = @(Get-ChildItem -LiteralPath $driverFolder -Recurse -File -Filter '*.inf')
    if ($infs.Count -eq 0) { throw 'Nenhum INF encontrado na pasta Drivers.' }
    Write-Host "Linhas do inventario: $($rows.Count) | Arquivos INF: $($infs.Count)"
    $manifest = Join-Path $folder.FullName 'Manifesto_SHA256.csv'
    if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) {
        Write-Warning 'Backup legado sem manifesto: estrutura verificada, mas integridade criptografica nao comprovada.'
        return
    }
    $expected = @(Import-Csv -LiteralPath $manifest)
    if ($expected.Count -eq 0) { throw 'Manifesto vazio.' }
    $root = $folder.FullName.TrimEnd('\') + '\'
    $seen = @{}
    foreach ($row in $expected) {
        if (-not $row.Caminho -or $row.SHA256 -notmatch '^[0-9A-Fa-f]{64}$') { throw 'Entrada invalida no manifesto.' }
        $file = [IO.Path]::GetFullPath((Join-Path $root $row.Caminho))
        if (-not $file.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -or $file -eq $manifest -or $seen.ContainsKey($file)) { throw 'Caminho invalido ou duplicado no manifesto.' }
        $seen[$file] = $true
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Arquivo ausente: $($row.Caminho)" }
        $item = Get-Item -LiteralPath $file
        if ($item.Length -ne [long]$row.Bytes -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $row.SHA256) {
            throw "Arquivo diferente do manifesto: $($row.Caminho)"
        }
    }
    foreach ($file in @(Get-ChildItem -LiteralPath $folder.FullName -Recurse -File)) {
        if ($file.FullName -ne $manifest -and -not $seen.ContainsKey($file.FullName)) { throw "Arquivo sem registro no manifesto: $($file.FullName)" }
    }
    Write-Host "Integridade verificada em $($expected.Count) arquivos do manifesto." -ForegroundColor Green
    Write-Host 'Isto verifica a copia, nao a autenticidade ou compatibilidade dos drivers.'
}
function Invoke-PwddCompare([string]$Path) {
    $file = Read-PwddPath 'Caminho do Inventario.csv PRE-formatacao' $Path
    if ($file.PSIsContainer -or $file.Extension -ne '.csv') { throw 'Selecione um CSV existente.' }
    $before = @(Import-PwddInventory $file.FullName)
    $after = @(Get-PwddInventory)
    $results = @(Compare-PwddInventory -Before $before -After $after)
    $folder = New-PwddReportFolder
    $results | Export-Csv -LiteralPath (Join-Path $folder 'Comparacao.csv') -NoTypeInformation -Encoding UTF8
    $after | Export-Csv -LiteralPath (Join-Path $folder 'Inventario_Pos.csv') -NoTypeInformation -Encoding UTF8
    $results | Group-Object Resultado | Select-Object Name,Count | Format-Table -AutoSize
    $results | Where-Object Resultado -ne 'MESMA VERSAO' | Select-Object Resultado,DispositivoAntes,DispositivoAgora,VersaoAntes,VersaoAgora | Format-Table -AutoSize
    Write-Host "Comparacao salva em: $folder" -ForegroundColor Cyan
    Write-Host 'A comparacao usa Instance ID exato. IDs podem mudar; nao localizado nao significa necessariamente sem driver.'
    Write-Host 'Versao diferente nao significa driver ruim ou desatualizado. Rode o diagnostico PnP.'
}
function Invoke-PwddRestore([string]$Path) {
    Assert-Admin
    $target = Read-PwddPath 'Caminho de uma pasta de driver especifica ou arquivo INF extraido' $Path
    if ($target.PSIsContainer) { $infs = @(Get-ChildItem -LiteralPath $target.FullName -Recurse -File -Filter '*.inf') }
    elseif ($target.Extension -eq '.inf') { $infs = @($target) }
    else { throw 'Selecione uma pasta especifica com INF ou um arquivo INF. Extraia o ZIP antes.' }
    if ($infs.Count -eq 0) { throw 'Nenhum INF encontrado.' }
    Write-Host "Pacotes INF candidatos: $($infs.Count)"
    $infs | Select-Object -ExpandProperty FullName | ForEach-Object { Write-Host $_ }
    Write-Warning 'A restauracao adiciona pacotes ao Driver Store e tenta instalar aqueles que correspondem aos dispositivos. Use somente backups confiaveis e drivers necessarios.'
    if ((Read-Host 'Digite INSTALAR para confirmar') -cne 'INSTALAR') { Write-Host 'Operacao cancelada.'; return }
    if ($target.PSIsContainer) { & pnputil.exe /add-driver (Join-Path $target.FullName '*.inf') /subdirs /install }
    else { & pnputil.exe /add-driver "$($target.FullName)" /install }
    $rc = $LASTEXITCODE
    if ($rc -eq 3010) { Write-Warning 'Reinicie o computador para concluir e rode o diagnostico.' }
    elseif ($rc -ne 0) { throw "PnPUtil retornou codigo $rc. Confira a saida e nao presuma sucesso completo." }
    else { Write-Host 'Operacao retornou sucesso. Rode o diagnostico para validar. O PWDD nao forca drivers de menor prioridade.' -ForegroundColor Green }
}
try {
    if ($Modo -eq 'Menu') {
        Write-Host 'PWDD | Pre e pos-formatacao' -ForegroundColor Cyan
        Write-Host '1 - Diagnostico local e inventario de hardware'
        Write-Host '2 - Backup de drivers e inventario'
        Write-Host '3 - Validar backup extraido'
        Write-Host '4 - Comparar inventario pre/pos-formatacao'
        Write-Host '5 - Restaurar driver selecionado'
        Write-Host '0 - Sair'
        switch (Read-Host 'Escolha uma opcao') {
            '1' { $Modo = 'Diagnostico' }
            '2' { $Modo = 'Backup' }
            '3' { $Modo = 'Validar' }
            '4' { $Modo = 'Comparar' }
            '5' { $Modo = 'Restaurar' }
            '0' { exit 0 }
            default { throw 'Opcao invalida.' }
        }
    }
    switch ($Modo) {
        'Diagnostico' {
            & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Verificar_Drivers.ps1')
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            $folder = New-PwddReportFolder
            Save-PwddSnapshot $folder
            Write-Host "Inventario adicional de hardware em: $folder" -ForegroundColor Cyan
        }
        'Backup' { Invoke-PwddBackup $Caminho }
        'Validar' { Test-PwddBackup $Caminho }
        'Comparar' { Invoke-PwddCompare $Caminho }
        'Restaurar' { Invoke-PwddRestore $Caminho }
    }
} catch {
    Write-Host "Falha: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
exit 0
