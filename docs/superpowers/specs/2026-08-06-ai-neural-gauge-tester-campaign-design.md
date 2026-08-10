# AI Neural Gauge 14-Day Tester Campaign Design

**Date:** 2026-08-06  
**Status:** Approved campaign design  
**Product:** AI Neural Gauge `v0.3.0-beta.1`

## Purpose

Run a focused, organic 14-day campaign that recruits qualified Apple-silicon Mac users to test AI Neural Gauge. The campaign is an evidence-gathering beta effort, not a broad product launch.

Campaign Day 1 is the day the first coordinated campaign post is published. The campaign ends after 14 consecutive calendar days.

## Evidence Baseline

The pre-campaign baseline captured on 2026-08-06 is:

- 3 release ZIP downloads, of which at least 1 is known internal or test activity;
- 3 checksum downloads;
- 3 unique GitHub visitors during the available traffic window;
- 7 unique repository clones during the available traffic window;
- 2 unique GitHub visitors referred by Threads;
- 1 GitHub star and 0 forks;
- no external feedback comments on GitHub issue 2;
- one GitHub discussion whose two comments are campaign-owner updates rather than tester feedback.

These numbers indicate a qualified-reach problem. They do not establish a product-conversion failure because too few external prospects have reached the release.

## Goals

### Primary goal

Recruit **10 confirmed testers** within 14 days.

A person counts as a confirmed tester only after reporting:

1. Mac model;
2. macOS version;
3. AI tool tested;
4. whether workload detection and status wording appeared accurate.

The report may arrive through GitHub, Threads, Instagram, or X. A download without this evidence does not count as a confirmed tester.

### Secondary goals

- Add at least 15 ZIP downloads above the pre-campaign baseline.
- Represent at least 3 Mac models.
- Represent at least 3 AI tools.
- Respond to every substantive tester report within 24 hours.
- Capture every substantive report in the feedback log with an appropriate classification.

## Target Audience

The primary audience is Apple-silicon Mac users who actively use one or more of:

- Codex;
- Claude Code;
- Ollama;
- LM Studio;
- supported browser-based AI tools.

The campaign prioritizes developers, local-AI users, and technically curious Mac owners who can complete a short test and describe what they observed.

## Campaign Strategy

Use a **proof-driven tester campaign** rather than repeated announcements. Every campaign item should demonstrate a problem, show product evidence, or ask for one specific test.

The campaign funnel is:

**Relevant post or reply → GitHub release → five-minute test → structured feedback**

The campaign will not expand into a broad Reddit, Hacker News, Product Hunt, newsletter, or paid-media launch during this 14-day period. Those channels become appropriate only after the beta has several confirmed testers, useful quotes, and a clearer body of compatibility evidence.

## Core Message

The central campaign line is:

> **Your AI tools are working. What is your Mac actually doing?**

Supporting message pillars are:

- **Visibility:** identify the active AI workload and its observed resource use.
- **Mac health:** explain CPU, unified memory, memory pressure, swap, thermals, power source, and battery impact in plain language.
- **Privacy:** local-first sampling, no telemetry, and no persistent monitoring history.
- **Trust:** free, open source, signed with Developer ID, and notarized by Apple.
- **Participation:** a five-minute test directly improves detection and wording.

The standard call to action is:

> Run one AI task, open AI Neural Gauge, and report your Mac model, macOS version, AI tool, and whether the reading looked right.

Campaign copy must not imply precise Neural Engine utilization, prove that a process caused every system-wide condition, or hide known telemetry limitations.

## Visual System

The campaign uses three related creative treatments:

### A. Live Evidence — master style

- Dark blue-to-violet field with subtle technical grid.
- Real app icon and real dashboard screenshot.
- High-contrast cyan or blue emphasis.
- Product evidence is the dominant visual.
- Used for the campaign introduction, progress reports, and final results.

### B. Native Mac — supporting Instagram style

- Bright, calm, native-Mac presentation.
- Simplified metric cards and approachable explanatory language.
- Used for educational Instagram carousels and privacy/trust content.

### C. Tool Challenge — supporting developer style

- Dark terminal-inspired presentation with green accents.
- Names one or more supported AI tools.
- Presents the three-step test directly.
- Used for Codex, Claude Code, Ollama, and LM Studio challenge posts and technical replies.

All campaign graphics must use original AI Neural Gauge assets and product screenshots. They must not imitate competitor layouts or reuse third-party product art.

## Content Program

The campaign has six core moments:

1. **Problem and product introduction**  
   Establish what AI Neural Gauge answers and invite the first testers.

2. **Short live demonstration**  
   Show a real AI workload beginning, the gauge changing, and the dashboard explanation.

3. **Codex and Claude Code challenge**  
   Ask users of these tools to run one representative task and evaluate detection.

4. **Ollama and LM Studio challenge**  
   Ask local-model users to test workload recognition and system-health wording.

5. **Mid-campaign progress and coverage gaps**  
   Report confirmed tester count, Mac models, macOS versions, and AI tools still missing.

6. **Final call, results, and thank-you**  
   Request the remaining coverage, summarize the evidence, thank testers, and state the next product actions.

Content must be adapted to each platform rather than copied verbatim everywhere.

## Channel Roles and Cadence

### Threads

- Publish six primary campaign posts.
- Use a conversational, transparent beta-building tone.
- Reply selectively to relevant Mac and AI discussions.
- Avoid inserting the product into conversations where it does not answer the topic.

### X

- Publish six concise developer-focused posts.
- Use screenshots or short clips where they provide proof.
- Reply selectively to active discussions about Mac performance, local models, Codex, Claude Code, Ollama, and LM Studio.

### Instagram

- Publish three feed pieces:
  1. hero carousel;
  2. short demonstration Reel;
  3. results or final-call carousel.
- Support the feed with Stories that show progress, coverage gaps, and short tester prompts.

### GitHub

- Keep the release page as the download source.
- Use issue 2 as the structured feedback destination.
- Keep discussion 3 as the public beta conversation and progress record.

### Relevant-discussion outreach

- Target approximately two genuinely relevant replies per campaign day.
- Do not mass-message users, paste identical replies, or hijack unrelated discussions.
- Disclose the creator relationship when context could otherwise make the recommendation appear independent.
- Lead with useful information, then mention AI Neural Gauge only when it directly helps the discussion.

## Asset Set

The execution package will contain:

- one Live Evidence master graphic;
- one Native Mac educational carousel;
- one Tool Challenge template with tool-specific variants;
- one short screen recording suitable for an Instagram Reel and reposting on X or Threads;
- six platform-adapted core copy sets;
- a small reply library for common relevant discussion types;
- a tester instruction card containing the four required evidence fields;
- a day-8 progress graphic;
- a day-14 results and thank-you graphic.

## Feedback and Response Workflow

For every substantive tester report:

1. acknowledge it courteously;
2. ask only for missing required evidence;
3. record the item in the feedback log;
4. classify it as bug, feature request, question, usability issue, privacy concern, or no action;
5. assign severity when applicable;
6. respond within 24 hours;
7. avoid promising a fix or release date until the evidence has been reviewed.

No issue will be closed, release published, or external response posted without Scott's approval for the specific action.

## Measurement

The campaign will use privacy-aligned, first-party evidence:

- GitHub ZIP and checksum download counts, reported separately;
- GitHub visitors, referrers, clones, stars, issue comments, and discussion comments;
- Threads, Instagram, and X impressions, profile visits, replies, and link clicks when account insights are accessible;
- confirmed testers;
- Mac models, macOS versions, and AI tools represented;
- feedback categories;
- response time.

No third-party tracking pixel, telemetry SDK, or user-level tracking link will be added.

Metrics will be reviewed after campaign days 4, 8, 11, and 14 and recorded in:

- `reports/AI-Neural-Gauge-Beta-Metrics.csv`;
- `reports/AI-Neural-Gauge-Feedback-Log.csv`.

## Decision Rules

- **Views increase but downloads do not:** improve installation trust, release-page clarity, and the signed/notarized explanation.
- **Downloads increase but feedback does not:** shorten the test instructions and make the four-field response easier.
- **Neither increases:** change the discussion targets and audience mix instead of increasing repetitive posting.
- **One tool or Mac model dominates:** target the missing compatibility segments during the remaining campaign days.
- **A material bug appears:** pause promotion of the affected workflow, acknowledge the evidence, and prioritize diagnosis before further outreach.
- **A privacy concern appears:** respond with the documented data-flow facts and revise unclear campaign wording immediately.

## Completion Criteria

The campaign is complete after Day 14 when:

- final metrics are recorded;
- substantive feedback is classified;
- all tester responses are acknowledged;
- product actions are prioritized;
- a campaign retrospective identifies effective channels, messages, and creative;
- Scott reviews and approves any broader launch recommendation.
