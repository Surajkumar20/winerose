## Install

| OS | Download | Installs |
|---|---|---|
| Windows 10/11 (64-bit) | `Winerose-<version>-x64.msi` | VST3 → `C:\Program Files\Common Files\VST3\`, CLAP → `C:\Program Files\Common Files\CLAP\`, Standalone → `C:\Program Files\Winerose\` + Start menu |
| macOS 13.3+ (Apple silicon and Intel) | `Winerose-<version>-macOS-universal.pkg` | VST3 → `/Library/Audio/Plug-Ins/VST3/`, AU → `/Library/Audio/Plug-Ins/Components/`, CLAP → `/Library/Audio/Plug-Ins/CLAP/`, Standalone → `/Applications/` |
| Linux (Ubuntu 22.04+ / Debian 12+, x86-64) | `winerose_<version>_amd64.deb` | VST3 → `/usr/lib/vst3/`, CLAP → `/usr/lib/clap/`, Standalone → `/usr/bin/winerose` + app menu entry |

- **Windows:** run the MSI. SmartScreen may warn that the publisher is unknown (the installer is not code-signed yet): choose *More info → Run anyway*.
- **macOS:** open the .pkg. The package is not notarized yet, so macOS blocks it the first time: open *System Settings → Privacy & Security* and click *Open Anyway*, then run it again. Each format can be switched off under *Customize*.
- **Linux:** `sudo apt install ./winerose_<version>_amd64.deb` (apt pulls in the dependencies). Remove with `sudo apt remove winerose`.

Then rescan plug-ins in your DAW. `SHA256SUMS.txt` lists the checksum of every file.
