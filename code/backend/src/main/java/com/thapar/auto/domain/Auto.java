package com.thapar.auto.domain;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

/**
 * A vehicle plus its live trip state.
 *
 * The trip-state transitions live here rather than in a service, so an Auto can
 * never be left half-dispatched: either it is IDLE with every route field null,
 * or it is ENROUTE with all of them set.
 */
@Entity
@Table(name = "autos")
public class Auto extends BaseEntity {

    @Id
    @Column(length = 36)
    private String id;

    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "driver_id", nullable = false, unique = true)
    private Driver driver;

    @Column(nullable = false)
    private int capacity;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 16)
    private AutoStatus status;

    @Column(name = "seats_booked", nullable = false)
    private int seatsBooked;

    @Enumerated(EnumType.STRING)
    @Column(length = 16)
    private Direction direction;

    @Column(name = "start_stop_order")   private Integer startStopOrder;
    @Column(name = "current_stop_order") private Integer currentStopOrder;
    @Column(name = "end_stop_order")     private Integer endStopOrder;

    /** Orders the idle FIFO queue. Never null, so queue order is always defined. */
    @Column(name = "queued_at", nullable = false)
    private Instant queuedAt;

    /**
     * Optimistic lock. seats_booked is written from three paths (book, cancel,
     * completeTrip) and only the first took a pessimistic lock, so a concurrent
     * cancel could silently overwrite a reservation. A version column makes the
     * losing write fail instead of disappearing.
     */
    @Version
    @Column(nullable = false)
    private long version;

    /** Offline autos are never dispatched or offered for pooling. */
    @Column(nullable = false)
    private boolean online = true;

    protected Auto() { }

    public Auto(Driver driver) {
        this.id = UUID.randomUUID().toString();
        this.driver = driver;
        this.capacity = driver.getCapacity();
        this.status = AutoStatus.IDLE;
        this.seatsBooked = 0;
        this.queuedAt = Instant.now();
    }

    public String getId() { return id; }
    public Driver getDriver() { return driver; }
    public int getCapacity() { return capacity; }
    public AutoStatus getStatus() { return status; }
    public int getSeatsBooked() { return seatsBooked; }
    public Direction getDirection() { return direction; }
    public Integer getStartStopOrder() { return startStopOrder; }
    public Integer getCurrentStopOrder() { return currentStopOrder; }
    public Integer getEndStopOrder() { return endStopOrder; }
    public Instant getQueuedAt() { return queuedAt; }

    public int seatsAvailable() { return capacity - seatsBooked; }
    public boolean isOnline() { return online; }

    /**
     * Goes online or offline. A driver can't go offline mid-trip -- riders are
     * on board. Coming back online puts the auto at the back of the queue, so
     * toggling cannot be used to jump the line.
     */
    public void setOnline(boolean value) {
        if (!value && status == AutoStatus.ENROUTE) {
            throw new IllegalStateException("Finish your current trip before going offline");
        }
        if (value && !online) this.queuedAt = Instant.now();
        this.online = value;
    }
    public boolean isIdle() { return status == AutoStatus.IDLE; }

    /** Puts an idle auto on the road for a newly created trip. */
    public void dispatch(Direction direction, int pickupOrder, int dropOrder) {
        if (status != AutoStatus.IDLE) {
            throw new IllegalStateException("Auto " + id + " is already on a trip");
        }
        this.status = AutoStatus.ENROUTE;
        this.direction = direction;
        this.startStopOrder = pickupOrder;
        this.currentStopOrder = pickupOrder;
        this.endStopOrder = dropOrder;
        this.seatsBooked = 0;
    }

    /**
     * Extends the committed route to cover a newly pooled passenger's drop stop.
     * Both ends move, so a pickup behind the original start is handled too --
     * the prototype widened only the end, which left its two geometry checks
     * inconsistent with each other.
     */
    public void widenRoute(int pickupOrder, int dropOrder) {
        if (status != AutoStatus.ENROUTE) {
            throw new IllegalStateException("Auto " + id + " is not on a trip");
        }
        if (direction == Direction.FORWARD) {
            this.startStopOrder = Math.min(this.startStopOrder, pickupOrder);
            this.endStopOrder = Math.max(this.endStopOrder, dropOrder);
        } else {
            this.startStopOrder = Math.max(this.startStopOrder, pickupOrder);
            this.endStopOrder = Math.min(this.endStopOrder, dropOrder);
        }
    }

    /** Keeps the auto's capacity in step with the driver's registered vehicle. */
    public void changeCapacity(int newCapacity) {
        if (newCapacity < seatsBooked) {
            throw new IllegalStateException(
                    "Cannot set capacity below the " + seatsBooked + " seat(s) already booked");
        }
        this.capacity = newCapacity;
    }

    public void reserveSeats(int seats) {
        if (seats < 1) throw new IllegalArgumentException("seats must be at least 1");
        if (seatsBooked + seats > capacity) {
            throw new IllegalStateException("Not enough seats on auto " + id);
        }
        this.seatsBooked += seats;
    }

    public void releaseSeats(int seats) {
        if (seats < 0) throw new IllegalArgumentException("seats cannot be negative");
        if (seats > seatsBooked) {
            // Clamping here would hide a double-release and silently oversell
            // the auto; failing loudly keeps the seat count trustworthy.
            throw new IllegalStateException(
                    "Cannot release " + seats + " seat(s) from auto " + id + ": only " + seatsBooked + " booked");
        }
        this.seatsBooked -= seats;
    }

    /** Returns the auto to the back of the idle queue. */
    public void completeTrip() {
        this.status = AutoStatus.IDLE;
        this.seatsBooked = 0;
        this.direction = null;
        this.startStopOrder = null;
        this.currentStopOrder = null;
        this.endStopOrder = null;
        this.queuedAt = Instant.now();   // back of the queue
    }

    /** Advances the auto's reported position along its route. */
    public void moveTo(int stopOrder) {
        if (status != AutoStatus.ENROUTE) {
            throw new IllegalStateException("Auto " + id + " is not on a trip");
        }
        this.currentStopOrder = stopOrder;
    }

    /** True when the auto has not yet passed the given stop. */
    public boolean hasNotPassed(int stopOrder) {
        if (currentStopOrder == null || direction == null) return false;
        return direction == Direction.FORWARD
                ? stopOrder >= currentStopOrder
                : stopOrder <= currentStopOrder;
    }

    /** True when the stop lies inside the already-committed span. */
    public boolean coversStop(int stopOrder) {
        if (startStopOrder == null || endStopOrder == null || direction == null) return false;
        return direction == Direction.FORWARD
                ? stopOrder >= startStopOrder && stopOrder <= endStopOrder
                : stopOrder <= startStopOrder && stopOrder >= endStopOrder;
    }

    /**
     * True when the auto will actually pass this pickup stop.
     *
     * Both halves are needed: the stop must be ahead of the auto AND inside the
     * route it has committed to. Checking only "ahead" let a rider be pooled
     * onto an auto whose route ended several stops before their pickup.
     */
    public boolean canPickUp(int pickupOrder) {
        return hasNotPassed(pickupOrder) && coversStop(pickupOrder);
    }

    /** True when the drop can be served, either on the route or by extending it. */
    public boolean canServeDrop(int dropOrder) {
        if (coversStop(dropOrder)) return true;
        if (endStopOrder == null || direction == null) return false;
        return direction == Direction.FORWARD
                ? dropOrder >= endStopOrder
                : dropOrder <= endStopOrder;
    }
}
