ALTER TABLE walk_locations ADD COLUMN alert_delivery_version INTEGER NOT NULL DEFAULT 0
    CHECK (alert_delivery_version BETWEEN 0 AND 2);
