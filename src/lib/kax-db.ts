import '@/lib/polyfills';
import mssql from 'mssql';

let internalPool: mssql.ConnectionPool | null = null;

function parseConnectionUrl(urlStr?: string): Partial<mssql.config> {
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

export async function getInternalDbPool(): Promise<mssql.ConnectionPool> {
    if (internalPool && internalPool.connected) {
        return internalPool;
    }

    const parsed = parseConnectionUrl(process.env.DATABASE_URL_SQLSERVER || process.env.DATABASE_URL);

    const config: mssql.config = {
        server: process.env.KAX_INTERNAL_DB_SERVER || parsed.server || '127.0.0.1',
        port: parseInt(process.env.KAX_INTERNAL_DB_PORT || String(parsed.port || 1433), 10),
        database: process.env.KAX_INTERNAL_DB_NAME || parsed.database || 'Korex_Analytics',
        user: process.env.KAX_INTERNAL_DB_USER || parsed.user || 'sa',
        password: process.env.KAX_INTERNAL_DB_PASSWORD || parsed.password || 'zzeusagencias',
        options: {
            encrypt: false,
            trustServerCertificate: true,
            connectTimeout: 10000
        }
    };

    internalPool = new mssql.ConnectionPool(config);
    await internalPool.connect();
    return internalPool;
}

export async function executeInternalProcedure(
    spName: string,
    inputs: Record<string, { type: any; value: any }>,
    outputs: Record<string, any> = {}
): Promise<{ recordset: any[]; recordsets: any; output: Record<string, any> }> {
    const pool = await getInternalDbPool();
    const req = pool.request();

    for (const [name, def] of Object.entries(inputs)) {
        req.input(name, def.type, def.value);
    }

    for (const [name, type] of Object.entries(outputs)) {
        req.output(name, type);
    }

    const result = await req.execute(spName);
    return {
        recordset: (result.recordset as any[]) || [],
        recordsets: (result.recordsets as any) || [],
        output: result.output || {}
    };
}
