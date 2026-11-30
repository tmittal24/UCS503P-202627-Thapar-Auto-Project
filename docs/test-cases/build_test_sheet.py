#!/usr/bin/env python3
"""Builds Thapar_Auto_Test_Cases.xlsx from the course's Test_Case_Template.xlsx.

API cases take their Actual result and Status from results.json (written by
run_api_tests.py). UI cases were executed by hand in the browser; their
results are recorded below.   Requires: pip install openpyxl
"""
import json
from copy import copy
from pathlib import Path

import openpyxl
from openpyxl.worksheet.datavalidation import DataValidation

HERE = Path(__file__).parent
API = "Backend running in demo mode (freshly started, seeded data). Tester uses run_api_tests.py or any HTTP client."
DEMO = "Demo seed: students Aarav, Ananya, Diya, Kabir, Rohan; drivers Gurpreet, Harjeet (7-seater), Manpreet, Balwinder."

# id, module, scenario, type, preconditions, data, steps, expected, priority
CASES = [
    ("TA-AUTH-001", "Authentication", "Sign in with a demo student account", "Positive",
     API + " " + DEMO, "role: student\nid: Rohan's id from /api/demo/accounts",
     "1. GET /api/demo/accounts.\n2. POST /api/demo/login with Rohan's id.\n3. Inspect the response.",
     "HTTP 200. Response has a non-empty sessionToken and the name Rohan Verma.", "High"),
    ("TA-AUTH-002", "Authentication", "Reject registration with a non-Thapar email", "Negative",
     API, "name: QA Student\nemail: qa.tester@gmail.com\npassword: Passw0rd!",
     "1. POST /api/auth/student/register with the data.\n2. Inspect status and message.",
     "HTTP 403 with message 'Only @thapar.edu email addresses can register'. No account is created.", "High"),
    ("TA-AUTH-003", "Authentication", "Wrong password is refused for a registered student", "Negative",
     API, "email: qa_tester@thapar.edu\npassword: Passw0rd!\nwrong password: wrong-pass",
     "1. Register the student.\n2. POST /api/auth/student/login with the wrong password.",
     "Registration succeeds (HTTP 200). Login with the wrong password returns HTTP 401 'Invalid email or password'.", "High"),
    ("TA-AUTH-004", "Authentication", "Account locks after 5 failed sign-ins", "Boundary",
     "TA-AUTH-003 executed (1 failed attempt recorded).", "Same account; 4 more wrong passwords, then the correct one",
     "1. Send 4 more logins with a wrong password (5 failures in total).\n2. Send a login with the correct password.",
     "All 5 wrong attempts return 401. The 6th attempt, even with the correct password, is refused (HTTP 429) with a 15-minute lockout message.", "High"),
    ("TA-AUTH-005", "Security", "Protected endpoint without a token", "Negative",
     API, "No Authorization header", "1. GET /api/students/me/bookings without a token.",
     "HTTP 401 'Please sign in again to continue'. No data is returned.", "High"),
    ("TA-AUTH-006", "Security", "Student token cannot call driver endpoints", "Negative",
     "Signed in as student Rohan.", "Rohan's bearer token", "1. GET /api/autos/mine with Rohan's token.",
     "HTTP 403. Role-based access blocks students from driver routes.", "High"),
    ("TA-BOOK-001", "Booking", "Availability quotes ₹10 per seat", "Positive",
     "Signed in as Rohan.", "pickup: Main Gate\ndrop: Library\nseats: 2",
     "1. GET /api/availability with the data.\n2. Check fare, farePerSeat and privateFare.",
     "HTTP 200. fare = 20, farePerSeat = 10, privateFare = 40, at least one idle auto.", "High"),
    ("TA-BOOK-002", "Booking", "Seat count limits 1 to 7", "Boundary",
     "Signed in as Rohan.", "seats: 0, 8 and 7", "1. GET /api/availability with seats=0.\n2. Repeat with seats=8.\n3. Repeat with seats=7.",
     "seats=0 → HTTP 400; seats=8 → HTTP 400; seats=7 → HTTP 200.", "Medium"),
    ("TA-BOOK-003", "Booking", "Pickup and drop cannot be the same stop", "Negative",
     "Signed in as Rohan.", "pickup: Hostel A\ndrop: Hostel A\nseats: 1", "1. POST /api/bookings with the data.",
     "HTTP 400 'Pickup and drop cannot be the same stop'. No booking is created.", "Medium"),
    ("TA-BOOK-004", "Booking", "Book a shared ride", "Positive",
     "Signed in as Rohan. Autos available.", "pickup: Main Gate\ndrop: Library\nseats: 2\nrideType: SHARED",
     "1. POST /api/bookings.\n2. Inspect status, fare and OTP.\n3. POST /api/bookings/{id}/pay.",
     "HTTP 200. Status PENDING, fare ₹20, a 4-digit numeric OTP is issued. Pay moves it to PAID.", "High"),
    ("TA-BOOK-005", "Pooling", "Second student going the same way is pooled", "Positive",
     "TA-BOOK-004 done (Rohan on an en-route auto heading Main Gate → Library).",
     "student: Ananya\npickup: Hostel A\ndrop: Academic Block\nseats: 1",
     "1. Sign in as Ananya.\n2. POST /api/bookings.\n3. Compare autoId with Rohan's booking.",
     "HTTP 200. pooled = true and the autoId equals Rohan's auto (no new auto dispatched).", "High"),
    ("TA-BOOK-006", "Booking", "Book a private ride", "Positive",
     "Signed in as Kabir. An idle auto is online.", "pickup: Library\ndrop: Main Gate\nrideType: PRIVATE",
     "1. POST /api/bookings.\n2. GET /api/bookings/{id}/driver.\n3. Compare seats with the auto's capacity.",
     "HTTP 200. rideType PRIVATE, flat fare ₹40, seats reserved = the auto's full capacity.", "High"),
    ("TA-BOOK-007", "Booking", "Unknown ride type is rejected", "Negative",
     "Signed in as Kabir.", "rideType: LUXURY", "1. POST /api/bookings with rideType LUXURY.",
     "HTTP 400 'rideType must be SHARED or PRIVATE'.", "Low"),
    ("TA-BOOK-008", "Booking", "Cancel a paid booking before pickup", "Positive",
     "TA-BOOK-006 booking exists and is paid.", "Kabir's private booking id",
     "1. POST /api/bookings/{id}/cancel.\n2. Sign in as that driver and GET /api/autos/mine.",
     "HTTP 200, status CANCELLED. The auto's seatsBooked drops back to 0.", "High"),
    ("TA-RIDE-001", "Ride OTP", "Invalid OTP formats and wrong codes are refused", "Negative",
     "Rohan's booking is PAID. Signed in as its driver.", "otp: '12'; otp: a wrong 4-digit code",
     "1. POST /api/autos/mine/bookings/{id}/board with '12'.\n2. Repeat with a wrong 4-digit code.",
     "'12' → HTTP 400 'otp must be 4 digits'. Wrong code → HTTP 400 'Incorrect OTP'. Booking stays PAID.", "High"),
    ("TA-RIDE-002", "Ride OTP", "Correct OTP starts the ride", "Positive",
     "As TA-RIDE-001.", "Rohan's OTP from his booking", "1. POST .../board with the correct OTP.",
     "HTTP 200. Booking status ONBOARD.", "High"),
    ("TA-RIDE-003", "Booking", "A ride can't be cancelled once on board", "Negative",
     "Rohan's booking is ONBOARD.", "Rohan's booking id", "1. POST /api/bookings/{id}/cancel as Rohan.",
     "HTTP 409 'You are already on board; the ride can't be cancelled now'.", "High"),
    ("TA-RIDE-004", "Ride OTP", "OTP guessing locks after 5 wrong tries", "Boundary",
     "Ananya's pooled booking is PAID. Signed in as the driver.", "5 wrong codes, then Ananya's real OTP",
     "1. Send 5 wrong OTPs for Ananya's booking.\n2. Send the correct OTP.",
     "All 5 wrong tries are refused. The correct OTP is then refused too ('Too many wrong OTPs'), so codes can't be brute-forced.", "High"),
    ("TA-RIDE-005", "Trip completion", "Completing a trip pays out and requeues the auto", "Positive",
     "Rohan ONBOARD on the driver's auto.", "Driver's token",
     "1. Read today's earnings and the manifest.\n2. POST /api/autos/mine/complete-trip.\n3. Read the booking, earnings and auto.",
     "HTTP 200. Rohan's booking COMPLETED. Today's earnings rise by exactly the fares of riders who paid. Auto status IDLE (back of the queue).", "High"),
    ("TA-RIDE-006", "Ratings", "Ratings accept 1–5 stars only", "Boundary",
     "Rohan's ride is COMPLETED.", "rating: 6; rating: 5 with feedback 'Quick ride'",
     "1. POST /api/bookings/{id}/rate with 6.\n2. Repeat with 5.",
     "rating 6 → HTTP 400; rating 5 → HTTP 200 and the booking shows 5★.", "Medium"),
    ("TA-RIDE-007", "Trip completion", "Unpaid bookings are cancelled, not paid out, at trip end", "Negative",
     "Kabir books a shared seat on the same auto but never pays.", "Kabir's unpaid booking",
     "1. Kabir books Main Gate → Library (no payment).\n2. Driver completes the trip.\n3. GET Kabir's booking.",
     "Kabir's booking is CANCELLED, not COMPLETED, and its fare is not added to the driver's earnings.", "High"),
    ("TA-DRV-001", "Captain", "Going offline removes the auto from dispatch", "Positive",
     "Balwinder is idle and online.", "online: false",
     "1. Read idle autos from /api/availability.\n2. Balwinder POSTs /api/autos/mine/online {online:false}.\n3. Read availability again.\n4. Set back online.",
     "HTTP 200, online=false. Idle autos available drops by 1.", "High"),
    ("TA-DRV-002", "Captain", "A driver can't go offline mid-trip", "Negative",
     "Driver has Rohan ONBOARD.", "online: false", "1. POST /api/autos/mine/online {online:false}.",
     "HTTP 409 'Finish your current trip before going offline'. Driver stays online.", "High"),
    ("TA-UI-001", "Web routing", "Signed-out visitors land on the login page", "Negative",
     "Web app served; browser storage cleared.", "URL: / (app root)", "1. Open the app root while signed out.",
     "Browser is redirected to login.html. After demo sign-in it returns to the app; after logout it goes back to login.html.", "High"),
    ("TA-UI-002", "Student home", "Book a Private Auto from the Uber-style home", "Positive",
     "Signed in as Ananya (web, 420×860 viewport).", "pickup: Hostel A\ndrop: Library\nride: Private",
     "1. Tap Pickup, choose Hostel A.\n2. Tap Where to?, choose Library.\n3. Select Private Auto.\n4. Tap Book.",
     "Shared and Private cards show fare and ETA. Button reads 'Book Private Auto · ₹40'. Payment screen shows the driver and ₹40.", "High"),
    ("TA-UI-003", "Saved places", "A starred stop persists", "Positive",
     "Signed in as Ananya.", "Stop: Hostel A", "1. Open the stop picker and star Hostel A.\n2. Reload the page.",
     "A 'Hostel A' chip appears under the route card and is still there after reload.", "Low"),
    ("TA-UI-004", "Ride screen", "Live ride screen shows OTP and driver", "Positive",
     "Ananya has a PAID booking.", "—", "1. Open My rides and tap the active ride.",
     "Map, 'Auto arriving', OTP in 4 digit boxes, driver card with rating, number plate (PB11-AU-1003), Call / Share trip / Safety buttons, trip card with fare.", "Medium"),
    ("TA-UI-005", "Captain dashboard", "Online switch and OTP entry from the dashboard", "Positive",
     "Signed in as Manpreet with Ananya's paid ride.", "Ananya's OTP",
     "1. Check the switch is locked during the trip.\n2. Tap Enter OTP and type the code.\n3. Complete trip.\n4. Toggle offline, then online.",
     "Rider shows 'On board'. After completion earnings show ₹40 and status 'In queue'. Offline turns the header grey; online restores it.", "High"),
    ("TA-UI-006", "My rides", "Receipt for a finished ride", "Positive",
     "Ananya's ride is COMPLETED.", "—", "1. Open My rides.\n2. Tap the completed ride.",
     "Receipt sheet shows date, route, ride type, flat fare, booking ID and total paid ₹40.", "Low"),
]

UI_RESULTS = {
    "TA-UI-001": "Redirected to login.html when signed out; demo sign-in opened the app; logout returned to login.html.",
    "TA-UI-002": "Both cards showed fares (₹10 / ₹40) and ETAs; 'Book Private Auto · ₹40' led to the payment screen with Manpreet Gill.",
    "TA-UI-003": "Hostel A chip shown and still present after reload.",
    "TA-UI-004": "All elements shown: OTP 3 5 4 7, Manpreet Gill (New), PB11-AU-1003, Call / Share trip / Safety, ₹40.",
    "TA-UI-005": "Switch locked mid-trip; OTP accepted ('Ananya Gupta is on board'); earnings ₹40, 'In queue · #3'; offline header turned grey.",
    "TA-UI-006": "Receipt showed Private Auto, flat fare ₹40, booking ID 9FEACFC3, total paid ₹40.",
}
EVIDENCE = {
    "TA-AUTH-002": "Expected result corrected from 400 to 403 after first run (server returns 403 Forbidden by design).",
    "TA-RIDE-005": "DEF-001 found on first run: unpaid bookings were paid out. Fixed; see TA-RIDE-007.",
    "TA-RIDE-007": "DEF-001 (fixed): MatchingService.completeTrip now cancels PENDING bookings. Regression test RideFeaturesTest.unpaidBookingsAreNotEarnings.",
}


def main():
    res = json.loads((HERE / "results.json").read_text())
    wb = openpyxl.load_workbook(HERE / "Test_Case_Template.xlsx")
    ws = wb.active
    ws["A2"] = "Thapar Auto test cases"
    ws["A3"] = (f"{len(CASES)} cases: API cases executed with run_api_tests.py on {res['executed']}; "
                "UI cases executed manually in the browser on 30 Nov 2026.")
    ws["A5"] = "Thapar Auto"
    ws["C4"] = "Team members"
    ws["C5"] = "Arpita Girdhar, Trijal Mittal, Tushit Kumar"
    ws["E5"] = "1.0.0"
    ws["G5"] = "Spring Boot 3.3.5 + H2 (demo profile), Flutter 3.35 web, Chrome, macOS"
    ws["I5"] = "30 Nov 2026"

    style_row = 11
    first = 8
    for i, case in enumerate(CASES):
        r = first + i
        for c in range(1, 13):
            src = ws.cell(style_row, c)
            dst = ws.cell(r, c)
            dst.font, dst.border, dst.fill = copy(src.font), copy(src.border), copy(src.fill)
            dst.alignment, dst.number_format = copy(src.alignment), src.number_format
        ws.row_dimensions[r].height = 110
        cid, module, scen, ttype, pre, data, steps, exp, prio = case
        if cid in res["results"]:
            actual, status = res["results"][cid]["actual"], res["results"][cid]["status"]
            evidence = EVIDENCE.get(cid, "run_api_tests.py → results.json")
        else:
            actual, status = UI_RESULTS[cid], "Pass"
            evidence = EVIDENCE.get(cid, "Manual run in browser; screenshots in the final report")
        for c, v in enumerate([cid, module, scen, ttype, pre, data, steps, exp, actual, status, prio, evidence], 1):
            ws.cell(r, c, v)
    last = first + len(CASES) - 1
    for r in range(last + 1, ws.max_row + 1):  # clear any leftover template rows
        for c in range(1, 13):
            ws.cell(r, c).value = None

    ws.data_validations.dataValidation = []
    for col, opts in (("D", "Positive,Negative,Boundary"), ("J", "Not run,Pass,Fail,Blocked"), ("K", "High,Medium,Low")):
        dv = DataValidation(type="list", formula1=f'"{opts}"', allow_blank=False)
        dv.add(f"{col}{first}:{col}{last}")
        ws.add_data_validation(dv)
    for cf in ws.conditional_formatting:
        rules = cf.rules
        ws.conditional_formatting._cf_rules.pop(cf)
        for rule in rules:
            ws.conditional_formatting.add(f"J{first}:J{last}", rule)
        break

    out = HERE / "Thapar_Auto_Test_Cases.xlsx"
    wb.save(out)
    passed = sum(1 for r in range(first, last + 1) if ws.cell(r, 10).value == "Pass")
    print(f"wrote {out.name}: {len(CASES)} cases, {passed} pass")


if __name__ == "__main__":
    main()
