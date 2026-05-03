# 🛡️ SafeRoute — AI-Powered Community Safety Companion

A Flutter-based mobile application that enhances personal safety through crowdsourced intelligence, real-time disaster monitoring, and instant background emergency response.

> Built with Flutter 3.38+ • Firebase • Google Maps Platform

---

## ✨ Key Features

### 🗺️ Temporal Safety Heat Maps
- Color-coded route visualization (🟢 Safe / 🟡 Moderate / 🔴 Unsafe) based on community ratings
- Time-of-day awareness — safety data is aggregated in 3-hour slots
- Step-level polyline rendering for road-accurate paths at all zoom levels

### 🚨 Instant Silent SOS (Shake Detection)
- Shake the phone vigorously for **4 seconds** to trigger — no cancel window, no confirmation
- **Sends SMS silently** via Android `SmsManager` (no SMS app opens)
- **Auto-calls** your primary emergency contact immediately after
- Works in **background** — even when the app is minimized or the screen is locked
- Threshold: 16 m/s² sustained over ≥65% of samples in a 4-second window

### 🎙️ Background Audio Anomaly Detection
- Monitors microphone amplitude via `flutter_sound` in a background isolate
- Detects sustained loud noise >85dB for 3+ seconds (screams, distress sounds)
- Automatically fires SOS SMS when triggered — no user interaction needed
- Keyword-based Voice SOS also available in the foreground (`"help"`, `"save me"`, `"danger"`, `"bachao"`)

### 📍 15-Minute Location Updates
- After any SOS trigger, the app sends updated GPS coordinates to all emergency contacts every **15 minutes** for up to **2 hours**
- Messages include a live Google Maps link

### 🌍 Real-Time Disaster Alerts + Auto-SMS
- Polls the **UN GDACS RSS feed** every 15 minutes (no API key required)
- Detects nearby Red/Orange alerts (Earthquakes, Cyclones, Floods, Tsunamis, etc.) within 500km
- **Automatically sends SMS** to emergency contacts with the disaster type and your location — no user confirmation needed
- Example: `"🚨 DISASTER ALERT: Earthquake detected near me. My location: https://maps.google.com/?q=..."`

### 📌 Community Verified Checkpoints
- Mark safe stops (police stations, hospitals, 24/7 shops)
- Photo upload with Firebase Storage
- Verification threshold: 3+ community confirmations

### ⭐ Crowdsourced Safety Ratings
- Rate any location's safety (1–5 stars) with optional tags
- Stored in Cloud Firestore with composite indexes for fast querying
- Used to generate the temporal heat map layer

---

## 🏗️ Tech Stack

| Layer | Technology |
|-------|-----------|
| **Framework** | Flutter (Dart) |
| **State Management** | Provider |
| **Navigation** | go_router |
| **Database** | Cloud Firestore |
| **Authentication** | Firebase Auth (Phone OTP) |
| **Storage** | Firebase Storage |
| **Maps** | Google Maps SDK for Flutter |
| **Directions** | Google Directions API (step-level polylines) |
| **Background Service** | `flutter_background_service` (persistent foreground service) |
| **Periodic Tasks** | `workmanager` (disaster polling) |
| **SMS (Silent)** | `telephony` (Android SmsManager) |
| **Shake Detection** | `sensors_plus` (accelerometer) |
| **Audio Monitoring** | `flutter_sound` (background amplitude) |
| **Voice SOS** | `speech_to_text` (foreground) |
| **Disaster Feed** | GDACS RSS (UN/EU — zero API keys) |
| **Notifications** | `flutter_local_notifications` |

---

## 🚀 Getting Started

### Prerequisites
- Flutter SDK ≥ 3.19.0
- Android SDK 36+ (Android 15)
- Firebase project configured (see `firebase_options.dart`)
- Google Maps API key

### Setup
```bash
git clone https://github.com/krishty21/SafeRouteProject.git
cd SafeRouteProject
flutter pub get
flutter run
```

### Firebase Setup
```bash
# Deploy Firestore security rules
firebase deploy --only firestore:rules --project safe-route-6884f

# Deploy composite indexes
firebase deploy --only firestore:indexes --project safe-route-6884f
```

### Required Permissions (Android)
| Permission | Purpose |
|-----------|---------|
| `ACCESS_FINE_LOCATION` | GPS for routes & SOS |
| `ACCESS_BACKGROUND_LOCATION` | Background SOS location |
| `RECORD_AUDIO` | Voice SOS & audio monitoring |
| `SEND_SMS` | Direct emergency SMS |
| `CALL_PHONE` | Auto-call primary contact |
| `CAMERA` | Checkpoint photos |
| `FOREGROUND_SERVICE_DATA_SYNC` | Android 15+ background service |
| `POST_NOTIFICATIONS` | Android 13+ notifications |

---

## 📂 Project Structure
```
lib/
├── core/
│   ├── services/
│   │   ├── background_service_manager.dart   # Background shake + mic + disaster
│   │   └── notification_service.dart         # Local notifications
│   └── theme/                                # App colors & theme
├── features/
│   ├── auth/                                 # Firebase phone auth
│   ├── disaster/
│   │   ├── disaster_service.dart             # GDACS RSS + auto-SMS
│   │   └── disaster_model.dart               # Alert data model
│   ├── emergency/
│   │   ├── emergency_alert_service.dart      # Direct SMS + call + 15-min loop
│   │   ├── shake_detector_service.dart       # Foreground shake SOS
│   │   ├── voice_emergency_service.dart      # Voice keyword SOS
│   │   └── emergency_settings_screen.dart    # Contacts + toggles UI
│   └── home/
│       ├── home_screen.dart                  # Map + heat maps + directions
│       ├── directions_service.dart           # Step-level polyline routing
│       ├── safety_service.dart               # Firestore rating CRUD
│       └── safety_model.dart                 # Rating data model
├── router/                                   # go_router setup
└── main.dart                                 # App entry point
```

---

## 📄 License
This project is developed as a **Mobile Application Development Capstone Project**.
With MIT License
---

*SafeRoute — Making every journey safer, together.*
