import "./env";
import { Pool, PoolClient } from "pg";

function resolveSslConfig(): false | { rejectUnauthorized: boolean } {
  const explicitSsl = process.env.DATABASE_SSL?.trim().toLowerCase();
  const connectionString = process.env.DATABASE_URL ?? "";
  const rejectUnauthorized =
    process.env.DATABASE_SSL_REJECT_UNAUTHORIZED?.trim().toLowerCase() === "true";

  if (explicitSsl === "false" || explicitSsl === "0") {
    return false;
  }
  if (
    explicitSsl === "true" ||
    explicitSsl === "1" ||
    /sslmode=(require|verify-ca|verify-full)/i.test(connectionString) ||
    /\.(supabase\.com|supabase\.co|neon\.tech|render\.com)/i.test(connectionString)
  ) {
    return { rejectUnauthorized };
  }
  return false;
}

const ssl = resolveSslConfig();

export const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ...(ssl ? { ssl } : {}),
});

pool.on("error", (error: Error) => {
  console.error("Unexpected PostgreSQL pool error.", error);
});

export async function withTransaction<T>(
  work: (client: PoolClient) => Promise<T>,
): Promise<T> {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const result = await work(client);
    await client.query("COMMIT");
    return result;
  } catch (error) {
    try {
      await client.query("ROLLBACK");
    } catch (rollbackError) {
      console.error("PostgreSQL transaction rollback failed.", rollbackError);
    }
    throw error;
  } finally {
    client.release();
  }
}
