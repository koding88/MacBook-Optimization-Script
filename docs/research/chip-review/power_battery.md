# Power & Battery trên Intel vs Apple Silicon (đến macOS 27, 11/2026): ma trận hỗ trợ và đề xuất chế độ

> Bối cảnh phiên bản: macOS 26 Tahoe là bản cuối cho Intel; macOS 27 "Golden Gate" (phát hành 09/2026) chỉ chạy Apple Silicon — [Mac-Forums trích Apple](https://www.mac-forums.com/threads/macos-tahoe-last-release-for-intel-based-macs.380348), [macos-tahoe.com](https://macos-tahoe.com), [mezha.ua](https://mezha.ua/en/news/macos-tahoe-stane-ostannoyu-versiyeyu-z-pidtrimkoyu-intel-mac-308633/amp) (nguồn thứ cấp; chưa đọc trang Apple gốc).
>
> Máy kiểm chứng tại chỗ (chỉ lệnh đọc, không sudo): `Mac14,10`, Apple M2 Pro, macOS 13.2 (22D49). Ghi là "LOCAL" bên dưới.

## 1. Các khóa pmset theo chip / loại máy / phiên bản macOS

### Takeaway
Bộ khóa pmset trên Apple Silicon nhỏ hơn hẳn Intel (không có `autopoweroff`, `standbydelayhigh/low`, `halfdim`, `sms`, `gpuswitch`), và **tên khóa chế độ năng lượng không cố định**: máy không có High Power Mode dùng `lowpowermode 0/1`, còn máy có High Power Mode (và theo báo cáo là cả macOS 26.x) dùng `powermode` (0 = Automatic, 2 = High; 1 = Low theo suy luận). Script phải đọc `pmset -g cap` / `pmset -g custom` để phát hiện khóa, không được viết cứng.

### Cited Findings
**Cơ chế chung (man pmset)**
- `-a` = tất cả, `-b` = pin, `-c` = sạc (wall power), `-u` = UPS; giá trị 0 phút cho `sleep`/`disksleep`/`displaysleep` = không bao giờ; **phải chạy bằng root để đổi**. Lệnh đọc (`-g`, `-g cap`, `-g custom`, `-g batt`, `-g therm`, `-g assertions`) không cần sudo — LOCAL `man pmset` (macOS 13.2); [ss64](https://ss64.com/mac/pmset.html); [Eclectic Light](https://eclecticlight.co/2017/01/20/power-management-in-detail-using-pmset).
- `restoredefaults` — "Restores power management settings to their default values" — LOCAL `man pmset`.
- `noidle` bị deprecated, man page khuyên dùng `caffeinate(8)` — LOCAL `man pmset`.
- `networkoversleep`: "This setting is not used by all platforms; **changing its value is unsupported**" — LOCAL `man pmset`. (Legacy `optimize_power` đang ghi `networkoversleep 0`.)
- `lessbright` = giảm nhẹ độ sáng khi chuyển sang nguồn này; `halfdim` = mức nửa sáng trước khi tắt màn hình; `sms` = Sudden Motion Sensor đỗ đầu đọc ổ cứng; `proximitywake` = "On supported systems", đánh thức theo thiết bị cùng iCloud — LOCAL `man pmset`.
- `hibernatemode` hỗ trợ 0/3/25; mặc định 0 trên desktop, 3 trên laptop; 25 chỉ đặt được qua pmset. Muốn tắt hẳn ảnh hibernate phải để `hibernatemode`, `standby`, `autopoweroff` đều 0. `standbydelayhigh/low` theo ngưỡng `highstandbythreshold` (mặc định 50%). `autopoweroff` là triển khai Lot 6 (EU ErP) "on supported platforms" — LOCAL `man pmset`; [dssw.co.uk](https://www.dssw.co.uk/reference/pmset).
- `gpuswitch` xuất hiện trong `pmset -g` của MacBook Pro Intel và "appears to be undocumented" — [Eclectic Light 2017](https://eclecticlight.co/2017/01/20/power-management-in-detail-using-pmset).

**LOCAL – M2 Pro, macOS 13.2 (AC)**
- `pmset -g cap` (đang cắm sạc) chỉ liệt kê: `displaysleep disksleep sleep womp standby powernap ttyskeepawake hibernatemode hibernatefile tcpkeepalive lowpowermode`. Không có `autopoweroff`, `standbydelay*`, `halfdim`, `sms`, `gpuswitch`, `proximitywake`, `lidwake`, `acwake`, `autorestart`.
- `pmset -g custom` mục **Battery Power** có thêm `lessbright 1` (mục AC thì không) → `lessbright` có tồn tại trên AS nhưng chỉ cho pin; `pmset -g cap` chỉ phản ánh nguồn điện hiện tại nên không thấy.
- Battery: `womp 0`; AC: `womp 1`; cả hai: `hibernatemode 3`, `standby 1`, `powernap 0`, `tcpkeepalive 1`, `ttyskeepawake 1`, `networkoversleep 0`, `lowpowermode 0`.

**Low Power Mode (`lowpowermode`)**
- Ra mắt ở macOS Monterey 12 cho laptop: MacBook (Early 2016+) và MacBook Pro (Early 2016+) theo Apple; EveryMac/Wikipedia ghi thêm MacBook Air (2018+) — [OWC Rocket Yard](https://eshop.macsales.com/blog/78839-how-to-enable-low-power-mode-in-macos-monterey); [EveryMac](https://everymac.com/mac-answers/macos-12-monterey-faq/macos-monterey-macos-12-compatbility-list-system-requirements.html); [Wikipedia macOS Monterey](https://en.wikipedia.org/wiki/MacOS_Monterey).
- Lệnh CLI: `sudo pmset -a lowpowermode 1|0`; đọc: `pmset -g | grep lowpowermode`; người dùng báo iMac High Sierra và MacBook Air 2015 (Monterey) không hỗ trợ, kiểm bằng `pmset -g cap` — [OSXDaily](https://osxdaily.com/2022/03/30/enable-low-power-mode-mac-command-line).
- Từ Ventura, chọn Low Power / Automatic / High Power riêng cho "On battery" và "On power adapter" (tương ứng `-b`/`-c`); từ Sequoia 15.1 có trong Control Center; Sequoia 15.1+ Low Power Mode còn giảm tiếng quạt và giảm điện cho máy luôn bật trên: Mac Studio 2025+, Mac mini 2024+, iMac 2024+, MacBook Air 2024+, MacBook Pro 2024+, MacBook Pro 2021–2023 chip Max, Mac Studio 2023 (15.3+), Mac mini 2023 (15.1+), iMac 24" 2023 (15.1+) — [Apple 101613](https://support.apple.com/en-us/101613) (Published 05/11/2026).

**High Power Mode / khóa `powermode`**
- Apple (11/2026): High Power Mode có trên Mac Studio 2026, Mac mini 2024+ chip Pro, MacBook Pro 2024+ chip Pro hoặc Max, MacBook Pro 2021–2023 chip Max; MBP 14" M4/M5 Pro nên dùng sạc 96W — [Apple 101613](https://support.apple.com/en-us/101613).
- Mâu thuẫn với bài cũ: MacRumors ghi M1 Max/M2 Max chỉ bản 16" mới có HPM, M3 Max có cả 14"/16", và M1/M2/M3 Pro không có — [MacRumors](https://www.macrumors.com/how-to/high-power-mode-macbook-pro). Trang Apple hiện tại gộp "2021 through 2023 with Max chip" mà không tách 14"/16".
- `pmset -g custom` hiển thị `powermode 2` cho AC khi chọn High Power — [Apple Developer Forums 835131](https://developer.apple.com/forums/thread/835131) (qua đoạn trích của công cụ tìm kiếm; trang bị chặn khi fetch). Cùng thread: `system_profiler SPPowerDataType` có trường `High Power Mode: No/Yes` (có thể sai sau Migration Assistant).
- Script thử trên MBP M5 Max, macOS 26.6.2: `sudo pmset -a powermode "$mode"`, reset bằng `sudo pmset -a powermode 0` (= Automatic); "Elsewhere pmset rejects powermode 2" — [gist jmozgawa](https://gist.github.com/jmozgawa/7acfe630799d1ac4f967f0031a73ca04).
- Báo lỗi trên MBP M4 Pro, macOS 26.7.1: `pmset -g custom` **không có dòng `lowpowermode`**, chỉ có `Battery Power: powermode 0`, `AC Power: powermode 2` — [Insomnia issue #69](https://github.com/krishhgg/Insomnia/issues/69).
- `pmset -g` có `powermode 2` (không có `lowpowermode`) trên một máy ở Ask Different — [Ask Different 478428](https://apple.stackexchange.com/questions/478428/how-do-i-remove-system-wide-power-settings-from-pmset-g-output).
- Ngược lại, một app dùng `pmset -b powermode X` bị hỏng và phải đổi về `lowpowermode` trên máy của họ — [danielalanbates/battery-saver FIXES_APPLIED.md](https://github.com/danielalanbates/battery-saver/blob/main/FIXES_APPLIED.md). → Cả hai tên khóa đều tồn tại tùy máy.

**Power Nap**
- Trang trợ giúp Apple về desktop (trích trên HN): "This option is only available on Intel-based Mac computers"; người dùng cho biết trên Apple Silicon không hiện trong UI nhưng vẫn `sudo pmset -a powernap 1` được — [Hacker News](https://news.ycombinator.com/item?id=44746530). LOCAL: `powernap` có trong `pmset -g cap` của M2 Pro.

### Inferences
- Ma trận khóa (đề xuất, cần phát hiện runtime bằng `pmset -g cap` trên mỗi nguồn điện):

| Khóa | Intel laptop (non-T2/T2) | Intel desktop | AS laptop | AS desktop |
|---|---|---|---|---|
| displaysleep / disksleep / sleep | Có | Có | Có (LOCAL) | Có (suy luận) |
| womp | Có | Có | Có (LOCAL) | Có |
| lowpowermode | Monterey 12+, MBP/MB 2016+, MBA 2018+ | Không (trừ ngoại lệ không rõ) | Có nếu máy không có HPM (LOCAL) | Mac mini/iMac 2023+, Studio 2023+ (Sequoia 15.1/15.3+) |
| powermode 0/1/2 | Không | Không | Máy có HPM; báo cáo cho thấy cả M4 Pro/26.x | Mac mini Pro 2024+, Studio 2026 |
| lessbright | Có | — | Chỉ `-b` (LOCAL custom) | — |
| halfdim | Có (Eclectic Light 2017 ví dụ) | Có | Không thấy (LOCAL) | UNKNOWN |
| sms | Chỉ máy có HDD | Chỉ HDD | Không | Không |
| gpuswitch | Chỉ MBP 2 GPU | Không | Không | Không |
| standby / hibernatemode | Có | Có | Có (LOCAL: 1 / 3) | Có |
| standbydelayhigh/low, autopoweroff | Có (tùy model) | Có | Không (LOCAL) | UNKNOWN (có lẽ không) |
| powernap | Có | Có | Có trong cap, ẩn UI desktop | Có trong cap (suy luận) |
| tcpkeepalive, ttyskeepawake | Có | Có | Có (LOCAL) | Có |
| proximitywake | Tùy model | Tùy model | Không thấy (LOCAL) | UNKNOWN |
| networkoversleep | Hiện ra nhưng "unsupported to change" | như trái | như trái | như trái |

- Toggle legacy (`lowpowermode` + `lessbright 1` + `halfdim 1` với `-a`) sẽ không đúng trên AS: `halfdim` không tồn tại; `lessbright` chỉ áp dụng cho pin → nên dùng `-b`. Trên máy HPM/macOS 26+, đọc `lowpowermode` có thể ra rỗng → toggle legacy sẽ luôn rơi vào nhánh "bật".
- Ánh xạ `powermode`: 0 = Automatic, 2 = High Power đã có nguồn; 1 = Low Power là **suy luận** (Insomnia đọc Low Power từ `powermode`, Apple chỉ có 3 lựa chọn).
- `Mac14,10` là MacBook Pro 16" M2 Pro (2023) theo hiểu biết của tôi (chưa kiểm chứng bằng nguồn) → không có HPM, khớp với việc máy dùng `lowpowermode`.

### Gaps
- UNKNOWN: phiên bản macOS chính xác mà `pmset` chuyển từ `lowpowermode` sang `powermode`, và việc chuyển đó áp dụng cho mọi máy hay chỉ máy hỗ trợ HPM. Không có tài liệu Apple; `man pmset` (13.2) không nhắc `powermode`.
- UNKNOWN: `pmset -a lowpowermode 1` còn được chấp nhận làm alias trên máy chỉ báo `powermode` hay không (Insomnia nói chưa kiểm write).
- UNKNOWN: Low Power Mode trên M1/M2 Mac mini, iMac M1, Mac Studio M1/M2 (Apple chỉ liệt kê bản có giảm tiếng quạt).
- UNKNOWN: giá trị `gpuswitch` (0/1/2) — không tìm được tài liệu chính thức.
- Chưa đọc `man pmset` của macOS 26/27; chưa kiểm `pmset -g cap` khi chạy pin (không thể rút sạc từ xa).

## 2. Sức khỏe pin & sạc: Optimized Charging, Battery Health Management, Charge Limit, công cụ bên thứ ba, đọc read-only

### Takeaway
Giới hạn sạc chính chủ chỉ có trên **Apple Silicon + macOS Tahoe 26.4+** (80–100%, qua System Settings/Shortcuts, không có lệnh pmset). Trên AS, bclm/SMC đã hỏng từ macOS 15 (khóa bị chặn bằng entitlement); trên Intel bclm vẫn chạy được (báo cáo đến 15.7.5). Script bash nên **chỉ đọc** sức khỏe pin và hướng người dùng tới cài đặt chính chủ.

### Cited Findings
- Optimized Battery Charging: yêu cầu macOS Big Sur 11+, học thói quen để hoãn sạc quá 80%, hiện "Charging On Hold", có "Charge to Full Now" — [Apple 102338](https://support.apple.com/en-us/102338).
- **Charge Limit**: "Requires macOS Tahoe 26.4 or later and a Mac with Apple silicon"; chọn 80%–100%; sạc đến "within a few percentage points" rồi dừng, hiện "Charged to [%] Limit"; sạc lại khi tụt >5%; thỉnh thoảng vẫn sạc 100% để hiệu chỉnh — [Apple 102338](https://support.apple.com/en-us/102338) (Published 06/04/2026).
- macOS 26.4 beta đưa Charge Limit vào app **Shortcuts** — [AppleInsider](https://appleinsider.com/articles/26/02/17/macos-tahoe-264-adds-a-charge-limit-slider-to-preserve-your-macbook-battery).
- Mâu thuẫn: Chargie viết Sequoia 15.4 đã có charge limit thủ công — [chargie.org](https://chargie.org/macos-26-4-charge-limit-vs-chargie); trái với Apple 102338 (26.4+). Ưu tiên Apple.
- Battery health management (Intel): bật mặc định với macOS Catalina 10.15.5+ trên laptop có cổng Thunderbolt 3; tắt qua "Manage battery longevity" — [Apple 102588](https://support.apple.com/en-us/102588).
- bclm: đọc/ghi BCLM (Intel) / CHWA (AS) vào SMC; Intel nên đặt 77 để hiện 80%; AS chỉ nhận 80 và 100, firmware ≥ 13.0; ghi cần root; `bclm persist` tạo LaunchDaemon; README cảnh báo "does not work on macOS >= 15.0 due to new entitlement enforcement … cannot be circumvented without disabling SIP" — [zackelia/bclm](https://github.com/zackelia/bclm).
- macOS 15 beta 5: `keyNotFound(code: "CHWA")`; khóa mới `CHLS` trả `kIOReturnNotPrivileged`, log kernel "not entitled for key CHLS", tắt SIP cũng không giúp; người dùng báo bclm **vẫn chạy trên Intel MBP 2018, macOS 15.7.5** — [bclm issue #49](https://github.com/zackelia/bclm/issues/49).
- Battery Toolkit (AS-only, đã archive 21/03/2026): cần daemon đặc quyền; phải tắt sleep khi đang sạc để tự ngắt; không kiểm soát được khi máy tắt (sạc lên 100%); yêu cầu tắt Optimized Charging — [mhaeuser/Battery-Toolkit](https://github.com/mhaeuser/Battery-Toolkit).
- AlDente: cần cài "helper"; trên Intel phần cứng tự giữ giới hạn khi ngủ/tắt máy, trên AS phụ thuộc phiên bản Free/Pro — [AppHouseKitchen sleep behavior](https://apphousekitchen.com/aldentes-behavior-for-sleeping-macbooks); [AlDente issue #1802](https://github.com/AppHouseKitchen/AlDente-Battery_Care_and_Monitoring/issues/1802).
- Báo cáo (thứ cấp): trên macOS 27 "the SMC charge-inhibit keys are gone", công cụ `battery` chuyển sang dùng charge limit của macOS (không dưới 80%) — [MacIgniter](https://macigniter.com/blog/macos-27-battery-drain).
- Mole blog: Charge Limit chính chủ đủ nếu chỉ cần dừng ở 80% — [mole.fit](https://mole.fit/blog/aldente-vs-macos-charge-limit).
- Cycle count & giới hạn: System Information > Power; pin giữ tới 80% dung lượng gốc ở số chu kỳ tối đa — [Apple 102888](https://support.apple.com/en-us/102888).
- iStats trên AS: lỗi arch; chạy dưới Rosetta thì báo CPU temp 0.0°C, "Maximum charge 100 mAh" — [iStats #101](https://github.com/Chris911/iStats/issues/101).
- LOCAL `ioreg -rn AppleSmartBattery` (không sudo): `CycleCount 271`, `DesignCycleCount9C 1000`, `DesignCapacity 8694`, `AppleRawMaxCapacity 6855`, `NominalChargeCapacity 7099`, `MaxCapacity 100`, `CurrentCapacity 80`, `AppleRawCurrentCapacity 5230`, `Temperature 3034`.
- LOCAL `system_profiler SPPowerDataType`: Cycle Count 271, Condition Normal, **Maximum Capacity 82%**, State of Charge 80%, kèm System Power Settings AC/Battery (có `LowPowerMode`, `Hibernate Mode`, `Wake on LAN`, `PrioritizeNetworkReachabilityOverSleep`).
- LOCAL `pmset -g batt`: `80%; AC attached; not charging present: true`.

### Inferences
- Trên AS, `MaxCapacity`/`CurrentCapacity` trong ioreg là **phần trăm** (100/80), không phải mAh; mAh thật nằm ở `AppleRaw*`/`NominalChargeCapacity`. Đây là lý do iStats báo "100 mAh". LOCAL: 7099/8694 = 81,7% ≈ "82%" của system_profiler → Maximum Capacity của Apple ≈ `NominalChargeCapacity / DesignCapacity`; còn `AppleRawMaxCapacity / DesignCapacity` = 78,8% (thấp hơn). Trên Intel, `MaxCapacity` là mAh (kiến thức chung, chưa kiểm trên máy Intel) → script phải phân nhánh theo chip.
- `Temperature 3034` có vẻ là centi-độ C → 30,34°C (suy luận, khớp nhiệt độ phòng).
- Cách script làm được mà không cần kext/helper: (a) đọc sức khỏe pin; (b) mở pane: `open "x-apple.systempreferences:com.apple.preference.battery"` (chưa kiểm URL trên 26/27); (c) có thể chạy một Shortcut người dùng tự tạo bằng `shortcuts run "<tên>"` để đổi Charge Limit (suy luận từ việc có action Shortcuts; chưa kiểm). Không nên ghi SMC.
- Intel (≤ macOS 26): giới hạn sạc chỉ qua bclm/AlDente (ghi SMC, cần root/helper) — rủi ro, không nên nhúng vào script; chỉ gợi ý.

### Gaps
- UNKNOWN: tên khóa defaults/plist lưu Charge Limit; có thể đọc/ghi bằng CLI chính chủ không. Không tìm được nguồn.
- UNKNOWN: Charge Limit có hỗ trợ mọi Mac AS (M1 trở lên) hay không — một người dùng báo chạy trên M1 MacBook Air ([bclm #49](https://github.com/zackelia/bclm/issues/49)), Apple chỉ ghi "Mac with Apple silicon".
- Chưa xác minh trực tiếp trên repo `battery` (actuallymentor) thông tin macOS 27 xóa khóa SMC.
- Chưa kiểm `pmset -g rawlog` (chỉ là log stream; bỏ qua để không treo lệnh).

## 3. Hành vi đánh thức / nắp máy: AutoBoot, BootPreference, chống ngủ, caffeinate

### Takeaway
Tắt "tự bật khi mở nắp/cắm sạc" dùng **`AutoBoot` trên Intel 2016+** và **`BootPreference` trên AS laptop với macOS Sequoia 15+** (khôi phục bằng `nvram -d BootPreference`). "Giữ máy thức" nên dùng `caffeinate` (không cần sudo, tự hết khi thoát) thay vì đổi `sleep 0`/`disablesleep`.

### Cited Findings
- AS + macOS 15+: `sudo nvram BootPreference=%00` (chặn cả mở nắp và cắm sạc), `%01` (chỉ mở nắp), `%02` (chỉ cắm sạc); hoàn tác `sudo nvram -d BootPreference` — [Apple 120622](https://support.apple.com/en-us/120622) (qua trích Ask Different và đã có từ brief).
- Intel MacBook Pro 2016+ (Touch Bar): `sudo nvram AutoBoot=%00` tắt boot khi mở nắp/cắm sạc; `sudo nvram AutoBoot=%03` khôi phục; reset NVRAM cũng về mặc định — [OSXDaily](https://osxdaily.com/2017/01/19/disable-boot-on-open-lid-macbook-pro). iFixit: áp dụng MBP 2016+ và MacBook 12" 2017+ — [iFixit](https://www.ifixit.com/Guide/How+to+Disable+Auto+Boot/110034).
- Mâu thuẫn/nhầm lẫn: The Verge hướng dẫn Intel dùng `BootPreference` nhưng hoàn tác bằng `AutoBoot=%03` — [The Verge](https://www.theverge.com/how-to/603919/macbook-auto-power-on-disable-how-to); người dùng MBP 2016 Intel (Sequoia qua OpenCore) báo cả hai cách đều không chạy — [MacRumors forum](https://forums.macrumors.com/threads/how-to-disable-auto-boot-in-macbook-pro-2016-terminal-command-not-working.2476396).
- Trên AS, `auto-boot` (khác `AutoBoot`) đặt false có thể làm máy không boot được — [Ask Different 381626](https://apple.stackexchange.com/questions/381626/how-to-disable-auto-boot-in-macbook-pro-when-the-lid-is-opened).
- LOCAL `nvram -p`: có `auto-boot true`, không có `AutoBoot`/`BootPreference` (M2 Pro, 13.2 — dưới 15 nên BootPreference chưa áp dụng).
- "Prevent automatic sleeping when the display is off" ↔ `sudo pmset -a sleep 0` (nguồn diễn đàn) — [AMD OS X forum](https://forum.amd-osx.com/threads/hackintosh-power-management-for-macos-sonoma-sequoia.5744).
- `pmset disablesleep 1` tạo `SleepDisabled 1` toàn hệ thống — [Ask Different 478428](https://apple.stackexchange.com/questions/478428/how-do-i-remove-system-wide-power-settings-from-pmset-g-output).
- Assertion thấy qua `pmset -g assertions` (LOCAL: Claude/Electron giữ `NoIdleSleepAssertion`; powerd "Prevent sleep while display is on"); man pmset nói tiến trình có thể override cài đặt qua IOKit assertions, xem `caffeinate(8)` — LOCAL.

### Inferences
- Legacy `toggle_auto_boot` (chặn AS hoàn toàn) nên đổi: Intel → `AutoBoot`; AS + `sw_vers` ≥ 15 → `BootPreference`; AS < 15 → "không hỗ trợ". Không cần bắt restart ngay (Apple 120622 không yêu cầu restart — theo đoạn trích; cần đọc lại bản đầy đủ).
- "Keep awake": `caffeinate -dims` (hoặc `-t <giây>`, `-w <pid>`) không cần sudo, an toàn hơn `sleep 0`. Gập nắp vẫn ngủ trừ khi có màn hình ngoài/clamshell; `disablesleep 1` giữ thức khi gập nắp nhưng rủi ro nhiệt nếu bỏ túi → chỉ nên là tùy chọn có cảnh báo và tự hoàn tác.

### Gaps
- UNKNOWN: `AutoBoot` có hoạt động trên Intel non-T2 trước 2016 không (nguồn chỉ nói 2016+ vốn có tính năng auto-boot).
- UNKNOWN: ánh xạ chính xác của checkbox "Prevent automatic sleeping on power adapter when the display is off" trên AS sang pmset (có thể `-c sleep 0`). LOCAL thấy `sleep 1` (AC) kèm `displaysleep 120` nhưng không rõ quan hệ.

## 4. Nhiệt độ / quạt (read-only)

### Takeaway
Trên Apple Silicon không có cách chính chủ nào đọc nhiệt độ CPU bằng độ C: `powermetrics` không có sampler `smc`, chỉ có `thermal` (thermal pressure). Script nên hiển thị `pmset -g therm` (không sudo) và tùy chọn `sudo powermetrics --samplers thermal,cpu_power -n 1`; nhiệt độ pin đọc được qua ioreg.

### Cited Findings
- LOCAL `powermetrics --help` (M2 Pro, 13.2): samplers chỉ có `tasks, battery, network, disk, interrupts, cpu_power, thermal ("thermal pressure notifications"), sfi, gpu_power, ane_power` — **không có `smc`**.
- `powermetrics --samplers smc` trên AS → "unrecognized sampler: smc"; `--samplers thermal` chỉ báo thermal pressure, không có độ; `osx-cpu-temp` trả 0.0°C trên AS — [zackwag blog](https://blog.zackwag.com/getting-cpu-temperature-from-the-cli-on-apple-silicon); [Plumby (M2 Max, macOS 26.2)](https://plumby.app/guides/monitor-cpu-temperature-mac); [Ask Different 476056](https://apple.stackexchange.com/questions/476056/how-to-check-die-temperatures-on-an-apple-silicon-mac).
- Cảm biến AS là `AppleARMPMUTempSensor`/IOHIDEventService, đọc qua API riêng tư `IOHIDEventSystem` — [zackwag blog](https://blog.zackwag.com/getting-cpu-temperature-from-the-cli-on-apple-silicon).
- Trên Intel, sampler `smc` có và in fan speed + CPU die temperature — [Plumby](https://plumby.app/guides/monitor-cpu-temperature-mac).
- `pmset -g therm` không cần admin, báo thermal/performance warning level — [arstech.net](https://arstech.net/check-mac-temperature-fan-speed-apple-silicon). LOCAL: "No thermal warning level has been recorded / No performance warning level … / No CPU power status …".
- Mole: không có giao diện công khai, không cần đặc quyền cho nhiệt độ AS — [mole.fit](https://mole.fit/blog/how-to-check-mac-temperature).
- iStats không chạy native trên AS (issue mở từ 2020, repo không cập nhật ~5 năm) — [iStats #101](https://github.com/Chris911/iStats/issues/101).

### Inferences
- Menu "Thermals": Intel → `sudo powermetrics --samplers smc -i 1000 -n 1`; AS → `pmset -g therm` + `sudo powermetrics --samplers thermal -n 1`; cả hai → nhiệt độ pin từ ioreg `Temperature`/100. Bỏ iStats.

### Gaps
- Chưa kiểm danh sách sampler của powermetrics trên macOS 26/27.
- Không có tốc độ quạt chính chủ trên AS (chưa tìm thấy nguồn đọc fan bằng CLI built-in).

## 5. Reset SMC / NVRAM theo chip

### Takeaway
Apple Silicon: không có thao tác reset SMC/NVRAM thủ công — chỉ cần restart/shut down (khi cắm sạc). Intel T2 và non-T2 có tổ hợp phím khác nhau; NVRAM trên Intel là Option-Command-P-R.

### Cited Findings
- [Apple 102605](https://support.apple.com/en-us/102605) (Published 08/12/2025):
  - **Apple Silicon**: cắm sạc, Restart hoặc Shut down rồi bật lại; "SMC resets automatically".
  - **T2 laptop**: tắt máy; giữ nút nguồn 10 giây, thả, bật lại; nếu vẫn lỗi: tắt máy, giữ Control (trái) + Option (trái) + Shift (phải) 7 giây, rồi giữ thêm nút nguồn 7 giây nữa, thả, đợi vài giây rồi bật.
  - **T2 desktop**: tắt, rút điện 15 giây, cắm lại, đợi 5 giây, bật.
  - **Non-T2 laptop**: tắt; giữ Shift (trái) + Control (trái) + Option (trái) + nút nguồn 10 giây; thả, bật.
  - **Non-T2 desktop**: như desktop T2.
  - Reset SMC không ảnh hưởng NVRAM/PRAM.
- Intel: Option-Command-P-R lúc khởi động để reset NVRAM/PRAM — [Apple 102603](https://support.apple.com/en-us/102603). Apple Silicon không áp dụng — [Serato Support](https://support.serato.com/hc/en-us/articles/203326430-Resetting-NVRAM-PRAM-or-SMC-on-macOS); [Macworld](https://www.macworld.com/article/224955/how-to-reset-a-macs-nvram-pram-and-smc.html).

### Inferences
- Phát hiện T2: `system_profiler SPiBridgeDataType` có "Apple T2" (kiến thức chung, chưa kiểm trên Intel) → chọn đúng hướng dẫn. Script chỉ in hướng dẫn, không tự thực hiện.

### Gaps
- URL Apple "Reset NVRAM or PRAM on your Mac" (101645) nay trỏ sang bài khác (Apple Music Android) — không lấy được bài gốc; dùng 102603 thay thế.

## 6. Đề xuất các chế độ (MODES) và lệnh cụ thể theo chip

### Takeaway
Nên có 5 mục: **Tiết kiệm pin**, **Cân bằng (mặc định Apple)**, **Hiệu năng cao**, **Luôn thức / trình chiếu (tạm thời)**, **Khôi phục mặc định**, cộng các mục phụ read-only (sức khỏe pin, nhiệt) và mục chặn tự bật máy. Mọi lệnh đổi pmset/nvram cần sudo; luôn chụp `pmset -g custom` trước khi đổi để hoàn tác.

### Cited Findings
- Cơ sở lệnh: `-b`/`-c`/`-a`, root để đổi, `restoredefaults`, `caffeinate` — LOCAL `man pmset`.
- Low Power Mode hợp lệ cho cả pin và sạc (Ventura+ có menu riêng "On battery"/"On power adapter") — [Apple 101613](https://support.apple.com/en-us/101613).
- `powermode 0` = Automatic, `powermode 2` = High; máy không hỗ trợ sẽ từ chối `powermode 2` — [gist jmozgawa](https://gist.github.com/jmozgawa/7acfe630799d1ac4f967f0031a73ca04); [Apple Dev Forums 835131](https://developer.apple.com/forums/thread/835131).
- High Power Mode cho quạt chạy nhanh hơn, ồn hơn; MBP 14" M4/M5 Pro nên sạc 96W — [Apple 101613](https://support.apple.com/en-us/101613).
- `networkoversleep`: đổi giá trị là "unsupported" — LOCAL `man pmset`.
- Muốn tắt hẳn hibernate phải đặt `hibernatemode 0`, `standby 0`, `autopoweroff 0` — LOCAL `man pmset`.

### Inferences
Thiết kế đề xuất (suy luận từ các nguồn trên; các con số phút là lựa chọn thiết kế, không phải mặc định Apple):

**Phát hiện trước khi áp dụng** (không sudo):
- Chip: `sysctl -n hw.optional.arm64` (1 = AS) hoặc `uname -m`; macOS: `sw_vers -productVersion`; laptop: `pmset -g batt | grep -q InternalBattery`.
- Khóa chế độ: `pmset -g custom | grep -Eq '^\s*powermode'` → dùng `powermode`; ngược lại nếu `pmset -g cap | grep -q lowpowermode` → dùng `lowpowermode`; không có → ẩn mục Low Power.
- High Power có sẵn: chỉ khi dùng `powermode` và model nằm trong danh sách Apple 101613; xác nhận sau khi ghi bằng cách đọc lại `pmset -g custom` (máy không hỗ trợ sẽ từ chối).
- Snapshot: lưu `pmset -g custom` vào file state để mục "Hoàn tác" khôi phục đúng giá trị cũ.

**Mode A – Tiết kiệm pin** (laptop; sudo)
- AS & Intel (có LPM): `sudo pmset -b lowpowermode 1` hoặc `sudo pmset -b powermode 1` (tùy khóa phát hiện; dùng `-b` để không bóp hiệu năng khi cắm sạc, `-a` nếu người dùng muốn "Always").
- Timer pin: `sudo pmset -b displaysleep 5 sleep 10`; `sudo pmset -b lessbright 1` (AS: có ở `-b`; Intel: có).
- Chỉ Intel: `sudo pmset -b halfdim 1`; `disksleep` chỉ có ý nghĩa với HDD (giữ nguyên).
- Không đụng `hibernatemode`/`standby`/`networkoversleep`.
- Intel không LPM (trước Monterey hoặc model không hỗ trợ): chỉ áp timer.

**Mode B – Cân bằng / Automatic** (sudo)
- `sudo pmset -a lowpowermode 0` hoặc `sudo pmset -a powermode 0`.
- Timer gợi ý: `sudo pmset -b displaysleep 10 sleep 15`, `sudo pmset -c displaysleep 15 sleep 30` (hoặc để nguyên của người dùng).
- `womp`: giữ như mặc định (AS LOCAL: AC 1, pin 0) thay vì ép `-a womp 1` như legacy.

**Mode C – Hiệu năng cao** (sudo)
- Máy có HPM (MBP 2021–23 Max, MBP 2024+ Pro/Max, Mac mini 2024+ Pro, Mac Studio 2026): `sudo pmset -c powermode 2` (khuyên chỉ khi cắm sạc; cảnh báo quạt ồn; MBP 14" cần sạc ≥ 96W).
- Máy không HPM (AS & Intel): chỉ tắt LPM (`lowpowermode 0`/`powermode 0`) + `sudo pmset -c sleep 0` tùy chọn. Nói rõ "máy này không có High Power Mode".
- Không có tương đương "performance governor" trên Intel qua pmset.

**Mode D – Luôn thức / trình chiếu** (tạm thời; khuyên không sudo)
- `caffeinate -dimsu -t <giây>` hoặc `caffeinate -dims -w <PID>`; thoát bằng Ctrl-C → tự hoàn tác. Áp dụng mọi chip.
- Tùy chọn nâng cao gập nắp vẫn chạy: `sudo pmset -a disablesleep 1` + hoàn tác bắt buộc `sudo pmset -a disablesleep 0` (trap khi thoát), cảnh báo nhiệt.

**Mode E – Khôi phục mặc định Apple** (sudo)
- `sudo pmset restoredefaults` (mọi chip), sau đó nếu có snapshot thì cho phép "hoàn tác về trước khi dùng script".
- Hoàn tác nvram: AS 15+ `sudo nvram -d BootPreference`; Intel `sudo nvram AutoBoot=%03`.

**Mục phụ**
- Chặn tự bật khi mở nắp/cắm sạc: Intel 2016+ `AutoBoot=%00/%03`; AS + macOS 15+ `BootPreference=%00/%01/%02`, hoàn tác `-d`; AS < 15: không hỗ trợ.
- Sức khỏe pin (read-only, không sudo): `pmset -g batt`, `system_profiler SPPowerDataType` (Cycle Count, Condition, Maximum Capacity), `ioreg -rn AppleSmartBattery` (AS: `NominalChargeCapacity`/`AppleRawMaxCapacity` vs `DesignCapacity`; nhiệt pin `Temperature`/100).
- Charge Limit: AS + 26.4+ → mở System Settings > Battery > ⓘ Charging; Intel / AS < 26.4 → nhắc Optimized Battery Charging / "Manage battery longevity"; không tự ghi SMC.
- Nhiệt: xem mục 4.
- Reset SMC/NVRAM: chỉ in hướng dẫn theo nhánh AS / T2 / non-T2 (mục 5).

**Nên bỏ khỏi legacy**: `networkoversleep 0` (unsupported), `halfdim` trên AS, `-a lessbright`, `disksleep` như một "tối ưu" trên máy SSD, nhánh "AutoBoot chỉ Intel", hướng dẫn SMC reset cho AS, iStats.

### Gaps
- UNKNOWN: `pmset restoredefaults` có khôi phục cả `powermode`/`lowpowermode` và có cần reboot không — man page không nói chi tiết; chưa chạy thử (vi phạm ràng buộc read-only).
- UNKNOWN: giá trị mặc định chính xác của `displaysleep`/`sleep` theo từng model/phiên bản macOS (không tìm được bảng chính thức); nên dựa vào `restoredefaults` thay vì hard-code.
- Chưa xác minh hành vi `pmset -b powermode 1` trên máy thật có HPM; đề xuất "ghi rồi đọc lại để xác nhận".
