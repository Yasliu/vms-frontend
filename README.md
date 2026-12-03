# VMS Frontend

Flutter Web admin app for the Vehicle Management System. It talks to the Spring Boot REST API in the separate `vms-backend` project.

> **Quick start for both projects:** `~/Code/vms-backend/docs/RUN_LOCALLY.md`.

## Run against the backend

1. Start the backend (see its README). By default it listens on `http://localhost:8080` and allows browser calls from any `localhost` port. It needs `JWT_SECRET` and, on first start, `ADMIN_EMAIL` / `ADMIN_PASSWORD` to create the first account.
2. Run the app, then sign in with that email and password:

```bash
flutter run -d chrome                       # debug builds default to http://localhost:8080
flutter run -d chrome --dart-define-from-file=config/dev.json
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:9000
```

## Configure the API URL

The only setting is `API_BASE_URL`, supplied at build time with `--dart-define`:

| Build | Value |
|---|---|
| Development (debug) | not set → `http://localhost:8080` |
| Production | `flutter build web --dart-define=API_BASE_URL=https://api.example.com` or `--dart-define-from-file=config/prod.json` (copy `config/prod.example.json`) |
| Same origin (reverse proxy serves app and `/api`) | leave it empty in a release build |

In production the backend must allow the web app's origin: set `CORS_ALLOWED_ORIGINS=https://your-web-app` on the backend.

**No secrets in the frontend.** Everything passed with `--dart-define` is compiled into the JavaScript and readable by anyone who opens the site. Only put public values (the API URL) there. Database credentials live only in the backend's environment.

## Deploy to Netlify

Netlify has no Flutter, so `netlify.toml` runs `scripts/netlify-build.sh`, which installs the pinned Flutter version, checks the API URL, and builds.

| Netlify setting | Value |
|---|---|
| Build command | `bash scripts/netlify-build.sh` (already set in `netlify.toml`) |
| Publish directory | `build/web` (already set in `netlify.toml`) |
| Environment variable | `API_BASE_URL` = `https://your-backend-host` (Site configuration, Environment variables) |

- If `API_BASE_URL` is not set yet, the build still succeeds (with a warning) so you can verify the frontend loads on Netlify before connecting the live backend. When `API_BASE_URL` is set, the build fails if it does not start with `https://` or contains credentials.
- `API_BASE_URL` is public: it is compiled into the JavaScript. Put only the backend address there, never database settings, `JWT_SECRET`, passwords or tokens. Those exist only on the backend.
- Routing uses `#/` URLs, so no Netlify redirect rules are needed.
- The backend must allow the site: set `CORS_ALLOWED_ORIGINS=https://your-site.netlify.app` there (and your custom domain, if any), and serve the API over HTTPS.
- The first build downloads Flutter, so it takes a few minutes.

## Build and check

```bash
flutter analyze
flutter test
flutter build web --dart-define-from-file=config/prod.json
```

## Structure

| Folder | Role |
|---|---|
| `lib/core/config` | `AppConfig` (build-time settings) |
| `lib/core/network` | `ApiClient` (the only HTTP code) and `ApiException` |
| `lib/data` | A repository interface + `Api…Repository` per resource (endpoints and JSON mapping), and the error mappers |
| `lib/models` | `Vehicle` and friends; `models/fleet` holds drivers, documents, maintenance, assignments, expiry items and the dashboard |
| `lib/features/vehicles` | `VehicleController` (loading/ready/failed state), screens, widgets |
| `lib/features/fleet` | The fleet screens, dialogs and controllers (see below) |
| `lib/core/format`, `lib/core/widgets` | Date and file-size helpers; shared loading/empty/error views and status pills |
| `lib/core/files` | `FileAccess`: choose, view and save files (browser implementation behind a stub, so tests never touch the browser) |

Screens call controllers or repositories; they never see URLs, JSON or status codes.

## Fleet management

The sidebar (a drawer on phones, an icon rail on tablets) has: **Dashboard** (where the app opens), **Vehicles**, **Register vehicle**, **Drivers**, **Assignments**, **Maintenance**, **Documents** and **Expiries**.

- **Dashboard:** fleet counts (total, available, in use, active drivers), a *Needs attention* block (expired and expiring documents and licences, overdue and in-progress maintenance), last-30-days work and cost, the most urgent expiries, the next scheduled jobs and vehicles by type. Cards open the matching list already filtered.
- **Vehicles:** the list is searched, filtered (status, type, with or without a driver), sorted and paged (20 per page) **on the server**; the summary tiles and type list come from the dashboard. *Details* (or tapping a row) opens the vehicle page with its current driver, **Documents**, **Maintenance** and **Assignment history** tabs, and *Assign driver*, *Change driver* and *End assignment*.
- **Drivers:** search by name, licence, phone or email; filter by status, licence state and whether they have a vehicle; add, edit, delete.
- **Documents:** registration, insurance, tax token, fitness certificate and so on, with issue and expiry dates shown as "Expires in 9 days" / "Expired 3 days ago"; filter by type and expiry state. Each document can carry **one file (PDF, PNG or JPEG, up to 5 MB)**: choose it in the add/edit dialog, and use the eye and download icons in the list to view or save it. The app checks the type and size before uploading and the server checks the content again. If the document saves but the upload fails, the dialog stays open on the saved document so *Save changes* retries just the file.
- **Maintenance:** schedule, start, complete or cancel work with cost and odometer; overdue jobs are flagged. Starting work puts the vehicle under maintenance on the server, and finishing it returns the vehicle to active, so the app re-reads the vehicle list after every change.
- **Assignments:** assign only offers vehicles and drivers that can actually be assigned (active, no current assignment, licence not expired). *Change driver* gives a driven vehicle a different driver in one step; history is kept for every change.
- **Sorting:** every list has a *Sort by* control (for example vehicle number, company, expiry date, cost, driver name); the choice is sent to the server and survives changing filters.
- **Expiries:** documents and licences together, most urgent first, with a look-ahead window.

Lists are paged, filtered and sorted on the server (`PagedController`); search waits for a pause in typing, and a slow answer to an old search can never replace a newer one. Server rule failures (HTTP 422, for example "AB 12345 is currently driven by Rahim Uddin. End the assignment first.") are shown as the server wrote them; field errors are shown on the field (`data/fleet_error_mapper.dart`). Deleting a vehicle also removes its documents, maintenance and assignment history, and the confirmation says so.

## Authentication

**Sign up:** the sign-in screen links to *Create your account* (also reachable at `#/register`). It needs email, a password (12 to 72 characters, entered twice) and the **registration code** your administrator set as `REGISTRATION_CODE` on the backend. It calls `POST /api/v1/auth/register`, and on success the new account is signed in straight away. Wrong code, an email that already has an account, and "sign-up is switched off" are each explained in plain language on the right field (`data/auth_error_mapper.dart`). The sign-up form validates a field only after you have touched it.

**Sign in:** signing in calls `POST /api/v1/auth/login` with `{email, password}` and receives a short-lived JWT (`{accessToken, tokenType: "Bearer", expiresIn, email}`). Every vehicle call then sends `Authorization: Bearer <token>`. The contract is documented in the backend's `docs/AUTH_CONTRACT.md`.

How the app handles credentials:

- **The token lives in memory only.** It is never written to local storage, session storage, cookies or IndexedDB, so a page reload signs you out. This is deliberate: script injected into the page cannot find a stored token.
- **Passwords and the registration code are never kept.** They go only into the request body (never a URL), are hidden while typing, are cleared after success (and the login password after every failed attempt), and nothing is logged.
- `ApiClient` refuses to send a protected request without a token, and a `401` from the server ends the session and returns you to the sign-in screen with an explanation.
- `AuthGuard` protects the app shell; signing out (or expiry) also clears the vehicle data held in memory.

| Piece | Role |
|---|---|
| `data/api_auth_repository.dart` | The login call and response mapping |
| `features/auth/session_controller.dart` | Who is signed in, token, expiry notice |
| `features/auth/auth_guard.dart` | Redirects to sign-in when there is no session |
| `core/network/api_client.dart` | Adds the bearer token, reports rejected tokens |

## Slow first sign-in on free hosting

A backend on a free plan goes to sleep when idle and needs about a minute to wake. So the app:

- sends a wake-up request (`GET /actuator/health`, no credentials, errors ignored) as soon as the login screen opens, so the server starts while the person types;
- lets sign-in and sign-up take up to 90 seconds (every other request keeps the normal 15 seconds);
- after 6 seconds of waiting, says why ("Still working… If the server has been idle it needs up to a minute to wake up").

Keeping the backend awake with an uptime monitor avoids the wait altogether; see the backend README.

## CRUD behaviour and error messages

The screens show what the **server** holds, not what the app hopes happened:

- **Create / update:** the list is updated from the server's response (so the server's normalization, such as `ui  create 2` becoming `UI CREATE 2`, is what you see).
- **Delete:** the row stays visible, dimmed, with a "Deleting…" indicator while the request is in flight. It leaves the list, with its collapse animation, only after the server confirms. If the server refuses, the row simply stays and an error is shown.
- **Timeouts:** after a timeout on create, update or delete the outcome is unknown, so the app re-reads the list from the server. A deleted row that the server did remove disappears, and one it did not remove stays.
- **Already gone:** deleting a vehicle the server no longer has (404) is treated as done and the row is dropped.

Server errors are rewritten in `data/vehicle_error_mapper.dart`, so screens never show server wording:

| Server says | The user sees |
|---|---|
| 409 duplicate vehicle number | "Vehicle number SEED 100 is already registered. Use a different number." under the vehicle number field (using the server-normalized number) |
| 400 `must not be blank` / `must not be null` | "Enter the vehicle number." / "Choose a status." under the field |
| 400 `size must be between 0 and 50` | "Use 50 characters or fewer for the model." |
| 404 on update | "This vehicle no longer exists. It may have been deleted…" (and the list is refreshed) |
| 5xx | "The server ran into a problem. Please try again later." |
| No connection / timeout | "Cannot reach the server…" / "The server took too long to respond…" |

List states are consistent: loading card, empty state, error card with *Try again*, and a banner (keeping the last loaded data) when a refresh fails.

## Backend contract used

All of these need the bearer token. Fleet endpoints, rules and statuses are documented in the backend's `docs/FLEET_API.md`: `/api/v1/drivers`, `/documents`, `/maintenance`, `/assignments` (`POST /{id}/end`), `GET /api/v1/dashboard` and `GET /api/v1/expiries`.

`/api/v1/vehicles` — `GET` (paged, searched, filtered and sorted by the server; pickers read every page), `POST`, `PUT /{id}`, `DELETE /{id}`. Document files: `POST|GET|DELETE /api/v1/documents/{id}/file`; driver change: `POST /api/v1/assignments/change`. Fields: `id`, `vehicleNumber`, `company`, `type`, `brand`, `model`, `status` (`ACTIVE`, `INACTIVE`, `UNDER_MAINTENANCE`). Errors are `application/problem+json`; a duplicate vehicle number (409) is shown on the vehicle-number field.

Every list uses the API's own `q`, filter, `sort`, `page` and `size` parameters. Only the vehicle pickers in dialogs read every vehicle.

## Not done yet

- Previewing a PDF inside the app (View opens it in a new browser tab).
- Staying signed in across reloads (would need a refresh-token flow with an HttpOnly cookie on the backend).
- Roles in the UI: the token carries a `roles` claim, but every signed-in user is currently an admin.
