export const TIER_ORDER = [
  "IRON",
  "BRONZE",
  "SILVER",
  "GOLD",
  "PLATINUM",
  "DIAMOND",
  "CHALLENGER",
] as const;

export type Tier = (typeof TIER_ORDER)[number];

export const RAID_TYPES = [
  "TIER_RESTRICTED",
  "RANDOM_AUTO_BOSS",
  "LIMITED_PARTY",
] as const;

export type RaidType = (typeof RAID_TYPES)[number];

export function isValidTier(value: unknown): value is Tier {
  return typeof value === "string" && (TIER_ORDER as readonly string[]).includes(value);
}

export function isValidRaidType(value: unknown): value is RaidType {
  return typeof value === "string" && (RAID_TYPES as readonly string[]).includes(value);
}

export function normalizeTier(raw: string | null | undefined): Tier {
  const upper = (raw ?? "IRON").trim().toUpperCase().split(/\s+/)[0] ?? "IRON";
  return isValidTier(upper) ? upper : "IRON";
}

export function tierRankIndex(raw: string | null | undefined): number {
  return TIER_ORDER.indexOf(normalizeTier(raw));
}

export function meetsMinTier(userTier: string | null | undefined, minTier: string | null | undefined): boolean {
  if (!minTier) return true;
  return tierRankIndex(userTier) >= tierRankIndex(minTier);
}

export interface AutoBossSpec {
  difficultyTier: Tier;
  bossName: string;
  targetKmPerUser: number;
}

const AUTO_BOSS_BY_TIER: Record<Tier, AutoBossSpec> = {
  IRON: {
    difficultyTier: "IRON",
    bossName: "숲의 슬라임 킹",
    targetKmPerUser: 2.0,
  },
  BRONZE: {
    difficultyTier: "BRONZE",
    bossName: "화염 골렘 이그니스",
    targetKmPerUser: 3.0,
  },
  SILVER: {
    difficultyTier: "SILVER",
    bossName: "서리 와이번 글라시아",
    targetKmPerUser: 5.0,
  },
  GOLD: {
    difficultyTier: "GOLD",
    bossName: "폭풍의 그리핀 제피로스",
    targetKmPerUser: 7.0,
  },
  PLATINUM: {
    difficultyTier: "PLATINUM",
    bossName: "심연의 히드라",
    targetKmPerUser: 9.0,
  },
  DIAMOND: {
    difficultyTier: "DIAMOND",
    bossName: "심연의 카이저",
    targetKmPerUser: 11.0,
  },
  CHALLENGER: {
    difficultyTier: "CHALLENGER",
    bossName: "태양신 아폴론",
    targetKmPerUser: 13.0,
  },
};

export function generateBossFromAverageTier(participantTiers: string[]): AutoBossSpec {
  if (participantTiers.length === 0) {
    return AUTO_BOSS_BY_TIER.BRONZE;
  }
  const sum = participantTiers.reduce((acc, tier) => acc + tierRankIndex(tier), 0);
  const avgIndex = Math.max(0, Math.min(TIER_ORDER.length - 1, Math.round(sum / participantTiers.length)));
  const avgTier = TIER_ORDER[avgIndex] ?? "BRONZE";
  return AUTO_BOSS_BY_TIER[avgTier];
}
