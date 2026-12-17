package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.walk.entity.WalkLocation;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.ZoneId;

@Service
@RequiredArgsConstructor
public class WalkProximityService {
    private final JdbcTemplate jdbc;

    public void lockLocation(Long sessionId) {
        // Serialize fixes for one session without locking the other participant's session row.
        jdbc.queryForObject("SELECT pg_advisory_xact_lock(?)", (rs, row) -> true, -sessionId);
    }

    public boolean entered(WalkLocation first, WalkLocation second, Instant now) {
        WalkLocation a = first.getWalkSession().getId() < second.getWalkSession().getId() ? first : second;
        WalkLocation b = a == first ? second : first;
        Long idA = a.getWalkSession().getId(), idB = b.getWalkSession().getId();
        jdbc.update("INSERT INTO walk_proximity_states(session_a_id, session_b_id, last_seen_at) VALUES (?, ?, ?) ON CONFLICT DO NOTHING",
                idA, idB, Timestamp.from(now));
        var state = jdbc.queryForObject("SELECT * FROM walk_proximity_states WHERE session_a_id = ? AND session_b_id = ? FOR UPDATE",
                (rs, row) -> new WalkProximityPolicy.State(rs.getBoolean("inside"), instant(rs.getTimestamp("pending_at")),
                        instant(rs.getTimestamp("fix_a_at")), instant(rs.getTimestamp("fix_b_at")), instant(rs.getTimestamp("last_seen_at"))), idA, idB);
        var decision = WalkProximityPolicy.observe(state, distance(first, second), a.getAccuracyMeters(), b.getAccuracyMeters(), fixTime(a), fixTime(b), now);
        var next = decision.state();
        jdbc.update("UPDATE walk_proximity_states SET inside = ?, pending_at = ?, fix_a_at = ?, fix_b_at = ?, last_seen_at = ? WHERE session_a_id = ? AND session_b_id = ?",
                next.inside(), timestamp(next.pendingAt()), timestamp(next.fixA()), timestamp(next.fixB()), timestamp(next.lastSeen()), idA, idB);
        return decision.entered();
    }

    public void remove(Long sessionId) {
        jdbc.update("DELETE FROM walk_proximity_states WHERE session_a_id = ? OR session_b_id = ?", sessionId, sessionId);
    }

    public static double distance(WalkLocation a, WalkLocation b) { return WalkProximityPolicy.distance(a.getLat(), a.getLng(), b.getLat(), b.getLng()); }
    private static Instant fixTime(WalkLocation location) {
        return location.getRecordedAt() != null ? location.getRecordedAt() : location.getUpdatedAt().atZone(ZoneId.systemDefault()).toInstant();
    }
    private static Instant instant(Timestamp value) { return value == null ? null : value.toInstant(); }
    private static Timestamp timestamp(Instant value) { return value == null ? null : Timestamp.from(value); }
}
