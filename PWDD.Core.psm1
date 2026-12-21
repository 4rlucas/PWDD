# Windows PowerShell 5.1 - funcoes sem alteracoes de sistema.
function Get-PwddField {
    param($Row, [string[]]$Names)
    foreach ($name in $Names) {
        $prop = $Row.PSObject.Properties[$name]
        if ($prop -and -not [string]::IsNullOrWhiteSpace([string]$prop.Value)) { return [string]$prop.Value }
    }
    return ''
}

function Import-PwddInventory {
    param([Parameter(Mandatory=$true)][string]$Path)
    $rows = @(Import-Csv -LiteralPath $Path -ErrorAction Stop)
    if ($rows.Count -gt 0 -and -not ($rows[0].PSObject.Properties.Name -contains 'DeviceID') -and -not ($rows[0].PSObject.Properties.Name -contains 'InstanceID')) {
        $rows = @(Import-Csv -LiteralPath $Path -Delimiter ';' -ErrorAction Stop)
    }
    if ($rows.Count -eq 0 -or (-not ($rows[0].PSObject.Properties.Name -contains 'DeviceID') -and -not ($rows[0].PSObject.Properties.Name -contains 'InstanceID'))) {
        throw 'CSV invalido: esperado DeviceID ou InstanceID.'
    }
    if (-not @($rows | Where-Object { Get-PwddField $_ @('DeviceID','InstanceID') }).Count) { throw 'CSV sem identificadores de dispositivo.' }
    return $rows
}

function Compare-PwddInventory {
    param([object[]]$Before, [object[]]$After)
    $now = @{}
    foreach ($row in $After) {
        $id = Get-PwddField $row @('DeviceID','InstanceID')
        if ($id) { $now[$id] = $row }
    }
    $seen = @{}
    foreach ($old in $Before) {
        $id = Get-PwddField $old @('DeviceID','InstanceID')
        if (-not $id -or $seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $prior = Get-PwddField $old @('DriverVersion','VersaoDriver')
        $curr = $now[$id]
        $version = ''
        $name = ''
        $code = ''
        $pnp = ''
        if ($curr) {
            $version = Get-PwddField $curr @('DriverVersion','VersaoDriver')
            $name = Get-PwddField $curr @('DeviceName','Dispositivo')
            $code = Get-PwddField $curr @('PnpCode','CodigoPnP')
            $pnp = Get-PwddField $curr @('PnpStatus','StatusWindows')
        }
        if (-not $curr) { $result = 'NAO LOCALIZADO PELO ID' }
        elseif ($code -eq '28') { $result = 'SEM DRIVER' }
        elseif ($code -in @('22','29')) { $result = 'DESABILITADO' }
        elseif ($code -and $code -ne '0') { $result = 'ERRO PNP' }
        elseif ($pnp -ne 'OK' -or -not $code) { $result = 'VERIFICAR STATUS PNP' }
        elseif (-not $prior -or -not $version) { $result = 'VERSAO INDISPONIVEL' }
        elseif ($prior -ne $version) { $result = 'VERSAO DIFERENTE' }
        else { $result = 'MESMA VERSAO' }
        [pscustomobject][ordered]@{
            Resultado = $result
            DispositivoAntes = Get-PwddField $old @('DeviceName','Dispositivo')
            DispositivoAgora = $name
            VersaoAntes = $prior
            VersaoAgora = $version
            CodigoPnP = $code
            StatusPnP = $pnp
            InstanceID = $id
        }
    }
    foreach ($id in $now.Keys) {
        if ($seen.ContainsKey($id)) { continue }
        $curr = $now[$id]
        $code = Get-PwddField $curr @('PnpCode','CodigoPnP')
        $pnp = Get-PwddField $curr @('PnpStatus','StatusWindows')
        $result = if ($code -eq '28') { 'NOVO ID - SEM DRIVER' } elseif ($code -and $code -ne '0') { 'NOVO ID - VERIFICAR PNP' } elseif ($pnp -ne 'OK' -or -not $code) { 'NOVO ID - VERIFICAR PNP' } else { 'NOVO ID' }
        [pscustomobject][ordered]@{
            Resultado = $result
            DispositivoAntes = ''
            DispositivoAgora = Get-PwddField $curr @('DeviceName','Dispositivo')
            VersaoAntes = ''
            VersaoAgora = Get-PwddField $curr @('DriverVersion','VersaoDriver')
            CodigoPnP = $code
            StatusPnP = $pnp
            InstanceID = $id
        }
    }
}
Export-ModuleMember -Function Import-PwddInventory,Compare-PwddInventory
