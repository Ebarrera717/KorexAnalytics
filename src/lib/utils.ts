import { clsx, type ClassValue } from 'clsx';
import { twMerge } from 'tailwind-merge';

export function cn(...inputs: ClassValue[]) {
    return twMerge(clsx(inputs));
}

/**
 * Formatea números de manera determinista para evitar errores de hidratación entre SSR y el cliente.
 * Ejemplo: 1250 -> "1.250"
 */
export function formatNumber(val: number | string | undefined | null): string {
    if (val === undefined || val === null || isNaN(Number(val))) return '0';
    const parts = Number(val).toString().split('.');
    parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, '.');
    return parts.join(',');
}

/**
 * Formatea milisegundos a una representación legible en segundos y minutos.
 * Ejemplos:
 *   164599 -> "164.60 s (2 min 44.6 s)"
 *   12500  -> "12.50 s"
 *   450    -> "450 ms"
 */
export function formatDuration(ms: number | string | undefined | null): string {
    if (ms === undefined || ms === null || isNaN(Number(ms))) return '0 s';
    const numMs = Number(ms);
    if (numMs < 1000) {
        return `${numMs} ms`;
    }
    const seconds = (numMs / 1000).toFixed(2);
    if (numMs >= 60000) {
        const mins = Math.floor(numMs / 60000);
        const remSecs = ((numMs % 60000) / 1000).toFixed(1);
        return `${seconds} s (${mins} min ${remSecs} s)`;
    }
    return `${seconds} s`;
}
