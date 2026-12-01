/**
 * ============================================================================
 * PROYECTO: KOREX ANALYTICS
 * SCRIPT: Sincronizador de SPs, Plantillas (Presets) y Tableros (Dashboards)
 *         hacia el entorno de producción (Colaereo 192.168.15.8)
 * EJECUCIÓN: node scripts/sincronizar_produccion_colaereo.js
 * ============================================================================
 */

// Polyfill global Promise.withResolvers para Node.js LTS
if (typeof Promise !== 'undefined' && !Promise.withResolvers) {
    Promise.withResolvers = function() {
        let resolve, reject;
        const promise = new Promise((res, rej) => {
            resolve = res;
            reject = rej;
        });
        return { promise, resolve, reject };
    };
}

require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mssql = require('mssql');

const ROOT_DIR = path.resolve(__dirname, '..');
const OUTPUT_SQL = path.join(ROOT_DIR, 'SQL', 'Migrar_Plantillas_Tableros_Colaereo.sql');

// Configuración Local (Origen)
const LOCAL_CONFIG = {
    server: process.env.LOCAL_DB_HOST || '127.0.0.1',
    port: parseInt(process.env.LOCAL_DB_PORT || '1433', 10),
    database: process.env.LOCAL_DB_NAME || 'Korex_Analytics',
    user: process.env.LOCAL_DB_USER || 'zeusagencias',
    password: process.env.LOCAL_DB_PASSWORD || 'zzeusagencias',
    options: { encrypt: false, trustServerCertificate: true, connectTimeout: 10000 }
};

// Configuración Producción Colaereo (Destino)
const PROD_CONFIG = {
    server: process.env.PROD_DB_HOST || '192.168.15.8',
    port: parseInt(process.env.PROD_DB_PORT || '1433', 10),
    database: process.env.PROD_DB_NAME || 'Korex_Analytics',
    user: process.env.PROD_DB_USER || 'zeusagencias',
    password: process.env.PROD_DB_PASSWORD || 'zzeusagencias',
    options: { encrypt: false, trustServerCertificate: true, connectTimeout: 15000 }
};

function escapeSqlString(str) {
    if (str === null || str === undefined) return 'NULL';
    return "N'" + String(str).replace(/'/g, "''") + "'";
}

async function main() {
    console.log('============================================================================');
    console.log('  SINCRONIZADOR DE SPS, PLANTILLAS Y TABLEROS - KOREX ANALYTICS PRODUCCIÓN  ');
    console.log('============================================================================\n');

    console.log(`[1/5] Conectando a base de datos LOCAL [${LOCAL_CONFIG.server} / ${LOCAL_CONFIG.database}]...`);
    let localPool;
    try {
        localPool = await new mssql.ConnectionPool(LOCAL_CONFIG).connect();
        console.log('  [OK] Conexión local establecida.');
    } catch (err) {
        console.error('  [ERROR] Fallo al conectar a base local:', err.message);
        process.exit(1);
    }

    // Extraer datos locales
    console.log('\n[2/5] Extrayendo catálogos locales...');
    const procs = (await localPool.request().query('SELECT * FROM KAX_ExecutionProcedure ORDER BY id ASC')).recordset;
    const presets = (await localPool.request().query('SELECT * FROM KAX_ExecutionPreset ORDER BY id ASC')).recordset;
    const dashboards = (await localPool.request().query('SELECT * FROM KAX_Dashboard ORDER BY id ASC')).recordset;
    const profiles = (await localPool.request().query('SELECT * FROM KAX_SQLConnectionProfile ORDER BY id ASC')).recordset;
    const rules = (await localPool.request().query('SELECT * FROM KAX_FareBasisRule ORDER BY id ASC')).recordset;

    console.log(`  Procedimientos analíticos: ${procs.length}`);
    console.log(`  Plantillas (Presets): ${presets.length}`);
    console.log(`  Tableros (Dashboards): ${dashboards.length}`);
    console.log(`  Perfiles SQL Server: ${profiles.length}`);
    console.log(`  Reglas de Fare Basis: ${rules.length}`);
    await localPool.close();

    // Crear mapa de procedimientos por ID local para resolver nombres
    const localProcById = new Map();
    procs.forEach(p => localProcById.set(p.id, p));

    // Generar Script T-SQL Idempotente
    console.log('\n[3/5] Generando script T-SQL de migración e inyección segura...');
    let sql = `-- ============================================================================
-- SCRIPT DE MIGRACIÓN: PROCEDIMIENTOS, PLANTILLAS Y TABLEROS (KOREX ANALYTICS)
-- DESTINO: ${PROD_CONFIG.database} (${PROD_CONFIG.server})
-- FECHA: ${new Date().toISOString()}
-- ============================================================================

USE [${PROD_CONFIG.database}];
SET NOCOUNT ON;

BEGIN TRANSACTION;
BEGIN TRY

PRINT '>>> [1/5] Sincronizando Perfiles de Conexión SQL Server...';
`;

    // 1. Perfiles SQL
    profiles.forEach(p => {
        // En producción Colaereo, si el servidor apunta a Colaereo o localhost, normalizar
        const srv = p.server === '192.168.15.8' ? '127.0.0.1' : p.server;
        sql += `
IF NOT EXISTS (SELECT 1 FROM dbo.KAX_SQLConnectionProfile WHERE name = ${escapeSqlString(p.name)})
BEGIN
    INSERT INTO dbo.KAX_SQLConnectionProfile (
        name, server, instance, port, defaultDatabase, allowedDatabases, username,
        encryptedPassword, encrypt, trustServerCertificate, connectionTimeout, requestTimeout, isActive
    ) VALUES (
        ${escapeSqlString(p.name)}, ${escapeSqlString(srv)}, ${escapeSqlString(p.instance)}, ${p.port || 1433},
        ${escapeSqlString(p.defaultDatabase)}, ${escapeSqlString(p.allowedDatabases)}, ${escapeSqlString(p.username)},
        ${escapeSqlString(p.encryptedPassword)}, ${p.encrypt ? 1 : 0}, ${p.trustServerCertificate ? 1 : 0},
        ${p.connectionTimeout || 15}, ${p.requestTimeout || 180}, ${p.isActive ? 1 : 0}
    );
END
ELSE
BEGIN
    UPDATE dbo.KAX_SQLConnectionProfile SET
        defaultDatabase = ${escapeSqlString(p.defaultDatabase)},
        allowedDatabases = ${escapeSqlString(p.allowedDatabases)},
        updatedAt = SYSUTCDATETIME()
    WHERE name = ${escapeSqlString(p.name)};
END;
`;
    });

    // 2. Procedimientos
    sql += `\nPRINT '>>> [2/5] Sincronizando Catálogo de Procedimientos Analíticos (KAX_ExecutionProcedure)...';\n`;
    procs.forEach(p => {
        sql += `
IF NOT EXISTS (SELECT 1 FROM dbo.KAX_ExecutionProcedure WHERE name = ${escapeSqlString(p.name)})
BEGIN
    INSERT INTO dbo.KAX_ExecutionProcedure (
        name, spName, description, category, parametersConfig, isActive
    ) VALUES (
        ${escapeSqlString(p.name)}, ${escapeSqlString(p.spName)}, ${escapeSqlString(p.description)},
        ${escapeSqlString(p.category)}, ${escapeSqlString(p.parametersConfig)}, ${p.isActive ? 1 : 0}
    );
END
ELSE
BEGIN
    UPDATE dbo.KAX_ExecutionProcedure SET
        spName = ${escapeSqlString(p.spName)},
        description = ${escapeSqlString(p.description)},
        category = ${escapeSqlString(p.category)},
        parametersConfig = ${escapeSqlString(p.parametersConfig)},
        isActive = ${p.isActive ? 1 : 0},
        updatedAt = SYSUTCDATETIME()
    WHERE name = ${escapeSqlString(p.name)};
END;
`;
    });

    // 3. Plantillas (Presets)
    sql += `\nPRINT '>>> [3/5] Sincronizando Plantillas de Ejecución (KAX_ExecutionPreset)...';\n`;
    presets.forEach(pr => {
        const proc = localProcById.get(pr.procedureId);
        if (!proc) return;
        sql += `
DECLARE @procId_${pr.id} INT;
SELECT @procId_${pr.id} = id FROM dbo.KAX_ExecutionProcedure WHERE name = ${escapeSqlString(proc.name)};

IF @procId_${pr.id} IS NOT NULL
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.KAX_ExecutionPreset WHERE userId = 1 AND procedureId = @procId_${pr.id} AND name = ${escapeSqlString(pr.name)})
    BEGIN
        INSERT INTO dbo.KAX_ExecutionPreset (
            procedureId, userId, name, description, filterValues, filterConfig, columnConfigs, selectedTotals, dashboardsConfig
        ) VALUES (
            @procId_${pr.id}, 1, ${escapeSqlString(pr.name)}, ${escapeSqlString(pr.description)},
            ${escapeSqlString(pr.filterValues)}, ${escapeSqlString(pr.filterConfig)}, ${escapeSqlString(pr.columnConfigs)},
            ${escapeSqlString(pr.selectedTotals)}, ${escapeSqlString(pr.dashboardsConfig)}
        );
    END
    ELSE
    BEGIN
        UPDATE dbo.KAX_ExecutionPreset SET
            description = ${escapeSqlString(pr.description)},
            filterValues = ${escapeSqlString(pr.filterValues)},
            filterConfig = ${escapeSqlString(pr.filterConfig)},
            columnConfigs = ${escapeSqlString(pr.columnConfigs)},
            selectedTotals = ${escapeSqlString(pr.selectedTotals)},
            dashboardsConfig = ${escapeSqlString(pr.dashboardsConfig)},
            updatedAt = SYSUTCDATETIME()
        WHERE userId = 1 AND procedureId = @procId_${pr.id} AND name = ${escapeSqlString(pr.name)};
    END;
END;
`;
    });

    // 4. Tableros (Dashboards)
    sql += `\nPRINT '>>> [4/5] Sincronizando Tableros de Control (KAX_Dashboard)...';\n`;
    dashboards.forEach(d => {
        const proc = localProcById.get(d.procedureId);
        if (!proc) return;
        sql += `
DECLARE @dashProcId_${d.id} INT;
SELECT @dashProcId_${d.id} = id FROM dbo.KAX_ExecutionProcedure WHERE name = ${escapeSqlString(proc.name)};

IF @dashProcId_${d.id} IS NOT NULL
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.KAX_Dashboard WHERE userId = 1 AND procedureId = @dashProcId_${d.id} AND name = ${escapeSqlString(d.name)})
    BEGIN
        INSERT INTO dbo.KAX_Dashboard (
            procedureId, userId, name, description, layoutConfig, widgetsConfig, isDefault
        ) VALUES (
            @dashProcId_${d.id}, 1, ${escapeSqlString(d.name)}, ${escapeSqlString(d.description)},
            ${escapeSqlString(d.layoutConfig)}, ${escapeSqlString(d.widgetsConfig)}, ${d.isDefault ? 1 : 0}
        );
    END
    ELSE
    BEGIN
        UPDATE dbo.KAX_Dashboard SET
            description = ${escapeSqlString(d.description)},
            layoutConfig = ${escapeSqlString(d.layoutConfig)},
            widgetsConfig = ${escapeSqlString(d.widgetsConfig)},
            isDefault = ${d.isDefault ? 1 : 0},
            updatedAt = SYSUTCDATETIME()
        WHERE userId = 1 AND procedureId = @dashProcId_${d.id} AND name = ${escapeSqlString(d.name)};
    END;
END;
`;
    });

    // 5. Reglas Fare Basis
    sql += `\nPRINT '>>> [5/5] Sincronizando Reglas Fare Basis (KAX_FareBasisRule)...';\n`;
    rules.forEach(r => {
        sql += `
IF NOT EXISTS (SELECT 1 FROM dbo.KAX_FareBasisRule WHERE airlineCode = ${escapeSqlString(r.airlineCode)})
BEGIN
    INSERT INTO dbo.KAX_FareBasisRule (airlineCode, airlineName, startPos, length, separator, isActive)
    VALUES (${escapeSqlString(r.airlineCode)}, ${escapeSqlString(r.airlineName)}, ${r.startPos || 1}, ${r.length || 2}, ${escapeSqlString(r.separator || '/')}, ${r.isActive ? 1 : 0});
END
ELSE
BEGIN
    UPDATE dbo.KAX_FareBasisRule SET
        airlineName = ${escapeSqlString(r.airlineName)},
        startPos = ${r.startPos || 1},
        length = ${r.length || 2},
        separator = ${escapeSqlString(r.separator || '/')},
        isActive = ${r.isActive ? 1 : 0},
        updatedAt = SYSUTCDATETIME()
    WHERE airlineCode = ${escapeSqlString(r.airlineCode)};
END;
`;
    });

    sql += `
COMMIT TRANSACTION;
PRINT '============================================================================';
PRINT '>>> MIGRACIÓN COMPLETADA EXITOSAMENTE EN PRODUCCIÓN COLAEREO';
PRINT '============================================================================';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    DECLARE @ErrMsg NVARCHAR(4000) = ERROR_MESSAGE();
    DECLARE @ErrSev INT = ERROR_SEVERITY();
    PRINT 'ERROR EN MIGRACIÓN: ' + @ErrMsg;
    RAISERROR(@ErrMsg, @ErrSev, 1);
END CATCH;
`;

    fs.writeFileSync(OUTPUT_SQL, sql, 'utf8');
    console.log(`  [OK] Script generado en: ${OUTPUT_SQL}`);

    // Ejecutar directamente en producción Colaereo
    console.log(`\n[4/5] Conectando a PRODUCCIÓN COLAEREO [${PROD_CONFIG.server} / ${PROD_CONFIG.database}]...`);
    let prodPool;
    try {
        prodPool = await new mssql.ConnectionPool(PROD_CONFIG).connect();
        console.log('  [OK] Conexión a Colaereo establecida.');
    } catch (err) {
        console.error('  [AVISO] No se pudo conectar directamente a Colaereo:', err.message);
        console.log('  Puede ejecutar manualmente el archivo generado en SQL Server Management Studio:');
        console.log(`  --> ${OUTPUT_SQL}`);
        process.exit(0);
    }

    console.log('\n[5/5] Inyectando datos en producción Colaereo...');
    try {
        await prodPool.request().batch(sql);
        console.log('  [OK] Procedimientos, plantillas y tableros inyectados exitosamente.');

        // Auditoría posterior en Colaereo
        const remProcs = await prodPool.request().query('SELECT COUNT(*) AS c FROM KAX_ExecutionProcedure');
        const remPresets = await prodPool.request().query('SELECT COUNT(*) AS c FROM KAX_ExecutionPreset');
        const remDashboards = await prodPool.request().query('SELECT COUNT(*) AS c FROM KAX_Dashboard');
        const remProfiles = await prodPool.request().query('SELECT COUNT(*) AS c FROM KAX_SQLConnectionProfile');

        console.log('\n============================================================================');
        console.log('        RESULTADO DE LA SINCRONIZACIÓN EN PRODUCCIÓN (192.168.15.8)         ');
        console.log('============================================================================');
        console.log(`  Procedimientos en Colaereo : ${remProcs.recordset[0].c}`);
        console.log(`  Plantillas (Presets)       : ${remPresets.recordset[0].c}`);
        console.log(`  Tableros (Dashboards)      : ${remDashboards.recordset[0].c}`);
        console.log(`  Perfiles de Conexión       : ${remProfiles.recordset[0].c}`);
        console.log('============================================================================\n');
        console.log('>>> ¡SISTEMA 100% SINCRONIZADO! Ingrese a http://192.168.15.8:3002/login');

        await prodPool.close();
    } catch (err) {
        console.error('  [ERROR] Fallo al ejecutar migración en Colaereo:', err.message);
        await prodPool.close();
        process.exit(1);
    }
}

main().catch(err => {
    console.error('Error fatal:', err);
    process.exit(1);
});
