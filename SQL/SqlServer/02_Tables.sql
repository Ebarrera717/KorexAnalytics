-- ============================================================================
-- PROYECTO: KOREX ANALYTICS
-- OBJETO: DDL - Creación de Tablas Internas del Sistema
-- MOTOR: SQL Server (T-SQL)
-- REGLA: Independencia Total de AgenciasNew. Integridad referencial estricta.
-- ============================================================================

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;

-- 1. TABLA: KAX_Role (Roles y Permisos del Sistema)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_Role' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_Role] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_Role PRIMARY KEY CLUSTERED,
        [name] NVARCHAR(100) NOT NULL CONSTRAINT UQ_KAX_Role_Name UNIQUE,
        [description] NVARCHAR(255) NULL,
        [permissions] NVARCHAR(MAX) NULL, -- JSON estructurado de permisos
        [isActive] BIT NOT NULL CONSTRAINT DF_KAX_Role_IsActive DEFAULT 1,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_Role_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_Role_UpdatedAt DEFAULT SYSUTCDATETIME()
    );
END;

-- 2. TABLA: KAX_User (Usuarios de Korex Analytics)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_User' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_User] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_User PRIMARY KEY CLUSTERED,
        [name] NVARCHAR(150) NOT NULL,
        [email] NVARCHAR(255) NOT NULL CONSTRAINT UQ_KAX_User_Email UNIQUE,
        [passwordHash] NVARCHAR(255) NOT NULL,
        [roleId] INT NOT NULL CONSTRAINT FK_KAX_User_Role FOREIGN KEY REFERENCES dbo.[KAX_Role]([id]),
        [isActive] BIT NOT NULL CONSTRAINT DF_KAX_User_IsActive DEFAULT 1,
        [lastLoginAt] DATETIME2 NULL,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_User_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_User_UpdatedAt DEFAULT SYSUTCDATETIME()
    );
    CREATE NONCLUSTERED INDEX IX_KAX_User_RoleId ON dbo.[KAX_User]([roleId]);
    CREATE NONCLUSTERED INDEX IX_KAX_User_Email ON dbo.[KAX_User]([email]);
END;

-- 3. TABLA: KAX_UserParameter (Parámetros y Preferencias por Usuario)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_UserParameter' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_UserParameter] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_UserParameter PRIMARY KEY CLUSTERED,
        [userId] INT NOT NULL CONSTRAINT FK_KAX_UserParameter_User FOREIGN KEY REFERENCES dbo.[KAX_User]([id]) ON DELETE CASCADE,
        [paramKey] NVARCHAR(100) NOT NULL,
        [paramValue] NVARCHAR(MAX) NULL,
        [category] NVARCHAR(50) NOT NULL CONSTRAINT DF_KAX_UserParameter_Category DEFAULT 'GENERAL',
        [description] NVARCHAR(255) NULL,
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_UserParameter_UpdatedAt DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_KAX_UserParameter_User_Key UNIQUE ([userId], [paramKey])
    );
    CREATE NONCLUSTERED INDEX IX_KAX_UserParameter_UserId ON dbo.[KAX_UserParameter]([userId]);
END;

-- 4. TABLA: KAX_SQLConnectionProfile (Perfiles de Conexión a Servidores y Bases SQL Server)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_SQLConnectionProfile' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_SQLConnectionProfile] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_SQLConnectionProfile PRIMARY KEY CLUSTERED,
        [name] NVARCHAR(150) NOT NULL CONSTRAINT UQ_KAX_SQLConnectionProfile_Name UNIQUE,
        [server] NVARCHAR(255) NOT NULL, -- Host o IP
        [instance] NVARCHAR(100) NULL,   -- Instancia (ej: SQLEXPRESS)
        [port] INT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_Port DEFAULT 1433,
        [defaultDatabase] NVARCHAR(150) NOT NULL,
        [allowedDatabases] NVARCHAR(MAX) NULL, -- JSON Array de bases permitidas
        [username] NVARCHAR(150) NOT NULL,
        [encryptedPassword] NVARCHAR(MAX) NOT NULL, -- Cifrado AES-256
        [encrypt] BIT NOT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_Encrypt DEFAULT 0,
        [trustServerCertificate] BIT NOT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_TrustCert DEFAULT 1,
        [connectionTimeout] INT NOT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_ConnTimeout DEFAULT 15,
        [requestTimeout] INT NOT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_ReqTimeout DEFAULT 180,
        [isActive] BIT NOT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_IsActive DEFAULT 1,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_SQLConnectionProfile_UpdatedAt DEFAULT SYSUTCDATETIME()
    );
END;

-- 5. TABLA: KAX_ExecutionProcedure (Catálogo de Procedimientos Almacenados Analíticos)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_ExecutionProcedure' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_ExecutionProcedure] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_ExecutionProcedure PRIMARY KEY CLUSTERED,
        [name] NVARCHAR(200) NOT NULL CONSTRAINT UQ_KAX_ExecutionProcedure_Name UNIQUE,
        [spName] NVARCHAR(255) NOT NULL, -- Nombre del SP en SQL Server
        [description] NVARCHAR(MAX) NULL,
        [category] NVARCHAR(100) NOT NULL CONSTRAINT DF_KAX_ExecutionProcedure_Category DEFAULT 'ANALYTICS',
        [parametersConfig] NVARCHAR(MAX) NULL, -- JSON con definición de parámetros, tipos, lookups
        [isActive] BIT NOT NULL CONSTRAINT DF_KAX_ExecutionProcedure_IsActive DEFAULT 1,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_ExecutionProcedure_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_ExecutionProcedure_UpdatedAt DEFAULT SYSUTCDATETIME()
    );
END;

-- 6. TABLA: KAX_ExecutionPreset (Presets de Filtros, Columnas y Totales Guardados por Usuario)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_ExecutionPreset' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_ExecutionPreset] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_ExecutionPreset PRIMARY KEY CLUSTERED,
        [procedureId] INT NOT NULL CONSTRAINT FK_KAX_ExecutionPreset_Procedure FOREIGN KEY REFERENCES dbo.[KAX_ExecutionProcedure]([id]) ON DELETE CASCADE,
        [userId] INT NOT NULL CONSTRAINT FK_KAX_ExecutionPreset_User FOREIGN KEY REFERENCES dbo.[KAX_User]([id]) ON DELETE CASCADE,
        [name] NVARCHAR(150) NOT NULL,
        [description] NVARCHAR(255) NULL,
        [filterValues] NVARCHAR(MAX) NULL,   -- JSON con valores de filtros
        [filterConfig] NVARCHAR(MAX) NULL,   -- JSON con orden y visibilidad de filtros
        [columnConfigs] NVARCHAR(MAX) NULL,  -- JSON con renombrado y visibilidad de columnas
        [selectedTotals] NVARCHAR(MAX) NULL, -- JSON con columnas de totales
        [dashboardsConfig] NVARCHAR(MAX) NULL, -- JSON con tableros analíticos específicos de esta plantilla
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_ExecutionPreset_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_ExecutionPreset_UpdatedAt DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_KAX_ExecutionPreset_User_Proc_Name UNIQUE ([userId], [procedureId], [name])
    );
    CREATE NONCLUSTERED INDEX IX_KAX_ExecutionPreset_ProcId ON dbo.[KAX_ExecutionPreset]([procedureId]);
    CREATE NONCLUSTERED INDEX IX_KAX_ExecutionPreset_UserId ON dbo.[KAX_ExecutionPreset]([userId]);
END;

-- 7. TABLA: KAX_ExecutionRun (Registro Inmutable de Ejecuciones y Trazabilidad TRC-XXXX)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_ExecutionRun' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_ExecutionRun] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_ExecutionRun PRIMARY KEY CLUSTERED,
        [traceId] NVARCHAR(50) NOT NULL CONSTRAINT UQ_KAX_ExecutionRun_TraceId UNIQUE,
        [userId] INT NOT NULL CONSTRAINT FK_KAX_ExecutionRun_User FOREIGN KEY REFERENCES dbo.[KAX_User]([id]),
        [userName] NVARCHAR(150) NOT NULL,
        [profileId] INT NOT NULL CONSTRAINT FK_KAX_ExecutionRun_Profile FOREIGN KEY REFERENCES dbo.[KAX_SQLConnectionProfile]([id]),
        [serverHost] NVARCHAR(255) NOT NULL,
        [targetDatabase] NVARCHAR(150) NOT NULL,
        [procedureId] INT NULL CONSTRAINT FK_KAX_ExecutionRun_Procedure FOREIGN KEY REFERENCES dbo.[KAX_ExecutionProcedure]([id]),
        [spName] NVARCHAR(255) NOT NULL,
        [parametersPayload] NVARCHAR(MAX) NULL, -- Parámetros JSON sanitizados
        [status] NVARCHAR(50) NOT NULL, -- PENDING, RUNNING, SUCCESS, ERROR, CANCELLED
        [recordsCount] INT NOT NULL CONSTRAINT DF_KAX_ExecutionRun_RecordsCount DEFAULT 0,
        [durationMs] INT NOT NULL CONSTRAINT DF_KAX_ExecutionRun_DurationMs DEFAULT 0,
        [errorMessage] NVARCHAR(MAX) NULL,
        [errorDetails] NVARCHAR(MAX) NULL,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_ExecutionRun_CreatedAt DEFAULT SYSUTCDATETIME(),
        [completedAt] DATETIME2 NULL
    );
    CREATE NONCLUSTERED INDEX IX_KAX_ExecutionRun_User_Date ON dbo.[KAX_ExecutionRun]([userId], [createdAt] DESC);
    CREATE NONCLUSTERED INDEX IX_KAX_ExecutionRun_Status ON dbo.[KAX_ExecutionRun]([status]);
    CREATE NONCLUSTERED INDEX IX_KAX_ExecutionRun_TraceId ON dbo.[KAX_ExecutionRun]([traceId]);
END;

-- 8. TABLA: KAX_SystemAuditLog (Auditoría de Seguridad y Eventos del Sistema)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_SystemAuditLog' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_SystemAuditLog] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_SystemAuditLog PRIMARY KEY CLUSTERED,
        [userId] INT NULL CONSTRAINT FK_KAX_SystemAuditLog_User FOREIGN KEY REFERENCES dbo.[KAX_User]([id]),
        [action] NVARCHAR(100) NOT NULL, -- LOGIN, LOGOUT, CREATE_PROFILE, UPDATE_USER, EXECUTE_SP, etc.
        [module] NVARCHAR(100) NOT NULL, -- AUTH, USERS, SQLSERVER, EXECUTIONS, PARAMETERS
        [ipAddress] NVARCHAR(50) NULL,
        [userAgent] NVARCHAR(255) NULL,
        [details] NVARCHAR(MAX) NULL, -- JSON con detalles de la acción
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_SystemAuditLog_CreatedAt DEFAULT SYSUTCDATETIME()
    );
    CREATE NONCLUSTERED INDEX IX_KAX_SystemAuditLog_Action ON dbo.[KAX_SystemAuditLog]([action], [createdAt] DESC);
    CREATE NONCLUSTERED INDEX IX_KAX_SystemAuditLog_User ON dbo.[KAX_SystemAuditLog]([userId]);
END;

-- 9. TABLA: KAX_Dashboard (Tableros Analíticos Configurables y Widgets Guardados)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_Dashboard' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_Dashboard] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_Dashboard PRIMARY KEY CLUSTERED,
        [procedureId] INT NOT NULL CONSTRAINT FK_KAX_Dashboard_Procedure FOREIGN KEY REFERENCES dbo.[KAX_ExecutionProcedure]([id]) ON DELETE CASCADE,
        [userId] INT NOT NULL CONSTRAINT FK_KAX_Dashboard_User FOREIGN KEY REFERENCES dbo.[KAX_User]([id]) ON DELETE CASCADE,
        [name] NVARCHAR(150) NOT NULL,
        [description] NVARCHAR(255) NULL,
        [layoutConfig] NVARCHAR(MAX) NULL,   -- JSON con grid layout y filtros globales
        [widgetsConfig] NVARCHAR(MAX) NOT NULL, -- JSON con arreglo de widgets (KPIs, Charts, Tablas dinámicas)
        [isDefault] BIT NOT NULL CONSTRAINT DF_KAX_Dashboard_IsDefault DEFAULT 0,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_Dashboard_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_Dashboard_UpdatedAt DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_KAX_Dashboard_User_Proc_Name UNIQUE ([userId], [procedureId], [name])
    );
    CREATE NONCLUSTERED INDEX IX_KAX_Dashboard_ProcId ON dbo.[KAX_Dashboard]([procedureId]);
    CREATE NONCLUSTERED INDEX IX_KAX_Dashboard_UserId ON dbo.[KAX_Dashboard]([userId]);
END;

-- 10. TABLA: KAX_License (Control Criptográfico de Licenciamiento del Software)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_License' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_License] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_License PRIMARY KEY CLUSTERED,
        [clientName] NVARCHAR(255) NOT NULL,
        [nit] NVARCHAR(50) NOT NULL,
        [licenseKey] NVARCHAR(MAX) NOT NULL,
        [expirationDate] DATE NOT NULL,
        [issuedDate] DATE NULL,
        [status] NVARCHAR(50) NOT NULL CONSTRAINT DF_KAX_License_Status DEFAULT 'ACTIVE',
        [activatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_License_ActivatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_License_UpdatedAt DEFAULT SYSUTCDATETIME()
    );
END;

-- 11. TABLA: KAX_FareBasisRule (Maestro de Configuración de Extracción de Fare Basis por Aerolínea)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_FareBasisRule' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_FareBasisRule] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_FareBasisRule PRIMARY KEY CLUSTERED,
        [airlineCode] NVARCHAR(20) NOT NULL CONSTRAINT UQ_KAX_FareBasisRule_Code UNIQUE,
        [airlineName] NVARCHAR(150) NOT NULL,
        [startPos] INT NOT NULL CONSTRAINT DF_KAX_FareBasisRule_StartPos DEFAULT 1,
        [length] INT NOT NULL CONSTRAINT DF_KAX_FareBasisRule_Length DEFAULT 2,
        [separator] NVARCHAR(10) NOT NULL CONSTRAINT DF_KAX_FareBasisRule_Separator DEFAULT '/',
        [isActive] BIT NOT NULL CONSTRAINT DF_KAX_FareBasisRule_IsActive DEFAULT 1,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_FareBasisRule_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_FareBasisRule_UpdatedAt DEFAULT SYSUTCDATETIME()
    );
    CREATE NONCLUSTERED INDEX IX_KAX_FareBasisRule_AirlineCode ON dbo.[KAX_FareBasisRule]([airlineCode]);
    CREATE NONCLUSTERED INDEX IX_KAX_FareBasisRule_IsActive ON dbo.[KAX_FareBasisRule]([isActive]);
END;

-- 12. TABLA: KAX_AirlineClassCategory (Maestro de Categorías de Clases por Aerolínea)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'KAX_AirlineClassCategory' AND schema_id = SCHEMA_ID('dbo'))
BEGIN
    CREATE TABLE dbo.[KAX_AirlineClassCategory] (
        [id] INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_KAX_AirlineClassCategory PRIMARY KEY CLUSTERED,
        [airlineCode] NVARCHAR(20) NOT NULL,
        [airlineName] NVARCHAR(150) NOT NULL,
        [categoryName] NVARCHAR(100) NOT NULL,
        [classes] NVARCHAR(500) NOT NULL,
        [isActive] BIT NOT NULL CONSTRAINT DF_KAX_AirlineClassCategory_IsActive DEFAULT 1,
        [createdAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_AirlineClassCategory_CreatedAt DEFAULT SYSUTCDATETIME(),
        [updatedAt] DATETIME2 NOT NULL CONSTRAINT DF_KAX_AirlineClassCategory_UpdatedAt DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_KAX_AirlineClassCategory_AirlineCat UNIQUE ([airlineCode], [categoryName])
    );
    CREATE NONCLUSTERED INDEX IX_KAX_AirlineClassCategory_AirlineCode ON dbo.[KAX_AirlineClassCategory]([airlineCode]);
    CREATE NONCLUSTERED INDEX IX_KAX_AirlineClassCategory_CategoryName ON dbo.[KAX_AirlineClassCategory]([categoryName]);
    CREATE NONCLUSTERED INDEX IX_KAX_AirlineClassCategory_IsActive ON dbo.[KAX_AirlineClassCategory]([isActive]);
END;


