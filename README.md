<p align="center">
  <b>UCS503: Software Engineering (Project)</b><br/>
  Thapar Institute of Engineering & Technology, Patiala
</p>

# Thapar Auto: Shared Campus Auto-Rickshaw System

***A Stop-Ordered Ride Pooling, Dispatch & UPI Settlement Platform***

[![Frontend](https://img.shields.io/badge/Frontend-Flutter%20%2F%20Dart-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev/)
[![Backend](https://img.shields.io/badge/Backend-Spring%20Boot%203%20%2F%20Java%2017-6DB33F?style=flat-square&logo=springboot&logoColor=white)](https://spring.io/projects/spring-boot)
[![Database](https://img.shields.io/badge/Database-MySQL%20%2F%20H2-4479A1?style=flat-square&logo=mysql&logoColor=white)](https://www.mysql.com/)
[![Docs](https://img.shields.io/badge/Docs-MkDocs%20%2F%20LaTeX-008080?style=flat-square)](https://www.mkdocs.org/)

📖 **Project Site:** [tmittal24.github.io/UCS503P-202627-Thapar-Auto-Project](https://tmittal24.github.io/UCS503P-202627-Thapar-Auto-Project)

---

## Overview

Students waiting at campus auto stops have no way of knowing when the next auto will
arrive or whether it will have room. Autos leave half-empty on some routes while students
overflow on others, and fares are negotiated ad hoc with no fixed rate.

Thapar Auto treats an in-progress trip as a joinable resource. A student picks a pickup
stop, a drop stop, and a seat count; the system first searches for an auto already enroute
in the same direction with spare seats, and only dispatches a fresh auto from a cyclic idle
queue when nothing poolable fits. Drivers register once with their vehicle and UPI QR code,
then run trips from a dashboard showing queue position, current riders, and trip completion.

## Team

| Role | Team Member | Roll Number |
| :--- | :--- | :--- |
| Backend Architect & Matching Engine Lead | Trijal | `1024030784` |
| Frontend Architect & Student Flow Lead | Tushit | `1024031079` |
| Driver Systems & Trip Lifecycle Lead | Arpita | `1024030778` |

## Tech Stack

- **Frontend:** Flutter (Android + Web), Provider, `shared_preferences`, `flutter_map` (OpenStreetMap)
- **Backend:** Java 17, Spring Boot 3.3 (Web, Security, Data JPA, Validation), Flyway migrations
- **Database:** MySQL 8 in production; H2 for development, tests and the hosted demo
- **Auth:** BCrypt passwords restricted to `@thapar.edu` (students) and mobile numbers (drivers); hashed bearer sessions; one-click demo accounts
- **Prototype stage:** Node.js + Express + SQLite with Google Sign-In (kept in `code/prototype-backend`)
- **Companion app:** Firebase E-Rickshaw app (`code/e-rickshaw`)

## Repository Layout

| Path | Contents |
| :--- | :--- |
| [`code/frontend/`](code/frontend) | Flutter app for students and drivers (Android + web) |
| [`code/backend/`](code/backend) | Spring Boot REST API: matching engine, bookings, OTP, ratings, earnings |
| [`code/prototype-backend/`](code/prototype-backend) | Prototype-stage Node.js + Express + SQLite server |
| [`code/e-rickshaw/`](code/e-rickshaw) | Firebase-based E-Rickshaw app adapted for Thapar (credited, see its README) |
| [`docs/`](docs) | System design diagrams and the MkDocs source for the project site |
| [`docs/uml/`](docs/uml) | 8 UML diagrams, one folder each (PlantUML source, PNG, SVG) |
| [`docs/gantt/`](docs/gantt) | Gantt chart, Aug–Nov 2026 |
| [`docs/test-cases/`](docs/test-cases) | 29 executed test cases (course template) and the script that runs them |
| [`docs/simulation/`](docs/simulation) | Animated simulation of the matching process (40 s and full versions) |
| [`journals/`](journals) | Weekly engineering journals, one folder per team member |
| [`project-proposal/`](project-proposal) | Project proposal (LaTeX + PDF), proposal slides, and the Week 1 pitch deck |
| [`project-report-prototype-stage/`](project-report-prototype-stage) | Prototype report and slides (LaTeX + PDF), plus the team's prototype document |
| [`project-report-final/`](project-report-final) | Final report and slides (LaTeX + PDF) |

## Running Locally

**Backend**

```bash
cd code/backend
./gradlew bootRun        # http://localhost:8080, demo mode with sample students and drivers
./gradlew test           # 40 tests
```

**Frontend**

```bash
cd code/frontend
flutter pub get
flutter run -d chrome    # or: flutter build apk --release --dart-define=API_ORIGIN=http://<laptop-ip>:8080
flutter test             # 10 tests
```

On the web, `web/login.html` is the sign-in page; in demo mode, pick any student or driver.
The E-Rickshaw app in `code/e-rickshaw` needs its own Firebase credentials supplied locally.

**Live demo:** web app at https://tushkum.github.io/thapar-auto/app/, API at https://thapar-auto.onrender.com
(free tier; the first request after a pause takes about a minute).

## Documentation Site

`docs/` is built with [MkDocs](https://www.mkdocs.org/) using the Material theme. Any push to
`master` triggers `.github/workflows/mkdocs.yml`, which runs `mkdocs gh-deploy` and publishes
to the `gh-pages` branch. Ensure **Settings → Pages → Source** is set to `gh-pages` / `(root)`.

Local preview:

```bash
pip install mkdocs mkdocs-material mkdocs-material-extensions mkdocstrings \
  mkdocstrings-python mkdocs-gen-files mkdocs-literate-nav mkdocs-section-index \
  mkdocs-click mkdocs-git-revision-date-localized-plugin \
  mkdocs-git-committers-plugin-2 mkdocs-git-authors-plugin pymdown-extensions

mkdocs serve
```
