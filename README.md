# Diet Planner App

**Personalized nutrition planning for gym trainers and diet specialists, built with Flutter and connected to the EnterGYM platform.**

![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B?logo=flutter&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white)
![Backend](https://img.shields.io/badge/Backend-Django-092E20?logo=django&logoColor=white)
![Mode](https://img.shields.io/badge/Mode-Online%20only-orange)
![License](https://img.shields.io/badge/License-MIT-blue)

Diet Planner lets trainers build diet plans from a built-in Indian food database, start from ready-made templates, calculate calorie and macro targets, and share the finished plan as a high-quality image or PDF. Plans and food data are stored on the phone. Sign-in is handled by the EnterGYM Django server (`entergym.in`), with PIN and fingerprint quick login after the first sign-in.

> **Online only.** The app works online and does **not** support offline use. An active internet connection is required to open the app and to keep using it. See [Internet Requirement](#internet-requirement).

---

## Table of Contents

- [Features](#features)
- [Internet Requirement](#internet-requirement)
- [How It Works](#how-it-works)
- [Authentication](#authentication)
- [Architecture](#architecture)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Backend Setup (Django)](#backend-setup-django)
- [Building a Release APK](#building-a-release-apk)
- [API Reference](#api-reference)
- [Security](#security)
- [Troubleshooting](#troubleshooting)
- [Tech Stack](#tech-stack)
- [Download](#download)
- [Author](#author)
- [License](#license)

---

## Features

### Account and sign-in
- Sign up with name, phone number, email and password.
- Log in with phone number and password.
- Quick login with a **4-digit PIN** or **fingerprint**, set up once after the first sign-in.
- One active phone per account. Logging in on a new phone logs the account out of the previous one.
- 30-day login period counted from the first sign-in on a phone.

### Diet planning
- Built-in database of **101 commonly used Indian food items** with calories, protein, carbohydrates, fats, fiber, calcium and iron.
- Serving units per food (for example katori, piece, gram) with per-serving nutrient snapshots.
- Ready-made **diet plan templates** by goal (weight loss, weight gain, recomposition, athletic) in non-veg, veg and vegan versions.
- Fully customizable plans with meal slots, quantities and swap alternatives.
- **Calorie and macro calculator** using the Mifflin-St Jeor equation, with goal-based targets (adults 18 to 80).
- Plan export as a **high-quality image or PDF**, shared through the Android share sheet.
- Gym branding: gym name, coach, contact details and theme color appear on exported plans.

### Data on the phone
- Foods, templates and saved plans are stored in a local SQLite database.
- Plan data is not sent to a server.
- Storing data on the phone does **not** make the app usable offline. The app requires an internet connection to run (see [Internet Requirement](#internet-requirement)).

---

## Internet Requirement

The app is an **online-only** app. Offline use is not supported.

- An internet connection is needed to start the app. Without one, a "No internet connection" screen is shown with a **Try again** button.
- The app checks with the EnterGYM server that your login is still valid on launch, when it resumes, and every 5 minutes while it is open.
- Signing in, signing up, quick login and logging out all need a connection.
- If the connection is lost, the app cannot be used until it is restored.

---

## How It Works

1. **Connect to the internet.** The app does not open without a connection.
2. **Sign up or log in** with your phone number. The server checks your details and the app confirms the login.
3. **Set up quick login** (PIN or fingerprint), or skip it.
4. **Open the planner.** The app goes straight in while your login is active. There is no PIN prompt on every launch.
5. **Build a plan** from a template or from scratch, using the food database and the calculator.
6. **Export and share** the plan as an image or PDF.
7. **Log out** and sign back in with just your phone number and PIN or fingerprint, until the 30-day period ends.

---

## Authentication

The app talks to the EnterGYM Django server through a small token-based API (`/api/mobile/auth/`).

```mermaid
sequenceDiagram
    participant App as Flutter app
    participant API as Django (entergym.in)

    App->>API: login / signup (phone, password, device id, device name)
    API-->>App: pending token, expiry
    App->>API: confirm (name, email saved on the phone)
    API-->>App: session active, previous phone logged out
    App->>API: quick-unlock (method: pin / fingerprint)
    API-->>App: device key (stored in secure storage)

    Note over App: Later, after logout or expiry
    App->>App: user enters phone and PIN, or uses fingerprint
    App->>API: quick-login (phone, device key)
    API-->>App: new pending token, then confirm
```

**Key rules**

| Rule | Behaviour |
|---|---|
| Single device | Only one phone can be logged in per account. Confirming a new login logs out the other phone, which learns about it on its next launch, resume or 5-minute check. |
| Same phone, different account | Logging in with another account on the same phone logs out the first account. |
| Expiry | 30 days from the first login or sign-up on that phone. Logging out and back in inside the window does not move the expiry. After it ends, the next login starts a new 30-day period. |
| Quick login | PIN or fingerprint is only asked after a logout or after the 30 days end, not on every app open. The PIN is checked on the phone and never sent to the server. |
| Wrong PIN | 5 wrong attempts remove the saved quick login and require the password. |
| Internet required | The app is online only. It needs an internet connection to start and to keep working. Without it a "No internet connection" screen is shown, with a retry button. Offline use is not supported. |
| Stored on the phone | Name, phone number, email, session token and device key, in Android Keystore-backed secure storage. The password is never stored. |

---

## Architecture

```text
┌────────────────────────── Android phone ──────────────────────────┐
│                                                                    │
│  Flutter UI (auth screens)      WebView (planner screens)          │
│        │                              │                            │
│  AuthService ──────────┐        Local loopback server (127.0.0.1)  │
│  (tokens, PIN,         │              │                            │
│   secure storage)      │        SQLite (foods, templates, plans)   │
└────────────────────────┼───────────────────────────────────────────┘
                         │ HTTPS (login, session check, logout)
                         │ Internet connection required at all times
                         ▼
              EnterGYM Django server (entergym.in)
              mobile_auth app: sessions, device keys
```

- The planner screens are HTML pages bundled in `assets/bundle.zip`, shown in a WebView and served by a loopback-only HTTP server inside the app, protected by a random access cookie.
- Authentication screens are native Flutter.
- The app is online only: it checks the session with the server before and while the planner is in use.
- The Django `mobile_auth` app stores sessions and device credentials (tokens and keys are stored hashed) and enforces the single-device rule with a database constraint.

---

## Project Structure

```text
Diet-Planner-App/
├── android/                 Android configuration (permissions, theme, MainActivity)
├── assets/
│   ├── bundle.zip           Planner screens (HTML/CSS/JS), food data, images, fonts
│   └── images/Logo.png      EnterGYM logo
├── lib/
│   ├── main.dart            App entry, theme, WebView host
│   ├── auth_screens.dart    Login, sign-up, quick-login setup, quick login, no-internet screens
│   ├── auth_service.dart    API client, secure storage, PIN and fingerprint logic
│   ├── db.dart              SQLite schema, seeding, plan saving
│   └── server.dart          Local loopback server for the planner screens
├── pubspec.yaml
├── README.md
└── LICENSE
```

---

## Getting Started

### Prerequisites

- Flutter SDK (Dart 3.5 or newer)
- Android Studio or VS Code with the Flutter extension
- An Android phone or emulator **with an internet connection**
- A running EnterGYM backend with the `mobile_auth` app (see below)

### Install and run

```bash
git clone https://github.com/SheikhAz/Diet-Planner-App.git
cd Diet-Planner-App
flutter pub get
flutter run
```

By default the app connects to `https://entergym.in`. To point it at another server, pass the address at build time:

```bash
# Android emulator talking to Django on your PC
flutter run --dart-define=API_BASE=http://10.0.2.2:8000

# Real phone on the same Wi-Fi or hotspot as your PC
flutter run --dart-define=API_BASE=http://<your-pc-ip>:8000
```

---

## Backend Setup (Django)

The authentication API is the `mobile_auth` app inside the EnterGYM Django project.

1. Copy the `mobile_auth/` folder into the project.
2. Add it to `INSTALLED_APPS`:
   ```python
   INSTALLED_APPS = [..., "mobile_auth"]
   ```
3. Add the route in the root `urls.py`:
   ```python
   path("api/mobile/auth/", include("mobile_auth.urls")),
   ```
4. Run migrations:
   ```bash
   python manage.py migrate
   ```
5. For local testing from a phone, start the server on all interfaces and allow port 8000 through your firewall:
   ```bash
   python manage.py runserver 0.0.0.0:8000
   ```

The sign-up endpoint reuses the website's `UserLogin` form, so phone number and password rules are the same as on the website (10-digit Indian mobile number starting with 6 to 9). Login attempts use the project's existing rate limiter.

**Optional settings**

| Setting | Default | Meaning |
|---|---|---|
| `MOBILE_SESSION_DAYS` | `30` | Length of the login period |
| `MOBILE_DEVICE_KEY_DAYS` | `365` | How long a saved PIN/fingerprint login stays valid |
| `MOBILE_PENDING_MINUTES` | `10` | Time allowed between login and confirmation |

**Admin pages.** The Django admin shows **Mobile sessions** (user, email, name, status, quick-unlock method, device, first login, expiry, revoke reason) and **Device credentials**. Both are read-only.

---

## Building a Release APK

```bash
flutter build apk --release --dart-define=API_BASE=https://entergym.in
```

The APK is created at:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Before releasing:

- Deploy `mobile_auth` to the live server and run `migrate`.
- Set `android:usesCleartextTraffic="false"` in `AndroidManifest.xml` once testing over plain HTTP is finished.
- Sign the release with your own keystore. Do not commit keystores or passwords.

---

## API Reference

Base path: `/api/mobile/auth/`. All requests and responses are JSON. Calls marked "Bearer" send `Authorization: Bearer <token>`.

| Method | Endpoint | Purpose |
|---|---|---|
| POST | `login/` | Check phone and password, return a pending token |
| POST | `signup/` | Create the account, return a pending token |
| POST | `confirm/` (Bearer) | Activate the session, log out the other phone, fill in missing name and email |
| GET | `session/` (Bearer) | Check that this phone is still the active one |
| POST | `quick-unlock/` (Bearer) | Record the chosen method (`pin`, `fingerprint`, `none`) and return a device key once |
| POST | `quick-login/` | Log in with phone number and device key after the PIN or fingerprint was verified on the phone |
| POST | `logout/` (Bearer) | End the session |

Error responses use HTTP 401 with a `code` such as `logged_in_elsewhere`, `device_switched_user`, `session_expired`, `logout`, `invalid_token` or `invalid_device_key`.

---

## Security

- Session tokens and device keys are random, and only their hashes are stored on the server.
- The PIN stays on the phone as a salted, iterated hash inside Android Keystore-backed storage. The server only learns which method was chosen.
- PIN attempts are limited, and failed logins are rate-limited per phone number and per IP address.
- A saved quick login stops working if the account password changes.
- The planner's local server listens only on `127.0.0.1` and requires a random cookie.
- Passwords are never stored on the phone.
- Signing keys and credentials are excluded from version control.

---

## Troubleshooting

| Problem | What to check |
|---|---|
| App does not open or works only with a connection | The app is online only and does not support offline use. Connect to the internet and open it again. |
| "No internet connection" screen | The phone cannot reach the server. Check Wi-Fi or mobile data and tap **Try again**. |
| "Unexpected server response (404)" | The `mobile_auth` URLs are not deployed on that server, or the server is running old code. |
| Cannot reach the server from a real phone | Use the PC's IP address, run `runserver 0.0.0.0:8000`, allow port 8000 in the firewall, and keep both devices on the same network. |
| Quick login says it is no longer valid | The password changed or the key was removed. Log in with the password and set up the PIN again. |
| Logged out unexpectedly | The account was logged in on another phone, or the 30-day period ended. |
| Planner changes not showing after editing `bundle.zip` | Increase `bundleVersion` in `lib/main.dart` so the app extracts the new bundle. |
| `FlutterSecureStorage ... Falling back to custom ciphers` in the log | Normal start-up message from the storage plugin. It is not an error. |

---

## Tech Stack

| Technology | Purpose |
|---|---|
| Flutter and Dart | Mobile application |
| WebView and a local loopback server | Planner screens |
| SQLite (`sqflite`) | On-device foods, templates and plans |
| `flutter_secure_storage` | Keystore-backed storage for tokens, device key and PIN hash |
| `local_auth` | Fingerprint authentication |
| `http` | API calls |
| `device_info_plus` | Phone model shown as the device name |
| `share_plus` | Sharing exported plans |
| Django and Django REST Framework | Authentication API (`mobile_auth`) |
| Gradle and Kotlin | Android build |

---

## Download

Release builds are available on the [GitHub Releases page](https://github.com/SheikhAz/Diet-Planner-App/releases).

---

## Author

**Sheikh Azmatulla**
GitHub: [@SheikhAz](https://github.com/SheikhAz)
Project: [Diet Planner App](https://github.com/SheikhAz/Diet-Planner-App)

---

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.