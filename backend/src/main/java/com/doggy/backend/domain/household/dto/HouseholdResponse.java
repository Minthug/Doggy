package com.doggy.backend.domain.household.dto;

import com.doggy.backend.domain.household.entity.Household;
import com.doggy.backend.domain.household.entity.HouseholdMember;

import java.util.List;
import java.time.LocalDateTime;
import com.doggy.backend.domain.household.entity.HouseholdJoinRequest;

public record HouseholdResponse(
        Long id,
        String name,
        String inviteCode,
        List<MemberInfo> members,
        LocalDateTime inviteCodeExpiresAt,
        List<JoinRequestInfo> joinRequests
) {
    public record MemberInfo(
            Long userId,
            String nickname,
            String profileImage,
            String role
    ) {
        public static MemberInfo from(HouseholdMember m) {
            return new MemberInfo(
                    m.getUser().getId(),
                    m.getUser().getNickname(),
                    m.getUser().getProfileImage(),
                    m.getRole().name()
            );
        }
    }

    public record JoinRequestInfo(Long id, Long userId, String nickname, LocalDateTime createdAt) {
        public static JoinRequestInfo from(HouseholdJoinRequest request) {
            return new JoinRequestInfo(request.getId(), request.getUser().getId(), request.getUser().getNickname(), request.getCreatedAt());
        }
    }

    public static HouseholdResponse from(Household h, Long viewerId, List<HouseholdJoinRequest> requests) {
        boolean owner = h.getMembers().stream().anyMatch(m -> m.getUser().getId().equals(viewerId)
                && m.getRole() == HouseholdMember.Role.OWNER);
        return new HouseholdResponse(
                h.getId(), h.getName(),
                owner && h.hasValidInviteCode() ? h.getInviteCode() : null,
                h.getMembers().stream().map(MemberInfo::from).toList(),
                owner ? h.getInviteCodeExpiresAt() : null,
                owner ? requests.stream().map(JoinRequestInfo::from).toList() : List.of()
        );
    }
}
