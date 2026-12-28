ALTER TABLE route ADD COLUMN idle_timeout_seconds INTEGER DEFAULT 300 NOT NULL;

ALTER TABLE unit ALTER COLUMN alert_successful DROP DEFAULT;
ALTER TABLE unit ALTER COLUMN alert_successful TYPE INTEGER USING 300;
ALTER TABLE unit ALTER COLUMN alert_successful SET DEFAULT 300;
ALTER TABLE unit RENAME COLUMN alert_successful TO alert_interval_seconds;