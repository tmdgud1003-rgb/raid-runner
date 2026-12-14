import "../config/env";
import bcrypt from "bcrypt";
import { pool } from "../config/database";

async function main(): Promise<void> {
  const email = (process.env.ADMIN_EMAIL ?? process.argv[2] ?? "").trim().toLowerCase();
  const password = process.env.ADMIN_PASSWORD ?? process.argv[3] ?? "";
  const nickname = (process.env.ADMIN_NICKNAME ?? process.argv[4] ?? "레이드운영자").trim();

  if (!email || !email.includes("@")) {
    throw new Error("Usage: npm run admin:create -- <email> <password> [nickname]");
  }
  if (password.length < 8) {
    throw new Error("Admin password must be at least 8 characters.");
  }

  const passwordHash = await bcrypt.hash(password, 12);

  const result = await pool.query<{
    id: string;
    email: string;
    nickname: string;
    role: string;
  }>(
    `INSERT INTO users (email, password_hash, nickname, role, failed_login_attempts)
     VALUES ($1, $2, $3, 'ADMIN', 0)
     ON CONFLICT (email) DO UPDATE
       SET password_hash = EXCLUDED.password_hash,
           nickname = EXCLUDED.nickname,
           role = 'ADMIN',
           failed_login_attempts = 0
     RETURNING id, email, nickname, role`,
    [email, passwordHash, nickname],
  );

  const admin = result.rows[0];
  console.log(
    `Admin account ready: id=${admin?.id}, email=${admin?.email}, nickname=${admin?.nickname}, role=${admin?.role}`,
  );
}

main()
  .catch((error: unknown) => {
    console.error("Failed to create admin account:", error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
