@echo off
title KOREX ANALYTICS - CREACION DE BASES DE DATOS (SQL SERVER Y POSTGRESQL)
chcp 65001 > nul
cd /d "%~dp0"
cls

echo ============================================================================
echo       KOREX ANALYTICS - CREACION E INICIALIZACION DE BASES DE DATOS        
echo                 Microsoft SQL Server ^& PostgreSQL 18
echo ============================================================================
echo.
echo Directorio: %~dp0
echo.

if not exist package.json (
    echo [ERROR] No se encontro package.json en el directorio.
    pause
    exit /b 1
)

if not exist node_modules (
    echo [INFO] Instalando dependencias de Node.js...
    call npm install
    if errorlevel 1 (
        echo [ERROR] Error durante npm install.
        pause
        exit /b 1
    )
)

node "%~dp0scripts\init_dual_databases.js" %*

if errorlevel 1 (
    echo.
    echo ============================================================================
    echo [ERROR] Ocurrio un fallo durante la inicializacion de la base de datos.
    echo ============================================================================
) else (
    echo.
    echo ============================================================================
    echo [EXITO] Proceso finalizado correctamente.
    echo ============================================================================
)

echo.
pause
