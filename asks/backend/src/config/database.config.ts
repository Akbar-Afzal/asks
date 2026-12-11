// ASKS Backend — Database config (Step 2)
// PostgreSQL ki connection settings, sab environment variables se
// (kuch hardcode nahi). Asli connection Step 4 mein banega, jab
// POST /transactions PostgreSQL mein save karega.

export const databaseConfig = {
  host: process.env.DB_HOST || 'localhost',
  port: parseInt(process.env.DB_PORT || '5432', 10),
  username: process.env.DB_USERNAME || 'postgres',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'asks',
};
