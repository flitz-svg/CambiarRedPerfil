# CambiarRedPerfil

![PowerShell](https://img.shields.io/badge/PowerShell-5.1-blue?logo=powershell&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-brightgreen)
![Platform](https://img.shields.io/badge/Platform-Windows-0078D6?logo=windows&logoColor=white)
![PRs](https://img.shields.io/badge/PRs-welcome-brightgreen)

Script de PowerShell con interfaz gráfica (Windows Forms) para cambiar rápidamente entre perfiles de red en Windows, sin necesidad de entrar a la configuración del sistema operativo.

## Funcionalidad

Muestra una ventana con cuatro opciones:

| Botón | Acción |
|-------|--------|
| **Ethernet — IP fija** | Asigna IP estática al adaptador Ethernet y pone el Wi-Fi en DHCP |
| **Wi-Fi — IP fija** | Asigna IP estática al adaptador Wi-Fi y pone Ethernet en DHCP |
| **DHCP — solo Ethernet** | Restaura DHCP únicamente en Ethernet, sin tocar Wi-Fi |
| **DHCP — solo Wi-Fi** | Restaura DHCP únicamente en Wi-Fi, sin tocar Ethernet |

El encabezado de la ventana muestra en tiempo real la IP actual y el modo (DHCP / IP fija) de cada adaptador.

Cada acción queda registrada en el **Visor de Eventos de Windows** (Registros de Windows → Aplicación, origen: `CambiarRedPerfil`).

## Requisitos

- **Windows 10 / 11** (también compatible con Windows Server 2016/2019/2022)
- **PowerShell 5.1** — incluido por defecto en Windows 10/11. _No_ compatible con PowerShell 7+ (Core) ya que `System.Windows.Forms` requiere .NET Framework completo.
- Ejecutar **como Administrador** (el script se auto-eleva vía UAC si no tiene permisos)

## Configuración

Antes de usar el script, editá la sección `CONFIGURACIÓN` al inicio del archivo `.ps1`. Son las únicas líneas que necesitás modificar.

### Paso 1 — Verificar nombres de adaptadores

Ejecutá esto en PowerShell para ver los nombres exactos:

```powershell
Get-NetAdapter | Select-Object Name, Status, InterfaceDescription
```

### Paso 2 — Editar las variables

```powershell
# ─────────────────────────────────────────────────────────────────────────────
#  CONFIGURACIÓN — editá estos valores con los tuyos
# ─────────────────────────────────────────────────────────────────────────────

# Nombre exacto de tus adaptadores (ejecutá Get-NetAdapter en PowerShell para verlos)
$AdaptadorETH  = "Ethernet"        # Ej: "Ethernet", "Ethernet 2", "LAN"
$AdaptadorWiFi = "Wi-Fi"           # Ej: "Wi-Fi", "WLAN", "Wireless"

# Nombre de la red WiFi del trabajo (solo informativo, aparece en el botón)
$NombreWiFi = "NombreDeTuRedWiFi"  # Ej: "Oficina-Corp", "Trabajo-5G"

# ── Perfil Ethernet ──────────────────────────────────────────────────────────
$ETH_IP      = "192.168.1.100"     # Tu IP fija por Ethernet
$ETH_Prefijo = "255.255.255.0"     # Máscara de subred (también acepta: 24)
$ETH_GW      = "192.168.1.1"      # Puerta de enlace predeterminada
$ETH_DNS1    = "8.8.8.8"          # Servidor DNS primario
$ETH_DNS2    = "8.8.4.4"          # Servidor DNS secundario

# ── Perfil Wi-Fi ─────────────────────────────────────────────────────────────
$WIFI_IP      = "192.168.1.101"    # Tu IP fija por Wi-Fi
$WIFI_Prefijo = "255.255.255.0"    # Máscara de subred (también acepta: 24)
$WIFI_GW      = "192.168.1.1"     # Puerta de enlace predeterminada
$WIFI_DNS1    = "8.8.8.8"         # Servidor DNS primario
$WIFI_DNS2    = "8.8.4.4"         # Servidor DNS secundario
```

> **Nota sobre `$ETH_Prefijo` / `$WIFI_Prefijo`:** el script acepta tanto máscara en formato dotted (`255.255.255.0`) como prefijo numérico (`24`). Usá el que prefieras.

## Ejecución

### Opción A — Directamente

1. Clic derecho sobre `CambiarRedPerfil.ps1`
2. Elegí **"Ejecutar con PowerShell"**
3. Aceptá el cuadro UAC si aparece

### Opción B — Acceso directo en el escritorio (recomendado)

Creá un acceso directo con este destino:

```
powershell.exe -ExecutionPolicy Bypass -File "C:\ruta\al\CambiarRedPerfil.ps1"
```

En **Propiedades → Avanzado**, marcá **"Ejecutar como administrador"** para evitar el cuadro UAC cada vez.

### Política de ejecución

Si PowerShell bloquea la ejecución de scripts, ejecutá esto una sola vez como administrador:

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

## Compatibilidad

| Sistema | Soporte |
|---------|---------|
| Windows 11 | Completo |
| Windows 10 (1903+) | Completo |
| Windows Server 2022 | Completo |
| Windows Server 2019 | Completo |
| Windows Server 2016 | Completo |
| Windows 8.1 / Server 2012 R2 | Parcial (sin `Get-NetIPInterface` en versiones antiguas de WMF) |

| PowerShell | Soporte |
|------------|---------|
| 5.1 (incluido en Windows 10/11) | ✅ Recomendado |
| 7.x (Core) | ❌ No compatible (`System.Windows.Forms` requiere .NET Framework) |

## Contribuir

Los pull requests son bienvenidos. Para cambios importantes, abrí primero un issue para discutir qué querés modificar.

### Cómo hacer un PR

1. **Fork** del repositorio (botón "Fork" en GitHub)
2. Creá tu rama desde `main`:
   ```bash
   git checkout -b feature/nombre-de-tu-cambio
   ```
3. Hacé tus cambios y commiteá:
   ```bash
   git commit -m "Descripción clara del cambio"
   ```
4. Pusheá tu rama:
   ```bash
   git push origin feature/nombre-de-tu-cambio
   ```
5. Abrí un **Pull Request** en GitHub contra la rama `main`

### Guías de estilo

- Mantené los comentarios en español
- No incluyas tus valores personales de red en el código (usá los placeholders del ejemplo)
- El script debe seguir funcionando en PowerShell 5.1 sin dependencias externas
- Testeá en al menos Windows 10 o 11 antes de enviar el PR

## Licencia

Este proyecto está bajo la licencia **MIT**. Consultá el archivo [LICENSE](LICENSE) para más detalles.
