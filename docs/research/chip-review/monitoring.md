# Read-only system monitoring from bash (stock macOS tools): Intel vs Apple Silicon, macOS ≤ 27 (Nov 2026)

Conventions: **"Verified M2 Pro"** = command run by me on the author's machine (Mac14,10, Apple M2 Pro, macOS 13.2 build 22D49, 32 GB, no sudo) on 2026‑11‑28. Intel behaviour could NOT be run locally; Intel claims are cited or marked INFERENCE/UNKNOWN.

Platform context (affects every metric):
- macOS 27 "Golden Gate" shipped 2026‑09‑14 and is the first macOS that runs only on Apple Silicon; Intel Macs stay on macOS 26 Tahoe (security updates ~3 years) — [shattered.io](https://shattered.io/macos-27-golden-gate-arrives-intel-mac-support-ends-2026); [Wikipedia](https://en.wikipedia.org/wiki/MacOS_Golden_Gate). Latest public release is 27.2.1 (2026‑11‑09); 27.3 in beta — [Macworld](https://www.macworld.com/article/3139330/macos-27-mac-features-siri-apple-intelligence-release-date-compatibility.html).
- So: Intel code paths need to work on macOS ≤ 26; Apple Silicon paths on macOS 11 → 27.
- Chip detection without sudo: `uname -m` → `arm64` / `x86_64`; `sysctl -n hw.optional.arm64` → `1` on AS (verified M2 Pro). Under Rosetta `uname -m` reports x86_64; `sysctl -n sysctl.proc_translated` → `1` when translated, `0` native (verified `0` on M2 Pro). Use `hw.optional.arm64` (true even under Rosetta — INFERENCE, standard behaviour, not tested under Rosetta here).

## 1. CPU: name, P/E cores, frequency, load, per-core usage

### Takeaway
Chip/CPU name (`machdep.cpu.brand_string`) and core topology (`hw.perflevelN.*`) are cheap, sudo‑free sysctls; read them dynamically and never hard‑code "8P + 4E". Frequency is not readable without sudo on Apple Silicon (no `hw.cpufrequency*`), and on Intel `hw.cpufrequency` is only the nominal clock — so drop "frequency" from the CPU screen. For CPU %, use the 2nd sample of `top -l 2` (≈2 s) or a cheaper `ps` sum; per‑core usage has no sudo‑free stock CLI.

### Cited Findings
- Verified M2 Pro: `sysctl -n machdep.cpu.brand_string` → `Apple M2 Pro`; `hw.ncpu`=12, `hw.physicalcpu`=12, `hw.nperflevels`=2, `hw.perflevel0.name`=`Performance`, `hw.perflevel0.physicalcpu`=8, `hw.perflevel0.logicalcpu`=8, `hw.perflevel1.name`=`Efficiency`, `hw.perflevel1.physicalcpu`=4; `hw.model`=`Mac14,10`; `system_profiler SPHardwareDataType` → `Chip: Apple M2 Pro`, `Total Number of Cores: 12 (8 performance and 4 efficiency)`, `Memory: 32 GB` (≈0.18 s).
- Verified M2 Pro: `sysctl hw.cpufrequency hw.cpufrequency_max` prints nothing (keys absent); only `hw.tbfrequency: 24000000` (timebase, not CPU clock) exists.
- `hw.cpufrequency` was removed on Apple M1, breaking `psutil.cpu_freq()` — [psutil #1892](https://github.com/giampaolo/psutil/issues/1892); `hw.cpufrequency` and `machdep.cpu.vendor` missing on Apple Silicon — [JUCE forum](https://forum.juce.com/t/br-incorrect-systemstats-info-on-apple-silicon/43078).
- On Intel, `sysctl hw.cpufrequency` shows only the nominal frequency, not Turbo Boost / idle clocks — [Ask Different](https://apple.stackexchange.com/questions/328965/is-there-a-way-to-see-current-cpu-frequency-in-macos-from-terminal-not-intel-po).
- Real AS frequencies come only from `powermetrics` (sudo); max P/E frequencies per generation: M1 E 2064/P 3228 MHz, M2 E 2424/P 3696, M3 E 2748/P 4056, M4 E 2892/P 4512 — [Eclectic Light, 2025‑10‑28](https://eclecticlight.co/2025/10/28/updating-cpu-frequencies-for-apple-silicon-macs). Verified M2 Pro: `powermetrics …` without sudo → `powermetrics must be invoked as the superuser`.
- **Pitfall – perflevel names change:** Mole's source notes that M5 names its two levels "Super" and "Performance" with no "Efficiency" level, so matching the word "performance" mis‑bucketed cores on an 18‑core M5 Pro; Mole now takes perflevel0 = top tier, perflevel1 = next tier by ORDER, not by name — [Mole metrics_cpu.go L162‑185](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_cpu.go).
- Mole reads `sysctl -n hw.perflevel0.logicalcpu hw.perflevel1.logicalcpu` and shows a "12P+4E"-style label — [Mole metrics_cpu.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_cpu.go).
- Verified M2 Pro: `top -l 2 -n 0 -s 1 | grep '^CPU usage'` took 2.35 s wall; sample 1 = `16.11% user, 19.41% sys, 64.47% idle`, sample 2 = `14.31% user, 13.22% sys, 72.45% idle` (samples differ; use the last). The same output gives `Load Avg:` and `PhysMem:` lines.
- Verified M2 Pro: `sysctl -n vm.loadavg` → `{ 4.55 6.46 5.60 }` (instant); `uptime` gives the same load averages plus uptime (13 days).
- Verified M2 Pro: `ps -A -o %cpu= | awk '{s+=$1} END{print s}'` → `136.3` in 0.017 s; this is a sum over processes in "percent of one core", so divide by `hw.ncpu` (12) → ≈11 %. Mole uses `ps -Aceo pcpu` only as a fallback — [Mole metrics_cpu.go L240‑265](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_cpu.go).
- Mole's primary CPU path samples per-core tick counters twice (gopsutil `cpu.Times`) and floors each core's denominator at wall-clock elapsed time because "a parked Apple Silicon core stops accumulating idle ticks", which otherwise reads ~100 % for a mostly-sleeping core (Mole issue #1237) — [Mole metrics_cpu.go L300‑330](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_cpu.go).

### Inferences
- Bash can't call `host_processor_info()`, so per‑core % needs either sudo `powermetrics --samplers cpu_power` (gives per-core residency/frequency) or a compiled helper. Recommend: show **total** CPU % only (top 2nd sample or ps/ncpu), plus load average relative to core count.
- Description string should be generated: `"${p}P + ${e}E"` from `hw.perflevel0/1.physicalcpu` when `hw.nperflevels` ≥ 2; otherwise `"${hw.physicalcpu} cores / ${hw.logicalcpu} threads"` (Intel, hyper-threading). Label the tiers by order, not by `hw.perflevelN.name`, or print the name verbatim.
- `top -l 1` alone is unreliable for CPU% (first sample differs from steady state — verified differing values above); always `-l 2` and take the last block.
- Intel `machdep.cpu.brand_string` gives e.g. "Intel(R) Core(TM) i7-…" (INFERENCE from common knowledge; not run). Brand string on AS is just "Apple M2 Pro" — no core counts.

### Gaps
- UNKNOWN: whether `hw.nperflevels` / `hw.perflevel*` exist on Intel Macs (probably absent → must fall back); not testable here.
- UNKNOWN: exact `machdep.cpu.brand_string` strings on M5-family (Mole only documents perflevel naming).
- No sudo-free stock source of current CPU frequency on AS found.

## 2. GPU: name, core count, VRAM, utilisation

### Takeaway
On Apple Silicon, one sudo‑free ~10 ms call — `ioreg -rc IOAccelerator -d1` — gives the chip name, `gpu-core-count` and live `PerformanceStatistics` (`Device Utilization %`, `In use system memory`). `system_profiler SPDisplaysDataType` gives name/core count/Metal but is slower and static. On Intel the same IOAccelerator class works but keys differ (`Device Utilization %` or `GPU Activity(%)`), there may be two GPUs (iGPU + AMD dGPU), and VRAM comes from system_profiler; no core count.

### Cited Findings
- Verified M2 Pro: `ioreg -rc AGXAccelerator -d1` and `ioreg -rc IOAccelerator -d1` (IOClass `AGXAcceleratorG14X`) → `"model" = "Apple M2 Pro"`, `"gpu-core-count" = 19`, `"PerformanceStatistics" = {… "Device Utilization %"=18, "Renderer Utilization %"=17, "Tiler Utilization %"=18, "In use system memory"=675037184, "Alloc system memory"=4127637504 …}`; no sudo, ioreg calls ≈0.01 s.
- Verified M2 Pro: `system_profiler SPDisplaysDataType` → `Chipset Model: Apple M2 Pro`, `Total Number of Cores: 19`, `Vendor: Apple (0x106b)`, `Metal Support: Metal 3`; no VRAM line on AS (unified memory).
- exelban/stats reads `IOAccelerator` services and takes `"Device Utilization %"` falling back to `"GPU Activity(%)"`, plus `Renderer/Tiler Utilization %`; identifies Intel/AMD/NVIDIA by IOClass and PCI vendor-id (Intel `0x8086`, AMD `0x1002`) — [stats Modules/GPU/reader.swift L22‑24, L138‑153](https://github.com/exelban/stats/blob/master/Modules/GPU/reader.swift).
- Intel iGPU utilisation from IOAccelerator can report >100 % — [stats issue #649](https://github.com/exelban/stats/issues/649).
- Pitfall: `ioreg -d 1 -k PerformanceStatistics` without rooting at the accelerator class matches a shallow always‑zero entry; root at IOAccelerator (`-r -c IOAccelerator -d 1`), AGXAccelerator conforms to IOAccelerator "on every Apple Silicon generation" — [lilbee apple.py](https://lilbee.sh/coverage/z_a19907c37c2c862e_apple_py.html). `ioreg -c IOGPU -d 1` gave nothing on an M4 Max — [llama-swap discussion #814](https://github.com/mostlygeek/llama-swap/discussions/814).
- Mole uses `system_profiler -json SPDisplaysDataType` (cached 10 min) for static info and `powermetrics --samplers gpu_power -i 500 -n 1` (parsing `GPU HW active residency:`) for usage, which needs root and returns -1 otherwise — [Mole metrics_gpu.go L94‑196](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_gpu.go).

### Inferences
- Recommend for "GPU snapshot": AS → `ioreg -rc IOAccelerator -d1`, parse `"model"`, `"gpu-core-count"`, `"Device Utilization %"=N`, `"In use system memory"=bytes` (show "N cores · X% busy · Y GB in use"); Intel → loop all IOAccelerator entries, show model name (from system_profiler `Chipset Model` + `VRAM (Total)`/`VRAM (Dynamic, Max)`), utilisation if key present (clamp to 100 %), and omit core count.
- Replace hard-coded "19 cores" with the parsed `gpu-core-count`; on Intel show "Intel UHD 630 + Radeon Pro 5500M"-style names instead.
- Parse with `grep -oE '"Device Utilization %"=[0-9]+'` (verified works) — the PerformanceStatistics dict is one line.

### Gaps
- UNKNOWN (not runnable here): exact Intel `system_profiler SPDisplaysDataType` VRAM field names on macOS 26, and whether Intel iGPU exposes `Device Utilization %` vs only `GPU Activity(%)`.
- UNKNOWN: whether `gpu-core-count` key name is unchanged on M4/M5 (lilbee says AGXAccelerator persists; core-count key itself not confirmed for newest chips).

## 3. Memory: Activity Monitor formulas, pressure, swap

### Takeaway
Activity Monitor's "Memory Used" ≈ App Memory + Wired + Compressed, where App ≈ anonymous − purgeable; "Cached Files" ≈ file‑backed + purgeable. The current header formula (active + wired + compressor) undercounts App Memory because it omits inactive anonymous pages. Memory pressure should come from `sysctl kern.memorystatus_vm_pressure_level` (1/2/4) — not from parsing `memory_pressure` text — and `kern.memorystatus_level` = "free %" shown by `memory_pressure`. Swap from `sysctl vm.swapusage`. All sudo‑free and instant, identical on Intel and AS except page size (4 KB on Intel vs 16 KB on AS — always parse it).

### Cited Findings
- Apple: Memory Used = RAM in use, split into App Memory, Wired Memory (must stay in RAM), Compressed; Cached Files = files cached into unused memory; "Memory pressure is determined by the amount of free memory, swap rate, wired memory, and file cached memory" — [Apple Support – View memory usage](https://support.apple.com/guide/activity-monitor/view-memory-usage-actmntr1004/mac); green/yellow/red meaning — [Apple Support – Check if your Mac needs more RAM](https://support.apple.com/guide/activity-monitor/check-if-your-mac-needs-more-ram-actmntr34865/mac).
- exelban/stats formula (from `host_statistics64`, same counters as vm_stat): `used = active + inactive + speculative + wired + compressed − purgeable − external`; `app = used − wired − compressed`; `cache = purgeable + external`; pressure from `kern.memorystatus_vm_pressure_level` (2 = warning, 4 = critical, else normal); pressure % = 100 − `kern.memorystatus_level`; swap from `vm.swapusage` — [stats Modules/RAM/readers.swift L48‑102](https://github.com/exelban/stats/blob/master/Modules/RAM/readers.swift).
- Mole: pressure from `sysctl -n kern.memorystatus_vm_pressure_level` (1 normal, 2 warn, 4 critical = DISPATCH_MEMORYPRESSURE_*), because "the memory_pressure tool prints page counters and a free percentage but never names the level" (Mole #1963); Cached = vm_stat `File-backed pages` × page size; used% from gopsutil — [Mole metrics_memory.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_memory.go).
- User measurement: App+Wired+Compressed computed from vm_stat is consistently ~1 GB more than Activity Monitor's Memory Used; App+Wired+Compressed+Cached = Physical − Free — [MacRumors forum](https://forums.macrumors.com/threads/quick-question-about-ram-in-activity-monitor.2396895) (forum observation, not Apple-confirmed).
- Verified M2 Pro (one snapshot, page size 16384): `vm_stat` → free 3072, active 501036, inactive 497896, speculative 1757, wired 206880, purgeable 1778, File-backed 237105, Anonymous 763584, occupied by compressor 835825; swapins 150911 / swapouts 563119. Stats formula → 1,804,511 pages ≈ 27.5 GiB used; current macopt header formula (active+wired+compressor) → 1,543,741 pages ≈ 23.6 GiB; `top` PhysMem said `31G used (3162M wired, 13G compressor), 71M unused` (top's "used" includes file cache).
- Verified M2 Pro: `sysctl -n kern.memorystatus_level` → 48 and `memory_pressure | tail` → `System-wide memory free percentage: 48%` (same number); `kern.memorystatus_vm_pressure_level` → 2 (warn) at that moment; `sysctl -n vm.swapusage` → `total = 5120.00M  used = 4122.38M  free = 997.62M  (encrypted)`; `hw.memsize` = 34359738368; `hw.pagesize` = 16384.

### Inferences
- Recommended bash (one `vm_stat` call, awk): parse page size from line 1; `app = (anonymous − purgeable)`; `used = app + wired + compressor_occupied`; `cached = file_backed + purgeable`; show "Used X / Total (App A · Wired W · Compressed C) · Cached F · Swap S · Pressure Normal/Warn/Critical". Using `Anonymous pages` (exists in vm_stat on 13.2, verified) is equivalent to stats' `active+inactive+speculative − external` only approximately — INFERENCE; either is far closer to Activity Monitor than active+wired+compressor.
- Health hint should use pressure level + swap usage, not "% used" (high used % is normal on macOS because of caching — consistent with Apple's "free memory doesn't necessarily improve performance").
- `memory_pressure` (no args) is fine for display but slow-ish/verbose; prefer the sysctls.

### Gaps
- Apple does not publish Activity Monitor's exact formula; the ~1 GB discrepancy source is UNKNOWN.
- UNKNOWN: whether `Anonymous pages`/`File-backed pages` lines exist in vm_stat on very old macOS (≤10.x) — irrelevant for supported versions but unverified.

## 4. Disk: APFS free space, purgeable, SMART / NVMe

### Takeaway
On macOS 11+ `/` is a sealed read‑only system snapshot; `df -k /` "Used" shows only the ~9 GB system volume, but its Size and Avail are the APFS container's, so `total − avail` (the new header's formula) correctly gives container usage (all volumes). Neither `df` nor `diskutil` counts purgeable space as free (Finder does). SMART: `diskutil info / | SMART Status` or `system_profiler SPNVMeDataType` (≈0.2 s) give only Verified/Failing — no wear/TBW on stock tools.

### Cited Findings
- Verified M2 Pro: `df -k /` → `/dev/disk3s1s1 482797652 8735924 248747532 4% … /` (Used ≈ 8.7 GB, Capacity 4 % — misleading); `/System/Volumes/Data` → Used 214643400, same Avail 248747532. Total−Avail = 234,050,120 KB ≈ 239.7 GB, matching `diskutil apfs list` "Capacity In Use By Volumes: 239665291264 B (48.5% used)" and Avail = "Container Free Space: 254.7 GB".
- Verified M2 Pro: `diskutil info /` (≈0.11 s) → `Device Identifier: disk3s1s1`, `This disk is an APFS Volume Snapshot`, `Container Total Space 494.4 GB`, `Container Free Space 254.7 GB`, `SMART Status: Verified`, `Protocol: Apple Fabric`, `Solid State: Yes`; machine-readable: `diskutil info -plist / | plutil -extract APFSContainerFree raw -` → `254718251008`, `… SMARTStatus raw -` → `Verified`.
- Verified M2 Pro: `system_profiler SPNVMeDataType` (≈0.2 s) → `Model: APPLE SSD AP0512Z`, `S.M.A.R.T. status: Verified`, `TRIM Support: Yes`.
- Mole corrects APFS usage in three tiers: (1) Finder via `osascript -e 'tell application "Finder" to return {free space of startup disk, capacity of startup disk}'` — includes purgeable and local snapshots, matches Finder's "X of Y used", but "can raise a TCC Automation prompt" (cached 2 min, 5 s timeout); (2) `diskutil info -plist` `APFSContainerFree`; (3) raw statfs. Purgeable = Finder free − statfs free — [Mole metrics_disk.go L413‑500](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_disk.go). Mole maps diskutil SMART strings verified/failing/not supported — same file L314‑318.
- Mole health: disk "critical" = ≥90 % used AND <30 GB free; SMART failing caps the health score at 44 — [Mole metrics_health.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_health.go).

### Inferences
- Keep the header's `df -k /` total−avail (verified correct, ~instant). Add "SMART: Verified" via `diskutil info -plist /` (no sudo). Skip Finder/osascript purgeable (TCC prompt is unacceptable in a CLI optimizer) or label free space as "free (excl. purgeable)".
- Intel Macs with T2/NVMe or SATA SSD: `diskutil info / | SMART Status` should work the same; Fusion/HDD Intel Macs may show different Protocol (INFERENCE).

### Gaps
- No stock, sudo‑free tool exposes NVMe wear % / data written on Apple SSDs (smartctl is third-party). UNKNOWN whether `system_profiler SPNVMeDataType` adds wear fields on newer macOS.

## 5. Battery: ioreg AppleSmartBattery, pmset, system_profiler

### Takeaway
Use `pmset -g batt` (instant) for %/source/charging and `ioreg -rn AppleSmartBattery` (≈0.01 s) for cycles, design/nominal/raw capacity, temperature. **On Apple Silicon `MaxCapacity` and `CurrentCapacity` are percentages (MaxCapacity = 100), not mAh**, so health must be computed from `NominalChargeCapacity` or `AppleRawMaxCapacity` ÷ `DesignCapacity`; on Intel `MaxCapacity` is mAh. The value Apple shows ("Maximum Capacity: 82%") is available directly from `system_profiler SPPowerDataType` (≈0.07–0.5 s).

### Cited Findings
- Verified M2 Pro (`ioreg -rn AppleSmartBattery -d1`): `CurrentCapacity=80`, `MaxCapacity=100`, `AppleRawCurrentCapacity=5230`, `AppleRawMaxCapacity=6855`, `NominalChargeCapacity=7099`, `DesignCapacity=8694`, `CycleCount=271`, `DesignCycleCount9C=1000`, `Temperature=3034`, `VirtualTemperature=3019`, `IsCharging=No`, `ExternalConnected=Yes`, `FullyCharged=No`, `Voltage=12007`, `Amperage=0`, `AvgTimeToEmpty=65535`, `PermanentFailureStatus=0`; also `BatteryData` and `AdapterDetails` dicts.
- Verified M2 Pro: `system_profiler SPPowerDataType` → `State of Charge (%): 80`, `Cycle Count: 271`, `Condition: Normal`, `Maximum Capacity: 82%`. 82 % = round(7099/8694 = 81.65 %) i.e. Nominal÷Design; Raw÷Design = 78.8 %.
- Verified M2 Pro: `pmset -g batt` → `Now drawing from 'AC Power'` / `-InternalBattery-0 (id=…) 80%; AC attached; not charging present: true`; `pmset -g rawbatt` → `Cap=80: FCC=100; Design=8694; … Cycles=271/1000`.
- Mole: "MaxCapacity is intentionally ignored: on Apple Silicon it is the denominator of the current charge percentage and is normally 100, not a battery-health measurement"; prefers system_profiler's Maximum Capacity, else AppleRawMaxCapacity (claims NominalChargeCapacity "includes a buffer and can read high"), else Nominal; Temperature is centi-°C (/100) — [Mole metrics_battery.go L272‑296, L413‑421](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_battery.go). Mole also reads `ioreg -rc AppleSmartBatteryPack -l` when top-level Temperature is missing on some releases (L381‑388).
- exelban/stats: `maxCapacity = isARM ? AppleRawMaxCapacity : MaxCapacity` (fallback NominalChargeCapacity), health = 100·max/design capped at 100; temperature = `Temperature`/100 — [stats Modules/Battery/readers.swift L121‑153, L224‑237](https://github.com/exelban/stats/blob/master/Modules/Battery/readers.swift).
- Mole health labels: capacity <60 % → "Service Soon"; cycles >1000 or capacity <80 % → "Fair"; comment: Apple rates current MacBook batteries for 1000 cycles at 80 % — [Mole metrics_health.go L45‑50, L228‑241](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_health.go).

### Inferences
- Conflict: Mole/stats prefer AppleRawMaxCapacity (→ 79 %), but Apple's own displayed number on this Mac matches NominalChargeCapacity (→ 82 %). To match what users see in System Settings, prefer `system_profiler SPPowerDataType` "Maximum Capacity" (fast enough for a one-shot screen), fall back to Nominal÷Design.
- Intel: `system_profiler SPPowerDataType` historically shows "Full Charge Capacity (mAh)" and "Condition" but may lack "Maximum Capacity" (Mole's fallback logic implies the field can be absent) — INFERENCE; legacy code that reads `MaxCapacity` as mAh is correct only on Intel.
- Desktops (Mac mini/Studio/iMac): no AppleSmartBattery battery → `pmset -g batt` shows no InternalBattery; screen must say "No battery".

### Gaps
- UNKNOWN: exact Intel macOS 26 SPPowerDataType field list (not testable).
- UNKNOWN: which macOS releases drop top-level `Temperature` (Mole only says "some").

## 6. Temperature / fans / thermal state

### Takeaway
Without third-party tools there is **no sudo‑free CPU/GPU temperature on either platform**. Intel: `sudo powermetrics --samplers smc` gives CPU die temp + fan RPM; `pmset -g therm` (no sudo) gives CPU speed limit. Apple Silicon: `smc` sampler doesn't exist; `sudo powermetrics --samplers thermal` gives only "pressure level" (Nominal/Moderate/Heavy/Trapping/Sleeping); `pmset -g therm` prints only "no warning recorded" notes. The only sudo‑free number is battery temperature from ioreg. iStats (Ruby gem, needs `sudo gem install`) doesn't work on AS and should be removed.

### Cited Findings
- On Apple Silicon `sudo powermetrics --samplers smc` → `powermetrics: unrecognized sampler: smc` (run on M2 Max Mac Studio, macOS 26.2, 22 Oct 2026); AS sampler list: tasks, battery, network, disk, interrupts, cpu_power, thermal, sfi, gpu_power, ane_power; `powermetrics --help` lists samplers without sudo; thermal levels per OSThermalNotification.h: Nominal, Moderate, Heavy, Trapping, Sleeping; `pmset -g therm` "shows thermal conditions that affect CPU speed. Not available on all platforms" and on Intel reports a CPU speed limit (100 = full speed); CPU speed limit not available on AS — [Plumby guide](https://plumby.app/guides/monitor-cpu-temperature-mac) (vendor blog, but with dated test and man-page quotes). Same `unrecognized sampler: smc` on M2 Max — [Ask Different](https://apple.stackexchange.com/questions/476056/how-to-check-die-temperatures-on-an-apple-silicon-mac); osx-cpu-temp returns 0.0 °C on AS — [zackwag blog](https://blog.zackwag.com/getting-cpu-temperature-from-the-cli-on-apple-silicon).
- Verified M2 Pro (no sudo): `pmset -g therm` → three lines "Note: No thermal warning level has been recorded / No performance warning level … / No CPU power status …"; `powermetrics` without sudo → "must be invoked as the superuser".
- Eclectic Light (quoted): on Apple Silicon temperature "isn't a good way to monitor" thermal strain; thermal pressure is the recommended indicator — via [Plumby guide](https://plumby.app/guides/monitor-cpu-temperature-mac) (secondary quote).
- AS die temperatures are readable by apps via private IOReport/AppleSMC/HID APIs (e.g. swift-soc-metrics "sudoless … die temperature via the private IOReport framework + AppleSMC") — [Swift Package Index](https://swiftpackageindex.com/GoodOlClint/swift-soc-metrics); Stats notes sensors are per-cluster thermal zones and Apple changes keys per chip — via [Plumby guide](https://plumby.app/guides/monitor-cpu-temperature-mac).
- Mole: battery temp from `ioreg -rn AppleSmartBattery` `Temperature`/100; fan speed parsed from cached system_profiler output; reads AppleSMC via IOKit (purego Dlopen) for desktop power on arm64; comment: "Do not synthesize CPU temperature from battery sensors or cpu_thermal_level" — [Mole metrics_battery.go L346‑393](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_battery.go), [metrics_power_darwin_arm64.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_power_darwin_arm64.go).
- Verified M2 Pro: battery `Temperature=3034` → 30.3 °C, `VirtualTemperature=3019`.
- iStats doesn't work on Apple Silicon — github.com/Chris911/iStats/issues/101 (from the task brief; not re-fetched).

### Inferences
- Recommend: no "Temperature" screen as a default item. Optionally a "Thermal" line: AS → "Thermal: no throttling recorded" from `pmset -g therm` + battery °C; with an opt‑in sudo action `sudo powermetrics -n 1 -i 1000 --samplers thermal` → parse `Current pressure level: …`. Intel → `pmset -g therm` (CPU_Speed_Limit) no sudo; opt-in `sudo powermetrics -n 1 --samplers smc` → `CPU die temperature`, `Fan:` lines.
- Remove `sudo gem install iStats` (installs third-party software, needs sudo, breaks on AS — violates "stock tools only").

### Gaps
- UNKNOWN where Mole's `CPUTemp` (used in the health score) comes from — not traced in the files read.
- No stock sudo-free fan RPM source verified on AS (system_profiler fan parsing in Mole is unverified on this machine; the M2 Pro MBP printed no fan lines in the fields grepped).

## 7. Network: interface, IP, SSID, throughput

### Takeaway
Interface/IP are reliable everywhere (`route -n get default`, `ipconfig getifaddr`, `scutil --nwi`). Wi‑Fi SSID is no longer reliably obtainable from scripts: `airport` removed in 14.4, `networksetup -getairportnetwork` broken from 15.0, `ipconfig getsummary` returns `<redacted>` from 15.6 (Location-gated). Throughput = deltas of `netstat -ibn` Ibytes/Obytes over 1 s. All sudo‑free.

### Cited Findings
- Verified M2 Pro (13.2, all instant, no sudo): `route -n get default` → `gateway: 192.168.10.1`, `interface: en0`; `ipconfig getifaddr en0` → `192.168.10.44`; `scutil --nwi` lists active IPv4/IPv6 interfaces and reachability; `networksetup -getairportnetwork en0` → `Current Wi-Fi Network: <SSID>`; `ipconfig getsummary en0` → `SSID : …`, `BSSID : …`, `InterfaceType : WiFi`, `LinkStatusActive : TRUE` (both still work on 13.2).
- Verified M2 Pro: `netstat -ibn -I en0` → row `en0 1500 <Link#15> <mac> Ipkts Ierrs Ibytes Opkts Oerrs Obytes Coll` (Ibytes=col 7, Obytes=col 10 on the `<Link#…>` row); a second sample ~seconds later increased both counters.
- `airport` CLI removed in macOS Sonoma 14.4 (Apple points to `wdutil`, which needs sudo and still redacts BSSID); Wi-Fi metadata treated as location data from 14.5; `networksetup -getairportnetwork` disabled in macOS 15 — [DEV Community](https://dev.to/jaisonerick/reading-wi-fi-data-from-go-on-macos-after-apple-removed-airport-19g). macOS 15.0: `networksetup -getairportnetwork en0` → "You are not associated with an AirPort network." while connected; worked on 14.4.1 — [Dan K. Snelson](https://snelson.us/2024/09/determining-a-macs-ssid-like-an-animal); also [Ask Different](https://apple.stackexchange.com/questions/475370/networksetup-getairportnetwork-return-you-are-not-associated-with-an-airport-ne).
- `ipconfig getsummary` SSID returns `<redacted>` as of macOS 15.6; CoreWLAN needs a signed app with location entitlement — [Stack Overflow](https://stackoverflow.com/questions/78994709/how-to-get-the-current-wi-fi-ssid-in-swift-on-macos-sequoia-and-higher); [fastfetch #1874](https://github.com/fastfetch-cli/fastfetch/issues/1874); SSID still unavailable on Tahoe — [Jamf community](https://community.jamf.com/general-discussions-2/how-to-get-the-mac-current-connected-wifi-ssid-name-58738). Heuristic workaround (first entry of `networksetup -listpreferredwirelessnetworks en0` when `ipconfig getsummary` shows active) "might not be reliable" — [powerlevel10k #2894](https://github.com/romkatv/powerlevel10k/issues/2894).
- Mole finds the default interface via `route -n get default`, ignores noise interfaces (`lo, awdl, utun, llw, bridge, gif, stf, xhc, anpi, ap`), flags VPN by `utun/tun/ipsec/ppp`, reads proxy via `scutil --proxy`, byte counters via gopsutil — [Mole metrics_network.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_network.go).

### Inferences
- Replace legacy `netstat -nr` (routing table dump) with: default interface + IP + gateway + (VPN yes/no) + 1 s throughput. Show SSID only if output is non-empty and not `<redacted>`; else "Wi‑Fi (name hidden by macOS privacy)". Don't use `listpreferredwirelessnetworks` heuristic (can name the wrong network).
- Parse netstat by selecting the `<Link#` row for the interface rather than fixed columns across all interfaces (rows without an Address field shift columns — INFERENCE).

### Gaps
- UNKNOWN whether macOS 26/27 changed `netstat -ib` output format (no evidence found either way).

## 8. How Mole (`mo status`) collects metrics and scores health

### Takeaway
Mole is Go: it uses gopsutil (`cpu`, `load`, `mem`, `disk`, `net`) for counters, plus shell‑outs to `sysctl`, `vm_stat`, `ioreg`, `pmset`, `system_profiler` (cached), `diskutil -plist`, `route`, `scutil`, optional `powermetrics` (root) for GPU, `osascript`→Finder for purgeable‑aware disk, and IOKit AppleSMC via purego for desktop power. Health score = 100 minus weighted penalties.

### Cited Findings
- Files: metrics_cpu/gpu/memory/disk/network/battery/hardware/health/power_darwin_arm64.go etc. — [Mole cmd/status](https://github.com/tw93/Mole/tree/main/cmd/status).
- Hardware: `system_profiler SPHardwareDataType` and `system_profiler -detailLevel mini SPDisplaysDataType` (refresh rate) — [metrics_hardware.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_hardware.go). Battery: `pmset -g batt` for %, `ioreg -rn AppleSmartBattery`, `system_profiler SPPowerDataType -json` (`sppower_battery_cycle_count`, `sppower_battery_health_maximum_capacity`) cached — [metrics_battery.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_battery.go).
- Health score weights: CPU 30, Memory 25, Disk 20, Thermal 15, Disk IO 10. CPU penalty starts >50 %, steep >85 %; memory penalty >70 %, steep >88 %; memory pressure warn −5, critical −15; disk penalty >80 %, steep >93 %; SMART failing caps score at 44; CPU temp penalty 65–85 °C; disk IO 50–150 MB/s; battery danger −5 / warn −2; uptime >7 days −1, >14 days −3; bands Excellent ≥85, Good ≥65, Fair ≥45 — [metrics_health.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_health.go).

### Inferences
- A bash port of the score is feasible with the sudo-free inputs above (CPU %, mem pressure + used, disk %, SMART, battery health, uptime); drop the thermal component on AS (no stock sudo-free CPU temp) and redistribute or just omit.
- Mole's "memory used %" penalty from gopsutil is arguably noisy on macOS; weighting pressure level more heavily is closer to Apple's guidance (INFERENCE).

### Gaps
- Mole's view.go/collection.go (refresh cadence, caching TTLs other than GPU 10 min / Finder 2 min) not read.

## 9. Recommendation: what each Monitoring screen should show (and commands)

### Takeaway
Every screen can be built from sudo‑free, sub‑second commands except CPU % (≈2 s via `top -l 2`, or instant via `ps`). Branch only where chips truly differ: P/E topology (AS), GPU core count/utilisation keys, battery MaxCapacity semantics, thermal.

### Cited Findings
- Timings verified on M2 Pro: sysctl/vm_stat/ioreg/pmset/df/diskutil info ≈ 0.01–0.11 s; `system_profiler SPHardwareDataType SPDisplaysDataType SPPowerDataType SPNVMeDataType` together 0.53 s real; `system_profiler SPStorageDataType` 0.20 s; `top -l 2 -n 0 -s 1` 2.35 s. (Mole still caches system_profiler output and gives it timeouts — [metrics_battery.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_battery.go), [metrics_gpu.go](https://github.com/tw93/Mole/blob/main/cmd/status/metrics_gpu.go).)

### Inferences
- **CPU snapshot**: name `sysctl -n machdep.cpu.brand_string`; topology AS `hw.perflevel0/1.physicalcpu` → "8P + 4E" (by order), Intel `hw.physicalcpu`/`hw.logicalcpu` → "6 cores / 12 threads"; load `sysctl -n vm.loadavg` (+ "÷ ncpu"); CPU % = last `CPU usage:` line of `top -l 2 -n 0 -s 1` (user/sys/idle); top 5 processes `ps -Aceo pid,pcpu,comm -r | head -6`. No frequency (or Intel-only "base X GHz" from `hw.cpufrequency`/1e9, labelled nominal).
- **GPU snapshot**: `ioreg -rc IOAccelerator -d1` → model, `gpu-core-count` (AS), `Device Utilization %` (clamp ≤100), `In use system memory` (AS); Intel add `system_profiler SPDisplaysDataType` Chipset Model + VRAM per GPU.
- **Memory**: one `vm_stat` + `sysctl -n hw.memsize kern.memorystatus_vm_pressure_level kern.memorystatus_level vm.swapusage` → Used (App+Wired+Compressed), Cached, Swap used/total, Pressure level, "free %". Fix header formula to App(=anonymous−purgeable)+wired+compressor.
- **Battery**: `pmset -g batt` (%, AC/battery, charging, time remaining) + `ioreg -rn AppleSmartBattery` (CycleCount, Temperature/100, ExternalConnected, IsCharging) + health = `system_profiler SPPowerDataType` "Maximum Capacity"/"Condition", fallback NominalChargeCapacity÷DesignCapacity on AS, MaxCapacity÷DesignCapacity on Intel. "No battery" on desktops.
- **(Optional) Disk**: `df -k /` total−avail (already correct) + `diskutil info -plist /` SMARTStatus.
- **(Optional) Network**: `route -n get default` + `ipconfig getifaddr <if>` + 1 s `netstat -ibn -I <if>` delta; SSID only when not redacted.
- **Temperature**: drop as a default item; at most "thermal throttling: none recorded" via `pmset -g therm` and battery °C; sudo powermetrics only as an explicit opt-in.
- Fix i18n strings `K_it_cpum_d`, `K_r_cpum`, `K_it_gpum_d` (src/i18n/{en,vi,zh}.sh) to be filled at runtime instead of the hard-coded "8P + 4E" / "19 cores".

### Gaps
- None of the Intel paths could be executed here; an Intel macOS 15/26 test run is needed for: hw.perflevel absence, IOAccelerator utilisation keys, SPPowerDataType fields, SPDisplaysDataType VRAM fields, `pmset -g therm` output.
