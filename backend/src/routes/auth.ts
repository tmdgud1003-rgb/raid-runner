import { Router } from "express";
import bcrypt from "bcrypt";
import jwt from "jsonwebtoken";
import { pool } from "../config/database";

export const authRouter = Router();

function jwtSecret(): string {
  const secret = process.env.JWT_SECRET;
  if (!secret) {
    throw new Error("JWT_SECRET is not configured.");
  }
  return secret;
}

async function handleCheckEmail(rawEmail: unknown, res: import("express").Response): Promise<void> {
  if (typeof rawEmail !== "string" || !rawEmail.trim()) {
    res.status(400).json({ error: "A valid email is required.", message: "유효한 이메일을 입력해 주세요." });
    return;
  }

  try {
    const result = await pool.query(
      "SELECT 1 FROM users WHERE email = $1 LIMIT 1",
      [rawEmail.trim().toLowerCase()],
    );
    res.json({ available: result.rows.length === 0 });
  } catch (error) {
    console.error("Email availability check failed.", error);
    res.status(503).json({
      error: "Email availability is temporarily unavailable.",
      message: "이메일 중복 확인 서버에 일시적으로 연결할 수 없습니다.",
    });
  }
}

authRouter.post("/check-email", async (req, res) => {
  const { email } = req.body as { email?: unknown };
  await handleCheckEmail(email, res);
});

authRouter.get("/check-email", async (req, res) => {
  await handleCheckEmail(req.query.email, res);
});

authRouter.post("/register", async (req, res) => {
  const { email, password, nickname } = req.body as {
    email?: unknown;
    password?: unknown;
    nickname?: unknown;
  };
  if (
    typeof email !== "string" ||
    typeof password !== "string" ||
    typeof nickname !== "string" ||
    !email.trim() ||
    password.length < 8 ||
    !nickname.trim()
  ) {
    res.status(400).json({ error: "A valid email, nickname, and password (at least 8 characters) are required." });
    return;
  }

  const normalizedEmail = email.trim().toLowerCase();
  try {
    const existing = await pool.query("SELECT 1 FROM users WHERE email = $1", [normalizedEmail]);
    if (existing.rowCount) {
      res.status(409).json({ error: "Email is already registered." });
      return;
    }

    const passwordHash = await bcrypt.hash(password, 12);
    const result = await pool.query<{ id: string; email: string; nickname: string }>(
      `INSERT INTO users (email, password_hash, nickname)
       VALUES ($1, $2, $3)
       RETURNING id, email, nickname`,
      [normalizedEmail, passwordHash, nickname.trim()],
    );
    res.status(201).json({ user: result.rows[0] });
  } catch (error) {
    if (typeof error === "object" && error !== null && "code" in error && error.code === "23505") {
      res.status(409).json({ error: "Email is already registered." });
      return;
    }
    console.error("Registration failed.", error);
    res.status(503).json({ error: "Registration is temporarily unavailable." });
  }
});

authRouter.post("/login", async (req, res) => {
  const { email, password } = req.body as { email?: unknown; password?: unknown };
  if (typeof email !== "string" || typeof password !== "string" || !email.trim() || !password) {
    res.status(400).json({ error: "Email and password are required." });
    return;
  }

  try {
    const result = await pool.query<{
      id: string;
      email: string;
      nickname: string;
      password_hash: string;
      role: "USER" | "ADMIN";
      failed_login_attempts: number;
    }>(
      `SELECT id, email, nickname, password_hash, role, failed_login_attempts
       FROM users WHERE email = $1`,
      [email.trim().toLowerCase()],
    );
    const user = result.rows[0];
    if (!user) {
      res.status(401).json({
        error: "Invalid email or password.",
        message: "이메일 또는 비밀번호가 올바르지 않습니다.",
      });
      return;
    }
    if (user.failed_login_attempts >= 5) {
      res.status(403).json({
        error: "Account is locked after too many failed login attempts.",
        message: "로그인 5회 실패로 계정이 잠겼습니다.",
        failCount: user.failed_login_attempts,
      });
      return;
    }

    const passwordMatches = await bcrypt.compare(password, user.password_hash);
    if (!passwordMatches) {
      const update = await pool.query<{ failed_login_attempts: number }>(
        `UPDATE users
         SET failed_login_attempts = failed_login_attempts + 1
         WHERE id = $1
         RETURNING failed_login_attempts`,
        [user.id],
      );
      const failCount = update.rows[0]?.failed_login_attempts ?? 1;
      if (failCount >= 5) {
        res.status(403).json({
          error: "Account is locked after too many failed login attempts.",
          message: "로그인 5회 실패로 계정이 잠겼습니다.",
          failCount,
        });
        return;
      }
      res.status(401).json({
        error: "Invalid email or password.",
        message: `이메일 또는 비밀번호가 올바르지 않습니다. (${failCount}/5)`,
        failCount,
      });
      return;
    }

    await pool.query("UPDATE users SET failed_login_attempts = 0 WHERE id = $1", [user.id]);
    const token = jwt.sign(
      { userId: String(user.id), role: user.role },
      jwtSecret(),
      { expiresIn: "7d" },
    );
    res.json({
      token,
      user: {
        id: user.id,
        email: user.email,
        nickname: user.nickname,
        role: user.role,
      },
    });
  } catch (error) {
    console.error("Login failed.", error);
    res.status(503).json({
      error: "Login is temporarily unavailable.",
      message: "로그인 서버에 일시적으로 연결할 수 없습니다.",
    });
  }
});
