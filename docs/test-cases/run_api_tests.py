#!/usr/bin/env python3
"""Executes the API-level test cases in Thapar_Auto_Test_Cases.xlsx against a
running backend (demo mode, fresh start) and writes the actual results to
results.json, which build_test_sheet.py merges into the spreadsheet.

Usage:  python3 run_api_tests.py [http://localhost:8080]
Needs a *freshly started* backend: the cases assume the demo seed data.
"""
import json
import sys
import urllib.error
import urllib.request
from datetime import datetime

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8080").rstrip("/") + "/api"
results = {}


def call(method, path, token=None, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method)
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read().decode()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            return e.code, json.loads(raw)
        except ValueError:
            return e.code, raw


def record(case_id, passed, actual):
    results[case_id] = {"status": "Pass" if passed else "Fail", "actual": actual}
    print(f"{case_id:14} {'PASS' if passed else 'FAIL'}  {actual}")


def err(body):
    return body.get("error") if isinstance(body, dict) else body


# ---- fixtures from the demo seed ---------------------------------------------
_, accounts = call("GET", "/demo/accounts")
student = {a["name"].split()[0]: a["id"] for a in accounts["students"]}
driver_ids = {a["name"].split()[0]: a["id"] for a in accounts["drivers"]}
_, stops = call("GET", "/locations")
stop = {s["name"]: s["id"] for s in stops}


def demo_token(role, uid):
    return call("POST", "/demo/login", body={"role": role, "id": uid})[1]["sessionToken"]


def driver_token_for_booking(student_tok, booking_id):
    _, d = call("GET", f"/bookings/{booking_id}/driver", student_tok)
    return demo_token("driver", d["id"]), d


# ---- AUTH -------------------------------------------------------------------
st, body = call("POST", "/demo/login", body={"role": "student", "id": student["Rohan"]})
record("TA-AUTH-001", st == 200 and bool(body.get("sessionToken")) and body["name"].startswith("Rohan"),
       f"HTTP {st}; session token issued for {body.get('name')}")

st, body = call("POST", "/auth/student/register",
                body={"name": "QA Student", "email": "qa.tester@gmail.com", "password": "Passw0rd!"})
record("TA-AUTH-002", st == 403, f"HTTP {st}: {err(body)}")

st, body = call("POST", "/auth/student/register",
                body={"name": "QA Student", "email": "qa_tester@thapar.edu", "password": "Passw0rd!"})
ok_reg = st in (200, 201) and bool(body.get("sessionToken"))
st2, body2 = call("POST", "/auth/student/login", body={"email": "qa_tester@thapar.edu", "password": "wrong-pass"})
record("TA-AUTH-003", ok_reg and st2 == 401,
       f"Register HTTP {st}; login with wrong password HTTP {st2}: {err(body2)}")

codes = [call("POST", "/auth/student/login", body={"email": "qa_tester@thapar.edu", "password": "bad"})[0]
         for _ in range(4)]  # 1 failure above + 4 = 5 failures
st, body = call("POST", "/auth/student/login", body={"email": "qa_tester@thapar.edu", "password": "Passw0rd!"})
record("TA-AUTH-004", st in (401, 423, 429) and all(c == 401 for c in codes),
       f"5 wrong attempts → {[401] + codes}; then correct password HTTP {st}: {err(body)}")

st, body = call("GET", "/students/me/bookings")
record("TA-AUTH-005", st == 401, f"No token → HTTP {st}: {err(body)}")

rohan = demo_token("student", student["Rohan"])
st, body = call("GET", "/autos/mine", rohan)
record("TA-AUTH-006", st == 403, f"Student token on driver endpoint → HTTP {st}")

# ---- BOOKING ------------------------------------------------------------------
st, body = call("GET", f"/availability?pickupId={stop['Main Gate']}&dropId={stop['Library']}&seats=2", rohan)
record("TA-BOOK-001", st == 200 and body["fare"] == 20 and body["farePerSeat"] == 10,
       f"HTTP {st}; fare ₹{body.get('fare')} for 2 seats, private ₹{body.get('privateFare')}, "
       f"idle autos {body.get('idleAutosAvailable')}")

st0, b0 = call("GET", f"/availability?pickupId={stop['Main Gate']}&dropId={stop['Library']}&seats=0", rohan)
st8, b8 = call("GET", f"/availability?pickupId={stop['Main Gate']}&dropId={stop['Library']}&seats=8", rohan)
st7, _ = call("GET", f"/availability?pickupId={stop['Main Gate']}&dropId={stop['Library']}&seats=7", rohan)
record("TA-BOOK-002", st0 == 400 and st8 == 400 and st7 == 200,
       f"seats=0 → HTTP {st0}; seats=8 → HTTP {st8}; seats=7 → HTTP {st7}")

st, body = call("POST", "/bookings", rohan,
                {"pickupId": stop["Hostel A"], "dropId": stop["Hostel A"], "seats": 1})
record("TA-BOOK-003", st == 400, f"HTTP {st}: {err(body)}")

st, rb = call("POST", "/bookings", rohan,
              {"pickupId": stop["Main Gate"], "dropId": stop["Library"], "seats": 2, "rideType": "SHARED"})
otp_ok = isinstance(rb.get("otp"), str) and len(rb["otp"]) == 4 and rb["otp"].isdigit()
record("TA-BOOK-004", st in (200, 201) and rb["fare"] == 20 and rb["status"] == "PENDING" and otp_ok,
       f"HTTP {st}; status {rb.get('status')}, fare ₹{rb.get('fare')}, 4-digit OTP issued, "
       f"pooled={rb.get('pooled')}")
rohan_booking = rb["bookingId"]
call("POST", f"/bookings/{rohan_booking}/pay", rohan)

ananya = demo_token("student", student["Ananya"])
st, ab = call("POST", "/bookings", ananya,
              {"pickupId": stop["Hostel A"], "dropId": stop["Academic Block"], "seats": 1})
record("TA-BOOK-005", st in (200, 201) and ab.get("pooled") is True,
       f"HTTP {st}; pooled={ab.get('pooled')}, same auto as Rohan: {ab.get('autoId') == rb.get('autoId')}")
ananya_booking = ab["bookingId"]
call("POST", f"/bookings/{ananya_booking}/pay", ananya)

kabir = demo_token("student", student["Kabir"])
st, kb = call("POST", "/bookings", kabir,
              {"pickupId": stop["Library"], "dropId": stop["Main Gate"], "seats": 1, "rideType": "PRIVATE"})
kdrv_tok, kdrv = driver_token_for_booking(kabir, kb["bookingId"]) if st in (200, 201) else (None, {})
record("TA-BOOK-006", st in (200, 201) and kb["fare"] == 40 and kb["rideType"] == "PRIVATE"
       and kb["seats"] == kdrv.get("capacity"),
       f"HTTP {st}; rideType {kb.get('rideType')}, fare ₹{kb.get('fare')}, seats {kb.get('seats')} "
       f"= auto capacity {kdrv.get('capacity')}")

st, body = call("POST", "/bookings", kabir,
                {"pickupId": stop["Library"], "dropId": stop["Main Gate"], "seats": 1, "rideType": "LUXURY"})
record("TA-BOOK-007", st == 400, f"HTTP {st}: {err(body)}")

call("POST", f"/bookings/{kb['bookingId']}/pay", kabir)
st, body = call("POST", f"/bookings/{kb['bookingId']}/cancel", kabir)
_, kauto = call("GET", "/autos/mine", kdrv_tok)
record("TA-BOOK-008", st == 200 and body["status"] == "CANCELLED",
       f"HTTP {st}; status {body.get('status')}; driver's auto now {kauto.get('status')}, "
       f"seats booked {kauto.get('seatsBooked')}")

# ---- RIDE (driver side) --------------------------------------------------------
drv_tok, drv = driver_token_for_booking(rohan, rohan_booking)
st, body = call("POST", f"/autos/mine/bookings/{rohan_booking}/board", drv_tok, {"otp": "12"})
st2, body2 = call("POST", f"/autos/mine/bookings/{rohan_booking}/board", drv_tok,
                  {"otp": "0000" if rb["otp"] != "0000" else "1111"})
record("TA-RIDE-001", st == 400 and st2 in (400, 409),
       f"'12' → HTTP {st} ({err(body)}); wrong 4-digit OTP → HTTP {st2} ({err(body2)})")

st, body = call("POST", f"/autos/mine/bookings/{rohan_booking}/board", drv_tok, {"otp": rb["otp"]})
record("TA-RIDE-002", st == 200 and body.get("status") == "ONBOARD",
       f"HTTP {st}; booking status {body.get('status') if isinstance(body, dict) else body}")

st, body = call("POST", f"/bookings/{rohan_booking}/cancel", rohan)
record("TA-RIDE-003", st == 409, f"HTTP {st}: {err(body)}")

st, body = call("POST", "/autos/mine/online", drv_tok, {"online": False})
record("TA-DRV-002", st == 409, f"Going offline mid-trip → HTTP {st}: {err(body)}")

wrong = "0000" if ab["otp"] != "0000" else "1111"
codes = [call("POST", f"/autos/mine/bookings/{ananya_booking}/board", drv_tok, {"otp": wrong})[0] for _ in range(5)]
st, body = call("POST", f"/autos/mine/bookings/{ananya_booking}/board", drv_tok, {"otp": ab["otp"]})
record("TA-RIDE-004", st != 200 and all(c != 200 for c in codes),
       f"5 wrong OTPs → {codes}; then correct OTP HTTP {st}: {err(body)}")

# An unpaid booking that joins the same auto before the trip ends.
st_k, kb2 = call("POST", "/bookings", kabir,
                 {"pickupId": stop["Main Gate"], "dropId": stop["Library"], "seats": 1})
_, manifest = call("GET", "/autos/mine/manifest", drv_tok)
paid_fares = sum(m["fare"] for m in manifest if m["status"] in ("PAID", "ONBOARD"))
_, before = call("GET", "/drivers/me/earnings", drv_tok)
st, _ = call("POST", "/autos/mine/complete-trip", drv_tok)
_, rafter = call("GET", f"/bookings/{rohan_booking}", rohan)
_, after = call("GET", "/drivers/me/earnings", drv_tok)
_, auto_after = call("GET", "/autos/mine", drv_tok)
record("TA-RIDE-005", st == 200 and rafter["status"] == "COMPLETED"
       and after["todayEarnings"] - before["todayEarnings"] == paid_fares and auto_after["status"] == "IDLE",
       f"HTTP {st}; booking {rafter.get('status')}; today's earnings ₹{before.get('todayEarnings')} → "
       f"₹{after.get('todayEarnings')} (paid fares on trip ₹{paid_fares}); auto {auto_after.get('status')}")
_, k_after = call("GET", f"/bookings/{kb2.get('bookingId')}", kabir)
record("TA-RIDE-007", st_k in (200, 201) and kb2.get("autoId") == rb["autoId"] and k_after.get("status") == "CANCELLED",
       f"Unpaid booking on same auto: {kb2.get('autoId') == rb['autoId']}; status after trip end "
       f"{k_after.get('status')}; not counted in earnings")

st6, b6 = call("POST", f"/bookings/{rohan_booking}/rate", rohan, {"rating": 6})
st5, b5 = call("POST", f"/bookings/{rohan_booking}/rate", rohan, {"rating": 5, "feedback": "Quick ride"})
record("TA-RIDE-006", st6 == 400 and st5 == 200 and b5.get("rating") == 5,
       f"rating 6 → HTTP {st6}; rating 5 → HTTP {st5}, saved {b5.get('rating') if isinstance(b5, dict) else b5}★")

# ---- DRIVER availability ---------------------------------------------------------
balwinder = demo_token("driver", driver_ids["Balwinder"])
_, a_before = call("GET", f"/availability?pickupId={stop['Hostel B']}&dropId={stop['Sports Complex']}&seats=1", rohan)
st, body = call("POST", "/autos/mine/online", balwinder, {"online": False})
_, a_after = call("GET", f"/availability?pickupId={stop['Hostel B']}&dropId={stop['Sports Complex']}&seats=1", rohan)
call("POST", "/autos/mine/online", balwinder, {"online": True})
record("TA-DRV-001", st == 200 and body.get("online") is False
       and a_after["idleAutosAvailable"] == a_before["idleAutosAvailable"] - 1,
       f"HTTP {st}; online={body.get('online')}; idle autos {a_before.get('idleAutosAvailable')} → "
       f"{a_after.get('idleAutosAvailable')} (then set back online)")

json.dump({"executed": datetime.now().strftime("%d %b %Y %H:%M"), "base": BASE, "results": results},
          open(__file__.rsplit("/", 1)[0] + "/results.json", "w"), indent=2, ensure_ascii=False)
print(f"\n{sum(r['status'] == 'Pass' for r in results.values())}/{len(results)} passed")
