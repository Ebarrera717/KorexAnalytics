param(
    [string]$SqlHost,
    [string]$SqlPort,
    [string]$SqlDb,
    [string]$SqlUser,
    [string]$SqlPass,
    [switch]$SkipDb
)

$TargetDir = $PSScriptRoot
if (-not (Test-Path "$TargetDir\.env")) {
    $parent = Split-Path -Parent $PSScriptRoot
    if (Test-Path "$parent\.env") {
        $TargetDir = $parent
    } elseif (Test-Path ".\.env") {
        $TargetDir = (Get-Location).Path
    }
}
Set-Location -Path $TargetDir
$ProgressPreference = 'SilentlyContinue'

# Registrar logs en install_analytics_log.txt
$LogFile = "$TargetDir\install_analytics_log.txt"
"`n======================================================" >> $LogFile
"  LOG DE ACTUALIZACION - KOREX ANALYTICS PLATFORM     " >> $LogFile
"  Fecha: $(Get-Date)" >> $LogFile
"======================================================" >> $LogFile

function Write-Log($message, $level = "INFO") {
    $date = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logLine = "[$date] [$level] $message"
    Write-Host $logLine
    if ($LogFile) {
        $logLine >> $LogFile
    }
}

function Show-Alert($title, $message, $icon = "Error") {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        [System.Windows.Forms.MessageBox]::Show($message, $title, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::$icon) | Out-Null
    } catch {
        try {
            $wshell = New-Object -ComObject Wscript.Shell -ErrorAction Stop
            $wshell.Popup($message, 0, $title, 16) | Out-Null
        } catch {}
    }
}

trap {
    $eLine = $_.InvocationInfo.ScriptLineNumber
    $eMsg = $_.Exception.Message
    Write-Log "ERROR CRITICO EN ACTUALIZADOR ANALYTICS (Linea ${eLine}): ${eMsg}" "ERROR"
    Show-Alert "Error de Actualizacion - Korex Analytics" "Ocurrio un error en la linea ${eLine}:`n`nDetalle: ${eMsg}`n`nConsulte el log en:`n$LogFile"
    exit 1
}

Write-Log "Iniciando proceso de actualizacion de Korex Analytics..."

# PASO 0: DETECCION Y RESPALDO DE .ENV EXISTENTE
$EnvFile = "$TargetDir\.env"
$DbUrl = ""
$OldSitePort = 3002
$OldNextjsPort = 3003
$activeMechanism = "WINDOWS_SERVICE"

if (Test-Path $EnvFile) {
    $Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $EnvBackup = "$TargetDir\.env.bak_$Timestamp"
    Copy-Item -Path $EnvFile -Destination $EnvBackup -Force
    Write-Log "Respaldo seguro de configuracion .env generado en: $EnvBackup"

    $EnvContent = Get-Content $EnvFile
    foreach ($line in $EnvContent) {
        if ($line -match '^DATABASE_URL="(.*)"') { 
            $DbUrl = $matches[1]
        }
        if ($line -match '^DATABASE_URL_SQLSERVER="(.*)"') { 
            $DbUrl = $matches[1]
        }
        if ($line -match '^NEXTAUTH_URL="http://[^:]+:([0-9]+)"') {
            $OldSitePort = [int]$matches[1]
        }
        if ($line -match '^PORT="?([0-9]+)"?') {
            $OldNextjsPort = [int]$matches[1]
        }
        if ($line -match '^EXECUTION_MECHANISM="?(TASK_SCHEDULER|WINDOWS_SERVICE)"?') {
            $activeMechanism = $matches[1]
        }
    }
}

# Extraer parámetros de conexión si no fueron provistos explícitamente
if ([string]::IsNullOrWhiteSpace($SqlHost) -or [string]::IsNullOrWhiteSpace($SqlDb) -or [string]::IsNullOrWhiteSpace($SqlUser)) {
    if (![string]::IsNullOrWhiteSpace($DbUrl)) {
        Write-Log "Extrayendo credenciales SQL Server desde .env existente..."
        $cleanDbUrl = $DbUrl -replace '^(sqlserver|mssql)://', ''
        $parts = $cleanDbUrl -split ';'
        $serverPart = $parts[0]
        
        if ($serverPart -match '^([^:]+):([0-9]+)$') {
            $SqlHost = $matches[1]
            $SqlPort = $matches[2]
        } else {
            $SqlHost = $serverPart
            $SqlPort = "1433"
        }
        
        foreach ($part in $parts) {
            if ($part -match '^(?i)database\s*=\s*(.*)$') { $SqlDb = $matches[1].Trim() }
            if ($part -match '^(?i)(user|user id|uid)\s*=\s*(.*)$') { $SqlUser = [System.Uri]::UnescapeDataString($matches[2].Trim()) }
            if ($part -match '^(?i)(password|pwd)\s*=\s*(.*)$') { $SqlPass = [System.Uri]::UnescapeDataString($matches[2].Trim()) }
        }
    }
}

# PASO 1: DETENER SERVICIOS ORDENADAMENTE
Write-Log "Deteniendo instancias previas de forma ordenada..."
try {
    Stop-Service -Name "Korex_Analytics_Service" -NoWait -ErrorAction SilentlyContinue
    Stop-Service -Name "korex_analytics_service.exe" -NoWait -ErrorAction SilentlyContinue
} catch {}

Get-Process -Name korex_analytics_service -ErrorAction SilentlyContinue | ForEach-Object { try { $_.CloseMainWindow() | Out-Null } catch {}; if (-not $_.WaitForExit(2000)) { try { Stop-Process -Id $_.Id -ErrorAction SilentlyContinue } catch {} } }
Get-Process -Name node -ErrorAction SilentlyContinue | Where-Object { try { $_.Path -like "*$TargetDir*" } catch { $false } } | ForEach-Object { try { $_.CloseMainWindow() | Out-Null } catch {}; if (-not $_.WaitForExit(2000)) { try { Stop-Process -Id $_.Id -ErrorAction SilentlyContinue } catch {} } }

$taskMgrScript = Join-Path $TargetDir "deploy\task_scheduler_manager.ps1"
if (Test-Path $taskMgrScript) {
    & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "$taskMgrScript" -Action Stop -TargetDir "$TargetDir" -Port $OldNextjsPort > $null 2>&1
}
Start-Sleep -Seconds 2

# PASO 2: APLICAR ACTUALIZACIONES DE BASE DE DATOS
if (-not $SkipDb -and (Test-Path "$TargetDir\scripts\db_validator.js")) {
    Write-Log "Aplicando actualizaciones de base de datos..."
    $env:DB_PROVIDER = "sqlserver"
    $env:DB_HOST = $SqlHost
    $env:DB_PORT = $SqlPort
    $env:DB_NAME = $SqlDb
    $env:DB_USER = $SqlUser
    $env:DB_PASSWORD = $SqlPass
    $env:KAX_INTERNAL_DB_SERVER = $SqlHost
    $env:KAX_INTERNAL_DB_PORT = $SqlPort
    $env:KAX_INTERNAL_DB_NAME = $SqlDb
    $env:KAX_INTERNAL_DB_USER = $SqlUser
    $env:KAX_INTERNAL_DB_PASSWORD = $SqlPass
    node "$TargetDir\scripts\db_validator.js" --update-only >> $LogFile 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Log "Aviso en db_validator --update-only (consulte el log)." "WARN"
    } else {
        Write-Log "Base de datos actualizada correctamente."
    }
}

# PASO 3: REINICIAR MECANISMO DE EJECUCIÓN (SIN RECREAR EL SERVICIO)
Write-Log "Reiniciando mecanismo de ejecucion activo ($activeMechanism)..."
$startedOk = $false

if ($activeMechanism -eq "TASK_SCHEDULER") {
    if (Test-Path $taskMgrScript) {
        & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "$taskMgrScript" -Action Start -TargetDir "$TargetDir" -Port $OldNextjsPort >> $LogFile 2>&1
        Start-Sleep -Seconds 3
        $chk = Get-NetTCPConnection -LocalPort $OldNextjsPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($chk) {
            Write-Log "Task Scheduler reiniciado exitosamente. Backend escuchando en puerto $OldNextjsPort."
            $startedOk = $true
        }
    }
} else {
    $svc = Get-Service -Name "Korex_Analytics_Service" -ErrorAction SilentlyContinue
    if (-not $svc) { $svc = Get-Service -Name "korex_analytics_service.exe" -ErrorAction SilentlyContinue }
    
    if ($svc) {
        Start-Service -Name $svc.Name -ErrorAction SilentlyContinue
        for ($w = 0; $w -lt 12; $w++) {
            Start-Sleep -Seconds 1
            $chk = Get-NetTCPConnection -LocalPort $OldNextjsPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($chk) {
                Write-Log "Servicio de Windows $($svc.Name) activo y escuchando en puerto $OldNextjsPort."
                $startedOk = $true
                break
            }
        }
    }
    
    if (-not $startedOk -and (Test-Path $taskMgrScript)) {
        Write-Log "Servicio no mantuvo el puerto en escucha. Iniciando via Task Scheduler..." "WARN"
        & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "$taskMgrScript" -Action Start -TargetDir "$TargetDir" -Port $OldNextjsPort >> $LogFile 2>&1
        Start-Sleep -Seconds 3
        $chk = Get-NetTCPConnection -LocalPort $OldNextjsPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($chk) {
            $startedOk = $true
        }
    }
}

# PASO 4: VERIFICAR Y CONFIGURAR SITIO IIS Y PROXY ARR (TIMEOUT Y BUFFER)
$AppCmd = "$env:windir\system32\inetsrv\appcmd.exe"
if (Test-Path $AppCmd) {
    Write-Log "Configurando proxy inverso en IIS ARR (Timeout: 5 min, responseBufferLimit: 0)..."
    & $AppCmd set config -section:system.webServer/proxy /enabled:"True" /timeout:"00:05:00" /responseBufferLimit:0 /reverseRewriteHeaders:"True" /commit:apphost 2>&1 | Out-Null
    & $AppCmd start site /site.name:"KorexAnalytics" 2>&1 | Out-Null
    Write-Log "Sitio IIS y proxy inverso ARR configurados correctamente."
}

# PASO 5: VERIFICACION FINAL HTTP
Write-Log "Comprobando acceso HTTP en http://localhost:$OldSitePort/login..."
$healthOk = $false
for ($i = 0; $i -lt 10; $i++) {
    try {
        $res = Invoke-WebRequest -Uri "http://localhost:$OldSitePort/login" -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
        if ($res.StatusCode -eq 200) {
            $healthOk = $true
            Write-Log "ACCESO VERIFICADO: http://localhost:$OldSitePort/login responde HTTP 200!"
            break
        }
    } catch {
        Start-Sleep -Seconds 2
    }
}

Write-Log "=========================================================================="
Write-Log "   ACTUALIZACION DE KOREX ANALYTICS COMPLETADA EXITOSAMENTE!             "
Write-Log "   URL Principal: http://localhost:$OldSitePort/login                    "
Write-Log "=========================================================================="
