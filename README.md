# eyes-open

Keep a MacBook awake and online with the lid closed. Close it, put it in a bag,
and your downloads, builds, SSH sessions and AI agents keep running.

```
eyes-open                 # hold until Ctrl-C
eyes-open make release    # hold only while a command runs
eyes-open --low-power      # toggle Low Power Mode while the lid is shut
eyes-open --unlocked       # toggle unlocked 24/7 (default: idle lock)
```

When it stops (Ctrl-C, or the command ends), normal sleep comes back.

**It doesn't turn off your screen saver or lock screen.** With the lid open
they work like normal: the screen saver comes on after your idle time and the
Mac locks. Locking never stops anything. Lock the Mac yourself
(Control-Command-Q), close the lid, put it in a bag: everything keeps running
behind the lock screen, and it stays online. The only thing eyes-open stops is
sleep.

## What it does

- **Stays awake with the lid shut.** `caffeinate` can't do this on battery,
  because closing the lid still sleeps the Mac. eyes-open uses
  `pmset disablesleep`, which is why it asks for your password once.
- **Dims like a real lid close.** The screen normally stays lit with the lid
  down, so about an inch from shut it goes dark. When you open the lid it fades
  back up to your old brightness, following the lid, and is fully back at about
  80°. The fade is eased and updated 120 times a second, so you don't see it
  step.
- **Falls back to your phone's hotspot.** If you set one up and the internet
  drops (you left the house), it joins the hotspot on its own. It tries every
  15 seconds for the first 5 minutes, then every 2 minutes, then every 10
  minutes once you've been offline for half an hour, to save battery.
- **Saves battery with the lid shut (optional).** Turn it on once with
  `eyes-open --low-power`, and from then on Low Power Mode turns on when you
  close the lid and your old power mode comes back when you open it. See
  [Low Power Mode](#low-power-mode-while-the-lid-is-shut).
- **No surprise lock screen from a shut lid.** The screen stays on behind the
  shut lid, so macOS would count you as idle, start the screen saver and lock
  the Mac while it sits in your bag. While the lid is shut eyes-open holds a
  "keep the display on" assertion (`caffeinate -d`), so the idle timer can't
  lock it. Once the lid is open again it lets go, and your normal screen saver
  and idle lock work. If you locked the Mac yourself before closing it, it
  stays locked and keeps running.
- **Two screen modes for the open lid.** Idle lock (the default) or unlocked
  24/7. See [Screen modes](#screen-modes-idle-lock-or-unlocked-247).
- **Leaves nothing behind.** Ctrl-C stops every process it started. If the
  terminal it ran in is closed, it notices within 10 seconds and cleans up the
  same way. Any eyes-open left orphaned by an earlier run is stopped when the
  next one starts or ends.
- **Comes back to real Wi-Fi.** Once on the hotspot, it checks every minute for
  any Wi-Fi you've saved. When one is in range, it moves back to it, so you
  don't burn phone data sitting at home.

## Install

With Homebrew:

```
brew install 4areem/tap/eyes-open
```

From source (needs the Xcode Command Line Tools, `xcode-select --install`):

```
git clone https://github.com/4areem/eyes-open.git
cd eyes-open
./install.sh            # installs to ~/.local, or ./install.sh /some/prefix
```

Uninstall with `./install.sh --uninstall`.

## Update

With Homebrew:

```
brew update && brew upgrade 4areem/tap/eyes-open
```

From source, in the folder you cloned:

```
git pull && ./install.sh
```

Your settings (`~/.config/eyes-open/config`) and hotspot password are kept. A
running eyes-open keeps the old version until you Ctrl-C it and start it again.

## Setup (optional)

```
eyes-open --setup             # hotspot name, password goes in your keychain
eyes-open --wifi-permission   # lets it see nearby Wi-Fi names
eyes-open --sudo-fast         # Touch ID instead of your password for sudo
eyes-open --low-power         # Low Power Mode while the lid is shut (toggle)
eyes-open --unlocked          # unlocked 24/7 instead of idle lock (toggle)
```

### Touch ID for sudo

```
eyes-open --sudo-fast         # fingerprint instead of password for sudo
eyes-open --sudo-fast off     # back to the password
```

eyes-open needs `sudo` every time it starts, because `pmset disablesleep` is
an admin setting. `--sudo-fast` lets your fingerprint answer that prompt, and
every other `sudo` prompt in Terminal too.

It adds one line, `auth sufficient pam_tid.so`, to `/etc/pam.d/sudo_local`.
That's Apple's own place for this setting (macOS 14 Sonoma and newer). Unlike
editing `/etc/pam.d/sudo`, it survives macOS updates. "Sufficient" means a
fingerprint is enough, but it isn't required. When Touch ID can't be used,
sudo asks for your password like before, so this can't lock you out. That
happens when:

- the lid is closed (the sensor is on the keyboard)
- you're connected over SSH
- you're inside tmux or screen (that needs the extra
  [pam-reattach](https://github.com/fabianishere/pam_reattach) module)

### Low Power Mode while the lid is shut

```
eyes-open --low-power         # toggle: on if it was off, off if it was on
eyes-open --low-power on      # or set it
eyes-open --low-power off
```

It's a saved switch, not a one-time flag. Once it's on, every `eyes-open` run
uses it until you turn it off. You can flip it while eyes-open is already
running (from another terminal, or over SSH), and it takes effect within 2
seconds.

A shut laptop in a bag is usually running a download or an agent, not
something that needs full speed. So when you close the lid, eyes-open saves
your current power mode and turns on Low Power Mode. When you open the lid, it
puts back exactly what you had, for battery and charger separately
(Automatic, Low Power, or High Power on Macs that have it). It also puts it
back when eyes-open stops, or when you turn the switch off with the lid shut.

It checks the lid switch every 2 seconds and uses `pmset powermode` (or
`lowpowermode` on older macOS). The saved mode is kept in
`~/.local/state/eyes-open/powermode.saved`, so even if eyes-open is killed hard
with the lid shut, the next run of eyes-open puts it back. The switch is the line
`EYES_OPEN_LOW_POWER=1` in your config, which `--low-power` writes for you.

### Screen modes: idle lock or unlocked 24/7

```
eyes-open --unlocked          # toggle: on if it was off, off if it was on
eyes-open --unlocked on       # or set it
eyes-open --unlocked off
```

In both modes your work keeps running whether the Mac is locked or not.
Shutting the lid never locks the Mac by itself, and locking it yourself
(Control-Command-Q) always works. The difference is what happens with the lid
open and nobody touching it:

| Mode | With the lid open |
| --- | --- |
| **Idle lock** (default) | Works like a Mac without eyes-open. After your idle time (System Settings > Lock Screen) the screen saver starts and the Mac locks, then the display turns off. |
| **Unlocked 24/7** | The screen stays on and unlocked the whole time eyes-open runs, even left untouched for hours. Good for watching a long job. Anyone who walks up to the Mac can use it. |

Like `--low-power`, it's a saved switch that a running eyes-open picks up
within 2 seconds. Unlocked 24/7 holds `caffeinate -d` for as long as eyes-open
runs, and lets go when it stops. The switch is the line `EYES_OPEN_UNLOCKED=1`
in your config.

### Hotspot

Also set **System Settings > Wi-Fi > Ask to join hotspots** to **Automatic**.
A phone only broadcasts its hotspot for a while, and macOS is the only thing
that can wake it up. Even with this, the first join after you leave can take a
few minutes while macOS wakes the phone.

### Settings

Settings can also go in `~/.config/eyes-open/config` or the environment:

| Setting | Default | Meaning |
| --- | --- | --- |
| `EYES_OPEN_HOTSPOT` | empty | hotspot to join when offline (empty turns it off) |
| `EYES_OPEN_LID_DIM` | `1` | `0` leaves the screen brightness alone |
| `EYES_OPEN_LID_DARK` | `6` | lid angle in degrees where the screen goes dark |
| `EYES_OPEN_LID_FULL` | `80` | lid angle where the old brightness is fully back |
| `EYES_OPEN_LOW_POWER` | `0` | `1` is Low Power Mode while the lid is shut (`--low-power` sets it) |
| `EYES_OPEN_LID_LOCK` | `0` | `1` lets macOS lock the screen while the lid is shut |
| `EYES_OPEN_UNLOCKED` | `0` | `1` is unlocked 24/7: never locks, lid open or shut (`--unlocked` sets it) |

Logs: `~/.local/state/eyes-open/wifi.log`, `lid-dim.log` and `power.log`.

## How it works

- `bin/eyes-open` is a bash script. It turns on `pmset disablesleep`, keeps
  sudo fresh so turning it off on exit never prompts, and starts the helpers.
- `src/lid-dim` (Swift) reads the lid angle sensor (Apple HID device
  `0x05AC:0x8104`, no permission needed) and sets the built-in screen's
  brightness through the private DisplayServices framework.
- `src/wifi-scan` (Swift) is a tiny background app. macOS hides Wi-Fi names
  from scripts unless the app asking has Location permission, so this app
  holds that permission and lists nearby networks for the script. If it can't
  (no permission), eyes-open falls back to checking your 3 newest saved
  networks one by one with `networksetup`.

## Caveats

- **Heat.** A closed laptop in a bag working hard can get hot. That's on you.
- **The lid sensor** exists on recent MacBooks (about 2019 and later). On
  others, lid-dim notices there's no sensor and quietly stays off.
- **Private API.** Brightness uses DisplayServices, which Apple doesn't
  document. A macOS update could break it. The worst case is that dimming
  stops working.
- **The Location prompt** for Wi-Fi Scan doesn't always show for background
  apps. If `--wifi-permission` shows nothing, turn on Wi-Fi Scan under
  System Settings > Privacy & Security > Location Services. It's only listed
  there once it has asked.
- **Hotspot detection** assumes an iPhone hotspot (it hands out `172.20.10.x`
  addresses).
- If eyes-open is killed hard (`kill -9`, a crash), sleep stays disabled. Fix it
  with `sudo pmset -a disablesleep 0`.

## License

MIT
