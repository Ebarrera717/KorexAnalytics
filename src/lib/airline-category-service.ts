import mssql from 'mssql';
import { getInternalDbPool } from './kax-db';
import { SQLProfilesService } from './sql-profiles-service';
import { SQLPoolManager } from './sql-pool-manager';

export interface AirlineClassCategory {
    id: number;
    airlineCode: string;
    airlineName: string;
    categoryName: string;
    classes: string; // Lista normalizada separada por coma: "J,C,D,Z"
    isActive: boolean;
    createdAt?: string;
    updatedAt?: string;
}

export class AirlineCategoryService {
    /**
     * Normaliza una lista de clases (ej. "j, c , d / z" -> "J,C,D,Z" sin duplicados).
     */
    public static normalizeClasses(raw: string): string {
        if (!raw) return '';
        const tokens = raw
            .toUpperCase()
            .split(/[,;/\s]+/)
            .map(t => t.trim())
            .filter(Boolean);
        return Array.from(new Set(tokens)).join(',');
    }

    /**
     * Lista todas las categorías de clases por aerolínea.
     */
    public static async getAllCategories(
        isActive?: boolean,
        search?: string,
        airlineCode?: string
    ): Promise<AirlineClassCategory[]> {
        const pool = await getInternalDbPool();
        const req = pool.request();

        req.input('isActive', mssql.Bit, isActive !== undefined ? (isActive ? 1 : 0) : null);
        req.input('search', mssql.NVarChar(100), search && search.trim() ? search.trim() : null);
        req.input('airlineCode', mssql.NVarChar(20), airlineCode && airlineCode.trim() ? airlineCode.trim() : null);

        const res = await req.execute('dbo.spKAX_AirlineClassCategoryListar');
        const rows = res.recordset || [];

        return rows.map((r: any) => ({
            id: r.id,
            airlineCode: String(r.airlineCode || '').trim().toUpperCase(),
            airlineName: String(r.airlineName || '').trim(),
            categoryName: String(r.categoryName || '').trim(),
            classes: this.normalizeClasses(String(r.classes || '')),
            isActive: Boolean(r.isActive),
            createdAt: r.createdAt ? new Date(r.createdAt).toISOString() : undefined,
            updatedAt: r.updatedAt ? new Date(r.updatedAt).toISOString() : undefined
        }));
    }

    /**
     * Devuelve la lista de categorías únicas activas para el filtro multi-selección (lookup).
     */
    public static async getDistinctCategoryNames(search?: string): Promise<{ code: string; name: string }[]> {
        const all = await this.getAllCategories(true);
        const byCat = new Map<string, { label: string; airlines: Set<string> }>();

        for (const item of all) {
            const key = item.categoryName.toUpperCase();
            if (!byCat.has(key)) {
                byCat.set(key, { label: item.categoryName, airlines: new Set() });
            }
            byCat.get(key)!.airlines.add(item.airlineCode);
        }

        const q = (search || '').trim().toLowerCase();
        const result: { code: string; name: string }[] = [];

        for (const entry of byCat.values()) {
            const airlinesList = Array.from(entry.airlines).sort().join(', ');
            const displayName = `${entry.label} (${airlinesList})`;
            if (!q || entry.label.toLowerCase().includes(q) || airlinesList.toLowerCase().includes(q)) {
                result.push({ code: entry.label, name: displayName });
            }
        }

        return result.sort((a, b) => a.code.localeCompare(b.code));
    }

    /**
     * Guarda o actualiza una categoría de clase por aerolínea en la base interna y sincroniza con Zeus ERP.
     */
    public static async saveCategory(input: {
        id?: number;
        airlineCode: string;
        airlineName: string;
        categoryName: string;
        classes: string;
        isActive?: boolean;
    }): Promise<{ success: boolean; savedId: number }> {
        const pool = await getInternalDbPool();
        const req = pool.request();

        const cleanCode = (input.airlineCode || '').trim().toUpperCase();
        const cleanName = (input.airlineName || '').trim();
        const cleanCategory = (input.categoryName || '').trim();
        const cleanClasses = this.normalizeClasses(input.classes || '');
        const isActive = input.isActive !== undefined ? Boolean(input.isActive) : true;

        req.input('id', mssql.Int, input.id || null);
        req.input('airlineCode', mssql.NVarChar(20), cleanCode);
        req.input('airlineName', mssql.NVarChar(150), cleanName);
        req.input('categoryName', mssql.NVarChar(100), cleanCategory);
        req.input('classes', mssql.NVarChar(500), cleanClasses);
        req.input('isActive', mssql.Bit, isActive ? 1 : 0);
        req.output('savedId', mssql.Int);

        const res = await req.execute('dbo.spKAX_AirlineClassCategoryGuardar');
        const savedId = res.output.savedId || (input.id || 0);

        // Sincronización transparente hacia la base activa de Zeus ERP
        try {
            await this.syncAllToTargetErp();
        } catch (syncErr: any) {
            console.warn('[AIRLINE_CATEGORY_SERVICE] Sincronización secundaria a Zeus ERP omitida:', syncErr.message);
        }

        return { success: true, savedId };
    }

    /**
     * Elimina una categoría por su ID y sincroniza el estado hacia Zeus ERP.
     */
    public static async deleteCategory(id: number): Promise<boolean> {
        const pool = await getInternalDbPool();
        const req = pool.request();
        req.input('id', mssql.Int, id);
        await req.execute('dbo.spKAX_AirlineClassCategoryEliminar');

        try {
            await this.syncAllToTargetErp();
        } catch (syncErr: any) {
            console.warn('[AIRLINE_CATEGORY_SERVICE] Sincronización post-eliminación omitida:', syncErr.message);
        }

        return true;
    }

    /**
     * Sincroniza la tabla dbo.KAX_AirlineClassCategory en la base SQL Server destino del perfil activo.
     */
    private static async syncAllToTargetErp() {
        const profiles = await SQLProfilesService.getAllProfiles();
        const activeProfile = profiles.find(p => p.isActive) || profiles[0];
        if (!activeProfile) return;

        const allRules = await this.getAllCategories();
        let conn = null;

        try {
            conn = await SQLPoolManager.getConnection(activeProfile);
            const targetPool = conn.pool;

            const checkTable = await targetPool.request().query(`
                SELECT 1 FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_NAME = 'KAX_AirlineClassCategory'
            `);

            if (checkTable.recordset && checkTable.recordset.length > 0) {
                await targetPool.request().query(`DELETE FROM dbo.[KAX_AirlineClassCategory]`);
                for (const r of allRules) {
                    await targetPool.request()
                        .input('airlineCode', mssql.NVarChar(20), r.airlineCode)
                        .input('airlineName', mssql.NVarChar(150), r.airlineName)
                        .input('categoryName', mssql.NVarChar(100), r.categoryName)
                        .input('classes', mssql.NVarChar(500), r.classes)
                        .input('isActive', mssql.Bit, r.isActive ? 1 : 0)
                        .query(`
                            INSERT INTO dbo.[KAX_AirlineClassCategory] (
                                [airlineCode], [airlineName], [categoryName], [classes], [isActive], [createdAt], [updatedAt]
                            )
                            VALUES (@airlineCode, @airlineName, @categoryName, @classes, @isActive, SYSUTCDATETIME(), SYSUTCDATETIME())
                        `);
                }
            }
        } finally {
            if (conn && conn.pool) {
                try { await conn.pool.close(); } catch {}
            }
        }
    }

    /**
     * Calcula la categoría de clase en memoria para una fila de reporte (soporta múltiples segmentos ej. "S/L" y "AV - AV").
     */
    public static computeCategoriaAerolinea(
        claseRaw: string | null | undefined,
        aerolineaRaw: string | null | undefined,
        entVendedoraRaw: string | null | undefined,
        rules: AirlineClassCategory[]
    ): string {
        if (!claseRaw || !String(claseRaw).trim() || !rules || rules.length === 0) {
            return '';
        }

        const activeRules = rules.filter(r => r.isActive);
        if (activeRules.length === 0) return '';

        const claseSegments = String(claseRaw)
            .toUpperCase()
            .split('/')
            .map(s => s.trim())
            .filter(Boolean);

        if (claseSegments.length === 0) return '';

        const aeroSegments = String(aerolineaRaw || '')
            .toUpperCase()
            .split(/[-/]/)
            .map(s => s.trim())
            .filter(Boolean);

        const entUpper = String(entVendedoraRaw || '').trim().toUpperCase();
        const prefix3 = entUpper.length >= 3 ? entUpper.substring(0, 3) : '';

        const matchedCategories: string[] = [];
        const seenUpper = new Set<string>();

        claseSegments.forEach((cls, idx) => {
            const aeroSeg = aeroSegments[idx] || aeroSegments[0] || '';

            // Prioridad: 1) Sigla IATA exacta del tramo, 2) Prefijo numérico 3 dígitos de EntVendedora, 3) Nombre aerolínea en EntVendedora
            let matched = activeRules.find(r => {
                const classList = r.classes.toUpperCase().split(',').map(c => c.trim());
                return classList.includes(cls) && aeroSeg && r.airlineCode.toUpperCase() === aeroSeg;
            });

            if (!matched && prefix3) {
                matched = activeRules.find(r => {
                    const classList = r.classes.toUpperCase().split(',').map(c => c.trim());
                    return classList.includes(cls) && r.airlineCode.toUpperCase() === prefix3;
                });
            }

            if (!matched && entUpper) {
                matched = activeRules.find(r => {
                    const classList = r.classes.toUpperCase().split(',').map(c => c.trim());
                    const aName = r.airlineName.toUpperCase();
                    return classList.includes(cls) && aName && entUpper.includes(aName);
                });
            }

            if (matched && !seenUpper.has(matched.categoryName.toUpperCase())) {
                seenUpper.add(matched.categoryName.toUpperCase());
                matchedCategories.push(matched.categoryName);
            }
        });

        return matchedCategories.join(' / ');
    }
}
