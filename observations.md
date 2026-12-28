# Observations

**Question:** What did you observe when the system was under load, and what would you do differently if this were a real production server?

## Summary

Under load the system behaved in a predictable way because every resource had a limit. The 256M tmpfs cap protected the machine from running out of RAM, and the writes failed at the cap instead of crashing anything. I did not see the kernel kill any process. The biggest surprise was not the load itself but the small problems around it: a permissions error in `stress-ng`, no systemd in WSL, and variables disappearing in a new terminal.

## What I observed

| Test | What I saw |
|---|---|
| **Disk** (fill the 256M tmpfs) | [Write the exact error you saw when the cap was reached, and the `df -h` result, for example Use% and size] |
| **CPU** (`stress-ng --cpu 2`) | [What `top` showed: CPU usage of the stress-ng workers, and whether the machine felt slower] |
| **Memory** (`stress-ng --vm 1 --vm-bytes 200M`) | [`free -h` used memory before, during and after: ___ → ___ → ___] |
| **Combined** (`--all`) | [Did anything behave differently when all three ran together?] |
| **OOM check** (`dmesg \| grep -i oom`) | The output was empty. That is a valid result: the kernel's Out-Of-Memory killer did not have to kill any process. |

## Problems I debugged

- **`stress-ng` aborted with "temp-path '.' must be readable and writeable".** The service account could not write to my home directory, which was the current directory. I fixed it by passing `--temp-path /tmp`. The lesson: a service account only has the permissions you give it, so test as that account, not as yourself.
- **`systemctl` did not work.** WSL was not running systemd, so I used `service cron start` and `service ssh start`. These services also stop when WSL restarts, so they have to be started again.
- **`crontab -l` showed nothing.** I was looking at my own user's crontab. The jobs belong to the service account, so the right command is `sudo crontab -l -u "$SVC_NAME"`.
- **`$SVC_NAME` was empty in a new terminal.** `export` only lasts for one session.

## What I would do differently on a real production server

1. **Limit resources per service.** Use cgroups or systemd limits (`MemoryMax`, `CPUQuota`) so one service cannot starve the rest of the machine, instead of relying on manual stress tests.
2. **Alert before the disk is full.** A warning at 70-80% disk usage is far better than discovering 100%. Monitoring should send an alert to a person, not only write to a log file.
3. **Centralize logs and metrics.** A local `monitor.log` is hard to use during an incident. I would ship logs and metrics to a central system such as CloudWatch or Prometheus with Grafana.
4. **Never stress-test production.** I would run these tests in a staging environment that mimics production, and only after agreeing on a time window.
5. **Size tmpfs relative to RAM and swap.** The 256M cap was safe here. On a real server I would check how much memory the service really needs first.
6. **Treat SSH changes carefully.** Open the new port in the firewall first, test it from a second session, and only then close the old one. I would also keep console access or a second admin account, because `AllowUsers` refuses everyone else.
7. **Test the failure path too.** Idempotent scripts are only useful if they have been run twice and after a partial failure, so I would include those runs in a checklist.

## Conclusion

The point of the lab was to see how a system breaks before it breaks in production. Limits (tmpfs size cap, log rotation), automation (cron monitoring and cleanup) and a clean teardown in reverse order are what make a system predictable under pressure.