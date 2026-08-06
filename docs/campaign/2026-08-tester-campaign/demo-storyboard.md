# AI Neural Gauge tester demo storyboard

**Asset:** `assets/ai-neural-gauge-demo.mp4`
**Runtime:** 30 seconds, 1080 × 1350, muted-first

## Capture basis and privacy boundary

The screen footage is a literal, window-only recording of the locally installed
Developer ID–signed and notarized AI Neural Gauge beta. It does not include the
desktop, Finder, browser, terminal, notifications, account names, local paths,
prompt text, or AI output. The burned-in copy is explanatory; it does not
substitute for app readings.

The live window showed variable readings from this Mac. Values must not be
reused as product claims. The footage shows classification and correlation, not
proof that a particular process caused a system condition.

## Reproducible harmless workload

Immediately before the recording, run this public, read-only Codex CLI task
and allow its local session to be sampled during capture:

```bash
codex exec -m gpt-5.5 --ephemeral --ignore-rules --skip-git-repo-check \
  -s read-only -C /private/tmp \
  'Respond with exactly PULSE. Do not run commands, read files, access the network, or modify anything.'
```

The prompt contains no user data. Its output was redirected outside the
recorded window and was never captured. The dashboard literally identifies the
workload as `Codex · Recent session`; the corresponding captions say Codex and
make no Ollama claim. The demo does not show the prompt, response, terminal,
browser UI, or any local session content.

## Timeline

| Time | Live footage | Burned-in copy |
| --- | --- | --- |
| 0–3s | AI Neural Gauge dashboard, top section | “Your AI tools are working.” / “What is your Mac doing?” / “Local-first • no telemetry” |
| 3–8s | Same live dashboard while the public Codex task is active or recent | “AI tool active” / “Codex • public PULSE task” |
| 8–15s | Dashboard top section with its literal `Codex · Recent session` reading | “Workload detected” / “Codex • Recent session” |
| 15–18s | Live CPU, unified-memory, and thermal cards | “CPU and unified memory” / “Thermal context • live metrics” |
| 18–21s | Live hardware detail and expanded advanced source diagnostics, with no application-group rows in frame | “Source diagnostics” / “Live per-core CPU + source status” |
| 21–27s | Same live app window with an enlarged four-line tester card | “Five-minute beta test” / “1. Mac model” / “2. macOS version” / “3. AI tool tested” / “4. Detection + wording accurate?” |
| 27–30s | Same live app window with enlarged, readable routes | “Get the beta on GitHub Releases” / “UnoRazorback / ai-neural-gauge” / “Feedback: GitHub Issue #2” / “Local-first • no telemetry” |

## Capture and export procedure

1. Close or hide every unrelated window. Record only the AI Neural Gauge
   dashboard window, not the full desktop.
2. Launch the verified beta with its dashboard test launch argument, then
   inspect the entire window for private content before capture.
3. Run the harmless Codex request above and verify its literal `PULSE` result.
   Capture the dashboard's top section for the main 30-second window-only
   recording. Then make a second live, window-only capture of the expanded
   hardware and advanced-diagnostics view. The 18–21s portion is a direct cut
   to that second literal window capture; it contains no application-group
   rows.
4. Burn in the copy above on a 1080 × 1350 canvas. Keep audio removed.
5. Inspect frames from every timeline segment at full size and inspect the CTA
   and destination frames after a 360 × 450 rendition. Re-run metadata checks
   before requesting publication approval. This artifact is a draft campaign
   asset; it does not authorize publishing.
