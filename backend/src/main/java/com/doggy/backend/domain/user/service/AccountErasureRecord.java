package com.doggy.backend.domain.user.service;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import java.util.regex.Pattern;

public record AccountErasureRecord(String eventId, Long userId, long createdMicros, String requestedAt,
                                  Long householdId, Long successorId, Long successorCreatedMicros,
                                  List<String> imageFiles) {
    private static final Pattern IMAGE = Pattern.compile("(?:u[0-9]+_)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.(jpg|png|webp)");

    public AccountErasureRecord {
        UUID.fromString(eventId);
        Instant.parse(requestedAt);
        if (userId == null || userId <= 0 || createdMicros <= 0 || (householdId != null && householdId <= 0)
                || (successorId == null) != (successorCreatedMicros == null)
                || (successorId != null && (successorId <= 0 || successorId.equals(userId)
                || householdId == null || successorCreatedMicros <= 0))) {
            throw new IllegalArgumentException("Invalid erasure identity");
        }
        imageFiles = List.copyOf(imageFiles);
        if (imageFiles.size() > 10_000 || imageFiles.stream().anyMatch(name -> !IMAGE.matcher(name).matches()
                || (name.startsWith("u") && !name.startsWith("u" + userId + "_")))) {
            throw new IllegalArgumentException("Invalid erasure photo filename");
        }
    }
}
