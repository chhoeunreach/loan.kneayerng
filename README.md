# KneaYerng Loan App

A complete Flutter mobile application for loan management, integrated with Laravel Ultimate POS LoanManagement API.

## Features

### Staff / Collector
- **Dashboard**: Summary of customers, visits, and collections.
- **Customer Management**: List, detail, and registration.
- **Loan Management**: Track loans and details.
- **Payment Collection**: Receive payments and collection visits.
- **GPS Tracking**: Real-time location tracking.
- **Live Chat**: Communication with customers and admin.
- **ID Card Scan**: Capture and process ID cards.
- **Offline Sync**: Work offline and sync when online using Hive.

### Customer
- **Dashboard**: Personal loan summary and outstanding balance.
- **My Loans**: History and status of all loans.
- **Payment Schedule**: View upcoming payments.
- **ABA KHQR**: Instant payment via KHQR.
- **Live Chat**: Direct support from staff/admin.
- **Profile**: Manage personal information.

## Tech Stack
- **Flutter**: Latest stable
- **State Management**: Riverpod
- **Routing**: Go Router
- **Networking**: Dio
- **Storage**: Flutter Secure Storage & Hive
- **Location**: Geolocator & Google Maps
- **Media**: Image Picker & Camera
- **Scanner**: Mobile Scanner & QR Flutter
- **Font**: Noto Sans Khmer (via Google Fonts)

## Getting Started

1. **Install Dependencies**:
   ```bash
   flutter pub get
   ```

2. **Run the App**:
   ```bash
   flutter run
   ```

## Chat Voice Messages

- Long-press the microphone button in chat input to record a voice message.
- iOS requires `NSMicrophoneUsageDescription` in `ios/Runner/Info.plist`.
- Android requires `android.permission.RECORD_AUDIO` in `android/app/src/main/AndroidManifest.xml`.

## Project Structure
- `lib/core`: App-wide configurations, themes, and shared utilities.
- `lib/features`: Feature-based modules (Auth, Staff, Customer, Chat).
- `lib/shared`: Reusable widgets and shared screens.

## License
Proprietary
# loan.kneayerng
