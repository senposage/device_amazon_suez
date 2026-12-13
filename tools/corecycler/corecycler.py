"""Host controller for the Suez Linpack-style idle/load test (Python 3)."""
import argparse
from datetime import datetime, timezone
from pathlib import Path
import os
import re
import shlex
import shutil
import sys
import subprocess
import time
from evidence import describe, inspect_case

base = "/data/local/tmp/suez-math"
here = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("command", choices=["start", "run", "status", "pull", "stop", "collect"])
parser.add_argument("--descend", action="store_true", help="test CPU voltage selectors downward under a hard 1130 mV rail ceiling, three heavy passes per point")
parser.add_argument("--rounds", type=int, default=3)
parser.add_argument("--seconds", type=int, default=60, help="active seconds per core per level")
parser.add_argument("--rest", type=int, default=15, help="idle seconds before every load")
parser.add_argument("--adb", default=os.getenv("ADB") or shutil.which("adb") or
                    (r"D:\Pixel tools\platform-tools\adb.exe" if os.name == "nt" else "adb"))
parser.add_argument("--serial")
parser.add_argument("--run", help="run ID for status, pull or stop (defaults to latest)")
parser.add_argument("--step-after", metavar="BASELINE_ID", help="after this baseline report, tune all verified failed cases with a shared +25 mV budget per CPU bin and 1125 mV absolute ceiling")
parser.add_argument("--retry-phase", help=argparse.SUPPRESS)
parser.add_argument("--output", type=Path, default=here, help="parent directory for collected runs")
args = parser.parse_args()

def adb(*parts):
    return subprocess.check_output([args.adb, "-s", serial, *parts], text=True, timeout=120).strip()

def shell(command):
    return adb("shell", command)

def root(command):
    return shell("su -c " + shlex.quote(command))

devices = subprocess.check_output([args.adb, "devices", "-l"], text=True)
targets = [row.split()[0] for row in devices.splitlines()
           if re.search(r'^\S+\s+device\s', row) and "device:suez" in row.split()]
serial = args.serial or (targets[0] if len(targets) == 1 else None)
if serial not in targets:
    parser.exit(1, "Connect Suez via ADB. For multiple Suez tablets, use --serial.\n")
if shell("getprop ro.product.device") != "suez" or root("id -u") != "0":
    parser.exit(1, "This test requires root on Suez.\n")

prior = ""
if args.step_after:
    if args.command != "run" or not re.fullmatch(r"\d{8}T\d{12}Z", args.step_after):
        parser.error("--step-after requires run and a valid baseline ID")
    baseline = args.output / args.step_after
    print("Waiting for baseline report", baseline, flush=True)
    report = baseline / "report.txt"
    while not report.exists():
        time.sleep(10)
    result = (baseline / "result").read_text().strip() if (baseline / "result").exists() else "INTERRUPTED"
    if result not in ("MATH_FAILURE_UNCONFIRMED", "MATH_FAILURE_REPRODUCED"):
        print("Baseline", result, "- voltage step skipped.", flush=True)
        sys.exit(0)
    cases = []
    for case in sorted(baseline.glob("round-*-level-*-cpu-*-attempt-*")):
        if not (case / "case.txt").exists():
            continue
        details = inspect_case(case)
        if not any(s.startswith("host failing rows: ") and not s.endswith("none") for s in details):
            continue
        khz, mv, checked, sampled_cpu = map(int, (case / "failure.opp").read_text().split())
        case_cpu = int((case / "case.txt").read_text().split()[0])
        if khz != checked or khz <= 0 or mv <= 0 or sampled_cpu != case_cpu:
            continue
        reproduced = any("rc=4 matched=1 " in p.read_text() for p in case.glob("retry-*/outcome.txt"))
        cases.append((not reproduced, case.name))
    if not cases:
        sys.exit("No captured math failure with a host-verified numerical error and identifiable operating point.")
    results = []
    for _, name in sorted(cases):
        command = [sys.executable, "-u", str(here / "corecycler.py"), "run",
                   "--retry-phase", args.step_after + "/" + name, "--serial", serial,
                   "--output", str(args.output), "--adb", args.adb, "--seconds", str(args.seconds)]
        print("Testing", name, flush=True)
        proc = subprocess.run(command, stdout=subprocess.PIPE, text=True)
        print(proc.stdout, end="", flush=True)
        outcome = next((line[8:] for line in proc.stdout.splitlines() if line.startswith("Result: ")), "ERROR")
        folder = next((line[14:] for line in proc.stdout.splitlines() if line.startswith("Collecting to ")), "")
        results.append(f"{name}  {outcome}  {folder}")
        temp = baseline / "voltage-retries.tmp"
        temp.write_text("\n".join(results) + "\n", encoding="utf-8")
        temp.replace(baseline / "voltage-retries.txt")
        if proc.returncode or outcome not in ("VOLTAGE_STEP_REPLAY_PASS", "VOLTAGE_BUDGET_EXHAUSTED",
                "VOLTAGE_STEP_INCONCLUSIVE", "ORIGINAL_OPERATING_POINT_UNVERIFIED", "POLICY_PIN_FAILED"):
            sys.exit("Voltage retries stopped: " + outcome)
    sys.exit(0)

if args.retry_phase:
    if args.command != "run" or not re.fullmatch(r"\d{8}T\d{12}Z/round-\d+-level-[012]-cpu-[0-3]-attempt-\d+", args.retry_phase):
        parser.error("Invalid baseline phase.")
    baseline = args.output / args.retry_phase.split("/")[0]
    prior = base + "/" + args.retry_phase
    while True:
        try:
            if root("cat /proc/sys/kernel/random/boot_id") != (baseline / "boot_id").read_text().strip():
                sys.exit("Tablet rebooted since the baseline.")
            break
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
            time.sleep(15)

if args.descend and (args.command not in ("start", "run") or args.step_after or args.retry_phase):
    parser.error("--descend requires a new start or run")

if args.command in ("start", "run"):
    if not (1 <= args.rounds <= 100 and 1 <= args.seconds <= 3600 and 1 <= args.rest <= 3600):
        parser.error("Use 1..100 rounds and 1..3600 seconds for load and rest.")
    run_id = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    run = base + "/" + run_id
    shell(f"mkdir -p {base} && mkdir {run}")
    for name in (["cycle.sh", "suez-solve"] + (["descend.sh"] if args.descend else [])):
        adb("push", str(here / name), run + "/" + name)
    shell(f"chmod 755 {run}/suez-solve")
    root(f"touch {base}/lock && nohup setsid sh {run}/cycle.sh {run} {args.rounds} {args.seconds} {args.rest} {shlex.quote(prior)} {'descend' if args.descend else ''}"
         f" <{base}/lock >{run}/launch.log 2>&1 &")
    time.sleep(1)
else:
    run_id = args.run or root(f"cat {base}/latest").rsplit("/", 1)[-1]
    if not re.fullmatch(r"\d{8}T\d{12}Z", run_id):
        parser.error("Invalid run ID.")
    run = base + "/" + run_id

def run_status():
    return root(f"if [ -s {run}/result ]; then cat {run}/result; "
                f"elif [ ! -s {run}/boot_id ]; then echo STARTUP_FAILED; "
                f"elif [ \"$(cat {run}/boot_id)\" != \"$(cat /proc/sys/kernel/random/boot_id)\" ]; "
                f"then echo REBOOT_DURING_RUN; "
                f"elif tr '\\000' '\\n' < /proc/$(cat {run}/pid)/cmdline | grep -Fxq {run}/cycle.sh; "
                f"then echo RUNNING; else echo INTERRUPTED; fi")

def collect():
    folder = (args.output / run_id).resolve()
    folder.mkdir(parents=True, exist_ok=True)
    print("Collecting to", folder, flush=True)
    while True:
        try:
            state = run_status()
            if state == "RUNNING":
                if args.descend:
                    progress = root(f"tail -1 {run}/telemetry.log; tail -2 {run}/events.log; grep ^COVERAGE {run}/events.log | tail -1")
                    with (folder / "progress.log").open("a", encoding="utf-8") as log:
                        print(datetime.now(timezone.utc).isoformat(), progress, file=log)
                time.sleep(600 if args.descend else 30)
                continue
            # ADB directory pulls can nest a duplicate directory on retry.
            adb("pull", run + "/.", str(folder))
            break
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
            time.sleep(15)
    def lines(name):
        path = folder / name
        return path.read_text(errors="replace").splitlines() if path.exists() else []
    events = lines("events.log")
    temps = [int(m[1]) for line in lines("telemetry.log")
             if (m := re.search(r"\bmtktscpu_mC=(\d+)", line))]
    passed = sum(line.startswith("MATH_PASS ") for line in events)
    relevant = [line for line in events if line.startswith(
        ("MATH_FAIL", "cpu=", "AFFINITY_INTERRUPTION", "INCOMPLETE_PHASE", "RETRY ", "RETRY_SUMMARY", "VOLTAGE_", "CORE_FAILURE_COUNT", "BOUNDARY", "POINT", "READBACK", "COVERAGE"))]
    report = [f"Run {run_id}", f"Result: {state}", f"Passed phases: {passed}",
              "Peak CPU temperature: " + (f"{max(temps)/1000:.1f} C" if temps else "unavailable")]
    for marker in sorted(folder.glob("cpu-*-khz-*.last_pass_uv")):
        key = marker.name.split(".")[0]
        terminal = folder / (key + ".done")
        end = terminal.read_text().strip() if terminal.exists() else "no lower failure established"
        report.append(f"{key} lowest three-pass rail {marker.read_text().strip()} uV; {end}")
    report.extend(relevant)
    report.extend(describe(folder))
    report.extend(["", "Last events:", *events[-6:]])
    tmp = folder / "report.tmp"
    tmp.write_text("\n".join(report) + "\n", encoding="utf-8")
    tmp.replace(folder / "report.txt")
    print("\n".join(report[:4]), flush=True)

if args.command == "stop":
    root(f"touch {run}/stop")
if args.command in ("run", "collect"):
    collect()
elif args.command == "pull":
    adb("pull", run, str(Path.cwd() / run_id))
    print("Saved", Path.cwd() / run_id)
else:
    print("Run", run_id)
    print(root(f"tail -4 {run}/events.log"))
    result = run_status()
    print(result)
    if result not in ("PASS", "RUNNING"):
        raise SystemExit(1)
