# AI Roundtable Runner Activity Integration Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the AI Roundtable runner report its approved local and cloud model lifecycle to the signed Gauge helper without allowing monitoring failures to alter panel behavior or leak content.

**Architecture:** First create a safe repository baseline that tracks only reusable runner code, tests, and documentation. Then add a standard-library Python adapter that discovers the one embedded `ai-gauge-reporter`, speaks the bounded JSON Lines protocol, and becomes a no-op on any reporter failure. Instrument local model loading/generation and Fable cloud generation while preserving the existing three-seat independence, cross-critique, synthesis, failure visibility, process ownership, and output records.

**Tech Stack:** Python 3 standard library, `unittest`, subprocess pipes, JSON Lines, existing llama.cpp and Claude CLI runner.

**Spec:** `docs/superpowers/specs/2026-10-02-ai-roundtable-activity-integration-design.md` in the AI Neural Gauge feature worktree at approved commit `f1f9e87`

**Coordinated Gauge plan:** `docs/superpowers/plans/2026-10-02-ai-roundtable-gauge-reporter.md` in the AI Neural Gauge feature worktree

## Global Constraints

- The Roundtable repository currently has no commits. Establish the safe baseline before product implementation.
- Track only `.gitignore` and reusable files under `ai-roundtable/` at baseline. Do not add, delete, move, rename, or rewrite `sessions/`, `inventory/`, the overview PDF, context document, asset inventory, sample brief, test briefs, credentials, model files, logs, or generated panel records.
- Never use `git add .`, `git add -A`, a workspace-wide formatter, or an automated cleanup command in this repository.
- The adapter talks only to the embedded signed helper. It never writes the App Group, creates v2 JSON directly, or claims producer identity itself.
- Reporter failures are best-effort/no-op failures and must not change model outputs, panel record counts, exit status, exception handling, or owned-process termination.
- The adapter sends only participant, phase, stage, and—for local calls—PID plus ephemeral numeric loopback port. It never sends brief text, prompts, peer answers, responses, paths, filenames, errors, costs, token counts, stdout, or stderr.
- Gemma and GPT-OSS report `loading` and `generation`; Fable reports cloud `generation` only.
- The existing exact model-identity checks remain the success boundary. A response is successful only after current validation passes.
- The helper path may be explicitly configured or discovered only at `~/Applications/AI Neural Gauge.app/Contents/Helpers/ai-gauge-reporter` and `/Applications/AI Neural Gauge.app/Contents/Helpers/ai-gauge-reporter`.
- Do not copy the helper, discover similarly named apps, bypass its signature location, or fall back to a direct ledger writer.
- Installed-skill replacement, live model execution, signing, Gauge installation, merge, tag, publication, and release are separate authorization gates.

## Review Focus

- Baseline staging safety and preservation of private artifacts.
- No-op behavior across missing helper, timeout, invalid response, closed pipe, and helper crash.
- Exact begin/end placement around the already verified local/Fable lifecycles.
- Cancellation and runner-crash cleanup without weakening the 45-second expiry fallback.
- Byte-for-byte cross-repository fixture and protocol compatibility.

---

## File and Responsibility Map

### New files in `~/Documents/ChatGPT/Round Table`

- `ai-roundtable/scripts/gauge_activity.py` — helper discovery, process/protocol client, no-op fallback, and context manager.
- `ai-roundtable/tests/test_gauge_activity.py` — bounded protocol and failure isolation.
- `ai-roundtable/tests/test_roundtable_activity.py` — runner lifecycle mapping with fake models/helper.
- `ai-roundtable/tests/fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json` — exact Gauge interoperability fixture.

### Existing files modified

- `.gitignore:1-2` — protect private/generated workspace material before baseline.
- `ai-roundtable/scripts/roundtable.py:1-130` — inject reporter and wrap existing model stages.
- `ai-roundtable/tests/test_roles.py:1-34` — retain role/independence/failure regression tests under the injected interface.
- `ai-roundtable/SKILL.md` — disclose Gauge integration, no-op behavior, and source boundaries.
- `ai-roundtable/references/local-harness.md` — record supported helper discovery and acceptance procedure.

---

### Task 1: Establish a Safe, Reversible Roundtable Repository Baseline

**Files:**
- Modify: `.gitignore:1-2`
- Add to baseline only: `ai-roundtable/SKILL.md`
- Add to baseline only: `ai-roundtable/references/local-harness.md`
- Add to baseline only: `ai-roundtable/scripts/roundtable.py`
- Add to baseline only: `ai-roundtable/tests/test_roles.py`

**Interfaces:**
- Git history contains reusable skill/runner code only.
- Private/generated workspace artifacts remain present on disk and ignored/untracked.
- Baseline tests preserve current seven-call success and missing-seat behavior.

- [ ] **Step 1: Extend `.gitignore` without touching protected content**

Add exact protections:

```gitignore
__pycache__/
*.pyc
.DS_Store
sessions/
inventory/
AI-Roundtable-Overview.pdf
ASSET-INVENTORY.md
context_AI_Roundtable.md
sample-brief.md
test-briefs/
*.log
```

- [ ] **Step 2: Run the existing runner tests before staging**

```bash
cd "$HOME/Documents/ChatGPT/Round Table"
python3 -m unittest discover -s ai-roundtable/tests -p 'test_*.py' -v
```

Expected: 2 tests pass.

- [ ] **Step 3: Stage only the explicit reusable baseline paths**

```bash
git add .gitignore \
  ai-roundtable/SKILL.md \
  ai-roundtable/references/local-harness.md \
  ai-roundtable/scripts/roundtable.py \
  ai-roundtable/tests/test_roles.py
```

- [ ] **Step 4: Fail closed if staging includes anything else**

```bash
git diff --cached --name-only | sort > /tmp/roundtable-baseline-actual.txt
printf '%s\n' \
  '.gitignore' \
  'ai-roundtable/SKILL.md' \
  'ai-roundtable/references/local-harness.md' \
  'ai-roundtable/scripts/roundtable.py' \
  'ai-roundtable/tests/test_roles.py' | sort > /tmp/roundtable-baseline-expected.txt
diff -u /tmp/roundtable-baseline-expected.txt /tmp/roundtable-baseline-actual.txt
git diff --cached --check
```

Expected: no diff and no whitespace errors. If any protected file appears, unstage it and stop; do not delete it.

- [ ] **Step 5: Commit the safe baseline**

```bash
git commit -m "chore: establish safe Roundtable runner baseline"
```

- [ ] **Step 6: Prove protected material remains present and untracked/ignored**

```bash
test -d sessions
test -d inventory
test -f AI-Roundtable-Overview.pdf
test -f context_AI_Roundtable.md
git check-ignore sessions inventory AI-Roundtable-Overview.pdf context_AI_Roundtable.md
git status --short
```

Expected: protected paths still exist; `git check-ignore` prints them; status has no staged/private artifacts.

---

### Task 2: Canonical Fixture and Fail-Closed Reporter Client

**Files:**
- Create: `ai-roundtable/scripts/gauge_activity.py`
- Create: `ai-roundtable/tests/test_gauge_activity.py`
- Create: `ai-roundtable/tests/fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json`

**Interfaces:**
- `GaugeActivityClient.connect(explicit_path: pathlib.Path | None = None, *, popen=subprocess.Popen) -> GaugeActivity`
- `GaugeActivity.activity(*, participant: str, phase: str, stage: str, runtime_pid: int | None = None, loopback_port: int | None = None)` returns a context manager.
- `GaugeActivity.close() -> None` performs orderly shutdown when possible.
- `DisabledGaugeActivity` implements the same methods and never raises.
- Protocol lines are at most 8 KiB; responses must echo the request UUID and contain only expected keys.

- [ ] **Step 1: Mirror the exact cross-repository fixture**

Save these exact UTF-8 bytes with one trailing newline:

```json
{"activity_id":"22222222-2222-4222-8222-222222222222","ended_at":null,"evidence":"participating_app_reported","expires_at":"2026-10-02T14:00:45Z","heartbeat_at":"2026-10-02T14:00:00Z","outcome":null,"participant":"gemma","participant_role":"strategic_architect_synthesizer","phase":"answer","platform":"macos","producer_id":"com.rayconsulting.ai-roundtable","producer_role":"orchestrator","route":"on_device_loopback","runtime_family":"llama_cpp","runtime_identifier":"gemma_4_26b_a4b_q8","runtime_pid":43210,"runtime_started_at":"2026-10-02T13:59:50Z","schema_version":2,"session_id":"33333333-3333-4333-8333-333333333333","stage":"generation","started_at":"2026-10-02T13:59:55Z","state":"active"}
```

- [ ] **Step 2: Write RED client/discovery/protocol tests**

```python
def test_canonical_fixture_has_exactly_twenty_two_keys(self):
    fixture = json.loads(FIXTURE.read_text())
    self.assertEqual(len(fixture), 22)
    self.assertEqual(fixture['participant'], 'gemma')

def test_missing_helper_returns_disabled_client(self):
    client = gauge_activity.GaugeActivityClient.connect(
        explicit_path=pathlib.Path('/definitely/missing'))
    self.assertIsInstance(client, gauge_activity.DisabledGaugeActivity)
```

Add fake-`Popen` tests for discovery order, explicit-path precedence, executable requirement, one `start_session`, UUID request correlation, one-line JSON, invalid/oversized response, timeout, broken pipe, early exit, unknown response keys, shutdown, and the exact allowed begin payload fields. Assert prompts, responses, paths, errors, costs, tokens, and ports never appear in a persisted fixture or diagnostic message.

- [ ] **Step 3: Run focused tests and verify RED**

```bash
cd "$HOME/Documents/ChatGPT/Round Table"
python3 -m unittest discover -s ai-roundtable/tests -p 'test_gauge_activity.py' -v
```

Expected: import failure because `gauge_activity.py` does not exist.

- [ ] **Step 4: Implement discovery, bounded request/response, and no-op fallback**

```python
class DisabledGaugeActivity:
    def activity(self, **_fields):
        return contextlib.nullcontext()
    def close(self):
        return None

class GaugeActivityClient:
    @classmethod
    def connect(cls, explicit_path=None, *, popen=subprocess.Popen):
        candidates = ([pathlib.Path(explicit_path)] if explicit_path else [
            pathlib.Path.home() / 'Applications/AI Neural Gauge.app/Contents/Helpers/ai-gauge-reporter',
            pathlib.Path('/Applications/AI Neural Gauge.app/Contents/Helpers/ai-gauge-reporter'),
        ])
        helper = next((path for path in candidates if path.is_file() and os.access(path, os.X_OK)), None)
        if helper is None:
            return DisabledGaugeActivity()
        try:
            return cls.start(helper, popen=popen)
        except (OSError, TimeoutError, ValueError, BrokenPipeError):
            return DisabledGaugeActivity()
```

Generate request UUIDs locally. Never include a full record or any free-text error in a request. On the first protocol/process failure, close pipes, terminate only the owned helper, and permanently downgrade that client instance to no-op behavior.

- [ ] **Step 5: Run focused tests and verify GREEN**

Run Step 3 again.

- [ ] **Step 6: Compare fixture bytes to the Gauge copy**

```bash
cmp -s \
  ai-roundtable/tests/fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json \
  "$HOME/Developer/ai-neural-gauge/.worktrees/roundtable-activity-integration/AI Neural GaugeTests/Fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json"
```

Expected: exit 0.

- [ ] **Step 7: Commit the client slice**

```bash
git add ai-roundtable/scripts/gauge_activity.py \
  ai-roundtable/tests/test_gauge_activity.py \
  ai-roundtable/tests/fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json
git commit -m "feat: add fail-closed Gauge activity client"
```

---

### Task 3: Instrument Local Model Loading and Generation

**Files:**
- Modify: `ai-roundtable/scripts/roundtable.py:1-81`
- Create: `ai-roundtable/tests/test_roundtable_activity.py`
- Modify: `ai-roundtable/tests/test_roles.py:1-34`

**Interfaces:**
- `generate(seat, messages, out, phase, gauge)` receives an injected reporter.
- Local loading begins only after `Popen` returns a PID and ends after `/health` plus exact `/v1/models` identity succeed.
- Local generation begins immediately before `/v1/chat/completions` and ends only after existing nonempty/finish-reason validation succeeds.

- [ ] **Step 1: Write RED local lifecycle tests with fake server/process/request**

Assert the ordered events for Gemma and GPT-OSS:

```text
begin loading(pid, port) -> end loading success -> begin generation(pid, port) -> end generation success
```

Also test launch failure before PID (no loading event), health timeout (loading failure), server exit (loading failure), wrong model identity (loading failure), completion exception/empty/truncated output (generation failure), `KeyboardInterrupt` (cancelled), and the existing `finally` termination/kill behavior. Assert the port is sent to the helper but absent from session `events.jsonl` and transcript output.

- [ ] **Step 2: Run focused tests and verify RED**

```bash
cd "$HOME/Documents/ChatGPT/Round Table"
python3 -m unittest discover -s ai-roundtable/tests -p 'test_roundtable_activity.py' -v
```

Expected: failures because `generate` has no Gauge dependency and emits no lifecycle events.

- [ ] **Step 3: Add the narrow lifecycle contexts without changing model logic**

Keep the existing `subprocess.Popen` call unchanged. Immediately after it returns, enter a `loading` activity around the current health loop and `/v1/models` check. After that context succeeds, enter a `generation` activity around the current `/v1/chat/completions` request and response validation. Supply `proc.pid` and the already allocated `port` to both contexts.

Let the context manager classify normal exit, `KeyboardInterrupt`/`SystemExit`, and other exceptions as success, cancelled, and failure respectively, then re-raise unchanged.

- [ ] **Step 4: Update existing fakes to accept the injected Gauge argument**

Do not weaken the seven-call, identical-first-brief, peer-routing, missing-seat, or exit-code assertions in `test_roles.py`.

- [ ] **Step 5: Run local lifecycle and role suites and verify GREEN**

```bash
python3 -m unittest discover -s ai-roundtable/tests -p 'test_*.py' -v
```

- [ ] **Step 6: Commit the local lifecycle slice**

```bash
git add ai-roundtable/scripts/roundtable.py \
  ai-roundtable/tests/test_roundtable_activity.py \
  ai-roundtable/tests/test_roles.py
git commit -m "feat: report Roundtable local model lifecycle"
```

---

### Task 4: Instrument Fable Cloud Generation

**Files:**
- Modify: `ai-roundtable/scripts/roundtable.py:19-39`
- Modify: `ai-roundtable/tests/test_roundtable_activity.py`

**Interfaces:**
- Fable begin payload is exactly participant `fable`, current phase, stage `generation`, with no PID or port.
- Success occurs only after return code, JSON, subtype, nonempty result, and exact `claude-fable-5-1` identity validation.

- [ ] **Step 1: Write RED Fable tests**

Cover answer and critique success; nonzero exit, invalid JSON, `is_error`, wrong subtype, empty result, wrong model identity, timeout, and cancellation. Assert no Fable loading event, no synthesis event, no local route fields, and no Claude stdout/stderr/prompt/cost/usage in helper requests.

- [ ] **Step 2: Run the Fable subset and verify RED**

```bash
cd "$HOME/Documents/ChatGPT/Round Table"
PYTHONPATH=ai-roundtable/tests python3 -m unittest test_roundtable_activity.FableActivityTests -v
```

Expected: event assertions fail because Fable is not wrapped.

- [ ] **Step 3: Wrap only the existing Claude invocation and validation**

Enter `gauge.activity(participant='fable', phase=phase, stage='generation')` immediately before the existing `subprocess.run(cmd, input=messages[1]['content'], capture_output=True, text=True, timeout=180, cwd='/private/tmp')`. Keep the existing return-code, JSON, subtype, content, and `modelUsage` validation inside that context.

Keep current CLI flags, working directory, timeout, returned record shape, and model verification unchanged.

- [ ] **Step 4: Run the full activity suite and verify GREEN**

```bash
python3 -m unittest discover -s ai-roundtable/tests -p 'test_roundtable_activity.py' -v
```

- [ ] **Step 5: Commit the Fable slice**

```bash
git add ai-roundtable/scripts/roundtable.py ai-roundtable/tests/test_roundtable_activity.py
git commit -m "feat: report Fable cloud model lifecycle"
```

---

### Task 5: Runner Session Ownership, Failure Isolation, and Shutdown

**Files:**
- Modify: `ai-roundtable/scripts/roundtable.py:83-130`
- Modify: `ai-roundtable/tests/test_roundtable_activity.py`
- Modify: `ai-roundtable/tests/test_roles.py:1-34`

**Interfaces:**
- `run(brief, out, gauge_factory=GaugeActivityClient.connect) -> int`
- One helper session spans one runner invocation and always closes in `finally`.
- Model exceptions retain current `status='missing'` behavior; reporter exceptions never become model exceptions.

- [ ] **Step 1: Write RED orchestration/failure tests**

Test one connection/session for all seven calls, exact phase/participant sequence, Gemma-only synthesis, missing independent seat skips critique/synthesis, helper missing/crash/broken pipe at every lifecycle point, runner `KeyboardInterrupt`, model failure, transcript write failure, and close/shutdown failure. For identical fake model results, compare exit code, event rows, and transcript bytes with reporter enabled versus disabled.

- [ ] **Step 2: Run orchestration tests and verify RED**

```bash
cd "$HOME/Documents/ChatGPT/Round Table"
python3 -m unittest discover -s ai-roundtable/tests -p 'test_*.py' -v
```

Expected: new orchestration assertions fail because `run` does not own/inject one reporter.

- [ ] **Step 3: Add one best-effort reporter per run**

```python
gauge = gauge_factory()
try:
    # existing run body; pass gauge to generate
finally:
    gauge.close()
```

`close()` must swallow only reporter errors. Do not catch `BaseException` around model work or transcript writes; preserve existing interruption semantics while allowing the activity context to send cancellation first.

- [ ] **Step 4: Run full Python tests and verify GREEN**

```bash
python3 -m unittest discover -s ai-roundtable/tests -p 'test_*.py' -v
```

- [ ] **Step 5: Commit orchestration**

```bash
git add ai-roundtable/scripts/roundtable.py \
  ai-roundtable/tests/test_roundtable_activity.py \
  ai-roundtable/tests/test_roles.py
git commit -m "feat: isolate Roundtable reporter failures"
```

---

### Task 6: Privacy, Skill Guidance, and Source Verification

**Files:**
- Modify: `ai-roundtable/SKILL.md`
- Modify: `ai-roundtable/references/local-harness.md`
- Modify: `ai-roundtable/tests/test_gauge_activity.py`

**Interfaces:**
- Skill guidance identifies Gauge reporting as content-free and optional.
- Operators can distinguish local loading, local generation, cloud generation, and missing reporter.
- Guidance never claims system-wide detection or per-model GPU/Neural Engine usage.

- [ ] **Step 1: Add RED privacy and documentation tests**

Add a test that scans every serialized helper request and canonical fixture for forbidden test sentinels representing a brief, prompt, response, path, filename, exception, stdout, stderr, cost, tokens, and port. Add a shell vocabulary gate:

```bash
test "$(rg -n 'AI Neural Gauge|content-free|best-effort|cloud|Neural Engine' \
  ai-roundtable/SKILL.md ai-roundtable/references/local-harness.md | wc -l | tr -d ' ')" -ge 5
```

Expected: documentation gate fails before edits.

- [ ] **Step 2: Document behavior and troubleshooting**

Explain the supported helper locations, no-op fallback, local/cloud provenance, 45-second crash expiry, content excluded from reporting, and the fact that Gauge app reporting is not GPU/ANE attribution. Keep current panel/moderator and cloud-disclosure text.

- [ ] **Step 3: Run full source verification**

```bash
git diff --check
python3 -m unittest discover -s ai-roundtable/tests -p 'test_*.py' -v
python3 -m py_compile ai-roundtable/scripts/roundtable.py ai-roundtable/scripts/gauge_activity.py
git status --short
```

Expected: all tests pass; only intended tracked changes are present; protected paths remain ignored and present.

- [ ] **Step 4: Commit documentation**

```bash
git add ai-roundtable/SKILL.md \
  ai-roundtable/references/local-harness.md \
  ai-roundtable/tests/test_gauge_activity.py
git commit -m "docs: explain Roundtable Gauge reporting boundary"
```

---

### Task 7: Installed Skill Staging and Rollback Gate

**Files:**
- Source: `~/Documents/ChatGPT/Round Table/ai-roundtable/`
- Destination after approval: `~/.codex/skills/ai-roundtable/`
- Create during authorized staging: a dated backup outside the source tree.

**Interfaces:**
- Installed skill bytes match the reviewed repository commit.
- Existing installed skill is recoverable byte-for-byte.
- Deployment never includes tests, fixture data, sessions, inventory, or repository metadata.

- [ ] **Step 1: Stop and request explicit installed-skill update approval**

Do not copy anything during ordinary implementation.

- [ ] **Step 2: After approval, preserve a dated backup and stage to a temporary directory**

Copy only `SKILL.md`, `references/local-harness.md`, `scripts/roundtable.py`, and `scripts/gauge_activity.py`. Validate syntax/tests from the repository before atomic replacement.

- [ ] **Step 3: Compare installed files byte-for-byte**

```bash
cmp -s ai-roundtable/SKILL.md "$HOME/.codex/skills/ai-roundtable/SKILL.md"
cmp -s ai-roundtable/references/local-harness.md "$HOME/.codex/skills/ai-roundtable/references/local-harness.md"
cmp -s ai-roundtable/scripts/roundtable.py "$HOME/.codex/skills/ai-roundtable/scripts/roundtable.py"
cmp -s ai-roundtable/scripts/gauge_activity.py "$HOME/.codex/skills/ai-roundtable/scripts/gauge_activity.py"
```

- [ ] **Step 4: Preserve the backup path, reviewed commit, file hashes, and rollback command in the acceptance receipt**

This deployment is not a live-model acceptance, Gauge installation, merge, publication, or release.

---

## Coordinated Integration Acceptance Sequence

Execute in the same Gate A–L order defined in `2026-10-02-ai-roundtable-gauge-reporter.md`:

- [ ] Safe Roundtable baseline with protected artifacts still present and ignored.
- [ ] Byte-identical 22-key fixture and passing cross-repository decoders.
- [ ] Clean full Gauge and Roundtable source tests.
- [ ] Unsigned helper packaging verification.
- [ ] Separately authorized helper/app signing and nested-signature verification.
- [ ] Separately authorized notarization and stapling with preserved hash/result.
- [ ] Separately authorized Gauge installation with rollback copy.
- [ ] Live Gemma and GPT-OSS loading/generation acceptance.
- [ ] Live Fable cloud generation acceptance.
- [ ] Controlled helper/runner/cancellation/corruption failure acceptance.
- [ ] Separately authorized installed-skill update with backup and byte comparison.
- [ ] Separately authorized merge, then separately authorized tag/release/publication.

## Final Plan Audit

- [ ] Confirm the canonical fixture is byte-for-byte identical to the Gauge plan and contains exactly 22 keys.
- [ ] Confirm no Python code writes the App Group or v2 JSON directly.
- [ ] Confirm no request contains content, paths, errors, costs, tokens, stdout, stderr, or persisted ports.
- [ ] Confirm all reporter failures preserve model output, exit status, process cleanup, and transcript/event behavior.
- [ ] Confirm protected workspace artifacts were never staged, deleted, moved, or rewritten.
- [ ] Confirm installed-skill replacement and every external release gate remain unexecuted until separately approved.
- [ ] Confirm `git status --short` is clean in both repositories after the applicable final commit.
