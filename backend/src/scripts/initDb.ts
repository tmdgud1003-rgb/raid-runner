import "../config/env";
import fs from "node:fs";
import path from "node:path";
import { pool } from "../config/database";

async function main(): Promise<void> {
  if (!process.env.DATABASE_URL) {
    throw new Error("DATABASE_URL is not configured in environment or .env.");
  }

  const databaseDir = path.resolve(__dirname, "..", "..", "database");
  const schemaPath = path.join(databaseDir, "schema.sql");
  const migrationsDir = path.join(databaseDir, "migrations");

  console.log("Connecting to PostgreSQL...");
  const ping = await pool.query<{ now: Date }>("SELECT NOW() AS now");
  console.log(`Connected! Server time: ${ping.rows[0]?.now.toISOString()}`);

  const schemaSql = fs.readFileSync(schemaPath, "utf8");
  console.log("Applying database/schema.sql...");
  await pool.query(schemaSql);

  if (fs.existsSync(migrationsDir)) {
    const migrationFiles = fs
      .readdirSync(migrationsDir)
      .filter((file) => file.endsWith(".sql"))
      .sort();

    for (const file of migrationFiles) {
      const migrationSql = fs.readFileSync(path.join(migrationsDir, file), "utf8");
      console.log(`Applying database/migrations/${file}...`);
      await pool.query(migrationSql);
    }
  }

  const tables = await pool.query<{ table_name: string }>(
    `SELECT table_name
     FROM information_schema.tables
     WHERE table_schema = 'public'
       AND table_name IN ('users', 'run_logs', 'raids', 'raid_participants')
     ORDER BY table_name`,
  );
  console.log(
    `Verified tables (${tables.rows.length}/4): ${tables.rows.map((r) => r.table_name).join(", ")}`,
  );
}

main()
  .catch((error: unknown) => {
    console.error("Database initialization failed:", error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
