# Comparable products — macOS resource and local-LLM monitoring

Research date: 2026-07-27. This is a feature/market review, not a code, asset, or design audit. Product names, visual treatment, icons, copy, and implementation must remain original.

## Executive takeaways

1. **Configurable glance + drill-down is the baseline.** iStat Menus exposes independently enabled menu items, multiple compact visual forms (text, graph, history, pie), selectable refresh rate, and configurable popovers. Stats offers a broad, modular open-source counterpart. An AI gauge should make its menu-bar presence deliberately tiny, with the real explanation one click away.
2. **Local-AI monitoring is differentiated by correlation, not raw hardware data.** Anubis pairs tokens/s, time-to-first-token, model/process memory, thermal state, and GPU frequency with live CPU/GPU/power charts. That lets a user answer “why did this run slow?”—a stronger job than displaying a CPU percentage.
3. **Apple Silicon needs unified-memory literacy.** Present model/process footprint, memory pressure/swap, loaded-model residency, thermal state, and the CPU/GPU split together; do not imply that a discrete VRAM meter is authoritative. Ollama’s running-model endpoint already provides loaded model size, `size_vram`, context length, and expiry.
4. **Alerts should be sparse, explainable, and actionable.** iStat distinguishes transient banners from persistent alerts. Adapt this into user-set thresholds with debounce/cooldown and a suggested action (for example, “memory pressure sustained for 2 min — unload model / reduce context”), never a stream of threshold noise.
5. **Privacy is a product feature.** Stats is MIT-licensed but performs update/public-IP requests; mac-stats explicitly markets local operation and no telemetry; Anubis says closed-monitor data is not persisted. AI Neural Gauge can earn trust with a local-only default, explicit per-backend connection disclosure, no prompt/transcript capture, and an obvious “data retained” statement.

## Comparable products

| Product | Model | Relevant capabilities | What users appear to value / safe adaptation |
|---|---|---|---|
| [iStat Menus 7](https://diagnostics.bjango.com/mac/istatmenus/) | Commercial | Highly configurable CPU, memory, disk, network, sensors, frequency and Apple-Silicon sensor support; combined menu-bar mode. Its [documentation](https://register.bjango.com/help/istatmenus7/welcome/) describes independently enabled items, adjustable refresh and compact visual choices. | Per-metric personalization, compact information density, and a detailed dropdown. Adapt the *principle*: selectable “minimal / compact / diagnostic” gauge modes and per-metric visibility—not its layouts or chart style. |
| [Stats](https://github.com/exelban/stats) | Open source, MIT | Native menu-bar modules for CPU/GPU/memory/disk/network/battery/sensors/Bluetooth/clocks; its cited README supports [macOS 12 (Monterey) and newer](https://github.com/exelban/stats#requirements). | A broad modular baseline that users can enable only where useful. Adapt: independent modules and low-overhead sampling; disclose any network/update behavior clearly rather than inheriting it. |
| [MacMonitor](https://github.com/ryyansafar/MacMonitor) | Open source, MIT | Apple-Silicon menu-bar app plus desktop widget; direct SMC/IOReport, CPU/GPU/memory/battery/power rails/fan/network/disk. | Native hardware sources and a glanceable indicator. Adapt: source/provenance labels and graceful “unavailable” states—avoid claiming exactness where macOS exposes only estimates or private interfaces. |
| [macmon](https://github.com/vladkens/macmon) | Open source | Sudoless Apple-Silicon TUI/small window, historical averages/maxima, CPU/GPU/ANE power, temperature, JSON pipe and Prometheus server. | Expert users value exportability and history, not just a pretty icon. Adapt: optional local JSON/CSV snapshot or local API, bounded retention, and explicit “no admin required” positioning where true. |
| [asitop](https://github.com/tlkh/asitop) | Open source, MIT | Apple-Silicon CLI for CPU/GPU/ANE utilization and power, frequencies, memory/swap, rolling charts; relies on `powermetrics` and requires sudo. | Its popularity demonstrates demand for power/ANE data during local LLM work. Adapt: surface permission cost up front; prefer no-privilege metrics as a baseline and make any elevated telemetry opt-in. |
| [Anubis](https://github.com/uncSoft/anubis-oss) | Open-source project | Local-LLM benchmarking/monitoring for Ollama, LM Studio, MLX, vLLM, LocalAI and llama.cpp: tokens/s, TTFT, process/model memory, CPU/GPU/power/thermal/GPU frequency, auto-detection and a floating HUD. States monitor data is memory-only and discarded when closed. | The clearest direct comparable: inference KPI + hardware telemetry + backend/process association. Adapt: backend-agnostic adapter layer; run timeline that aligns request phases (load, prefill, decode) to resource changes; user-controlled process matching. |
| [Ollama](https://docs.ollama.com/api/ps) | Commercial/open local runtime | Local API lists models presently loaded in memory, including model/quantization metadata, loaded size, `size_vram`, context length, and unload expiry. | A lightweight, permissionless source for backend state. Adapt: show “loaded” vs “active,” expected unload time, model/quant/context, and connection state; do not inspect prompts by default. |

## Product opportunities for AI Neural Gauge

### Information architecture

- **Menu bar:** one original, accessible status glyph plus one optional number. Default to the user’s chosen bottleneck metric (for example, memory pressure or active inference throughput), not a rotating wall of statistics.
- **Popover:** three layers: *Now* (current model/backend, tokens/s or idle, CPU/GPU/ANE, memory pressure); *Why* (a short causal reading such as “decode speed fell while thermal pressure became serious”); *History* (last 5–30 minutes, downsampled).
- **Run timeline:** mark backend lifecycle and inference phases—model load, prefill/TTFT, decode, idle/unload—against resources. This fills the gap between system monitors (hardware-only) and most chat runtimes (model-only).
- **Confidence/provenance:** label values as “backend reported,” “macOS sampled,” or “estimated”; show “not available” rather than invented precision.

### Alerts and automation

- Offer opt-in rules for sustained (not instantaneous) memory pressure, swap growth, thermal state, backend disconnect, process unexpectedly ending, and throughput regression relative to that model’s recent baseline.
- Every alert needs a threshold, duration, cooldown, severity, and one-click suppress/adjust. Default to notification-center banners; reserve persistent alerts for user-selected critical states.
- Keep automation local by default. If a future action can unload a model or change a backend setting, make it separately authorized and reversible; monitoring should never kill a process automatically by default.

### Privacy and trust contract

- Make **local-only telemetry** the default: no prompts, completions, file paths, model contents, or process command lines stored or transmitted unless the user expressly enables a diagnostic export.
- List each backend endpoint, its local/remote classification, polling interval, and the exact fields read. Treat a non-loopback endpoint as a conspicuous privacy boundary.
- Retain only a bounded local time series; provide Clear History and Export controls. State this in-product, not solely in a privacy policy.

## Gaps to avoid

- A generic CPU/GPU widget with “AI” branding: it does not explain inference performance or model residency.
- Alert fatigue from instantaneous thresholds and no cooldown.
- Treating Apple unified memory as discrete GPU VRAM, or reporting private-sensor values without availability/error context.
- Silent telemetry or an opaque backend scan. Detection should be visible, scoped, and overridable.
- Copying any competitor’s icons, wording, chart composition, navigation, or source code. MIT licensing permits code reuse only with its license obligations; the recommended approach is independent implementation of the functional concepts above.

## Source notes

- iStat Menus: [product page](https://diagnostics.bjango.com/mac/istatmenus/), [configuration documentation](https://register.bjango.com/help/istatmenus7/welcome/), and [notification behavior](https://diagnostics.bjango.com/help/istatmenus6/notifications/).
- Open source repositories: [Stats](https://github.com/exelban/stats), [MacMonitor](https://github.com/ryyansafar/MacMonitor), [macmon](https://github.com/vladkens/macmon), [asitop](https://github.com/tlkh/asitop), [Anubis](https://github.com/uncSoft/anubis-oss).
- Backend reference: [Ollama running-models API](https://docs.ollama.com/api/ps) and [Ollama FAQ: model GPU/CPU residency](https://github.com/ollama/ollama/blob/main/docs/faq.mdx).
