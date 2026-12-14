import "./config/env";
import cron from "node-cron";
import cors from "cors";
import express from "express";
import { createServer } from "node:http";
import { Server } from "socket.io";
import { pool } from "./config/database";
import { adminRouter } from "./routes/admin";
import { authRouter } from "./routes/auth";
import { raidsRouter } from "./routes/raids";
import { runsRouter } from "./routes/runs";
import { usersRouter } from "./routes/users";
import { registerRaidSocket } from "./sockets/raidSocket";

function parseAllowedOrigins(): string[] {
  const raw = process.env.CORS_ORIGINS ?? "";
  return raw
    .split(",")
    .map((origin) => origin.trim())
    .filter((origin) => origin.length > 0);
}

const allowedOrigins = parseAllowedOrigins();
const corsOriginOption: cors.CorsOptions["origin"] =
  allowedOrigins.length === 0
    ? true
    : (origin, callback) => {
        if (!origin || allowedOrigins.includes(origin)) {
          callback(null, true);
          return;
        }
        callback(new Error("Origin not allowed by CORS."));
      };

const authRateBuckets = new Map<string, { count: number; resetAt: number }>();
const AUTH_RATE_WINDOW_MS = 15 * 60_000;
const AUTH_RATE_MAX = 60;

function authRateLimit(
  req: express.Request,
  res: express.Response,
  next: express.NextFunction,
): void {
  const ip = req.ip ?? req.socket.remoteAddress ?? "unknown";
  const now = Date.now();
  const bucket = authRateBuckets.get(ip);
  if (!bucket || bucket.resetAt <= now) {
    authRateBuckets.set(ip, { count: 1, resetAt: now + AUTH_RATE_WINDOW_MS });
    next();
    return;
  }
  if (bucket.count >= AUTH_RATE_MAX) {
    res.status(429).json({
      error: "Too many authentication requests. Please try again later.",
      message: "요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.",
    });
    return;
  }
  bucket.count += 1;
  next();
}

const app = express();
app.set("trust proxy", 1);
const httpServer = createServer(app);
const io = new Server(httpServer, {
  cors: {
    origin: allowedOrigins.length === 0 ? "*" : allowedOrigins,
    credentials: true,
  },
});
const port = Number(process.env.PORT ?? 3000);

app.disable("x-powered-by");
app.use((_req, res, next) => {
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("X-Frame-Options", "DENY");
  res.setHeader("Referrer-Policy", "no-referrer");
  next();
});
app.use(cors({ origin: corsOriginOption, credentials: true }));
app.use(express.json({ limit: "1mb" }));

app.get(["/health", "/api/health"], async (_req, res) => {
  try {
    await pool.query("SELECT 1");
    res.json({ status: "ok" });
  } catch (error) {
    console.error("Health check could not reach PostgreSQL.", error);
    res.status(503).json({ status: "unavailable", error: "Database unavailable." });
  }
});
app.use("/api/auth", authRateLimit, authRouter);
app.use("/api/admin", adminRouter);
app.use("/api/raids", raidsRouter);
app.use("/api/users", usersRouter);
app.use("/api/mypage", usersRouter);
app.use("/api/runs", runsRouter);

registerRaidSocket(io);

let isShuttingDown = false;
const pendingRaidStatusRuns = new Set<Promise<void>>();

const raidStatusTask = cron.schedule("* * * * *", async () => {
  if (isShuttingDown) return;

  const run = (async () => {
    try {
      const updated = await pool.query<{ id: string; boss_name: string; status: string }>(`
        UPDATE raids
        SET status = CASE
          WHEN end_time <= NOW() THEN 'FAILED'
          WHEN start_time <= NOW() THEN 'RUNNING'
          WHEN start_time <= NOW() + INTERVAL '30 minutes' THEN 'WAITING'
          ELSE status
        END
        WHERE status IN ('SCHEDULED', 'WAITING', 'RUNNING')
          AND (
            end_time <= NOW()
            OR (start_time <= NOW() AND status IN ('SCHEDULED', 'WAITING'))
            OR (start_time <= NOW() + INTERVAL '30 minutes' AND status = 'SCHEDULED')
          )
        RETURNING id, boss_name, status
      `);

      for (const raid of updated.rows) {
        if (raid.status === "FAILED") {
          io.to(`raid:${raid.id}`).emit("raid_timeout", {
            raidId: Number(raid.id),
            bossName: raid.boss_name,
            status: "FAILED",
            message: `[${raid.boss_name}] 제한 시간이 종료되어 보스가 도주했습니다.`,
          });
        }
      }
    } catch (error) {
      console.error("Raid status scheduler failed; it will retry on the next minute.", error);
    }
  })();

  pendingRaidStatusRuns.add(run);
  try {
    await run;
  } finally {
    pendingRaidStatusRuns.delete(run);
  }
});

httpServer.listen(port, "0.0.0.0", () => {
  console.log(`Running Raid API listening on port ${port}`);
});

const shutdown = (): void => {
  if (isShuttingDown) return;
  isShuttingDown = true;
  raidStatusTask.stop();

  io.close(() => {
    httpServer.close(() => {
      void (async () => {
        await Promise.all(pendingRaidStatusRuns);
        await pool.end();
      })().catch((error: unknown) => {
        console.error("Failed to close PostgreSQL pool cleanly.", error);
      });
    });
  });
};

process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);
