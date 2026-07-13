# Architecture

```mermaid
flowchart LR
  A[Live offer screen] --> B[ReplayKit broadcast]
  B --> C[Vision OCR]
  C --> D[Offer parser]
  D --> E[Metric calculation]
  E --> F[Rules/scoring engine]
  F --> G{Decision}
  G -->|Green| H[Take notification]
  G -->|Yellow| I[Review notification]
  G -->|Red| J[Pass notification]
  H --> K[Local log/export]
  I --> K
  J --> K
```

The public repo includes only selected Swift parser, scorer, and model files. Signing files, entitlements, project files, app group configuration, logs, UI, and extension runtime are excluded.
