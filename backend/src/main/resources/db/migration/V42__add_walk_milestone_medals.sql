CREATE TABLE walk_milestone_medals (
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    code VARCHAR(32) NOT NULL CHECK (code IN ('FIRST_WALK', 'WALKS_10', 'DISTANCE_10KM')),
    earned_at TIMESTAMP NOT NULL,
    PRIMARY KEY (user_id, code)
);
