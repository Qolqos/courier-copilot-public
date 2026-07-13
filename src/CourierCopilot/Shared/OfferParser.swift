import Foundation

enum OfferParser {
    static func parseOffer(from text: String, appMode: CourierAppMode, confidence: Float) -> ParsedOffer? {
        let normalized = normalize(text)
        guard looksOfferLike(normalized) else { return nil }
        let offerText = primaryOfferText(from: normalized) ?? normalized
        guard let payout = payoutAmount(in: offerText) ?? payoutAmount(in: normalized) else { return nil }
        guard let miles = mileage(in: offerText) ?? mileage(in: normalized) else { return nil }

        return ParsedOffer(
            appMode: appMode,
            payout: payout,
            miles: miles,
            merchantText: merchantLine(from: offerText),
            destinationText: destinationLine(from: offerText),
            itemCount: firstInteger(in: offerText, pattern: #"([0-9]+)\s*(?:items|item)\b"#) ?? firstInteger(in: normalized, pattern: #"([0-9]+)\s*(?:items|item)\b"#),
            estimatedMinutes: estimatedDurationMinutes(from: offerText, preferredMiles: miles) ?? estimatedDurationMinutes(from: normalized, preferredMiles: miles),
            isShoppingOrder: isShoppingOrder(offerText) || isShoppingOrder(normalized),
            rawOCRText: normalized,
            ocrConfidence: confidence
        )
    }

    static func parseTakenRide(from text: String, appMode: CourierAppMode, confidence: Float, detectedAt: Date = Date()) -> TakenRideDetection? {
        let normalized = normalize(text)
        let lower = normalized.lowercased()
        guard !normalized.isEmpty else { return nil }
        guard !looksLikeCourierCopilotScreen(lower) else { return nil }
        guard !looksOfferLike(normalized) else { return nil }

        let strongSignals = [
            "navigate",
            "start delivery",
            "confirm pickup",
            "complete pickup",
            "verify order",
            "pickup by",
            "pick up by",
            "head to pickup",
            "head to pick up",
            "arrived at pickup",
            "arrived at pick up",
            "start shopping",
            "shopping list",
            "order details",
            "delivery in progress"
        ]
        let routeSignals = [
            "pick up",
            "pickup",
            "drop off",
            "dropoff",
            "deliver to",
            "directions",
            "customer",
            "order number",
            "order #"
        ]
        let matchedStrong = strongSignals.filter { lower.contains($0) }
        let matchedRoute = routeSignals.filter { lower.contains($0) }

        guard !matchedStrong.isEmpty || matchedRoute.count >= 2 else { return nil }

        let reason: String
        if !matchedStrong.isEmpty {
            reason = "active order screen: \(matchedStrong.prefix(2).joined(separator: ", "))"
        } else {
            reason = "active route screen: \(matchedRoute.prefix(3).joined(separator: ", "))"
        }

        return TakenRideDetection(
            appMode: appMode,
            detectedAt: detectedAt,
            merchantText: activeRideMerchantLine(from: normalized),
            destinationText: activeRideDestinationLine(from: normalized),
            rawOCRText: normalized,
            ocrConfidence: confidence,
            detectionReason: reason
        )
    }

    static func looksOfferLike(_ text: String) -> Bool {
        let lower = text.lowercased()
        guard !looksLikeCourierCopilotScreen(lower) else { return false }

        let hasMoney = lower.range(of: #"\$\s*[0-9]+(?:\.[0-9]{1,2})?"#, options: .regularExpression) != nil
        let hasMiles = lower.range(of: #"[0-9]+(?:\.[0-9]+)?\s*(mi|mile|miles)\b"#, options: .regularExpression) != nil
        let hasDeliveryWords = ["delivery", "deliver", "trip", "exclusive", "pickup", "pick up", "shop", "estimated"].contains { lower.contains($0) }
        let hasOfferStructure = ["guaranteed", "incl. tip", "expected tip", " total", "accept"].contains { lower.contains($0) }
        let hasTripTotal = lower.range(of: #"\b[0-9]+\s*(?:min|mins|minute|minutes)\s*\(\s*[0-9]+(?:\.[0-9]+)?\s*(?:mi|mile|miles)\s*\)\s*total\b"#, options: .regularExpression) != nil
        return hasMoney && hasMiles && (hasDeliveryWords || hasOfferStructure || hasTripTotal)
    }

    static func debugSignalSummary(from text: String) -> String {
        let lower = normalize(text).lowercased()
        let hasMoney = lower.range(of: #"\$\s*[0-9]+(?:\.[0-9]{1,2})?"#, options: .regularExpression) != nil
        let hasMiles = lower.range(of: #"[0-9]+(?:\.[0-9]+)?\s*(mi|mile|miles)\b"#, options: .regularExpression) != nil
        let hasDeliveryWords = ["delivery", "deliver", "trip", "exclusive", "pickup", "pick up", "shop", "estimated"].contains { lower.contains($0) }
        let hasTripTotal = lower.range(of: #"\b[0-9]+\s*(?:min|mins|minute|minutes)\s*\(\s*[0-9]+(?:\.[0-9]+)?\s*(?:mi|mile|miles)\s*\)\s*total\b"#, options: .regularExpression) != nil
        return "money=\(hasMoney) miles=\(hasMiles) deliveryWords=\(hasDeliveryWords) tripTotal=\(hasTripTotal)"
    }

    private static func normalize(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: "\n\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func looksLikeCourierCopilotScreen(_ lower: String) -> Bool {
        let lines = lower
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if lines.first == "logs" || lines.first == "debug" || lines.first == "courier copilot" {
            return true
        }

        let containsOwnBrand = lower.contains("courier copilot")
        let containsOwnScoreText = lower.contains("yellow- maybe") || lower.contains("yellow - maybe") || lower.contains("green - take") || lower.contains("red - pass")
        let containsOwnReasonText = lower.contains("borderline offer; use context") || lower.contains("low dollars per mile") || lower.contains("per mile.")
        return containsOwnBrand || containsOwnScoreText || (lines.first == "logs" && containsOwnReasonText)
    }

    private struct NumericCandidate {
        let raw: String
        let value: Double
    }

    private static func primaryOfferText(from text: String) -> String? {
        let lines = cleanLines(text)
        guard !lines.isEmpty else { return nil }

        for payoutIndex in lines.indices where containsMoney(lines[payoutIndex]) {
            let searchEnd = min(lines.count - 1, payoutIndex + 8)
            guard let totalIndex = (payoutIndex...searchEnd).first(where: { looksLikeTripTotalLine(lines[$0]) }) else {
                continue
            }

            var endIndex = min(lines.count - 1, totalIndex + 3)
            if let acceptIndex = (totalIndex...min(lines.count - 1, totalIndex + 6)).first(where: { lines[$0].lowercased().contains("accept") }) {
                endIndex = min(endIndex, acceptIndex)
            }

            let offerStartIndex = (payoutIndex...totalIndex).last(where: { containsMoney(lines[$0]) }) ?? payoutIndex
            let block = lines[offerStartIndex...endIndex].joined(separator: "\n")
            if payoutAmount(in: block) != nil, mileage(in: block) != nil {
                return block
            }
        }

        return nil
    }

    private static func containsMoney(_ text: String) -> Bool {
        text.range(of: #"\$\s*[0-9]+(?:\.[0-9]{1,2})?"#, options: .regularExpression) != nil
    }

    private static func looksLikeTripTotalLine(_ text: String) -> Bool {
        text.lowercased().range(of: #"\b[0-9]+\s*(?:min|mins|minute|minutes)\s*\(\s*[0-9]+(?:\.[0-9]+)?\s*(?:mi|mile|miles)\s*\)\s*total\b"#, options: .regularExpression) != nil
    }

    private static func payoutAmount(in text: String) -> Double? {
        let candidates = numericCandidates(in: text, pattern: #"\$\s*([0-9]+(?:\.[0-9]{1,2})?)"#)
        if let clean = candidates.first(where: { $0.value >= 2 && $0.value <= 80 }) {
            return clean.value
        }
        return candidates.compactMap(repairPayoutCandidate).first
    }

    private static func mileage(in text: String) -> Double? {
        let candidates = numericCandidates(in: text, pattern: #"([0-9]+(?:\.[0-9]+)?)\s*(?:mi|mile|miles)\b"#)
        return candidates.compactMap(repairMileageCandidate).first
    }

    private static func repairPayoutCandidate(_ candidate: NumericCandidate) -> Double? {
        if candidate.value >= 2 && candidate.value <= 80 {
            return candidate.value
        }

        // OCR can glue nearby digits onto the payout, e.g. "$216.87" when the visible offer is "$16.87".
        guard candidate.value > 80 else { return nil }
        return repairLeadingDigitContamination(candidate.raw, min: 2, max: 80)
    }

    private static func repairMileageCandidate(_ candidate: NumericCandidate) -> Double? {
        if candidate.value > 0 && candidate.value <= 60 {
            return candidate.value
        }

        // OCR can glue ETA/time digits onto mileage, e.g. "3122.7 mi" when the visible mileage is "22.7 mi".
        guard candidate.value > 60 else { return nil }
        return repairLeadingDigitContamination(candidate.raw, min: 0.1, max: 60)
    }

    private static func repairLeadingDigitContamination(_ raw: String, min: Double, max: Double) -> Double? {
        let cleaned = raw.replacingOccurrences(of: ",", with: "")
        guard let dotIndex = cleaned.firstIndex(of: ".") else { return nil }
        var whole = String(cleaned[..<dotIndex])
        let decimal = String(cleaned[dotIndex...])

        while whole.count > 1 {
            whole.removeFirst()
            if let repaired = Double(whole + decimal), repaired >= min, repaired <= max {
                return repaired
            }
        }

        return nil
    }

    private static func estimatedDurationMinutes(from text: String, preferredMiles: Double? = nil) -> Int? {
        if let preferredMiles,
           let tripTotal = estimatedTripTotalMinutes(from: text, preferredMiles: preferredMiles) {
            return tripTotal
        }

        let patterns = [
            #"(?:(\d+)\s*(?:hr|hrs|hour|hours|h)\s*)?(\d+)\s*(?:min|mins|minute|minutes|m)\b"#,
            #"(\d+)\s*(?:hr|hrs|hour|hours|h)\b"#
        ]
        var matches: [Int] = []

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            regex.enumerateMatches(in: text, options: [], range: range) { result, _, _ in
                guard let result else { return }
                let total: Int?
                if result.numberOfRanges == 3 {
                    let hours = integerValue(in: text, at: result.range(at: 1)) ?? 0
                    let minutes = integerValue(in: text, at: result.range(at: 2)) ?? 0
                    total = hours * 60 + minutes
                } else if result.numberOfRanges == 2, let hours = integerValue(in: text, at: result.range(at: 1)) {
                    total = hours * 60
                } else {
                    total = nil
                }

                if let total, total >= 5, total <= 180 {
                    matches.append(total)
                }
            }
        }

        // If OCR sees both pickup ETA and total trip time, the larger value is usually the useful estimate.
        return matches.max()
    }

    private static func estimatedTripTotalMinutes(from text: String, preferredMiles: Double) -> Int? {
        guard let regex = try? NSRegularExpression(
            pattern: #"\b([0-9]+)\s*(?:min|mins|minute|minutes)\s*\(\s*([0-9]+(?:\.[0-9]+)?)\s*(?:mi|mile|miles)\s*\)\s*total\b"#,
            options: [.caseInsensitive]
        ) else { return nil }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, options: [], range: range).compactMap { match -> (minutes: Int, miles: Double)? in
            guard
                let minutes = integerValue(in: text, at: match.range(at: 1)),
                let miles = doubleValue(in: text, at: match.range(at: 2)),
                minutes >= 5,
                minutes <= 180
            else {
                return nil
            }
            return (minutes, miles)
        }

        return matches.first(where: { abs($0.miles - preferredMiles) <= 0.2 })?.minutes ?? matches.first?.minutes
    }

    private static func isShoppingOrder(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("shop") || lower.contains("items") || lower.contains("item") || lower.contains("shopping")
    }

    private static func merchantLine(from text: String) -> String? {
        let lines = cleanLines(text)
        if let totalIndex = lines.firstIndex(where: looksLikeTripTotalLine) {
            return nextContentLine(after: totalIndex, in: lines)
        }

        let markerWords = ["pick up", "pickup", "shop", "restaurant", "store"]
        for (index, line) in lines.enumerated() {
            let lower = line.lowercased()
            if markerWords.contains(where: { lower.contains($0) }) {
                if index + 1 < lines.count {
                    return lines[index + 1]
                }
                return line
            }
        }
        return lines.first { line in
            let lower = line.lowercased()
            return !lower.contains("$") && !lower.contains("mile") && !lower.contains("min") && line.count >= 3
        }
    }

    private static func destinationLine(from text: String) -> String? {
        let lines = cleanLines(text)
        if let totalIndex = lines.firstIndex(where: looksLikeTripTotalLine),
           let merchantIndex = nextContentLineIndex(after: totalIndex, in: lines) {
            return nextContentLine(after: merchantIndex, in: lines)
        }

        let markers = ["dropoff", "drop off", "deliver to", "toward", "destination"]
        for (index, line) in lines.enumerated() {
            let lower = line.lowercased()
            if markers.contains(where: { lower.contains($0) }) {
                if index + 1 < lines.count {
                    return lines[index + 1]
                }
                return line
            }
        }
        return lines.last { line in
            let lower = line.lowercased()
            return !lower.contains("$") && !lower.contains("mile") && !lower.contains("min") && line.count >= 3
        }
    }

    private static func activeRideMerchantLine(from text: String) -> String? {
        let lines = cleanLines(text)
        let markerWords = ["pickup", "pick up", "restaurant", "store", "merchant"]
        for (index, line) in lines.enumerated() {
            let lower = line.lowercased()
            if markerWords.contains(where: { lower.contains($0) }) {
                return nextContentLine(after: index, in: lines)
            }
        }

        return lines.first { line in
            let lower = line.lowercased()
            return line.count >= 3 &&
                !lower.contains("navigate") &&
                !lower.contains("delivery") &&
                !lower.contains("drop") &&
                !lower.contains("customer")
        }
    }

    private static func activeRideDestinationLine(from text: String) -> String? {
        let lines = cleanLines(text)
        let markerWords = ["drop off", "dropoff", "deliver to", "destination", "customer"]
        for (index, line) in lines.enumerated() {
            let lower = line.lowercased()
            if markerWords.contains(where: { lower.contains($0) }) {
                return nextContentLine(after: index, in: lines)
            }
        }

        return lines.last { line in
            let lower = line.lowercased()
            return line.count >= 3 &&
                !lower.contains("navigate") &&
                !lower.contains("pickup") &&
                !lower.contains("pick up") &&
                !lower.contains("delivery")
        }
    }

    private static func cleanLines(_ text: String) -> [String] {
        text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func nextContentLine(after index: Int, in lines: [String]) -> String? {
        guard let nextIndex = nextContentLineIndex(after: index, in: lines) else { return nil }
        return lines[nextIndex]
    }

    private static func nextContentLineIndex(after index: Int, in lines: [String]) -> Int? {
        guard index + 1 < lines.count else { return nil }
        for candidateIndex in (index + 1)..<lines.count {
            let lower = lines[candidateIndex].lowercased()
            if lower == "accept" || lower.contains("guaranteed") || lower.contains("$") || lower.contains(" total") {
                continue
            }
            if lower.contains("per mile") || lower.contains("/hr") || lower.contains("google") {
                continue
            }
            return candidateIndex
        }
        return nil
    }

    private static func firstDouble(in text: String, pattern: String) -> Double? {
        numericCandidates(in: text, pattern: pattern).first?.value
    }

    private static func numericCandidates(in text: String, pattern: String) -> [NumericCandidate] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard match.numberOfRanges > 1 else { return nil }
            let raw = (text as NSString).substring(with: match.range(at: 1))
            guard let value = Double(raw) else { return nil }
            return NumericCandidate(raw: raw, value: value)
        }
    }

    private static func firstInteger(in text: String, pattern: String) -> Int? {
        guard let match = firstMatch(in: text, pattern: pattern), match.numberOfRanges > 1 else { return nil }
        return integerValue(in: text, at: match.range(at: 1))
    }

    private static func integerValue(in text: String, at range: NSRange) -> Int? {
        guard range.location != NSNotFound else { return nil }
        let value = (text as NSString).substring(with: range)
        return Int(value)
    }

    private static func doubleValue(in text: String, at range: NSRange) -> Double? {
        guard range.location != NSNotFound else { return nil }
        let value = (text as NSString).substring(with: range)
        return Double(value)
    }

    private static func firstMatch(in text: String, pattern: String) -> NSTextCheckingResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range)
    }
}
