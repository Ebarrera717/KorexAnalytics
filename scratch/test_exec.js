require('dotenv').config();
const { ExecutionRunner } = require('./src/lib/execution-runner');

async function test() {
    const profile = {
        id: 5,
        name: 'Producción Central (Zeus ERP)',
        server: '192.168.15.8',
        port: 1433,
        defaultDatabase: 'ZeusAgencias_Colaereo',
        username: 'zeusagencias',
        plainPassword: 'zzeusagencias',
        allowedDatabases: ['ZeusAgencias_Colaereo']
    };

    const req = {
        profile,
        targetDatabase: 'ZeusAgencias_Colaereo',
        spName: 'Zeus®spze_VentasDetalladasPorConceptos_FiltroRutas',
        parameters: {
            Nacionalidad: 'Internacional',
            fecha_inicio: '2026/11/01',
            fecha_fin: '2026/11/30',
            cd_ConceptoFacturacion: 'TAT,TAN',
            revisado: 'No'
        },
        userId: 1,
        userName: 'Admin'
    };

    console.log('Ejecutando ExecutionRunner.run...');
    try {
        const res = await ExecutionRunner.run(req);
        console.log('Resultado:', {
            success: res.success,
            recordCount: res.recordCount,
            elapsedTimeMs: res.elapsedTimeMs,
            columnsCount: res.columns ? res.columns.length : 0,
            errorDetails: res.errorDetails,
            message: res.message
        });
        if (res.data && res.data.length > 0) {
            console.log('Primera fila:', Object.keys(res.data[0]));
        }
    } catch (err) {
        console.error('Error capturado:', err);
    }
}

test();
