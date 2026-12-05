# ধাপ ১: প্রজেক্ট প্ল্যানিং, রিকোয়্যারমেন্ট ও আর্কিটেকচার

## ১. সিস্টেম আর্কিটেকচার
- **Frontend 1 (`user_app`)**: Flutter (Android/iOS) — ওয়ালেট ব্যালেন্স, ৩-ধাপের রিকোয়েস্ট/ট্রান্সফার ফ্লো, হিস্টরি, দ্বিভাষিক (বাংলা/ইংরেজি), ডার্ক/লাইট মোড, PIN ও বায়োমেট্রিক লক, FCM ও Socket.IO রিয়েল-টাইম আপডেট।
- **Frontend 2 (`admin_app`)**: Flutter (Web/Android) — ড্যাশবোর্ড স্ট্যাটস কার্ড, পেন্ডিং রিকোয়েস্ট `DataTable` (Approve/Reject), অপরিবর্তনীয় অডিট লগ, ২-ঘণ্টার সেশন টাইমআউট, দ্বিভাষিক ও ডার্ক/লাইট মোড।
- **Backend (`backend`)**: NestJS + TypeScript + PostgreSQL — ডাবল-এন্ট্রি লেজার, অ্যাকাউন্ট লকিং ও কনকারেন্সি কন্ট্রোল, JWT + RBAC, রেট লিমিটিং, Pino স্ট্রাকচার্ড লগিং, হেলথ এন্ডপয়েন্ট, FCM পুশ ও Socket.IO।

## ২. ডাবল-এন্ট্রি লেজার নিয়মাবলি
1. প্রতিটি অর্থের মান `BIGINT` হিসেবে `amount_minor` (পয়সায়; ১ টাকা = ১০০ পয়সা) সংরক্ষণ করা হয়। কখনো `FLOAT`/`DOUBLE` ব্যবহার করা হয় না।
2. `accounts` টেবিলে সরাসরি ব্যালেন্স সেভ করা হয় না। লেজার ব্যালেন্স সবসময়:
   $$\text{Ledger Balance} = \sum \text{CREDIT} - \sum \text{DEBIT}$$
3. অ্যাভেইলেবল ব্যালেন্স = `Ledger Balance - pending_hold_minor`।
4. ইউজার রিকোয়েস্ট করলে `transactions` টেবিলে `PENDING` রেকর্ড তৈরি হয় এবং `accounts.pending_hold_minor` বাড়ে।
5. অ্যাডমিন **Approve** করলে একটি PostgreSQL ট্রানজেকশনে সাজানো `account_id` ক্রমে `SELECT ... FOR UPDATE` লক নিয়ে:
   - ইউজারের অ্যাকাউন্টে `DEBIT` এন্ট্রি এবং প্রাপক/সিস্টেম অ্যাকাউন্টে `CREDIT` এন্ট্রি যুক্ত হয় (`SUM(DEBIT) == SUM(CREDIT)`)।
   - `pending_hold_minor` কমানো হয়।
   - ট্রানজেকশন `SUCCESS` হয় এবং `audit_logs` টেবিলে অপরিবর্তনীয় লগ লেখা হয়।
6. অ্যাডমিন **Reject** করলে `pending_hold_minor` ফেরত দেওয়া হয়, ট্রানজেকশন `REJECTED` হয় এবং অডিট লগ যুক্ত হয়।

## ৩. মূল ডেটাবেস টেবিলসমূহ
- `users`: ইউজার ও অ্যাডমিন অ্যাকাউন্ট, রোল (`USER`, `APPROVER`, `SUPER_ADMIN`), লগইন ব্যর্থতার কাউন্টার ও লক টাইমস্ট্যাম্প, FCM টোকেন।
- `accounts`: প্রতিটি ইউজারের ওয়ালেট অ্যাকাউন্ট ও সিস্টেম অ্যাকাউন্ট (`SYSTEM_TREASURY`, `SYSTEM_FEE`) + `pending_hold_minor`।
- `transactions`: প্রতিটি লেনদেনের হেডার, `idempotency_key`, স্ট্যাটাস (`PENDING`, `SUCCESS`, `REJECTED`), ফি ও মেটাডেটা।
- `entries`: অপরিবর্তনীয় ডাবল-এন্ট্রি লেজার লাইন (`DEBIT`/`CREDIT`, `amount_minor`)।
- `audit_logs`: Append-only অডিট লগ (PostgreSQL Trigger দিয়ে `UPDATE`/`DELETE` নিষিদ্ধ)।
- `refresh_tokens`: রিফ্রেশ টোকেন হ্যাশ ও রিভোকেশন ট্র্যাকিং।
