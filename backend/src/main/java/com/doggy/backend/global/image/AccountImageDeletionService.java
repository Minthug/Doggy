package com.doggy.backend.global.image;

import lombok.extern.slf4j.Slf4j;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.event.TransactionalEventListener;
import org.springframework.transaction.support.TransactionTemplate;

import java.io.IOException;
import java.net.URI;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.util.Collection;
import java.util.HashSet;
import java.util.Set;
import java.util.regex.Pattern;

@Service
@Slf4j
public class AccountImageDeletionService {
    private static final Pattern FILENAME = Pattern.compile(
            "(?:u[0-9]+_)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.(jpg|png|webp)");
    private final JdbcTemplate jdbc;
    private final ImageStorageProperties properties;
    private final ApplicationEventPublisher events;
    private final TransactionTemplate transaction;

    public AccountImageDeletionService(JdbcTemplate jdbc, ImageStorageProperties properties,
                                       ApplicationEventPublisher events, PlatformTransactionManager manager) {
        this.jdbc = jdbc;
        this.properties = properties;
        this.events = events;
        this.transaction = new TransactionTemplate(manager);
        this.transaction.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    public record PhotosQueued() {}

    public String localFilename(String url) {
        if (url == null) return null;
        try {
            String path = URI.create(url).getPath();
            String prefix = properties.getPublicPath() + "/";
            if (path == null || !path.startsWith(prefix)) return null;
            String filename = path.substring(prefix.length());
            return FILENAME.matcher(filename).matches() ? filename : null;
        } catch (IllegalArgumentException e) {
            return null;
        }
    }

    public boolean belongsTo(String url, Long userId) {
        String filename = localFilename(url);
        return filename != null && filename.startsWith("u" + userId + "_");
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public void queue(Long userId, Collection<String> deletedReferences) {
        queueFiles(userId, candidates(userId, deletedReferences));
    }

    public Set<String> candidates(Long userId, Collection<String> deletedReferences) {
        Set<String> candidates = new HashSet<>();
        for (String url : deletedReferences) {
            String filename = localFilename(url);
            if (filename != null && (!filename.startsWith("u") || filename.startsWith("u" + userId + "_"))) {
                candidates.add(filename);
            }
        }
        // 미첨부 업로드도 포함한다. 업로드와 탈퇴는 같은 사용자 행 잠금으로 직렬화한다.
        try (var files = Files.list(properties.uploadPath())) {
            files.map(path -> path.getFileName().toString())
                    .filter(name -> name.startsWith("u" + userId + "_") && FILENAME.matcher(name).matches())
                    .forEach(candidates::add);
        } catch (IOException e) {
            throw new IllegalStateException("탈퇴 사진 목록을 확인하지 못했습니다", e);
        }
        return candidates;
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public void queueFiles(Long userId, Collection<String> filenames) {
        Set<String> candidates = new HashSet<>(filenames);
        if (candidates.stream().anyMatch(name -> !FILENAME.matcher(name).matches()
                || (name.startsWith("u") && !name.startsWith("u" + userId + "_")))) {
            throw new IllegalArgumentException("Invalid erasure photo filename");
        }
        if (candidates.isEmpty()) return;
        Set<String> shared = referenced(candidates);
        var rows = candidates.stream().filter(name -> !shared.contains(name))
                .map(name -> new Object[]{name}).toList();
        if (rows.isEmpty()) return;
        jdbc.batchUpdate("INSERT INTO pending_image_deletions(filename) VALUES (?) ON CONFLICT DO NOTHING", rows);
        events.publishEvent(new PhotosQueued());
    }

    private Set<String> referenced(Set<String> filenames) {
        return new HashSet<>(jdbc.query(connection -> {
            var statement = connection.prepareStatement("""
                    SELECT DISTINCT regexp_replace(regexp_replace(image_url, '[?#].*$', ''), '^.*/', '')
                    FROM (
                        SELECT profile_image AS image_url FROM users
                        UNION ALL SELECT profile_image FROM dogs
                        UNION ALL SELECT image_url FROM community_post_images
                    ) images
                    WHERE regexp_replace(regexp_replace(image_url, '[?#].*$', ''), '^.*/', '') = ANY (?)
                    """);
            statement.setArray(1, connection.createArrayOf("text", filenames.toArray(String[]::new)));
            return statement;
        }, (rs, row) -> rs.getString(1)));
    }

    public boolean isPending(String filename) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS(SELECT 1 FROM pending_image_deletions WHERE filename = ?)", Boolean.class, filename));
    }

    @TransactionalEventListener
    public void afterCommit(PhotosQueued event) {
        retryPending();
    }

    @Scheduled(fixedDelay = 60_000)
    public void retryPending() {
        try {
            transaction.executeWithoutResult(status -> {
                var names = jdbc.queryForList("""
                        SELECT filename FROM pending_image_deletions
                        ORDER BY created_at, filename LIMIT 100 FOR UPDATE SKIP LOCKED
                        """, String.class);
                for (String filename : names) {
                    try {
                        if (!FILENAME.matcher(filename).matches()) throw new IOException("Invalid filename");
                        var target = properties.uploadPath().resolve(filename);
                        if (Files.isDirectory(target, LinkOption.NOFOLLOW_LINKS)) throw new IOException("Not a photo file");
                        Files.deleteIfExists(target);
                        jdbc.update("DELETE FROM pending_image_deletions WHERE filename = ?", filename);
                    } catch (IOException e) {
                        log.warn("탈퇴 사진 삭제 재시도 대기: {}", filename);
                    }
                }
            });
        } catch (RuntimeException e) {
            log.error("탈퇴 사진 정리 작업 실패: {}", e.getClass().getSimpleName());
        }
    }
}
