package com.doggy.backend.domain.walk.dto;

import java.time.LocalDateTime;

public record MonthlyWalkMedalResponse(
        long id, int year, int month, String dogName,
        int targetMeters, long distanceMeters, LocalDateTime earnedAt
) {}
