# AI Neural Gauge 14-Day Tester Campaign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce and run a proof-driven 14-day organic campaign that recruits 10 confirmed Apple-silicon testers for AI Neural Gauge.

**Architecture:** Keep campaign source, copy, schedules, and reproducible visual templates in a dated public campaign folder. Use GitHub as the download and feedback system, the three approved social accounts as distribution channels, and the existing consulting reports as the evidence ledger. Separate asset preparation, approval, publication, feedback response, and measurement so no external action occurs without an explicit approval gate.

**Tech Stack:** Markdown, HTML/CSS, Playwright screenshots, GitHub CLI/API, Threads, Instagram, X, GitHub Releases, GitHub Issues, GitHub Discussions, CSV evidence logs

## Global Constraints

- The campaign runs for 14 consecutive calendar days beginning with the first coordinated campaign post.
- The primary goal is 10 confirmed testers.
- A confirmed tester must report Mac model, macOS version, AI tool tested, and whether workload detection and status wording appeared accurate.
- Secondary goals are 15 additional ZIP downloads, at least 3 Mac models, at least 3 AI tools, and responses to substantive feedback within 24 hours.
- Use Threads, Instagram, X, and selective replies to relevant Mac or AI discussions.
- Do not mass-message users, paste identical replies, hijack unrelated discussions, or imply independent endorsement.
- Use only original AI Neural Gauge assets and real product screenshots.
- Preserve local-first positioning and do not add third-party tracking pixels, telemetry, or user-level tracking links.
- Report ZIP and checksum downloads separately.
- Do not claim Neural Engine utilization or definitive process causation.
- Do not post, reply, close issues, publish releases, or alter external records without Scott's approval for the specific external action.
- Pause affected promotion if a material bug or privacy concern appears.

---

## File Map

### Campaign files inside the repository

- Create: `docs/campaign/2026-08-tester-campaign/README.md`  
  Public campaign brief, tester definition, download link, feedback link, and campaign status.
- Create: `docs/campaign/2026-08-tester-campaign/operations.md`  
  Day-by-day schedule, approval gates, posting checklist, and review checkpoints.
- Create: `docs/campaign/2026-08-tester-campaign/copy-deck.md`  
  Six core campaign moments adapted for Threads, X, Instagram captions, Stories, and GitHub.
- Create: `docs/campaign/2026-08-tester-campaign/reply-library.md`  
  Contextual reply patterns and anti-spam rules.
- Create: `docs/campaign/2026-08-tester-campaign/demo-storyboard.md`  
  Exact short-demo sequence, shots, overlays, and accessibility text.
- Create: `docs/campaign/2026-08-tester-campaign/source/social-assets.html`  
  Reproducible Live Evidence, Native Mac, and Tool Challenge layouts.
- Create: `docs/campaign/2026-08-tester-campaign/assets/`  
  Final PNG exports and demonstration video.
- Create: `scripts/render-campaign-assets.mjs`  
  Deterministic Playwright renderer for approved PNG sizes.
- Create: `scripts/verify-campaign-assets.sh`  
  Copy, link, file-presence, and image-dimension checks.

### Evidence files outside the product repository

- Modify: `../reports/AI-Neural-Gauge-Beta-Metrics.csv`  
  Baseline and Day 4, 8, 11, and 14 metric snapshots.
- Modify: `../reports/AI-Neural-Gauge-Feedback-Log.csv`  
  Substantive tester feedback and classification.

## Interfaces

The campaign bundle exposes these operational contracts:

```text
CampaignDay = integer 1...14
ConfirmedTester = {
  mac_model: non-empty string,
  macos_version: non-empty string,
  ai_tool: non-empty string,
  result: one of ["accurate", "partly accurate", "inaccurate", "unclear"]
}
MetricSnapshot = one CSV row in AI-Neural-Gauge-Beta-Metrics.csv
FeedbackItem = one CSV row in AI-Neural-Gauge-Feedback-Log.csv
ExternalAction = a specific approved post, reply, issue change, discussion change, or release change
```

No social post or reply is considered approved merely because its template or campaign phase was approved. The final copy and destination must be shown to Scott before publication.

---

### Task 1: Establish the Campaign Workspace and Evidence Baseline

**Files:**
- Create: `docs/campaign/2026-08-tester-campaign/README.md`
- Create: `docs/campaign/2026-08-tester-campaign/operations.md`
- Modify: `../reports/AI-Neural-Gauge-Beta-Metrics.csv`

**Interfaces:**
- Consumes: GitHub release metrics, traffic, issues, discussions, and the approved campaign specification.
- Produces: a dated baseline and an operations schedule used by every later task.

- [ ] **Step 1: Capture live GitHub evidence**

Run:

```bash
gh api repos/UnoRazorback/ai-neural-gauge/releases \
  --jq '[.[] | {tag_name, published_at, prerelease, assets: [.assets[] | {name, download_count}]}]'

gh api repos/UnoRazorback/ai-neural-gauge/traffic/views
gh api repos/UnoRazorback/ai-neural-gauge/traffic/clones
gh api repos/UnoRazorback/ai-neural-gauge/traffic/popular/referrers

gh issue list -R UnoRazorback/ai-neural-gauge \
  --state all --limit 50 \
  --json number,title,state,createdAt,updatedAt,comments,labels,url
```

Expected: the release assets, traffic window, and feedback surfaces return without combining ZIP and checksum counts.

- [ ] **Step 2: Write the campaign README**

Create a public brief containing:

```markdown
# AI Neural Gauge August 2026 Tester Campaign

Goal: 10 confirmed Apple-silicon testers in 14 days.

Download: https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1
Feedback: https://github.com/UnoRazorback/ai-neural-gauge/issues/2

A confirmed test reports:
1. Mac model
2. macOS version
3. AI tool tested
4. Whether detection and wording appeared accurate
```

- [ ] **Step 3: Write the 14-day operations schedule**

Use this exact phase map:

```text
Day 1: Problem/product introduction
Day 2: Relevant discussion replies
Day 3: Live demonstration
Day 4: First metric review and Codex challenge
Day 5: Claude Code challenge
Day 6: Relevant discussion replies and Story update
Day 7: Ollama/LM Studio challenge
Day 8: Mid-campaign metric review and coverage-gap post
Day 9: Privacy/trust education
Day 10: Relevant discussion replies and Story update
Day 11: Third metric review and missing-hardware request
Day 12: Tester evidence or product-learning update
Day 13: Final call
Day 14: Final metrics, thanks, and retrospective
```

Each day must include `Draft`, `Scott approval`, `Publish`, `Verify`, `Log`, and `Respond` checkboxes where an external action applies.

- [ ] **Step 4: Append the pre-campaign metric row**

Read the current CSV header before editing. Append a row dated on Campaign Day 1 using the live evidence captured in Step 1. Keep unsupported Threads, Instagram, and X fields blank rather than entering zero.

- [ ] **Step 5: Verify the baseline bundle**

Run:

```bash
rg -n "10 confirmed|Mac model|macOS version|AI tool|detection and wording" \
  docs/campaign/2026-08-tester-campaign/README.md \
  docs/campaign/2026-08-tester-campaign/operations.md

git diff --check
```

Expected: all required tester fields appear and no whitespace errors are reported.

- [ ] **Step 6: Commit**

```bash
git add docs/campaign/2026-08-tester-campaign/README.md \
  docs/campaign/2026-08-tester-campaign/operations.md
git commit -m "docs: establish tester campaign operations"
```

Commit the consulting report changes separately from the product repository.

---

### Task 2: Build the Six-Moment Platform Copy Deck

**Files:**
- Create: `docs/campaign/2026-08-tester-campaign/copy-deck.md`

**Interfaces:**
- Consumes: the campaign message pillars, channel roles, and confirmed-tester contract.
- Produces: final-review drafts for Threads, X, Instagram, Stories, and GitHub.

- [ ] **Step 1: Create the copy-deck structure**

Create six sections:

```text
01 — Problem and product
02 — Live demonstration
03 — Codex and Claude Code challenge
04 — Ollama and LM Studio challenge
05 — Progress and coverage gaps
06 — Final call and thank-you
```

Each section must contain `Threads`, `X`, `Instagram`, `Story`, `Image headline`, `Alt text`, `CTA`, and `Approval status`.

- [ ] **Step 2: Write platform-native drafts**

Apply these limits:

```text
Threads: at most 500 characters per primary post
X: at most 280 characters per primary post
Instagram caption: at most 1,200 characters
Image headline: at most 12 words
Story frame: at most 20 visible words
Alt text: objective description of the actual asset, not promotional copy
```

Every core moment must include either the download URL or a direct route to the profile link containing it. Every testing ask must state the four evidence fields.

- [ ] **Step 3: Add trust and limitation language**

Include reusable approved phrases:

```text
Free and open source.
Signed with Developer ID and notarized by Apple.
Local-first; no analytics or remote telemetry.
Workload attribution is classification and correlation, not proof of causation.
Neural Engine utilization is not reported.
```

- [ ] **Step 4: Validate copy length automatically**

Add a fenced `post:threads` or `post:x` block around each raw social draft. Run a small Node command that prints the character count for every draft:

```bash
node -e '
const fs = require("fs");
const s = fs.readFileSync("docs/campaign/2026-08-tester-campaign/copy-deck.md","utf8");
for (const m of s.matchAll(/```post:(threads|x)\\n([\\s\\S]*?)```/g)) {
  console.log(m[1], [...m[2].trim()].length);
}'
```

Expected: every Threads block is at most 500 characters and every X block is at most 280 characters.

- [ ] **Step 5: Review claims and links**

Run:

```bash
rg -n -i "neural engine|telemetry|notarized|signed|free|open source|download|feedback" \
  docs/campaign/2026-08-tester-campaign/copy-deck.md

curl -I -L --fail \
  https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1

curl -I -L --fail \
  https://github.com/UnoRazorback/ai-neural-gauge/issues/2
```

Expected: claims match the README and both links return successful responses.

- [ ] **Step 6: Commit**

```bash
git add docs/campaign/2026-08-tester-campaign/copy-deck.md
git commit -m "docs: draft platform-native tester campaign copy"
```

---

### Task 3: Create Reproducible Social Graphics

**Files:**
- Create: `docs/campaign/2026-08-tester-campaign/source/social-assets.html`
- Create: `scripts/render-campaign-assets.mjs`
- Create: `scripts/verify-campaign-assets.sh`
- Create: `docs/campaign/2026-08-tester-campaign/assets/live-evidence-1600x900.png`
- Create: `docs/campaign/2026-08-tester-campaign/assets/native-mac-carousel-1080x1350.png`
- Create: `docs/campaign/2026-08-tester-campaign/assets/tool-challenge-1600x900.png`
- Create: `docs/campaign/2026-08-tester-campaign/assets/tester-card-1080x1350.png`
- Create: `docs/campaign/2026-08-tester-campaign/assets/progress-1080x1350.png`
- Create: `docs/campaign/2026-08-tester-campaign/assets/story-1080x1920.png`

**Interfaces:**
- Consumes: the app icon, `docs/images/dashboard.png`, approved visual directions, and image headlines from the copy deck.
- Produces: deterministic campaign assets for all three social platforms.

- [ ] **Step 1: Write the HTML asset source**

Define six top-level frames with unique IDs:

```html
<section id="live-evidence" class="frame landscape">...</section>
<section id="native-mac-carousel" class="frame portrait">...</section>
<section id="tool-challenge" class="frame landscape">...</section>
<section id="tester-card" class="frame portrait">...</section>
<section id="progress" class="frame portrait">...</section>
<section id="story" class="frame story">...</section>
```

Reference assets with repository-relative paths:

```text
../../../../AI Neural Gauge/Assets.xcassets/AppIcon.appiconset/AppIcon-128.png
../../../images/dashboard.png
```

Use the approved visual system:

```css
.live-evidence { background: radial-gradient(circle at 75% 12%, #4d2aa8, #171a36 34%, #090b14 72%); }
.native-mac { background: linear-gradient(145deg, #f5f8ff, #e8ebf8); }
.tool-challenge { background: #090d0d; color: #ebfff6; }
```

- [ ] **Step 2: Write the Playwright renderer**

Implement this interface:

```js
const outputs = [
  { id: "live-evidence", width: 1600, height: 900, file: "live-evidence-1600x900.png" },
  { id: "native-mac-carousel", width: 1080, height: 1350, file: "native-mac-carousel-1080x1350.png" },
  { id: "tool-challenge", width: 1600, height: 900, file: "tool-challenge-1600x900.png" },
  { id: "tester-card", width: 1080, height: 1350, file: "tester-card-1080x1350.png" },
  { id: "progress", width: 1080, height: 1350, file: "progress-1080x1350.png" },
  { id: "story", width: 1080, height: 1920, file: "story-1080x1920.png" }
];
```

For each output, set the viewport, load the local HTML, hide all non-target frames, wait for images and fonts, capture only the target element, and write to `docs/campaign/2026-08-tester-campaign/assets/`.

- [ ] **Step 3: Write the asset verifier**

The verifier must:

```bash
set -euo pipefail
test -s docs/campaign/2026-08-tester-campaign/assets/live-evidence-1600x900.png
test -s docs/campaign/2026-08-tester-campaign/assets/native-mac-carousel-1080x1350.png
test -s docs/campaign/2026-08-tester-campaign/assets/tool-challenge-1600x900.png
test -s docs/campaign/2026-08-tester-campaign/assets/tester-card-1080x1350.png
test -s docs/campaign/2026-08-tester-campaign/assets/progress-1080x1350.png
test -s docs/campaign/2026-08-tester-campaign/assets/story-1080x1920.png
```

Use `sips -g pixelWidth -g pixelHeight` and fail unless every filename's stated dimensions match the actual image.

- [ ] **Step 4: Render the assets**

Run:

```bash
node scripts/render-campaign-assets.mjs
scripts/verify-campaign-assets.sh
```

Expected: six non-empty PNGs with exact approved dimensions.

- [ ] **Step 5: Inspect every asset visually**

Open or render each PNG and verify:

```text
No clipped text
No unreadable small text
No missing app icon or dashboard image
No unsupported product claim
Adequate contrast
Correct dimensions
Accurate alt text in the copy deck
```

- [ ] **Step 6: Commit**

```bash
git add docs/campaign/2026-08-tester-campaign/source/social-assets.html \
  docs/campaign/2026-08-tester-campaign/assets \
  scripts/render-campaign-assets.mjs \
  scripts/verify-campaign-assets.sh
git commit -m "feat: add tester campaign social assets"
```

---

### Task 4: Produce the Short Demonstration

**Files:**
- Create: `docs/campaign/2026-08-tester-campaign/demo-storyboard.md`
- Create: `docs/campaign/2026-08-tester-campaign/assets/ai-neural-gauge-demo.mp4`

**Interfaces:**
- Consumes: a working signed beta, one approved AI workload, the approved visual system, and the four-field tester CTA.
- Produces: one muted-first video suitable for Instagram, Threads, and X.

- [ ] **Step 1: Write the exact storyboard**

Use this 20–30 second sequence:

```text
0–3s: Menu bar and headline, "Your AI tools are working. What is your Mac doing?"
3–8s: Start one real Codex, Claude Code, Ollama, or LM Studio task.
8–15s: Open AI Neural Gauge and show workload detection.
15–21s: Show CPU, memory, thermals, and source diagnostics.
21–27s: Tester card with the four required feedback fields.
27–30s: Download and feedback destinations.
```

Document the exact workload used so the demonstration is reproducible.

- [ ] **Step 2: Capture the screen recording**

Record only the relevant app and AI Neural Gauge. Before capture, close or hide windows containing private prompts, filenames, browser tabs, notifications, account names, email addresses, or local paths.

- [ ] **Step 3: Add burned-in overlays and captions**

The video must remain understandable when muted. Include:

```text
AI tool active
Workload detected
CPU and unified memory
Local-first • no telemetry
Five-minute beta test
```

- [ ] **Step 4: Verify the exported video**

Run:

```bash
mdls -name kMDItemDurationSeconds \
  docs/campaign/2026-08-tester-campaign/assets/ai-neural-gauge-demo.mp4

mdls -name kMDItemPixelWidth -name kMDItemPixelHeight \
  docs/campaign/2026-08-tester-campaign/assets/ai-neural-gauge-demo.mp4
```

Expected: duration is 20–30 seconds, the file is portrait or square-compatible, and no private content is visible.

- [ ] **Step 5: Commit**

```bash
git add docs/campaign/2026-08-tester-campaign/demo-storyboard.md \
  docs/campaign/2026-08-tester-campaign/assets/ai-neural-gauge-demo.mp4
git commit -m "feat: add tester campaign demonstration"
```

---

### Task 5: Build the Contextual Reply Library and Target List

**Files:**
- Create: `docs/campaign/2026-08-tester-campaign/reply-library.md`
- Modify: `docs/campaign/2026-08-tester-campaign/operations.md`

**Interfaces:**
- Consumes: public Mac and AI discussions discovered during the campaign.
- Produces: a reviewed shortlist and contextual drafts; it does not publish them.

- [ ] **Step 1: Define eligible discussion types**

Include:

```text
Mac battery or thermal impact while coding with AI
Unified-memory pressure during local inference
Choosing between Ollama and LM Studio on Apple silicon
Codex or Claude Code resource use
Requests for private/local Mac monitoring utilities
Questions about identifying active local AI workloads
```

Exclude:

```text
Unrelated product announcements
Support threads where promotion would distract from the user's problem
Threads more than 14 days old unless still active
Discussions whose rules prohibit self-promotion
Any private group not explicitly opened for product feedback
```

- [ ] **Step 2: Write contextual reply patterns**

Create patterns for:

```text
Helpful answer followed by transparent creator disclosure
Question asking whether the participant wants to test
Local-AI comparison discussion
Mac performance troubleshooting discussion
Reply to an interested user requesting installation help
Thank-you and evidence request after a test
```

Every pattern must require customization of the opening sentence and must not contain an automatic-post instruction.

- [ ] **Step 3: Research the first target set read-only**

Record up to 12 active public discussions with:

```text
platform
URL
date
topic
why AI Neural Gauge is relevant
community self-promotion rule when visible
draft reply
approval status
```

Do not like, reply, follow, repost, or message during research.

- [ ] **Step 4: Review the target set**

Reject any target where the reply would still make sense if the product name were swapped for an unrelated utility. This ensures the product is genuinely relevant rather than inserted generically.

- [ ] **Step 5: Commit**

```bash
git add docs/campaign/2026-08-tester-campaign/reply-library.md \
  docs/campaign/2026-08-tester-campaign/operations.md
git commit -m "docs: add contextual tester outreach library"
```

---

### Task 6: Assemble the Day 1 Approval Packet

**Files:**
- Modify: `docs/campaign/2026-08-tester-campaign/operations.md`

**Interfaces:**
- Consumes: final copy, final assets, target list, baseline, and account accessibility.
- Produces: one explicit approval request listing every proposed external action.

- [ ] **Step 1: Verify account access read-only**

Open Threads, Instagram, and X without publishing. Confirm:

```text
correct account identity
ability to create a post
ability to attach the required asset
access to post insights when available
no unexpected login or security prompt
```

- [ ] **Step 2: Verify the release path**

Download the public ZIP through the release page and confirm:

```text
the asset is available
the filename matches the campaign copy
the app remains signed and notarized
the feedback link is open
```

- [ ] **Step 3: Run the complete campaign verifier**

Run:

```bash
scripts/verify-campaign-assets.sh
git diff --check
git status --short
```

Expected: the approved asset set passes and no unrelated working-tree change is included.

- [ ] **Step 4: Present the Day 1 approval packet**

Show Scott:

```text
exact Threads copy and asset
exact X copy and asset
exact Instagram caption and carousel
exact GitHub discussion update, if proposed
each contextual reply proposed for Day 1
baseline metrics
links and destinations
```

Stop before publishing until Scott explicitly approves these actions.

- [ ] **Step 5: Mark only approved actions**

Update `operations.md` with the approval date and the exact approved copy revision. Unapproved items remain drafts.

- [ ] **Step 6: Commit**

```bash
git add docs/campaign/2026-08-tester-campaign/operations.md
git commit -m "docs: approve tester campaign day one packet"
```

---

### Task 7: Run Campaign Days 1–7

**Files:**
- Modify: `docs/campaign/2026-08-tester-campaign/operations.md`
- Modify: `../reports/AI-Neural-Gauge-Beta-Metrics.csv`
- Modify: `../reports/AI-Neural-Gauge-Feedback-Log.csv`

**Interfaces:**
- Consumes: specifically approved posts and replies.
- Produces: verified post URLs, Day 4 metrics, and classified feedback.

- [ ] **Step 1: Publish only the approved Day 1 actions**

After each post:

```text
verify it appears publicly
record its canonical URL
confirm the intended asset and links rendered
record publication time
```

- [ ] **Step 2: Monitor and classify feedback**

For each substantive report, append one feedback-log row using:

```text
bug
feature request
question
usability issue
privacy concern
no action
```

Do not infer missing Mac models, macOS versions, tools, or outcomes.

- [ ] **Step 3: Draft responses within 24 hours**

Prepare courteous responses that:

```text
thank the tester
repeat the understood observation
ask only for missing required evidence
avoid promising a fix or date
route bugs to GitHub issue 2 when appropriate
```

Show the exact response and destination to Scott before posting.

- [ ] **Step 4: Capture Day 4 metrics**

Record:

```text
ZIP downloads
checksum downloads
GitHub visitors
GitHub referrers
issue comments
discussion comments
Threads engagement
Instagram engagement
X engagement
confirmed testers
```

Leave inaccessible platform fields blank.

- [ ] **Step 5: Apply the Day 4 decision rule**

Choose exactly one:

```text
continue unchanged
improve installation trust
simplify feedback CTA
change target discussions
pause affected promotion for a material issue
```

Record the evidence and decision in `operations.md`.

- [ ] **Step 6: Complete Days 5–7**

Repeat the approval, publish, verify, log, and response sequence for each scheduled action. Do not use blanket approval from Day 1 for later copy.

- [ ] **Step 7: Commit the first-half evidence**

```bash
git add docs/campaign/2026-08-tester-campaign/operations.md
git commit -m "docs: record tester campaign days one through seven"
```

Commit consulting report changes in their containing repository if one exists; otherwise retain the dated working files without inventing a product-repository commit.

---

### Task 8: Run Campaign Days 8–14 and Close the Loop

**Files:**
- Modify: `docs/campaign/2026-08-tester-campaign/operations.md`
- Modify: `docs/campaign/2026-08-tester-campaign/copy-deck.md`
- Modify: `../reports/AI-Neural-Gauge-Beta-Metrics.csv`
- Modify: `../reports/AI-Neural-Gauge-Feedback-Log.csv`

**Interfaces:**
- Consumes: Days 1–7 evidence and the campaign decision rules.
- Produces: final metrics, complete feedback classifications, retrospective, and next-action recommendation.

- [ ] **Step 1: Capture Day 8 metrics and coverage gaps**

List:

```text
confirmed tester count
Mac models represented
macOS versions represented
AI tools represented
open bugs
open usability issues
privacy concerns
missing target segments
```

- [ ] **Step 2: Revise progress copy using evidence**

Replace generic progress language with actual counts. Do not publish a tester quote without that tester's permission.

- [ ] **Step 3: Present and publish approved Days 8–11 actions**

Use the same exact-copy approval, public verification, canonical-URL capture, logging, and response procedure from Task 7.

- [ ] **Step 4: Capture Day 11 metrics and choose the final emphasis**

Select the remaining campaign emphasis from:

```text
missing Mac model
missing macOS version
missing AI tool
installation trust
feedback completion
material issue pause
```

- [ ] **Step 5: Present and publish approved Days 12–14 actions**

The Day 14 post must thank testers, report only verified aggregate evidence, and state that broader-launch decisions will follow the retrospective.

- [ ] **Step 6: Capture final metrics**

Append the Day 14 row and calculate:

```text
additional ZIP downloads = final ZIP downloads - Campaign Day 1 ZIP downloads
confirmed tester total
goal attainment percentage = confirmed tester total / 10 * 100
feedback volume by category
median response time when timestamps are supported
Mac model coverage
AI tool coverage
```

- [ ] **Step 7: Write the campaign retrospective**

Append to `operations.md`:

```markdown
## Retrospective

### Goal results
### Effective channels
### Effective messages and visuals
### Download-to-feedback gap
### Bugs and usability findings
### Privacy questions
### Recommended product actions
### Recommendation on broader launch
```

- [ ] **Step 8: Verify completion**

Run:

```bash
rg -n "Retrospective|Goal results|Effective channels|Recommended product actions" \
  docs/campaign/2026-08-tester-campaign/operations.md

git diff --check
git status --short
```

Expected: the retrospective is complete, final evidence is dated, unsupported fields remain blank, and no unrelated change is included.

- [ ] **Step 9: Commit**

```bash
git add docs/campaign/2026-08-tester-campaign/operations.md \
  docs/campaign/2026-08-tester-campaign/copy-deck.md
git commit -m "docs: close 14-day tester campaign"
```

---

## Final Verification Checklist

- [ ] Campaign Day 1 and Day 14 are exactly 13 days apart, forming 14 consecutive calendar days.
- [ ] All six core campaign moments were prepared.
- [ ] Every external action has a recorded specific approval.
- [ ] Every published item has a canonical URL.
- [ ] ZIP and checksum downloads are separate.
- [ ] Confirmed testers satisfy all four evidence requirements.
- [ ] Substantive feedback is classified and acknowledged.
- [ ] No unsupported field contains an invented zero or estimate.
- [ ] No private prompt, path, account detail, or notification appears in campaign media.
- [ ] No campaign copy claims Neural Engine utilization or definitive causation.
- [ ] The Day 14 retrospective contains a broader-launch recommendation.
