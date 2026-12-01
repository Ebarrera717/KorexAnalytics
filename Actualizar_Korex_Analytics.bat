@echo off
title ACTUALIZADOR PRODUCTIVO - KOREX ANALYTICS
chcp 65001 > nul
cd /d "%~dp0"
cls

echo ============================================================================
echo               KOREX ANALYTICS - PROGRAMA DE ACTUALIZACION                  
echo ============================================================================
echo.

:: Verificar permisos de Administrador
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [INFO] Solicitando elevacion de permisos de Administrador...
    powershell -Command "Start-Process cmd -ArgumentList '/c \"\"%~f0\" %*\"' -Verb RunAs"
    exit /b
)

if not exist package.json (
    echo [ERROR] No se encontro package.json en el directorio actual.
    pause
    exit /b 1
)

echo Directorio de actualizacion: %~dp0
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy\Update_KorexAnalytics.ps1" %*

if %errorlevel% neq 0 (
    echo.
    echo ============================================================================
    echo [ERROR] Ocurrio un fallo durante la actualizacion. Revise update_log.txt.
    echo ============================================================================
)

echo.
pause
