package com.doggy.backend.domain.walk.entity;

import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDateTime;

@Entity
@Table(name = "walk_locations")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
public class WalkLocation {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "walk_session_id", nullable = false, unique = true)
    private WalkSession walkSession;

    @Column(nullable = false)
    private Double lat;

    @Column(nullable = false)
    private Double lng;

    @Column(nullable = false)
    private LocalDateTime updatedAt;

    @Column(nullable = false)
    private int alertDeliveryVersion;

    private Double accuracyMeters;
    private java.time.Instant recordedAt;
    @Column(nullable = false)
    private boolean proximityEligible = true;

    public void acceptFix(double lat, double lng, Double accuracy, java.time.Instant measuredAt) {
        update(lat, lng);
        this.accuracyMeters = accuracy;
        this.recordedAt = measuredAt;
        this.proximityEligible = true;
    }

    public void rejectFix() { this.proximityEligible = false; }

    public void setAlertDeliveryVersion(int version) { this.alertDeliveryVersion = version; }

    @Builder
    public WalkLocation(WalkSession walkSession, Double lat, Double lng) {
        this.walkSession = walkSession;
        this.lat = lat;
        this.lng = lng;
        this.updatedAt = LocalDateTime.now();
    }

    public void update(Double lat, Double lng) {
        this.lat = lat;
        this.lng = lng;
        this.updatedAt = LocalDateTime.now();
    }
}
