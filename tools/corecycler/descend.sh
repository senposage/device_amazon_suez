# Sourced by cycle.sh after initialization and acquiring the test lock.
# A failed selector ends descent for that CPU/frequency only.
display_awake() {
    dumpsys power | grep -q 'Display Power: state=ON'
}
keep_display_awake() {
    old_stay_on=$(settings get global stay_on_while_plugged_in) || return 1
    display_saved=1
    display_awake && old_display_on=1
    settings put global stay_on_while_plugged_in 15 || return 1
    input keyevent KEYCODE_WAKEUP || return 1
    for poll in 1 2 3 4 5; do
        if display_awake && dumpsys power | grep -q 'mStayOn=true'; then return 0; fi
        sleep 1
    done
    return 1
}
restore_display() {
    if [ "$old_stay_on" = null ]; then
        settings delete global stay_on_while_plugged_in >/dev/null || return 1
    else
        settings put global stay_on_while_plugged_in "$old_stay_on" || return 1
    fi
    if [ "${old_display_on:-0}" = 0 ]; then input keyevent KEYCODE_SLEEP; fi
}

limits_allow_four() {
    for limit_path in /proc/hps/num_limit_*; do
        read little_limit big_limit < "$limit_path" &&
            [ "$little_limit" -ge 2 ] && [ "$big_limit" -ge 2 ] || return 1
    done
}
verify_controls() {
    limits_allow_four && [ "$(cat /proc/hps/enabled)" = 0 ] || return 1
    for id in 0 1 2 3; do [ "$(cat "$cpu_root/cpu$id/online")" = 1 ] || return 1; done
    for id in 0 2; do [ "$(cat "$cpu_root/cpu$id/cpufreq/scaling_governor")" = userspace ] || return 1; done
}
unlock_controls() {
    ok=0
    for id in 0 2; do
        dirp="$cpu_root/cpu$id/cpufreq"
        [ -s "$run/gov-$id" ] || continue
        read gov < "$run/gov-$id"
        echo "$gov" > "$dirp/scaling_governor" || ok=1
        if [ "$gov" = userspace ] && [ -s "$run/speed-$id" ]; then
            cat "$run/speed-$id" > "$dirp/scaling_setspeed" || ok=1
        fi
    done
    echo "$old_l $old_b" > "$hps" || ok=1
    if [ "$old_hps" = 0 ]; then
        for id in 3 2 1; do
            read was < "$run/online-$id"
            [ "$was" = 1 ] || echo 0 > "$cpu_root/cpu$id/online" || ok=1
        done
    fi
    echo "$old_hps" > /proc/hps/enabled || ok=1
    return "$ok"
}
lock_controls() {
    limits_allow_four && read old_hps < /proc/hps/enabled || return 1
    for id in 0 1 2 3; do cat "$cpu_root/cpu$id/online" > "$run/online-$id" || return 1; done
    controls_saved=1
    echo 0 > /proc/hps/enabled || return 1
    for id in 1 2 3; do
        [ "$(cat "$cpu_root/cpu$id/online")" = 1 ] || echo 1 > "$cpu_root/cpu$id/online" || return 1
    done
    for id in 0 2; do
        dirp="$cpu_root/cpu$id/cpufreq"
        cat "$dirp/scaling_governor" > "$run/gov-$id" || return 1
        if [ "$(cat "$run/gov-$id")" = userspace ]; then cat "$dirp/scaling_setspeed" > "$run/speed-$id" || return 1; fi
    done
    for id in 0 2; do
        dirp="$cpu_root/cpu$id/cpufreq"
        echo userspace > "$dirp/scaling_governor" || return 1
        cat "$dirp/scaling_min_freq" > "$dirp/scaling_setspeed" || return 1
    done
    verify_controls || return 1
    controls_locked=1
    echo "CONTROLS online=$(cat "$cpu_root/online") governors=userspace,userspace hps=0"
}
restore_bin() {
    if [ -n "$dirty_node" ]; then
        echo "$target $original" > "$dirty_node" &&
          [ "$(assignment "$dirty_node")" = "$original" ] || return 1
        dirty_node=
    fi
    release_policy || return 1
    if [ -n "${policy:-}" ] && [ -r "$policy/scaling_min_freq" ]; then
        cat "$policy/scaling_min_freq" > "$policy/scaling_setspeed" || return 1
    fi
}
rail_matches() {
    read actual < "$reguv" && read khz < "$cluster_root$domain/cpufreq_freq" &&
      [ "$actual" = "$uv" ] && [ "$khz" = "$target" ]
}
record_readback() {
    assigned=$(assignment "$node")
    read actual < "$reguv" || actual=unavailable
    read khz < "$cluster_root$domain/cpufreq_freq" || khz=unavailable
    if [ "$actual" = "$uv" ] && [ "$assigned" = "$request" ]; then voltage=SET; else voltage=NOT_VERIFIED; fi
    if [ "$khz" = "$target" ]; then clock=MATCH; else clock=MISMATCH; fi
    echo "READBACK cpu=$cpu assigned_mv=$assigned wanted_uv=$uv actual_uv=$actual voltage=$voltage wanted_khz=$target actual_khz=$khz clock=$clock"
    if [ "$actual" = unavailable ]; then outcome=RAIL_UNREADABLE; return 1; fi
    if [ "$voltage" != SET ]; then outcome=VOLTAGE_NOT_SET; return 1; fi
    if [ "$clock" != MATCH ]; then outcome=CLOCK_NOT_HELD; return 1; fi
    return 0
}
test_point() {
    display_awake || { status=DISPLAY_BLANKED; exit 1; }
    outcome=CORE_OR_POLICY_UNAVAILABLE
    policy="$cpu_root/cpu$cpu/cpufreq"
    read saved_min < "$policy/scaling_min_freq" &&
        read saved_max < "$policy/scaling_max_freq" || return 0
    [ "$target" -ge "$saved_min" ] && [ "$target" -le "$saved_max" ] || { outcome=OUTSIDE_POLICY; return 0; }
    original=$(assignment "$node")
    [ "$original" = "$(assignment "$run/$domain-opp.txt")" ] || { status=ASSIGNMENT_CHANGED; exit 1; }
    [ "$uv" -le "$ceiling_uv" ] && [ "$(((request*1000+selector_uv-1)/selector_uv*selector_uv))" = "$uv" ] || { status=INVALID_SELECTOR; exit 1; }
    dirty_node=$node
    echo "$target $request" > "$node" || { status=VOLTAGE_WRITE_FAILED; exit 1; }
    retry_policy=$policy
    echo "$target" > "$policy/scaling_max_freq" && echo "$target" > "$policy/scaling_min_freq" && echo "$target" > "$policy/scaling_setspeed" || return 0
    for poll in 1 2 3 4 5 6 7 8 9 10; do rail_matches && break; sleep 0.1; done
    record_readback || return 0
    for pass in 1 2 3; do
        display_awake || { status=DISPLAY_BLANKED; exit 1; }
        sample pre_load
        dir="$run/cpu-$cpu-khz-$target-uv-$uv-visit-$round-try-$attempt-pass-$pass"
        mkdir "$dir" || { status=CAPTURE_FAILED; exit 1; }
        case "$pass" in 1) seed=1448350160;; 2) seed=2428423399;; 3) seed=431587447;; esac
        (cd "$dir" && exec "$run/suez-solve" "$cpu" 2 "$active" "$seed") > "$dir/worker.log" 2>&1 &
        worker=$!
        valid=1
        while kill -0 "$worker" 2>/dev/null; do
            sample load
            if ! rail_matches; then record_readback || :; valid=0; fi
            sleep 1
        done
        wait "$worker"; rc=$?; worker=
        if ! rail_matches; then record_readback || :; valid=0; fi
        cat "$dir/worker.log"
        echo "POINT cpu=$cpu khz=$target assigned_mv=$request rail_uv=$uv pass=$pass matched=$valid rc=$rc"
        if [ "$rc" = 4 ]; then checksum_case "$dir"; fi
        [ "$valid" = 1 ] || return 0
        if [ "$rc" = 4 ]; then
            read fk fv ck fc < "$dir/failure.opp" && [ "$fk $fv $ck $fc" = "$target $((uv/1000)) $target $cpu" ] || return 0
            read unused case_seed idx n < "$dir/case.txt" || { status=CAPTURE_FAILED; exit 1; }
            replay_root=$dir; held=1; target_mv=$((uv/1000))
            replay_three
            if [ "$matched" -ne 3 ]; then outcome=REPLAY_POINT_NOT_HELD
            elif [ "$repeated" -gt 0 ]; then outcome=FAIL_REPRODUCED
            else outcome=FAIL_TRANSIENT; fi
            return 0
        fi
        [ "$rc" = 0 ] || { outcome=WORKER_EXIT_$rc; return 0; }
    done
    outcome=PASS
}
dirty_node=
keep_display_awake || { status=DISPLAY_KEEP_AWAKE_FAILED; exit 1; }
lock_controls || { status=CONTROL_LOCK_FAILED; exit 1; }
ceiling_uv=1130000
selector_uv=6250
round=1; level=2; top_uv=$((ceiling_uv/selector_uv*selector_uv))
floor_uv=800000
slots=$(((top_uv-floor_uv)/selector_uv+1))
total=0
for domain in LITTLE BIG; do
    bins=$(awk '$1 ~ /^[0-9]+$/ {n++} END{print n+0}' "$run/$domain-opp.txt")
    [ "$bins" -gt 0 ] || { status=NO_BINS; exit 1; }
    total=$((total+2*bins*slots))
done
resolved=0
while [ "$resolved" -lt "$total" ]; do
    next_uv=$((top_uv-((round-1)%slots)*selector_uv))
    for domain in LITTLE BIG; do
        node="$cluster_root$domain/cpufreq_opp_voltage"
        case "$domain" in LITTLE) cores="0 1"; regulator=vpca15;; BIG) cores="2 3"; regulator=VDVFS;; esac
        reguv=
        for reg in /sys/class/regulator/regulator.*; do read nm < "$reg/name"; [ "$nm" != "$regulator" ] || reguv="$reg/microvolts"; done
        [ -r "$reguv" ] || { status=NO_REGULATOR; exit 1; }
        for target in $(awk '$1 ~ /^[0-9]+$/ {print $1}' "$run/$domain-opp.txt"); do
            for cpu in $cores; do
                key="$run/cpu-$cpu-khz-$target"
                # Try one previously missed selector on each visit as well as the new one.
                queue="$key.pending"
                retry_uv=
                if [ -s "$queue" ]; then
                    read retry_uv < "$queue"
                    sed '1d' "$queue" > "$queue.tmp" && mv "$queue.tmp" "$queue" || { status=QUEUE_WRITE_FAILED; exit 1; }
                fi
                visited=
                for uv in $retry_uv "$next_uv"; do
                    [ "$uv" != "$visited" ] || continue
                    visited=$uv
                    point="$key-uv-$uv"
                    [ ! -f "$point.result" ] || continue
                    request=$((uv/1000)); attempt=1
                    sample pre_point
                    test_point
                    restore_bin || { status=RESTORE_FAILED; exit 1; }
                    echo "BOUNDARY cpu=$cpu khz=$target rail_uv=$uv result=$outcome visit=$round"
                    case "$outcome" in
                        PASS|FAIL_REPRODUCED|FAIL_TRANSIENT)
                            echo "$outcome" > "$point.result" || { status=RESULT_WRITE_FAILED; exit 1; }
                            if [ "$outcome" = PASS ]; then
                                lowest=$((top_uv+1))
                                if [ -s "$key.last_pass_uv" ]; then read lowest < "$key.last_pass_uv"; fi
                                if [ "$uv" -lt "$lowest" ]; then echo "$uv" > "$key.last_pass_uv"; fi
                            fi
                            resolved=$((resolved+1));;
                        *) grep -Fxq "$uv" "$queue" 2>/dev/null || echo "$uv" >> "$queue" || { status=QUEUE_WRITE_FAILED; exit 1; };;
                    esac
                    echo "COVERAGE resolved=$resolved total=$total visit=$round"
                done
            done
        done
    done
    round=$((round+1))
done
status=SWEEP_COMPLETE
