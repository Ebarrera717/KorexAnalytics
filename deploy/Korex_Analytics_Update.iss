[Setup]
AppId={{8B19C920-F729-4560-BD84-6338B7C71234}}
AppName=Korex Analytics (Actualizador)
AppVersion=1.0.0
AppPublisher=Korex Corporation
DefaultDirName=C:\Korex_Analytics
DefaultGroupName=Korex Analytics
OutputDir=..\Actualizador
OutputBaseFilename=Korex_Analytics_Update_Setup
Compression=none
SolidCompression=no
PrivilegesRequired=admin
AllowNoIcons=yes
DisableProgramGroupPage=yes
DisableDirPage=no
UsePreviousAppDir=yes
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible

[Files]
Source: "..\RELEASE_KAX\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.env, *.env.*, .env, *.bak*"
Source: "..\deploy\Update_KorexAnalytics_Silent.ps1"; DestDir: "{app}\deploy"; Flags: ignoreversion
Source: "..\deploy\task_scheduler_manager.ps1"; DestDir: "{app}\deploy"; Flags: ignoreversion

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\deploy\Update_KorexAnalytics_Silent.ps1"""; Flags: waituntilterminated; StatusMsg: "Actualizando Base de Datos e Iniciando Servicios Existentes..."
Filename: "http://localhost:3002/login"; Flags: shellexec runasoriginaluser postinstall; Description: "Abrir Korex Analytics en el Navegador"
