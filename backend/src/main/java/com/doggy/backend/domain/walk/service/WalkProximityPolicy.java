package com.doggy.backend.domain.walk.service;

import java.time.Duration;
import java.time.Instant;

/** GPS accuracy is an estimate, not a guaranteed bound on the true position. */
public final class WalkProximityPolicy {
    public static final double ENTER_METERS = 50;
    public static final double EXIT_METERS = 70;
    public record State(boolean inside, Instant pendingAt, Instant fixA, Instant fixB, Instant lastSeen) {}
    public record Decision(State state, boolean entered) {}

    private WalkProximityPolicy() {}

    public static Decision observe(State previous, double distance, Double accuracyA, Double accuracyB,
                                   Instant fixA, Instant fixB, Instant now) {
        if (previous != null && (earlier(fixA, previous.fixA()) || earlier(fixB, previous.fixB()))) {
            return new Decision(previous, false);
        }
        State current = previous;
        if (current == null || Duration.between(current.lastSeen(), now).compareTo(Duration.ofSeconds(45)) > 0) {
            current = new State(false, null, null, null, now);
        }
        boolean known = accuracyA != null && accuracyB != null;
        double uncertainty = known ? accuracyA + accuracyB : 0;
        if (current.inside()) {
            boolean outside = distance - uncertainty >= EXIT_METERS;
            return new Decision(new State(!outside, null, fixA, fixB, now), false);
        }
        if (distance > ENTER_METERS) {
            return new Decision(new State(false, null, fixA, fixB, now), false);
        }
        // Old clients without quality metadata retain the nominal-radius behavior.
        boolean strong = !known || distance + uncertainty <= ENTER_METERS;
        boolean newFix = later(fixA, current.fixA()) && later(fixB, current.fixB());
        long waitMillis = current.pendingAt() == null ? -1 : Duration.between(current.pendingAt(), now).toMillis();
        boolean confirmed = known && accuracyA <= 20 && accuracyB <= 20 && newFix
                && waitMillis >= 3000 && waitMillis <= 20000;
        if (strong || confirmed) {
            return new Decision(new State(true, null, fixA, fixB, now), true);
        }
        Instant pending = known && accuracyA <= 20 && accuracyB <= 20
                ? current.pendingAt() != null && waitMillis <= 20000 ? current.pendingAt() : now : null;
        // Keep the first pair as the baseline until both devices have measured again.
        boolean keepBaseline = pending != null && pending.equals(current.pendingAt());
        return new Decision(new State(false, pending, keepBaseline ? current.fixA() : fixA,
                keepBaseline ? current.fixB() : fixB, now), false);
    }

    private static boolean earlier(Instant value, Instant previous) { return previous != null && value.isBefore(previous); }
    private static boolean later(Instant value, Instant previous) { return previous == null || value.isAfter(previous); }

    public static double distance(double latA, double lngA, double latB, double lngB) {
        double dLat = Math.toRadians(latB - latA), dLng = Math.toRadians(lngB - lngA);
        double a = Math.pow(Math.sin(dLat / 2), 2) + Math.cos(Math.toRadians(latA))
                * Math.cos(Math.toRadians(latB)) * Math.pow(Math.sin(dLng / 2), 2);
        return 6371000 * 2 * Math.asin(Math.sqrt(Math.min(1, Math.max(0, a))));
    }
}
