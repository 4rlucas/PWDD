$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$files = Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Extension -in @('.ps1','.psm1') }
foreach ($file in $files) {
    $tokens = $null; $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
    if ($errors.Count) { throw "Parser: $($file.FullName): $($errors -join '; ')" }
}
Import-Module (Join-Path $root 'PWDD.Core.psm1') -Force
function Assert-Equal($actual,$expected,[string]$message) {
    if ($actual -ne $expected) { throw "$message - esperado: $expected; recebido: $actual" }
}
$before = @(
    [pscustomobject]@{DeviceID='a';DeviceName='GPU';DriverVersion='1'}
    [pscustomobject]@{DeviceID='b';DeviceName='WiFi';DriverVersion='2'}
    [pscustomobject]@{DeviceID='c';DeviceName='Audio';DriverVersion='3'}
    [pscustomobject]@{DeviceID='d';DeviceName='USB';DriverVersion='4'}
    [pscustomobject]@{DeviceID='e';DeviceName='Net';DriverVersion='5'}
    [pscustomobject]@{DeviceID='f';DeviceName='PCI';DriverVersion='6'}
    [pscustomobject]@{DeviceID='g';DeviceName='Camera';DriverVersion='7'}
)
$after = @(
    [pscustomobject]@{DeviceID='A';DeviceName='GPU';DriverVersion='1';PnpCode=0;PnpStatus='OK'}
    [pscustomobject]@{DeviceID='b';DeviceName='WiFi';DriverVersion='2.1';PnpCode=0;PnpStatus='OK'}
    [pscustomobject]@{DeviceID='c';DeviceName='Audio';DriverVersion='';PnpCode=28;PnpStatus='Error'}
    [pscustomobject]@{DeviceID='e';DeviceName='Net';DriverVersion='5';PnpCode=22;PnpStatus='Error'}
    [pscustomobject]@{DeviceID='f';DeviceName='PCI';DriverVersion='6';PnpCode=43;PnpStatus='Error'}
    [pscustomobject]@{DeviceID='g';DeviceName='Camera';DriverVersion='7';PnpCode=$null;PnpStatus='Unknown'}
    [pscustomobject]@{DeviceID='h';DeviceName='New';DriverVersion='1';PnpCode=28;PnpStatus='Error'}
)
$results = @(Compare-PwddInventory -Before $before -After $after)
Assert-Equal $results.Count 8 'Quantidade de linhas'
foreach ($pair in @(@('a','MESMA VERSAO'),@('b','VERSAO DIFERENTE'),@('c','SEM DRIVER'),@('d','NAO LOCALIZADO PELO ID'),@('e','DESABILITADO'),@('f','ERRO PNP'),@('g','VERIFICAR STATUS PNP'),@('h','NOVO ID - SEM DRIVER'))) {
    Assert-Equal ($results | Where-Object InstanceID -eq $pair[0]).Resultado $pair[1] "Status $($pair[0])"
}
$legacy = @([pscustomobject]@{InstanceID='a';Dispositivo='GPU';VersaoDriver='1'})
Assert-Equal (@(Compare-PwddInventory -Before $legacy -After @($after[0]))[0].Resultado) 'MESMA VERSAO' 'Compatibilidade com inventario 1.0'
# Os testes nao executam pnputil nem alteram drivers.
$path = Join-Path ([IO.Path]::GetTempPath()) ('pwdd-test-' + [guid]::NewGuid().ToString('N') + '.csv')
try {
    $before | Export-Csv -LiteralPath $path -NoTypeInformation -Encoding UTF8
    Assert-Equal @(Import-PwddInventory $path).Count 7 'CSV com virgulas'
    $legacy | Export-Csv -LiteralPath $path -Delimiter ';' -NoTypeInformation -Encoding UTF8
    Assert-Equal @(Import-PwddInventory $path).Count 1 'CSV com ponto e virgula'
} finally { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force } }
Write-Host 'Sintaxe e testes de comparacao/importacao aprovados.' -ForegroundColor Green

# Simula um backup extraido, sem drivers reais, e verifica a CLI em modo somente leitura.
$fake = Join-Path ([IO.Path]::GetTempPath()) ('pwdd-test-' + [guid]::NewGuid().ToString('N'))
$fakeDrivers = Join-Path $fake 'Drivers'
$fakeCsv = Join-Path $fake 'Inventario.csv'
$fakeInf = Join-Path $fakeDrivers 'dummy.inf'
$fakeManifest = Join-Path $fake 'Manifesto_SHA256.csv'
try {
    New-Item -ItemType Directory -Path $fake | Out-Null
    New-Item -ItemType Directory -Path $fakeDrivers | Out-Null
    $before | Export-Csv -LiteralPath $fakeCsv -NoTypeInformation -Encoding UTF8
    'Driver fixture - nunca instalar' | Set-Content -LiteralPath $fakeInf -Encoding ASCII
    $script = Join-Path $root 'PWDD.ps1'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script -Modo Validar -Caminho $fake
    Assert-Equal $LASTEXITCODE 0 'Validacao estrutural legada'
    @(foreach ($file in @($fakeCsv,$fakeInf)) {
        $item = Get-Item -LiteralPath $file
        [pscustomobject]@{
            Caminho = $item.FullName.Substring($fake.Length).TrimStart('\')
            Bytes = $item.Length
            SHA256 = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
        }
    }) | Export-Csv -LiteralPath $fakeManifest -NoTypeInformation -Encoding UTF8
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script -Modo Validar -Caminho $fake
    Assert-Equal $LASTEXITCODE 0 'Validacao do manifesto'
    'Alterado' | Add-Content -LiteralPath $fakeInf -Encoding ASCII
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script -Modo Validar -Caminho $fake
    Assert-Equal $LASTEXITCODE 1 'Deteccao de arquivo alterado'
    Remove-Item -LiteralPath $fakeInf -Force
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script -Modo Validar -Caminho $fake
    Assert-Equal $LASTEXITCODE 1 'Deteccao de arquivo ausente'
} finally {
    # Apenas arquivos e diretorios temporarios criados no proprio teste.
    foreach ($path in @($fakeInf,$fakeManifest,$fakeCsv,$fakeDrivers,$fake)) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    }
}
Write-Host 'Testes de validacao de backup aprovados.' -ForegroundColor Green

# GitHub Actions otherwise propagates the last expected child-process failure.
exit 0
