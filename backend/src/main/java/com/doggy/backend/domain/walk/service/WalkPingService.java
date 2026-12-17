package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.dog.entity.Dog;
import com.doggy.backend.domain.dog.entity.Dog.DogWarning;
import com.doggy.backend.domain.dog.repository.DogFavoriteRepository;
import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.walk.entity.WalkLocation;
import com.doggy.backend.domain.walk.dto.WalkPingAlert;
import com.doggy.backend.domain.walk.entity.WalkSession;
import com.doggy.backend.domain.walk.repository.WalkLocationRepository;
import com.doggy.backend.domain.walk.repository.WalkPingLogRepository;
import com.doggy.backend.domain.walk.repository.WalkSessionRepository;
import com.doggy.backend.global.common.RequestLimits;
import com.doggy.backend.global.exception.BusinessException;
import com.doggy.backend.global.fcm.PingDeliveryService;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.time.Instant;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class WalkPingService {

    private static final double CANDIDATE_RADIUS_METERS = 150.0;
    private static final int COOLDOWN_MINUTES = 5;
    private static final int STALE_SECONDS = 60;

    private final WalkSessionRepository walkSessionRepository;
    private final WalkLocationRepository walkLocationRepository;
    private final WalkPingLogRepository walkPingLogRepository;
    private final DogRepository dogRepository;
    private final DogFavoriteRepository dogFavoriteRepository;
    private final PingDeliveryService delivery;
    private final WalkProximityService proximity;

    @Transactional
    public List<WalkPingAlert> updateLocationAndPing(Long userId, Long sessionId, double lat, double lng) {
        return updateLocationAndPing(userId, sessionId, lat, lng, 0);
    }

    @Transactional
    public List<WalkPingAlert> updateLocationAndPing(Long userId, Long sessionId, double lat, double lng, int deliveryVersion) {
        return updateLocationAndPing(userId, sessionId, lat, lng, deliveryVersion, null, null);
    }

    @Transactional
    public List<WalkPingAlert> updateLocationAndPing(Long userId, Long sessionId, double lat, double lng,
                                                   int deliveryVersion, Double accuracy, Instant recordedAt) {
        RequestLimits.validateLatLng(lat, lng);
        WalkSession session = walkSessionRepository.findById(sessionId)
                .orElseThrow(() -> BusinessException.notFound("산책 세션을 찾을 수 없습니다"));

        if (!session.getUser().getId().equals(userId)) {
            throw BusinessException.badRequest("본인의 산책 세션이 아닙니다");
        }
        if (session.getStatus() != WalkSession.Status.IN_PROGRESS) {
            throw BusinessException.badRequest("진행 중인 산책에서만 위치를 갱신할 수 있습니다");
        }

        proximity.lockLocation(sessionId);
        // 위치 저장 (upsert). 늦게 도착한 측정으로 최신 위치를 되돌리지 않는다.
        WalkLocation location = walkLocationRepository.findByWalkSession_Id(sessionId)
                .orElseGet(() -> WalkLocation.builder().walkSession(session).lat(lat).lng(lng).build());
        Instant receivedAt = Instant.now();
        if (recordedAt != null) recordedAt = recordedAt.truncatedTo(java.time.temporal.ChronoUnit.MICROS);
        if (location.getRecordedAt() != null && (recordedAt == null || !recordedAt.isAfter(location.getRecordedAt()))) {
            return List.of();
        }
        if (!usableFix(location, lat, lng, accuracy, recordedAt, receivedAt)) {
            location.rejectFix();
            walkLocationRepository.save(location);
            return List.of();
        }
        location.acceptFix(lat, lng, accuracy, recordedAt);
        location.setAlertDeliveryVersion(deliveryVersion);
        walkLocationRepository.save(location);

        // 근접 세션 탐색
        LocalDateTime staleThreshold = LocalDateTime.now().minusSeconds(STALE_SECONDS);
        List<WalkLocation> nearbyLocations = walkLocationRepository.findNearby(
                sessionId, lat, lng, CANDIDATE_RADIUS_METERS, staleThreshold);

        if (nearbyLocations.isEmpty()) return List.of();

        // 근처 세션 ID 추출 후 WalkSession + User 배치 로딩
        List<Long> nearbySessionIds = nearbyLocations.stream()
                .map(wl -> wl.getWalkSession().getId())
                .toList();
        Map<Long, WalkLocation> nearbyBySessionId = walkLocationRepository
                .findBySessionIdsWithUser(nearbySessionIds).stream()
                .collect(Collectors.toMap(wl -> wl.getWalkSession().getId(), wl -> wl));

        LocalDateTime now = LocalDateTime.now().truncatedTo(java.time.temporal.ChronoUnit.MICROS);
        for (WalkLocation nearby : nearbyLocations.stream()
                .sorted(java.util.Comparator.comparing(wl -> wl.getWalkSession().getId())).toList()) {
            Long otherId = nearby.getWalkSession().getId();
            WalkLocation other = nearbyBySessionId.get(otherId);
            if (other == null) continue;
            if (proximity.entered(location, other, receivedAt) &&
                    walkPingLogRepository.claimEncounter(Math.min(sessionId, otherId), Math.max(sessionId, otherId),
                    now, now.minusMinutes(COOLDOWN_MINUTES)) == 1) {
                var mine = alertFor(session, other.getWalkSession(), now);
                var theirs = alertFor(other.getWalkSession(), session, now);
                if (mine != null) delivery.sendAfterCommit(session.getUser().getFcmToken(), mine, deliveryVersion == 2);
                if (theirs != null) delivery.sendAfterCommit(other.getWalkSession().getUser().getFcmToken(), theirs,
                        other.getAlertDeliveryVersion() == 2);
            }
        }

        // 상대가 먼저 감지해도 내 다음 위치 응답에서 같은 알림을 받는다.
        return walkPingLogRepository.findRecentBySessionIds(List.of(sessionId), now.minusSeconds(30)).stream()
                .map(log -> {
                    Long otherId = log.getSessionAId().equals(sessionId) ? log.getSessionBId() : log.getSessionAId();
                    var other = nearbyBySessionId.get(otherId);
                    return other == null || WalkProximityService.distance(location, other) > WalkProximityPolicy.ENTER_METERS
                            ? null : alertFor(session, other.getWalkSession(), log.getPingedAt());
                }).filter(java.util.Objects::nonNull).toList();
    }

    private WalkPingAlert alertFor(WalkSession recipient, WalkSession other, LocalDateTime detectedAt) {
        List<Dog> dogs = walkingDogs(other);
        if (dogs.isEmpty()) return null;
        var favorites = dogFavoriteRepository.findByUserIdInAndDogIdIn(List.of(recipient.getUser().getId()),
                dogs.stream().map(Dog::getId).toList());
        Set<DogWarning> warnings = collectWarnings(dogs);
        String title = "🐾 근처에 강아지 " + dogs.size() + "마리가 있어요!";
        String body = "약 50m 내에 " + dogs.size() + "마리의 강아지가 있어요.";
        if (!warnings.isEmpty()) {
            body = "약 50m 내에 " + dogs.size() + "마리가 있어요 (⚠️ " + warnings.stream().sorted()
                    .map(this::warningLabel).collect(Collectors.joining(", ")) + " 포함)";
        }
        if (!favorites.isEmpty()) {
            title = "⭐ 즐겨찾기 강아지가 근처에 있어요!";
            body = favorites.stream().map(f -> f.getDog().getName()).distinct().collect(Collectors.joining(", "))
                    + "이(가) 약 50m 내에 있어요!";
        }
        String key = Math.min(recipient.getId(), other.getId()) + ":" + Math.max(recipient.getId(), other.getId())
                + ":" + detectedAt.truncatedTo(java.time.temporal.ChronoUnit.MILLIS) + ":" + recipient.getId();
        String id = java.util.UUID.nameUUIDFromBytes(key.getBytes(java.nio.charset.StandardCharsets.UTF_8)).toString();
        return new WalkPingAlert(id, recipient.getUser().getId(), recipient.getId(), title, body,
                detectedAt.atZone(java.time.ZoneId.systemDefault()).toInstant().plusSeconds(30));
    }

    @Transactional
    public void removeLocation(Long sessionId) {
        walkLocationRepository.deleteByWalkSession_Id(sessionId);
        proximity.remove(sessionId);
    }

    private boolean usableFix(WalkLocation previous, double lat, double lng, Double accuracy, Instant recordedAt, Instant now) {
        if (accuracy == null && recordedAt == null) return true; // 이전 앱과 호환
        if (accuracy == null || recordedAt == null || !Double.isFinite(accuracy) || accuracy < 0 || accuracy > 40) return false;
        if (recordedAt.isBefore(now.minusSeconds(15)) || recordedAt.isAfter(now.plusSeconds(5))) return false;
        if (previous.getRecordedAt() != null) {
            double seconds = Duration.between(previous.getRecordedAt(), recordedAt).toNanos() / 1_000_000_000.0;
            if (seconds <= 0 || WalkProximityPolicy.distance(previous.getLat(), previous.getLng(), lat, lng) / seconds > 12) return false;
        }
        return true;
    }

    private List<Dog> walkingDogs(WalkSession session) {
        // 예전 앱에서 강아지 선택 없이 시작한 기록만 보호자 등록 정보로 보완한다.
        return session.getDogs().isEmpty() ? dogRepository.findAllByUserId(session.getUser().getId()) : session.getDogs();
    }

    private Set<DogWarning> collectWarnings(List<Dog> dogs) {
        return dogs.stream()
                .flatMap(d -> d.getWarnings().stream())
                .collect(Collectors.toSet());
    }

    private String warningLabel(DogWarning warning) {
        return switch (warning) {
            case AGGRESSIVE -> "사나움";
            case BITING -> "물림 주의";
            case JUMPING -> "달려듦";
            case ESCAPING -> "도주 주의";
            case BARKING -> "짖음 주의";
        };
    }
}
