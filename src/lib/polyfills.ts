/**
 * Polyfill global para compatibilidad con Node.js < 22 (Node 18 y Node 20 LTS en servidores clientes).
 * Provee Promise.withResolvers requerido por tedious / mssql.
 */

if (typeof Promise !== 'undefined' && !(Promise as any).withResolvers) {
    (Promise as any).withResolvers = function <T>() {
        let resolve!: (value: T | PromiseLike<T>) => void;
        let reject!: (reason?: any) => void;
        const promise = new Promise<T>((res, rej) => {
            resolve = res;
            reject = rej;
        });
        return { promise, resolve, reject };
    };
}

export {};
