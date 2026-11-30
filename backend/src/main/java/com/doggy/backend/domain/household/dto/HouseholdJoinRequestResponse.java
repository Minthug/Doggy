package com.doggy.backend.domain.household.dto;

import com.doggy.backend.domain.household.entity.HouseholdJoinRequest;
import java.time.LocalDateTime;

public record HouseholdJoinRequestResponse(Long id, String householdName, LocalDateTime expiresAt) {
    public static HouseholdJoinRequestResponse from(HouseholdJoinRequest request) {
        return new HouseholdJoinRequestResponse(request.getId(), request.getHousehold().getName(), request.getExpiresAt());
    }
}
