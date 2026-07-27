# Contributing

Thanks for helping improve AI Neural Gauge. Keep changes focused, native, local-first, and honest about what each source can measure.

## Development requirements

- Use an Apple-silicon Mac and the Xcode version documented in [README.md](README.md).
- Keep the macOS 13 deployment path working.
- Do not add external runtime dependencies without prior discussion.
- Preserve strict Swift concurrency and explicit unavailable/stale states.

## Required workflow

1. Add or update focused XCTest coverage before changing production behavior.
2. Run the affected tests during development.
3. Before submitting, run the complete `AI Neural Gauge` scheme, including UI tests.
4. Run `scripts/build-release.sh` and `scripts/verify-release.sh` for release or packaging changes.
5. Explain user-visible behavior, privacy impact, and any telemetry limitation in the pull request.

All changes must compile without warnings introduced by the change and must leave the full test suite passing.

## Portability and privacy rules

- Never commit a personal absolute path such as `/Users/name/...` in source, project settings, test fixtures, resources, documentation examples, or release artifacts. The one documented default Xcode beta path in the release helper is a transitional, overrideable toolchain default required for the 0.3.0 build.
- Derive repository paths from the script location and accept environment overrides for machine-specific tools.
- Do not commit prompts, completions, session logs, browser history, process listings, tokens, credentials, or screenshots containing personal data.
- New data sources must document exact fields, retention, permissions, failure behavior, and network boundaries in `PRIVACY.md`.
- Never turn an unavailable measurement into zero or present correlation as causation.

## Originality

Use the comparable-product research only to understand user needs. Do not copy proprietary code, wording, icons, layouts, or assets. Preserve notices when incorporating permissively licensed code and call out the source in the pull request.

## Style

- Prefer small, testable Swift types and dependency injection at sampler boundaries.
- Keep the menu bar glance compact and put explanation in the dashboard.
- Maintain color-independent state labels and useful accessibility identifiers.
- Avoid noisy or instantaneous alerts; thresholds must remain sustained, explainable, and rate-limited.
