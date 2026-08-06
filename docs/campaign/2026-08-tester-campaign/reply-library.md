# Contextual Reply Library and Public Target Research

**Research date:** 2026-08-06 (America/Chicago)
**Status:** Draft library and read-only screening record. No reply is approved,
queued, or published.

This library supports a useful conversation first and a transparent, optional
tester invitation only where it genuinely fits. It is not an automation playbook.
Scott must approve the final wording, target, visible community rules, and
destination before any external reply.

## Eligibility gate

Eligible discussion types:

- Mac battery or thermal impact while coding with AI.
- Unified-memory pressure during local inference.
- Choosing between Ollama and LM Studio on Apple silicon.
- Codex or Claude Code resource use.
- Requests for private/local Mac monitoring utilities.
- Questions about identifying active local AI workloads.

Exclude:

- Unrelated product announcements.
- Support threads where promotion would distract from the user's problem.
- Threads more than 14 days old unless still demonstrably active.
- Discussions whose visible rules prohibit self-promotion.
- Any private group not explicitly opened for product feedback.

Before a candidate can be presented for approval, confirm all of the following:

1. The public thread is recent (created or substantively active in the prior
   14 days) and the exact permalink and date are recorded.
2. The opening sentence addresses a concrete statement in that thread and
   would be useful even if AI Neural Gauge were never mentioned.
3. The reply names the product only after that answer, discloses that Scott is
   its creator, and makes testing optional.
4. The thread's visible self-promotion rule permits the proposed reply. If the
   rule is not explicitly visible, mark it **unknown** and perform a fresh
   community-rule preflight before asking Scott to approve it.
5. The final reply passes the swap test: replacing “AI Neural Gauge” with an
   unrelated utility must make the reply nonsensical or materially less useful.
   Otherwise reject it as generic promotion.

## Contextual reply patterns

Every opening below is a prompt for bespoke writing, not reusable copy. Replace
the bracketed material with a fact visible in the selected discussion; do not
use a pattern whose opening could be posted unchanged elsewhere. Keep a reply
pending until Scott approves its exact final text and destination.

### Helpful answer, then creator disclosure

> [Address the thread's specific observation with one accurate diagnostic or
> limitation—for example, distinguish resident model state from active
> generation, or explain why Apple unified memory has no separate VRAM pool.]
> I made AI Neural Gauge, a local-first menu-bar monitor for Apple-silicon Macs,
> because that exact workload/context distinction is hard to see in Activity
> Monitor. It classifies the local AI workload alongside CPU, unified memory,
> pressure, swap, thermals, and power; it does not claim causation. If that
> would be useful here, I can share the beta after checking this community's
> rules.

Use only after the helpful first paragraph is independently complete. Do not
lead with a link, feature list, or tester request.

### Ask whether the participant wants to test

> [Answer the participant's particular question or acknowledge the observed
> result, naming their tool, model, Mac, or symptom.] I am the creator of AI
> Neural Gauge, a local-first monitor built around that Apple-silicon context.
> Would you like me to send the beta details for an optional test? No need to
> try it if you are only looking for a fix to the current issue.

Use only when a participant has already shown interest in monitoring or has
asked for a utility; never turn a bug-report reply into an unsolicited CTA.

### Local-AI comparison discussion

> [Compare the specific Ollama and LM Studio behavior named in the thread—for
> example, confirm that a loaded model and active inference are different
> states, and that model size, context, and other processes compete for the
> same unified memory.] I created AI Neural Gauge to make that Mac-level context
> visible beside local Ollama or LM Studio status, without transmitting the
> data. It reports unavailable data explicitly and does not report Neural
> Engine utilization. If the group permits creator participation and you want
> to test that wording on your setup, I can provide the beta details.

Do not claim that the app measures tokens per second, proves GPU use, or fixes
an Ollama/LM Studio defect.

### Mac performance troubleshooting discussion

> [Start with the exact safe troubleshooting step relevant to the report, such
> as comparing the same prompt/model after a version change, checking memory
> pressure and swap while reproducing, or collecting a time-bounded baseline.]
> I am the creator of AI Neural Gauge. It may help *observe* the surrounding
> workload, unified-memory pressure, swap, thermals, and power context on an
> Apple-silicon Mac, but it is not a fix or proof of the reported root cause.
> If you would like to evaluate that observation separately after the support
> issue is resolved, I can share the beta details.

Do not use this pattern in vendor support threads unless the thread explicitly
asks for an independent monitoring tool and the community rule preflight allows
creator disclosure.

### Interested user requesting installation help

> [Answer the actual installation question first, including the current macOS
> and Apple-silicon requirements and any verified release limitation.] I made
> AI Neural Gauge. The beta is a local-first, open-source macOS menu-bar app;
> please use the release notes and only proceed if the stated requirements fit
> your Mac. If you test it, the feedback that helps most is your Mac model,
> macOS version, AI tool, and whether detection and wording appeared accurate.

Before supplying a release URL, re-check the exact asset's published release
and the trust wording against the current release evidence. Never imply that a
draft, unsigned, or unnotarized asset is safe to install.

### Thank-you and evidence request after a test

> Thank you for testing [AI tool] on [Mac model / macOS version]. The useful
> signal in your report is that [specific detection or wording observation].
> Since I made AI Neural Gauge, could you also confirm whether the app showed
> the workload and Mac-health wording accurately during that task? If you have
> a safe, non-sensitive observation about memory pressure, swap, thermals, or
> power context, that comparison would help distinguish a product issue from a
> limitation in the source data.

Do not ask for prompts, completions, session logs, personal files, screenshots
containing sensitive content, or anything beyond the tester contract without a
separate, explicit request.

## Read-only public target screening — 2026-08-06

**Eligible pending targets: 0.** Research found several recent, technically
relevant public discussions, but each was a vendor bug/support report. A
creator/tester invitation there would distract from the reporter's request for
a fix, so the exclusion rule applies. Recording fewer than 12 targets is
intentional: none passed the eligibility gate or the non-generic swap test.

No account was used to like, reply, follow, repost, message, or otherwise alter
these discussions. Dates below are the public GitHub `created_at` / `updated_at`
values observed during the 2026-08-06 read-only review.

| Platform | URL | Date / active evidence | Topic and relevance | Visible self-promotion rule | Draft reply | Approval status |
| --- | --- | --- | --- | --- | --- | --- |
| GitHub | [openai/codex #37240](https://github.com/openai/codex/issues/37240) | Created and updated 2026-08-06; 1 comment | Codex Desktop zombie processes and file descriptors on macOS. Process visibility is product-adjacent, but the thread seeks a vendor defect fix. | Unknown; no explicit self-promotion rule was visible in the repository materials reviewed. | Not drafted — a promotion would distract from an urgent process-exhaustion report. | Rejected; do not reply. |
| GitHub | [openai/codex #35659](https://github.com/openai/codex/issues/35659) | Created 2026-07-27; updated 2026-08-06; 4 comments | Stale ScreenCaptureKit stream drives WindowServer GPU use. The issue is active and Mac-performance-specific, but it is a precise product bug. | Unknown; no explicit self-promotion rule was visible in the repository materials reviewed. | Not drafted — a monitor invitation would not help resolve the stale capture-stream defect. | Rejected; do not reply. |
| GitHub | [ollama/ollama #17583](https://github.com/ollama/ollama/issues/17583) | Created and updated 2026-08-06; 5 comments | Qwen3.6 performance regression on an M2 Mac Studio with 64 GB unified memory. Strong product overlap, but this is a version-regression support report. | Unknown; [CONTRIBUTING.md](https://github.com/ollama/ollama/blob/main/CONTRIBUTING.md) was visible but did not state a self-promotion permission. | Not drafted — product positioning would distract from the requested regression investigation. | Rejected; do not reply. |
| GitHub | [ollama/ollama #17452](https://github.com/ollama/ollama/issues/17452) | Created 2026-07-29; updated 2026-08-01; 4 comments | Qwen3.6 freezes an M5 MacBook Air during inference. Unified-memory and health context are relevant, yet the report needs a stability fix and diagnostics. | Unknown; [CONTRIBUTING.md](https://github.com/ollama/ollama/blob/main/CONTRIBUTING.md) was visible but did not state a self-promotion permission. | Not drafted — no tester pitch belongs in a freeze/force-restart support thread. | Rejected; do not reply. |
| GitHub | [lmstudio-bug-tracker #2240](https://github.com/lmstudio-ai/lmstudio-bug-tracker/issues/2240) | Created 2026-08-05; updated 2026-08-05; 3 comments | LM Studio/MLX hits a Metal allocation limit after roughly 43K context. This is exact unified-memory context, but the thread is an active defect report. | Unknown; no explicit self-promotion rule was visible in the repository materials reviewed. | Not drafted — it would be generic promotion in a support queue. | Rejected; do not reply. |
| GitHub | [lmstudio-bug-tracker #2191](https://github.com/lmstudio-ai/lmstudio-bug-tracker/issues/2191) | Created 2026-07-23; updated 2026-07-30; 5 comments | LM Studio silently auto-fits requested context length because of memory requirements. Relevant to local-AI memory visibility, but it requests clearer LM Studio feedback. | Unknown; no explicit self-promotion rule was visible in the repository materials reviewed. | Not drafted — even a tailored monitoring mention would distract from the requested UX fix. | Rejected; do not reply. |

### Next research pass

Seek an active **discussion**, not a support queue: a public request for a
private/local monitoring utility, a user-led Apple-silicon Ollama-versus-LM
Studio comparison, or a Codex/Claude Code performance conversation whose author
explicitly asks how to identify the active workload. Verify current rules on
the destination before producing a candidate-specific draft. The library does
not authorize posting or prescribe an automatic action.
