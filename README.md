# Shallara SMS

Shallara is a Flutter-based school management system with role-specific dashboards for students, parents, and staff. It uses Firebase for authentication and Firestore data, and includes features for attendance, grades, communication, events, and campus services.

## Features

### Student
- Attendance tracking
- Tasks and email
- Library access
- Student services
- Events and notifications
- Digital profile

### Parent
- Child information
- Attendance and grades
- Messages and notices
- Payments
- Events and profile

### Staff
- Student directory
- Grade uploads
- Attendance management
- Staff-to-student messaging
- Timetable
- Complaint management

## Tech Stack

- Flutter and Dart
- Firebase Authentication
- Cloud Firestore
- Google Fonts
- Shared Preferences
- Provider
- Google Mobile Ads

## Prerequisites

- Flutter SDK 3.7 or later
- Dart SDK 3.7 or later
- A Firebase project
- Android Studio or VS Code with the Flutter extension

## Firebase Setup

1. Create or select a Firebase project.
2. Enable **Email/Password** authentication.
3. Create a Firestore database.
4. Add the required Android, iOS, web, macOS, or Windows app to the Firebase project.
5. Generate platform configuration with the FlutterFire CLI:

```bash
dart pub global activate flutterfire_cli
flutterfire configure
```

The generated configuration is stored in `lib/firebase_options.dart`. Ensure Firebase is initialized with `DefaultFirebaseOptions.currentPlatform` when running the app.

Create a `users` collection in Firestore. Each authenticated user's document should use the Firebase UID as the document ID and include a `role` field:

```text
users/{uid}
  role: "student" | "parent" | "staff"
```

The login screen also supports user-specific IDs matching `stu-*`, `sss-*`, or `par-*`. These IDs must be stored in a user's Firestore document in a `customId` field.

## Getting Started

Install dependencies:

```bash
flutter pub get
```

Run the app:

```bash
flutter run
```

Run the available checks:

```bash
flutter analyze
flutter test
```

## Project Structure

```text
lib/
  main.dart                  App entry point and routes
  LoginScreen.dart           Authentication and role routing
  StudentDashboardScreen.dart Student dashboard
  StaffDashboardScreen.dart   Staff dashboard
  ParentsDashboardScreen.dart Parent dashboard
  screens/
    parent_features/         Parent-facing screens
    staff_features/          Staff-facing screens
    student_features/        Student-facing screens
assets/                      Images and app graphics
test/                        Flutter widget tests
```

## Platform Support

The repository contains configuration for Android, iOS, web, macOS, Linux, and Windows.
