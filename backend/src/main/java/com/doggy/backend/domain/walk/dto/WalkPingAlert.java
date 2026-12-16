package com.doggy.backend.domain.walk.dto;

import java.time.Instant;

public record WalkPingAlert(String encounterId, Long recipientUserId, Long sessionId,
                           String title, String body, Instant expiresAt) {}
