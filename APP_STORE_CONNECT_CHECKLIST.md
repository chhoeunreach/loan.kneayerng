# App Store Connect Checklist

## Build Information

- App name: `KNEAYERNG INSTALLMENT KH`
- Bundle ID: `com.kneayerng.loan`
- SKU: `KNEAYERNG-INSTALLMENT-KH-IOS-20260717-2`
- Version: `1.0.0`
- Build: `2`
- Minimum iOS: `14.0`
- IPA: `build/ios/ipa/KNEAYERNGINSTALLMENTKH.ipa`
- Team ID in Xcode project: `229899R96H`

## App Information

- Primary language: English
- Category: Finance
- Secondary category: Business
- Content rights: This app does not contain, show, or access third-party content unless your business has rights to that content.
- Age rating suggestion: 4+
- App availability: Cambodia, or only the countries where the business operates.

## Name Conflict

Apple rejected `KNEAYERNG LOAN` because the name is already used.

Use this unique App Store app name:

```text
KNEAYERNG INSTALLMENT KH
```

## Description

```text
KNEAYERNG INSTALLMENT KH helps staff and customers manage installment loan information from a mobile device.

Staff users can view dashboards, manage customer loan records, check payment schedules, receive payments, upload required files, use chat features, and support field collection workflows.

Customer users can review loan information, payment schedules, profile details, payment history, and communicate with support where enabled.

The app is designed for authorized KNEAYERNG staff, collectors, and registered customers.
```

## Subtitle

```text
Installment loan management
```

## Promotional Text

```text
Manage loan records, payment schedules, customer communication, and field collection workflows from one mobile app.
```

## Keywords

```text
loan,installment,payment,customer,collection,finance,KNEAYERNG
```

## Support URL

Required by Apple. Current checks returned `404` for:

- `https://pos.kneayerng.com/support`
- `https://pos.kneayerng.com/contact`

Create a working support page, then enter its URL in App Store Connect.

Suggested URL:

```text
https://pos.kneayerng.com/support
```

The page should include at least:

- App name
- Company/business name
- Support email or phone number
- Basic help/contact instructions

## Privacy Policy URL

Required by Apple. Current check returned `404` for:

```text
https://pos.kneayerng.com/privacy-policy
```

Create a working privacy policy page, then enter:

```text
https://pos.kneayerng.com/privacy-policy
```

The policy should explain:

- Account login data
- Customer profile data
- Loan/payment data
- Uploaded images/files
- Chat messages and voice messages
- Location/GPS data
- How data is used
- Who can access it
- Data retention/deletion request process
- Contact information

## App Privacy Answers

Choose: `Yes, we collect data from this app`.

Recommended data types to declare:

- Contact Info: Name, Email Address, Phone Number, Physical Address, Other User Contact Info
- Financial Info: Payment Info, Credit Info, Other Financial Info
- Location: Precise Location
- User Content: Photos or Videos, Audio Data, Customer Support, Other User Content
- Identifiers: User ID
- Diagnostics: Crash Data, Performance Data if collected by Apple/TestFlight or app tooling

For most selected data types:

- Used for: App Functionality
- Linked to user: Yes
- Used for tracking: No

Only mark Analytics if you actually use analytics tools. The current Flutter dependencies do not show Firebase Analytics or advertising SDKs.

## Review Notes

Paste this into App Review notes:

```text
This app is for authorized KNEAYERNG staff, collectors, and registered customers.

Staff test account:
Username: KY0021
Password: 090569070

Please use the Staff Login option. The app connects to:
https://pos.kneayerng.com

Main features to test:
- Staff dashboard
- Customer and loan records
- Payment schedule views
- Chat/file upload features where data exists
```

## iOS Permissions Added

The project includes these required permission descriptions:

- Camera: scan ID cards, QR codes, and upload loan photos
- Location When In Use: loan visits and GPS tracking
- Photo Library: choose images/files for loan records and chat
- Photo Library Add: save generated/downloaded loan files
- Microphone: send voice messages

## Remaining Before App Review

- Replace Flutter placeholder app icon.
- Replace placeholder launch image if you want a branded launch experience.
- Add App Store screenshots for required iPhone sizes.
- Create a working privacy policy URL.
- Create a working support URL.
- Confirm the test account works on the uploaded TestFlight build.
- Confirm the app name `KNEAYERNG INSTALLMENT KH` is available in App Store Connect.

## Current Validation

Already completed locally:

- `plutil -lint ios/Runner/Info.plist`: OK
- `pod install`: OK
- `flutter analyze`: OK
- `flutter build ios --release`: OK
- `flutter build ipa --release`: OK
