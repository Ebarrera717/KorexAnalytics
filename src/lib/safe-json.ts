/**
 * Utilidad universal para lectura segura de respuestas HTTP en Next.js.
 * Evita la excepción: "SyntaxError: Unexpected token '<', '<!DOCTYPE '... is not valid JSON"
 * cuando el servidor responde con páginas HTML (404, 500, 502 Bad Gateway, 504 Timeout o redirects).
 * Extrae diagnósticos legibles en lugar de enmascarar errores.
 */
export async function parseJsonResponse<T = any>(
    res: Response,
    fallbackValue: T = null as unknown as T
): Promise<T> {
    try {
        const text = await res.text();
        if (!text || text.trim() === '') {
            if (fallbackValue && typeof fallbackValue === 'object') {
                return {
                    ...fallbackValue,
                    message: (fallbackValue as any).message || `El servidor devolvió una respuesta vacía (HTTP ${res.status} ${res.statusText || ''}).`
                };
            }
            return fallbackValue;
        }

        const trimmed = text.trim();
        // Si el cuerpo inicia con HTML (<doctype, <html, <div, etc.), evitar JSON.parse y extraer título/h2 de error
        if (trimmed.startsWith('<')) {
            const titleMatch = trimmed.match(/<title[^>]*>([^<]+)<\/title>/i);
            const h2Match = trimmed.match(/<h2[^>]*>([^<]+)<\/h2>/i);
            const h1Match = trimmed.match(/<h1[^>]*>([^<]+)<\/h1>/i);
            const htmlError = (titleMatch?.[1] || h2Match?.[1] || h1Match?.[1] || '').trim();

            let friendlyMsg = `Error del servidor web (HTTP ${res.status}): ${htmlError || 'Respuesta HTML no válida'}.`;
            if (res.status === 502 || res.status === 504 || htmlError.toLowerCase().includes('timeout') || htmlError.toLowerCase().includes('gateway')) {
                friendlyMsg = `Tiempo de espera agotado (HTTP ${res.status} Timeout IIS ARR). La consulta en SQL Server superó los 30 segundos límite del proxy inverso IIS.`;
            }

            console.warn(`[parseJsonResponse] Servidor respondió con HTML (HTTP ${res.status}):`, htmlError || trimmed.slice(0, 120));

            if (fallbackValue && typeof fallbackValue === 'object') {
                return {
                    ...fallbackValue,
                    message: friendlyMsg,
                    errorDetails: htmlError
                };
            }
            return fallbackValue;
        }

        return JSON.parse(trimmed) as T;
    } catch (err: any) {
        console.warn(`[parseJsonResponse] Error al parsear JSON (HTTP ${res.status}):`, err);
        if (fallbackValue && typeof fallbackValue === 'object') {
            return {
                ...fallbackValue,
                message: `Error al procesar respuesta del servidor (HTTP ${res.status}): ${err.message}`
            };
        }
        return fallbackValue;
    }
}
