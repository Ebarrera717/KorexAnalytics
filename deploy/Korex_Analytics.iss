[Setup]
AppName=Korex Analytics
AppVersion=1.0.0
AppPublisher=Korex Corporation
DefaultDirName=C:\Korex_Analytics
DefaultGroupName=Korex Analytics
OutputDir=..\Instalador
OutputBaseFilename=Korex_Analytics_Setup
Compression=none
SolidCompression=no
PrivilegesRequired=admin
AllowNoIcons=yes
DisableProgramGroupPage=yes
DisableDirPage=no
UsePreviousAppDir=no
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible

[Files]
Source: "..\RELEASE_KAX\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.env, *.env.*, .env, *.bak*"
Source: "..\deploy\Setup_KorexAnalytics_Silent.ps1"; DestDir: "{app}\deploy"; Flags: ignoreversion
Source: "..\deploy\task_scheduler_manager.ps1"; DestDir: "{app}\deploy"; Flags: ignoreversion

[Code]
var
  DbServerPage: TInputQueryWizardPage;
  DbAuthPage: TInputQueryWizardPage;
  GlobalSqlHost, GlobalSqlPort, GlobalSqlDb, GlobalSqlUser, GlobalSqlPass: String;

function GetSqlHost(Param: String): String; begin Result := GlobalSqlHost; end;
function GetSqlPort(Param: String): String; begin Result := GlobalSqlPort; end;
function GetSqlDb(Param: String): String; begin Result := GlobalSqlDb; end;
function GetSqlUser(Param: String): String; begin Result := GlobalSqlUser; end;
function GetSqlPass(Param: String): String; begin Result := GlobalSqlPass; end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Exec('net.exe', 'stop Korex_Analytics_Service', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('sc.exe', 'delete Korex_Analytics_Service', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(1000);
  Result := '';
end;

procedure InitializeWizard;
begin
  // Página 1: Servidor y Base de Datos SQL Server
  DbServerPage := CreateInputQueryPage(wpSelectDir,
    'Configuracion de Servidor SQL Server', 
    'Ingrese los datos de conexion para la base de datos interna de Korex Analytics.',
    'El instalador verificara o creara automaticamente la base de datos si no existe.');

  DbServerPage.Add('Servidor / Host (ej. 127.0.0.1 o 192.168.15.8):', False);
  DbServerPage.Add('Puerto SQL Server (por defecto 1433):', False);
  DbServerPage.Add('Nombre de la Base de Datos Interna:', False);

  DbServerPage.Values[0] := '127.0.0.1';
  DbServerPage.Values[1] := '1433';
  DbServerPage.Values[2] := 'Korex_Analytics';

  // Página 2: Credenciales de SQL Server
  DbAuthPage := CreateInputQueryPage(DbServerPage.ID,
    'Credenciales de Autenticacion SQL Server', 
    'Ingrese el usuario y la contraseña con permisos de administracion (CREATE DATABASE / DDL).',
    'Asegurese de que el usuario tenga privilegios suficientes en la instancia.');

  DbAuthPage.Add('Usuario de SQL Server (ej. sa o zeusagencias):', False);
  DbAuthPage.Add('Contraseña de SQL Server:', True);

  DbAuthPage.Values[0] := 'sa';
  DbAuthPage.Values[1] := 'zzeusagencias';
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  ResultCode: Integer;
  Host, Port, DbName, User, Pass: String;
  ServerSpec, Cmd: String;
begin
  Result := True;

  if CurPageID = DbServerPage.ID then
  begin
    Host := Trim(DbServerPage.Values[0]);
    DbName := Trim(DbServerPage.Values[2]);

    if (Host = '') or (DbName = '') then
    begin
      MsgBox('Por favor complete el Servidor y el Nombre de la Base de Datos.', mbError, MB_OK);
      Result := False;
      Exit;
    end;
  end
  else if CurPageID = DbAuthPage.ID then
  begin
    Host := Trim(DbServerPage.Values[0]);
    Port := Trim(DbServerPage.Values[1]);
    DbName := Trim(DbServerPage.Values[2]);
    User := Trim(DbAuthPage.Values[0]);
    Pass := Trim(DbAuthPage.Values[1]);

    if (User = '') or (Pass = '') then
    begin
      MsgBox('Por favor ingrese el Usuario y la Contraseña de SQL Server.', mbError, MB_OK);
      Result := False;
      Exit;
    end;

    if (Port <> '') and (Port <> '1433') and (Pos(',', Host) = 0) and (Pos('\', Host) = 0) then
      ServerSpec := Host + ',' + Port
    else
      ServerSpec := Host;

    // Validar conectividad con SqlConnection a master
    Cmd := '-NoProfile -ExecutionPolicy Bypass -Command "' +
           '$sc = ''Server=' + ServerSpec + ';Database=master;User Id=' + User + ';Password=' + Pass + ';Encrypt=False;TrustServerCertificate=True;Connection Timeout=8;''; ' +
           '$conn = New-Object System.Data.SqlClient.SqlConnection($sc); ' +
           'try { $conn.Open(); $conn.Close(); exit 0; } catch { exit 1; }"';

    if Exec('powershell.exe', Cmd, '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    begin
      if ResultCode <> 0 then
      begin
        MsgBox('No se pudo conectar a SQL Server en [' + ServerSpec + '] con el usuario [' + User + '].' + #13#10#13#10 +
               'Verifique las credenciales y que el servicio de SQL Server este activo.', mbError, MB_OK);
        Result := False;
      end
      else
      begin
        GlobalSqlHost := Host;
        GlobalSqlPort := Port;
        GlobalSqlDb := DbName;
        GlobalSqlUser := User;
        GlobalSqlPass := Pass;
      end;
    end;
  end;
end;

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\deploy\Setup_KorexAnalytics_Silent.ps1"" -SqlHost ""{code:GetSqlHost}"" -SqlPort ""{code:GetSqlPort}"" -SqlDb ""{code:GetSqlDb}"" -SqlUser ""{code:GetSqlUser}"" -SqlPass ""{code:GetSqlPass}"""; Flags: waituntilterminated; StatusMsg: "Configurando Servicios IIS, Windows Service, Firewall y Base de Datos..."
Filename: "http://localhost:3002/login"; Flags: shellexec runasoriginaluser postinstall; Description: "Abrir Korex Analytics en el Navegador"
