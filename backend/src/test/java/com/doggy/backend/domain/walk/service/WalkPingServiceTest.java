package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.dog.entity.Dog;
import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.dog.repository.DogFavoriteRepository;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.walk.entity.WalkSession;
import com.doggy.backend.domain.walk.entity.WalkLocation;
import com.doggy.backend.domain.walk.repository.*;
import com.doggy.backend.global.fcm.PingDeliveryService;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.*;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.util.ReflectionTestUtils;
import java.time.LocalDateTime;
import java.util.*;
import static org.mockito.Mockito.*;
import static org.mockito.ArgumentMatchers.*;
import static org.assertj.core.api.Assertions.*;

@ExtendWith(MockitoExtension.class)
class WalkPingServiceTest {
    @Mock WalkSessionRepository sessions;
    @Mock WalkLocationRepository locations;
    @Mock WalkPingLogRepository logs;
    @Mock DogRepository dogs;
    @Mock DogFavoriteRepository favorites;
    @Mock PingDeliveryService delivery;
    @Mock WalkProximityService proximity;
    @InjectMocks WalkPingService service;

    private WalkSession session(long id, long userId) {
        var user = User.builder().nickname("test").build();
        ReflectionTestUtils.setField(user, "id", userId);
        ReflectionTestUtils.setField(user, "fcmToken", "test-device-" + userId);
        var session = WalkSession.builder().user(user).startedAt(LocalDateTime.now()).build();
        ReflectionTestUtils.setField(session, "id", id);
        return session;
    }
    private Dog dog(long id, User user) {
        var dog = Dog.builder().user(user).name("test").build();
        ReflectionTestUtils.setField(dog, "id", id);
        return dog;
    }

    @Test void pausedWalkCannotUpdateLocationOrTriggerAlert() {
        var walk = session(1, 1);
        walk.pause(LocalDateTime.now());
        when(sessions.findById(1L)).thenReturn(Optional.of(walk));
        assertThatThrownBy(() -> service.updateLocationAndPing(1L, 1L, 0, -140)).hasMessageContaining("진행 중");
        verifyNoInteractions(locations, logs, delivery);
    }

    @Test void countsOnlyWalkingDogsAndOnlyWinningRequestSendsBothNotifications() {
        var me = session(1, 1);
        var other = session(2, 2);
        me.setDogs(List.of(dog(1, me.getUser())));
        other.setDogs(List.of(dog(2, other.getUser()), dog(3, other.getUser())));
        var nearby = WalkLocation.builder().walkSession(other).lat(0.0001).lng(-140.0).build();
        when(sessions.findById(1L)).thenReturn(Optional.of(me));
        when(locations.findByWalkSession_Id(1L)).thenReturn(Optional.empty());
        when(locations.findNearby(eq(1L), eq(0.0), eq(-140.0), eq(150.0), any())).thenReturn(List.of(nearby));
        when(locations.findBySessionIdsWithUser(any())).thenReturn(List.of(nearby));
        when(proximity.entered(any(), any(), any())).thenReturn(true, false);
        when(logs.claimEncounter(eq(1L), eq(2L), any(), any())).thenReturn(1);
        var log = com.doggy.backend.domain.walk.entity.WalkPingLog.builder().sessionAId(1L).sessionBId(2L).build();
        when(logs.findRecentBySessionIds(any(), any())).thenReturn(List.of(log));
        var first = service.updateLocationAndPing(1L, 1L, 0, -140, 2);
        var retry = service.updateLocationAndPing(1L, 1L, 0, -140, 2);
        assertThat(first).hasSize(1);
        assertThat(first.getFirst().title()).contains("2마리");
        assertThat(first.getFirst().encounterId()).isEqualTo(retry.getFirst().encounterId());
        verify(delivery).sendAfterCommit(eq("test-device-1"), argThat(a -> a.title().contains("2마리")), eq(true));
        verify(delivery).sendAfterCommit(eq("test-device-2"), any(), eq(false));
        verifyNoMoreInteractions(delivery);
        verifyNoInteractions(dogs);
    }
}
