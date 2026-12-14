import { Router } from "express";
import { pool } from "../config/database";
import { isValidRaidType, isValidTier, RaidType, Tier } from "../config/raidRules";
import { isAdmin, verifyToken } from "../middleware/auth";

export const adminRouter = Router();

adminRouter.post("/raids", verifyToken, isAdmin, async (req, res) => {
  const {
    bossName,
    startTime,
    durationMinutes,
    difficultyTier,
    targetKmPerUser,
    targetDistanceKm,
    raidType,
    minTier,
    maxParticipants,
  } = req.body as {
    bossName?: unknown;
    startTime?: unknown;
    durationMinutes?: unknown;
    difficultyTier?: unknown;
    targetKmPerUser?: unknown;
    targetDistanceKm?: unknown;
    raidType?: unknown;
    minTier?: unknown;
    maxParticipants?: unknown;
  };

  const resolvedRaidType: RaidType =
    raidType === undefined || raidType === null
      ? "TIER_RESTRICTED"
      : isValidRaidType(String(raidType).trim().toUpperCase())
        ? (String(raidType).trim().toUpperCase() as RaidType)
        : ("" as RaidType);

  if (!isValidRaidType(resolvedRaidType)) {
    res.status(400).json({ error: "유효한 레이드 유형(TIER_RESTRICTED, RANDOM_AUTO_BOSS, LIMITED_PARTY)을 선택해 주세요." });
    return;
  }

  const startsAt = typeof startTime === "string" ? new Date(startTime) : new Date(Number.NaN);
  if (
    !Number.isFinite(startsAt.getTime()) ||
    typeof durationMinutes !== "number" ||
    !Number.isFinite(durationMinutes) ||
    durationMinutes <= 0 ||
    !Number.isInteger(durationMinutes)
  ) {
    res.status(400).json({ error: "유효한 시작 시간과 진행 시간(분)을 입력해 주세요." });
    return;
  }

  const isAutoBoss = resolvedRaidType === "RANDOM_AUTO_BOSS";

  // minTier validation
  let resolvedMinTier: Tier | null = null;
  if (!isAutoBoss && minTier !== undefined && minTier !== null && String(minTier).trim() !== "") {
    const normalizedMin = String(minTier).trim().toUpperCase();
    if (!isValidTier(normalizedMin)) {
      res.status(400).json({ error: "유효한 최소 참여 티어를 선택해 주세요." });
      return;
    }
    resolvedMinTier = normalizedMin;
  }
  if (resolvedRaidType === "TIER_RESTRICTED" && !resolvedMinTier) {
    resolvedMinTier = "BRONZE";
  }

  // maxParticipants validation
  let resolvedMaxParticipants: number | null = null;
  if (resolvedRaidType === "LIMITED_PARTY") {
    if (
      typeof maxParticipants !== "number" ||
      !Number.isInteger(maxParticipants) ||
      maxParticipants < 2 ||
      maxParticipants > 50
    ) {
      res.status(400).json({ error: "소규모 규칙 레이드는 최대 인원수(2~50명)를 지정해야 합니다." });
      return;
    }
    resolvedMaxParticipants = maxParticipants;
  } else if (maxParticipants !== undefined && maxParticipants !== null) {
    if (
      typeof maxParticipants !== "number" ||
      !Number.isInteger(maxParticipants) ||
      maxParticipants < 1 ||
      maxParticipants > 100
    ) {
      res.status(400).json({ error: "유효한 최대 인원수를 입력해 주세요." });
      return;
    }
    resolvedMaxParticipants = maxParticipants;
  }

  const rawTargetKm = targetKmPerUser ?? targetDistanceKm;
  const resolvedTargetKm = isAutoBoss
    ? (typeof rawTargetKm === "number" && Number.isFinite(rawTargetKm) && rawTargetKm > 0 ? rawTargetKm : 3.0)
    : rawTargetKm;

  if (
    typeof resolvedTargetKm !== "number" ||
    !Number.isFinite(resolvedTargetKm) ||
    resolvedTargetKm <= 0
  ) {
    res.status(400).json({ error: "유효한 목표 거리(km)를 입력해 주세요." });
    return;
  }

  const resolvedBossName = isAutoBoss
    ? (typeof bossName === "string" && bossName.trim()
        ? bossName.trim()
        : "미지의 보스 (평균 티어 자동 생성)")
    : (typeof bossName === "string" ? bossName.trim() : "");

  if (!resolvedBossName) {
    res.status(400).json({ error: "보스 이름을 입력해 주세요." });
    return;
  }

  const rawTier = typeof difficultyTier === "string" ? difficultyTier.trim().toUpperCase() : "";
  const resolvedTier: Tier = isValidTier(rawTier)
    ? rawTier
    : resolvedMinTier ?? (resolvedTargetKm >= 25 ? "GOLD" : resolvedTargetKm >= 15 ? "SILVER" : "BRONZE");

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
         raid_type, min_tier, max_participants, is_boss_auto_generated,
         target_km_per_user, total_hp_km, remaining_hp_km, status
       )
       VALUES ($1, $2, $3, $3 + ($4 * INTERVAL '1 minute'), $5, $6, $7, $8, $9, $10, $10, $10, $11)
       RETURNING *`,
      [
        resolvedBossName,
        req.authUser?.userId,
        startsAt,
        durationMinutes,
        resolvedTier,
        resolvedRaidType,
        resolvedMinTier,
        resolvedMaxParticipants,
        isAutoBoss,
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
