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

Immediately before the recording, start this local-only Ollama request and
allow it to run during capture:

```bash
ollama run llama3.2:3b \
  'Repeat the word PULSE exactly 2000 times separated by single spaces. Output no other text.'
```

The prompt contains no user data. Its output was redirected outside the
recorded window and was never captured. The demo shows the app's live process
classification and diagnostics; it does not show the prompt, response, model
content, terminal, or any browser UI.

## Timeline

| Time | Live footage | Burned-in copy |
| --- | --- | --- |
| 0–3s | AI Neural Gauge dashboard, top section | “Your AI tools are working.” / “What is your Mac doing?” / “Local-first • no telemetry” |
| 3–8s | Same live dashboard while the local Ollama request is running | “AI tool active” / “Safe local workload — Ollama • PULSE response” |
| 8–15s | Dashboard top section, then scroll to the application-group evidence | “Workload detected” / “Live AI Neural Gauge sample” |
| 15–21s | Live application groups, hardware context, and advanced-diagnostics area | “CPU and unified memory” / “Thermals • source diagnostics” |
| 21–27s | Same live app window with tester card | “Five-minute beta test” / “Send — Mac model • macOS version” / “AI tool tested • detection and wording accuracy” |
| 27–30s | Same live app window with destinations | “Download — github.com/UnoRazorback/ai-neural-gauge/releases/tag/v0.3.0-beta.1” / “Feedback — github.com/UnoRazorback/ai-neural-gauge/issues/2” / “Local-first • no telemetry” |

## Capture and export procedure

1. Close or hide every unrelated window. Record only the AI Neural Gauge
   dashboard window, not the full desktop.
2. Launch the verified beta with its dashboard test launch argument, then
   inspect the entire window for private content before capture.
3. Run the harmless Ollama request above, capture the app window for 30 seconds,
   and scroll only within that app from the health cards to application groups
   and advanced diagnostics.
4. Burn in the copy above on a 1080 × 1350 canvas. Keep audio removed.
5. Inspect frames from every timeline segment and re-run metadata checks before
   requesting publication approval. This artifact is a draft campaign asset;
   it does not authorize publishing.
