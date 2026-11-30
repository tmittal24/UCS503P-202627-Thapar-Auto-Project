---
geometry: "margin=0.85in"
fontsize: 10pt
linestretch: 1.0
colorlinks: true
header-includes:
  - \usepackage{graphicx}
urlcolor: blue
linkcolor: black
---

\begin{center}

\vspace*{0.3in}

{\Large \textbf{MINI PROJECT REPORT}}

\vspace{0.25in}

{\LARGE \textbf{THAPAR AUTO}}

\vspace{0.12in}

{\large \textbf{A Campus Auto-Rickshaw Pooling and Booking System}}

\vspace{0.35in}

{\large Course: \textbf{UCS553 -- Enterprise Web Application}}

\vspace{0.45in}

{\large \textbf{Under the Guidance of}}

\vspace{0.1in}

{\large [GUIDE NAME], Assistant Professor}

\vspace{0.1in}

{\large Computer Science and Engineering Department}

\vspace{0.45in}

{\large \textbf{Submitted By}}

\vspace{0.1in}

\begin{tabular}{ll}
\textbf{[ROLL NO 1]} & \textbf{[STUDENT NAME 1]} \\[3pt]
\textbf{[ROLL NO 2]} & \textbf{[STUDENT NAME 2]} \\[3pt]
\textbf{[ROLL NO 3]} & \textbf{[STUDENT NAME 3]} \\
\end{tabular}

\vspace{0.45in}

{\large \textit{In Partial Fulfilment of the Requirements for the Degree of}}

\vspace{0.1in}

{\large \textbf{Bachelor of Engineering in Computer Engineering}}

\vspace{0.5in}

{\large \textbf{COMPUTER SCIENCE AND ENGINEERING DEPARTMENT}}

\vspace{0.1in}

{\large \textbf{THAPAR INSTITUTE OF ENGINEERING AND TECHNOLOGY}}

\vspace{0.1in}

{\large \textbf{PATIALA, PUNJAB -- 147004}}

\vspace{0.25in}

{\large \textbf{NOVEMBER 2026}}

\end{center}

\newpage

# Abstract {-}

Thapar Auto is a two-tier campus transport application that lets students of Thapar
Institute of Engineering and Technology reserve a seat in a shared auto-rickshaw
travelling between fixed campus stops, and lets auto drivers register, view their
passenger manifest and close a trip. The system addresses a daily campus problem:
autos leave partly empty while students wait at other stops, because neither side can
see the other.

The client is a Flutter application written in Dart that runs from a single codebase on
Android and in a web browser. It communicates over HTTP/JSON with a Node.js and Express
server that persists data in an embedded SQLite database through six relational tables.
The server implements a seat-pooling matcher: it first tries to add a new passenger to
an auto already travelling in a compatible direction whose committed route covers the
requested stops, and only dispatches a fresh auto from a cyclic first-in-first-out idle
queue when no such auto exists.

Student identity is established by Google Sign-In restricted to the thapar.edu domain.
The server independently verifies the token issued by Google and returns an opaque
bearer token, stored only as a SHA-256 hash, which authorises subsequent requests.
The working prototype supports the complete journey from sign-in through availability
preview, booking, UPI payment display and seat confirmation.

*(Word count: 196)*

\newpage

# Note on the Technology Stack {-}

This report describes the project exactly as it is implemented. The reader should note
at the outset that **Thapar Auto is not implemented in Java**. The client is written in
**Dart** (Flutter framework) and the server in **JavaScript** (Node.js with Express),
with **SQLite** as the database engine accessed through the `better-sqlite3` driver.

There are therefore no Servlets, no JSP pages, no JDBC connections and no Tomcat
deployment in this project. The single hand-written JVM-language source file in the
entire codebase is `MainActivity.kt`, a four-line Kotlin class that hosts the Flutter
engine on Android.

Where the prescribed report structure asks for Java-specific material, this report
presents the project's genuine equivalent and says so plainly:

| Section asked for | What this project actually uses |
|---|---|
| 3.6 Collection Framework | Dart's `List`, `Map` and `Set` from `dart:core` |
| 3.7 Database Connectivity | `better-sqlite3` (synchronous SQLite driver for Node.js) |
| 3.3 Classes and Interfaces | Dart classes and widgets; JavaScript modules |
| 3.5 Exception Handling | Dart `try`/`catch`/`on` and custom `Exception` subclasses |

Every class name, method name, route, table, column and version number quoted in this
report was read directly from the source tree and independently re-verified against the
files. Nothing has been invented to fit the template.

\newpage

\setcounter{tocdepth}{2}
\renewcommand{\contentsname}{Table of Contents}
\tableofcontents

\newpage

# Chapter 1: Introduction

## 1.1 Introduction to the Project

Thapar Auto is a campus transport booking system built for the Thapar Institute of
Engineering and Technology, Patiala. The campus is served by shared auto-rickshaws that
circulate between a fixed sequence of stops. The application gives students a way to
reserve a seat on one of these autos before walking to a stop, and gives drivers a
screen showing who is waiting, where they board and where they alight.

The system is built as two independent tiers. The first is a Flutter application written
in Dart, compiled from one codebase to both an Android APK and a browser build. The
second is a REST-style API server written in JavaScript on Node.js using the Express
framework, backed by an embedded SQLite database.

The distinguishing feature is **seat pooling**. The server does not treat a booking as a
request for a private vehicle. When a student requests seats, the matcher first searches
for an auto that is already on the road, travelling in a compatible direction, with
enough free seats, and whose committed route still covers the student's pickup and drop
points. Only when no such auto exists does it dispatch a fresh auto from the idle queue.
This raises the average occupancy of each vehicle and shortens waiting time.

## 1.2 Problem Statement

Campus auto transport at present operates without any shared information between the two
parties involved:

1. **Students cannot see supply.** A student walking to a stop has no way of knowing
   whether an auto is approaching, how many seats remain on it, or how long the wait
   will be. The decision to walk or wait is made blind.

2. **Drivers cannot see demand.** A driver travelling between two stops cannot know that
   a student standing at an intermediate stop wants to travel in the same direction. The
   auto passes with empty seats while a student waits for the next one.

3. **No structured record exists.** Fares are settled informally and no record of trips,
   occupancy or payment status is kept, so there is no basis for measuring utilisation.

4. **Access is uncontrolled.** A campus transport service should be restricted to members
   of the institute, but an informal service has no way to verify that a user is in fact
   a Thapar student.

The problem is therefore one of coordination: both sides hold information the other
needs, and no channel exists to exchange it.

## 1.3 Objectives of the Project

The project set out to achieve the following, all of which are implemented in the
submitted prototype:

1. To restrict student access to holders of a verified `@thapar.edu` Google account, with
   the verification performed on the server rather than trusted from the client.
2. To let a student select a pickup stop, a drop stop and a seat count, and see a live
   preview of what is available before committing to a booking.
3. To implement a pooling matcher that adds a passenger to a compatible auto already in
   service, in preference to dispatching a new one.
4. To maintain a fair cyclic queue of idle autos so that dispatch rotates among drivers
   by waiting time rather than arbitrarily.
5. To compute a transparent flat fare and display the driver's UPI QR code so payment can
   be settled directly.
6. To give drivers a dashboard showing their queue position, their passenger manifest and
   a control to close a completed trip.
7. To persist a session so that a returning user is not asked to sign in on every launch,
   while allowing that session to be revoked on the server at logout.

## 1.4 Scope of the Project

**In scope.** Student authentication through Google Sign-In with institutional domain
enforcement; a server-verified session mechanism; a catalogue of ordered campus stops;
an availability preview; a direction-aware pooling and dispatch algorithm; flat fare
computation; booking creation; display of the driver's UPI QR code; self-reported payment
confirmation; a driver registration flow with mobile-number OTP; and a driver dashboard
with trip completion.

**Out of scope.** The following were deliberately not attempted, and the code says so in
its own comments:

- **Live GPS tracking.** No vehicle location is captured. The system reasons about
  position only in terms of the ordinal index of campus stops.
- **Verified payment.** The `Confirm Seat` action is a self-report by the student. The
  project does not integrate a payment gateway, and no webhook confirms that money moved.
  Marking a booking `PAID` is an honour-system action.
- **Push notification.** The driver dashboard refreshes by polling every five seconds.
- **Trip history.** The `bookings` table records a payment status but no trip lifecycle
  state, so completed and active rides cannot be distinguished after the fact.
- **Administrative reporting.** There is no administrator role or reporting interface.

\newpage

# Chapter 2: System Design

## 2.1 System Architecture

The system follows a classic three-layer separation, distributed across two deployable
tiers that communicate over HTTP using JSON.

**Presentation layer (Flutter/Dart, client).** Seven screen classes render the interface
and capture input. They hold no business rules. Application-wide session state is kept in
a single `AppState` object, an implementation of Flutter's `ChangeNotifier`, injected at
the root of the widget tree by the `provider` package. When `AppState` changes it calls
`notifyListeners()` and every dependent widget rebuilds.

**Service / data-access layer (Flutter/Dart, client).** `ApiService` is the sole gateway
to the network. It owns the base URL, attaches the bearer token to outbound requests,
decodes responses, and converts HTTP failures into typed Dart exceptions. No screen ever
constructs an HTTP request itself. `SessionService` persists the session to device
storage and `GoogleAuthService` owns the single shared Google Sign-In instance.

**Business logic layer (Node.js/Express, server).** `server.js` declares seventeen routes
and performs request validation and authorisation. All transport-domain reasoning,
however, lives in `matching.js`: direction inference, route-coverage tests, pooling
candidate selection, idle-queue dispatch, fare computation and queue position. `auth.js`
holds the identity logic.

**Persistence layer (SQLite, server).** `db.js` creates the schema, runs startup
migrations, seeds the campus stops and exports a single open database handle. SQLite runs
in WAL (write-ahead logging) journal mode.

A deliberate architectural decision is that **the client is never trusted with identity**.
The booking route derives the student from the session token and explicitly discards any
`student_id` supplied in the request body.

```plantuml
@startuml
skinparam componentStyle rectangle
skinparam shadowing false

package "Client Tier -- Flutter / Dart" {
  [Presentation Layer\n7 Screen Widgets] as UI
  [State Layer\nAppState (ChangeNotifier)] as STATE
  [Service Layer\nApiService, SessionService,\nGoogleAuthService] as SVC
}

cloud "Google Identity" as GOOGLE

package "Server Tier -- Node.js / Express" {
  [Routing & Authorisation\nserver.js] as ROUTES
  [Authentication\nauth.js] as AUTH
  [Business Logic\nmatching.js] as MATCH
  [Data Access\ndb.js] as DAO
}

database "SQLite\nthapar_auto.db" as DB

UI --> STATE : reads / updates
UI --> SVC : invokes
STATE --> SVC
SVC --> GOOGLE : Google Sign-In
SVC --> ROUTES : HTTP / JSON\nBearer token
ROUTES --> AUTH : requireStudent
AUTH --> GOOGLE : verify token
ROUTES --> MATCH
MATCH --> DAO
AUTH --> DAO
DAO --> DB
@enduml
```

**Figure 2.1 -- System architecture.** The diagram shows the two tiers and the strict
layering inside each. Every network call from the client funnels through `ApiService`,
and every database statement on the server funnels through the single handle exported by
`db.js`. Note that both the client and the server talk to Google independently: the
client obtains a token, and the server verifies it rather than trusting what it is told.

## 2.2 Use Case Diagram

Two human actors interact with the system, and Google Identity participates as a
supporting external actor during authentication.

```plantuml
@startuml
left to right direction
skinparam shadowing false
skinparam packageStyle rectangle

actor Student
actor Driver
actor "Google Identity" as Google

rectangle "Thapar Auto System" {
  usecase "Sign in with\n@thapar.edu account" as UC1
  usecase "View campus stops" as UC2
  usecase "Check seat availability" as UC3
  usecase "Book seat(s)" as UC4
  usecase "View driver details\nand UPI QR code" as UC5
  usecase "Confirm payment" as UC6
  usecase "Log out\n(revoke session)" as UC7

  usecase "Register with\nmobile number (OTP)" as UC8
  usecase "Upload UPI QR code" as UC9
  usecase "View queue position" as UC10
  usecase "View passenger manifest" as UC11
  usecase "Complete trip" as UC12

  usecase "Verify identity token" as UC13
  usecase "Pool onto\nen-route auto" as UC14
  usecase "Dispatch idle auto" as UC15
}

Student --> UC1
Student --> UC2
Student --> UC3
Student --> UC4
Student --> UC5
Student --> UC6
Student --> UC7

Driver --> UC8
Driver --> UC9
Driver --> UC10
Driver --> UC11
Driver --> UC12

UC1 ..> UC13 : <<include>>
UC13 --> Google
UC4 ..> UC14 : <<include>>
UC14 ..> UC15 : <<extend>>\n[no poolable auto]
@enduml
```

**Figure 2.2 -- Use case diagram.** The student's seven use cases form the booking
journey; the driver's five cover registration and trip operation. Two relationships carry
real design meaning: sign-in *includes* server-side token verification, and booking
*includes* the pooling attempt, which *extends* into dispatching a fresh idle auto only
when no compatible auto is already in service.

## 2.3 Class Diagram

The diagram below shows the principal client-side Dart classes and the server-side
modules, with the relationships that actually exist in the code.

```plantuml
@startuml
skinparam classAttributeIconSize 0
skinparam shadowing false

enum UserRole {
  none
  student
  driver
}

class AppState <<ChangeNotifier>> {
  - SessionService _session
  + UserRole role
  + String? studentId
  + String? studentName
  + String? studentEmail
  + String? driverId
  + String? autoId
  + bool restoring
  + loginStudent(id, name, email, sessionToken)
  + loginDriver(driverId, name, phone, autoId)
  + logout()
  - _restore()
  - _clearStudent()
}

class ApiService {
  + {static} String? sessionToken
  - Map<String,String> _headers
  - Map<String,dynamic> _decode(Response)
  + getLocations() : List<CampusLocation>
  + loginStudent(idToken, accessToken)
  + me()
  + logout()
  + registerDriver(...)
  + getDriver(id) : DriverInfo
  + getAvailability(...) : AvailabilityResult
  + requestBooking(...) : BookingResult
  + confirmPayment(bookingId)
  + getAuto(id) : AutoInfo
  + getAutoBookings(id) : List<TripBooking>
  + getQueuePosition(id) : int?
  + completeTrip(id) : AutoInfo
}

class ApiException {
  + String message
}
class SessionExpiredException

class SessionService {
  + saveStudent(id, name, email, sessionToken)
  + saveDriver(driverId, name, phone, autoId)
  + loadSession() : Map<String,String>?
  + clear()
}

class GoogleAuthService {
  + {static} GoogleAuthService instance
  + {static} String webClientId
  + GoogleSignIn googleSignIn
  + signOut()
}

class FirebaseBoot {
  + {static} bool available
  + {static} String? unavailableReason
  + {static} initialise()
}

class ApiConfig {
  + {static} String baseUrl
  + {static} String thaparEmailDomain
  + {static} int farePerSeat
  + {static} int minAdvanceBookingMinutes
}

class CampusLocation {
  + String id
  + String name
  + int stopOrder
  + fromJson(Map)
}
class BookingResult {
  + String bookingId
  + String autoId
  + int fare
  + bool pooled
  + fromJson(Map)
}
class AutoInfo
class DriverInfo
class TripBooking
class AvailabilityResult

class StudentLoginScreen
class StudentHomeScreen
class StudentPaymentScreen
class StudentTripStatusScreen
class DriverLoginScreen
class DriverDashboardScreen
class RoleSelectScreen

ApiException <|-- SessionExpiredException
AppState --> SessionService : persists via
AppState --> ApiService : revokes session
AppState ..> UserRole
ApiService ..> ApiException : throws
ApiService ..> ApiConfig : reads baseUrl
ApiService ..> CampusLocation
ApiService ..> BookingResult
ApiService ..> AvailabilityResult
ApiService ..> AutoInfo
ApiService ..> DriverInfo
ApiService ..> TripBooking

StudentLoginScreen --> GoogleAuthService
StudentLoginScreen --> ApiService
StudentLoginScreen --> AppState
StudentHomeScreen --> ApiService
StudentHomeScreen --> AppState
StudentPaymentScreen --> ApiService
DriverLoginScreen --> FirebaseBoot
DriverLoginScreen --> ApiService
DriverDashboardScreen --> ApiService
RoleSelectScreen ..> StudentLoginScreen
RoleSelectScreen ..> DriverLoginScreen
@enduml
```

**Figure 2.3 -- Client class diagram.** `AppState` is the only mutable shared state and
the only `ChangeNotifier`; every screen reaches the network exclusively through
`ApiService`. The inheritance edge that matters is `SessionExpiredException` extending
`ApiException`, which lets a caller catch an expired session specifically or all API
failures generally. `ApiConfig`, `GoogleAuthService` and `FirebaseBoot` expose only
static or singleton members and hold no per-instance state.

## 2.4 Activity Diagram

The following models the booking activity, which is the system's central flow and the
place where the pooling decision is taken.

```plantuml
@startuml
skinparam shadowing false
start
:Student selects pickup, drop and seat count;
if (pickup == drop?) then (yes)
  :Show "Pickup and drop must be different";
  stop
endif
:Debounce 350 ms;
:GET /availability;
:Display poolable autos and idle queue depth;
:Student taps "Book Auto";
:POST /bookings with bearer token;

partition "Server: requestBooking()" {
  :Derive studentId from session token\n(ignore any client-supplied id);
  :Validate seats >= 1;
  :direction = FORWARD if pickup.stop_order < drop.stop_order\nelse BACKWARD;
  if (A compatible en-route auto exists?) then (yes)
    :Select the most-full candidate\n(best-fit heuristic);
    :Widen end_stop_order if required;
    :pooled = true;
  else (no)
    if (Idle queue empty?) then (yes)
      :Throw "No autos available right now";
      stop
    endif
    :Pop longest-waiting idle auto;
    if (seats > capacity?) then (yes)
      :Throw "Requested seats exceed capacity";
      stop
    endif
    :Set status = enroute, direction,\nstart/current/end_stop_order;
    :pooled = false;
  endif
  :fare = seats x FARE_PER_SEAT;
  :INSERT INTO bookings (payment_status = PENDING);
  :UPDATE autos SET seats_booked = seats_booked + seats;
}

:Show Confirm & Pay screen\nwith driver details and UPI QR;
:Student pays by UPI and taps confirm;
:POST /bookings/:id/pay;
:Verify booking belongs to this student;
:UPDATE bookings SET payment_status = PAID;
:Show Seat Confirmed screen;
stop
@enduml
```

**Figure 2.4 -- Activity diagram for the booking flow.** The whole server-side block runs
inside a single SQLite transaction, so a booking row and the corresponding seat increment
on the auto are committed together or not at all. The branch in the middle is the pooling
decision: the system prefers an auto already in service and dispatches a new one only as
a fallback.

## 2.5 Database Design / ER Diagram

The database is a single SQLite file, `thapar_auto.db`, containing six tables. The schema
is created by `db.js` at startup using `CREATE TABLE IF NOT EXISTS`.

```plantuml
@startuml
skinparam shadowing false
hide circle
skinparam linetype ortho

entity "locations" as loc {
  * id : TEXT <<PK>>
  --
  * name : TEXT
  * stop_order : INTEGER
}

entity "students" as stu {
  * id : TEXT <<PK>>
  --
  * name : TEXT
  * email : TEXT
  --
  idx_students_email_unique
  UNIQUE(lower(email))
}

entity "drivers" as drv {
  * id : TEXT <<PK>>
  --
  * name : TEXT
  phone : TEXT
  * capacity : INTEGER
  vehicle_number : TEXT
  qr_code_url : TEXT
}

entity "autos" as aut {
  * id : TEXT <<PK>>
  --
  * driver_id : TEXT <<FK>>
  * capacity : INTEGER
  * status : TEXT = 'idle'
  * seats_booked : INTEGER = 0
  direction : TEXT
  start_stop_order : INTEGER
  current_stop_order : INTEGER
  end_stop_order : INTEGER
  queued_at : INTEGER
}

entity "bookings" as bok {
  * id : TEXT <<PK>>
  --
  * student_id : TEXT <<FK>>
  * auto_id : TEXT <<FK>>
  * pickup_id : TEXT <<FK>>
  * drop_id : TEXT <<FK>>
  * seats : INTEGER
  * fare : INTEGER
  * payment_status : TEXT = 'PENDING'
  * created_at : INTEGER
}

entity "sessions" as ses {
  * token_hash : TEXT <<PK>>
  --
  * student_id : TEXT <<FK>>
  * created_at : INTEGER
  * expires_at : INTEGER
  --
  idx_sessions_student
}

drv ||--o{ aut : "owns"
stu ||--o{ bok : "makes"
aut ||--o{ bok : "carries"
loc ||--o{ bok : "pickup"
loc ||--o{ bok : "drop"
stu ||--o{ ses : "holds"
@enduml
```

**Figure 2.5 -- Entity-relationship diagram.** Every primary key is a TEXT UUID rather
than an auto-increment integer, which keeps identifiers stable and non-guessable. The
`bookings` table is the junction of the whole model, referencing a student, an auto and
two locations. The `sessions` table stores only the SHA-256 hash of a bearer token, never
the token itself.

**Table 2.1 -- Table responsibilities**

| Table | Rows represent | Key design points |
|---|---|---|
| `locations` | An ordered campus stop | `stop_order` is the sole geometry the matcher uses |
| `students` | A verified Thapar student | Case-insensitive unique email via expression index |
| `drivers` | A registered driver | `capacity` constrained to 4, 5 or 7 at the route level |
| `autos` | A vehicle and its live trip state | `status` is `idle` or `enroute`; `queued_at` orders the FIFO queue |
| `bookings` | One student's seats on one auto | Fare frozen at booking time |
| `sessions` | An active login | Hash-only storage; expiry checked on every request |

Two startup migrations run automatically, both written because the prototype's earlier
behaviour had caused real defects:

1. **Additive column migration.** `CREATE TABLE IF NOT EXISTS` does nothing when a table
   already exists, so a newly added column never reaches an existing database file. A
   declarative list of added columns is applied with `ALTER TABLE`. This repaired a live
   fault in which driver registration failed with *"table drivers has no column named
   qr\_code\_url"*.

2. **One-student-row-per-email migration.** The prototype inserted a new student row on
   every login, so one person could accumulate many identities. The migration groups rows
   by `lower(email)`, keeps the earliest, reassigns that person's bookings onto it,
   deletes the duplicates, and then creates the unique expression index that prevents the
   problem recurring. When run against the development database it merged seven and nine
   duplicate rows for two real student accounts.

## 2.6 Module Description

**Table 2.2 -- Module description**

| # | Module | Tier | Responsibility |
|---|---|---|---|
| M1 | Authentication | Both | Google Sign-In on the client; server-side token verification; issue, validate and revoke bearer sessions |
| M2 | Session Persistence | Client | Store and restore the logged-in role and token across launches; validate on launch |
| M3 | Stop Catalogue | Both | Serve and render the ordered list of campus stops |
| M4 | Availability Preview | Both | Read-only query showing joinable autos and idle-queue depth |
| M5 | Booking and Matching | Server | Direction inference, pooling, idle dispatch, fare, transactional booking |
| M6 | Payment Display | Both | Show driver details and UPI QR; record self-reported payment |
| M7 | Driver Registration | Both | Mobile OTP authentication; capacity and QR upload |
| M8 | Driver Operations | Both | Queue position, passenger manifest, trip completion |

\newpage

# Chapter 3: Implementation

## 3.1 Technologies and Tools Used

**Table 3.1 -- Technologies and tools**

| Tool / Technology | Version | Purpose |
|---|---|---|
| Dart SDK | >=3.3.0 <4.0.0 | Client programming language |
| Flutter | 3.35.3 | Cross-platform UI framework (Android + Web) |
| Node.js | 18+ (bare `fetch`) | Server runtime |
| Express | ^4.19.2 | HTTP routing and middleware |
| SQLite | via better-sqlite3 ^11.3.0 | Embedded relational database (WAL mode) |
| google-auth-library | ^11.1.0 | Server-side Google ID-token verification |
| multer | ^1.4.5-lts.1 | Multipart upload of driver UPI QR images |
| cors | ^2.8.5 | Cross-origin access for the web build |
| uuid | ^9.0.1 | v4 random identifiers for primary keys |
| provider | ^6.1.2 | Dependency injection and state propagation |
| http | ^1.2.2 | Dart HTTP client |
| shared_preferences | ^2.3.2 | Key-value session persistence on device |
| google_sign_in | ^6.2.1 | Google authentication on the client |
| firebase_core / firebase_auth | ^3.6.0 / ^5.3.1 | Driver phone-number OTP authentication |
| image_picker | ^1.1.2 | Selecting the QR image, web-compatible via `XFile` |
| Android Gradle Plugin | 8.9.1 | Android build toolchain |
| Gradle | 8.13 | Build automation |
| Kotlin | 2.1.0 | Android host activity; JVM target 17 |
| Android NDK | 27.0.12077973 | Native build support |
| flutter_lints | ^4.0.0 | Static analysis |

## 3.2 Project Structure / Package Structure

The client contains exactly 22 Dart source files under `lib/`, organised into eight
subdirectories by responsibility.

```
thapar_auto_app/
|-- lib/
|   |-- main.dart                       Entry point; Firebase boot; root router
|   |-- firebase_options.dart           Generated per-platform Firebase config
|   |-- config/
|   |   `-- api_config.dart             Base URL, fare, email domain
|   |-- models/
|   |   |-- auto.dart                   AutoInfo, AvailabilityResult
|   |   |-- booking.dart                BookingResult, TripBooking
|   |   |-- driver.dart                 DriverInfo
|   |   `-- location.dart               CampusLocation
|   |-- screens/
|   |   |-- role_select_screen.dart     Student / Driver entry choice
|   |   |-- driver/
|   |   |   |-- driver_login_screen.dart      Phone -> OTP -> details wizard
|   |   |   `-- driver_dashboard_screen.dart  Queue, manifest, complete trip
|   |   `-- student/
|   |       |-- student_login_screen.dart     Google Sign-In
|   |       |-- student_home_screen.dart      Booking form and availability
|   |       |-- student_payment_screen.dart   Driver details and UPI QR
|   |       `-- student_trip_status_screen.dart  Confirmation
|   |-- services/
|   |   |-- api_service.dart            All HTTP access; typed exceptions
|   |   |-- firebase_boot.dart          Non-fatal Firebase initialisation
|   |   |-- google_auth_service.dart    Shared GoogleSignIn instance
|   |   `-- session_service.dart        SharedPreferences persistence
|   |-- state/
|   |   `-- app_state.dart              AppState (ChangeNotifier), UserRole
|   `-- widgets/
|       |-- location_dropdown.dart      Reusable stop selector
|       |-- primary_button.dart         Button with loading state
|       `-- seat_selector.dart          Seat count stepper
|-- android/
|   `-- app/src/main/kotlin/com/example/thapar_auto_app/MainActivity.kt
|-- web/
|   `-- index.html                      Google client id meta tag
|-- test/
|   `-- widget_test.dart                (default template; see 5.0)
`-- pubspec.yaml

thapar_auto_backend/
|-- server.js        17 routes, middleware wiring, static /uploads mount
|-- auth.js          Token verification, sessions, requireStudent
|-- matching.js      Pooling, dispatch, fare, queue position
|-- db.js            Schema, migrations, seed data, single DB handle
|-- auth.test.js     Authentication test suite
|-- uploads/         Driver UPI QR images
`-- thapar_auto.db   SQLite database file
```

## 3.3 Description of Classes and Interfaces

**Table 3.2 -- Client classes (Dart)**

| Class | Type | Responsibility |
|---|---|---|
| `ThaparAutoApp` | StatelessWidget | Root widget; installs `ChangeNotifierProvider` and theme |
| `_Root` | StatelessWidget | Session-restore gate; routes to home by role |
| `AppState` | ChangeNotifier | Single source of session truth; login, logout, restore |
| `UserRole` | enum | `none`, `student`, `driver` |
| `ApiService` | Service class | All 14 HTTP operations; bearer header; response decoding |
| `ApiException` | Exception | Base type for any API failure |
| `SessionExpiredException` | Exception | Subclass signalling HTTP 401 specifically |
| `SessionService` | Service class | Reads and writes session keys in SharedPreferences |
| `GoogleAuthService` | Singleton | Owns one `GoogleSignIn`; platform-aware client id |
| `FirebaseBoot` | Static utility | Initialises Firebase without throwing |
| `ApiConfig` | Static config | Platform-branching base URL; fare; email domain |
| `CampusLocation` | Model | `id`, `name`, `stopOrder`; `fromJson` factory |
| `AutoInfo` | Model | Auto state returned by the server |
| `AvailabilityResult` | Model | Poolable autos and idle-queue depth |
| `BookingResult` | Model | Booking id, auto id, fare, `pooled` flag |
| `TripBooking` | Model | A manifest entry |
| `DriverInfo` | Model | Name, phone, vehicle number, QR URL |
| `RoleSelectScreen` | StatelessWidget | Entry choice |
| `StudentLoginScreen` | StatefulWidget | Google Sign-In and domain check |
| `StudentHomeScreen` | StatefulWidget | Booking form, debounced availability |
| `StudentPaymentScreen` | StatefulWidget | Driver card, UPI QR, payment confirm |
| `StudentTripStatusScreen` | StatelessWidget | Booking confirmation |
| `DriverLoginScreen` | StatefulWidget | Three-step OTP registration wizard |
| `DriverDashboardScreen` | StatefulWidget | Polling dashboard; complete trip |
| `_AvailabilityCard` | StatelessWidget | Renders availability (private) |
| `_ErrorRetry` | StatelessWidget | Error message with retry (private) |
| `_DriverCard` | StatelessWidget | Driver details and QR (private) |
| `_StatusCard` | StatelessWidget | Driver dashboard status (private) |
| `_Step` | enum | `phone`, `otp`, `details` wizard state (private) |
| `LocationDropdown` | StatelessWidget | Reusable stop dropdown |
| `PrimaryButton` | StatelessWidget | Button with inline progress indicator |
| `SeatSelector` | StatelessWidget | Increment / decrement seat count |
| `MainActivity` | Kotlin class | `FlutterActivity` host (only JVM class written) |

**Table 3.3 -- Server modules (JavaScript)**

| Module | Exports | Responsibility |
|---|---|---|
| `server.js` | (entry point) | 17 routes; multer config; static mount; session pruning |
| `auth.js` | `AuthError`, `identifyLogin`, `verifyGoogleIdToken`, `verifyGoogleAccessToken`, `getOrCreateStudent`, `createSession`, `destroySession`, `bearerToken`, `requireStudent`, `pruneExpiredSessions` | Identity and session management |
| `matching.js` | `requestBooking`, `completeTrip`, `confirmPayment`, `getAvailability`, `queuePosition`, `FARE_PER_SEAT` | Transport domain logic |
| `db.js` | the database handle | Schema, migrations, seeding |

**Table 3.4 -- REST API surface (17 routes)**

| Method and path | Auth | Purpose |
|---|---|---|
| `GET /locations` | No | List campus stops in order |
| `POST /students` | No | Login; verify Google token; issue session |
| `POST /logout` | No | Revoke the presented bearer token |
| `GET /me` | **Yes** | Validate a restored session |
| `GET /availability` | No | Preview joinable and idle autos |
| `POST /bookings` | **Yes** | Create a booking for the session's student |
| `GET /bookings/:id` | **Yes** | Read own booking |
| `POST /bookings/:id/pay` | **Yes** | Mark own booking paid |
| `GET /students/:id/bookings` | **Yes** | List own bookings |
| `POST /drivers` | No | Register driver; create idle auto |
| `GET /drivers/:id` | No | Driver details for the payment screen |
| `GET /autos` | No | All autos |
| `GET /autos/:id` | No | One auto |
| `GET /autos/:id/bookings` | No | Passenger manifest |
| `GET /autos/:id/queue-position` | No | Position in idle queue |
| `POST /autos/:id/complete-trip` | No | Return auto to idle queue |
| `GET /queue` | No | Current idle queue |
| `/uploads/*` | No | Static QR images |

## 3.4 Implementation of Major Modules

### 3.4.1 Authentication (M1)

Authentication is deliberately split so that the client never asserts identity. The
client performs Google Sign-In and obtains a token; the server independently verifies it
with Google and derives the email address from the verified claims.

Two token types are handled because the platforms differ. On Android, Google returns an
**ID token**, a signed JWT whose signature, issuer, expiry and audience are checked
offline against Google's published certificates. On the web, the Google Identity Services
flow returns only an **access token**, which is opaque, so the server calls Google's
`tokeninfo` endpoint to resolve it. In both paths the critical check is the **audience**:
the token must have been issued to this application's own OAuth client. Without that
check, a token a user granted to any other application could be replayed here.

After verification, three claim checks are applied: the account must have shared an email
address, that address must be verified by Google, and it must end in `@thapar.edu`.

A successful login creates a session. A 256-bit random token is generated, and only its
SHA-256 hash is written to the `sessions` table, so a leaked database file cannot be used
to impersonate anyone. The plaintext token is returned once and never stored on the
server. Expiry is thirty days and is checked on every request, not merely by the
background pruner that runs every six hours.

### 3.4.2 Booking and Matching (M5)

The matcher reduces campus geography to a single integer per stop, `stop_order`. A trip's
**direction** is `FORWARD` when the pickup's order is lower than the drop's, and
`BACKWARD` otherwise. Two predicates then decide compatibility:

- `isAheadOrAt` -- has the auto not yet passed the student's pickup stop?
- `isWithinRoute` -- does the drop stop fall inside the auto's committed span?

A candidate auto must be `enroute`, travelling in the same direction, have enough free
seats, not yet have passed the pickup, and either already cover the drop or be able to
extend its route to reach it. Among surviving candidates the matcher sorts by seats
already booked, descending, and takes the fullest. This is a **best-fit heuristic**: it
consolidates passengers into one vehicle rather than spreading them thinly, which keeps
more autos free for new routes.

If no candidate exists, the longest-waiting idle auto is taken from the queue, ordered by
`queued_at` ascending. Completing a trip resets the auto's state and stamps `queued_at`
with the current time, which pushes it to the back of the queue. The result is a **cyclic
FIFO rotation** that distributes work fairly among drivers.

The fare is flat: seats multiplied by `FARE_PER_SEAT`, which is 10. Distance and stop
count do not affect it.

The booking insert and the seat increment on the auto both run inside one SQLite
transaction, so the system can never record a booking without reserving its seats.

### 3.4.3 Session Persistence (M2)

On launch, `AppState._restore()` reads the saved session. If a token is present it calls
`GET /me` to confirm the server still accepts it. A rejected token clears the session and
returns the user to the role picker; a token that simply cannot be checked because the
server is unreachable is retained, so a network outage does not log the user out. At
logout, `POST /logout` deletes the session row server-side before local state is cleared,
so a copied token stops working immediately.

### 3.4.4 Graceful Degradation (M7)

Firebase is required only for driver phone authentication. Because
`DefaultFirebaseOptions.currentPlatform` throws on any platform the FlutterFire CLI has
not configured, initialising it directly in `main()` previously aborted startup on the
web and produced a blank page. `FirebaseBoot.initialise()` now catches that failure and
records it. The application always starts; the student journey is unaffected; and the
driver login screen renders an explanatory message instead of a broken form. This is the
project's clearest example of designing for partial failure rather than assuming every
dependency is present.

\newpage

## 3.5 Exception Handling

Dart's exception model is used throughout: `try` / `catch` / `on <Type>` with custom
subclasses of `Exception`, which is the direct counterpart of Java's checked-exception
idiom.

**Table 3.5 -- Exception types and handling**

| Exception | Where declared | Raised when | Handled by |
|---|---|---|---|
| `ApiException` | `api_service.dart` | Any HTTP status >= 400 other than 401 | Screens, as a SnackBar or inline message |
| `SessionExpiredException` | `api_service.dart` | HTTP 401 | `AppState._restore()`; clears the session |
| `AuthError` | `auth.js` (server) | Token invalid, wrong audience, unverified or non-Thapar email | `POST /students`, mapped to an HTTP status |
| `UnsupportedError` | Flutter framework | Firebase not configured for the platform | `FirebaseBoot.initialise()` |
| `FormatException` / `TypeError` | Dart core | Malformed JSON body | Not handled (see 5.0) |
| `SocketException` / `ClientException` | `dart:io` / `http` | Server unreachable | Caught per-screen where present |

Three representative handlers:

```dart
// api_service.dart -- central status-to-exception translation
Map<String, dynamic> _decode(http.Response res) {
  final body = res.body.isEmpty
      ? <String, dynamic>{}
      : jsonDecode(res.body) as Map<String, dynamic>;
  if (res.statusCode == 401) {
    throw SessionExpiredException(
        body['error']?.toString() ?? 'Please sign in again');
  }
  if (res.statusCode >= 400) {
    throw ApiException(body['error']?.toString()
        ?? 'Request failed (${res.statusCode})');
  }
  return body;
}
```

```dart
// app_state.dart -- distinguishing a rejected session from an unreachable server
if (ApiService.sessionToken != null) {
  try {
    if (await ApiService().me() == null) {
      await _clearStudent();           // token genuinely rejected
      restoring = false;
      notifyListeners();
      return;
    }
  } on ApiException {
    // Server unreachable: keep the session and let the user retry.
  }
}
```

```javascript
// auth.js -- failing closed, with detail logged but not disclosed
try {
  ticket = await googleClient.verifyIdToken({
    idToken, audience: GOOGLE_CLIENT_IDS,
  });
} catch (err) {
  console.warn('[auth] ID token rejected:', err.message);
  throw new AuthError('Google sign-in could not be verified');
}
```

The last illustrates a security principle: the server logs the specific reason for an
authentication failure but returns a deliberately vague message, so an attacker cannot
use error text to probe which part of a forged token was wrong.

Resource cleanup is handled in `DriverDashboardScreen.dispose()`, which cancels both
timers and disposes four `TextEditingController` objects -- the Dart equivalent of a
`finally` block releasing resources.

## 3.6 Collection Framework Usage

Dart's collections come from `dart:core` and are generic, like Java's. The project uses
three of them.

**Table 3.6 -- Collections used**

| Collection | Where | What it holds |
|---|---|---|
| `List<CampusLocation>` | `student_home_screen.dart` | Campus stops for both dropdowns |
| `List<TripBooking>` | `driver_dashboard_screen.dart` | Passenger manifest |
| `List<PoolableAuto>` | `AvailabilityResult` | Joinable autos in the preview |
| `Map<String, String>` | `api_service.dart` | HTTP headers, including the bearer token |
| `Map<String, dynamic>` | every `fromJson` | Decoded JSON objects |
| `Set<int>` | `driver_login_screen.dart` | `SegmentedButton` selection, `{_capacity}` |

Three idioms convert and build collections:

```dart
// 1. Transform a decoded JSON list into typed models
final list = jsonDecode(res.body) as List;
return list
    .map((e) => CampusLocation.fromJson(e as Map<String, dynamic>))
    .toList();

// 2. Collection-for, building widgets directly inside a list literal
for (final a in availability.poolableAutos)
  Padding(padding: const EdgeInsets.only(top: 4), child: Text(...)),

// 3. Collection-if and spread, composing a conditional header map
Map<String, String> get _headers => {
      'Content-Type': 'application/json',
      if (sessionToken != null) 'Authorization': 'Bearer $sessionToken',
    };
```

The `Set` appears as a literal, `selected: {_capacity}`, because Flutter's
`SegmentedButton` models selection as a set to support multi-select; the single chosen
capacity is read back with `s.first`. No `Queue` or `LinkedList` is used on the client.
The system's only queue -- the idle auto rotation -- is maintained in the database by
ordering on `queued_at`, not in an in-memory structure.

## 3.7 Database Connectivity

The server connects to SQLite through `better-sqlite3`, a synchronous driver. Because
SQLite is an embedded engine, there is no network connection, no connection pool and no
driver URL -- the database is a file opened in process.

```javascript
const Database = require('better-sqlite3');
const db = new Database(path.join(__dirname, 'thapar_auto.db'));
db.pragma('journal_mode = WAL');
module.exports = db;        // one shared handle for the whole application
```

Write-ahead logging allows readers and a writer to proceed concurrently.

**Every statement is parameterised.** Values are bound with `?` placeholders and never
concatenated into SQL, which makes SQL injection structurally impossible on these paths:

```javascript
db.prepare('SELECT * FROM students WHERE lower(email) = ?').get(email);

db.prepare(
  `INSERT INTO sessions (token_hash, student_id, created_at, expires_at)
   VALUES (?, ?, ?, ?)`
).run(hashToken(token), studentId, now, now + SESSION_TTL_MS);
```

Multi-statement operations are wrapped in `db.transaction()`, which commits on normal
return and rolls back on any thrown exception:

```javascript
const getOrCreateStudent = db.transaction((email, name) => {
  const existing = db.prepare(
      'SELECT * FROM students WHERE lower(email) = ?').get(email);
  if (existing) { /* ... */ return existing; }
  const id = crypto.randomUUID();
  db.prepare('INSERT INTO students (id, name, email) VALUES (?, ?, ?)')
    .run(id, name, email);
  return { id, name, email };
});
```

Compared with JDBC, `db.prepare(...)` corresponds to `Connection.prepareStatement(...)`,
`.run()` to `executeUpdate()`, `.get()` and `.all()` to `executeQuery()` with a single or
full `ResultSet`, and `db.transaction(fn)` to `setAutoCommit(false)` followed by `commit`
or `rollback`.

## 3.8 Important Code Snippets

**Snippet 1 -- The audience check that makes access-token login safe.**

```javascript
if (!GOOGLE_CLIENT_IDS.includes(info.aud)) {
  console.warn('[auth] access token was issued to another client:', info.aud);
  throw new AuthError('Google sign-in could not be verified');
}
```

Without this, an access token a user granted to any unrelated application could be
replayed to log in as that user.

**Snippet 2 -- Storing only a hash of the session token.**

```javascript
function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}
```

The plaintext token exists only in transit and on the client, so a stolen database file
yields no usable sessions.

**Snippet 3 -- Refusing to trust a client-supplied identity.**

```javascript
app.post('/bookings', requireStudent, (req, res) => {
  const { pickup_id, drop_id, seats } = req.body;   // student_id ignored
  const result = requestBooking({
    studentId: req.student.id,                      // from the session token
    pickupId: pickup_id, dropId: drop_id, seats,
  });
  res.json(result);
});
```

A `student_id` in the request body is deliberately discarded, so no caller can book on
another student's account.

**Snippet 4 -- Returning 404 rather than 403 on a foreign booking.**

```javascript
if (!booking || booking.student_id !== req.student.id) {
  res.status(404).json({ error: 'Booking not found' });
  return null;
}
```

A 403 would confirm that the booking exists; 404 reveals nothing.

**Snippet 5 -- Direction inference, the whole of the geometry model.**

```javascript
const FARE_PER_SEAT = 10;

function directionOf(pickupOrder, dropOrder) {
  return pickupOrder < dropOrder ? 'FORWARD' : 'BACKWARD';
}

function isAheadOrAt(direction, currentOrder, order) {
  return direction === 'FORWARD' ? order >= currentOrder : order <= currentOrder;
}
```

**Snippet 6 -- Best-fit pooling: prefer the fullest compatible auto.**

```javascript
usable.sort((a, b) => b.seats_booked - a.seats_booked);
return usable[0] || null;
```

**Snippet 7 -- Firebase initialisation that cannot abort startup.**

```dart
static Future<void> initialise() async {
  try {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
    available = true;
  } catch (e) {
    available = false;
    unavailableReason = e.toString();
  }
}
```

**Snippet 8 -- Debouncing availability requests.**

```dart
_debounce?.cancel();
_debounce = Timer(const Duration(milliseconds: 350), _checkAvailability);
```

Without the 350 ms debounce, every dropdown and seat-stepper interaction would fire its
own HTTP request.

\newpage

# Chapter 4: Results and Screenshots

All screenshots were captured from the application running against the live Node.js
server with two registered drivers seeded into the idle queue.

## 4.1 Main Application Screen

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.1-main-role-select.jpg}

\textbf{Figure 4.1} -- Role selection, the application entry point
\end{center}

The entry screen asks only which kind of user is present, because the two journeys
authenticate by different means: students by Google account, drivers by mobile number.
Routing by role at the very first screen keeps each flow independent, and `_Root` can
bypass this screen entirely when a saved session is restored.

## 4.2 Functional Screenshots

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.2-student-login.jpg}

\textbf{Figure 4.2} -- Student login via Google Sign-In
\end{center}

The login screen offers a single action. The on-screen text states the `@thapar.edu`
requirement before the user attempts to sign in. The domain check shown here is a
convenience only; the binding check happens on the server.

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.3-booking-form.jpg}

\textbf{Figure 4.3} -- Booking form after session restore
\end{center}

The booking form, reached directly on launch because a valid session was restored. The
header greets the signed-in student, and the banner states the flat fare and the advisory
booking lead time. The action button is disabled until a valid pickup and drop pair is
chosen.

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.4-campus-stops-dropdown.jpg}

\textbf{Figure 4.4} -- Campus stops loaded from the server
\end{center}

The six stops are fetched from `GET /locations` and rendered in `stop_order`. They are
the seeded development values; the code comment in `db.js` marks them for replacement
with the real campus stop names.

## 4.3 Input and Output Demonstrations

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.5-availability-2seats-fare20.jpg}

\textbf{Figure 4.5} -- Availability preview: two seats, fare Rs. 20
\end{center}

**Input:** pickup Main Gate, drop Library, two seats. **Output:** the green card confirms
two idle autos are queued and ready, and the action button recomputes the fare to Rs. 20,
demonstrating the flat `seats x FARE_PER_SEAT` calculation. This response came from
`GET /availability`, which books nothing.

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.6-availability-pooling.jpg}

\textbf{Figure 4.6} -- The pooling matcher offering an auto already on the road
\end{center}

This is the system's central feature in operation. After the first booking dispatched an
auto, a second request for the same direction reports: *"1 auto(s) already on the road
pass your pickup -- you can join without waiting for a fresh one"*, with the remaining
capacity of that four-seater shown as two seats, alongside one still-idle auto. The
matcher has evaluated direction, position and remaining capacity and found a vehicle
worth joining.

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.7-payment-upi-qr.jpg}

\textbf{Figure 4.7} -- Confirm and Pay, with the driver's UPI QR code
\end{center}

**Output of `POST /bookings`.** The booking summary is shown with the assigned driver's
name, phone number and vehicle registration, together with the UPI QR code uploaded at
registration and served from `/uploads`. The student scans the code to pay the driver
directly.

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.8-seat-confirmed.jpg}

\textbf{Figure 4.8} -- Seat confirmed, with pooling reported to the student
\end{center}

After `POST /bookings/:id/pay`, the booking is marked `PAID` and the confirmation reports
*"You were pooled onto an auto already on the way"* -- the `pooled` flag from the matcher
surfaced in the interface, so the student understands why the wait is short.

## 4.4 Error Handling Demonstrations

\begin{center}
\includegraphics[width=0.60\linewidth]{figures/fig4.9-driver-login-unavailable-web.jpg}

\textbf{Figure 4.9} -- Driver login degrading gracefully on an unconfigured platform
\end{center}

This demonstrates the graceful-degradation path described in section 3.4.4. Firebase has
no web configuration in this build, so `DefaultFirebaseOptions.currentPlatform` throws.
Before `FirebaseBoot` was introduced, that exception propagated out of `main()` before
`runApp()` and the browser showed a blank page with no explanation. Now the failure is
caught at startup, the application runs normally, and only the screen that genuinely
depends on Firebase reports itself unavailable -- while directing the user to the Android
build and confirming that student login still works.

Further error handling verified during testing, by direct request against the running
server:

**Table 4.1 -- Verified rejection cases**

| Attempted request | Server response |
|---|---|
| Login with a bare email, no token | `400` "A Google sign-in token is required" |
| Login with a malformed ID token | `401` "Google sign-in could not be verified" |
| Login with a forged, self-signed JWT | `401` "Google sign-in could not be verified" |
| Booking with no bearer token | `401` "Please sign in again to continue" |
| Reading another student's booking | `404` "Booking not found" |
| Paying for another student's booking | `404` "Booking not found" |
| Listing another student's bookings | `403` "You can only read your own bookings" |
| Reusing a token after logout | `401` "Please sign in again to continue" |

A booking request that named a different student in its body was also tested: the booking
was recorded against the session's own student, confirming that the client-supplied
identifier is discarded.

# Chapter 5: Limitations and Future Work

The following limitations are stated explicitly rather than omitted, since each is a
genuine property of the submitted code.

1. **Transport is unencrypted.** `ApiConfig` targets `http://`, so bearer tokens travel
   in clear text. TLS is required before any deployment outside a development machine.

2. **Twelve of seventeen routes are unauthenticated.** In particular
   `GET /autos/:id/bookings` returns the names and email addresses of every passenger on
   an auto without a token, and `POST /autos/:id/complete-trip` changes state with no
   driver check.

3. **Payment is self-reported.** No gateway is integrated and no webhook confirms
   payment, so a student can mark a booking paid without paying.

4. **Driver authentication is not verified server-side.** Student sessions are verified,
   but the driver flow has no equivalent server-side check of the Firebase token.

5. **No error-handling middleware.** An upload exceeding the 5 MB limit, or any
   synchronous throw in an unguarded route, produces an HTML stack trace rather than the
   JSON error shape used everywhere else.

6. **No trip lifecycle.** `bookings` records only `payment_status`; completed and active
   rides are indistinguishable afterwards.

7. **Known defects identified during review.** `GET /drivers/:id` passes a driver
   identifier to `queuePosition()`, which expects an auto identifier, so it returns null
   for every real driver. The duplicate-student migration reassigns bookings but not
   session rows, leaving dangling sessions. Foreign keys are declared but
   `PRAGMA foreign_keys` is never enabled, so they are not enforced at runtime.

8. **The test suite does not compile.** `test/widget_test.dart` is still the generated
   Flutter counter template and references a `MyApp` class that does not exist. Only the
   server-side `auth.test.js` suite runs, and it passes.

9. **`getStudentBookings` is unused.** The client method and its route exist but no screen
   calls them; there is no booking-history interface.

10. **`ALLOW_INSECURE_LOGIN`.** A development flag that, when set, accepts any
    `@thapar.edu` address with no proof of ownership. It is off by default and prints a
    warning banner at startup, but must never be set on a reachable server.

**Future work**, in priority order: enable TLS; authenticate the driver routes and the
remaining student-facing reads; integrate a payment gateway with webhook confirmation;
add a trip lifecycle column and a booking-history screen; replace five-second polling
with WebSocket push; and replace the seeded placeholder stops with the real campus stops.

\newpage

# References {-}

[1] Google LLC, *Flutter Documentation*. [Online]. Available:
https://docs.flutter.dev/. [Accessed: Nov. 20, 2026].

[2] Google LLC, *Dart Programming Language Specification*, 3rd ed. [Online]. Available:
https://dart.dev/guides/language/spec. [Accessed: Nov. 20, 2026].

[3] OpenJS Foundation, *Node.js v18 API Documentation*. [Online]. Available:
https://nodejs.org/docs/latest-v18.x/api/. [Accessed: Nov. 20, 2026].

[4] OpenJS Foundation, *Express 4.x API Reference*. [Online]. Available:
https://expressjs.com/en/4x/api.html. [Accessed: Nov. 20, 2026].

[5] SQLite Consortium, *SQLite Documentation: Write-Ahead Logging*. [Online]. Available:
https://www.sqlite.org/wal.html. [Accessed: Nov. 20, 2026].

[6] J. Wright, *better-sqlite3 API Documentation*. [Online]. Available:
https://github.com/WiseLibs/better-sqlite3/blob/master/docs/api.md.
[Accessed: Nov. 20, 2026].

[7] Google LLC, *Google Identity: Verify the Google ID Token on Your Server Side*.
[Online]. Available: https://developers.google.com/identity/sign-in/web/backend-auth.
[Accessed: Nov. 20, 2026].

[8] Google LLC, *Firebase Authentication: Phone Numbers*. [Online]. Available:
https://firebase.google.com/docs/auth/flutter/phone-auth. [Accessed: Nov. 20, 2026].

[9] N. Bradley, *The Definitive Guide to SQLite*, 2nd ed. New York, NY, USA: Apress, 2010.

[10] M. Fowler, *Patterns of Enterprise Application Architecture*. Boston, MA, USA:
Addison-Wesley, 2002.

[11] R. T. Fielding, "Architectural Styles and the Design of Network-based Software
Architectures," Ph.D. dissertation, Univ. California, Irvine, CA, USA, 2000.

[12] M. Jones, J. Bradley, and N. Sakimura, "JSON Web Token (JWT)," RFC 7519, Internet
Engineering Task Force, May 2015.

[13] D. Hardt, "The OAuth 2.0 Authorization Framework," RFC 6749, Internet Engineering
Task Force, Oct. 2012.

[14] Object Management Group, *Unified Modeling Language Specification, Version 2.5.1*,
Dec. 2017. [Online]. Available: https://www.omg.org/spec/UML/2.5.1/.

[15] A. Roques, *PlantUML Language Reference Guide*. [Online]. Available:
https://plantuml.com/guide. [Accessed: Nov. 20, 2026].
