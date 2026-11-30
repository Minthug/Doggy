package com.doggy.backend.domain.household.repository;

import com.doggy.backend.domain.household.entity.HouseholdJoinRequest;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

public interface HouseholdJoinRequestRepository extends JpaRepository<HouseholdJoinRequest, Long> {
    @EntityGraph(attributePaths = {"household"})
    Optional<HouseholdJoinRequest> findByUserId(Long userId);
    @EntityGraph(attributePaths = {"user"})
    List<HouseholdJoinRequest> findAllByHouseholdIdAndExpiresAtAfterOrderByCreatedAtAsc(Long householdId, LocalDateTime now);
    Optional<HouseholdJoinRequest> findByIdAndHouseholdId(Long id, Long householdId);
}
