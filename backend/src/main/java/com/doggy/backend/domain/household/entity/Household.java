package com.doggy.backend.domain.household.entity;

import com.doggy.backend.global.common.BaseEntity;
import jakarta.persistence.*;
import lombok.AccessLevel;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;

import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.List;

@Entity
@Table(name = "households")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
public class Household extends BaseEntity {

    private static final SecureRandom INVITE_RANDOM = new SecureRandom();

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, length = 50)
    private String name;

    @Column(nullable = false, unique = true, length = 20)
    private String inviteCode;

    private LocalDateTime inviteCodeExpiresAt;

    @OneToMany(mappedBy = "household", cascade = CascadeType.ALL, orphanRemoval = true)
    private List<HouseholdMember> members = new ArrayList<>();

    @Builder
    public Household(String name) {
        this.name = name;
        this.inviteCode = generateCode();
        this.inviteCodeExpiresAt = LocalDateTime.now(ZoneId.of("Asia/Seoul")).plusMinutes(30);
    }

    public void refreshInviteCode() {
        this.inviteCode = generateCode();
        this.inviteCodeExpiresAt = LocalDateTime.now(ZoneId.of("Asia/Seoul")).plusMinutes(30);
    }

    public boolean hasValidInviteCode() {
        return inviteCodeExpiresAt != null
                && inviteCodeExpiresAt.isAfter(LocalDateTime.now(ZoneId.of("Asia/Seoul")));
    }

    public void revokeInviteCode() {
        inviteCodeExpiresAt = null;
    }

    private static String generateCode() {
        byte[] bytes = new byte[10];
        INVITE_RANDOM.nextBytes(bytes);
        return HexFormat.of().withUpperCase().formatHex(bytes);
    }
}
