package com.doggy.backend.domain.walk.repository;

import com.doggy.backend.domain.walk.entity.WalkPingLog;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.repository.query.Param;

import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

public interface WalkPingLogRepository extends JpaRepository<WalkPingLog, Long> {

    @Modifying
    @Query(value = """
            INSERT INTO walk_ping_logs(session_a_id, session_b_id, pinged_at)
            VALUES (:a, :b, :now)
            ON CONFLICT (session_a_id, session_b_id) DO UPDATE SET pinged_at = EXCLUDED.pinged_at
            WHERE walk_ping_logs.pinged_at <= :threshold
            """, nativeQuery = true)
    int claimEncounter(@Param("a") Long a, @Param("b") Long b,
                       @Param("now") LocalDateTime now, @Param("threshold") LocalDateTime threshold);

    Optional<WalkPingLog> findBySessionAIdAndSessionBId(Long sessionAId, Long sessionBId);

    boolean existsBySessionAIdAndSessionBIdAndPingedAtAfter(
            Long sessionAId, Long sessionBId, LocalDateTime pingedAt);

    @Query("SELECT w FROM WalkPingLog w WHERE w.sessionAId = :sessionId OR w.sessionBId = :sessionId")
    List<WalkPingLog> findAllBySessionId(@Param("sessionId") Long sessionId);

    @Query("SELECT w FROM WalkPingLog w WHERE (w.sessionAId IN :ids OR w.sessionBId IN :ids) AND w.pingedAt > :threshold")
    List<WalkPingLog> findRecentBySessionIds(@Param("ids") Collection<Long> ids, @Param("threshold") LocalDateTime threshold);

    @Query("SELECT w FROM WalkPingLog w WHERE w.sessionAId IN :ids OR w.sessionBId IN :ids")
    List<WalkPingLog> findAllBySessionIds(@Param("ids") Collection<Long> ids);
}
