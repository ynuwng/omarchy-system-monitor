#!/bin/bash
# Prints one tab-separated reading per line for the bar widget. A sensor that
# can't be read is skipped, never fatal, so the readings after it still arrive.

# Prints a sysfs value, or fails quietly when it can't be read or isn't a number.
read_num() {
  local v
  v=$(cat "$1" 2>/dev/null) || return 1
  [[ $v =~ ^-?[0-9]+$ ]] || return 1
  echo "$v"
}

# CPU: idle (idle + iowait) and total jiffies. Only user..steal ($2-$9): the
# kernel already counts guest and guest_nice inside user and nice.
awk 'NR==1 { t=0; for (i=2; i<=9 && i<=NF; i++) t+=$i; printf "cpu\t%s\t%s\n", $5+$6, t; exit }' /proc/stat

# Memory, in GiB.
awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{ if (t>0) printf "mem\t%.0f\t%.1f\t%.0f\n", (t-a)/t*100, (t-a)/1048576, t/1048576 }' /proc/meminfo

for h in /sys/class/hwmon/hwmon*; do
  name=$(cat "$h/name" 2>/dev/null || cat "$h/device/name" 2>/dev/null)
  case "$name" in
    coretemp|k10temp|zenpower)
      # Tdie is the real die temperature; Tctl can carry a 10-27 °C offset on
      # some Ryzens. Intel calls its whole-chip sensor "Package".
      f=""
      for want in Tdie Tctl Package; do
        f=$(grep -l "^$want" "$h"/temp*_label 2>/dev/null | head -1)
        [ -n "$f" ] && break
      done
      f=${f:+${f%_label}_input}
      [ -r "$f" ] || f="$h/temp1_input"
      v=$(read_num "$f") && echo -e "cputemp\t$(( v / 1000 ))"
      ;;
    amdgpu|nouveau|radeon)
      # Reading a suspended discrete GPU's sensors wakes it up, so leave it
      # asleep: no GPU temperature or fan while it is idle.
      status=$(cat "$h/device/power/runtime_status" 2>/dev/null || echo active)
      [ "$status" = active ] || continue
      v=$(read_num "$h/temp1_input") && echo -e "gputemp\t$(( v / 1000 ))"
      ;;
  esac
  for d in "$h" "$h/device"; do
    for f in "$d"/fan*_input; do
      [ -r "$f" ] || continue
      rpm=$(read_num "$f") || continue
      max=$(read_num "${f%_input}_max") || max=0
      echo -e "fan\t$name\t$rpm\t$max"
    done
  done
done

# Total bytes received / sent on physical interfaces (skips loopback, VPN and container bridges,
# whose traffic is already counted on the real interface).
awk 'NR>2 {
  sub(/^ +/, ""); split($0, a, /[: ]+/); i = a[1]
  if (i ~ /^(lo|docker|veth|br-|virbr|tailscale|tun|tap|wg)/) next
  rx += a[2]; tx += a[10]
} END { printf "net\t%.0f\t%.0f\n", rx, tx }' /proc/net/dev
