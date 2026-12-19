# Ansible Multi-Subnet Automation (Linux SSH + Windows WinRM / RDP / OpenSSH)

A production-structured **Ansible** repository demonstrating cross-platform automation and interactive remote access across **separate IP subnets**:

- **Linux Subnet (`10.10.20.0/24`)**: Managed via **SSH (TCP 22)** with key-based authentication and `sudo`.
- **Windows Subnet (`10.20.30.0/24`)**: Managed via **WinRM HTTPS (TCP 5986)** or **OpenSSH for Windows (TCP 22)**, configured by Ansible to allow **RDP (TCP 3389 + NLA)** and **SSH**.

---

## Repository Structure

| Path | Purpose |
| --- | --- |
| [ansible.cfg](./ansible.cfg) | Default inventory, YAML output callback, SSH pipelining, and fork settings |
| [requirements.yml](./requirements.yml) | Required Ansible Galaxy collections (`ansible.windows`, `community.windows`, `ansible.posix`, `community.general`) |
| [inventory/hosts.yml](./inventory/hosts.yml) | Multi-subnet inventory (`linux_servers` in `10.10.20.0/24`, `windows_servers` & `windows_ssh_servers` in `10.20.30.0/24`) |
| [group_vars/](./group_vars) | Protocol & authentication settings separated cleanly by OS group (`ssh` vs `winrm` vs `windows_ssh`) |
| [playbooks/01-test-connectivity.yml](./playbooks/01-test-connectivity.yml) | Pings Linux (`ping`) and Windows (`win_ping`) across both IP ranges |
| [playbooks/02-linux-ssh-hardening-and-setup.yml](./playbooks/02-linux-ssh-hardening-and-setup.yml) | Hardens `sshd_config`, enforces key-only auth, configures UFW/firewalld, and sets MOTD |
| [playbooks/03-windows-enable-rdp-and-ssh.yml](./playbooks/03-windows-enable-rdp-and-ssh.yml) | Enables RDP (3389 + NLA + Firewall) and installs/starts Windows OpenSSH Server (22) |
| [playbooks/04-cross-subnet-audit.yml](./playbooks/04-cross-subnet-audit.yml) | Pre-flight TCP reachability checks across ports `22`, `3389`, and `5986` |
| [scripts/connect.ps1](./scripts/connect.ps1) | Windows PowerShell interactive & CLI launcher for SSH (Linux/Windows) and RDP (`mstsc`) |
| [scripts/connect.sh](./scripts/connect.sh) | Linux/macOS Bash interactive launcher for SSH and RDP (`xfreerdp` / `rdesktop`) |
| [docs/ansible-linux-windows-study-guide.md](./docs/ansible-linux-windows-study-guide.md) | Complete study guide explaining the design, protocols, and interview takeaways |

---

## Quick Start

### 1. Install Required Collections
```bash
ansible-galaxy collection install -r requirements.yml
```

### 2. Run Ansible Playbooks
```bash
# Supply Windows password securely via environment variable (or Ansible Vault)
export WIN_ANSIBLE_PASSWORD='YourStrongPassword!'

# Check port reachability across 10.10.20.0/24 and 10.20.30.0/24
ansible-playbook playbooks/04-cross-subnet-audit.yml

# Verify Ansible connectivity (Linux SSH + Windows WinRM/OpenSSH)
ansible-playbook playbooks/01-test-connectivity.yml

# Harden Linux SSH and enable Windows RDP + OpenSSH
ansible-playbook playbooks/02-linux-ssh-hardening-and-setup.yml
ansible-playbook playbooks/03-windows-enable-rdp-and-ssh.yml
```

### 3. Connect Interactively (SSH for Linux, RDP or SSH for Windows)

**From Windows PowerShell:**
```powershell
.\scripts\connect.ps1                         # Interactive menu
.\scripts\connect.ps1 -CheckPorts             # Test TCP 22 & 3389 across both subnets
.\scripts\connect.ps1 -TargetHost linux-web-01 -Mode ssh
.\scripts\connect.ps1 -TargetHost win-app-01 -Mode rdp
```

**From Linux / macOS / WSL:**
```bash
chmod +x scripts/connect.sh
./scripts/connect.sh
```
