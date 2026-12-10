package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.dog.entity.Dog;
import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.household.service.HouseholdService;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.walk.dto.*;
import com.doggy.backend.domain.walk.entity.MarkingSpot;
import com.doggy.backend.domain.walk.entity.MarkingCandidateFeedback;
import com.doggy.backend.domain.walk.entity.MarkingSpotVisit;
import com.doggy.backend.domain.walk.entity.WalkSession;
import com.doggy.backend.domain.walk.repository.MarkingSpotRepository;
import com.doggy.backend.domain.walk.repository.MarkingCandidateFeedbackRepository;
import com.doggy.backend.domain.walk.repository.MarkingSpotVisitRepository;
import com.doggy.backend.domain.walk.repository.TrafficMapFeatureRepository;
import com.doggy.backend.domain.walk.repository.TrafficMapFeatureRepository.TrafficCoordinate;
import com.doggy.backend.domain.walk.repository.TrafficMapFeatureRepository.TrafficContext;
import com.doggy.backend.domain.walk.repository.WalkSessionRepository;
import com.doggy.backend.domain.walk.repository.WalkPointRepository;
import com.doggy.backend.global.common.RequestLimits;
import com.doggy.backend.global.exception.BusinessException;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.*;
import java.util.stream.Collectors;
import java.util.stream.IntStream;

@Service
@Slf4j
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class MarkingSpotService {

    private static final double GRID_SIZE = 0.0003; // 약 25~35m 단위 공개 좌표
    private static final int MIN_DWELL_SECONDS = 8;
    private static final int MAX_DWELL_SECONDS = 120;
    private static final float MAX_ACCURACY_METERS = 40;
    private static final int MIN_MOVE_BEFORE_METERS = 8;
    private static final int MIN_MOVE_AFTER_METERS = 8;
    private static final int MAX_CANDIDATES = 3;
    private static final int MAX_VISIT_DOGS = 5;
    private static final double MAX_GAP_SPEED_METERS_PER_SECOND = 0.8;

    private final com.doggy.backend.global.weather.RainObservationService rainObservationService;
    private final MarkingSpotRepository spotRepository;
    private final MarkingCandidateFeedbackRepository feedbackRepository;
    private final MarkingSpotVisitRepository visitRepository;
    private final WalkSessionRepository walkSessionRepository;
    private final WalkPointRepository walkPointRepository;
    private final DogRepository dogRepository;
    private final HouseholdService householdService;
    private final TrafficMapFeatureRepository trafficMapFeatureRepository;

    public List<MarkingSpotMapResponse> getNearbyMapSpots(Long userId, double lat, double lng, int days) {
        RequestLimits.validateLatLng(lat, lng);
        return mapResponses(spotRepository.findNearbyMapSpots(userId, lat, lng, mapSince(days)));
    }

    public List<MarkingSpotMapResponse> getMapSpots(Long userId, double south, double west,
            double north, double east, int days,
            MarkingSpotMapScope scope) {
        RequestLimits.validateLatLng(south, west);
        RequestLimits.validateLatLng(north, east);
        if (south >= north || west >= east || north - south > .5 || east - west > .5 || scope == null) {
            throw BusinessException.badRequest("지도를 확대하면 마킹 스팟을 볼 수 있어요");
        }
        return mapResponses(spotRepository.findMapSpots(userId, south, west, north, east, mapSince(days), scope.name()));
    }

    private java.time.OffsetDateTime mapSince(int days) {
        if (days != 1 && days != 3) {
            throw BusinessException.badRequest("조회 기간은 오늘 또는 최근 3일이어야 합니다");
        }
        var now = java.time.ZonedDateTime.now(java.time.ZoneId.of("Asia/Seoul"));
        return days == 1 ? now.toLocalDate().atStartOfDay(now.getZone()).toOffsetDateTime()
                : now.minusDays(3).toOffsetDateTime();
    }

    private List<MarkingSpotMapResponse> mapResponses(List<MarkingSpotRepository.MapSpot> spots) {
        Map<String, Optional<LocalDateTime>> rainByGrid = new HashMap<>();
        return spots.stream().map(spot -> {
            int[] grid = com.doggy.backend.global.weather.KmaGridConverter.toGrid(spot.getLat(), spot.getLng());
            var rain = rainByGrid.computeIfAbsent(grid[0] + ":" + grid[1],
                    key -> Optional.ofNullable(rainObservationService.lastRain(spot.getLat(), spot.getLng())));
            return new MarkingSpotMapResponse(spot.getId(), spot.getLat(), spot.getLng(),
                    spot.getFamilyDogCount(), spot.getLastVisitedAt(), rain.orElse(null),
                    spot.getOtherDogCount() == null ? 0 : spot.getOtherDogCount());
        }).toList();
    }

    public Optional<PopularMarkingSpotResponse> getMostMarkedNear(Long userId, double lat, double lng) {
        if (!Double.isFinite(lat) || !Double.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
            throw BusinessException.badRequest("올바른 지도 좌표를 입력해 주세요");
        }
        return spotRepository.findMostMarkedNear(lat, lng)
                .map(spot -> new PopularMarkingSpotResponse(
                        spot.getId(), spot.getLat(), spot.getLng(), spot.getDogCount(),
                        spot.getLastVisitedAt(), rainObservationService.lastRain(spot.getLat(), spot.getLng()),
                        !visitRepository.findFamilyDogIdsBySpotId(spot.getId(), userId).isEmpty()));
    }

    public List<MarkingSpotCandidateResponse> detectCandidates(List<WalkPointRequest> points) {
        if (points == null || points.size() < 4) {
            return List.of();
        }

        points = points.stream()
                .filter(point -> point.accuracy() == null || point.accuracy() <= MAX_ACCURACY_METERS)
                .toList();
        if (points.size() < 4) {
            return List.of();
        }

        List<MarkingCandidate> raw = new ArrayList<>();
        raw.addAll(detectGapCandidates(points));
        int start = 0;
        while (start < points.size()) {
            WalkPointRequest anchor = points.get(start);
            int end = start + 1;
            while (end < points.size()
                    && !points.get(end).startsSegment()
                    && distanceMeters(anchor.lat(), anchor.lng(), points.get(end).lat(), points.get(end).lng()) <= 12) {
                end++;
            }

            if (end - start >= 2) {
                WalkPointRequest first = points.get(start);
                WalkPointRequest last = points.get(end - 1);
                int dwellSeconds = Math.max(0, (int) java.time.Duration.between(first.recordedAt(), last.recordedAt()).getSeconds());
                if (isMarkingDuration(dwellSeconds) && movedBefore(points, start) && movedAfter(points, end - 1)) {
                    double lat = averageLat(points.subList(start, end));
                    double lng = averageLng(points.subList(start, end));
                    raw.add(new MarkingCandidate(lat, lng, first.recordedAt().plusSeconds(dwellSeconds / 2L), dwellSeconds, "STAY"));
                }
            }
            start = Math.max(end, start + 1);
        }

        List<MarkingCandidate> merged = mergeNearbyCandidates(raw);
        if (merged.isEmpty()) {
            return List.of();
        }

        List<TrafficContext> trafficContexts = loadTrafficContexts(merged);
        Map<String, MarkingCandidateFeedbackRepository.CandidateVoteCount> voteCounts =
                feedbackRepository.findVoteCounts(merged.stream()
                                .map(candidate -> gridKey(candidate.lat(), candidate.lng()))
                                .collect(Collectors.toSet()))
                        .stream()
                        .collect(Collectors.toMap(
                                MarkingCandidateFeedbackRepository.CandidateVoteCount::getCandidateKey,
                                vote -> vote));
        Set<String> selectedGridKeys = new HashSet<>();
        List<ScoredCandidate> selected = IntStream.range(0, merged.size())
                .mapToObj(index -> new ScoredCandidate(
                        merged.get(index), candidateScore(merged.get(index), trafficContexts.get(index))
                        + feedbackBonus(voteCounts.get(gridKey(merged.get(index).lat(), merged.get(index).lng())))))
                .sorted(Comparator.comparingInt(ScoredCandidate::score).reversed()
                        .thenComparing(scored -> scored.candidate().detectedAt()))
                .filter(scored -> selectedGridKeys.add(gridKey(scored.candidate().lat(), scored.candidate().lng())))
                .limit(MAX_CANDIDATES)
                .toList();

        Map<String, MarkingSpot> existingByGridKey = spotRepository.findAllByGridKeyIn(
                        selected.stream().map(scored -> gridKey(scored.candidate().lat(), scored.candidate().lng()))
                                .collect(Collectors.toSet()))
                .stream()
                .collect(Collectors.toMap(MarkingSpot::getGridKey, spot -> spot));

        return selected.stream()
                .map(scored -> {
                    MarkingCandidate candidate = scored.candidate();
                    SnappedCoordinate snapped = snap(candidate.lat(), candidate.lng());
                    MarkingSpot spot = existingByGridKey.get(snapped.gridKey());
                    return new MarkingSpotCandidateResponse(
                            snapped.gridKey(),
                            candidate.lat(),
                            candidate.lng(),
                            candidate.detectedAt(),
                            candidate.dwellSeconds(),
                            spot != null ? spot.getVisitCount() : 0,
                            scored.score(),
                            candidate.source()
                    );
                })
                .toList();
    }

    /**
     * Traffic facilities lower confidence but never remove a candidate on their own.
     * This keeps short real markings near roads while ranking likely signal waits lower.
     */
    private int candidateScore(MarkingCandidate candidate, TrafficContext context) {
        int score = baseCandidateScore(candidate);
        if (context.nearSignal()) score -= 2;
        if (context.nearCrosswalk()) score -= 2;
        if (context.nearIntersection()) score -= 1;
        if (context.nearRoad() && !context.nearWalkingArea()) score -= 1;
        if (context.nearWalkingArea()) score += 2;
        return score;
    }

    private int feedbackBonus(MarkingCandidateFeedbackRepository.CandidateVoteCount votes) {
        if (votes == null || votes.getPositiveCount() < 3) return 0;
        return votes.getPositiveCount() * 3 >= votes.getTotalCount() * 2 ? 1 : 0;
    }

    private int baseCandidateScore(MarkingCandidate candidate) {
        int score = candidate.dwellSeconds() <= 20 ? 6
                : candidate.dwellSeconds() <= 45 ? 4
                : candidate.dwellSeconds() <= 90 ? 2 : 0;
        return score;
    }

    private List<TrafficContext> loadTrafficContexts(List<MarkingCandidate> candidates) {
        List<TrafficContext> contexts;
        try {
            contexts = trafficMapFeatureRepository.findContexts(candidates.stream()
                    .map(candidate -> new TrafficCoordinate(candidate.lat(), candidate.lng()))
                    .toList());
        } catch (RuntimeException error) {
            log.error("교통 지도 조회 실패: candidateCount={}", candidates.size(), error);
            throw error;
        }
        if (contexts == null || contexts.size() != candidates.size()) {
            return Collections.nCopies(candidates.size(), TrafficContext.neutral());
        }
        return contexts;
    }

    private List<MarkingCandidate> detectGapCandidates(List<WalkPointRequest> points) {
        List<MarkingCandidate> candidates = new ArrayList<>();
        for (int i = 1; i < points.size() - 1; i++) {
            WalkPointRequest previous = points.get(i - 1);
            WalkPointRequest current = points.get(i);
            WalkPointRequest next = points.get(i + 1);
            if (current.startsSegment() || next.startsSegment()) continue;

            int gapSeconds = Math.max(0, (int) java.time.Duration.between(current.recordedAt(), next.recordedAt()).getSeconds());
            if (!isMarkingDuration(gapSeconds)) {
                continue;
            }
            double beforeMeters = distanceMeters(previous.lat(), previous.lng(), current.lat(), current.lng());
            double afterMeters = distanceMeters(current.lat(), current.lng(), next.lat(), next.lng());
            if (beforeMeters >= MIN_MOVE_BEFORE_METERS && afterMeters >= MIN_MOVE_AFTER_METERS
                    && afterMeters / gapSeconds <= MAX_GAP_SPEED_METERS_PER_SECOND) {
                candidates.add(new MarkingCandidate(
                        current.lat(),
                        current.lng(),
                        current.recordedAt().plusSeconds(gapSeconds / 2L),
                        gapSeconds,
                        "GAP"
                ));
            }
        }
        return candidates;
    }

    private boolean isMarkingDuration(int seconds) {
        return seconds >= MIN_DWELL_SECONDS && seconds <= MAX_DWELL_SECONDS;
    }

    public boolean hasFeedback(Long sessionId) {
        return feedbackRepository.existsBySessionIdAndSourceNot(sessionId, "MANUAL");
    }

    public Set<String> manualFeedbackKeys(Long sessionId) {
        return feedbackRepository.findAllBySessionIdAndSource(sessionId, "MANUAL").stream()
                .map(MarkingCandidateFeedback::getCandidateKey)
                .collect(Collectors.toSet());
    }

    @Transactional(readOnly = false)
    public void submitFeedback(Long userId, Long sessionId, MarkingCandidateFeedbackRequest request,
                               List<MarkingSpotCandidateResponse> candidates) {
        WalkSession session = walkSessionRepository.findByIdAndUserId(sessionId, userId)
                .orElseThrow(() -> BusinessException.notFound("산책 기록을 찾을 수 없습니다"));
        List<MarkingCandidateFeedback> existing = feedbackRepository.findAllBySessionIdAndSourceNot(sessionId, "MANUAL");
        if (!existing.isEmpty()) {
            Set<String> repeatedKeys = new HashSet<>();
            boolean sameAnswers = request.answers() != null && existing.size() == request.answers().size()
                    && request.answers().stream().allMatch(answer -> answer != null
                            && repeatedKeys.add(answer.candidateKey()) && existing.stream().anyMatch(saved ->
                            saved.getCandidateKey().equals(answer.candidateKey())
                                    && Boolean.valueOf(saved.isMarked()).equals(answer.marked())));
            if (sameAnswers) return;
            throw BusinessException.badRequest("이미 답변한 마킹 후보입니다");
        }
        if (session.getStatus() != WalkSession.Status.COMPLETED || candidates.isEmpty()
                || request.answers() == null || request.answers().size() != candidates.size()) {
            throw BusinessException.badRequest("확인할 마킹 후보가 없거나 이미 답변했습니다");
        }

        Map<String, MarkingSpotCandidateResponse> byKey = candidates.stream()
                .collect(Collectors.toMap(MarkingSpotCandidateResponse::candidateKey, candidate -> candidate));
        Set<String> answered = new HashSet<>();
        for (MarkingCandidateAnswer answer : request.answers()) {
            if (answer == null || answer.candidateKey() == null || answer.marked() == null
                    || !byKey.containsKey(answer.candidateKey()) || !answered.add(answer.candidateKey())) {
                throw BusinessException.badRequest("마킹 후보 답변이 올바르지 않습니다");
            }
        }
        if (request.answers().stream().anyMatch(answer -> answer.marked())
                && (request.dogIds() == null || request.dogIds().isEmpty())) {
            throw BusinessException.badRequest("마킹한 강아지를 선택해주세요");
        }

        for (MarkingCandidateAnswer answer : request.answers()) {
            MarkingSpotCandidateResponse candidate = byKey.get(answer.candidateKey());
            feedbackRepository.save(new MarkingCandidateFeedback(session, candidate.candidateKey(),
                    candidate.detectedAt(), candidate.dwellSeconds(), candidate.score(), candidate.source(), answer.marked()));
            if (answer.marked()) {
                createVisit(userId, sessionId, new CreateMarkingSpotVisitRequest(candidate.lat(), candidate.lng(),
                        candidate.detectedAt(), request.dogIds()));
            }
        }
    }

    @Transactional(readOnly = false)
    public void submitManualFeedback(Long userId, Long sessionId, ManualMarkingFeedbackRequest request) {
        validateCoordinate(request.lat(), request.lng());
        WalkSession session = walkSessionRepository.findByIdAndUserId(sessionId, userId)
                .orElseThrow(() -> BusinessException.notFound("산책 기록을 찾을 수 없습니다"));
        if (session.getStatus() != WalkSession.Status.COMPLETED || session.getDetailsPurgedAt() != null
                || !session.isMarkingEligible()) {
            throw BusinessException.badRequest("마킹 위치를 추가할 수 없는 산책입니다");
        }

        var nearest = walkPointRepository.findAllBySessionIdOrderByRecordedAt(sessionId).stream()
                .filter(point -> point.getAccuracy() == null || point.getAccuracy() <= MAX_ACCURACY_METERS)
                .min(Comparator.comparingDouble(point ->
                        distanceMeters(point.getLat(), point.getLng(), request.lat(), request.lng())))
                .filter(point -> distanceMeters(point.getLat(), point.getLng(), request.lat(), request.lng()) <= 30)
                .orElseThrow(() -> BusinessException.badRequest("산책 경로에서 30m 이내의 위치를 선택해주세요"));
        SnappedCoordinate snapped = snap(nearest.getLat(), nearest.getLng());
        var existing = feedbackRepository.findBySessionIdAndCandidateKey(sessionId, snapped.gridKey());
        if (existing.isPresent()) {
            if ("MANUAL".equals(existing.get().getSource())) return;
            throw BusinessException.badRequest("이미 확인한 마킹 위치입니다");
        }
        createVisit(userId, sessionId, new CreateMarkingSpotVisitRequest(
                nearest.getLat(), nearest.getLng(), nearest.getRecordedAt(), request.dogIds()));
        feedbackRepository.save(new MarkingCandidateFeedback(session, snapped.gridKey(),
                nearest.getRecordedAt(), 0, 0, "MANUAL", true));
    }

    @Transactional(readOnly = false)
    public MarkingSpotResponse createVisit(Long userId, Long sessionId, CreateMarkingSpotVisitRequest request,
                                           List<MarkingSpotCandidateResponse> candidates) {
        SnappedCoordinate requested = snap(request.lat(), request.lng());
        MarkingSpotCandidateResponse candidate = candidates.stream()
                .filter(item -> item.candidateKey().equals(requested.gridKey()))
                .findFirst()
                .orElseThrow(() -> BusinessException.badRequest("산책에서 확인된 마킹 후보가 아닙니다"));
        return createVisit(userId, sessionId, new CreateMarkingSpotVisitRequest(
                candidate.lat(), candidate.lng(), candidate.detectedAt(), request.dogIds()));
    }

    @Transactional(readOnly = false)
    public MarkingSpotResponse createVisit(Long userId, Long sessionId, CreateMarkingSpotVisitRequest request) {
        validateCoordinate(request.lat(), request.lng());
        WalkSession session = walkSessionRepository.findByIdAndUserId(sessionId, userId)
                .orElseThrow(() -> BusinessException.notFound("산책 기록을 찾을 수 없습니다"));
        if (session.getStatus() != WalkSession.Status.COMPLETED) {
            throw BusinessException.badRequest("완료된 산책에서만 발자국을 공유할 수 있습니다");
        }

        List<Dog> dogs = accessibleDogs(userId, request.dogIds());
        if (dogs.isEmpty() || dogs.size() != new HashSet<>(request.dogIds()).size()) {
            throw BusinessException.badRequest("공유할 강아지를 선택해주세요");
        }
        if (dogs.size() > MAX_VISIT_DOGS) {
            throw BusinessException.badRequest("한 번에 공유할 수 있는 강아지 수가 너무 많습니다");
        }

        SnappedCoordinate snapped = snap(request.lat(), request.lng());
        if (visitRepository.countDistinctSpotsBySessionId(sessionId) >= MAX_CANDIDATES
                && !visitRepository.existsBySessionIdAndSpotGridKey(sessionId, snapped.gridKey())) {
            throw BusinessException.badRequest("한 산책에서 발자국은 최대 3곳까지 남길 수 있습니다");
        }
        MarkingSpot spot = spotRepository.findByGridKey(snapped.gridKey())
                .orElseGet(() -> spotRepository.save(MarkingSpot.builder()
                        .lat(snapped.lat())
                        .lng(snapped.lng())
                        .gridKey(snapped.gridKey())
                        .build()));

        User user = session.getUser();
        LocalDateTime visitedAt = request.detectedAt() != null ? request.detectedAt() : session.getEndedAt();
        if (visitedAt == null) {
            visitedAt = LocalDateTime.now();
        }

        boolean created = false;
        for (Dog dog : dogs) {
            if (visitRepository.existsBySpotIdAndSessionIdAndDogId(spot.getId(), session.getId(), dog.getId())) {
                continue;
            }
            visitRepository.save(MarkingSpotVisit.builder()
                    .spot(spot)
                    .session(session)
                    .dog(dog)
                    .user(user)
                    .visitedAt(visitedAt)
                    .build());
            spot.recordVisit(visitedAt);
            created = true;
        }
        if (!created) {
            throw BusinessException.badRequest("이미 공유한 발자국입니다");
        }
        return MarkingSpotResponse.from(spot);
    }

    public MarkingSpotDetailResponse getDetail(Long userId, Long spotId) {
        MarkingSpot spot = spotRepository.findById(spotId)
                .orElseThrow(() -> BusinessException.notFound("발자국 스팟을 찾을 수 없습니다"));
        Set<Long> familyDogIds = visitRepository.findFamilyDogIdsBySpotId(spotId, userId);
        List<MarkingSpotVisitResponse> visits = visitRepository
                .findAllBySpotIdOrderByCreatedAtDesc(spotId, PageRequest.of(0, 30))
                .stream()
                .map(visit -> MarkingSpotVisitResponse.from(visit, familyDogIds.contains(visit.getDog().getId())))
                .toList();
        return new MarkingSpotDetailResponse(
                spot.getId(),
                spot.getLat(),
                spot.getLng(),
                spot.getVisitCount(),
                spot.getLastVisitedAt(),
                rainObservationService.lastRain(spot.getLat(), spot.getLng()),
                visits
        );
    }

    public List<MarkingSpotResponse> getSessionSpots(Long sessionId) {
        Map<Long, MarkingSpot> spotsById = new LinkedHashMap<>();
        visitRepository.findAllBySessionIdOrderByCreatedAtDesc(sessionId)
                .forEach(visit -> spotsById.putIfAbsent(visit.getSpot().getId(), visit.getSpot()));
        return spotsById.values().stream()
                .map(MarkingSpotResponse::from)
                .toList();
    }

    private List<Dog> accessibleDogs(Long userId, List<Long> dogIds) {
        Long householdId = householdService.findHouseholdIdByUserId(userId).getId();
        Set<Long> requestedIds = new HashSet<>(dogIds);
        return dogRepository.findAllById(requestedIds).stream()
                .filter(dog -> dog.getUser().getId().equals(userId)
                        || (householdId != null && dog.getHousehold() != null
                        && dog.getHousehold().getId().equals(householdId)))
                .toList();
    }

    private List<MarkingCandidate> mergeNearbyCandidates(List<MarkingCandidate> candidates) {
        List<MarkingCandidate> merged = new ArrayList<>();
        for (MarkingCandidate candidate : candidates) {
            OptionalInt index = findNearbyCandidate(merged, candidate);
            if (index.isPresent()) {
                MarkingCandidate current = merged.get(index.getAsInt());
                int candidateScore = baseCandidateScore(candidate);
                int currentScore = baseCandidateScore(current);
                if (candidateScore > currentScore
                        || (candidateScore == currentScore
                        && candidate.dwellSeconds() < current.dwellSeconds())) {
                    merged.set(index.getAsInt(), candidate);
                }
            } else {
                merged.add(candidate);
            }
        }
        return merged;
    }

    private OptionalInt findNearbyCandidate(List<MarkingCandidate> candidates, MarkingCandidate target) {
        for (int i = 0; i < candidates.size(); i++) {
            MarkingCandidate candidate = candidates.get(i);
            if (distanceMeters(candidate.lat(), candidate.lng(), target.lat(), target.lng()) <= 25) {
                return OptionalInt.of(i);
            }
        }
        return OptionalInt.empty();
    }

    private boolean movedBefore(List<WalkPointRequest> points, int index) {
        if (index == 0) {
            return false;
        }
        WalkPointRequest previous = points.get(index - 1);
        WalkPointRequest current = points.get(index);
        if (current.startsSegment()) return false;
        return distanceMeters(previous.lat(), previous.lng(), current.lat(), current.lng()) >= MIN_MOVE_BEFORE_METERS;
    }

    private boolean movedAfter(List<WalkPointRequest> points, int index) {
        if (index >= points.size() - 1) {
            return false;
        }
        WalkPointRequest current = points.get(index);
        WalkPointRequest next = points.get(index + 1);
        if (next.startsSegment()) return false;
        return distanceMeters(current.lat(), current.lng(), next.lat(), next.lng()) >= MIN_MOVE_AFTER_METERS;
    }

    private double averageLat(List<WalkPointRequest> points) {
        return points.stream().mapToDouble(WalkPointRequest::lat).average().orElse(0);
    }

    private double averageLng(List<WalkPointRequest> points) {
        return points.stream().mapToDouble(WalkPointRequest::lng).average().orElse(0);
    }

    private SnappedCoordinate snap(double lat, double lng) {
        double snappedLat = Math.round(lat / GRID_SIZE) * GRID_SIZE;
        double snappedLng = Math.round(lng / GRID_SIZE) * GRID_SIZE;
        return new SnappedCoordinate(snappedLat, snappedLng, gridKey(snappedLat, snappedLng));
    }

    private String gridKey(double lat, double lng) {
        long latKey = Math.round(lat / GRID_SIZE);
        long lngKey = Math.round(lng / GRID_SIZE);
        return latKey + ":" + lngKey;
    }

    private void validateCoordinate(double lat, double lng) {
        RequestLimits.validateLatLng(lat, lng);
    }

    private double distanceMeters(double lat1, double lng1, double lat2, double lng2) {
        double earthRadius = 6371000;
        double dLat = Math.toRadians(lat2 - lat1);
        double dLng = Math.toRadians(lng2 - lng1);
        double a = Math.sin(dLat / 2) * Math.sin(dLat / 2)
                + Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2))
                * Math.sin(dLng / 2) * Math.sin(dLng / 2);
        double c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
        return earthRadius * c;
    }

    private record MarkingCandidate(double lat, double lng, LocalDateTime detectedAt, int dwellSeconds, String source) {}

    private record ScoredCandidate(MarkingCandidate candidate, int score) {}

    private record SnappedCoordinate(double lat, double lng, String gridKey) {}
}
