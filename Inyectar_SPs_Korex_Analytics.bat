@echo off
cd /d "%~dp0"
title Inyectar y Validar Stored Procedures - Korex Analytics
chcp 65001 > nul
cls

echo ============================================================================
echo      INYECTOR Y VALIDADOR DE STORED PROCEDURES - KOREX ANALYTICS           
echo ============================================================================
echo.

node scripts\db_validator.js --update-only
if %errorlevel% neq 0 (
    echo.
    echo ============================================================================
    echo ERROR: Hubo un fallo durante la validacion / inyeccion de Stored Procedures.
    echo ============================================================================
    pause
    exit /b %errorlevel%
)

echo.
echo ============================================================================
echo  EXITO: Todos los Stored Procedures y Tablas quedaron inyectados y activos!
echo ============================================================================
pause
exit /b 0
