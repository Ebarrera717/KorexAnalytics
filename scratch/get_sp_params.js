const mssql = require('mssql');
(async () => {
    try {
        const pool = await mssql.connect('Server=192.168.15.8,1433;Database=ZeusAgencias_Colaereo;User Id=zeusagencias;Password=zzeusagencias;Encrypt=false;TrustServerCertificate=true');
        const res = await pool.request().query(`
            SELECT p.name, t.name as type_name, p.max_length, p.is_output 
            FROM sys.parameters p 
            JOIN sys.types t ON p.user_type_id = t.user_type_id 
            WHERE p.object_id = OBJECT_ID('[dbo].[Zeus®spze_VentasDetalladasPorConceptos_FiltroRutas]') 
            ORDER BY p.parameter_id
        `);
        console.log('Parámetros de SP (Total: ' + res.recordset.length + '):');
        res.recordset.forEach(p => console.log(`  ${p.name} (${p.type_name})`));
        await pool.close();
    } catch (e) {
        console.error('Error:', e.message);
    }
})();
