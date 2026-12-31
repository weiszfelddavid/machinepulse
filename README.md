# MachinePulse

![The MachinePulse popover: the Overview of a machine](assets/overview.png)

MachinePulse is a macOS menu-bar monitor for your Mac and the machines on your tailnet. It also shows the Claude Code and Codex sessions that run on these machines. It shows first the incident that needs your attention. It keeps the evidence of short problems. It never changes anything on a remote machine.

MachinePulse reads data from systems that you already trust:

- Tailscale tells which machines are on the tailnet and which are reachable.
- OpenSSH connects to a Linux machine or to another Mac.
- The kernel and the system tools on each machine give the readings.

MachinePulse has no account, no server, and no monitoring agent. You install nothing on the other machines, and all data stays on your Mac. To see Claude Code and Codex sessions, you can add a small plugin to the coding agent. See [Agent sessions](#agent-sessions).

## Install

There is no prebuilt app. Build it on your Mac:

```sh
git clone https://github.com/weiszfelddavid/machinepulse
cd machinepulse
./scripts/install-app.sh      # installs ~/Applications/MachinePulse.app, ad-hoc signed
./scripts/uninstall-app.sh    # removes the app and its login item; --purge also removes data
```

You need:

- macOS 15 or later, and Swift 6.2 or later from Xcode. On macOS 15 and 26, the Command Line Tools also work. On macOS 27, they do not have the SwiftUI macro plugin, so use Xcode.
- Tailscale, connected, to see the other machines. Without Tailscale, MachinePulse monitors this Mac only.
- For full metrics on a remote machine: Python 3 on that machine, and an SSH key that works without a prompt. Another Mac also needs Remote Login and the Command Line Tools.

## Use

1. Open MachinePulse from the menu bar. It always opens on This Mac.
2. Click the machine name to pick another machine that MachinePulse found, then click **Monitor**.
3. Choose **Presence** or **Full metrics**.
4. For a Linux machine or another Mac, confirm the SSH alias that MachinePulse found in `~/.ssh/config`, or type a target such as `user@host`.

Only enabled machines change the health in the menu bar.

The panel shows one machine at a time. The menu on the machine name lists This Mac, then the monitored machines with their state, then the machines that you do not monitor. When another machine needs attention, the line under the title names it. Five sections show the machine:

- **Overview** — the health now, the active or recent incident, the current readings, and links to the other sections.
- **Vitals** — a 15-minute chart, the processes that use the most, and up to 90 days of hourly capacity history.
- **Displays** — optional XDR Boost for the compatible displays of this Mac. It is off by default.
- **Workloads** — the Claude Code and Codex sessions on each machine with the agents plugin, the project servers that listen on this Mac, and the systemd services, listeners, and cgroup limits of a Linux machine.
- **Storage** — press **Scan** to see a treemap of the disk space. The space that you can get back is hatched, and the **Worth a look** list shows what to check.

<p>
<img src="assets/vitals.png" width="49%" alt="The Vitals section: current readings, a 15-minute chart, and capacity history">
<img src="assets/storage.png" width="49%" alt="The Storage section: how full the disk is, a treemap of the home directory, and the Worth a look list">
</p>

A warning needs two samples that agree. A critical reading shows at once. Recovery waits for clear samples. Linux pressure waits for two quiet minutes, so a short recurrence stays one incident. **Unreachable** means that Tailscale reports the machine offline. A collection problem on an online machine is a different warning, and the last good sample stays on screen. Phones and tablets that go offline do not raise an alert.

## Keep awake

The cup on the This Mac card runs `pmset disablesleep 1`, and a second click runs `pmset disablesleep 0`. While the cup is filled, this Mac does not sleep, also with the lid closed. Each click posts a notification with the new state. The setting stays after MachinePulse quits. Turn it off before you put the Mac in a bag.

MachinePulse runs the command with `sudo -n`, so it never asks for a password. Add this sudo rule one time:

```sh
echo "$USER ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1" \
  | sudo tee /etc/sudoers.d/machinepulse > /dev/null
```

To remove the rule, run `sudo rm /etc/sudoers.d/machinepulse`.

## Pin a window

The pin on the This Mac card opens the macOS window picker. The window that you choose shows live in a small panel that stays above the other windows, for example a camera or a call. Drag the panel to move it, and drag an edge to resize it. On macOS 15.2 or later, a click on it shows the real window. A second click on the pin closes it. Keep the real window open behind the others; do not minimize it.

For a camera that does not move, turn on the walking figure next to the pin. Each new pin starts with it off. A border around the whole display blinks red when something moves, until 10 seconds after the last movement. A steady orange border means that the picture stopped for 5 seconds. A change of light can also start the red border, and a very small movement can be missed. There is no sound: this is a visual aid, not a safety device.

For a Tapo camera, **Settings → Local Controls → Pin the Tapo camera when Tapo opens** does both steps each time the Tapo app opens, and when MachinePulse starts while Tapo is open. It is off by default. macOS asks for the Screen Recording permission; allow it, then reopen MachinePulse. If you close the panel, it stays closed until Tapo opens again.

## Agent sessions

Install the `machinepulse-agents` plugin on each machine where you run Claude Code or Codex. Include this Mac.

```sh
claude plugin marketplace add weiszfelddavid/machinepulse
claude plugin install machinepulse-agents@machinepulse

codex plugin marketplace add weiszfelddavid/machinepulse
codex plugin add machinepulse-agents@machinepulse
```

Codex runs the hooks of a plugin only after you trust them. The next time that you start `codex`, it shows **Hooks need review**. Choose **Review hooks** or **Trust all and continue**. Until you do this, MachinePulse does not see your Codex sessions. Codex asks again when an update changes the hooks.

The plugin is one POSIX `sh` hook. It writes one small file for each interactive session to `~/.local/state/machinepulse/agents/`. MachinePulse reads these files every ten seconds. It must monitor the machine with **Full metrics**.

- **Workloads** lists each session with its project and its state: working, needs approval, finished, or idle.
- A macOS notification tells you when a task of 30 seconds or more finishes, or when a session still needs approval after 15 seconds. It shows the agent and the project, and the machine if it is not this Mac. It goes away when you answer the session, when the agent works again, or when the session ends. You can turn it off in Settings. macOS shows it only if MachinePulse may send notifications (System Settings → Notifications) and no Focus is on.
- A click on the notification or on the row opens the terminal of the session:
  - On this Mac, MachinePulse selects the Terminal or iTerm2 tab of the session. It brings any other terminal app to the front.
  - On another machine, MachinePulse finds the `ssh` connection from this Mac that the session runs in, and selects its tab. If that connection is gone, for example after a reattach to tmux, MachinePulse uses the only `ssh` tab to that machine.
  - In [herdr](https://herdr.dev) on this Mac, MachinePulse shows the pane of the session and brings the herdr window to the front.
  - In herdr on another machine, MachinePulse brings the `ssh` tab or the `herdr --remote` window to the front. It does not change the pane on that machine.
- macOS asks one time for each terminal app (Automation).

Limits:

- A session without a terminal, such as `claude -p` or `codex exec`, is not listed.
- If the original connection is gone and several `ssh` tabs go to the machine, MachinePulse cannot know the tab. The notification and the row tell you why.
- A Claude Code session that runs in the background has no terminal window, so MachinePulse cannot open it.
- With OpenSSH `ControlMaster`, all sessions to one host share one connection. MachinePulse can only find the tab that opened that connection.
- Termius and other apps with their own SSH client start no `ssh` process, so MachinePulse cannot find their tab.

## What it measures

- CPU, load, memory, swap, disk capacity, and disk and network throughput
- Linux CPU, memory, and I/O pressure, with "some tasks waited" and "all tasks waited" kept apart
- Top processes, failed services, new out-of-memory kills, and an optional watchlist of expected systemd units
- cgroup-v2 limits and throttling for the services and agents that matter, judged by their effect, not by their configuration
- Disk composition when you ask: allocated size, each hardlink counted once, symlinks not followed, and cloud-only folders never opened. The kinds and the reasons to reclaim come from [disktree](https://github.com/tobi/disktree).

MachinePulse keeps detailed samples for one day, hourly capacity summaries for 90 days, and incidents for 30 days. They are all in one SQLite file under `~/Library/Application Support/MachinePulse`.

## What it refuses to do

- Run anything persistent on a remote machine. MachinePulse streams the collector to `sh` over SSH. The collector returns one JSON document and exits.
- Read environments, file contents, or credentials. The one exception is the state files that the agents plugin writes for MachinePulse.
- Read command lines on a remote machine. On this Mac, it reads them only to identify project servers and herdr windows.
- Delete, trash, stop, or restart anything on a remote machine. Only two actions change something, both on this Mac: a confirmed, graceful stop of a project server that you own, and [Keep awake](#keep-awake).
- Ask for Accessibility or Input Monitoring, or for Screen Recording unless you turn on the automatic Tapo pin. XDR Boost draws a uniform overlay and never reads pixels. A pinned window comes from the macOS window picker, which gives access to that window only. MachinePulse asks for Automation only when you open an agent session, to select its tab in Terminal or iTerm2.
- Send telemetry. MachinePulse copies a diagnostic to the pasteboard only when you ask. The diagnostic tells you what it contains before you share it.

## Develop

```sh
./scripts/verify.sh                        # build, verifier, formatter, collector syntax
swift build -Xswiftc -warnings-as-errors
swift test
```

[AGENTS.md](AGENTS.md) is the working contract: commands, house rules, invariants, and where changes belong. [docs/](docs) has notes on the [product behavior](docs/PRODUCT.md), the [architecture](docs/ARCHITECTURE.md), the [security boundary](docs/SECURITY.md), and [development](docs/DEVELOPMENT.md). [CHANGELOG.md](CHANGELOG.md) lists what each version added.

Use the [issue forms](https://github.com/weiszfelddavid/machinepulse/issues/new/choose) for bugs and ideas. Read a copied diagnostic before you attach it: it names devices, addresses, processes, and services. Send security problems through [private vulnerability reporting](https://github.com/weiszfelddavid/machinepulse/security/advisories/new).

## License

MIT. The third-party notices are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

Made by [@weiszfeld](https://x.com/weiszfeld).
