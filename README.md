# PeerSync

**PeerSync (PeerS): A Collaborative Milestone Tracking and Automated Notification Framework for Student Capstone Projects**

PeerSync is an academic capstone project collaboration platform that helps Professors supervise student teams and helps Students organize, track, and submit project work. It provides project and group management, milestones, tasks, submissions, progress monitoring, announcements, and notifications through a Flutter application backed by a FastAPI REST API and Firebase.

The system also integrates Google Drive for submission files, Google Calendar for optional student deadline synchronization, SendGrid for email delivery, and Firebase Cloud Messaging (FCM) for push notifications.

> **Project scope:** PeerSync is developed for academic and demonstration purposes. Its hosted services use free-tier resources and free Render domains. It is not represented as a production-ready public service.

---

## Table of Contents

- [Features](#features)
- [Technology Stack](#technology-stack)
- [System Architecture](#system-architecture)
- [Repository Structure](#repository-structure)
- [Roles and Permissions](#roles-and-permissions)
- [Core Workflows](#core-workflows)
- [Database Overview](#database-overview)
- [Authentication and Security](#authentication-and-security)
- [External Integrations](#external-integrations)
- [Automated Email Digest](#automated-email-digest)
- [Deployment](#deployment)
- [Getting Started](#getting-started)
- [Configuration](#configuration)
- [Testing and Validation](#testing-and-validation)
- [Accessibility and Appearance](#accessibility-and-appearance)
- [Offline Support](#offline-support)
- [Known Limitations](#known-limitations)
- [Development Guidelines](#development-guidelines)
- [License](#license)

---

## Features

### Professor

| Feature | Description |
|---|---|
| Dashboard | View project activity and an overview of student progress. |
| Class and Project Management | Create and manage capstone projects and their academic information. |
| Group Management | Create project groups, assign members, and designate a Group Leader. |
| User Management | Register Student and Professor accounts, search accounts, filter by role or status, and activate or deactivate accounts. |
| Milestone Management | Create and organize milestones and due dates for project groups. |
| Task Management | Create tasks, assign work, and monitor deadlines and completion. |
| Progress Monitoring | Review group and student progress, submissions, and milestone status. |
| Submission Review | Review uploaded deliverables, approve submissions, or request revisions with feedback. |
| Announcements | Publish announcements to a project or selected groups. |
| Notifications | Receive relevant in-app and push notifications. |
| Email OTP | Complete six-digit email verification before accessing Professor features. |

### Student

| Feature | Description |
|---|---|
| Dashboard | View assigned work, upcoming deadlines, and project activity. |
| Classes and Groups | View project and group memberships. |
| Milestones and Tasks | Track assigned work, task status, and project deadlines. |
| File Submissions | Upload academic deliverables through the Google Drive integration. |
| Resubmissions | Submit a revised file after a Professor requests changes. |
| Feedback | Review submission status and Professor feedback. |
| Announcements | Read announcements relevant to the Student's project or group. |
| Notifications | Receive in-app and supported push notifications. |
| Google Calendar | Optionally connect a personal Google account and synchronize assigned deadlines. |
| Profile and Settings | Review account information, change the account password, and manage appearance preferences. |

### Shared Application Features

- Flutter application with Android and Web builds.
- Role-based application navigation for Professors and Students.
- Firebase Authentication using email and password.
- Backend authorization and account-status validation.
- Required, versioned User Agreement and Privacy Policy acceptance.
- Cloud Firestore application data.
- Firebase Cloud Messaging for supported push-notification platforms.
- 72-hour local read-data cache with network-first behavior and cache fallback.
- Light and dark appearance themes, with the selected theme preference saved locally.
- Responsive layouts and Material 3 components.

---

## Technology Stack

### Frontend

| Technology | Purpose |
|---|---|
| Flutter | Cross-platform application framework |
| Dart | Frontend programming language |
| Material 3 | UI components and design system |
| Firebase Core | Firebase initialization |
| Firebase Authentication | User authentication |
| Cloud Firestore | Firebase client integration |
| Firebase Cloud Messaging | Push notifications |
| HTTP | FastAPI communication |
| Shared Preferences | Local preferences and cache metadata |
| File Picker | Selecting submission files |
| Flutter Secure Storage | Secure storage of the Professor OTP session |
| URL Launcher | Opening external authorization URLs |

### Backend

| Technology | Purpose |
|---|---|
| Python 3.11+ | Backend programming language |
| FastAPI | REST API framework |
| Uvicorn | ASGI server |
| Firebase Admin SDK | Token verification and Firebase administration |
| Cloud Firestore | Persistent application data |
| Pydantic and Pydantic Settings | Request validation and environment configuration |
| Google API Client Libraries | Google Drive and Calendar integrations |
| SendGrid | Transactional and digest email delivery |
| Ruff | Python linting |

### Hosting and Supporting Services

| Service | Purpose |
|---|---|
| Firebase Authentication | Account authentication |
| Cloud Firestore | Application database |
| Firebase Cloud Messaging | Push-notification delivery |
| Render | Backend and Web frontend hosting |
| GitHub | Source-code hosting |
| GitHub Actions | Hourly Email Digest scheduler |
| Google Drive API | Submission file storage |
| Google Calendar API | Optional Student deadline synchronization |
| SendGrid | Professor OTP and Email Digest delivery |

---

## System Architecture

PeerSync separates the Flutter client, FastAPI backend, Firebase services, and external integrations.

```text
                         PEERSYNC
                            |
             +--------------+--------------+
             |                             |
       FLUTTER CLIENT                 FASTAPI BACKEND
       Android / Web                 Render Hosting
             |                             |
             |        HTTPS REST API       |
             +---------------------------->|
                                           |
                  +------------------------+----------------------+
                  |                        |                      |
            Firebase Auth            Cloud Firestore         External APIs
                  |                        |                      |
            User identity            User profiles           Google Drive
            Firebase ID token        Projects                Google Calendar
                                     Groups                  SendGrid
                                     Milestones
                                     Tasks
                                     Submissions
                                     Announcements
                                     Notifications
                                     Digest records
                                           |
                                    Firebase Cloud
                                      Messaging
                                           |
                                    Push notifications

                         GitHub Actions
                               |
                        Hourly scheduler
                               |
                     FastAPI internal endpoint
                               |
                         Email Digest
```

### Request and Authentication Flow

1. A user enters their email address and password in the Flutter application.
2. Firebase Authentication validates the credentials.
3. The client obtains a Firebase ID token.
4. The client sends the token to the FastAPI backend using the `Authorization: Bearer` header.
5. The backend verifies the token through Firebase Admin SDK.
6. The backend retrieves the user's Firestore profile and checks the account role and active status.
7. The backend applies role, membership, and resource-level authorization to protected operations.
8. Professor accounts must complete email OTP verification before accessing Professor-only application features.
9. The application checks the authenticated user's legal acceptance record before allowing access to the main application.

The Group Leader is a Student with additional group-level permissions, not a separate account role.

---

## Repository Structure

The repository contains the Flutter client, FastAPI backend, and GitHub Actions workflow.

```text
PeerSync/
├── .github/
│   └── workflows/
│       └── email-digest.yml
│
├── peersync_backend/
│   ├── app/
│   │   ├── main.py
│   │   ├── core/
│   │   │   └── config.py
│   │   ├── database/
│   │   ├── dependencies/
│   │   ├── models/
│   │   ├── routers/
│   │   │   ├── auth.py
│   │   │   ├── users.py
│   │   │   ├── projects.py
│   │   │   ├── groups.py
│   │   │   ├── milestones.py
│   │   │   ├── tasks.py
│   │   │   ├── submissions.py
│   │   │   ├── announcements.py
│   │   │   ├── notifications.py
│   │   │   ├── google_drive.py
│   │   │   ├── google_calendar.py
│   │   │   └── email_digests.py
│   │   ├── schemas/
│   │   ├── services/
│   │   └── ...
│   ├── requirements.txt
│   └── pyproject.toml
│
└── peersync_mobile/
    ├── lib/
    │   ├── main.dart
    │   ├── firebase_options.dart
    │   ├── config/
    │   ├── core/
    │   │   ├── a11y/
    │   │   ├── cache/
    │   │   ├── push/
    │   │   ├── responsive/
    │   │   └── utils/
    │   ├── legal/
    │   ├── models/
    │   ├── pages/
    │   ├── services/
    │   ├── theme/
    │   ├── widgets/
    │   └── ...
    ├── android/
    ├── web/
    ├── ios/
    ├── windows/
    ├── macos/
    ├── linux/
    └── pubspec.yaml
```

This is a high-level overview; additional files and platform-specific configuration files are present in the repository.

---

## Roles and Permissions

PeerSync uses two primary account roles:

### Professor

Professors can manage academic projects and supervise student work. Professor-only operations require an authenticated Professor session with successful OTP verification.

### Student

Students can access project information and perform work permitted by their project and group membership. Students can submit files, review feedback, view announcements, and optionally synchronize deadlines with Google Calendar.

### Group Leader

A Group Leader is a Student assigned as the leader of a particular group. The designation grants additional group-level task-management permissions. It does not create a third account role.

### Account Status

- New accounts are active by default when registered successfully.
- Professors can activate or deactivate accounts through User Management.
- Deactivated accounts are not permitted to sign in.
- A Professor cannot deactivate their own account through the User Management interface or endpoint.

---

## Core Workflows

### Projects, Groups, and Milestones

- Professors create and manage projects.
- Professors organize Students into project groups.
- A Student may participate in groups across different projects, while group membership is project-specific.
- Professors create milestones and assign them to relevant groups.
- Milestone sequence ordering is maintained when milestones are removed.

### Tasks and Progress

- Professors can create project tasks.
- Group Leaders can create and manage tasks for their own group, subject to ownership rules.
- Regular Students cannot create project tasks.
- Tasks may be assigned to individual Students or groups.
- Task status is recalculated from the latest submission status:
  - `pending`: no relevant submission has been submitted.
  - `in_progress`: submissions exist, but not all required latest submissions are approved.
  - `completed`: all required latest submissions are approved.

### Submissions and Review

Students upload deliverables through the backend, which stores the files using the shared Google Drive integration.

Supported file extensions:

- PDF
- DOC and DOCX
- PPT and PPTX
- XLS and XLSX
- TXT and CSV
- ZIP

The configured maximum upload size is **25 MiB**.

Submission review statuses:

| Status | Meaning |
|---|---|
| `pending` | Submitted and waiting for Professor review. |
| `approved` | Accepted by the Professor. |
| `revision_required` | Changes are required before the work can be approved. |

A Student can resubmit after a revision request. Revision requests include Professor feedback. The latest submission is used when calculating task completion.

### Announcements and Notifications

- Professors publish announcements to a project or selected groups.
- Students receive announcements relevant to their project and group membership.
- In-app notifications are stored in Firestore.
- FCM provides supported device and browser push delivery.
- Notification read status is retained when announcement audiences are updated.
- Professors are not sent Student-facing announcement notifications.

---

## Database Overview

Cloud Firestore is the primary application database.

| Collection | Purpose |
|---|---|
| `users` | User profiles, roles, account status, and legal acceptance records. |
| `projects` | Capstone project information. |
| `groups` | Student groups associated with projects. |
| `group_members` | Group membership and Group Leader assignments. |
| `milestones` | Project milestone details and deadlines. |
| `tasks` | Tasks, assignments, and task status. |
| `submissions` | Submission records, Drive references, review status, and feedback. |
| `announcements` | Professor announcements and target audiences. |
| `notifications` | In-app notification records and read status. |
| `device_tokens` | Registered FCM device and browser tokens. |
| `email_digests` | Per-recipient digest scheduling records. |
| `professor_otp_sessions` | Hashed Professor OTP session-token records. |
| `student_google_calendar_tokens` | Encrypted Student Calendar authorization tokens. |
| `system_integrations` | Shared integration configuration, including Google Drive authorization. |

Additional short-lived collections are used for OAuth state and OTP challenge handling.

### Data Conventions

- Firebase UID is the document ID for `users` documents.
- Existing Firestore collection and field names are part of the application contract; changes must be coordinated between Flutter and FastAPI.
- `group_members` represents group membership.
- Group Leader is a Student designation.
- Submission records reference Google Drive files rather than storing uploaded file bytes in Firestore.
- Legal acceptance versions and timestamp are stored in the authenticated user's profile.

---

## Authentication and Security

### Firebase Authentication

Firebase Authentication handles email-and-password sign-in. The Flutter client sends Firebase ID tokens to the backend, and FastAPI verifies those tokens through Firebase Admin SDK.

The backend also checks the Firestore user profile, role, and active status. Frontend navigation restrictions are not treated as a replacement for backend authorization.

### Professor Email OTP

Professor accounts complete an additional email verification step after password authentication.

The implemented flow includes:

- Six-digit OTP codes delivered through SendGrid.
- 60-second resend cooldown.
- 15-minute OTP expiration.
- Maximum of five verification attempts.
- Lockout handling after the maximum number of attempts.
- Hashed OTP/session data stored by the backend.
- Eight-hour Professor session lifetime.
- Raw Professor session token stored in Flutter Secure Storage.
- `X-Professor-OTP-Session` header for protected Professor API requests.

OTP verification is separate from the scheduled Email Digest feature.

### User Agreement and Privacy Policy

PeerSync requires authenticated users to accept the current User Agreement and acknowledge the Privacy Policy before entering the main application.

Current document versions:

| Document | Version |
|---|---|
| User Agreement | `3.0` |
| Privacy Policy | `3.0` |

Behavior:

1. The user signs in through Firebase Authentication.
2. PeerSync retrieves the authenticated account's legal acceptance record.
3. If the current versions have not been accepted, the application displays both documents and the required checkboxes.
4. The user must check both boxes before selecting **Accept & Continue**.
5. The backend records the accepted document versions and a Firestore server timestamp.
6. The authentication gate checks acceptance again on subsequent app launches or browser refreshes.

The checkboxes are intentionally not shown on the initial unauthenticated login screen because there is no authenticated user account to associate the acceptance record with yet.

### Backend and Credential Security

- Protected API routes validate authentication, role, membership, and resource access.
- Professor-only routes require a valid Professor OTP session.
- Google OAuth client secrets and token-encryption keys remain on the backend.
- Firebase service-account credentials must never be placed in the Flutter application.
- Scheduler endpoints require a dedicated secret header.
- Uploaded files are checked using extension, signature, and applicable document-structure validation.
- Do not commit `.env` files, private keys, service-account JSON files, OAuth secrets, OTP secrets, or scheduler secrets.

### Firestore Security Rules

Firestore rules have been configured and tested locally with the Firebase Emulator and `@firebase/rules-unit-testing`. The current rules restrict direct client access and deny general collection access.

**Important:** The rules were not confirmed as deployed to the live Firebase project. Review any Flutter direct Firestore reads and writes before deploying rules to the live project. Backend Firebase Admin SDK operations bypass Firestore client security rules, so backend authorization remains essential.

---

## External Integrations

### Google Drive API

Google Drive stores Student submission files.

- A shared Professor-managed Google Drive authorization is used by the backend.
- Students upload files through the PeerSync backend; they do not connect their personal Drive accounts.
- OAuth credentials are stored and used on the backend.
- Submission records retain Drive file references.
- The backend supports upload and deletion of submission files.
- Maximum configured upload size is 25 MiB.
- Supported extensions are PDF, DOC/DOCX, PPT/PPTX, XLS/XLSX, TXT, CSV, and ZIP.

### Google Calendar API

Google Calendar is an optional, individual Student integration.

- Each Student authorizes their own Google account.
- Students can connect, refresh connection status, synchronize deadlines, and disconnect.
- Assigned task and milestone due dates are synchronized.
- The Calendar controls are available in the Student Profile and Settings area.
- Professor accounts do not use the Student Calendar connection section.

### Firebase Cloud Messaging

FCM provides push notifications for tested Android and Chrome Web configurations.

Validated behavior includes:

- Device/browser token registration.
- Foreground notification handling.
- Background notification delivery.
- Terminated Android app notification delivery.
- Backend-triggered push delivery.
- Token registration and removal.

Push delivery complements the in-app notification history and depends on platform permissions and Firebase configuration.

### SendGrid

SendGrid is used for:

- Immediate Professor OTP emails.
- OTP resend emails.
- Scheduled Email Digest messages.

Professor OTP messages are immediate and are not delayed until the next digest.

---

## Automated Email Digest

PeerSync includes a three-day email digest to summarize relevant notifications without sending every digest email immediately.

### Digest Behavior

- Digest interval: 72 hours.
- GitHub Actions checks for due digest work hourly.
- The backend selects due digest records from Firestore.
- SendGrid delivers digest emails.
- Digest scheduling records are maintained in `email_digests`.
- Successfully processed records are removed so a new digest period can begin.
- Failed processing can be attempted again by a later scheduler execution.
- In-app notifications and FCM push notifications continue independently.

### GitHub Actions Workflow

Workflow file:

```text
.github/workflows/email-digest.yml
```

Schedule:

```yaml
on:
  schedule:
    - cron: "0 * * * *"
  workflow_dispatch:
```

The workflow sends an authenticated request to:

```http
POST /internal/email-digests/process
```

Required header:

```http
X-Email-Digest-Secret: <configured-secret>
```

Configure these GitHub Actions repository secrets:

| Secret | Purpose |
|---|---|
| `PEERSYNC_API_URL` | Base URL of the deployed FastAPI backend. |
| `EMAIL_DIGEST_CRON_SECRET` | Secret used to authenticate the scheduler request. |

The matching `EMAIL_DIGEST_CRON_SECRET` value must also be configured in the Render backend environment. Do not include actual secret values in this README or source control.

The workflow can be run manually from **GitHub → Actions → PeerSync Email Digest → Run workflow**.

---

## Deployment

### Render Services

| Component | Deployment |
|---|---|
| FastAPI backend | [peersync-backend-hi1u.onrender.com](https://peersync-backend-hi1u.onrender.com) |
| Flutter Web frontend | [peersync-frontend-jznq.onrender.com](https://peersync-frontend-jznq.onrender.com) |
| Interactive API documentation | [Backend Swagger UI](https://peersync-backend-hi1u.onrender.com/docs) |
| Health endpoint | [Backend health check](https://peersync-backend-hi1u.onrender.com/health) |

The deployed backend exposes a health endpoint at `/health` and interactive API documentation at `/docs`.

### Flutter API Base URL

The Flutter application reads its API base URL from:

```text
peersync_mobile/lib/config/api_config.dart
```

The compile-time override is:

```text
PEERSYNC_API_BASE_URL
```

Local development defaults:

| Platform | API base URL |
|---|---|
| Android emulator | `http://10.0.2.2:8000` |
| Chrome / Web | `http://localhost:8000` |
| iOS simulator | `http://localhost:8000` |
| Desktop | `http://localhost:8000` |

Run with the deployed backend:

```powershell
flutter run --dart-define=PEERSYNC_API_BASE_URL=https://peersync-backend-hi1u.onrender.com
```

Build Flutter Web for the deployed backend:

```powershell
flutter build web --dart-define=PEERSYNC_API_BASE_URL=https://peersync-backend-hi1u.onrender.com
```

The compiled Web application is generated in:

```text
peersync_mobile/build/web/
```

The Web build output is deployed through the Render frontend service. Keep the backend CORS allowlist aligned with the deployed frontend origin.

---

## Getting Started

### Prerequisites

- Git.
- Flutter SDK and a compatible Dart SDK.
- Python 3.11 or later.
- Android Studio and/or an Android emulator for Android development.
- Chrome for Web development.
- A configured Firebase project.
- Firebase Authentication, Cloud Firestore, and Firebase Cloud Messaging enabled.
- Backend environment configuration and Firebase service-account credentials.

### 1. Clone the Repository

```bash
git clone https://github.com/devRod11/PeerSync.git
cd PeerSync
```

### 2. Configure and Run the Backend

Open a terminal in the repository root:

```powershell
cd peersync_backend
python -m venv .venv
```

Activate the virtual environment on Windows:

```powershell
.venv\Scripts\Activate.ps1
```

Install backend dependencies:

```powershell
pip install -r requirements.txt
```

Configure the backend `.env` file and Firebase service-account credentials. See [Configuration](#configuration).

Start the local API:

```powershell
uvicorn app.main:app --reload --port 8000
```

Local API documentation:

```text
http://localhost:8000/docs
```

### 3. Configure and Run Flutter

Open another terminal:

```powershell
cd peersync_mobile
flutter pub get
```

Check connected devices:

```powershell
flutter devices
```

Run with the local backend:

```powershell
flutter run
```

Run on Chrome with the deployed backend:

```powershell
flutter run -d chrome --dart-define=PEERSYNC_API_BASE_URL=https://peersync-backend-hi1u.onrender.com
```

### 4. Build Flutter Web

```powershell
flutter build web --dart-define=PEERSYNC_API_BASE_URL=https://peersync-backend-hi1u.onrender.com
```

The build output is located at:

```text
peersync_mobile/build/web/
```

---

## Configuration

### Flutter Compile-Time Variables

| Variable | Purpose |
|---|---|
| `PEERSYNC_API_BASE_URL` | Overrides the backend API base URL. |
| `PEERSYNC_WEB_VAPID_KEY` | Firebase Web Push VAPID key for Web push notifications. |

Example:

```powershell
flutter run --dart-define=PEERSYNC_API_BASE_URL=https://peersync-backend-hi1u.onrender.com
```

### Backend Environment Variables

The backend uses Pydantic Settings and environment variables. Configure the required values in the local backend `.env` file or in the Render service environment.

The configuration includes:

| Configuration | Purpose |
|---|---|
| Firebase project ID | Identifies the Firebase project. |
| Firebase credentials path | Backend Firebase Admin SDK credentials. |
| CORS allowed origins | Permitted frontend origins. |
| Google Drive OAuth client ID and secret | Shared Drive authorization. |
| Google Drive redirect URI | Backend Drive OAuth callback. |
| Google Drive token-encryption key | Protects stored Drive credentials. |
| Google Calendar OAuth client ID and secret | Student Calendar authorization. |
| Google Calendar redirect URI | Backend Calendar OAuth callback. |
| Google Calendar token-encryption key | Protects stored Calendar credentials. |
| Professor OTP hash secret | Protects OTP verification data. |
| SendGrid API key and sender email | Email delivery. |
| Professor OTP expiration and attempt settings | OTP expiration and lockout configuration. |
| Email Digest cron secret | Authenticates the scheduled digest request. |

Never commit actual credentials or secret values.

### Google OAuth Testing Mode

Google Drive and Google Calendar OAuth are maintained in Google Cloud's **Testing** mode for this academic project.

- Only designated Google test-user accounts can authorize the integrations.
- External-app refresh tokens in Testing mode may expire after seven days, requiring the test user to authorize again.
- The Google OAuth callback URL configured in Google Cloud must exactly match the backend redirect URI.
- Do not treat the current OAuth setup as a publicly verified production integration.

---

## Testing and Validation

The following reflects the functional and integration checks reported during development. A manually verified integration is not necessarily a permanent automated regression test.

| Component | Validation performed |
|---|---|
| Firebase Authentication | Student and Professor sign-in and account validation |
| Role and account status | Role checks, inactive-account rejection, and protected access |
| Professor OTP | Email delivery, resend cooldown, expiration, attempt limit, and session verification |
| User Management | Professor account registration, account listing, filtering, activation, and deactivation |
| Legal acceptance | Required User Agreement and Privacy Policy acceptance, persistence, and authentication gating |
| Google Drive | Upload, file validation, review, approval, revision request, and resubmission |
| Google Calendar | Student authorization, connection status, synchronization, and disconnect |
| FCM Android | Token registration and foreground, background, terminated, and backend-triggered delivery |
| FCM Chrome Web | Web push delivery |
| Email Digest | GitHub Actions scheduler, protected backend endpoint, Firestore processing, and SendGrid delivery |
| Render backend | Deployed API, health endpoint, and Swagger documentation |
| Flutter Web | Web build using the deployed API base URL |
| Firestore rules | Local Firebase Emulator rules tests; live deployment remains a separate step |

### Backend Checks

From `peersync_backend`:

```powershell
ruff check app
python -m compileall app
```

### Flutter Checks

From `peersync_mobile`:

```powershell
flutter analyze
flutter test
```

### Regression Testing Recommendations

Before preparing a new release, test:

- Student and Professor login.
- Professor OTP resend, expiration, lockout, and session expiry.
- Required legal acceptance for new and existing accounts.
- Account activation and deactivation.
- Project and group membership restrictions.
- Milestone and task creation, assignment, and status recalculation.
- Submission upload, review, revision, and resubmission.
- Google Drive and Calendar authorization.
- FCM delivery on supported platforms.
- Email Digest recipient targeting and scheduling.
- Offline cache fallback and account isolation.
- API authorization and validation failures.
- Light and dark theme persistence.

---

## Accessibility and Appearance

PeerSync uses Material 3 and provides light and dark themes.

Brand colors:

| Color | Hex |
|---|---|
| Primary Navy | `#0A2342` |
| Light Background | `#F2F5FF` |

The dark theme uses a navy/charcoal palette with adjusted foreground and border colors. Users can switch themes from **Profile and Settings → Appearance → Dark mode**. The preference is saved locally and restored when the application starts.

Accessibility-focused UI considerations include:

- Readable text styles and support for text scaling.
- Clear labels and status indicators.
- Visible input boundaries and focus styling.
- Touch targets designed around a 48 logical-pixel minimum.
- Responsive layouts for supported screen sizes.
- Consistent dialog, snackbar, and form styling.

These measures are design and implementation goals; they do not constitute formal WCAG certification.

---

## Offline Support

PeerSync uses a local read-data cache with a **72-hour time-to-live**.

The intended behavior is network-first with cache fallback:

1. The application attempts to retrieve data from the backend.
2. Successful GET responses are cached.
3. If a network request fails, valid cached data may be displayed.
4. Expired cache entries are pruned and are not treated as current data.
5. Authentication and authorization failures should not be hidden by stale cached data.

Offline caching does not make every application operation available without a network connection. Operations that require backend communication, including uploads and account changes, still require connectivity.

---

## Known Limitations

- PeerSync is an academic demonstration project, not a production-ready public service.
- Google OAuth remains in Testing mode; only configured test users can authorize Drive and Calendar.
- Google OAuth Testing-mode refresh tokens for external apps may expire after seven days.
- Google Drive uses a shared Professor-managed authorization; Students submit files through the backend.
- Google Calendar requires each Student to authorize their own Google account.
- Email delivery depends on SendGrid configuration and provider availability.
- Push notifications depend on Firebase Cloud Messaging, device/browser support, and user permissions.
- Render free-tier services may have availability and performance constraints.
- Offline support is limited to supported cached read operations.
- Android and Chrome Web workflows have been functionally tested; other Flutter targets may need additional platform-specific configuration and testing.
- Firestore rules have been tested locally but must be reviewed against remaining direct client Firestore operations before live deployment.
- Automated unit and regression test coverage should continue to expand.

---

## Development Guidelines

### Branching and Git

- Develop changes in feature branches when practical.
- Integrate completed changes into `main` after review and validation.
- Fetch and inspect remote changes before merging when local and remote branches diverge.
- Avoid force-pushing to `main` unless there is an explicitly reviewed reason.
- Do not commit generated build output, local virtual environments, `.env` files, credentials, or private keys.

### Code and Data Conventions

- Keep Flutter models and FastAPI schemas compatible.
- Preserve existing Firestore collection and field names unless a coordinated migration is planned.
- Enforce authorization in the backend, not only in the UI.
- Keep Professor-only and Student-only features separated by role and permission.
- Treat Group Leader as a Student group designation.
- Keep Professor OTP independent from Email Digest scheduling.
- Keep Google OAuth and Firebase Admin credentials on the backend.
- Update this README when major features, integrations, or deployment procedures change.

### Before Merging

Backend:

```powershell
cd peersync_backend
ruff check app
python -m compileall app
```

Flutter:

```powershell
cd peersync_mobile
flutter analyze
flutter test
```

---

## License

No license file is currently included in this repository. All rights are reserved unless a license is added.
