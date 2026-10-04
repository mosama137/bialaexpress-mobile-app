# Android Play Release Review

Source review and fixes prepared October 4, 2026 for the four recommendations
reported by the user against Play release 9 / version 1.0.2. This review did not
access that release's AAB, Play diagnostics, or store account. It does not certify
that any recommendation has cleared. No version bump, signing, publication,
workflow dispatch, or backend change is included.

## Recommendation Status

| Recommendation | Source outcome | Remaining verification |
| --- | --- | --- |
| Android 15 edge-to-edge | Explicit Flutter edge-to-edge mode, shared system icon contrast, safe content insets, inset-safe checkout actions | Gesture/three-button navigation, cutouts, keyboard and native WebView on devices |
| Deprecated Window APIs | Removed app's explicit Dart status-bar color request; no app-owned native Window setter calls | Flutter 3.41.9 still contains deprecated compatibility paths; match Play's class/method report to the candidate artifact |
| Large screens and multi-window | Removed both Android portrait locks, explicitly allowed activity resizing, capped readable content, made key screens and actions scrollable | Physical rotation, split-screen, fold/unfold, unusual aspect ratios, larger text and retained drafts |
| AGP/R8/resources | Release minification and resource shrinking already enabled; existing uncommitted toolchain upgrade preserved | Full release plugin graph, R8 output, resource retention and runtime smoke checks |

## Display And Insets

- `lib/main.dart` selects `SystemUiMode.edgeToEdge` on Android. The portrait
  request is now iOS-only; iOS native orientation policy is unchanged.
- `android/app/src/main/AndroidManifest.xml` removes `screenOrientation` and
  explicitly sets `resizeableActivity="true"`; `adjustResize` is retained.
- `AppTheme.systemOverlayStyle` and `App`'s `AnnotatedRegion` request dark system
  icons for the light UI, including routes without an AppBar. Background color
  setters are not used by app Dart code, and contrast enforcement is not disabled.
- Native day/night themes now both match the light-only app. Version-qualified
  navigation background resources retain black behind white buttons on API
  24-25, white behind supported dark buttons on API 26-28, and transparent on
  API 29+. These are legacy theme defaults, not a way to override Android 15's
  enforced transparent bars. The launcher icon background is unchanged.
- `AppContent` consumes system insets once and caps content at 840 logical pixels,
  without clipping the page background to that width. `GradientScaffold` protects
  standalone customer pages; both tab shells and captain detail pages use it too.
  Shell bottom navigation owns its own bottom inset. No blanket app-wide SafeArea
  or fixed status/navigation-bar heights were added.
- Standalone notifications protect their content; the native WebView is inset-safe
  without a form-width cap. Scaffold remains responsible for keyboard resizing.

This is a Flutter application, not a native Compose/activity layout. Retaining
`FlutterActivity`, using Flutter's system-UI API, and handling its delivered
insets avoids two competing inset owners. No replacement activity, AndroidX
dependency override, edge-to-edge opt-out, or target-SDK downgrade was added.

The checked Flutter 3.41.9 Gradle extension supplies compile/target SDK **36** and
minimum SDK **24**. The app delegates these values to Flutter rather than pinning
SDK 35. Confirm the actual merged manifest in the release artifact. Android 16
large-screen orientation/resizing behavior therefore matters too.

## Adaptive Layouts

- `CheckoutLayout` keeps actions pinned when height permits; in short windows or
  with the keyboard open, the form and footer can scroll together. It preserves
  field elements, drafts, focus, validation and scroll offset across mode changes.
  It is shared by shipping, cart and item entry. Its breakpoint is adjusted for
  text scale; it does not impose an orientation lock.
- The captain dashboard header, availability and orders now share one scrollable
  area. Existing refresh behavior and assignment actions are unchanged. Order
  headers wrap instead of overflowing narrow viewports.
- Onboarding pages, shipping selection, maintenance recovery and empty cart/
  notification content can scroll. Onboarding preserves its bounded PageView and
  persistent controls; illustration size can shrink in short windows.
- Confirmation dialogs use scrollable text and independently wrapping actions.
  Section-card titles can wrap beside their icons.

This is a responsive single-column baseline, not a new tablet master/detail UI or
certification of every screen at every possible window size. Physical fold hinges,
very short windows, large-text data extremes, platform views and system overlays
still need device acceptance.

## Deprecated API Attribution

Pinned Flutter source still contains the following references:

- `engine/.../io/flutter/plugin/platform/PlatformPlugin.java`,
  `setSystemChromeSystemUIOverlayStyle`: `setStatusBarColor`,
  `setNavigationBarColor`, and `setNavigationBarDividerColor`, alongside
  `WindowInsetsControllerCompat` for icon appearance.
- `engine/.../io/flutter/embedding/android/FlutterActivity.java`,
  `configureStatusBarForFullscreenFlutterExperience`: a status-bar color setter
  below API 35 and legacy system-UI flags.

Removing a Dart color argument does not remove these methods from the packaged
embedding. AGP upgrades do not replace Flutter. Adding AndroidX edge-to-edge calls
also does not remove Flutter's references. Do not promise a warning-free binary
or suppress warnings with blanket R8 rules. Obtain Play's exact call-site report,
inspect the candidate AAB, and evaluate a supported Flutter/plugin fix against
those identified classes before any additional dependency upgrade.

On API 24-34, FlutterActivity's existing translucent status-bar background remains
when no Dart color override is supplied. A gray strip over the light background
is a known legacy visual difference, not evidence that controls overlap. The app
does not reintroduce a deprecated runtime setter solely to erase it. Device
acceptance must check this appearance along with system icon legibility.

## Build And Shrinking

The worktree already contained the AGP **9.0.1**, Gradle **9.1.0**, Kotlin
**2.3.20** upgrade and related README notes before this task; those changes are
preserved. Even the previous AGP 8.11.1 met the requested AGP >=8 requirement.
Java/Kotlin remain target 17. Release configuration already has:

```kotlin
isMinifyEnabled = true
isShrinkResources = true
getDefaultProguardFile("proguard-android-optimize.txt")
```

AGP 9 enables optimized resource shrinking by default. Existing
`android.builtInKotlin=false` / `android.newDsl=false` Flutter compatibility flags
are not R8 disable switches. No arbitrary Gradle heap increase or package upgrade
was made as a supposed memory fix.

`android/app/proguard-rules.pro` retains broad Flutter/Firebase/notification rules.
They limit shrinking, but removing them without release-output verification risks
reflection/JNI/plugin failures. Narrowing them is deferred until a full release
build can demonstrate retained entry points and working integrations. The
dynamically named notification icon `ic_stat_notify` also has a static manifest
reference; verify it survives optimized shrinking. Check Firebase background
handling, local notifications, secure storage, preferences, WebView and JNI in
the minified release, not only a debug build.

## Verification

Verification uses an isolated source copy under `/tmp/opencode`, Flutter 3.41.9,
the existing locked packages resolved offline with `--enforce-lockfile`, and a
dummy test configuration. No production service calls or real orders are used.

Targeted files, run individually rather than as a full suite:

```bash
flutter test --no-pub test/core/widgets/checkout_layout_test.dart
flutter test --no-pub test/core/widgets/android_display_layout_test.dart
flutter test --no-pub test/address_autofill_test.dart
```

The first two cover breakpoint scroll/state preservation, safe-area geometry,
navigation insets, onboarding and captain dashboard resizing, and Arabic dialogs
at 2x text. The third adds actual shipping/cart portrait, landscape, keyboard and
tablet scenarios to the existing mocked address/route/tour coverage. Stale route
label expectations were aligned with the existing hyphenated source label;
no shipping route-label or payload change was made.

Final targeted results: **5/5** checkout-layout tests, **8/8** display-layout tests,
and **18/18** address/checkout tests passed. Targeted Dart analysis of every changed
Dart source/test file reported no issues; `git diff --check` passed. These are
mocked/widget checks, not native rendering, store acceptance, or production E2E.

An Android SDK/emulator is unavailable on this host. No Android build, native
resource compilation, merged-manifest inspection, R8 output inspection, signed
AAB, Play upload, or device test has been performed for this patch.

## Release Acceptance

1. Build the full release AAB on the supported Android builder, using the locked
   Flutter/dependency toolchain and approved private signing/configuration.
2. Inspect its merged manifest/SDK values and dependency graph. Check R8 mapping,
   resources, plugin registration and notification icon retention.
3. Test Android 15/16 plus older API 24-28 and 29-34 devices/emulators. Cover both
   navigation modes, light/dark device settings, cutouts, keyboard opening/closing,
   landscape, tablets, split-screen and fold/unfold. Check dialogs, notifications,
   WebView, onboarding, shipping/cart and captain workflows with approved test data.
4. Choose an approved next version/build code greater than uploaded release 9;
   source `pubspec.yaml` and CI overrides are separate from Play's uploaded values.
5. Only after approval, upload the exact candidate and compare Play's new analysis
   with release 9. Attribute any remaining deprecated calls before deciding on a
   Flutter/plugin upgrade. These steps are release gates, not completed checks.
