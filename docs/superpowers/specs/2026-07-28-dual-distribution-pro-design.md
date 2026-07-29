# AI Neural Gauge Dual Distribution and Pro Design

Date: 2026-07-28
Status: Approved design

## Objective

Ship AI Neural Gauge through both the Mac App Store and direct download while preserving a useful free version, offering a one-time Pro upgrade, and complying with the security constraints of each distribution channel.

## Product Model

AI Neural Gauge Free remains a complete, useful local resource monitor. Pro adds advanced control and analysis rather than removing safe defaults from Free.

Free includes:

- AI-oriented CPU, memory, power, thermal, and workload status.
- Automatic five-second system sampling on AC power.
- Automatic fifteen-second system sampling on battery or Low Power Mode.
- Local-model status sampling no more often than every fifteen seconds.
- Manual refresh, which refreshes all available sources immediately.
- Basic alerts and short recent history.

Pro is a one-time upgrade and includes:

- Independent preset intervals for system metrics: 5, 10, 15, 30, or 60 seconds.
- Independent preset intervals for local-model status: 15, 30, 60, or 120 seconds.
- Separate AC, battery, and Low Power Mode profiles.
- Longer history, richer alerts, exports, saved profiles, and comparison views.

No supported configuration polls system metrics more frequently than every five seconds or local-model endpoints more frequently than every fifteen seconds.

## Distribution Architecture

The project will contain two macOS application targets backed by a shared Swift core.

### Mac App Store target

- Uses App Sandbox.
- Uses StoreKit 2 for a non-consumable Pro purchase.
- Restores purchases from verified StoreKit transactions.
- Uses only sandbox-compatible collectors and explicitly granted file access.
- Enables outbound network client access only for documented loopback endpoints.
- Requests login-item, notification, Automation, and file permissions only after an explicit user action.
- Does not install helpers, modify shared locations, request root access, or run after the user quits.

### Direct target

- Uses Developer ID Application signing, Hardened Runtime, notarization, and stapling.
- Supports the richer process, session-log, and browser diagnostics that are compatible with direct distribution.
- Uses a direct-purchase license provider rather than StoreKit.
- Stores license material in Keychain and never in the repository.

### Shared core

The following components remain distribution-neutral:

- Monitoring scheduler and refresh policies.
- Health evaluation, trend storage, and alerts.
- Workload models and presentation.
- Free/Pro feature definitions.
- Settings interface and diagnostics.

Distribution-specific behavior is isolated behind two interfaces:

1. `CapabilityProvider` reports whether a collector is supported and why it is unavailable.
2. `ProEntitlementProvider` reports the current Free or Pro entitlement from StoreKit or the direct license system.

The interface must show unsupported or permission-limited sources honestly. It must not silently substitute fabricated or stale data.

## App Store Compatibility Gate

Before StoreKit or the full Pro interface is implemented, create a separate sandboxed compatibility target and test every existing collector on supported macOS versions.

The spike records pass, restricted, permission-required, or unavailable for:

- Process discovery and per-process CPU/memory measurement.
- Whole-system and per-core CPU data.
- Memory pressure and swap.
- GPU telemetry.
- Power source, battery, Low Power Mode, and thermal state.
- Ollama and LM Studio loopback endpoints.
- Claude Code and Codex session metadata.
- Browser tab discovery through Apple Events.
- Notifications and launch at login.

Collectors that require user-selected folders use security-scoped bookmarks and explain what will be read before presenting the picker. Browser Automation is opt-in. A rejected or unavailable permission leaves the rest of the app functional.

The App Store feature matrix is finalized only after this spike. The direct target must not be weakened solely to match App Sandbox limitations.

## Sampling and Local Endpoint Conduct

Resource sampling and workload-source sampling use separate schedules.

- System metrics default to five seconds on AC and fifteen seconds on battery or Low Power Mode.
- Ollama and LM Studio default to fifteen seconds in all power states.
- Local-model clients share cached results so simultaneous views never create duplicate requests.
- A refresh already in progress is reused rather than duplicated.
- Manual refresh bypasses elapsed-time scheduling but still coalesces concurrent requests.
- The Settings and privacy views disclose every endpoint, the fields read, and its effective interval.

Tests will count client invocations over simulated time to prevent regressions to two-second endpoint polling.

## Purchase Behavior

The Mac App Store target uses one StoreKit non-consumable product for Pro. The direct target uses one perpetual license for the same product tier.

- Free functionality works without an account.
- Purchase and restore controls are visible and reviewable.
- Entitlements are verified before enabling Pro.
- Offline users retain previously verified Pro access.
- Purchase failures, pending transactions, revoked entitlements, and unavailable storefronts produce clear non-destructive states.
- Direct licenses are not accepted by the App Store build, and the App Store build does not direct users to external purchasing.

Feature parity is the goal, except where App Sandbox prevents a diagnostic source. Those differences are disclosed before purchase.

## Review and Privacy Requirements

The App Review submission will include:

- A complete, stable build with no placeholder features.
- Functional Free behavior when Ollama, LM Studio, browsers, and session folders are absent.
- Review notes explaining the menu-bar-only interface, login-item consent, local endpoint access, optional permissions, and Pro purchase.
- A visible Restore Purchases action.
- Privacy policy and support URLs.
- Screenshots showing both Free and Pro behavior.
- A sandbox test account and StoreKit configuration for development testing.

The app does not collect prompts or transcript content, transmit monitoring data, or perform non-loopback discovery. Any future analytics require a separate explicit design and consent decision.

## Testing and Acceptance

Automated tests cover:

- Free and Pro feature gating for both entitlement providers.
- StoreKit verified, pending, failed, restored, and revoked states.
- Safe interval floors and independent system/workload schedules.
- Request coalescing and manual refresh.
- Capability reporting and permission denial.
- Persistence of power profiles and offline Pro state.

Release verification covers:

- App Sandbox entitlements for the App Store archive.
- Developer ID, Hardened Runtime, notarization, stapling, and Gatekeeper assessment for the direct archive.
- No secrets, personal paths, build artifacts, or signing material in the public repository.
- A documented feature matrix showing differences between App Store and direct builds.

The design is ready for implementation planning when this written specification is approved.
