import Foundation

enum OfferScorer {
    static func score(_ offer: ParsedOffer, rules: CourierRules) -> OfferScoreResult {
        var value = 0
        var positives: [String] = []
        var penalties: [String] = []
        let text = searchableText(for: offer)
        let dpm = offer.dollarsPerMile
        let dph = offer.dollarsPerHour

        if dpm >= rules.strongDollarsPerMile {
            value += 24
            positives.append("strong dollars per mile")
        } else if dpm >= rules.minimumDollarsPerMile {
            value += 10
            positives.append("acceptable dollars per mile")
        } else if dpm >= max(1.50, rules.minimumDollarsPerMile - 0.50) {
            value -= 5
            penalties.append("borderline dollars per mile")
        } else {
            value -= 40
            penalties.append("low dollars per mile")
        }

        if offer.payout >= 15 { value += 12; positives.append("good payout") }
        else if offer.payout >= 11 { value += 6; positives.append("decent payout") }
        else if offer.payout < 7 { value -= 12; penalties.append("low payout") }

        if offer.miles <= 3.0 { value += 12; positives.append("short trip") }
        else if offer.miles <= 5.0 { value += 4 }
        else if offer.miles >= 8.0 { value -= 16; penalties.append("long mileage") }

        if let dph {
            if dph >= rules.strongDollarsPerHour {
                value += 20
                positives.append("strong dollars per hour")
            } else if dph >= rules.minimumDollarsPerHour {
                value += 10
                positives.append("acceptable dollars per hour")
            } else if dph >= max(16.0, rules.minimumDollarsPerHour - 5.0) {
                value -= 16
                penalties.append("low dollars per hour")
            } else {
                value -= 28
                penalties.append("very low dollars per hour")
            }
        } else {
            value -= 4
            penalties.append("missing time estimate")
        }

        if let minutes = offer.estimatedMinutes {
            if minutes <= 20 {
                value += 6
                positives.append("fast completion")
            } else if minutes > rules.maxGreenEstimatedMinutes {
                value -= minutes >= 40 ? 16 : 8
                penalties.append("long completion time")
            }
        }

        if containsAny(rules.preferredZones, in: text) {
            value += 14
            positives.append("moves toward target zone")
        }

        if containsAny(rules.activeZones, in: text) {
            value += 8
            positives.append("ends in active zone")
        }

        if containsAny(rules.avoidedZones, in: text) {
            value -= 18
            penalties.append("avoided zone risk")
        }

        if containsAny(rules.difficultParkingZones, in: text) {
            value -= dpm >= rules.strongDollarsPerMile ? 8 : 22
            penalties.append("parking risk")
        }

        if containsAny(rules.avoidedMerchants, in: text) {
            value -= 18
            penalties.append("difficult merchant")
        }

        if offer.isShoppingOrder {
            value -= 8
            penalties.append("shopping friction")
            if let count = offer.itemCount {
                if count > rules.shoppingItemHardLimit {
                    value -= 28
                    penalties.append("high item count")
                } else if count > rules.shoppingItemSoftLimit {
                    value -= 14
                    penalties.append("item count risk")
                }

                if text.contains("dollar") && count > rules.dollarStoreItemLimit {
                    value -= 18
                    penalties.append("dollar-store shopping")
                }

                if containsAny(["international", "asian", "halal", "h mart", "indian", "mexican grocery", "specialty"], in: text),
                   count > rules.specialtyGroceryItemLimit {
                    value -= 14
                    penalties.append("specialty grocery friction")
                }
            }
        }

        let hourlyBlocksGreen: Bool
        if let dph {
            hourlyBlocksGreen = dph < rules.minimumDollarsPerHour ||
                ((offer.estimatedMinutes ?? 0) > rules.maxGreenEstimatedMinutes && dph < rules.strongDollarsPerHour)
        } else {
            hourlyBlocksGreen = true
        }

        let label: OfferScoreLabel
        if value >= 25 && !hourlyBlocksGreen { label = .green }
        else if value >= 0 { label = .yellow }
        else { label = .red }

        return OfferScoreResult(label: label, value: value, reason: reason(label: label, positives: positives, penalties: penalties))
    }

    private static func searchableText(for offer: ParsedOffer) -> String {
        [offer.rawOCRText, offer.merchantText, offer.destinationText]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
    }

    private static func containsAny(_ needles: [String], in haystack: String) -> Bool {
        needles.contains { haystack.contains($0.lowercased()) }
    }

    private static func reason(label: OfferScoreLabel, positives: [String], penalties: [String]) -> String {
        switch label {
        case .green:
            if positives.contains("strong dollars per hour") { return "Strong hourly value." }
            if positives.contains("moves toward target zone") { return "Good payout, stays near target zone." }
            return positives.first.map { "\($0.capitalized)." } ?? "Likely high-value trip."
        case .yellow:
            if let penalty = penalties.first, let positive = positives.first {
                return "\(positive.capitalized) but \(penalty)."
            }
            return penalties.first.map { "Borderline: \($0)." } ?? "Borderline offer; use context."
        case .red:
            return penalties.first.map { "\($0.capitalized)." } ?? "Likely low-value trip."
        }
    }
}

struct DriverDecisionInsight: Equatable {
    var headline: String
    var efficiencySummary: String
    var timeSummary: String
    var locationSummary: String
    var merchantSummary: String
    var riskFlags: [String]
}

enum DriverDecisionIntelligence {
    static func insight(for offer: ScoredOffer, rules: CourierRules) -> DriverDecisionInsight {
        let dphText = offer.dollarsPerHour.map { String(format: "$%.0f/hr", $0) } ?? "unknown $/hr"
        let efficiency = String(format: "$%.2f/mi, %@", offer.dollarsPerMile, dphText)

        let headline: String
        switch offer.scoreLabel {
        case .green:
            headline = "Likely take if the screen details match."
        case .yellow:
            headline = "Borderline; use current position and traffic context."
        case .red:
            headline = "Likely pass unless there is a strategic reason."
        }

        let timeSummary: String
        if let dollarsPerHour = offer.dollarsPerHour, let minutes = offer.estimatedMinutes {
            if dollarsPerHour >= rules.strongDollarsPerHour {
                timeSummary = "Strong hourly pace at \(String(format: "$%.0f/hr", dollarsPerHour)) over \(minutes) min."
            } else if dollarsPerHour >= rules.minimumDollarsPerHour {
                timeSummary = "Acceptable hourly pace at \(String(format: "$%.0f/hr", dollarsPerHour)) over \(minutes) min."
            } else {
                timeSummary = "Weak hourly pace at \(String(format: "$%.0f/hr", dollarsPerHour)) over \(minutes) min."
            }
        } else {
            timeSummary = "Trip time was not detected, so hourly value is uncertain."
        }

        let text = [offer.rawOCRText, offer.merchantText, offer.destinationText]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
        let zoneSignal = GeographicIntelligence.signal(in: text, rules: rules)
        let locationSummary = zoneSignal.summary

        let merchant = offer.merchantText?.trimmingCharacters(in: .whitespacesAndNewlines)
        let merchantSummary: String
        if let merchant, !merchant.isEmpty {
            let isAvoided = rules.avoidedMerchants.contains { merchant.lowercased().contains($0.lowercased()) }
            merchantSummary = isAvoided ? "\(merchant) is on the avoided merchant list." : "Merchant detected: \(merchant)."
        } else {
            merchantSummary = "Merchant was not confidently detected."
        }

        var riskFlags: [String] = []
        if offer.dollarsPerMile < rules.minimumDollarsPerMile { riskFlags.append("low $/mi") }
        if (offer.dollarsPerHour ?? 0) < rules.minimumDollarsPerHour { riskFlags.append("low $/hr") }
        if let minutes = offer.estimatedMinutes, minutes > rules.maxGreenEstimatedMinutes { riskFlags.append("long time") }
        if zoneSignal.hasAvoidedZone { riskFlags.append("avoided zone") }
        if zoneSignal.hasParkingRisk { riskFlags.append("parking risk") }
        if merchantSummary.contains("avoided merchant") { riskFlags.append("merchant risk") }

        return DriverDecisionInsight(
            headline: headline,
            efficiencySummary: efficiency,
            timeSummary: timeSummary,
            locationSummary: locationSummary,
            merchantSummary: merchantSummary,
            riskFlags: riskFlags
        )
    }
}
