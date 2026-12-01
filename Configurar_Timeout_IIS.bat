@echo off
title Configurar Timeout IIS ARR (5 Minutos) - Korex Analytics
chcp 65001 > nul

:: Verificar permisos de Administrador
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo ============================================================================
    echo SOLICITANDO PRIVILEGIOS DE ADMINISTRADOR...
    echo ============================================================================
    powershell -Command "Start-Process cmd -ArgumentList '/c \"\"%~f0\"\"' -Verb RunAs"
    exit /b
)

echo ============================================================================
echo   CONFIGURANDO TIMEOUT Y BUFFER EN IIS ARR (5 MINUTOS)
echo ============================================================================
echo.

set "APPCMD=%windir%\system32\inetsrv\appcmd.exe"

if not exist "%APPCMD%" (
    echo Error: No se encontro appcmd.exe en %APPCMD%.
    pause
    exit /b 1
)

echo Ejecutando appcmd para ampliar timeout a 5 minutos y buffer ilimitado...
"%APPCMD%" set config -section:system.webServer/proxy /enabled:"True" /timeout:"00:05:00" /responseBufferLimit:0 /reverseRewriteHeaders:"True" /commit:apphost

if %errorlevel% equ 0 (
    echo.
    echo ============================================================================
    echo [EXITO] Timeout de IIS ARR ampliado a 5 minutos (00:05:00) y Buffer a 0!
    echo Las consultas de larga duracion ahora podran completarse sin cortes.
    echo ============================================================================
) else (
    echo.
    echo [ERROR] No se pudo aplicar la configuracion en IIS. Revise el mensaje anterior.
)

echo.
pause
