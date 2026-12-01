@echo off
cd /d "%~dp0"
title Generador del Actualizador - Korex_Analytics_Update_Setup.exe
chcp 65001 > nul
cls

echo ============================================================================
echo         GENERADOR DEL ACTUALIZADOR STANDALONE - KOREX ANALYTICS            
echo ============================================================================
echo.

echo [PASO 0] Validando estructura de base de datos...
node "%~dp0scripts\db_validator.js" --verify-only
if %errorlevel% neq 0 (
    echo.
    echo ============================================================================
    echo ERROR: Fallo la validacion previa de objetos de base de datos.
    echo ============================================================================
    pause
    exit /b %errorlevel%
)

set /p COMPILAR_NEXT="Desea compilar el proyecto Next.js en Modo Standalone? (S/N) [S]: "
set "ARGS_EMPAQUETAR="
if /i "%COMPILAR_NEXT%"=="N" (
    set "ARGS_EMPAQUETAR=-SkipBuild"
)
echo.

echo [PASO 1] Ejecutando script de empaquetado standalone (deploy\Generar_Empaquetado.ps1)...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy\Generar_Empaquetado.ps1" %ARGS_EMPAQUETAR%
if %errorlevel% neq 0 (
    echo Error durante el empaquetado.
    pause
    exit /b %errorlevel%
)
echo.

echo [PASO 2] Buscando Inno Setup y compilando Korex_Analytics_Update_Setup.exe...
set "ISCC_PATH="
if exist "%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe" set "ISCC_PATH=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
if exist "%ProgramFiles%\Inno Setup 6\ISCC.exe" set "ISCC_PATH=%ProgramFiles%\Inno Setup 6\ISCC.exe"
if exist "C:\Inno Setup 6\ISCC.exe" set "ISCC_PATH=C:\Inno Setup 6\ISCC.exe"
if exist "%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe" set "ISCC_PATH=%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe"

if "%ISCC_PATH%"=="" (
    echo Error: No se pudo encontrar Inno Setup ^(ISCC.exe^).
    echo Por favor instale Inno Setup 6 para compilar el actualizador ejecutable.
    pause
    exit /b 1
)

echo Compilando actualizador con Inno Setup en: "%ISCC_PATH%"
"%ISCC_PATH%" /Qp "%~dp0deploy\Korex_Analytics_Update.iss"
if %errorlevel% neq 0 (
    echo Error compilando el actualizador con Inno Setup.
    pause
    exit /b %errorlevel%
)
echo.

echo ============================================================================
echo   EXITO: Actualizador standalone autoejecutable generado en:
echo   Actualizador\Korex_Analytics_Update_Setup.exe
echo ============================================================================
echo.
pause
