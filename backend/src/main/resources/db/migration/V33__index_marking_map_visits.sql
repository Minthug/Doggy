CREATE INDEX IF NOT EXISTS idx_marking_spot_visits_spot_visited_dog
    ON marking_spot_visits (spot_id, visited_at DESC, dog_id);
