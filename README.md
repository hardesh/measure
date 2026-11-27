<p align="center">
  <img src="docs/icon.png" width="96" alt="Measure app icon">
</p>

<h1 align="center">Measure</h1>

<p align="center">
  Measure angles and distances with your phone: a spirit level, a camera
  protractor, and AR measuring in the real world.<br>
  Built with Flutter for Android and iOS.
</p>

<p align="center">
  <img src="docs/level.png" width="280" alt="Level screen showing the bubble at 1 degree from flat">
</p>

## Features

### Level
- **Flat:** lay the phone on a surface and a bubble shows how far it is from level, in degrees.
- **Edge:** hold the phone's edge against a wall, shelf or frame to read its angle against horizontal or vertical.
- **Reference:** tap to zero against the current surface and measure relative to it. Tap again to clear.
- Turns green and vibrates once when level.

### Protractor
- Live camera view. Tap three points (the end of one line, the corner, the end of the other line) to read the angle and its reflex angle.
- Drag points to adjust them. **Freeze** holds the image so you can line points up steadily.

### AR
- Aim the crosshair at real-world points and tap **+** to place them. Uses ARKit on iPhone/iPad and ARCore on Android.
- Measures the angle at the corner in 3D, so it's correct even when you aren't facing the corner head-on.
- Shows the length of each line, including a live preview to the crosshair while you place the next point.
- Undo and reset, plus hints when tracking struggles (too dark, moving too fast, not enough detail).

### Battery
The motion sensor, camera and AR session run only while the app is on screen. They stop as soon as it's minimised or the phone locks, and restart when you come back. The Level screen redraws only when its reading changes.

## Requirements

| | Level | Protractor | AR |
|---|---|---|---|
| Android 7.0+ (API 24) | ✓ | ✓ | Phones that [support ARCore](https://developers.google.com/ar/devices) |
| iOS 15+ | ✓ | ✓ | ARKit devices (iPhone 6s or newer) |

The iOS Simulator has no motion sensor or AR, so use a real device.

## Install on Android

[**Download Measure.apk**](https://github.com/hardesh/measure/releases/latest/download/Measure.apk) from the [latest release](https://github.com/hardesh/measure/releases/latest), or build it yourself (below). Then open it on your phone:

1. Allow installs from the app you opened it with (Files, Chrome, etc.) when Android asks.
2. If Play Protect warns about an unknown developer, choose **More details → Install anyway**.
3. The AR tab may ask you to install **Google Play Services for AR** the first time.

## Build from source

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel). For Android you also need the Android SDK and JDK 17 or newer; for iOS you need Xcode.

```bash
git clone https://github.com/hardesh/measure.git
cd measure
flutter pub get
```

Run on a connected phone:

```bash
flutter run --release
```

Build an Android APK to share:

```bash
flutter build apk --release
# → build/app/outputs/flutter-apk/app-release.apk
```

Run the checks:

```bash
flutter analyze
flutter test
```

> **Release signing:** release builds are currently signed with Flutter's debug key. That's fine for sharing an APK directly, but a Play Store release needs your own upload key and an application ID other than `com.example.measure_app`. See [Build and release an Android app](https://docs.flutter.dev/deployment/android).

## How it works

| Path | What it does |
|---|---|
| `lib/main.dart` | App shell and the floating tab bar. Only the visible tab is built, so the camera and AR are released when you switch away. |
| `lib/theme.dart` | Colours and shared widgets: glass chips, buttons, the angle readout. |
| `lib/angle_math.dart` | 2D/3D angle maths, tilt from the gravity vector, length formatting. Covered by unit tests. |
| `lib/level_page.dart` | Level, from the accelerometer (`sensors_plus`). |
| `lib/protractor_page.dart` | Camera protractor (`camera`). |
| `lib/ar_angle_page.dart` | AR screen and controls; the iOS side uses `arkit_plugin`. |
| `lib/arcore_angle_view.dart` | Android AR screen. Projects the 3D points onto the screen and draws lines, labels and the angle. |
| `android/.../ArCoreView.kt` | Native ARCore view. Draws the camera feed with OpenGL and reports, every frame, the world point under the crosshair and the camera matrices. |
| `tool/render_icon_test.dart` | Draws the app icon. |

### Regenerate the app icon

```bash
flutter test tool/render_icon_test.dart
dart run flutter_launcher_icons
```

## Accuracy

The angles come from your phone's sensors, so they're estimates, not certified measurements. The level is typically good to within a degree or so; you can calibrate against a known surface with **tap to set reference**. AR lengths and angles depend on lighting and surface texture, and are usually within a centimetre or two at arm's length. Don't use this app where an error could cause harm.

## License

Copyright 2026 Harshal Deshpande

Licensed under the [Apache License, Version 2.0](LICENSE). You may not use this project except in compliance with the License. Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.
