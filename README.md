# AB Telecom — Bilingual Fintech App (Flutter User & Admin Apps + NestJS Double-Entry Ledger)

একটি পূর্ণাঙ্গ প্রোডাকশন-মানের ফিনটেক সিস্টেম, যেখানে **ইউজার অ্যাপ (Flutter)**, **অ্যাডমিন অ্যাপ (Flutter)** এবং **ডাবল-এন্ট্রি লেজার ব্যাকএন্ড (NestJS + PostgreSQL)** একসাথে যুক্ত রয়েছে।

---

## প্রজেক্ট স্ট্রাকচার

```text
ab_telecom/
├── backend/              # NestJS + PostgreSQL Double-Entry Ledger + JWT/RBAC + FCM + WebSocket + Pino
├── user_app/             # Flutter User App (বাংলা + English, Dark/Light, PIN/Biometric, 3-Step Request Flow)
├── admin_app/            # Flutter Admin App (Dashboard, DataTable Approve/Reject, Audit Logs, 2h Timeout)
├── nginx/                # Nginx Reverse Proxy + TLS 1.3 কনফিগারেশন
├── docs/                 # আর্কিটেকচার ডকুমেন্ট এবং OWASP MASVS লঞ্চ চেকলিস্ট
└── docker-compose.yml    # PostgreSQL + Backend + Admin Web + Nginx
```

---

## দ্রুত চালু করার নির্দেশিকা (Quick Start)

### ১. Docker দিয়ে ব্যাকএন্ড ও PostgreSQL চালু করা
```bash
cp backend/.env.example backend/.env
docker-compose up --build -d
```
- ব্যাকএন্ড API চলবে: `http://localhost:3000/api/v1`
- Health Liveness: `http://localhost:3000/api/v1/health/liveness`
- Health Readiness: `http://localhost:3000/api/v1/health/readiness`

### ২. লোকাল ডেভেলপমেন্টে ব্যাকএন্ড চালানো (Docker ছাড়া)
1. PostgreSQL-এ `ab_telecom_ledger` নামে ডেটাবেস তৈরি করুন এবং `backend/sql/schema.sql` রান করুন।
2. `backend/.env.example` কপি করে `backend/.env` তৈরি করুন এবং `DATABASE_URL` ও `JWT_SECRET` সেট করুন।
3. রান করুন:
```bash
cd backend
npm install
npm run start:dev
```

### ৩. Flutter ইউজার অ্যাপ (Android Studio / CLI)
প্ল্যাটফর্ম ফোল্ডার (`android/`, `ios/`) আপনার লোকাল Flutter SDK অনুযায়ী তৈরি করতে প্রথমে একবার `flutter create .` চালান (এতে `lib/` ও `assets/` অপরিবর্তিত থাকবে):
```bash
cd user_app
flutter create . --platforms=android,ios
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api/v1
```
> নোট: Android Emulator-এ লোকালহোস্ট হলো `10.0.2.2`, আর আসল ফোনে আপনার PC-এর লোকাল IP (যেমন `http://192.168.1.5:3000/api/v1`) দিন।

### ৪. Flutter অ্যাডমিন অ্যাপ (Web / Android)
```bash
cd admin_app
flutter create . --platforms=web,android
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000/api/v1
```

### ৫. রিলিজ বিল্ড (কোড অবফাসকেশনসহ)
```bash
flutter build apk --release --obfuscate --split-debug-info=build/app/outputs/symbols
```

### ৬. কনকারেন্সি ও Stripe স্যান্ডবক্স টেস্ট (ধাপ ১১)
```bash
cd backend
npm run test:concurrency
npm run test:stripe-sandbox
```

### ৭. ডিফল্ট অ্যাডমিন লগইন (ডেভেলপমেন্ট)
`backend/sql/schema.sql` রান হলে স্বয়ংক্রিয়ভাবে একটি সুপার অ্যাডমিন তৈরি হবে:
- **ইমেইল:** `admin@abtelecom.app`
- **পাসওয়ার্ড:** `Admin@123456` (প্রোডাকশনে যাওয়ার আগে অবশ্যই পরিবর্তন করুন)
