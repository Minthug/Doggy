package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.dog.entity.Dog;
import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.household.dto.HouseholdIdCache;
import com.doggy.backend.domain.household.service.HouseholdService;
import com.doggy.backend.domain.user.repository.PushSettingRepository;
import com.doggy.backend.domain.walk.dto.MonthlyWalkMedalResponse;
import com.doggy.backend.domain.walk.repository.TodayWalkStatsProjection;
import com.doggy.backend.domain.walk.repository.WalkSessionRepository;
import com.doggy.backend.global.fcm.FcmService;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.test.util.ReflectionTestUtils;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class MonthlyWalkMedalServiceTest {
    @Mock JdbcTemplate jdbc;
    @Mock WalkSessionRepository walks;
    @Mock DogRepository dogs;
    @Mock HouseholdService households;
    @Mock PushSettingRepository pushSettings;
    @Mock FcmService fcm;
    @InjectMocks MonthlyWalkMedalService service;

    private Dog dog(String breed, double kg) {
        var dog = Dog.builder().name("보리").breed(breed).weightKg(BigDecimal.valueOf(kg)).build();
        ReflectionTestUtils.setField(dog, "id", 1L);
        return dog;
    }

    private void stats(YearMonth month, long distance) {
        var stats = mock(TodayWalkStatsProjection.class);
        when(stats.getTotalDistanceMeters()).thenReturn(distance);
        when(walks.findPeriodStats(7L, null, month.atDay(1), month.plusMonths(1).atDay(1))).thenReturn(stats);
    }

    @Test void exactGoalUsesActualDaysInMonth() {
        var month = YearMonth.of(2028, 2);
        when(dogs.findAllByUserId(7L)).thenReturn(List.of(dog("말티푸", 5)));
        stats(month, 43500);
        var result = service.award(7L, month);
        assertThat(result.targetMeters()).isEqualTo(43500);
        verify(jdbc).update(contains("ON CONFLICT"), eq(7L), eq(2028), eq(2), eq("보리"), eq(43500), eq(43500L), any(LocalDateTime.class));
    }

    @Test void belowGoalDoesNotAward() {
        var month = YearMonth.of(2026, 12);
        when(dogs.findAllByUserId(7L)).thenReturn(List.of(dog("말티푸", 5)));
        stats(month, 46499);
        assertThat(service.award(7L, month).medal()).isNull();
        verify(jdbc, never()).update(anyString(), any(Object[].class));
    }

    @Test void noDogDoesNotAwardEvenWithWalkDistance() {
        var month = YearMonth.of(2026, 12);
        when(dogs.findAllByUserId(7L)).thenReturn(List.of());
        stats(month, 100000);
        assertThat(service.award(7L, month).targetMeters()).isZero();
        verify(jdbc, never()).update(anyString(), any(Object[].class));
    }

    @Test void keepsEarnedNameAndGoalAfterDogChanges() {
        var month = YearMonth.of(2026, 12);
        when(dogs.findAllByUserId(7L)).thenReturn(List.of(dog("골든 리트리버", 30)));
        stats(month, 46500);
        var medal = new MonthlyWalkMedalResponse(1, 2026, 12, "예전 이름", 46500, 46500, LocalDateTime.of(2026, 12, 10, 12, 0));
        doReturn(List.of(medal)).when(jdbc).query(anyString(), any(RowMapper.class), eq(7L), eq(2026), eq(12));
        var result = service.award(7L, month);
        assertThat(result.dogName()).isEqualTo("예전 이름");
        assertThat(result.targetMeters()).isEqualTo(46500);
        assertThat(result.medal()).isEqualTo(medal);
    }

    @Test void householdAggregationUsesServerMembershipScope() {
        var month = YearMonth.of(2026, 12);
        when(households.findHouseholdIdByUserId(7L)).thenReturn(new HouseholdIdCache(9L));
        when(dogs.findAllAccessibleDogs(7L, 9L)).thenReturn(List.of(dog("시추", 5)));
        var stats = mock(TodayWalkStatsProjection.class);
        when(stats.getTotalDistanceMeters()).thenReturn(31000L);
        when(walks.findPeriodStats(7L, 9L, month.atDay(1), month.plusMonths(1).atDay(1))).thenReturn(stats);
        assertThat(service.award(7L, month).targetMeters()).isEqualTo(31000);
    }

    @Test void breedGuideMatchesSpacedNamesAndWeightFallback() {
        assertThat(MonthlyWalkMedalService.dailyTargetMeters(dog("보더 콜리", 12))).isEqualTo(8000);
        assertThat(MonthlyWalkMedalService.dailyTargetMeters(dog("보스턴 테리어", 12))).isEqualTo(1000);
        assertThat(MonthlyWalkMedalService.dailyTargetMeters(dog("믹스", 10))).isEqualTo(1500);
        assertThat(MonthlyWalkMedalService.dailyTargetMeters(dog("믹스", 25))).isEqualTo(3000);
        assertThat(MonthlyWalkMedalService.dailyTargetMeters(dog("믹스", 26))).isEqualTo(5000);
    }
}
