-- ============================================================================
-- PROYECTO: KOREX ANALYTICS
-- OBJETO: Procedimientos Almacenados del Sistema Interno
-- MOTOR: SQL Server (T-SQL)
-- ============================================================================

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. SP: spKAX_RegistrarInicioEjecucion
CREATE OR ALTER PROCEDURE dbo.spKAX_RegistrarInicioEjecucion
    @traceId NVARCHAR(50),
    @userId INT,
    @userName NVARCHAR(150),
    @profileId INT,
    @serverHost NVARCHAR(255),
    @targetDatabase NVARCHAR(150),
    @procedureId INT = NULL,
    @spName NVARCHAR(255),
    @parametersPayload NVARCHAR(MAX) = NULL,
    @newExecutionId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    INSERT INTO dbo.[KAX_ExecutionRun] (
        [traceId],
        [userId],
        [userName],
        [profileId],
        [serverHost],
        [targetDatabase],
        [procedureId],
        [spName],
        [parametersPayload],
        [status],
        [recordsCount],
        [durationMs],
        [createdAt]
    )
    VALUES (
        @traceId,
        @userId,
        @userName,
        @profileId,
        @serverHost,
        @targetDatabase,
        @procedureId,
        @spName,
        @parametersPayload,
        'RUNNING',
        0,
        0,
        SYSUTCDATETIME()
    );

    SET @newExecutionId = SCOPE_IDENTITY();
END;
GO

-- 2. SP: spKAX_FinalizarEjecucion
CREATE OR ALTER PROCEDURE dbo.spKAX_FinalizarEjecucion
    @executionId INT,
    @status NVARCHAR(50), -- SUCCESS, ERROR, CANCELLED
    @recordsCount INT = 0,
    @durationMs INT = 0,
    @errorMessage NVARCHAR(MAX) = NULL,
    @errorDetails NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.[KAX_ExecutionRun]
    SET [status] = @status,
        [recordsCount] = @recordsCount,
        [durationMs] = @durationMs,
        [errorMessage] = @errorMessage,
        [errorDetails] = @errorDetails,
        [completedAt] = SYSUTCDATETIME()
    WHERE [id] = @executionId;
END;
GO

-- 3. SP: spKAX_RegistrarAuditoria
CREATE OR ALTER PROCEDURE dbo.spKAX_RegistrarAuditoria
    @userId INT = NULL,
    @action NVARCHAR(100),
    @module NVARCHAR(100),
    @ipAddress NVARCHAR(50) = NULL,
    @userAgent NVARCHAR(255) = NULL,
    @details NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.[KAX_SystemAuditLog] (
        [userId],
        [action],
        [module],
        [ipAddress],
        [userAgent],
        [details],
        [createdAt]
    )
    VALUES (
        @userId,
        @action,
        @module,
        @ipAddress,
        @userAgent,
        @details,
        SYSUTCDATETIME()
    );
END;
GO

-- 4. SP: spKAX_DashboardGuardar
CREATE OR ALTER PROCEDURE dbo.spKAX_DashboardGuardar
    @id INT = NULL,
    @procedureId INT,
    @userId INT,
    @name NVARCHAR(150),
    @description NVARCHAR(255) = NULL,
    @layoutConfig NVARCHAR(MAX) = NULL,
    @widgetsConfig NVARCHAR(MAX),
    @isDefault BIT = 0,
    @savedId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @isDefault = 1
    BEGIN
        UPDATE dbo.[KAX_Dashboard]
        SET [isDefault] = 0
        WHERE [procedureId] = @procedureId AND [userId] = @userId;
    END

    IF @id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.[KAX_Dashboard] WHERE [id] = @id)
    BEGIN
        UPDATE dbo.[KAX_Dashboard]
        SET [name] = @name,
            [description] = @description,
            [layoutConfig] = @layoutConfig,
            [widgetsConfig] = @widgetsConfig,
            [isDefault] = @isDefault,
            [updatedAt] = SYSUTCDATETIME()
        WHERE [id] = @id;

        SET @savedId = @id;
    END
    ELSE
    BEGIN
        INSERT INTO dbo.[KAX_Dashboard] (
            [procedureId], [userId], [name], [description],
            [layoutConfig], [widgetsConfig], [isDefault],
            [createdAt], [updatedAt]
        )
        VALUES (
            @procedureId, @userId, @name, @description,
            @layoutConfig, @widgetsConfig, @isDefault,
            SYSUTCDATETIME(), SYSUTCDATETIME()
        );

        SET @savedId = SCOPE_IDENTITY();
    END
END;
GO

-- 5. SP: spKAX_DashboardListar
CREATE OR ALTER PROCEDURE dbo.spKAX_DashboardListar
    @procedureId INT,
    @userId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        d.[id],
        d.[procedureId],
        d.[userId],
        u.[name] AS [userName],
        d.[name],
        d.[description],
        d.[layoutConfig],
        d.[widgetsConfig],
        d.[isDefault],
        d.[createdAt],
        d.[updatedAt]
    FROM dbo.[KAX_Dashboard] d
    LEFT JOIN dbo.[KAX_User] u ON u.[id] = d.[userId]
    WHERE d.[procedureId] = @procedureId
      AND (@userId IS NULL OR d.[userId] = @userId)
    ORDER BY d.[isDefault] DESC, d.[name] ASC;
END;
GO

-- 6. SP: spKAX_DashboardEliminar
CREATE OR ALTER PROCEDURE dbo.spKAX_DashboardEliminar
    @id INT,
    @userId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DELETE FROM dbo.[KAX_Dashboard]
    WHERE [id] = @id
      AND (@userId IS NULL OR [userId] = @userId);
END;
GO

-- 7. SP: spKAX_LicenseConsultar
CREATE OR ALTER PROCEDURE dbo.spKAX_LicenseConsultar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 1
        [id],
        [clientName],
        [nit],
        [licenseKey],
        [expirationDate],
        [issuedDate],
        [status],
        [activatedAt],
        [updatedAt],
        CASE 
            WHEN [expirationDate] < CAST(SYSUTCDATETIME() AS DATE) THEN 1 
            ELSE 0 
        END AS [isExpired],
        DATEDIFF(day, CAST(SYSUTCDATETIME() AS DATE), [expirationDate]) AS [daysRemaining]
    FROM dbo.[KAX_License]
    ORDER BY [id] DESC;
END;
GO

-- 8. SP: spKAX_LicenseAplicar
CREATE OR ALTER PROCEDURE dbo.spKAX_LicenseAplicar
    @clientName NVARCHAR(255),
    @nit NVARCHAR(50),
    @licenseKey NVARCHAR(MAX),
    @expirationDate DATE,
    @issuedDate DATE = NULL,
    @status NVARCHAR(50) = 'ACTIVE',
    @savedId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    UPDATE dbo.[KAX_License]
    SET [status] = 'INACTIVE', [updatedAt] = SYSUTCDATETIME()
    WHERE [status] = 'ACTIVE';

    INSERT INTO dbo.[KAX_License] (
        [clientName],
        [nit],
        [licenseKey],
        [expirationDate],
        [issuedDate],
        [status],
        [activatedAt],
        [updatedAt]
    )
    VALUES (
        @clientName,
        @nit,
        @licenseKey,
        @expirationDate,
        COALESCE(@issuedDate, CAST(SYSUTCDATETIME() AS DATE)),
        @status,
        SYSUTCDATETIME(),
        SYSUTCDATETIME()
    );

    SET @savedId = SCOPE_IDENTITY();
END;
GO

-- 9. SP: spKAX_UserListar
CREATE OR ALTER PROCEDURE dbo.spKAX_UserListar
    @isActive BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        u.[id],
        u.[name],
        u.[email],
        u.[roleId],
        r.[name] AS [roleName],
        r.[permissions] AS [rolePermissions],
        u.[isActive],
        u.[lastLoginAt],
        u.[createdAt],
        u.[updatedAt]
    FROM dbo.[KAX_User] u
    INNER JOIN dbo.[KAX_Role] r ON r.[id] = u.[roleId]
    WHERE (@isActive IS NULL OR u.[isActive] = @isActive)
    ORDER BY u.[name] ASC;
END;
GO

-- 10. SP: spKAX_UserGuardar
CREATE OR ALTER PROCEDURE dbo.spKAX_UserGuardar
    @id INT = NULL,
    @name NVARCHAR(150),
    @email NVARCHAR(255),
    @passwordHash NVARCHAR(255) = NULL,
    @roleId INT,
    @isActive BIT = 1,
    @savedId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.[KAX_User] WHERE [id] = @id)
    BEGIN
        UPDATE dbo.[KAX_User]
        SET [name] = @name,
            [email] = @email,
            [roleId] = @roleId,
            [isActive] = @isActive,
            [passwordHash] = CASE 
                WHEN @passwordHash IS NOT NULL AND LEN(TRIM(@passwordHash)) > 0 THEN @passwordHash 
                ELSE [passwordHash] 
            END,
            [updatedAt] = SYSUTCDATETIME()
        WHERE [id] = @id;

        SET @savedId = @id;
    END
    ELSE
    BEGIN
        INSERT INTO dbo.[KAX_User] (
            [name], [email], [passwordHash], [roleId], [isActive], [createdAt], [updatedAt]
        )
        VALUES (
            @name, @email, COALESCE(@passwordHash, ''), @roleId, @isActive, SYSUTCDATETIME(), SYSUTCDATETIME()
        );

        SET @savedId = SCOPE_IDENTITY();
    END
END;
GO

-- 11. SP: spKAX_RoleListar
CREATE OR ALTER PROCEDURE dbo.spKAX_RoleListar
    @isActive BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        [id],
        [name],
        [description],
        [permissions],
        [isActive],
        [createdAt],
        [updatedAt]
    FROM dbo.[KAX_Role]
    WHERE (@isActive IS NULL OR [isActive] = @isActive)
    ORDER BY [id] ASC;
END;
GO

-- 12. FUNCIÓN ESCALAR: fnKAX_CalcularFarebasisReal
-- Aplica la regla de extracción de caracteres individualmente a cada segmento separado por el delimitador (por defecto '/')
CREATE OR ALTER FUNCTION dbo.fnKAX_CalcularFarebasisReal
(
    @fareBasisOriginal VARCHAR(500),
    @startPos INT,
    @length INT,
    @separator VARCHAR(10) = '/'
)
RETURNS VARCHAR(500)
AS
BEGIN
    IF @fareBasisOriginal IS NULL OR LTRIM(RTRIM(@fareBasisOriginal)) = ''
        RETURN @fareBasisOriginal;

    IF @startPos IS NULL OR @startPos < 1 OR @length IS NULL OR @length <= 0
        RETURN @fareBasisOriginal;

    IF @separator IS NULL OR @separator = ''
        SET @separator = '/';

    DECLARE @resultado VARCHAR(500) = '';
    DECLARE @pos INT;
    DECLARE @segmento VARCHAR(200);
    DECLARE @transformado VARCHAR(200);
    DECLARE @restante VARCHAR(500) = @fareBasisOriginal;

    WHILE CHARINDEX(@separator, @restante) > 0
    BEGIN
        SET @pos = CHARINDEX(@separator, @restante);
        SET @segmento = SUBSTRING(@restante, 1, @pos - 1);
        SET @restante = SUBSTRING(@restante, @pos + LEN(@separator), LEN(@restante));

        SET @transformado = SUBSTRING(@segmento, @startPos, @length);
        SET @resultado = @resultado + @transformado + @separator;
    END;

    -- Último segmento (o único si no contenía separador)
    SET @segmento = @restante;
    SET @transformado = SUBSTRING(@segmento, @startPos, @length);
    SET @resultado = @resultado + @transformado;

    RETURN @resultado;
END;
GO

-- 13. SP: spKAX_FareBasisRuleListar
CREATE OR ALTER PROCEDURE dbo.spKAX_FareBasisRuleListar
    @isActive BIT = NULL,
    @search NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        [id],
        [airlineCode],
        [airlineName],
        [startPos],
        [length],
        [separator],
        [isActive],
        [createdAt],
        [updatedAt]
    FROM dbo.[KAX_FareBasisRule]
    WHERE (@isActive IS NULL OR [isActive] = @isActive)
      AND (@search IS NULL OR [airlineCode] LIKE '%' + @search + '%' OR [airlineName] LIKE '%' + @search + '%')
    ORDER BY [airlineCode] ASC;
END;
GO

-- 14. SP: spKAX_FareBasisRuleGuardar
CREATE OR ALTER PROCEDURE dbo.spKAX_FareBasisRuleGuardar
    @id INT = NULL,
    @airlineCode NVARCHAR(20),
    @airlineName NVARCHAR(150),
    @startPos INT = 1,
    @length INT = 2,
    @separator NVARCHAR(10) = '/',
    @isActive BIT = 1,
    @savedId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @separator = COALESCE(NULLIF(TRIM(@separator), ''), '/');
    SET @startPos = CASE WHEN @startPos < 1 THEN 1 ELSE @startPos END;
    SET @length = CASE WHEN @length < 1 THEN 1 ELSE @length END;

    IF @id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.[KAX_FareBasisRule] WHERE [id] = @id)
    BEGIN
        UPDATE dbo.[KAX_FareBasisRule]
        SET [airlineCode] = TRIM(@airlineCode),
            [airlineName] = TRIM(@airlineName),
            [startPos] = @startPos,
            [length] = @length,
            [separator] = @separator,
            [isActive] = @isActive,
            [updatedAt] = SYSUTCDATETIME()
        WHERE [id] = @id;

        SET @savedId = @id;
    END
    ELSE
    BEGIN
        -- Upsert por airlineCode si ya existiera
        IF EXISTS (SELECT 1 FROM dbo.[KAX_FareBasisRule] WHERE [airlineCode] = TRIM(@airlineCode))
        BEGIN
            UPDATE dbo.[KAX_FareBasisRule]
            SET [airlineName] = TRIM(@airlineName),
                [startPos] = @startPos,
                [length] = @length,
                [separator] = @separator,
                [isActive] = @isActive,
                [updatedAt] = SYSUTCDATETIME()
            WHERE [airlineCode] = TRIM(@airlineCode);

            SELECT @savedId = [id] FROM dbo.[KAX_FareBasisRule] WHERE [airlineCode] = TRIM(@airlineCode);
        END
        ELSE
        BEGIN
            INSERT INTO dbo.[KAX_FareBasisRule] (
                [airlineCode], [airlineName], [startPos], [length], [separator], [isActive], [createdAt], [updatedAt]
            )
            VALUES (
                TRIM(@airlineCode), TRIM(@airlineName), @startPos, @length, @separator, @isActive, SYSUTCDATETIME(), SYSUTCDATETIME()
            );

            SET @savedId = SCOPE_IDENTITY();
        END;
    END;
END;
GO

-- 15. SP: spKAX_FareBasisRuleEliminar
CREATE OR ALTER PROCEDURE dbo.spKAX_FareBasisRuleEliminar
    @id INT
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM dbo.[KAX_FareBasisRule] WHERE [id] = @id;
END;
GO

-- 16. SP: spKAX_AirlineClassCategoryListar
CREATE OR ALTER PROCEDURE dbo.spKAX_AirlineClassCategoryListar
    @isActive BIT = NULL,
    @search NVARCHAR(100) = NULL,
    @airlineCode NVARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        c.[id],
        c.[airlineCode],
        c.[airlineName],
        c.[categoryName],
        c.[classes],
        c.[isActive],
        c.[createdAt],
        c.[updatedAt]
    FROM dbo.[KAX_AirlineClassCategory] c
    WHERE (@isActive IS NULL OR c.[isActive] = @isActive)
      AND (@airlineCode IS NULL OR LTRIM(RTRIM(@airlineCode)) = '' OR UPPER(LTRIM(RTRIM(c.[airlineCode]))) = UPPER(LTRIM(RTRIM(@airlineCode))))
      AND (
          @search IS NULL OR LTRIM(RTRIM(@search)) = ''
          OR c.[airlineCode] LIKE '%' + LTRIM(RTRIM(@search)) + '%'
          OR c.[airlineName] LIKE '%' + LTRIM(RTRIM(@search)) + '%'
          OR c.[categoryName] LIKE '%' + LTRIM(RTRIM(@search)) + '%'
          OR c.[classes] LIKE '%' + LTRIM(RTRIM(@search)) + '%'
      )
    ORDER BY c.[airlineName] ASC, c.[categoryName] ASC;
END;
GO

-- 17. SP: spKAX_AirlineClassCategoryGuardar
CREATE OR ALTER PROCEDURE dbo.spKAX_AirlineClassCategoryGuardar
    @id INT = NULL,
    @airlineCode NVARCHAR(20),
    @airlineName NVARCHAR(150),
    @categoryName NVARCHAR(100),
    @classes NVARCHAR(500),
    @isActive BIT = 1,
    @savedId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @airlineCode = UPPER(LTRIM(RTRIM(@airlineCode)));
    SET @airlineName = LTRIM(RTRIM(@airlineName));
    SET @categoryName = LTRIM(RTRIM(@categoryName));
    SET @classes = UPPER(REPLACE(LTRIM(RTRIM(@classes)), ' ', ''));

    IF @id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.[KAX_AirlineClassCategory] WHERE [id] = @id)
    BEGIN
        UPDATE dbo.[KAX_AirlineClassCategory]
        SET [airlineCode] = @airlineCode,
            [airlineName] = @airlineName,
            [categoryName] = @categoryName,
            [classes] = @classes,
            [isActive] = @isActive,
            [updatedAt] = SYSUTCDATETIME()
        WHERE [id] = @id;

        SET @savedId = @id;
    END
    ELSE
    BEGIN
        IF EXISTS (
            SELECT 1 FROM dbo.[KAX_AirlineClassCategory]
            WHERE UPPER([airlineCode]) = @airlineCode AND UPPER([categoryName]) = UPPER(@categoryName)
        )
        BEGIN
            UPDATE dbo.[KAX_AirlineClassCategory]
            SET [airlineName] = @airlineName,
                [classes] = @classes,
                [isActive] = @isActive,
                [updatedAt] = SYSUTCDATETIME()
            WHERE UPPER([airlineCode]) = @airlineCode AND UPPER([categoryName]) = UPPER(@categoryName);

            SELECT @savedId = [id]
            FROM dbo.[KAX_AirlineClassCategory]
            WHERE UPPER([airlineCode]) = @airlineCode AND UPPER([categoryName]) = UPPER(@categoryName);
        END
        ELSE
        BEGIN
            INSERT INTO dbo.[KAX_AirlineClassCategory] (
                [airlineCode], [airlineName], [categoryName], [classes], [isActive], [createdAt], [updatedAt]
            )
            VALUES (
                @airlineCode, @airlineName, @categoryName, @classes, @isActive, SYSUTCDATETIME(), SYSUTCDATETIME()
            );

            SET @savedId = SCOPE_IDENTITY();
        END;
    END;
END;
GO

-- 18. SP: spKAX_AirlineClassCategoryEliminar
CREATE OR ALTER PROCEDURE dbo.spKAX_AirlineClassCategoryEliminar
    @id INT
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM dbo.[KAX_AirlineClassCategory] WHERE [id] = @id;
END;
GO



