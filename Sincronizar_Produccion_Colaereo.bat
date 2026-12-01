@echo off
cd /d "%~dp0"
title Sincronizar SPs, Plantillas y Tableros - Colaereo (192.168.15.8)
chcp 65001 > nul
cls

echo ============================================================================
echo   SINCRONIZAR SPs, PLANTILLAS Y TABLEROS -> COLAEREO (192.168.15.8)
echo ============================================================================
echo.
echo Este script extrae de la base local (127.0.0.1) y sincroniza en Colaereo:
echo   1. Catalogo de Procedimientos Almacenados (KAX_ExecutionProcedure)
echo   2. Plantillas de Ejecucion y Filtros (KAX_ExecutionPreset)
echo   3. Tableros Analiticos y Widgets (KAX_Dashboard)
echo   4. Perfiles de Conexion SQL Server (KAX_SQLConnectionProfile)
echo   5. Reglas de Fare Basis (KAX_FareBasisRule)
echo.
echo Ademas, genera el archivo T-SQL:
echo   SQL\Migrar_Plantillas_Tableros_Colaereo.sql
echo.

node scripts\sincronizar_produccion_colaereo.js
if %errorlevel% neq 0 (
    echo.
    echo ============================================================================
    echo ERROR: Ocurrio un fallo durante la sincronizacion a produccion.
    echo ============================================================================
    pause
    exit /b %errorlevel%
)

echo.
echo ============================================================================
echo  EXITO: La sincronizacion hacia 192.168.15.8 finalizo satisfactoriamente!
echo  Abra en su navegador: http://192.168.15.8:3002/login
echo ============================================================================
pause
exit /b 0
