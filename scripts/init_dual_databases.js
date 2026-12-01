/**
 * ============================================================================
 * PROYECTO: KOREX ANALYTICS
 * SCRIPT: Inicializador Dual de Base de Datos (SQL Server & PostgreSQL)
 * EJECUCIÓN: node scripts/init_dual_databases.js [--engine=all|sqlserver|postgresql]
 * ============================================================================
 * Cumple con los Skills de AgenciasNew:
 * - desarrollo-multibase
 * - control-integral-liberacion-db
 * - motor-engine-isolation
 */

require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mssql = require('mssql');
const { Client: PgClient } = require('pg');
const readline = require('readline');

const ROOT_DIR = path.resolve(__dirname, '..');
const SQL_DIR = path.join(ROOT_DIR, 'SQL');

// Parámetros SQL Server
const SQL_SERVER = process.env.KAX_INTERNAL_DB_SERVER || '127.0.0.1';
const SQL_PORT = parseInt(process.env.KAX_INTERNAL_DB_PORT || '1433', 10);
const SQL_DB_NAME = process.env.KAX_INTERNAL_DB_NAME || 'Korex_Analytics';
const SQL_USER = process.env.KAX_INTERNAL_DB_USER || 'zeusagencias';
const SQL_PASSWORD = process.env.KAX_INTERNAL_DB_PASSWORD || 'zzeusagencias';

// Parámetros PostgreSQL
const PG_HOST = process.env.PGHOST || '127.0.0.1';
const PG_PORT = parseInt(process.env.PGPORT || '5432', 10);
const PG_DB_NAME = process.env.PGDATABASE || 'Korex_Analytics';
const PG_USER = process.env.PGUSER || 'postgres';
const PG_PASSWORD = process.env.PGPASSWORD || process.env.KAX_INTERNAL_DB_PASSWORD || 'zzeusagencias';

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
    'KAX_FareBasisRule'
];

async function initSqlServer(customDbName = null) {
    const targetDb = customDbName || SQL_DB_NAME;
    console.log('\n============================================================================');
    console.log(`[SQL SERVER] INICIALIZANDO BASE DE DATOS [${targetDb}]`);
    console.log(`[CONFIG] Servidor: ${SQL_SERVER}:${SQL_PORT} | Usuario: ${SQL_USER}`);
    console.log('============================================================================');

    const masterConfig = {
        server: SQL_SERVER,
        port: SQL_PORT,
        user: SQL_USER,
        password: SQL_PASSWORD,
        database: 'master',
        options: { encrypt: false, trustServerCertificate: true, connectTimeout: 15000 }
    };

    let masterPool = null;
    try {
        console.log('[PASO 1] Conectando a master para verificar/crear base de datos...');
        masterPool = new mssql.ConnectionPool(masterConfig);
        await masterPool.connect();
        console.log('  [OK] Conectado a master.');

        const checkRes = await masterPool.request().query(`
            IF NOT EXISTS (SELECT 1 FROM sys.databases WHERE name = '${targetDb}')
            BEGIN
                CREATE DATABASE [${targetDb}] COLLATE SQL_Latin1_General_CP1_CI_AS;
                SELECT 'CREATED' AS status;
            END
            ELSE
            BEGIN
                SELECT 'EXISTS' AS status;
            END
        `);

        const status = checkRes.recordset[0]?.status;
        if (status === 'CREATED') {
            console.log(`  [OK] Base de datos [${targetDb}] creada exitosamente.`);
        } else {
            console.log(`  [OK] Base de datos [${targetDb}] ya existe.`);
        }
    } catch (err) {
        console.error(`  [ERROR] Fallo al verificar o crear la base de datos SQL Server: ${err.message}`);
        throw err;
    } finally {
        if (masterPool) await masterPool.close();
    }

    // 2. Conectar a targetDb y aplicar objetos
    const targetConfig = { ...masterConfig, database: targetDb };
    let targetPool = null;
    try {
        console.log(`\n[PASO 2] Conectando a [${targetDb}] para desplegar objetos...`);
        targetPool = new mssql.ConnectionPool(targetConfig);
        await targetPool.connect();
        console.log(`  [OK] Conectado a [${targetDb}].`);

        const masterScriptPath = path.join(SQL_DIR, 'SqlServer', 'Korex_Analytics_SQLServer_Completo.sql');
        if (!fs.existsSync(masterScriptPath)) {
            throw new Error(`No se encontró el script consolidado en: ${masterScriptPath}`);
        }

        console.log('[PASO 3] Ejecutando script maestro T-SQL (Tablas, Seeds, SPs)...');
        const scriptContent = fs.readFileSync(masterScriptPath, 'utf8');
        const batches = scriptContent.split(/^\s*GO\s*$/gmi).map(b => b.trim()).filter(Boolean);

        for (let i = 0; i < batches.length; i++) {
            const b = batches[i];
            if (b.toUpperCase().startsWith('USE ')) continue; // Evitar switcheos
            try {
                await targetPool.request().batch(b);
            } catch (batchErr) {
                console.error(`  [ERROR] Fallo en bloque ${i + 1}: ${batchErr.message}`);
                throw batchErr;
            }
        }
        console.log(`  [OK] Se ejecutaron ${batches.length} bloques T-SQL con éxito.`);

        // 3. Validación de Objetos
        console.log('\n[PASO 4] Verificando tablas creadas en SQL Server...');
        const tablesRes = await targetPool.request().query(`
            SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_TYPE = 'BASE TABLE' AND TABLE_NAME LIKE 'KAX_%'
        `);
        const foundTables = new Set(tablesRes.recordset.map(r => r.TABLE_NAME));
        let missing = 0;
        for (const tbl of EXPECTED_TABLES) {
            if (foundTables.has(tbl)) {
                console.log(`  [OK] Tabla: ${tbl}`);
            } else {
                console.error(`  [FALTA] Tabla: ${tbl}`);
                missing++;
            }
        }

        if (missing > 0) {
            throw new Error(`Faltan ${missing} tablas en SQL Server [${targetDb}].`);
        }

        console.log(`\n>>> SQL SERVER: Base de datos [${targetDb}] inicializada al 100% con éxito.`);
        return true;
    } catch (err) {
        console.error(`  [ERROR] Error durante la inicialización de SQL Server: ${err.message}`);
        throw err;
    } finally {
        if (targetPool) await targetPool.close();
    }
}

async function initPostgreSql(customDbName = null) {
    const targetDb = customDbName || PG_DB_NAME;
    console.log('\n============================================================================');
    console.log(`[POSTGRESQL] INICIALIZANDO BASE DE DATOS [${targetDb}]`);
    console.log(`[CONFIG] Servidor: ${PG_HOST}:${PG_PORT} | Usuario: ${PG_USER}`);
    console.log('============================================================================');

    const adminClient = new PgClient({
        host: PG_HOST,
        port: PG_PORT,
        user: PG_USER,
        password: PG_PASSWORD,
        database: 'postgres'
    });

    try {
        console.log('[PASO 1] Conectando a postgres para verificar/crear base de datos...');
        await adminClient.connect();
        console.log('  [OK] Conectado a postgres.');

        const checkDb = await adminClient.query(
            `SELECT 1 FROM pg_database WHERE datname = $1`,
            [targetDb]
        );

        if (checkDb.rows.length === 0) {
            await adminClient.query(`CREATE DATABASE "${targetDb}" WITH ENCODING 'UTF8';`);
            console.log(`  [OK] Base de datos "${targetDb}" creada exitosamente.`);
        } else {
            console.log(`  [OK] Base de datos "${targetDb}" ya existe.`);
        }
    } catch (err) {
        console.error(`  [ERROR] Fallo al verificar o crear la base de datos PostgreSQL: ${err.message}`);
        throw err;
    } finally {
        await adminClient.end();
    }

    // 2. Conectar a targetDb y aplicar objetos
    const targetClient = new PgClient({
        host: PG_HOST,
        port: PG_PORT,
        user: PG_USER,
        password: PG_PASSWORD,
        database: targetDb
    });

    try {
        console.log(`\n[PASO 2] Conectando a "${targetDb}" para desplegar esquema y funciones...`);
        await targetClient.connect();
        console.log(`  [OK] Conectado a "${targetDb}".`);

        const masterScriptPath = path.join(SQL_DIR, 'PostgreSQL', 'Korex_Analytics_PostgreSQL_Completo.sql');
        if (!fs.existsSync(masterScriptPath)) {
            throw new Error(`No se encontró el script consolidado en: ${masterScriptPath}`);
        }

        console.log('[PASO 3] Ejecutando script maestro PostgreSQL (Tablas, Seeds, Funciones)...');
        const scriptContent = fs.readFileSync(masterScriptPath, 'utf8');
        await targetClient.query(scriptContent);
        console.log('  [OK] Script maestro ejecutado exitosamente.');

        // 3. Validación de Objetos
        console.log('\n[PASO 4] Verificando tablas creadas en PostgreSQL...');
        const tablesRes = await targetClient.query(`
            SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_name LIKE 'KAX_%'
        `);
        const foundTables = new Set(tablesRes.rows.map(r => r.table_name));
        let missing = 0;
        for (const tbl of EXPECTED_TABLES) {
            if (foundTables.has(tbl)) {
                console.log(`  [OK] Tabla: ${tbl}`);
            } else {
                console.error(`  [FALTA] Tabla: ${tbl}`);
                missing++;
            }
        }

        if (missing > 0) {
            throw new Error(`Faltan ${missing} tablas en PostgreSQL "${targetDb}".`);
        }

        console.log(`\n>>> POSTGRESQL: Base de datos "${targetDb}" inicializada al 100% con éxito.`);
        return true;
    } catch (err) {
        console.error(`  [ERROR] Error durante la inicialización de PostgreSQL: ${err.message}`);
        throw err;
    } finally {
        await targetClient.end();
    }
}

async function main() {
    const args = process.argv.slice(2);
    let engine = '';

    for (const arg of args) {
        if (arg.startsWith('--engine=')) {
            engine = arg.split('=')[1].toLowerCase().trim();
        }
    }

    if (!engine) {
        console.log('============================================================================');
        console.log('     KOREX ANALYTICS - INICIALIZADOR DUAL DE BASES DE DATOS');
        console.log('============================================================================');
        console.log('Seleccione el motor de base de datos a inicializar:\n');
        console.log('  [1] Microsoft SQL Server');
        console.log('  [2] PostgreSQL');
        console.log('  [3] AMBOS Motores (SQL Server + PostgreSQL)');
        console.log('  [4] Salir\n');

        const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
        const answer = await new Promise(resolve => rl.question('Ingrese opcion [1-4] (Por defecto 1): ', resolve));
        rl.close();

        const opt = (answer || '1').trim();
        if (opt === '1') engine = 'sqlserver';
        else if (opt === '2') engine = 'postgresql';
        else if (opt === '3') engine = 'all';
        else {
            console.log('\nOperación cancelada.');
            process.exit(0);
        }
    }

    let okSql = true;
    let okPg = true;

    try {
        if (engine === 'sqlserver' || engine === 'all') {
            await initSqlServer();
        }
        if (engine === 'postgresql' || engine === 'all') {
            await initPostgreSql();
        }

        console.log('\n============================================================================');
        console.log('>>> PROCESO DE INICIALIZACIÓN COMPLETADO CON ÉXITO');
        console.log('============================================================================\n');
        process.exit(0);
    } catch (e) {
        console.error('\n============================================================================');
        console.error(`>>> PROCESO INTERRUMPIDO POR ERROR: ${e.message}`);
        console.error('============================================================================\n');
        process.exit(1);
    }
}

main();
