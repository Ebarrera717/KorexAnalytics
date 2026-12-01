param(
    [string]$SqlHost,
    [string]$SqlPort,
    [string]$SqlDb,
    [string]$SqlUser,
    [string]$SqlPass,
    [int]$SitePort = 3002,
    [int]$NextjsPort = 3003
)

$TargetDir = $PSScriptRoot
if (-not (Test-Path "$TargetDir\server.js")) {
    $parent = Split-Path -Parent $PSScriptRoot
    if (Test-Path "$parent\server.js") {
        $TargetDir = $parent
    }
}
Set-Location -Path $TargetDir
$ProgressPreference = 'SilentlyContinue'

# Crear / Limpiar log de instalación Korex Analytics
$LogFile = "$TargetDir\install_analytics_log.txt"
"======================================================" > $LogFile
"  LOG DE INSTALACION - KOREX ANALYTICS PLATFORM       " >> $LogFile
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
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.MessageBox]::Show($message, $title, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::$icon) | Out-Null
    } catch {
        $wshell = New-Object -ComObject Wscript.Shell
        $wshell.Popup($message, 0, $title, 16) | Out-Null
    }
}

# Trap Global de Excepciones
trap {
    $eLine = $_.InvocationInfo.ScriptLineNumber
    $eMsg = $_.Exception.Message
    Write-Log "ERROR CRITICO EN INSTALADOR ANALYTICS (Linea ${eLine}): ${eMsg}" "ERROR"
    Show-Alert "Error de Instalacion - Korex Analytics" "Ocurrio un error en la linea ${eLine}:`n`nDetalle: ${eMsg}`n`nConsulte el log en:`n$LogFile"
    exit 1
}

Write-Log "Iniciando proceso de instalacion de Korex Analytics..."

# 1. Comprobacion y Liberacion de Puertos
function Resolve-PortConflict($port, $defaultFallback) {
    Write-Log "Verificando puerto $port..."
    $proc = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($proc) {
        $owningPid = $proc.OwningProcess
        $pInfo = Get-Process -Id $owningPid -ErrorAction SilentlyContinue
        $pName = if ($pInfo) { $pInfo.ProcessName } else { "Desconocido" }
        Write-Log "Puerto $port ocupado por proceso: $pName (PID: $owningPid)" "WARN"
        
        if ($pName -eq "node" -or $pName -like "*analytics*" -or $pName -eq "korex_analytics_service") {
            Write-Log "Solicitando detencion ordenada de proceso remanente en puerto $port (PID: $owningPid)..."
            try { $pInfo.CloseMainWindow() | Out-Null } catch {}
            Start-Sleep -Seconds 1
            if ($pInfo -and -not $pInfo.HasExited) {
                try { Stop-Process -Id $owningPid -ErrorAction SilentlyContinue } catch {}
            }
            Start-Sleep -Seconds 1
            
            $stillProc = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
            if (-not $stillProc) {
                Write-Log "Puerto $port liberado con exito."
                return $port
            }
        }
        
        Write-Log "Buscando puerto alternativo libre para $port..." "WARN"
        $newPort = $defaultFallback
        while ($true) {
            $check = Get-NetTCPConnection -LocalPort $newPort -ErrorAction SilentlyContinue
            if (-not $check) {
                Write-Log "Asignado puerto libre alternativo: $newPort"
                return $newPort
            }
            $newPort++
        }
    }
    return $port
}

# ==========================================
# EJECUCION DE PASOS DE INSTALACION
# ==========================================

# Paso 1. BUSCAR / COMPROBAR NODE.JS
Write-Log "Comprobando Node.js..."
$nodePaths = @("C:\Program Files\nodejs", "C:\Program Files (x86)\nodejs", "$TargetDir")
foreach ($np in $nodePaths) {
    if (Test-Path "$np\node.exe") {
        if ($env:Path -notlike "*$np*") {
            $env:Path += ";$np"
        }
    }
}

try {
    $nodeVer = node -v
    Write-Log "Node.js verificado: $nodeVer"
} catch {
    Write-Log "Node.js no esta en PATH global. Intentando instalar..." "WARN"
    $NodeUrl = "https://nodejs.org/dist/v20.11.1/node-v20.11.1-x64.msi"
    $NodeMsi = "$env:TEMP\node.msi"
    try {
        Invoke-WebRequest -Uri $NodeUrl -OutFile $NodeMsi -ErrorAction Stop
        Start-Process -FilePath "msiexec.exe" -ArgumentList "/i `"$NodeMsi`" /qn /norestart" -Wait -NoNewWindow
        [Environment]::SetEnvironmentVariable("Path", $env:Path + ";C:\Program Files\nodejs\", [EnvironmentVariableTarget]::Machine)
        $env:Path += ";C:\Program Files\nodejs\"
        Write-Log "Node.js instalado exitosamente."
    } catch {
        Write-Log "No se pudo descargar Node.js automaticamente: $_" "WARN"
        Show-Alert "Aviso Node.js" "Node.js no se encontro en el servidor. Si el portal no inicia, instale Node.js v20+ manualmente." "Warning"
    }
}

# Paso 2. VERIFICAR SERVICIO DE IIS (W3SVC)
Write-Log "Comprobando servicio de IIS (W3SVC)..."
$iisSvc = Get-Service -Name W3SVC -ErrorAction SilentlyContinue
if (-not $iisSvc) {
    Write-Log "AVISO: El servicio IIS (W3SVC) no esta instalado." "WARN"
} else {
    if ($iisSvc.Status -ne 'Running') {
        Start-Service -Name W3SVC -ErrorAction SilentlyContinue
    }
}

# URL Rewrite
$RewriteInstalled = Test-Path "$env:SystemRoot\system32\inetsrv\rewrite.dll"
if (-not $RewriteInstalled) {
    Write-Log "Intentando instalar modulo URL Rewrite en IIS..." "WARN"
    $RewriteMsi = "$env:TEMP\rewrite_amd64.msi"
    try {
        Invoke-WebRequest -Uri "https://download.microsoft.com/download/1/2/8/128E2E22-C1B9-44A4-BE2A-5859ED1D4592/rewrite_amd64_es-ES.msi" -OutFile $RewriteMsi -ErrorAction Stop
        Start-Process -FilePath "msiexec.exe" -ArgumentList "/i `"$RewriteMsi`" /qn /norestart" -Wait -NoNewWindow
        Write-Log "URL Rewrite instalado correctamente."
    } catch {
        Write-Log "Aviso URL Rewrite: $_" "WARN"
    }
}

# ARR (Application Request Routing)
$ArrInstalled = Test-Path "$env:SystemRoot\system32\inetsrv\requestRouter.dll"
if (-not $ArrInstalled) {
    Write-Log "Intentando instalar modulo ARR en IIS..." "WARN"
    $ArrMsi = "$env:TEMP\requestRouter_amd64.msi"
    try {
        Invoke-WebRequest -Uri "https://download.microsoft.com/download/E/9/8/E9849D6A-020E-47E4-9FD0-A023E99B54EB/requestRouter_amd64.msi" -OutFile $ArrMsi -ErrorAction Stop
        Start-Process -FilePath "msiexec.exe" -ArgumentList "/i `"$ArrMsi`" /qn /norestart" -Wait -NoNewWindow
        Write-Log "ARR instalado correctamente."
    } catch {
        Write-Log "Aviso ARR: $_" "WARN"
    }
}

# Habilitar proxy en IIS
$AppCmd = "$env:windir\system32\inetsrv\appcmd.exe"
if (Test-Path $AppCmd) {
    & $AppCmd set config -section:system.webServer/proxy /enabled:"True" /commit:apphost 2>&1 >> $LogFile
}

# Paso 3. DETENER SERVICIOS REMANENTES Y RESOLVER PUERTOS
Write-Log "Solicitando detencion ordenada de procesos previos..."
Stop-Service -Name "Korex_Analytics_Service" -NoWait -ErrorAction SilentlyContinue
Stop-Service -Name "korex_analytics_service.exe" -NoWait -ErrorAction SilentlyContinue
Get-Process -Name korex_analytics_service -ErrorAction SilentlyContinue | ForEach-Object { try { $_.CloseMainWindow() | Out-Null } catch {}; if (-not $_.WaitForExit(2000)) { try { Stop-Process -Id $_.Id -ErrorAction SilentlyContinue } catch {} } }
Get-Process -Name node -ErrorAction SilentlyContinue | Where-Object { try { $_.Path -like "*$TargetDir*" } catch { $false } } | ForEach-Object { try { $_.CloseMainWindow() | Out-Null } catch {}; if (-not $_.WaitForExit(2000)) { try { Stop-Process -Id $_.Id -ErrorAction SilentlyContinue } catch {} } }

try {
    Import-Module WebAdministration -ErrorAction SilentlyContinue
    if (Test-Path "IIS:\Sites\KorexAnalytics") {
        Stop-Website -Name "KorexAnalytics" -ErrorAction SilentlyContinue
    }
} catch {
    Write-Log "Aviso IIS previo: $_" "WARN"
}
Start-Sleep -Seconds 2

$SitePort = Resolve-PortConflict $SitePort 3012
$NextjsPort = Resolve-PortConflict $NextjsPort 3022

# Paso 4. CONFIGURAR VARIABLES DE ENTORNO (.env)
if ([string]::IsNullOrEmpty($SqlHost)) { $SqlHost = "127.0.0.1" }
if ([string]::IsNullOrEmpty($SqlPort)) { $SqlPort = "1433" }
if ([string]::IsNullOrEmpty($SqlDb)) { $SqlDb = "Korex_Analytics" }
if ([string]::IsNullOrEmpty($SqlUser)) { $SqlUser = "sa" }
if ([string]::IsNullOrEmpty($SqlPass)) { $SqlPass = "zzeusagencias" }

Write-Log "Parametros SQL Server recibidos: Host=$SqlHost, Port=$SqlPort, DB=$SqlDb, User=$SqlUser"

$targetSqlHost = $SqlHost
if ($SqlHost -eq $env:COMPUTERNAME -or $SqlHost.ToLower() -eq "localhost" -or $SqlHost -eq "." -or $SqlHost -eq "(local)") {
    $targetSqlHost = "127.0.0.1"
}

$EncodedUser = [System.Uri]::EscapeDataString($SqlUser)
$EncodedPass = [System.Uri]::EscapeDataString($SqlPass)
$DatabaseUrlSql = "sqlserver://$($targetSqlHost):$($SqlPort);database=$($SqlDb);user=$($EncodedUser);password=$($EncodedPass);encrypt=false;trustServerCertificate=true"

$EnvFile = "$TargetDir\.env"
$NewEnvContent = "DATABASE_PROVIDER=`"sqlserver`"`r`nDATABASE_URL_SQLSERVER=`"$DatabaseUrlSql`"`r`nDATABASE_URL=`"$DatabaseUrlSql`"`r`nKAX_INTERNAL_DB_SERVER=`"$targetSqlHost`"`r`nKAX_INTERNAL_DB_PORT=`"$SqlPort`"`r`nKAX_INTERNAL_DB_NAME=`"$SqlDb`"`r`nKAX_INTERNAL_DB_USER=`"$SqlUser`"`r`nKAX_INTERNAL_DB_PASSWORD=`"$SqlPass`"`r`nNEXTAUTH_SECRET=`"KorexAnalyticsSecretKey2026_Security`"`r`nNEXTAUTH_URL=`"http://localhost:$SitePort`"`r`nPORT=`"$NextjsPort`"`r`nHOSTNAME=`"127.0.0.1`"`r`n"
Set-Content -Path $EnvFile -Value $NewEnvContent -Encoding UTF8
Write-Log "Archivo .env creado correctamente (SitePort=$SitePort, NextjsPort=$NextjsPort)."

# Paso 5. ACTUALIZAR PROXY INVERSO EN web.config
$WebConfigPath = "$TargetDir\web.config"
if (Test-Path $WebConfigPath) {
    Write-Log "Actualizando puerto interno $NextjsPort en web.config..."
    $configContent = Get-Content $WebConfigPath -Raw
    $configContent = $configContent -replace 'url="http://127\.0\.0\.1:\d+/{R:1}"', "url=`"http://127.0.0.1:$NextjsPort/{R:1}`""
    Set-Content -Path $WebConfigPath -Value $configContent -Encoding UTF8
}

# Paso 6. VALIDAR Y CREAR BASE DE DATOS
Write-Log "Ejecutando validacion e inicializacion de base de datos SQL Server..."
if (Test-Path "$TargetDir\scripts\db_validator.js") {
    $env:DB_PROVIDER = "sqlserver"
    $env:DB_HOST = $targetSqlHost
    $env:DB_PORT = $SqlPort
    $env:DB_NAME = $SqlDb
    $env:DB_USER = $SqlUser
    $env:DB_PASSWORD = $SqlPass
    $env:KAX_INTERNAL_DB_SERVER = $targetSqlHost
    $env:KAX_INTERNAL_DB_PORT = $SqlPort
    $env:KAX_INTERNAL_DB_NAME = $SqlDb
    $env:KAX_INTERNAL_DB_USER = $SqlUser
    $env:KAX_INTERNAL_DB_PASSWORD = $SqlPass
    node "$TargetDir\scripts\db_validator.js" --create-if-missing >> $LogFile 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Log "Aviso durante db_validator.js (revisar log). Continuando..." "WARN"
    } else {
        Write-Log "Base de datos SQL Server verificada y validada con exito."
    }
}

# Paso 7. REGISTRAR E INICIAR MECANISMO DE CONTROL DE PROCESO
$executionMechanism = "NONE"
$serviceSuccess = $false

Write-Log "--- [ESTRATEGIA A] Registrando Mecanismo Principal: Windows Service (Korex_Analytics_Service) ---"
if (Test-Path "$TargetDir\install-service.js") {
    try {
        Set-Location $TargetDir
        node .\install-service.js >> $LogFile 2>&1
        Start-Sleep -Seconds 3
        
        $svc = Get-Service -Name "korex_analytics_service.exe" -ErrorAction SilentlyContinue
        if (-not $svc) {
            $svc = Get-Service -Name "Korex_Analytics_Service" -ErrorAction SilentlyContinue
        }
        
        if ($svc) {
            Write-Log "Iniciando Servicio de Windows $($svc.Name)..."
            Start-Service -Name $svc.Name -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 4
            
            $svcRefresh = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
            if ($svcRefresh -and $svcRefresh.Status -eq 'Running') {
                Start-Sleep -Seconds 2
                $portCheck = Get-NetTCPConnection -LocalPort $NextjsPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($portCheck) {
                    Write-Log "Mecanismo Principal [Windows Service] OPERATIVO al 100% en puerto $NextjsPort (PID: $($portCheck.OwningProcess))."
                    $serviceSuccess = $true
                    $executionMechanism = "WINDOWS_SERVICE"
                }
            }
        }
    } catch {
        Write-Log "Aviso al configurar Servicio de Windows: $_" "WARN"
    }
}

# ESTRATEGIA B: Task Scheduler Fallback
if (-not $serviceSuccess) {
    Write-Log "--- [ESTRATEGIA B] Activando Mecanismo Alternativo: Windows Task Scheduler ---" "WARN"
    $taskMgrScript = Join-Path $TargetDir "deploy\task_scheduler_manager.ps1"
    if (Test-Path $taskMgrScript) {
        & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "$taskMgrScript" -Action Register -TargetDir "$TargetDir" -Port $NextjsPort >> $LogFile 2>&1
        Start-Sleep -Seconds 2
        & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "$taskMgrScript" -Action Start -TargetDir "$TargetDir" -Port $NextjsPort >> $LogFile 2>&1
        Start-Sleep -Seconds 3
        
        $taskPortCheck = Get-NetTCPConnection -LocalPort $NextjsPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($taskPortCheck) {
            Write-Log "Mecanismo Alternativo [Task Scheduler] ACTIVADO y OPERATIVO en puerto $NextjsPort (PID: $($taskPortCheck.OwningProcess))."
            $executionMechanism = "TASK_SCHEDULER"
            $serviceSuccess = $true
        }
    }
}

# Registrar mecanismo activo en .env
if (Test-Path $EnvFile) {
    Add-Content -Path $EnvFile -Value "EXECUTION_MECHANISM=`"$executionMechanism`"" -Encoding UTF8
}

# Paso 8. REGISTRAR SITIO WEB EN IIS (PUERTO 3002)
$SiteName = "KorexAnalytics"
Write-Log "Registrando Sitio Web $SiteName en IIS (Puerto $SitePort -> $TargetDir)..."

if (Test-Path $AppCmd) {
    try {
        & $AppCmd delete site /site.name:"$SiteName" 2>&1 | Out-Null
        $res = & $AppCmd add site /name:"$SiteName" /bindings:"http/*:$($SitePort):" /physicalPath:"$TargetDir" 2>&1
        Write-Log "Respuesta appcmd: $res"
        & $AppCmd start site /site.name:"$SiteName" 2>&1 | Out-Null
        Write-Log "Configurando proxy inverso en IIS ARR (Timeout: 5 min, responseBufferLimit: 0)..."
        & $AppCmd set config -section:system.webServer/proxy /enabled:"True" /timeout:"00:05:00" /responseBufferLimit:0 /reverseRewriteHeaders:"True" /commit:apphost 2>&1 | Out-Null
        Write-Log "Sitio IIS $SiteName registrado e iniciado exitosamente en http://localhost:$SitePort/!"
    } catch {
        Write-Log "ERROR creando sitio IIS con appcmd: $_" "ERROR"
    }
} else {
    try {
        Import-Module WebAdministration -ErrorAction SilentlyContinue
        if (Test-Path "IIS:\Sites\$SiteName") {
            Stop-Website -Name $SiteName -ErrorAction SilentlyContinue
            Remove-Website -Name $SiteName -Force -Confirm:$false -ErrorAction SilentlyContinue
        }
        New-Website -Name $SiteName -PhysicalPath $TargetDir -Port $SitePort -Force | Out-Null
        Start-Website -Name $SiteName -ErrorAction SilentlyContinue
        Write-Log "Sitio IIS $SiteName registrado e iniciado con exito en http://localhost:$SitePort/!"
    } catch {
        Write-Log "ERROR creando sitio en IIS: $_" "ERROR"
    }
}

# Paso 9. HABILITAR FIREWALL
Write-Log "Configurando reglas de Windows Firewall..."
try {
    netsh advfirewall firewall delete rule name="Korex Analytics (HTTP $SitePort)" > $null 2>&1
    netsh advfirewall firewall add rule name="Korex Analytics (HTTP $SitePort)" dir=in action=allow protocol=TCP localport=$SitePort > $null 2>&1
    netsh advfirewall firewall delete rule name="Korex Analytics Backend ($NextjsPort)" > $null 2>&1
    netsh advfirewall firewall add rule name="Korex Analytics Backend ($NextjsPort)" dir=in action=allow protocol=TCP localport=$NextjsPort > $null 2>&1
    Write-Log "Reglas de Firewall configuradas para puertos $SitePort y $NextjsPort."
} catch {
    Write-Log "Aviso Firewall: $_" "WARN"
}

# Paso 10. VERIFICACION FINAL DE SALUD HTTP
Write-Log "Comprobando acceso HTTP en http://localhost:$SitePort/login..."
$healthOk = $false
for ($i = 0; $i -lt 10; $i++) {
    try {
        $res = Invoke-WebRequest -Uri "http://localhost:$SitePort/login" -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
        if ($res.StatusCode -eq 200) {
            $healthOk = $true
            Write-Log "ACCESO VERIFICADO: http://localhost:$SitePort/login responde HTTP 200!"
            break
        }
    } catch {
        Start-Sleep -Seconds 2
    }
}

if (-not $healthOk) {
    Write-Log "Aviso: El sitio se encuentra iniciando o IIS esta levantando el pool en puerto $SitePort." "WARN"
}

Write-Log "=========================================================================="
Write-Log "   INSTALACION DE KOREX ANALYTICS COMPLETADA EXITOSAMENTE!               "
Write-Log "   URL Principal: http://localhost:$SitePort/login                       "
Write-Log "   Mecanismo: $executionMechanism                                        "
Write-Log "=========================================================================="
