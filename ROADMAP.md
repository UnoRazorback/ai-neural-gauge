# Roadmap

AI Neural Gauge is intended to explain AI workload impact, not become a generic wall of hardware statistics. This roadmap is based on original product design plus the feature-level market review in [docs/research/comparable-products-2026-07.md](docs/research/comparable-products-2026-07.md); it does not incorporate competitor code or assets.

## Shipped in v0.3.1

- Visible **macOS sampled**, **Backend reported**, and **Estimated** provenance labels for diagnostics.
- Minimal, Compact, and Diagnostic menu-bar modes, with Compact AI memory as the default.
- Normalized local-backend states: Active when explicitly reported, Loaded, Idle, Disconnected, and Activity unavailable. Model residency alone is never treated as proof of active inference.
- Structured sustained alerts with severity, condition, correlation context, a suggested local action, Settings adjustment, and per-kind one-hour suppression.
- Signed UI acceptance for silent launch, explicit dashboard opening, and Compact/Diagnostic menu-bar output.

## v0.4 candidates

- Add a bounded, user-controlled persistent local history with an obvious Clear History action.
- Provide privacy-safe JSON or CSV snapshot/history export with explicit provenance and availability fields.
- Explore local comparisons and optional Pro packaging only after the local history and export privacy contract is designed.

## Investigation

- Align model load, prefill/time-to-first-token, decode, idle, and unload phases with CPU, unified memory, thermal state, and throughput when a backend exposes those phases.
- Compare a model’s recent local baseline with the current run to explain throughput regressions without uploading data.
- Explore opt-in, reversible local automations such as opening the relevant backend controls; monitoring must never kill or unload a model by default.

## Guardrails

- No prompt or completion capture by default.
- No silent network discovery or non-loopback polling.
- No invented Apple Neural Engine or discrete-VRAM precision.
- No persistent history without an obvious retention control and clear-data action.
- No alert without a threshold, sustained duration, cooldown, severity, and actionable explanation.
