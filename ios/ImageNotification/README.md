# iOS ImageNotification Extension Wiring

`NotificationService.swift` and `Info.plist` are ready to display rich push notification images on iOS (matching the API's JPEG image output and `mutable-content: 1` APNs payload).

Because `.github/workflows/release-ios.yml` uses **manual code signing** (`CODE_SIGN_STYLE = Manual` with `ios/ExportOptions.plist`), the `ImageNotification` target has **not** yet been added to `Runner.xcodeproj/project.pbxproj` so existing CI iOS releases keep signing cleanly until the Apple Developer signing assets exist.

## One-time Apple Developer & CI setup to activate

1. **Apple Developer Portal:**
   - Register App ID: `com.express.biala.ImageNotification` (Team `7CGZ2343AA`).
   - Create an App Store Distribution Provisioning Profile for `com.express.biala.ImageNotification` (e.g. named `Biala ImageNotification`) using the same Apple Distribution certificate.
2. **GitHub Actions Secrets (`mobile-app` environment):**
   - Add secret `IOS_IMAGE_NOTIFICATION_PROVISION_PROFILE_BASE64` with the base64-encoded `.mobileprovision`.
3. **Wire target & export profile:**
   - Add the `ImageNotification` App Extension target to `ios/Runner.xcodeproj` (Bundle ID `com.express.biala.ImageNotification`, Deployment Target `15.0`, Swift `5.0`, embedding into `Runner`, using `ios/ImageNotification/NotificationService.swift` and `ios/ImageNotification/Info.plist`).
   - Add `<key>com.express.biala.ImageNotification</key><string>Biala ImageNotification</string>` to `ios/ExportOptions.plist`.
   - Install the second provisioning profile in `.github/workflows/release-ios.yml`.
