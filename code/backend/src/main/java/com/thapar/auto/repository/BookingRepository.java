package com.thapar.auto.repository;

import com.thapar.auto.domain.Booking;
import com.thapar.auto.domain.BookingStatus;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;

import java.util.List;
import java.util.Optional;

public interface BookingRepository extends JpaRepository<Booking, String> {

    /**
     * Every finder that feeds a response DTO eagerly loads the associations the
     * DTO reads.
     *
     * This matters because open-in-view is disabled: the persistence context is
     * closed by the time a controller maps the entity, so a lazy proxy touched
     * there throws LazyInitializationException rather than quietly issuing another
     * query. Declaring the graph here keeps that failure impossible and avoids
     * the N+1 queries an open session would have hidden.
     */
    @Override
    @EntityGraph(attributePaths = {"student", "auto", "auto.driver", "pickup", "dropOff"})
    Optional<Booking> findById(String id);

    @EntityGraph(attributePaths = {"student", "auto", "pickup", "dropOff"})
    List<Booking> findByStudentIdOrderByCreatedAtDesc(String studentId);

    @EntityGraph(attributePaths = {"student", "auto", "pickup", "dropOff"})
    List<Booking> findByAutoIdOrderByCreatedAtAsc(String autoId);

    @EntityGraph(attributePaths = {"student", "auto", "pickup", "dropOff"})
    List<Booking> findByAutoIdAndStatusIn(String autoId, List<BookingStatus> statuses);

    /** Fares from rides a driver has completed since the given instant. */
    @Query("""
           SELECT COALESCE(SUM(b.fare), 0) FROM Booking b
           WHERE b.auto.driver.id = :driverId
             AND b.status = com.thapar.auto.domain.BookingStatus.COMPLETED
             AND b.completedAt >= :since
           """)
    long sumCompletedFaresSince(@Param("driverId") String driverId, @Param("since") Instant since);

    @Query("""
           SELECT COUNT(b) FROM Booking b
           WHERE b.auto.driver.id = :driverId
             AND b.status = com.thapar.auto.domain.BookingStatus.COMPLETED
             AND b.completedAt >= :since
           """)
    long countCompletedSince(@Param("driverId") String driverId, @Param("since") Instant since);

    @Query("SELECT AVG(b.rating) FROM Booking b WHERE b.auto.driver.id = :driverId AND b.rating IS NOT NULL")
    Double averageRating(@Param("driverId") String driverId);

    @Query("SELECT COUNT(b) FROM Booking b WHERE b.auto.driver.id = :driverId AND b.rating IS NOT NULL")
    long ratingCount(@Param("driverId") String driverId);
}
