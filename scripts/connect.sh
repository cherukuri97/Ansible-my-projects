#!/usr/bin/env bash
# Interactive & CLI connection helper for:
#   - Linux servers in 10.10.20.0/24 via SSH (TCP 22)
#   - Windows servers in 10.20.30.0/24 via RDP (TCP 3389 via xfreerdp) or OpenSSH (TCP 22)

set -euo pipefail

LINUX_USER="${LINUX_USER:-ansible_svc}"
WIN_USER="${WIN_USER:-Administrator}"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519}"

HOSTS=(
  "linux-web-01|10.10.20.10|Linux|10.10.20.0/24|ssh"
  "linux-app-01|10.10.20.11|Linux|10.10.20.0/24|ssh"
  "linux-db-01|10.10.20.12|Linux|10.10.20.0/24|ssh"
  "win-app-01|10.20.30.10|Windows|10.20.30.0/24|rdp"
  "win-ad-01|10.20.30.11|Windows|10.20.30.0/24|rdp"
  "win-jump-01|10.20.30.12|Windows|10.20.30.0/24|rdp"
  "win-ssh-01|10.20.30.20|Windows|10.20.30.0/24|ssh"
)

connect_host() {
  local name="$1" ip="$2" os="$3" mode="$4"
  if [[ "$mode" == "rdp" ]]; then
    if [[ "$os" != "Windows" ]]; then
      echo "Error: $name is a Linux server; use SSH." >&2
      exit 1
    fi
    if command -v xfreerdp >/dev/null 2>&1; then
      echo "Launching xfreerdp -> $WIN_USER@$ip ($name)..."
      exec xfreerdp /v:"$ip" /u:"$WIN_USER" /cert:ignore
    elif command -v rdesktop >/dev/null 2>&1; then
      echo "Launching rdesktop -> $WIN_USER@$ip ($name)..."
      exec rdesktop -u "$WIN_USER" "$ip"
    else
      echo "No Linux RDP client found (install freerdp2-x11 or rdesktop). Target: $ip:3389" >&2
      exit 1
    fi
  else
    local user="$LINUX_USER"
    [[ "$os" == "Windows" ]] && user="$WIN_USER"
    echo "Launching SSH -> $user@$ip ($name)..."
    if [[ -f "$SSH_KEY" ]]; then
      exec ssh -i "$SSH_KEY" "$user@$ip"
    else
      exec ssh "$user@$ip"
    fi
  fi
}

echo "=== Multi-Subnet Server Connection Helper ==="
for i in "${!HOSTS[@]}"; do
  IFS='|' read -r name ip os subnet def_mode <<< "${HOSTS[$i]}"
  printf "[%d] %-14s IP: %-13s OS: %-8s Subnet: %-14s Default: %s\n" \
    "$((i+1))" "$name" "$ip" "$os" "$subnet" "${def_mode^^}"
done

read -rp "Select server number (1-${#HOSTS[@]}): " choice
idx=$((choice - 1))
if (( idx < 0 || idx >= ${#HOSTS[@]} )); then
  echo "Invalid selection." >&2
  exit 1
fi

IFS='|' read -r name ip os subnet def_mode <<< "${HOSTS[$idx]}"
read -rp "Mode [Enter for $def_mode, or type ssh/rdp]: " override
mode="${override:-$def_mode}"
connect_host "$name" "$ip" "$os" "$mode"
