package com.doggy.backend.domain.household.service;

import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.household.dto.CreateHouseholdRequest;
import com.doggy.backend.domain.household.dto.HouseholdIdCache;
import com.doggy.backend.domain.household.dto.HouseholdResponse;
import com.doggy.backend.domain.household.dto.JoinHouseholdRequest;
import com.doggy.backend.domain.household.dto.HouseholdJoinRequestResponse;
import com.doggy.backend.domain.household.entity.HouseholdJoinRequest;
import com.doggy.backend.domain.household.repository.HouseholdJoinRequestRepository;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.List;
import java.util.Optional;
import com.doggy.backend.domain.household.entity.Household;
import com.doggy.backend.domain.household.entity.HouseholdMember;
import com.doggy.backend.domain.household.entity.HouseholdMember.Role;
import com.doggy.backend.domain.household.repository.HouseholdMemberRepository;
import com.doggy.backend.domain.household.repository.HouseholdRepository;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.global.exception.BusinessException;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@RequiredArgsConstructor
public class HouseholdService {

    private final HouseholdRepository householdRepository;
    private final HouseholdMemberRepository householdMemberRepository;
    private final UserRepository userRepository;
    private final DogRepository dogRepository;
    private final HouseholdJoinRequestRepository joinRequestRepository;

    @Transactional(readOnly = true)
    public HouseholdIdCache findHouseholdIdByUserId(Long userId) {
        return householdRepository.findByUserId(userId)
                .map(household -> householdMemberRepository
                        .findByHouseholdIdAndUserId(household.getId(), userId)
                        .map(member -> new HouseholdIdCache(household.getId(), member.getJoinedAt()))
                        .orElseGet(() -> new HouseholdIdCache(null, null)))
                .orElseGet(() -> new HouseholdIdCache(null, null));
    }


    @Transactional
    public HouseholdResponse create(Long userId, CreateHouseholdRequest request) {
        if (householdRepository.findByUserId(userId).isPresent()) {
            throw BusinessException.badRequest("이미 가구에 속해 있습니다");
        }

        User user = lockUser(userId);
        ensureCanJoin(userId);

        Household household = Household.builder()
                .name(request.name())
                .build();
        householdRepository.save(household);

        HouseholdMember owner = HouseholdMember.builder()
                .household(household)
                .user(user)
                .role(Role.OWNER)
                .build();
        householdMemberRepository.save(owner);
        household.getMembers().add(owner);

        // 오너의 기존 강아지들을 가구에 연결
        dogRepository.findAllByUserId(userId).forEach(dog -> dog.assignHousehold(household));

        return response(household, userId);
    }

    @Transactional(readOnly = true)
    public HouseholdResponse getMyHousehold(Long userId) {
        Household household = householdRepository.findByUserId(userId)
                .orElseThrow(() -> BusinessException.notFound("가구를 찾을 수 없습니다"));
        return response(household, userId);
    }

    @Transactional
    public HouseholdJoinRequestResponse join(Long userId, JoinHouseholdRequest request) {
        if (householdRepository.findByUserId(userId).isPresent()) {
            throw BusinessException.badRequest("이미 가구에 속해 있습니다");
        }
        Household household = householdRepository.findByInviteCodeForUpdate(request.inviteCode().toUpperCase())
                .filter(Household::hasValidInviteCode)
                .orElseThrow(() -> BusinessException.notFound("유효하지 않거나 만료된 초대 코드입니다"));
        User user = lockUser(userId);
        ensureCanJoin(userId);
        if (!household.hasValidInviteCode()) {
            throw BusinessException.notFound("유효하지 않거나 만료된 초대 코드입니다");
        }
        HouseholdJoinRequest pending = joinRequestRepository.save(new HouseholdJoinRequest(household, user));
        household.revokeInviteCode();
        return HouseholdJoinRequestResponse.from(pending);
    }

    @Transactional(readOnly = true)
    public Optional<HouseholdJoinRequestResponse> getJoinRequest(Long userId) {
        return joinRequestRepository.findByUserId(userId)
                .filter(request -> !request.isExpired()).map(HouseholdJoinRequestResponse::from);
    }

    @Transactional
    public void cancelJoinRequest(Long userId) {
        var pending = joinRequestRepository.findByUserId(userId);
        if (pending.isEmpty()) return;
        Long householdId = pending.get().getHousehold().getId();
        lockHousehold(householdId);
        joinRequestRepository.findByIdAndHouseholdId(pending.get().getId(), householdId)
                .ifPresent(joinRequestRepository::delete);
    }

    @Transactional
    public HouseholdResponse approveJoinRequest(Long userId, Long requestId) {
        Household household = findHouseholdForUpdate(userId);
        requireOwner(household, userId);
        HouseholdJoinRequest pending = findJoinRequest(household, requestId);
        User applicant = lockUser(pending.getUser().getId());
        if (pending.isExpired()) throw BusinessException.badRequest("만료된 가입 신청입니다");
        if (householdRepository.findByUserId(applicant.getId()).isPresent()) {
            throw BusinessException.badRequest("이미 다른 가족에 가입한 사용자입니다");
        }
        HouseholdMember member = HouseholdMember.builder().household(household)
                .user(applicant).role(Role.MEMBER).build();
        householdMemberRepository.save(member);
        household.getMembers().add(member);
        dogRepository.findAllByUserId(applicant.getId()).forEach(dog -> dog.assignHousehold(household));
        joinRequestRepository.delete(pending);
        joinRequestRepository.flush();
        return response(household, userId);
    }

    @Transactional
    public HouseholdResponse rejectJoinRequest(Long userId, Long requestId) {
        Household household = findHouseholdForUpdate(userId);
        requireOwner(household, userId);
        joinRequestRepository.delete(findJoinRequest(household, requestId));
        joinRequestRepository.flush();
        return response(household, userId);
    }

    @Transactional
    public HouseholdResponse removeMember(Long userId, Long targetUserId) {
        Household household = findHouseholdForUpdate(userId);
        requireOwner(household, userId);
        HouseholdMember target = householdMemberRepository
                .findByHouseholdIdAndUserId(household.getId(), targetUserId)
                .orElseThrow(() -> BusinessException.notFound("가족 구성원을 찾을 수 없습니다"));
        if (target.getRole() == Role.OWNER || userId.equals(targetUserId)) {
            throw BusinessException.badRequest("관리자는 내보낼 수 없습니다. 먼저 권한을 위임해 주세요");
        }
        household.getMembers().remove(target);
        dogRepository.findAllByUserId(targetUserId).forEach(dog -> dog.assignHousehold(null));
        household.revokeInviteCode();
        householdMemberRepository.flush();
        return response(household, userId);
    }

    private HouseholdJoinRequest findJoinRequest(Household household, Long requestId) {
        return joinRequestRepository.findByIdAndHouseholdId(requestId, household.getId())
                .orElseThrow(() -> BusinessException.notFound("가입 신청을 찾을 수 없습니다"));
    }

    private void requireOwner(Household household, Long userId) {
        var member = householdMemberRepository.findByHouseholdIdAndUserId(household.getId(), userId);
        if (member.isEmpty() || member.get().getRole() != Role.OWNER) {
            throw BusinessException.forbidden("가족 관리자만 처리할 수 있습니다");
        }
    }

    private User lockUser(Long userId) {
        return userRepository.findByIdForUpdate(userId)
                .orElseThrow(() -> BusinessException.notFound("유저를 찾을 수 없습니다"));
    }

    private void ensureCanJoin(Long userId) {
        if (householdRepository.findByUserId(userId).isPresent()) {
            throw BusinessException.badRequest("이미 가구에 속해 있습니다");
        }
        joinRequestRepository.findByUserId(userId).ifPresent(pending -> {
            if (!pending.isExpired()) throw BusinessException.badRequest("이미 승인 대기 중인 가입 신청이 있습니다");
            joinRequestRepository.delete(pending);
            joinRequestRepository.flush();
        });
    }

    private HouseholdResponse response(Household household, Long userId) {
        boolean owner = household.getMembers().stream().anyMatch(member ->
                member.getUser().getId().equals(userId) && member.getRole() == Role.OWNER);
        var requests = owner ? joinRequestRepository.findAllByHouseholdIdAndExpiresAtAfterOrderByCreatedAtAsc(
                household.getId(), LocalDateTime.now(ZoneId.of("Asia/Seoul"))) : List.<HouseholdJoinRequest>of();
        return HouseholdResponse.from(household, userId, requests);
    }

    @Transactional
    public String refreshInviteCode(Long userId) {
        Household household = findHouseholdForUpdate(userId);

        HouseholdMember member = householdMemberRepository
                .findByHouseholdIdAndUserId(household.getId(), userId)
                .orElseThrow(() -> BusinessException.forbidden("권한이 없습니다"));

        if (member.getRole() != Role.OWNER) {
            throw BusinessException.forbidden("오너만 초대 코드를 재발급할 수 있습니다");
        }

        household.refreshInviteCode();
        return household.getInviteCode();
    }

    @Transactional
    public HouseholdResponse transferOwner(Long userId, Long targetUserId) {
        Household household = findHouseholdForUpdate(userId);
        HouseholdMember owner = householdMemberRepository
                .findByHouseholdIdAndUserId(household.getId(), userId)
                .orElseThrow(() -> BusinessException.forbidden("가족 관리자만 위임할 수 있습니다"));
        if (owner.getRole() != Role.OWNER) {
            throw BusinessException.forbidden("가족 관리자만 위임할 수 있습니다");
        }
        if (userId.equals(targetUserId)) {
            throw BusinessException.badRequest("다른 가족 구성원을 선택해 주세요");
        }
        HouseholdMember target = householdMemberRepository
                .findByHouseholdIdAndUserId(household.getId(), targetUserId)
                .orElseThrow(() -> BusinessException.notFound("같은 가족의 구성원을 선택해 주세요"));
        if (target.getRole() != Role.MEMBER) {
            throw BusinessException.badRequest("일반 구성원에게만 위임할 수 있습니다");
        }
        owner.changeRole(Role.MEMBER);
        target.changeRole(Role.OWNER);
        household.revokeInviteCode();
        return response(household, userId);
    }

    private Household findHouseholdForUpdate(Long userId) {
        Long householdId = householdRepository.findByUserId(userId)
                .orElseThrow(() -> BusinessException.notFound("가구를 찾을 수 없습니다")).getId();
        return lockHousehold(householdId);
    }

    private Household lockHousehold(Long householdId) {
        return householdRepository.findByIdForUpdate(householdId)
                .orElseThrow(() -> BusinessException.notFound("가구를 찾을 수 없습니다"));
    }

    @Transactional
    public void leave(Long userId) {
        Household household = findHouseholdForUpdate(userId);

        HouseholdMember member = householdMemberRepository
                .findByHouseholdIdAndUserId(household.getId(), userId)
                .orElseThrow(() -> BusinessException.notFound("가구 멤버를 찾을 수 없습니다"));

        if (member.getRole() == Role.OWNER && household.getMembers().size() > 1) {
            throw BusinessException.badRequest("다른 멤버가 있을 때 오너는 탈퇴할 수 없습니다. 가족 관리에서 관리자 권한을 위임해 주세요");
        }

        household.getMembers().remove(member);
        household.revokeInviteCode();

        // 탈퇴한 유저의 강아지에서 가구 연결 해제
        dogRepository.findAllByUserId(userId).forEach(dog -> dog.assignHousehold(null));

        // 멤버가 아무도 없으면 가구 삭제 (delete 후 DB 기준으로 카운트)
        long remaining = householdMemberRepository.countByHouseholdId(household.getId());
        if (remaining == 0) {
            householdRepository.delete(household);
        }
    }
}
