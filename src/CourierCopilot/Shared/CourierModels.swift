import Foundation

enum CourierAppMode: String, Codable, CaseIterable, Identifiable {
    case uberEats = "Uber Eats"

    var id: String { rawValue }
}

enum OfferScoreLabel: String, Codable, CaseIterable, Identifiable {
    case green = "GREEN"
    case yellow = "YELLOW"
    case red = "RED"

    var id: String { rawValue }

    var action: String {
        switch self {
        case .green: return "TAKE"
        case .yellow: return "MAYBE"
        case .red: return "PASS"
        }
    }
}

struct CourierRules: Codable, Equatable {
    var minimumDollarsPerMile: Double
    var strongDollarsPerMile: Double
    var minimumDollarsPerHour: Double
    var strongDollarsPerHour: Double
    var maxGreenEstimatedMinutes: Int
    var homeZone: String
    var preferredZones: [String]
    var avoidedZones: [String]
    var activeZones: [String]
    var difficultParkingZones: [String]
    var avoidedMerchants: [String]
    var shoppingItemSoftLimit: Int
    var shoppingItemHardLimit: Int
    var dollarStoreItemLimit: Int
    var specialtyGroceryItemLimit: Int

    init(
        minimumDollarsPerMile: Double,
        strongDollarsPerMile: Double,
        minimumDollarsPerHour: Double = 24.0,
        strongDollarsPerHour: Double = 30.0,
        maxGreenEstimatedMinutes: Int = 30,
        homeZone: String,
        preferredZones: [String],
        avoidedZones: [String],
        activeZones: [String],
        difficultParkingZones: [String],
        avoidedMerchants: [String],
        shoppingItemSoftLimit: Int,
        shoppingItemHardLimit: Int,
        dollarStoreItemLimit: Int,
        specialtyGroceryItemLimit: Int
    ) {
        self.minimumDollarsPerMile = minimumDollarsPerMile
        self.strongDollarsPerMile = strongDollarsPerMile
        self.minimumDollarsPerHour = minimumDollarsPerHour
        self.strongDollarsPerHour = strongDollarsPerHour
        self.maxGreenEstimatedMinutes = maxGreenEstimatedMinutes
        self.homeZone = homeZone
        self.preferredZones = preferredZones
        self.avoidedZones = avoidedZones
        self.activeZones = activeZones
        self.difficultParkingZones = difficultParkingZones
        self.avoidedMerchants = avoidedMerchants
        self.shoppingItemSoftLimit = shoppingItemSoftLimit
        self.shoppingItemHardLimit = shoppingItemHardLimit
        self.dollarStoreItemLimit = dollarStoreItemLimit
        self.specialtyGroceryItemLimit = specialtyGroceryItemLimit
    }

    static let `default` = CourierRules(
        minimumDollarsPerMile: 2.00,
        strongDollarsPerMile: 3.00,
        minimumDollarsPerHour: 24.0,
        strongDollarsPerHour: 30.0,
        maxGreenEstimatedMinutes: 30,
        homeZone: "Cedar Park / West Philly",
        preferredZones: ["Cedar Park", "West Philly", "University City", "Spruce Hill"],
        avoidedZones: ["Center City", "Downtown", "Old City", "Rittenhouse"],
        activeZones: ["University City", "West Philly", "Cedar Park", "South Philly"],
        difficultParkingZones: ["40th", "Walnut", "40th/Walnut", "Downtown", "Center City"],
        avoidedMerchants: ["Dollar Tree", "Family Dollar", "Five Below", "Walmart"],
        shoppingItemSoftLimit: 8,
        shoppingItemHardLimit: 15,
        dollarStoreItemLimit: 5,
        specialtyGroceryItemLimit: 6
    )

    private enum CodingKeys: String, CodingKey {
        case minimumDollarsPerMile
        case strongDollarsPerMile
        case minimumDollarsPerHour
        case strongDollarsPerHour
        case maxGreenEstimatedMinutes
        case homeZone
        case preferredZones
        case avoidedZones
        case activeZones
        case difficultParkingZones
        case avoidedMerchants
        case shoppingItemSoftLimit
        case shoppingItemHardLimit
        case dollarStoreItemLimit
        case specialtyGroceryItemLimit
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            minimumDollarsPerMile: try container.decode(Double.self, forKey: .minimumDollarsPerMile),
            strongDollarsPerMile: try container.decode(Double.self, forKey: .strongDollarsPerMile),
            minimumDollarsPerHour: try container.decodeIfPresent(Double.self, forKey: .minimumDollarsPerHour) ?? Self.default.minimumDollarsPerHour,
            strongDollarsPerHour: try container.decodeIfPresent(Double.self, forKey: .strongDollarsPerHour) ?? Self.default.strongDollarsPerHour,
            maxGreenEstimatedMinutes: try container.decodeIfPresent(Int.self, forKey: .maxGreenEstimatedMinutes) ?? Self.default.maxGreenEstimatedMinutes,
            homeZone: try container.decode(String.self, forKey: .homeZone),
            preferredZones: try container.decode([String].self, forKey: .preferredZones),
            avoidedZones: try container.decode([String].self, forKey: .avoidedZones),
            activeZones: try container.decode([String].self, forKey: .activeZones),
            difficultParkingZones: try container.decode([String].self, forKey: .difficultParkingZones),
            avoidedMerchants: try container.decode([String].self, forKey: .avoidedMerchants),
            shoppingItemSoftLimit: try container.decode(Int.self, forKey: .shoppingItemSoftLimit),
            shoppingItemHardLimit: try container.decode(Int.self, forKey: .shoppingItemHardLimit),
            dollarStoreItemLimit: try container.decode(Int.self, forKey: .dollarStoreItemLimit),
            specialtyGroceryItemLimit: try container.decode(Int.self, forKey: .specialtyGroceryItemLimit)
        )
    }
}

struct ParsedOffer: Codable, Equatable {
    var appMode: CourierAppMode
    var payout: Double
    var miles: Double
    var merchantText: String?
    var destinationText: String?
    var itemCount: Int?
    var estimatedMinutes: Int?
    var isShoppingOrder: Bool
    var rawOCRText: String
    var ocrConfidence: Float

    var dollarsPerMile: Double {
        guard miles > 0 else { return 0 }
        return payout / miles
    }

    var dollarsPerHour: Double? {
        guard let estimatedMinutes, estimatedMinutes > 0 else { return nil }
        return payout / (Double(estimatedMinutes) / 60.0)
    }

    var fingerprint: String {
        let normalizedMerchant = merchantText?.lowercased() ?? "unknown"
        let normalizedDestination = destinationText?.lowercased() ?? "unknown"
        return "\(String(format: "%.2f", payout))-\(String(format: "%.1f", miles))-\(normalizedMerchant)-\(normalizedDestination)"
    }
}

struct TakenRideDetection: Codable, Equatable {
    var appMode: CourierAppMode
    var detectedAt: Date
    var merchantText: String?
    var destinationText: String?
    var rawOCRText: String
    var ocrConfidence: Float
    var detectionReason: String
}

struct TakenRideRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var timestamp: Date
    var appMode: CourierAppMode
    var matchedOfferId: UUID?
    var matchedOfferFingerprint: String?
    var merchantText: String?
    var destinationText: String?
    var detectionReason: String
    var rawOCRText: String
    var ocrConfidence: Float

    init(detection: TakenRideDetection, matchedOffer: ScoredOffer? = nil) {
        self.id = UUID()
        self.timestamp = detection.detectedAt
        self.appMode = detection.appMode
        self.matchedOfferId = matchedOffer?.id
        self.matchedOfferFingerprint = matchedOffer?.stableFingerprint
        self.merchantText = detection.merchantText ?? matchedOffer?.merchantText
        self.destinationText = detection.destinationText ?? matchedOffer?.destinationText
        self.detectionReason = detection.detectionReason
        self.rawOCRText = detection.rawOCRText
        self.ocrConfidence = detection.ocrConfidence
    }
}

struct ScoredOffer: Codable, Identifiable, Equatable {
    var id: UUID
    var timestamp: Date
    var appMode: CourierAppMode
    var payout: Double
    var miles: Double
    var dollarsPerMile: Double
    var merchantText: String?
    var destinationText: String?
    var itemCount: Int?
    var estimatedMinutes: Int?
    var dollarsPerHour: Double?
    var scoreLabel: OfferScoreLabel
    var scoreValue: Int
    var reason: String
    var ocrConfidence: Float
    var rawOCRText: String
    var takenAt: Date?
    var takenDetectionReason: String?
    var takenOCRText: String?
    var takenOCRConfidence: Float?

    var isTaken: Bool {
        takenAt != nil
    }

    var stableFingerprint: String {
        "\(appMode.rawValue)-\(String(format: "%.2f", payout))-\(String(format: "%.1f", miles))"
    }

    init(parsed: ParsedOffer, score: OfferScoreResult, timestamp: Date = Date()) {
        self.id = UUID()
        self.timestamp = timestamp
        self.appMode = parsed.appMode
        self.payout = parsed.payout
        self.miles = parsed.miles
        self.dollarsPerMile = parsed.dollarsPerMile
        self.merchantText = parsed.merchantText
        self.destinationText = parsed.destinationText
        self.itemCount = parsed.itemCount
        self.estimatedMinutes = parsed.estimatedMinutes
        self.dollarsPerHour = parsed.dollarsPerHour
        self.scoreLabel = score.label
        self.scoreValue = score.value
        self.reason = score.reason
        self.ocrConfidence = parsed.ocrConfidence
        self.rawOCRText = parsed.rawOCRText
        self.takenAt = nil
        self.takenDetectionReason = nil
        self.takenOCRText = nil
        self.takenOCRConfidence = nil
    }

    mutating func markTaken(with detection: TakenRideDetection) {
        takenAt = detection.detectedAt
        takenDetectionReason = detection.detectionReason
        takenOCRText = detection.rawOCRText
        takenOCRConfidence = detection.ocrConfidence
    }
}

struct OfferScoreResult: Codable, Equatable {
    var label: OfferScoreLabel
    var value: Int
    var reason: String
}

struct OCRDebugState: Codable, Equatable {
    var updatedAt: Date
    var broadcastStatus: String
    var frameStatus: String
    var lastOCRText: String
    var lastError: String?
    var confidence: Float
    var lastNotificationStatus: String?

    static let empty = OCRDebugState(
        updatedAt: Date(),
        broadcastStatus: "inactive",
        frameStatus: "waiting",
        lastOCRText: "",
        lastError: nil,
        confidence: 0,
        lastNotificationStatus: nil
    )
}

struct OCRDebugEvent: Codable, Identifiable, Equatable {
    var id: UUID
    var timestamp: Date
    var broadcastStatus: String
    var frameStatus: String
    var confidence: Float
    var notificationStatus: String?
    var error: String?
    var ocrText: String

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        broadcastStatus: String,
        frameStatus: String,
        confidence: Float,
        notificationStatus: String?,
        error: String?,
        ocrText: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.broadcastStatus = broadcastStatus
        self.frameStatus = frameStatus
        self.confidence = confidence
        self.notificationStatus = notificationStatus
        self.error = error
        self.ocrText = ocrText
    }
}
