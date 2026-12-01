<#
.SYNOPSIS
    task_scheduler_manager.ps1
    Manejador de Tareas Programadas de Windows (Task Scheduler) para Korex Analytics.
    Mecanismo de Ejecucion Alternativo y Fallback de Produccion (Next.js Standalone).
#>

param(
    [ValidateSet("Register", "Start", "Stop", "Unregister", "Status", "Restart")]
    [string]$Action = "Status",

    [string]$TargetDir = "",
    [int]$Port = 3003
)

if ([string]::IsNullOrWhiteSpace($TargetDir)) {
    $TargetDir = $PSScriptRoot
    if ($TargetDir.EndsWith("\deploy")) {
        $TargetDir = Split-Path $TargetDir -Parent
    }
}

$TaskName = "Korex Analytics - Startup"
$MonitorTaskName = "Korex Analytics - Monitor"

function Get-NodeExecutablePath {
    $candidates = @(
        (Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue),
        "C:\Program Files\nodejs\node.exe",
        "C:\Program Files (x86)\nodejs\node.exe",
        "$TargetDir\node.exe"
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return "node.exe"
}

function Register-KorexStartupTask {
    param([string]$target, [string]$task, [int]$p)
    Write-Host "[TASK SCHEDULER] Registrando tarea de arranque del sistema: '$task'..." -ForegroundColor Cyan

    $nodeExe = Get-NodeExecutablePath
    $serverJs = Join-Path $target "server.js"
    if (-not (Test-Path $serverJs)) {
        $serverJs = Join-Path $target ".next\standalone\server.js"
    }

    $runnerBat = Join-Path $target "korex_analytics_runner.bat"
    $startupLog = Join-Path $target "korex_analytics_startup.log"
    $batContent = @"
@echo off
cd /d "$target"
set PORT=$p
set HOSTNAME=127.0.0.1
set NODE_ENV=production
echo [%date% %time%] Iniciando servidor Korex Analytics Standalone en puerto $p... >> "$startupLog"
"$nodeExe" "$serverJs" >> "$startupLog" 2>&1
echo [%date% %time%] Servidor Korex Analytics finalizo con codigo %ERRORLEVEL% >> "$startupLog"
"@
    Set-Content -Path $runnerBat -Value $batContent -Encoding ASCII -Force

    $registered = $false
    try {
        if (Get-Command Register-ScheduledTask -ErrorAction SilentlyContinue) {
            $actionObj = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"`"$runnerBat`"`"" -WorkingDirectory "$target"
            $triggerObj = New-ScheduledTaskTrigger -AtStartup
            $principalObj = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\SYSTEM" -LogonType ServiceAccount -RunLevel Highest
            $settingsObj = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 365)
            
            Register-ScheduledTask -TaskName $task -Action $actionObj -Trigger $triggerObj -Principal $principalObj -Settings $settingsObj -Force | Out-Null
            $registered = $true
            Write-Host "[TASK SCHEDULER] Tarea '$task' registrada con Register-ScheduledTask (SYSTEM, Highest)." -ForegroundColor Green
        }
    } catch {
        Write-Host "[TASK SCHEDULER] Aviso con cmdlet nativo: $($_.Exception.Message). Usando schtasks.exe..." -ForegroundColor Yellow
    }

    if (-not $registered) {
        try {
            $cmd = "schtasks.exe /create /tn `"$task`" /tr `"cmd.exe /c \`"$runnerBat\`"`" /sc onstart /ru `"SYSTEM`" /rl highest /f"
            $output = cmd.exe /c $cmd 2>&1
            if ($LASTEXITCODE -eq 0) {
                $registered = $true
                Write-Host "[TASK SCHEDULER] Tarea '$task' creada exitosamente via schtasks.exe (SYSTEM)." -ForegroundColor Green
            } else {
                $cmdUser = "schtasks.exe /create /tn `"$task`" /tr `"cmd.exe /c \`"$runnerBat\`"`" /sc onstart /rl highest /f"
                $outputUser = cmd.exe /c $cmdUser 2>&1
                if ($LASTEXITCODE -eq 0) {
                    $registered = $true
                    Write-Host "[TASK SCHEDULER] Tarea '$task' creada exitosamente con credenciales locales." -ForegroundColor Green
                } else {
                    Write-Host "[TASK SCHEDULER] ERROR registrando tarea con schtasks.exe: $outputUser" -ForegroundColor Red
                    return $false
                }
            }
        } catch {
            Write-Host "[TASK SCHEDULER] Excepcion creando tarea: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    return $registered
}

function Start-KorexTask {
    param([string]$task)
    Write-Host "[TASK SCHEDULER] Iniciando tarea: '$task'..." -ForegroundColor Cyan
    try {
        if (Get-Command Start-ScheduledTask -ErrorAction SilentlyContinue) {
            Start-ScheduledTask -TaskName $task -ErrorAction Stop
            Write-Host "[TASK SCHEDULER] Tarea '$task' iniciada exitosamente." -ForegroundColor Green
            return $true
        }
    } catch {
        # Fallback a schtasks
    }
    $res = cmd.exe /c "schtasks.exe /run /tn `"$task`"" 2>&1
    Write-Host "[TASK SCHEDULER] Resultado schtasks run: $res"
    return ($LASTEXITCODE -eq 0)
}

function Stop-KorexTask {
    param([string]$task, [string]$target, [int]$p)
    Write-Host "[TASK SCHEDULER] Deteniendo tarea: '$task'..." -ForegroundColor Yellow
    try {
        if (Get-Command Stop-ScheduledTask -ErrorAction SilentlyContinue) {
            Stop-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
        }
    } catch {}
    cmd.exe /c "schtasks.exe /end /tn `"$task`"" 2>&1 | Out-Null

    # Matar proceso node si está escuchando en el puerto
    try {
        $conn = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($conn) {
            $pidToKill = $conn.OwningProcess
            Write-Host "[TASK SCHEDULER] Deteniendo proceso Node en puerto $p (PID: $pidToKill)..." -ForegroundColor Yellow
            $proc = Get-Process -Id $pidToKill -ErrorAction SilentlyContinue
            if ($proc) {
                try { $proc.CloseMainWindow() | Out-Null } catch {}
                if (-not $proc.WaitForExit(2000)) {
                    Stop-Process -Id $pidToKill -Force -ErrorAction SilentlyContinue
                }
            }
        }
    } catch {}
}

function Unregister-KorexTask {
    param([string]$task)
    Write-Host "[TASK SCHEDULER] Eliminando tarea: '$task'..." -ForegroundColor Yellow
    try {
        if (Get-Command Unregister-ScheduledTask -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
        }
    } catch {}
    cmd.exe /c "schtasks.exe /delete /tn `"$task`" /f" 2>&1 | Out-Null
}

switch ($Action) {
    "Register" {
        Register-KorexStartupTask -target $TargetDir -task $TaskName -p $Port
    }
    "Start" {
        Start-KorexTask -task $TaskName
    }
    "Stop" {
        Stop-KorexTask -task $TaskName -target $TargetDir -p $Port
    }
    "Restart" {
        Stop-KorexTask -task $TaskName -target $TargetDir -p $Port
        Start-Sleep -Seconds 2
        Start-KorexTask -task $TaskName
    }
    "Unregister" {
        Stop-KorexTask -task $TaskName -target $TargetDir -p $Port
        Unregister-KorexTask -task $TaskName
    }
    "Status" {
        try {
            $t = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
            if ($t) {
                Write-Host "[TASK SCHEDULER] Tarea '$TaskName': Estado = $($t.State)" -ForegroundColor Green
            } else {
                Write-Host "[TASK SCHEDULER] Tarea '$TaskName' NO encontrada." -ForegroundColor Yellow
            }
        } catch {
            cmd.exe /c "schtasks.exe /query /tn `"$TaskName`""
        }
    }
}
