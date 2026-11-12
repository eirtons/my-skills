---
name: orca-orcad-preseed
description: Fix Orca SSH hosts that stay disconnected after an Orca auto-update (or a newly added host that never connects) because uploading the new orcad bundle over the slow local link failed. Copies a complete orcad build server-to-server instead. Use when the user says "Orca 连不上 ssh 主机", "Orca 升级后远程主机断了", "orcad 预置", "preseed orcad". Do not use for adding a host to ~/.ssh/config (use ssh-add-host) or for network/key problems where plain ssh also fails.
---

Background: on reconnect, Orca uploads `~/.orca-remote/orcad-0.1.0+<hash>/` (~45MB, ~238 files) plus `~/.orca-remote/runtimes/node-<hash>/` to each SSH host. The local upload link is slow (15–30KB/s), so the transfer dies and the host stays disconnected. Servers download/talk to each other fast.

All remote commands use Windows ssh from WSL: `cd /mnt/c && ssh.exe -n -o BatchMode=yes <alias> '...'` (aliases in `C:\Users\luo\.ssh\config`). Filter out the `post-quantum` / `store now` / `pq.html` warning lines.

## 1. Diagnose (read-only)

1. `orca-ide host list --json` → which `kind: ssh` hosts have `connected: false`.
2. Plain ssh to each failing alias with `echo ok`. If this fails, stop: it is a network/key problem, not this skill.
3. Read the Orca SSH target list (copy the db first, it is live):
   ```bash
   rm -rf /tmp/orcadb && mkdir /tmp/orcadb && cp /mnt/c/Users/luo/AppData/Roaming/orca/profiles/local-default/profile-state.db* /tmp/orcadb/
   python3 -c "import sqlite3,json;c=sqlite3.connect('/tmp/orcadb/profile-state.db');print(json.dumps(json.loads(c.execute(\"select payload from profile_state_documents where domain='sshTargets'\").fetchone()[0]),indent=1))"
   ```
   `managedServerUpdateFailure.reason` = "The SSH connection closed before the transfer finished" confirms the diagnosis. A target without `orcadProvisioning` was never deployed.
4. On every host: `cat ~/.orca-remote/orcad-active.json; for d in ~/.orca-remote/orcad-*; do echo "$d $(find $d -type f | wc -l)"; done; ls ~/.orca-remote/runtimes`.
   - Target version = the `active` of a host whose `activeAppVersion` equals the local Orca version (`orca-ide --version`). Call that host SRC.
   - A target dir with far fewer files than SRC's = partial upload.
   - No SRC exists → stop and tell the user (needs a full upload or another approach).

Report findings, then confirm with AskUserQuestion before touching any server.

## 2. Preseed (after confirmation)

Use `webdeploy` as the relay host (it can reach the others). Let `V=orcad-0.1.0+<hash>`.

1. Package on SRC:
   `cd ~/.orca-remote && tar czf /tmp/orcad-preseed.tgz --owner=0 --group=0 $V && tar czf /tmp/orca-runtime.tgz --owner=0 --group=0 runtimes && sha256sum /tmp/orcad-preseed.tgz /tmp/orca-runtime.tgz`
2. Temporary key (servers have no mutual trust, Windows has no ssh-agent): on webdeploy run `ssh-keygen -q -t ed25519 -N "" -C orca-xfer-temp -f /tmp/orca-xfer` and read the pubkey; append it to `~/.ssh/authorized_keys` on SRC and every target.
3. On webdeploy, with `O="-i /tmp/orca-xfer -o BatchMode=yes -o StrictHostKeyChecking=accept-new"`: scp both tarballs from SRC to webdeploy `/tmp/`, verify sha256, then scp to each target (runtime tarball only to hosts without `runtimes/node-<hash>`). Use the target's IP (from `~/.ssh/config` HostName), not the alias.
4. Install on each target (webdeploy included if it is a target):
   ```bash
   mkdir -p ~/.orca-remote && chmod 700 ~/.orca-remote && cd ~/.orca-remote
   [ -d $V ] && mv $V /tmp/$V.partial.$(date +%s)
   tar xzf /tmp/orcad-preseed.tgz && chmod 700 $V
   [ -d runtimes ] || { tar xzf /tmp/orca-runtime.tgz && chmod 700 runtimes; }
   find $V -type f | wc -l; runtimes/node-*/bin/node --version
   ```
   File count must match SRC.
5. Cleanup, always, even if a step failed: on every host involved `rm -f /tmp/orcad-preseed.tgz /tmp/orca-runtime.tgz` and `sed -i '/orca-xfer-temp/d' ~/.ssh/authorized_keys`; on webdeploy also `rm -f /tmp/orca-xfer /tmp/orca-xfer.pub`. Verify `grep -c orca-xfer-temp ~/.ssh/authorized_keys` is 0 everywhere.

## 3. Hand off

Tell the user to disconnect and reconnect each host in the Orca UI (there is no CLI command for SSH connect), then re-check with `orca-ide host list --json`. The `wsl` host (localhost:2222) uploads fast, so leave it to Orca.

## Safety

- Never touch the running orcad version, `orcad-active.json`, or `orcad-state-snapshots`; only add the new version dir (partial dirs are moved to /tmp, not deleted).
- The temp key must not outlive the task. Never print private keys.
- webdeploy is resource-constrained (3.6G RAM); do not run anything heavy there beyond tar/scp.
