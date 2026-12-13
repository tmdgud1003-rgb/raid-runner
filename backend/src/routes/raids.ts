import { Router } from "express";
import { pool } from "../config/database";
import { verifyToken } from "../middleware/auth";

export const raidsRouter = Router();

raidsRouter.get("/", verifyToken, async (_req, res) => {
  try {
    const result = await pool.query<{
      id: string;
      boss_name: string;
      start_time: Date;
      end_time: Date;
      difficulty_tier: string;
      target_km_per_user: string;
      total_hp_km: string;
      remaining_hp_km: string;
      status: string;
      participant_count: string;
      participant_tiers: string[] | null;
      has_first_time_runner: boolean;
    }>(
      `SELECT
         r.id,
         r.boss_name,
         r.start_time,
         r.end_time,
         r.difficulty_tier,
         r.target_km_per_user,
         r.total_hp_km,
         r.remaining_hp_km,
         r.status,
         COUNT(p.id) AS participant_count,
         ARRAY_REMOVE(ARRAY_AGG(u.tier), NULL) AS participant_tiers,
         COALESCE(BOOL_OR(u.tier IN ('IRON', 'BRONZE')), FALSE) AS has_first_time_runner
       FROM raids r
       LEFT JOIN raid_participants p ON p.raid_id = r.id AND p.is_disqualified = FALSE
       LEFT JOIN users u ON u.id = p.user_id
       WHERE r.status IN ('SCHEDULED', 'WAITING', 'RUNNING')
       GROUP BY r.id
       ORDER BY r.start_time ASC
       LIMIT 50`,
    );

    const raids = result.rows.map((row) => {
      const startMs = new Date(row.start_time).getTime();
      const endMs = new Date(row.end_time).getTime();
      const durationMinutes = Math.max(1, Math.round((endMs - startMs) / 60_000));
      const totalHpKm = Number(row.total_hp_km);
      const targetKmPerUser = Number(row.target_km_per_user);
      return {
        id: row.id,
        bossName: row.boss_name,
        startTime: row.start_time,
        endTime: row.end_time,
        durationMinutes,
        difficultyTier: row.difficulty_tier,
        targetKmPerUser,
        totalHpKm: totalHpKm > 0 ? totalHpKm : targetKmPerUser,
        remainingHpKm: totalHpKm > 0 ? Number(row.remaining_hp_km) : targetKmPerUser,
        status: row.status,
        participantCount: Number(row.participant_count),
        participantTiers: row.participant_tiers ?? [],
        hasFirstTimeRunner: row.has_first_time_runner,
      };
    });

    res.json({ raids });
  } catch (error) {
    console.error("Failed to fetch raids.", error);
    res.status(503).json({ error: "Raids are temporarily unavailable." });
  }
});

raidsRouter.get("/:id/participants", verifyToken, async (req, res) => {
  const raidId = Number(req.params.id);
  if (!Number.isSafeInteger(raidId) || raidId <= 0) {
    res.status(400).json({ error: "A valid raid ID is required." });
    return;
  }

  try {
    const result = await pool.query<{
      user_id: string;
      nickname: string;
      tier: string;
      contributed_km: string;
      total_distance_km: string;
      raid_clear_count: string;
    }>(
      `SELECT
         u.id AS user_id,
         u.nickname,
         u.tier,
         p.contributed_km,
         COALESCE((SELECT SUM(r.distance_km) FROM run_logs r WHERE r.user_id = u.id), 0)
           + COALESCE((SELECT SUM(rp.contributed_km) FROM raid_participants rp WHERE rp.user_id = u.id), 0)
           AS total_distance_km,
         (SELECT COUNT(*)
          FROM raid_participants rp
          JOIN raids rd ON rd.id = rp.raid_id
          WHERE rp.user_id = u.id AND rd.status = 'CLEARED' AND rp.is_disqualified = FALSE)
           AS raid_clear_count
       FROM raid_participants p
       JOIN users u ON u.id = p.user_id
       WHERE p.raid_id = $1 AND p.is_disqualified = FALSE
       ORDER BY p.contributed_km DESC, p.joined_at ASC`,
      [raidId],
    );

    res.json({
      participants: result.rows.map((row) => ({
        userId: row.user_id,
        nickname: row.nickname,
        tier: row.tier,
        contributedKm: Number(row.contributed_km),
        totalDistanceKm: Number(row.total_distance_km),
        raidClearCount: Number(row.raid_clear_count),
      })),
    });
  } catch (error) {
    console.error("Failed to fetch raid participants.", error);
    res.status(503).json({ error: "Raid participants are temporarily unavailable." });
  }
});

raidsRouter.post("/:id/finish", verifyToken, async (req, res) => {
  const userId = req.authUser?.userId;
  const raidId = Number(req.params.id);
  if (!userId) {
    res.status(401).json({ error: "Authentication required." });
    return;
  }
  if (!Number.isSafeInteger(raidId) || raidId <= 0) {
    res.status(400).json({ error: "A valid raid ID is required." });
    return;
  }

  const { durationSec, avgPace } = req.body as {
    durationSec?: unknown;
    avgPace?: unknown;
  };
  const safeDuration =
    typeof durationSec === "number" && Number.isFinite(durationSec) && durationSec > 0
      ? Math.round(durationSec)
      : 0;
  const safeAvgPace =
    typeof avgPace === "number" && Number.isFinite(avgPace) && avgPace > 0
      ? Number(avgPace.toFixed(2))
      : null;

  try {
    const result = await pool.query(
      `UPDATE raid_participants
       SET duration_sec = GREATEST(duration_sec, $3),
           avg_pace = CASE
             WHEN contributed_km > 0 AND GREATEST(duration_sec, $3) > 0
               THEN ROUND((GREATEST(duration_sec, $3) / contributed_km)::numeric, 2)
             WHEN $4::numeric IS NOT NULL AND $4::numeric > 0
               THEN $4::numeric
             ELSE avg_pace
           END,
           last_synced_at = NOW()
       WHERE raid_id = $1 AND user_id = $2
       RETURNING id, contributed_km, duration_sec, avg_pace`,
      [raidId, userId, safeDuration, safeAvgPace],
    );
    res.json({ ok: true, participant: result.rows[0] ?? null });
  } catch (error) {
    console.error("Failed to save raid finish metrics.", error);
    res.status(503).json({ error: "Raid finish update is temporarily unavailable." });
  }
});

raidsRouter.post("/:id/abandon-penalty", verifyToken, async (req, res) => {
  const userId = req.authUser?.userId;
  const raidId = Number(req.params.id);
  if (!userId) {
    res.status(401).json({ error: "Authentication required." });
    return;
  }
  if (!Number.isSafeInteger(raidId) || raidId <= 0) {
    res.status(400).json({ error: "A valid raid ID is required." });
    return;
  }

  const { durationSec, avgPace } = req.body as {
    durationSec?: unknown;
    avgPace?: unknown;
  };
  const safeDuration =
    typeof durationSec === "number" && Number.isFinite(durationSec) && durationSec > 0
      ? Math.round(durationSec)
      : 0;
  const safeAvgPace =
    typeof avgPace === "number" && Number.isFinite(avgPace) && avgPace > 0
      ? Number(avgPace.toFixed(2))
      : null;

  try {
    await pool.query(
      `UPDATE raid_participants
       SET is_disqualified = TRUE,
           duration_sec = GREATEST(duration_sec, $3),
           avg_pace = CASE
             WHEN contributed_km > 0 AND GREATEST(duration_sec, $3) > 0
               THEN ROUND((GREATEST(duration_sec, $3) / contributed_km)::numeric, 2)
             WHEN $4::numeric IS NOT NULL AND $4::numeric > 0
               THEN $4::numeric
             ELSE avg_pace
           END,
           last_synced_at = NOW()
       WHERE raid_id = $1 AND user_id = $2`,
      [raidId, userId, safeDuration, safeAvgPace],
    );
    res.json({ ok: true, raidId });
  } catch (error) {
    console.error("Failed to record raid abandon penalty.", error);
    res.status(503).json({ error: "Raid abandon update is temporarily unavailable." });
  }
});
