package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.dog.entity.Dog;
import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.household.service.HouseholdService;
import com.doggy.backend.domain.user.repository.PushSettingRepository;
import com.doggy.backend.global.fcm.FcmService;
import lombok.extern.slf4j.Slf4j;
import com.doggy.backend.domain.walk.dto.MonthlyMedalProgressResponse;
import com.doggy.backend.domain.walk.dto.MonthlyWalkMedalResponse;
import com.doggy.backend.domain.walk.repository.WalkSessionRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.time.ZoneId;
import java.util.Comparator;
import java.util.List;
import java.util.Set;

@Service
@Slf4j
@RequiredArgsConstructor
public class MonthlyWalkMedalService {
    private static final ZoneId ZONE = ZoneId.of("Asia/Seoul");
    private final JdbcTemplate jdbc;
    private final WalkSessionRepository walks;
    private final DogRepository dogs;
    private final HouseholdService households;
    private final PushSettingRepository pushSettings;
    private final FcmService fcm;

    @Transactional(readOnly = true)
    public List<MonthlyWalkMedalResponse> list(Long userId) {
        return jdbc.query("SELECT * FROM monthly_walk_medals WHERE user_id = ? ORDER BY year DESC, month DESC",
                MonthlyWalkMedalService::map, userId);
    }

    @Transactional
    public MonthlyMedalProgressResponse check(Long userId) {
        return award(userId, YearMonth.now(ZONE));
    }

    @Transactional
    public void awardForWalk(Long userId, Long householdId, YearMonth month) {
        var userIds = new java.util.TreeSet<Long>();
        userIds.add(userId);
        if (householdId != null) {
            userIds.addAll(jdbc.queryForList("SELECT user_id FROM household_members WHERE household_id = ?",
                    Long.class, householdId));
        }
        for (Long memberId : userIds) award(memberId, month);
    }

    @Transactional
    public MonthlyMedalProgressResponse award(Long userId, YearMonth month) {
        var household = households.findHouseholdIdByUserId(userId);
        Long householdId = household == null ? null : household.getId();
        var availableDogs = householdId == null ? dogs.findAllByUserId(userId)
                : dogs.findAllAccessibleDogs(userId, householdId);
        var dog = availableDogs.stream().min(Comparator.comparing(Dog::getId)).orElse(null);
        var stats = walks.findPeriodStats(userId, householdId, month.atDay(1), month.plusMonths(1).atDay(1));
        long distance = stats.getTotalDistanceMeters();
        int target = dog == null ? 0 : dailyTargetMeters(dog) * month.lengthOfMonth();
        if (target > 0 && distance >= target) {
            // 지급 당시 이름과 목표를 보존하고 동시 요청·재시도에도 한 달에 하나만 지급한다.
            int created = jdbc.update("""
                    INSERT INTO monthly_walk_medals(user_id, year, month, dog_name, target_meters, distance_meters, earned_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (user_id, year, month) DO NOTHING
                    """, userId, month.getYear(), month.getMonthValue(), dog.getName(), target, distance, LocalDateTime.now(ZONE));
            if (created > 0) notifyAward(userId, dog.getName(), month.getMonthValue());
        }
        var earned = jdbc.query("SELECT * FROM monthly_walk_medals WHERE user_id = ? AND year = ? AND month = ?",
                MonthlyWalkMedalService::map, userId, month.getYear(), month.getMonthValue());
        var medal = earned.isEmpty() ? null : earned.getFirst();
        return new MonthlyMedalProgressResponse(month.getYear(), month.getMonthValue(),
                medal != null ? medal.dogName() : dog == null ? null : dog.getName(),
                medal != null ? medal.targetMeters() : target, distance, medal);
    }

    private void notifyAward(Long userId, String dogName, int month) {
        try {
            pushSettings.findByUserId(userId).ifPresent(setting -> {
                String token = setting.getUser().getFcmToken();
                if (setting.isWalkReminderEnabled() && token != null && !token.isBlank()) {
                    fcm.sendToToken(token, "🎉 월간 산책 메달 획득!",
                            dogName + "와 함께 " + month + "월 산책 목표를 달성했어요!", FcmService.Channel.ACHIEVEMENT);
                }
            });
        } catch (Exception e) {
            log.warn("산책 메달 알림 전송 실패: userId={}", userId);
        }
    }

    // 앱의 BreedWalkGuide와 같은 일일 최소 거리. 공백을 제거한 견종명으로 비교한다.
    static int dailyTargetMeters(Dog dog) {
        String breed = dog.getBreed() == null ? "" : dog.getBreed().replaceAll("\\s+", "");
        if (Set.of("보더콜리", "도베르만", "도베르만핀셔", "달마시안", "비즐라", "와이마라너").contains(breed)) return 8000;
        if (Set.of("프렌치불도그", "불도그", "퍼그", "시추", "페키니즈", "보스턴테리어").contains(breed)) return 1000;
        if (Set.of("치와와", "포메라니안", "말티즈", "말티푸", "요크셔테리어", "닥스훈트", "파피용", "토이푸들", "미니어처푸들", "스피츠").contains(breed)) return 1500;
        if (Set.of("비글", "웰시코기", "코카스파니엘", "샤페이", "바센지", "삽살개", "진돗개").contains(breed)) return 3000;
        if (Set.of("시베리안허스키", "아키타", "샤모예드", "풍산개", "골든리트리버", "래브라도리트리버", "저먼셰퍼드", "로트와일러", "복서", "그레이트데인", "세인트버나드", "말라뮤트", "알래스칸말라뮤트").contains(breed)) return 5000;
        if (dog.getWeightKg() == null) return 3000;
        double weight = dog.getWeightKg().doubleValue();
        return weight <= 10 ? 1500 : weight <= 25 ? 3000 : 5000;
    }

    private static MonthlyWalkMedalResponse map(ResultSet rs, int row) throws SQLException {
        return new MonthlyWalkMedalResponse(rs.getLong("id"), rs.getInt("year"), rs.getInt("month"),
                rs.getString("dog_name"), rs.getInt("target_meters"), rs.getLong("distance_meters"),
                rs.getTimestamp("earned_at").toLocalDateTime());
    }
}
