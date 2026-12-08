import UserNotifications

/// Downloads and attaches FCM rich-notification images on iOS (`mutable-content: 1`).
/// Uses pure `URLSession` + `UNNotificationAttachment` (no extra CocoaPods target needed).
class NotificationService: UNNotificationServiceExtension {
  private var contentHandler: ((UNNotificationContent) -> Void)?
  private var bestAttemptContent: UNMutableNotificationContent?
  private var downloadTask: URLSessionDownloadTask?

  override func didReceive(
    _ request: UNNotificationRequest,
    withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
  ) {
    self.contentHandler = contentHandler
    guard let bestAttemptContent = (request.content.mutableCopy() as? UNMutableNotificationContent) else {
      contentHandler(request.content)
      return
    }
    self.bestAttemptContent = bestAttemptContent

    guard let imageUrl = Self.extractImageUrl(from: bestAttemptContent.userInfo) else {
      contentHandler(bestAttemptContent)
      return
    }

    let task = URLSession.shared.downloadTask(with: imageUrl) { [weak self] localUrl, response, error in
      defer {
        if let self = self, let handler = self.contentHandler, let content = self.bestAttemptContent {
          self.contentHandler = nil
          handler(content)
        }
      }
      guard error == nil, let localUrl = localUrl else { return }

      let ext = Self.fileExtension(for: response, url: imageUrl)
      let tempFile = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension(ext)

      do {
        try FileManager.default.moveItem(at: localUrl, to: tempFile)
        let attachment = try UNNotificationAttachment(identifier: "image", url: tempFile, options: nil)
        bestAttemptContent.attachments = [attachment]
      } catch {
        try? FileManager.default.removeItem(at: tempFile)
      }
    }
    self.downloadTask = task
    task.resume()
  }

  override func serviceExtensionTimeWillExpire() {
    downloadTask?.cancel()
    if let contentHandler = contentHandler, let bestAttemptContent = bestAttemptContent {
      self.contentHandler = nil
      contentHandler(bestAttemptContent)
    }
  }

  private static func extractImageUrl(from userInfo: [AnyHashable: Any]) -> URL? {
    var raw: String?
    if let fcmOptions = userInfo["fcm_options"] as? [AnyHashable: Any],
       let fcmImage = fcmOptions["image"] as? String {
      raw = fcmImage
    } else if let direct = userInfo["imageUrl"] as? String {
      raw = direct
    }
    guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
          let url = URL(string: trimmed),
          let scheme = url.scheme?.lowercased(),
          scheme == "https" || scheme == "http" else {
      return nil
    }
    return url
  }

  private static func fileExtension(for response: URLResponse?, url: URL) -> String {
    if let mime = response?.mimeType?.lowercased() {
      if mime.contains("png") { return "png" }
      if mime.contains("gif") { return "gif" }
      if mime.contains("jpeg") || mime.contains("jpg") { return "jpg" }
    }
    let pathExt = url.pathExtension.lowercased()
    if ["jpg", "jpeg", "png", "gif"].contains(pathExt) {
      return pathExt
    }
    return "jpg"
  }
}
