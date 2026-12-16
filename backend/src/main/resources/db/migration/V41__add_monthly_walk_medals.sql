CREATE TABLE monthly_walk_medals (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    year INTEGER NOT NULL,
    month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    dog_name VARCHAR(100) NOT NULL,
    target_meters INTEGER NOT NULL CHECK (target_meters > 0),
    distance_meters BIGINT NOT NULL CHECK (distance_meters >= target_meters),
    earned_at TIMESTAMP NOT NULL,
    UNIQUE (user_id, year, month)
);
