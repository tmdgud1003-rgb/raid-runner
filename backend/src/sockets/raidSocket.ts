import { Server, Socket } from "socket.io";
import jwt from "jsonwebtoken";
import { pool, withTransaction } from "../config/database";
import { generateBossFromAverageTier, meetsMinTier } from "../config/raidRules";
import { isAuthTokenPayload } from "../middleware/auth";
import { AuthTokenPayload } from "../types/express";

interface RaidSocket extends Socket {
  data: Socket["data"] & {
    authUser: AuthTokenPayload;
    nickname: string;
    tier: string;
  };
}

interface RaidState {
  id: number;
  boss_name: string;
  difficulty_tier: string;
  raid_type: string;
  min_tier: string | null;
  max_participants: number | null;
  is_boss_auto_generated: boolean;
  status: string;
  end_time: Date;
  total_hp_km: string;
  remaining_hp_km: string;
  target_km_per_user: string;
}

interface RaidRankingRow {
  userId: string;
  nickname: string;
  distanceKm: number;
  durationSec: number;
  avgPaceSec: number | null;
}

async function fetchRaidRankings(
  client: import("pg").PoolClient,
  raidId: number,
): Promise<RaidRankingRow[]> {
  const result = await client.query<{
    user_id: string;
    nickname: string;
    contributed_km: string;
    duration_sec: number;
    avg_pace: string | null;
  }>(
    `SELECT p.user_id, u.nickname, p.contributed_km, p.duration_sec, p.avg_pace
     FROM raid_participants p
     JOIN users u ON u.id = p.user_id
     WHERE p.raid_id = $1 AND p.is_disqualified = FALSE
     ORDER BY p.contributed_km DESC, p.joined_at ASC`,
    [raidId],
  );
  return result.rows.map((row) => ({
    userId: row.user_id,
    nickname: row.nickname,
    distanceKm: Number(row.contributed_km),
    durationSec: Number(row.duration_sec ?? 0),
    avgPaceSec: row.avg_pace !== null ? Number(row.avg_pace) : null,
  }));
}

const PROFANITY_WORDS = [
  "시발",
  "씨발",
  "병신",
  "새끼",
  "개새끼",
  "존나",
  "미친놈",
  "닥쳐",
  "꺼져",
  "fuck",
  "shit",
];

function roomName(raidId: number): string {
  return `raid:${raidId}`;
}

function parseRaidId(raw: unknown): number | null {
  if (typeof raw === "number") {
    return Number.isSafeInteger(raw) && raw > 0 ? raw : null;
  }
  if (typeof raw === "string" && /^\d+$/.test(raw.trim())) {
    const parsed = Number(raw.trim());
    return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : null;
  }
  return null;
}

function extractSocketToken(socket: Socket): string | undefined {
  const authToken = socket.handshake.auth?.token;
  if (typeof authToken === "string" && authToken.trim()) {
    return authToken.trim();
  }
  const header = socket.handshake.headers.authorization;
  if (typeof header === "string" && header.startsWith("Bearer ")) {
    const bearer = header.slice(7).trim();
    if (bearer) return bearer;
  }
  return undefined;
}

function emitSocketError(socket: Socket, message: string): void {
  socket.emit("raid_error", { error: message });
}

export function registerRaidSocket(io: Server): void {
  io.use(async (socket, next) => {
    const token = extractSocketToken(socket);
    if (!token) {
      next(new Error("Authentication token required."));
      return;
    }
    try {
      const secret = process.env.JWT_SECRET;
      if (!secret) {
        throw new Error("JWT_SECRET is not configured.");
      }
      const decoded = jwt.verify(token, secret);
      if (!isAuthTokenPayload(decoded)) {
        next(new Error("Invalid authentication token."));
        return;
      }

      const userResult = await pool.query<{ nickname: string; tier: string }>(
        "SELECT nickname, tier FROM users WHERE id = $1",
        [decoded.userId],
      );
      const userRow = userResult.rows[0];
      if (!userRow) {
        next(new Error("User no longer exists."));
        return;
      }

      socket.data.authUser = { userId: decoded.userId, role: decoded.role };
      socket.data.nickname = userRow.nickname;
      socket.data.tier = userRow.tier;
      next();
    } catch (error) {
      console.error("Socket authentication failed.", error);
      next(new Error("Invalid or expired authentication token."));
    }
  });

  io.on("connection", (rawSocket) => {
    const socket = rawSocket as RaidSocket;

    socket.on("join_raid", async (payload: unknown) => {
      const rawRaidId = typeof payload === "object" && payload !== null && "raidId" in payload
        ? (payload as Record<string, unknown>).raidId
        : undefined;
      const raidId = parseRaidId(rawRaidId);
      if (!raidId) {
        emitSocketError(socket, "A valid raid ID is required.");
        return;
      }

      try {
        const state = await withTransaction(async (client) => {
          const raidResult = await client.query<RaidState>(
            "SELECT * FROM raids WHERE id = $1 FOR UPDATE",
            [raidId],
          );
          const raid = raidResult.rows[0];
          if (!raid || !["SCHEDULED", "WAITING", "RUNNING"].includes(raid.status)) {
            throw new Error("Raid is not open for joining.");
          }

          const existingParticipant = await client.query<{ id: string; is_disqualified: boolean }>(
            "SELECT id, is_disqualified FROM raid_participants WHERE raid_id = $1 AND user_id = $2",
            [raidId, socket.data.authUser.userId],
          );
          const alreadyJoined = existingParticipant.rows.length > 0;

          if (!alreadyJoined) {
            if (raid.min_tier && !meetsMinTier(socket.data.tier, raid.min_tier)) {
              throw new Error(
                `이 레이드는 ${raid.min_tier} 티어 이상만 참여할 수 있습니다. (현재 티어: ${socket.data.tier})`,
              );
            }
            if (raid.max_participants !== null) {
              const currentCountRes = await client.query<{ count: string }>(
                "SELECT COUNT(*) AS count FROM raid_participants WHERE raid_id = $1 AND is_disqualified = FALSE",
                [raidId],
              );
              const currentCount = Number(currentCountRes.rows[0]?.count ?? 0);
              if (currentCount >= raid.max_participants) {
                throw new Error(
                  `레이드 정원이 마감되었습니다. (${currentCount}/${raid.max_participants}명)`,
                );
              }
            }
          }

          if (["WAITING", "RUNNING"].includes(raid.status)) {
            await client.query(
              `INSERT INTO raid_participants (raid_id, user_id)
               VALUES ($1, $2)
               ON CONFLICT (raid_id, user_id) DO NOTHING`,
              [raidId, socket.data.authUser.userId],
            );
            const participantTiersRes = await client.query<{ tier: string }>(
              `SELECT u.tier
               FROM raid_participants p
               JOIN users u ON u.id = p.user_id
               WHERE p.raid_id = $1 AND p.is_disqualified = FALSE`,
              [raidId],
            );
            const participantTiers = participantTiersRes.rows.map((r) => r.tier);
            const count = Math.max(1, participantTiers.length);

            let nextBossName = raid.boss_name;
            let nextDifficultyTier = raid.difficulty_tier;
            let nextTargetKmPerUser = Number(raid.target_km_per_user);

            if (raid.raid_type === "RANDOM_AUTO_BOSS" || raid.is_boss_auto_generated) {
              const generated = generateBossFromAverageTier(participantTiers);
              nextBossName = generated.bossName;
              nextDifficultyTier = generated.difficultyTier;
              nextTargetKmPerUser = generated.targetKmPerUser;
            }

            const totalHp = nextTargetKmPerUser * count;
            const previousDamage = Math.max(0, Number(raid.total_hp_km) - Number(raid.remaining_hp_km));
            const remainingHp = Math.max(0, totalHp - previousDamage);
            const updated = await client.query<RaidState>(
              `UPDATE raids
               SET boss_name = $2,
                   difficulty_tier = $3,
                   target_km_per_user = $4,
                   total_hp_km = $5,
                   remaining_hp_km = $6
               WHERE id = $1
               RETURNING *`,
              [raidId, nextBossName, nextDifficultyTier, nextTargetKmPerUser, totalHp, remainingHp],
            );
            const updatedRaid = updated.rows[0];
            if (!updatedRaid) {
              throw new Error("Raid disappeared while joining.");
            }
            const rankings = await fetchRaidRankings(client, raidId);
            return { raid: updatedRaid, participantCount: count, rankings };
          }

          const participants = await client.query<{ count: string }>(
            "SELECT COUNT(*) AS count FROM raid_participants WHERE raid_id = $1 AND is_disqualified = FALSE",
            [raidId],
          );
          const rankings = await fetchRaidRankings(client, raidId);
          return {
            raid,
            participantCount: Number(participants.rows[0]?.count ?? 0),
            rankings,
          };
        });

        await socket.join(roomName(raidId));
        const remainingHpKm = Number(state.raid.remaining_hp_km);
        const totalHpKm = Number(state.raid.total_hp_km);
        const topRunner = state.rankings[0];
        io.to(roomName(raidId)).emit("boss_hp_update", {
          raidId,
          bossName: state.raid.boss_name,
          difficultyTier: state.raid.difficulty_tier,
          raidType: state.raid.raid_type,
          minTier: state.raid.min_tier,
          maxParticipants: state.raid.max_participants,
          totalHpKm,
          remainingHpKm,
          remainingHp: remainingHpKm,
          endTime: state.raid.end_time,
          participantCount: state.participantCount,
          status: state.raid.status,
          lastAttacker: socket.data.nickname,
          damage: 0,
          rankings: state.rankings,
          mvpUserId: topRunner?.userId ?? null,
          mvpNickname: topRunner?.nickname ?? null,
        });
      } catch (error) {
        if (
          error instanceof Error &&
          (error.message === "Raid is not open for joining." ||
            error.message.includes("티어 이상만 참여할 수 있습니다") ||
            error.message.includes("정원이 마감되었습니다"))
        ) {
          emitSocketError(socket, error.message);
          return;
        }
        console.error("Joining raid failed.", error);
        emitSocketError(socket, "Unable to join raid right now.");
      }
    });

    socket.on("send_run_delta", async (payload: unknown) => {
      const data = typeof payload === "object" && payload !== null
        ? payload as Record<string, unknown>
        : {};
      const raidId = parseRaidId(data.raidId);
      const { deltaKm, stepCount, spm, elapsedSeconds: rawElapsedSeconds } = data;
      const clientElapsedSec =
        typeof rawElapsedSeconds === "number" &&
        Number.isFinite(rawElapsedSeconds) &&
        rawElapsedSeconds >= 0
          ? Math.round(rawElapsedSeconds)
          : 0;
      if (
        !raidId ||
        typeof deltaKm !== "number" ||
        !Number.isFinite(deltaKm) ||
        deltaKm <= 0 ||
        typeof stepCount !== "number" ||
        !Number.isInteger(stepCount) ||
        stepCount < 0 ||
        typeof spm !== "number" ||
        !Number.isFinite(spm) ||
        spm < 0
      ) {
        emitSocketError(socket, "A valid raid ID, distance delta, step count, and cadence are required.");
        return;
      }

      try {
        const outcome = await withTransaction(async (client) => {
          const raidResult = await client.query<RaidState>(
            "SELECT * FROM raids WHERE id = $1 FOR UPDATE",
            [raidId],
          );
          const raid = raidResult.rows[0];
          if (!raid || raid.status !== "RUNNING") {
            throw new Error("Raid is not running.");
          }
          const participantResult = await client.query<{
            contributed_km: string;
            cheat_warnings: number;
            is_disqualified: boolean;
            last_synced_at: Date;
          }>(
            `SELECT contributed_km, cheat_warnings, is_disqualified, last_synced_at
             FROM raid_participants
             WHERE raid_id = $1 AND user_id = $2
             FOR UPDATE`,
            [raidId, socket.data.authUser.userId],
          );
          const participant = participantResult.rows[0];
          if (!participant) {
            throw new Error("Join the raid before sending running data.");
          }
          if (participant.is_disqualified) {
            throw new Error("This participant has been disqualified.");
          }

          const elapsedSeconds = Math.max(
            1,
            (Date.now() - new Date(participant.last_synced_at).getTime()) / 1000,
          );
          const speedKmh = deltaKm / (elapsedSeconds / 3600);
          const isCheating =
            speedKmh > 24 ||
            (deltaKm >= 0.1 && (stepCount === 0 || spm < 60));

          if (isCheating) {
            const warnings = participant.cheat_warnings + 1;
            const disqualified = warnings >= 3;
            await client.query(
              `UPDATE raid_participants
               SET cheat_warnings = $3, is_disqualified = $4, last_synced_at = NOW()
               WHERE raid_id = $1 AND user_id = $2`,
              [raidId, socket.data.authUser.userId, warnings, disqualified],
            );
            return { warning: true as const, warnings, disqualified, raid };
          }

          await client.query(
            `UPDATE raid_participants
             SET contributed_km = contributed_km + $3,
                 duration_sec = GREATEST(duration_sec, $4),
                 avg_pace = CASE
                   WHEN (contributed_km + $3) > 0 AND GREATEST(duration_sec, $4) > 0
                     THEN ROUND((GREATEST(duration_sec, $4) / (contributed_km + $3))::numeric, 2)
                   ELSE avg_pace
                 END,
                 last_synced_at = NOW()
             WHERE raid_id = $1 AND user_id = $2`,
            [raidId, socket.data.authUser.userId, deltaKm, clientElapsedSec],
          );
          const remainingHp = Math.max(0, Number(raid.remaining_hp_km) - deltaKm);
          const status = remainingHp === 0 ? "CLEARED" : "RUNNING";
          const updated = await client.query<RaidState>(
            `UPDATE raids
             SET remaining_hp_km = $2, status = $3
             WHERE id = $1
             RETURNING *`,
            [raidId, remainingHp, status],
          );
          const updatedRaid = updated.rows[0];
          if (!updatedRaid) {
            throw new Error("Raid disappeared while updating boss HP.");
          }
          const rankings = await fetchRaidRankings(client, raidId);
          return { warning: false as const, raid: updatedRaid, rankings };
        });

        if (outcome.warning) {
          socket.emit("cheat_warning", {
            raidId,
            warnings: outcome.warnings,
            disqualified: outcome.disqualified,
            message: outcome.disqualified
              ? "Three cheating warnings received; you have been disqualified."
              : "Suspicious running data was rejected.",
          });
          return;
        }
        const remainingHpKm = Number(outcome.raid.remaining_hp_km);
        const topRunner = outcome.rankings[0];
        io.to(roomName(raidId)).emit("boss_hp_update", {
          raidId,
          totalHpKm: Number(outcome.raid.total_hp_km),
          remainingHpKm,
          remainingHp: remainingHpKm,
          endTime: outcome.raid.end_time,
          lastAttacker: socket.data.nickname,
          damage: deltaKm,
          status: outcome.raid.status,
          rankings: outcome.rankings,
          mvpUserId: topRunner?.userId ?? null,
          mvpNickname: topRunner?.nickname ?? null,
        });
      } catch (error) {
        if (error instanceof Error && [
          "Raid is not running.",
          "Join the raid before sending running data.",
          "This participant has been disqualified.",
        ].includes(error.message)) {
          emitSocketError(socket, error.message);
          return;
        }
        console.error("Processing raid running data failed.", error);
        emitSocketError(socket, "Unable to process running data right now.");
      }
    });

    socket.on("send_raid_chat", (payload: unknown) => {
      const data = typeof payload === "object" && payload !== null
        ? payload as Record<string, unknown>
        : {};
      const raidId = parseRaidId(data.raidId);
      const rawText = typeof data.text === "string" ? data.text.trim() : "";
      if (!raidId || !rawText || rawText.length > 300) {
        emitSocketError(socket, "A valid raid ID and chat message (1-300 chars) are required.");
        return;
      }

      const lower = rawText.toLowerCase();
      if (PROFANITY_WORDS.some((word) => lower.includes(word))) {
        emitSocketError(socket, "부적절한 표현이 감지되어 메시지가 차단되었습니다.");
        return;
      }

      io.to(roomName(raidId)).emit("raid_chat_message", {
        id: `${Date.now()}-${socket.data.authUser.userId}`,
        senderId: socket.data.authUser.userId,
        nickname: socket.data.nickname,
        tier: socket.data.tier,
        text: rawText,
        timestamp: new Date().toISOString(),
      });
    });

    socket.on("report_chat_user", async (payload: unknown) => {
      const data = typeof payload === "object" && payload !== null
        ? payload as Record<string, unknown>
        : {};
      const raidId = parseRaidId(data.raidId);
      const targetUserId = typeof data.targetUserId === "string" ? data.targetUserId.trim() : "";
      const targetNickname = typeof data.targetNickname === "string" ? data.targetNickname.trim() : "러너";
      const reason = typeof data.reason === "string" ? data.reason.trim().slice(0, 120) : "신고 접수";
      if (!raidId || !targetUserId) {
        return;
      }

      if (socket.data.authUser.role === "ADMIN") {
        const socketsInRoom = await io.in(roomName(raidId)).fetchSockets();
        for (const roomSocket of socketsInRoom) {
          if (roomSocket.data.authUser?.userId === targetUserId) {
            roomSocket.emit("user_kicked", {
              reason: `관리자에 의해 대기실에서 퇴장 처리되었습니다. (사유: ${reason})`,
            });
            roomSocket.leave(roomName(raidId));
          }
        }
      }

      io.to(roomName(raidId)).emit("raid_chat_message", {
        id: `sys-${Date.now()}`,
        senderId: "system",
        nickname: "SYSTEM",
        text: `🚨 [${targetNickname}] 님에 대한 신고가 접수되었습니다. (사유: ${reason})`,
        timestamp: new Date().toISOString(),
        isSystem: true,
      });
    });

    socket.on("abandon_raid", async (payload: unknown) => {
      const data = typeof payload === "object" && payload !== null
        ? payload as Record<string, unknown>
        : {};
      const raidId = parseRaidId(data.raidId);
      if (!raidId) return;

      try {
        const leaveState = await withTransaction(async (client) => {
          await client.query(
            `UPDATE raid_participants
             SET is_disqualified = TRUE, last_synced_at = NOW()
             WHERE raid_id = $1 AND user_id = $2`,
            [raidId, socket.data.authUser.userId],
          );
          const rankings = await fetchRaidRankings(client, raidId);
          return { remainingCount: rankings.length, rankings };
        });

        await socket.leave(roomName(raidId));
        io.to(roomName(raidId)).emit("player_left", {
          nickname: socket.data.nickname,
          remainingPlayers: leaveState.remainingCount,
          rankings: leaveState.rankings,
        });
      } catch (error) {
        console.error("Failed to handle abandon_raid.", error);
      }
    });
  });
}
