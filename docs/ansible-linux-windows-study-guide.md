# Study Guide: Multi-Subnet Ansible Automation (Linux SSH + Windows WinRM, RDP & OpenSSH)

This guide explains how every file in **ansible-my-projects** works, why Linux and Windows use different management protocols, and how Ansible + helper scripts work together across separate IP subnets.

---

## 1. Architecture Overview (Two Subnets, Right Protocol per OS)

```mermaid
flowchart LR
    Control["Ansible Control Node / Admin Laptop"] -->|TCP 22 SSH + Key Auth| Linux["Linux Subnet: 10.10.20.0/24\nlinux-web-01 (10.10.20.10)\nlinux-app-01 (10.10.20.11)\nlinux-db-01  (10.10.20.12)"]
    Control -->|TCP 5986 WinRM HTTPS\nAnsible Automation| Win["Windows Subnet: 10.20.30.0/24\nwin-app-01  (10.20.30.10)\nwin-ad-01   (10.20.30.11)\nwin-jump-01 (10.20.30.12)"]
    Control -->|TCP 3389 RDP GUI\nmstsc / xfreerdp| Win
    Control -->|TCP 22 OpenSSH\nPowerShell Shell| WinSSH["Windows OpenSSH Node\nwin-ssh-01 (10.20.30.20)"]
```

### Important Real-World Concept: Why Doesn't Ansible Connect Over RDP?
- **RDP (TCP 3389)** is a graphical desktop protocol for human operators (`mstsc.exe` on Windows, `xfreerdp` on Linux). Ansible is agentless and executes Python modules on Linux or PowerShell modules on Windows — it does **not** drive graphical desktops over RDP.
- Instead, **Ansible manages Windows over WinRM (TCP 5985/5986)** or **OpenSSH for Windows (TCP 22)**, and we use Ansible ([03-windows-enable-rdp-and-ssh.yml](../playbooks/03-windows-enable-rdp-and-ssh.yml)) to **enable and secure RDP + OpenSSH** on all Windows servers, while [connect.ps1](../scripts/connect.ps1) / [connect.sh](../scripts/connect.sh) give engineers one command to launch **SSH for Linux** and **RDP (or SSH) for Windows**.

---

## 2. How the Scripts Were Built (Step-by-Step)

### Step 1: Separate IP Subnets in `inventory/hosts.yml`
In [inventory/hosts.yml](../inventory/hosts.yml), hosts are organized into logical groups matching their network subnets:
- `linux_servers` (`10.10.20.0/24`): `10.10.20.10` – `.12`
- `windows_servers` (`10.20.30.0/24`): `10.20.30.10` – `.12`
- `windows_ssh_servers` (`10.20.30.0/24`): `10.20.30.20`

### Step 2: Protocol Separation via `group_vars/`
Instead of repeating connection variables on every single host, Ansible automatically loads files from `group_vars/<group_name>.yml`:
- [group_vars/linux_servers.yml](../group_vars/linux_servers.yml): Sets `ansible_connection: ssh`, port `22`, SSH private key, and `ansible_become: true` (`sudo`).
- [group_vars/windows_servers.yml](../group_vars/windows_servers.yml): Sets `ansible_connection: winrm`, port `5986` (HTTPS), NTLM transport, and reads `WIN_ANSIBLE_PASSWORD` from an environment variable (never hardcoding real passwords in Git!).
- [group_vars/windows_ssh_servers.yml](../group_vars/windows_ssh_servers.yml): Demonstrates modern **SSH to Windows** (`ansible_connection: ssh` + `ansible_shell_type: powershell`).

### Step 3: Four Purpose-Built Playbooks (`playbooks/`)
1. **[01-test-connectivity.yml](../playbooks/01-test-connectivity.yml)**:
   - Runs `ansible.builtin.ping` on `linux_servers` and `ansible.windows.win_ping` on `windows_servers` & `windows_ssh_servers` (note: `win_ping` is a WinRM/PowerShell module, not ICMP ping!).
2. **[02-linux-ssh-hardening-and-setup.yml](../playbooks/02-linux-ssh-hardening-and-setup.yml)**:
   - Installs `openssh-server`, enforces `PermitRootLogin no` and `PasswordAuthentication no` with `sshd -t -f %s` validation before restarting `sshd` (preventing lockouts from syntax typos!), opens port `22` in UFW/firewalld, and sets `/etc/motd`.
3. **[03-windows-enable-rdp-and-ssh.yml](../playbooks/03-windows-enable-rdp-and-ssh.yml)**:
   - Sets registry key `fDenyTSConnections = 0` to enable RDP and `UserAuthentication = 1` for **Network Level Authentication (NLA)**.
   - Adds Windows Firewall rules for TCP `3389` (RDP) and TCP `22` (OpenSSH).
   - Uses `Get-WindowsCapability` / `Add-WindowsCapability` to idempotently install **OpenSSH Server** on Windows and starts `sshd`.
4. **[04-cross-subnet-audit.yml](../playbooks/04-cross-subnet-audit.yml)**:
   - Runs `ansible.builtin.wait_for` locally against every host's IP and port (`22`, `3389`, `5986`) to produce a quick reachability matrix before running changes.

### Step 4: Interactive SSH & RDP Connection Scripts (`scripts/`)
- **[scripts/connect.ps1](../scripts/connect.ps1)**: PowerShell script for Windows engineers. Supports `-CheckPorts` (`Test-NetConnection`), direct CLI flags (`-TargetHost win-app-01 -Mode rdp`), or an interactive menu that launches `ssh` for Linux or `mstsc.exe /v:<IP>` for Windows RDP.
- **[scripts/connect.sh](../scripts/connect.sh)**: Bash equivalent for Linux/macOS control nodes using `ssh` and `xfreerdp` / `rdesktop`.

---

## 3. Securing Windows Credentials with Ansible Vault

In production, never store `ansible_password` in plaintext. Encrypt it with **Ansible Vault**:

```bash
# Encrypt a single password string to paste into group_vars/windows_servers.yml
ansible-vault encrypt_string 'MyStrongWindowsPassword!' --name 'ansible_password'

# Run playbooks prompting for the vault password
ansible-playbook playbooks/01-test-connectivity.yml --ask-vault-pass
```

---

## 4. Self-Check & Interview Questions

1. **Why do we use `ansible.windows.win_ping` for Windows instead of `ansible.builtin.ping`?**
   <details><summary>Answer</summary>`ansible.builtin.ping` expects Python on a POSIX target over SSH. `ansible.windows.win_ping` is a PowerShell-based module designed for Windows targets over WinRM or Windows OpenSSH.</details>

2. **How does Ansible know to use SSH for `10.10.20.0/24` and WinRM for `10.20.30.0/24` in the same playbook run?**
   <details><summary>Answer</summary>Hosts are grouped in `inventory/hosts.yml` (`linux_servers` vs `windows_servers`), and `group_vars/linux_servers.yml` sets `ansible_connection: ssh` while `group_vars/windows_servers.yml` sets `ansible_connection: winrm`.</details>

3. **Why does `02-linux-ssh-hardening-and-setup.yml` include `validate: "sshd -t -f %s"` on `lineinfile`?**
   <details><summary>Answer</summary>It validates the temporary `sshd_config` syntax before replacing the live file, preventing an invalid SSH configuration from locking out remote administration.</details>

4. **What does `UserAuthentication = 1` do on Windows RDP?**
   <details><summary>Answer</summary>It enables Network Level Authentication (NLA), requiring users to authenticate before a full Windows graphical login session is created, reducing exposure to pre-auth RDP attacks and resource exhaustion.</details>
