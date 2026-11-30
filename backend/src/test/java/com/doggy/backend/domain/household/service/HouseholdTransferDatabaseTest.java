package com.doggy.backend.domain.household.service;

import com.doggy.backend.domain.household.dto.CreateHouseholdRequest;
import com.doggy.backend.domain.household.dto.HouseholdResponse;
import com.doggy.backend.domain.household.dto.JoinHouseholdRequest;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.global.config.QueryDslConfig;
import com.doggy.backend.global.exception.BusinessException;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Import({HouseholdService.class, QueryDslConfig.class})
@TestPropertySource(properties = "spring.jpa.hibernate.ddl-auto=validate")
@Transactional(propagation = Propagation.NOT_SUPPORTED)
@EnabledIfEnvironmentVariable(named = "DOGGY_MARKING_TEST_DB_URL",
        matches = "jdbc:postgresql://(localhost|127\\.0\\.0\\.1):[0-9]+/doggy_marking_feedback_test")
class HouseholdTransferDatabaseTest {
    @Autowired HouseholdService service;
    @Autowired UserRepository users;
    @Autowired com.doggy.backend.domain.household.repository.HouseholdRepository households;
    @Autowired com.doggy.backend.domain.household.repository.HouseholdJoinRequestRepository requests;
    @Autowired com.doggy.backend.domain.dog.repository.DogRepository dogs;
    @Autowired com.doggy.backend.domain.walk.repository.WalkSessionRepository walks;

    @DynamicPropertySource
    static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", () -> System.getenv("DOGGY_MARKING_TEST_DB_URL"));
        registry.add("spring.datasource.username", () -> "doggy");
        registry.add("spring.datasource.password", () -> "doggy");
    }

    private record Family(Long owner, Long member, String inviteCode) {}

    private Family family() {
        Long owner = users.save(User.builder().nickname("transfer-owner").build()).getId();
        Long member = users.save(User.builder().nickname("transfer-member").build()).getId();
        var household = service.create(owner, new CreateHouseholdRequest("transfer-test"));
        var request = service.join(member, new JoinHouseholdRequest(household.inviteCode()));
        service.approveJoinRequest(owner, request.id());
        return new Family(owner, member, household.inviteCode());
    }

    @Test
    void transfersRoleAndAllowsPreviousOwnerToLeave() {
        var family = family();
        var response = service.transferOwner(family.owner(), family.member());
        assertOwner(response, family.member());
        assertThatThrownBy(() -> service.refreshInviteCode(family.owner())).isInstanceOf(BusinessException.class);
        assertThat(service.refreshInviteCode(family.member())).isNotEqualTo(family.inviteCode());
        service.leave(family.owner());
        var remaining = service.getMyHousehold(family.member());
        assertThat(remaining.members()).hasSize(1);
        assertOwner(remaining, family.member());
        assertThatThrownBy(() -> service.getMyHousehold(family.owner())).isInstanceOf(BusinessException.class);
    }

    @Test
    void rejectsNonOwnerSelfAndUnrelatedRecipientWithoutChangingRoles() {
        var family = family();
        var otherFamily = family();
        assertThatThrownBy(() -> service.transferOwner(family.member(), family.owner()))
                .hasMessageContaining("관리자만");
        assertThatThrownBy(() -> service.transferOwner(family.owner(), family.owner()))
                .hasMessageContaining("다른 가족 구성원");
        assertThatThrownBy(() -> service.transferOwner(family.owner(), otherFamily.member()))
                .hasMessageContaining("같은 가족");
        assertThatThrownBy(() -> service.transferOwner(otherFamily.owner(), family.member()))
                .hasMessageContaining("같은 가족");
        assertOwner(service.getMyHousehold(family.owner()), family.owner());
    }

    @Test
    void concurrentTransfersHaveExactlyOneWinnerAndOneOwner() throws Exception {
        var family = family();
        Long third = users.save(User.builder().nickname("transfer-third").build()).getId();
        var request = service.join(third, new JoinHouseholdRequest(service.refreshInviteCode(family.owner())));
        service.approveJoinRequest(family.owner(), request.id());
        var outcomes = concurrently(
                () -> service.transferOwner(family.owner(), family.member()),
                () -> service.transferOwner(family.owner(), third));
        assertThat(outcomes).containsExactlyInAnyOrder(true, false);
        var response = service.getMyHousehold(family.owner());
        assertThat(response.members().stream().filter(m -> m.role().equals("OWNER"))).hasSize(1);
        assertThat(response.members().stream().filter(m -> m.role().equals("OWNER")).findFirst().orElseThrow().userId())
                .isIn(family.member(), third);
    }

    @Test
    void recipientLeavingDuringTransferCannotLeaveFamilyWithoutAnOwner() throws Exception {
        var family = family();
        var outcomes = concurrently(
                () -> service.transferOwner(family.owner(), family.member()),
                () -> service.leave(family.member()));
        assertThat(outcomes).containsExactlyInAnyOrder(true, false);
        var response = service.getMyHousehold(family.owner());
        assertThat(response.members().stream().filter(m -> m.role().equals("OWNER"))).hasSize(1);
    }

    @Test
    void pendingApplicantHasNoFamilyAccessUntilApprovalAndReceivesNoInvitationSecrets() {
        Long owner = users.save(User.builder().nickname("admission-owner").build()).getId();
        Long applicant = users.save(User.builder().nickname("admission-applicant").build()).getId();
        var family = service.create(owner, new CreateHouseholdRequest("admission-test"));
        var dog = dogs.save(com.doggy.backend.domain.dog.entity.Dog.builder()
                .user(users.findById(applicant).orElseThrow()).name("신청자 반려견").build());
        var beforeApproval = com.doggy.backend.domain.walk.entity.WalkSession.builder()
                .user(users.findById(owner).orElseThrow()).householdId(family.id())
                .startedAt(java.time.LocalDateTime.now().minusMinutes(1)).build();
        beforeApproval.complete(java.time.LocalDateTime.now(), 100, 60);
        walks.save(beforeApproval);
        var pending = service.join(applicant, new JoinHouseholdRequest(family.inviteCode()));
        assertThat(service.findHouseholdIdByUserId(applicant).getId()).isNull();
        assertThatThrownBy(() -> service.getMyHousehold(applicant)).isInstanceOf(BusinessException.class);
        assertThat(dogs.findById(dog.getId()).orElseThrow().getHousehold()).isNull();
        assertThat(service.getMyHousehold(owner).members()).hasSize(1);
        assertThat(service.getMyHousehold(owner).joinRequests()).extracting(r -> r.id()).containsExactly(pending.id());
        assertPrivateWalkDenied(applicant, beforeApproval.getId());

        service.approveJoinRequest(owner, pending.id());
        var memberView = service.getMyHousehold(applicant);
        assertThat(memberView.inviteCode()).isNull();
        assertThat(memberView.inviteCodeExpiresAt()).isNull();
        assertThat(memberView.joinRequests()).isEmpty();
        assertThat(memberView.members()).hasSize(2);
        assertThat(service.getJoinRequest(applicant)).isEmpty();
        assertThat(dogs.findById(dog.getId()).orElseThrow().getHousehold().getId()).isEqualTo(family.id());
        assertPrivateWalkDenied(applicant, beforeApproval.getId());
    }

    @Test
    void removalRevokesMembershipPrivateWalkAccessAndUnusedInvitation() {
        var family = family();
        var household = service.getMyHousehold(family.owner());
        var unusedCode = service.refreshInviteCode(family.owner());
        var walk = com.doggy.backend.domain.walk.entity.WalkSession.builder()
                .user(users.findById(family.owner()).orElseThrow()).householdId(household.id())
                .startedAt(java.time.LocalDateTime.now().plusSeconds(1)).build();
        walk.complete(java.time.LocalDateTime.now().plusMinutes(1), 100, 60);
        walks.save(walk);
        var cache = service.findHouseholdIdByUserId(family.member());
        assertThat(walks.findAccessibleById(walk.getId(), family.member(), cache.getId(), cache.getJoinedAt(),
                java.time.LocalDateTime.now().minusDays(7), com.doggy.backend.domain.walk.entity.WalkSession.Status.COMPLETED)).isPresent();
        assertThatThrownBy(() -> service.removeMember(family.member(), family.owner())).hasMessageContaining("관리자만");
        assertThatThrownBy(() -> service.removeMember(family.owner(), family.owner())).hasMessageContaining("관리자는 내보낼 수 없습니다");
        var removed = service.removeMember(family.owner(), family.member());
        assertThat(removed.members()).hasSize(1);
        assertThat(service.findHouseholdIdByUserId(family.member()).getId()).isNull();
        assertPrivateWalkDenied(family.member(), walk.getId());
        assertThatThrownBy(() -> service.getMyHousehold(family.member())).isInstanceOf(BusinessException.class);
        assertThatThrownBy(() -> service.join(family.member(), new JoinHouseholdRequest(unusedCode)))
                .hasMessageContaining("초대 코드");
        var fresh = service.join(family.member(), new JoinHouseholdRequest(service.refreshInviteCode(family.owner())));
        assertThat(fresh.id()).isNotNull();
        assertThat(service.findHouseholdIdByUserId(family.member()).getId()).isNull();
    }

    @Test
    void invitationsExpireAreSingleUseAndRenewalRevokesOldCodes() {
        Long owner = users.save(User.builder().nickname("expiry-owner").build()).getId();
        Long applicant = users.save(User.builder().nickname("expiry-applicant").build()).getId();
        Long other = users.save(User.builder().nickname("expiry-other").build()).getId();
        var family = service.create(owner, new CreateHouseholdRequest("expiry-test"));
        var household = households.findById(family.id()).orElseThrow();
        org.springframework.test.util.ReflectionTestUtils.setField(household, "inviteCodeExpiresAt", java.time.LocalDateTime.now().minusDays(1));
        households.save(household);
        assertThatThrownBy(() -> service.join(applicant, new JoinHouseholdRequest(family.inviteCode())))
                .hasMessageContaining("초대 코드");
        var oldCode = service.refreshInviteCode(owner);
        var code = service.refreshInviteCode(owner);
        assertThatThrownBy(() -> service.join(applicant, new JoinHouseholdRequest(oldCode))).isInstanceOf(BusinessException.class);
        var pending = service.join(applicant, new JoinHouseholdRequest(code));
        assertThatThrownBy(() -> service.join(other, new JoinHouseholdRequest(code))).isInstanceOf(BusinessException.class);
        var request = requests.findById(pending.id()).orElseThrow();
        org.springframework.test.util.ReflectionTestUtils.setField(request, "expiresAt", java.time.LocalDateTime.now().minusDays(1));
        requests.save(request);
        assertThatThrownBy(() -> service.approveJoinRequest(owner, pending.id())).hasMessageContaining("만료된");
        assertThat(service.getJoinRequest(applicant)).isEmpty();
        var replacement = service.join(applicant, new JoinHouseholdRequest(service.refreshInviteCode(owner)));
        assertThat(replacement.id()).isNotEqualTo(pending.id());
    }

    @Test
    void onlyCurrentOwnerCanApproveOrRejectRequestsFromTheirOwnFamily() {
        var family = family();
        var otherFamily = family();
        Long applicant = users.save(User.builder().nickname("approval-target").build()).getId();
        var pending = service.join(applicant, new JoinHouseholdRequest(service.refreshInviteCode(family.owner())));
        assertThatThrownBy(() -> service.approveJoinRequest(family.member(), pending.id())).hasMessageContaining("관리자만");
        assertThatThrownBy(() -> service.approveJoinRequest(otherFamily.owner(), pending.id())).hasMessageContaining("가입 신청을 찾을 수 없습니다");
        assertThatThrownBy(() -> service.rejectJoinRequest(otherFamily.owner(), pending.id())).isInstanceOf(BusinessException.class);
        service.rejectJoinRequest(family.owner(), pending.id());
        assertThat(service.getJoinRequest(applicant)).isEmpty();
        assertThat(service.findHouseholdIdByUserId(applicant).getId()).isNull();
        assertThatThrownBy(() -> service.approveJoinRequest(family.owner(), pending.id())).isInstanceOf(BusinessException.class);
    }

    @Test
    void sameInvitationCannotBeRedeemedTwiceConcurrently() throws Exception {
        Long owner = users.save(User.builder().nickname("redeem-owner").build()).getId();
        Long a = users.save(User.builder().nickname("redeem-a").build()).getId();
        Long b = users.save(User.builder().nickname("redeem-b").build()).getId();
        var family = service.create(owner, new CreateHouseholdRequest("redeem-test"));
        assertThat(concurrently(
                () -> service.join(a, new JoinHouseholdRequest(family.inviteCode())),
                () -> service.join(b, new JoinHouseholdRequest(family.inviteCode()))))
                .containsExactlyInAnyOrder(true, false);
        assertThat(service.getMyHousehold(owner).members()).hasSize(1);
        assertThat(service.getMyHousehold(owner).joinRequests()).hasSize(1);
    }

    @Test
    void cancellationCannotAccidentallyApproveApplicant() {
        Long owner = users.save(User.builder().nickname("cancel-owner").build()).getId();
        Long applicant = users.save(User.builder().nickname("cancel-applicant").build()).getId();
        var family = service.create(owner, new CreateHouseholdRequest("cancel-test"));
        var pending = service.join(applicant, new JoinHouseholdRequest(family.inviteCode()));
        service.cancelJoinRequest(applicant);
        assertThat(service.getJoinRequest(applicant)).isEmpty();
        assertThatThrownBy(() -> service.approveJoinRequest(owner, pending.id())).isInstanceOf(BusinessException.class);
    }

    @Test
    void concurrentApprovalsAndRejectionsProduceOneFinalOutcome() throws Exception {
        Long owner = users.save(User.builder().nickname("decide-owner").build()).getId();
        Long applicant = users.save(User.builder().nickname("decide-applicant").build()).getId();
        var family = service.create(owner, new CreateHouseholdRequest("decide-test"));
        var pending = service.join(applicant, new JoinHouseholdRequest(family.inviteCode()));
        assertThat(concurrently(() -> service.approveJoinRequest(owner, pending.id()),
                () -> service.rejectJoinRequest(owner, pending.id())))
                .containsExactlyInAnyOrder(true, false);
        assertThat(service.getJoinRequest(applicant)).isEmpty();
        assertThat(service.getMyHousehold(owner).joinRequests()).isEmpty();
        assertThat(service.getMyHousehold(owner).members()).hasSizeBetween(1, 2);
    }

    @Test
    void concurrentFamilyCreationCannotGiveOneAccountTwoFamilies() throws Exception {
        Long user = users.save(User.builder().nickname("one-family-only").build()).getId();
        assertThat(concurrently(() -> service.create(user, new CreateHouseholdRequest("first")),
                () -> service.create(user, new CreateHouseholdRequest("second"))))
                .containsExactlyInAnyOrder(true, false);
        assertThat(service.getMyHousehold(user).members()).hasSize(1);
    }

    @Test
    void lastOwnerLeavingDeletesPendingApplicationsAndInvalidatesCode() {
        Long owner = users.save(User.builder().nickname("last-owner").build()).getId();
        Long applicant = users.save(User.builder().nickname("orphan-applicant").build()).getId();
        var family = service.create(owner, new CreateHouseholdRequest("last-family"));
        service.join(applicant, new JoinHouseholdRequest(family.inviteCode()));
        service.leave(owner);
        assertThat(households.findById(family.id())).isEmpty();
        assertThat(service.getJoinRequest(applicant)).isEmpty();
    }

    private void assertPrivateWalkDenied(Long userId, Long sessionId) {
        var access = org.mockito.Mockito.mock(com.doggy.backend.domain.walk.service.WalkService.class, org.mockito.Mockito.CALLS_REAL_METHODS);
        org.springframework.test.util.ReflectionTestUtils.setField(access, "householdService", service);
        org.springframework.test.util.ReflectionTestUtils.setField(access, "walkSessionRepository", walks);
        assertThatThrownBy(() -> access.getDetail(userId, sessionId)).hasMessageContaining("산책 기록을 찾을 수 없습니다");
    }

    private void assertOwner(HouseholdResponse response, Long userId) {
        assertThat(response.members().stream().filter(m -> m.role().equals("OWNER")))
                .extracting(HouseholdResponse.MemberInfo::userId).containsExactly(userId);
    }

    private List<Boolean> concurrently(Runnable first, Runnable second) throws Exception {
        var ready = new CountDownLatch(2);
        var start = new CountDownLatch(1);
        var executor = Executors.newFixedThreadPool(2);
        try {
            var a = executor.submit(atStart(first, ready, start));
            var b = executor.submit(atStart(second, ready, start));
            assertThat(ready.await(5, TimeUnit.SECONDS)).isTrue();
            start.countDown();
            return List.of(a.get(10, TimeUnit.SECONDS), b.get(10, TimeUnit.SECONDS));
        } finally {
            start.countDown();
            executor.shutdownNow();
        }
    }

    private Callable<Boolean> atStart(Runnable action, CountDownLatch ready, CountDownLatch start) {
        return () -> {
            ready.countDown();
            if (!start.await(5, TimeUnit.SECONDS)) throw new IllegalStateException("start timed out");
            try {
                action.run();
                return true;
            } catch (BusinessException exception) {
                return false;
            }
        };
    }
}
