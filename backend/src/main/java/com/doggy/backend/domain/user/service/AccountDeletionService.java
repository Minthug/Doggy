package com.doggy.backend.domain.user.service;

import com.doggy.backend.domain.user.dto.DeleteAccountRequest;
import com.doggy.backend.domain.user.entity.UserAuth.AuthType;
import com.doggy.backend.domain.user.repository.UserAuthRepository;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.global.exception.BusinessException;
import com.doggy.backend.global.image.AccountImageDeletionService;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.List;

@Service
@RequiredArgsConstructor
public class AccountDeletionService {
    private final UserRepository users;
    private final UserAuthRepository auths;
    private final PasswordEncoder passwords;
    private final JdbcTemplate jdbc;
    private final AccountImageDeletionService photos;
    private final AccountErasureJournal journal;
    private final com.doggy.backend.global.security.oauth2.OAuthUnlinkService social;

    @Value("${doggy.restore.erasure:false}")
    private boolean restoring;

    private record Member(long userId, String role) {}

    @Transactional
    public void delete(Long userId, DeleteAccountRequest request) {
        if (request == null || !"탈퇴".equals(request.confirmation())) {
            throw BusinessException.badRequest("탈퇴 확인 문구를 입력해주세요");
        }
        users.findByIdForUpdate(userId)
                .orElseThrow(() -> BusinessException.unauthorized("로그인이 필요합니다"));
        auths.findByUser_IdAndAuthTypeIn(userId, List.of(AuthType.LOCAL)).ifPresent(auth -> {
            if (request.password() == null || !passwords.matches(request.password(), auth.getPasswordHash())) {
                throw BusinessException.badRequest("비밀번호를 확인해주세요");
            }
        });

        erase(userId, null);
    }

    @Transactional
    public void deleteRestoredAccount(AccountErasureRecord record) {
        if (!restoring) throw new IllegalStateException("Restore mode required");
        var identity = jdbc.queryForList("SELECT (extract(epoch FROM created_at) * 1000000)::bigint FROM users WHERE id = ? FOR UPDATE", Long.class, record.userId());
        if (identity.isEmpty()) {
            photos.queueFiles(record.userId(), record.imageFiles());
            return;
        }
        if (identity.getFirst() != record.createdMicros()) throw new IllegalStateException("Restored account identity mismatch");
        erase(record.userId(), record);
    }

    private void erase(Long userId, AccountErasureRecord replay) {
        var householdIds = jdbc.queryForList("""
                SELECT h.id FROM households h JOIN household_members m ON m.household_id = h.id
                WHERE m.user_id = ? FOR UPDATE OF h
                """, Long.class, userId);
        Long householdId = householdIds.isEmpty() ? null : householdIds.getFirst();
        List<Member> members = householdId == null ? List.of() : jdbc.query(
                "SELECT user_id, role FROM household_members WHERE household_id = ? ORDER BY id",
                (rs, row) -> new Member(rs.getLong(1), rs.getString(2)), householdId);
        if (replay != null) {
            if (!java.util.Objects.equals(householdId, replay.householdId())) throw new IllegalStateException("Restored household mismatch");
            if (members.size() > 1) {
                if (replay.successorId() == null || members.stream().noneMatch(m -> m.userId() == replay.successorId())
                        || journal.createdMicros(replay.successorId()) != replay.successorCreatedMicros()) {
                    throw new IllegalStateException("Restored family successor unavailable");
                }
                jdbc.update("UPDATE household_members SET role = CASE WHEN user_id = ? THEN 'OWNER' ELSE 'MEMBER' END WHERE household_id = ?",
                        replay.successorId(), householdId);
                members = jdbc.query("SELECT user_id, role FROM household_members WHERE household_id = ? ORDER BY id",
                        (rs, row) -> new Member(rs.getLong(1), rs.getString(2)), householdId);
            }
        }
        if (members.size() > 1 && members.stream().anyMatch(member -> member.userId() == userId && "OWNER".equals(member.role()))) {
            throw BusinessException.badRequest("가족 관리에서 다른 구성원에게 관리자 권한을 위임한 뒤 탈퇴해주세요");
        }

        var references = new ArrayList<>(jdbc.queryForList("""
                SELECT profile_image FROM users WHERE id = ? AND profile_image IS NOT NULL
                UNION ALL SELECT profile_image FROM dogs WHERE user_id = ? AND profile_image IS NOT NULL
                UNION ALL SELECT i.image_url FROM community_post_images i
                    JOIN community_posts p ON p.id = i.post_id WHERE p.user_id = ?
                """, String.class, userId, userId, userId));
        var imageFiles = photos.candidates(userId, references);
        if (replay == null) {
            social.unlink(userId);
            Long successor = members.stream().filter(m -> "OWNER".equals(m.role()) && m.userId() != userId)
                    .map(Member::userId).findFirst().orElse(null);
            journal.prepare(userId, householdId, successor, imageFiles);
        } else {
            imageFiles.addAll(replay.imageFiles());
        }
        var spots = jdbc.queryForList("""
                SELECT spot.id FROM marking_spots spot WHERE EXISTS (
                    SELECT 1 FROM marking_spot_visits v
                    JOIN dogs d ON d.id = v.dog_id JOIN walk_sessions s ON s.id = v.session_id
                    WHERE v.spot_id = spot.id AND (v.user_id = ? OR s.user_id = ? OR d.user_id = ?)
                ) ORDER BY spot.id FOR UPDATE OF spot
                """, Long.class, userId, userId, userId);

        // 계정 삭제 CASCADE가 다른 가족의 공유 반려견까지 지우지 않게 먼저 인계한다.
        if (members.size() > 1) {
            long guardian = members.stream().filter(member -> "OWNER".equals(member.role()) && member.userId() != userId)
                    .findFirst().orElseThrow(() -> BusinessException.badRequest("가족 관리자 정보를 확인해주세요")).userId();
            var sharedPhotos = jdbc.query("SELECT id, profile_image FROM dogs WHERE user_id = ? AND household_id = ?",
                    (rs, row) -> new Object[]{rs.getLong(1), rs.getString(2)}, userId, householdId);
            for (Object[] photo : sharedPhotos) {
                String filename = photos.localFilename((String) photo[1]);
                if (filename == null || !filename.startsWith("u") || photos.belongsTo((String) photo[1], userId)) {
                    jdbc.update("UPDATE dogs SET profile_image = NULL WHERE id = ?", photo[0]);
                }
            }
            jdbc.update("UPDATE dogs SET user_id = ? WHERE user_id = ? AND household_id = ?", guardian, userId, householdId);
            jdbc.update("UPDATE households SET invite_code_expires_at = NULL WHERE id = ?", householdId);
        }
        var dogPhotos = jdbc.query("""
                SELECT id, profile_image FROM dogs
                WHERE regexp_replace(profile_image, '^.*/', '') LIKE ? ESCAPE '!'
                """, (rs, row) -> new Object[]{rs.getLong(1), rs.getString(2)}, "u" + userId + "!_%");
        for (Object[] photo : dogPhotos) {
            String url = (String) photo[1];
            if (photos.belongsTo(url, userId)) {
                references.add(url);
                jdbc.update("UPDATE dogs SET profile_image = NULL WHERE id = ?", photo[0]);
            }
        }
        jdbc.update("""
                DELETE FROM walk_ping_logs WHERE session_a_id IN (SELECT id FROM walk_sessions WHERE user_id = ?)
                    OR session_b_id IN (SELECT id FROM walk_sessions WHERE user_id = ?)
                """, userId, userId);
        // 초기 Hibernate 스키마의 연결 테이블에는 CASCADE가 없는 경우도 있다.
        jdbc.update("DELETE FROM walk_locations WHERE walk_session_id IN (SELECT id FROM walk_sessions WHERE user_id = ?)", userId);
        jdbc.update("""
                DELETE FROM walk_session_dogs WHERE session_id IN (SELECT id FROM walk_sessions WHERE user_id = ?)
                    OR dog_id IN (SELECT id FROM dogs WHERE user_id = ?)
                """, userId, userId);
        jdbc.update("DELETE FROM dog_favorites WHERE user_id = ? OR dog_id IN (SELECT id FROM dogs WHERE user_id = ?)", userId, userId);
        jdbc.update("DELETE FROM dog_warnings WHERE dog_id IN (SELECT id FROM dogs WHERE user_id = ?)", userId);
        jdbc.update("DELETE FROM household_members WHERE user_id = ?", userId);
        jdbc.update("""
                DELETE FROM community_post_images WHERE post_id IN (SELECT id FROM community_posts WHERE user_id = ?)
                """, userId);
        jdbc.update("""
                UPDATE community_posts SET user_id = NULL, contact_info = NULL,
                    lat = NULL, lng = NULL, last_seen_area = NULL, last_seen_at = NULL,
                    status = CASE WHEN type IN ('LOST', 'FOUND', 'ADOPTION') THEN 'RESOLVED' ELSE status END
                WHERE user_id = ?
                """, userId);
        // 집계 중 새 답변·방문이 끼어들지 않게 삭제할 기록의 부모 행을 잠근다.
        jdbc.queryForList("SELECT id FROM walk_sessions WHERE user_id = ? ORDER BY id FOR UPDATE", Long.class, userId);
        jdbc.queryForList("SELECT id FROM dogs WHERE user_id = ? ORDER BY id FOR UPDATE", Long.class, userId);
        jdbc.update("""
                WITH removed_visits AS (
                    DELETE FROM marking_spot_visits v
                    WHERE v.user_id = ?
                        OR v.session_id IN (SELECT id FROM walk_sessions WHERE user_id = ?)
                        OR v.dog_id IN (SELECT id FROM dogs WHERE user_id = ?)
                    RETURNING 1
                ), removed_answers AS (
                    DELETE FROM marking_candidate_feedback
                    WHERE session_id IN (SELECT id FROM walk_sessions WHERE user_id = ?)
                    RETURNING marked
                )
                INSERT INTO anonymous_marking_totals(singleton, visit_records, marked_answers, unmarked_answers)
                SELECT TRUE, (SELECT count(*) FROM removed_visits),
                    (SELECT count(*) FROM removed_answers WHERE marked),
                    (SELECT count(*) FROM removed_answers WHERE NOT marked)
                ON CONFLICT (singleton) DO UPDATE SET
                    visit_records = anonymous_marking_totals.visit_records + EXCLUDED.visit_records,
                    marked_answers = anonymous_marking_totals.marked_answers + EXCLUDED.marked_answers,
                    unmarked_answers = anonymous_marking_totals.unmarked_answers + EXCLUDED.unmarked_answers
                """, userId, userId, userId, userId);
        jdbc.update("DELETE FROM users WHERE id = ?", userId);
        if (householdId != null && members.size() == 1) {
            jdbc.update("UPDATE dogs SET household_id = NULL WHERE household_id = ?", householdId);
            jdbc.update("DELETE FROM households WHERE id = ?", householdId);
        }
        for (Long spotId : spots) {
            // 다른 보호자의 방문은 보존하고, 아무도 남지 않은 위치만 제거한다.
            jdbc.update("""
                    DELETE FROM marking_spots WHERE id = ?
                        AND NOT EXISTS (SELECT 1 FROM marking_spot_visits WHERE spot_id = ?)
                    """, spotId, spotId);
            jdbc.update("""
                    UPDATE marking_spots SET visit_count = (SELECT count(*) FROM marking_spot_visits WHERE spot_id = ?),
                        last_visited_at = (SELECT max(visited_at) FROM marking_spot_visits WHERE spot_id = ?) WHERE id = ?
                    """, spotId, spotId, spotId);
        }
        imageFiles.addAll(photos.candidates(userId, references));
        photos.queueFiles(userId, imageFiles);
    }
}
