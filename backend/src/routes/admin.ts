import { Router } from "express";
import { pool } from "../config/database";
import { isAdmin, verifyToken } from "../middleware/auth";

export const adminRouter = Router();

const tiers = new Set(["IRON", "BRONZE", "SILVER", "GOLD", "PLATINUM", "DIAMOND", "CHALLENGER"]);

adminRouter.post("/raids", verifyToken, isAdmin, async (req, res) => {
  const {
    bossName,
    startTime,
    durationMinutes,
    difficultyTier,
    targetKmPerUser,
    targetDistanceKm,
  } = req.body as {
    bossName?: unknown;
    startTime?: unknown;
    durationMinutes?: unknown;
    difficultyTier?: unknown;
    targetKmPerUser?: unknown;
    targetDistanceKm?: unknown;
  };
  const startsAt = typeof startTime === "string" ? new Date(startTime) : new Date(Number.NaN);
  const resolvedTargetKm = targetKmPerUser ?? targetDistanceKm;
  const resolvedTier =
    typeof difficultyTier === "string" && difficultyTier.trim()
      ? difficultyTier.trim().toUpperCase()
      : typeof resolvedTargetKm === "number" && Number.isFinite(resolvedTargetKm)
        ? resolvedTargetKm >= 25
          ? "GOLD"
          : resolvedTargetKm >= 15
            ? "SILVER"
            : "BRONZE"
        : "";

  if (
    typeof bossName !== "string" ||
    !bossName.trim() ||
    !Number.isFinite(startsAt.getTime()) ||
    typeof durationMinutes !== "number" ||
    !Number.isFinite(durationMinutes) ||
    durationMinutes <= 0 ||
    !Number.isInteger(durationMinutes) ||
    !tiers.has(resolvedTier) ||
    typeof resolvedTargetKm !== "number" ||
    !Number.isFinite(resolvedTargetKm) ||
    resolvedTargetKm <= 0
  ) {
    res.status(400).json({ error: "Valid boss, start time, duration, difficulty tier, and target distance are required." });
    return;
  }

  const nowMs = Date.now();
  const initialStatus =
    startsAt.getTime() <= nowMs
      ? "RUNNING"
      : startsAt.getTime() <= nowMs + 30 * 60_000
        ? "WAITING"
        : "SCHEDULED";

  try {
    const result = await pool.query(
      `INSERT INTO raids (
         boss_name, created_by, start_time, end_time, difficulty_tier,
         target_km_per_user, total_hp_km, remaining_hp_km, status
       )
       VALUES ($1, $2, $3, $3 + ($4 * INTERVAL '1 minute'), $5, $6, $6, $6, $7)
       RETURNING *`,
      [
        bossName.trim(),
        req.authUser?.userId,
        startsAt,
        durationMinutes,
        resolvedTier,
        resolvedTargetKm,
        initialStatus,
      ],
    );
    res.status(201).json({ raid: result.rows[0] });
  } catch (error) {
    console.error("Raid creation failed.", error);
    res.status(503).json({ error: "Raid creation is temporarily unavailable." });
  }
});
