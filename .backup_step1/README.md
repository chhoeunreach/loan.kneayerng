# KneaYerng Loan (Flutter)

Mobile app for Ultimate POS LoanManagement module (Laravel Sanctum API).

## Config
- API base URL uses `--dart-define`:
  - `BASE_URL` (default: `https://your-domain.com`)
  - `APP_VERSION` (default: `1.0.0`)
  - `TIMEOUT_SECONDS` (default: `30`)

Example:
```bash
flutter run --dart-define=BASE_URL=https://your-domain.com
```

## Auth
- Token is stored in `flutter_secure_storage`.
- All requests send `Authorization: Bearer TOKEN` via Dio `AuthInterceptor`.
- On `401`, the app clears session and redirects to login flow.

