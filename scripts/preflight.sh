#!/usr/bin/env bash
set -euo pipefail

# HopRelay workstation preflight (execution-plan step 1.1).
# Exits non-zero only on OS/architecture or capacity failures; missing tools are reported as risks.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-$(cd -- "$SCRIPT_DIR/.." && pwd)}"

RAM_MIN_BYTES=$((15 * 1024 * 1024 * 1024 / 2)) # 7.5 GiB
RAM_COMFORT_BYTES=$((8 * 1024 * 1024 * 1024))   # below 8 GiB = trimmed-host risk
CPU_MIN=4
DISK_MIN_KB=$((40 * 1024 * 1024))               # 40 GiB

fail=0
risk=0
wsl=false
wsl2=false

os_name="$(uname -s 2>/dev/null || echo unknown)"
arch="$(uname -m 2>/dev/null || echo unknown)"
kernel="$(uname -r 2>/dev/null || echo unknown)"

if [[ "$os_name" == "Linux" ]]; then
  os_ok=true
else
  os_ok=false
fi

if [[ -r /proc/version ]] && grep -qi 'microsoft' /proc/version; then
  wsl=true
  if grep -qiE 'WSL2|microsoft-standard' /proc/version; then
    wsl2=true
  fi
elif [[ -n "${WSL_DISTRO_NAME:-}" ]]; then
  wsl=true
fi

pretty_name="$(awk -F= '/^PRETTY_NAME=/ {gsub(/"/, "", $2); print $2; exit}' /etc/os-release 2>/dev/null || true)"
if [[ "$wsl" == true ]]; then
  runtime_label="WSL2 ${WSL_DISTRO_NAME:-unknown} (${pretty_name:-unknown}; ${arch}; kernel ${kernel})"
elif [[ "$os_ok" == true ]]; then
  runtime_label="Linux (${pretty_name:-unknown}; ${arch}; kernel ${kernel})"
else
  runtime_label="${os_name} (${arch}; kernel ${kernel})"
fi
echo "Runtime: $runtime_label"

if [[ "$os_ok" != true ]]; then
  echo "FAIL: supported OS is Linux/WSL2 (detected: $os_name)"
  fail=1
elif [[ "$arch" != "x86_64" ]]; then
  echo "FAIL: architecture must be x86_64 (detected: $arch)"
  fail=1
elif [[ "$wsl" == true && "$wsl2" != true ]]; then
  echo "FAIL: WSL2 is required (WSL1 or unknown WSL version detected)"
  fail=1
else
  echo "PASS: OS/architecture ($os_name $arch; WSL2=$wsl2)"
fi

# On WSL2 the VM receives a configurable subset of host RAM. Capacity is checked against
# Windows host physical RAM so the 8 GiB host profile is assessed consistently; the WSL2
# VM allocation is reported separately for .wslconfig planning.
mem_total_kb="$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null || true)"
mem_total_kb="${mem_total_kb:-0}"
wsl_ram_bytes=$((mem_total_kb * 1024))
ram_bytes="$wsl_ram_bytes"
ram_source="Linux /proc/meminfo MemTotal"

if [[ "$wsl" == true ]]; then
  if command -v powershell.exe >/dev/null 2>&1; then
    host_ram_raw="$(powershell.exe -NoProfile -NonInteractive -Command '[Console]::WriteLine((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory)' 2>/dev/null || true)"
    host_ram="${host_ram_raw//$'\r'/}"
    host_ram="${host_ram//$'\n'/}"
    host_ram="${host_ram// /}"
    if [[ "$host_ram" =~ ^[0-9]+$ ]] && [[ "$host_ram" -gt 0 ]]; then
      ram_bytes="$host_ram"
      ram_source="Windows host physical RAM"
    else
      echo "WARN: could not query Windows host RAM; using WSL2 MemTotal"
      risk=1
    fi
  else
    echo "WARN: powershell.exe unavailable; using WSL2 MemTotal"
    risk=1
  fi
fi

ram_gib="$(awk -v b="$ram_bytes" 'BEGIN { printf "%.2f", b / 1073741824 }')"
ram_min_gib="$(awk -v b="$RAM_MIN_BYTES" 'BEGIN { printf "%.1f", b / 1073741824 }')"
if [[ "$ram_bytes" -ge "$RAM_MIN_BYTES" ]]; then
  echo "PASS: RAM ${ram_gib} GiB ($ram_source; threshold >= ${ram_min_gib} GiB)"
else
  echo "FAIL: RAM ${ram_gib} GiB ($ram_source; threshold >= ${ram_min_gib} GiB)"
  fail=1
fi

if [[ "$wsl" == true ]]; then
  wsl_ram_gib="$(awk -v b="$wsl_ram_bytes" 'BEGIN { printf "%.2f", b / 1073741824 }')"
  echo "INFO: WSL2 VM MemTotal ${wsl_ram_gib} GiB (configurable subset; see .wslconfig recommendation)"
  if [[ "$wsl_ram_bytes" -lt "$RAM_MIN_BYTES" ]]; then
    risk=1
  fi
fi
if [[ "$ram_bytes" -lt "$RAM_COMFORT_BYTES" ]]; then
  risk=1
fi

cpus="$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 0)"
cpus="${cpus:-0}"
if [[ "$cpus" =~ ^[0-9]+$ ]] && [[ "$cpus" -ge "$CPU_MIN" ]]; then
  echo "PASS: logical CPUs ${cpus} (threshold >= ${CPU_MIN})"
else
  echo "FAIL: logical CPUs ${cpus:-unknown} (threshold >= ${CPU_MIN})"
  fail=1
fi

disk_kb="$(df -Pk "$REPO_ROOT" 2>/dev/null | awk 'NR==2 {print $4}' || true)"
disk_kb="${disk_kb:-0}"
disk_gib="$(awk -v k="$disk_kb" 'BEGIN { printf "%.2f", k / 1048576 }')"
if [[ "$disk_kb" =~ ^[0-9]+$ ]] && [[ "$disk_kb" -ge "$DISK_MIN_KB" ]]; then
  echo "PASS: free disk ${disk_gib} GiB on repo volume (threshold >= 40 GiB)"
else
  echo "FAIL: free disk ${disk_gib} GiB on repo volume (threshold >= 40 GiB)"
  fail=1
fi

tools=(bash git curl docker make kind kubectl k6 uv python3.12)
installed=()
missing=()
for tool in "${tools[@]}"; do
  if command -v "$tool" >/dev/null 2>&1; then
    installed+=("$tool")
  else
    missing+=("$tool")
  fi
done
echo "Tools installed: ${installed[*]:-none}"
echo "Tools missing: ${missing[*]:-none}"
if ((${#missing[@]} > 0)); then
  risk=1
fi

if command -v docker >/dev/null 2>&1; then
  if docker compose version >/dev/null 2>&1; then
    echo "INFO: Docker Compose plugin is available"
  else
    echo "WARN: Docker Compose plugin missing or not runnable"
    risk=1
  fi
fi

if [[ "$wsl" == true ]]; then
  echo "WSL2 config recommendation (%UserProfile%\\.wslconfig, user-applied): memory=6GB, processors=8, swap=4GB"
fi

if ((fail > 0)); then
  echo "Decision: FAIL"
  exit 1
fi
if ((risk > 0)); then
  echo "Decision: PASS WITH RISKS"
else
  echo "Decision: PASS"
fi
