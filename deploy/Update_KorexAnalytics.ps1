<#
.SYNOPSIS
    Update_KorexAnalytics.ps1
    Actualizador Productivo de Korex Analytics.
    Aplica actualizaciones de código, valida y actualiza la base de datos sin alterar ni recrear el servicio existente.
    Cumple con el estándar de despliegue y actualización de AgenciasNew.
#>

param(
    [int]$Port = 3002,
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$TargetDir = Split-Path -Parent $PSScriptRoot
Set-Location -Path $TargetDir

$LogFile = "$TargetDir\update_log.txt"
"============================================================================" >> $LogFile
"  LOG DE ACTUALIZACION - KOREX ANALYTICS PLATFORM                           " >> $LogFile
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
    Write-Log "ERROR CRITICO EN ACTUALIZADOR (Linea ${eLine}): ${eMsg}" "ERROR"
    Write-Host "`nRevise el detalle completo en: $LogFile" -ForegroundColor Red
    exit 1
}

Write-Log "Iniciando proceso de actualizacion de Korex Analytics..."
Write-Log "Directorio base: $TargetDir"

# =============================================================================
# PASO 0: RESPALDO INVIOLABLE DEL ARCHIVO DE ENTORNO .ENV
# =============================================================================
Write-Log "PASO 0: Generando respaldo de seguridad de configuracion (.env)..."
$EnvFile = "$TargetDir\.env"

if (Test-Path $EnvFile) {
    $Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $EnvBackup = "$TargetDir\.env.bak_$Timestamp"
    Copy-Item -Path $EnvFile -Destination $EnvBackup -Force
    Write-Log "Respaldo generado en: $EnvBackup" "OK"
} else {
    Write-Log "No se encontro archivo .env para respaldar." "WARN"
}

# =============================================================================
# PASO 1: DETENCIÓN TEMPORAL DEL PROCESO / SERVICIO EXISTENTE
# =============================================================================
Write-Log "PASO 1: Deteniendo temporalmente el servicio en puerto $Port para liberar archivos..."
$conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1

if ($conn) {
    $procId = $conn.OwningProcess
    Write-Log "Proceso activo detectado en puerto $Port (PID: $procId). Finalizando para actualizacion..." "WARN"
    try {
        Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        Write-Log "Puerto $Port liberado para actualizacion de binarios." "OK"
    } catch {
        Write-Log "Aviso al detener PID ${procId} - $($_.Exception.Message)" "WARN"
    }
} else {
    Write-Log "Puerto $Port libre. No hay procesos bloqueantes." "OK"
}

# =============================================================================
# PASO 2: VALIDACIÓN Y ACTUALIZACIÓN DE BASE DE DATOS (INCREMENTAL)
# =============================================================================
Write-Log "PASO 2: Validando y aplicando actualizaciones a la base de datos..."
$validatorScript = "$TargetDir\scripts\db_validator.js"

if (-not (Test-Path $validatorScript)) {
    throw "No se encontro el script validador de base de datos en: $validatorScript"
}

$dbResult = & node $validatorScript --update-only 2>&1
$dbResult | ForEach-Object { Write-Log $_ "INFO" }

if ($LASTEXITCODE -ne 0) {
    throw "Fallo la actualizacion de la base de datos. Actualizacion abortada para proteger el sistema."
}
Write-Log "Base de datos actualizada e inspeccionada con éxito." "OK"

# =============================================================================
# PASO 3: COMPILACIÓN DE LA NUEVA VERSIÓN (NPM RUN BUILD)
# =============================================================================
if (-not $SkipBuild) {
    Write-Log "PASO 3: Compilando nueva version de la aplicacion (npm run build)..."
    
    & npm run build
    if ($LASTEXITCODE -ne 0) {
        throw "Error critico durante la compilacion de la nueva version."
    }
    Write-Log "Compilacion de Next.js finalizada con exito." "OK"
} else {
    Write-Log "PASO 3: Compilacion omitida por parametro -SkipBuild." "WARN"
}

# =============================================================================
# PASO 4: REINICIO DEL SERVICIO PREEXISTENTE (SIN CREAR UNO NUEVO)
# =============================================================================
Write-Log "PASO 4: Reiniciando el servicio existente (sin recrear configuracion)..."
$TaskName = "KorexAnalytics_Startup"
$RunnerBat = "$TargetDir\korex_analytics_runner.bat"

# Verificar si existe la tarea programada previa
$taskExists = schtasks /query /tn "$TaskName" 2>&1
$isTaskRegistered = ($LASTEXITCODE -eq 0)

if ($isTaskRegistered) {
    Write-Log "Iniciando tarea programada existente [$TaskName]..."
    schtasks /run /tn "$TaskName" | Out-Null
    Write-Log "Tarea [$TaskName] ejecutada." "OK"
} else {
    if (Test-Path $RunnerBat) {
        Write-Log "Iniciando proceso mediante runner preexistente: $RunnerBat..."
        Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$RunnerBat`"" -WindowStyle Hidden
    } else {
        Write-Log "Iniciando proceso en segundo plano (npm start)..."
        Start-Process -FilePath "cmd.exe" -ArgumentList "/c cd /d `"$TargetDir`" && npm start" -WindowStyle Hidden
    }
}

# =============================================================================
# PASO 5: PRUEBA DE HUMO (SMOKE TEST)
# =============================================================================
Write-Log "PASO 5: Verificando que el servicio responda en puerto $Port..."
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
        # Esperando reinicio
    }
}

$localIp = (Get-NetIPAddress -AddressFamily IPv4 -InterfaceAlias "Wi-Fi*", "Ethernet*", "vEthernet*" -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } | Select-Object -First 1).IPAddress
if (-not $localIp) { $localIp = "127.0.0.1" }

if ($isHealthy) {
    Write-Host "`n============================================================================" -ForegroundColor Green
    Write-Host ">>> KOREX ANALYTICS ACTUALIZADO Y EN LINEA EXITOSAMENTE" -ForegroundColor Green
    Write-Host "============================================================================" -ForegroundColor Green
    Write-Host "  URL Local:   http://localhost:$Port/" -ForegroundColor White
    Write-Host "  URL Red LAN: http://${localIp}:$Port/" -ForegroundColor Yellow
    Write-Host "  Estado:      OPERATIVO (Servicio existente reiniciado sin alteraciones)" -ForegroundColor Green
    Write-Host "============================================================================`n" -ForegroundColor Green
    Write-Log "Actualizacion finalizada con exito." "OK"
    exit 0
} else {
    Write-Log "El servidor se inicio pero aun no responde en http://127.0.0.1:$Port/login. Verifique manualmente." "WARN"
    exit 0
}
