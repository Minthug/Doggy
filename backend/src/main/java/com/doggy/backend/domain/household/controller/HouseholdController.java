package com.doggy.backend.domain.household.controller;

import com.doggy.backend.domain.household.dto.CreateHouseholdRequest;
import com.doggy.backend.domain.household.dto.HouseholdResponse;
import com.doggy.backend.domain.household.dto.JoinHouseholdRequest;
import com.doggy.backend.domain.household.dto.HouseholdJoinRequestResponse;
import com.doggy.backend.domain.household.dto.TransferHouseholdOwnerRequest;
import com.doggy.backend.domain.household.service.HouseholdService;
import com.doggy.backend.global.ratelimit.RateLimitService;
import com.doggy.backend.global.security.UserPrincipal;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/api/households")
@RequiredArgsConstructor
public class HouseholdController {

    private final HouseholdService householdService;
    private final RateLimitService rateLimitService;

    @PostMapping
    public ResponseEntity<HouseholdResponse> create(
            @AuthenticationPrincipal UserPrincipal principal,
            @Valid @RequestBody CreateHouseholdRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(householdService.create(principal.getId(), request));
    }

    @GetMapping("/me")
    public ResponseEntity<HouseholdResponse> getMyHousehold(
            @AuthenticationPrincipal UserPrincipal principal) {
        return ResponseEntity.ok(householdService.getMyHousehold(principal.getId()));
    }

    @PostMapping("/join")
    public ResponseEntity<HouseholdJoinRequestResponse> join(
            @AuthenticationPrincipal UserPrincipal principal,
            HttpServletRequest servletRequest,
            @Valid @RequestBody JoinHouseholdRequest request) {
        rateLimitService.checkHouseholdJoin(principal.getId(), servletRequest);
        return ResponseEntity.status(HttpStatus.ACCEPTED).body(householdService.join(principal.getId(), request));
    }

    @GetMapping("/join-request")
    public ResponseEntity<HouseholdJoinRequestResponse> getJoinRequest(@AuthenticationPrincipal UserPrincipal principal) {
        return householdService.getJoinRequest(principal.getId()).map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }

    @DeleteMapping("/join-request")
    public ResponseEntity<Void> cancelJoinRequest(@AuthenticationPrincipal UserPrincipal principal) {
        householdService.cancelJoinRequest(principal.getId());
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/join-requests/{requestId}/approve")
    public ResponseEntity<HouseholdResponse> approveJoinRequest(@AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long requestId) {
        return ResponseEntity.ok(householdService.approveJoinRequest(principal.getId(), requestId));
    }

    @PostMapping("/join-requests/{requestId}/reject")
    public ResponseEntity<HouseholdResponse> rejectJoinRequest(@AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long requestId) {
        return ResponseEntity.ok(householdService.rejectJoinRequest(principal.getId(), requestId));
    }

    @DeleteMapping("/members/{targetUserId}")
    public ResponseEntity<HouseholdResponse> removeMember(@AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long targetUserId) {
        return ResponseEntity.ok(householdService.removeMember(principal.getId(), targetUserId));
    }

    @PostMapping("/invite-code/refresh")
    public ResponseEntity<Map<String, String>> refreshInviteCode(
            @AuthenticationPrincipal UserPrincipal principal) {
        String code = householdService.refreshInviteCode(principal.getId());
        return ResponseEntity.ok(Map.of("inviteCode", code));
    }

    @PostMapping("/owner/transfer")
    public ResponseEntity<HouseholdResponse> transferOwner(
            @AuthenticationPrincipal UserPrincipal principal,
            @Valid @RequestBody TransferHouseholdOwnerRequest request) {
        return ResponseEntity.ok(householdService.transferOwner(principal.getId(), request.targetUserId()));
    }

    @DeleteMapping("/leave")
    public ResponseEntity<Void> leave(
            @AuthenticationPrincipal UserPrincipal principal) {
        householdService.leave(principal.getId());
        return ResponseEntity.noContent().build();
    }
}
