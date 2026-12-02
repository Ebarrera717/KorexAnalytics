/**
 * ============================================================================
 * PROYECTO: KOREX ANALYTICS
 * SCRIPT: Validador y Auditor de Base de Datos para Instalador y Actualizador
 * EJECUCIÓN: node scripts/db_validator.js [--verify-only | --create-if-missing | --update-only]
 * ============================================================================
 */

// Polyfill global Promise.withResolvers para Node.js < 22 (Node 18/20 LTS)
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
const { Client: PgClient } = require('pg');

const ROOT_DIR = path.resolve(__dirname, '..');
const SQL_DIR = path.join(ROOT_DIR, 'SQL');

const EXPECTED_TABLES = [
    'KAX_Role',
    'KAX_User',
    'KAX_UserParameter',
    'KAX_SQLConnectionProfile',
    'KAX_ExecutionProcedure',
    'KAX_ExecutionPreset',
    'KAX_ExecutionRun',
    'KAX_SystemAuditLog',
    'KAX_Dashboard',
    'KAX_License',
    'KAX_FareBasisRule',
    'KAX_AirlineClassCategory'
];

const EXPECTED_PROCEDURES = [
    'spKAX_RegistrarInicioEjecucion',
    'spKAX_FinalizarEjecucion',
    'spKAX_RegistrarAuditoria',
    'spKAX_DashboardGuardar',
    'spKAX_DashboardListar',
    'spKAX_DashboardEliminar',
    'spKAX_LicenseConsultar',
    'spKAX_LicenseAplicar',
    'spKAX_UserListar',
    'spKAX_UserGuardar',
    'spKAX_RoleListar',
    'spKAX_FareBasisRuleListar',
    'spKAX_FareBasisRuleGuardar',
    'spKAX_FareBasisRuleEliminar',
    'spKAX_AirlineClassCategoryListar',
    'spKAX_AirlineClassCategoryGuardar',
    'spKAX_AirlineClassCategoryEliminar'
];

function parseDatabaseUrl(urlStr) {
    if (!urlStr) return {};
    try {
        const clean = urlStr.replace(/^(sqlserver|mssql):\/\//, '');
        const parts = clean.split(';');
        const hostPort = parts[0];
        let server = '127.0.0.1';
        let port = 1433;
        if (hostPort.includes(':')) {
            const [h, p] = hostPort.split(':');
            server = h;
            port = parseInt(p, 10) || 1433;
        } else if (hostPort) {
            server = hostPort;
        }

        let database = 'Korex_Analytics';
        let user = 'sa';
        let password = '';

        for (const part of parts.slice(1)) {
            const [k, ...vParts] = part.split('=');
            const key = k?.trim().toLowerCase();
            const val = decodeURIComponent(vParts.join('=').trim());
            if (key === 'database') database = val;
            if (key === 'user' || key === 'user id' || key === 'uid') user = val;
            if (key === 'password' || key === 'pwd') password = val;
        }
        return { server, port, database, user, password };
    } catch {
        return {};
    }
}

// Detección del motor activo según .env
function getActiveEngine() {
    if (process.env.PGDATABASE || (process.env.DB_ENGINE && process.env.DB_ENGINE.toLowerCase() === 'postgresql') || (process.env.DB_PROVIDER && process.env.DB_PROVIDER.toLowerCase() === 'postgresql')) {
        return 'postgresql';
    }
    return 'sqlserver';
}

async function validateSqlServer(mode) {
    const parsed = parseDatabaseUrl(process.env.DATABASE_URL_SQLSERVER || process.env.DATABASE_URL);

    const server = process.env.DB_HOST || process.env.KAX_INTERNAL_DB_SERVER || parsed.server || '127.0.0.1';
    const port = parseInt(process.env.DB_PORT || process.env.KAX_INTERNAL_DB_PORT || String(parsed.port || 1433), 10);
    const dbName = process.env.DB_NAME || process.env.KAX_INTERNAL_DB_NAME || parsed.database || 'Korex_Analytics';
    const user = process.env.DB_USER || process.env.KAX_INTERNAL_DB_USER || parsed.user || 'sa';
    const password = process.env.DB_PASSWORD || process.env.DB_PASS || process.env.KAX_INTERNAL_DB_PASSWORD || parsed.password || 'zzeusagencias';

    console.log(`[DB VALIDATOR] Motor: SQL Server | Host: ${server}:${port} | Base: [${dbName}] | Usuario: ${user}`);

    const masterConfig = {
        server,
        port,
        user,
        password,
        database: 'master',
        options: { encrypt: false, trustServerCertificate: true, connectTimeout: 10000 }
    };

    // 1. Verificar si la base existe
    let masterPool = null;
    let dbExists = false;
    try {
        masterPool = new mssql.ConnectionPool(masterConfig);
        await masterPool.connect();
        const res = await masterPool.request().query(`SELECT 1 AS ok FROM sys.databases WHERE name = '${dbName}'`);
        dbExists = (res.recordset.length > 0);
    } catch (e) {
        console.error(`[ERROR] No se pudo conectar a master en SQL Server: ${e.message}`);
        throw e;
    } finally {
        if (masterPool) await masterPool.close();
    }

    if (!dbExists) {
        if (mode === 'verify-only') {
            console.error(`[ERROR] La base de datos [${dbName}] NO existe en el servidor SQL Server.`);
            return false;
        }

        console.log(`[INFO] La base de datos [${dbName}] no existe. Creando...`);
        masterPool = new mssql.ConnectionPool(masterConfig);
        await masterPool.connect();
        await masterPool.request().query(`CREATE DATABASE [${dbName}] COLLATE SQL_Latin1_General_CP1_CI_AS;`);
        await masterPool.close();
        console.log(`[OK] Base de datos [${dbName}] creada.`);
    }

    // 2. Conectar a la base y verificar / actualizar objetos
    const targetConfig = { ...masterConfig, database: dbName };
    let targetPool = null;
    try {
        targetPool = new mssql.ConnectionPool(targetConfig);
        await targetPool.connect();

        if (mode === 'create-if-missing' || mode === 'update-only' || !dbExists) {
            console.log('[INFO] Aplicando / Actualizando objetos de base de datos desde scripts T-SQL...');

            // Candidatos de scripts completos o modulares
            const scriptCandidates = [
                path.join(SQL_DIR, 'SqlServer', 'Korex_Analytics_SQLServer_Completo.sql'),
                path.join(SQL_DIR, 'Korex_Analytics_SQLServer_Completo.sql'),
                path.join(SQL_DIR, 'SqlServer', '02_Tables.sql'),
                path.join(SQL_DIR, '02_Tables.sql'),
                path.join(SQL_DIR, 'SqlServer', '03_InitialData.sql'),
                path.join(SQL_DIR, '03_InitialData.sql'),
                path.join(SQL_DIR, 'SqlServer', '04_StoredProcedures.sql'),
                path.join(SQL_DIR, '04_StoredProcedures.sql')
            ];

            // Buscar primero script consolidado
            const completeScript = scriptCandidates[0];
            if (fs.existsSync(completeScript)) {
                console.log(`  Procesando script consolidado: ${path.basename(completeScript)}...`);
                const scriptContent = fs.readFileSync(completeScript, 'utf8');
                const batches = scriptContent.split(/^\s*GO\s*$/gmi).map(b => b.trim()).filter(Boolean);

                for (let i = 0; i < batches.length; i++) {
                    const b = batches[i];
                    if (b.toUpperCase().startsWith('USE ')) continue;
                    try {
                        await targetPool.request().batch(b);
                    } catch (err) {
                        // Ignorar errores no bloqueantes (como DROP previo si no existe)
                        if (!err.message.includes('Cannot drop the procedure') && !err.message.includes('does not exist')) {
                            console.warn(`  [AVISO] Bloque ${i + 1}: ${err.message}`);
                        }
                    }
                }
                console.log(`  [OK] ${batches.length} bloques T-SQL consolidados procesados.`);
            }

            // Aplicar de forma explícita 04_StoredProcedures.sql para garantizar SPs
            const spFiles = [
                path.join(SQL_DIR, 'SqlServer', '04_StoredProcedures.sql'),
                path.join(SQL_DIR, '04_StoredProcedures.sql')
            ];
            for (const spFile of spFiles) {
                if (fs.existsSync(spFile)) {
                    console.log(`  Inyectando procedimientos almacenados desde: ${path.basename(spFile)}...`);
                    const spContent = fs.readFileSync(spFile, 'utf8');
                    const spBatches = spContent.split(/^\s*GO\s*$/gmi).map(b => b.trim()).filter(Boolean);
                    for (const b of spBatches) {
                        if (b.toUpperCase().startsWith('USE ')) continue;
                        try {
                            await targetPool.request().batch(b);
                        } catch (err) {
                            console.warn(`  [AVISO SP]: ${err.message}`);
                        }
                    }
                    console.log(`  [OK] Procedimientos almacenados inyectados (${spBatches.length} bloques).`);
                    break;
                }
            }
        }

        // 3. Auditoría Estricta de Tablas
        const tablesRes = await targetPool.request().query(`
            SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_TYPE = 'BASE TABLE' AND TABLE_NAME LIKE 'KAX_%'
        `);
        const foundTables = new Set(tablesRes.recordset.map(r => r.TABLE_NAME));

        let missingTables = [];
        for (const tbl of EXPECTED_TABLES) {
            if (!foundTables.has(tbl)) {
                missingTables.push(tbl);
            }
        }

        // 4. Auditoría Estricta de SPs
        const procsRes = await targetPool.request().query(`
            SELECT ROUTINE_NAME FROM INFORMATION_SCHEMA.ROUTINES WHERE ROUTINE_TYPE = 'PROCEDURE' AND ROUTINE_NAME LIKE 'spKAX_%'
        `);
        const foundProcs = new Set(procsRes.recordset.map(r => r.ROUTINE_NAME));

        let missingProcs = [];
        for (const proc of EXPECTED_PROCEDURES) {
            if (!foundProcs.has(proc)) {
                missingProcs.push(proc);
            }
        }

        console.log('\n--- RESULTADO DE AUDITORÍA DE OBJETOS (SQL SERVER) ---');
        console.log(`  Tablas verificadas: ${foundTables.size} / ${EXPECTED_TABLES.length}`);
        console.log(`  Procedimientos verificados: ${foundProcs.size} / ${EXPECTED_PROCEDURES.length}`);

        if (missingTables.length > 0 || missingProcs.length > 0) {
            if (missingTables.length > 0) console.error(`  [FALTA] Tablas faltantes: ${missingTables.join(', ')}`);
            if (missingProcs.length > 0) console.error(`  [FALTA] SPs faltantes: ${missingProcs.join(', ')}`);
            return false;
        }

        console.log('>>> [DICTAMEN: APROBADO] Todos los objetos de base de datos están 100% íntegros y activos.\n');
        return true;
    } catch (e) {
        console.error(`[ERROR] Fallo al auditar/crear objetos en la base [${dbName}]: ${e.message}`);
        throw e;
    } finally {
        if (targetPool) await targetPool.close();
    }
}

async function validatePostgres(mode) {
    const host = process.env.PGHOST || '127.0.0.1';
    const port = parseInt(process.env.PGPORT || '5432', 10);
    const dbName = process.env.PGDATABASE || 'Korex_Analytics';
    const user = process.env.PGUSER || 'postgres';
    const password = process.env.PGPASSWORD || 'postgres';

    console.log(`[DB VALIDATOR] Motor: PostgreSQL | Host: ${host}:${port} | Base: [${dbName}]`);

    const adminClient = new PgClient({ host, port, user, password, database: 'postgres' });
    let dbExists = false;
    try {
        await adminClient.connect();
        const res = await adminClient.query(`SELECT 1 FROM pg_database WHERE datname = $1`, [dbName]);
        dbExists = (res.rowCount > 0);
    } catch (e) {
        console.error(`[ERROR] No se pudo conectar a la base postgres administrativa: ${e.message}`);
        throw e;
    } finally {
        await adminClient.end();
    }

    if (!dbExists) {
        if (mode === 'verify-only') {
            console.error(`[ERROR] La base de datos [${dbName}] NO existe en el servidor PostgreSQL.`);
            return false;
        }

        console.log(`[INFO] La base de datos [${dbName}] no existe. Creando...`);
        const createClient = new PgClient({ host, port, user, password, database: 'postgres' });
        await createClient.connect();
        await createClient.query(`CREATE DATABASE "${dbName}" WITH ENCODING 'UTF8';`);
        await createClient.end();
        console.log(`[OK] Base de datos [${dbName}] creada.`);
    }

    const targetClient = new PgClient({ host, port, user, password, database: dbName });
    try {
        await targetClient.connect();

        if (mode === 'create-if-missing' || mode === 'update-only' || !dbExists) {
            console.log('[INFO] Aplicando / Actualizando objetos de base de datos desde script maestro...');
            const scriptPath = path.join(SQL_DIR, 'PostgreSQL', 'Korex_Analytics_PostgreSQL_Completo.sql');
            if (fs.existsSync(scriptPath)) {
                const scriptContent = fs.readFileSync(scriptPath, 'utf8');
                await targetClient.query(scriptContent);
                console.log('[OK] Objetos PostgreSQL creados/actualizados exitosamente.');
            }
        }

        const tablesRes = await targetClient.query(`
            SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_name ILIKE 'kax_%'
        `);
        const foundTables = new Set(tablesRes.rows.map(r => r.table_name.toLowerCase()));

        let missingTables = [];
        for (const tbl of EXPECTED_TABLES) {
            if (!foundTables.has(tbl.toLowerCase())) {
                missingTables.push(tbl);
            }
        }

        console.log('\n--- RESULTADO DE AUDITORÍA DE OBJETOS (POSTGRESQL) ---');
        console.log(`  Tablas verificadas: ${foundTables.size} / ${EXPECTED_TABLES.length}`);

        if (missingTables.length > 0) {
            console.error(`  [FALTA] Tablas faltantes: ${missingTables.join(', ')}`);
            return false;
        }

        console.log('>>> [DICTAMEN: APROBADO] Tablas de base de datos PostgreSQL 100% íntegras.\n');
        return true;
    } catch (e) {
        console.error(`[ERROR] Fallo al auditar base PostgreSQL [${dbName}]: ${e.message}`);
        throw e;
    } finally {
        await targetClient.end();
    }
}

async function main() {
    const args = process.argv.slice(2);
    let mode = 'verify-only';
    if (args.includes('--create-if-missing')) mode = 'create-if-missing';
    if (args.includes('--update-only')) mode = 'update-only';

    const engine = getActiveEngine();
    console.log(`============================================================================`);
    console.log(`       AUDITOR Y VALIDADOR DE BASE DE DATOS KOREX ANALYTICS (${mode.toUpperCase()})`);
    console.log(`============================================================================`);

    let ok = false;
    try {
        if (engine === 'sqlserver') {
            ok = await validateSqlServer(mode);
        } else {
            ok = await validatePostgres(mode);
        }
    } catch (e) {
        console.error(`\n[FATAL] Error crítico de base de datos: ${e.message}`);
        process.exit(1);
    }

    if (!ok) {
        console.error(`[ERROR CRÍTICO] La validación de base de datos falló.`);
        process.exit(1);
    }

    console.log(`[EXITO] Validación de base de datos completada satisfactoriamente.`);
    process.exit(0);
}

if (require.main === module) {
    main();
}
