# Tính năng mới cho macopt: vấn đề thật của người dùng Mac 2025–2026

Ngày nghiên cứu: 28/11/2026. Phạm vi: macOS 14 Sonoma, 15 Sequoia, 26 Tahoe, 27 Golden Gate; Apple Silicon (AS) và Intel. Ràng buộc: bash 3.2 của `/bin/bash`, chỉ dùng lệnh có sẵn trên macOS, menu chọn số.

Những gì **đã có trong lộ trình** (mục “Menu đề xuất: 8 nhóm” của `docs/research/feature-review.md`) không được đề xuất lại ở đây: power mode, caffeinate, hibernatemode, AutoBoot/BootPreference, sức khỏe pin, hướng dẫn SMC/NVRAM, networkQuality, DNS flush, DHCP renew, wdutil, firewall, trạng thái bảo mật, MDM, Touch ID cho sudo, phân tích dung lượng, cache app/dev, log cũ, Trash/installer/build artifacts, snapshot, `.DS_Store`, Spotlight, Dock/hiệu ứng/Liquid Glass, giám sát, các mục khắc phục sự cố, lịch sử/hoàn tác, tự cập nhật.

Quy ước: **FACT** là đã kiểm bằng nguồn (có URL) hoặc chạy lệnh chỉ đọc trên máy tác giả (ghi “LOCAL”: M2 Pro, macOS 13.2, 22D49). **INFERENCE** là suy luận. **UNKNOWN** là chưa đủ bằng chứng. Mọi lệnh LOCAL đều chỉ đọc và không dùng sudo.

## Bảng xếp hạng

| # | Tên | Vấn đề | Nhóm menu đề xuất | Sudo | Chip / macOS | Rủi ro | Verdict |
|---|---|---|---|---|---|---|---|
| 1 | Vì sao máy không ngủ / tự thức / hao pin khi gập máy | Pin tụt qua đêm, máy nóng trong balo | 2. Nguồn & pin | — | Cả hai, 12+ | Thấp (chỉ đọc) | **ADD** |
| 2 | Kiểm tra Login & Background Items + launchd “mồ côi” | Tiến trình nền lạ, daemon còn lại sau khi gỡ app (như `limit.maxfiles.plist`) | 4. Bảo mật (hoặc 8) | — (đọc) / có (gỡ) | Cả hai, 13+ | Thấp (đọc), Trung bình (gỡ) | **ADD** |
| 3 | Gỡ app kèm file thừa + tìm file mồ côi | Kéo app vào Trash để lại cache, prefs, container, LaunchAgent | 5. Dọn dẹp | — (đa số) / có (`/Library`) | Cả hai | Trung bình (chuyển vào Trash, có thể khôi phục) | **ADD** |
| 4 | Danh sách app chỉ có mã Intel (Rosetta) | macOS 28 sẽ không chạy app Intel nữa | 1. Tổng quan / 8 | — | **Chỉ AS**; quan trọng nhất trên 26.4–27 | Thấp (chỉ đọc) | **ADD** |
| 5 | “Mac chậm/nóng”: chẩn đoán có giải thích | Người dùng thấy `kernel_task`, `WindowServer`, `mds_stores`… ăn CPU nhưng không hiểu | 7. Giám sát (lớp diễn giải) | — | Cả hai | Thấp | **ADD** |
| 6 | Phát hiện app Electron gây lag trên Tahoe (`_cornerMask`) | WindowServer ăn GPU, cả hệ thống giật trên 26.x | 8. Khắc phục sự cố | — | Cả hai, **chỉ 26.x** | Thấp (chỉ đọc) | **ADD** |
| 7 | Tóm tắt crash / kernel panic / vi phạm tài nguyên | Máy tự khởi động lại, app hay crash, app “wakeups” hao pin | 8. Khắc phục sự cố | — | Cả hai | Thấp | **ADD** |
| 8 | Khởi động lại dịch vụ bị treo (Dock, Finder, Control Center, âm thanh, Bluetooth) | Loa rè trên Tahoe, Bluetooth mất kết nối, thanh menu đơ | 8. Khắc phục sự cố | — / có (`coreaudiod`, `bluetoothd`) | Cả hai | Thấp | **ADD** |
| 9 | Reset quyền riêng tư cho một app (`tccutil`) | Quyền ghi màn hình/Accessibility “bật mà không ăn” sau cập nhật | 4. Bảo mật | — | Cả hai | Thấp (app sẽ hỏi lại, trừ Full Disk Access) | **ADD** |
| 10 | Xuất báo cáo chẩn đoán dạng text (kiểu EtreCheck) | Cần một bản tóm tắt để hỏi diễn đàn / IT | 1. Tổng quan | — | Cả hai | Thấp (cần lọc dữ liệu cá nhân) | **ADD** |
| 11 | Trạng thái Time Machine & tuổi bản backup | Không biết backup đã chạy chưa, lần cuối khi nào | 1. Tổng quan | — | Cả hai | Thấp | **ADD** |
| 12 | Finder, ảnh chụp màn hình, bàn phím (`defaults`) | Đuôi file ẩn, ảnh chụp tràn Desktop, phím lặp chậm | 6. Giao diện | — | Cả hai | Thấp, hoàn tác bằng `defaults delete` | **ADD** |
| 13 | Danh sách kernel/system extension bên thứ ba | Kext/system extension cũ gây panic, tốn pin | 4. Bảo mật / 8 | — | Cả hai, 11+ | Thấp (chỉ đọc) | **MAYBE** |
| 14 | Dọn phiên bản Chrome cũ trong bundle | Mỗi bản cũ ~730 MB nằm trong `Google Chrome.app` | 5. Dọn dẹp | — | Cả hai | Trung bình | **MAYBE** |
| 15 | Kiểm tra Gatekeeper/quarantine của một app | “App bị hỏng, không mở được”, Sequoia bỏ Control-click | 4. Bảo mật | — | Cả hai, 15+ thay đổi | Cao nếu gỡ quarantine | **MAYBE** (chỉ kiểm tra + hướng dẫn) |
| 16 | Trạng thái & lịch sử cập nhật phần mềm | Không biết còn bản cập nhật nào, đã cài gì | 1. Tổng quan (gộp với mục đã có) | — | Cả hai | Thấp | **MAYBE** |
| 17 | Reset QuickLook | Thumbnail/preview sai hoặc trống | 8. Khắc phục sự cố | — | Cả hai | Thấp | **MAYBE** |
| 18 | FileProvider “ma” sau khi gỡ app cloud | `fileproviderd` quét liên tục, gõ phím bị trễ | 8. Khắc phục sự cố | — (cần FDA) | Cả hai | Trung bình nếu xóa | **MAYBE** (chỉ liệt kê) |
| 19 | Wi-Fi rớt sau cập nhật/ngủ: checklist | Wi-Fi mất sau wake trên Tahoe/27 | 3. Mạng | — / có (quên mạng) | Cả hai | Thấp–Trung bình | **MAYBE** |
| 20 | `NSAutoHeuristicEnabled` (gõ phím trễ trên Tahoe) | Báo cáo trễ khi gõ trên 26.x | 6. Giao diện | — | 26.x | Thấp, nhưng bằng chứng yếu | **MAYBE** |
| 21 | Homebrew health (`brew doctor`) | Brew lỗi sau nâng cấp macOS | 5. Dọn dẹp (mục dev) | — | Khi có brew | Thấp | **MAYBE** |
| 22 | Workaround `CHROME_HEADLESS=1` cho Electron | Cách vá tạm lỗi WindowServer | — | — | 26.x | Trung bình (cửa sổ mất viền/bóng, ảnh hưởng mọi app Chromium) | **SKIP** |
| 23 | Rebuild LaunchServices bằng `lsregister -kill` | Menu “Open With” trùng lặp | — | — | — | Cao trên Sequoia+ | **SKIP** |
| 24 | Tìm file trùng lặp | Tốn dung lượng | — | — | — | Thấp nhưng tốn thời gian | **SKIP** |
| 25 | Bảo trì tự động theo lịch (launchd agent của macopt) | Mole có yêu cầu “Manage scheduled tasks” | — | — | — | Trung bình | **SKIP** |

Thứ tự ưu tiên gợi ý (INFERENCE): làm 1, 2, 4, 5, 7 trước vì chỉ đọc, giá trị cao và cùng tái sử dụng một khung “chạy lệnh → diễn giải → gợi ý”. Sau đó 3 (cần cơ chế Trash/hoàn tác đã có trong lộ trình), rồi 6, 8, 9, 10, 11, 12.

---

## 1. Vì sao máy không ngủ / tự thức / hao pin khi gập máy — ADD

**Vấn đề.** Pin tụt khi máy “đang ngủ” và sau mỗi bản macOS lớn là phàn nàn rất phổ biến. FACT: OS X Daily có bài riêng về pin kém trên Golden Gate và dẫn nhiều thread Reddit/Apple Community ([OS X Daily 09/2026](https://osxdaily.com/2026/09/22/battery-life-macos-27-golden-gate-tips)). FACT: thread Reddit “MacBook Pro keeps running fan in sleep and depleting the battery” ([r/mac](https://www.reddit.com/r/mac/comments/1cbzj56/macbook_pro_keeps_running_fan_in_sleep_and)). FACT: đã có app thương mại chỉ làm đúng việc này (SleepPeek: liệt kê assertion và lịch sử sleep/wake, chỉ đọc) ([MacPeek](https://www.macpeekapp.com/utilities/sleeppeek)), nghĩa là nhu cầu có thật.

**Lệnh (đã kiểm).**
- `pmset -g assertions`: ai đang chặn ngủ. FACT LOCAL: chạy không cần sudo; trên máy tác giả cho thấy `Claude` (Electron) giữ `NoIdleSleepAssertion` suốt 3 giờ 22 phút, `coreaudiod` giữ `PreventUserIdleSystemSleep`, cùng các assertion USB/BT-HID của kernel.
- Lý do thức dậy: `/usr/bin/log show --last 1d --style compact --predicate 'eventMessage CONTAINS[c] "wake reason"'`. FACT LOCAL: chạy không cần sudo, mất ~22 giây cho 12 giờ log, trả về các dòng như `System wake reason: <SMC.OutboxNotEmpty smc.70070000 lid>`. Lưu ý FACT LOCAL: trong zsh, `log` là lệnh builtin, nên phải gọi `/usr/bin/log` (trong script bash thì không sao, nhưng vẫn nên ghi đường dẫn tuyệt đối). Cách này có từ Sierra trở đi ([OS X Daily](https://osxdaily.com/2010/07/17/why-mac-wakes-from-sleep)); ý nghĩa mã (`EC.LidOpen`, `RTC`, `PWRB`…) có trong [CNET](https://www.cnet.com/tech/computing/how-to-find-system-wake-causes-in-os-x).
- `pmset -g log | grep -E "Wake Requests|DarkWake|Sleep "`: FACT: trên Sonoma vẫn cho ra các dòng `Wake Requests [process=mDNSResponder request=Maintenance …]` ([MacRumors, Sonoma](https://forums.macrumors.com/threads/sleep-issues-in-sonoma.2406806)). **FACT LOCAL:** trên máy tác giả lệnh này trả về `Error - no messages found in PM ASL data store at: /var/log/powermanagement` (các file `.asl` chỉ 80 byte). UNKNOWN: vì sao rỗng (có thể do cấu hình ASL của máy). Vì vậy macopt phải coi `pmset -g log` là nguồn phụ, và dùng `log show` làm nguồn chính.
- Thủ phạm tiêu thụ điện hiện tại: `top -l 2 -o power -n 10 -stats pid,command,cpu,power` (lấy mẫu thứ hai). FACT LOCAL: chạy được, không sudo.

**Thiết kế (INFERENCE).** Một màn hình 3 phần: (a) assertion đang giữ, gom theo tiến trình và thời lượng, dịch tên assertion ra tiếng Việt; (b) 10–20 lý do thức gần nhất, có bảng giải mã; (c) top “power”. Không đổi cài đặt nào; chỉ gợi ý (ví dụ “Electron app X đang chặn ngủ, hãy thoát app”). Có thể tận dụng mục `caffeinate`/hibernatemode đã có để liên kết.

**Khác biệt chip/phiên bản.** Mã wake reason khác nhau giữa AS và Intel (INFERENCE: chuỗi `SMC.OutboxNotEmpty … lid` thấy trên AS LOCAL; Intel có `EC.*`, `XHC*` theo CNET). UNKNOWN: định dạng log trên 26/27.

**Rủi ro / hoàn tác.** Chỉ đọc. `log show` chậm và tốn CPU vài chục giây, cần giới hạn `--last` và báo người dùng chờ.

## 2. Kiểm tra Login & Background Items + launchd “mồ côi” — ADD

**Vấn đề.** FACT: Eclectic Light (12/2025) viết “Login and Background Items … can cause all sorts of problems” và khuyên lấy BTM dump rồi gỡ những mục cũ ([Eclectic Light, Manage Login and Background items](https://eclecticlight.co/2025/12/03/manage-login-and-background-items)). FACT: Apple ghi `sfltool dumpbtm` “Prints the current status of login and background items” và `sfltool resetbtm` để reset ([Apple Platform Deployment](https://support.apple.com/guide/deployment/manage-login-items-background-tasks-mac-depdca572563/web)). FACT: Ask Different 449441: System Settings chỉ hiện tên mơ hồ, `sfltool dumpbtm` cho thêm đường dẫn, và app đã nằm trong Trash vẫn hiện trong danh sách ([Ask Different](https://apple.stackexchange.com/questions/449441)). FACT: có hẳn một dự án chỉ để parse output này ([luckman212/login-items-dump](https://github.com/luckman212/login-items-dump)).

**Bằng chứng LOCAL.**
- `sfltool dumpbtm` chạy **không sudo** trên 13.2 và trả 580 dòng; `LaunchDaemon limit.maxfiles.plist` hiện dưới tên chỉ là `launchctl` — đúng kiểu mục người dùng không thể nhận ra trong System Settings. Nguồn Apple/Eclectic Light đều dùng `sudo`. UNKNOWN: trên 14+ không sudo có đủ dữ liệu không.
- `man sfltool` chỉ tài liệu hóa `archive`; `dumpbtm`/`resetbtm` là tùy chọn không có trong man (FACT LOCAL; Eclectic Light gọi là “undocumented option”).
- Liệt kê `/Library/LaunchDaemons`, `/Library/LaunchAgents`, `~/Library/LaunchAgents` và kiểm tra `Program`/`ProgramArguments:0` có tồn tại bằng `/usr/libexec/PlistBuddy -c 'Print :Program'`. Thử LOCAL: thấy `com.tunabellysoftware.TGFanHelper` (app TG Pro Free vẫn còn), `com.google.keystone.*`, `org.chromium.chromoting.*` (Chrome Remote Desktop), `limit.maxfiles.plist`. Lưu ý FACT LOCAL: `limit.maxfiles` dùng `launchctl` (đường dẫn tương đối), nên bộ kiểm tra “mồ côi” phải xử lý tên lệnh không tuyệt đối (tra `PATH` mặc định của launchd) để không báo nhầm; một số plist Keystone không có `Program`/`ProgramArguments` dạng đó.

**Thiết kế (INFERENCE).** Bước 1 (chỉ đọc): bảng gồm nhãn, file plist, chương trình đích, đích có tồn tại không, app cha có còn không, team/developer (từ BTM dump). Bước 2 (opt-in, sudo khi ở `/Library`): tắt một mục bằng `launchctl bootout system/<label>` (hoặc `gui/$(id -u)/<label>`) rồi **chuyển plist vào thư mục backup** của macopt thay vì xóa, để hoàn tác bằng `launchctl bootstrap`. `sfltool resetbtm` chỉ hiển thị kèm cảnh báo, vì Eclectic Light ghi nó “remove all third-party Login Items”.

**Rủi ro.** Đọc: thấp. Gỡ: trung bình (gỡ nhầm helper của VPN/endpoint security làm app hỏng). MDM có thể quản lý một số mục (Apple Deployment guide).

## 3. Gỡ app kèm file thừa + tìm file mồ côi — ADD

**Vấn đề.** FACT: Mole có `mo uninstall` (“removes an installed app together with related files”) và `mo clean` tìm leftovers của app đã gỡ ([Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md)); Pearcleaner có “Orphaned file search”, “Management view for Launch Agents / Daemons and PKG installers” ([SourceForge mirror](https://sourceforge.net/projects/pearcleaner.mirror), [pearcleaner.com](https://pearcleaner.com)); AppCleaner là công cụ lâu đời cùng loại ([so sánh](https://app-cleaner.com/blog/appcleaner-vs-pearcleaner)). Lộ trình macopt hiện chỉ có dọn cache, chưa có gỡ app.

**Cách làm an toàn đã được Mole mô tả.** FACT: “Leftovers are located from exact evidence only: the bundle ID and the app path” ([Mole discussion #499](https://github.com/tw93/Mole/discussions/499)); Mole giữ dữ liệu chia sẻ nếu bản cài khác còn dùng và mặc định chuyển vào Trash.

**Lệnh (stock).**
- Bundle ID: `defaults read "/Applications/X.app/Contents/Info" CFBundleIdentifier` hoặc `/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' …/Info.plist`.
- Vị trí thường gặp (INFERENCE dựa trên danh sách của Pearcleaner/Mole): `~/Library/{Application Support,Caches,Preferences,Containers,Group Containers,Saved Application State,HTTPStorages,WebKit,Logs,LaunchAgents}`, `/Library/{LaunchAgents,LaunchDaemons,PrivilegedHelperTools,Application Support}`; chỉ khớp **chính xác** bundle ID hoặc team ID, không khớp theo tên mờ.
- App cài bằng `.pkg`: `pkgutil --pkgs`, `pkgutil --files <id>`, `pkgutil --forget <id>` (FACT LOCAL: `pkgutil` có sẵn).
- Kiểm tra app đang chạy trước khi gỡ: `pgrep -f "/Applications/X.app/"`.
- Chuyển vào Trash: dùng cùng cơ chế Trash đã có trong lộ trình (ở đó đã ghi câu hỏi FDA cho `~/.Trash`).

**Rủi ro.** Trung bình. Không bao giờ đụng `/System`, app của Apple, App Group container dùng chung. Hoàn tác: khôi phục từ Trash + ghi lịch sử. Lưu ý FACT: issue Mole #1395 cho thấy bước unregister LaunchServices bằng `lsregister -u` “cannot actually remove a record whose app is already gone on macOS 15 and later” ([Mole #1395](https://github.com/tw93/Mole/issues/1395)) — macopt không nên làm bước đó.

## 4. Danh sách app chỉ có mã Intel (Rosetta) — ADD (chỉ AS)

**Vấn đề.** FACT: Apple: “Rosetta is available for any Mac with Apple silicon using macOS 27 or earlier. Starting with macOS 28 … Rosetta functionality will be available only for certain older, unmaintained games” ([Apple 102527](https://support.apple.com/en-us/102527)). FACT: từ 26.4 hệ thống có thể hiện thông báo khi mở app cần Rosetta ([Apple Developer News](https://developer.apple.com/news?id=w5ngl9k2)). FACT: macOS 27 có hàng “Intel-based Apps” trong General > About, nằm dưới mép cửa sổ nên dễ bỏ sót ([ComputingForGeeks](https://computingforgeeks.com/rosetta-2-apple-silicon)). FACT: nâng cấp lên 27 từng gỡ Rosetta; 27.2 thôi gỡ ([MacRumors](https://forums.macrumors.com/threads/macos-27-2-stops-upgrades-from-removing-rosetta.2492923)). FACT: các thread hỏi “cách nhanh để quét app nào còn non-native” ([AppleInsider forum](https://forums.appleinsider.com/discussion/240590/macos-27-will-be-the-last-operating-system-to-fully-support-rosetta-2)).

**Lệnh (đã kiểm).**
- Phát hiện AS: `sysctl -n hw.optional.arm64` (=1).
- Rosetta đã cài chưa: tồn tại `/Library/Apple/usr/libexec/oah`, hoặc `pgrep -q oahd`. FACT LOCAL: cả hai đúng trên máy tác giả.
- Kiến trúc của app: lấy `CFBundleExecutable` rồi chạy `file -b "<app>/Contents/MacOS/<exe>"`. FACT LOCAL: trả `Mach-O universal binary with 2 architectures: [x86_64 …] [arm64 …]`.
- **Không dùng `lipo`**: FACT LOCAL: `/usr/bin/lipo` có md5 trùng `/usr/bin/git` và `/usr/bin/make`, tức là shim của `xcrun`; trên máy chưa có Command Line Tools nó sẽ bật hộp thoại cài CLT. `file` thì là binary riêng.
- **Không dựa vào `system_profiler SPApplicationsDataType`**: FACT LOCAL: lệnh này trả **rỗng** trên máy tác giả, nơi `mdutil -s /` báo “Indexing disabled”. INFERENCE: nó phụ thuộc Spotlight.
- Cài Rosetta: `softwareupdate --install-rosetta --agree-to-license` (FACT LOCAL: có trong `man softwareupdate`, “Only applies to Apple silicon Macs”).

**Thiết kế (INFERENCE).** Quét `/Applications`, `~/Applications`, cả helper lồng trong `Contents/Library/LoginItems`, plugin audio (`/Library/Audio/Plug-Ins`), và LaunchDaemon từ mục 2 (helper Intel cũng sẽ hỏng). Xuất 3 nhóm: chỉ Intel / Universal / chỉ arm64. Trên Intel: ẩn mục. Trên 27: nhắc mở hàng “Intel-based Apps” của Settings.

**Rủi ro.** Chỉ đọc. UNKNOWN: cách macOS 27 đếm “component” Intel bên trong app universal (ví dụ helper) có khớp cách quét này không.

## 5. “Mac chậm/nóng”: chẩn đoán có giải thích — ADD

**Vấn đề.** Giám sát số liệu đã có trong lộ trình; cái còn thiếu là **diễn giải**. FACT: Apple có trang riêng giải thích `kernel_task` dùng nhiều CPU: “One of the functions of kernel_task is to help manage CPU temperature”, “It does not itself cause those conditions” ([Apple 102172](https://support.apple.com/en-us/102172)). FACT: WindowServer tăng mạnh trên Tahoe ([r/MacOS](https://www.reddit.com/r/MacOS/comments/1niqvpf/tahoe_high_gpu_usage_windowserver_service), [VS Code #267022](https://github.com/microsoft/vscode/issues/267022)). FACT: Spotlight lập chỉ mục chạy dài sau nâng cấp, `mds_stores` 80–100% một nhân trong 24–48 giờ ([MacRumors](https://forums.macrumors.com/threads/severe-spotlight-reindexing-problems-root-cause.2480836), [Michael Tsai](https://mjtsai.com/blog/2025/07/21/spotlight-indexing-running-wild)). FACT: `fileproviderd` CPU cao là chủ đề phổ biến ([MacStats](https://macstats.app/blog/what-is-fileproviderd)). FACT: RAM “đầy” khác với áp lực bộ nhớ; `sysctl vm.swapusage` và `memory_pressure` là cặp lệnh để phân biệt ([MacStats](https://macstats.app/blog/why-is-my-mac-using-so-much-ram), [ClearDisk](https://cleardisk.app/free-command-on-mac): `memory_pressure` **không có tùy chọn** chỉ báo cáo; `-l`/`-p` cố tình tạo áp lực).

**Lệnh (đã kiểm LOCAL, không sudo).** `ps -Ao pid,pcpu,pmem,comm -r | head`, `top -l 2 -o cpu -n 10` (mẫu đầu của `top -l 1` cho CPU = 0, theo [HiveBrain](https://www.hivebrain.dev/entry/74002)), `sysctl vm.swapusage` (LOCAL: used 4222 MB / 5120 MB), `memory_pressure -Q` (LOCAL: “System-wide memory free percentage: 44%”), `pmset -g therm`, `uptime`.

**Thiết kế (INFERENCE).** Lấy mẫu 2–3 lần, lấy tiến trình vượt ngưỡng kéo dài, rồi tra bảng giải thích viết sẵn: `kernel_task` → nhiệt khi macOS báo máy bị chậm vì nóng, còn lại là việc của nhân macOS; `WindowServer` → app vẽ nhiều / Electron trên 26 (liên kết mục 6); `mds*`/`mdworker`/`corespotlightd` → Spotlight (liên kết mục Spotlight đã có); `photoanalysisd`, `mediaanalysisd` → Photos phân tích sau nâng cấp; `fileproviderd` → đồng bộ cloud (liên kết mục 18); `bird`/`cloudd` → iCloud. Thêm kết luận “RAM ổn / RAM thiếu” từ áp lực + swap. Không bao giờ đề nghị kill tiến trình hệ thống.

**Rủi ro.** Thấp. Bảng giải thích là INFERENCE cho phần lớn tiến trình ngoài `kernel_task`; cần dẫn nguồn trong UI.

## 6. Phát hiện app Electron gây lag trên Tahoe — ADD (chỉ 26.x)

**Vấn đề.** FACT: Electron ghi đè API riêng `_cornerMask` của AppKit, làm WindowServer tăng GPU trên macOS 26 ([Michael Tsai](https://mjtsai.com/blog/2025/09/30/electron-apps-causing-system-wide-lag-on-tahoe), [electron#48311](https://github.com/electron/electron/issues/48311)). Gist phát hiện có 173 sao ([tkafka gist](https://gist.github.com/tkafka/e3eb63a5ec448e9be6701bfd1f1b1e58)); có website theo dõi riêng ([shamelectron](https://avarayr.github.io/shamelectron/)); bài 05/2026 vẫn nói một số app còn làm Tahoe chậm ([Medium](https://medium.com/macoclock/part-5-some-electron-apps-can-still-make-macos-tahoe-feel-slow-0653342e6b5f)). FACT: bản Electron đã sửa: 36.9.2, 37.6.0, 38.2.0, 39.0.0 trở lên (gist).

**Lệnh.** Hai cách, đều stock sau khi gist bỏ `rg`/`strings`:
- Theo phiên bản: `plutil -extract CFBundleVersion raw "<app>/Contents/Frameworks/Electron Framework.framework/Resources/Info.plist"`.
- Theo nội dung (chính xác hơn): `grep -aqF _cornerMask "<app>/Contents/Frameworks/Electron Framework.framework/Electron Framework"`.

FACT LOCAL: quét 8 app Electron trong `/Applications` mất ~2,9 giây; Zalo dùng Electron **22.3.9** nhưng **không** có `_cornerMask`, nên kiểm theo phiên bản sẽ báo nhầm — khớp nhận xét “If you go back far enough, they just don't have the issue” ([Hacker News](https://news.ycombinator.com/item?id=45469468)). Kết luận: dùng kiểm theo nội dung làm chính. Cú pháp `[[ ]]` và here-string `<<<` trong gist chạy được trên bash 3.2.

**Chip/phiên bản.** Chỉ hiện trên 26.x. FACT: báo chí, dựa trên các bản beta, viết rằng macOS 26.2 đã sửa lỗi này ở mức hệ thống ([9to5Mac 11/2025](https://9to5mac.com/2025/11/21/mac-tahoe-electron-performance-bug/); trang shamelectron cũng ghi vậy), chưa thấy Apple xác nhận; vì thế từ 26.2 màn hình nói rõ đó là theo báo chí. UNKNOWN: 27 còn bị không.

**Rủi ro.** Chỉ đọc. Gợi ý duy nhất: cập nhật app.

## 7. Tóm tắt crash / kernel panic / vi phạm tài nguyên — ADD

**Vấn đề.** FACT: Eclectic Light: máy tự tắt/khởi động lại nên coi là kernel panic; log panic từng ở `/Library/Logs/DiagnosticReports`, sau đó ở gần `/var/db/PanicReporter`, và “now seem to vanish into thin air” nên phải lưu ngay khi hộp thoại hiện ([Eclectic Light 04/2025](https://eclecticlight.co/2025/04/15/save-and-read-the-panic-log), [02/2025](https://eclecticlight.co/2025/02/19/how-to-deal-with-a-kernel-panic)). FACT: Mole khuyên giữ lại thư mục này khi điều tra, không xóa ([Mole blog](https://mole.fit/blog/mac-kernel-panic)).

**Bằng chứng LOCAL.** `/Library/Logs/DiagnosticReports` đọc được không sudo; có 50 file `*.wakeups_resource.diag` và 5 `*.cpu_resource.diag` (Code Helper, Chrome Helper, Telegram, Claude Helper) cùng thư mục `Retired`. INFERENCE: “wakeups_resource” là app đánh thức CPU quá nhiều — dữ liệu rất tốt cho mục 1 (hao pin).

**Thiết kế (INFERENCE).** Liệt kê theo loại (`.panic`, `.ips` crash, `*_resource.diag`, `.spin`/`.hang`) trong 7/30 ngày ở `/Library/Logs/DiagnosticReports` và `~/Library/Logs/DiagnosticReports`, đếm theo tiến trình; với panic thì in dòng `panic(` và tên kext bên thứ ba nếu có (liên kết mục 13). Thêm nút “sao lưu báo cáo vào ~/Desktop”. **Lưu ý xung đột với lộ trình:** mục “Log & crash report cũ > N ngày” đã có trong Dọn dẹp; nên đặt mặc định **không** xóa DiagnosticReports khi có panic trong 30 ngày.

**Rủi ro.** Chỉ đọc. UNKNOWN: vị trí panic log trên 26/27.

## 8. Khởi động lại dịch vụ bị treo — ADD

**Vấn đề và bằng chứng.**
- Âm thanh rè/nổ trên Tahoe: FACT: thread r/MacOS “Audio crackling issue after updating to MacOS 26 (Tahoe). Fixed it with `sudo killall coreaudiod`” ([Reddit](https://www.reddit.com/r/MacOS/comments/1nxcab7/audio_crackling_issue_after_updating_to_macos_26)); r/Xcode báo rè khi build nặng, `coreaudiod` restart chỉ đỡ tạm ([Reddit](https://www.reddit.com/r/Xcode/comments/1rch46v/macos_tahoe_coreaudio_cracklingpopping_during)). FACT: một gist ghi trường hợp restart `coreaudiod` **không** giúp, phải kill cả client CoreAudio ([gist metrovoc](https://gist.github.com/metrovoc/0b5e3590c6069cf99b01559863bc2ce4)) — macopt không nên làm bước `kill -9` hàng loạt đó. FACT: “a widely used (though not Apple-documented) troubleshooting command” ([Switching to Mac](https://www.switchingtomac.com/mac-audio-crackling-distorted-too-quiet-fix)).
- Bluetooth: FACT: từ Monterey, menu debug Shift+Option không còn, cách thay là `sudo pkill bluetoothd` rồi restart ([iDownloadBlog](https://www.idownloadblog.com/2021/01/07/reset-bluetooth-mac-tutorial)); một người dùng 26.5.2 báo cách này không đủ ([Apple Community](https://discussions.apple.com/thread/256322108)).
- UI: `killall Dock`, `killall Finder`, `killall SystemUIServer`, `killall ControlCenter`, `killall NotificationCenter` (launchd tự chạy lại). FACT: `killall SystemUIServer`/`Finder` là bước chuẩn sau `defaults write` ([ss64](https://ss64.com/mac/syntax-defaults.html)).

**Sudo.** `coreaudiod`, `bluetoothd`: có. Dock/Finder/UI: không.

**Rủi ro.** Thấp; âm thanh/Bluetooth mất vài giây; Finder đóng cửa sổ. Hỏi xác nhận nếu đang có cuộc gọi (INFERENCE: phát hiện bằng assertion `coreaudiod` ở mục 1).

## 9. Reset quyền riêng tư cho một app (`tccutil`) — ADD

**Vấn đề.** FACT: bật Screen Recording trong Settings nhưng app vẫn báo bị từ chối là lỗi lặp lại trên Sequoia/Tahoe ([CapSoftware/Cap #1722](https://github.com/CapSoftware/Cap/issues/1722), [Microsoft Q&A Teams 26.4](https://learn.microsoft.com/en-us/answers/questions/5848423/teams-for-mac-screen-sharing-permission-loop-on-ma)); “if you change the bundle identifier after granting permission, TCC doesn't clean up the old entry … `tccutil reset ScreenCapture` before re-requesting helps” (Cap #1722). UNKNOWN: chi tiết lời nhắc xác nhận lại định kỳ cho Screen Recording trên Sequoia (các nguồn thứ cấp mâu thuẫn về phiên bản/thời gian).

**Lệnh.** FACT LOCAL (`man tccutil`): `tccutil reset <service> [bundle_id]`, “causing apps to prompt again”. Tên service hay dùng (ScreenCapture, Accessibility, Microphone, Camera, ListenEvent, SystemPolicyAllFiles) đến từ nguồn cộng đồng; man chỉ ví dụ `AddressBook` và `All`. Không sudo khi reset cho người dùng hiện tại (INFERENCE; BetterTouchTool forum dùng `sudo tccutil reset All` ([folivora](https://community.folivora.ai/t/catalina-10-15-7-not-asking-for-screen-recording-and-maybe-other-permissions-how-to-add/19846))).

**Thiết kế (INFERENCE).** Chọn app (bundle ID từ mục 3) → chọn quyền → reset → nhắc thoát hẳn app (Cmd+Q) và mở lại. **Không** cung cấp `reset All` không kèm bundle ID trừ khi xác nhận 2 bước. Không mở System Settings tự động ngoài liên kết `x-apple.systempreferences:`.

**Rủi ro.** Thấp; mất quyền đã cấp, app hỏi lại (trừ Full Disk Access: macOS không có câu hỏi cho quyền này, phải tự bật lại trong Cài đặt hệ thống). Không hoàn tác tự động được (TCC.db được SIP bảo vệ).

## 10. Xuất báo cáo chẩn đoán dạng text (kiểu EtreCheck) — ADD

**Vấn đề.** FACT: EtreCheck “was designed for the Apple Support Community”, bản text “can be … more easily shared via e-mail” và có chế độ dòng lệnh ([EtreCheck FAQ](https://etrecheck.com/en/faq.html)); báo cáo kiểu này được dán vào diễn đàn để người khác chẩn đoán (ví dụ output “fileproviderd - High CPU Use (4 times)… Kernel extensions present” trên [Mac-Forums](https://www.mac-forums.com/threads/multiple-system-performance-oddities.379841)).

**Thiết kế (INFERENCE).** Gộp kết quả chỉ đọc của mục 1, 2, 4, 5, 7, 11, 13 và phần Tổng quan đã có vào `~/Desktop/macopt-report-<ngày>.txt`. **Bắt buộc** ẩn: tên người dùng trong đường dẫn, hostname, serial, SSID, IP/MAC, tên file cá nhân trong DiagnosticReports. Không gửi đi đâu.

**Rủi ro.** Thấp nếu lọc kỹ; rò rỉ dữ liệu cá nhân là rủi ro chính.

## 11. Trạng thái Time Machine & tuổi backup — ADD

**Lệnh.** FACT: `tmutil destinationinfo`, `tmutil latestbackup`, `tmutil status` ([Eclectic Light](https://eclecticlight.co/2017/02/16/diagnosing-and-treating-time-machine-problems-in-terminal), [ss64 tmutil](https://ss64.com/mac/tmutil.html)); `status` không có trong man ([Chris Svec](https://chrissvec.com/tmutil-hidden-arguments)). FACT LOCAL: không sudo, `destinationinfo` → “No destinations configured.”; `latestbackup` → lỗi “Failed to mount destination” (Code=17); `status` → `Running = 0`. FACT: ss64 ghi một số động từ “Requires root and Full Disk Access”.

**Thiết kế (INFERENCE).** Hiện: có đích không, đang chạy không, bản cuối cách đây bao nhiêu ngày (parse ngày từ tên snapshot `YYYY-MM-DD-HHMMSS`, cách làm như [Chris Hardie](https://tech.chrishardie.com/2020/alerts-outdated-time-machine-backups)). Cảnh báo nếu > 7 ngày hoặc chưa cấu hình. Không bật/tắt Time Machine.

**Rủi ro.** Thấp. UNKNOWN: `latestbackup` khi đĩa đích không gắn trên 15+ có luôn lỗi không (LOCAL lỗi ngay cả khi không có đích).

## 12. Finder, ảnh chụp màn hình, bàn phím — ADD (nhóm Giao diện)

**Bằng chứng.** FACT: macos-defaults.com có mục riêng cho Screenshots (disable shadow, include date, location, thumbnail, format) và Finder (show extensions, hidden files, path bar, status bar, default search scope, extension change warning, folders on top…) ([macos-defaults.com](https://macos-defaults.com)); trang “Disable shadow” ghi tested đến Sonoma ([trang](https://macos-defaults.com/screenshots/disable-shadow.html)). FACT: lệnh và cách đọc/xóa giá trị: `defaults write com.apple.screencapture location -string "~/Pictures"`, `defaults delete com.apple.screencapture location && killall SystemUIServer` ([ss64](https://ss64.com/mac/syntax-defaults.html)); `AppleShowAllExtensions`, `ShowPathbar`, `ShowStatusBar`, `_FXSortFoldersFirst`, `InitialKeyRepeat`, `KeyRepeat` ([Zenn 2026](https://zenn.dev/mnb/articles/macos-terminal-setup-2026)).

**Thiết kế (INFERENCE).** Mỗi công tắc: đọc giá trị hiện tại (`defaults read`, ghi nhận “chưa đặt”), ghi giá trị mới, lưu giá trị cũ vào lịch sử, hoàn tác bằng `defaults write` giá trị cũ hoặc `defaults delete`. Tạo thư mục đích trước khi đặt `location`. Phím lặp cần đăng xuất mới có hiệu lực.

**Rủi ro.** Thấp. UNKNOWN: các khóa này còn hiệu lực trên 26/27 không (macos-defaults ghi tested tới Sonoma cho trang đã đọc) — thuộc câu hỏi #11 đã có trong báo cáo.

## 13. Danh sách kernel/system extension bên thứ ba — MAYBE

**Lệnh (FACT LOCAL, không sudo).** `systemextensionsctl list` (LOCAL: Tailscale network extension, Karabiner DriverKit); `kmutil showloaded --list-only --no-kernel-components` (LOCAL: chạy được, in “No variant specified, falling back to release”; lọc bỏ `com.apple.*`). FACT: kmutil không liệt kê system extension, phải dùng `systemextensionsctl` ([LOOBins](https://loobins.io/binaries/kmutil)). FACT: dọn kext cũ là việc nên làm, và cách gỡ đúng là dùng uninstaller của hãng ([Eclectic Light](https://eclecticlight.co/2024/12/03/managing-kernel-extensions)).

**Verdict.** Giá trị chính là cung cấp ngữ cảnh cho mục 7 và 10, nên làm như một phần của chúng, không phải mục menu riêng. Không gỡ kext/system extension từ macopt.

## 14. Dọn phiên bản Chrome cũ trong bundle — MAYBE

**Bằng chứng.** FACT: yêu cầu Mole #225: Chrome để lại bản cũ trong `…/Google Chrome Framework.framework/Versions`; Mole đã thêm cleanup “keeps the Current version intact, removes only older version folders, skips if Chrome is running, supports --dry-run” ([Mole #225](https://github.com/tw93/Mole/issues/225)). FACT LOCAL: máy tác giả có `157.0.8103.79` (732 MB), `157.0.8103.80` (732 MB), `158.0.8127.37` (747 MB), `Current → 158.0.8127.37`, tức ~1,46 GB thừa. FACT LOCAL: `_CodeSignature/CodeResources` của app không chứa chuỗi phiên bản nào; `codesign --verify --deep --strict` **đã báo lỗi** “resource fork, Finder information, or similar detritus not allowed” ở subcomponent framework ngay cả trước khi xóa gì.

**Vì sao chỉ MAYBE.** Xóa bên trong bundle đã ký là thay đổi app của bên thứ ba; UNKNOWN: Chrome updater có tự dọn không và việc xóa có ảnh hưởng chữ ký/Gatekeeper không (lỗi `codesign` LOCAL cho thấy bundle đã không “sạch” sẵn, nhưng chưa chứng minh xóa là an toàn). Nếu làm: chỉ khi Chrome không chạy, giữ `Current`, chuyển vào Trash, dry-run mặc định, sau đó chạy `codesign --verify` và báo kết quả.

## 15. Kiểm tra Gatekeeper/quarantine — MAYBE (chỉ kiểm tra + hướng dẫn)

**Vấn đề.** FACT: Sequoia bỏ cách Control-click > Open để vượt Gatekeeper; phải vào Privacy & Security > Open Anyway ([AppleInsider](https://appleinsider.com/inside/macos-sequoia/tips/whats-changed-in-runtime-protection-for-macos-sequoia), [Michael Tsai](https://mjtsai.com/blog/2024/07/05/sequoia-removes-gatekeeper-contextual-menu-override)). FACT: có lỗi Gatekeeper báo nhầm app đã notarize là “damaged” (dev Michael Tsai trích trong cùng bài). Lệnh phổ biến `xattr -dr com.apple.quarantine <app>` “removes a real safety check” ([pixelbullion](https://pixelbullion.com/mac-app-is-damaged-and-cant-be-opened)).

**Lệnh chỉ đọc.** `xattr -p com.apple.quarantine <app>`, `spctl --assess --type execute -vv <app>`, `codesign -dv --verbose=2 <app>` (FACT LOCAL: cả ba lệnh có sẵn).

**Verdict.** Làm phần chẩn đoán (“app bị chặn vì chưa notarize / chữ ký hỏng / chỉ là quarantine”) và chỉ đường tới Open Anyway. Gỡ quarantine chỉ là tùy chọn ẩn, xác nhận 2 bước, ghi rõ mất lớp bảo vệ. Rủi ro bảo mật cao nếu biến thành nút một chạm.

## 16. Trạng thái & lịch sử cập nhật phần mềm — MAYBE

**Lệnh (FACT LOCAL).** `softwareupdate --list` (cần mạng), `softwareupdate --history` (không sudo; LOCAL liệt kê CLT 14.2/14.3), `softwareupdate --list-full-installers`, `--dump-state` (ghi vào `/var/log/install.log`). FACT: Eclectic Light 07/2026 tổng hợp các lệnh này và `xprotect check/update` cho 15+ ([Eclectic Light](https://eclecticlight.co/2026/07/30/take-control-of-updates-using-softwareupdate)). FACT: Apple dùng `--list-full-installers` khi Software Update bị kẹt ([Apple 102662](https://support.apple.com/en-us/102662)).

**Verdict.** Mục Tổng quan đã có “cập nhật bảo mật”; chỉ nên mở rộng mục đó (thêm `--history` và số bản cập nhật chờ), không thêm mục mới. Không tự cài.

## 17. Reset QuickLook — MAYBE

FACT LOCAL: `qlmanage -h` có `-r` (“Force reloading Generators list”) và `-r cache` (“Reset thumbnail disk cache”). FACT: Mole `mo optimize` làm “QuickLook thumbnails refreshed / Icon services cache rebuilt” (Mole README). Không sudo, rủi ro thấp. Bằng chứng người dùng gặp lỗi preview trong 2025–2026: **UNKNOWN** (chưa tìm được thread cụ thể), nên MAYBE.

## 18. FileProvider “ma” sau khi gỡ app cloud — MAYBE (chỉ liệt kê)

**Bằng chứng.** FACT: một người dùng M1 Max trên Tahoe tìm thấy 4 extension FileProvider của app đã gỡ (Google Drive, Dropbox, CloudMounter, KeepIt) quét “every single second for over 16 hours”, gây trễ gõ phím; cách xem: `brctl log -w --shorten`; thư mục `~/Library/Application Support/FileProvider/` ([zettel.org](https://zettel.org/the-week-i-spent-fixing-my-macbooks-post-tahoe-performance-issues)). Đây là một báo cáo đơn lẻ.

**Lệnh (FACT LOCAL).** `fileproviderctl listproviders` (LOCAL: chỉ `com.apple.CloudDocs.MobileDocumentsFileProvider`), `pluginkit -m -p com.apple.fileprovider-nonui` (LOCAL: liệt kê extension iCloud/Photos). `ls ~/Library/Application Support/FileProvider/` → **“Operation not permitted”** khi Terminal không có Full Disk Access.

**Verdict.** Chỉ liệt kê và so với app còn cài; xóa thư mục FileProvider + `pkill -9 fileproviderd` như bài gốc là thao tác mạnh tay, không nên tự động. Cần FDA.

## 19. Wi-Fi rớt sau cập nhật/ngủ — MAYBE

**Bằng chứng.** FACT: OS X Daily có bài “How to Fix Wi-Fi Dropping in MacOS Sequoia & Tahoe” (xóa cấu hình mạng) ([OS X Daily](https://osxdaily.com/2025/07/11/how-to-fix-wi-fi-dropping-in-macos-sequoia-tahoe)); r/MacOS khuyên “fully forget your home network … then re-add it” ([Reddit](https://www.reddit.com/r/MacOS/comments/1tkuxoc/wifi_keeps_dropping)). FACT: Private Wi-Fi Address có Off/Fixed/Rotating trên macOS 15+ ([Apple 102509](https://support.apple.com/en-us/102509)); địa chỉ Rotating làm reservation DHCP theo MAC hỏng ([HomeTechOps](https://hometechops.com/mac/mac-wifi-keeps-dropping-after-update)).

**Lệnh.** `networksetup -listpreferredwirelessnetworks en0` (FACT LOCAL: `networksetup` có sẵn), quên mạng: `sudo networksetup -removepreferredwirelessnetwork en0 "<SSID>"`. UNKNOWN: có lệnh CLI đọc/đổi chế độ Private Wi-Fi Address hay không — chưa tìm thấy, nên chỉ hướng dẫn qua Settings.

**Verdict.** Mục Mạng đã có wdutil/DHCP/DNS; chỉ thêm một checklist + “quên mạng” có xác nhận. Không xóa plist trong `/Library/Preferences/SystemConfiguration` (mất toàn bộ cấu hình mạng).

## 20. `NSAutoHeuristicEnabled` (gõ phím trễ trên Tahoe) — MAYBE

FACT: bài zettel.org ghi `defaults write -g NSAutoHeuristicEnabled -bool false` giúp hết trễ gõ trên 26.x, hoàn tác bằng `defaults delete -g NSAutoHeuristicEnabled`, dẫn một thread Reddit. Chỉ có một nguồn trực tiếp; UNKNOWN: Apple có tài liệu hóa khóa này, tác dụng phụ, và 27 còn cần không. Rủi ro thấp, hoàn tác dễ; để MAYBE cho tới khi có thêm bằng chứng.

## 21. Homebrew health — MAYBE

`brew` không phải stock; chỉ hiện khi `command -v brew` có. `brew doctor` và `brew cleanup -n` là lệnh của Homebrew. Lộ trình đã có “cache dev (brew…)”, nên đây chỉ là phần mở rộng nhỏ. Bằng chứng người dùng 2025–2026 cụ thể: UNKNOWN.

## 22. Workaround `CHROME_HEADLESS=1` — SKIP

FACT: `launchctl setenv CHROME_HEADLESS 1` tắt bóng cửa sổ Electron để tránh lỗi, “which makes them ugly” (gist tkafka); bài zettel.org cài nó bằng LaunchAgent. Lý do SKIP (INFERENCE): ảnh hưởng mọi app Chromium/Electron, cài thêm LaunchAgent (đúng loại thứ mục 2 khuyên dọn), và các app lớn đã cập nhật Electron (LOCAL: cả 8 app không còn `_cornerMask`). Mục 6 + “cập nhật app” là đủ.

## 23. `lsregister -kill` — SKIP

FACT: Eclectic Light/Michael Tsai: trên Sequoia lệnh này “is likely to wreak havoc … its effects on System Settings can be catastrophic. This can remove its entire contents, and even blow the wallpaper away” ([Michael Tsai](https://mjtsai.com/blog/2025/03/28/controlling-launch-services-in-sequoia), [Eclectic Light](https://eclecticlight.co/2025/03/27/controlling-launchservices-in-macos-sequoia)). Mole cũng bỏ bước `lsregister -u` vì không hoạt động trên 15+ (Mole #1395). Nhiều hướng dẫn cũ (OS X Daily 2013) vẫn khuyên lệnh này, nên macopt nên **cảnh báo** nếu người dùng hỏi, không cung cấp.

## 24. Tìm file trùng lặp — SKIP

Không tìm thấy bằng chứng đây là nỗi đau nổi bật trong 2025–2026 cho đối tượng macopt; cần băm (`shasum`) toàn bộ ổ, chậm, và APFS clone làm sai số dung lượng (Mole README ghi “File-by-file scans count APFS clones that share all blocks once”). Phân tích dung lượng đã có trong lộ trình bao phần lớn nhu cầu.

## 25. Bảo trì tự động theo lịch — SKIP

FACT: Mole có issue “Manage scheduled tasks” ([Mole #259](https://github.com/tw93/Mole/issues/259)), đóng sau 30 phút. INFERENCE: macopt tự cài LaunchAgent để chạy dọn dẹp định kỳ đi ngược nguyên tắc “không tự sửa gì” của Tổng quan và tạo thêm background item; YAGNI.

---

## Ghi chú phụ cho người triển khai

- **Shim của Xcode:** ngoài `lipo`, các lệnh `strings`, `otool`, `git`, `make` trong `/usr/bin` cũng là shim `xcrun` (FACT LOCAL cho `git`/`make`; gist tkafka ghi `strings` cần Xcode tools). macopt nên có danh sách cấm hoặc kiểm `xcode-select -p` trước khi gọi.
- **Spotlight tắt làm hỏng vài công cụ hệ thống:** FACT LOCAL: máy tác giả có `Indexing disabled` trên `/`, và `system_profiler SPApplicationsDataType` trả rỗng; `mdfind "kind:app"` trong gist tkafka cũng sẽ hỏng (gist đã chuyển sang `find`). Mọi quét app nên dùng `find`/glob.
- **`log` trong zsh:** gọi `/usr/bin/log`.
- **Full Disk Access:** mục 3, 11, 18 có phần cần FDA; nên phát hiện bằng cách thử đọc một thư mục được bảo vệ và báo rõ thay vì im lặng bỏ qua.

## Nguồn chính đã đọc trực tiếp

Mole README (raw), Mole issues #225/#1395/#259 và API danh sách enhancement (379 issue, phản ứng cao nhất chỉ 5 — không có yêu cầu nào vượt trội), gist tkafka, bài zettel.org, Apple 102527/102172/102509/102662, Apple Deployment guide về BTM, Eclectic Light (BTM 12/2025, panic 2025, softwareupdate 07/2026, LaunchServices 03/2025, kext 12/2024, Time Machine), Michael Tsai (Electron, Spotlight, Gatekeeper, LaunchServices), MacRumors (Rosetta 27.2, Sonoma sleep), Reddit (coreaudiod, WindowServer, Golden Gate megathread). Các trang video/YouTube và blog thương mại chỉ dùng làm tín hiệu “người dùng có gặp”, không dùng làm nguồn cho lệnh.
