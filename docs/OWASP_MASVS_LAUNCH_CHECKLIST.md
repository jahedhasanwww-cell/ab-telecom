# ধাপ ১৪: OWASP MASVS কমপ্লায়েন্স ও লঞ্চ চেকলিস্ট

## ১. ডেটা স্টোরেজ (MASVS-STORAGE)
- [x] Access Token, Refresh Token এবং PIN হ্যাশ সংরক্ষণে `flutter_secure_storage` (Android Keystore / iOS Keychain) ব্যবহৃত হয়েছে।
- [x] কোনো পাসওয়ার্ড, টোকেন বা কার্ডের তথ্য `SharedPreferences` বা লগ ফাইলে লেখা হয় না।
- [x] ডেটাবেসে সংবেদনশীল মেটাডেটা এনক্রিপ্ট করতে `AES-256-GCM` (`backend/src/common/encryption.util.ts`) যুক্ত করা হয়েছে।
- [ ] প্রোডাকশনে PostgreSQL ভলিউম ডিস্ক-লেভেল AES-256 এনক্রিপশন (AWS RDS KMS / DigitalOcean Encrypted Volumes) চালু করুন।

## ২. নেটওয়ার্ক সুরক্ষা (MASVS-NETWORK)
- [x] Nginx কনফিগারেশনে শুধুমাত্র `TLSv1.3` (এবং প্রয়োজনে `TLSv1.2`) চালু করা হয়েছে (`nginx/nginx.conf`)।
- [x] HSTS (`Strict-Transport-Security`) হেডার সক্রিয়।
- [ ] প্রোডাকশন Flutter বিল্ডে ডোমেইনের SSL সার্টিফিকেট পিনিং (`Certificate Pinning`) যুক্ত করুন এবং `usesCleartextTraffic="false"` নিশ্চিত করুন।

## ৩. অথেন্টিকেশন ও সেশন (MASVS-AUTH)
- [x] Access Token ১৫ মিনিট, Refresh Token ৭ দিন।
- [x] অ্যাডমিন অ্যাপে ২ ঘণ্টার ইনঅ্যাক্টিভিটি সেশন টাইমআউট।
- [x] ৫ বার ভুল পাসওয়ার্ডে ১৫ মিনিটের জন্য অ্যাকাউন্ট লক।
- [x] ইউজার অ্যাপে ৪-ডিজিট PIN এবং বায়োমেট্রিক (`local_auth`) লক।
- [x] IP-ভিত্তিক রেট লিমিটিং (১৫ মিনিটে ১০০ রিকোয়েস্ট)।

## ৪. কোড ও প্ল্যাটফর্ম সুরক্ষা (MASVS-CODE & RESILIENCE)
- [x] প্রোডাকশন রিলিজে `--obfuscate --split-debug-info` ফ্ল্যাগ।
- [x] অ্যাডমিন অ্যাপ আলাদা প্রজেক্ট হিসেবে তৈরি (পাবলিক প্লে স্টোরে প্রকাশ না করে প্রাইভেট ডোমেইন/VPN-এর পেছনে হোস্ট করুন)।
- [x] অডিট লগ টেবিলে `UPDATE`/`DELETE` ডেটাবেস ট্রিগার দিয়ে ব্লক করা হয়েছে।
- [ ] লঞ্চের আগে ডেইলি অটোমেটেড PostgreSQL ব্যাকআপ এবং রিস্টোর ড্রিল সম্পন্ন করুন।
