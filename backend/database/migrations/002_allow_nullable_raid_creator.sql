ALTER TABLE raids
  ALTER COLUMN created_by DROP NOT NULL;

ALTER TABLE raids
  DROP CONSTRAINT IF EXISTS raids_created_by_fkey;

ALTER TABLE raids
  ADD CONSTRAINT raids_created_by_fkey
  FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL;
