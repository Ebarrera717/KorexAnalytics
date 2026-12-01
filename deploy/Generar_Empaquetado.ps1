param(
    [switch]$SkipBuild
)

Write-Host "============================================================================" -ForegroundColor Cyan
Write-Host "       KOREX ANALYTICS - CONSTRUCCION DEL PAQUETE DE INSTALACION           " -ForegroundColor Cyan
Write-Host "============================================================================" -ForegroundColor Cyan

$RootDir = Split-Path -Parent $PSScriptRoot
$ReleaseDir = "$RootDir\RELEASE_KAX"
Set-Location $RootDir

# 1. Compilación de Next.js en Modo Standalone
if ($SkipBuild) {
    Write-Host ""
    Write-Host "[1/5] OMITIENDO COMPILACION NEXT.JS (-SkipBuild activado)..." -ForegroundColor Yellow
} else {
    Write-Host ""
    Write-Host "[1/5] Compilando Next.js en Modo Standalone (npm run build)..." -ForegroundColor Yellow
    
    # Detener servicios locales si estuvieran ejecutándose
    Stop-Service -Name "Korex_Analytics_Service" -NoWait -ErrorAction SilentlyContinue
    Get-Process -Name node -ErrorAction SilentlyContinue | Where-Object { try { $_.Path -like "*$RootDir*" } catch { $false } } | ForEach-Object { try { $_.CloseMainWindow() | Out-Null } catch {}; if (-not $_.WaitForExit(1000)) { try { Stop-Process -Id $_.Id -ErrorAction SilentlyContinue } catch {} } }
    
    npm.cmd run build
    if ($LASTEXITCODE -ne 0) {
        Write-Host "ERROR EN COMPILACION NEXT.JS" -ForegroundColor Red
        exit 1
    }
}

# 2. Recrear directorio de Release limpio
Write-Host ""
Write-Host "[2/5] Preparando carpeta de distribucion segura RELEASE_KAX..." -ForegroundColor Yellow
if (Test-Path $ReleaseDir) {
    Get-ChildItem $ReleaseDir -Exclude "node_modules", ".next", "public" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem $ReleaseDir -Filter ".env*" -Recurse -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
} else {
    New-Item -ItemType Directory -Path $ReleaseDir -Force | Out-Null
}

# 3. Inyectar dependencias y conectores en RELEASE_KAX (node-windows, mssql, pg, dotenv)
Write-Host ""
Write-Host "[3/5] Verificando e instalando conectores runtime (node-windows, mssql, pg, dotenv)..." -ForegroundColor Yellow
$MinimalPackageJson = '{"name":"korex-analytics-standalone","version":"1.0.0","private":true,"dependencies":{"node-windows":"^1.0.0-beta.8","pg":"^8.23.1","mssql":"^12.2.1","dotenv":"^17.4.2"}}'
Set-Content -Path "$ReleaseDir\package.json" -Value $MinimalPackageJson -Encoding UTF8

if (-not (Test-Path "$ReleaseDir\node_modules\node-windows") -or -not (Test-Path "$ReleaseDir\node_modules\mssql") -or -not (Test-Path "$ReleaseDir\node_modules\dotenv")) {
    Set-Location $ReleaseDir
    npm.cmd install node-windows mssql pg dotenv --no-save --no-audit --no-fund --silent | Out-Null
    Set-Location $RootDir
}

# 4. Sincronizar Standalone (.next/standalone -> RELEASE_KAX)
Write-Host ""
Write-Host "[4/5] Sincronizando binarios Next.js Standalone..." -ForegroundColor Yellow
& robocopy "$RootDir\.next\standalone" "$ReleaseDir" /E /XO /XD ".next" /MT:16 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null

if (-not (Test-Path "$ReleaseDir\.next")) { New-Item -ItemType Directory -Path "$ReleaseDir\.next" -Force | Out-Null }
& robocopy "$RootDir\.next\standalone\.next" "$ReleaseDir\.next" /MIR /XD "static" /MT:16 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
& robocopy "$RootDir\public" "$ReleaseDir\public" /MIR /MT:16 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null

if (-not (Test-Path "$ReleaseDir\.next\static")) { New-Item -ItemType Directory -Path "$ReleaseDir\.next\static" -Force | Out-Null }
& robocopy "$RootDir\.next\static" "$ReleaseDir\.next\static" /MIR /MT:16 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null

# Sanitizar .env en Release
if (Test-Path "$ReleaseDir\.env") { Remove-Item "$ReleaseDir\.env" -Force -ErrorAction SilentlyContinue }

# Inyectar cargador de variables de entorno en server.js
$ServerJsPath = "$ReleaseDir\server.js"
if (Test-Path $ServerJsPath) {
    $EnvLoader = @'
// Polyfill global Promise.withResolvers para compatibilidad total con Node.js 18 / 20 LTS
if (typeof Promise !== 'undefined' && !Promise.withResolvers) {
  Promise.withResolvers = function() {
    let resolve, reject;
    const promise = new Promise((res, rej) => {
      resolve = res;
      reject = rej;
    });
    return { promise, resolve, reject };
  };
}
const fs = require('fs');
const path = require('path');
try {
  require('dotenv').config();
} catch (e) {
  try {
    const envPath = path.join(__dirname, '.env');
    if (fs.existsSync(envPath)) {
      fs.readFileSync(envPath, 'utf8').split(/\r?\n/).forEach(line => {
        const trimmed = line.trim();
        if (trimmed && !trimmed.startsWith('#')) {
          const eqIdx = trimmed.indexOf('=');
          if (eqIdx > 0) {
            const key = trimmed.slice(0, eqIdx).trim();
            let val = trimmed.slice(eqIdx + 1).trim();
            if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
              val = val.slice(1, -1);
            }
            process.env[key] = val;
          }
        }
      });
    }
  } catch (err) {}
}
'@
    $OriginalContent = Get-Content -Path $ServerJsPath -Raw
    $targetLine = "const path = require('path')"
    if ($OriginalContent.Contains($targetLine)) {
        $NewContent = $OriginalContent.Replace($targetLine, $EnvLoader)
    } else {
        $NewContent = $EnvLoader + "`r`n" + $OriginalContent
    }
    Set-Content -Path $ServerJsPath -Value $NewContent -Encoding UTF8
}

# 5. Copiar Herramientas, Web.Config, Service y SQL
Write-Host ""
Write-Host "[5/5] Ensamblando componentes IIS (web.config), servicio Windows y scripts..." -ForegroundColor Yellow
Copy-Item "$RootDir\web.config" -Destination "$ReleaseDir\web.config" -Force
Copy-Item "$RootDir\install-service.js" -Destination "$ReleaseDir\install-service.js" -Force
Copy-Item "$RootDir\Crear_Bases_Datos_Dual.bat" -Destination "$ReleaseDir\" -Force
if (Test-Path "$RootDir\Inyectar_SPs_Korex_Analytics.bat") { Copy-Item "$RootDir\Inyectar_SPs_Korex_Analytics.bat" -Destination "$ReleaseDir\" -Force }

if (-not (Test-Path "$ReleaseDir\SQL")) { New-Item -ItemType Directory -Path "$ReleaseDir\SQL" -Force | Out-Null }
& robocopy "$RootDir\SQL" "$ReleaseDir\SQL" /E /MT:16 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null

if (-not (Test-Path "$ReleaseDir\scripts")) { New-Item -ItemType Directory -Path "$ReleaseDir\scripts" -Force | Out-Null }
Copy-Item "$RootDir\scripts\db_validator.js" -Destination "$ReleaseDir\scripts\" -Force
Copy-Item "$RootDir\scripts\init_dual_databases.js" -Destination "$ReleaseDir\scripts\" -Force

if (-not (Test-Path "$ReleaseDir\deploy")) { New-Item -ItemType Directory -Path "$ReleaseDir\deploy" -Force | Out-Null }
Copy-Item "$RootDir\deploy\task_scheduler_manager.ps1" -Destination "$ReleaseDir\deploy\" -Force
Copy-Item "$RootDir\deploy\Setup_KorexAnalytics_Silent.ps1" -Destination "$ReleaseDir\deploy\" -Force
Copy-Item "$RootDir\deploy\Update_KorexAnalytics_Silent.ps1" -Destination "$ReleaseDir\deploy\" -Force

# Validar integridad de dependencias críticas en RELEASE_KAX\node_modules
$RequiredModules = @("next", "react", "react-dom", "mssql", "node-windows")
foreach ($mod in $RequiredModules) {
    if (-not (Test-Path "$ReleaseDir\node_modules\$mod\package.json")) {
        if (Test-Path "$RootDir\.next\standalone\node_modules\$mod") {
            & robocopy "$RootDir\.next\standalone\node_modules\$mod" "$ReleaseDir\node_modules\$mod" /E /XO /MT:16 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
        } elseif (Test-Path "$RootDir\node_modules\$mod") {
            & robocopy "$RootDir\node_modules\$mod" "$ReleaseDir\node_modules\$mod" /E /XO /MT:16 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
        }
    }
    if (-not (Test-Path "$ReleaseDir\node_modules\$mod\package.json")) {
        Write-Host "[ERROR CRITICO] El modulo obligatorio '$mod' no se encuentra en RELEASE_KAX\node_modules." -ForegroundColor Red
        exit 1
    }
}

Write-Host "[OK] Verificados modulos obligatorios: $($RequiredModules -join ', ')" -ForegroundColor Green
Write-Host ""
Write-Host "==========================================================================" -ForegroundColor Green
Write-Host " PAQUETE RELEASE_KAX CONSTRUIDO CON EXITO!" -ForegroundColor Green
Write-Host "==========================================================================" -ForegroundColor Green
exit 0
