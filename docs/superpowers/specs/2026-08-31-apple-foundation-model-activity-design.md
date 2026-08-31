# Apple Foundation Models Activity Monitoring Design

**Date:** 2026-08-31
**Status:** Approved direction; written contract awaiting final review
**Targets:** AI Neural Gauge v0.3.2 and LocalOCR Studio / MCP MacVision

## Goal

Close AI Neural Gauge's Apple Foundation Models blind spot without claiming that macOS exposes authoritative, system-wide model telemetry. The release will identify supported LocalOCR processes, accept a privacy-safe activity signal from LocalOCR Studio when it invokes Apple's Foundation Models framework, and show a clearly estimated fallback when macOS neural services exhibit a correlated burst without a cooperative signal.

## Product Truthfulness

Apple's public Foundation Models API lets the app that owns a `LanguageModelSession` observe its own response lifecycle and usage. It does not provide AI Neural Gauge with a public system-wide observer that identifies every Foundation Models request or attributes Apple Neural Engine work to a specific third-party app.

Accordingly, AI Neural Gauge must distinguish three evidence levels:

1. **macOS sampled** — CPU and memory sampled from visible processes.
2. **App reported** — a cooperating local app explicitly reported that it started or stopped a Foundation Models response.
3. **Estimated** — correlated Apple service activity suggests on-device neural work, but neither the framework nor an app directly identified the workload.

The UI must never relabel estimated evidence as active Apple Foundation Models, name a model that Apple has not exposed, or attribute generic Apple service activity to LocalOCR.

## Scope

### AI Neural Gauge

- Recognize `LocalOCR Studio`, `localocr`, and `localocr-mcp` as known AI-capable processes and group them under **LocalOCR Studio / MCP MacVision**.
- Add Apple Foundation Models as an activity source, separate from loopback backends such as Ollama and LM Studio.
- Receive cooperative begin/end events from LocalOCR Studio.
- Expire abandoned cooperative activity automatically.
- Detect a conservative, correlated Apple neural-service burst as an estimated fallback.
- Display provenance and plain-language uncertainty in the menu bar panel and full dashboard.
- Include only source state and safe categories in copied diagnostics.

### LocalOCR Studio / MCP MacVision

- Emit begin and end signals immediately around live `LanguageModelSession.respond` calls.
- Cover summarize, organize, and extract, including error and cancellation paths.
- Emit no document, prompt, response, filename, model identifier, token count, or user-supplied metadata.
- Continue functioning normally if AI Neural Gauge is absent.

## Non-goals

- System-wide authoritative Foundation Models attribution.
- Direct Apple Neural Engine utilization percentages.
- Monitoring Siri, Writing Tools, Vision, Core ML, or every process that may use `aned`.
- Persistent activity history in either app.
- A network service, loopback API, shared database, App Group entitlement, or cloud telemetry.
- Treating all LocalOCR OCR work as Foundation Models activity.

## Cooperative Signal Contract

The first implementation uses `DistributedNotificationCenter`, which is available on macOS and does not require a network listener or shared storage. To remain compatible with App Sandbox, notifications carry no `userInfo` dictionary.

The fixed notification names are:

- `com.rayconsulting.localocr.foundation-models.activity-began.v1`
- `com.rayconsulting.localocr.foundation-models.activity-ended.v1`

The notification `object` is the stable sender identifier `com.rayconsulting.localocr`. No dynamic fields are transmitted.

LocalOCR maintains an in-process count of concurrent live response calls:

- transition from zero to one posts `activity-began`;
- transition from one to zero posts `activity-ended`;
- each response boundary uses guaranteed cleanup so throwing and cancellation decrement the count;
- a process crash may omit `activity-ended`, so the receiver cannot depend on it indefinitely.

AI Neural Gauge treats this signal as cooperative evidence, not authenticated telemetry. A begin event sets an in-memory lease for 45 seconds. While activity remains in progress, LocalOCR refreshes the begin lease at most every 15 seconds. An end event clears it immediately. If no refresh or end arrives, the lease expires and the UI returns to inactive. Duplicate or out-of-order events must not produce negative counts or permanent activity.

The signal listener starts with monitoring, unregisters cleanly on teardown, and performs all mutable state changes on an isolated actor or equivalent serial boundary.

## Estimated Apple Neural Activity

The fallback observes only process-list samples already collected locally by AI Neural Gauge. It does not launch `powermetrics`, request administrator privileges, read private logs, or add a faster polling loop.

Candidate service names are initially limited to:

- `aned`
- `modelmanagerd`
- `modelcatalogd`
- `GenerativeExperiencesSafetyInferenceProvider`

An estimated activity begins only when a sample contains activity above tested thresholds in at least two independent service families, one of which must be `aned` or `GenerativeExperiencesSafetyInferenceProvider`. A lone `aned`, model catalog maintenance, or one background daemon is insufficient.

The detector requires two qualifying monitoring samples before presenting the fallback and retains it only for a short tested decay window. Thresholds and windows live in a dedicated detector with injected time so they are deterministic in tests. They are not user-adjustable in v0.3.2.

The displayed copy is:

- title: **Possible Apple on-device neural activity**
- detail: **Estimated from correlated macOS services; the app and model are not identifiable.**
- provenance: **Estimated**

Estimated service CPU and memory are not added to AI application totals. This avoids charging shared macOS services to a third-party app or inflating its resources.

## Activity Model and UI

`MetricProvenance` gains `appReported`, with user-facing copy that says the activity was reported by a cooperating local app. `WorkloadActivity.Kind` gains an Apple Foundation Models activity kind. The cooperative and estimated states use the same activity presentation surface but remain distinct through provenance and copy.

Priority is:

1. cooperative LocalOCR activity, shown as **Apple Foundation Models · LocalOCR Studio** with **App reported** provenance;
2. estimated correlated activity only when no cooperative activity is current;
3. no Apple activity row when neither evidence type is present.

The menu bar should expose the current state without requiring the full dashboard. It must not replace or distort the existing leading-app, AI CPU, or AI memory fields. The full dashboard includes the same activity and provenance language.

## Process Classification

Recognition is based on the executable or app process name, not arbitrary command arguments:

- `LocalOCR Studio` maps to **LocalOCR Studio / MCP MacVision**;
- exact command names `localocr` and `localocr-mcp` map to the same product group;
- generic `ocr_service` weak-argument matching remains unchanged;
- Apple service daemons are never classified as known AI apps and never become descendants of LocalOCR solely because their CPU rises.

This records ordinary LocalOCR process CPU and memory while avoiding the false claim that every OCR operation is language-model inference.

## Privacy and Security

- All observations and signals remain on the current Mac and user session.
- The cooperative notification contains two fixed names and one fixed sender string only.
- No text, document metadata, model output, token count, file path, URL, process arguments, or unique operation identifier crosses the app boundary.
- No signal is written to disk or included in persistent analytics.
- A different local process could spoof a distributed notification, so the UI calls it **App reported**, not verified or authoritative.
- Diagnostics may report `Apple Foundation Models: active, app reported`, `possible, estimated`, or `inactive`; they must not include raw notification payloads or daemon details.

## Failure Handling

- If AI Neural Gauge is not running, LocalOCR's posts are harmless and generation continues.
- If LocalOCR exits during generation, the receiver lease expires.
- If an end event is missed, the lease expires.
- If the generic detector sees only one service, no Apple activity is shown.
- If cooperative evidence and estimated evidence overlap, cooperative evidence wins and only one Apple activity row appears.
- Monitoring pause freezes the last visible sample using existing stale-state behavior; resuming re-evaluates leases against current time.
- Unsupported macOS versions compile without importing Foundation Models in AI Neural Gauge.

## Testing

### AI Neural Gauge unit tests

- LocalOCR Studio, `localocr`, and `localocr-mcp` exact-name classification and canonical grouping.
- False-positive protection for paths or unrelated arguments containing `localocr`.
- `appReported` provenance title, help, diagnostics, and accessibility copy.
- Cooperative begin, refresh, end, duplicate end, missed end, expiry, and out-of-order handling.
- Estimated detector positive sequence, one-service rejection, model-management-only rejection, decay, and reset.
- Cooperative-over-estimated precedence.
- Estimated service resources excluded from AI totals.
- Privacy allowlist proving no content-bearing fields exist in the signal API.

### LocalOCR unit tests

- begin/end around successful summarize, organize, and extract response calls;
- end emitted on thrown generation errors and cancellation;
- concurrent calls post only the required zero-to-one and one-to-zero transitions;
- lease refresh is rate-limited;
- notification object and names are fixed and `userInfo` is always nil;
- a failing or absent notification center never changes generation results.

### Integration acceptance

1. Run AI Neural Gauge and LocalOCR Studio on the same signed-in Mac user session.
2. Trigger a real Apple Foundation Models summarize action.
3. Confirm the menu bar and dashboard show **Apple Foundation Models · LocalOCR Studio — App reported** while the response runs.
4. Confirm the row clears after completion or the expiry window.
5. Run a standalone Foundation Models probe without cooperative signaling and confirm only the estimated wording appears when the correlated detector qualifies.
6. Confirm ordinary Vision OCR does not produce an App reported Foundation Models row.
7. Repeat with App Sandbox builds to verify no-payload distributed notifications cross the process boundary.

## Delivery Sequence

1. Add failing AI Neural Gauge tests for classification, provenance, lease state, detector behavior, precedence, UI copy, and privacy.
2. Implement the AI Neural Gauge activity receiver and presentation.
3. Add failing LocalOCR tests for response-boundary signaling.
4. Implement the LocalOCR notifier in its own worktree based on current `origin/main`.
5. Run focused unit suites, full project tests, signed local builds, and the cross-app manual acceptance.
6. Keep commits and branches separate by repository. Pushing, merging, signing for distribution, publishing, and installing remain separate approval gates.
