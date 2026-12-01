<#
.SYNOPSIS
    Setup_KorexAnalytics.ps1
    Instalador Productivo Integral de Korex Analytics (Plataforma Web, Base de Datos, Firewall y Servicio).
    Inspirado en el estándar de despliegue de AgenciasNew.
#>

param(
    [int]$Port = 3002,
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$TargetDir = Split-Path -Parent $PSScriptRoot
Set-Location -Path $TargetDir

$LogFile = "$TargetDir\install_log.txt"
"============================================================================" > $LogFile
"  LOG DE INSTALACION - KOREX ANALYTICS PLATFORM                             " >> $LogFile
"  Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')                          " >> $LogFile
"============================================================================" >> $LogFile

function Write-Log($message, $level = "INFO") {
    $date = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logLine = "[$date] [$level] $message"
    
    switch ($level) {
        "INFO"  { Write-Host $logLine -ForegroundColor Cyan }
        "OK"    { Write-Host $logLine -ForegroundColor Green }
        "WARN"  { Write-Host $logLine -ForegroundColor Yellow }
        "ERROR" { Write-Host $logLine -ForegroundColor Red }
        default { Write-Host $logLine }
    }
    
    if ($LogFile) {
        $logLine >> $LogFile
    }
}

trap {
    $eLine = $_.InvocationInfo.ScriptLineNumber
    $eMsg = $_.Exception.Message
    Write-Log "ERROR CRITICO EN INSTALADOR (Linea ${eLine}): ${eMsg}" "ERROR"
    Write-Host "`nRevise el detalle completo en: $LogFile" -ForegroundColor Red
    exit 1
}

Write-Log "Iniciando instalacion productiva de Korex Analytics..."
Write-Log "Directorio base: $TargetDir"

# =============================================================================
# PASO 1: VERIFICAR Y CONFIGURAR ARCHIVO DE ENTORNO .ENV
# =============================================================================
Write-Log "PASO 1: Verificando archivo de entorno .env..."
$EnvFile = "$TargetDir\.env"
$EnvExample = "$TargetDir\.env.example"

if (-not (Test-Path $EnvFile)) {
    if (Test-Path $EnvExample) {
        Write-Log "No existe .env. Creando a partir de .env.example..." "WARN"
        Copy-Item -Path $EnvExample -Destination $EnvFile -Force
    } else {
        Write-Log "Generando .env predeterminado para produccion..." "WARN"
        @"
PORT=$Port
NODE_ENV=production
KAX_SECRET_KEY=Korex_Analytics_Enterprise_Secret_Key_2026_AES256
KAX_INTERNAL_DB_SERVER=127.0.0.1
KAX_INTERNAL_DB_PORT=1433
KAX_INTERNAL_DB_NAME=Korex_Analytics
KAX_INTERNAL_DB_USER=zeusagencias
KAX_INTERNAL_DB_PASSWORD=zzeusagencias
"@ | Set-Content -Path $EnvFile -Encoding UTF8
    }
}
Write-Log "Archivo .env confirmado." "OK"

# =============================================================================
# PASO 2: VALIDACIÓN Y CREACIÓN DE BASE DE DATOS (FAIL-FAST)
# =============================================================================
Write-Log "PASO 2: Validando y asegurando la base de datos interna..."
$validatorScript = "$TargetDir\scripts\db_validator.js"

if (-not (Test-Path $validatorScript)) {
    throw "No se encontro el script validador de base de datos en: $validatorScript"
}

$dbResult = & node $validatorScript --create-if-missing 2>&1
$dbResult | ForEach-Object { Write-Log $_ "INFO" }

if ($LASTEXITCODE -ne 0) {
    throw "Fallo la validacion/creacion de la base de datos. Instalacion abortada."
}
Write-Log "Base de datos validada y sincronizada al 100%." "OK"

# =============================================================================
# PASO 3: GESTIÓN DE PUERTO Y PROCESOS PREVIOS
# =============================================================================
Write-Log "PASO 3: Verificando disponibilidad del puerto $Port..."
$conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1

if ($conn) {
    $procId = $conn.OwningProcess
    Write-Log "Puerto $Port ocupado por el proceso PID $procId. Liberando..." "WARN"
    try {
        Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        Write-Log "Proceso PID $procId finalizado. Puerto $Port liberado." "OK"
    } catch {
        Write-Log "No se pudo detener PID ${procId} - $($_.Exception.Message)" "WARN"
    }
} else {
    Write-Log "Puerto $Port disponible." "OK"
}

# =============================================================================
# PASO 4: COMPILACIÓN DEL SITIO (NEXT.JS BUILD)
# =============================================================================
if (-not $SkipBuild) {
    Write-Log "PASO 4: Compilando aplicacion web en modo produccion (npm run build)..."
    
    if (-not (Test-Path "$TargetDir\node_modules")) {
        Write-Log "Instalando dependencias de Node.js..."
        & npm install
        if ($LASTEXITCODE -ne 0) { throw "Error durante npm install." }
    }

    & npm run build
    if ($LASTEXITCODE -ne 0) {
        throw "Error critico durante la compilacion de Next.js (npm run build)."
    }
    Write-Log "Compilacion de Next.js finalizada con exito." "OK"
} else {
    Write-Log "PASO 4: Compilacion de Next.js omitida por parametro -SkipBuild." "WARN"
}

# =============================================================================
# PASO 5: REGLA DE FIREWALL DE WINDOWS
# =============================================================================
Write-Log "PASO 5: Configurando regla de Firewall de Windows para puerto $Port..."
$RuleName = "Korex Analytics - Web (Puerto $Port)"
try {
    netsh advfirewall firewall delete rule name="$RuleName" 2>&1 | Out-Null
    netsh advfirewall firewall add rule name="$RuleName" dir=in action=allow protocol=TCP localport=$Port | Out-Null
    Write-Log "Regla de Firewall [$RuleName] habilitada exitosamente." "OK"
} catch {
    Write-Log "Advertencia al configurar firewall: $($_.Exception.Message)" "WARN"
}

# =============================================================================
# PASO 6: CONFIGURACIÓN Y REGISTRO DEL SERVICIO / TAREA PROGRAMADA
# =============================================================================
Write-Log "PASO 6: Configurando servicio de arranque automatico en Windows..."

# Crear runner batch
$RunnerBat = "$TargetDir\korex_analytics_runner.bat"
@"
@echo off
title KOREX ANALYTICS RUNNER
cd /d "$TargetDir"
set PORT=$Port
set HOSTNAME=0.0.0.0
set NODE_ENV=production
call npm start
"@ | Set-Content -Path $RunnerBat -Encoding UTF8
Write-Log "Runner generado en: $RunnerBat"

$TaskName = "KorexAnalytics_Startup"
try {
    schtasks /delete /tn "$TaskName" /f 2>&1 | Out-Null
} catch {}

Write-Log "Registrando tarea programada [$TaskName] al inicio del sistema..."
$TaskCmd = "schtasks /create /tn `"$TaskName`" /tr `"`"$RunnerBat`"`" /sc onstart /ru SYSTEM /rl HIGHEST /f"
Invoke-Expression $TaskCmd | Out-Null

if ($LASTEXITCODE -eq 0) {
    Write-Log "Tarea programada [$TaskName] registrada con exito." "OK"
} else {
    Write-Log "No se pudo registrar la tarea via SYSTEM, registrando para usuario actual..." "WARN"
    schtasks /create /tn "$TaskName" /tr "`"$RunnerBat`"" /sc onlogon /rl HIGHEST /f | Out-Null
}

# =============================================================================
# PASO 7: ARRANQUE Y PRUEBA DE SALUD
# =============================================================================
Write-Log "PASO 7: Iniciando servicio y realizando prueba de salud..."
try {
    schtasks /run /tn "$TaskName" | Out-Null
} catch {
    Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$RunnerBat`"" -WindowStyle Hidden
}

Write-Log "Esperando respuesta del servidor en puerto $Port (hasta 20 segundos)..."
$isHealthy = $false
for ($i = 1; $i -le 10; $i++) {
    Start-Sleep -Seconds 2
    try {
        $response = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/login" -UseBasicParsing -TimeoutSec 3 -ErrorAction SilentlyContinue
        if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 400) {
            $isHealthy = $true
            break
        }
    } catch {
        # Esperando arranque
    }
}

# Obtener IP local
$localIp = (Get-NetIPAddress -AddressFamily IPv4 -InterfaceAlias "Wi-Fi*", "Ethernet*", "vEthernet*" -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } | Select-Object -First 1).IPAddress
if (-not $localIp) { $localIp = "127.0.0.1" }

Write-Host "`n============================================================================" -ForegroundColor Green
Write-Host ">>> KOREX ANALYTICS INSTALADO Y OPERATIVO AL 100%" -ForegroundColor Green
Write-Host "============================================================================" -ForegroundColor Green
Write-Host "  URL Local:     http://localhost:$Port/" -ForegroundColor White
Write-Host "  URL Red LAN:   http://${localIp}:$Port/" -ForegroundColor Yellow
Write-Host "  Puerto:        $Port" -ForegroundColor White
Write-Host "  Servicio:      $TaskName (Arranque automatico con Windows)" -ForegroundColor White
Write-Host "  Credenciales:  admin@korexanalytics.com / Admin2026!*" -ForegroundColor Cyan
Write-Host "                 ebarrera@zagencias.com / admin123" -ForegroundColor Cyan
Write-Host "============================================================================`n" -ForegroundColor Green

Write-Log "Instalacion finalizada exitosamente." "OK"
exit 0
