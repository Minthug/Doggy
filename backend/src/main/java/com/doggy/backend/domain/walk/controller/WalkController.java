package com.doggy.backend.domain.walk.controller;

import com.doggy.backend.domain.walk.dto.*;
import com.doggy.backend.domain.walk.service.MarkingSpotService;
import com.doggy.backend.domain.walk.service.WalkMeetService;
import com.doggy.backend.domain.walk.service.WalkPingService;
import com.doggy.backend.domain.walk.service.WalkService;
import com.doggy.backend.global.security.UserPrincipal;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/walks")
@RequiredArgsConstructor
public class WalkController {

    private final WalkService walkService;
    private final WalkPingService walkPingService;
    private final WalkMeetService walkMeetService;
    private final MarkingSpotService markingSpotService;

    @PostMapping
    public ResponseEntity<WalkSessionResponse> start(
            @AuthenticationPrincipal UserPrincipal principal,
            @RequestBody(required = false) StartWalkRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(walkService.start(principal.getId(), request));
    }

    @PostMapping("/{sessionId}/complete")
    public ResponseEntity<WalkDetailResponse> complete(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId,
            @Valid @RequestBody CompleteWalkRequest request) {
        return ResponseEntity.ok(walkService.complete(principal.getId(), sessionId, request));
    }

    @PatchMapping("/{sessionId}/pause")
    public ResponseEntity<WalkSessionResponse> pause(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkService.pause(principal.getId(), sessionId));
    }

    @PatchMapping("/{sessionId}/resume")
    public ResponseEntity<WalkSessionResponse> resume(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkService.resume(principal.getId(), sessionId));
    }

    @GetMapping
    public ResponseEntity<List<WalkSessionResponse>> getHistory(
            @AuthenticationPrincipal UserPrincipal principal,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        return ResponseEntity.ok(walkService.getHistory(principal.getId(), page, size));
    }

    @GetMapping("/stats/today")
    public ResponseEntity<TodayWalkStatsResponse> getTodayStats(
            @AuthenticationPrincipal UserPrincipal principal) {
        return ResponseEntity.ok(walkService.getTodayStats(principal.getId()));
    }

    @GetMapping("/stats/monthly")
    public ResponseEntity<TodayWalkStatsResponse> getMonthlyStats(
            @AuthenticationPrincipal UserPrincipal principal,
            @RequestParam int year,
            @RequestParam int month) {
        return ResponseEntity.ok(walkService.getMonthlyStats(principal.getId(), year, month));
    }

    @PatchMapping("/{sessionId}/archive")
    public ResponseEntity<WalkDetailResponse> archive(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkService.archive(principal.getId(), sessionId));
    }

    @DeleteMapping("/{sessionId}/archive")
    public ResponseEntity<WalkDetailResponse> unarchive(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkService.unarchive(principal.getId(), sessionId));
    }

    @GetMapping("/{sessionId}")
    public ResponseEntity<WalkDetailResponse> getDetail(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkService.getDetail(principal.getId(), sessionId));
    }

    @PatchMapping("/{sessionId}/publish")
    public ResponseEntity<WalkDetailResponse> publish(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId,
            @Valid @RequestBody PublishRouteRequest request) {
        return ResponseEntity.ok(walkService.publish(principal.getId(), sessionId, request));
    }

    @PatchMapping("/{sessionId}/unpublish")
    public ResponseEntity<Void> unpublish(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        walkService.unpublish(principal.getId(), sessionId);
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/public")
    public ResponseEntity<List<PublicRouteResponse>> getPublicRoutes(
            @AuthenticationPrincipal UserPrincipal principal,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size,
            @RequestParam(required = false) Double lat,
            @RequestParam(required = false) Double lng) {
        Long userId = principal != null ? principal.getId() : null;
        return ResponseEntity.ok(walkService.getPublicRoutes(userId, lat, lng, page, size));
    }

    @PatchMapping("/{sessionId}/location")
    public ResponseEntity<?> updateLocation(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId,
            @Valid @RequestBody UpdateLocationRequest request) {
        int version = request.alertDeliveryVersion() == null ? 0 : request.alertDeliveryVersion();
        var alerts = walkPingService.updateLocationAndPing(principal.getId(), sessionId, request.lat(), request.lng(), version,
                request.accuracyMeters(), request.recordedAt());
        return version > 0 ? ResponseEntity.ok(java.util.Map.of("alerts", alerts)) : ResponseEntity.noContent().build();
    }

    @GetMapping("/{sessionId}/meets")
    public ResponseEntity<List<WalkMeetResponse>> getMeets(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkMeetService.getMeets(principal.getId(), sessionId));
    }

    @GetMapping("/{sessionId}/traces")
    public ResponseEntity<List<WalkTraceDiscoveryResponse>> getTraceDiscoveries(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkService.getTraceDiscoveries(principal.getId(), sessionId));
    }

    @PostMapping("/{sessionId}/marking-spots")
    public ResponseEntity<MarkingSpotResponse> createMarkingSpotVisit(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId,
            @Valid @RequestBody CreateMarkingSpotVisitRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(markingSpotService.createVisit(principal.getId(), sessionId, request,
                        walkService.getMarkingCandidates(principal.getId(), sessionId)));
    }

    @PostMapping("/{sessionId}/marking-feedback")
    public ResponseEntity<Void> submitMarkingFeedback(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId,
            @Valid @RequestBody MarkingCandidateFeedbackRequest request) {
        markingSpotService.submitFeedback(principal.getId(), sessionId, request,
                walkService.getMarkingCandidates(principal.getId(), sessionId));
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/{sessionId}/marking-feedback/manual")
    public ResponseEntity<Void> submitManualMarkingFeedback(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId,
            @Valid @RequestBody ManualMarkingFeedbackRequest request) {
        markingSpotService.submitManualFeedback(principal.getId(), sessionId, request);
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/{sessionId}/marking-candidates")
    public ResponseEntity<List<MarkingSpotCandidateResponse>> getMarkingCandidates(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        return ResponseEntity.ok(walkService.getMarkingCandidates(principal.getId(), sessionId));
    }

    @GetMapping("/marking-spots/{spotId}")
    public ResponseEntity<MarkingSpotDetailResponse> getMarkingSpot(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long spotId) {
        return ResponseEntity.ok(markingSpotService.getDetail(principal.getId(), spotId));
    }

    @GetMapping("/marking-spots/popular")
    public ResponseEntity<PopularMarkingSpotResponse> getPopularMarkingSpot(
            @AuthenticationPrincipal UserPrincipal principal,
            @RequestParam double lat,
            @RequestParam double lng) {
        return markingSpotService.getMostMarkedNear(principal.getId(), lat, lng)
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }

    @GetMapping("/marking-spots/nearby")
    public ResponseEntity<List<MarkingSpotMapResponse>> getNearbyMarkingSpots(
            @AuthenticationPrincipal UserPrincipal principal,
            @RequestParam double lat,
            @RequestParam double lng,
            @RequestParam(defaultValue = "3") int days) {
        return ResponseEntity.ok(markingSpotService.getNearbyMapSpots(principal.getId(), lat, lng, days));
    }

    @GetMapping("/marking-spots/map")
    public ResponseEntity<List<MarkingSpotMapResponse>> getMapMarkingSpots(
            @AuthenticationPrincipal UserPrincipal principal,
            @RequestParam double south, @RequestParam double west,
            @RequestParam double north, @RequestParam double east,
            @RequestParam(defaultValue = "3") int days,
            @RequestParam(defaultValue = "FAMILY") MarkingSpotMapScope scope) {
        return ResponseEntity.ok(markingSpotService.getMapSpots(principal.getId(), south, west, north, east, days, scope));
    }

    @PostMapping("/{sessionId}/like")
    public ResponseEntity<Void> toggleLike(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        walkService.toggleLike(principal.getId(), sessionId);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/{sessionId}/bookmark")
    public ResponseEntity<Void> toggleBookmark(
            @AuthenticationPrincipal UserPrincipal principal,
            @PathVariable Long sessionId) {
        walkService.toggleBookmark(principal.getId(), sessionId);
        return ResponseEntity.noContent().build();
    }
}
