# AI Neural Gauge v0.3.1 Beta Release Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce a notarized, stapled, Gatekeeper-accepted AI Neural Gauge v0.3.1 Beta 1 ZIP from merged `main`, then prepare a GitHub draft prerelease that Scott can publish after final inspection.

**Architecture:** Land pull request #4, build the release with the pinned Xcode beta and exact Developer ID identity, submit the signed ZIP to Apple with a keychain-backed `notarytool` profile, staple the accepted ticket to the app, and rebuild the ZIP and checksum. Verify the independently extracted final package before attaching it to a draft GitHub prerelease; publication remains a separate explicit action.

**Tech Stack:** SwiftUI, Xcode 27 beta 4, Developer ID, Hardened Runtime, `notarytool`, `stapler`, Gatekeeper, GitHub Releases

## Global Constraints

- Marketing version is `0.3.1`; build number is `4`; prerelease tag is `v0.3.1-beta.1`.
- Supported hardware is Apple silicon (`arm64`); minimum supported operating system is macOS 13.0.
- Build with Xcode 27 beta 4, exactly `Xcode 27.0` build `27A5228h`.
- Sign with `Developer ID Application: John Scott Ray (DZ8B5454ZN)` and Hardened Runtime.
- The final app must have a valid Apple notarization ticket stapled before packaging.
- The independently extracted final ZIP must pass strict code-signature validation, `stapler validate`, and Gatekeeper assessment.
- Keep the ZIP and `.sha256` checksum as separate GitHub assets.
- Do not publish the GitHub prerelease until Scott explicitly approves the inspected draft.
- Preserve the v0.3.1 worktree for release corrections until the release is published and verified.

---

### Task 1: Land the Release Source

**Files:**
- Create: `docs/superpowers/plans/2026-08-10-ai-neural-gauge-v0.3.1-beta-release.md`
- Modify: `docs/releases/v0.3.1-beta.1.md`

**Interfaces:**
- Consumes: pull request `UnoRazorback/ai-neural-gauge#4`
- Produces: a merged `main` commit that is the sole source of the release build

- [ ] **Step 1: Update the release note with tester-facing installation, verification, and feedback instructions**

Add the final requirements, install steps, checksum command, known beta limitations, privacy statement, and feedback link `https://github.com/UnoRazorback/ai-neural-gauge/issues/2` to `docs/releases/v0.3.1-beta.1.md`. Do not claim that the candidate is notarized before Task 3 passes.

- [ ] **Step 2: Commit and push the release-preparation documents**

```bash
git add docs/releases/v0.3.1-beta.1.md \
  docs/superpowers/plans/2026-08-10-ai-neural-gauge-v0.3.1-beta-release.md
git commit -m "docs: prepare v0.3.1 beta release"
git push origin feature/v0.3.1
```

- [ ] **Step 3: Verify and merge pull request #4**

```bash
gh pr view 4 --repo UnoRazorback/ai-neural-gauge \
  --json state,mergeable,statusCheckRollup,headRefOid
gh pr merge 4 --repo UnoRazorback/ai-neural-gauge --merge
```

Expected: pull request #4 reports `MERGED`, and its merge commit is reachable from `origin/main`.

### Task 2: Configure Repeatable Apple Notarization Credentials

**Files:**
- External keychain item: `AI-Neural-Gauge-Notary`

**Interfaces:**
- Consumes: Apple ID `scottray@mac.com`, Team ID `DZ8B5454ZN`, and an Apple app-specific password entered only at the secure terminal prompt
- Produces: a validated keychain profile usable by `notarytool` without exposing credentials in the repository or shell history

- [ ] **Step 1: Store and validate the notarization profile**

Run in an interactive terminal and enter the app-specific password only when prompted:

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcrun notarytool store-credentials "AI-Neural-Gauge-Notary" \
  --apple-id "scottray@mac.com" \
  --team-id "DZ8B5454ZN"
```

Expected: `notarytool` validates the credentials and saves the profile in the login keychain. Never place the password in an environment variable, command argument, file, GitHub secret, or chat message.

- [ ] **Step 2: Confirm the saved profile can access notarization history**

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcrun notarytool history --keychain-profile "AI-Neural-Gauge-Notary"
```

Expected: exit code 0, including when the history is empty.

### Task 3: Build, Submit, and Staple the Release Candidate

**Files:**
- Produce: `dist/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app`
- Produce: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip`
- Produce: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip.sha256`

**Interfaces:**
- Consumes: clean merged `main`, validated Developer ID identity, and `AI-Neural-Gauge-Notary`
- Produces: an Apple-accepted and stapled app bundle

- [ ] **Step 1: Build from clean merged `main`**

```bash
git switch main
git pull --ff-only origin main
test -z "$(git status --porcelain)"
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
AI_GAUGE_SIGNING_IDENTITY="Developer ID Application: John Scott Ray (DZ8B5454ZN)" \
scripts/build-release.sh
```

Expected: 168 tests pass, archive succeeds, the extracted app is Developer ID signed with Hardened Runtime, and the initial ZIP checksum verifies.

- [ ] **Step 2: Submit the signed ZIP and wait for Apple's verdict**

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcrun notarytool submit \
  "dist/AI-Neural-Gauge-0.3.1-beta.1.zip" \
  --keychain-profile "AI-Neural-Gauge-Notary" \
  --wait
```

Expected: status `Accepted`. If Apple returns `Invalid`, retrieve the newest submission log with:

```bash
submission_id="$(DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
  xcrun notarytool history \
  --keychain-profile "AI-Neural-Gauge-Notary" \
  --output-format json | \
  /usr/bin/plutil -extract history.0.id raw -)"
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcrun notarytool log "$submission_id" \
  --keychain-profile "AI-Neural-Gauge-Notary"
```

Do not staple or package an invalid submission.

- [ ] **Step 3: Staple and validate the accepted ticket**

```bash
xcrun stapler staple \
  "dist/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app"
xcrun stapler validate \
  "dist/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app"
```

Expected: both commands succeed and report a valid ticket.

- [ ] **Step 4: Rebuild the public ZIP and checksum from the stapled app**

```bash
cd dist
zip -qry -X "AI-Neural-Gauge-0.3.1-beta.1.zip.new" \
  "AI-Neural-Gauge-0.3.1-beta.1"
mv "AI-Neural-Gauge-0.3.1-beta.1.zip.new" \
  "AI-Neural-Gauge-0.3.1-beta.1.zip"
shasum -a 256 "AI-Neural-Gauge-0.3.1-beta.1.zip" \
  > "AI-Neural-Gauge-0.3.1-beta.1.zip.sha256.new"
mv "AI-Neural-Gauge-0.3.1-beta.1.zip.sha256.new" \
  "AI-Neural-Gauge-0.3.1-beta.1.zip.sha256"
```

Expected: checksum validation from the `dist` directory succeeds.

### Task 4: Independently Verify and Smoke-Test the Final Package

**Files:**
- Read: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip`
- Read: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip.sha256`

**Interfaces:**
- Consumes: the stapled ZIP and checksum
- Produces: final release evidence independent of the staging directory

- [ ] **Step 1: Verify checksum and independently extract**

```bash
cd dist
shasum -a 256 -c "AI-Neural-Gauge-0.3.1-beta.1.zip.sha256"
release_verify_dir="$(mktemp -d /tmp/ai-neural-gauge-v031-release-verify.XXXXXX)"
ditto -x -k "AI-Neural-Gauge-0.3.1-beta.1.zip" "$release_verify_dir"
```

Expected: checksum reports `OK` and the temporary directory contains exactly one release folder with `AI Neural Gauge.app`.

- [ ] **Step 2: Run security gates on the extracted app**

```bash
extracted_app="$release_verify_dir/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app"
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
scripts/verify-release.sh "$extracted_app"
xcrun stapler validate "$extracted_app"
spctl --assess --type execute --verbose=4 "$extracted_app"
```

Expected: strict signature verification passes, the stapled ticket is valid, and Gatekeeper reports `accepted` with `source=Notarized Developer ID`.

- [ ] **Step 3: Smoke-test only the independently extracted copy**

```bash
open "$extracted_app"
```

Verify silent launch, menu-bar presence, dashboard opening, Minimal/Compact/Diagnostic settings, current metrics, alert controls, and clean quit. Do not substitute the staging app or an Xcode build for this check.

### Task 5: Prepare the Draft GitHub Prerelease

**Files:**
- Upload: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip`
- Upload: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip.sha256`
- Read: `docs/releases/v0.3.1-beta.1.md`

**Interfaces:**
- Consumes: merged commit, verified release assets, and tester-facing release notes
- Produces: an unpublished GitHub draft prerelease ready for Scott's final approval

- [ ] **Step 1: Create the draft prerelease**

```bash
gh release create "v0.3.1-beta.1" \
  --repo UnoRazorback/ai-neural-gauge \
  --target main \
  --prerelease \
  --draft \
  --title "AI Neural Gauge v0.3.1 Beta 1" \
  --notes-file docs/releases/v0.3.1-beta.1.md \
  dist/AI-Neural-Gauge-0.3.1-beta.1.zip \
  dist/AI-Neural-Gauge-0.3.1-beta.1.zip.sha256
```

Expected: GitHub returns a draft release URL. Confirm both assets, their sizes, the tag target, release title, requirements, feedback URL, privacy copy, and final checksum before asking Scott to publish.

- [ ] **Step 2: Stop before publication**

Do not run `gh release edit v0.3.1-beta.1 --draft=false`. Present the verified draft URL, Apple submission status, final SHA-256, and smoke-test result to Scott for explicit publication approval.
