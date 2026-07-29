# App Store Sandbox Compatibility

This is a point-in-time compatibility probe for a possible Mac App Store
edition of AI Neural Gauge. It is not a promise that every collector will be
available on every Mac or macOS release, and the probe target is not a shipping
product.

## Evidence

- Run date: 2026-07-28
- Toolchain: Xcode 27.0 beta 4 (build 27A5228h)
- Runtime: Apple-silicon Mac, macOS, App Sandbox enabled
- Probe permissions: no optional permissions granted; Full Disk Access was not
  granted
- Browser follow-up: on 2026-07-28, Safari was running and the rebuilt sandbox
  probe attempted the automation path once. The result was `restricted`; no
  Automation prompt appeared or was accepted, and no permission was granted.

| Collector | Status | Privacy-safe diagnostic |
|---|---|---|
| `process-list` | `restricted` | Collector could not obtain fresh process metrics in App Sandbox. |
| `system-cpu` | `supported` | Metric is available. |
| `per-core-cpu` | `supported` | Metric is available. |
| `memory-pressure` | `supported` | Metric is available. |
| `swap` | `supported` | Metric is available. |
| `gpu` | `supported` | Collector completed without exporting device details. |
| `power` | `supported` | Metric is available. |
| `thermal` | `supported` | Metric is available. |
| `ollama` | `supported` | Loopback collector completed without exporting model details. |
| `lm-studio` | `restricted` | Collector failed while running in App Sandbox. |
| `claude-code-sessions` | `restricted` | App Sandbox does not grant access to session directories. |
| `codex-sessions` | `restricted` | App Sandbox does not grant access to session directories. |
| `browser-automation` | `restricted` | Browser automation failed while running in App Sandbox. |
| `notifications` | `permissionRequired` | User authorization is required. |
| `launch-at-login` | `unavailable` | Launch-at-login service is unavailable for the probe. |

The generated report contained exactly one result for each of the 15 required
collectors. It contained statuses and generic diagnostics only; no process
arguments, model names, session data, browser content, usernames, or filesystem
paths were copied into this document. The browser row above uses the controlled
follow-up result; the original run's empty browser result did not prove that a
supported browser had actually been queried.

## Product implications

The required sandbox baseline passed in this run: system CPU, memory pressure,
power, thermal state, and Ollama loopback status were supported. Restricted or
permission-gated collectors reported explicit states instead of fabricated zero
values.

The LM Studio endpoint was not independently confirmed to be running or
reachable during the probe. Its captured `restricted` result is therefore
inconclusive: an absent service, refused connection, timeout, or malformed
response can produce the same generic state. This run did not demonstrate
either LM Studio compatibility or incompatibility with App Sandbox.

Browser automation was attempted in the controlled follow-up and failed under
the probe's current App Sandbox entitlements. No permission prompt appeared, so
this run demonstrated a restricted result rather than a permission-required
result. The scanner distinguishes these outcomes without exporting tab content:

- no supported browser running: unavailable, automation not exercised;
- a supported browser queried successfully with no matching tabs: supported,
  automation exercised;
- an Apple-event denial: permission required;
- another automation failure: restricted.

No Apple-events entitlement or usage-description key was added in this spike.
Browser automation is therefore excluded from the shipping supported set under
the current entitlements. Any future entitlement decision requires a separate,
explicitly scoped review and another controlled validation before that changes.

A production Mac App Store target must be capability-aware. Process-level
attribution, local session metadata, and launch at login cannot be assumed from
this probe, while LM Studio and browser automation need controlled follow-ups.
Direct distribution can retain the broader collector set while the App Store
edition exposes only collectors demonstrated to work under App Sandbox, with
truthful unavailable and permission-required states for the rest.
