-- 탈퇴 기록은 위치·시각·계정별 행 없이 전체 누적 건수로만 남긴다.
CREATE TABLE anonymous_marking_totals (
    singleton BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (singleton),
    visit_records BIGINT NOT NULL DEFAULT 0 CHECK (visit_records >= 0),
    marked_answers BIGINT NOT NULL DEFAULT 0 CHECK (marked_answers >= 0),
    unmarked_answers BIGINT NOT NULL DEFAULT 0 CHECK (unmarked_answers >= 0)
);

INSERT INTO anonymous_marking_totals(singleton) VALUES (TRUE);
