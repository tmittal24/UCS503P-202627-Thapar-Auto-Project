package com.thapar.auto.web.dto;

import com.thapar.auto.domain.*;
import com.thapar.auto.service.MatchingService;

import java.time.Instant;
import java.util.List;

/** Outbound payloads, mapped explicitly so entities are never serialised raw. */
public final class Responses {

    private Responses() { }

    public record LocationView(String id, String name, int stopOrder) {
        public static LocationView of(Location l) {
            return new LocationView(l.getId(), l.getName(), l.getStopOrder());
        }
    }

    public record StudentView(String id, String name, String email) {
        public static StudentView of(Student s) {
            return new StudentView(s.getId(), s.getName(), s.getEmail());
        }
    }

    public record SessionView(String id, String name, String email, String sessionToken) { }

    public record DriverSessionView(String driverId, String name, String phone, String autoId,
                                    String vehicleNumber, String qrCodeUrl,
                                    String sessionToken, boolean newlyRegistered) { }

    /** Driver details for the rider: who to look for, how to pay, how they are rated. */
    public record DriverView(String id, String name, String phone,
                             String vehicleNumber, String qrCodeUrl, int capacity,
                             Double rating, long ratingCount) {
        public static DriverView of(Driver d, com.thapar.auto.service.DriverService.Rating r) {
            return new DriverView(d.getId(), d.getName(), d.getPhone(),
                    d.getVehicleNumber(), d.getQrCodeUrl(), d.getCapacity(),
                    r.average(), r.count());
        }
    }

    public record EarningsView(long todayEarnings, long todayRides, long totalEarnings, long totalRides,
                               Double rating, long ratingCount) {
        public static EarningsView of(com.thapar.auto.service.DriverService.Earnings e) {
            return new EarningsView(e.todayEarnings(), e.todayRides(), e.totalEarnings(), e.totalRides(),
                    e.rating(), e.ratingCount());
        }
    }

    public record AutoView(String id, String status, int capacity, int seatsBooked,
                           int seatsAvailable, String direction,
                           Integer currentStopOrder, Integer endStopOrder, boolean online) {
        public static AutoView of(Auto a) {
            return new AutoView(a.getId(), a.getStatus().name(), a.getCapacity(),
                    a.getSeatsBooked(), a.seatsAvailable(),
                    a.getDirection() == null ? null : a.getDirection().name(),
                    a.getCurrentStopOrder(), a.getEndStopOrder(), a.isOnline());
        }
    }

    public record BookingView(String bookingId, String autoId, String studentId,
                              String pickupId, String pickupName,
                              String dropId, String dropName,
                              int seats, int fare, String status, boolean pooled,
                              Instant createdAt, Instant paidAt, Instant completedAt,
                              String otp, Instant boardedAt, Instant cancelledAt,
                              Integer rating, String feedback, String rideType) {
        /**
         * The rider's own booking. It carries the boarding OTP, so it must only
         * ever be returned to the student who owns it -- never to drivers,
         * whose manifest uses ManifestEntry instead.
         */
        public static BookingView of(Booking b) {
            return new BookingView(b.getId(), b.getAuto().getId(), b.getStudent().getId(),
                    b.getPickup().getId(), b.getPickup().getName(),
                    b.getDropOff().getId(), b.getDropOff().getName(),
                    b.getSeats(), b.getFare(), b.getStatus().name(), b.isPooled(),
                    b.getCreatedAt(), b.getPaidAt(), b.getCompletedAt(),
                    b.getOtp(), b.getBoardedAt(), b.getCancelledAt(),
                    b.getRating(), b.getFeedback(), b.getRideType().name());
        }
    }

    /** Manifest row for the driver: passenger name, never their email address. */
    public record ManifestEntry(String bookingId, String passengerName,
                                String pickupName, String dropName,
                                int seats, int fare, String status) {
        public static ManifestEntry of(Booking b) {
            return new ManifestEntry(b.getId(), b.getStudent().getName(),
                    b.getPickup().getName(), b.getDropOff().getName(),
                    b.getSeats(), b.getFare(), b.getStatus().name());
        }
    }

    /**
     * What the rider can book right now: shared seats (pooled or fresh auto)
     * and, if any auto is idle, a private auto at a flat fare.
     */
    public record AvailabilityView(String direction, List<PoolableView> poolableAutos,
                                   int idleAutosAvailable, boolean hasAnyAuto, int fare,
                                   int farePerSeat, int privateFare, boolean privateAvailable) {
        public static AvailabilityView of(MatchingService.Availability a, int fare,
                                          int farePerSeat, int privateFare) {
            return new AvailabilityView(
                    a.direction().name(),
                    a.poolableAutos().stream()
                            .map(p -> new PoolableView(p.autoId(), p.capacity(), p.seatsAvailable()))
                            .toList(),
                    a.idleAutosAvailable(), a.hasAnyAuto(), fare,
                    farePerSeat, privateFare, a.idleAutosAvailable() > 0);
        }
    }

    public record PoolableView(String autoId, int capacity, int seatsAvailable) { }

    public record QueuePositionView(Integer position) { }
}
