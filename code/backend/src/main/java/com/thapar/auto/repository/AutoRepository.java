package com.thapar.auto.repository;

import com.thapar.auto.domain.Auto;
import com.thapar.auto.domain.AutoStatus;
import com.thapar.auto.domain.Direction;
import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface AutoRepository extends JpaRepository<Auto, String> {

    Optional<Auto> findByDriverId(String driverId);

    /**
     * Idle queue, oldest first. The id tie-break is deliberate: two autos that
     * requeue within the same instant would otherwise order differently between
     * this query and the dispatcher, so an auto's reported queue position would
     * not match the one it is actually served in.
     */
    @Query("""
           SELECT a FROM Auto a
           WHERE a.status = com.thapar.auto.domain.AutoStatus.IDLE
             AND a.online = true
           ORDER BY a.queuedAt ASC, a.id ASC
           """)
    List<Auto> findIdleQueue();

    List<Auto> findByStatusOrderByQueuedAtAsc(AutoStatus status);

    /** Locks one auto for a read-modify-write of its seat count. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT a FROM Auto a WHERE a.id = :id")
    Optional<Auto> findByIdForUpdate(@Param("id") String id);

    /**
     * Candidate autos for pooling, locked for update.
     *
     * The write lock is what makes concurrent bookings safe: two students
     * booking the last seat at the same moment are serialised here, so the
     * second sees the first one's reservation and cannot oversell the auto.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("""
           SELECT a FROM Auto a
           WHERE a.status = com.thapar.auto.domain.AutoStatus.ENROUTE
             AND a.online = true
             AND a.direction = :direction
             AND a.capacity - a.seatsBooked >= :seats
           ORDER BY a.seatsBooked DESC
           """)
    List<Auto> findPoolCandidatesForUpdate(@Param("direction") Direction direction,
                                           @Param("seats") int seats);

    /**
     * Same candidates, no lock -- for the read-only availability preview.
     *
     * A preview must never take write locks: besides blocking real bookings, a
     * SELECT ... FOR UPDATE inside a readOnly transaction is rejected outright
     * by MySQL, which would have made the whole availability screen fail on the
     * production profile while passing on H2.
     */
    @Query("""
           SELECT a FROM Auto a
           WHERE a.status = com.thapar.auto.domain.AutoStatus.ENROUTE
             AND a.online = true
             AND a.direction = :direction
             AND a.capacity - a.seatsBooked >= :seats
           ORDER BY a.seatsBooked DESC
           """)
    List<Auto> findPoolCandidates(@Param("direction") Direction direction,
                                  @Param("seats") int seats);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("""
           SELECT a FROM Auto a
           WHERE a.status = com.thapar.auto.domain.AutoStatus.IDLE
             AND a.online = true
             AND a.capacity >= :seats
           ORDER BY a.queuedAt ASC, a.id ASC
           """)
    List<Auto> findIdleForUpdate(@Param("seats") int seats);

    @Query("""
           SELECT a FROM Auto a
           WHERE a.status = com.thapar.auto.domain.AutoStatus.IDLE
             AND a.online = true
             AND a.capacity >= :seats
           ORDER BY a.queuedAt ASC, a.id ASC
           """)
    List<Auto> findIdleWithCapacity(@Param("seats") int seats);
}
