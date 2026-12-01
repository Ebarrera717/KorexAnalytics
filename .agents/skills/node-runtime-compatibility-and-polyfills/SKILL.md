---
name: node-runtime-compatibility-and-polyfills
description: SKILL OBLIGATORIA — Compatibilidad universal de Node.js LTS (Node 18/20), inyección de polyfills críticos (Promise.withResolvers) y resolución dinámica de cadenas de conexión para despliegues en producción.
---

# SKILL OBLIGATORIA: COMPATIBILIDAD UNIVERSAL NODE.JS LTS Y POLYFILLS CRÍTICOS EN PRODUCCIÓN

---

## 1. Contexto y Causa Raíz

En plataformas modernas basadas en Next.js (Next 15/16) y librerías de conexión de datos (`mssql@12+`, `tedious@19+`, `pg@8+`), las dependencias internas comienzan a utilizar métodos y especificaciones de ECMAScript 2024 como:
- `Promise.withResolvers()`
- `Object.groupBy()` / `Map.groupBy()`
- `Array.prototype.toSorted()` / `toReversed()`

Sin embargo, los servidores de producción de clientes (Windows Server 2016/2019/2022) comúnmente operan con versiones estables de **Node.js LTS (Node 18 o Node 20)**, donde `Promise.withResolvers` y otras APIs de Node 22 no existen de forma nativa. Esto provoca caídas de ejecución en producción como:
```
TypeError: Promise.withResolvers is not a function
    at Connection.execSql (node_modules/tedious/lib/connection.js:...)
```

---

## 2. Reglas Inviolables de Arquitectura

1. **Inyección Universal en el Punto de Entrada (`server.js`)**:
   Todo empaquetador standalone (`Generar_Empaquetado.ps1`) DEBE inyectar el polyfill universal en la primera línea de `server.js` antes de cualquier `require('dotenv')` o llamada a Next.js:
   ```javascript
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
   ```

2. **Módulo Centralizado de Polyfills (`src/lib/polyfills.ts`)**:
   Debe existir un archivo `src/lib/polyfills.ts` importado explícitamente en:
   - Capa de datos y conexión a SQL Server (`src/lib/kax-db.ts`, `src/lib/sql-pool-manager.ts`).
   - Rutas críticas de autenticación y licenciamiento (`src/lib/kax-license.ts`, `src/app/api/license/route.ts`).
   - Herramientas y scripts de consola (`scripts/db_validator.js`).

3. **Prevención de Credenciales Hardcodeadas en DDL y Validadores**:
   Ningún script de base de datos (`db_validator.js`, instaladores) puede depender de usuarios por defecto (ej. `'zeusagencias'`). Debe implementar un parser dinámico de `DATABASE_URL` / `DATABASE_URL_SQLSERVER` y admitir variables `DB_USER`, `DB_PASSWORD`, `KAX_INTERNAL_DB_*`. Si el usuario ingresa `sa` u otro usuario administrativo en el instalador, los scripts DEBEN ejecutar los batches con ese usuario para garantizar permisos de creación de tablas y Stored Procedures.

4. **Sincronización Estricta de Stored Procedures entre Raíz y Carpetas Específicas**:
   Los scripts SQL ubicados en `SQL/` (raíz) y `SQL/SqlServer/` / `SQL/PostgreSQL/` deben ser idénticos en su definición de tablas y procedimientos. Queda estrictamente prohibido mantener borradores desactualizados en la raíz.

---

## 3. Checklist Pre-Liberación para Entornos de Producción

- [ ] ¿`server.js` tiene inyectado el polyfill `Promise.withResolvers` en la línea 1?
- [ ] ¿`src/lib/polyfills.ts` está presente e importado en los conectores de base de datos?
- [ ] ¿`scripts/db_validator.js` contiene el polyfill y parsea dinámicamente `DATABASE_URL`?
- [ ] ¿Todos los Stored Procedures requeridos (14/14) están presentes tanto en `SQL/` como en `SQL/SqlServer/`?
- [ ] ¿El instalador y actualizador ejecutan `db_validator.js` pasando las credenciales reales de instalación?
