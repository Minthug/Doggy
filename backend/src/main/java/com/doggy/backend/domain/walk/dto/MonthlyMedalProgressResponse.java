package com.doggy.backend.domain.walk.dto;

public record MonthlyMedalProgressResponse(
        int year, int month, String dogName, int targetMeters,
        long distanceMeters, MonthlyWalkMedalResponse medal
) {}
