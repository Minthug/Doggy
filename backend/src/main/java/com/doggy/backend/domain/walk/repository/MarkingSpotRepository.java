package com.doggy.backend.domain.walk.repository;

import com.doggy.backend.domain.walk.entity.MarkingSpot;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

public interface MarkingSpotRepository extends JpaRepository<MarkingSpot, Long> {

    interface RainTarget {
        double getLat();
        double getLng();
    }

    @Query("SELECT DISTINCT s.lat AS lat, s.lng AS lng FROM MarkingSpot s WHERE s.lastVisitedAt >= :since")
    List<RainTarget> findRainTargets(@Param("since") java.time.LocalDateTime since);

    interface PopularSpot {
        Long getId();
        Double getLat();
        Double getLng();
        Long getDogCount();
        java.time.LocalDateTime getLastVisitedAt();
    }

    @Query(value = """
            SELECT s.id AS id, s.lat AS lat, s.lng AS lng,
                   COUNT(DISTINCT v.dog_id) AS "dogCount", MAX(v.visited_at) AS "lastVisitedAt"
            FROM marking_spots s
            JOIN marking_spot_visits v ON v.spot_id = s.id
            WHERE ST_DWithin(
                ST_SetSRID(ST_MakePoint(s.lng, s.lat), 4326)::geography,
                ST_SetSRID(ST_MakePoint(:lng, :lat), 4326)::geography,
                2000
            )
            GROUP BY s.id
            ORDER BY COUNT(DISTINCT v.dog_id) DESC, s.id ASC
            LIMIT 1
            """, nativeQuery = true)
    Optional<PopularSpot> findMostMarkedNear(@Param("lat") double lat, @Param("lng") double lng);

    interface MapSpot {
        Long getId();
        Double getLat();
        Double getLng();
        Long getFamilyDogCount();
        Long getOtherDogCount();
        java.time.LocalDateTime getLastVisitedAt();
    }

    @Query(value = """
            SELECT s.id AS id, s.lat AS lat, s.lng AS lng,
                   COUNT(DISTINCT v.dog_id) AS "familyDogCount",
                   MAX(v.visited_at) AS "lastVisitedAt"
            FROM marking_spots s
            JOIN marking_spot_visits v ON v.spot_id = s.id
            JOIN dogs d ON d.id = v.dog_id
            WHERE v.visited_at >= :since
              AND (d.user_id = :userId OR d.household_id IN (
                  SELECT hm.household_id FROM household_members hm WHERE hm.user_id = :userId
              ))
              AND ST_DWithin(
                ST_SetSRID(ST_MakePoint(s.lng, s.lat), 4326)::geography,
                ST_SetSRID(ST_MakePoint(:lng, :lat), 4326)::geography,
                2000
            )
            GROUP BY s.id
            ORDER BY MAX(v.visited_at) DESC, s.id ASC
            LIMIT 100
            """, nativeQuery = true)
    List<MapSpot> findNearbyMapSpots(@Param("userId") Long userId,
            @Param("lat") double lat, @Param("lng") double lng,
            @Param("since") java.time.OffsetDateTime since);

    @Query(value = """
            WITH family_dogs AS (
                SELECT d.id FROM dogs d WHERE d.user_id = :userId OR d.household_id IN (
                    SELECT hm.household_id FROM household_members hm WHERE hm.user_id = :userId
                )
            )
            SELECT s.id AS id, s.lat AS lat, s.lng AS lng,
                   COUNT(DISTINCT v.dog_id) FILTER (WHERE f.id IS NOT NULL) AS "familyDogCount",
                   COUNT(DISTINCT v.dog_id) FILTER (WHERE f.id IS NULL) AS "otherDogCount",
                   MAX(v.visited_at) FILTER (WHERE :scope = 'ALL'
                       OR (:scope = 'FAMILY' AND f.id IS NOT NULL)
                       OR (:scope = 'OTHERS' AND f.id IS NULL)) AS "lastVisitedAt"
            FROM marking_spots s
            JOIN marking_spot_visits v ON v.spot_id = s.id AND v.visited_at >= :since
            LEFT JOIN family_dogs f ON f.id = v.dog_id
            WHERE ST_Intersects(
                ST_SetSRID(ST_MakePoint(s.lng, s.lat), 4326)::geography,
                ST_MakeEnvelope(:west, :south, :east, :north, 4326)::geography
            )
            GROUP BY s.id
            HAVING :scope = 'ALL'
                OR (:scope = 'FAMILY' AND COUNT(f.id) > 0)
                OR (:scope = 'OTHERS' AND COUNT(*) FILTER (WHERE f.id IS NULL) > 0)
            ORDER BY "lastVisitedAt" DESC, s.id ASC
            LIMIT 100
            """, nativeQuery = true)
    List<MapSpot> findMapSpots(@Param("userId") Long userId,
            @Param("south") double south, @Param("west") double west,
            @Param("north") double north, @Param("east") double east,
            @Param("since") java.time.OffsetDateTime since, @Param("scope") String scope);

    Optional<MarkingSpot> findByGridKey(String gridKey);

    List<MarkingSpot> findAllByGridKeyIn(Collection<String> gridKeys);
}
