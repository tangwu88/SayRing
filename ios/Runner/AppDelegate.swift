import CryptoKit
import AVFoundation
import Darwin
import Flutter
import Photos
import StoreKit
import UIKit
import UserNotifications
@_implementationOnly import AlipaySDK
@_implementationOnly import WechatOpenSDK
#if canImport(VeepooBleSDK) && !targetEnvironment(simulator)
import VeepooBleSDK
#endif

#if canImport(YCProductSDK) && !targetEnvironment(simulator)
import CoreBluetooth
import YCProductSDK
#endif

struct WearableRecordTimezone {
  static func offset(at observedAt: Date, timeZone: TimeZone = .current) -> String {
    let minutes = timeZone.secondsFromGMT(for: observedAt) / 60
    let absoluteMinutes = abs(minutes)
    let sign = minutes < 0 ? "-" : "+"
    return String(format: "%@%02d:%02d", sign, absoluteMinutes / 60, absoluteMinutes % 60)
  }
}

struct GalleryImagePayload: Equatable {
  static let maximumByteCount = 50 * 1024 * 1024

  let data: Data
  let fileName: String
  let mimeType: String

  init?(arguments: [String: Any]?) {
    guard let arguments else { return nil }
    let imageData: Data?
    if let typedData = arguments["bytes"] as? FlutterStandardTypedData {
      imageData = typedData.data
    } else {
      imageData = arguments["bytes"] as? Data
    }
    guard let imageData,
      !imageData.isEmpty,
      imageData.count <= Self.maximumByteCount
    else {
      return nil
    }

    let mimeType = (arguments["mimeType"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased() ?? "image/jpeg"
    let allowedExtensions: Set<String>
    let preferredExtension: String
    switch mimeType {
    case "image/jpeg":
      allowedExtensions = ["jpg", "jpeg"]
      preferredExtension = "jpg"
    case "image/png":
      allowedExtensions = ["png"]
      preferredExtension = "png"
    case "image/heic", "image/heif":
      allowedExtensions = ["heic", "heif"]
      preferredExtension = "heic"
    default:
      return nil
    }

    let rawName = (arguments["fileName"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let lastPathComponent = (rawName as NSString).lastPathComponent
    let currentExtension = (lastPathComponent as NSString).pathExtension.lowercased()
    let baseName = (lastPathComponent as NSString).deletingPathExtension
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let safeBaseName = baseName.isEmpty ? "saidian-camera" : baseName
    let fileName = allowedExtensions.contains(currentExtension)
      ? lastPathComponent
      : "\(safeBaseName).\(preferredExtension)"

    self.data = imageData
    self.fileName = fileName
    self.mimeType = mimeType
  }
}

enum WearableBatteryChargeState: String, Equatable {
  case normal
  case charging
  case lowPressureDeprecated = "low_pressure_deprecated"
  case fullUnreliable = "full_unreliable"
  case unknown

  init(rawValueFromSDK value: Int) {
    self =
      switch value {
      case 0: .normal
      case 1: .charging
      case 2: .lowPressureDeprecated
      case 3: .fullUnreliable
      default: .unknown
      }
  }
}

struct WearableBatterySnapshot: Equatable {
  let value: Int
  let scale: Int
  let isPercent: Bool
  let low: Bool?
  let chargeState: WearableBatteryChargeState
  let updatedAt: Date

  init?(
    isPercent: Bool,
    low: Bool,
    chargeStateRawValue: Int,
    value: Int,
    updatedAt: Date
  ) {
    let scale = isPercent ? 100 : 4
    guard (0...scale).contains(value) else { return nil }
    self.value = value
    self.scale = scale
    self.isPercent = isPercent
    self.low = low
    self.chargeState = WearableBatteryChargeState(rawValueFromSDK: chargeStateRawValue)
    self.updatedAt = updatedAt
  }

  var percent: Int? { isPercent ? value : nil }

  var payload: [String: Any] {
    [
      "value": value,
      "scale": scale,
      "isPercent": isPercent,
      "low": low.map { $0 as Any } ?? NSNull(),
      "chargeState": chargeState.rawValue,
      "updatedAt": Self.isoFormatter.string(from: updatedAt),
    ]
  }

  private static let isoFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()
}

enum WearableEcgMeasurementState: Int, Equatable {
  case start = 0
  case testing = 1
  case notLead = 2
  case deviceBusy = 3
  case over = 4
  case failure = 5
  case complete = 6
  case noFunction = 7

  var isTerminal: Bool {
    switch self {
    case .deviceBusy, .over, .failure, .complete, .noFunction:
      true
    case .start, .testing, .notLead:
      false
    }
  }
}

struct WearableEcgWaveformConversion {
  let samples: [NSNumber]
  let sourceCount: Int

  var rawVersion: Int { samples.isEmpty ? 1 : 2 }
}

enum WearableEcgWaveformMapper {
  static func convert(
    signals: [Any]?,
    from startIndex: Int = 0,
    converter: (Double) -> Double
  ) -> WearableEcgWaveformConversion {
    guard let signals, !signals.isEmpty else {
      return WearableEcgWaveformConversion(samples: [], sourceCount: 0)
    }
    let safeStart = min(max(startIndex, 0), signals.count)
    var hasConvertedSignal = false
    let samples = signals.dropFirst(safeStart).compactMap(number).map { value -> NSNumber in
      if value.int64Value == Int64(Int32.max) { return value }
      let converted = converter(value.doubleValue)
      if converted.isFinite, abs(converted) > 0.000_001 {
        hasConvertedSignal = true
      }
      return NSNumber(value: converted.isFinite ? converted : 0)
    }
    guard samples.count > 1, hasConvertedSignal else {
      return WearableEcgWaveformConversion(samples: [], sourceCount: signals.count)
    }
    return WearableEcgWaveformConversion(samples: samples, sourceCount: signals.count)
  }

  private static func number(_ value: Any) -> NSNumber? {
    if let number = value as? NSNumber { return number }
    if let string = value as? String, let number = Double(string) {
      return NSNumber(value: number)
    }
    return nil
  }
}

enum WearableBatteryRefreshDecision: Equatable {
  case skip
  case deferUntilIdle
  case start(generation: UInt)
}

struct WearableBatteryRefreshGate {
  // Flutter drops stale charge confirmation after 60 s and polls every 15 s.
  static let freshnessInterval: TimeInterval = 30

  private(set) var generation: UInt = 0
  private(set) var isInFlight = false

  mutating func reset() {
    generation &+= 1
    isInFlight = false
  }

  mutating func request(
    now: Date,
    lastUpdatedAt: Date?,
    force: Bool,
    isBlocked: Bool
  ) -> WearableBatteryRefreshDecision {
    if isInFlight { return .skip }
    if !force,
      let lastUpdatedAt,
      now >= lastUpdatedAt,
      now.timeIntervalSince(lastUpdatedAt) <= Self.freshnessInterval
    {
      return .skip
    }
    if isBlocked { return .deferUntilIdle }
    isInFlight = true
    generation &+= 1
    return .start(generation: generation)
  }

  mutating func complete(generation expectedGeneration: UInt) -> Bool {
    guard isInFlight, generation == expectedGeneration else { return false }
    isInFlight = false
    return true
  }
}

struct WearableExplicitDisconnectGate {
  private(set) var generation: UInt = 0
  private(set) var activeGeneration: UInt?

  var isInFlight: Bool { activeGeneration != nil }

  mutating func begin() -> UInt? {
    guard activeGeneration == nil else { return nil }
    generation &+= 1
    activeGeneration = generation
    return generation
  }

  mutating func complete(generation expectedGeneration: UInt) -> Bool {
    guard activeGeneration == expectedGeneration else { return false }
    activeGeneration = nil
    return true
  }

  mutating func reset() {
    generation &+= 1
    activeGeneration = nil
  }
}

struct WearableWatchFaceTransferGate {
  private(set) var generation: UInt = 0
  private(set) var activeGeneration: UInt?

  var isInFlight: Bool { activeGeneration != nil }

  mutating func begin() -> UInt? {
    guard activeGeneration == nil else { return nil }
    generation &+= 1
    activeGeneration = generation
    return generation
  }

  mutating func complete(generation expectedGeneration: UInt) -> Bool {
    guard activeGeneration == expectedGeneration else { return false }
    activeGeneration = nil
    return true
  }

  mutating func reset() {
    generation &+= 1
    activeGeneration = nil
  }
}

struct WearableHealthSyncRequest: Equatable {
  let generation: UInt
  let routeID: String
}

struct WearableHealthSyncGate {
  private(set) var generation: UInt = 0
  private(set) var active: WearableHealthSyncRequest?

  var isInFlight: Bool { active != nil }

  mutating func begin(routeID: String) -> WearableHealthSyncRequest? {
    guard active == nil else { return nil }
    let normalized = routeID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalized.isEmpty else { return nil }
    generation &+= 1
    let request = WearableHealthSyncRequest(generation: generation, routeID: normalized)
    active = request
    return request
  }

  func accepts(_ request: WearableHealthSyncRequest, currentRouteID: String?) -> Bool {
    guard active == request,
      let currentRouteID = currentRouteID?.trimmingCharacters(in: .whitespacesAndNewlines)
    else { return false }
    return request.routeID.caseInsensitiveCompare(currentRouteID) == .orderedSame
  }

  mutating func complete(_ request: WearableHealthSyncRequest) -> Bool {
    guard active == request else { return false }
    active = nil
    return true
  }

  mutating func reset() {
    generation &+= 1
    active = nil
  }
}

enum VeepooSleepHistory {
  static func usesPreciseStorage(sleepType: Int) -> Bool {
    // VPPeripheralModel documents both 1 and 3 as precise sleep.
    sleepType == 1 || sleepType == 3
  }

  static func preciseSummary(
    sleepMinutes: String?,
    deepMinutes: String?,
    lightMinutes: String?,
    remMinutes: String?,
    awakeMinutes: String?
  ) -> [String: NSNumber]? {
    guard let sleep = minutes(sleepMinutes) else { return nil }
    let hours = sleep / 60
    guard hours >= 0.01 else { return nil }
    var values = ["value": NSNumber(value: hours)]
    for (key, input) in [
      ("deepHours", deepMinutes),
      ("lightHours", lightMinutes),
      ("remHours", remMinutes),
    ] {
      if let duration = minutes(input) {
        values[key] = NSNumber(value: duration / 60)
      }
    }
    if let awake = minutes(awakeMinutes) {
      values["awakeMinutes"] = NSNumber(value: awake)
    }
    return values
  }

  private static func minutes(_ input: String?) -> Double? {
    guard let text = input?.trimmingCharacters(in: .whitespacesAndNewlines),
          let value = Double(text), value.isFinite, (0...1440).contains(value)
    else { return nil }
    return value
  }
}

struct WearableDeviceSessionIdentity: Equatable {
  let routeID: String
  let generation: UInt
}

struct WearableDeviceRequestToken: Equatable {
  let session: WearableDeviceSessionIdentity
  let generation: UInt
}

struct WearableDeviceSessionGate {
  private(set) var sessionGeneration: UInt = 0
  private(set) var requestGeneration: UInt = 0
  private(set) var routeID: String?

  var currentSession: WearableDeviceSessionIdentity? {
    guard let routeID else { return nil }
    return WearableDeviceSessionIdentity(routeID: routeID, generation: sessionGeneration)
  }

  mutating func beginSession(routeID: String) {
    let normalized = routeID.trimmingCharacters(in: .whitespacesAndNewlines)
    sessionGeneration &+= 1
    requestGeneration &+= 1
    self.routeID = normalized.isEmpty ? nil : normalized
  }

  mutating func endSession() {
    sessionGeneration &+= 1
    requestGeneration &+= 1
    routeID = nil
  }

  mutating func beginRequest() -> WearableDeviceRequestToken? {
    guard let session = currentSession else { return nil }
    requestGeneration &+= 1
    return WearableDeviceRequestToken(session: session, generation: requestGeneration)
  }

  func accepts(_ session: WearableDeviceSessionIdentity) -> Bool {
    guard let currentSession else { return false }
    return currentSession == session
  }

  func accepts(_ token: WearableDeviceRequestToken) -> Bool {
    accepts(token.session) && token.generation == requestGeneration
  }
}

struct WearableNativeWatchFaceCatalogToken: Equatable {
  let session: WearableDeviceSessionIdentity
  let generation: UInt
}

/// Keeps native SDK catalogue models scoped to the exact connected watch.
/// The adapter owns the SDK objects; this gate owns only their stable IDs so
/// it remains unit-testable without loading the vendor framework.
struct WearableNativeWatchFaceCatalogGate {
  private(set) var generation: UInt = 0
  private(set) var session: WearableDeviceSessionIdentity?
  private(set) var catalogIDs: Set<String> = []
  private var activeRequest: WearableNativeWatchFaceCatalogToken?

  mutating func begin(
    session: WearableDeviceSessionIdentity
  ) -> WearableNativeWatchFaceCatalogToken {
    generation &+= 1
    let token = WearableNativeWatchFaceCatalogToken(
      session: session,
      generation: generation
    )
    activeRequest = token
    return token
  }

  func accepts(_ token: WearableNativeWatchFaceCatalogToken) -> Bool {
    activeRequest == token
  }

  mutating func commit(
    _ token: WearableNativeWatchFaceCatalogToken,
    catalogIDs: Set<String>
  ) -> Bool {
    guard accepts(token) else { return false }
    activeRequest = nil
    session = token.session
    self.catalogIDs = catalogIDs
    return true
  }

  mutating func cancel(_ token: WearableNativeWatchFaceCatalogToken) -> Bool {
    guard accepts(token) else { return false }
    activeRequest = nil
    return true
  }

  func owns(
    catalogID: String,
    session expectedSession: WearableDeviceSessionIdentity
  ) -> Bool {
    session == expectedSession && catalogIDs.contains(catalogID)
  }

  mutating func reset() {
    generation &+= 1
    activeRequest = nil
    session = nil
    catalogIDs.removeAll()
  }
}

enum WearableNativeWatchFaceCatalogPayload {
  static func make(
    name: String,
    fileURL: String,
    previewURL: String,
    crc: Int,
    binProtocol: Int,
    dialShape: Int
  ) -> [String: Any]? {
    let normalizedFileURL = fileURL.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedPreviewURL = previewURL.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let file = URL(string: normalizedFileURL),
      file.scheme != nil,
      let preview = URL(string: normalizedPreviewURL),
      preview.scheme != nil,
      crc >= 0,
      binProtocol > 0,
      dialShape > 0
    else {
      return nil
    }
    let canonical = [
      normalizedFileURL,
      normalizedPreviewURL,
      String(crc),
      String(binProtocol),
      String(dialShape),
    ].joined(separator: "\n")
    let identifier = SHA256.hash(data: Data(canonical.utf8))
      .map { String(format: "%02x", $0) }
      .joined()
    return [
      "id": identifier,
      "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
      "fileUrl": normalizedFileURL,
      "previewUrl": normalizedPreviewURL,
      "crc": crc,
      "binProtocol": binProtocol,
      "dialShape": dialShape,
    ]
  }
}

enum WearableMarketDialVerification {
  static func confirmsChangedImage(previousImageID: Int, refreshedImageID: Int) -> Bool {
    refreshedImageID > 0 && refreshedImageID != previousImageID
  }

  static func normalizedResourceName(_ value: String) -> String {
    let decoded = value.removingPercentEncoding ?? value
    let component = (decoded as NSString).lastPathComponent
    return ((component as NSString).deletingPathExtension)
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
  }

  static func confirmsResource(expected: String, current: String) -> Bool {
    let expectedName = normalizedResourceName(expected)
    return !expectedName.isEmpty && expectedName == normalizedResourceName(current)
  }
}

enum WearableTransferProgress {
  static func normalized(_ rawValue: Double) -> Double {
    rawValue > 1 ? rawValue / 100 : rawValue
  }

  static func isComplete(_ rawValue: Double) -> Bool {
    normalized(rawValue) >= 1
  }
}

enum WearableWatchFaceProfilePayload {
  static func make(
    deviceID: String,
    deviceLabel: String,
    provider: String,
    defaultSlotCount: Int,
    marketSlotCount: Int,
    photoSlotCount: Int,
    deviceNumber: Int,
    deviceTestVersion: String,
    deviceVersion: String,
    dialShape: Int,
    binProtocol: Int,
    maxLength: Int,
    screenWidth: Int,
    screenHeight: Int
  ) -> [String: Any]? {
    let normalizedDeviceID = deviceID.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedDeviceLabel = deviceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedProvider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedTestVersion = deviceTestVersion.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedDeviceVersion = deviceVersion.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalizedDeviceID.isEmpty,
      !normalizedDeviceLabel.isEmpty,
      !normalizedProvider.isEmpty,
      defaultSlotCount >= 0,
      marketSlotCount > 0,
      photoSlotCount >= 0,
      deviceNumber > 0,
      !normalizedTestVersion.isEmpty,
      dialShape > 0,
      binProtocol > 0,
      maxLength > 0,
      screenWidth > 0,
      screenHeight > 0
    else {
      return nil
    }

    let canonicalProfile = [
      "profileVersion=1",
      "provider=\(normalizedProvider)",
      "deviceId=\(normalizedDeviceID)",
      "deviceLabel=\(normalizedDeviceLabel)",
      "defaultSlotCount=\(defaultSlotCount)",
      "marketSlotCount=\(marketSlotCount)",
      "photoSlotCount=\(photoSlotCount)",
      "deviceNumber=\(deviceNumber)",
      "deviceTestVersion=\(normalizedTestVersion)",
      "deviceVersion=\(normalizedDeviceVersion)",
      "dialShape=\(dialShape)",
      "binProtocol=\(binProtocol)",
      "maxLength=\(maxLength)",
      "screenWidth=\(screenWidth)",
      "screenHeight=\(screenHeight)",
    ].joined(separator: "\n")
    let fingerprint = SHA256.hash(data: Data(canonicalProfile.utf8))
      .map { String(format: "%02x", $0) }
      .joined()

    return [
      "onlineMarketSupported": true,
      "profileVersion": 1,
      "profileFingerprint": fingerprint,
      "profileFingerprintAlgorithm": "sha256",
      "deviceId": normalizedDeviceID,
      "deviceLabel": normalizedDeviceLabel,
      "provider": normalizedProvider,
      "slotCount": marketSlotCount,
      "defaultSlotCount": defaultSlotCount,
      "photoSlotCount": photoSlotCount,
      "deviceNumber": deviceNumber,
      "firmware": normalizedTestVersion,
      "deviceTestVersion": normalizedTestVersion,
      "deviceVersion": normalizedDeviceVersion,
      "dialShape": dialShape,
      "binProtocol": binProtocol,
      "maxFileLength": maxLength,
      "maxLength": maxLength,
      "width": screenWidth,
      "height": screenHeight,
      "screenWidth": screenWidth,
      "screenHeight": screenHeight,
    ]
  }
}

struct IOSWechatPaymentRequest: Equatable {
  let appID: String
  let partnerID: String
  let prepayID: String
  let packageValue: String
  let nonceString: String
  let timestamp: UInt32
  let signature: String
}

enum IOSPaymentPayloadMapper {
  static func wechatRequest(_ values: [String: Any]) -> IOSWechatPaymentRequest? {
    guard
      let appID = string(values, keys: ["appId", "appID", "appid", "app_id"]),
      let partnerID = string(
        values,
        keys: ["partnerId", "partnerID", "partnerid", "partner_id", "mchId", "mch_id"]
      ),
      let prepayID = string(values, keys: ["prepayId", "prepayID", "prepayid", "prepay_id"]),
      let nonceString = string(
        values,
        keys: ["nonceStr", "nonceString", "noncestr", "nonce_str"]
      ),
      let timestampText = string(values, keys: ["timeStamp", "timestamp", "time_stamp"]),
      let timestamp = UInt32(timestampText),
      timestamp > 0,
      let signature = string(values, keys: ["sign", "paySign", "pay_sign", "signature"])
    else {
      return nil
    }
    return IOSWechatPaymentRequest(
      appID: appID,
      partnerID: partnerID,
      prepayID: prepayID,
      packageValue: string(values, keys: ["packageValue", "package", "package_value"])
        ?? "Sign=WXPay",
      nonceString: nonceString,
      timestamp: timestamp,
      signature: signature
    )
  }

  static func flutterDictionary(_ values: [AnyHashable: Any]?) -> [String: Any] {
    guard let values else { return [:] }
    return values.reduce(into: [String: Any]()) { result, entry in
      let key = String(describing: entry.key)
      switch entry.value {
      case let value as String: result[key] = value
      case let value as NSNumber: result[key] = value
      case let value as NSNull: result[key] = value
      default: result[key] = String(describing: entry.value)
      }
    }
  }

  private static func string(_ values: [String: Any], keys: [String]) -> String? {
    for key in keys {
      guard let value = values[key] else { continue }
      let normalized: String
      if let string = value as? String {
        normalized = string.trimmingCharacters(in: .whitespacesAndNewlines)
      } else if let number = value as? NSNumber {
        normalized = number.stringValue
      } else {
        normalized = ""
      }
      if !normalized.isEmpty { return normalized }
    }
    return nil
  }
}

@available(iOS 15.0, *)
private enum StoreKitBridgeError: LocalizedError {
  case invalidRequest
  case productUnavailable
  case unverifiedTransaction

  var code: String {
    switch self {
    case .invalidRequest:
      return "STOREKIT_INVALID_REQUEST"
    case .productUnavailable:
      return "STOREKIT_PRODUCT_UNAVAILABLE"
    case .unverifiedTransaction:
      return "STOREKIT_UNVERIFIED"
    }
  }

  var errorDescription: String? {
    switch self {
    case .invalidRequest:
      return "苹果购买信息不完整，请稍后重试"
    case .productUnavailable:
      return "当前购买方案暂时不可用，请刷新后重试"
    case .unverifiedTransaction:
      return "购买结果验证失败，请使用恢复购买重试"
    }
  }
}

@available(iOS 15.0, *)
@MainActor
private final class StoreKitPurchaseCoordinator {
  static let shared = StoreKitPurchaseCoordinator()

  private init() {}

  func purchase(
    productID: String,
    appAccountToken: String
  ) async throws -> [String: Any] {
    let normalizedProductID = productID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalizedProductID.isEmpty,
          let accountToken = UUID(uuidString: appAccountToken) else {
      throw StoreKitBridgeError.invalidRequest
    }
    let products = try await Product.products(for: [normalizedProductID])
    guard let product = products.first(where: { $0.id == normalizedProductID }) else {
      throw StoreKitBridgeError.productUnavailable
    }
    let outcome = try await product.purchase(options: [.appAccountToken(accountToken)])
    switch outcome {
    case .success(let verification):
      return try verifiedPayload(verification)
    case .userCancelled:
      return ["status": "cancelled"]
    case .pending:
      return ["status": "pending"]
    @unknown default:
      return ["status": "pending"]
    }
  }

  func restorePurchases() async throws -> [[String: Any]] {
    try await AppStore.sync()
    var transactions: [String: [String: Any]] = [:]

    for await verification in Transaction.unfinished {
      if let payload = try? verifiedPayload(verification),
         let transactionID = payload["transactionId"] as? String {
        transactions[transactionID] = payload
      }
    }
    for await verification in Transaction.currentEntitlements {
      if let payload = try? verifiedPayload(verification),
         let transactionID = payload["transactionId"] as? String {
        transactions[transactionID] = payload
      }
    }
    return Array(transactions.values)
  }

  func finish(transactionID: String) async -> Bool {
    let normalizedID = transactionID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalizedID.isEmpty else { return false }
    for await verification in Transaction.unfinished {
      guard case .verified(let transaction) = verification,
            String(transaction.id) == normalizedID else {
        continue
      }
      await transaction.finish()
      return true
    }
    return false
  }

  private func verifiedPayload(
    _ verification: VerificationResult<Transaction>
  ) throws -> [String: Any] {
    guard case .verified(let transaction) = verification else {
      throw StoreKitBridgeError.unverifiedTransaction
    }
    return [
      "status": "verified",
      "productId": transaction.productID,
      "transactionId": String(transaction.id),
      "appAccountToken": transaction.appAccountToken?.uuidString ?? "",
      "signedTransactionInfo": verification.jwsRepresentation,
    ]
  }
}

enum IOSWechatAuthOutcome: Equatable {
  case authorized(code: String, state: String)
  case cancelled(state: String)
  case failed(code: String)
}

/// A single-use, time-bounded authorization. Unrelated/late callbacks are ignored.
struct IOSWechatAuthState {
  private(set) var state: String?
  private var deadline = Date.distantPast

  mutating func begin(_ value: String, now: Date = Date()) -> Bool {
    guard state == nil,
      value.range(of: "^sd_[0-9]{13}_[A-Za-z0-9-]{16,64}$", options: .regularExpression) != nil
    else { return false }
    state = value
    deadline = now.addingTimeInterval(120)
    return true
  }

  mutating func cancel(_ value: String) -> Bool {
    guard state == value else { return false }
    state = nil
    return true
  }

  mutating func consume(
    state returnedState: String?, code: String?, errorCode: Int32, now: Date = Date()
  ) -> IOSWechatAuthOutcome? {
    guard let expected = state, returnedState == expected else { return nil }
    state = nil
    guard now <= deadline else { return .failed(code: "WECHAT_AUTH_TIMEOUT") }
    if errorCode == -2 { return .cancelled(state: expected) }
    if errorCode == -4 { return .failed(code: "WECHAT_AUTH_DENIED") }
    guard errorCode == 0, let code,
      !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, code.count <= 1024
    else { return .failed(code: "WECHAT_AUTH_INVALID") }
    return .authorized(code: code, state: expected)
  }
}

// This local channel does not enable APNs/JPush, device sampling or any
// physiological release grant. It accepts only the current owner's event IDs.
// 独立周期计划，不写戒指、不触发异常提醒通道。
private final class RingCycleNotificationBridge {
 static let prefix="sayring-cycle."
 private let defaults=UserDefaults.standard
 private let key="cn.saydian.ring.cycle-owner"
 private let openedKey="cn.saydian.ring.cycle-open"
 private var revision=0
 private let channel:FlutterMethodChannel
 private var owner:String?{defaults.string(forKey:key)}
 init(messenger:FlutterBinaryMessenger){
  channel=FlutterMethodChannel(name:"cn.saydian.ring/cycle",binaryMessenger:messenger)
  channel.setMethodCallHandler{[weak self]call,result in
   guard let self else{result(nil);return}
   let args=call.arguments as? [String:Any] ?? [:],center=UNUserNotificationCenter.current()
   switch call.method{
   case "owner":
    self.revision += 1
    let next=(args["owner"]as? String).flatMap{$0.range(of:"^[a-f0-9]{64}$",options:.regularExpression)==nil ? nil:$0}
    if next != self.owner{self.defaults.removeObject(forKey:self.openedKey)}
    self.defaults.set(next,forKey:self.key)
    // 系统查询异步返回时可能已经换号，旧清理不能删除新账号刚创建的计划。
    center.getPendingNotificationRequests{rs in
     DispatchQueue.main.async{
      guard self.owner == next else{return}
      center.removePendingNotificationRequests(withIdentifiers:rs.filter{$0.identifier.hasPrefix(Self.prefix) && $0.content.userInfo["cycle-owner"]as? String != next}.map(\.identifier))
     }
    }
    center.getDeliveredNotifications{rs in
     DispatchQueue.main.async{
      guard self.owner == next else{return}
      center.removeDeliveredNotifications(withIdentifiers:rs.filter{$0.request.identifier.hasPrefix(Self.prefix) && $0.request.content.userInfo["cycle-owner"]as? String != next}.map{$0.request.identifier})
     }
    }
    result(nil)
   case "schedule":
    guard let owner=args["owner"]as? String,owner==self.owner,let plans=args["plans"]as? [[String:Any]],plans.count<=40 else{result(false);return}
    self.revision += 1
    let revision=self.revision
    let schedule={
     center.getPendingNotificationRequests{rs in
      DispatchQueue.main.async{
       guard owner==self.owner,revision==self.revision else{result(false);return}
       center.removePendingNotificationRequests(withIdentifiers:rs.filter{$0.identifier.hasPrefix(Self.prefix+owner+".")}.map(\.identifier))
       var accepted=true
       let group=DispatchGroup()
       for p in plans{
        guard let id=p["id"]as? String,id.range(of:"^cycle-[a-f0-9]{64}$",options:.regularExpression) != nil,let date=p["date"]as? String,let hour=p["hour"]as? Int,let minute=p["minute"]as? Int,(0...23).contains(hour),(0...59).contains(minute) else{accepted=false;continue}
        let parts=date.split(separator:"-").compactMap{Int($0)}
        guard parts.count==3 else{accepted=false;continue}
        var components=DateComponents();components.year=parts[0];components.month=parts[1];components.day=parts[2];components.hour=hour;components.minute=minute
        guard let at=Calendar.current.date(from:components),at>Date() else{continue}
        let content=UNMutableNotificationContent();content.title=(args["locale"] as? String)?.hasPrefix("zh") == true ? "记录提醒" : "Tracking reminder";content.body=(args["locale"] as? String)?.hasPrefix("zh") == true ? "您有一条记录提醒，请打开查看。" : "You have a tracking reminder. Open the app to view it.";content.sound = .default;content.userInfo=["cycle-owner":owner,"cycle-plan":id]
        // 带代次的标识确保迟到add回调只撤销自己，不能误撤销后续同一天的新计划。
        let request=UNNotificationRequest(identifier:Self.prefix+owner+"."+String(revision)+"."+id,content:content,trigger:UNCalendarNotificationTrigger(dateMatching:components,repeats:false))
        group.enter();center.add(request){error in DispatchQueue.main.async{if error != nil{accepted=false};if owner != self.owner || revision != self.revision{center.removePendingNotificationRequests(withIdentifiers:[request.identifier]);accepted=false};group.leave()}}
       }
       group.notify(queue:.main){center.getNotificationSettings{settings in DispatchQueue.main.async{result(accepted && (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional))}}}
      }
     }
    }
    if args["request"]as? Bool == true{center.requestAuthorization(options:[.alert,.sound]){_,_ in schedule()}}else{schedule()}
   case "consumeOpen":
    let valid=self.defaults.string(forKey:self.openedKey)==self.owner && self.owner==args["owner"]as? String
    self.defaults.removeObject(forKey:self.openedKey);result(valid)
   default:result(FlutterMethodNotImplemented)
   }
  }
 }
 func owns(_ request:UNNotificationRequest)->Bool{request.identifier.hasPrefix(Self.prefix) && owner != nil && request.content.userInfo["cycle-owner"]as? String==owner}
 func opened(_ response:UNNotificationResponse){if owns(response.notification.request){defaults.set(owner,forKey:openedKey)}}
}

private final class RingHealthReminderNotificationBridge {
  static let prefix = "sayring.health."
  private let channel: FlutterMethodChannel
  private let defaults = UserDefaults.standard
  private let ownerKey = "cn.saydian.ring.health-reminders.owner.v1"
  private let openKey = "cn.saydian.ring.health-reminders.open.v1"
  private var owner: String? { defaults.string(forKey: ownerKey) }

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "cn.saydian.ring/health_reminders", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      let args = call.arguments as? [String: Any] ?? [:]
      let center = UNUserNotificationCenter.current()
      switch call.method {
      case "setOwner":
        let previous = self.owner
        let raw = args["owner"] as? String
        let next = raw?.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil ? nil : raw
        self.defaults.set(next, forKey: self.ownerKey)
        if previous != next {
          self.defaults.removeObject(forKey: self.openKey)
          if let previous {
            let prefix = Self.prefix + previous + "."
            center.getPendingNotificationRequests { requests in
              center.removePendingNotificationRequests(withIdentifiers: requests.map(\.identifier).filter { $0.hasPrefix(prefix) })
            }
            center.getDeliveredNotifications { notifications in
              center.removeDeliveredNotifications(withIdentifiers: notifications.map { $0.request.identifier }.filter { $0.hasPrefix(prefix) })
            }
          }
        }
        result(nil)
      case "permission", "requestPermission":
        if call.method == "requestPermission" {
          center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            self.permission(result)
          }
        } else { self.permission(result) }
      case "show":
        guard let owner = args["owner"] as? String, owner == self.owner,
              let event = args["eventId"] as? String,
              event.range(of: "^[A-Za-z0-9-]{1,100}$", options: .regularExpression) != nil
        else { result(false); return }
        center.getNotificationSettings { settings in
          DispatchQueue.main.async {
            guard owner == self.owner,
                  settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            else { result(false); return }
            let content = UNMutableNotificationContent()
            content.title = (args["locale"] as? String)?.hasPrefix("zh") == true ? "健康提醒" : "Health reminder"
            content.body = (args["locale"] as? String)?.hasPrefix("zh") == true ? "有一条健康提醒，请打开查看测量时间与详情。" : "You have a health reminder. Open the app for its time and details."
            content.sound = .default
            content.userInfo = ["reminder-owner": owner, "reminder-event": event]
            let id = Self.prefix + owner + "." + event
            let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
            center.add(request) { error in
              DispatchQueue.main.async {
                if owner != self.owner {
                  center.removePendingNotificationRequests(withIdentifiers: [id])
                  center.removeDeliveredNotifications(withIdentifiers: [id])
                  result(false)
                } else { result(error == nil) }
              }
            }
          }
        }
      case "cancel":
        if let owner = self.owner, let event = args["eventId"] as? String {
          let id = Self.prefix + owner + "." + event
          center.removePendingNotificationRequests(withIdentifiers: [id])
          center.removeDeliveredNotifications(withIdentifiers: [id])
        }
        result(nil)
      case "consumeOpen":
        let value = self.defaults.dictionary(forKey: self.openKey)
        self.defaults.removeObject(forKey: self.openKey)
        result(value?["owner"] as? String == self.owner ? value : nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func permission(_ result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let value: String
      let status = settings.authorizationStatus
      if #available(iOS 14.0, *), status == .ephemeral {
        value = "granted"
      } else {
        switch status {
        case .authorized, .provisional: value = "granted"
        case .denied: value = "denied"
        case .notDetermined: value = "notDetermined"
        default: value = "unavailable"
        }
      }
      DispatchQueue.main.async { result(value) }
    }
  }

  func owns(_ request: UNNotificationRequest) -> Bool {
    guard let owner, request.identifier.hasPrefix(Self.prefix + owner + ".") else { return false }
    return request.content.userInfo["reminder-owner"] as? String == owner
  }

  func opened(_ response: UNNotificationResponse) {
    guard owns(response.notification.request), let owner,
          let event = response.notification.request.content.userInfo["reminder-event"] as? String else { return }
    defaults.set(["owner": owner, "eventId": event], forKey: openKey)
  }
}

private final class RingHealthReminderSoundBridge: NSObject, AVAudioPlayerDelegate {
  private let channel: FlutterMethodChannel
  private let assetKey: String
  private var player: AVAudioPlayer?
  private var token: String?
  private var timeout: Timer?
  private var previousCategory: AVAudioSession.Category?
  private var previousMode: AVAudioSession.Mode?
  private var previousOptions: AVAudioSession.CategoryOptions?

  init(messenger: FlutterBinaryMessenger, assetKey: String) {
    channel = FlutterMethodChannel(name: "cn.saydian.ring/health_reminder_sound", binaryMessenger: messenger)
    self.assetKey = assetKey
    super.init()
    NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)), name: UIApplication.willResignActiveNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)), name: AVAudioSession.interruptionNotification, object: nil)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(false); return }
      let args = call.arguments as? [String: Any] ?? [:]
      let request = args["token"] as? String
      switch call.method {
      case "play":
        guard let request,
              request.range(of: "^reading-[0-9-]{1,80}$", options: .regularExpression) != nil else {
          result(false); return
        }
        result(self.play(request))
      case "stop":
        if request == self.token { self.stop() }
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func play(_ request: String) -> Bool {
    if token == request { return false }
    stop()
    guard UIApplication.shared.applicationState == .active,
          let url = Bundle.main.url(forResource: assetKey, withExtension: nil) else { return false }
    do {
      let session = AVAudioSession.sharedInstance()
      previousCategory = session.category
      previousMode = session.mode
      previousOptions = session.categoryOptions
      // Ambient follows the Ring/Silent switch and mixes with other audio.
      try session.setCategory(.ambient, mode: .default, options: [])
      try session.setActive(true)
      let current = try AVAudioPlayer(contentsOf: url)
      current.volume = 0.85
      current.numberOfLoops = 0
      current.delegate = self
      current.prepareToPlay()
      player = current
      token = request
      guard current.play() else { stop(); return false }
      timeout = Timer.scheduledTimer(withTimeInterval: 6, repeats: false) { [weak self] _ in
        if self?.token == request { self?.stop() }
      }
      return true
    } catch { stop(); return false }
  }

  @objc private func interrupted(_ notification: Notification) { stop() }

  private func stop() {
    token = nil
    timeout?.invalidate()
    timeout = nil
    player?.stop()
    player = nil
    let session = AVAudioSession.sharedInstance()
    if let category = previousCategory, let mode = previousMode,
       let options = previousOptions, session.category == .ambient {
      // Do not overwrite a category selected by another module in the meantime.
      if category == .ambient || category == .soloAmbient {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
      }
      try? session.setCategory(category, mode: mode, options: options)
    }
    previousCategory = nil
    previousMode = nil
    previousOptions = nil
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    if player === self.player { stop() }
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    if player === self.player { stop() }
  }

  deinit { NotificationCenter.default.removeObserver(self); stop() }
}

@main
@objc class AppDelegate: FlutterAppDelegate, WXApiDelegate {
  private var cycleNotifications: RingCycleNotificationBridge?
  private var healthReminderNotifications: RingHealthReminderNotificationBridge?
  private var healthReminderSound: RingHealthReminderSoundBridge?
  private(set) var flutterEngine: FlutterEngine?
  private let wearableStreamHandler = WearableStreamHandler()
  private var wearableAdapter: WearableAdapter?
  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private let urionTransport = UrionGattTransport()
  private var urionMethods: FlutterMethodChannel?
  private var urionEvents: FlutterEventChannel?
  #if !targetEnvironment(simulator)
  private var qringWearableBridge: QRingWearableBridge?
  private var coolwearWearableBridge: CoolWearWearableBridge?
  #endif
  private var paymentChannel: FlutterMethodChannel?
  private var authChannel: FlutterMethodChannel?
  private var wechatAuthState = IOSWechatAuthState()
  private var pendingWechatAuth: FlutterResult?
  private var wechatAuthTimeout: DispatchWorkItem?
  private var pendingAlipayResult: FlutterResult?
  private var alipayAttempt: UUID?
  private var storeKitChannel: FlutterMethodChannel?

  private static let wechatResultDefaultsKey = "cc.saidian.payment.wechat-result.v1"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    registerWechatIfConfigured()
    // Start the engine before UIScene creates FlutterViewController; this avoids
    // the iOS 26 ProMotion implicit-engine VSync startup race.
    let engine = FlutterEngine(name: "SayRingMain")
    guard engine.run() else { return false }
    flutterEngine = engine
    configureFlutterEngine(engine)
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    UNUserNotificationCenter.current().delegate = self
    return launched
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    wearableAdapter?.refreshDeviceDetailsIfNeeded()
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if notification.request.identifier.hasPrefix(RingCycleNotificationBridge.prefix) {
      if cycleNotifications?.owns(notification.request) == true { completionHandler([.alert, .sound]) } else { completionHandler([]) }
      return
    }
    if notification.request.identifier.hasPrefix(RingHealthReminderNotificationBridge.prefix) {
      guard healthReminderNotifications?.owns(notification.request) == true else {
        completionHandler([])
        return
      }
      if #available(iOS 14.0, *) {
        completionHandler([.banner, .sound])
      } else {
        completionHandler([.alert, .sound])
      }
    } else {
      super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.notification.request.identifier.hasPrefix(RingCycleNotificationBridge.prefix) {
      cycleNotifications?.opened(response); completionHandler(); return
    }
    if response.notification.request.identifier.hasPrefix(RingHealthReminderNotificationBridge.prefix) {
      healthReminderNotifications?.opened(response)
      completionHandler()
    } else {
      super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
    }
  }

  private func configureFlutterEngine(_ engine: FlutterEngine) {
    GeneratedPluginRegistrant.register(with: engine)
    guard let registrar = engine.registrar(forPlugin: "SaydianWearableBridge") else {
      return
    }
    healthReminderNotifications = RingHealthReminderNotificationBridge(messenger: registrar.messenger())
    cycleNotifications = RingCycleNotificationBridge(messenger: registrar.messenger())
    healthReminderSound = RingHealthReminderSoundBridge(
      messenger: registrar.messenger(),
      assetKey: registrar.lookupKey(forAsset: "assets/audio/health_reminder_alarm.wav")
    )
    FlutterMethodChannel(name: "cn.saydian.ring/diagnostics", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        guard call.method == "systemBuild" else { result(FlutterMethodNotImplemented); return }
        var size = 0
        guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0, size > 1, size <= 64 else {
          result(nil); return
        }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osversion", &bytes, &size, nil, 0) == 0, bytes.last == 0 else {
          result(nil); return
        }
        result(bytes.withUnsafeBufferPointer { pointer in String(cString: pointer.baseAddress!) })
      }

    let methods = FlutterMethodChannel(
      name: "cc.saidian/wearable_methods",
      binaryMessenger: registrar.messenger()
    )
    methods.setMethodCallHandler { [weak self] call, result in
      DispatchQueue.main.async {
        self?.handleWearableCall(call, result: result)
      }
    }
    methodChannel = methods

    let events = FlutterEventChannel(
      name: "cc.saidian/wearable_events",
      binaryMessenger: registrar.messenger()
    )
    events.setStreamHandler(wearableStreamHandler)
    eventChannel = events

    let urionMethods = FlutterMethodChannel(
      name: "cc.saidian/urion_methods", binaryMessenger: registrar.messenger()
    )
    urionMethods.setMethodCallHandler { [weak self] call, result in
      DispatchQueue.main.async {
        self?.urionTransport.handle(call, result: result)
      }
    }
    self.urionMethods = urionMethods
    let urionEvents = FlutterEventChannel(
      name: "cc.saidian/urion_events", binaryMessenger: registrar.messenger()
    )
    urionEvents.setStreamHandler(urionTransport)
    self.urionEvents = urionEvents


    #if !targetEnvironment(simulator)
    qringWearableBridge = QRingWearableBridge(messenger: registrar.messenger())
    coolwearWearableBridge = CoolWearWearableBridge(messenger: registrar.messenger())
    #endif

    let payments = FlutterMethodChannel(
      name: "cc.saidian/app_payments",
      binaryMessenger: registrar.messenger()
    )
    payments.setMethodCallHandler { [weak self] call, result in
      DispatchQueue.main.async {
        self?.handlePaymentCall(call, result: result)
      }
    }
    paymentChannel = payments

    let storeKit = FlutterMethodChannel(
      name: "cc.saidian/storekit",
      binaryMessenger: registrar.messenger()
    )
    storeKit.setMethodCallHandler { [weak self] call, result in
      self?.handleStoreKitCall(call, result: result)
    }
    storeKitChannel = storeKit

    let auth = FlutterMethodChannel(
      name: "cc.saidian/app_auth", binaryMessenger: registrar.messenger()
    )
    auth.setMethodCallHandler { [weak self] call, result in
      DispatchQueue.main.async {
        self?.handleAuthCall(call, result: result)
      }
    }
    authChannel = auth
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if handlePaymentOpenURL(url) { return true }
    return super.application(app, open: url, options: options)
  }

  override func application(
    _ application: UIApplication,
    continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    if handlePaymentUniversalLink(userActivity) { return true }
    return super.application(
      application,
      continue: userActivity,
      restorationHandler: restorationHandler
    )
  }

  func handlePaymentOpenURL(_ url: URL) -> Bool {
    if wechatIntegrationEnabled && WXApi.handleOpen(url, delegate: self) { return true }
    guard let attempt = alipayAttempt, !configuredAlipayScheme.isEmpty,
      url.scheme?.caseInsensitiveCompare(configuredAlipayScheme) == .orderedSame else {
      return false
    }
    AlipaySDK.defaultService().processOrder(
      withPaymentResult: url,
      standbyCallback: { [weak self] values in
        self?.completeAlipay(values, attempt: attempt)
      }
    )
    return true
  }

  func handlePaymentUniversalLink(_ userActivity: NSUserActivity) -> Bool {
    wechatIntegrationEnabled && WXApi.handleOpenUniversalLink(userActivity, delegate: self)
  }

  func onResp(_ response: BaseResp) {
    if let auth = response as? SendAuthResp {
      DispatchQueue.main.async { [weak self] in
        guard let self, let outcome = self.wechatAuthState.consume(
          state: auth.state, code: auth.code, errorCode: auth.errCode
        ) else { return }
        switch outcome {
        case .authorized(let code, let state):
          self.completeWechatAuth(["code": code, "state": state])
        case .cancelled(let state):
          self.completeWechatAuth(["cancelled": true, "state": state])
        case .failed(let code):
          self.completeWechatAuth(FlutterError(code: code, message: "微信登录未完成，请重试", details: nil))
        }
      }
      return
    }
    guard response is PayResp else { return }
    let payload: [String: Any] = [
      "code": String(response.errCode),
      "message": response.errStr ?? "",
      "completedAt": Int(Date().timeIntervalSince1970 * 1000),
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload) {
      UserDefaults.standard.set(data, forKey: Self.wechatResultDefaultsKey)
    }
  }

  private func handleAuthCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let values = call.arguments as? [String: Any]
    let state = values?["state"] as? String ?? ""
    let requestedAppID = (values?["appId"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if call.method == "cancelWechatAuthorization" {
      if wechatAuthState.cancel(state) {
        completeWechatAuth(["cancelled": true, "state": state])
      }
      result(nil)
      return
    }
    guard call.method == "authorizeWechat" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard wechatIntegrationEnabled else {
      result(FlutterError(code: "WECHAT_AUTH_DISABLED", message: "请使用手机号登录", details: nil))
      return
    }
    guard pendingWechatAuth == nil else {
      result(FlutterError(code: "WECHAT_AUTH_BUSY", message: "正在微信登录", details: nil))
      return
    }
    guard WXApi.isWXAppInstalled() else {
      result(FlutterError(code: "WECHAT_NOT_INSTALLED", message: "请先安装微信", details: nil))
      return
    }
    guard WXApi.isWXAppSupport() else {
      result(FlutterError(code: "WECHAT_UNSUPPORTED", message: "请更新微信后重试", details: nil))
      return
    }
    guard !configuredWechatAppID.isEmpty,
      requestedAppID.isEmpty || requestedAppID == configuredWechatAppID,
      let link = URL(string: configuredWechatUniversalLink),
      link.scheme == "https", link.host != nil, link.query == nil, link.fragment == nil,
      configuredWechatUniversalLink.hasSuffix("/"),
      WXApi.registerApp(configuredWechatAppID, universalLink: configuredWechatUniversalLink)
    else {
      result(FlutterError(code: "WECHAT_AUTH_CONFIG_MISSING", message: "微信登录暂不可用，请使用手机号登录", details: nil))
      return
    }
    guard wechatAuthState.begin(state) else {
      result(FlutterError(code: "WECHAT_AUTH_INVALID", message: "请重新发起微信登录", details: nil))
      return
    }
    pendingWechatAuth = result
    let timeout = DispatchWorkItem { [weak self] in
      guard let self, self.wechatAuthState.cancel(state) else { return }
      self.completeWechatAuth(FlutterError(code: "WECHAT_AUTH_TIMEOUT", message: "微信授权已超时，请重试", details: nil))
    }
    wechatAuthTimeout = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 120, execute: timeout)
    let request = SendAuthReq()
    request.scope = "snsapi_userinfo"
    request.state = state
    WXApi.send(request) { [weak self] accepted in
      DispatchQueue.main.async {
        guard !accepted, let self, self.wechatAuthState.cancel(state) else { return }
        self.completeWechatAuth(FlutterError(code: "WECHAT_AUTH_OPEN_FAILED", message: "无法打开微信，请重试", details: nil))
      }
    }
  }

  private func completeWechatAuth(_ value: Any?) {
    wechatAuthTimeout?.cancel()
    wechatAuthTimeout = nil
    let completion = pendingWechatAuth
    pendingWechatAuth = nil
    completion?(value)
  }

  private func handlePaymentCall(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    switch call.method {
    case "startWechatPay":
      startWechatPayment(call.arguments as? [String: Any], result: result)
    case "takeWechatPayResult":
      result(takeWechatPaymentResult())
    case "canStartShopPayment":
      guard call.arguments as? String == "alipay_app" else {
        result(false)
        return
      }
      let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
      let registered = types?.contains {
        ($0["CFBundleURLSchemes"] as? [String])?.contains(configuredAlipayScheme) == true
      } == true
      result(registered && !configuredAlipayScheme.isEmpty &&
        UIApplication.shared.canOpenURL(URL(string: "alipays://")!))
    case "startAlipay":
      let arguments = call.arguments as? [String: Any]
      startAlipayPayment(arguments?["orderInfo"] as? String, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startWechatPayment(
    _ arguments: [String: Any]?,
    result: @escaping FlutterResult
  ) {
    guard wechatIntegrationEnabled else {
      result(FlutterError(code: "WECHAT_PAY_DISABLED", message: "当前版本不提供微信支付", details: nil))
      return
    }
    guard let arguments,
      let requestValues = IOSPaymentPayloadMapper.wechatRequest(arguments)
    else {
      result(FlutterError(
        code: "WECHAT_PAY_CONFIG_INVALID",
        message: "微信支付信息不完整，请稍后重试",
        details: nil
      ))
      return
    }
    let configuredAppID = configuredWechatAppID
    let universalLink = configuredWechatUniversalLink
    guard !configuredAppID.isEmpty, !universalLink.isEmpty else {
      result(FlutterError(
        code: "WECHAT_IOS_CONFIG_MISSING",
        message: "微信支付暂时无法使用，请稍后再试",
        details: nil
      ))
      return
    }
    guard configuredAppID == requestValues.appID else {
      result(FlutterError(
        code: "WECHAT_APP_ID_MISMATCH",
        message: "微信支付暂时无法使用，请稍后再试",
        details: nil
      ))
      return
    }
    guard WXApi.registerApp(configuredAppID, universalLink: universalLink) else {
      result(FlutterError(
        code: "WECHAT_REGISTER_FAILED",
        message: "微信支付暂时无法使用，请稍后再试",
        details: nil
      ))
      return
    }
    guard WXApi.isWXAppInstalled() else {
      result(FlutterError(code: "WECHAT_NOT_INSTALLED", message: "请先安装微信后再支付", details: nil))
      return
    }
    guard WXApi.isWXAppSupport() else {
      result(FlutterError(
        code: "WECHAT_VERSION_UNSUPPORTED",
        message: "当前微信版本不支持 APP 支付，请升级微信",
        details: nil
      ))
      return
    }
    UserDefaults.standard.removeObject(forKey: Self.wechatResultDefaultsKey)
    let request = PayReq()
    request.partnerId = requestValues.partnerID
    request.prepayId = requestValues.prepayID
    request.package = requestValues.packageValue
    request.nonceStr = requestValues.nonceString
    request.timeStamp = requestValues.timestamp
    request.sign = requestValues.signature
    WXApi.send(request) { accepted in
      DispatchQueue.main.async {
        if accepted {
          result(true)
        } else {
          result(FlutterError(
            code: "WECHAT_PAY_SEND_FAILED",
            message: "无法调起微信支付，请稍后重试",
            details: nil
          ))
        }
      }
    }
  }

  private func takeWechatPaymentResult() -> [String: Any]? {
    let defaults = UserDefaults.standard
    guard let data = defaults.data(forKey: Self.wechatResultDefaultsKey),
      let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else {
      return nil
    }
    defaults.removeObject(forKey: Self.wechatResultDefaultsKey)
    return value
  }

  private func startAlipayPayment(
    _ rawOrder: String?,
    result: @escaping FlutterResult
  ) {
    let order = rawOrder?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !order.isEmpty else {
      result(FlutterError(
        code: "ALIPAY_CONFIG_INVALID",
        message: "支付宝支付信息不完整，请稍后重试",
        details: nil
      ))
      return
    }
    guard !configuredAlipayScheme.isEmpty else {
      result(FlutterError(
        code: "ALIPAY_IOS_CONFIG_MISSING",
        message: "支付宝支付暂时无法使用，请稍后再试",
        details: nil
      ))
      return
    }
    guard pendingAlipayResult == nil else {
      result(FlutterError(code: "ALIPAY_BUSY", message: "已有支付宝支付正在处理中", details: nil))
      return
    }
    let attempt = UUID()
    alipayAttempt = attempt
    pendingAlipayResult = result
    // A missing callback must eventually release the bridge. Only a server
    // order read can confirm payment, including after an interrupted return.
    DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self] in
      self?.completeAlipay(nil, attempt: attempt)
    }
    AlipaySDK.defaultService().payOrder(
      order,
      fromScheme: configuredAlipayScheme,
      callback: { [weak self] values in
        self?.completeAlipay(values, attempt: attempt)
      }
    )
  }

  private func completeAlipay(_ values: [AnyHashable: Any]?, attempt: UUID) {
    DispatchQueue.main.async { [weak self] in
      guard let self, self.alipayAttempt == attempt,
        let pending = self.pendingAlipayResult else { return }
      self.alipayAttempt = nil
      self.pendingAlipayResult = nil
      pending(IOSPaymentPayloadMapper.flutterDictionary(values))
    }
  }

  private func registerWechatIfConfigured() {
    guard wechatIntegrationEnabled,
      !configuredWechatAppID.isEmpty,
      !configuredWechatUniversalLink.isEmpty else { return }
    _ = WXApi.registerApp(
      configuredWechatAppID,
      universalLink: configuredWechatUniversalLink
    )
  }

  private var wechatIntegrationEnabled: Bool {
    (Bundle.main.object(forInfoDictionaryKey: "SaidianWechatEnabled") as? Bool) == true
  }

  private var configuredWechatAppID: String {
    configuredInfoValue("SaidianWechatAppId", rejecting: "unconfigured")
  }

  private var configuredWechatUniversalLink: String {
    configuredInfoValue("SaidianWechatUniversalLink", rejecting: "unconfigured")
  }

  private var configuredAlipayScheme: String {
    configuredInfoValue("SaidianAlipayUrlScheme", rejecting: "unconfigured")
  }

  private func configuredInfoValue(_ key: String, rejecting marker: String) -> String {
    let value = (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if value.isEmpty || value.contains("$(") || value.lowercased().contains(marker) {
      return ""
    }
    return value
  }

  private func handleStoreKitCall(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    guard #available(iOS 15.0, *) else {
      result(
        FlutterError(
          code: "STOREKIT_NOT_AVAILABLE",
          message: "当前系统版本暂不支持苹果购买",
          details: nil
        ))
      return
    }
    let arguments = call.arguments as? [String: Any]
    Task { @MainActor in
      do {
        switch call.method {
        case "purchase":
          let payload = try await StoreKitPurchaseCoordinator.shared.purchase(
            productID: arguments?["productId"] as? String ?? "",
            appAccountToken: arguments?["appAccountToken"] as? String ?? ""
          )
          result(payload)
        case "restorePurchases":
          result(try await StoreKitPurchaseCoordinator.shared.restorePurchases())
        case "finish":
          let finished = await StoreKitPurchaseCoordinator.shared.finish(
            transactionID: arguments?["transactionId"] as? String ?? ""
          )
          result(finished)
        default:
          result(FlutterMethodNotImplemented)
        }
      } catch let error as StoreKitBridgeError {
        result(FlutterError(code: error.code, message: error.errorDescription, details: nil))
      } catch {
        result(
          FlutterError(
            code: "STOREKIT_FAILED",
            message: "苹果购买暂时无法完成，请稍后重试",
            details: nil
          ))
      }
    }
  }

  private func handleWearableCall(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    let policyArguments = call.arguments as? [String: Any] ?? [:]
    if call.method == "configureReadOnlyHealthMetrics" {
      if SRConfigureReadOnlyHealthLease(policyArguments) {
        result(nil)
      } else {
        result(FlutterError(code: "INVALID_HEALTH_POLICY", message: "健康数据配置无效", details: nil))
      }
      return
    }
    if call.method == "readW8Monitoring" || call.method == "writeW8Monitoring" {
      #if canImport(YCProductSDK) && !targetEnvironment(simulator)
      guard let target = policyArguments["expectedDeviceId"] as? String,
            let identifier = UUID(uuidString: target), let peripheral = YCProduct.shared.currentPeripheral,
            peripheral.identifier == identifier, peripheral.state == .connected else {
        result(FlutterError(code: "NOT_CONNECTED", message: "请先连接手表", details: nil))
        return
      }
      func current() -> Bool {
        YCProduct.shared.currentPeripheral === peripheral && peripheral.state == .connected
      }
      if call.method == "readW8Monitoring" {
        YCProduct.queryDeviceUserConfiguration(peripheral) { state, response in
          DispatchQueue.main.async {
            guard current() else {
              result(FlutterError(code: "NOT_CONNECTED", message: "设备连接已变化", details: nil)); return
            }
            if state == .unsupported { result(nil); return }
            guard state == .succeed, let configuration = response as? YCProductUserConfiguration,
                  [0, 1].contains(configuration.heartMonitoringModel) else {
              result(FlutterError(code: "AUTO_MEASURE_READ_FAILED", message: "未读取到手表监测设置", details: nil)); return
            }
            result(["enabled": configuration.heartMonitoringModel == 1, "minutes": configuration.monitoringInterval])
          }
        }
      } else {
        guard let enabled = policyArguments["enabled"] as? Bool,
              let minutes = policyArguments["minutes"] as? Int, (1...60).contains(minutes) else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "请先读取手表监测间隔", details: nil)); return
        }
        YCProduct.setDeviceHealthMonitoringMode(peripheral, isEnable: enabled, interval: UInt8(minutes)) { state, _ in
          DispatchQueue.main.async {
            if current() && state == .succeed { result(nil) } else {
              result(FlutterError(code: "AUTO_MEASURE_WRITE_FAILED", message: "手表未确认设置", details: nil))
            }
          }
        }
      }
      #else
      result(FlutterMethodNotImplemented)
      #endif
      return
    }
    if call.method == "getYuchengEcgSampleRate" {
      #if canImport(YCProductSDK) && !targetEnvironment(simulator)
      if let target = policyArguments["expectedDeviceId"] as? String,
         let identifier = UUID(uuidString: target),
         let peripheral = YCProduct.shared.currentPeripheral,
         peripheral.identifier == identifier, peripheral.state == .connected {
        YCProduct.querySampleRate(peripheral, dataType: .ecg) { state, response in
          DispatchQueue.main.async {
            guard state == .succeed,
                  YCProduct.shared.currentPeripheral?.identifier == identifier,
                  peripheral.state == .connected else { result(nil); return }
            let metadata = response as? [String: Any]
            let type = metadata?["type"] as? Int
            guard type == nil || type == Int(YCQuerySampleRateType.ecg.rawValue) else {
              result(nil)
              return
            }
            let value = metadata?["sampleRate"] ?? metadata?["samplingRate"] ?? response
            let hz = (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init)
            guard let hz, hz.isFinite, hz.rounded() == hz else { result(nil); return }
            // This exact encoding also occurs on W8 devices using the Android SDK.
            let normalized = type == Int(YCQuerySampleRateType.ecg.rawValue) && hz == 25000 ? 250 : hz
            result((50...1000).contains(normalized) ? Int(normalized) : nil)
          }
        }
        return
      }
      #endif
      result(nil)
      return
    }
    if call.method == "setW9Measurement" {
      #if canImport(VeepooBleSDK) && !targetEnvironment(simulator)
      if let adapter = wearableAdapter as? VeepooWearableAdapter,
         let metric = policyArguments["metric"] as? String,
         let routeID = policyArguments["expectedDeviceId"] as? String,
         let identifier = policyArguments["measurementId"] as? Int, identifier > 0,
         let start = policyArguments["start"] as? Bool {
        adapter.setW9Measurement(metric, routeID: routeID, id: identifier, start: start, result: result)
        return
      }
      #endif
      result(FlutterError(code: "FEATURE_UNAVAILABLE", message: "请连接手表后再测量", details: nil))
      return
    }
    guard SRActivitySleepCommandAllowed(call.method, policyArguments) else {
      result(FlutterError(code: "FEATURE_UNAVAILABLE", message: "此功能暂未开放", details: nil))
      return
    }
    let completion = result
    let result: FlutterResult = { value in
      completion(SRActivitySleepResult(call.method, value))
    }
    if call.method == "saveGalleryImage" {
      saveGalleryImage(call.arguments as? [String: Any], result: result)
      return
    }
    // Open Veepoo on W9 discovery. Launch and passive calls must not claim an SDK-cached watch.
    if wearableAdapter == nil && call.method == "scanDevices" {
      #if canImport(VeepooBleSDK) && !targetEnvironment(simulator)
      wearableAdapter = VeepooWearableAdapter(events: wearableStreamHandler)
      #else
      wearableAdapter = UnconfiguredWearableAdapter()
      #endif
    }
    if wearableAdapter == nil && ["stopScan", "getDeviceDetails", "disconnect"].contains(call.method) {
      result(nil)
      return
    }
    guard let adapter = wearableAdapter else {
      result(FlutterError(code: "SDK_NOT_CONFIGURED", message: "设备连接服务暂时无法使用", details: nil))
      return
    }
    #if canImport(VeepooBleSDK) && !targetEnvironment(simulator)
    let veepoo = adapter as? VeepooWearableAdapter
    let startingHistoryScope = veepoo?.w9HealthScope
    let historyResult: FlutterResult = { [weak veepoo] value in
      if let scope = startingHistoryScope, scope == veepoo?.w9HealthScope {
        completion(SRW9HealthResult(
          call.method, value, scope.routeID, scope.model, scope.historyMetrics, scope.manualMetrics
        ))
      } else {
        result(value)
      }
    }
    #else
    let historyResult = result
    #endif
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "scanDevices":
      adapter.scanDevices(result)
    case "stopScan":
      adapter.stopScan(result)
    case "connect":
      adapter.connect(
        arguments?["deviceId"] as? String ?? "",
        profile: arguments?["profile"] as? [String: Any] ?? [:],
        result: result
      )
    case "disconnect":
      adapter.disconnect(result)
    case "getDeviceDetails":
      adapter.getDeviceDetails(result)
    case "getWatchFaceProfile":
      adapter.getWatchFaceProfile(result)
    case "getNativeWatchFaceCatalog":
      adapter.getNativeWatchFaceCatalog(result)
    case "downloadNativeWatchFace":
      adapter.downloadNativeWatchFace(
        arguments?["catalogId"] as? String ?? "",
        result: result
      )
    case "getCapabilities":
      historyResult(adapter.capabilities())
    case "syncHealthData":
      adapter.syncHealthData(cursor: arguments?["cursor"] as? String, result: historyResult)
    case "startMeasurement":
      adapter.startMeasurement(arguments?["metric"] as? String ?? "", result: result)
    case "stopMeasurement":
      adapter.stopMeasurement(arguments?["metric"] as? String ?? "", result: result)
    case "startSport":
      adapter.startSport(arguments?["mode"] as? String ?? "", result: result)
    case "stopSport":
      adapter.stopSport(result)
    case "readSportRecords":
      adapter.readSportRecords(result)
    case "readAutoMeasureSettings":
      adapter.readAutoMeasureSettings(result)
    case "readAutoMeasureIntervals":
      adapter.readAutoMeasureIntervals(result)
    case "setAutoMeasureSetting":
      adapter.setAutoMeasureSetting(
        arguments?["type"] as? String ?? "",
        enabled: arguments?["enabled"] as? Bool ?? false,
        result: result
      )
    case "readHeartRateWarning":
      adapter.readHeartRateWarning(result)
    case "setHeartRateWarning":
      adapter.setHeartRateWarning(arguments?["value"] as? Int ?? 120, result: result)
    case "readDeviceFeature":
      adapter.readDeviceFeature(arguments?["feature"] as? String ?? "", result: result)
    case "writeDeviceFeature":
      adapter.writeDeviceFeature(
        arguments?["feature"] as? String ?? "",
        values: arguments?["values"] as? [String: Any] ?? [:],
        result: result
      )
    case "triggerDeviceAction":
      adapter.triggerDeviceAction(
        arguments?["feature"] as? String ?? "",
        enabled: arguments?["enabled"] as? Bool ?? true,
        result: result
      )
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func saveGalleryImage(
    _ arguments: [String: Any]?,
    result: @escaping FlutterResult
  ) {
    guard let payload = GalleryImagePayload(arguments: arguments) else {
      result(
        FlutterError(
          code: "PHOTO_ARGUMENT_INVALID",
          message: "照片数据无效，请重新拍摄",
          details: nil
        ))
      return
    }

    let save: () -> Void = {
      PHPhotoLibrary.shared().performChanges {
        let request = PHAssetCreationRequest.forAsset()
        let options = PHAssetResourceCreationOptions()
        options.originalFilename = payload.fileName
        request.addResource(with: .photo, data: payload.data, options: options)
      } completionHandler: { saved, error in
        DispatchQueue.main.async {
          if saved {
            result(["saved": true, "fileName": payload.fileName])
          } else {
            result(
              FlutterError(
                code: "PHOTO_SAVE_FAILED",
                message: "照片保存失败，请检查相册空间后重试",
                details: error?.localizedDescription
              ))
          }
        }
      }
    }

    let handleAuthorization: (PHAuthorizationStatus) -> Void = { status in
      if status == .authorized {
        save()
        return
      }
      if #available(iOS 14, *), status == .limited {
        save()
        return
      }
      result(
        FlutterError(
          code: "PHOTO_PERMISSION_DENIED",
          message: "请在系统设置中允许Say Ring添加照片后重试",
          details: nil
        ))
    }

    let status: PHAuthorizationStatus
    if #available(iOS 14, *) {
      status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
    } else {
      status = PHPhotoLibrary.authorizationStatus()
    }
    if status == .notDetermined {
      if #available(iOS 14, *) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
          DispatchQueue.main.async { handleAuthorization(newStatus) }
        }
      } else {
        PHPhotoLibrary.requestAuthorization { newStatus in
          DispatchQueue.main.async { handleAuthorization(newStatus) }
        }
      }
      return
    }
    handleAuthorization(status)
  }
}

private protocol WearableAdapter: AnyObject {
  func scanDevices(_ result: @escaping FlutterResult)
  func stopScan(_ result: @escaping FlutterResult)
  func connect(
    _ deviceID: String,
    profile: [String: Any],
    result: @escaping FlutterResult
  )
  func disconnect(_ result: @escaping FlutterResult)
  func getDeviceDetails(_ result: @escaping FlutterResult)
  func refreshDeviceDetailsIfNeeded()
  func getWatchFaceProfile(_ result: @escaping FlutterResult)
  func getNativeWatchFaceCatalog(_ result: @escaping FlutterResult)
  func downloadNativeWatchFace(_ catalogID: String, result: @escaping FlutterResult)
  func capabilities() -> [String: Any]
  func syncHealthData(cursor: String?, result: @escaping FlutterResult)
  func startMeasurement(_ metric: String, result: @escaping FlutterResult)
  func stopMeasurement(_ metric: String, result: @escaping FlutterResult)
  func startSport(_ mode: String, result: @escaping FlutterResult)
  func stopSport(_ result: @escaping FlutterResult)
  func readSportRecords(_ result: @escaping FlutterResult)
  func readAutoMeasureSettings(_ result: @escaping FlutterResult)
  func readAutoMeasureIntervals(_ result: @escaping FlutterResult)
  func setAutoMeasureSetting(_ type: String, enabled: Bool, result: @escaping FlutterResult)
  func readHeartRateWarning(_ result: @escaping FlutterResult)
  func setHeartRateWarning(_ value: Int, result: @escaping FlutterResult)
  func readDeviceFeature(_ feature: String, result: @escaping FlutterResult)
  func writeDeviceFeature(
    _ feature: String,
    values: [String: Any],
    result: @escaping FlutterResult
  )
  func triggerDeviceAction(
    _ feature: String,
    enabled: Bool,
    result: @escaping FlutterResult
  )
}

private final class UnconfiguredWearableAdapter: WearableAdapter {
  private func missing(_ result: @escaping FlutterResult) {
    result(FlutterError(code: "SDK_NOT_CONFIGURED", message: "设备连接服务暂时无法使用", details: nil))
  }

  func scanDevices(_ result: @escaping FlutterResult) { missing(result) }
  func stopScan(_ result: @escaping FlutterResult) { result(nil) }
  func connect(
    _ deviceID: String,
    profile: [String: Any],
    result: @escaping FlutterResult
  ) { missing(result) }
  func disconnect(_ result: @escaping FlutterResult) { missing(result) }
  func getDeviceDetails(_ result: @escaping FlutterResult) { missing(result) }
  func refreshDeviceDetailsIfNeeded() {}
  func getWatchFaceProfile(_ result: @escaping FlutterResult) { missing(result) }
  func getNativeWatchFaceCatalog(_ result: @escaping FlutterResult) { missing(result) }
  func downloadNativeWatchFace(_ catalogID: String, result: @escaping FlutterResult) {
    missing(result)
  }
  func capabilities() -> [String: Any] { ["resolved": false] }
  func syncHealthData(cursor: String?, result: @escaping FlutterResult) { missing(result) }
  func startMeasurement(_ metric: String, result: @escaping FlutterResult) { missing(result) }
  func stopMeasurement(_ metric: String, result: @escaping FlutterResult) { missing(result) }
  func startSport(_ mode: String, result: @escaping FlutterResult) { missing(result) }
  func stopSport(_ result: @escaping FlutterResult) { missing(result) }
  func readSportRecords(_ result: @escaping FlutterResult) { missing(result) }
  func readAutoMeasureSettings(_ result: @escaping FlutterResult) { missing(result) }
  func readAutoMeasureIntervals(_ result: @escaping FlutterResult) { missing(result) }
  func setAutoMeasureSetting(_ type: String, enabled: Bool, result: @escaping FlutterResult) {
    missing(result)
  }
  func readHeartRateWarning(_ result: @escaping FlutterResult) { missing(result) }
  func setHeartRateWarning(_ value: Int, result: @escaping FlutterResult) { missing(result) }
  func readDeviceFeature(_ feature: String, result: @escaping FlutterResult) { missing(result) }
  func writeDeviceFeature(
    _ feature: String,
    values: [String: Any],
    result: @escaping FlutterResult
  ) { missing(result) }
  func triggerDeviceAction(
    _ feature: String,
    enabled: Bool,
    result: @escaping FlutterResult
  ) { missing(result) }
}

private struct W9HealthScope: Equatable {
  let routeID: String
  let model: String
  let connectionAttempt: UInt
  let historyMetrics: [String]
  let manualMetrics: [String]
  let usesGlanceForBloodPressure: Bool
}

private struct W9Measurement: Equatable {
  let scope: W9HealthScope
  let metric: String
  let id: Int
}

#if canImport(VeepooBleSDK) && !targetEnvironment(simulator)
// Vendor completions may arrive after a timeout or after connecting another watch.
private final class VeepooMonitoringRequest {
  private var reply: FlutterResult?
  private let isCurrent: () -> Bool

  init(reply: @escaping FlutterResult, isCurrent: @escaping () -> Bool) {
    self.reply = reply
    self.isCurrent = isCurrent
    DispatchQueue.main.asyncAfter(deadline: .now() + 18) { [self] in
      if active { finish(FlutterError(code: "AUTO_MEASURE_READ_TIMEOUT", message: "设备设置未确认，请重新读取", details: nil)) }
    }
  }

  var active: Bool {
    guard reply != nil else { return false }
    if isCurrent() { return true }
    finish(FlutterError(code: "NOT_CONNECTED", message: "设备连接已变化，请重新读取", details: nil))
    return false
  }

  func finish(_ value: Any?) {
    let completion = reply
    reply = nil
    completion?(value)
  }
}

private final class VeepooWearableAdapter: WearableAdapter {
  private struct DeferredDeviceOperation {
    let execute: () -> Void
    let cancel: () -> Void
  }

  private let manager = VPBleCentralManage.sharedBleManager()!
  private weak var events: WearableStreamHandler?
  private var scanned: [String: VPPeripheralModel] = [:]
  private var connected: VPPeripheralModel?
  private var connectionAttempt: UInt = 0
  private var connectedRouteID: String?
  private var scanResult: FlutterResult?
  private var scanStartWorkItem: DispatchWorkItem?
  private var scanTimeout: DispatchWorkItem?
  private var userScanInProgress = false
  private var connectResult: FlutterResult?
  private var userProfile: [String: Any] = [:]
  private enum MonitoringSwitch {
    case schedule(VPAutoMonitTestModel)
    case basic(VPSettingBaseFunctionSwitchType)
  }
  private var monitoringSwitches: [String: MonitoringSwitch] = [:]
  private var monitoringGeneration: UInt = 0
  private var activeSportMode: String?
  private var cameraRemoteActive = false
  private var screenBrightModel: VPDeviceBrightModel?
  private var screenDurationModel: VPScreenDurationModel?
  private var screenRaiseHandModel: VPDeviceRaiseHandModel?
  private var worldClockModels: [VPWorldClockModel] = []
  private var weatherConfigModel: VPWeatherConfigModel?
  private var photoDialModel: VPPhotoDialModel?
  private var marketDialModel: VPDeviceMarketDialModel?
  private var marketDialModelSession: WearableDeviceSessionIdentity?
  private var nativeMarketDialModels: [String: VPServerMarketDialModel] = [:]
  private var nativeMarketDialDeviceModel: VPDeviceMarketDialModel?
  private var nativeMarketDialCatalogGate = WearableNativeWatchFaceCatalogGate()
  private var nativeMarketDialDownloadGate = WearableWatchFaceTransferGate()
  private var nativeMarketDialDownloadTimeout: DispatchWorkItem?
  private var watchFaceSessionGate = WearableDeviceSessionGate()
  private var batterySnapshot: WearableBatterySnapshot?
  private var batteryRefreshGate = WearableBatteryRefreshGate()
  private var batteryTimeout: DispatchWorkItem?
  private var scheduledBatteryRefresh: DispatchWorkItem?
  private var deferredUntilBatteryIdle: DeferredDeviceOperation?
  private var healthSyncGate = WearableHealthSyncGate()
  private var healthSyncTimeout: DispatchWorkItem?
  private var healthSyncResult: FlutterResult?
  private var explicitDisconnectGate = WearableExplicitDisconnectGate()
  private var explicitDisconnectGeneration: UInt?
  private var explicitDisconnectResult: FlutterResult?
  private var explicitDisconnectTimeout: DispatchWorkItem?
  private var deviceSessionReady = false
  private var activeW9Measurement: W9Measurement?
  private var activeMeasurementMetric: String? {
    didSet {
      if activeMeasurementMetric == nil { activeW9Measurement = nil }
    }
  }
  private var ecgLiveSignalCount = 0
  private var watchFaceTransferGate = WearableWatchFaceTransferGate()
  private var phoneCallState: [String: Any] = [
    "connectionStatus": "unknown",
    "paired": false,
    "enabled": false,
    "audioEnabled": false,
  ]

  private static let batteryReadTimeout: TimeInterval = 8

  init(events: WearableStreamHandler) {
    self.events = events
    manager.isLogEnable = false
    // The SDK defaults to -85 dBm. W9-family watches with a slow/weak
    // advertisement can otherwise disappear from the discovery list even
    // while they are still connectable at close range.
    manager.rrisLimit = -100
    manager.manufacturerIDFilter = false
    manager.automaticConnection = false
    manager.is24HourFormat = true
    manager.peripheralManage.vpbtConnectStateChangeBlock = { [weak self] state, btOpen, mediaOpen in
      guard let self else { return }
      let status: String = switch state {
      case .connected: "connected"
      case .advertising: "broadcasting"
      default: "disconnected"
      }
      self.phoneCallState = [
        "connectionStatus": status,
        "paired": state == .connected,
        "enabled": btOpen,
        "audioEnabled": mediaOpen,
      ]
      self.emit("phoneCallState", self.phoneCallState)
    }
    manager.vpBleConnectStateChangeBlock = { [weak self] state in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        if state == .connectStateTimeout || state == .confirmStateTimeout {
          self.failConnect("CONNECT_FAILED", "设备连接失败或超时")
        } else if state == .connectStateVerifyPasswordFailure {
          self.failConnect("PASSWORD_FAILED", "设备密码校验失败")
        } else if state == .connectStateConnect {
          self.emit("state", ["value": "authenticating"])
        } else if state == .connectStateVerifyPasswordSuccess {
          guard !self.explicitDisconnectGate.isInFlight,
                self.connectResult != nil,
                let expected = self.connectedRouteID,
                let device = self.manager.peripheralModel,
                Self.routeIdentifier(device) == expected else {
            // Ignore duplicate callbacks for the already verified target. Never send
            // the member profile to an unsolicited or previously cached peripheral.
            if !self.deviceSessionReady || self.manager.peripheralModel.map(Self.routeIdentifier) != self.connectedRouteID {
              self.manager.veepooSDKDisconnectDevice()
            }
            return
          }
          self.connected = device
          self.ensureWatchFaceSession(routeID: expected)
          self.deviceSessionReady = false
          self.synchronizePersonalInformation()
        } else if state == .connectStateDisConnect {
          if let generation = self.explicitDisconnectGeneration {
            self.completeExplicitDisconnect(generation: generation)
            return
          }
          if self.userScanInProgress {
            self.deviceSessionReady = false
            self.resetBatterySession(cancelDeferredOperation: true)
            self.cancelHealthSync(
              code: "HEALTH_SYNC_CANCELLED",
              message: "戒指连接已断开，数据同步已取消"
            )
            self.activeMeasurementMetric = nil
            self.ecgLiveSignalCount = 0
            self.watchFaceTransferGate.reset()
            self.connected = nil
            self.connectedRouteID = nil
            self.resetWatchFaceSession()
            self.manager.peripheralManage.deviceTestOffStoreECGDidFinishBlock = nil
            return
          }
          self.deviceSessionReady = false
          self.resetBatterySession(cancelDeferredOperation: true)
          self.cancelHealthSync(
            code: "HEALTH_SYNC_CANCELLED",
            message: "戒指连接已断开，数据同步已取消"
          )
          self.activeMeasurementMetric = nil
          self.ecgLiveSignalCount = 0
          self.watchFaceTransferGate.reset()
          self.connected = nil
          self.resetWatchFaceSession()
          self.manager.peripheralManage.deviceTestOffStoreECGDidFinishBlock = nil
          self.emit("disconnected", [:])
        }
      }
    }
  }

  func scanDevices(_ result: @escaping FlutterResult) {
    if scanResult != nil {
      result(FlutterError(code: "SCAN_IN_PROGRESS", message: "正在扫描设备", details: nil))
      return
    }
    // A user-initiated scan owns connection selection. Leaving the SDK's
    // background reconnect enabled can silently reclaim the just-disconnected
    // watch, making it disappear from the scan while Flutter shows no device.
    manager.automaticConnection = false
    scanned.removeAll()
    scanResult = result
    userScanInProgress = true
    emit("state", ["value": "scanning"])
    manager.veepooSDKStopScanDevice()
    // A killed app or an older build may leave the SDK holding a hidden GATT
    // session. Release it before scanning so the watch resumes advertising.
    manager.veepooSDKDisconnectDevice()
    scanStartWorkItem?.cancel()
    let start = DispatchWorkItem { [weak self] in
      guard let self, self.scanResult != nil, self.userScanInProgress else {
        return
      }
      self.scanStartWorkItem = nil
      self.manager.veepooSDKStartScanDeviceAndReceiveScanningDevice { [weak self] model in
        guard let self,
          self.scanResult != nil,
          self.userScanInProgress,
          let model
        else { return }
        let routeID = Self.routeIdentifier(model)
        guard !routeID.isEmpty, Self.isW9(model.deviceName) else { return }
        self.scanned[routeID] = model
      }
      self.scanTimeout?.cancel()
      let timeout = DispatchWorkItem { [weak self] in
        self?.finishScan()
      }
      self.scanTimeout = timeout
      // Match the Android HBand scan window. Some W9-family firmware
      // advertises less frequently and needs the full window.
      DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: timeout)
    }
    scanStartWorkItem = start
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.75, execute: start)
  }

  func stopScan(_ result: @escaping FlutterResult) {
    finishScan()
    result(nil)
  }

  private func finishScan() {
    scanStartWorkItem?.cancel()
    scanStartWorkItem = nil
    scanTimeout?.cancel()
    scanTimeout = nil
    manager.veepooSDKStopScanDevice()
    userScanInProgress = false
    guard let callback = scanResult else { return }
    scanResult = nil
    let payload = scanned.values.sorted { $0.rssi.intValue > $1.rssi.intValue }.map { model in
      let deviceID = Self.routeIdentifier(model)
      let deviceName = Self.displayName(model.deviceName)
      var payload: [String: Any] = [
        "id": deviceID,
        "name": deviceName,
        "model": deviceName,
        "rssi": model.rssi.intValue,
      ]
      if let hardwareAddress = WearablePayloadMapper.hardwareAddress(model.deviceAddress) {
        payload["hardwareAddress"] = hardwareAddress
      }
      return payload
    }
    emit("state", ["value": "disconnected"])
    callback(payload)
  }

  func connect(
    _ deviceID: String,
    profile: [String: Any],
    result: @escaping FlutterResult
  ) {
    guard connectResult == nil && !explicitDisconnectGate.isInFlight else {
      result(FlutterError(code: "DEVICE_BUSY", message: "正在处理连接，请稍后重试", details: nil))
      return
    }
    guard let model = scanned[deviceID], Self.isW9(model.deviceName) else {
      result(FlutterError(code: "DEVICE_NOT_FOUND", message: "设备已离开扫描范围，请重新扫描", details: nil))
      return
    }
    userScanInProgress = false
    manager.automaticConnection = false
    deviceSessionReady = false
    resetBatterySession(cancelDeferredOperation: true)
    beginWatchFaceSession(routeID: deviceID)
    cancelHealthSync(
      code: "HEALTH_SYNC_CANCELLED",
      message: "连接设备已变化，数据同步已取消"
    )
    activeMeasurementMetric = nil
    ecgLiveSignalCount = 0
    watchFaceTransferGate.reset()
    connectionAttempt &+= 1
    let attempt = connectionAttempt
    connectResult = result
    userProfile = profile
    connected = model
    connectedRouteID = deviceID
    emit("state", ["value": "connecting"])
    manager.veepooSDKStopScanDevice()
    manager.veepooSDKConnectDevice(model) { [weak self] state in
      guard let self, self.connectionAttempt == attempt, self.connectedRouteID == deviceID else { return }
      if state == .BleConnectFailed || state == .BleConnectTimeout || state == .BleConfirmTimeout {
        self.failConnect("CONNECT_FAILED", "设备连接失败或超时")
      }
    }
  }

  private func synchronizePersonalInformation() {
    guard connectResult != nil, let device = connected,
          let expected = connectedRouteID, Self.routeIdentifier(device) == expected else { return }
    let attempt = connectionAttempt
    emit("state", ["value": "syncing"])
    manager.peripheralManage.veepooSDKSynchronousPersonalInformation(
      withStature: UInt(clamping: profileInt("heightCm", fallback: 175)),
      weight: UInt(clamping: profileInt("weightKg", fallback: 70)),
      birth: UInt(clamping: profileInt("birthYear", fallback: 1990)),
      sex: UInt(clamping: profileInt("gender", fallback: 1)),
      targetStep: UInt(clamping: profileInt("targetSteps", fallback: 8000))
    ) { [weak self] status in
      guard let self, self.connectionAttempt == attempt, self.connectResult != nil,
            self.connectedRouteID == expected, !self.explicitDisconnectGate.isInFlight,
            self.manager.peripheralModel.map(Self.routeIdentifier) == expected else { return }
      if status == 1 {
        self.deviceSessionReady = true
        self.registerDeviceDataCallbacks()
        let details = self.deviceDetails(device)
        self.emit("deviceDetails", details)
        self.emit("capabilitiesUpdated", self.capabilities())
        if let callback = self.connectResult {
          self.connectResult = nil
          self.emit("state", ["value": "ready"])
          callback(nil)
        }
        self.scheduleBatteryRefresh(force: true, delay: 1)
      } else {
        self.deviceSessionReady = false
        self.emit("error", ["code": "PERSON_SYNC_FAILED", "message": "个人信息同步失败"])
        if let callback = self.connectResult {
          self.connectResult = nil
          callback(FlutterError(code: "PERSON_SYNC_FAILED", message: "个人信息同步失败", details: nil))
        }
      }
    }
  }

  private func failConnect(_ code: String, _ message: String) {
    deviceSessionReady = false
    guard let callback = connectResult else { return }
    connectResult = nil
    manager.automaticConnection = false
    emit("error", ["code": code, "message": message])
    callback(FlutterError(code: code, message: message, details: nil))
  }

  func disconnect(_ result: @escaping FlutterResult) {
    guard let generation = explicitDisconnectGate.begin() else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在断开连接，请稍后重试", details: nil))
      return
    }
    connectionAttempt &+= 1
    if let pending = connectResult {
      connectResult = nil
      pending(FlutterError(code: "CONNECTION_CANCELLED", message: "连接已取消", details: nil))
    }
    explicitDisconnectGeneration = generation
    explicitDisconnectResult = result
    explicitDisconnectTimeout?.cancel()
    manager.automaticConnection = false
    deviceSessionReady = false
    manager.peripheralManage.deviceTestOffStoreECGDidFinishBlock = nil
    resetBatterySession(cancelDeferredOperation: true)
    cancelHealthSync(
      code: "HEALTH_SYNC_CANCELLED",
      message: "戒指连接已断开，数据同步已取消"
    )
    activeMeasurementMetric = nil
    ecgLiveSignalCount = 0
    watchFaceTransferGate.reset()
    manager.veepooSDKDisconnectDevice()
    let timeout = DispatchWorkItem { [weak self] in
      self?.completeExplicitDisconnect(generation: generation)
    }
    explicitDisconnectTimeout = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: timeout)
  }

  private func completeExplicitDisconnect(generation: UInt) {
    guard explicitDisconnectGate.complete(generation: generation) else { return }
    explicitDisconnectTimeout?.cancel()
    explicitDisconnectTimeout = nil
    explicitDisconnectGeneration = nil
    deviceSessionReady = false
    resetBatterySession(cancelDeferredOperation: true)
    cancelHealthSync(
      code: "HEALTH_SYNC_CANCELLED",
      message: "戒指连接已断开，数据同步已取消"
    )
    activeMeasurementMetric = nil
    ecgLiveSignalCount = 0
    watchFaceTransferGate.reset()
    connected = nil
    connectedRouteID = nil
    resetWatchFaceSession()
    emit("disconnected", [:])
    let callback = explicitDisconnectResult
    explicitDisconnectResult = nil
    callback?(nil)
  }

  func getDeviceDetails(_ result: @escaping FlutterResult) {
    guard let device = connected else {
      result(nil)
      return
    }
    result(deviceDetails(device))
    requestBatteryRefreshIfNeeded(force: false)
  }

  func refreshDeviceDetailsIfNeeded() {
    requestBatteryRefreshIfNeeded(force: false)
  }

  private var isBatteryRefreshBlocked: Bool {
    !deviceSessionReady || healthSyncGate.isInFlight || activeMeasurementMetric != nil || watchFaceTransferGate.isInFlight
  }

  private func scheduleBatteryRefresh(force: Bool, delay: TimeInterval) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.scheduleBatteryRefresh(force: force, delay: delay)
      }
      return
    }
    scheduledBatteryRefresh?.cancel()
    let expectedGeneration = batteryRefreshGate.generation
    let work = DispatchWorkItem { [weak self] in
      guard let self,
        self.batteryRefreshGate.generation == expectedGeneration
      else { return }
      self.scheduledBatteryRefresh = nil
      self.requestBatteryRefreshIfNeeded(force: force)
    }
    scheduledBatteryRefresh = work
    DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay), execute: work)
  }

  private func requestBatteryRefreshIfNeeded(force: Bool) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.requestBatteryRefreshIfNeeded(force: force)
      }
      return
    }
    guard connected != nil,
      let routeID = connectedRouteID?.trimmingCharacters(in: .whitespacesAndNewlines),
      !routeID.isEmpty
    else { return }
    let decision = batteryRefreshGate.request(
      now: Date(),
      lastUpdatedAt: batterySnapshot?.updatedAt,
      force: force,
      isBlocked: isBatteryRefreshBlocked
    )
    guard case .start(let generation) = decision else { return }
    startBatteryRead(generation: generation, routeID: routeID)
  }

  private func startBatteryRead(generation: UInt, routeID: String) {
    batteryTimeout?.cancel()
    let timeout = DispatchWorkItem { [weak self] in
      self?.completeBatteryRead(
        generation: generation,
        routeID: routeID,
        snapshot: nil
      )
    }
    batteryTimeout = timeout
    DispatchQueue.main.asyncAfter(
      deadline: .now() + Self.batteryReadTimeout,
      execute: timeout
    )
    manager.peripheralManage.veepooSDKReadDeviceBatteryAndChargeInfo {
      [weak self] isPercent, chargeState, low, battery in
      let snapshot = WearableBatterySnapshot(
        isPercent: isPercent,
        low: low,
        chargeStateRawValue: Int(chargeState.rawValue),
        value: Int(battery),
        updatedAt: Date()
      )
      DispatchQueue.main.async { [weak self] in
        self?.completeBatteryRead(
          generation: generation,
          routeID: routeID,
          snapshot: snapshot
        )
      }
    }
  }

  private func completeBatteryRead(
    generation: UInt,
    routeID: String,
    snapshot: WearableBatterySnapshot?
  ) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.completeBatteryRead(
          generation: generation,
          routeID: routeID,
          snapshot: snapshot
        )
      }
      return
    }
    guard batteryRefreshGate.complete(generation: generation) else { return }
    batteryTimeout?.cancel()
    batteryTimeout = nil
    if connectedRouteID == routeID,
      let device = connected,
      let snapshot
    {
      batterySnapshot = snapshot
      emit("deviceDetails", deviceDetails(device))
    }
    releaseDeferredDeviceOperation()
  }

  private func resetBatterySession(cancelDeferredOperation: Bool) {
    scheduledBatteryRefresh?.cancel()
    scheduledBatteryRefresh = nil
    batteryTimeout?.cancel()
    batteryTimeout = nil
    batterySnapshot = nil
    batteryRefreshGate.reset()
    guard cancelDeferredOperation,
      let deferred = deferredUntilBatteryIdle
    else { return }
    deferredUntilBatteryIdle = nil
    deferred.cancel()
  }

  private func beginWatchFaceSession(routeID: String) {
    watchFaceSessionGate.beginSession(routeID: routeID)
    monitoringSwitches.removeAll()
    marketDialModel = nil
    marketDialModelSession = nil
    resetNativeWatchFaceCatalog()
    photoDialModel = nil
  }

  private func ensureWatchFaceSession(routeID: String) {
    if let current = watchFaceSessionGate.currentSession,
      current.routeID.caseInsensitiveCompare(routeID) == .orderedSame
    {
      return
    }
    beginWatchFaceSession(routeID: routeID)
  }

  private func resetWatchFaceSession() {
    watchFaceSessionGate.endSession()
    monitoringSwitches.removeAll()
    marketDialModel = nil
    marketDialModelSession = nil
    resetNativeWatchFaceCatalog()
    photoDialModel = nil
  }

  private func resetNativeWatchFaceCatalog() {
    nativeMarketDialDownloadTimeout?.cancel()
    nativeMarketDialDownloadTimeout = nil
    nativeMarketDialDownloadGate.reset()
    nativeMarketDialCatalogGate.reset()
    nativeMarketDialModels.removeAll()
    nativeMarketDialDeviceModel = nil
  }

  private func deferDeviceOperationUntilBatteryIdle(
    execute: @escaping () -> Void,
    cancel: @escaping () -> Void,
    rejectAsBusy: @escaping () -> Void
  ) -> Bool {
    scheduledBatteryRefresh?.cancel()
    scheduledBatteryRefresh = nil
    guard batteryRefreshGate.isInFlight else { return false }
    guard deferredUntilBatteryIdle == nil else {
      rejectAsBusy()
      return true
    }
    deferredUntilBatteryIdle = DeferredDeviceOperation(
      execute: execute,
      cancel: cancel
    )
    return true
  }

  private func releaseDeferredDeviceOperation() {
    guard !batteryRefreshGate.isInFlight,
      let deferred = deferredUntilBatteryIdle
    else { return }
    deferredUntilBatteryIdle = nil
    deferred.execute()
  }

  private func finishBatteryBlockingOperation() {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.finishBatteryBlockingOperation()
      }
      return
    }
    if !isBatteryRefreshBlocked {
      requestBatteryRefreshIfNeeded(force: false)
    }
  }

  private func prepareFreshBatteryForWatchFace(
    execute: @escaping () -> Void,
    cancel: @escaping () -> Void,
    result: @escaping FlutterResult
  ) {
    guard deviceSessionReady,
      connected != nil,
      healthSyncGate.isInFlight == false,
      activeMeasurementMetric == nil,
      watchFaceTransferGate.isInFlight == false
    else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在处理其他操作，请稍后重试", details: nil))
      return
    }

    if batteryRefreshGate.isInFlight {
      _ = deferDeviceOperationUntilBatteryIdle(
        execute: { [weak self] in
          self?.prepareFreshBatteryForWatchFace(
            execute: execute,
            cancel: cancel,
            result: result
          )
        },
        cancel: cancel,
        rejectAsBusy: {
          result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在处理其他操作，请稍后重试", details: nil))
        }
      )
      return
    }

    let startedAt = Date()
    requestBatteryRefreshIfNeeded(force: true)
    guard batteryRefreshGate.isInFlight else {
      result(FlutterError(code: "BATTERY_READ_FAILED", message: "无法读取戒指电量，请保持连接后重试", details: nil))
      return
    }
    _ = deferDeviceOperationUntilBatteryIdle(
      execute: { [weak self] in
        guard let self,
          let snapshot = self.batterySnapshot,
          snapshot.updatedAt >= startedAt
        else {
          result(FlutterError(code: "BATTERY_READ_FAILED", message: "无法读取戒指电量，请保持连接后重试", details: nil))
          return
        }
        guard snapshot.low != true else {
          result(FlutterError(code: "LOW_POWER", message: "戒指电量较低，请充电后再设置表盘", details: nil))
          return
        }
        execute()
      },
      cancel: cancel,
      rejectAsBusy: {
        result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在处理其他操作，请稍后重试", details: nil))
      }
    )
  }

  private func registerDeviceDataCallbacks() {
    let attempt = connectionAttempt
    manager.peripheralManage.deviceTestOffStoreECGDidFinishBlock = { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.connectionAttempt == attempt,
              let scope = self.w9HealthScope, scope.historyMetrics.contains("ecg") else { return }
        self.events?.emit(type: "healthDataReady", payload: [
          "deviceId": scope.routeID, "metric": "ecg", "origin": "watch_history",
        ], historyScope: scope)
      }
    }
  }

  private var supportsWatchBloodPressureHistory: Bool {
    manager.peripheralManage.supportManualTestType.contains(.bloodPressure)
  }

  var w9HealthScope: W9HealthScope? {
    guard deviceSessionReady, !explicitDisconnectGate.isInFlight,
          let routeID = connectedRouteID, let current = manager.peripheralModel,
          Self.routeIdentifier(current) == routeID,
          Self.isW9(current.deviceName) else { return nil }
    let usesGlance = current.healthGlanceType > 1 && current.bloodPressureType > 0
    var manual: [String] = []
    if current.isSupportBPTest || usesGlance { manual.append("blood_pressure") }
    if current.ecgType > 0 { manual.append("ecg") }
    var history = manual
    if current.bloodPressureType > 0 || supportsWatchBloodPressureHistory,
       !history.contains("blood_pressure") {
      history.append("blood_pressure")
    }
    return W9HealthScope(
      routeID: routeID, model: Self.displayName(current.deviceName),
      connectionAttempt: connectionAttempt,
      historyMetrics: history, manualMetrics: manual,
      usesGlanceForBloodPressure: usesGlance
    )
  }

  func capabilities() -> [String: Any] {
    guard let model = connected else {
      return [
        "resolved": false,
        "metrics": [],
        "manualMetrics": [],
        "features": [],
        "integratedFeatures": [],
        "supportsBackgroundSync": false,
        "supportsWatchFaces": false,
        "supportsOta": false,
      ]
    }
    var metrics = ["steps", "distance", "calories", "sleep"]
    if model.heartRateType > 0 { metrics.append("heart_rate") }
    if model.bloodPressureType > 0 || model.isSupportBPTest { metrics.append("blood_pressure") }
    if model.bloodOxygenType > 0 || model.oxygenType > 0 { metrics.append("blood_oxygen") }
    if model.temperatureType > 0 { metrics.append("body_temperature") }
    if model.bloodGlucoseType > 0 { metrics.append("blood_glucose") }
    if model.ecgType > 0 { metrics.append("ecg") }
    if model.hrvType > 0 { metrics.append("hrv") }
    if model.bodyCompositionType > 0 { metrics.append("body_composition") }
    if model.bloodAnalysisType > 0 { metrics.append("blood_composition") }
    let manualMetrics = metrics.filter {
      !["steps", "distance", "calories", "sleep", "hrv"].contains($0)
    }
    let sportModes: [String]
    if model.runningSaveTimes <= 0 {
      sportModes = []
    } else if model.runningType == 0 {
      sportModes = ["running"]
    } else {
      sportModes = ["running", "walking", "cycling", "hiking"]
    }
    var features = ["health_monitoring"]
    if model.dialCount > 0 || model.marketDialCount > 0 { features.append("watch_faces") }
    if model.photoDialCount > 0 { features.append("photo_watch_face") }
    if model.searchDeviceFunction > 0 { features.append("find_watch") }
    if Self.supportsCamera(model) { features.append("camera") }
    if model.contactType > 0 { features.append("contacts") }
    if model.deviceBTInfoData.count > 0 { features.append("phone_calls") }
    if model.deviceAncsData.count > 0 { features.append("notifications") }
    if Self.alarmKind(model) != nil { features.append("alarms") }
    if model.weatherType > 0 { features.append("weather") }
    if model.worldClockType > 0 { features.append("world_clock") }
    if Self.supportsLongSeat(model) { features.append("health_reminders") }
    if model.screenTypes > 0 || model.screenDurationType > 0 || Self.supportsBrightness(model) || Self.supportsRaiseHand(model) {
      features.append("screen_display")
    }
    if model.funcAssessmentType.rawValue > 0 {
      features.append("health_assessment")
    }
    return [
      "resolved": true,
      "metrics": metrics,
      "manualMetrics": manualMetrics,
      "sportModes": sportModes,
      "features": features,
      "integratedFeatures": features.filter { ["health_monitoring", "watch_faces", "photo_watch_face", "find_watch", "camera", "phone_calls", "contacts", "notifications", "alarms", "weather", "world_clock", "health_reminders", "health_assessment", "screen_display"].contains($0) },
      "supportsBackgroundSync": true,
      "supportsWatchFaces": features.contains("watch_faces"),
      "supportsOta": false,
    ]
  }

  func syncHealthData(cursor: String?, result: @escaping FlutterResult) {
    guard connected != nil,
      let routeID = connectedRouteID?.trimmingCharacters(in: .whitespacesAndNewlines),
      !routeID.isEmpty
    else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    guard !watchFaceTransferGate.isInFlight, activeMeasurementMetric == nil else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在处理其他操作，请稍后再同步数据", details: nil))
      return
    }
    if deferDeviceOperationUntilBatteryIdle(
      execute: { [weak self] in
        self?.syncHealthData(cursor: cursor, result: result)
      },
      cancel: {
        result(FlutterError(code: "NOT_CONNECTED", message: "戒指连接已断开，数据同步已取消", details: nil))
      },
      rejectAsBusy: {
        result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在处理其他操作，请稍后重试", details: nil))
      }
    ) {
      return
    }
    guard let request = healthSyncGate.begin(routeID: routeID) else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指数据正在同步", details: nil))
      return
    }
    healthSyncResult = result
    healthSyncTimeout?.cancel()
    let timeout = DispatchWorkItem { [weak self] in
      self?.completeHealthSync(
        request: request,
        payload: FlutterError(
          code: "HEALTH_SYNC_TIMEOUT",
          message: "戒指健康数据同步超时，请保持连接后重试",
          details: nil
        )
      )
    }
    healthSyncTimeout = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 180, execute: timeout)
    emit("syncProgress", [
      "deviceId": routeID,
      "progress": 0.0,
      "cursor": cursor as Any,
    ])
    var finishedBaseRead = false
    manager.peripheralManage.veepooSdkStartReadDeviceAllData { [weak self] state, totalDays, currentDay, progress in
      DispatchQueue.main.async { [weak self] in
        guard let self, !finishedBaseRead,
          self.healthSyncGate.accepts(request, currentRouteID: self.connectedRouteID)
        else { return }
        let total = max(totalDays, 1)
        let fraction = min(1.0, (Double(currentDay) + Double(progress) / 100.0) / Double(total))
        self.emit("syncProgress", [
          "deviceId": routeID,
          "progress": fraction,
          "cursor": cursor as Any,
        ])
        if state == .complete {
          finishedBaseRead = true
          let records = self.recordsFromDatabase()
          if let scope = self.w9HealthScope, scope.historyMetrics.contains("blood_pressure"),
             self.supportsWatchBloodPressureHistory {
            self.readWatchBloodPressure(scope: scope, request: request, baseRecords: records)
          } else {
            self.completeHealthSync(request: request, payload: records)
          }
        } else if state == .invalid {
          finishedBaseRead = true
          self.completeHealthSync(
            request: request,
            payload: FlutterError(
              code: "SYNC_UNSUPPORTED",
              message: "当前设备不支持健康数据同步",
              details: nil
            )
          )
        }
      }
    }
  }

  private func readWatchBloodPressure(
    scope: W9HealthScope,
    request: WearableHealthSyncRequest,
    baseRecords: [[String: Any]]
  ) {
    guard let watch = connected else { return }
    let days = min(max(Int(watch.saveDays), 1), 7)
    let since = Date().addingTimeInterval(-Double(days) * 86_400)
    let timestamp = UInt32(clamping: Int(since.timeIntervalSince1970))
    let timeout = DispatchWorkItem { [weak self] in
      self?.completeHealthSync(request: request, payload: baseRecords)
    }
    healthSyncTimeout?.cancel()
    healthSyncTimeout = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: timeout)

    manager.peripheralManage.readManualTestData(withTimestamp: timestamp, dataType: .bloodPressure) { [weak self] data in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.healthSyncGate.accepts(request, currentRouteID: self.connectedRouteID),
              self.w9HealthScope == scope else { return }
        let pressure = (data?.bloodPressureArr ?? []).compactMap { sample -> [String: Any]? in
          guard sample.timestamp > timestamp, sample.h_bp > sample.l_bp, sample.l_bp > 0 else { return nil }
          var values: [String: NSNumber] = ["systolic": NSNumber(value: sample.h_bp),
                                            "diastolic": NSNumber(value: sample.l_bp)]
          if sample.heart > 0 { values["pulse"] = NSNumber(value: sample.heart) }
          return self.record(type: "blood_pressure", values: values, unit: "mmHg",
                             at: Date(timeIntervalSince1970: Double(sample.timestamp)))
        }
        let manualKeys = Set(pressure.compactMap(Self.pressureHistoryKey))
        let retained = baseRecords.filter { record in
          guard let key = Self.pressureHistoryKey(record) else { return true }
          return !manualKeys.contains(key)
        }
        self.completeHealthSync(request: request, payload: retained + pressure)
      }
    }
  }

  private static func pressureHistoryKey(_ record: [String: Any]) -> String? {
    guard record["type"] as? String == "blood_pressure", let time = record["measuredAt"] as? String,
          let values = record["values"] as? [String: NSNumber], let high = values["systolic"],
          let low = values["diastolic"] else { return nil }
    return "\(time.prefix(16)):\(high.intValue):\(low.intValue)"
  }

  private func completeHealthSync(
    request: WearableHealthSyncRequest,
    payload: Any
  ) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.completeHealthSync(request: request, payload: payload)
      }
      return
    }
    guard healthSyncGate.complete(request) else { return }
    healthSyncTimeout?.cancel()
    healthSyncTimeout = nil
    let callback = healthSyncResult
    healthSyncResult = nil
    finishBatteryBlockingOperation()
    guard request.routeID.caseInsensitiveCompare(connectedRouteID ?? "") == .orderedSame else {
      callback?(FlutterError(
        code: "DEVICE_CHANGED",
        message: "连接设备已变化，本次同步结果已丢弃",
        details: nil
      ))
      return
    }
    if payload is [[String: Any]] {
      emit("syncProgress", ["deviceId": request.routeID, "progress": 1.0])
    }
    callback?(payload)
  }

  private func cancelHealthSync(code: String, message: String) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.cancelHealthSync(code: code, message: message)
      }
      return
    }
    let callback = healthSyncResult
    let wasInFlight = healthSyncGate.isInFlight
    healthSyncTimeout?.cancel()
    healthSyncTimeout = nil
    healthSyncResult = nil
    healthSyncGate.reset()
    if wasInFlight {
      finishBatteryBlockingOperation()
      callback?(FlutterError(code: code, message: message, details: nil))
    }
  }

  func setW9Measurement(
    _ metric: String, routeID: String, id: Int, start: Bool, result: @escaping FlutterResult
  ) {
    guard let scope = w9HealthScope, scope.routeID == routeID,
          scope.manualMetrics.contains(metric) else {
      result(start ? FlutterError(code: "FEATURE_UNAVAILABLE", message: "请连接手表后再测量", details: nil) : nil)
      return
    }
    let request = W9Measurement(scope: scope, metric: metric, id: id)
    if start {
      startMeasurement(metric, w9Request: request, result: result)
    } else if activeW9Measurement == request {
      stopMeasurement(metric, result: result)
    } else {
      result(nil)
    }
  }

  func startMeasurement(_ metric: String, result: @escaping FlutterResult) {
    startMeasurement(metric, w9Request: nil, result: result)
  }

  private func startMeasurement(
    _ metric: String, w9Request: W9Measurement?, result: @escaping FlutterResult
  ) {
    guard connected != nil else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    guard deviceSessionReady else {
      result(FlutterError(code: "DEVICE_NOT_READY", message: "戒指正在完成连接准备，请稍后重试", details: nil))
      return
    }
    guard (capabilities()["metrics"] as? [String])?.contains(metric) == true else {
      result(FlutterError(code: "UNSUPPORTED_METRIC", message: "当前设备不支持该指标", details: nil))
      return
    }
    guard !healthSyncGate.isInFlight, !watchFaceTransferGate.isInFlight else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在处理其他操作，请稍后重试", details: nil))
      return
    }
    // Scoped commands must never wait in the battery queue and start after
    // their dialog was cancelled or the owner changed without receiving an ACK.
    if w9Request != nil, batteryRefreshGate.isInFlight || deferredUntilBatteryIdle != nil {
      result(FlutterError(code: "DEVICE_BUSY", message: "手表正忙，请稍后再测量", details: nil))
      return
    }
    if deferDeviceOperationUntilBatteryIdle(
      execute: { [weak self] in
        self?.startMeasurement(metric, result: result)
      },
      cancel: {
        result(FlutterError(code: "NOT_CONNECTED", message: "戒指连接已断开，测量已取消", details: nil))
      },
      rejectAsBusy: {
        result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在处理其他操作，请稍后重试", details: nil))
      }
    ) {
      return
    }
    guard activeMeasurementMetric == nil else {
      result(FlutterError(code: "DEVICE_BUSY", message: "另一项戒指测量尚未结束", details: nil))
      return
    }
    if ["blood_pressure", "ecg"].contains(metric), w9Request == nil {
      result(FlutterError(code: "MEASUREMENT_NOT_AVAILABLE", message: nil, details: nil))
      return
    }
    activeMeasurementMetric = metric
    activeW9Measurement = w9Request
    if metric == "ecg" { ecgLiveSignalCount = 0 }
    emit("state", ["value": "measuring", "metric": metric])
    switch metric {
    case "heart_rate":
      manager.peripheralManage.veepooSDKTestHeartStart(true) { [weak self] state, value in
        if state.rawValue == 1, (20...300).contains(value) {
          self?.emitRecord(type: metric, values: ["value": NSNumber(value: value)], unit: "bpm")
        }
      }
    case "blood_oxygen":
      manager.peripheralManage.veepooSDKTestOxygenStart(true) { [weak self] state, value in
        if state.rawValue == 1, (2...100).contains(value) {
          self?.emitRecord(type: metric, values: ["value": NSNumber(value: value)], unit: "%")
        }
      }
    case "blood_pressure":
      if let request = w9Request {
        if request.scope.usesGlanceForBloodPressure {
          manager.peripheralManage.veepooSDK_healthGlanceTestStart(true) { [weak self] progress in
            DispatchQueue.main.async { [weak self] in
              guard let self, self.ownsW9Measurement(request) else { return }
              self.emitW9Measurement("measurementProgress", [
                "metric": request.metric, "progress": max(0, min(progress, 100)),
              ], request: request)
            }
          } andResult: { [weak self] state, result in
            DispatchQueue.main.async { [weak self] in
              self?.handleW9GlanceBloodPressure(state, model: result, request: request)
            }
          }
        } else {
          manager.peripheralManage.veepooSDKTestBloodStart(true, testMode: 0) { [weak self] state, progress, high, low in
            DispatchQueue.main.async { [weak self] in
              self?.handleW9BloodPressure(state, progress: progress, high: high, low: low, request: request)
            }
          }
        }
      }
    case "body_temperature":
      manager.peripheralManage.veepooSDK_temperatureTestStart(true) { [weak self] state, busy, progress, value, _ in
        let temperature = Double(value) / 10.0
        if state.rawValue == 1,
           !busy,
           progress >= 100,
           (20.0...45.0).contains(temperature) {
          self?.emitRecord(type: metric, values: ["value": NSNumber(value: temperature)], unit: "℃")
        }
      }
    case "blood_glucose":
      manager.peripheralManage.veepooSDKTestBloodGlucoseStart(true, isPersonalModel: false) { [weak self] state, progress, value, _ in
        if state.rawValue == 1, progress >= 100, value > 0 {
          self?.emitRecord(type: metric, values: ["value": NSNumber(value: Double(value) / 100.0)], unit: "mmol/L")
        }
      }
    case "ecg":
      if let request = w9Request {
        manager.peripheralManage.veepooSDKTestECGStart(true) { [weak self] state, progress, model in
          DispatchQueue.main.async { [weak self] in
            self?.handleEcgMeasurement(state, progress: progress, model: model, request: request)
          }
        }
      }
    case "body_composition":
      manager.peripheralManage.veepooSDKTestBodyCompositionStart(true, progress: { _, _ in }) { [weak self] _, model in
        guard let self, let model else { return }
        let values = self.bodyCompositionValues(model)
        if !values.isEmpty { self.emitRecord(type: metric, values: values, unit: "") }
      }
    case "blood_composition":
      manager.peripheralManage.veepooSDKTestBloodAnalysisStart(true, isPersonalModel: false, progress: { _ in }) { [weak self] _, model in
        guard let self, let model else { return }
        let values = self.bloodAnalysisValues(model)
        if !values.isEmpty { self.emitRecord(type: metric, values: values, unit: "") }
      }
    default:
      activeMeasurementMetric = nil
      finishBatteryBlockingOperation()
      result(FlutterError(code: "MEASUREMENT_NOT_AVAILABLE", message: "该指标仅支持同步戒指历史数据", details: nil))
      return
    }
    result(nil)
  }

  private func ownsW9Measurement(_ request: W9Measurement) -> Bool {
    activeW9Measurement == request && w9HealthScope == request.scope
  }

  private func emitW9Measurement(
    _ type: String, _ fields: [String: Any], request: W9Measurement
  ) {
    var payload = fields
    payload["deviceId"] = request.scope.routeID
    if let event = SRW9MeasurementEvent(
      type, payload, request.scope.routeID, request.scope.model, request.scope.manualMetrics, request.id
    ) {
      events?.publish(type: type, payload: event)
    }
  }

  private func finishW9Measurement(
    _ request: W9Measurement,
    values: [String: NSNumber]? = nil,
    unit: String = "",
    waveform: WearableEcgWaveformConversion? = nil,
    stopDevice: Bool = false,
    errorCode: String = "MEASUREMENT_FAILED",
    errorMessage: String = "本次测量未完成，请重试"
  ) {
    if let values {
      let payload = record(
        type: request.metric, values: values, unit: unit, at: Date(),
        samples: waveform?.samples ?? [], rawVersion: waveform?.rawVersion ?? 1,
        origin: "app_measurement"
      )
      emitW9Measurement("healthRecord", payload, request: request)
    } else {
      emitW9Measurement("error", [
        "code": errorCode, "message": errorMessage, "metric": request.metric,
      ], request: request)
    }
    if stopDevice {
      stopMeasurement(request.metric) { _ in }
    } else {
      // Busy can mean a measurement started on the watch. Never stop it.
      activeMeasurementMetric = nil
      ecgLiveSignalCount = 0
      finishBatteryBlockingOperation()
    }
  }

  private func handleW9GlanceBloodPressure(
    _ state: VPDeviceHealthGlanceState, model: VPHealthGlanceTestModel?, request: W9Measurement
  ) {
    guard ownsW9Measurement(request) else { return }
    switch state {
    case .complete:
      if let model {
        let supported = VPHealthGlanceType(rawValue: model.functionSupport)
        let pulse = supported.contains(.heartValue) ? Int(model.heartRate) : nil
        if supported.contains(.cuffBp) {
          finishW9BloodPressure(
            request, high: Int(model.cuffBloodPressureHigh),
            low: Int(model.cuffBloodPressureLow), pulse: pulse
          )
          return
        }
        if supported.contains(.ppgBp) {
          finishW9BloodPressure(
            request, high: Int(model.ppgBloodPressureHigh),
            low: Int(model.ppgBloodPressureLow), pulse: pulse
          )
          return
        }
      }
      finishW9Measurement(request, errorMessage: "血压测量未返回有效结果，请重试")
    case .deviceBusy:
      finishW9Measurement(request, errorCode: "MEASUREMENT_DEVICE_BUSY", errorMessage: "手表正忙，请稍后再测量")
    case .lowPower:
      finishW9Measurement(request, errorMessage: "手表电量不足，请充电后再测量")
    case .noFunction:
      finishW9Measurement(request, errorMessage: "当前手表暂不支持从 App 开始血压测量")
    case .over, .failure, .notWear, .notLead:
      finishW9Measurement(request, errorMessage: "本次血压测量未完成，请戴好手表后重试")
    @unknown default:
      finishW9Measurement(request, stopDevice: true, errorMessage: "血压测量状态异常，请重试")
    }
  }

  private func finishW9BloodPressure(_ request: W9Measurement, high: Int, low: Int, pulse: Int?) {
    guard (60...300).contains(high), (20...200).contains(low), high > low else {
      finishW9Measurement(request, errorMessage: "血压测量未返回有效结果，请重试")
      return
    }
    var values = ["systolic": NSNumber(value: high), "diastolic": NSNumber(value: low)]
    if let pulse, (20...300).contains(pulse) { values["pulse"] = NSNumber(value: pulse) }
    finishW9Measurement(request, values: values, unit: "mmHg")
  }

  private func handleW9BloodPressure(
    _ state: VPTestBloodState, progress: UInt, high: UInt, low: UInt, request: W9Measurement
  ) {
    guard ownsW9Measurement(request) else { return }
    switch state {
    case .testing:
      emitW9Measurement("measurementProgress", [
        "metric": request.metric, "progress": Int(min(progress, 100)),
      ], request: request)
    case .complete:
      finishW9BloodPressure(request, high: Int(clamping: high), low: Int(clamping: low), pulse: nil)
    case .deviceBusy:
      finishW9Measurement(request, errorCode: "MEASUREMENT_DEVICE_BUSY", errorMessage: "手表正忙，请稍后再测量")
    case .testFail, .testInterrupt:
      finishW9Measurement(request, errorMessage: "本次血压测量未完成，请戴好手表后重试")
    case .noFunction:
      finishW9Measurement(request, errorMessage: "当前手表暂不支持从 App 开始血压测量")
    @unknown default:
      finishW9Measurement(request, stopDevice: true, errorMessage: "血压测量状态异常，请重试")
    }
  }

  private func handleEcgMeasurement(
    _ sdkState: VPTestECGState, progress: UInt, model: VPECGTestDataModel?, request: W9Measurement
  ) {
    guard ownsW9Measurement(request) else { return }
    let state = WearableEcgMeasurementState(rawValue: sdkState.rawValue)

    switch state {
    case .start, .testing, .notLead:
      let needsContact = state == .notLead
      var progressPayload: [String: Any] = [
        "metric": request.metric,
        "progress": Int(min(progress, 100)),
        "wear": needsContact ? 1 : 0,
        "deviceState": needsContact ? "UNPASS_WEAR" : "FREE",
      ]
      if let model {
        if let frequency = ecgValues(model)["sampleFrequency"] {
          progressPayload["frequency"] = frequency
        }
        var liveWaveform = Self.convertedEcgWaveform(model, from: ecgLiveSignalCount)
        if liveWaveform.sourceCount < ecgLiveSignalCount {
          liveWaveform = Self.convertedEcgWaveform(model)
        }
        ecgLiveSignalCount = liveWaveform.sourceCount
        if !liveWaveform.samples.isEmpty {
          progressPayload["samples"] = liveWaveform.samples
        }
      }
      emitW9Measurement("measurementProgress", progressPayload, request: request)
    case .complete, .over:
      guard let model, state == .complete || progress >= 100 else {
        finishW9Measurement(request, stopDevice: true, errorMessage: "心电测量未返回有效结果，请重试")
        return
      }
      let values = ecgValues(model).filter { key, value in
        // Keep valid device summaries if an optional signal field is a sentinel.
        switch key {
        case "meanHeartRate": (30...210).contains(value.doubleValue)
        case "averageHRV": (1...250).contains(value.doubleValue)
        default: value.doubleValue.isFinite
        }
      }
      let waveform = Self.convertedEcgWaveform(model)
      let hasPrimaryResult = values["meanHeartRate"] != nil || values["averageHRV"] != nil
      guard hasPrimaryResult, !waveform.samples.isEmpty else {
        finishW9Measurement(
          request, stopDevice: true, errorMessage: "心电信号不完整，请正确佩戴并持续接触电极后重试"
        )
        return
      }
      finishW9Measurement(request, values: values, waveform: waveform, stopDevice: true)
    case .deviceBusy:
      finishW9Measurement(request, errorCode: "MEASUREMENT_DEVICE_BUSY", errorMessage: "手表正忙，请稍后再测量")
    case .noFunction:
      finishW9Measurement(request, errorMessage: "当前手表暂不支持从 App 开始心电测量")
    case .failure, nil:
      finishW9Measurement(
        request, stopDevice: true, errorMessage: "本次心电测量未完成，请正确佩戴后重试"
      )
    }
  }

  func stopMeasurement(_ metric: String, result: @escaping FlutterResult) {
    let supportedMetrics: Set<String> = [
      "heart_rate",
      "blood_oxygen",
      "blood_pressure",
      "body_temperature",
      "blood_glucose",
      "ecg",
      "body_composition",
      "blood_composition",
    ]
    guard supportedMetrics.contains(metric) else {
      result(FlutterError(code: "MEASUREMENT_NOT_AVAILABLE", message: "该指标没有可停止的实时测量", details: nil))
      return
    }
    if let activeMeasurementMetric, activeMeasurementMetric != metric {
      result(FlutterError(code: "DEVICE_BUSY", message: "另一项戒指测量尚未结束", details: nil))
      return
    }
    guard activeMeasurementMetric == metric else {
      finishBatteryBlockingOperation()
      result(nil)
      return
    }
    let usesGlanceForBloodPressure = activeW9Measurement?.scope.usesGlanceForBloodPressure == true
    activeMeasurementMetric = nil
    if metric == "ecg" { ecgLiveSignalCount = 0 }
    switch metric {
    case "heart_rate":
      manager.peripheralManage.veepooSDKTestHeartStart(false, testResult: nil)
    case "blood_oxygen":
      manager.peripheralManage.veepooSDKTestOxygenStart(false, testResult: nil)
    case "blood_pressure":
      if usesGlanceForBloodPressure {
        manager.peripheralManage.veepooSDK_healthGlanceTestStart(false, andProgress: nil, andResult: nil)
      } else {
        manager.peripheralManage.veepooSDKTestBloodStart(false, testMode: 0, testResult: nil)
      }
    case "body_temperature":
      manager.peripheralManage.veepooSDK_temperatureTestStart(false) { _, _, _, _, _ in }
    case "blood_glucose":
      manager.peripheralManage.veepooSDKTestBloodGlucoseStart(false, isPersonalModel: false, testResult: nil)
    case "ecg":
      manager.peripheralManage.veepooSDKTestECGStart(false, testResult: nil)
    case "body_composition":
      manager.peripheralManage.veepooSDKTestBodyCompositionStart(false, progress: { _, _ in }, testResult: { _, _ in })
    case "blood_composition":
      manager.peripheralManage.veepooSDKTestBloodAnalysisStart(false, isPersonalModel: false, progress: { _ in }, testResult: { _, _ in })
    default:
      break
    }
    finishBatteryBlockingOperation()
    result(nil)
  }

  func startSport(_ mode: String, result: @escaping FlutterResult) {
    guard let model = connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    guard model.runningSaveTimes > 0,
          let mappedMode = WearablePayloadMapper.sportMode(mode) else {
      result(FlutterError(code: "SPORT_UNSUPPORTED", message: "当前戒指不支持该运动模式", details: nil))
      return
    }
    if model.runningType == 0 && mode != "running" {
      result(FlutterError(code: "SPORT_UNSUPPORTED", message: "当前戒指仅支持单一运动模式", details: nil))
      return
    }
    let sdkMode: VPDeviceRuningMode = switch mappedMode {
    case .outdoorRun: .outdoorRun
    case .outdoorWalk: .outdoorWalk
    case .outdoorRide: .outdoorCycle
    case .hiking: .hiking
    }
    let commandMode: VPDeviceRuningMode = model.runningType == 0 ? .common : sdkMode
    manager.peripheralManage.veepooSDKSettingDeviceRunning(1, run: commandMode) { [weak self] state, success in
      guard let self else { return }
      if success {
        self.activeSportMode = mode
        self.emit("sportState", ["value": "running", "mode": mode, "deviceStatus": state])
        result(nil)
      } else {
        result(FlutterError(code: "SPORT_START_FAILED", message: state == 2 ? "戒指正在执行其他操作" : "运动模式暂时无法开启", details: ["deviceStatus": state]))
      }
    }
  }

  func stopSport(_ result: @escaping FlutterResult) {
    guard connected != nil else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    manager.peripheralManage.veepooSDKSettingDeviceRunning(0, run: .common) { [weak self] state, success in
      guard let self else { return }
      if success || state == 0 {
        self.emit("sportState", ["value": "stopped", "mode": self.activeSportMode as Any])
        self.activeSportMode = nil
        result(nil)
      } else {
        result(FlutterError(code: "SPORT_STOP_FAILED", message: "运动模式暂时无法结束", details: ["deviceStatus": state]))
      }
    }
  }

  func readSportRecords(_ result: @escaping FlutterResult) {
    guard let model = connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    guard model.runningSaveTimes > 0 else {
      result(FlutterError(code: "SPORT_UNSUPPORTED", message: "当前戒指不支持运动记录", details: nil))
      return
    }
    manager.peripheralManage.veepooSDKStartReadDeviceRunningData { [weak self] state, total, current, progress in
      guard let self else { return }
      let denominator = max(total, 1)
      let fraction = min(1.0, (Double(current) + Double(progress) / 100.0) / Double(denominator))
      self.emit("sportSyncProgress", [
        "deviceId": self.connectedRouteID ?? "",
        "progress": fraction,
      ])
      if state == .complete {
        let records = (VPDataBaseOperation.veepooSDKGetDeviceRunningData(withDate: nil, andTableID: model.deviceAddress) as? [[String: Any]] ?? [])
          .compactMap(WearablePayloadMapper.sportRecord)
        result(Dictionary(grouping: records, by: { $0["id"] as? String ?? UUID().uuidString }).compactMap { $0.value.first })
      } else if state == .invalid {
        result(FlutterError(code: "SPORT_UNSUPPORTED", message: "当前戒指不支持运动记录", details: nil))
      }
    }
  }

  private func monitoringRequest(_ result: @escaping FlutterResult) -> VeepooMonitoringRequest? {
    guard deviceSessionReady, let session = watchFaceSessionGate.currentSession,
          connectedRouteID == session.routeID,
          manager.peripheralModel.map(Self.routeIdentifier) == session.routeID else {
      result(FlutterError(code: "AUTO_MEASURE_READ_FAILED", message: "请在设备连接就绪后重新读取", details: nil))
      return nil
    }
    monitoringGeneration &+= 1
    let generation = monitoringGeneration
    return VeepooMonitoringRequest(reply: result) { [weak self] in
      guard let self else { return false }
      return self.monitoringGeneration == generation && self.deviceSessionReady &&
        !self.explicitDisconnectGate.isInFlight && self.watchFaceSessionGate.accepts(session) &&
        self.manager.peripheralModel.map(Self.routeIdentifier) == session.routeID
    }
  }

  private static func basicMonitoring(for model: VPPeripheralModel) -> [(String, VPSettingBaseFunctionSwitchType, Bool)] {
    // The authenticated B8 packets advertise supported switches. Some firmware
    // never calls the read callback for a switch it explicitly marks absent.
    func state(_ data: Data?, at index: Int) -> UInt8? {
      guard let data, data.first == 0xB8, data.indices.contains(index) else { return nil }
      return data[index]
    }
    let first: Data? = model.deviceSwitchData
    let second: Data? = model.deviceSwitchTwoData
    let entries: [(String, VPSettingBaseFunctionSwitchType, UInt8?)] = [
      ("heartRate", .automaticHRTest, state(first, at: 4)),
      ("bloodPressure", .automaticBPTest, state(first, at: 5)),
      ("hrv", .automaticHRVTest, state(first, at: 12)),
      ("bodyTemperature", .automaticTemperatureTest, state(second, at: 4)),
      ("stress", .stress, state(second, at: 9)),
      ("bloodGlucose", .automaticBloodGlucoseTest, state(second, at: 7)),
      ("bloodOxygen", .automaticOxygenTest, nil)
    ]
    return entries.compactMap { name, type, state in state == 0 ? nil : (name, type, state == 1 || state == 2) }
  }

  func readAutoMeasureSettings(_ result: @escaping FlutterResult) {
    guard let request = monitoringRequest(result) else { return }
    guard let model = manager.peripheralModel else { return }
    let hasSchedule = model.autoMonitSwitchType > 0
    let isW9S = Self.isW9S(model.deviceName)
    var usingBasic = false
    func readBasic() {
      guard request.active, !usingBasic else { return }
      usingBasic = true
      var settings: [String: Bool] = [:]
      var switches: [String: MonitoringSwitch] = [:]
      let candidates = Self.basicMonitoring(for: model)
      var failed = false
      var next = 0
      func readNext() {
        guard request.active else { return }
        guard next < candidates.count else {
          let packet: Data? = model.deviceSwitchData
          if settings.isEmpty && (failed || hasSchedule || packet?.first != 0xB8) {
            request.finish(FlutterError(code: "AUTO_MEASURE_READ_FAILED", message: "自动检测设置暂时无法读取", details: nil))
          } else {
            self.monitoringSwitches = switches
            request.finish(settings)
          }
          return
        }
        let index = next
        let (key, type, advertised) = candidates[index]
        // Keep the remaining confirmed options readable if this firmware is
        // silent for one optional command. Ignore its eventual late callback.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
          guard request.active, next == index else { return }
          failed = true
          next += 1
          readNext()
        }
        self.manager.peripheralManage.veepooSDKSettingBaseFunctionType(type, settingState: .readFunctionState) { state in
          DispatchQueue.main.async {
            guard request.active, index == next else { return }
            switch state {
            case .functionCompleteOpen, .functionCompleteClose:
              settings[key] = state == .functionCompleteOpen
              switches[key] = .basic(type)
            case .functionCompleteUnknown: failed = failed || advertised
            default: failed = true
            }
            next += 1
            readNext()
          }
        }
      }
      readNext()
    }
    guard hasSchedule else {
      if isW9S { readBasic() }
      else { monitoringSwitches.removeAll(); request.finish([String: Bool]()) }
      return
    }
    if isW9S { DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: readBasic) }
    manager.peripheralManage.veepooSDKReadAutoMonitSwitchInfo { models in
      DispatchQueue.main.async {
        guard request.active, !usingBasic else { return }
        var settings: [String: Bool] = [:]
        var switches: [String: MonitoringSwitch] = [:]
        for item in models ?? [] {
          guard let name = Self.autoMeasureName(item.type) else { continue }
          settings[name] = item.on
          switches[name] = .schedule(item)
        }
        if settings.isEmpty && isW9S { readBasic(); return }
        guard models != nil else {
          request.finish(FlutterError(code: "AUTO_MEASURE_READ_FAILED", message: "自动检测设置暂时无法读取", details: nil))
          return
        }
        self.monitoringSwitches = switches
        request.finish(settings)
      }
    }
  }

  func readAutoMeasureIntervals(_ result: @escaping FlutterResult) {
    guard let request = monitoringRequest(result) else { return }
    // The basic switch response has no interval. Show only a cadence returned by the watch.
    request.finish(monitoringSwitches.compactMapValues { source -> [String: Any]? in
      guard case .schedule(let model) = source, model.timeInterval > 0 else { return nil }
      return ["minutes": Int(model.timeInterval), "canModify": false]
    })
  }

  func setAutoMeasureSetting(_ type: String, enabled: Bool, result: @escaping FlutterResult) {
    guard let request = monitoringRequest(result) else { return }
    guard let source = monitoringSwitches[type] else {
      request.finish(FlutterError(code: "AUTO_MEASURE_UNSUPPORTED", message: "请先读取设备支持的监测项目", details: nil))
      return
    }
    let failure = FlutterError(code: "AUTO_MEASURE_WRITE_FAILED", message: "自动检测设置写入失败", details: nil)
    switch source {
    case .schedule(let model):
      let previous = model.on
      model.on = enabled
      manager.peripheralManage.veepooSDKSetAutoMonitSwitch(with: model) { success, _ in
        DispatchQueue.main.async {
          guard request.active else { return }
          if !success { model.on = previous }
          request.finish(success ? nil : failure)
        }
      }
    case .basic(let key):
      manager.peripheralManage.veepooSDKSettingBaseFunctionType(key, settingState: enabled ? .settingFunctionOpen : .settingFunctionClose) { state in
        DispatchQueue.main.async {
          guard request.active else { return }
          let expected: VPSettingFunctionCompleteState = enabled ? .functionCompleteOpen : .functionCompleteClose
          // After this ACK AppController re-reads the switch before displaying success.
          request.finish(state == expected || state == .functionCompleteComplete ? nil : failure)
        }
      }
    }
  }

  func readHeartRateWarning(_ result: @escaping FlutterResult) {
    guard let model = connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    guard Self.supportsHeartWarning(model) else {
      result(nil)
      return
    }
    manager.peripheralManage.veepooSDKSettingDeviceHeartAlarm(
      with: VPDeviceHeartAlarmModel(),
      settingMode: 2,
      successResult: { heartAlarm in
        result(heartAlarm?.isOpen == true ? Int(heartAlarm?.heartMaxValue ?? 0) : 0)
      },
      failureResult: {
        result(FlutterError(code: "HEART_WARNING_READ_FAILED", message: "心率预警暂时无法读取", details: nil))
      }
    )
  }

  func setHeartRateWarning(_ value: Int, result: @escaping FlutterResult) {
    guard let device = connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    guard Self.supportsHeartWarning(device) else {
      result(FlutterError(code: "HEART_WARNING_UNSUPPORTED", message: "当前戒指不支持心率过高预警", details: nil))
      return
    }
    let bounded = WearablePayloadMapper.clampedHeartWarning(value)
    let model = VPDeviceHeartAlarmModel(heartMaxValue: UInt(bounded), heartMinValue: 40, openState: true)
    manager.peripheralManage.veepooSDKSettingDeviceHeartAlarm(
      with: model,
      settingMode: 1,
      successResult: { _ in result(nil) },
      failureResult: {
        result(FlutterError(code: "HEART_WARNING_WRITE_FAILED", message: "心率预警设置失败", details: nil))
      }
    )
  }

  func readDeviceFeature(_ feature: String, result: @escaping FlutterResult) {
    guard connected != nil else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    if feature == "camera" {
      result(["enabled": cameraRemoteActive])
      return
    }
    if feature == "notifications" {
      readNotificationSettings(result)
      return
    }
    if feature == "screen_display" {
      readScreenSettings(result)
      return
    }
    if feature == "health_reminders" {
      readLongSeat(result)
      return
    }
    if feature == "world_clock" {
      readWorldClocks(result)
      return
    }
    if feature == "contacts" {
      readContacts(result)
      return
    }
    if feature == "alarms" {
      readAlarms(result)
      return
    }
    if feature == "weather" {
      readWeather(result)
      return
    }
    if feature == "health_assessment" {
      readHealthAssessment(result)
      return
    }
    if feature == "phone_calls" {
      readPhoneCalls(result)
      return
    }
    if feature == "watch_faces" {
      readWatchFaces(result)
      return
    }
    if feature == "photo_watch_face" {
      readPhotoWatchFace(result)
      return
    }
    result(FlutterError(
      code: "FEATURE_UNAVAILABLE",
      message: "此功能暂时无法使用，请稍后再试",
      details: nil
    ))
  }

  func writeDeviceFeature(
    _ feature: String,
    values: [String: Any],
    result: @escaping FlutterResult
  ) {
    guard connected != nil else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    if feature == "notifications" {
      let entries = Self.notificationTypes.compactMap { key, type -> VPDeviceMessageTypeModel? in
        guard let enabled = values[key] as? Bool else { return nil }
        let model = VPDeviceMessageTypeModel()
        model.messageType = type
        model.open = enabled
        return model
      }
      guard !entries.isEmpty else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "没有可保存的通知设置", details: nil))
        return
      }
      manager.peripheralManage.veepooSDKBatchSetting(with: entries) { state in
        if state == .functionCompleteFailure || state == .functionCompleteUnknown {
          result(FlutterError(code: "NOTIFICATION_WRITE_FAILED", message: "消息通知设置保存失败", details: nil))
        } else {
          result(nil)
        }
      }
      return
    }
    if feature == "screen_display" {
      writeScreenSettings(values, result: result)
      return
    }
    if feature == "health_reminders" {
      writeLongSeat(values, result: result)
      return
    }
    if feature == "world_clock" {
      writeWorldClock(values, result: result)
      return
    }
    if feature == "contacts" {
      writeContact(values, result: result)
      return
    }
    if feature == "alarms" {
      writeAlarm(values, result: result)
      return
    }
    if feature == "weather" {
      writeWeather(values, result: result)
      return
    }
    if feature == "health_assessment" {
      writeHealthAssessment(values, result: result)
      return
    }
    if feature == "phone_calls" {
      writePhoneCalls(values, result: result)
      return
    }
    if feature == "watch_faces" {
      switch values["operation"] as? String {
      case "switch":
        switchWatchFace(values, result: result)
      case "upload_network":
        uploadNetworkWatchFace(values, result: result)
      default:
        result(FlutterError(code: "INVALID_ARGUMENT", message: "表盘操作参数无效", details: nil))
      }
      return
    }
    if feature == "photo_watch_face" {
      uploadPhotoWatchFace(values, result: result)
      return
    }
    result(FlutterError(
      code: "FEATURE_UNAVAILABLE",
      message: "此功能暂时无法使用，请稍后再试",
      details: nil
    ))
  }

  func triggerDeviceAction(
    _ feature: String,
    enabled: Bool,
    result: @escaping FlutterResult
  ) {
    guard let model = connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    if feature == "find_watch" {
      guard model.searchDeviceFunction > 0 else {
        result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持查找功能", details: nil))
        return
      }
      manager.peripheralManage.veepooSDK_searchDeviceFuntion(withState: enabled) { open, state in
        if state == .unsupported {
          result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持查找功能", details: nil))
        } else {
          result(nil)
        }
      }
      return
    }
    if feature == "camera" {
      guard Self.supportsCamera(model) else {
        result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持相机遥控", details: nil))
        return
      }
      manager.peripheralManage.veepooSDKSettingCameraType(enabled ? .enter : .exit) { [weak self] type in
        guard let self else { return }
        if type == .photo {
          self.emit("cameraShutter", ["deviceId": self.connectedRouteID ?? ""])
          return
        }
        self.cameraRemoteActive = type == .enter
        result(nil)
      }
      return
    }
    if feature == "notifications" {
      let settingsURL: String
      if #available(iOS 16.0, *) {
        settingsURL = UIApplication.openNotificationSettingsURLString
      } else {
        settingsURL = UIApplication.openSettingsURLString
      }
      guard let url = URL(string: settingsURL) else {
        result(FlutterError(code: "SETTINGS_UNAVAILABLE", message: "无法打开系统通知设置", details: nil))
        return
      }
      UIApplication.shared.open(url, options: [:]) { opened in
        opened ? result(nil) : result(FlutterError(code: "SETTINGS_UNAVAILABLE", message: "无法打开系统通知设置", details: nil))
      }
      return
    }
    result(FlutterError(
      code: "FEATURE_UNAVAILABLE",
      message: "此功能暂时无法使用，请稍后再试",
      details: nil
    ))
  }

  private func recordsFromDatabase() -> [[String: Any]] {
    guard let model = connected else { return [] }
    let tableID = model.deviceAddress
    let days = max(Int(model.saveDays), 1)
    let w9Metrics = w9HealthScope?.historyMetrics ?? []
    let usesPreciseSleep = manager.peripheralModel.map {
      Self.routeIdentifier($0) == connectedRouteID &&
        VeepooSleepHistory.usesPreciseStorage(sleepType: $0.sleepType)
    } ?? false
    var records: [[String: Any]] = []
    for offset in 0..<days {
      guard let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) else { continue }
      let dateString = Self.dayFormatter.string(from: date)
      let dayAtNoon = Self.parseDate("\(dateString) 12:00") ?? date

      VPDataBaseOperation.veepooSDKGetStepData(
        withDate: dateString,
        andTableID: tableID,
        changeUserStature: UInt(clamping: profileInt("heightCm", fallback: 175))
      ) { [weak self] dictionary in
        guard let self, let dictionary else { return }
        if let value = Self.number(dictionary["Step"]), value.doubleValue > 0 {
          records.append(self.record(type: "steps", values: ["value": value], unit: "步", at: dayAtNoon))
        }
        if let value = Self.number(dictionary["Dis"]), value.doubleValue > 0 {
          records.append(self.record(type: "distance", values: ["value": value], unit: "km", at: dayAtNoon))
        }
        if let value = Self.number(dictionary["Cal"]), value.doubleValue > 0 {
          records.append(self.record(type: "calories", values: ["value": value], unit: "kcal", at: dayAtNoon))
        }
      }

      if let heartData = VPDataBaseOperation.veepooSDKGetOriginalChangeHalfHourData(
        withDate: dateString,
        andTableID: tableID
      ) as? [String: [String: Any]] {
        var daySteps = 0.0
        var dayDistance = 0.0
        var dayCalories = 0.0
        for (time, item) in heartData {
          if let value = Self.number(item["heartValue"]), value.doubleValue > 0 {
            records.append(record(type: "heart_rate", values: ["value": value], unit: "bpm", at: Self.parseDate("\(dateString) \(time)") ?? date))
          }
          daySteps += Self.number(item["stepValue"])?.doubleValue ?? 0
          dayDistance += Self.number(item["disValue"])?.doubleValue ?? 0
          dayCalories += Self.number(item["calValue"])?.doubleValue ?? 0
        }
        if daySteps > 0 { records.append(record(type: "steps", values: ["value": NSNumber(value: daySteps)], unit: "步", at: dayAtNoon)) }
        if dayDistance > 0 { records.append(record(type: "distance", values: ["value": NSNumber(value: dayDistance)], unit: "km", at: dayAtNoon)) }
        if dayCalories > 0 { records.append(record(type: "calories", values: ["value": NSNumber(value: dayCalories)], unit: "kcal", at: dayAtNoon)) }
      }

      if w9Metrics.contains("blood_pressure"),
         let bloodData = VPDataBaseOperation.veepooSDKGetBloodData(withDate: dateString, andTableID: tableID) as? [[String: Any]] {
        for item in bloodData {
          guard let high = Self.number(item["systolic"]), let low = Self.number(item["diastolic"]),
                high.doubleValue > low.doubleValue, low.doubleValue > 0,
                let time = (item["Time"] ?? item["time"]) as? String,
                let at = Self.parseDate("\(dateString) \(time)") else { continue }
          records.append(record(type: "blood_pressure", values: ["systolic": high, "diastolic": low], unit: "mmHg", at: at))
        }
      }

      if usesPreciseSleep {
        let sleepData =
          VPDataBaseOperation.veepooSDKGetAccurateSleepData(withDate: dateString, andTableID: tableID) ?? []
        for item in sleepData {
          guard let values = VeepooSleepHistory.preciseSummary(
            sleepMinutes: item.sleepDuration,
            deepMinutes: item.deepDuration,
            lightMinutes: item.lightDuration,
            remMinutes: item.otherDuration,
            awakeMinutes: item.getUpDuration
          ) else { continue }
          let at = Self.parseDate(item.sleepTime) ?? dayAtNoon
          records.append(record(type: "sleep", values: values, unit: "h", at: at))
        }
      } else if let sleepData = VPDataBaseOperation.veepooSDKGetSleepData(withDate: dateString, andTableID: tableID) as? [[String: Any]] {
        for item in sleepData {
          let hours = Self.number(item["SLE_HOUR"])?.doubleValue ?? 0
          let minutes = Self.number(item["SLE_MINUTE"])?.doubleValue ?? 0
          let duration = hours + minutes / 60.0
          guard duration > 0 else { continue }
          let at = Self.parseDate(item["SLEEP_TIME"] as? String ?? "") ?? dayAtNoon
          var values: [String: NSNumber] = ["value": NSNumber(value: duration)]
          if let deep = Self.number(item["DEEP_HOUR"]), deep.doubleValue >= 0 { values["deepHours"] = deep }
          if let light = Self.number(item["LIGHT_HOUR"]), light.doubleValue >= 0 { values["lightHours"] = light }
          if let wake = Self.number(item["WakeUpTime"]), wake.intValue >= 0 { values["wakeCount"] = wake }
          records.append(record(type: "sleep", values: values, unit: "h", at: at))
        }
      }

      if model.oxygenType > 0,
         let oxygenData = VPDataBaseOperation.veepooSDKGetDeviceOxygenData(withDate: dateString, andTableID: tableID) as? [[String: Any]] {
        for item in oxygenData {
          guard let value = Self.number(item["oxygenValue"] ?? item["Oxygen"]), value.doubleValue > 0 else { continue }
          let time = item["Time"] as? String ?? item["time"] as? String ?? "12:00"
          records.append(record(type: "blood_oxygen", values: ["value": value], unit: "%", at: Self.parseDate("\(dateString) \(time)") ?? date))
        }
      }

      if model.temperatureType > 0,
         let temperatureData = VPDataBaseOperation.veepooSDKGetDeviceTemperatureData(withDate: dateString, andTableID: tableID) as? [[String: Any]] {
        for item in temperatureData {
          guard let value = Self.number(item["value"]), value.doubleValue > 0 else { continue }
          let hour = Self.number(item["hour"])?.intValue ?? 12
          let minute = Self.number(item["minute"])?.intValue ?? 0
          let at = Self.parseDate(String(format: "%@ %02d:%02d", dateString, hour, minute)) ?? date
          records.append(record(type: "body_temperature", values: ["value": value], unit: "℃", at: at))
        }
      }

      if model.hrvType > 0,
         let hrvData = VPDataBaseOperation.veepooSDKGetDeviceHrvData(withDate: dateString, andTableID: tableID) as? [[String: Any]] {
        for item in hrvData {
          guard let value = Self.number(item["hrvValue"] ?? item["HRV"]), value.doubleValue > 0 else { continue }
          let time = item["Time"] as? String ?? item["time"] as? String ?? "12:00"
          records.append(record(type: "hrv", values: ["value": value], unit: "ms", at: Self.parseDate("\(dateString) \(time)") ?? date))
        }
      }

      if model.bloodGlucoseType > 0,
         let glucoseData = VPDataBaseOperation.veepooSDKGetDeviceBloodGlucoseData(withDate: dateString, andTableID: tableID) as? [[String: Any]] {
        for item in glucoseData {
          let time = item["time"] as? String ?? "12:00"
          let base = Self.parseDate("\(dateString) \(time)") ?? date
          let values = item["bloodGlucoses"] as? [Any] ?? []
          for (index, raw) in values.enumerated() {
            guard let value = Self.number(raw), value.doubleValue > 0 else { continue }
            let at = Calendar.current.date(byAdding: .minute, value: index, to: base) ?? base
            records.append(record(type: "blood_glucose", values: ["value": value], unit: "mmol/L", at: at))
          }
        }
      }

      if w9Metrics.contains("ecg"),
         let ecgData = VPDataBaseOperation.veepooSDKGetDeviceOffStoreECG(withDate: dateString, andTableID: tableID) {
        for item in ecgData {
          guard item.state != "0", item.type != "4" else { continue }
          let values = ecgValues(item)
          guard !values.isEmpty else { continue }
          let itemDate = item.date ?? dateString
          guard let itemTime = item.testTime,
                let at = Self.parseDate(itemTime) ?? Self.parseDate("\(itemDate) \(itemTime)") else { continue }
          let waveform = Self.convertedEcgWaveform(item)
          records.append(record(
            type: "ecg",
            values: values,
            unit: "",
            at: at,
            samples: waveform.samples,
            rawVersion: waveform.rawVersion,
            origin: "watch_history"
          ))
        }
      }

      if model.bodyCompositionType > 0,
         let bodyData = VPDataBaseOperation.veepooSDKGetDeviceOffStoreBodyComposition(withDate: dateString, andTableID: tableID) {
        for item in bodyData {
          let values = bodyCompositionValues(item)
          guard !values.isEmpty else { continue }
          let itemDate = item.date
          let itemTime = item.testTime
          let at = Self.parseDate("\(itemDate) \(itemTime)") ?? date
          records.append(record(type: "body_composition", values: values, unit: "", at: at))
        }
      }

      if model.bloodAnalysisType > 0 {
        let bloodData = VPDataBaseOperation.veepooSDKGetDeviceBloodAnalysisData(withDate: dateString, andTableID: tableID) ?? []
        for item in bloodData {
          let groups: [(String, [String])] = [
            ("uricAcid", item.uricAcids),
            ("totalCholesterol", item.totalCholesterols),
            ("triglycerides", item.triglycerides),
            ("highDensityLipoprotein", item.highDensityLipoproteins),
            ("lowDensityLipoprotein", item.lowDensityLipoproteins),
          ]
          let count = groups.map { $0.1.count }.max() ?? 0
          let base = Self.parseDate("\(dateString) \(item.time)") ?? date
          for index in 0..<count {
            var values: [String: NSNumber] = [:]
            for (key, source) in groups where index < source.count {
              if let value = Self.number(source[index]), value.doubleValue > 0 { values[key] = value }
            }
            guard !values.isEmpty else { continue }
            let at = Calendar.current.date(byAdding: .minute, value: index, to: base) ?? base
            records.append(record(type: "blood_composition", values: values, unit: "", at: at))
          }
        }
      }
    }
    return Dictionary(grouping: records, by: { $0["id"] as? String ?? UUID().uuidString }).compactMap { $0.value.first }
  }

  private func emitRecord(
    type: String,
    values: [String: NSNumber],
    unit: String,
    samples: [NSNumber] = [],
    rawVersion: Int = 1
  ) {
    emit("healthRecord", record(
      type: type,
      values: values,
      unit: unit,
      at: Date(),
      samples: samples,
      rawVersion: rawVersion,
      origin: "app_measurement"
    ))
  }

  private func record(
    type: String,
    values: [String: NSNumber],
    unit: String,
    at: Date,
    samples: [NSNumber] = [],
    rawVersion: Int = 1,
    origin: String = "watch_history"
  ) -> [String: Any] {
    let timestamp = Self.isoFormatter.string(from: at)
    let deviceID = connectedRouteID ?? ""
    var payload: [String: Any] = [
      "id": "\(deviceID):\(type):\(timestamp)",
      "type": type,
      "values": values,
      "unit": unit,
      "measuredAt": timestamp,
      "timezone": Self.timezoneOffset(at: at),
      "deviceId": deviceID,
      "firmwareVersion": connected?.deviceVersion ?? "",
      "quality": "device_reported",
      "source": "wearable",
      "origin": origin,
      "rawVersion": rawVersion,
    ]
    if !samples.isEmpty { payload["samples"] = samples }
    return payload
  }

  private func ecgValues(_ model: VPECGTestDataModel) -> [String: NSNumber] {
    var values: [String: NSNumber] = [:]
    if let value = Self.number(model.aveHeart), value.doubleValue > 0 { values["meanHeartRate"] = value }
    if let value = Self.number(model.aveHrv), value.doubleValue > 0 { values["averageHRV"] = value }
    if let value = Self.number(model.aveQT), value.doubleValue > 0 { values["averageTimeInterval"] = value }
    if let value = Self.number(model.uploadFrequency ?? model.frequency),
       (50...1_000).contains(value.intValue) {
      values["sampleFrequency"] = value
    }
    return values
  }

  private static func convertedEcgWaveform(
    _ model: VPECGTestDataModel,
    from startIndex: Int = 0
  ) -> WearableEcgWaveformConversion {
    let gain = model.getGainValue()
    let ecgType = model.ecgType ?? ""
    let testType = model.type ?? ""
    return WearableEcgWaveformMapper.convert(
      signals: model.filterSignals,
      from: startIndex
    ) { value in
      Double(VPECGTestDataModel.convertToMv(
        withValue: CGFloat(value),
        ecgType: ecgType,
        testType: testType,
        gain: gain
      ))
    }
  }

  private func bodyCompositionValues(_ model: VPBodyCompositionValueModel) -> [String: NSNumber] {
    let source: [(String, Any)] = [
      ("BMI", model.bmi),
      ("bodyFatPercentage", model.bodyFatPercentage),
      ("fatMass", model.fatMass),
      ("muscleMass", model.muscleMass),
      ("bodyMoisture", model.bodyMoisture),
      ("boneMass", model.boneMass),
      ("basalMetabolism", model.basalMetabolicRate),
    ]
    return source.reduce(into: [:]) { result, entry in
      if let value = Self.number(entry.1), value.doubleValue > 0 { result[entry.0] = value }
    }
  }

  private func bloodAnalysisValues(_ model: VPBloodAnalysisResultModel) -> [String: NSNumber] {
    let source: [(String, Double)] = [
      ("uricAcid", model.uricAcidValue),
      ("totalCholesterol", model.totalCholesterolValue),
      ("triglycerides", model.triglycerideValue),
      ("highDensityLipoprotein", model.highDensityLipoproteinValue),
      ("lowDensityLipoprotein", model.lowDensityLipoproteinValue),
    ]
    return source.reduce(into: [:]) { result, entry in
      if entry.1 > 0 { result[entry.0] = NSNumber(value: entry.1) }
    }
  }

  private func profileInt(_ key: String, fallback: Int) -> Int {
    if let value = userProfile[key] as? NSNumber { return value.intValue }
    if let value = userProfile[key] as? String, let parsed = Int(value) { return parsed }
    return fallback
  }

  private func deviceDetails(_ device: VPPeripheralModel) -> [String: Any] {
    let deviceName = Self.displayName(device.deviceName)
    var details: [String: Any] = [
      "id": connectedRouteID ?? Self.routeIdentifier(device),
      "name": deviceName,
      "model": deviceName,
      "firmwareVersion": device.deviceVersion ?? "",
      "rssi": device.rssi.intValue,
    ]
    if let hardwareAddress = WearablePayloadMapper.hardwareAddress(device.deviceAddress) {
      details["hardwareAddress"] = hardwareAddress
    }
    if let batterySnapshot {
      let battery = batterySnapshot.payload
      details["battery"] = battery
      details["batteryValue"] = batterySnapshot.value
      details["batteryScale"] = batterySnapshot.scale
      details["batteryIsPercent"] = batterySnapshot.isPercent
      details["batteryChargeState"] = batterySnapshot.chargeState.rawValue
      details["batteryUpdatedAt"] = battery["updatedAt"]
      if let low = batterySnapshot.low {
        details["batteryLow"] = low
      }
      if let percent = batterySnapshot.percent {
        details["batteryPercent"] = percent
      }
    }
    return details
  }

  /// Keep CoreBluetooth UUID as the stable iOS routing key. The SDK-provided
  /// address is exposed separately as `hardwareAddress` for user display.
  private static func routeIdentifier(_ device: VPPeripheralModel) -> String {
    device.peripheral.identifier.uuidString
  }

  private static func isW9(_ rawName: String?) -> Bool {
    let name = displayName(rawName)
    return name.range(of: #"^(?:(?:SD[ _-]*WATCH|WATCH|SD)[ _-]+)?W9(?:[ _-]*(?:S|PRO))?(?:[ _-]+[0-9A-F]{4})?$"#,
                      options: [.regularExpression, .caseInsensitive]) != nil
  }

  private static func isW9S(_ rawName: String?) -> Bool {
    displayName(rawName).range(of: #"^(?:(?:SD[ _-]*WATCH|WATCH|SD)[ _-]+)?W9[ _-]*S(?:[ _-]+[0-9A-F]{4})?$"#,
                               options: [.regularExpression, .caseInsensitive]) != nil
  }

  private static func displayName(_ rawName: String?) -> String {
    let withoutControls = (rawName ?? "")
      .components(separatedBy: .controlCharacters)
      .joined()
      .replacingOccurrences(of: "\u{FFFD}", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let cleaned = withoutControls.replacingOccurrences(
      of: "\\s+",
      with: " ",
      options: .regularExpression
    )
    let normalized = cleaned.uppercased().replacingOccurrences(
      of: "[^A-Z0-9]",
      with: "",
      options: .regularExpression
    )
    if normalized == "W9S" || normalized == "SDWATCHW9S" { return "SD-Watch-W9S" }
    if normalized == "W9PRO" || normalized == "SDWATCHW9PRO" { return "SD-Watch-W9Pro" }
    if normalized == "W9" || normalized == "SDWATCHW9" { return "SD-Watch-W9" }
    return cleaned.isEmpty ? "未知设备" : cleaned
  }

  private func emit(_ type: String, _ payload: [String: Any]) {
    let scope = type == "capabilitiesUpdated" ? w9HealthScope : nil
    events?.emit(type: type, payload: payload, historyScope: scope)
  }

  private static func autoMeasureName(_ type: VPAutoMonitTestType) -> String? {
    switch type {
    case .heartRate: "heartRate"
    case .bloodPressure: "bloodPressure"
    case .bloodGlucose: "bloodGlucose"
    case .bloodOxygen: "bloodOxygen"
    case .bodyTemperature: "bodyTemperature"
    case .stress: "stress"
    case .HRV: "hrv"
    case .bloodComponents: "bloodComponents"
    case .lorentz: nil
    @unknown default: nil
    }
  }

  private static func supportsHeartWarning(_ model: VPPeripheralModel) -> Bool {
    var bytes = [UInt8](repeating: 0, count: max(model.deviceFuctionData.count, 20))
    model.deviceFuctionData.copyBytes(to: &bytes, count: min(model.deviceFuctionData.count, bytes.count))
    return bytes.count > 10 && bytes[10] == 1
  }

  private static func supportsCamera(_ model: VPPeripheralModel) -> Bool {
    var bytes = [UInt8](repeating: 0, count: max(model.deviceFuctionData.count, 20))
    model.deviceFuctionData.copyBytes(to: &bytes, count: min(model.deviceFuctionData.count, bytes.count))
    return bytes.count > 6 && bytes[6] == 1
  }

  private func readNotificationSettings(_ result: @escaping FlutterResult) {
    let entries = Array(Self.notificationTypes)
    var values: [String: Any] = ["supportedKeys": entries.map(\.key)]
    func read(_ index: Int) {
      if index >= entries.count {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
          values["notificationAccess"] = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
          DispatchQueue.main.async { result(values) }
        }
        return
      }
      let entry = entries[index]
      manager.peripheralManage.veepooSDKSettingMessageType(entry.value, settingState: .readFunctionState) { state in
        if state == .functionCompleteUnknown {
          if let supported = values["supportedKeys"] as? [String] {
            values["supportedKeys"] = supported.filter { $0 != entry.key }
          }
        } else if state == .functionCompleteFailure {
          result(FlutterError(code: "NOTIFICATION_READ_FAILED", message: "消息通知设置暂时无法读取", details: nil))
          return
        } else {
          values[entry.key] = state == .functionCompleteOpen
        }
        read(index + 1)
      }
    }
    read(0)
  }

  private static let notificationTypes: [(key: String, value: VPSettingMessageSwitchType)] = [
    ("incomingCall", .settingCall),
    ("sms", .settingSMS),
    ("wechat", .settingWechat),
    ("qq", .settingQQ),
    ("whatsapp", .settingwhatsapp),
    ("dingtalk", .settingDingTalk),
    ("wecom", .settingWeChatWork),
    ("tiktok", .settingOtherTikTok),
    ("telegram", .settingOtherTelegram),
    ("otherApps", .settingOtherPlatform),
  ]

  private func readScreenSettings(_ result: @escaping FlutterResult) {
    guard let model = connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    var payload: [String: Any] = [
      "brightness": 1,
      "maximumBrightness": 1,
      "automaticBrightness": false,
      "raiseToWakeEnabled": false,
      "raiseToWakeSupported": Self.supportsRaiseHand(model),
      "raiseToWakeCustomTimeSupported": Self.supportsRaiseHand(model),
    ]
    func readRaiseHand() {
      guard Self.supportsRaiseHand(model) else {
        result(payload)
        return
      }
      manager.peripheralManage.veepooSDKSettingRaiseHand(
        with: VPDeviceRaiseHandModel(),
        settingMode: 2,
        successResult: { [weak self] value in
          guard let value else {
            result(FlutterError(code: "SCREEN_READ_FAILED", message: "抬腕亮屏设置暂时无法读取", details: nil))
            return
          }
          self?.screenRaiseHandModel = value
          payload["raiseToWakeEnabled"] = value.raiseHandState > 0
          payload["raiseToWakeStartMinutes"] = Int(value.raiseHandStartHour * 60 + value.raiseHandStartMinute)
          payload["raiseToWakeEndMinutes"] = Int(value.raiseHandEndHour * 60 + value.raiseHandEndMinute)
          payload["raiseToWakeSensitivity"] = Int(value.sensitive)
          payload["raiseToWakeCustomTimeSupported"] = value.defaultSensitive > 0
          result(payload)
        },
        failureResult: {
          result(FlutterError(code: "SCREEN_READ_FAILED", message: "抬腕亮屏设置暂时无法读取", details: nil))
        }
      )
    }
    func readDuration() {
      guard model.screenDurationType > 0 else {
        readRaiseHand()
        return
      }
      manager.peripheralManage.veepooSDKSettingScreenDuration(
        VPScreenDurationModel(),
        settingMode: 2,
        successResult: { [weak self] value in
          guard let value else {
            result(FlutterError(code: "SCREEN_READ_FAILED", message: "亮屏时长暂时无法读取", details: nil))
            return
          }
          self?.screenDurationModel = value
          payload["durationSeconds"] = value.currentDuration
          payload["minimumDurationSeconds"] = value.minDuration
          payload["maximumDurationSeconds"] = value.maxDuration
          readRaiseHand()
        },
        failureResult: {
          result(FlutterError(code: "SCREEN_READ_FAILED", message: "亮屏时长暂时无法读取", details: nil))
        }
      )
    }
    guard Self.supportsBrightness(model) else {
      readDuration()
      return
    }
    manager.peripheralManage.veepooSDKSettingBright(
      with: VPDeviceBrightModel(),
      settingMode: 2,
      successResult: { [weak self] value in
        guard let value else {
          result(FlutterError(code: "SCREEN_READ_FAILED", message: "屏幕亮度暂时无法读取", details: nil))
          return
        }
        self?.screenBrightModel = value
        payload["brightness"] = value.otherBrightValue
        payload["maximumBrightness"] = max(value.maxBrightValue, 1)
        payload["automaticBrightness"] = value.isAutomatic
        readDuration()
      },
      failureResult: {
        result(FlutterError(code: "SCREEN_READ_FAILED", message: "屏幕亮度暂时无法读取", details: nil))
      }
    )
  }

  private func writeScreenSettings(_ values: [String: Any], result: @escaping FlutterResult) {
    guard let model = connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    func writeRaiseHand() {
      guard Self.supportsRaiseHand(model) else {
        result(nil)
        return
      }
      let start = (values["raiseToWakeStartMinutes"] as? NSNumber)?.intValue ?? 0
      let end = (values["raiseToWakeEndMinutes"] as? NSNumber)?.intValue ?? 1439
      let enabled = values["raiseToWakeEnabled"] as? Bool ?? false
      let sensitivity = (values["raiseToWakeSensitivity"] as? NSNumber)?.intValue ?? Int(screenRaiseHandModel?.sensitive ?? 0)
      let setting = VPDeviceRaiseHandModel(
        raiseHandStartHour: UInt(start / 60),
        raiseHandStartMinute: UInt(start % 60),
        raiseHandEndHour: UInt(end / 60),
        raiseHandEndMinute: UInt(end % 60),
        raiseHandState: enabled ? 1 : 0,
        raiseHandSensitive: UInt(max(sensitivity, 0))
      )
      manager.peripheralManage.veepooSDKSettingRaiseHand(
        with: setting,
        settingMode: enabled ? 1 : 0,
        successResult: { [weak self] value in self?.screenRaiseHandModel = value; result(nil) },
        failureResult: { result(FlutterError(code: "SCREEN_WRITE_FAILED", message: "抬腕亮屏设置保存失败", details: nil)) }
      )
    }
    func writeDuration() {
      guard model.screenDurationType > 0, let setting = screenDurationModel,
            let requested = (values["durationSeconds"] as? NSNumber)?.intValue else {
        writeRaiseHand()
        return
      }
      setting.currentDuration = WearablePayloadMapper.clamp(requested, minimum: setting.minDuration, maximum: setting.maxDuration)
      manager.peripheralManage.veepooSDKSettingScreenDuration(
        setting,
        settingMode: 1,
        successResult: { [weak self] value in self?.screenDurationModel = value; writeRaiseHand() },
        failureResult: { result(FlutterError(code: "SCREEN_WRITE_FAILED", message: "亮屏时长保存失败", details: nil)) }
      )
    }
    guard Self.supportsBrightness(model), let setting = screenBrightModel else {
      writeDuration()
      return
    }
    let maximum = max(setting.maxBrightValue, 1)
    let requested = (values["brightness"] as? NSNumber)?.intValue ?? setting.otherBrightValue
    setting.otherBrightValue = WearablePayloadMapper.clamp(requested, minimum: 1, maximum: maximum)
    setting.firstBrightValue = min(setting.firstBrightValue, maximum)
    setting.isAutomatic = values["automaticBrightness"] as? Bool ?? setting.isAutomatic
    manager.peripheralManage.veepooSDKSettingBright(
      with: setting,
      settingMode: 1,
      successResult: { [weak self] value in self?.screenBrightModel = value; writeDuration() },
      failureResult: { result(FlutterError(code: "SCREEN_WRITE_FAILED", message: "屏幕亮度保存失败", details: nil)) }
    )
  }

  private static func functionBytes(_ model: VPPeripheralModel) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: max(model.deviceFuctionData.count, 20))
    model.deviceFuctionData.copyBytes(to: &bytes, count: min(model.deviceFuctionData.count, bytes.count))
    return bytes
  }

  private static func supportsRaiseHand(_ model: VPPeripheralModel) -> Bool {
    let bytes = functionBytes(model)
    return bytes.count > 11 && bytes[11] == 1
  }

  private static func supportsBrightness(_ model: VPPeripheralModel) -> Bool {
    let bytes = functionBytes(model)
    return bytes.count > 13 && bytes[13] == 1
  }

  private static func supportsLongSeat(_ model: VPPeripheralModel) -> Bool {
    let bytes = functionBytes(model)
    return bytes.count > 3 && bytes[3] == 1
  }

  private enum AlarmKind {
    case standard
    case text
  }

  private static func alarmKind(_ model: VPPeripheralModel) -> AlarmKind? {
    let bytes = functionBytes(model)
    guard bytes.count > 17 else { return nil }
    switch bytes[17] {
    case 1...4: return .standard
    case 5...6: return .text
    default: return nil
    }
  }

  private func readLongSeat(_ result: @escaping FlutterResult) {
    guard let model = connected, Self.supportsLongSeat(model) else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持久坐提醒", details: nil))
      return
    }
    manager.peripheralManage.veepooSDKSettingDeviceLongSeat(
      with: VPDeviceLongSeatModel(),
      settingMode: 2,
      successResult: { value in
        guard let value else {
          result(FlutterError(code: "REMINDER_READ_FAILED", message: "健康提醒暂时无法读取", details: nil))
          return
        }
        result(["items": [[
          "id": "sedentary",
          "label": "久坐提醒",
          "enabled": value.longSeatState > 0,
          "startMinutes": Int(value.longSeatStartHour * 60 + value.longSeatStartMinute),
          "endMinutes": Int(value.longSeatEndHour * 60 + value.longSeatEndMinute),
          "intervalMinutes": Int(value.longSeatGateValue),
        ]]])
      },
      failureResult: { result(FlutterError(code: "REMINDER_READ_FAILED", message: "健康提醒暂时无法读取", details: nil)) }
    )
  }

  private func writeLongSeat(_ values: [String: Any], result: @escaping FlutterResult) {
    guard let device = connected, Self.supportsLongSeat(device) else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持久坐提醒", details: nil))
      return
    }
    let start = (values["startMinutes"] as? NSNumber)?.intValue ?? 480
    let end = (values["endMinutes"] as? NSNumber)?.intValue ?? 1320
    let interval = WearablePayloadMapper.clamp((values["intervalMinutes"] as? NSNumber)?.intValue ?? 60, minimum: 30, maximum: 240)
    guard end > start, end - start > interval else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "结束时间必须晚于开始时间，并大于提醒间隔", details: nil))
      return
    }
    let enabled = values["enabled"] as? Bool ?? false
    let model = VPDeviceLongSeatModel(
      longSeatStartHour: UInt(start / 60),
      longSeatStartMinute: UInt(start % 60),
      longSeatEndHour: UInt(end / 60),
      longSeatEndMinute: UInt(end % 60),
      longSeatGateValue: UInt(interval),
      longSeatState: enabled ? 1 : 0
    )
    manager.peripheralManage.veepooSDKSettingDeviceLongSeat(
      with: model,
      settingMode: enabled ? 1 : 0,
      successResult: { _ in result(nil) },
      failureResult: { result(FlutterError(code: "REMINDER_WRITE_FAILED", message: "健康提醒保存失败", details: nil)) }
    )
  }

  private func readWorldClocks(_ result: @escaping FlutterResult) {
    guard connected?.worldClockType ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持世界时钟", details: nil))
      return
    }
    manager.peripheralManage.veepooSDKWorldClockRead(with: worldClockModels) { [weak self] success, models in
      guard let self else { return }
      guard success else {
        result(FlutterError(code: "WORLD_CLOCK_READ_FAILED", message: "世界时钟暂时无法读取", details: nil))
        return
      }
      self.worldClockModels = models ?? []
      result(["items": self.worldClockModels.map(Self.worldClockPayload)])
    }
  }

  private func writeWorldClock(_ values: [String: Any], result: @escaping FlutterResult) {
    guard connected?.worldClockType ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持世界时钟", details: nil))
      return
    }
    let operation = values["operation"] as? String ?? "add"
    if operation == "delete" {
      let id = (values["id"] as? NSNumber)?.intValue ?? Int(values["id"] as? String ?? "") ?? 0
      guard (1...10).contains(id) else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "世界时钟编号无效", details: nil))
        return
      }
      manager.peripheralManage.veepooSDKWorldClockDelete(withID: UInt8(id)) { [weak self] success in
        if success {
          self?.worldClockModels.removeAll { $0.dataID == UInt8(id) }
          result(nil)
        } else {
          result(FlutterError(code: "WORLD_CLOCK_WRITE_FAILED", message: "世界时钟删除失败", details: nil))
        }
      }
      return
    }
    guard worldClockModels.count < 10 else {
      result(FlutterError(code: "WORLD_CLOCK_FULL", message: "世界时钟已满", details: nil))
      return
    }
    let city = WearablePayloadMapper.safeLabel(values["city"] as? String ?? "", limit: 18)
    guard !city.isEmpty else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "城市名称不能为空", details: nil))
      return
    }
    let offset = (values["utcOffsetMinutes"] as? NSNumber)?.intValue ?? 0
    guard offset % 15 == 0, (-720...840).contains(offset) else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "时区必须是 15 分钟的整数倍", details: nil))
      return
    }
    let model = VPWorldClockModel()
    model.cityName = city
    model.dataID = UInt8((1...10).first { id in !worldClockModels.contains { $0.dataID == UInt8(id) } } ?? 1)
    model.standardTimeZoneDiffer = NSNumber(value: Int8(offset / 15))
    manager.peripheralManage.veepooSDKWorldClockAdd(with: model) { [weak self] success in
      if success {
        self?.worldClockModels.append(model)
        result(nil)
      } else {
        result(FlutterError(code: "WORLD_CLOCK_WRITE_FAILED", message: "世界时钟添加失败", details: nil))
      }
    }
  }

  private static func worldClockPayload(_ model: VPWorldClockModel) -> [String: Any] {
    [
      "id": Int(model.dataID),
      "city": model.cityName,
      "utcOffsetMinutes": model.standardTimeZoneDiffer.intValue * 15,
    ]
  }

  private func readContacts(_ result: @escaping FlutterResult) {
    guard connected?.contactType ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持联系人", details: nil))
      return
    }
    manager.peripheralManage.veepooSDKSettingDeviceContacts(with: .read, opModel: VPDeviceContactsModel(), toID: 0) { state, models in
      switch state {
      case .complete:
        result(["items": (models ?? []).map(Self.contactPayload)])
      case .noFunction:
        result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持联系人", details: nil))
      case .failure:
        result(FlutterError(code: "CONTACT_READ_FAILED", message: "联系人暂时无法读取", details: nil))
      case .reading:
        break
      @unknown default:
        result(FlutterError(code: "CONTACT_READ_FAILED", message: "联系人暂时无法读取", details: nil))
      }
    }
  }

  private func writeContact(_ values: [String: Any], result: @escaping FlutterResult) {
    guard connected?.contactType ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持联系人", details: nil))
      return
    }
    let operation = values["operation"] as? String ?? "add"
    let model = VPDeviceContactsModel()
    let contactID = (values["id"] as? NSNumber)?.intValue ?? Int(values["id"] as? String ?? "") ?? 0
    model.contactID = Int32(clamping: contactID)
    model.nickName = WearablePayloadMapper.safeLabel(values["name"] as? String ?? "", limit: 20)
    model.phoneNumber = (values["phone"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    model.isSOS = values["isEmergency"] as? Bool ?? false
    let code: VPDeviceContactsOpCode
    switch operation {
    case "delete":
      guard model.contactID > 0 else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "联系人编号无效", details: nil))
        return
      }
      code = .delete
    case "emergency":
      guard model.contactID > 0 else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "联系人编号无效", details: nil))
        return
      }
      code = .edit
    default:
      guard !model.nickName.isEmpty, !model.phoneNumber.isEmpty else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "联系人姓名和电话不能为空", details: nil))
        return
      }
      code = .add
    }
    manager.peripheralManage.veepooSDKSettingDeviceContacts(with: code, opModel: model, toID: 0) { state, _ in
      switch state {
      case .complete: result(nil)
      case .noFunction: result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持联系人", details: nil))
      case .failure: result(FlutterError(code: "CONTACT_WRITE_FAILED", message: "联系人保存失败", details: nil))
      case .reading: break
      @unknown default: result(FlutterError(code: "CONTACT_WRITE_FAILED", message: "联系人保存失败", details: nil))
      }
    }
  }

  private static func contactPayload(_ model: VPDeviceContactsModel) -> [String: Any] {
    [
      "id": model.contactID,
      "name": model.nickName,
      "phone": model.phoneNumber,
      "isEmergency": model.isSOS,
      "supportsEmergency": true,
    ]
  }

  private func readAlarms(_ result: @escaping FlutterResult) {
    guard let device = connected, let kind = Self.alarmKind(device) else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持可管理闹钟", details: nil))
      return
    }
    switch kind {
    case .standard:
      manager.peripheralManage.veepooSDKSettingDeviceNewAlarm(
        with: VPDeviceNewAlarmModel(),
        settingMode: 2,
        successResult: { alarms in
          result(["items": (alarms as? [VPDeviceNewAlarmModel] ?? []).map(Self.standardAlarmPayload)])
        },
        failureResult: {
          result(FlutterError(code: "ALARM_READ_FAILED", message: "闹钟暂时无法读取", details: nil))
        }
      )
    case .text:
      manager.peripheralManage.veepooSDKSettingDeviceTextAlarm(
        with: VPDeviceTextAlarmModel(),
        settingMode: .read,
        successResult: { alarms in
          result(["items": (alarms as? [VPDeviceTextAlarmModel] ?? []).map(Self.textAlarmPayload)])
        },
        failureResult: {
          result(FlutterError(code: "ALARM_READ_FAILED", message: "闹钟暂时无法读取", details: nil))
        }
      )
    }
  }

  private func writeAlarm(_ values: [String: Any], result: @escaping FlutterResult) {
    guard let device = connected, let kind = Self.alarmKind(device) else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持可管理闹钟", details: nil))
      return
    }
    let operation = values["operation"] as? String ?? "add"
    let hour = WearablePayloadMapper.clamp((values["hour"] as? NSNumber)?.intValue ?? 8, minimum: 0, maximum: 23)
    let minute = WearablePayloadMapper.clamp((values["minute"] as? NSNumber)?.intValue ?? 0, minimum: 0, maximum: 59)
    let days = Set((values["repeatDays"] as? [NSNumber] ?? []).map(\.intValue))
    let repeatState = String(WearablePayloadMapper.repeatMask(days: days))
    let alarmID = values["id"] as? String ?? (values["id"] as? NSNumber)?.stringValue
    if operation != "add", alarmID?.isEmpty != false {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "闹钟编号无效", details: nil))
      return
    }

    switch kind {
    case .standard:
      let model = VPDeviceNewAlarmModel()
      model.alarmID = alarmID ?? model.alarmID
      model.alarmHour = String(format: "%02d", hour)
      model.alarmMinute = String(format: "%02d", minute)
      model.alarmState = (values["enabled"] as? Bool ?? true) ? "1" : "0"
      model.repeatState = repeatState
      model.alarmScene = values["scene"] as? String ?? "0"
      model.alarmDate = days.isEmpty ? Self.nextAlarmDate(hour: hour, minute: minute) : "0000-00-00"
      manager.peripheralManage.veepooSDKSettingDeviceNewAlarm(
        with: model,
        settingMode: operation == "delete" ? 0 : 1,
        successResult: { _ in result(nil) },
        failureResult: {
          result(FlutterError(code: "ALARM_WRITE_FAILED", message: operation == "delete" ? "闹钟删除失败" : "闹钟保存失败", details: nil))
        }
      )
    case .text:
      let model = VPDeviceTextAlarmModel()
      model.alarmID = alarmID ?? model.alarmID
      model.alarmHour = String(format: "%02d", hour)
      model.alarmMinute = String(format: "%02d", minute)
      model.alarmState = (values["enabled"] as? Bool ?? true) ? "1" : "0"
      model.repeatState = repeatState
      model.alarmText = WearablePayloadMapper.safeLabel(values["label"] as? String ?? "闹钟", limit: 60)
      manager.peripheralManage.veepooSDKSettingDeviceTextAlarm(
        with: model,
        settingMode: operation == "delete" ? .delete : .addOrChange,
        successResult: { _ in result(nil) },
        failureResult: {
          result(FlutterError(code: "ALARM_WRITE_FAILED", message: operation == "delete" ? "闹钟删除失败" : "闹钟保存失败", details: nil))
        }
      )
    }
  }

  private static func standardAlarmPayload(_ model: VPDeviceNewAlarmModel) -> [String: Any] {
    let mask = UInt8(model.repeatState) ?? 0
    return [
      "id": model.alarmID ?? "",
      "hour": Int(model.alarmHour) ?? 0,
      "minute": Int(model.alarmMinute) ?? 0,
      "enabled": model.alarmState == "1",
      "label": "闹钟",
      "repeatDays": WearablePayloadMapper.repeatDays(mask: mask),
      "scene": model.alarmScene ?? "",
      "date": model.alarmDate ?? "",
    ]
  }

  private static func textAlarmPayload(_ model: VPDeviceTextAlarmModel) -> [String: Any] {
    let mask = UInt8(model.repeatState) ?? 0
    return [
      "id": model.alarmID,
      "hour": Int(model.alarmHour) ?? 0,
      "minute": Int(model.alarmMinute) ?? 0,
      "enabled": model.alarmState == "1",
      "label": model.alarmText,
      "repeatDays": WearablePayloadMapper.repeatDays(mask: mask),
    ]
  }

  private static func nextAlarmDate(hour: Int, minute: Int) -> String {
    let calendar = Calendar.current
    let now = Date()
    let candidate = calendar.nextDate(
      after: now,
      matching: DateComponents(hour: hour, minute: minute),
      matchingPolicy: .nextTime
    ) ?? calendar.date(byAdding: .day, value: 1, to: now) ?? now
    return dayFormatter.string(from: candidate)
  }

  private func readWeather(_ result: @escaping FlutterResult) {
    guard connected?.weatherType ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持天气", details: nil))
      return
    }
    VPWeatherHandle.share().readWeatherInfo { [weak self] state, config in
      guard let self else { return }
      guard state == .success, let config else {
        result(FlutterError(code: "WEATHER_READ_FAILED", message: "天气设置暂时无法读取", details: nil))
        return
      }
      self.weatherConfigModel = config
      let cached = VPWeatherServerModel.lastSave()
      result([
        "enabled": config.switchState == 1,
        "useCelsius": config.weatherUnit == 0,
        "city": cached.city,
        "updatedAt": Self.weatherTimestamp(cached.update),
      ])
    }
  }

  private func writeWeather(_ values: [String: Any], result: @escaping FlutterResult) {
    guard connected?.weatherType ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持天气", details: nil))
      return
    }
    let config = weatherConfigModel ?? VPWeatherConfigModel()
    config.switchState = (values["enabled"] as? Bool ?? true) ? 1 : 0
    config.weatherUnit = (values["useCelsius"] as? Bool ?? true) ? 0 : 1
    VPWeatherHandle.share().settingWeatherInfo(config) { [weak self] state in
      guard let self else { return }
      guard state == .success else {
        result(FlutterError(code: "WEATHER_WRITE_FAILED", message: "天气设置保存失败", details: nil))
        return
      }
      self.weatherConfigModel = config
      guard values["operation"] as? String == "sync" else {
        result(nil)
        return
      }
      guard let server = Self.weatherServerModel(values) else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "天气数据不完整", details: nil))
        return
      }
      guard server.weatherValid(withWeatherType: Int32(self.connected?.weatherType ?? 0)) else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "天气数据与当前戒指不兼容", details: nil))
        return
      }
      VPWeatherHandle.share().syncWeatherDataToDevice(with: server) { state in
        if state == .success {
          server.save()
          result(nil)
        } else {
          result(FlutterError(code: "WEATHER_SYNC_FAILED", message: "天气同步到戒指失败", details: nil))
        }
      }
    }
  }

  private static func weatherServerModel(_ values: [String: Any]) -> VPWeatherServerModel? {
    let city = (values["city"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let hourlyValues = values["hourly"] as? [[String: Any]] ?? []
    let dailyValues = values["daily"] as? [[String: Any]] ?? []
    guard !city.isEmpty, !hourlyValues.isEmpty, !dailyValues.isEmpty else { return nil }
    let server = VPWeatherServerModel()
    server.city = WearablePayloadMapper.safeLabel(city, limit: 30)
    server.update = weatherDateTimeFormatter.string(from: weatherDate(values["updatedAt"]))
    server.type = 1
    server.hourly = hourlyValues.prefix(24).map { item in
      let model = VPWeatherServerHourlyModel()
      model.time = weatherDateTimeFormatter.string(from: weatherDate(item["time"]))
      model.temp = WearablePayloadMapper.fahrenheit(celsius: number(item["temperatureC"])?.doubleValue ?? 0)
      model.uvi = number(item["uvIndex"]) ?? 0
      model.code = number(item["weatherCode"])?.int32Value ?? 0
      model.wind_sc = item["windLevel"] as? String ?? "0"
      model.vis = NSNumber(value: (number(item["visibilityMeters"])?.doubleValue ?? 0) / 1_000)
      return model
    }
    server.forecast = dailyValues.prefix(7).map { item in
      let model = VPWeatherServerForecastModel()
      model.date = dayFormatter.string(from: weatherDate(item["time"]))
      model.maxTemp = WearablePayloadMapper.fahrenheit(celsius: number(item["maximumC"])?.doubleValue ?? 0)
      model.minTemp = WearablePayloadMapper.fahrenheit(celsius: number(item["minimumC"])?.doubleValue ?? 0)
      model.uvi = number(item["uvIndex"]) ?? 0
      model.dayCode = number(item["dayWeatherCode"]) ?? 0
      model.nightCode = number(item["nightWeatherCode"]) ?? 0
      model.wind_sc = item["windLevel"] as? String ?? "0"
      model.vis = NSNumber(value: (number(item["visibilityMeters"])?.doubleValue ?? 0) / 1_000)
      return model
    }
    return server
  }

  private static func weatherDate(_ value: Any?) -> Date {
    let milliseconds = number(value)?.doubleValue ?? Date().timeIntervalSince1970 * 1_000
    return Date(timeIntervalSince1970: milliseconds / 1_000)
  }

  private static func weatherTimestamp(_ value: String?) -> Int64 {
    guard let value, let date = weatherDateTimeFormatter.date(from: value) else { return 0 }
    return Int64(date.timeIntervalSince1970 * 1_000)
  }

  private func readHealthAssessment(_ result: @escaping FlutterResult) {
    guard let device = connected, device.funcAssessmentType.rawValue > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持辅助评估设置", details: nil))
      return
    }
    manager.peripheralManage.veepooSDK_readFuncAssessment { models in
      guard let models else {
        result(FlutterError(code: "ASSESSMENT_READ_FAILED", message: "辅助评估设置暂时无法读取", details: nil))
        return
      }
      result(["items": models.compactMap(Self.healthAssessmentPayload)])
    }
  }

  private func writeHealthAssessment(_ values: [String: Any], result: @escaping FlutterResult) {
    guard let device = connected, device.funcAssessmentType.rawValue > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持辅助评估设置", details: nil))
      return
    }
    guard let type = Self.healthAssessmentType(values["id"] as? String ?? "") else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "辅助评估类型无效", details: nil))
      return
    }
    manager.peripheralManage.veepooSDK_setFuncAssessment(
      with: type,
      open: values["enabled"] as? Bool ?? false
    ) { success in
      success ? result(nil) : result(FlutterError(code: "ASSESSMENT_WRITE_FAILED", message: "辅助评估设置保存失败", details: nil))
    }
  }

  private static func healthAssessmentPayload(_ model: VPHealthFunctionModel) -> [String: Any]? {
    guard model.support else { return nil }
    let value: (String, String)? = switch model.type {
    case .bloodGlucose: ("blood_glucose", "血糖辅助评估")
    case .bloodComp: ("blood_composition", "血液成分辅助评估")
    case .bodyComp: ("body_composition", "身体成分辅助评估")
    default: nil
    }
    guard let value else { return nil }
    return ["id": value.0, "label": value.1, "enabled": model.open]
  }

  private static func healthAssessmentType(_ value: String) -> VPFuncAssessmentType? {
    switch value {
    case "blood_glucose": .bloodGlucose
    case "blood_composition": .bloodComp
    case "body_composition": .bodyComp
    default: nil
    }
  }

  private func readPhoneCalls(_ result: @escaping FlutterResult) {
    guard connected?.deviceBTInfoData.count ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持蓝牙通话", details: nil))
      return
    }
    result(phoneCallState)
  }

  private func writePhoneCalls(_ values: [String: Any], result: @escaping FlutterResult) {
    guard connected?.deviceBTInfoData.count ?? 0 > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持蓝牙通话", details: nil))
      return
    }
    guard values["enabled"] as? Bool == true else {
      result(FlutterError(code: "FEATURE_UNAVAILABLE", message: "请在戒指或手机蓝牙设置中断开通话连接", details: nil))
      return
    }
    phoneCallState["connectionStatus"] = "broadcasting"
    manager.peripheralManage.veepooSDK_openDeviceBTSwitch()
    result(nil)
  }

  private func readWatchFaces(_ result: @escaping FlutterResult) {
    guard let device = connected,
      let expectedSession = watchFaceSessionGate.currentSession,
      device.dialCount > 0 || device.marketDialCount > 0 || device.photoDialCount > 0
    else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持表盘管理", details: nil))
      return
    }
    func finish(_ marketModel: VPDeviceMarketDialModel?) {
      self.manager.peripheralManage.veepooSDKSettingDeviceScreenStyle(
        0,
        settingMode: 2,
        dialType: .default
      ) { dialType, style, success in
        guard self.watchFaceSessionGate.accepts(expectedSession) else {
          result(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘读取结果已丢弃", details: nil))
          return
        }
        guard success else {
          result(FlutterError(code: "WATCH_FACE_READ_FAILED", message: "表盘信息暂时无法读取", details: nil))
          return
        }
        var payload: [String: Any] = [
          "items": WearablePayloadMapper.watchFaceEntries(
            defaultCount: Int(device.dialCount),
            marketCount: Int(device.marketDialCount),
            photoCount: Int(device.photoDialCount),
            marketInstalled: (marketModel?.imageId ?? 0) > 0,
            currentType: Int(dialType.rawValue),
            currentStyle: Int(style)
          ),
          "onlineMarketSupported": false,
        ]
        if let marketModel,
           let screen = WearablePayloadMapper.screenSize(deviceShape: marketModel.deviceShape),
           marketModel.binProtocol > 0,
           marketModel.length > 0,
           device.deviceNumber > 0,
           !device.deviceTestVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let profile = self.watchFaceProfilePayload(device: device, marketModel: marketModel, screen: screen) {
          payload.merge(profile) { _, new in new }
        }
        result(payload)
      }
    }
    guard device.marketDialCount > 0 else {
      finish(nil)
      return
    }
    readMarketDialModel { model, error in
      guard error == nil, self.watchFaceSessionGate.accepts(expectedSession) else {
        result(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘读取结果已丢弃", details: error?.localizedDescription))
        return
      }
      finish(model)
    }
  }

  func getWatchFaceProfile(_ result: @escaping FlutterResult) {
    guard let device = connected, device.marketDialCount > 0 else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持在线表盘", details: nil))
      return
    }
    readMarketDialModel { [weak self] model, error in
      guard let self else { return }
      guard error == nil,
            let model,
            model.binProtocol > 0,
            model.length > 0,
            let screen = WearablePayloadMapper.screenSize(deviceShape: model.deviceShape),
            device.deviceNumber > 0,
            !device.deviceTestVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        result(FlutterError(
          code: "WATCH_FACE_PROFILE_INVALID",
          message: "戒指返回的在线表盘规格不完整",
          details: error?.localizedDescription
        ))
        return
      }
      guard let payload = self.watchFaceProfilePayload(
        device: device,
        marketModel: model,
        screen: screen
      ) else {
        result(FlutterError(
          code: "WATCH_FACE_PROFILE_INVALID",
          message: "戒指返回的在线表盘身份或规格不完整",
          details: nil
        ))
        return
      }
      result(payload)
    }
  }

  func getNativeWatchFaceCatalog(_ result: @escaping FlutterResult) {
    guard let device = connected,
      device.marketDialCount > 0,
      let expectedSession = watchFaceSessionGate.currentSession
    else {
      result(FlutterError(
        code: "FEATURE_UNSUPPORTED",
        message: "当前戒指不支持在线表盘",
        details: nil
      ))
      return
    }
    if deferDeviceOperationUntilBatteryIdle(
      execute: { [weak self] in self?.getNativeWatchFaceCatalog(result) },
      cancel: {
        result(FlutterError(
          code: "NOT_CONNECTED",
          message: "戒指连接已断开，表盘目录读取已取消",
          details: nil
        ))
      },
      rejectAsBusy: {
        result(FlutterError(
          code: "DEVICE_BUSY",
          message: "戒指正在处理其他操作，请稍后重试",
          details: nil
        ))
      }
    ) {
      return
    }
    guard !watchFaceTransferGate.isInFlight else {
      result(FlutterError(
        code: "DEVICE_BUSY",
        message: "戒指正在传送表盘，请稍后重试",
        details: nil
      ))
      return
    }

    readMarketDialModel(forceRefresh: true) { [weak self] deviceModel, readError in
      guard let self else { return }
      guard self.watchFaceSessionGate.accepts(expectedSession) else {
        result(FlutterError(
          code: "DEVICE_CHANGED",
          message: "连接设备已变化，表盘目录结果已丢弃",
          details: nil
        ))
        return
      }
      guard readError == nil, let deviceModel else {
        result(FlutterError(
          code: "WATCH_FACE_PROFILE_READ_FAILED",
          message: "无法读取戒指的表盘规格",
          details: readError?.localizedDescription
        ))
        return
      }

      let requestToken = self.nativeMarketDialCatalogGate.begin(
        session: expectedSession
      )
      var finished = false
      var timeout: DispatchWorkItem?
      func finish(_ payload: [[String: Any]]?, error: FlutterError?) {
        guard Thread.isMainThread else {
          DispatchQueue.main.async { finish(payload, error: error) }
          return
        }
        guard !finished else { return }
        finished = true
        timeout?.cancel()
        if error != nil {
          _ = self.nativeMarketDialCatalogGate.cancel(requestToken)
        }
        if let error {
          result(error)
        } else {
          result(payload ?? [])
        }
      }
      timeout = DispatchWorkItem {
        finish(nil, error: FlutterError(
          code: "WATCH_FACE_CATALOG_TIMEOUT",
          message: "表盘目录读取超时，请稍后重试",
          details: nil
        ))
      }
      if let timeout {
        DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: timeout)
      }

      VPMarketDialManager.share().getVeepooServerAllMarketDials(
        withDeviceInfo: deviceModel,
        success: { [weak self] response in
          DispatchQueue.main.async {
            guard let self else { return }
            guard self.watchFaceSessionGate.accepts(expectedSession),
              self.nativeMarketDialCatalogGate.accepts(requestToken)
            else {
              finish(nil, error: FlutterError(
                code: "DEVICE_CHANGED",
                message: "连接设备已变化，表盘目录结果已丢弃",
                details: nil
              ))
              return
            }
            var payload: [[String: Any]] = []
            var models: [String: VPServerMarketDialModel] = [:]
            for model in response ?? [] {
              guard model.binProtocol == deviceModel.binProtocol,
                Self.isCompatibleDialShape(
                  Int(model.dialShape),
                  actual: Int(deviceModel.deviceShape)
                ),
                let item = WearableNativeWatchFaceCatalogPayload.make(
                  name: "",
                  fileURL: model.fileUrl,
                  previewURL: model.previewUrl,
                  crc: Int(model.crc),
                  binProtocol: Int(model.binProtocol),
                  dialShape: Int(model.dialShape)
                ),
                let identifier = item["id"] as? String
              else {
                continue
              }
              payload.append(item)
              models[identifier] = model
            }
            guard self.nativeMarketDialCatalogGate.commit(
              requestToken,
              catalogIDs: Set(models.keys)
            ) else {
              finish(nil, error: FlutterError(
                code: "DEVICE_CHANGED",
                message: "连接设备已变化，表盘目录结果已丢弃",
                details: nil
              ))
              return
            }
            self.nativeMarketDialModels = models
            self.nativeMarketDialDeviceModel = deviceModel
            finish(payload, error: nil)
          }
        },
        failure: { error, errorCode in
          DispatchQueue.main.async {
            finish(nil, error: FlutterError(
              code: "WATCH_FACE_CATALOG_FAILED",
              message: "表盘目录暂时无法读取",
              details: [
                "vendorCode": errorCode,
                "message": error?.localizedDescription ?? "",
              ]
            ))
          }
        }
      )
    }
  }

  func downloadNativeWatchFace(_ catalogID: String, result: @escaping FlutterResult) {
    let normalizedCatalogID = catalogID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let expectedSession = watchFaceSessionGate.currentSession,
      !normalizedCatalogID.isEmpty,
      nativeMarketDialCatalogGate.owns(
        catalogID: normalizedCatalogID,
        session: expectedSession
      ),
      let serverModel = nativeMarketDialModels[normalizedCatalogID],
      let catalogDeviceModel = nativeMarketDialDeviceModel
    else {
      result(FlutterError(
        code: "WATCH_FACE_CATALOG_STALE",
        message: "表盘目录已失效，请重新进入商城",
        details: nil
      ))
      return
    }
    guard !watchFaceTransferGate.isInFlight,
      !nativeMarketDialDownloadGate.isInFlight
    else {
      result(FlutterError(
        code: "DEVICE_BUSY",
        message: "戒指正在处理表盘任务，请稍后重试",
        details: nil
      ))
      return
    }
    if deferDeviceOperationUntilBatteryIdle(
      execute: { [weak self] in
        self?.downloadNativeWatchFace(normalizedCatalogID, result: result)
      },
      cancel: {
        result(FlutterError(
          code: "NOT_CONNECTED",
          message: "戒指连接已断开，表盘下载已取消",
          details: nil
        ))
      },
      rejectAsBusy: {
        result(FlutterError(
          code: "DEVICE_BUSY",
          message: "戒指正在处理其他操作，请稍后重试",
          details: nil
        ))
      }
    ) {
      return
    }
    guard let downloadGeneration = nativeMarketDialDownloadGate.begin() else {
      result(FlutterError(
        code: "DEVICE_BUSY",
        message: "表盘正在下载，请稍后重试",
        details: nil
      ))
      return
    }

    var finished = false
    func finish(_ payload: [String: Any]?, error: FlutterError?) {
      guard Thread.isMainThread else {
        DispatchQueue.main.async { finish(payload, error: error) }
        return
      }
      guard !finished else { return }
      guard nativeMarketDialDownloadGate.complete(generation: downloadGeneration) else {
        // A disconnect, device switch, timeout, or a newer request owns the
        // shared timeout now. Do not let this late callback cancel it.
        finished = true
        return
      }
      finished = true
      nativeMarketDialDownloadTimeout?.cancel()
      nativeMarketDialDownloadTimeout = nil
      if let error {
        result(error)
      } else {
        result(payload)
      }
    }
    nativeMarketDialDownloadTimeout = DispatchWorkItem {
      finish(nil, error: FlutterError(
        code: "WATCH_FACE_DOWNLOAD_TIMEOUT",
        message: "表盘下载超时，请检查网络后重试",
        details: nil
      ))
    }
    if let timeout = nativeMarketDialDownloadTimeout {
      DispatchQueue.main.asyncAfter(deadline: .now() + 150, execute: timeout)
    }

    readMarketDialModel(forceRefresh: true) { [weak self] currentDeviceModel, readError in
      guard let self else { return }
      guard readError == nil,
        let currentDeviceModel,
        self.watchFaceSessionGate.accepts(expectedSession),
        self.nativeMarketDialCatalogGate.owns(
          catalogID: normalizedCatalogID,
          session: expectedSession
        ),
        self.nativeMarketDialModels[normalizedCatalogID] === serverModel,
        currentDeviceModel.binProtocol == catalogDeviceModel.binProtocol,
        currentDeviceModel.deviceShape == catalogDeviceModel.deviceShape,
        currentDeviceModel.length == catalogDeviceModel.length,
        currentDeviceModel.address == catalogDeviceModel.address,
        currentDeviceModel.packageIndex == catalogDeviceModel.packageIndex,
        serverModel.binProtocol == currentDeviceModel.binProtocol,
        Self.isCompatibleDialShape(
          Int(serverModel.dialShape),
          actual: Int(currentDeviceModel.deviceShape)
        )
      else {
        finish(nil, error: FlutterError(
          code: "WATCH_FACE_PROFILE_STALE",
          message: "连接设备或表盘规格已变化，请重新进入商城",
          details: readError?.localizedDescription
        ))
        return
      }

      VPMarketDialManager.share().downloadMarketDialBinFile(
        with: serverModel,
        deviceMarketDialModel: currentDeviceModel,
        success: { fileURL in
          DispatchQueue.main.async {
            guard self.watchFaceSessionGate.accepts(expectedSession),
              self.nativeMarketDialCatalogGate.owns(
                catalogID: normalizedCatalogID,
                session: expectedSession
              ),
              let fileURL
            else {
              finish(nil, error: FlutterError(
                code: "DEVICE_CHANGED",
                message: "连接设备已变化，表盘下载结果已丢弃",
                details: nil
              ))
              return
            }
            let attributes = try? FileManager.default.attributesOfItem(
              atPath: fileURL.path
            )
            let fileLength = (attributes?[.size] as? NSNumber)?.intValue ?? 0
            guard fileLength > 0, fileLength <= currentDeviceModel.length else {
              finish(nil, error: FlutterError(
                code: "WATCH_FACE_DOWNLOAD_INVALID",
                message: "厂商返回的表盘文件无效",
                details: [
                  "fileLength": fileLength,
                  "maximumLength": currentDeviceModel.length,
                ]
              ))
              return
            }
            finish([
              "catalogId": normalizedCatalogID,
              "filePath": fileURL.path,
              "fileLength": fileLength,
            ], error: nil)
          }
        },
        failure: { error, errorCode in
          DispatchQueue.main.async {
            finish(nil, error: FlutterError(
              code: "WATCH_FACE_DOWNLOAD_FAILED",
              message: "表盘文件下载失败",
              details: [
                "vendorCode": errorCode,
                "message": error?.localizedDescription ?? "",
              ]
            ))
          }
        }
      )
    }
  }

  private func readMarketDialModel(
    forceRefresh: Bool = false,
    _ completion: @escaping (VPDeviceMarketDialModel?, Error?) -> Void
  ) {
    guard let session = watchFaceSessionGate.currentSession else {
      completion(nil, Self.watchFaceError(1, "戒指连接已变化"))
      return
    }
    if !forceRefresh,
      let marketDialModel,
      marketDialModelSession == session
    {
      completion(marketDialModel, nil)
      return
    }
    if forceRefresh {
      marketDialModel = nil
      marketDialModelSession = nil
    }
    guard let requestToken = watchFaceSessionGate.beginRequest() else {
      completion(nil, Self.watchFaceError(1, "戒指连接已变化"))
      return
    }
    manager.peripheralManage.veepooSDK_dialChannel(
      with: .read,
      dialType: .market,
      photoDialModel: nil,
      result: { [weak self] _, model, error in
        DispatchQueue.main.async { [weak self] in
          guard let self else { return }
          guard self.watchFaceSessionGate.accepts(requestToken) else {
            completion(nil, Self.watchFaceError(2, "戒指连接或表盘读取任务已变化"))
            return
          }
          if error == nil, let model {
            self.marketDialModel = model
            self.marketDialModelSession = requestToken.session
          }
          completion(model, error)
        }
      },
      transformProgress: nil
    )
  }

  private func watchFaceProfilePayload(
    device: VPPeripheralModel,
    marketModel: VPDeviceMarketDialModel,
    screen: (width: Int, height: Int)
  ) -> [String: Any]? {
    WearableWatchFaceProfilePayload.make(
      deviceID: connectedRouteID ?? Self.routeIdentifier(device),
      deviceLabel: Self.displayName(device.deviceName),
      provider: "Vep",
      defaultSlotCount: Int(device.dialCount),
      marketSlotCount: Int(device.marketDialCount),
      photoSlotCount: Int(device.photoDialCount),
      deviceNumber: Int(device.deviceNumber),
      deviceTestVersion: device.deviceTestVersion ?? "",
      deviceVersion: device.deviceVersion ?? "",
      dialShape: marketModel.deviceShape,
      binProtocol: marketModel.binProtocol,
      maxLength: marketModel.length,
      screenWidth: screen.width,
      screenHeight: screen.height
    )
  }

  private func switchWatchFace(_ values: [String: Any], result: @escaping FlutterResult) {
    guard connected != nil,
      let expectedSession = watchFaceSessionGate.currentSession
    else {
      result(FlutterError(code: "NOT_CONNECTED", message: "请先连接Say Ring设备", details: nil))
      return
    }
    let type: VPDeviceDialType
    switch values["type"] as? String {
    case "default": type = .default
    case "market": type = .market
    case "photo": type = .photo
    default:
      result(FlutterError(code: "INVALID_ARGUMENT", message: "表盘类型无效", details: nil))
      return
    }
    let index = (values["index"] as? NSNumber)?.int32Value ?? (type == .default ? 0 : 1)
    manager.peripheralManage.veepooSDKSettingDeviceScreenStyle(
      index,
      settingMode: 1,
      dialType: type
    ) { [weak self] _, _, success in
      DispatchQueue.main.async { [weak self] in
        guard let self,
          self.watchFaceSessionGate.accepts(expectedSession)
        else {
          result(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘切换结果已丢弃", details: nil))
          return
        }
        guard success else {
          result(FlutterError(code: "WATCH_FACE_SWITCH_FAILED", message: "表盘切换失败", details: nil))
          return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
          guard let self,
            self.watchFaceSessionGate.accepts(expectedSession)
          else {
            result(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘切换结果已丢弃", details: nil))
            return
          }
          self.manager.peripheralManage.veepooSDKSettingDeviceScreenStyle(
            0,
            settingMode: 2,
            dialType: .default
          ) { readType, readStyle, readSuccess in
            DispatchQueue.main.async {
              guard self.watchFaceSessionGate.accepts(expectedSession) else {
                result(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘切换结果已丢弃", details: nil))
                return
              }
              guard readSuccess, readType == type, readStyle == index else {
                result(FlutterError(
                  code: "WATCH_FACE_VERIFY_FAILED",
                  message: "戒指未返回与目标一致的表盘，请重试",
                  details: ["expectedStyle": Int(index), "actualStyle": readStyle]
                ))
                return
              }
              result(nil)
            }
          }
        }
      }
    }
  }

  private static func watchFaceError(_ code: Int, _ message: String) -> NSError {
    NSError(
      domain: "cc.saidian.watch-face",
      code: code,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }

  private func uploadNetworkWatchFace(
    _ values: [String: Any],
    result: @escaping FlutterResult,
    batteryPreflightPassed: Bool = false
  ) {
    guard let device = connected,
          let expectedRouteID = connectedRouteID,
          let expectedSession = watchFaceSessionGate.currentSession,
          device.marketDialCount > 0,
          let fileURL = WearablePayloadMapper.localFileURL(values["filePath"] as? String ?? ""),
          FileManager.default.fileExists(atPath: fileURL.path) else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "表盘文件无效或戒指不支持在线表盘", details: nil))
      return
    }
    guard !watchFaceTransferGate.isInFlight else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在传送表盘，请稍后重试", details: nil))
      return
    }
    if !batteryPreflightPassed {
      prepareFreshBatteryForWatchFace(
        execute: { [weak self] in
          self?.uploadNetworkWatchFace(
            values,
            result: result,
            batteryPreflightPassed: true
          )
        },
        cancel: {
          result(FlutterError(code: "NOT_CONNECTED", message: "戒指连接已断开，表盘传输已取消", details: nil))
        },
        result: result
      )
      return
    }
    guard let transferGeneration = watchFaceTransferGate.begin() else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在传送表盘，请稍后重试", details: nil))
      return
    }
    var finished = false
    var timeout: DispatchWorkItem?
    func finish(_ error: FlutterError?) {
      guard Thread.isMainThread else {
        DispatchQueue.main.async { finish(error) }
        return
      }
      guard !finished else { return }
      finished = true
      timeout?.cancel()
      if watchFaceTransferGate.complete(generation: transferGeneration) {
        finishBatteryBlockingOperation()
      }
      result(error)
    }
    timeout = DispatchWorkItem {
      finish(FlutterError(code: "WATCH_FACE_UPLOAD_TIMEOUT", message: "表盘传输超时，请保持戒指靠近手机后重试", details: nil))
    }
    if let timeout {
      DispatchQueue.main.asyncAfter(deadline: .now() + 150, execute: timeout)
    }
    readMarketDialModel(forceRefresh: true) { [weak self] model, error in
      guard let self else {
        finish(FlutterError(code: "WATCH_FACE_UPLOAD_CANCELLED", message: "表盘传输已取消", details: nil))
        return
      }
      guard error == nil, let model else {
        finish(FlutterError(code: "WATCH_FACE_PROFILE_READ_FAILED", message: "无法读取戒指的表盘规格", details: error?.localizedDescription))
        return
      }
      guard let activeDevice = self.connected,
            let currentRouteID = self.connectedRouteID,
            currentRouteID == expectedRouteID,
            let screen = WearablePayloadMapper.screenSize(deviceShape: model.deviceShape),
            let currentProfile = self.watchFaceProfilePayload(
              device: activeDevice,
              marketModel: model,
              screen: screen
            ),
            let currentFingerprint = currentProfile["profileFingerprint"] as? String else {
        finish(FlutterError(
          code: "WATCH_FACE_PROFILE_STALE",
          message: "连接设备或表盘规格已变化，请重新进入商城",
          details: nil
        ))
        return
      }
      let requestedDeviceID = (values["deviceId"] as? String)?
        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let requestedFingerprint = (values["profileFingerprint"] as? String)?
        .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
      let requestedWidth = Self.number(values["screenWidth"])?.intValue ?? 0
      let requestedHeight = Self.number(values["screenHeight"])?.intValue ?? 0
      let requestedMaximumLength = Self.number(
        values["maxFileLength"] ?? values["maxLength"]
      )?.intValue ?? 0
      let requestedProfileShape = Self.number(values["dialShape"])?.intValue ?? 0
      guard !requestedDeviceID.isEmpty,
            requestedDeviceID.caseInsensitiveCompare(currentRouteID) == .orderedSame,
            requestedFingerprint == currentFingerprint.lowercased(),
            requestedWidth == screen.width,
            requestedHeight == screen.height,
            requestedMaximumLength == model.length,
            Self.isCompatibleDialShape(requestedProfileShape, actual: model.deviceShape) else {
        finish(FlutterError(
          code: "WATCH_FACE_PROFILE_STALE",
          message: "连接设备或表盘规格已变化，请重新进入商城",
          details: [
            "requestedDeviceId": requestedDeviceID,
            "currentDeviceId": currentRouteID,
            "requestedWidth": requestedWidth,
            "requestedHeight": requestedHeight,
            "currentWidth": screen.width,
            "currentHeight": screen.height,
          ]
        ))
        return
      }
      let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
      let actualLength = (attributes?[.size] as? NSNumber)?.intValue ?? 0
      let reportedLength = Self.number(values["fileLength"])?.intValue ?? 0
      let requestedProtocol = Self.number(values["binProtocol"])?.intValue ?? 0
      let requestedShape = Self.number(values["itemDialShape"])?.intValue ?? 0
      guard actualLength > 0,
            (reportedLength <= 0 || actualLength == reportedLength),
            actualLength <= model.length,
            requestedProtocol == model.binProtocol,
            Self.isCompatibleDialShape(requestedShape, actual: model.deviceShape) else {
        finish(FlutterError(
          code: "WATCH_FACE_INCOMPATIBLE",
          message: "该表盘与当前戒指的屏幕或协议不匹配",
          details: [
            "actualLength": actualLength,
            "reportedLength": reportedLength,
            "maximumLength": model.length,
            "deviceProtocol": model.binProtocol,
            "requestedProtocol": requestedProtocol,
            "deviceShape": model.deviceShape,
            "requestedShape": requestedShape,
          ]
        ))
        return
      }

      var activating = false
      func activate() {
        guard !activating, !finished else { return }
        activating = true
        self.manager.peripheralManage.veepooSDKSettingDeviceScreenStyle(
          1,
          settingMode: 1,
          dialType: .market
        ) { _, _, success in
          DispatchQueue.main.async {
            guard self.watchFaceSessionGate.accepts(expectedSession) else {
              finish(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘传输结果已丢弃", details: nil))
              return
            }
            guard success else {
              finish(FlutterError(code: "WATCH_FACE_ACTIVATE_FAILED", message: "表盘已传送，但戒指未能切换到新表盘", details: nil))
              return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
              guard self.watchFaceSessionGate.accepts(expectedSession) else {
                finish(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘传输结果已丢弃", details: nil))
                return
              }
              self.manager.peripheralManage.veepooSDKSettingDeviceScreenStyle(
                0,
                settingMode: 2,
                dialType: .default
              ) { dialType, style, readSuccess in
                DispatchQueue.main.async {
                  guard self.watchFaceSessionGate.accepts(expectedSession) else {
                    finish(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，表盘传输结果已丢弃", details: nil))
                    return
                  }
                  guard readSuccess, dialType == .market, style == 1 else {
                    finish(FlutterError(code: "WATCH_FACE_VERIFY_FAILED", message: "新表盘切换结果未能验证", details: nil))
                    return
                  }
                  self.confirmTransferredMarketDial(
                    fileURL: fileURL,
                    previousImageID: model.imageId,
                    session: expectedSession
                  ) { verificationError in
                    guard verificationError == nil else {
                      finish(verificationError)
                      return
                    }
                    self.emit("deviceFeatureProgress", ["feature": "watch_faces", "progress": 100])
                    finish(nil)
                  }
                }
              }
            }
          }
        }
      }

      VPMarketDialManager.share().startTransfer(
        withFilePath: fileURL,
        transformProgress: { [weak self] rawProgress in
          DispatchQueue.main.async {
            let normalized = WearableTransferProgress.normalized(rawProgress)
            let percentage = WearablePayloadMapper.progress(
              completed: Int((normalized * 1_000).rounded()),
              total: 1_000
            )
            self?.emit("deviceFeatureProgress", ["feature": "watch_faces", "progress": min(percentage, 99)])
            if WearableTransferProgress.isComplete(rawProgress) {
              activate()
            }
          }
        },
        failure: { error in
          DispatchQueue.main.async {
            finish(FlutterError(
              code: "WATCH_FACE_UPLOAD_FAILED",
              message: "表盘传输失败",
              details: error?.localizedDescription
            ))
          }
        }
      )
    }
  }

  private func confirmTransferredMarketDial(
    fileURL: URL,
    previousImageID: Int,
    session: WearableDeviceSessionIdentity,
    completion: @escaping (FlutterError?) -> Void
  ) {
    guard watchFaceSessionGate.accepts(session), let device = connected else {
      completion(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，无法验证新表盘", details: nil))
      return
    }
    let cpuType = Self.number(device.value(forKey: "CPUType"))?.intValue ?? 0
    if cpuType == 1 {
      let dialManager = VPMarketDialManager.share()
      dialManager.openJLDialFileSystem { [weak self] success in
        DispatchQueue.main.async {
          guard let self, self.watchFaceSessionGate.accepts(session) else {
            completion(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，无法验证新表盘", details: nil))
            return
          }
          guard success else {
            completion(FlutterError(code: "WATCH_FACE_VERIFY_UNAVAILABLE", message: "表盘已传送，但无法打开戒指文件系统确认结果", details: nil))
            return
          }
          dialManager.getJLWatchNames { names in
            DispatchQueue.main.async {
              guard self.watchFaceSessionGate.accepts(session),
                let names,
                !names.isEmpty
              else {
                completion(FlutterError(code: "WATCH_FACE_VERIFY_UNAVAILABLE", message: "表盘已传送，但戒指未返回可验证的表盘目录", details: nil))
                return
              }
              dialManager.getJLCurrentPhotoAndMarketWatchName(with: names) {
                [weak self] _, marketWatchName in
                DispatchQueue.main.async {
                  guard let self, self.watchFaceSessionGate.accepts(session) else {
                    completion(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，无法验证新表盘", details: nil))
                    return
                  }
                  guard let marketWatchName,
                    WearableMarketDialVerification.confirmsResource(
                      expected: fileURL.lastPathComponent,
                      current: marketWatchName
                    )
                  else {
                    completion(FlutterError(
                      code: "WATCH_FACE_VERIFY_FAILED",
                      message: "戒指未返回与本次传输一致的表盘文件",
                      details: ["expected": fileURL.lastPathComponent, "actual": marketWatchName ?? ""]
                    ))
                    return
                  }
                  self.marketDialModel = nil
                  self.marketDialModelSession = nil
                  completion(nil)
                }
              }
            }
          }
        }
      }
      return
    }
    readMarketDialModel(forceRefresh: true) { [weak self] refreshed, error in
      guard let self, self.watchFaceSessionGate.accepts(session) else {
        completion(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，无法验证新表盘", details: nil))
        return
      }
      guard error == nil, let refreshed else {
        completion(FlutterError(code: "WATCH_FACE_VERIFY_UNAVAILABLE", message: "表盘已传送，但戒指未返回可验证的安装标识", details: error?.localizedDescription))
        return
      }
      guard WearableMarketDialVerification.confirmsChangedImage(
        previousImageID: previousImageID,
        refreshedImageID: refreshed.imageId
      ) else {
        completion(FlutterError(
          code: "WATCH_FACE_VERIFY_UNCONFIRMED",
          message: "戒指未返回新的表盘标识，本次安装不能确认为成功",
          details: ["previousImageId": previousImageID, "currentImageId": refreshed.imageId]
        ))
        return
      }
      completion(nil)
    }
  }

  private static func isCompatibleDialShape(_ requested: Int, actual: Int) -> Bool {
    guard requested > 0 else { return false }
    if requested == actual { return true }
    let size = WearablePayloadMapper.screenSize(deviceShape: actual)
    return requested == 58 && size?.width == 410 && size?.height == 502
  }

  private func readPhotoWatchFace(_ result: @escaping FlutterResult) {
    guard connected?.photoDialCount ?? 0 > 0,
      let expectedSession = watchFaceSessionGate.currentSession
    else {
      result(FlutterError(code: "FEATURE_UNSUPPORTED", message: "当前戒指不支持照片表盘", details: nil))
      return
    }
    manager.peripheralManage.veepooSDK_dialChannel(
      with: .read,
      dialType: .photo,
      photoDialModel: nil,
      result: { [weak self] model, _, error in
        guard let self, self.watchFaceSessionGate.accepts(expectedSession) else {
          result(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，照片表盘读取结果已丢弃", details: nil))
          return
        }
        guard error == nil, let model else {
          result(FlutterError(code: "PHOTO_WATCH_FACE_READ_FAILED", message: "照片表盘信息暂时无法读取", details: error?.localizedDescription))
          return
        }
        self.photoDialModel = model
        result([
          "ready": true,
          "width": Int(model.configModel.screenSize.width),
          "height": Int(model.configModel.screenSize.height),
          "isCircle": model.configModel.isCircle,
        ])
      },
      transformProgress: nil
    )
  }

  private func uploadPhotoWatchFace(
    _ values: [String: Any],
    result: @escaping FlutterResult,
    batteryPreflightPassed: Bool = false
  ) {
    guard connected?.photoDialCount ?? 0 > 0,
          let expectedSession = watchFaceSessionGate.currentSession,
          values["operation"] as? String == "upload_photo",
          let url = WearablePayloadMapper.localFileURL(values["imagePath"] as? String ?? ""),
          FileManager.default.fileExists(atPath: url.path),
          let source = UIImage(contentsOfFile: url.path) else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "请选择有效的表盘照片", details: nil))
      return
    }
    guard !watchFaceTransferGate.isInFlight else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在传送表盘，请稍后重试", details: nil))
      return
    }
    if !batteryPreflightPassed {
      prepareFreshBatteryForWatchFace(
        execute: { [weak self] in
          self?.uploadPhotoWatchFace(
            values,
            result: result,
            batteryPreflightPassed: true
          )
        },
        cancel: {
          result(FlutterError(code: "NOT_CONNECTED", message: "戒指连接已断开，照片表盘传输已取消", details: nil))
        },
        result: result
      )
      return
    }
    guard let transferGeneration = watchFaceTransferGate.begin() else {
      result(FlutterError(code: "DEVICE_BUSY", message: "戒指正在传送表盘，请稍后重试", details: nil))
      return
    }
    var finished = false
    var timeout: DispatchWorkItem?
    func finish(_ error: FlutterError?) {
      guard Thread.isMainThread else {
        DispatchQueue.main.async { finish(error) }
        return
      }
      guard !finished else { return }
      finished = true
      timeout?.cancel()
      if watchFaceTransferGate.complete(generation: transferGeneration) {
        finishBatteryBlockingOperation()
      }
      result(error)
    }
    timeout = DispatchWorkItem {
      finish(FlutterError(
        code: "PHOTO_WATCH_FACE_UPLOAD_TIMEOUT",
        message: "照片表盘传输超时，请保持戒指靠近手机后重试",
        details: nil
      ))
    }
    if let timeout {
      DispatchQueue.main.asyncAfter(deadline: .now() + 150, execute: timeout)
    }
    func upload(_ model: VPPhotoDialModel) {
      guard !finished, watchFaceSessionGate.accepts(expectedSession) else {
        finish(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，照片表盘结果已丢弃", details: nil))
        return
      }
      guard model.configModel.screenSize.width > 0, model.configModel.screenSize.height > 0 else {
        finish(FlutterError(code: "PHOTO_WATCH_FACE_UNSUPPORTED", message: "SDK 尚未适配当前戒指屏幕", details: nil))
        return
      }
      model.isDefaultBG = false
      model.transformImage = Self.aspectFill(source, size: model.configModel.screenSize)
      self.manager.peripheralManage.veepooSDK_dialChannel(
        with: .setupPhotoDial,
        dialType: .photo,
        photoDialModel: model,
        result: { _, _, error in
          DispatchQueue.main.async {
            guard self.watchFaceSessionGate.accepts(expectedSession) else {
              finish(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，照片表盘结果已丢弃", details: nil))
              return
            }
            if let error {
              finish(FlutterError(code: "PHOTO_WATCH_FACE_UPLOAD_FAILED", message: "照片表盘传输失败", details: error.localizedDescription))
            } else {
              self.emit("deviceFeatureProgress", ["feature": "photo_watch_face", "progress": 100])
              finish(nil)
            }
          }
        },
        transformProgress: { [weak self] progress in
          DispatchQueue.main.async {
            let percentage = WearablePayloadMapper.progress(completed: Int((progress * 1_000).rounded()), total: 1_000)
            self?.emit("deviceFeatureProgress", ["feature": "photo_watch_face", "progress": min(percentage, 99)])
          }
        }
      )
    }
    if let model = photoDialModel {
      upload(model)
      return
    }
    manager.peripheralManage.veepooSDK_dialChannel(
      with: .read,
      dialType: .photo,
      photoDialModel: nil,
      result: { [weak self] model, _, error in
        DispatchQueue.main.async { [weak self] in
          guard let self, self.watchFaceSessionGate.accepts(expectedSession) else {
            finish(FlutterError(code: "DEVICE_CHANGED", message: "连接设备已变化，照片表盘读取结果已丢弃", details: nil))
            return
          }
          guard error == nil, let model else {
            finish(FlutterError(code: "PHOTO_WATCH_FACE_READ_FAILED", message: "照片表盘信息暂时无法读取", details: error?.localizedDescription))
            return
          }
          self.photoDialModel = model
          upload(model)
        }
      },
      transformProgress: nil
    )
  }

  private static func aspectFill(_ image: UIImage, size: CGSize) -> UIImage {
    let sourceSize = image.size
    let scale = max(size.width / max(sourceSize.width, 1), size.height / max(sourceSize.height, 1))
    let drawSize = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
    let origin = CGPoint(x: (size.width - drawSize.width) / 2, y: (size.height - drawSize.height) / 2)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    return UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: origin, size: drawSize))
    }
  }

  private static func number(_ value: Any?) -> NSNumber? {
    if let number = value as? NSNumber { return number }
    if let string = value as? String, let number = Double(string) { return NSNumber(value: number) }
    return nil
  }

  private static func parseDate(_ value: String) -> Date? {
    for formatter in dateTimeFormatters {
      if let date = formatter.date(from: value) { return date }
    }
    return nil
  }

  private static func timezoneOffset(at observedAt: Date) -> String {
    return WearableRecordTimezone.offset(at: observedAt)
  }

  private static let isoFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()

  private static let dayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
  }()

  private static let weatherDateTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter
  }()

  private static let dateTimeFormatters: [DateFormatter] = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy/MM/dd HH:mm:ss", "yyyy/MM/dd HH:mm"].map {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = $0
    return formatter
  }
}
#endif

private final class WearableStreamHandler: NSObject, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  func emit(type: String, payload: [String: Any], historyScope: W9HealthScope? = nil) {
    let permitted: [AnyHashable: Any]?
    if let historyScope, type == "capabilitiesUpdated",
       var capabilities = SRW9HealthResult(
         "getCapabilities", payload, historyScope.routeID, historyScope.model,
         historyScope.historyMetrics, historyScope.manualMetrics
       ) as? [String: Any] {
      capabilities["deviceId"] = historyScope.routeID
      permitted = capabilities
    } else if let historyScope, type == "healthDataReady", historyScope.historyMetrics.contains("ecg"),
              payload["metric"] as? String == "ecg", payload["origin"] as? String == "watch_history",
              payload["deviceId"] as? String == historyScope.routeID {
      permitted = payload
    } else {
      permitted = SRActivitySleepEvent(type, payload)
    }
    guard let permitted else { return }
    publish(type: type, payload: permitted)
  }

  func publish(type: String, payload: [AnyHashable: Any]) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(["type": type, "payload": payload])
    }
  }
}
