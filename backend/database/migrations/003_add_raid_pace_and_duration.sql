ALTER TABLE raid_participants
  ADD COLUMN IF NOT EXISTS duration_sec INTEGER NOT NULL DEFAULT 0 CHECK (duration_sec >= 0);

ALTER TABLE raid_participants
  ADD COLUMN IF NOT EXISTS avg_pace NUMERIC(8, 2);
