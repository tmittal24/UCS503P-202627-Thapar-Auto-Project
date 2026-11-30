package com.thapar.auto.domain;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "bookings")
public class Booking extends BaseEntity {

    @Id
    @Column(length = 36)
    private String id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "student_id", nullable = false)
    private Student student;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "auto_id", nullable = false)
    private Auto auto;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "pickup_id", nullable = false)
    private Location pickup;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "drop_id", nullable = false)
    private Location dropOff;

    @Column(nullable = false) private int seats;

    /** Frozen at booking time so a later fare change cannot rewrite history. */
    @Column(nullable = false) private int fare;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 16)
    private BookingStatus status;

    @Column(name = "created_at", nullable = false) private Instant createdAt;
    @Column(name = "paid_at")                      private Instant paidAt;
    @Column(name = "completed_at")                 private Instant completedAt;

    @Enumerated(EnumType.STRING)
    @Column(name = "ride_type", nullable = false, length = 16)
    private RideType rideType = RideType.SHARED;

    /** True when the rider joined an auto already on the road. */
    @Column(nullable = false) private boolean pooled;

    /**
     * Four-digit code the rider tells the driver at pickup. The driver must
     * enter it to start the ride, so nobody boards the wrong auto and a driver
     * cannot mark a rider as picked up who never got in.
     */
    @Column(length = 4) private String otp;

    @Column(name = "boarded_at")   private Instant boardedAt;
    @Column(name = "cancelled_at") private Instant cancelledAt;

    /** 1-5 stars, given by the rider once the ride is complete. */
    @Column private Integer rating;
    @Column(length = 300) private String feedback;
    @Column(name = "rated_at") private Instant ratedAt;

    private static final java.security.SecureRandom RANDOM = new java.security.SecureRandom();

    protected Booking() { }

    public Booking(Student student, Auto auto, Location pickup, Location dropOff,
                   int seats, int fare, boolean pooled, RideType rideType) {
        this.id = UUID.randomUUID().toString();
        this.student = student;
        this.auto = auto;
        this.pickup = pickup;
        this.dropOff = dropOff;
        this.seats = seats;
        this.fare = fare;
        this.status = BookingStatus.PENDING;
        this.createdAt = Instant.now();
        this.pooled = pooled;
        this.rideType = rideType;
        this.otp = String.format("%04d", RANDOM.nextInt(10_000));
    }

    public String getId() { return id; }
    public Student getStudent() { return student; }
    public Auto getAuto() { return auto; }
    public Location getPickup() { return pickup; }
    public Location getDropOff() { return dropOff; }
    public int getSeats() { return seats; }
    public int getFare() { return fare; }
    public BookingStatus getStatus() { return status; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getPaidAt() { return paidAt; }
    public Instant getCompletedAt() { return completedAt; }
    public boolean isPooled() { return pooled; }
    public String getOtp() { return otp; }
    public RideType getRideType() { return rideType; }
    public Instant getBoardedAt() { return boardedAt; }
    public Instant getCancelledAt() { return cancelledAt; }
    public Integer getRating() { return rating; }
    public String getFeedback() { return feedback; }

    public boolean belongsTo(String studentId) {
        return student.getId().equals(studentId);
    }

    public void markPaid() {
        if (status != BookingStatus.PENDING) {
            throw new IllegalStateException("Booking " + id + " is " + status + ", not PENDING");
        }
        this.status = BookingStatus.PAID;
        this.paidAt = Instant.now();
    }

    /**
     * Starts the ride once the driver has entered the rider's OTP.
     * The comparison is constant-time so response timing cannot leak digits.
     */
    public void board(String code) {
        if (status != BookingStatus.PENDING && status != BookingStatus.PAID) {
            throw new IllegalStateException("This rider cannot board: the booking is " + status);
        }
        byte[] expected = otp == null ? new byte[0] : otp.getBytes(java.nio.charset.StandardCharsets.UTF_8);
        byte[] given = code == null ? new byte[0] : code.trim().getBytes(java.nio.charset.StandardCharsets.UTF_8);
        if (otp == null || !java.security.MessageDigest.isEqual(expected, given)) {
            throw new IllegalArgumentException("Incorrect OTP");
        }
        this.status = BookingStatus.ONBOARD;
        this.boardedAt = Instant.now();
    }

    /** Rate the driver, once, after the ride has finished. */
    public void rate(int stars, String comment) {
        if (status != BookingStatus.COMPLETED) {
            throw new IllegalStateException("You can rate a ride once it is completed");
        }
        if (rating != null) throw new IllegalStateException("You have already rated this ride");
        if (stars < 1 || stars > 5) throw new IllegalArgumentException("Rating must be 1 to 5 stars");
        this.rating = stars;
        String text = comment == null ? null : comment.trim();
        this.feedback = text == null || text.isEmpty() ? null
                : (text.length() > 300 ? text.substring(0, 300) : text);
        this.ratedAt = Instant.now();
    }

    public void markCompleted() {
        if (status == BookingStatus.CANCELLED) {
            throw new IllegalStateException("Cannot complete a cancelled booking");
        }
        this.status = BookingStatus.COMPLETED;
        this.completedAt = Instant.now();
    }

    /**
     * Cancels the booking. Cancelling twice is rejected rather than ignored:
     * the caller releases seats on the back of this transition, so a silent
     * repeat would release the same seats twice and oversell the auto.
     */
    public void cancel() {
        if (status == BookingStatus.COMPLETED) {
            throw new IllegalStateException("Cannot cancel a completed booking");
        }
        if (status == BookingStatus.CANCELLED) {
            throw new IllegalStateException("Booking " + id + " is already cancelled");
        }
        if (status == BookingStatus.ONBOARD) {
            throw new IllegalStateException("You are already on board; the ride can't be cancelled now");
        }
        this.status = BookingStatus.CANCELLED;
        this.cancelledAt = Instant.now();
    }
}
