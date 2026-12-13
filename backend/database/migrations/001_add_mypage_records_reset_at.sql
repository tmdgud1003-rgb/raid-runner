ALTER TABLE users
  ADD COLUMN IF NOT EXISTS mypage_records_reset_at TIMESTAMPTZ;

ALTER TABLE raid_participants
  ADD COLUMN IF NOT EXISTS mypage_reset_contributed_km NUMERIC(10, 3)
  NOT NULL DEFAULT 0 CHECK (mypage_reset_contributed_km >= 0);
