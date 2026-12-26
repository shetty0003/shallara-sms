# Shallara SMS

Shallara is a modern, Flutter-based School Management System (SMS) designed to streamline communication and data management across all school stakeholders. It features dedicated, role-specific dashboards for Admins, Staff, Students, and Parents.

## 🚀 Key Modernizations
- **Secure Messaging:** Real-time chat with read receipts and unread message indicators.
- **Push Notification Security:** Integrated FCM token management that automatically registers devices on login and securely clears tokens on logout to prevent data leaks.
- **Admin-Controlled Placement:** Simplified student sign-up workflow where students select their Grade, and Admins handle specific Class Arm and Subject assignments for data integrity.
- **Standardized Architecture:** Unified code structure using `snake_case.dart` naming conventions and organized feature modules.

## 📱 Role Features

### 🔑 Admin
- Comprehensive User Management (Create/Edit/Delete).
- Secure Account Sync (Internal ID to Firebase UID).
- Global Timetable and Notice Board management.
- Promotion services and Academic Year settings.
- Data health and cleanup tools.

### 👨‍🏫 Staff
- Class management and attendance tracking.
- Direct Result Entry and performance remarks.
- Staff-to-Student/Parent messaging.
- Timetable access and complaint reporting.

### 🎓 Student
- Attendance tracking and performance reports.
- Shared notice board and event calendar.
- Secure messaging with teachers.
- Digital profile and student services.

### 👪 Parent
- Multi-child tracking (Attendance, Grades).
- Direct communication channel with teachers.
- Real-time school notices and event updates.
- Secure profile management.

## 🛠 Tech Stack
- **Framework:** Flutter & Dart
- **Backend:** Firebase (Auth, Firestore, Cloud Messaging)
- **State Management:** Provider
- **Local Persistence:** Shared Preferences
- **PDF Generation:** For report cards and result sheets.

## ⚙️ Setup & Installation

### Prerequisites
- Flutter SDK 3.10+
- A Google Firebase Project

### Firebase Configuration
1.  **Auth:** Enable Email/Password authentication.
2.  **Firestore:** Initialize in Test or Production mode.
3.  **FCM:** Set up Cloud Messaging for notifications.
4.  **CLI Setup:**
    ```bash
    dart pub global activate flutterfire_cli
    flutterfire configure
    ```
5.  **User Roles:** The system relies on a `role` field in the `users` collection:
    ```text
    users/{uid}
      role: "admin" | "staff" | "student" | "parent"
      fcmTokens: [] // Managed automatically by PushService
    ```

### Initial Run
```bash
flutter pub get
flutter run
```

## 📂 Project Structure
```text
lib/
  ├── main.dart                 # App initialization & Routing
  ├── login_screen.dart         # Secure Auth & Role-based redirection
  ├── signup_screen.dart        # Simplified Student/Parent registration
  ├── admin_dashboard_screen.dart
  ├── staff_dashboard_screen.dart
  ├── student_dashboard_screen.dart
  ├── parents_dashboard_screen.dart
  ├── admin_features/           # Advanced administrative tools
  ├── screens/
  │   ├── staff_features/       # Staff-specific workflows
  │   ├── student_features/     # Student tools
  │   └── parent_features/      # Parent monitoring tools
  └── shared/                   # Unified Messaging, Models, and Services
```

## 🛡 Security Note
FCM tokens are sensitive. The application implements `PushService.clearToken()` during the logout sequence of every dashboard to ensure notifications stop arriving once a user has signed out.

---
*Developed with focus on security, consistency, and ease of use.*
