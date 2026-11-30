package com.doggy.backend.domain.household.entity;

import com.doggy.backend.domain.user.entity.User;
import jakarta.persistence.*;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import java.time.LocalDateTime;
import java.time.ZoneId;

@Entity
@Table(name = "household_join_requests")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
public class HouseholdJoinRequest {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    private Household household;
    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", unique = true, nullable = false)
    private User user;
    @Column(nullable = false)
    private LocalDateTime createdAt;
    @Column(nullable = false)
    private LocalDateTime expiresAt;

    public HouseholdJoinRequest(Household household, User user) {
        this.household = household;
        this.user = user;
        this.createdAt = LocalDateTime.now(ZoneId.of("Asia/Seoul"));
        this.expiresAt = createdAt.plusHours(24);
    }

    public boolean isExpired() {
        return !expiresAt.isAfter(LocalDateTime.now(ZoneId.of("Asia/Seoul")));
    }
}
