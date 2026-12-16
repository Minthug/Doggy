package com.doggy.backend.domain.walk.dto;

import java.time.LocalDateTime;

public record WalkMilestoneResponse(String code, long current, long target, LocalDateTime earnedAt) {}
