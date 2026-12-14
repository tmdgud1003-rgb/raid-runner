import { Router } from "express";
import { pool, withTransaction } from "../config/database";
import { verifyToken } from "../middleware/auth";

export const usersRouter = Router();

usersRouter.get(["/me", "/summary"], verifyToken, async (req, res) => {
  const userId = req.authUser?.userId;
  if (!userId) {
    res.status(401).json({ error: "Authentication required." });
    return;
  }

  try {
    const [statsResult, runsResult, raidLogsResult] = await Promise.all([
      pool.query<{
        id: string;
        email: string;
        nickname: string;
        profile_image_url: string | null;
        role: string;
        tier: string;
        cp_score: number;
        streak_days: number;
        last_attended_date: string | null;
        mypage_records_reset_at: Date | null;
        personal_distance_km: string;
        raid_distance_km: string;
        raid_count: string;
        raid_clear_count: string;
        avg_pace: string;
        raid_avg_pace: string;
        best_raid_rank: string | null;
        mvp_count: string;
      }>(
        `SELECT
           u.id, u.email, u.nickname, u.profile_image_url, u.role, u.tier, u.cp_score,
           u.streak_days,
           TO_CHAR(u.last_attended_date, 'YYYY-MM-DD') AS last_attended_date,
           u.mypage_records_reset_at,
           COALESCE((SELECT SUM(r.distance_km) FROM run_logs r
                     WHERE r.user_id = u.id
                       AND (u.mypage_records_reset_at IS NULL
                            OR r.created_at > u.mypage_records_reset_at)), 0)
             AS personal_distance_km,
           COALESCE((SELECT SUM(p.contributed_km - p.mypage_reset_contributed_km)
                     FROM raid_participants p
                     WHERE p.user_id = u.id), 0)
             AS raid_distance_km,
           (SELECT COUNT(*) FROM raid_participants p
            WHERE p.user_id = u.id
              AND (p.contributed_km > p.mypage_reset_contributed_km
                   OR p.joined_at > COALESCE(
                     u.mypage_records_reset_at,
                     '-infinity'::timestamptz
                   ))) AS raid_count,
           (SELECT COUNT(*)
            FROM raid_participants p
            JOIN raids r ON r.id = p.raid_id
            WHERE p.user_id = u.id AND r.status = 'CLEARED'
              AND p.is_disqualified = FALSE
              AND (p.contributed_km > p.mypage_reset_contributed_km
                   OR p.joined_at > COALESCE(
                     u.mypage_records_reset_at,
                     '-infinity'::timestamptz
                   )))
             AS raid_clear_count,
           COALESCE(
             (SELECT SUM(r.avg_pace * r.distance_km) / NULLIF(SUM(r.distance_km), 0)
              FROM run_logs r
              WHERE r.user_id = u.id
                AND (u.mypage_records_reset_at IS NULL
                     OR r.created_at > u.mypage_records_reset_at)),
             0
           ) AS avg_pace,
           COALESCE(
             (SELECT SUM(p.avg_pace * (p.contributed_km - p.mypage_reset_contributed_km))
                     / NULLIF(SUM(p.contributed_km - p.mypage_reset_contributed_km), 0)
              FROM raid_participants p
              WHERE p.user_id = u.id
                AND p.avg_pace IS NOT NULL
                AND p.avg_pace > 0
                AND p.contributed_km > p.mypage_reset_contributed_km),
             0
           ) AS raid_avg_pace,
           (SELECT MIN(ranked.rank_num)
            FROM (
              SELECT p.user_id,
                     RANK() OVER (PARTITION BY p.raid_id ORDER BY p.contributed_km DESC) AS rank_num
              FROM raid_participants p
              JOIN raids r ON r.id = p.raid_id
              WHERE r.status = 'CLEARED'
                AND p.is_disqualified = FALSE
                AND p.contributed_km > 0
                AND (p.contributed_km > p.mypage_reset_contributed_km
                     OR p.joined_at > COALESCE(u.mypage_records_reset_at, '-infinity'::timestamptz))
            ) ranked
            WHERE ranked.user_id = u.id) AS best_raid_rank,
           COALESCE(
             (SELECT COUNT(*)
              FROM (
                SELECT p.user_id,
                       RANK() OVER (PARTITION BY p.raid_id ORDER BY p.contributed_km DESC) AS rank_num
                FROM raid_participants p
                JOIN raids r ON r.id = p.raid_id
                WHERE r.status = 'CLEARED'
                  AND p.is_disqualified = FALSE
                  AND p.contributed_km > 0
                  AND (p.contributed_km > p.mypage_reset_contributed_km
                       OR p.joined_at > COALESCE(u.mypage_records_reset_at, '-infinity'::timestamptz))
              ) ranked
              WHERE ranked.user_id = u.id AND ranked.rank_num = 1),
             0
           ) AS mvp_count
         FROM users u WHERE u.id = $1`,
        [userId],
      ),
      pool.query(
        `SELECT id, run_mode, distance_km, duration_sec, avg_pace, is_passed, created_at
         FROM run_logs
         WHERE user_id = $1
           AND created_at > COALESCE(
             (SELECT mypage_records_reset_at FROM users WHERE id = $1),
             '-infinity'::timestamptz
           )
         ORDER BY created_at DESC LIMIT 100`,
        [userId],
      ),
      pool.query(
        `SELECT p.id, r.boss_name, r.status,
                p.contributed_km - p.mypage_reset_contributed_km AS contributed_km,
                p.duration_sec,
                p.avg_pace,
                p.is_disqualified, p.joined_at
         FROM raid_participants p
         JOIN raids r ON r.id = p.raid_id
         JOIN users u ON u.id = p.user_id
         WHERE p.user_id = $1
           AND (p.contributed_km > p.mypage_reset_contributed_km
                OR p.joined_at > COALESCE(
                  u.mypage_records_reset_at,
                  '-infinity'::timestamptz
                ))
         ORDER BY p.joined_at DESC LIMIT 100`,
        [userId],
      ),
    ]);

    const user = statsResult.rows[0];
    if (!user) {
      res.status(404).json({ error: "User not found." });
      return;
    }
    res.json({
      user: {
        id: user.id,
        email: user.email,
        nickname: user.nickname,
        profileImageUrl: user.profile_image_url,
        role: user.role,
        tier: user.tier,
        cpScore: user.cp_score,
      },
      stats: {
        personalDistanceKm: Number(user.personal_distance_km),
        raidDistanceKm: Number(user.raid_distance_km),
        totalDistanceKm: Number(user.personal_distance_km) + Number(user.raid_distance_km),
        streakDays: user.streak_days,
        lastAttendedDate: user.last_attended_date,
        raidParticipationCount: Number(user.raid_count),
        raidClearCount: Number(user.raid_clear_count),
        avgPace: Number(user.avg_pace),
        raidAvgPace: Number(user.raid_avg_pace),
        bestRaidRank: user.best_raid_rank !== null ? Number(user.best_raid_rank) : null,
        mvpCount: Number(user.mvp_count),
      },
      runLogs: runsResult.rows,
      raidLogs: raidLogsResult.rows.map((raid) => ({
        ...raid,
        mode: "RAID",
        raidStatus: raid.status,
        isDisqualified: Boolean(raid.is_disqualified),
        raidCleared: raid.status === "CLEARED" && !raid.is_disqualified,
      })),
    });
  } catch (error) {
    console.error("My page lookup failed.", error);
    res.status(503).json({ error: "User data is temporarily unavailable." });
  }
});

usersRouter.delete("/records", verifyToken, async (req, res) => {
  const userId = req.authUser?.userId;
  if (!userId) {
    res.status(401).json({ error: "Authentication required." });
    return;
  }

  try {
    const resetAt = await withTransaction(async (client) => {
      const user = await client.query(
        "SELECT id FROM users WHERE id = $1 FOR UPDATE",
        [userId],
      );
      if (!user.rows[0]) return null;

      await client.query(
        `UPDATE raid_participants
         SET mypage_reset_contributed_km = contributed_km
         WHERE user_id = $1`,
        [userId],
      );

      const result = await client.query<{ mypage_records_reset_at: Date }>(
        `UPDATE users
         SET mypage_records_reset_at = clock_timestamp()
         WHERE id = $1
         RETURNING mypage_records_reset_at`,
        [userId],
      );
      return result.rows[0]?.mypage_records_reset_at ?? null;
    });
    if (!resetAt) {
      res.status(404).json({ error: "User not found." });
      return;
    }
    res.json({ resetAt });
  } catch (error) {
    console.error("My page record reset failed.", error);
    res.status(503).json({ error: "My page records are temporarily unavailable." });
  }
});

usersRouter.post("/attendance", verifyToken, async (req, res) => {
  const userId = req.authUser?.userId;
  if (!userId) {
    res.status(401).json({ error: "Authentication required." });
    return;
  }

  try {
    const updated = await pool.query(
      `UPDATE users
       SET streak_days = CASE
             WHEN last_attended_date = (NOW() AT TIME ZONE 'Asia/Seoul')::date - 1 THEN streak_days + 1
             ELSE 1
           END,
           last_attended_date = (NOW() AT TIME ZONE 'Asia/Seoul')::date
       WHERE id = $1
         AND last_attended_date IS DISTINCT FROM (NOW() AT TIME ZONE 'Asia/Seoul')::date
       RETURNING streak_days, TO_CHAR(last_attended_date, 'YYYY-MM-DD') AS last_attended_date`,
      [userId],
    );
    if (updated.rows[0]) {
      res.json({ attended: true, ...updated.rows[0] });
      return;
    }

    const existing = await pool.query(
      "SELECT streak_days, last_attended_date FROM users WHERE id = $1",
      [userId],
    );
    if (!existing.rows[0]) {
      res.status(404).json({ error: "User not found." });
      return;
    }
    res.status(400).json({ error: "이미 오늘 출석을 완료했습니다." });
  } catch (error) {
    console.error("Attendance check-in failed.", error);
    res.status(503).json({ error: "Attendance is temporarily unavailable." });
  }
});

const DATA_IMAGE_URL_REGEX = /^data:image\/(png|jpe?g|webp);base64,[A-Za-z0-9+/=]+$/i;
const MAX_PROFILE_IMAGE_LENGTH = 700_000;

function isValidProfileImageValue(value: string): boolean {
  if (!value || value.length > MAX_PROFILE_IMAGE_LENGTH) {
    return false;
  }
  if (DATA_IMAGE_URL_REGEX.test(value)) {
    return true;
  }
  try {
    const parsedUrl = new URL(value);
    return parsedUrl.protocol === "http:" || parsedUrl.protocol === "https:";
  } catch {
    return false;
  }
}

async function handleProfileImageUpdate(
  req: import("express").Request,
  res: import("express").Response,
): Promise<void> {
  const userId = req.authUser?.userId;
  if (!userId) {
    res.status(401).json({ error: "Authentication required." });
    return;
  }

  const { profileImageUrl } = req.body as { profileImageUrl?: unknown };
  if (typeof profileImageUrl !== "string" || !isValidProfileImageValue(profileImageUrl)) {
    res.status(400).json({ error: "A valid profile image URL or base64 image is required." });
    return;
  }

  try {
    const result = await pool.query<{ profile_image_url: string | null }>(
      `UPDATE users
       SET profile_image_url = $2
       WHERE id = $1
       RETURNING profile_image_url`,
      [userId, profileImageUrl],
    );
    if (!result.rows[0]) {
      res.status(404).json({ error: "User not found." });
      return;
    }
    res.json({ profileImageUrl: result.rows[0].profile_image_url });
  } catch (error) {
    console.error("Profile image update failed.", error);
    res.status(503).json({ error: "Profile image update is temporarily unavailable." });
  }
}

usersRouter.patch("/profile-image", verifyToken, handleProfileImageUpdate);
usersRouter.post("/profile-image", verifyToken, handleProfileImageUpdate);

usersRouter.delete("/account", verifyToken, async (req, res) => {
  const userId = req.authUser?.userId;
  if (!userId) {
    res.status(401).json({ error: "Authentication required." });
    return;
  }

  try {
    const deleted = await withTransaction(async (client) => {
      await client.query(
        "UPDATE raids SET created_by = NULL WHERE created_by = $1",
        [userId],
      );
      const result = await client.query<{ id: string }>(
        "DELETE FROM users WHERE id = $1 RETURNING id",
        [userId],
      );
      return result.rows[0] ?? null;
    });
    if (!deleted) {
      res.status(404).json({ error: "User not found." });
      return;
    }
    res.json({ deleted: true });
  } catch (error) {
    console.error("Account deletion failed.", error);
    res.status(503).json({ error: "Account deletion is temporarily unavailable." });
  }
});
