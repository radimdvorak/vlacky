# Linux server (VPS) development

How to prepare a rented Ubuntu 24.04 x86_64 server (for example a
small VPS with a handful of vCPUs, about 12 GB RAM and a 100 GB disk)
so Vlacky development can run there headlessly through Relay, while
the developer PC stays the place for looking at the game and for
anything attached to a tablet. The setup script is
`tools/server-setup.sh` in this repository; this document is the
order of steps around it and the rules that go with it. The general
Linux/WSL setup (Godot, doctor, test runners) is in
[linux-wsl.md](linux-wsl.md).

Why bother: one server core is much slower than a developer PC core
(measured here at roughly 3–4× slower for the Godot test suites), so
wall-clock limits that are generous on the PC would fail on the
server although nothing is broken. The Python tools therefore accept
a timeout scale — `VLACKY_TIMEOUT_SCALE` or `--timeout-scale N`
(a finite number from 1 to 10, the option wins) — which multiplies
the *default* per-suite limits, the import limit, the default limits
of the simulation/probe/capture commands and the Android build guard
(the Godot export, hence Gradle). An explicit `--timeout-seconds`
stays absolute. Limits measured on a phone, lock ages, grace periods
and performance thresholds are never scaled. See
[linux-wsl.md](linux-wsl.md#stage-b-shared-python-test-runner-implemented-opt-in)
for the details. On the server the scale is set once in the
environment file (default 4) so agents inherit it.

## Safety shape

- Two accounts, kept apart on purpose. The agents' user (default
  `vlacky`) is unprivileged: locked password, no sudo membership at
  all, everything in its home directory. A separate admin account
  (`--admin`, default the invoking sudo user) keeps key login and
  sudo, so administration survives lockdown: root login is disabled
  and nobody is ever left with only the rescue console. The script
  puts the admin in the `sudo` group but never creates a passwordless
  sudo rule; where the provider image already ships one for its
  default user, that stays the image's own arrangement (see step 2).
  SSH login is restricted to exactly these two accounts.
- `lock-ssh` is a separate, deliberately late step. It refuses to run
  unless Tailscale is up and its status (with node-key expiry) can be
  read fail-closed (an expiry refuses too, unless you pass the
  explicit `--allow-key-expiry`), this very SSH session provably
  arrives over a Tailscale address (100.64.0.0/10 or
  fd7a:115c:a1e0::/48; proven from the sshd process tree and its
  socket, never from a variable alone — `sudo` strips
  `SSH_CONNECTION`), the admin exists, can authenticate *full* sudo
  (a passwordless full rule, or a usable password — group membership
  alone or a restricted rule is not enough) and has a key, and both
  users have a usable plain SSH key. It then disables password and
  root login and sets `AllowUsers <admin> <user>` through
  `/etc/ssh/sshd_config.d/00-vlacky-lockdown.conf`, validates it with
  `sshd -t` **and** an effective-config proof (`sshd -T` plus
  per-connection `sshd -T -C` for root, admin and the agents' user;
  rolled back on any mismatch, before anything is reloaded),
  refuses when stored `ufw` rules already allow incoming traffic
  beyond `tailscale0` (listing them with their delete commands;
  nothing is deleted silently), reloads ssh, and enables `ufw` with
  incoming allowed on `tailscale0` only, IPv4 and IPv6 — success is
  printed only after the active firewall state is verified.
  Ubuntu 24.04 ssh is socket-activated; the script reloads
  `ssh.service` instead of restarting a daemon of its own.
- Undoing `lock-ssh` never needs the network, but there are two
  different situations and only one of them has a login shell.
  Least invasive first in both: disabling ufw alone (`ufw disable`,
  or `ENABLED=no` in `<mount>/etc/ufw/ufw.conf` from rescue mode)
  already restores key-only SSH for both accounts over the public
  IP — open the provider firewall if you had closed it. Remove the
  sshd drop-in (and `systemctl reload-or-restart ssh.service` on
  the running server) only if key login itself is broken. If you
  still have a root shell on the *running* server (provider web
  console with a working login, or the admin account with working
  sudo), that is case 1. If no login on the running server works —
  root's and possibly the admin's passwords are locked, so the KVM
  console offers no login at all — use the provider's *rescue
  mode*: it boots a different system with this server's disk
  attached. Mount the server's root partition, set `ENABLED=no`
  under the mount, unmount, reboot normally; that is case 2. The
  script prints both cases, and they are repeated in step 6. Keep
  the path you would actually use tested *before* you need it.
- Nothing secret belongs on the server (see the list below). The
  server builds debug/unsigned APKs only; releases stay in GitHub
  Actions (below).
- `--dry-run` prints what `system`, `tools` and `lock-ssh` would do
  and changes nothing. `--test-skip-effects` exists for throwaway
  test machines whose network namespace or kernel is shared (for
  example a WSL distro): it skips swap activation, the Tailscale
  install/service, firewall changes and the sshd reload, and says so
  out loud. Never use it on the real server.

## Order of steps

### 1. Provider side (your PC's browser)

- Create the server (Ubuntu 24.04 x86_64) and make sure you can log
  in (as the image's default user, or as root on a root image) with
  an SSH key. Keep that first session open until both Tailscale
  logins are proven (step 4).
- If the provider allows it, note where its firewall panel, its web
  (KVM) console and its rescue mode are, and which of them actually
  offers a login on this image; you may close the public SSH port
  in the panel after `lock-ssh` as defence in depth. The in-server
  `ufw` rules are the primary control. Knowing in advance whether
  undo case 1 or case 2 (step 6) is yours matters: on many images
  no console login survives lockdown, and rescue mode is the way
  back.

### 2. Bootstrap and `system` — two image tracks

The script itself comes from a clone — never pipe a remote script
into a shell for our own tools. Your public key must already log
you in on the image account (for example `ubuntu`, or `root` on a
root image); `system` merges its *plain* key into both new accounts
without overwriting keys added later, and it refuses option-prefixed
keys (a forced command such as OVH-style "Please login as the user
ubuntu" lines in `/root/.ssh/authorized_keys` do not count as a
login key — use the image user whose file holds the plain key).
Private keys never go on the server.

**Track A — image with a sudo user** (the usual OVH-style Ubuntu
image; the default user often already has passwordless sudo from
the image — the script neither creates nor removes that rule):

```bash
ssh ubuntu@<server-public-ip>
sudo apt-get update && sudo apt-get install -y --no-install-recommends git ca-certificates
git clone https://github.com/radimdvorak/vlacky.git ~/git/vlacky
cd ~/git/vlacky
sudo bash tools/server-setup.sh system --user vlacky --admin ubuntu
```

**Track B — root-only image** (for example Contabo). If the order form
takes no SSH key, the first login uses the root password. Add your key
before anything else, from the PC:

```powershell
ssh-keygen -t ed25519          # once; protect it with a passphrase
scp $HOME\.ssh\id_ed25519.pub root@<server-public-ip>:/root/new-key.pub
```

then on the server, and prove it from a new terminal with
`ssh -o PasswordAuthentication=no root@<server-public-ip>`:

```bash
install -d -m 700 ~/.ssh
cat ~/new-key.pub >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys && rm ~/new-key.pub
```

If the login banner says "System restart required", reboot now. Then:

```bash
ssh root@<server-public-ip>
apt-get update && apt-get install -y --no-install-recommends git ca-certificates
git clone https://github.com/radimdvorak/vlacky.git ~/git/vlacky
cd ~/git/vlacky
bash tools/server-setup.sh system --user vlacky --admin <admin-name>
passwd <admin-name>    # interactive: the script-created admin starts
                       # with a locked password; set one now so its
                       # sudo (group membership only, never a
                       # passwordless rule from this script) can be
                       # authenticated with a password afterwards
```

`--admin` defaults to the invoking `SUDO_USER` when run under `sudo`
(track A can omit it); on track B it is required and names the
account the script creates. In both tracks `system` installs the
packages the tools need (`git`, `python3`, `jq`, `xvfb`/`xauth`,
Mesa GL, `gh`, headless OpenJDK 17, `openssh-server`, `ufw`,
`unattended-upgrades`, `procps`/`iproute2`), creates the
unprivileged `vlacky` user (locked password, `/bin/bash`) and the
admin account (sudo group), merges the SSH key into both, creates
a swap file (`--swap-gb`, default 4; skipped when swap already
exists), enables unattended security upgrades, enables lingering
for the agents' user (so the systemd user service — and with it
Relay — runs from boot), and installs Tailscale from its official
signed apt repository. It does **not** run `tailscale up`.

### 3. Tailscale up, and disable node-key expiry

Connect the machine to your tailnet interactively (track A: prefix
with `sudo`; track B: in the root session):

```bash
tailscale up        # follow the printed sign-in link as you
```

Then, in the Tailscale admin console, open this server's machine
settings and **disable key expiry** for it — before `lock-ssh`.
Node keys expire by default. If this node's key expires after
lockdown, the node drops off your tailnet, and with SSH and Relay
only reachable over Tailscale both become unreachable. `lock-ssh`
fails closed here: it refuses when the status cannot be read or
shows an expiry (absent/null/zero time means expiry is disabled),
unless you pass `--allow-key-expiry`, which still warns loudly;
`check` reports a set expiry as a warning. Disabling expiry is a
console action only you can do, and it only helps *before* the
expiry moment. If the key has already expired, SSH over Tailscale
is gone too (`ufw` admits only `tailscale0`), and `tailscale up`
inside a rescue system or chroot is not a workable way back. What
restores access: a console login on the running server if there is
one — then `sudo tailscale up`, sign in to the same tailnet
account, disable expiry here, `sudo ufw enable`. Without any
console login: rescue mode case 2 with only `ENABLED=no` (step 6),
log in as the admin over the public IP, then the same `sudo
tailscale up` sequence. The sshd drop-in needs no change for key
expiry. Unattended upgrades cover security patches only; ordinary
package upgrades remain a manual, deliberate step.

### 4. Prove both logins over Tailscale (new terminals)

Before anything locks down, prove both paths you will depend on:

```bash
ssh <admin-name>@<server-tailscale-ip>   # key login (track A: ubuntu)
ssh vlacky@<server-tailscale-ip>         # key login, no password prompt
```

In the admin's new Tailscale session, also prove that sudo really
authenticates (a cached credential from the public-IP session does
not count — forget it first, then authenticate once):

```bash
ssh <admin-name>@<server-tailscale-ip>
sudo -k      # forget any cached sudo credential in this session
sudo -v      # must succeed: password prompt answered, or a
             # passwordless full rule really is in effect
```

On track B, if `sudo -v` fails with a locked password, the
`passwd <admin-name>` from step 2 was not completed — go back and
set the password; `lock-ssh` will (correctly) refuse until the
admin can authenticate full sudo one of these two ways.

Keep the original public-IP session open until **both** logins and
the sudo proof are done; it is your fallback if anything goes
wrong.

### 5. `tools` (as the vlacky user, no root)

Log in as `vlacky` over Tailscale. That account has no clone yet —
make its own, then run the step from it:

```bash
ssh vlacky@<server-tailscale-ip>
git clone https://github.com/radimdvorak/vlacky.git ~/git/vlacky
cd ~/git/vlacky
bash tools/server-setup.sh tools --android --accept-android-licenses
```

Without `--android` the step installs Node.js, Godot, templates,
the clone and the environment files only. With it, Google's SDK
licences are accepted for this user and `platform-tools`,
`platforms;android-36`, `build-tools;36.1.0` and `ndk;29.0.14206865`
are installed with the pinned command-line tools. Pins: Node and the
command-line tools are verified by SHA-256 against
nodejs.org/dl.google.com downloads, Godot and the export templates
by the SHA-512 pins shared with `.github/workflows/build.yml`.

This also writes the environment (`GODOT_CONSOLE`, `ANDROID_HOME`,
`JAVA_HOME`, `VLACKY_TIMEOUT_SCALE` — `--timeout-scale`, default 4)
in three places that between them cover every way a process can
start: `~/.config/vlacky/env.sh`, sourced from `~/.profile` (login
shells), `~/.config/environment.d/90-vlacky.conf` (read by the
systemd *user manager* at startup, so services it starts inherit
the values) and, immediately, `systemctl --user set-environment`
into the running user manager. The last two points matter: agents
are started by the Relay systemd user service, not by a login shell,
so a value that only existed in `.bashrc` would never reach them.
Verify the service path with a probe unit:

```bash
systemd-run --user --collect --wait --pipe --unit=vlacky-env-probe /usr/bin/env \
    | grep -E 'GODOT_CONSOLE|VLACKY_TIMEOUT_SCALE'
```

Every line must print. (A login-shell check is not a substitute.)

In this same shell, load the environment now, or reconnect — steps
7–9 below assume the values are already in the shell (the files
above only apply to *new* login shells and to services):

```bash
. ~/.config/vlacky/env.sh
```

### 6. `lock-ssh` (admin over Tailscale, via sudo)

Lock the server **before** signing in to any agent or GitHub: until
then SSH, on many images with the root password, is open to the whole
internet.

Run this from a **fresh OpenSSH shell of the admin account over the
Tailscale address** — not a console, not a detached tmux pane and
not `tailscale ssh` (the script proves the session from its sshd
process tree and socket; those prove nothing and fail closed).
`sudo` strips `SSH_CONNECTION`, which is exactly why the proof
walks the process tree instead of trusting that variable:

```bash
ssh <admin-name>@<server-tailscale-ip>
git clone https://github.com/radimdvorak/vlacky.git ~/git/vlacky   # if not present
cd ~/git/vlacky
sudo bash tools/server-setup.sh lock-ssh --user vlacky --admin <admin-name>
```

(Before lockdown, a root shell over Tailscale works too; the admin
path above is the one that keeps working afterwards.) The script
proves Tailscale is up and its key expiry is readable and disabled
(step 3; `--allow-key-expiry` overrides at your own risk), that
this session's client address is a Tailscale address, that the
admin exists, is neither root nor `vlacky`, can authenticate full
sudo (a passwordless full rule or a usable password — it prints
the exact `passwd <admin>` command when neither holds) and has a
key, and that `vlacky` has a key. It then refuses (changing
nothing) if stored `ufw` rules already allow incoming traffic
beyond `tailscale0`, listing them with the delete commands to
remove. Otherwise it writes the sshd drop-in (password and root
login off, `AllowUsers <admin> vlacky`), validates it with
`sshd -t` and with `sshd -T` / `sshd -T -C` for root, admin and
`vlacky` from this client address (rolled back before any reload
on mismatch), reloads ssh (socket-activated on Ubuntu 24.04),
enables `ufw` default-deny incoming with `tailscale0` allowed,
and prints success only after verifying the active firewall
state. It prints the undo steps (also below). Afterwards, in new
terminals:

```bash
ssh <admin-name>@<server-tailscale-ip>   # must still work, key only
ssh vlacky@<server-tailscale-ip>         # must still work, key only
ssh root@<server-tailscale-ip>           # must now be refused
```

Undo, case 1 — you still have a root shell on the *running* server
(provider web console with a working login, or the admin account
with working sudo): first only `ufw disable`. Key-only SSH for
both accounts then works over the public IP (open the provider
firewall if you had closed it). Test both key logins. Only if key
login itself is broken: remove
`/etc/ssh/sshd_config.d/00-vlacky-lockdown.conf`, then
`systemctl reload-or-restart ssh.service`, and test key login
again before closing the console.

Undo, case 2 — no login on the running server works (locked
passwords; the provider's KVM console shows a password prompt
nobody can answer): boot the provider's **rescue mode**, which
starts a different system with this server's disk attached. Mount
the server's root partition (the provider's rescue documentation
says how; call the mount point `MOUNT`), then first set only:

```bash
# in MOUNT/etc/ufw/ufw.conf set:  ENABLED=no
umount MOUNT
# reboot the server into its normal system
```

Then test key login over the public IP for both accounts before
doing anything else. Only if key login itself is broken: boot
rescue mode again, `rm -f
MOUNT/etc/ssh/sshd_config.d/00-vlacky-lockdown.conf`, unmount,
reboot normally, and test again.

If the Tailscale node key expired: SSH over Tailscale is gone too
(`ufw` admits only `tailscale0`), and `tailscale up` inside a
rescue system or chroot is not a workable instruction. Use a
console login on the running server if there is one; otherwise
case 2 with only `ENABLED=no`, log in as the admin over the public
IP, then `sudo tailscale up` (sign in to the same tailnet
account), disable key expiry in the console, and `sudo ufw
enable`. The sshd drop-in needs no change for key expiry.

### 7. Relay and agent CLIs (manual, need you)

These need your accounts, so they are manual steps, never scripted
here. Run them as `vlacky`. Download each installer, read it, then run
it.

**Agent CLIs first** (only those you use):

```bash
curl -fsSL https://claude.ai/install.sh -o /tmp/claude-install.sh
curl -fsSL https://dev.meta.ai/install.sh -o /tmp/muse-install.sh
less /tmp/claude-install.sh /tmp/muse-install.sh
bash /tmp/claude-install.sh
bash /tmp/muse-install.sh
npm install -g @openai/codex

claude auth login
codex login --device-auth
~/.local/bin/muse login
```

Open the printed links on your PC. Codes and pairing links belong only
in the terminal or the sign-in page, never in a chat with an agent.

**Relay** needs Node 22+ (installed above), git and Tailscale, and
installs a systemd user service; the service is why the environment.d
file in step 5 matters:

```bash
cd ~/git/vlacky
curl -fsSL https://relaycode.io/install.sh -o /tmp/relay-install.sh
less /tmp/relay-install.sh
sh /tmp/relay-install.sh       # accept the service and the project
. ~/.profile
relay pair                     # link for Relay on the PC: Settings > Computers
relay status
```

**Antigravity** is different: Relay ignores an `agy` installed by hand
(snap, `agy login`) and uses its own download and sign-in. Relay 0.34.0
offers neither for a remote computer ("Antigravity can't run on ...",
without an Install button), so put the program where Relay looks for
it. This does what Relay's own installer does, including the checksum:

```bash
(
set -euo pipefail
R=~/.relay/antigravity
S=$(mktemp -d); trap 'rm -rf "$S"' EXIT
curl -fsS -o "$S/m.json" https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json
V=$(jq -r .version "$S/m.json"); U=$(jq -r .url "$S/m.json"); H=$(jq -r .sha512 "$S/m.json")
[[ $V =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $U == https://storage.googleapis.com/antigravity-public/antigravity-cli/*.tar.gz ]]
curl -fS -o "$S/a.tar.gz" "$U"
echo "$H  $S/a.tar.gz" | sha512sum -c -
mkdir -p "$S/out" "$R"
tar -xzf "$S/a.tar.gz" -C "$S/out"
test -f "$S/out/antigravity"
rm -rf "$R/$V"; mv "$S/out" "$R/$V"; chmod 755 "$R/$V/antigravity"
jq -nc --arg v "$V" '{version:$v,via:"download",cmd:"antigravity",args:[],env:{}}' > "$R/current.json"
echo "DONE: Antigravity $V"
)
```

After `DONE`, sign in with the command Relay itself uses, then choose
**Check again** in the agent picker of a thread on the server:

```bash
AGY=~/.relay/antigravity/$(jq -r .version ~/.relay/antigravity/current.json)/antigravity
AGY_CLI_DISABLE_AUTO_UPDATE=true AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1 "$AGY" \
    acp --gemini-dir ~/.gemini --app-data-dir antigravity-acp --login
```

Drop this workaround once Relay can install it on a remote computer.

Credentials land in the user's profile on the server. Keeping the
server locked down is what protects them; never copy them into the
repository or a clone.

### 8. GitHub access from the server (`gh`)

Agents on the server need to push branches and open pull requests.
Use a fine-grained personal access token scoped to **this
repository only**, valid for 90 days, with Contents (read/write),
Pull requests (read/write), Actions (read) and Commit statuses (read).
Leave Workflows off, so agents on the server cannot change workflow
files. Then, as `vlacky`:

```bash
gh auth login --hostname github.com --git-protocol https   # paste the token
gh auth setup-git
gh auth status       # must show this repository's account
git config --global user.name "<name>"
git config --global user.email "<GitHub no-reply address>"
cd ~/git/vlacky && git push --dry-run origin HEAD:refs/heads/test/server-access
```

The `protect-main` ruleset accepts changes to `main` only through a
pull request, for everyone. It needs no approval, so the token can
technically still merge one: merging without the user's consent stays
forbidden by [AGENTS.md](../../AGENTS.md).

The token stays in `~/.config/gh` on the server. If the server is
ever decommissioned or compromised, revoke it (step: removal,
below). Never give the server your everyday broad token.

### 9. Verify as `vlacky`

After a reconnect the working directory is the home directory;
from the shell you sourced `env.sh` in (step 5) `cd
~/git/vlacky` also works. Use full paths so the sequence runs
verbatim from either shell:

```bash
bash ~/git/vlacky/tools/server-setup.sh check
python3 ~/git/vlacky/tools/vlacky.py doctor --android
python3 ~/git/vlacky/tools/vlacky.py test --profile Quick
python3 ~/git/vlacky/tools/vlacky.py build --platform android   # debug APK
```

`check` is read-only and exits non-zero when a required part is
missing (doctor failure, no Node 22+, no Godot, no clone, no JDK).
While Muse runs, `doctor` may warn about a dirty worktree with 5
entries (`.claude`, `.envrc`, `.gemini`, `.mcp.json`,
`.pre-commit-config.yaml`): its sandbox masks them temporarily, so
the warning is harmless. Anything else in `git status` is not.
On a slow core, `Quick` is the smoke test; `Full` is the first-month
measurement below, not a per-change gate.

### Reboots and security updates

Kernel security updates land only with a restart; unattended
upgrades never reboot this server by themselves. `check` reports a
pending restart as a warning, and the file itself tells the truth:

```bash
ls /var/run/reboot-required            # present = restart pending
# as the admin, from the admin's OWN clone (doctor runs as the
# agents' user under sudo; the admin's clone is the admin's code):
sudo bash ~/git/vlacky/tools/server-setup.sh check --user vlacky --admin <admin-name>
```

Restart at a quiet moment (no thread working on the server — agents
and Relay stop with the machine):

```bash
sudo systemctl reboot                  # as the admin account
```

Right after the first setup, do one deliberate **first reboot test**
before relying on the server: reboot once, wait a minute, then from
another tailnet device prove that Tailscale is back, SSH key login
works for both accounts, linger is on (`loginctl show-user vlacky`
shows `Linger=yes`), the Relay user service and agents answer, the
environment probe from step 5 still sees the values, and `check`
passes. Only then is "it comes back by itself" a fact rather than
an assumption. Repeat the same five checks after every later
restart.

## What must never be on the server

- The production APK signing keystore and its passwords
  (`VLACKY_ANDROID_KEYSTORE_*` stay on your PC). The server may hold
  its own *debug* keystore, which the Android build creates per
  user; it signs nothing installable as an update of a release build.
- `feed.private.pem` and the whole Windows signing directory
  (`%LOCALAPPDATA%\Vlacky\signing` on the PC).
- Players' worlds: no `user://world.json` copies, no saved games from
  real devices. Tests run with persistence off in isolated temp
  directories; keep it that way.
- Your everyday GitHub token, cloud credentials, or any private key
  other than the agent CLIs' own sign-in material in the user
  profile (step 7).

If any of these is ever found on the server, treat the server as
compromised: remove it, rotate the credential, review `gh` and
Tailscale access.

## What stays on your PC

- Judging the 3D look and smoothness (renders and the tablet are the
  oracle; a slow headless VPS says nothing about frame feel).
- Tablet work over USB and every device measurement/benchmark — the
  server has no device attached, and device-side limits are exactly
  the ones the timeout scale does not touch.
- The local release fallback (`tools/release.ps1` is Windows-only).
  Releases go through GitHub Actions `release.yml` with your
explicit approval (see [AGENTS.md](../../AGENTS.md)); the server
  never signs or publishes a release, it can only rehearse builds.
- The production signing material listed above.

## First month: measuring whether the VPS is enough

Do not guess from one run; server CPUs are shared and vary by time
of day. Once a week (and once at a quiet and once at a busy hour in
the first week), as `vlacky`, record in a table kept outside the
repository (for example `work/` notes on your PC):

| date/time | command | duration | result | note |
|---|---|---|---|---|
| … | `test --profile Full` | … | … | load average during the run |

Commands (from `~/git/vlacky`, environment already loaded):

```bash
python3 tools/vlacky.py doctor --android
time python3 tools/vlacky.py test --profile Full --jobs 3
time python3 tools/vlacky.py build --platform android
uptime        # load average: is the host core shared right now?
```

Compare per-suite times in `results.json` against their *default*
limits (the run directory is printed at the end): a suite that only
passes because of the scale is expected on this hardware — what
matters is total duration, variance between runs, and whether the
APK build finishes comfortably inside its guard. After a few
measurements, fix the defaults deliberately: the scale in the env
file (`tools --timeout-scale`, then re-apply) and the `--jobs` value
agents should use. If `Full` regularly takes so long that it stops
being a usable gate, or the APK build approaches its limit even at
scale 10 for its default, the machine is too slow for that job —
move that job back to the PC/CI and keep the server for editing and
`Quick` checks. Numbers, not estimates, decide.

## Backup and removal

What is server state worth backing up? The clone is replaceable from
GitHub (commit and push your work; the server is never the only copy
of a branch). Everything else is reinstallable by re-running
`system` + `tools`: packages, Node/Godot/templates, the Android SDK
(the largest download — a provider snapshot of the disk is cheaper
than re-downloading it), the env files and the SSH key. Agent
sign-ins and the `gh` token are recreated, not backed up. If you
snapshot the disk at the provider, treat the snapshot like the
server itself: it contains the same credentials.

To remove the server entirely:

1. In Tailscale's admin console, delete the server node.
2. Revoke the fine-grained GitHub token and remove the server's SSH
   key from your PC's `authorized_keys` if you added one there.
3. Cancel/snapshot-delete at the provider; confirm no automatic
   renewal remains.
4. On your PC, nothing to clean up: no signing material ever lived
   on the server, so no rotation is needed beyond the token above
   (rotate it anyway if the server was ever exposed).

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `lock-ssh` refuses: cannot prove this session | you ran it from a console, a detached tmux pane, `tailscale ssh`, or set `SSH_CONNECTION` by hand (sudo strips it; the script derives the peer from the sshd process tree and fails closed) | run it via `sudo` from a fresh OpenSSH admin shell over the Tailscale address (step 6) |
| `lock-ssh` refuses: client address is not Tailscale | the session arrived over the public IP | reconnect over `<server-tailscale-ip>` (step 6) |
| `lock-ssh` refuses: admin problems | no `--admin` named, admin is root/`vlacky`, has no usable plain key (forced-command keys do not count), or cannot authenticate full sudo (sudo-group membership alone, or a restricted rule next to a full password rule, is not enough: the refusal prints the exact `passwd <admin>` command) | create/fix the admin account in step 2 (`--admin`, sudo group, plain key, `passwd <admin>`), then prove step 4 (both key logins plus `sudo -k`/`sudo -v`) |
| `lock-ssh` refuses: node key expiry / unreadable status | key expiry still enabled for this node in the Tailscale admin console, or the status is not a JSON object with `.Self` (invalid JSON fails closed too) | disable expiry there (step 3) before locking down; pass `--allow-key-expiry` only if you accept the node dropping off the tailnet at expiry — restoring it afterwards needs a console login on the running server, or rescue case 2 with only `ENABLED=no`, admin login over the public IP, `sudo tailscale up`, disable expiry, `sudo ufw enable` (step 6) |
| `lock-ssh` refuses: stored ufw rules | `ufw show added` already contains allow rules not limited to `tailscale0` (they exist even while ufw is inactive) | review and remove the listed rules yourself with the printed `ufw delete …` commands (the script never deletes silently and never runs `ufw reset`), then re-run |
| Server unreachable after an update | a kernel security update completed but the restart in `/var/run/reboot-required` has not happened — or the reboot itself needs a login you may not have | if admin SSH over Tailscale still answers: `sudo systemctl reboot` as admin, then the after-reboot checks in "Reboots and security updates". If no login answers, that fix cannot be typed anywhere: use the provider's rescue mode mount procedure from step 6 (case 2) |
| Agents start but `GODOT_CONSOLE` is empty | they were started by the user service before `tools` ran, or `environment.d` was not picked up | re-run `tools` (it applies `set-environment`), restart the user manager session (re-login over Tailscale), redo the probe in step 5 |
| Suites time out although the scale is set | the agent environment lacks `VLACKY_TIMEOUT_SCALE` (see above), or the suite needs more than the scale allows | probe the service env; pass `--timeout-scale` explicitly for that run and record it in the measuring table |
| `doctor --android` fails `android-jdk` | JDK 17 headless missing or `JAVA_HOME` points elsewhere | re-run `system` (installs `openjdk-17-jdk-headless`), check the env file |
| Everything is slow only at some hours | shared host CPU | the measuring table; move gates, not numbers |
