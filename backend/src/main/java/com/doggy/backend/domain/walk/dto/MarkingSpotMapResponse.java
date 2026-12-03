package com.doggy.backend.domain.walk.dto;

import java.time.LocalDateTime;

public record MarkingSpotMapResponse(
        Long id, double lat, double lng, long familyDogCount,
        LocalDateTime lastVisitedAt, LocalDateTime lastRainAt
) {}
