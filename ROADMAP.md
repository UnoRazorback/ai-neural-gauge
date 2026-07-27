# Roadmap

AI Neural Gauge is intended to explain AI workload impact, not become a generic wall of hardware statistics. This roadmap is based on original product design plus the feature-level market review in [docs/research/comparable-products-2026-07.md](docs/research/comparable-products-2026-07.md); it does not incorporate competitor code or assets.

## Near term

- Add visible provenance tags—macOS sampled, backend reported, or estimated—to every diagnostic value.
- Make the glance configurable with minimal, compact, and diagnostic menu-bar modes while keeping one clear default.
- Expand local-backend adapters behind a common interface and distinguish loaded, actively inferring, idle, and disconnected states.
- Improve sustained alerts with an explanation, suggested local action, and one-click suppress or threshold adjustment.
- Add a bounded, user-controlled local history with Clear History and privacy-safe export.

## Investigation

- Align model load, prefill/time-to-first-token, decode, idle, and unload phases with CPU, unified memory, thermal state, and throughput when a backend exposes those phases.
- Compare a model’s recent local baseline with the current run to explain throughput regressions without uploading data.
- Provide a local-only JSON or CSV snapshot export with explicit provenance and availability fields.
- Explore opt-in, reversible local automations such as opening the relevant backend controls; monitoring must never kill or unload a model by default.

## Guardrails

- No prompt or completion capture by default.
- No silent network discovery or non-loopback polling.
- No invented Apple Neural Engine or discrete-VRAM precision.
- No persistent history without an obvious retention control and clear-data action.
- No alert without a threshold, sustained duration, cooldown, severity, and actionable explanation.
