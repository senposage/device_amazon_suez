#!/system/bin/sh
# Arguments: new run directory, rounds, active seconds per load, idle seconds.
set -u
base=/data/local/tmp/suez-math
run=$1
rounds=$2
active=$3
rest=$4
prior_case=${5:-}
exec >>"$run/events.log" 2>&1
flock -n 0 || { echo BUSY > "$run/result"; exit 1; }
echo "$run" > "$base/latest"
echo $$ > "$run/pid"
worker=
retry_policy=
hps=/proc/hps/num_base_perf_serv
read old_l old_b < "$hps" || exit 2
boot=$(cat /proc/sys/kernel/random/boot_id)
server=$(pidof system_server)
sf=$(pidof surfaceflinger)
status=INCOMPLETE
restore() { echo "$old_l $old_b" > "$hps"; }
# All retry artifacts are relative to the failed phase, under its run directory.
release_policy() {
    [ -n "$retry_policy" ] || return 0
    echo "$saved_max" > "$retry_policy/scaling_max_freq" &&
        echo "$saved_min" > "$retry_policy/scaling_min_freq" || return 1
    retry_policy=
}


finish() {
    if [ -n "$worker" ]; then kill "$worker" 2>/dev/null; wait "$worker" 2>/dev/null; fi
    if [ -n "${dirty_node:-}" ]; then restore_bin || status=RESTORE_FAILED; fi
    release_policy || status=POLICY_RESTORE_FAILED
    if [ "${controls_saved:-0}" = 1 ]; then unlock_controls || status=CONTROL_RESTORE_FAILED; fi
    restore || status=HPS_RESTORE_FAILED
    if [ "${display_saved:-0}" = 1 ]; then restore_display || status=DISPLAY_RESTORE_FAILED; fi
    if [ "$status" != PASS ]; then
        logcat -b crash -d -t 160 > "$run/crash-buffer.txt" 2>&1
        dmesg | tail -400 > "$run/kernel-tail.txt"
    fi
    echo "$(date +%s) result=$status"
    echo "$status" > "$run/result.tmp" && mv "$run/result.tmp" "$run/result"
}
trap finish EXIT
trap 'status=STOPPED; exit 1' TERM INT HUP
echo "$boot" > "$run/boot_id"
echo "start=$(date +%s) boot=$boot system_server=$server sf=$sf hps_base=$old_l,$old_b"
cpu_root=/sys/devices/system/cpu
thermal=/sys/class/thermal
zones=
cpu_zone=
for z in "$thermal"/thermal_zone*; do
    read name < "$z/type" || continue
    zones="$zones $z"
    [ "$name" != mtktscpu ] || cpu_zone=$z
done
[ -n "$cpu_zone" ] || { status=NO_CPU_THERMOMETER; exit 1; }
cluster_root=/proc/cpufreq/MT_CPU_DVFS_
for cluster in LITTLE BIG; do
    cat "$cluster_root$cluster/cpufreq_opp_voltage" > "$run/$cluster-opp.txt"
done
sample() {
    tag=$1
    read up unused < /proc/uptime
    read online < "$cpu_root/online"
    fields="uptime=$up phase=$tag round=$round cpu=$cpu level=$level online=$online"
    for cluster in LITTLE BIG; do
        p=$cluster_root$cluster
        read khz < "$p/cpufreq_freq" || khz=NA
        read header vp vs limit < "$p/cpufreq_opp_voltage" || { vp=vproc=NA; vs=vsram=NA; }
        fields="$fields ${cluster}_driver_khz=$khz ${cluster}_${vp} ${cluster}_${vs}"
    done
    cpu_temp=
    hot=0
    for z in $zones; do
        read name < "$z/type" || continue
        read temp < "$z/temp" || continue
        fields="$fields ${name}_mC=$temp"
        case "$temp" in ''|*[!0-9]*) continue;; esac
        [ "$z" != "$cpu_zone" ] || cpu_temp=$temp
        [ "$temp" -lt 95000 ] || hot=1
    done
    echo "$(date +%s) $fields" >> "$run/telemetry.log"
    [ -n "$cpu_temp" ] && [ "$cpu_temp" -gt 0 ] || { status=THERMOMETER_FAILED; exit 1; }
    [ "$hot" -eq 0 ] || { status=THERMAL_STOP; exit 1; }
    if [ "${controls_locked:-0}" = 1 ]; then verify_controls || { status=CONTROL_LOCK_LOST; exit 1; }; fi
    [ ! -e "$run/stop" ] || { status=STOPPED; exit 1; }
    [ "$(pidof system_server)" = "$server" ] && [ "$(pidof surfaceflinger)" = "$sf" ] || {
        status=FRAMEWORK_OR_SF_RESTART; exit 1;
    }
}
idle_counts() {
    read online < "$cpu_root/online"
    printf '%s round=%s cpu=%s level=%s phase=%s online=%s' "$(date +%s)" "$round" "$cpu" "$level" "$1" "$online"
    for s in "$cpu_root/cpu$cpu"/cpuidle/state*; do
        [ -r "$s/name" ] || continue
        read name < "$s/name" && read uses < "$s/usage" && read us < "$s/time" || continue
        printf ' %s_entries=%s %s_us=%s' "$name" "$uses" "$name" "$us"
    done
    printf '\n'
}
residency() {
    for cluster in LITTLE BIG; do
        echo "round=$round cpu=$cpu level=$level phase=$1 cluster=$cluster"
        cat "$cluster_root$cluster/cpufreq_time_in_state"
    done >> "$run/residency.log"
}
checksum_case() {
    (cd "$1" && sha256sum matrix.f64 rhs.f64 expected.f64 solution.f64 > SHA256SUMS) ||
        { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
}

prepare_core() {
    l=$old_l; b=$old_b
    case "$cpu" in 0|1) need=$((cpu+1)); [ "$l" -ge "$need" ] || l=$need;; 2|3) need=$((cpu-1)); [ "$b" -ge "$need" ] || b=$need;; esac
    echo "$l $b" > "$hps" || { status=HPS_FAILED; exit 1; }
    i=0
    while [ "$cpu" -ne 0 ] && [ "$(cat "$cpu_root/cpu$cpu/online")" != 1 ]; do
        i=$((i+1)); [ "$i" -le 40 ] || break; sleep 0.1
    done
}

replay_three() {
    matched=0
    repeated=0
    desired="$target $target_mv $target $cpu"
    for trial in 1 2 3; do
        sample "retry_${trial}_start"
        retry_dir="$replay_root/retry-$trial"
        mkdir "$retry_dir" || { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
        (cd "$retry_dir" && exec "$run/suez-solve" "$cpu" "$level" 1 "$case_seed" --replay) > "$retry_dir/worker.log" 2>&1
        trial_rc=$?
        [ "$trial_rc" -ne 4 ] || checksum_case "$retry_dir"
        cat "$retry_dir/worker.log"
        case "$trial_rc" in
            0) end_file=after.opp;;
            4) end_file=failure.opp;;
            *) end_file=unavailable;;
        esac
        same=0
        if [ "$held" = 1 ] && [ "$(cat "$retry_dir/before.opp" 2>/dev/null)" = "$desired" ] &&
           [ "$(cat "$retry_dir/$end_file" 2>/dev/null)" = "$desired" ]; then
            same=1
            matched=$((matched+1))
            [ "$trial_rc" != 4 ] || repeated=$((repeated+1))
        fi
        echo "trial=$trial rc=$trial_rc matched=$same target_khz=$target target_mv=$target_mv" > "$retry_dir/outcome.txt"
        echo "RETRY round=$round cpu=$cpu level=$level seed=$case_seed trial=$trial rc=$trial_rc matched=$same"
        sample "retry_${trial}_end"
        if [ -n "$prior_case" ] && [ "$same" = 1 ] && [ "$trial_rc" = 4 ]; then break; fi
    done
    echo "RETRY_SUMMARY round=$round cpu=$cpu level=$level seed=$case_seed matched=$matched/3 math_failures_at_matched_settings=$repeated"
}

assignment() { awk -v f="$target" '$1==f {print $2}' "$1"; }

core_count() {
    next_count=$1
    reason=$2
    echo "$next_count" > "$count_file.tmp" && mv "$count_file.tmp" "$count_file" ||
        { status=COUNT_WRITE_FAILED; exit 1; }
    echo "CORE_FAILURE_COUNT cpu=$cpu khz=$target before=$failures after=$next_count reason=$reason"
    failures=$next_count
}

tune_bin() {
    case "$cpu" in 0|1) domain=LITTLE; rail_name=vpca15;; 2|3) domain=BIG; rail_name=VDVFS;; esac
    node="$cluster_root$domain/cpufreq_opp_voltage"
    baseline=${prior_case%/*}
    original=$(assignment "$baseline/$domain-opp.txt")
    limit=$(awk 'NR==1 {sub(/^max_mv=/,"",$4); print $4}' "$node")
    case "$original:$limit" in *[!0-9:]*|:*|*:) status=VOLTAGE_TABLE_UNAVAILABLE; return;; esac
    [ "$original" -le 1125 ] || original=1125
    budget=$((original+25))
    [ "$budget" -le 1125 ] || budget=1125
    [ "$budget" -le "$limit" ] || budget=$limit
    ledger="$baseline/tuning-$domain-$target.mv"
    expected=$original
    if [ -f "$ledger" ]; then read expected < "$ledger" || { status=LEDGER_UNREADABLE; return; }; fi
    rail_uv=
    for rail in /sys/class/regulator/regulator.*; do
        read regulator_name < "$rail/name" || continue
        if [ "$regulator_name" = "$rail_name" ]; then rail_uv="$rail/microvolts"; break; fi
    done
    [ -n "$rail_uv" ] || { status=REGULATOR_BASELINE_UNVERIFIED; return; }
    count_file="$baseline/cpu-$cpu-consecutive-failures"
    failures=0
    if [ -f "$count_file" ]; then read failures < "$count_file" || { status=COUNT_READ_FAILED; return; }; fi
    if [ ! -e "$prior_case/baseline-failure-counted" ]; then
        core_count "$((failures+1))" baseline_failure
        touch "$prior_case/baseline-failure-counted" || { status=COUNT_WRITE_FAILED; return; }
    fi
    first=1
    while :; do
        sample pre_step
        before=$(assignment "$node")
        [ "$before" = "$expected" ] || { status=ASSIGNMENT_CHANGED; return; }
        read current < "$cluster_root$domain/cpufreq_freq" && [ "$current" = "$target" ] &&
          read uv < "$rail_uv" && [ "$uv" -gt 0 ] && [ "$((uv%6250))" = 0 ] && [ "$uv" -le 1125000 ] ||
            { status=ORIGINAL_OPERATING_POINT_UNVERIFIED; return; }
        if [ -f "$ledger" ] && [ "$uv" != "$(( (expected*1000+6249)/6250*6250 ))" ]; then
            echo "VOLTAGE_MISMATCH assigned_mv=$expected rail_uv=$uv khz=$target"
            status=VOLTAGE_STEP_INCONCLUSIVE; return
        fi
        if [ "$first" = 1 ] && [ ! -f "$ledger" ] && [ "$((uv/1000))" != "$target_mv" ]; then
            status=ORIGINAL_OPERATING_POINT_UNVERIFIED; return
        fi
        # A second CPU/case on the same cluster first tests the setting already reached.
        if [ "$first" != 1 ] || [ ! -f "$ledger" ]; then
            next_uv=$((uv+6250))
            if [ "$next_uv" -gt "$((budget*1000))" ]; then
                echo "VOLTAGE_LIMIT cluster=$domain khz=$target assigned_mv=$before rail_uv=$uv cap_mv=$budget"
                status=VOLTAGE_BUDGET_EXHAUSTED; return
            fi
            new=$((next_uv/1000))
            echo "VOLTAGE_PLAN cluster=$domain cpu=$cpu khz=$target original_mv=$original before_uv=$uv requested_uv=$next_uv cap_mv=$budget"
            echo "$target $new" > "$node" || { status=VOLTAGE_WRITE_FAILED; return; }
            expected=$(assignment "$node")
            for poll in 1 2 3 4 5 6 7 8 9 10; do
                read actual_uv < "$rail_uv" || actual_uv=0
                [ "$actual_uv" != "$next_uv" ] || break
                sleep 0.1
            done
            echo "VOLTAGE_STEP cluster=$domain khz=$target assigned_before=$before assigned_after=$expected rail_before_uv=$uv rail_after_uv=$actual_uv"
            [ "$expected" = "$new" ] && [ "$actual_uv" = "$next_uv" ] ||
                { status=VOLTAGE_READBACK_FAILED; return; }
            echo "$expected" > "$ledger.tmp" && mv "$ledger.tmp" "$ledger" || { status=LEDGER_WRITE_FAILED; return; }
            uv=$actual_uv
        fi
        first=0
        target_mv=$((uv/1000))
        replay_root="$phase_dir/rail-$uv"
        mkdir "$replay_root" || { status=FAILURE_CAPTURE_INCOMPLETE; return; }
        replay_three
        if [ "$repeated" -gt 0 ]; then
            core_count "$((failures+1))" replay_failure
            continue
        fi
        [ "$matched" = 3 ] || { status=VOLTAGE_STEP_INCONCLUSIVE; return; }
        load_dir="$replay_root/sustained"
        mkdir "$load_dir" || { status=FAILURE_CAPTURE_INCOMPLETE; return; }
        (cd "$load_dir" && exec "$run/suez-solve" "$cpu" "$level" "$active" "$case_seed") > "$load_dir/worker.log" 2>&1 &
        worker=$!
        observed=1
        while kill -0 "$worker" 2>/dev/null; do
            sample sustained
            read freq < "$cluster_root$domain/cpufreq_freq" && read live < "$rail_uv" &&
                [ "$freq" = "$target" ] && [ "$live" = "$uv" ] || observed=0
            sleep 1
        done
        wait "$worker"; rc=$?; worker=
        echo "VOLTAGE_SUSTAINED cpu=$cpu khz=$target uv=$uv seconds=$active rc=$rc matched=$observed"
        [ "$rc" != 4 ] || checksum_case "$load_dir"
        [ "$observed" = 1 ] || { status=VOLTAGE_STEP_INCONCLUSIVE; return; }
        case "$rc" in
            0) core_count 0 sustained_pass; status=VOLTAGE_STEP_REPLAY_PASS; return;;
            4) read fk fv ck fc < "$load_dir/failure.opp" &&
                 [ "$fk $fv $ck $fc" = "$desired" ] || { status=VOLTAGE_STEP_INCONCLUSIVE; return; }
               read failed_cpu case_seed idx dim < "$load_dir/case.txt" || { status=FAILURE_CAPTURE_INCOMPLETE; return; }
               core_count "$((failures+1))" sustained_failure;;
            *) status=WORKER_EXIT_$rc; return;;
        esac
    done
}

retry_case() {
    phase_dir=$1
    read case_cpu case_seed fault_index case_n < "$phase_dir/case.txt" ||
        { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
    read target target_mv checked actual_cpu < "$phase_dir/failure.opp" ||
        { target=-1; target_mv=-1; checked=-1; actual_cpu=-1; }
    held=0
    policy="$cpu_root/cpu$cpu/cpufreq"
    if [ "$case_cpu" = "$cpu" ] && [ "$actual_cpu" = "$cpu" ] &&
       [ "$target" = "$checked" ] && [ "$target_mv" -gt 0 ] &&
       read saved_min < "$policy/scaling_min_freq" && read saved_max < "$policy/scaling_max_freq" &&
       [ "$target" -ge "$saved_min" ] && [ "$target" -le "$saved_max" ]; then
        retry_policy=$policy
        if echo "$target" > "$policy/scaling_min_freq" && echo "$target" > "$policy/scaling_max_freq" &&
           [ "$(cat "$policy/scaling_min_freq")" = "$target" ] &&
           [ "$(cat "$policy/scaling_max_freq")" = "$target" ]; then
            held=1
        else
            release_policy || { status=POLICY_RESTORE_FAILED; exit 1; }
        fi
    fi
    checksum_case "$phase_dir"
    replay_root=$phase_dir
    if [ -n "$prior_case" ]; then
        [ "$held" = 1 ] || { status=POLICY_PIN_FAILED; exit 1; }
        tune_bin
        exit 0
    fi
    replay_three
    release_policy || { status=POLICY_RESTORE_FAILED; exit 1; }
    if [ "$repeated" -gt 0 ]; then status=MATH_FAILURE_REPRODUCED; exit 1; fi
    unconfirmed=1
}

if [ "${6:-}" = descend ]; then
    . "$run/descend.sh"
    exit 0
fi

if [ -n "$prior_case" ]; then
    [ "$(cat "$prior_case/../boot_id")" = "$boot" ] || { status=BASELINE_BOOT_CHANGED; exit 1; }
    for domain in LITTLE BIG; do
        awk '$1 ~ /^[0-9]+$/ && $2>1125 {exit 1}' "$cluster_root$domain/cpufreq_opp_voltage" ||
            { status=VOLTAGE_TABLE_ABOVE_CAP; exit 1; }
    done
    cmp -s "$run/suez-solve" "$prior_case/../suez-solve" || { status=WORKER_CHANGED; exit 1; }
    (cd "$prior_case" && sha256sum -c SHA256SUMS) || { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
    read cpu seed idx n < "$prior_case/case.txt" || { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
    case "$n" in 32) level=0;; 80) level=1;; 128) level=2;; *) status=INVALID_MATRIX; exit 1;; esac
    round=1
    sample pre_retry
    prepare_core
    phase_dir="$run/${prior_case##*/}"
    mkdir "$phase_dir" && cp "$prior_case/case.txt" "$prior_case/failure.opp" "$phase_dir/" || { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
    cp "$prior_case"/*.f64 "$phase_dir/" || { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
    retry_case "$phase_dir"
fi

unconfirmed=0
missed=0
round=1
while [ "$round" -le "$rounds" ]; do
  for level in 0 1 2; do
    for cpu in 0 1 2 3; do
      attempt=1
      while :; do
        echo "$(date +%s) round=$round cpu=$cpu level=$level phase=rest"
        sample rest_start
        idle_counts rest_start >> "$run/idle.log"
        sync
        sleep "$rest"
        idle_counts rest_end >> "$run/idle.log"
        sample rest_end
        prepare_core
        seed=$((round*1000+level*10+cpu+1))
        echo "$(date +%s) round=$round cpu=$cpu level=$level phase=load seed=$seed"
        residency before
        sync
        if [ "$i" -gt 40 ]; then
            rc=3
        else
        phase_dir="$run/round-$round-level-$level-cpu-$cpu-attempt-$attempt"
        mkdir "$phase_dir" || { status=FAILURE_CAPTURE_INCOMPLETE; exit 1; }
        (cd "$phase_dir" && exec "$run/suez-solve" "$cpu" "$level" "$active" "$seed") &
        worker=$!
        while kill -0 "$worker" 2>/dev/null; do sample load; sleep 1; done
        wait "$worker"; rc=$?; worker=
        fi
        residency after
        if [ "$rc" -eq 3 ]; then
            restore || { status=HPS_RESTORE_FAILED; exit 1; }
            sample hotplug
            echo "AFFINITY_INTERRUPTION round=$round cpu=$cpu level=$level attempt=$attempt"
            if [ "$attempt" -ge 2 ]; then
                echo "INCOMPLETE_PHASE round=$round cpu=$cpu level=$level"
                missed=1
                break
            fi
            attempt=$((attempt+1))
            continue
        fi
        if [ "$rc" -eq 4 ]; then
            retry_case "$phase_dir"
        elif [ "$rc" -ne 0 ]; then
            sample worker_exit
            status=WORKER_EXIT_$rc
            exit 1
        fi
        restore || { status=HPS_RESTORE_FAILED; exit 1; }
        sample load_end
        break
      done
    done
  done
  round=$((round+1))
done
if [ "$unconfirmed" != 0 ]; then status=MATH_FAILURE_UNCONFIRMED
elif [ "$missed" != 0 ]; then status=INCOMPLETE_HOTPLUG
else status=PASS
fi
