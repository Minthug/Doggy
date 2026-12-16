package com.doggy.backend.domain.walk.dto;

import jakarta.validation.constraints.NotNull;

// 0: 이전 앱(204 + 시스템 푸시), 1: 응답 알림, 2: 응답 + Android data 푸시 중복 제거.
public record UpdateLocationRequest(
        @NotNull Double lat,
        @NotNull Double lng,
        @jakarta.validation.constraints.Min(0) @jakarta.validation.constraints.Max(2) Integer alertDeliveryVersion
) {
    public UpdateLocationRequest(Double lat, Double lng) { this(lat, lng, null); }
}
