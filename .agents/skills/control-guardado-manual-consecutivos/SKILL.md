---
name: control-guardado-manual-consecutivos
description: Regla global obligatoria de arquitectura para garantizar guardado exclusivo mediante botón Guardar, prohibición de envíos implícitos o auto-guardados, control de cambios sin guardar y asignación transaccional/concurrente de consecutivos en toda la aplicación Korex (PostgreSQL y SQL Server).
---

# SKILL OBLIGATORIA — CONTROL GLOBAL DE GUARDADO MANUAL Y GENERACIÓN DE CONSECUTIVOS

## 1. Principio Universal de Arquitectura

En Korex, **ninguna operación de consulta, apertura de formulario, prueba, diligenciamiento, cierre de selector, pulsación de tecla `Enter` o cambio de registro puede persistir información en base de datos ni consumir consecutivos sin que el usuario presione explícitamente el botón Guardar**.

---

## 2. Reglas Obligatorias de Interfaz (Frontend / Next.js)

1. **Botones explícitos dentro de formularios y componentes compartidos:**
   - Todo `<button>` que NO sea el botón principal **Guardar** DEBE declarar obligatoriamente `type="button"` (especialmente en componentes reutilizables embebibles dentro de `<form>`, como `SearchSelect`, modales y selectores).
   - Queda prohibido omitir `type` en botones secundarios o de cierre (`X`).
2. **Prevención global de envío implícito por tecla `Enter`:**
   - Todo `<form onSubmit={...}>` en Korex DEBE incluir `onKeyDown={preventImplicitFormSubmit}` importado desde `@/context/UnsavedChangesContext`.
   - Los buscadores embebidos en formularios deben detener la propagación de `Enter` (`e.preventDefault(); e.stopPropagation();`).
3. **Persistencia diferida de cambios auxiliares:**
   - Operaciones como carga o eliminación de adjuntos, ítems, impuestos, pasajeros o pagos dentro de un formulario en creación o edición deben mantenerse exclusivamente en memoria hasta que el usuario presione **Guardar**.
   - Acciones directas en grillas (como cambio de estado Activo/Inactivo) requieren confirmación explícita del usuario.
4. **Control transversal de cambios pendientes (`UnsavedChangesContext`):**
   - Todo formulario de creación o edición debe registrar su estado real de modificación (`isDirty`, calculado contra el snapshot inicial posterior a la carga de datos) en `useUnsavedChanges()`.
   - Al intentar salir, cerrar un modal, navegar en el menú lateral o cerrar la pestaña (`beforeunload`) existiendo cambios sin guardar, el sistema debe mostrar `UnsavedChangesModal` con exactamente 3 opciones: **Guardar**, **Descartar cambios** y **Cancelar**.
   - Si no existen modificaciones (`!isDirty`), no debe mostrarse ninguna advertencia innecesaria.

---

## 3. Reglas Obligatorias de Base de Datos y Consecutivos (PostgreSQL + SQL Server)

1. **Separación estricta Consulta vs. Persistencia:**
   - Ningún endpoint `GET`, función de consulta o carga inicial de formulario puede ejecutar `INSERT`, `UPDATE`, `DELETE` ni invocar generadores de consecutivos (`fnObtenerSiguienteConsecutivo`, `spObtenerSiguienteConsecutivo`, `nextval`).
2. **Validación previa antes de consumir consecutivos:**
   - Todo procedimiento de creación (`spCotizacionCrear`, `spInvoicesCrear`, `spPreCotizacionCrear` y futuros) DEBE ejecutar **el 100% de las validaciones de negocio** (campos obligatorios, variables del cliente, cupos, etc.) **ANTES** de abrir transacción o solicitar/incrementar un consecutivo.
3. **Atomicidad y Concurrencia en ambos motores:**
   - La obtención/incremento del consecutivo y la inserción de cabecera y detalles DEBEN ejecutarse dentro de la **misma transacción atómica**.
   - **PostgreSQL:** Uso obligatorio de `SELECT ... FOR UPDATE` sobre `public."TransactionConsecutive"` dentro del SP.
   - **SQL Server:** Uso obligatorio de `BEGIN TRANSACTION` previo a `EXEC dbo.spObtenerSiguienteConsecutivo` (con `WITH (UPDLOCK, ROWLOCK)`) o `WITH (UPDLOCK, HOLDLOCK)` en cálculos de consecutivo, con `SET XACT_ABORT ON` y `ROLLBACK TRANSACTION` en `CATCH`.
   - Ante cualquier error de persistencia, la transacción debe revertirse completamente: **cero registros parciales y cero consecutivos perdidos**.
