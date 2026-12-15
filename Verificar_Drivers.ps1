$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Write-Host 'VERIFICADOR DE DRIVERS - Windows 10 / 11' -ForegroundColor Cyan
Write-Host 'Diagnostico local, somente leitura. Nenhum driver sera alterado.'
Write-Host 'Consultando dispositivos e drivers...'
try {
    $pc = Get-CimInstance Win32_ComputerSystem
    $os = Get-CimInstance Win32_OperatingSystem
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -ExpandProperty Name) -join '; '
    $devices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop)
    if ($devices.Count -eq 0) { throw 'Nenhum dispositivo retornado pela consulta.' }
    $entities = @{}
    Get-CimInstance Win32_PnPEntity | ForEach-Object {
        if ($_.PNPDeviceID) { $entities[$_.PNPDeviceID] = $_ }
    }
    $drivers = @{}
    Get-CimInstance Win32_PnPSignedDriver | ForEach-Object {
        if ($_.DeviceID) { $drivers[$_.DeviceID] = $_ }
    }
} catch {
    Write-Host "Falha na consulta: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Tente executar o arquivo BAT como administrador. Nenhum diagnostico conclusivo foi produzido.'
    exit 1
}
$descriptions = @{
    1='Configuracao incorreta'; 2='Falha ao carregar driver'; 3='Driver ou recursos com problema';
    10='Dispositivo nao inicia'; 12='Recursos insuficientes'; 14='Reinicio necessario';
    18='Reinstalacao de driver solicitada'; 19='Configuracao do registro incompleta ou danificada';
    21='Remocao em andamento'; 22='Dispositivo desabilitado'; 24='Dispositivo ausente ou com falha';
    28='Driver nao instalado'; 29='Desabilitado pelo firmware'; 31='Windows nao consegue carregar o driver';
    32='Servico de driver desabilitado'; 37='Falha na inicializacao do driver'; 39='Driver ausente ou danificado';
    43='Dispositivo relatou uma falha'; 48='Driver bloqueado'; 52='Falha na verificacao de assinatura';
    56='Configuracao da classe em andamento'
}
$rows = @(foreach ($dev in $devices) {
    $id = $dev.InstanceId
    $ent = $entities[$id]
    $drv = $drivers[$id]
    $name = $dev.FriendlyName
    if (-not $name -and $ent) { $name = $ent.Name }
    if (-not $name) { $name = '(sem nome)' }
    $class = $dev.Class
    if (-not $class -and $ent) { $class = $ent.PNPClass }
    $code = $dev.ConfigManagerErrorCode
    if ($null -eq $code -and $ent) { $code = $ent.ConfigManagerErrorCode }
    if ($null -eq $code) {
        $result = 'VERIFICAR'; $reason = 'Codigo PnP indisponivel; status: ' + $dev.Status
    } elseif ($code -eq 28) {
        $result = 'SEM DRIVER'; $reason = $descriptions[28]
    } elseif ($code -eq 22 -or $code -eq 29) {
        $result = 'DESABILITADO'; $reason = $descriptions[[int]$code]
    } elseif ($code -ne 0) {
        $result = 'ERRO PNP'; $reason = $descriptions[[int]$code]
        if (-not $reason) { $reason = 'Windows reportou um problema no dispositivo' }
    } elseif ($dev.Status -ne 'OK') {
        $result = 'VERIFICAR'; $reason = 'Status PnP: ' + $dev.Status
    } elseif ($class -eq 'Display' -and (($ent.Service -eq 'BasicDisplay') -or ($name -match '(?i)Microsoft.*Basic.*Display|Microsoft.*Video.*Bas|Adaptador.*B.sico.*Microsoft|Adaptador.*V.deo.*B.sico'))) {
        $result = 'GENERICO'; $reason = 'Driver de video basico; verificar driver do fabricante'
    } else {
        $result = 'OK'; $reason = 'Sem erro PnP detectado'
    }
    $hardware = if ($ent) { $ent.HardwareID -join ' | ' } else { '' }
    [pscustomobject][ordered]@{
        Resultado=$result; Dispositivo=$name; Classe=$class; CodigoPnP=$code;
        StatusWindows=$dev.Status; Motivo=$reason; FabricanteDriver=$drv.DriverProviderName;
        VersaoDriver=$drv.DriverVersion; INF=$drv.InfName; HardwareIDs=$hardware; InstanceID=$id
    }
})
$rows = @($rows | Sort-Object Resultado, Classe, Dispositivo)
$issues = @($rows | Where-Object Resultado -ne 'OK')
$missing = @($rows | Where-Object Resultado -eq 'SEM DRIVER').Count
$errors = @($rows | Where-Object Resultado -eq 'ERRO PNP').Count
$disabled = @($rows | Where-Object Resultado -eq 'DESABILITADO').Count
$generic = @($rows | Where-Object Resultado -eq 'GENERICO').Count
$review = @($rows | Where-Object Resultado -eq 'VERIFICAR').Count
$ok = @($rows | Where-Object Resultado -eq 'OK').Count
$summary = @(
    'VERIFICADOR DE DRIVERS - RELATORIO LOCAL'
    ('Data: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
    ('Computador: ' + $env:COMPUTERNAME)
    ('Fabricante / Modelo: ' + $pc.Manufacturer + ' / ' + $pc.Model)
    ('Processador: ' + $cpu)
    ('Windows: ' + $os.Caption + ' | Build ' + $os.BuildNumber + ' | ' + $os.OSArchitecture)
    ('RAM aproximada: ' + [math]::Round($pc.TotalPhysicalMemory / 1GB, 1) + ' GiB')
    ''
    "Dispositivos presentes: $($rows.Count)"
    "OK (sem erro detectado): $ok"
    "Sem driver (codigo 28): $missing"
    "Erros PnP: $errors"
    "Desabilitados: $disabled"
    "Video generico: $generic"
    "Outros a verificar: $review"
    ''
    'LIMITES: nao compara versoes com o fabricante, nao testa funcionamento real e nao detecta hardware nao enumerado. Drivers nativos da Microsoft podem ser corretos. Erros PnP nao significam necessariamente problema de driver.'
    'O relatorio pode conter o nome do computador e identificadores de hardware. Revise antes de compartilhar.'
    ''
    '--- PENDENCIAS ---'
)
$report = @($summary)
if ($issues.Count -eq 0) { $report += 'Nenhuma pendencia PnP detectada.' }
foreach ($item in $issues) {
    $report += @('', ('[' + $item.Resultado + '] ' + $item.Dispositivo),
        ('Classe: ' + $item.Classe + ' | Codigo: ' + $item.CodigoPnP + ' | ' + $item.Motivo),
        ('Hardware IDs: ' + $item.HardwareIDs), ('Instance ID: ' + $item.InstanceID),
        ('Driver: ' + $item.FabricanteDriver + ' | ' + $item.VersaoDriver + ' | ' + $item.INF))
}
$report += @('', '--- INVENTARIO DE DISPOSITIVOS PRESENTES ---')
foreach ($item in $rows) {
    $report += ('[{0}] {1} | {2} | {3} | {4}' -f $item.Resultado,$item.Dispositivo,$item.Classe,$item.FabricanteDriver,$item.VersaoDriver)
}
$folderName = $env:COMPUTERNAME + '_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff')
function Save-Report([string]$base) {
    $dest = Join-Path (Join-Path $base 'Relatorios') $folderName
    New-Item -Path $dest -ItemType Directory -Force | Out-Null
    $report | Set-Content -LiteralPath (Join-Path $dest 'Diagnostico.txt') -Encoding UTF8
    $rows | Export-Csv -LiteralPath (Join-Path $dest 'Inventario.csv') -NoTypeInformation -Encoding UTF8 -UseCulture
    return $dest
}
Write-Host ''
Write-Host "Computador: $($pc.Manufacturer) $($pc.Model)"
Write-Host "Dispositivos presentes: $($rows.Count) | OK: $ok" -ForegroundColor Green
Write-Host "Sem driver: $missing | Erros PnP: $errors" -ForegroundColor $(if (($missing+$errors) -gt 0) {'Red'} else {'Green'})
Write-Host "Desabilitados: $disabled | Video generico: $generic | Verificar: $review" -ForegroundColor $(if (($disabled+$generic+$review) -gt 0) {'Yellow'} else {'Green'})
foreach ($item in $issues) {
    $color = if ($item.Resultado -in @('SEM DRIVER','ERRO PNP')) {'Red'} else {'Yellow'}
    Write-Host ('[{0}] {1} | Codigo: {2}' -f $item.Resultado,$item.Dispositivo,$item.CodigoPnP) -ForegroundColor $color
    if ($item.HardwareIDs) { Write-Host ('  ID: ' + $item.HardwareIDs) }
    else { Write-Host ('  ID: ' + $item.InstanceID) }
}
if ($issues.Count -eq 0) { Write-Host 'Nenhuma pendencia PnP detectada.' -ForegroundColor Green }
Write-Host 'Este teste nao confirma se os drivers sao os mais recentes ou se todos os recursos funcionam.'
try {
    $dest = Save-Report $PSScriptRoot
} catch {
    Write-Warning 'Nao foi possivel gravar junto ao script. Tentando a pasta TEMP do computador.'
    try { $dest = Save-Report $env:TEMP } catch {
        Write-Host "Falha ao salvar: $($_.Exception.Message)" -ForegroundColor Red
        exit 2
    }
}
Write-Host "Relatorios salvos em: $dest" -ForegroundColor Cyan
exit 0
