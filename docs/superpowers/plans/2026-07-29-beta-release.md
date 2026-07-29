# AI Neural Gauge v0.3.0 Beta Release Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Publish a notarized, directly downloadable `v0.3.0-beta.1` GitHub prerelease and open a focused feedback channel for Apple-silicon Mac testers.

**Architecture:** The release is built from the merged `main` branch with Xcode 27 beta 4, signed with the John Scott Ray Developer ID identity, submitted to Apple through Xcode Organizer, and exported only after notarization succeeds. The exported app is packaged as a ZIP, independently checked with Apple security tools, smoke-tested from the packaged copy, and attached to a GitHub prerelease with a SHA-256 checksum.

**Tech Stack:** SwiftUI, Xcode 27 beta 4, Developer ID, Apple notarization, Gatekeeper, GitHub Releases, GitHub Issues

## Global Constraints

- Product version is `0.3.0`; prerelease tag is `v0.3.0-beta.1`.
- Supported hardware is Apple silicon (`arm64`).
- Minimum supported operating system is macOS 13.
- Distribution is direct through GitHub, not the Mac App Store or TestFlight.
- Release binaries must use Developer ID identity `Developer ID Application: John Scott Ray (DZ8B5454ZN)`.
- Hardened Runtime must be enabled.
- Distribution binaries must not contain `com.apple.security.get-task-allow`.
- Do not publish a binary until Apple notarization, ticket stapling, Gatekeeper assessment, and packaged-copy smoke testing all pass.
- Preserve the unrelated untracked file `AI Neural Gauge/Workloads/LocalModelClients 2.swift`.

---

### Task 1: Land the Release Source

**Files:**
- Create: `docs/superpowers/plans/2026-07-29-beta-release.md`

**Interfaces:**
- Consumes: GitHub pull request `UnoRazorback/ai-neural-gauge#1`
- Produces: merged `main` commit used for the beta tag

- [ ] **Step 1: Commit and push this release plan**

Run:

```bash
git add docs/superpowers/plans/2026-07-29-beta-release.md
git commit -m "docs: add beta release checklist"
git push origin feature/v0.3-swiftui
```

Expected: pull request 1 contains the release checklist.

- [ ] **Step 2: Confirm pull request readiness**

Run:

```bash
gh pr view 1 --repo UnoRazorback/ai-neural-gauge --json state,mergeable,statusCheckRollup
```

Expected: state `OPEN`, mergeable `MERGEABLE`, and no failing checks.

- [ ] **Step 3: Merge the pull request**

Run:

```bash
gh pr merge 1 --repo UnoRazorback/ai-neural-gauge --merge
```

Expected: pull request 1 state becomes `MERGED`.

### Task 2: Produce and Notarize the Archive

**Files:**
- Produce: `/tmp/AI-Neural-Gauge-v0.3.0-beta.1.xcarchive`

**Interfaces:**
- Consumes: merged `main`, Xcode 27 beta 4, Developer ID certificate
- Produces: Apple-notarized Xcode archive

- [ ] **Step 1: Archive the merged source**

Run from a clean checkout of merged `main`:

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcodebuild archive \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -archivePath /tmp/AI-Neural-Gauge-v0.3.0-beta.1.xcarchive \
  DEVELOPMENT_TEAM=DZ8B5454ZN \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="Developer ID Application: John Scott Ray (DZ8B5454ZN)" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
```

Expected: `** ARCHIVE SUCCEEDED **`.

- [ ] **Step 2: Validate the pre-notarization signature**

Run:

```bash
codesign --verify --deep --strict --verbose=2 \
  "/tmp/AI-Neural-Gauge-v0.3.0-beta.1.xcarchive/Products/Applications/AI Neural Gauge.app"
```

Expected: valid on disk and satisfies its designated requirement.

- [ ] **Step 3: Submit through Xcode Organizer**

Open `/tmp/AI-Neural-Gauge-v0.3.0-beta.1.xcarchive`, choose **Distribute App → Developer ID → Upload**, and submit it to Apple.

Expected: Xcode reports successful notarization and staples the notarization ticket to the archive.

### Task 3: Export and Verify the Tester Package

**Files:**
- Produce: `/tmp/AI-Neural-Gauge-0.3.0-beta.1/AI Neural Gauge.app`
- Produce: `/tmp/AI-Neural-Gauge-0.3.0-beta.1.zip`
- Produce: `/tmp/AI-Neural-Gauge-0.3.0-beta.1.sha256`

**Interfaces:**
- Consumes: notarized Xcode archive
- Produces: verified GitHub release asset and checksum

- [ ] **Step 1: Export the notarized app**

In Xcode Organizer, export the notarized archive to `/tmp/AI-Neural-Gauge-0.3.0-beta.1`.

Expected: the folder contains `AI Neural Gauge.app`.

- [ ] **Step 2: Validate signing, notarization, and Gatekeeper**

Run:

```bash
codesign --verify --deep --strict --verbose=2 \
  "/tmp/AI-Neural-Gauge-0.3.0-beta.1/AI Neural Gauge.app"
xcrun stapler validate \
  "/tmp/AI-Neural-Gauge-0.3.0-beta.1/AI Neural Gauge.app"
spctl --assess --type execute --verbose=2 \
  "/tmp/AI-Neural-Gauge-0.3.0-beta.1/AI Neural Gauge.app"
```

Expected: valid signature, valid stapled ticket, and Gatekeeper acceptance.

- [ ] **Step 3: Package and checksum**

Run:

```bash
ditto -c -k --keepParent \
  "/tmp/AI-Neural-Gauge-0.3.0-beta.1/AI Neural Gauge.app" \
  /tmp/AI-Neural-Gauge-0.3.0-beta.1.zip
shasum -a 256 /tmp/AI-Neural-Gauge-0.3.0-beta.1.zip \
  > /tmp/AI-Neural-Gauge-0.3.0-beta.1.sha256
```

Expected: ZIP and checksum files exist and are non-empty.

- [ ] **Step 4: Test the packaged copy**

Extract the ZIP into a fresh temporary directory and launch only the extracted copy. Verify silent launch, menu-bar presence, dashboard opening, current metrics, Settings, notification controls, and clean quit.

Expected: no crash, no unexpected window at launch, and live metrics appear.

### Task 4: Publish the GitHub Prerelease

**Files:**
- Upload: `/tmp/AI-Neural-Gauge-0.3.0-beta.1.zip`
- Upload: `/tmp/AI-Neural-Gauge-0.3.0-beta.1.sha256`

**Interfaces:**
- Consumes: merged commit, verified release assets
- Produces: public GitHub prerelease download URL

- [ ] **Step 1: Create the prerelease**

Run:

```bash
gh release create v0.3.0-beta.1 \
  --repo UnoRazorback/ai-neural-gauge \
  --target main \
  --prerelease \
  --title "AI Neural Gauge v0.3.0 Beta 1" \
  --notes "First public beta for Apple-silicon Macs running macOS 13 or newer. This build is signed with Developer ID, notarized by Apple, and sends no telemetry. Download the ZIP, move AI Neural Gauge to Applications, and report feedback through the linked beta feedback issue." \
  /tmp/AI-Neural-Gauge-0.3.0-beta.1.zip \
  /tmp/AI-Neural-Gauge-0.3.0-beta.1.sha256
```

Expected: GitHub returns the public release URL.

### Task 5: Open Feedback and Announce the Beta

**Files:**
- External: GitHub beta feedback issue
- External: tester announcement

**Interfaces:**
- Consumes: public prerelease URL
- Produces: structured feedback channel and tester recruitment post

- [ ] **Step 1: Create the beta feedback issue**

Create one GitHub issue requesting Mac model, macOS version, active AI tools, observed versus expected behavior, screenshots, and reproduction steps.

Expected: a public issue URL suitable for release notes and announcements.

- [ ] **Step 2: Update the release notes with the feedback URL**

Edit `v0.3.0-beta.1` release notes to include the beta feedback issue URL.

Expected: testers can move directly from the download page to the feedback form.

- [ ] **Step 3: Publish the tester announcement**

Use the approved announcement copy with the GitHub prerelease URL and feedback issue URL.

Expected: the announcement clearly states Apple-silicon hardware, macOS 13 minimum, beta status, local-only processing, and the requested testing areas.
