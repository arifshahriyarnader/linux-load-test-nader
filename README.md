# Linux Load Test: The Case of the New Service

A hands-on Linux lab where I played a junior DevOps engineer who has to build a test environment for a new internal service, push it until it breaks, secure it, make it monitor itself, and then tear everything down without leaving a trace.

- **Environment:** Ubuntu 22.04 on WSL2
- **Service account:** `bgdsvc_nader`
- **Language:** Bash

## What this lab covers

| Part | Task | Script / evidence |
|---|---|---|
| 1 | Create a non-login service account (idempotent) | `scripts/01_create_user.sh` |
| 2 | RAM-backed scratch space with a hard 256M cap | `scripts/02_setup_tmpfs.sh` |
| 3 | Stress CPU, memory and disk, separately and combined | `scripts/03_stress_and_populate.sh` |
| 4 | SSH access with keys instead of passwords | commands run in the terminal |
| 5 | SSH hardening (custom port, no root login, no passwords, `AllowUsers`) | `/etc/ssh/sshd_config` |
| 6 | Cron jobs for monitoring and nightly cleanup | `scripts/bgdsvc_nader_monitor.sh`, `scripts/bgdsvc_nader_cleanup_old_files.sh` |
| 7 | Log rotation so logs never fill the disk | `/etc/logrotate.d/bgdsvc_nader` |
| 8 | Reverse-order cleanup (idempotent, verified clean) | `scripts/04_cleanup.sh` |

## Repository structure

```
linux-load-test-nader/
├── README.md
├── observations.md
├── scripts/
│   ├── 01_create_user.sh
│   ├── 02_setup_tmpfs.sh
│   ├── 03_stress_and_populate.sh
│   ├── 04_cleanup.sh
│   ├── bgdsvc_nader_monitor.sh
│   └── bgdsvc_nader_cleanup_old_files.sh
└── screenshots/
```

## How to run

```bash
export SVC_NAME=bgdsvc_nader

./scripts/01_create_user.sh
./scripts/02_setup_tmpfs.sh
./scripts/03_stress_and_populate.sh --disk    # or --cpu, --mem, --all
./scripts/04_cleanup.sh                       # run last, removes everything
```

`SVC_NAME` only lives in the current terminal session, so export it again whenever you open a new one.

## Design decisions

- **Idempotent scripts.** Running `01`, `02` or `04` twice does not fail. Each script checks the current state first (user exists, tmpfs already mounted, resource already removed).
- **`size=256M` on tmpfs.** Without a cap, tmpfs can grow until it consumes all RAM and takes down the whole machine.
- **Service account with `nologin`.** It can own files and run processes, but nobody can log in as it directly.
- **Cleanup in reverse build order.** Processes are killed first, then automation is removed, then the mount, then the logs, and finally the user. A user cannot be deleted while it owns running processes, and a filesystem cannot be unmounted while it is in use.

## Results

### 1. Service account
![svc name](screenshots/00_svc_name.png)
![id created](screenshots/01_id_created.png)

### 2. tmpfs before and after filling it
![df before](screenshots/02_df_before.png)
![df after](screenshots/02_df_after.png)

When the disk test reached the 256M cap: [one line, what the write error looked like]

### 3. Memory during the combined stress test
![free before](screenshots/03_free_before.png)
![free during](screenshots/03_free_during.png)
![free after](screenshots/03_free_after.png)

The OOM check (`dmesg | grep -i oom`) returned no output, which means the kernel never had to kill a process.

![dmesg oom](screenshots/03_dmesg_oom.png)

### 4. SSH key-based access on the hardened port
![ssh success](screenshots/04_ssh_success.png)

### 5. Scheduled jobs
![crontab](screenshots/05_crontab_l.png)

### 6. Cleanup verification
![cleanup verify](screenshots/06_cleanup_verify.png)

Full notes are in [observations.md](observations.md).

## Problems I hit and how I fixed them

| Problem | Cause | Fix |
|---|---|---|
| `stress-ng` aborted with `temp-path '.' must be readable and writeable` | The service account could not write to my home directory, which was the current directory | Added `--temp-path /tmp` to the `stress-ng` commands |
| `systemctl` failed with "System has not been booted with systemd" | WSL had no systemd running | Used `sudo service cron start` and `sudo service ssh start` instead |
| `crontab -l` showed no jobs | I was checking my own user's crontab, not the service account's | Used `sudo crontab -l -u "$SVC_NAME"` |
| Variable was empty in a new terminal | `export` only lasts for one session | Re-exported `SVC_NAME` in each new terminal |

## Security notes

- The SSH private key is never committed. `.gitignore` contains `*_key`.
- Only the `bgdsvc_nader` account may log in over SSH after hardening (`AllowUsers`). On a remote server this would lock out other users, so confirm you have another way in before restarting `sshd`.
- Config files such as `sshd_config`, the logrotate rule and crontab entries contain the literal account name, because `$SVC_NAME` is not expanded inside them.

## What I would do differently on a real production server

See [observations.md](observations.md). In short: set memory and disk limits per service, alert on disk usage before it reaches 100%, ship logs to a central system, and test the failure path as well as the happy path.