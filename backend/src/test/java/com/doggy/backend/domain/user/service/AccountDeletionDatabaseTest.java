package com.doggy.backend.domain.user.service;

import com.doggy.backend.domain.user.dto.DeleteAccountRequest;
import com.doggy.backend.domain.community.service.CommunityService;
import com.doggy.backend.domain.community.entity.CommunityPost.PostType;
import com.doggy.backend.domain.community.entity.CommunityPost.PostStatus;
import com.doggy.backend.global.image.ImageStorageService;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.domain.user.repository.UserAuthRepository;
import com.doggy.backend.global.config.QueryDslConfig;
import com.doggy.backend.global.exception.BusinessException;
import com.doggy.backend.global.image.AccountImageDeletionService;
import com.doggy.backend.global.image.ImageStorageProperties;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.*;

@DataJpaTest(properties = "spring.jpa.hibernate.ddl-auto=validate")
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Import({AccountDeletionService.class, AccountErasureJournal.class, AccountImageDeletionService.class, CommunityService.class, QueryDslConfig.class,
        AccountDeletionDatabaseTest.Config.class})
@Transactional(propagation = Propagation.NOT_SUPPORTED)
@EnabledIfEnvironmentVariable(named = "DOGGY_AUTH_TEST_DB_URL",
        matches = "jdbc:postgresql://(localhost|127\\.0\\.0\\.1):[0-9]+/doggy_auth_tx_test")
class AccountDeletionDatabaseTest {
    @TempDir static Path uploads;
    @Autowired UserRepository users;
    @Autowired UserAuthRepository auths;
    @Autowired JdbcTemplate jdbc;
    @Autowired AccountDeletionService service;
    @Autowired AccountErasureJournal journal;
    @Autowired AccountImageDeletionService photos;
    @Autowired ImageStorageProperties images;
    @Autowired PasswordEncoder encoder;
    @Autowired CommunityService community;
    @MockitoBean ImageStorageService imageStorage;
    @MockitoBean AccountErasureJournalClient journalClient;
    @MockitoBean com.doggy.backend.global.security.oauth2.OAuthUnlinkService social;

    @TestConfiguration
    static class Config {
        @Bean com.fasterxml.jackson.databind.ObjectMapper objectMapper() { return new com.fasterxml.jackson.databind.ObjectMapper(); }
        @Bean ImageStorageProperties images() {
            var properties = new ImageStorageProperties();
            properties.getUpload().setDir(uploads.toString());
            properties.setPublicBaseUrl("https://local.example.com");
            return properties;
        }
        @Bean PasswordEncoder encoder() { return new BCryptPasswordEncoder(); }
    }

    @DynamicPropertySource
    static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", () -> System.getenv("DOGGY_AUTH_TEST_DB_URL"));
        registry.add("spring.datasource.username", () -> "doggy");
        registry.add("spring.datasource.password", () -> "doggy");
        registry.add("image.upload.dir", () -> uploads.toString());
        registry.add("image.public-base-url", () -> "https://local.example.com");
    }

    private User user(boolean local) {
        var user = users.save(User.builder().nickname("delete-test").phone("01012345678")
                .address("테스트 주소").birthDate(LocalDate.of(1995, 1, 1)).build());
        auths.save(UserAuth.builder().user(user).authType(local ? UserAuth.AuthType.LOCAL : UserAuth.AuthType.GOOGLE)
                .email(UUID.randomUUID() + "@example.com")
                .passwordHash(local ? encoder.encode("password123") : null)
                .providerId(local ? null : UUID.randomUUID().toString()).build());
        return user;
    }

    private String image(long userId) throws Exception {
        String name = "u" + userId + "_" + UUID.randomUUID() + ".jpg";
        Files.writeString(uploads.resolve(name), "test image");
        return images.publicUrl(name);
    }

    private long walk(User user) {
        return jdbc.queryForObject("""
                INSERT INTO walk_sessions(user_id, started_at, ended_at, status)
                VALUES (?, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 'COMPLETED') RETURNING id
                """, Long.class, user.getId());
    }

    private long count(String table, String column, long id) {
        return jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE " + column + " = ?", Long.class, id);
    }

    private List<Long> anonymousCounts() {
        return jdbc.queryForObject("SELECT visit_records, marked_answers, unmarked_answers FROM anonymous_marking_totals",
                (rs, row) -> List.of(rs.getLong(1), rs.getLong(2), rs.getLong(3)));
    }

    @Test
    void removesPersonalDataAndPhotosButPreservesDetachedPostsAndOtherAccounts() throws Exception {
        var user = user(true);
        var other = user(false);
        String avatar = image(user.getId());
        String orphan = image(user.getId());
        String postImage = image(user.getId());
        String otherImage = image(other.getId());
        jdbc.update("UPDATE users SET profile_image = ?, fcm_token = ? WHERE id = ?", avatar, "delete-test-token", user.getId());
        jdbc.update("UPDATE users SET profile_image = ? WHERE id = ?", otherImage, other.getId());
        long session = walk(user);
        long otherSession = walk(other);
        jdbc.update("INSERT INTO walk_points(session_id, recorded_at, lat, lng) VALUES (?, CURRENT_TIMESTAMP, 37, 127)", session);
        jdbc.update("INSERT INTO walk_ping_logs(session_a_id, session_b_id) VALUES (?, ?)", session, otherSession);
        long post = jdbc.queryForObject("""
                INSERT INTO community_posts(user_id, type, title, content, contact_info)
                VALUES (?, 'LOST', 'delete', 'private', '01012345678') RETURNING id
                """, Long.class, user.getId());
        long otherPost = jdbc.queryForObject("""
                INSERT INTO community_posts(user_id, type, title, content, related_post_id)
                VALUES (?, 'FOUND', 'keep', 'keep', ?) RETURNING id
                """, Long.class, other.getId(), post);
        jdbc.update("INSERT INTO community_post_images(post_id, display_order, image_url) VALUES (?, 0, ?)", post, postImage);
        jdbc.update("INSERT INTO user_consents(user_id, document_key, version) VALUES (?, 'TERMS', 'test')", user.getId());
        for (int device = 0; device < 2; device++) {
            jdbc.update("""
                    INSERT INTO refresh_tokens(user_id, token_id, token_hash, expires_at)
                    VALUES (?, ?, ?, CURRENT_TIMESTAMP + INTERVAL '1 day')
                    """, user.getId(), UUID.randomUUID().toString(), UUID.randomUUID().toString().replace("-", "").repeat(2));
        }

        service.delete(user.getId(), new DeleteAccountRequest("탈퇴", "password123"));

        assertThat(users.findById(user.getId())).isEmpty();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE fcm_token = 'delete-test-token'", Long.class)).isZero();
        for (String table : new String[]{"user_auth", "refresh_tokens", "user_consents", "community_posts", "walk_sessions"}) {
            assertThat(count(table, "user_id", user.getId())).as(table).isZero();
        }
        assertThat(count("walk_points", "session_id", session)).isZero();
        assertThat(count("community_post_images", "post_id", post)).isZero();
        var retained = community.getPost(post);
        assertThat(retained.userId()).isNull();
        assertThat(retained.nickname()).isEqualTo("탈퇴한 사용자");
        assertThat(retained.profileImage()).isNull();
        assertThat(retained.title()).isEqualTo("delete");
        assertThat(retained.content()).isEqualTo("private");
        assertThat(retained.contactInfo()).isNull();
        assertThat(retained.imageUrls()).isEmpty();
        assertThat(retained.status()).isEqualTo(PostStatus.RESOLVED);
        assertThat(community.getPosts(PostType.LOST, 0, 100)).anyMatch(summary -> summary.id() == post
                && summary.userId() == null && "탈퇴한 사용자".equals(summary.nickname()));
        assertThat(community.getSightings(post)).anyMatch(sighting -> sighting.id() == otherPost);
        assertThatThrownBy(() -> community.delete(other.getId(), post)).isInstanceOf(BusinessException.class);
        assertThatThrownBy(() -> community.resolve(other.getId(), post)).isInstanceOf(BusinessException.class);
        assertThat(count("walk_ping_logs", "session_a_id", session)).isZero();
        for (String url : new String[]{avatar, orphan, postImage}) {
            assertThat(Files.exists(uploads.resolve(photos.localFilename(url)))).isFalse();
        }
        assertThat(users.existsById(other.getId())).isTrue();
        assertThat(count("walk_sessions", "id", otherSession)).isEqualTo(1);
        assertThat(count("community_posts", "id", otherPost)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT related_post_id FROM community_posts WHERE id = ?", Long.class, otherPost)).isEqualTo(post);
        assertThat(Files.exists(uploads.resolve(photos.localFilename(otherImage)))).isTrue();
    }

    @Test
    void retainsReviewsAndSightingsWhileClosingDogPostsAndRemovingStructuredPersonalFields() {
        var author = user(false);
        long lost = jdbc.queryForObject("INSERT INTO community_posts(user_id, type, title, content) VALUES (?, 'LOST', 'lost', 'keep') RETURNING id",
                Long.class, author.getId());
        var postIds = new java.util.ArrayList<Long>();
        for (var type : PostType.values()) {
            long post = jdbc.queryForObject("""
                    INSERT INTO community_posts(user_id, type, title, content, contact_info, lat, lng, last_seen_area, last_seen_at, related_post_id)
                    VALUES (?, ?, 'kept title', 'kept body', '01012345678', 37, 127, 'private address', CURRENT_TIMESTAMP, ?) RETURNING id
                    """, Long.class, author.getId(), type.name(), type == PostType.FOUND ? lost : null);
            postIds.add(post);
        }

        service.delete(author.getId(), new DeleteAccountRequest("탈퇴", null));

        var posts = community.getPosts(null, 0, 100).stream().filter(post -> postIds.contains(post.id())).toList();
        assertThat(posts).hasSize(PostType.values().length);
        for (var post : posts) {
            var detail = community.getPost(post.id());
            assertThat(detail.userId()).isNull();
            assertThat(detail.content()).isEqualTo("kept body");
            assertThat(detail.contactInfo()).isNull();
            assertThat(detail.lat()).isNull();
            assertThat(detail.lng()).isNull();
            assertThat(detail.lastSeenArea()).isNull();
            assertThat(detail.lastSeenAt()).isNull();
            assertThat(detail.status()).isEqualTo(post.type() == PostType.FOOD_REVIEW || post.type() == PostType.SUPPLY_REVIEW
                    ? PostStatus.OPEN : PostStatus.RESOLVED);
        }
        assertThat(community.getSightings(lost)).anyMatch(post -> post.userId() == null && "kept body".equals(post.content()));
    }

    @Test
    @Transactional
    void deletesLegacyJunctionsWithoutDatabaseCascades() {
        // 기존 Hibernate DB의 NO ACTION 제약을 재현하며 DDL도 테스트 후 롤백한다.
        for (String table : new String[]{"household_members", "dog_favorites", "dog_warnings", "walk_locations", "walk_session_dogs"}) {
            var constraints = jdbc.query("SELECT conname, pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid = ?::regclass AND contype = 'f'",
                    (rs, row) -> new String[]{rs.getString(1), rs.getString(2)}, table);
            for (var constraint : constraints) {
                jdbc.execute("ALTER TABLE " + table + " DROP CONSTRAINT \"" + constraint[0] + "\"");
                jdbc.execute("ALTER TABLE " + table + " ADD CONSTRAINT \"" + constraint[0] + "\" "
                        + constraint[1].replace("ON DELETE CASCADE", "ON DELETE NO ACTION"));
            }
        }
        var user = user(false);
        long family = jdbc.queryForObject("INSERT INTO households(name, invite_code) VALUES ('legacy', ?) RETURNING id",
                Long.class, UUID.randomUUID().toString().substring(0, 20));
        jdbc.update("INSERT INTO household_members(household_id, user_id, role) VALUES (?, ?, 'OWNER')", family, user.getId());
        long dog = jdbc.queryForObject("INSERT INTO dogs(user_id, household_id, name) VALUES (?, ?, 'legacy') RETURNING id",
                Long.class, user.getId(), family);
        long session = walk(user);
        jdbc.update("INSERT INTO walk_session_dogs(session_id, dog_id) VALUES (?, ?)", session, dog);
        jdbc.update("INSERT INTO walk_locations(walk_session_id, lat, lng) VALUES (?, 37, 127)", session);
        jdbc.update("INSERT INTO dog_favorites(user_id, dog_id) VALUES (?, ?)", user.getId(), dog);
        jdbc.update("INSERT INTO dog_warnings(dog_id, warning) VALUES (?, 'TEST')", dog);

        service.delete(user.getId(), new DeleteAccountRequest("탈퇴", null));

        assertThat(count("users", "id", user.getId())).isZero();
        assertThat(count("dogs", "id", dog)).isZero();
        assertThat(count("households", "id", family)).isZero();
        assertThat(count("walk_locations", "walk_session_id", session)).isZero();
        assertThat(count("walk_session_dogs", "session_id", session)).isZero();
    }

    @Test
    @Transactional
    void migrationRepairsLegacyAuthDogWalkAndPreferenceConstraintsBeforeErasure() throws Exception {
        for (String table : new String[]{"user_auth", "dogs", "walk_sessions", "walk_points", "walk_route_likes", "walk_route_bookmarks", "walk_route_tags", "place_votes", "push_settings"}) {
            var constraints = jdbc.query("SELECT conname, pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid = ?::regclass AND contype = 'f'",
                    (rs, row) -> new String[]{rs.getString(1), rs.getString(2)}, table);
            for (var constraint : constraints) {
                jdbc.execute("ALTER TABLE " + table + " DROP CONSTRAINT \"" + constraint[0] + "\"");
                jdbc.execute("ALTER TABLE " + table + " ADD CONSTRAINT \"" + constraint[0] + "\" "
                        + constraint[1].replace("ON DELETE CASCADE", "ON DELETE NO ACTION").replace("ON DELETE SET NULL", "ON DELETE NO ACTION"));
            }
        }
        jdbc.execute(new org.springframework.core.io.ClassPathResource(
                "db/migration/V39__align_legacy_account_erasure_foreign_keys.sql")
                .getContentAsString(java.nio.charset.StandardCharsets.UTF_8));
        assertThat(jdbc.queryForObject("SELECT count(*) FROM pg_constraint WHERE contype = 'f' AND confrelid = 'users'::regclass AND confdeltype = 'a'", Long.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT confdeltype::text FROM pg_constraint WHERE conrelid = 'dogs'::regclass AND confrelid = 'households'::regclass", String.class)).isEqualTo("n");
        var user = user(false);
        long dog = jdbc.queryForObject("INSERT INTO dogs(user_id, name) VALUES (?, 'legacy-restore') RETURNING id", Long.class, user.getId());
        long session = walk(user);
        jdbc.update("INSERT INTO walk_points(session_id, lat, lng, recorded_at) VALUES (?, 37, 127, CURRENT_TIMESTAMP)", session);
        service.delete(user.getId(), new DeleteAccountRequest("탈퇴", null));
        assertThat(count("user_auth", "user_id", user.getId())).isZero();
        assertThat(count("dogs", "id", dog)).isZero();
        assertThat(count("walk_points", "session_id", session)).isZero();
    }

    @Test
    void wrongPasswordAndMissingConfirmationLeaveAccountAndPhotosUntouched() throws Exception {
        var user = user(true);
        String avatar = image(user.getId());
        jdbc.update("UPDATE users SET profile_image = ? WHERE id = ?", avatar, user.getId());
        assertThatThrownBy(() -> service.delete(user.getId(), new DeleteAccountRequest("탈퇴", "wrong")))
                .isInstanceOf(BusinessException.class).hasMessageContaining("비밀번호");
        assertThatThrownBy(() -> service.delete(user.getId(), new DeleteAccountRequest("", "password123")))
                .isInstanceOf(BusinessException.class);
        assertThat(users.existsById(user.getId())).isTrue();
        assertThat(Files.exists(uploads.resolve(photos.localFilename(avatar)))).isTrue();
    }

    @Test
    void ownerMustDelegateAndSharedDogsAndOtherMembersWalksSurvive() throws Exception {
        var owner = user(false);
        var member = user(false);
        long family = jdbc.queryForObject("INSERT INTO households(name, invite_code) VALUES ('delete-family', ?) RETURNING id",
                Long.class, UUID.randomUUID().toString().replace("-", "").substring(0, 20));
        jdbc.update("INSERT INTO household_members(household_id, user_id, role, joined_at) VALUES (?, ?, 'OWNER', CURRENT_TIMESTAMP)", family, owner.getId());
        jdbc.update("INSERT INTO household_members(household_id, user_id, role, joined_at) VALUES (?, ?, 'MEMBER', CURRENT_TIMESTAMP)", family, member.getId());
        String photo = image(owner.getId());
        long dog = jdbc.queryForObject("INSERT INTO dogs(user_id, household_id, name, profile_image) VALUES (?, ?, 'shared', ?) RETURNING id",
                Long.class, owner.getId(), family, photo);
        long sharedWalk = walk(member);
        jdbc.update("INSERT INTO walk_session_dogs(session_id, dog_id) VALUES (?, ?)", sharedWalk, dog);
        assertThatThrownBy(() -> service.delete(owner.getId(), new DeleteAccountRequest("탈퇴", null)))
                .isInstanceOf(BusinessException.class).hasMessageContaining("위임");
        assertThat(users.existsById(owner.getId())).isTrue();
        assertThat(Files.exists(uploads.resolve(photos.localFilename(photo)))).isTrue();

        jdbc.update("UPDATE household_members SET role = CASE WHEN user_id = ? THEN 'OWNER' ELSE 'MEMBER' END WHERE household_id = ?", member.getId(), family);
        service.delete(owner.getId(), new DeleteAccountRequest("탈퇴", null));
        assertThat(jdbc.queryForObject("SELECT user_id FROM dogs WHERE id = ?", Long.class, dog)).isEqualTo(member.getId());
        assertThat(jdbc.queryForObject("SELECT profile_image FROM dogs WHERE id = ?", String.class, dog)).isNull();
        assertThat(count("walk_session_dogs", "session_id", sharedWalk)).isEqualTo(1);
        assertThat(count("households", "id", family)).isEqualTo(1);
        assertThat(Files.exists(uploads.resolve(photos.localFilename(photo)))).isFalse();
    }

    @Test
    void withdrawingMemberErasesOwnRecordsButPreservesFamilyWalksPhotosAndMarkings() throws Exception {
        var owner = user(false);
        var member = user(false);
        long family = jdbc.queryForObject("INSERT INTO households(name, invite_code) VALUES ('protected-family', ?) RETURNING id",
                Long.class, UUID.randomUUID().toString().substring(0, 20));
        jdbc.update("INSERT INTO household_members(household_id, user_id, role) VALUES (?, ?, 'OWNER'), (?, ?, 'MEMBER')",
                family, owner.getId(), family, member.getId());
        String memberPhoto = image(member.getId());
        String familyPhoto = image(owner.getId());
        long dog = jdbc.queryForObject("INSERT INTO dogs(user_id, household_id, name, profile_image) VALUES (?, ?, 'shared', ?) RETURNING id",
                Long.class, member.getId(), family, memberPhoto);
        long secondDog = jdbc.queryForObject("INSERT INTO dogs(user_id, household_id, name, profile_image) VALUES (?, ?, 'shared-two', ?) RETURNING id",
                Long.class, member.getId(), family, familyPhoto);
        jdbc.update("INSERT INTO dog_warnings(dog_id, warning) VALUES (?, 'BARKING')", dog);
        jdbc.update("INSERT INTO dog_favorites(user_id, dog_id) VALUES (?, ?), (?, ?)", owner.getId(), dog, member.getId(), dog);
        long ownWalk = walk(member);
        long familyWalk = walk(owner);
        for (long session : new long[]{ownWalk, familyWalk}) {
            jdbc.update("UPDATE walk_sessions SET household_id = ?, is_archived = TRUE, trace_path_data = 'kept-trace' WHERE id = ?", family, session);
            jdbc.update("INSERT INTO walk_points(session_id, recorded_at, lat, lng) VALUES (?, CURRENT_TIMESTAMP, 37, 127)", session);
            jdbc.update("INSERT INTO walk_session_dogs(session_id, dog_id) VALUES (?, ?), (?, ?)", session, dog, session, secondDog);
            jdbc.update("""
                    INSERT INTO marking_candidate_feedback(session_id, candidate_key, detected_at, dwell_seconds, score, source, marked)
                    VALUES (?, '37:127', CURRENT_TIMESTAMP, 15, 5, 'GPS', TRUE)
                    """, session);
        }
        long sharedSpot = jdbc.queryForObject("INSERT INTO marking_spots(lat, lng, grid_key, visit_count) VALUES (37, 127, ?, 2) RETURNING id",
                Long.class, UUID.randomUUID().toString());
        long ownSpot = jdbc.queryForObject("INSERT INTO marking_spots(lat, lng, grid_key, visit_count) VALUES (37.001, 127, ?, 1) RETURNING id",
                Long.class, UUID.randomUUID().toString());
        var familyVisitTime = java.time.OffsetDateTime.parse("2026-12-01T01:00:00Z");
        jdbc.update("""
                INSERT INTO marking_spot_visits(spot_id, session_id, dog_id, user_id, visited_at)
                VALUES (?, ?, ?, ?, ?), (?, ?, ?, ?, ?), (?, ?, ?, ?, ?)
                """, sharedSpot, ownWalk, dog, member.getId(), familyVisitTime.plusDays(1),
                sharedSpot, familyWalk, dog, owner.getId(), familyVisitTime,
                ownSpot, ownWalk, dog, member.getId(), familyVisitTime.plusDays(1));
        long familyPost = jdbc.queryForObject("INSERT INTO community_posts(user_id, type, title, content) VALUES (?, 'FOUND', 'family-post', 'keep') RETURNING id",
                Long.class, owner.getId());
        jdbc.update("INSERT INTO community_post_images(post_id, display_order, image_url) VALUES (?, 0, ?)", familyPost, familyPhoto);
        jdbc.update("""
                INSERT INTO marking_candidate_feedback(session_id, candidate_key, detected_at, dwell_seconds, score, source, marked)
                VALUES (?, '37:128', CURRENT_TIMESTAMP, 30, 3, 'GPS', FALSE)
                """, ownWalk);
        var before = anonymousCounts();

        service.delete(member.getId(), new DeleteAccountRequest("탈퇴", null));

        assertThat(count("users", "id", member.getId())).isZero();
        assertThat(count("household_members", "user_id", member.getId())).isZero();
        assertThat(count("walk_sessions", "id", ownWalk)).isZero();
        assertThat(count("walk_points", "session_id", ownWalk)).isZero();
        assertThat(count("marking_candidate_feedback", "session_id", ownWalk)).isZero();
        assertThat(count("marking_spot_visits", "user_id", member.getId())).isZero();
        assertThat(count("dog_favorites", "user_id", member.getId())).isZero();
        assertThat(count("marking_spots", "id", ownSpot)).isZero();
        assertThat(Files.exists(uploads.resolve(photos.localFilename(memberPhoto)))).isFalse();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM dogs WHERE id IN (?, ?) AND user_id = ? AND household_id = ?",
                Long.class, dog, secondDog, owner.getId(), family)).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT profile_image FROM dogs WHERE id = ?", String.class, dog)).isNull();
        assertThat(jdbc.queryForObject("SELECT profile_image FROM dogs WHERE id = ?", String.class, secondDog)).isEqualTo(familyPhoto);
        assertThat(Files.exists(uploads.resolve(photos.localFilename(familyPhoto)))).isTrue();
        assertThat(count("dog_warnings", "dog_id", dog)).isEqualTo(1);
        assertThat(count("dog_favorites", "user_id", owner.getId())).isEqualTo(1);
        assertThat(count("walk_sessions", "id", familyWalk)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT trace_path_data FROM walk_sessions WHERE id = ? AND is_archived = TRUE", String.class, familyWalk)).isEqualTo("kept-trace");
        assertThat(count("walk_points", "session_id", familyWalk)).isEqualTo(1);
        assertThat(count("walk_session_dogs", "session_id", familyWalk)).isEqualTo(2);
        assertThat(count("marking_candidate_feedback", "session_id", familyWalk)).isEqualTo(1);
        assertThat(count("marking_spot_visits", "session_id", familyWalk)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT visit_count FROM marking_spots WHERE id = ?", Integer.class, sharedSpot)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT last_visited_at FROM marking_spots WHERE id = ?", java.time.OffsetDateTime.class, sharedSpot)).isEqualTo(familyVisitTime);
        assertThat(count("community_post_images", "post_id", familyPost)).isEqualTo(1);
        assertThat(count("household_members", "household_id", family)).isEqualTo(1);
        assertThat(anonymousCounts()).containsExactly(before.get(0) + 2, before.get(1) + 1, before.get(2) + 1);
        assertThatThrownBy(() -> service.delete(member.getId(), new DeleteAccountRequest("탈퇴", null)))
                .isInstanceOf(BusinessException.class);
        assertThat(anonymousCounts()).containsExactly(before.get(0) + 2, before.get(1) + 1, before.get(2) + 1);
    }

    @Test
    void photoFailureIsDurableAndHiddenUntilRetrySucceeds() throws Exception {
        var user = user(false);
        String name = "u" + user.getId() + "_" + UUID.randomUUID() + ".jpg";
        Path failedPhoto = Files.createDirectory(uploads.resolve(name));
        Files.writeString(failedPhoto.resolve("busy"), "simulate deletion failure");
        jdbc.update("UPDATE users SET profile_image = ? WHERE id = ?", images.publicUrl(name), user.getId());
        service.delete(user.getId(), new DeleteAccountRequest("탈퇴", null));
        assertThat(users.existsById(user.getId())).isFalse();
        assertThat(photos.isPending(name)).isTrue();
        Files.delete(failedPhoto.resolve("busy"));
        Files.delete(failedPhoto);
        photos.retryPending();
        assertThat(photos.isPending(name)).isFalse();
    }

    @Test
    void databaseRollbackNeverDeletesPhotoFiles() throws Exception {
        var user = user(false);
        long session = walk(user);
        jdbc.update("""
                INSERT INTO marking_candidate_feedback(session_id, candidate_key, detected_at, dwell_seconds, score, source, marked)
                VALUES (?, '37:127', CURRENT_TIMESTAMP, 15, 5, 'GPS', TRUE)
                """, session);
        var before = anonymousCounts();
        String photo = image(user.getId());
        jdbc.update("UPDATE users SET profile_image = ? WHERE id = ?", photo, user.getId());
        long post = jdbc.queryForObject("INSERT INTO community_posts(user_id, type, title, content, contact_info) VALUES (?, 'LOST', 'rollback', 'keep', 'contact') RETURNING id",
                Long.class, user.getId());
        jdbc.update("INSERT INTO community_post_images(post_id, display_order, image_url) VALUES (?, 0, ?)", post, photo);
        Path invalidDirectory = uploads.resolve("not-a-directory");
        Files.writeString(invalidDirectory, "force file listing failure");
        try {
            images.getUpload().setDir(invalidDirectory.toString());
            assertThatThrownBy(() -> service.delete(user.getId(), new DeleteAccountRequest("탈퇴", null)))
                    .isInstanceOf(IllegalStateException.class);
        } finally {
            images.getUpload().setDir(uploads.toString());
        }
        assertThat(users.existsById(user.getId())).isTrue();
        assertThat(count("user_auth", "user_id", user.getId())).isEqualTo(1);
        assertThat(Files.exists(uploads.resolve(photos.localFilename(photo)))).isTrue();
        assertThat(photos.isPending(photos.localFilename(photo))).isFalse();
        assertThat(count("marking_candidate_feedback", "session_id", session)).isEqualTo(1);
        assertThat(anonymousCounts()).isEqualTo(before);
        assertThat(community.getPost(post).userId()).isEqualTo(user.getId());
        assertThat(community.getPost(post).contactInfo()).isEqualTo("contact");
        assertThat(community.getPost(post).status()).isEqualTo(PostStatus.OPEN);
        assertThat(community.getPost(post).imageUrls()).containsExactly(photo);
    }

    @Test
    void externalJournalFailureLeavesAccountAndPhotosUntouched() throws Exception {
        var user = user(false);
        String photo = image(user.getId());
        jdbc.update("UPDATE users SET profile_image = ? WHERE id = ?", photo, user.getId());
        org.mockito.Mockito.doThrow(new IllegalStateException("storage unavailable")).when(journalClient)
                .send(org.mockito.ArgumentMatchers.eq("prepare"), org.mockito.ArgumentMatchers.any());
        assertThatThrownBy(() -> service.delete(user.getId(), new DeleteAccountRequest("탈퇴", null)))
                .isInstanceOf(IllegalStateException.class);
        assertThat(users.existsById(user.getId())).isTrue();
        assertThat(Files.exists(uploads.resolve(photos.localFilename(photo)))).isTrue();
        org.mockito.Mockito.verify(journalClient).send(org.mockito.ArgumentMatchers.eq("cancel"), org.mockito.ArgumentMatchers.any());
    }

    @Test
    void unconfirmedCommitIsDurableAndRetried() {
        var user = user(false);
        org.mockito.Mockito.doThrow(new IllegalStateException("temporary failure")).when(journalClient)
                .send(org.mockito.ArgumentMatchers.eq("commit"), org.mockito.ArgumentMatchers.any());
        service.delete(user.getId(), new DeleteAccountRequest("탈퇴", null));
        assertThat(users.existsById(user.getId())).isFalse();
        var captor = org.mockito.ArgumentCaptor.forClass(AccountErasureRecord.class);
        org.mockito.Mockito.verify(journalClient).send(org.mockito.ArgumentMatchers.eq("prepare"), captor.capture());
        String event = captor.getValue().eventId();
        assertThat(jdbc.queryForObject("SELECT confirmed_at IS NULL FROM account_erasure_events WHERE event_id = ?::uuid", Boolean.class, event)).isTrue();
        org.mockito.Mockito.reset(journalClient);
        journal.retryPending();
        assertThat(jdbc.queryForObject("SELECT confirmed_at IS NOT NULL FROM account_erasure_events WHERE event_id = ?::uuid", Boolean.class, event)).isTrue();
    }

    @Test
    void replayErasesRestoredAccountPhotoAndIsIdempotentWithoutNewJournalEvents() throws Exception {
        var user = user(false);
        String photo = image(user.getId());
        String name = photos.localFilename(photo);
        jdbc.update("UPDATE users SET profile_image = ? WHERE id = ?", photo, user.getId());
        String snapshot = jdbc.queryForObject("SELECT row_to_json(u)::text FROM users u WHERE id = ?", String.class, user.getId());
        long post = jdbc.queryForObject("INSERT INTO community_posts(user_id, type, title, content) VALUES (?, 'FOOD_REVIEW', 'restore-test', 'preserve') RETURNING id", Long.class, user.getId());
        service.delete(user.getId(), new DeleteAccountRequest("탈퇴", null));
        var captor = org.mockito.ArgumentCaptor.forClass(AccountErasureRecord.class);
        org.mockito.Mockito.verify(journalClient).send(org.mockito.ArgumentMatchers.eq("prepare"), captor.capture());
        AccountErasureRecord record = captor.getValue();
        jdbc.update("INSERT INTO users SELECT * FROM json_populate_record(NULL::users, ?::json)", snapshot);
        jdbc.update("UPDATE community_posts SET user_id = ? WHERE id = ?", user.getId(), post);
        Files.writeString(uploads.resolve(name), "restored photo");
        org.mockito.Mockito.clearInvocations(journalClient);
        org.springframework.test.util.ReflectionTestUtils.setField(service, "restoring", true);
        try {
            service.deleteRestoredAccount(record);
            var totals = anonymousCounts();
            service.deleteRestoredAccount(record);
            assertThat(anonymousCounts()).isEqualTo(totals);
        } finally {
            org.springframework.test.util.ReflectionTestUtils.setField(service, "restoring", false);
        }
        assertThat(users.existsById(user.getId())).isFalse();
        assertThat(Files.exists(uploads.resolve(name))).isFalse();
        assertThat(community.getPost(post).userId()).isNull();
        assertThat(community.getPost(post).content()).isEqualTo("preserve");
        org.mockito.Mockito.verifyNoInteractions(journalClient);
    }

    @Test
    void replayRestoresDelegationBeforePreservingSharedDogAndFamilyWalk() throws Exception {
        var owner = user(false);
        var successor = user(false);
        long family = jdbc.queryForObject("INSERT INTO households(name, invite_code) VALUES ('replay-family', ?) RETURNING id", Long.class, UUID.randomUUID().toString().replace("-", "").substring(0, 20));
        jdbc.update("INSERT INTO household_members(household_id, user_id, role, joined_at) VALUES (?, ?, 'OWNER', CURRENT_TIMESTAMP), (?, ?, 'MEMBER', CURRENT_TIMESTAMP)", family, owner.getId(), family, successor.getId());
        String snapshot = jdbc.queryForObject("SELECT row_to_json(u)::text FROM users u WHERE id = ?", String.class, owner.getId());
        long dog = jdbc.queryForObject("INSERT INTO dogs(user_id, household_id, name) VALUES (?, ?, 'shared-replay') RETURNING id", Long.class, owner.getId(), family);
        long sharedWalk = walk(successor);
        jdbc.update("INSERT INTO walk_session_dogs(session_id, dog_id) VALUES (?, ?)", sharedWalk, dog);
        jdbc.update("UPDATE household_members SET role = CASE WHEN user_id = ? THEN 'OWNER' ELSE 'MEMBER' END WHERE household_id = ?", successor.getId(), family);
        service.delete(owner.getId(), new DeleteAccountRequest("탈퇴", null));
        var captor = org.mockito.ArgumentCaptor.forClass(AccountErasureRecord.class);
        org.mockito.Mockito.verify(journalClient).send(org.mockito.ArgumentMatchers.eq("prepare"), captor.capture());
        jdbc.update("INSERT INTO users SELECT * FROM json_populate_record(NULL::users, ?::json)", snapshot);
        jdbc.update("UPDATE household_members SET role = 'MEMBER' WHERE user_id = ?", successor.getId());
        jdbc.update("INSERT INTO household_members(household_id, user_id, role, joined_at) VALUES (?, ?, 'OWNER', CURRENT_TIMESTAMP)", family, owner.getId());
        jdbc.update("UPDATE dogs SET user_id = ? WHERE id = ?", owner.getId(), dog);
        org.springframework.test.util.ReflectionTestUtils.setField(service, "restoring", true);
        try {
            service.deleteRestoredAccount(captor.getValue());
        } finally {
            org.springframework.test.util.ReflectionTestUtils.setField(service, "restoring", false);
        }
        assertThat(users.existsById(owner.getId())).isFalse();
        assertThat(jdbc.queryForObject("SELECT user_id FROM dogs WHERE id = ?", Long.class, dog)).isEqualTo(successor.getId());
        assertThat(jdbc.queryForObject("SELECT role FROM household_members WHERE user_id = ?", String.class, successor.getId())).isEqualTo("OWNER");
        assertThat(count("walk_session_dogs", "session_id", sharedWalk)).isEqualTo(1);
    }

    @Test
    void replayRejectsDisabledModeOrReusedIdentity() {
        var user = user(false);
        var record = new AccountErasureRecord(UUID.randomUUID().toString(), user.getId(), journal.createdMicros(user.getId()) + 1,
                java.time.Instant.now().toString(), null, null, null, List.of());
        assertThatThrownBy(() -> service.deleteRestoredAccount(record)).isInstanceOf(IllegalStateException.class);
        org.springframework.test.util.ReflectionTestUtils.setField(service, "restoring", true);
        try {
            assertThatThrownBy(() -> service.deleteRestoredAccount(record)).isInstanceOf(IllegalStateException.class);
        } finally {
            org.springframework.test.util.ReflectionTestUtils.setField(service, "restoring", false);
        }
        assertThat(users.existsById(user.getId())).isTrue();
    }

    @Test
    void anonymousTotalsHaveNoIdentityLocationOrTimeDimensions() {
        assertThat(jdbc.queryForList("""
                SELECT column_name FROM information_schema.columns
                WHERE table_schema = 'public' AND table_name = 'anonymous_marking_totals'
                ORDER BY ordinal_position
                """, String.class)).containsExactly("singleton", "visit_records", "marked_answers", "unmarked_answers");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM anonymous_marking_totals", Long.class)).isEqualTo(1);
    }

    @Test
    void legacyPhotoReferencedByAnotherAccountIsKeptUntilLastReferenceIsDeleted() throws Exception {
        var first = user(false);
        var second = user(false);
        String name = UUID.randomUUID() + ".jpg";
        Files.writeString(uploads.resolve(name), "shared legacy image");
        jdbc.update("UPDATE users SET profile_image = ? WHERE id IN (?, ?)", images.publicUrl(name), first.getId(), second.getId());
        service.delete(first.getId(), new DeleteAccountRequest("탈퇴", null));
        assertThat(Files.exists(uploads.resolve(name))).isTrue();
        service.delete(second.getId(), new DeleteAccountRequest("탈퇴", null));
        assertThat(Files.exists(uploads.resolve(name))).isFalse();
    }
}
