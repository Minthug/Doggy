package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.walk.dto.WalkMilestoneResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class WalkMilestoneService {
    private final JdbcTemplate jdbc;
    private record Earned(String code, LocalDateTime at) {}
    private record Totals(long count, long meters) {}

    @Transactional
    public List<WalkMilestoneResponse> check(Long userId) {
        // 개인의 실제 완료 기록 전체를 사용한다. 가족 기록·정지 상태·움직이지 않은 기록은 제외한다.
        // 종료 시각은 JDBC 세션의 LocalDateTime 기준으로 보존한다. 고정 시간대를 다시 적용하지 않는다.
        jdbc.update("""
                WITH completed AS (
                    SELECT ended_at,
                        ROW_NUMBER() OVER (ORDER BY ended_at, id) AS walk_number,
                        SUM(distance_meters) OVER (ORDER BY ended_at, id) AS meters
                    FROM walk_sessions
                    WHERE user_id = ? AND status = 'COMPLETED'
                        AND distance_meters > 0 AND duration_seconds > 0 AND ended_at IS NOT NULL
                ), goals(code, walks, distance) AS (
                    VALUES ('FIRST_WALK', 1, 0), ('WALKS_10', 10, 0), ('DISTANCE_10KM', 0, 10000)
                )
                INSERT INTO walk_milestone_medals(user_id, code, earned_at)
                SELECT ?, goals.code, CAST(MIN(completed.ended_at) AS TIMESTAMP)
                FROM completed CROSS JOIN goals
                WHERE completed.walk_number >= goals.walks AND completed.meters >= goals.distance
                GROUP BY goals.code
                ORDER BY goals.code
                ON CONFLICT (user_id, code) DO NOTHING
                """, userId, userId);
        var totals = jdbc.queryForObject("""
                SELECT COUNT(*) AS walks, COALESCE(SUM(distance_meters), 0) AS meters
                FROM walk_sessions WHERE user_id = ? AND status = 'COMPLETED'
                    AND distance_meters > 0 AND duration_seconds > 0 AND ended_at IS NOT NULL
                """, (rs, row) -> new Totals(rs.getLong("walks"), rs.getLong("meters")), userId);
        Map<String, LocalDateTime> earned = jdbc.query(
                "SELECT code, earned_at FROM walk_milestone_medals WHERE user_id = ?",
                (rs, row) -> new Earned(rs.getString("code"), rs.getTimestamp("earned_at").toLocalDateTime()), userId)
                .stream().collect(Collectors.toMap(Earned::code, Earned::at));
        return List.of(
                new WalkMilestoneResponse("FIRST_WALK", totals.count(), 1, earned.get("FIRST_WALK")),
                new WalkMilestoneResponse("WALKS_10", totals.count(), 10, earned.get("WALKS_10")),
                new WalkMilestoneResponse("DISTANCE_10KM", totals.meters(), 10000, earned.get("DISTANCE_10KM")));
    }
}
