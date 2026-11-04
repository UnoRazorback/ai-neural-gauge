# Local task resource attribution

Start a new local job through the launcher:

```sh
python3 scripts/gauge-task --app codex --label "Database refresh" -- python3 import_data.py
```

The packaged app also includes the launcher at `AI Neural Gauge.app/Contents/Resources/gauge-task`; invoke it with Python 3.

Use `--app claude` or `--app other` for other launchers. The command executes directly, with its normal input/output and exit status. To run shell syntax, explicitly provide a shell command. SIGINT and SIGTERM are forwarded to the job's process group. The Python launcher stays alive as the verified task root and refreshes metadata every five seconds. Python 3 must be installed.

For numeric progress, have the job atomically write a small JSON file containing `{"completed": 3, "total": 10}`, then give its path to `--progress-file`. The gauge receives only the counts. Labels should be generic and contain no private details.

The dashboard shows the job's averaged CPU, aggregate RSS, verified descendant processes, reported progress, lifecycle, and a 10-minute in-memory history. A finished job keeps its earlier history but has no live process charge. Unregistered work appears under shared/unattributed applications. Attribution starts with newly wrapped jobs; it does not retrofit an already-running job or automatically hook every Codex/Claude execution.

CPU is the macOS `ps` decaying average (up to a minute), so short bursts and job boundaries are smoothed. Summed RSS may double-count shared mappings. The memory pressure label explicitly describes a RAM-availability estimate (warning below 10%, critical below 5%); it is not the native Activity Monitor pressure score. GPU, swap and thermal observations remain machine-wide.

Verification requires both unit tests and a live wrapped process tree. An unsigned development build must not replace the notarized installed app. Release signing, entitlements, helper packaging, notarization, and installation verification must follow the existing release workflow.
