#!/bin/sh
# Read-only sampler. Run over one ADB shell or from the system's PID namespace.
# Output contains process names. Store raw captures outside Git.
printf 'capture\tutc\t%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
read -r uptime remainder < /proc/uptime
printf 'capture\tuptime_seconds\t%s\n' "$uptime"
awk '
    { sub(/:$/, "", $1); print "meminfo\t" $1 "\t" $2 "\t" $3 }
    $1=="MemTotal" { total=$2; have_total=1 }
    $1=="MemFree" { free=$2; have_free=1 }
    $1=="SwapTotal" { swap_total=$2; have_swap_total=1 }
    $1=="SwapFree" { swap_free=$2; have_swap_free=1 }
    END {
        if (have_total && have_free) print "derived\tnon_free\t" total-free "\tkB"
        if (have_swap_total && have_swap_free) print "derived\tlogical_swap_used\t" swap_total-swap_free "\tkB"
    }
' /proc/meminfo

for zram in /sys/block/zram*; do
    [ -d "$zram" ] || continue
    name=${zram##*/}
    if read -r original compressed allocated remainder 2>/dev/null < "$zram/mm_stat"; then
        printf 'zram\t%s\t%s\t%s\t%s\n' "$name" "$original" "$compressed" "$allocated"
    elif [ -r "$zram/mem_used_total" ]; then
        read -r original 2>/dev/null < "$zram/orig_data_size" || original=NA
        read -r compressed 2>/dev/null < "$zram/compr_data_size" || compressed=NA
        read -r allocated 2>/dev/null < "$zram/mem_used_total" || allocated=NA
        printf 'zram\t%s\t%s\t%s\t%s\n' "$name" "$original" "$compressed" "$allocated"
    else
        printf 'zram\t%s\tNA\tNA\tNA\n' "$name"
    fi
done

# Capture availability and raw allocation inventories without combining them with PSS.
for path in /sys/kernel/debug/dma_buf/bufinfo /d/dma_buf/bufinfo \
    /sys/kernel/debug/ion/heaps/* /d/ion/heaps/* \
    /sys/kernel/debug/mali/memory_usage /d/mali/memory_usage \
    /sys/class/graphics/fb0/virtual_size /sys/class/graphics/fb0/bits_per_pixel \
    /sys/class/graphics/fb0/stride; do
    case "$path" in *'*'*) continue ;; esac
    if data=$(cat "$path" 2>/dev/null); then
        printf 'graphics_source\t%s\treadable\n' "$path"
        printf '%s\n' "$data" | awk -v path="$path" '{print "graphics_raw\t" path "\t" $0}'
    else
        printf 'graphics_source\t%s\tunavailable\n' "$path"
    fi
done

# stat fields after the last ')' start with state (field 3).
start_ticks() {
    awk '{ sub(/^.*\) /, ""); print $20 }' "$1/stat" 2>/dev/null
}

# Enumerate once. PSS and SwapPss are already divided across shared mappings.
# PID namespaces, ptrace restrictions and exits may reduce coverage.
printf 'process_columns\tpid\tppid\tname\tpss_kB\tswap_pss_kB\tsource\texe\tstart_ticks\n'
for proc in /proc/[0-9]*; do
    [ -d "$proc" ] || continue
    pid=${proc##*/}
    started=$(start_ticks "$proc")
    read -r name 2>/dev/null < "$proc/comm" || continue
    ppid=$(awk '$1=="PPid:" { print $2 }' "$proc/status" 2>/dev/null)
    exe=$(readlink "$proc/exe" 2>/dev/null) || exe=NA
    values=
    for source in smaps_rollup smaps; do
        values=$(awk '
            $1=="Pss:" { pss+=$2; have_pss=1 }
            $1=="SwapPss:" { swap+=$2; have_swap=1 }
            END { if (have_pss) printf "%s\t%s", pss, (have_swap ? swap : "NA") }
        ' "$proc/$source" 2>/dev/null) || values=
        [ -z "$values" ] || break
    done
    if [ -z "$started" ] || [ "$started" != "$(start_ticks "$proc")" ]; then
        values=
        source=raced
    elif [ -z "$values" ]; then
        source=unavailable
    fi
    if [ -z "$values" ]; then values=$(printf 'NA\tNA'); fi
    printf 'process\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$pid" "${ppid:-NA}" "$name" "$values" "$source" "$exe" "${started:-NA}"
done
