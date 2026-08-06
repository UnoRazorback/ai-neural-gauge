# August 2026 Tester Campaign Operations

**Status:** Preparation only. No campaign item has been approved or published.

Campaign Day 1 is the local calendar day on which the first coordinated public
campaign post is actually published. Until then, this schedule is relative and
all external-action checkboxes remain unchecked.

## Operating rules

- Each proposed external post, reply, release change, or issue/discussion
  change needs Scott's specific approval of its final copy and destination.
- After an approved external action, verify the public rendering and canonical
  URL before logging it.
- Do not mass-message users, paste identical replies, or insert the product
  into an unrelated discussion. Disclose the creator relationship when needed.
- Pause promotion of an affected workflow if a material product or privacy
  issue appears.
- Keep ZIP and checksum download counts separate. Leave inaccessible Threads,
  Instagram, and X metrics blank rather than assigning zero.
- A confirmed tester supplies a **Mac model**, **macOS version**, **AI tool**,
  and whether **detection and wording** appeared accurate.

## Superseded pre-campaign preparation snapshot — 2026-08-06 06:45:12 CDT (2026-08-06T11:45:12Z)

Captured read-only from GitHub before any coordinated campaign publication and
recorded with the initial operations evidence commit. This historical raw
snapshot is superseded for Day 1 approval purposes by the later 2026-08-06
15:23:16 CDT (2026-08-06T20:23:16Z) verified snapshot below. It is retained to
preserve the original observation, not to establish a second baseline or to be
combined with later counts.

| Evidence surface | Dated observation | Scope / handling |
| --- | --- | --- |
| Release `v0.3.0-beta.1` | Published 2026-07-29T12:39:17Z; prerelease | GitHub Releases API |
| Application ZIP | 3 downloads | `AI-Neural-Gauge-0.3.0-beta.1.zip`; kept separate |
| Checksum | 3 downloads | `AI-Neural-Gauge-0.3.0-beta.1.sha256`; kept separate |
| Repository traffic | 15 views / 3 unique visitors | GitHub's available 14-day window, 2026-07-23 through 2026-08-05 UTC |
| Repository clones | 7 clones / 7 unique cloners | GitHub's available 14-day window, 2026-07-23 through 2026-08-05 UTC |
| Referrers | `l.threads.com`: 4 views / 2 uniques; `github.com`: 1 / 1 | GitHub's available referrer window |
| Feedback issue | Issue [#2](https://github.com/UnoRazorback/ai-neural-gauge/issues/2) is open with 0 comments | No tester feedback recorded on the issue surface |
| Public beta discussion | Discussion [#3](https://github.com/UnoRazorback/ai-neural-gauge/discussions/3) has 2 comments | Comment count captured; commenter attribution is not inferred here |
| Platform insights |  | Threads, Instagram, and X account insights were not accessed |

No Campaign Day 1 metrics row has been appended to
`/Users/scott/Documents/Claude/Projects/Ray Consulting (AI)/reports/AI-Neural-Gauge-Beta-Metrics.csv`.
The existing 2026-07-29 baseline remains unchanged because Day 1 has not begun.
When the first coordinated public post is published and verified, append the
Day 1 row with that publication date and the then-current separately captured
ZIP and checksum counts. Unsupported platform fields remain blank.

## Day 1 approval packet — partially approved — 2026-08-06 15:23:16 CDT (2026-08-06T20:23:16Z)

**Approval recorded:** At 2026-08-06 15:29:23 CDT, Scott approved the exact
Threads and Instagram copy, destinations, assets, and alt text shown below.
This approval does not include X, GitHub mutations, Stories, or contextual
replies. Campaign Day 1 begins only after the first approved post is published
and verified.

### Read-only preflight

| Surface | Minimal status | Day 1 handling |
| --- | --- | --- |
| Threads | Logged-in session and identity were visible. New-thread and Insights controls were visible; an empty composer exposed an `Attach media` control. It was closed with Cancel without typing, selecting media, uploading, saving, or posting; no new draft was visible after return to the home view. No login or security prompt appeared. | Attachment readiness is verified. The exact post below is approved for publication. |
| Instagram | Logged-in session and identity were visible. A New post control was visible; an empty composer exposed `Select from computer` and drag-photo/video controls. It was closed with Escape without typing, selecting media, uploading, saving, or posting; no new draft was visible after return to the home view. Insights were not visible and are left unsupported. No login or security prompt appeared. | Attachment readiness is verified for a **single-image** post. The exact post below is approved for publication. |
| X | Logged-in session, posting control, image/video attachment control, Creator Studio, and existing-post analytics controls were visible. The available posting account is protected, so it is not presently a public-campaign destination. No login or security prompt appeared. | Do **not** publish from this account. The copy remains a pending draft only; Scott must select or make available a public destination before approving an X action. |
| Public release | The release page and feedback issue each returned HTTP 200. The published ZIP `AI-Neural-Gauge-0.3.0-beta.1.zip` downloaded through the public release route, matched its published SHA-256 `6bfdf3e8eb6ecbcc8124e314dbd035972d7bb8fd46ee50ab4c6711c9a6e28c37`, and extracted with `ditto` without signature damage. | Ready as the shared external destination. |
| Public app trust | Extracted app version is `0.3.0`; `codesign --verify --deep --strict`, stapler validation, and Gatekeeper assessment passed. Gatekeeper reported `Notarized Developer ID`. | The existing Developer ID/notarization wording remains supported for this exact asset. |

The ordinary `unzip` tool materializes AppleDouble sidecars for this archive and
therefore fails sealed-resource verification; the macOS-native `ditto -x -k`
extraction passed the same validation. This is an extraction-tool caveat, not a
release-asset failure.

### Baseline at approval-packet assembly

Read-only GitHub observations captured at 2026-08-06 15:23:16 CDT
(2026-08-06T20:23:16Z), before any coordinated campaign post. These raw 6/5
download counts explicitly supersede the 3/3 historical preparation snapshot
above; they are not additive.

| Metric | Baseline |
| --- | ---: |
| Application ZIP downloads | 6 |
| Checksum downloads | 5 |
| Confirmed testers | 0 (no four-field tester feedback recorded) |
| New feedback items / feedback issue comments | 0 / 0 |
| Public beta discussion comments | 2 |
| Repository views / unique visitors | 15 / 3 (available 14-day window ending 2026-08-05 UTC) |
| Repository clones / unique cloners | 7 / 7 (available 14-day window ending 2026-08-05 UTC) |
| Referrers | `l.threads.com`: 4 / 2; `github.com`: 1 / 1 |
| Threads, Instagram, and X post metrics | Unsupported before a campaign post; left blank |

ZIP and checksum counts are intentionally separate and neither is a confirmed
test. The existing report baseline is not changed by this packet.

### Proposed external actions

Only the Threads and Instagram actions below are approved. The copy is the
exact `copy-deck.md` Moment 01 revision used to assemble this packet; no
alternative copy, hidden destination, or profile-link route is authorized.

#### 1. Threads — approved 2026-08-06 15:29:23 CDT

- **Destination:** the currently logged-in Threads account; identity is
  intentionally omitted from this public repository document.
- **Asset:** `docs/campaign/2026-08-tester-campaign/assets/live-evidence-1600x900.png`
- **Alt text:** Dark blue-to-violet AI Neural Gauge graphic with the app icon,
  the headline “Your AI tools are working. What is your Mac actually doing?”,
  labeled workload and Mac-context categories, and a real dashboard screenshot.
- **External link:** <https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1>
- **Feedback route:** <https://github.com/UnoRazorback/ai-neural-gauge/issues/2>

```text
Your AI tools are working. What is your Mac actually doing?

AI Neural Gauge is a free, open-source menu-bar monitor for Apple-silicon Macs: it connects AI workload classification with CPU, unified memory, pressure, swap, thermals, and power context. Try the beta: https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1

Report Mac model, macOS version, AI tool tested, and whether detection and wording appeared accurate.
```

#### 2. X — pending Scott approval, destination blocked

- **Destination:** no public X destination is currently approved or available
  in this packet; the observed posting account is protected.
- **Asset if a public destination is supplied:** `docs/campaign/2026-08-tester-campaign/assets/live-evidence-1600x900.png`
- **Alt text if used:** Dark blue-to-violet AI Neural Gauge graphic with the
  app icon, the headline “Your AI tools are working. What is your Mac actually
  doing?”, labeled workload and Mac-context categories, and a real dashboard
  screenshot.
- **External link:** <https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1>
- **Feedback route:** <https://github.com/UnoRazorback/ai-neural-gauge/issues/2>

```text
Free, open-source AI workload and Mac-health monitor for Apple-silicon Macs.

Beta: https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1

Report Mac model, macOS version, AI tool tested, and whether detection and wording appeared accurate.
```

#### 3. Instagram single-image post — approved 2026-08-06 15:29:23 CDT

- **Destination:** the currently logged-in Instagram account; identity is
  intentionally omitted from this public repository document.
- **Single-image asset:** `docs/campaign/2026-08-tester-campaign/assets/native-mac-carousel-1080x1350.png`
- **Alt text:** Bright native-Mac AI Neural Gauge explainer with the headline
  “One AI task. One Mac health check.”, a real dashboard screenshot in a
  macOS-style window, and cards describing glanceable workload and broader
  system context.
- **External link:** <https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1>
- **Feedback route:** <https://github.com/UnoRazorback/ai-neural-gauge/issues/2>

```text
Your AI tools are working. What is your Mac actually doing?

AI Neural Gauge is a free, open-source menu-bar monitor for Apple-silicon Macs. It puts AI workload classification beside the system context that matters: CPU, unified memory, memory pressure, swap, thermals, and power.

This is a beta test, not a broad launch. Download directly from https://github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1, run one representative AI task, then share your Mac model, macOS version, AI tool tested, and whether detection and wording appeared accurate.

Local-first; no analytics or remote telemetry.
```

#### 4. GitHub Discussion update — none proposed

No discussion comment or other GitHub mutation is proposed for Day 1. The
existing beta discussion remains a read-only reference with two comments.

#### 5. Contextual replies — none proposed

No contextual reply is proposed for Day 1. The sole r/codex candidate in
`reply-library.md` remains excluded because its visible self-promotion rule has
not been verified. It must not be promoted to reply-ready status or submitted
for approval until that rule preflight succeeds; vendor support reports and the
held LocalLLaMA venue remain excluded.

#### 6. Explicit exclusions

- Moment 05 (progress and coverage gaps) remains **unpublishable** pending
  dated, verified evidence for every placeholder.
- No Story, profile-link route, release change, issue update, discussion
  update, reaction, follow, direct message, or contextual reply is proposed in
  this Day 1 packet.
- No post may be made from the protected X account.

Scott must approve the specific platform, copy, asset, alt text, account
destination, and release route before any proposed action can move from pending
to approved. A later follow-up records the approval date and exact approved
revision; it will not infer approval from this preparation packet.

## Day 1 publication record

Campaign Day 1 began on 2026-08-06 when the approved Threads post was
published. Both approved actions were public and verified by 15:35:08 CDT:

| Platform | Result | Canonical URL |
| --- | --- | --- |
| Threads | Published with the approved copy, `live-evidence-1600x900.png`, and approved alt text | <https://www.threads.com/@jscottray.htx/post/Dbtk-zMlA3d> |
| Instagram | Published as a 4:5 single-image post with the approved caption, `native-mac-carousel-1080x1350.png`, and approved alt text | <https://www.instagram.com/jscottray.htx/p/DbtlUwFGTxDOCQARH-tyfxGJlmN3UjFcciN_Qs0/> |

Instagram cross-posting to Threads and Facebook was disabled before
publication. X, GitHub mutations, Stories, and contextual replies were not
published. No substantive feedback was visible during the immediate
verification pass.

The official pre-publication Day 1 adoption baseline remains the 15:23:16 CDT
snapshot: 6 application ZIP downloads, 5 checksum downloads, and 0 confirmed
testers. Later asset counts must be compared with that snapshot; download
counts are not confirmed tests and include known internal verification
activity.

## Fourteen-day execution schedule

### Day 1: Problem/product introduction

- [x] Draft — prepared platform-specific introduction and tester request.
- [x] Scott approval — exact Threads and Instagram copy, assets, alt text, and destinations approved at 15:29:23 CDT.
- [x] Publish — published only the approved Threads and Instagram actions.
- [x] Verify — confirmed both public posts, assets, alt text, and canonical URLs.
- [x] Log — recorded publication window, URLs, exclusions, and the pre-publication baseline.
- [x] Respond — no substantive feedback was visible during immediate verification; no response was needed.

### Day 2: Relevant discussion replies

- [ ] Draft — prepare contextual replies only for active, genuinely relevant discussions.
- [ ] Scott approval — approve each exact reply and its destination.
- [ ] Publish — post only individually approved replies.
- [ ] Verify — confirm each approved reply is public and contextually accurate.
- [ ] Log — record canonical URLs and any substantive feedback.
- [ ] Respond — draft follow-ups or evidence requests for Scott's approval.

### Day 3: Live demonstration

- [ ] Draft — prepare the demonstration post and accessibility text.
- [ ] Scott approval — approve exact copy, demo asset, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm the media, links, and canonical URL render publicly.
- [ ] Log — record publication time, URL, and available first-party evidence.
- [ ] Respond — draft any substantive response for Scott's approval.

### Day 4: First metric review and Codex challenge

- [ ] Draft — prepare the Codex challenge and first evidence review.
- [ ] Scott approval — approve exact external copy, asset, and destination.
- [ ] Publish — make only the specifically approved challenge actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — capture a dated metric snapshot with ZIP and checksum counts separate.
- [ ] Respond — draft responses to substantive feedback for Scott's approval.

### Day 5: Claude Code challenge

- [ ] Draft — prepare the Claude Code challenge and tester evidence request.
- [ ] Scott approval — approve exact copy, asset, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — record publication time, URL, and available first-party evidence.
- [ ] Respond — draft any substantive response for Scott's approval.

### Day 6: Relevant discussion replies and Story update

- [ ] Draft — prepare contextual replies and a Story update for relevant audiences.
- [ ] Scott approval — approve each exact reply, Story, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, context, and canonical URLs where available.
- [ ] Log — record URLs, Story availability, and substantive feedback.
- [ ] Respond — draft follow-ups or evidence requests for Scott's approval.

### Day 7: Ollama/LM Studio challenge

- [ ] Draft — prepare the Ollama/LM Studio challenge and tester evidence request.
- [ ] Scott approval — approve exact copy, asset, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — record publication time, URL, and available first-party evidence.
- [ ] Respond — draft any substantive response for Scott's approval.

### Day 8: Mid-campaign metric review and coverage-gap post

- [ ] Draft — prepare the coverage-gap post using only verified campaign evidence.
- [ ] Scott approval — approve exact external copy, asset, and destination.
- [ ] Publish — make only the specifically approved coverage-gap actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — capture a dated metric snapshot with unsupported platform fields blank.
- [ ] Respond — draft responses to substantive feedback for Scott's approval.

### Day 9: Privacy/trust education

- [ ] Draft — prepare privacy and trust education grounded in documented product facts.
- [ ] Scott approval — approve exact copy, asset, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — record publication time, URL, and available first-party evidence.
- [ ] Respond — draft any substantive response for Scott's approval.

### Day 10: Relevant discussion replies and Story update

- [ ] Draft — prepare contextual replies and a Story update for relevant audiences.
- [ ] Scott approval — approve each exact reply, Story, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, context, and canonical URLs where available.
- [ ] Log — record URLs, Story availability, and substantive feedback.
- [ ] Respond — draft follow-ups or evidence requests for Scott's approval.

### Day 11: Third metric review and missing-hardware request

- [ ] Draft — prepare the missing-hardware request using verified coverage gaps.
- [ ] Scott approval — approve exact external copy, asset, and destination.
- [ ] Publish — make only the specifically approved missing-hardware actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — capture a dated metric snapshot with ZIP and checksum counts separate.
- [ ] Respond — draft responses to substantive feedback for Scott's approval.

### Day 12: Tester evidence or product-learning update

- [ ] Draft — prepare a verified tester-evidence or product-learning update.
- [ ] Scott approval — approve exact copy, asset, evidence use, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — record publication time, URL, and available first-party evidence.
- [ ] Respond — draft any substantive response for Scott's approval.

### Day 13: Final call

- [ ] Draft — prepare the final tester call and structured feedback request.
- [ ] Scott approval — approve exact copy, asset, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — record publication time, URL, and available first-party evidence.
- [ ] Respond — draft any substantive response for Scott's approval.

### Day 14: Final metrics, thanks, and retrospective

- [ ] Draft — prepare a thank-you and retrospective using only verified aggregate evidence.
- [ ] Scott approval — approve exact copy, evidence, asset, and destination.
- [ ] Publish — make only the specifically approved external actions.
- [ ] Verify — confirm public rendering, link destination, and canonical URL.
- [ ] Log — capture final metrics, classifications, and retrospective evidence.
- [ ] Respond — draft any final substantive response for Scott's approval.

## Review checkpoints

At Days 4, 8, 11, and 14, compare the dated snapshot to Campaign Day 1 only
after Day 1 has been published. Use the evidence to choose one documented next
action: continue unchanged, improve installation trust, simplify the feedback
CTA, change target discussions, or pause affected promotion for a material
issue.

## Contextual reply research and approval control

The candidate-specific library and read-only screening record are in
[reply-library.md](reply-library.md). Its broader 2026-08-06 public discovery
pass records **one conditional r/codex candidate**, pending a visible-rule
preflight and Scott's approval. It also retains the vendor support/bug reports
as explicit rejections rather than repurposing them as campaign targets, and
holds the LocalLLaMA thermal thread because that venue's visible anti-promotion
requirements have not been demonstrated.

For every future target:

- Confirm the exact public permalink, date, active context, and visible
  self-promotion rule immediately before requesting Scott's approval. If the
  rule is not visible, label it **unknown** and require a rules preflight.
- Use only a reply whose opening sentence responds to a specific statement in
  that discussion and is useful without a product mention.
- Disclose that Scott created AI Neural Gauge before any optional beta mention.
  Do not claim that monitoring proves causation or fixes a vendor defect.
- Apply the product-swap test. Reject a reply if it would still make sense with
  an unrelated utility substituted for AI Neural Gauge.
- Keep the candidate, final wording, and destination **pending Scott approval**
  until he authorizes that exact external action. No automatic-post instruction
  or account action is authorized here.

This research does not alter the separate Task 4 evidence-review work, which
remains under review.
