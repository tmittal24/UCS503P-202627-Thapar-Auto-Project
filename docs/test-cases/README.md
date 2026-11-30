# Test cases

- **[Thapar_Auto_Test_Cases.xlsx](Thapar_Auto_Test_Cases.xlsx)**: 29 cases in the course template (preconditions, data, steps, expected, actual, status, priority, evidence).
- **[run_api_tests.py](run_api_tests.py)**: executes the 23 API cases against a freshly started backend and writes [results.json](results.json).
- **[build_test_sheet.py](build_test_sheet.py)**: fills the template from those results (`pip install openpyxl`).
- Automated suites: 40 JUnit tests in `backend/src/test` (`./gradlew test`) and 10 Flutter tests in `app/test` (`flutter test`).

## Summary

| ID | Module | Scenario | Type | Status | Priority |
|---|---|---|---|---|---|
| TA-AUTH-001 | Authentication | Sign in with a demo student account | Positive | Pass | High |
| TA-AUTH-002 | Authentication | Reject registration with a non-Thapar email | Negative | Pass | High |
| TA-AUTH-003 | Authentication | Wrong password is refused for a registered student | Negative | Pass | High |
| TA-AUTH-004 | Authentication | Account locks after 5 failed sign-ins | Boundary | Pass | High |
| TA-AUTH-005 | Security | Protected endpoint without a token | Negative | Pass | High |
| TA-AUTH-006 | Security | Student token cannot call driver endpoints | Negative | Pass | High |
| TA-BOOK-001 | Booking | Availability quotes ₹10 per seat | Positive | Pass | High |
| TA-BOOK-002 | Booking | Seat count limits 1 to 7 | Boundary | Pass | Medium |
| TA-BOOK-003 | Booking | Pickup and drop cannot be the same stop | Negative | Pass | Medium |
| TA-BOOK-004 | Booking | Book a shared ride | Positive | Pass | High |
| TA-BOOK-005 | Pooling | Second student going the same way is pooled | Positive | Pass | High |
| TA-BOOK-006 | Booking | Book a private ride | Positive | Pass | High |
| TA-BOOK-007 | Booking | Unknown ride type is rejected | Negative | Pass | Low |
| TA-BOOK-008 | Booking | Cancel a paid booking before pickup | Positive | Pass | High |
| TA-RIDE-001 | Ride OTP | Invalid OTP formats and wrong codes are refused | Negative | Pass | High |
| TA-RIDE-002 | Ride OTP | Correct OTP starts the ride | Positive | Pass | High |
| TA-RIDE-003 | Booking | A ride can't be cancelled once on board | Negative | Pass | High |
| TA-RIDE-004 | Ride OTP | OTP guessing locks after 5 wrong tries | Boundary | Pass | High |
| TA-RIDE-005 | Trip completion | Completing a trip pays out and requeues the auto | Positive | Pass | High |
| TA-RIDE-006 | Ratings | Ratings accept 1–5 stars only | Boundary | Pass | Medium |
| TA-RIDE-007 | Trip completion | Unpaid bookings are cancelled, not paid out, at trip end | Negative | Pass | High |
| TA-DRV-001 | Captain | Going offline removes the auto from dispatch | Positive | Pass | High |
| TA-DRV-002 | Captain | A driver can't go offline mid-trip | Negative | Pass | High |
| TA-UI-001 | Web routing | Signed-out visitors land on the login page | Negative | Pass | High |
| TA-UI-002 | Student home | Book a Private Auto from the Uber-style home | Positive | Pass | High |
| TA-UI-003 | Saved places | A starred stop persists | Positive | Pass | Low |
| TA-UI-004 | Ride screen | Live ride screen shows OTP and driver | Positive | Pass | Medium |
| TA-UI-005 | Captain dashboard | Online switch and OTP entry from the dashboard | Positive | Pass | High |
| TA-UI-006 | My rides | Receipt for a finished ride | Positive | Pass | Low |

## Defect found

**DEF-001 — unpaid bookings counted as driver earnings.** Completing a trip marked every PENDING, PAID and ONBOARD booking as COMPLETED, so a seat that was booked but never paid was added to the driver's earnings. Found by TA-RIDE-005 on the first run. Fixed in `MatchingService.completeTrip` (PENDING bookings are now cancelled) and covered by TA-RIDE-007 and the JUnit test `RideFeaturesTest.unpaidBookingsAreNotEarnings`.

TA-AUTH-002's expected status was corrected from 400 to 403 after the first run: the API deliberately answers 403 Forbidden for non-Thapar emails.
