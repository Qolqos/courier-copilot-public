# Courier Copilot - Public Portfolio Excerpt

Courier Copilot is an iPhone proof-of-concept for reducing gig courier decision fatigue. It uses ReplayKit screen broadcast, on-device Vision OCR, deterministic parsing, local scoring rules, local notifications, and local logs to classify visible delivery offers as GREEN, YELLOW, or RED.

## What this proves

- Real Swift/iOS implementation exists.
- Offer OCR text is parsed into payout, mileage, estimated time, merchant, destination, and friction signals.
- Scoring is deterministic and explainable.
- The app stores structured offer logs instead of raw video.

## Public contents

- `src/CourierCopilot/Shared/OfferParser.swift`
- `src/CourierCopilot/Shared/OfferScorer.swift`
- `src/CourierCopilot/Shared/CourierModels.swift`
- `docs/ARCHITECTURE.md`

## Not included

The full Xcode project, Apple signing team ID, entitlements, app group configuration, UI, broadcast extension runtime, private debug logs, and device-specific setup files are intentionally excluded.

## Boundary

This is advisory software. It does not automate accepting offers, does not use private delivery-platform APIs, and does not store raw video.
