// Parses the Spring Boot API's real response bodies with the app's models.
//
// The fixtures in test/fixtures/ are written by ContractFixtureTest in the
// thapar_auto_api project, straight from the running HTTP stack. If the server
// renames or retypes a field, regenerate them there and this suite fails here,
// rather than the app failing at runtime on a student's phone.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:thapar_auto_app/models/auto.dart';
import 'package:thapar_auto_app/models/booking.dart';
import 'package:thapar_auto_app/models/driver.dart';
import 'package:thapar_auto_app/models/location.dart';

dynamic fixture(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync());

void main() {
  test('locations parse in route order', () {
    final stops = (fixture('locations.json') as List)
        .map((e) => CampusLocation.fromJson(e as Map<String, dynamic>))
        .toList();
    expect(stops, isNotEmpty);
    expect(stops.first.name, 'Main Gate');
    expect(stops.map((s) => s.stopOrder), orderedEquals([1, 2, 3, 4, 5, 6]));
  });

  test('booking parses, including stop names and the pooled flag', () {
    final b = BookingResult.fromJson(fixture('booking.json') as Map<String, dynamic>);
    expect(b.pickupName, 'Main Gate');
    expect(b.dropName, 'Library');
    expect(b.seats, 2);
    expect(b.fare, 20);
    expect(b.status, BookingStatus.pending);
    expect(b.isPaid, isFalse);
    expect(b.pooled, isFalse);
    expect(b.otp, matches(RegExp(r'^\d{4}$')), reason: 'the rider needs a boarding OTP');
    expect(b.isWaitingForPickup, isTrue);
    expect(b.canRate, isFalse);
  });

  test('availability parses an empty and a non-empty pool', () {
    final empty = AvailabilityResult.fromJson(
        fixture('availability.json') as Map<String, dynamic>);
    expect(empty.fare, 20, reason: 'server quotes 2 seats at 10');
    expect(empty.direction, 'FORWARD');

    final pooled = AvailabilityResult.fromJson(
        fixture('availability_pooled.json') as Map<String, dynamic>);
    expect(pooled.poolableAutos, hasLength(1));
    expect(pooled.poolableAutos.first.seatsAvailable, greaterThan(0));
    expect(pooled.hasAnyAuto, isTrue);
  });

  test('auto status compares against the server spelling', () {
    final auto = AutoInfo.fromJson(fixture('auto.json') as Map<String, dynamic>);
    // The old backend returned lower-case 'enroute'; this guards against the
    // dashboard silently never showing the passenger list again.
    expect(auto.isEnroute, isTrue);
    expect(auto.isIdle, isFalse);
    expect(auto.seatsAvailable, auto.capacity - auto.seatsBooked);
  });

  test('manifest rows carry names, not raw stop ids or emails', () {
    final rows = (fixture('manifest.json') as List)
        .map((e) => TripBooking.fromJson(e as Map<String, dynamic>))
        .toList();
    expect(rows, isNotEmpty);
    expect(rows.first.passengerName, 'Contract Student');
    expect(rows.first.pickupName, 'Main Gate');
    final raw = (fixture('manifest.json') as List).first as Map<String, dynamic>;
    expect(raw.containsKey('passengerEmail'), isFalse);
    expect(raw.containsKey('email'), isFalse);
  });

  test('driver details parse with nullable QR', () {
    final d = DriverInfo.fromJson(fixture('driver.json') as Map<String, dynamic>);
    expect(d.name, 'Contract Driver');
    expect(d.vehicleNumber, 'PB11-CT-0001');
    expect(d.qrCodeUrl, isNull, reason: 'no QR uploaded yet in the fixture');
  });

  test('sign-in responses carry the fields AppState reads', () {
    final student = fixture('student_login.json') as Map<String, dynamic>;
    for (final key in ['id', 'name', 'email', 'sessionToken']) {
      expect(student[key], isA<String>(), reason: 'student login must return $key');
    }

    final driver = fixture('driver_login.json') as Map<String, dynamic>;
    for (final key in ['driverId', 'name', 'phone', 'autoId', 'sessionToken']) {
      expect(driver[key], isA<String>(), reason: 'driver login must return $key');
    }
  });

  test('queue position parses whether or not the auto is queued', () {
    final q = fixture('queue_position.json') as Map<String, dynamic>;
    expect(q.containsKey('position'), isTrue);
    expect(q['position'], anyOf(isNull, isA<int>()));
  });

  test('errors always carry an "error" message', () {
    final e = fixture('error.json') as Map<String, dynamic>;
    expect(e['error'], isA<String>());
    expect(e['status'], 400);
  });
}
