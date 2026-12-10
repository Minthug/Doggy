package com.doggy.backend.domain.walk.dto;

import java.time.LocalDateTime;

public record MarkingSpotMapResponse(
        Long id, double lat, double lng, long familyDogCount,
        LocalDateTime lastVisitedAt, LocalDateTime lastRainAt, long otherDogCount
) {
    public MarkingSpotMapResponse(Long id, double lat, double lng, long familyDogCount,
                                 LocalDateTime lastVisitedAt, LocalDateTime lastRainAt) {
        this(id, lat, lng, familyDogCount, lastVisitedAt, lastRainAt, 0);
    }
}
