package com.thapar.auto.web.controller;

import com.thapar.auto.config.AppProperties;
import com.thapar.auto.domain.Booking;
import com.thapar.auto.security.CurrentUser;
import com.thapar.auto.service.BookingService;
import com.thapar.auto.service.MatchingService;
import com.thapar.auto.web.dto.Requests;
import com.thapar.auto.web.dto.Responses;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api")
@Validated
public class BookingController {

    private final MatchingService matching;
    private final BookingService bookingService;
    private final CurrentUser currentUser;
    private final AppProperties props;
    private final com.thapar.auto.service.DriverService driverService;

    public BookingController(MatchingService matching, BookingService bookingService,
                             CurrentUser currentUser, AppProperties props,
                             com.thapar.auto.service.DriverService driverService) {
        this.matching = matching;
        this.bookingService = bookingService;
        this.currentUser = currentUser;
        this.props = props;
        this.driverService = driverService;
    }

    @GetMapping("/availability")
    public Responses.AvailabilityView availability(
            @RequestParam @NotBlank String pickupId,
            @RequestParam @NotBlank String dropId,
            @RequestParam(defaultValue = "1") @Min(1) @Max(7) int seats) {
        currentUser.requireStudentId();
        var result = matching.checkAvailability(pickupId, dropId, seats);
        return Responses.AvailabilityView.of(result, seats * props.getFarePerSeat(),
                props.getFarePerSeat(), props.getPrivateFare());
    }

    /**
     * Creates a booking for the signed-in student.
     *
     * There is no studentId in the payload by design: it is taken from the
     * session, so a caller cannot book on another student's account.
     */
    @PostMapping("/bookings")
    public Responses.BookingView create(@Valid @RequestBody Requests.CreateBooking body) {
        String studentId = currentUser.requireStudentId();
        Booking booking = matching.book(studentId, body.pickupId(), body.dropId(), body.seats(), body.type());
        return Responses.BookingView.of(booking);
    }

    /** The driver assigned to this booking, for the payment screen. */
    @GetMapping("/bookings/{id}/driver")
    public Responses.DriverView driver(@PathVariable String id) {
        var driver = bookingService.driverForBooking(id, currentUser.requireStudentId());
        return Responses.DriverView.of(driver, driverService.ratingOf(driver.getId()));
    }

    @GetMapping("/bookings/{id}")
    public Responses.BookingView one(@PathVariable String id) {
        return Responses.BookingView.of(
                bookingService.getOwned(id, currentUser.requireStudentId()));
    }

    @PostMapping("/bookings/{id}/pay")
    public Responses.BookingView pay(@PathVariable String id) {
        return Responses.BookingView.of(
                bookingService.markPaid(id, currentUser.requireStudentId()));
    }

    /** Rate the driver after a completed ride: 1-5 stars and an optional comment. */
    @PostMapping("/bookings/{id}/rate")
    public Responses.BookingView rate(@PathVariable String id, @Valid @RequestBody Requests.RateRide body) {
        return Responses.BookingView.of(
                bookingService.rate(id, currentUser.requireStudentId(), body.rating(), body.feedback()));
    }

    @PostMapping("/bookings/{id}/cancel")
    public Responses.BookingView cancel(@PathVariable String id) {
        return Responses.BookingView.of(
                bookingService.cancel(id, currentUser.requireStudentId()));
    }

    /** The caller's own history. No student id in the path, so none to tamper with. */
    @GetMapping("/students/me/bookings")
    public List<Responses.BookingView> myBookings() {
        return bookingService.historyFor(currentUser.requireStudentId()).stream()
                .map(Responses.BookingView::of)
                .toList();
    }
}
