package com.doggy.backend.domain.walk.service;

import org.junit.jupiter.api.Test;
import java.time.Instant;
import static org.assertj.core.api.Assertions.*;

class WalkProximityPolicyTest {
    private final Instant t = Instant.parse("2026-12-17T06:00:00Z");

    @Test void clearCloseFixAlertsImmediatelyButBoundaryNeedsANewMeasurement() {
        assertThat(WalkProximityPolicy.observe(null, 20, 5.0, 5.0, t, t, t).entered()).isTrue();
        var pending = WalkProximityPolicy.observe(null, 48, 5.0, 5.0, t, t, t);
        assertThat(pending.entered()).isFalse();
        assertThat(WalkProximityPolicy.observe(pending.state(), 48, 5.0, 5.0, t, t, t.plusSeconds(10)).entered()).isFalse();
        var onlyOneNew = WalkProximityPolicy.observe(pending.state(), 49, 5.0, 5.0, t.plusSeconds(10), t, t.plusSeconds(10));
        assertThat(onlyOneNew.entered()).isFalse();
        assertThat(WalkProximityPolicy.observe(onlyOneNew.state(), 49, 5.0, 5.0, t.plusSeconds(10), t.plusSeconds(10), t.plusSeconds(10)).entered()).isTrue();
    }

    @Test void alternatingBoundaryNoiseNeverBecomesAnEncounter() {
        WalkProximityPolicy.State state = null;
        double[] distances = {49, 51, 48, 52, 49, 51};
        for (int i = 0; i < distances.length; i++) {
            Instant at = t.plusSeconds(i * 5L);
            var next = WalkProximityPolicy.observe(state, distances[i], 8.0, 8.0, at, at, at);
            assertThat(next.entered()).isFalse();
            state = next.state();
        }
    }

    @Test void poorOrExpiredBoundaryEvidenceDoesNotQualify() {
        var poor = WalkProximityPolicy.observe(null, 35, 35.0, 35.0, t, t, t);
        assertThat(WalkProximityPolicy.observe(poor.state(), 35, 35.0, 35.0, t.plusSeconds(10), t, t.plusSeconds(10)).entered()).isFalse();
        var pending = WalkProximityPolicy.observe(null, 48, 5.0, 5.0, t, t, t);
        assertThat(WalkProximityPolicy.observe(pending.state(), 48, 5.0, 5.0, t.plusSeconds(21), t, t.plusSeconds(21)).entered()).isFalse();
        assertThat(WalkProximityPolicy.observe(poor.state(), 20, 5.0, 5.0, t.plusSeconds(10), t, t.plusSeconds(10)).entered()).isTrue();
    }

    @Test void continuousMeetingDoesNotAlertEveryFiveMinutesAndClearDepartureRearmsIt() {
        var state = WalkProximityPolicy.observe(null, 20, 5.0, 5.0, t, t, t).state();
        for (int i = 1; i <= 36; i++) {
            Instant at = t.plusSeconds(i * 10L);
            var next = WalkProximityPolicy.observe(state, 55, 5.0, 5.0, at, at, at);
            assertThat(next.entered()).isFalse();
            assertThat(next.state().inside()).isTrue();
            state = next.state();
        }
        Instant awayAt = t.plusSeconds(370);
        var away = WalkProximityPolicy.observe(state, 90, 5.0, 5.0, awayAt, awayAt, awayAt);
        assertThat(away.state().inside()).isFalse();
        Instant returnAt = awayAt.plusSeconds(10);
        assertThat(WalkProximityPolicy.observe(away.state(), 20, 5.0, 5.0, returnAt, returnAt, returnAt).entered()).isTrue();
    }

    @Test void outOfOrderPairObservationDoesNotUndoCurrentState() {
        var state = WalkProximityPolicy.observe(null, 20, 5.0, 5.0, t, t, t).state();
        var old = WalkProximityPolicy.observe(state, 120, 5.0, 5.0, t.minusSeconds(5), t, t.plusSeconds(1));
        assertThat(old.state()).isEqualTo(state);
        assertThat(old.entered()).isFalse();
    }
}
