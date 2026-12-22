# IriX 1.4.0: In-App Updates, Terracotta Multiplayer, and a Live JVM Performance Monitor

## Summary

IriX 1.4.0 brings three major additions on top of 1.3.0.

First, IriX now updates itself. It checks GitHub Releases (by default through the
project's Cloudflare Worker feed at `update.mcfso.org`, with the GitHub API as a
fallback), downloads the package for the current platform and architecture,
verifies its SHA-256 against the digest GitHub computes for the uploaded asset,
and installs it: the Windows installer runs silently and restarts the app, a
Linux AppImage is swapped atomically and relaunched, and other package types are
opened or revealed for a manual install.

Second, instances gain a **Multiplayer** tab backed by Terracotta, the
open-source LAN tunnelling core (AGPL-3.0-or-later, downloaded unmodified and
SHA-512 verified). IriX acts as host only — it has no Minecraft client — and a
single instance owns the multiplayer core at a time, with an explicit takeover
path for other instances.

Third, an opt-in **lab performance monitor** (Settings → Lab) adds a
"Performance" tab to local instances: live CPU, heap, RSS, GC and thread
metrics every two seconds; on-demand JFR recordings analysed inside Rust; and a
diagnostic toolbox with a Java bytecode disassembler, thread dumps, heap
histograms, VM info, performance counters and a native-memory breakdown with an
explicit "Restart with NMT" flow. All heavy processing lives in a new Rust
crate, `xmc_perf_monitor`.

| Item | Details |
|------|---------|
| What | In-app updates, Terracotta multiplayer tab, lab performance monitor, FRP multi-provider, GNSS time bridge |
| When | December 22, 2026 |
| Who | IriX project team |
| For | Minecraft server administrators using IriX on Windows, Linux, or macOS |
| Where | GitHub Releases and the official update feed (`update.mcfso.org`) |
| Why | Keep installations current without manual downloads, let an instance host a Terracotta room, and make live JVM diagnosis possible without stopping the server |
| How | Install over the previous version; open Settings → Software Updates to check for updates; enable Settings → Lab for the performance tab |

**One line:** IriX 1.4.0 can now update itself, host a Terracotta room from an
instance, and inspect a running JVM without restarting it.

## Highlights

- In-app update check, download, SHA-256 verification and install, driven by
  `lib/services/app_version.dart` as the single version source.
- Cloudflare Worker update feed (`workers/update-feed`, zero dependencies) with
  GitHub-compatible payloads, rewritten download URLs, Range support and edge
  caching; GitHub remains the fallback.
- Terracotta multiplayer tab: download, verify, launch and control the official
  core; host a room, share the invite code, see players, estimate difficulty,
  export logs. One instance owns the core at a time.
- Lab performance monitor: live metrics, JFR sampling and Rust-side aggregation
  (CPU hot methods, hot threads, allocation hot spots, GC summary), recordings
  saved as standard `.jfr` files and openable in JDK Mission Control.
- Diagnostic toolbox: bytecode disassembly (including hidden and in-memory
  classes through a JVMTI fallback), thread dumps with deadlock detection, heap
  histogram, VM info, performance counters, memory breakdown, NMT snapshots and
  an explicit restart with `-XX:NativeMemoryTracking=summary`.
- FRP providers become a horizontal switcher; several providers can map
  different servers at the same time, each with its own credentials, tunnels and
  logs.
- Settings → About page: version and build number, runtime environment, update
  check, open-source licences, project links and acknowledgements.
- Unified time system: GNSS (GPS/BeiDou) sample ingestion, an ADB reverse time
  bridge for Android devices, guarded state persistence, a force re-anchor
  action, and long-baseline convergence of aging and temperature coefficients.

## Changes

### New

#### In-app updates (OTA)

- `lib/services/app_version.dart` is the single Dart-side version source
  (`kIrixAppVersion`, overridable with `--dart-define=IRIX_VERSION`), together
  with `SemVersion` parsing and comparison. `test/app_version_test.dart` fails
  CI if it drifts from `pubspec.yaml`.
- Feed chain with three levels: the user-configured feed (`update_feed_url`,
  normalised so a bare Worker host becomes `/api/releases`), the build-time
  default (`https://update.mcfso.org`), and the GitHub API. Any failure falls
  through to the next source.
- Asset selection scores by platform and architecture (Windows `.exe` > `.msix`
  > `.zip`; macOS `.dmg` > `.zip`; Linux `.AppImage` inside one, else `.deb` /
  `.rpm` > `.AppImage` > `.zip`).
- Downloads go through the Rust downloader into `<data root>/updates/` with a
  `<file>.sha256` sidecar; the SHA-256 is checked against the asset `digest` (or
  a `SHA256SUMS-<version>.txt` asset) and a mismatch deletes the file.
- Install modes: Windows `.exe` runs the Inno installer silently
  (`/SILENT /CLOSEAPPLICATIONS /RESTARTAPPLICATIONS /NORESTART /SP-`, falling
  back to `Start-Process -Verb RunAs` on error 740) and the app restarts; Linux
  AppImage writes a small `sh` script that swaps the file after exit and
  relaunches; MSIX, portable zip, `.deb`, `.rpm` and DMG are opened or revealed.
- Update dialog with Markdown release notes, progress, package picker, "skip
  this version" and an exit countdown; startup auto-check is throttled to 6
  hours and can be disabled.
- Settings → Software Updates section: current version, toggles, feed URL and
  manual check.
- Cloudflare Worker `workers/update-feed`: `/api/releases`, `/api/latest`,
  `/dl/<tag>/<asset>` (R2 first, then GitHub proxy, Range and HEAD supported,
  edge caching), 7 `node:test` smoke tests that need no network or wrangler.
  Deployed at `https://update.mcfso.org` because `*.workers.dev` DNS is polluted
  on some networks.

#### Terracotta multiplayer

- New "Multiplayer" tab on the instance detail page, implemented in pure Dart
  under `lib/services/terracotta/` (metadata, state model, bundle installer,
  launcher, control API, manager).
- The official core (Terracotta 0.4.2, AGPL-3.0-or-later) is downloaded from
  the configured mirrors, verified by SHA-512, unpacked inside an isolate, and
  launched with `--hmcl <port file>`; IriX talks to it only through its local
  HTTP API and never modifies the binary.
- Host flow: start scanning, create a room, show the invite code and player
  list, estimate difficulty, classify errors, retry fatal errors, install from a
  local package, export logs, reset the core.
- Host only: the guest/join path was removed because IriX has no Minecraft
  client; joining rooms is left to launchers that embed the client.
- One instance owns the app-wide core at a time (`TerracottaOwner`,
  `isAvailableFor()`); other instances see "in use by another instance" and can
  force a takeover, which ends the owner's room first.
- The core child process is terminated when the app window closes.
- Attribution and licence card is shown at the bottom of the page (required by
  the AGPL IPC exception).

#### Lab performance monitor

- New Rust crate `xmc_perf_monitor` (`xmc_perf_monitor.dll`, the 14th native
  module) exposes `perf_request(op, argsJson)`; Dart calls it through a
  short-lived isolate and only renders results.
- Live sampling every 2 seconds: CPU usage relative to total logical cores
  (native APIs on Windows, `/proc` on Linux, `ps` on macOS), heap used and
  committed, process RSS, cumulative GC pause and thread count. When the root
  PID is `cmd.exe`, a shell script or an Oracle `java.exe` shim, Rust resolves
  the real JVM process from the process tree.
- JFR recording for 15 / 30 / 60 / 120 seconds with the `profile` configuration
  (10–600 s, 64 MB cap, dump on exit); Rust aggregates `jfr print --json` into
  CPU hot methods, hot threads, allocation hot spots and a GC summary. Files are
  saved as standard `.jfr` and can be reopened, re-analysed, deleted, or opened
  in an external JDK Mission Control when one is found.
- Diagnostic toolbox (all read-only):
  - Java bytecode: pure-Rust class file parser and disassembler for any class
    name, optional method and line; resolves classes from the running JVM's
    class path, the instance start command, JDK `jmods` and instance
    `mods` / `plugins` / `libraries` jars; hidden classes (`xxx/0x...`) and
    in-memory classes fall back to a temporary JVMTI agent that only reads
    loaded classes.
  - Thread dump: `jcmd Thread.print -l` with state counts and Java-level
    deadlock detection.
  - Heap histogram: `jcmd GC.class_histogram -all` (does not trigger a full
    GC), sortable by bytes.
  - VM info: version, uptime, flags, command line, heap info, class loading,
    JIT statistics, code cache, class loader statistics and system properties.
  - Performance counters: `jcmd PerfCounter.print`, grouped by namespace with
    search.
- Memory breakdown: OS process memory (RSS, peak working set, virtual size,
  committed memory, swap, page faults where available) plus known JVM regions
  (heap, metaspace class and non-class space, code cache). When NMT is enabled,
  `VM.native_memory summary` categories are parsed and shown with
  committed/reserved ratios.
- "Restart with NMT…" is the only action that restarts a server, and it asks
  for confirmation first. The startup argument is injected for that launch only
  (`-XX:NativeMemoryTracking=summary` or `detail`) and never written back to
  the instance command; instances whose command does not start with `java` are
  refused before the process is stopped. After the restart the page re-probes
  the new PID automatically.
- Memory snapshots are saved to
  `<data root>/performance/<instance id>/nmt/nmt-<epochMs>.json`, including a
  pre-restart snapshot option.
- Settings → Lab toggle (`perf_monitor_enabled`, off by default); enabling it
  adds the "Performance" tab to local instance pages. Remote instances are out
  of scope; Docker instances show why the tab is unavailable.

#### FRP multi-provider and About page

- FRP providers (OpenFrp, self-hosted frps, ChmlFrp, SakuraFrp, HayFrp) are now
  a horizontal switcher, each with a login indicator and a running-tunnel badge,
  and its own panel, credentials, tunnels and logs kept alive with
  `IndexedStack`.
- `frpc` downloads are deduplicated per flavour and run in parallel;
  logout/stop only affects the active provider (`FrpcManager.stopMatching`), so
  several providers can map different Minecraft servers at the same time.
- Settings → About: version and build number, runtime environment (platform,
  architecture, Dart version, data directory), check for updates, open-source
  licences, project homepage and issue tracker, and grouped acknowledgements.
- The bottom hint on the Nodes page about running `irix-node` was removed.

#### Unified time system

- GNSS (GPS/BeiDou) fusion: `gnss_sample` accepts UTC, monotonic timestamp,
  uncertainty, constellation, satellite count, fix type, leap seconds, source,
  clock discontinuity and age; weak or 2D fixes are down-weighted, samples from
  a different monotonic axis require an explicit transport delay, and GNSS
  observations receive a high weight in the Kalman filter.
- ADB reverse time bridge (`rust/time/src/gnss_bridge.rs`): a loopback-only TCP
  receiver on `127.0.0.1:47820` (token, default `irix-adb`) that accepts
  `gnss_hello`, `gnss_ping` and `gnss_sample` messages from an Android device
  over `adb reverse`, using `rtt/2` as the transport delay; FFI
  `gnss_bridge_start` / `gnss_bridge_stop` / `gnss_bridge_status`, started
  automatically with `TimeService.initialize()`. ADB binaries for Windows are
  bundled under `assets/adb/windows/`.
- Guarded state persistence: persisted anchors more than one day ahead of the
  system clock are treated as corrupt and discarded, and the clock falls back to
  system time and a cold NTP start.
- Force re-anchor: FFI `force_reanchor` and the "force reset time base" action
  step the clock to the NTP consensus and reset the Kalman offset; while GNSS
  samples are valid, NTP stepping is paused for five minutes.
- Long-baseline trend convergence: a `(time, frequency, temperature)` point is
  recorded every five minutes for up to seven days, and a joint least-squares
  fit estimates aging and temperature coefficients; values are written back
  only when the fit's standard error beats the current Kalman variance. Points
  persist in `state.json`.
- New time screen showing sync status, server list, Kalman state, GNSS status
  and precision-improvement progress.

### Improved

- Localization tooling: `tool/l10n_check.dart` verifies that every language has
  the same ARB keys, that placeholders inside message text match across
  languages, and that every `l.xxx` referenced in code exists; a CI step runs
  it. The first run exposed and fixed 35 strings that had lost their
  placeholders (rendered as gaps in the UI, e.g. "Selected  /  items") and 20
  template entries missing `@placeholders` declarations.
- `tool/architecture_diagram.dart` generates `docs/architecture.md` from
  `rust/Cargo.toml`, FFI usage in `lib/services`, URL literals and ARB files;
  CI fails if the committed diagram is stale.
- HTTP: `http_client` and `downloader` now resolve IPv4 addresses first
  (`Ipv4FirstResolver`), avoiding a 20-second stall per request on networks
  without a working IPv6 route; the connect timeout drops from 30 s to 10 s.
- Settings: removed the ineffective back button; embedded on desktop no back
  arrow is shown, while narrow-screen pushed pages get one from the AppBar.
- Console: replaying history now scrolls to the end of the log; live logs keep
  auto-scrolling.
- Marketplace: installing to a local instance always shows the instance list
  (auto-selected only when there is a single instance) with the current
  instance marked; the completion banner auto-dismisses after two seconds and
  keeps the "open folder / view path" actions.
- Windows CI: both workflows install `unzip` before `flutter-action`, fixing the
  failure on the `windows-2025-vs2026` image.
- Packaging CI: the AppImage build injects `ARCH=x86_64` so the architecture is
  detected correctly, and RPM packaging is adapted to rpm 6.0 (explicit
  `_builddir` handling and a command-line macro that pins the `%install`
  working directory to `BUILD`).

### Fixed

- Incremental backup could miss a change when a file was rewritten with the
  same size within the same second on Linux and macOS, because the change
  detection and rsync's quick check both used size and second-resolution mtime.
  rsync now always runs with `--checksum`, the manifest stores nanosecond
  mtime, and the native hardlink fallback compares nanosecond mtime too. The
  first incremental snapshot after upgrading rebuilds the manifest once.
- Performance monitor: when the same-process Dart VM reaps a child process and
  the exit status is unavailable (`ECHILD`), success is now decided from the
  tool output instead of the exit status; macOS process probing goes through
  `run_tool`.
- Performance monitor: JFR recording file names are validated consistently
  across platforms.
- Performance monitor: diagnostics against a stale PID no longer report a false
  success.
- Time system: the thermal test is isolated from Linux sysfs sensors, and the
  NTP step test asserts a range and alignment instead of an exact magnitude,
  removing a CI flake on hosted runners.
- The workspace editor save/close test was stabilised.

## Compatibility and upgrade notes

- Upgrading is a normal install over the previous version. No database
  migration is required; settings, instances, node credentials, device keys and
  backups are kept.
- 1.4.0 is the first release published with the new version scheme: the tag is
  `Stable-v1.4.0`, the version reported by the app is `1.4.0` (build 2).
- OTA install behaviour depends on the package type: the Windows `.exe`
  installer installs automatically and restarts IriX; MSIX, portable zip,
  `.deb`, `.rpm` and DMG packages are opened or revealed for manual
  installation.
- The update feed defaults to `https://update.mcfso.org` and falls back to the
  GitHub API; the feed URL can be changed under Settings → Software Updates.
- The performance monitor is off by default (Settings → Lab). It requires a
  local instance running a full JDK 14+ (17+ recommended) with `jcmd`, `jfr`
  and `jstat`; JRE-only installs, JDK 8/11 and non-HotSpot JVMs may lack live
  metrics or JFR analysis and are reported in the UI. Remote and Docker
  instances are not supported.
- NMT cannot be enabled at runtime by HotSpot, so the memory breakdown requires
  the explicit "Restart with NMT…" action, which interrupts the server once;
  the flag is applied to that launch only.
- Terracotta downloads its core on first use. IriX hosts rooms only; there is no
  guest/join mode. The attribution and licence card on the Multiplayer tab must
  stay visible.
- The GNSS bridge listens on loopback only (`127.0.0.1:47820`) and requires the
  ADB reverse mapping and token from the Android device.

## Security notes

- Update packages are verified by SHA-256 against the digest GitHub computes for
  the uploaded asset (or a `SHA256SUMS-<version>.txt` asset) before any install
  action is taken; all HTTP requests go through Rust with TLS certificate
  validity checked against the application time system.
- The Terracotta core is verified by SHA-512 before unpacking and is run
  unmodified.
- The GNSS bridge binds `127.0.0.1` only, requires a token and never exposes the
  port to the LAN; samples from a different monotonic axis are never subtracted
  directly.
- The JVMTI fallback loads the native module into the target JVM only on demand
  to read loaded classes; it registers no events, starts no threads and does not
  modify class definitions.

## Known limitations

- OTA installation for `.deb`, `.rpm`, DMG and MSIX is assisted/manual rather
  than automatic; only the Windows `.exe` installer and the Linux AppImage
  update themselves in place.
- The performance monitor's built-in JFR summary is a lightweight view (top
  frames, per-thread attribution, allocation and GC summary); it does not
  replace the full event browser and timeline of JDK Mission Control.
- Temperature-coefficient learning needs Linux thermal sensors or externally
  injected temperatures; Windows and macOS have no stable kernel temperature
  interface, so the coefficient stays in the learning state there.
- The host machine's own clock remains the accuracy ceiling of the time system;
  GNSS improves the reference, not the oscillator.
- Terracotta multiplayer is host-only by design; joining a room must be done
  from a launcher with a built-in Minecraft client.

## Downloads

Installers are built by the Package workflow and the portable archives are the
complete application directory from the Build and Test workflow. Install over
the previous version: settings, instances, node credentials and backups are
kept. Windows users who installed from the Microsoft Store should use the MSIX
package.

| File | Size | SHA-256 |
|------|------|---------|
| irix-1.4.0-windows-x64.exe | 28.5 MB | `b93428c79b6acc3b0b0eb92ec1120f9f0e40ae5476b25d0354e733a8f1815e1d` |
| irix-1.4.0-windows-x64.msix | 42.6 MB | `e76375628383602222b40552feb49ea846e3268258b6c9ac05713827d3b2dc77` |
| irix-1.4.0-windows-x64.zip | 39.9 MB | `402ae0bf44cea1b6ebb2df5d3de6870f47a8558e53657684ac29c473c1ba133f` |
| irix-1.4.0-linux-x64.AppImage | 51.5 MB | `580d0683904d9565e93be12ac9826663c8649bdf2b0c109c92e002a4be44c9ea` |
| irix-1.4.0-linux-x64.deb | 29.4 MB | `dcffbb59c71f50594332266711c8d5bf4809985e859afd4f09943aff3602cf9f` |
| irix-1.4.0-linux-x64.rpm | 29.5 MB | `d70b924e5466ffaabd09ea449353536cc3eea1cbbe44f6f745331d4cefe17465` |
| irix-1.4.0-linux-x64.zip | 40.4 MB | `293024a0bf93fc3310da500b7d0c9059e2ebfd8b6fae74f747e36656475ed90b` |
| irix-1.4.0-macOS-arm64.dmg | 63.8 MB | `fc79de325399174ae2930b35de7a0f54da3685edf273ab314dfcb967539cb4bc` |
| irix-1.4.0-macOS-arm64.zip | 134.7 MB | `a89b05b966149c500fe5cc7ef593846c9067347ece32cfbb4cbf968fd6dcb916` |

The `windows-x64.zip` and `linux-x64.zip` archives unpack into a runnable
directory; the `macOS-arm64.zip` contains `lrix.app`.

## Verification

- `dart tool/l10n_check.dart`: all checks passed (1858 keys in each of `en`
  and `zh`; 32 unreferenced keys reported as advisory).
- `dart tool/architecture_diagram.dart check`: diagram matches the code.
- `dart tool/ffi_dlls.dart lists`: all 14 native crates are covered by the
  build scripts, CMake, Xcode and both CI workflows.
- GitHub Actions `Build and Test` on the release commit: Analyze & Test, Build
  Windows, Build Linux and Build macOS passed.
- GitHub Actions `Package` on the release commit: Windows, Linux and macOS
  packages built successfully.
