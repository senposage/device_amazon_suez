Suez per-core idle and math stability test
=========================================
Requires Python 3, adb, root and the Suez MT8173 DVFS kernel interfaces.
Extract the zip, open a terminal in the extracted directory and run:

  python corecycler.py start
  python corecycler.py status
  python corecycler.py pull
  python corecycler.py stop

Use --adb PATH for a custom adb executable. Suez is selected automatically.
Supply --run ID to retrieve an older run. A detached run survives unplugging USB.
Reconnect and use status or pull. A changed kernel boot ID on an unfinished run
reports REBOOT_DURING_RUN. A stopped supervisor of unknown cause reports INTERRUPTED.
A stop request takes effect at the next sample. Results live under
/data/local/tmp/suez-math/<run ID>. Pull downloads them to the working directory.

Default: 3 rounds x 3 loads x 4 CPUs, 15 seconds of rest before each 60-second
load. For shorter runs: python corecycler.py start --rounds 3 --seconds 5 --rest 2
Light uses 32x32 systems and approximately 10% duty, medium 80x80 and 50%,
heavy 128x128 continuously. Only one pinned worker runs. Rest lets Android idle
or hotplug the core; other tasks may keep it awake. HPS minimums are temporarily
raised for the selected CPU and restored between visits and on handled exits.
Frequency and voltage policy remains under the kernel and any user tuning app.

Each solve builds a diagonally dominant binary64 matrix with an independently
known integer solution. Gaussian elimination and back substitution must meet
both a 1e-9 absolute component-error limit and a 1e-12 scaled row-residual limit.
NaNs also fail. A mismatch records the core, matrix seed, expected and actual
values. The same matrix can be regenerated with that seed. These residual and
solution checks cover the tested calculations only.

events.log records phase boundaries, seeds, passes and errors. telemetry.log
records driver frequency in kHz and live VPROC/VSRAM in mV by cluster, online
CPUs and thermal zones in millidegrees Celsius. A zero rail on this kernel may
mean unavailable/offline. Readbacks are sequential snapshots. residency.log
contains per-cluster cumulative time-in-state counters before and after load;
use their differences for short-lived bins. idle.log records target CPU idle
entries and microseconds at rest boundaries when available. Disappearing/reset
counters around hotplug cannot prove a specific idle state was reached.
A 95 C reading stops the run. The supervisor checks system_server and
SurfaceFlinger PID changes, and saves crash-buffer and kernel tails on failure.
A reset can interrupt logging before the final sample is written.

Rebuild the included worker on Linux:
  aarch64-linux-gnu-gcc -Wall -Wextra -Werror -O2 -static solve.c -lm -o suez-solve

Unattended sweep: python corecycler.py run
The controller waits for the exact run on the selected tablet, retries USB
disconnects, and saves report.txt and raw logs under <tool directory>/<run ID>.
Use --output DIR for a different destination. To reattach to a running or
completed run, use python corecycler.py collect --run RUN_ID.
An affinity interruption retries that whole phase once after the normal rest.
Repeated interruptions mark the phase incomplete and the sweep continues.
Arithmetic failures, detected framework restarts and the 95 C stop still end
the run. A run with missed phases cannot report PASS.

On a numerical failure, the phase directory contains case.txt (CPU, case seed,
zero-based solve index, matrix dimension), matrix.f64 (row-major), rhs.f64,
expected.f64, solution.f64 and the device SHA256SUMS for those four files.
Binary arrays are little-endian IEEE binary64. The supervisor retries the first
failing matrix exactly three times on the target core, subject to safety stops.
It temporarily requests the observed frequency within the existing CPU policy
and restores both limits afterward. It retains the configured per-OPP voltage.
OPP files contain frequency in kHz, live VPROC in mV, a second frequency read,
and the observed CPU. These are sampled around the replay, not instantaneous
measurements inside a solve. All three retry directories contain worker.log,
outcome.txt and available OPP readings; each numerical failure gets its own full
snapshot and hashes. A repeated matched failure stops after the three retries.
Otherwise remaining phases run and the final result retains the original failure.
evidence.py RUN_DIRECTORY can redo the checksum and seed-reference comparison
offline. Host residuals cover all rows of the independently generated equations.

Optional voltage retry for a baseline collected with "run" or "collect":
  python corecycler.py run --step-after BASELINE_ID
Use the same --output directory as the baseline collector. This waits for its
report and retries every host-verified numerical failure with an identifiable
CPU and frequency. It prioritizes failures reproduced at the same setting.
The VPROC budget per cluster/frequency is the lesser of the initial assignment
plus 25 mV, 1125 mV and the kernel limit. Every core and every failure at that
bin shares the same budget. Each increase is exactly one 6.25 mV regulator step. A bin stops
when the next full step would exceed its budget or the ceiling.
A matched arithmetic failure increments that core's consecutive failure count
and advances the shared bin by one step. Three clean same-seed replays trigger
a sustained run at the same load and frequency. A sustained pass resets only
that core's count to zero. Each attempt remains in the report. A confirmed operating-point mismatch or
thermal stop is recorded separately from a math error. Live assignments
persist for the boot. The baseline's voltage-retries.txt indexes the results.
