# Challenge

A Flutter social media app — posts, challenges, chats. Backend on Supabase.

This is **Part 1 of 6**: project foundation, schema, and auth.

## Prerequisites

- Flutter SDK 3.19 or newer
- Dart 3.3 or newer
- A Supabase project ([app.supabase.com](https://app.supabase.com))

## 1. Install dependencies

```bash
flutter pub get
```

If `flutter create` has not been run for the platform you want to target,
generate the platform folders first:

```bash
flutter create --platforms=android,ios,web .
```

## 2. Apply the SQL migration

Open the Supabase dashboard → **SQL editor** → run the contents of:

```
supabase/migrations/0001_initial_schema.sql
```

This creates all tables, RLS policies, triggers, storage buckets, and
realtime publications.

## 3. Configure your Supabase keys

Copy `.env.example` to `.env` and fill in your project URL and anon /
publishable key:

```bash
cp .env.example .env
# then edit .env
```

`.env` is loaded at startup via `flutter_dotenv`. It is gitignored.

For CI / release builds (where you don't want to bundle `.env`) you can fall
back to `--dart-define`:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY
```

Then run:

```bash
flutter run
```

## 4. What's in this part

- Splash, Login, Signup, Onboarding screens (Supabase auth)
- Bottom-nav main shell (Home / Explore / Create / Chat / Profile placeholders)
- Notification bell with unread badge
- Dark-only theme with Poppins + purple→pink gradient
- Repository + Riverpod providers for auth state
- Models for users, posts, challenges, comments, notifications, chats, messages

## Folder layout

```
lib/
├── main.dart
├── app.dart
├── core/
│   ├── constants/
│   ├── utils/
│   └── supabase/
├── features/
│   ├── auth/{data,presentation/{screens,providers}}
│   ├── home/        # placeholder — Part 2
│   ├── explore/     # placeholder — Part 3
│   ├── create/      # placeholder — Part 4
│   ├── chat/        # placeholder — Part 5
│   └── profile/     # placeholder — Part 6
├── shared/
│   ├── models/
│   └── widgets/
└── navigation/
    ├── app_router.dart
    └── main_shell.dart
```
