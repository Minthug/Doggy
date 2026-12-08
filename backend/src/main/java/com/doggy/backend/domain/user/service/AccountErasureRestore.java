package com.doggy.backend.domain.user.service;

import com.doggy.backend.domain.walk.service.RouteCompressionScheduler;
import com.doggy.backend.global.image.AccountImageDeletionService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

import java.nio.file.Path;

@Component
@ConditionalOnProperty(name = "doggy.restore.erasure", havingValue = "true")
public class AccountErasureRestore implements CommandLineRunner {
    private final AccountDeletionService deletion;
    private final AccountImageDeletionService photos;
    private final RouteCompressionScheduler routes;
    private final JdbcTemplate jdbc;
    private final ObjectMapper json;
    private final ConfigurableApplicationContext context;
    private final Path journal;

    public AccountErasureRestore(AccountDeletionService deletion, AccountImageDeletionService photos,
            RouteCompressionScheduler routes, JdbcTemplate jdbc, ObjectMapper json,
            ConfigurableApplicationContext context, @Value("${doggy.restore.journal}") Path journal) {
        this.deletion = deletion;
        this.photos = photos;
        this.routes = routes;
        this.jdbc = jdbc;
        this.json = json;
        this.context = context;
        this.journal = journal;
    }

    @Override public void run(String... args) throws Exception {
        var records = json.readValue(journal.toFile(), AccountErasureRecord[].class);
        for (var record : records) deletion.deleteRestoredAccount(record);
        long lastExpired = Long.MAX_VALUE;
        while (true) {
            long expired = jdbc.queryForObject("SELECT count(*) FROM walk_sessions WHERE status = 'COMPLETED' AND started_at < CURRENT_TIMESTAMP - INTERVAL '7 days' AND details_purged_at IS NULL", Long.class);
            if (expired == 0) break;
            if (expired >= lastExpired) throw new IllegalStateException("Expired GPS could not be erased");
            lastExpired = expired;
            routes.purgeExpiredWalkDetails();
        }
        long previous = Long.MAX_VALUE;
        while (true) {
            long pending = jdbc.queryForObject("SELECT count(*) FROM pending_image_deletions", Long.class);
            if (pending == 0) break;
            if (pending >= previous) throw new IllegalStateException("Restored photos could not be erased");
            previous = pending;
            photos.retryPending();
        }
        long expired = jdbc.queryForObject("SELECT count(*) FROM walk_sessions WHERE status = 'COMPLETED' AND started_at < CURRENT_TIMESTAMP - INTERVAL '7 days' AND details_purged_at IS NULL", Long.class);
        if (expired > 0) throw new IllegalStateException("Expired GPS remains in restored database");
        jdbc.update("DELETE FROM walk_locations WHERE walk_session_id IN (SELECT id FROM walk_sessions WHERE status = 'COMPLETED' AND started_at < CURRENT_TIMESTAMP - INTERVAL '7 days')");
        jdbc.update("DELETE FROM refresh_tokens");
        System.out.println("restore_erasure=verified records=" + records.length);
        System.exit(SpringApplication.exit(context, () -> 0));
    }
}
