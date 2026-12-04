# Desktop integration: a FreeBSD X11 example

This is a record of one local setup, not a supported LSU configuration. It uses a dedicated `steam` account, passwordless `doas`, X11 and the Mortar window manager. Paths, authorization and window behavior can differ on another system.

## Working directory

Switching users with `doas` does not necessarily change the working directory. If Steam starts in a private home directory, a helper can fail with `Dir.chdir: Permission denied` even when `HOME` is correct. Start in a directory accessible to the Steam user:

```sh
cd /home/steam
doas -n -u steam env HOME=/home/steam /usr/local/bin/steam
```

For an XDG desktop entry, `Path=/home/steam` sets the working directory for launchers that honor it. Ensure the Steam user is authorized to connect to the X display; this example assumes that is already configured.

## Reopening a withdrawn window

On the tested system, closing Steam with X left the client running and its main window in the X11 `Withdrawn` state. A second Steam invocation reported that `steam://open/main` was forwarded, but did not remap the window. Manually mapping the existing window made it visible again.

The following local helper looks for the observed Steam window, maps and raises it, then asks `wmctrl` to activate it. If it finds no match, it starts Steam. It requires Python 3, Xlib, `xwininfo`, `wmctrl`, X access and a suitable passwordless `doas` rule. Adapt the paths and user to your system.

```python
#!/usr/local/bin/python3
import ctypes
import re
import subprocess

windows = subprocess.run(['/usr/local/bin/xwininfo', '-root', '-tree'], capture_output=True, text=True)
match = re.search(r'^\s*(0x[0-9a-f]+) "Steam": \("steamwebhelper" "steam"\)', windows.stdout, re.MULTILINE)
if match:
    x11 = ctypes.CDLL('libX11.so.6')
    x11.XOpenDisplay.restype = ctypes.c_void_p
    display = x11.XOpenDisplay(None)
    if display:
        x11.XMapRaised.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
        x11.XFlush.argtypes = [ctypes.c_void_p]
        x11.XMapRaised(display, int(match.group(1), 16))
        x11.XFlush(display)
        subprocess.run(['/usr/local/bin/wmctrl', '-ia', match.group(1)])
        raise SystemExit(0)
subprocess.run(['/usr/local/bin/doas', '-n', '-u', 'steam', '/usr/bin/env', 'HOME=/home/steam', '/usr/local/bin/steam'], cwd='/home/steam')
```

For example, save it as `~/.local/bin/steam-window`, make it executable, and use an entry like this in `~/.local/share/applications/steam.desktop`:

```ini
[Desktop Entry]
Name=Steam
Comment=Play games on Steam
Exec=/home/YOUR_USER/.local/bin/steam-window
Path=/home/steam
Icon=/home/YOUR_USER/.local/share/icons/steam-official.png
Terminal=false
Type=Application
Categories=Game;
StartupNotify=true
```

Replace `YOUR_USER` with your account name and provide the icon file. In the local setup, the icon was extracted from the checksum-verified Steam bootstrap archive, using `tar -xOf ~/.steam/steam_1.0.0.79.tar.gz steam-launcher/icons/256/steam.png` as the Steam user.

This matches an exact X11 window title and class, so it may fail with a different Steam version, language or window manager. The manual remap was observed to work; the full close-and-reopen cycle through the helper and the fresh-launch fallback were not verified. The helper also does not verify that window activation succeeded. It is not a Wayland solution.

## Session D-Bus

The local setup allowed both the desktop user and `steam` to connect to the desktop session bus. The bus address must reach the Steam process, and the bus policy must permit the Steam user. For example, a local session bus configuration can include:

```xml
<busconfig>
  <policy context="default">
    <allow user="YOUR_USER"/>
    <allow user="steam"/>
  </policy>
</busconfig>
```

On FreeBSD's D-Bus port, `/usr/local/etc/dbus-1/session-local.conf` is a system-wide configuration file, not a per-user setting. Explicit user rules replace the default same-user connection rule; allowing only these two accounts can prevent other users from connecting to their own session buses. Changes can affect other sessions and must be adapted to the machine. The local test reloaded the active bus configuration and confirmed that `steam` could call `org.freedesktop.DBus.GetId` on it.

**Security:** Sharing a session bus can expose desktop services, including potentially the keyring, to Steam and games. Session-bus policy may also permit them to send messages, own names and receive signals. X11 access itself grants broad access to the graphical session. These choices weaken isolation between accounts; use them only if you accept that trade-off. They are not required just to map the window as the desktop user.
