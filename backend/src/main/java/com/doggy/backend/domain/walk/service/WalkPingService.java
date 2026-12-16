package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.dog.entity.Dog;
import com.doggy.backend.domain.dog.entity.Dog.DogWarning;
import com.doggy.backend.domain.dog.entity.DogFavorite;
import com.doggy.backend.domain.dog.repository.DogFavoriteRepository;
import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.walk.entity.WalkLocation;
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
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class WalkPingService {

    private static final double PING_RADIUS_METERS = 50.0;
    private static final int COOLDOWN_MINUTES = 5;
    private static final int STALE_SECONDS = 60;

    private final WalkSessionRepository walkSessionRepository;
    private final WalkLocationRepository walkLocationRepository;
    private final WalkPingLogRepository walkPingLogRepository;
    private final DogRepository dogRepository;
    private final DogFavoriteRepository dogFavoriteRepository;
    private final PingDeliveryService delivery;

    @Transactional
    public void updateLocationAndPing(Long userId, Long sessionId, double lat, double lng) {
        RequestLimits.validateLatLng(lat, lng);
        WalkSession session = walkSessionRepository.findById(sessionId)
                .orElseThrow(() -> BusinessException.notFound("산책 세션을 찾을 수 없습니다"));

        if (!session.getUser().getId().equals(userId)) {
            throw BusinessException.badRequest("본인의 산책 세션이 아닙니다");
        }
        if (session.getStatus() != WalkSession.Status.IN_PROGRESS) {
            throw BusinessException.badRequest("진행 중인 산책에서만 위치를 갱신할 수 있습니다");
        }

        // 위치 저장 (upsert)
        WalkLocation location = walkLocationRepository.findByWalkSession_Id(sessionId)
                .orElseGet(() -> WalkLocation.builder().walkSession(session).lat(lat).lng(lng).build());
        location.update(lat, lng);
        walkLocationRepository.save(location);

        // 근접 세션 탐색
        LocalDateTime staleThreshold = LocalDateTime.now().minusSeconds(STALE_SECONDS);
        List<WalkLocation> nearbyLocations = walkLocationRepository.findNearby(
                sessionId, lat, lng, PING_RADIUS_METERS, staleThreshold);

        if (nearbyLocations.isEmpty()) return;

        // 근처 세션 ID 추출 후 WalkSession + User 배치 로딩
        List<Long> nearbySessionIds = nearbyLocations.stream()
                .map(wl -> wl.getWalkSession().getId())
                .toList();
        Map<Long, WalkLocation> nearbyBySessionId = walkLocationRepository
                .findBySessionIdsWithUser(nearbySessionIds).stream()
                .collect(Collectors.toMap(wl -> wl.getWalkSession().getId(), wl -> wl));

        List<Dog> myDogs = walkingDogs(session);
        Set<DogWarning> myWarnings = collectWarnings(myDogs);
        String myFcmToken = session.getUser().getFcmToken();

        LocalDateTime cooldownThreshold = LocalDateTime.now().minusMinutes(COOLDOWN_MINUTES);

        // 같은 쌍의 양쪽 위치가 동시에 갱신돼도 한 요청만 알림을 예약한다.
        LocalDateTime now = LocalDateTime.now();
        List<WalkLocation> validNearby = nearbyLocations.stream()
                .filter(nearby -> nearbyBySessionId.containsKey(nearby.getWalkSession().getId()))
                .sorted(java.util.Comparator.comparing(wl -> wl.getWalkSession().getId()))
                .filter(nearby -> {
                    Long otherId = nearby.getWalkSession().getId();
                    return walkPingLogRepository.claimEncounter(Math.min(sessionId, otherId),
                            Math.max(sessionId, otherId), now, cooldownThreshold) == 1;
                }).toList();

        if (validNearby.isEmpty()) return;

        // 근처 유저 경고 배치 수집
        List<Long> validNearbyUserIds = validNearby.stream()
                .map(nearby -> nearbyBySessionId.get(nearby.getWalkSession().getId()))
                .filter(wl -> wl != null)
                .map(wl -> wl.getWalkSession().getUser().getId())
                .toList();
        List<Dog> nearbyDogs = validNearby.stream()
                .flatMap(wl -> walkingDogs(nearbyBySessionId.get(wl.getWalkSession().getId()).getWalkSession()).stream())
                .collect(Collectors.toMap(Dog::getId, d -> d, (first, second) -> first)).values().stream().toList();
        Set<DogWarning> allNearbyWarnings = collectWarnings(nearbyDogs);

        if (!nearbyDogs.isEmpty()) {
            sendAggregatedPingNotification(myFcmToken, nearbyDogs.size(), allNearbyWarnings);
        }

        // 즐겨찾기 배치 조회: 근처 유저들이 내 강아지를 즐겨찾기했는지 확인
        List<Long> myDogIds = myDogs.stream().map(Dog::getId).toList();
        Map<Long, List<Dog>> favoritedMyDogsByNearbyUser = myDogIds.isEmpty()
                ? Map.of()
                : dogFavoriteRepository.findByUserIdInAndDogIdIn(validNearbyUserIds, myDogIds)
                        .stream()
                        .collect(Collectors.groupingBy(
                                f -> f.getUser().getId(),
                                Collectors.mapping(DogFavorite::getDog, Collectors.toList())
                        ));

        // 기록 커밋 이후 각 근처 유저에게 알림을 보낸다.
        for (WalkLocation nearby : validNearby) {
            Long nearbySessionId = nearby.getWalkSession().getId();
            WalkLocation nearbyWithUser = nearbyBySessionId.get(nearbySessionId);
            if (nearbyWithUser == null) continue;
            Long nearbyUserId = nearbyWithUser.getWalkSession().getUser().getId();
            String nearbyFcmToken = nearbyWithUser.getWalkSession().getUser().getFcmToken();

            if (!myDogs.isEmpty() && nearbyFcmToken != null && !nearbyFcmToken.isBlank()) {
                List<Dog> favoritedDogs = favoritedMyDogsByNearbyUser.get(nearbyUserId);
                if (favoritedDogs != null && !favoritedDogs.isEmpty()) {
                    sendFavoriteDogPingNotification(nearbyFcmToken, favoritedDogs);
                } else {
                    sendPingNotification(nearbyFcmToken, myWarnings);
                }
            }
        }
    }

    @Transactional
    public void removeLocation(Long sessionId) {
        walkLocationRepository.deleteByWalkSession_Id(sessionId);
    }

    private void sendAggregatedPingNotification(String fcmToken, int count, Set<DogWarning> warnings) {
        String title = "🐾 근처에 강아지 " + count + "마리가 있어요!";
        String body;
        if (!warnings.isEmpty()) {
            String warningText = warnings.stream()
                    .map(this::warningLabel)
                    .collect(Collectors.joining(", "));
            body = "50m 내에 " + count + "마리가 있어요 (⚠️ " + warningText + " 포함)";
        } else {
            body = "50m 내에 " + count + "마리의 강아지가 있어요.";
        }
        delivery.sendAfterCommit(fcmToken, title, body);
    }

    private void sendPingNotification(String fcmToken, Set<DogWarning> nearbyWarnings) {
        if (fcmToken == null || fcmToken.isBlank()) return;

        String title;
        String body;

        if (!nearbyWarnings.isEmpty()) {
            String warningText = nearbyWarnings.stream()
                    .map(this::warningLabel)
                    .collect(Collectors.joining(", "));
            title = "⚠️ 주의! 근처에 특이사항 강아지가 있어요";
            body = "[" + warningText + "] 강아지가 50m 내에 있어요!";
        } else {
            title = "🐾 근처에 강아지가 있어요!";
            body = "50m 내에 다른 강아지가 있어요.";
        }

        delivery.sendAfterCommit(fcmToken, title, body);
    }

    private void sendFavoriteDogPingNotification(String fcmToken, List<Dog> favoritedDogs) {
        String dogNames = favoritedDogs.stream()
                .map(Dog::getName)
                .collect(Collectors.joining(", "));
        String title = "⭐ 즐겨찾기 강아지가 근처에 있어요!";
        String body = dogNames + "이(가) 50m 내에 있어요!";
        delivery.sendAfterCommit(fcmToken, title, body);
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
