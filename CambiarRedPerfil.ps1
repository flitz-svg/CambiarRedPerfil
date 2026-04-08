# =============================================================================
#  CambiarRedPerfil.ps1
#  Cambia entre perfil ETH (IP fija), WiFi (IP fija) o DHCP con un menú GUI
#  Ejecutar como Administrador
# =============================================================================

# ─────────────────────────────────────────────────────────────────────────────
#  CONFIGURACIÓN — editá estos valores con los tuyos
# ─────────────────────────────────────────────────────────────────────────────

# Nombre exacto de tus adaptadores (ejecutá Get-NetAdapter en PowerShell para verlos)
$AdaptadorETH  = "Ethernet"
$AdaptadorWiFi = "Wi-Fi"

# Nombre de la red WiFi específica del trabajo
$NombreWiFi = "NombreDeTuRedWiFi"       # Ej: "Oficina-Corp", "Trabajo-5G"

# ── Perfil ETH ────────────────────────────────────────────────────────────────
$ETH_IP      = "192.168.1.100"           # Tu IP fija por Ethernet
$ETH_Prefijo = "255.255.255.0"           # O usar prefijo numérico: 24
$ETH_GW      = "192.168.1.1"            # Gateway Ethernet
$ETH_DNS1    = "8.8.8.8"               # DNS primario ETH
$ETH_DNS2    = "8.8.4.4"               # DNS secundario ETH

# ── Perfil WiFi ───────────────────────────────────────────────────────────────
$WIFI_IP      = "192.168.1.101"          # Tu IP fija por WiFi
$WIFI_Prefijo = "255.255.255.0"          # O usar prefijo numérico: 24
$WIFI_GW      = "192.168.1.1"           # Gateway WiFi
$WIFI_DNS1    = "8.8.8.8"              # DNS primario WiFi
$WIFI_DNS2    = "8.8.4.4"              # DNS secundario WiFi

# =============================================================================
#  FIN DE CONFIGURACIÓN — no necesitás tocar nada más abajo
# =============================================================================

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ── Auto-elevación: si no corre como admin, se relanza con UAC ───────────────
$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)

if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -ArgumentList (
        '-ExecutionPolicy Bypass -File "{0}"' -f $MyInvocation.MyCommand.Path
    ) -Verb RunAs
    exit
}

# ── Función: aplicar IP fija ──────────────────────────────────────────────────
function Get-MascaraDesdeConfiguracion {
    param([string]$Prefijo)
    # Si ya es máscara dotted (ej: 255.255.255.0), devolverla directo
    if ($Prefijo -match '^\d+\.\d+\.\d+\.\d+$') { return $Prefijo }
    # Si es prefijo numérico (ej: 24), convertir a máscara
    $n = [int]$Prefijo
    $bits = ('1' * $n).PadRight(32, '0')
    return (0..3 | ForEach-Object { [Convert]::ToInt32($bits.Substring($_ * 8, 8), 2) }) -join '.'
}

function Set-IPFija {
    param(
        [string]$Adaptador,
        [string]$IP,
        [string]$Prefijo,
        [string]$Gateway,
        [string]$DNS1,
        [string]$DNS2
    )

    $iface = Get-NetIPInterface -InterfaceAlias $Adaptador -AddressFamily IPv4 -ErrorAction SilentlyContinue
    if ($null -eq $iface) {
        throw "No se encontró el adaptador '$Adaptador'. Verificá el nombre en la sección de configuración."
    }

    $Mascara = Get-MascaraDesdeConfiguracion -Prefijo $Prefijo

    # Asignar IP estática (desactiva DHCP automáticamente)
    $r = netsh interface ip set address "$Adaptador" static $IP $Mascara $Gateway 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Error al asignar IP: $r" }

    # Asignar DNS primario
    $r = netsh interface ip set dns "$Adaptador" static $DNS1 primary 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Error al asignar DNS primario: $r" }

    # Agregar DNS secundario
    netsh interface ip add dns "$Adaptador" $DNS2 index=2 | Out-Null
}

# ── Función: registrar en el Visor de Eventos ────────────────────────────────
function Write-EventoRed {
    param([string]$Mensaje, [string]$Tipo = "Information")
    $source = "CambiarRedPerfil"
    if (-not [System.Diagnostics.EventLog]::SourceExists($source)) {
        New-EventLog -LogName Application -Source $source -ErrorAction SilentlyContinue
    }
    Write-EventLog -LogName Application -Source $source -EventId 1000 `
                   -EntryType $Tipo -Message $Mensaje -ErrorAction SilentlyContinue
}

# ── Función: restaurar DHCP ───────────────────────────────────────────────────
function Set-DHCP {
    param([string]$Adaptador)

    $iface = Get-NetIPInterface -InterfaceAlias $Adaptador -AddressFamily IPv4 -ErrorAction SilentlyContinue
    if ($null -eq $iface) { return }

    # Para static→DHCP los cmdlets funcionan correctamente (el problema era el camino inverso)
    Set-NetIPInterface         -InterfaceAlias $Adaptador -Dhcp Enabled
    Set-DnsClientServerAddress -InterfaceAlias $Adaptador -ResetServerAddresses
}

# ── Función: obtener IP actual de un adaptador ────────────────────────────────
function Get-CurrentIP {
    param([string]$Adaptador)
    $addr = Get-NetIPAddress -InterfaceAlias $Adaptador -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.PrefixOrigin -ne "WellKnown" } |
            Select-Object -First 1
    if ($addr) { return "$($addr.IPAddress)/$($addr.PrefixLength)" }
    return "sin IP"
}

# ── Función: detectar modo DHCP ───────────────────────────────────────────────
function Get-ModoRed {
    param([string]$Adaptador)
    $iface = Get-NetIPInterface -InterfaceAlias $Adaptador -AddressFamily IPv4 -ErrorAction SilentlyContinue
    if ($null -eq $iface) { return "no disponible" }
    if ($iface.Dhcp -eq "Enabled") { return "DHCP" }
    return "IP fija"
}

# ═══════════════════════════════════════════════════════════════════════════════
#  INTERFAZ GRÁFICA
# ═══════════════════════════════════════════════════════════════════════════════

$form = New-Object System.Windows.Forms.Form
$form.Text            = "Perfiles de red"
$form.Size            = New-Object System.Drawing.Size(420, 530)
$form.StartPosition   = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox     = $false
$form.Font            = New-Object System.Drawing.Font("Segoe UI", 9)
$form.BackColor       = [System.Drawing.Color]::FromArgb(245, 245, 245)

# ── Título ────────────────────────────────────────────────────────────────────
$lblTitulo = New-Object System.Windows.Forms.Label
$lblTitulo.Text      = "Cambiar perfil de red"
$lblTitulo.Font      = New-Object System.Drawing.Font("Segoe UI", 13, [System.Drawing.FontStyle]::Bold)
$lblTitulo.Location  = New-Object System.Drawing.Point(20, 20)
$lblTitulo.Size      = New-Object System.Drawing.Size(380, 30)
$form.Controls.Add($lblTitulo)

# ── Estado actual ─────────────────────────────────────────────────────────────
$ipETH   = Get-CurrentIP  -Adaptador $AdaptadorETH
$modoETH = Get-ModoRed    -Adaptador $AdaptadorETH
$ipWiFi  = Get-CurrentIP  -Adaptador $AdaptadorWiFi
$modoWiFi= Get-ModoRed    -Adaptador $AdaptadorWiFi

$lblEstado = New-Object System.Windows.Forms.Label
$lblEstado.Text     = "ETH: $ipETH ($modoETH)   |   WiFi: $ipWiFi ($modoWiFi)"
$lblEstado.Font     = New-Object System.Drawing.Font("Segoe UI", 8)
$lblEstado.ForeColor= [System.Drawing.Color]::Gray
$lblEstado.Location = New-Object System.Drawing.Point(20, 55)
$lblEstado.Size     = New-Object System.Drawing.Size(380, 20)
$form.Controls.Add($lblEstado)

# ── Separador ─────────────────────────────────────────────────────────────────
$sep = New-Object System.Windows.Forms.Label
$sep.BorderStyle = "Fixed3D"
$sep.Location    = New-Object System.Drawing.Point(20, 82)
$sep.Size        = New-Object System.Drawing.Size(375, 2)
$form.Controls.Add($sep)

# ── Helper: crear botón de perfil ────────────────────────────────────────────
function New-PerfilBoton {
    param($Titulo, $Detalle, $Top, $Color, $TextColor)
    $panel = New-Object System.Windows.Forms.Button
    $panel.FlatStyle  = "Flat"
    $panel.FlatAppearance.BorderSize  = 1
    $panel.FlatAppearance.BorderColor = $Color
    $panel.BackColor  = [System.Drawing.Color]::White
    $panel.ForeColor  = [System.Drawing.Color]::FromArgb(30,30,30)
    $panel.Location   = New-Object System.Drawing.Point(20, $Top)
    $panel.Size       = New-Object System.Drawing.Size(375, 70)
    $panel.TextAlign  = "MiddleLeft"
    $panel.Padding    = New-Object System.Windows.Forms.Padding(12, 0, 0, 0)
    $panel.Cursor     = [System.Windows.Forms.Cursors]::Hand

    $lbl1 = New-Object System.Windows.Forms.Label
    $lbl1.Text      = $Titulo
    $lbl1.Font      = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
    $lbl1.ForeColor = $TextColor
    $lbl1.Location  = New-Object System.Drawing.Point(12, 12)
    $lbl1.Size      = New-Object System.Drawing.Size(350, 22)
    $lbl1.BackColor = [System.Drawing.Color]::Transparent

    $lbl2 = New-Object System.Windows.Forms.Label
    $lbl2.Text      = $Detalle
    $lbl2.Font      = New-Object System.Drawing.Font("Segoe UI", 8)
    $lbl2.ForeColor = [System.Drawing.Color]::Gray
    $lbl2.Location  = New-Object System.Drawing.Point(12, 36)
    $lbl2.Size      = New-Object System.Drawing.Size(350, 20)
    $lbl2.BackColor = [System.Drawing.Color]::Transparent

    # Reenviar clicks de las labels al botón padre
    $lbl1.Add_MouseClick({ $panel.PerformClick() }.GetNewClosure())
    $lbl2.Add_MouseClick({ $panel.PerformClick() }.GetNewClosure())

    $panel.Controls.Add($lbl1)
    $panel.Controls.Add($lbl2)

    return $panel
}

# ── Botón: perfil ETH ─────────────────────────────────────────────────────────
$btnETH = New-PerfilBoton `
    -Titulo    "Ethernet — IP fija" `
    -Detalle   "IP: $ETH_IP  |  GW: $ETH_GW  |  DNS: $ETH_DNS1" `
    -Top       100 `
    -Color     ([System.Drawing.Color]::FromArgb(0, 120, 212)) `
    -TextColor ([System.Drawing.Color]::FromArgb(0, 84, 166))

$btnETH.Add_Click({
    try {
        Set-IPFija -Adaptador $AdaptadorETH -IP $ETH_IP -Prefijo $ETH_Prefijo `
                   -Gateway $ETH_GW -DNS1 $ETH_DNS1 -DNS2 $ETH_DNS2
        Set-DHCP -Adaptador $AdaptadorWiFi
        Write-EventoRed "Perfil Ethernet activado. IP: $ETH_IP / $ETH_Prefijo | GW: $ETH_GW | DNS: $ETH_DNS1, $ETH_DNS2. Wi-Fi establecido en DHCP."
        [System.Windows.Forms.MessageBox]::Show(
            "Perfil ETH aplicado correctamente.`nIP: $ETH_IP / $ETH_Prefijo`nGateway: $ETH_GW`n`nWiFi restaurado a DHCP.",
            "Listo", "OK", "Information")
        $form.Close()
    } catch {
        Write-EventoRed "Error al aplicar perfil Ethernet: $_" -Tipo "Error"
        [System.Windows.Forms.MessageBox]::Show("Error: $_", "Fallo", "OK", "Error")
    }
})
$form.Controls.Add($btnETH)

# ── Botón: perfil WiFi ────────────────────────────────────────────────────────
$btnWiFi = New-PerfilBoton `
    -Titulo    "WiFi — IP fija ($NombreWiFi)" `
    -Detalle   "IP: $WIFI_IP  |  GW: $WIFI_GW  |  DNS: $WIFI_DNS1" `
    -Top       185 `
    -Color     ([System.Drawing.Color]::FromArgb(16, 137, 62)) `
    -TextColor ([System.Drawing.Color]::FromArgb(13, 100, 45))

$btnWiFi.Add_Click({
    try {
        Set-IPFija -Adaptador $AdaptadorWiFi -IP $WIFI_IP -Prefijo $WIFI_Prefijo `
                   -Gateway $WIFI_GW -DNS1 $WIFI_DNS1 -DNS2 $WIFI_DNS2
        Set-DHCP -Adaptador $AdaptadorETH
        Write-EventoRed "Perfil Wi-Fi activado. IP: $WIFI_IP / $WIFI_Prefijo | GW: $WIFI_GW | DNS: $WIFI_DNS1, $WIFI_DNS2. Ethernet establecido en DHCP."
        [System.Windows.Forms.MessageBox]::Show(
            "Perfil WiFi aplicado correctamente.`nIP: $WIFI_IP / $WIFI_Prefijo`nGateway: $WIFI_GW`n`nEthernet restaurado a DHCP.",
            "Listo", "OK", "Information")
        $form.Close()
    } catch {
        Write-EventoRed "Error al aplicar perfil Wi-Fi: $_" -Tipo "Error"
        [System.Windows.Forms.MessageBox]::Show("Error: $_", "Fallo", "OK", "Error")
    }
})
$form.Controls.Add($btnWiFi)

# ── Botón: DHCP solo Ethernet ─────────────────────────────────────────────────
$btnDHCP_ETH = New-PerfilBoton `
    -Titulo    "DHCP — solo Ethernet" `
    -Detalle   "Ethernet vuelve a IP automatica; Wi-Fi sin cambios" `
    -Top       270 `
    -Color     ([System.Drawing.Color]::FromArgb(150, 150, 150)) `
    -TextColor ([System.Drawing.Color]::FromArgb(80, 80, 80))

$btnDHCP_ETH.Add_Click({
    try {
        Set-DHCP -Adaptador $AdaptadorETH
        Write-EventoRed "Ethernet establecido en DHCP."
        [System.Windows.Forms.MessageBox]::Show("DHCP restaurado en Ethernet.", "Listo", "OK", "Information")
        $form.Close()
    } catch {
        Write-EventoRed "Error al restaurar DHCP en Ethernet: $_" -Tipo "Error"
        [System.Windows.Forms.MessageBox]::Show("Error: $_", "Fallo", "OK", "Error")
    }
})
$form.Controls.Add($btnDHCP_ETH)

# ── Botón: DHCP solo Wi-Fi ────────────────────────────────────────────────────
$btnDHCP_WiFi = New-PerfilBoton `
    -Titulo    "DHCP — solo Wi-Fi" `
    -Detalle   "Wi-Fi vuelve a IP automatica; Ethernet sin cambios" `
    -Top       355 `
    -Color     ([System.Drawing.Color]::FromArgb(150, 150, 150)) `
    -TextColor ([System.Drawing.Color]::FromArgb(80, 80, 80))

$btnDHCP_WiFi.Add_Click({
    try {
        Set-DHCP -Adaptador $AdaptadorWiFi
        Write-EventoRed "Wi-Fi establecido en DHCP."
        [System.Windows.Forms.MessageBox]::Show("DHCP restaurado en Wi-Fi.", "Listo", "OK", "Information")
        $form.Close()
    } catch {
        Write-EventoRed "Error al restaurar DHCP en Wi-Fi: $_" -Tipo "Error"
        [System.Windows.Forms.MessageBox]::Show("Error: $_", "Fallo", "OK", "Error")
    }
})
$form.Controls.Add($btnDHCP_WiFi)

# ── Nota al pie ───────────────────────────────────────────────────────────────
$lblNota = New-Object System.Windows.Forms.Label
$lblNota.Text      = "Tip: guardá un acceso directo a este script en el escritorio."
$lblNota.Font      = New-Object System.Drawing.Font("Segoe UI", 7.5)
$lblNota.ForeColor = [System.Drawing.Color]::FromArgb(160,160,160)
$lblNota.Location  = New-Object System.Drawing.Point(20, 460)
$lblNota.Size      = New-Object System.Drawing.Size(375, 18)
$form.Controls.Add($lblNota)

# ── Mostrar ventana ───────────────────────────────────────────────────────────
$form.ShowDialog() | Out-Null
