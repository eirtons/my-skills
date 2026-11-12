---
name: ssh-add-host
description: Add a new SSH host to ~/.ssh/config and test the connection (direct first, falling back to the webdeploy jump host), then hand off to SSHYard import. Use when the user says "添加ssh主机", "加个服务器", "add ssh host", or gives a new server IP to connect to. Do not use for editing sshd on the server, port forwarding, or general SSH troubleshooting of existing hosts.
---

## Inputs

Need: **IP**, **别名**, **User** (default `root`), **登录方式** (密钥 `~/.ssh/id_ed25519` or 密码). Port defaults to 22. If any is missing, ask all missing items in ONE AskUserQuestion call. Never ask for or store the password itself.

## Steps

1. Read `~/.ssh/config`. If the alias or IP already exists, stop and ask whether to update it instead.
2. Back up: `cp ~/.ssh/config ~/.ssh/config.bak-$(date +%F-%H%M%S)`.
3. Probe the network before writing (8s timeout):
   `timeout 8 bash -c "</dev/tcp/<IP>/<port>" && echo OPEN || echo TIMEOUT`
   - OPEN → direct.
   - TIMEOUT → try via jump host: `ssh -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -J root@webdeploy <user>@<IP> true`. A `Permission denied` here still means the network path works → use `ProxyJump root@webdeploy`.
   - Both fail → still append the block if the user wants, but report it as unreachable and list likely causes (security group / sshd port / server firewall).
4. Append to the END of `~/.ssh/config` (ensure a blank line before it):
   ```
   Host <alias>
       HostName <IP>
       User <user>
       IdentityFile ~/.ssh/id_ed25519   # key login only; omit for password login
       Port <port>                      # only if not 22
       ProxyJump root@webdeploy         # only if direct timed out
   ```
5. Test: `ssh -o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=accept-new <alias> 'hostname; whoami'`. Filter out the `** WARNING: ... post-quantum` lines.
   - Key login: success = hostname printed. `Permission denied (publickey...)` → public key not on server; give the user the 3-line command below.
   - Password login: `Permission denied (...password...)` is the expected result and means reachable. Tell the user to run `ssh <alias>` themselves to enter the password.
6. Report the final block, the test result, and remind: import into SSHYard via「从 ~/.ssh/config 导入…」(冲突选「跳过」; for an updated existing host choose「覆盖」). SSHYard imports once and does not live-sync.

## Putting the public key on the server (key login)

Run on the server (cloud console VNC/OrcaTerm), with the content of local `~/.ssh/id_ed25519.pub`:
```bash
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo '<pubkey>' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
```
Or, if password login is enabled, from local: `cat ~/.ssh/id_ed25519.pub | ssh <alias> 'mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys'` (user runs it — it prompts for the password).

## Safety

- Only append; never rewrite or reorder existing Host blocks. Do not touch `known_hosts` beyond `accept-new` on first connect.
- Never print private key contents or ask for passwords.
