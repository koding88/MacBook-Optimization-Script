# Xác minh trực tuyến: command-line tools, `defaults` keys, monitoring (macOS 10.15 → 27)

- Ngày nghiên cứu: 2026-11-28. Phạm vi hỗ trợ của macopt: **10.15 Catalina → 27 Golden Gate** (27 chỉ có trên Apple Silicon; Intel dừng ở 26).
- Phương pháp: web search + fetch (nguồn có URL bên dưới), đọc mã nguồn Apple OSS (`apple-oss-distributions/xnu`, `system_cmds`) trên GitHub, và vài lệnh **chỉ đọc** trên máy cục bộ (M2 Pro, **macOS 13.2 22D49**, không sudo). Kết quả cục bộ chỉ chứng minh cho 13.2.
- Quy ước: **FACT** = đã thấy trực tiếp trong nguồn (ghi rõ phiên bản macOS mà nguồn nói tới). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.
- Ánh xạ tag mã nguồn → phiên bản macOS (xnu-6153 = 10.15, xnu-7195 = 11, xnu-8019 = 12; system_cmds-854 = 10.15, 880 = 11) là kiến thức chung, **chưa được xác minh lại trong phiên này**. Ngày commit của tag thì đã đọc qua GitHub API.

---

## 1. `periodic` (/usr/sbin/periodic, /etc/periodic)

**Kết luận ngắn:** Bị gỡ **từ macOS 15.0**, và cũng không còn trên 26.x. Hai nguồn heise và Mole #777 thực ra không mâu thuẫn: #777 viết "macOS 15 (Sonoma)" là ghi sai tên (15 là Sequoia), còn issue gốc #767 cho thấy `ls` thực tế trên 26.4.1.

**FACT**
- Eclectic Light (Howard Oakley), 2024-11-06: "the `periodic` scheduled maintenance command tool has been removed from macOS 15.0"; theo tác giả, Sonoma có lẽ đã không còn dùng nó cho bảo trì định kỳ; nên dùng launchd. https://eclecticlight.co/2024/11/06/sequoia-catches-periodic-and-vms/
- heise / Mac & i, 2024-11-07, dựa trên bài trên: macOS 15 gỡ `periodic`. https://www.heise.de/en/news/Cleanup-scripts-macOS-15-removes-periodic-but-no-longer-needs-it-10007870.html
- Mole issue #767 (2026-04-21), **macOS 26.4.1 (25E253)**: `ls /usr/sbin/periodic` → "No such file or directory"; `ls /etc/periodic/` → "No such file or directory". https://github.com/tw93/Mole/issues/767
- Mole issue #777 (2026-04-22): `sudo: periodic: command not found`, ghi "macOS 15 (Sonoma) and later"; owner đóng issue vì trùng #767. https://github.com/tw93/Mole/issues/777
- Máy cục bộ **13.2**: `/usr/sbin/periodic` có (mtime 2023-01-14); `/etc/periodic/daily` có.

**INFERENCE**
- 10.15/11/12/13/14 vẫn có `periodic`: đã thấy trực tiếp trên 13.2; với 10.15/11 thì suy ra từ việc nó chỉ bị gỡ ở 15.0.
- 27: không có. Lý do suy luận: đã bị gỡ từ 15 và không thấy nguồn nào nói Apple thêm lại.

**UNKNOWN**
- Chưa có Apple release note chính thức nào ghi việc gỡ. Không mở được Ask Different #475455 (bị Cloudflare chặn). Cách kiểm tra: `ls /usr/sbin/periodic` trên một máy hoặc VM 15.x.

**Ảnh hưởng tới code macopt**
- Chỉ gọi khi lệnh tồn tại: `[[ -x /usr/sbin/periodic ]]`. Nếu không có thì báo "không áp dụng" và **không tính là lỗi** (Mole đã phải sửa đúng lỗi này).
- Trên 10.15–14 có thể vẫn đưa ra `sudo periodic daily weekly monthly`, nhưng ghi rõ lợi ích gần như bằng 0 (logd tự quản lý log).
- **Catalina/Big Sur:** có `periodic` (suy luận). Giữ nhánh này cho ≤14.

---

## 2. Các tool bảo trì: `atsutil`, `diskutil resetUserPermissions`, `log erase --all`, `mdutil -E`, `tmutil listlocalsnapshots`, `purge`, `trimforce`, `wdutil`, `networkQuality`, `caffeinate`

**Kết luận ngắn:** Tất cả vẫn còn tới ít nhất 26 theo những gì nguồn cho thấy. Có hai thay đổi hành vi quan trọng: `atsutil server …` đã chết từ 14, và `atsutil databases -remove` vẫn chạy nhưng có thể in lỗi. `resetUserPermissions` không còn được Apple khuyến nghị. Với 27, nhiều tool chưa có nguồn xác nhận trực tiếp.

**FACT**
- `atsutil`: Adobe Community, **macOS 26.1**, 2025-11-14. `sudo atsutil databases -remove` vẫn chạy và xoá được `/var/folders/.../com.apple.FontRegistry`, nhưng in `NSCocoaErrorDomain Code=4 … No such file or directory` cho một thư mục không tồn tại. `atsutil server -shutdown` và `atsutil server -ping` in ra **"ATS is not supported starting macOS 14."** https://community.adobe.com/questions-652/illustrator-freezes-and-won-t-open-after-updating-macos-to-tahoe-26-1-817981
- `atsutil databases -remove` còn được dùng trên **15.3.1** (Zotero forum) và trên "Tahoe 26.5 beta" (soloterm/solo #116). https://forums.zotero.org/discussion/131711/ , https://github.com/soloterm/solo/issues/116
- `diskutil resetUserPermissions`: Eclectic Light, 2025-10-27. Apple đã rút support note về repair Home permissions từ thời Big Sur beta (06/2020). Tác giả khuyên **không** chạy `repairHomePermissions`. https://eclecticlight.co/2025/10/27/should-you-repair-permissions
- `log`: Unified Log có từ 10.12. Từ 10.12.4, mọi truy cập log cần quyền admin. **Trên 26, nội dung các entry ghi qua NSLog bị thay bằng `<private>`** (Eclectic Light, 2025-09-23). https://eclecticlight.co/2025/09/23/inside-the-unified-log-1-goals-and-architecture ; man/ss64 vẫn liệt kê `log erase [--all] [--ttl]`. https://ss64.com/mac/log.html
- `mdutil -E` / `-Eia`: vẫn được hướng dẫn dùng trên **26** (iDownloadBlog 2025-12-31) và trên "Golden Gate" (drbuho). https://www.idownloadblog.com/2025/12/31/fix-mac-spotlight-search-issues , https://www.drbuho.com/how-to/rebuild-spotlight-index
- `purge`: vẫn cần `sudo` và chỉ làm trống disk cache, không đụng tới anonymous memory (theo man page, được trích trong bài 2026). https://www.theodorehq.com/shiny/blog/does-sudo-purge-work-apple-silicon
- `trimforce`: chỉ dành cho SSD bên thứ ba gắn qua AHCI. SSD do Apple lắp tự bật TRIM sẵn. https://ss64.com/mac/trimforce.html , https://osxdaily.com/2015/10/29/use-trimforce-trim-ssd-mac-os-x
- `wdutil`: man page ghi "first appeared in Mac OS X Version 10.9". Bản man page được hiển thị có chân trang **macOS 27.2**, tức tool vẫn còn trên 27.2. https://manp.gs/mac/8/wdutil . Từ 14.4, mọi option của `wdutil` đều cần sudo (Intuitibits). https://www.intuitibits.com/2024/03/14/goodbye-airport
- `networkQuality`: xuất hiện từ macOS 12 Monterey (Eclectic Light; TidBITS 2024). https://eclecticlight.co/2023/12/09/where-have-the-network-tools-gone , https://tidbits.com/2024/08/07/devontechnologies-resurrects-network-utility
- `caffeinate`: có từ OS X 10.8 (CNET; Ask Different). https://www.cnet.com/tech/computing/caffeinate-mountain-lion-to-prevent-it-from-sleeping
- Máy cục bộ **13.2**: có đủ `networkQuality`, `wdutil`, `caffeinate`, `trimforce`, `purge`, `atsutil`, `powermetrics`, `tmutil`, `mdutil`, `/usr/bin/log`. Lưu ý: trong **zsh**, `log` là **builtin** (`command -v log` → `log`). Bash không bị vấn đề này.
- Liên quan, phát hiện thêm: trên **27.0**, `hdiutil` bị **deprecated** và Apple bảo dùng `diskutil image` (theo man page beta 27, lapcatsoftware 2026-08-07). https://lapcatsoftware.com/articles/2026/8/7.html . Release notes 27: "Apps can no longer access the local TCC database directly." https://developer.apple.com/documentation/macos-release-notes/macos-27-release-notes

**INFERENCE**
- `tmutil listlocalsnapshots /`, `caffeinate` và `purge` hầu như chắc vẫn còn trên 26/27: chúng được dùng rộng rãi và không thấy báo cáo nào về việc bị gỡ. Nhưng chưa có nguồn nào cho 27 mà ghi rõ tên chúng.
- `trimforce` vô nghĩa trên Apple Silicon vì không có SSD AHCI bên thứ ba bên trong máy.
- `log erase --all` cần sudo; SIP không chặn lệnh này. Chưa thấy báo cáo lỗi trên 15/26.

**UNKNOWN**
- `diskutil resetUserPermissions` trên 26/27: còn verb này không, chạy có lỗi không. Cách kiểm tra: `diskutil 2>&1 | grep -i resetUserPermissions`.
- `trimforce`, `atsutil`, `purge`, `tmutil` trên 27: chưa có nguồn trực tiếp. Cách kiểm tra: `command -v` trên một máy 27.
- Đã thấy `log erase --all` liệt kê trong tài liệu nhưng chưa thấy ai chạy nó trên 26/27.

**Ảnh hưởng tới code macopt**
- Kiểm tra `command -v` hoặc `-x` trước mọi lệnh. Trên ≥14, **không** gọi `atsutil server -shutdown/-ping`; chỉ chạy `atsutil databases -remove(User)` rồi khuyên khởi động lại. Coi exit/stderr "No such file" là kết quả chấp nhận được.
- Bỏ `resetUserPermissions` khỏi danh sách "tối ưu", hoặc đánh dấu là legacy và không khuyến nghị.
- `trimforce`: chỉ hiện trên Intel và chỉ khi có SSD SATA bên thứ ba. Ẩn trên Apple Silicon.
- `log`: gọi bằng `/usr/bin/log` để không vô tình dùng builtin của zsh.
- Nếu macopt dùng `hdiutil` thì chuẩn bị nhánh `diskutil image` cho 27.
- **Catalina/Big Sur:** không có `networkQuality`. `atsutil server -shutdown/-ping` vẫn chạy (thông báo lỗi trên chỉ có từ 14). `log`, `caffeinate`, `purge`, `trimforce`, `wdutil` đều đã có từ trước 10.15.

---

## 3. `defaults` keys trên 26/27

**Kết luận ngắn:** Các key "kinh điển" vẫn còn trong nix-darwin hiện tại, nhưng hiệu lực trên 26/27 không đồng đều. `springboard-*` vô nghĩa từ 26 vì Launchpad đã bị gỡ. `expose-animation-duration` bị báo là không còn tác dụng. `NSAutomaticWindowAnimationsEnabled` không tắt được animation cửa sổ mới của Tahoe. Chưa tìm được key `defaults` nào cho Clear/Tinted (26.1) hay cho slider (27).

**FACT**
- `DSDontWriteNetworkStores`: Apple support 102064 (cập nhật 2024-02-29) vẫn hướng dẫn `defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool TRUE` rồi logout/login. Trang này **không** nhắc `DSDontWriteUSBStores`. https://support.apple.com/en-us/102064
- Nasuni (cập nhật 2026-10-29): trên **10.14 trở lên**, client vẫn tạo `.DS_Store`, nhưng client có bật setting sẽ bỏ qua chúng khi liệt kê thư mục mạng. Riêng việc **chặn `.DS_Store` phía server** thì "incompatible with macOS Tahoe (26) and macOS Golden Gate (27)". https://docs.nasuni.com/docs/macos-best-practices
- nix-darwin (master, đọc 2026-11-28) vẫn khai báo `dock.autohide-delay`, `dock.autohide-time-modifier`, `dock.expose-animation-duration`, `dock.launchanim`, `dock.mineffect` (genie/suck/scale), `NSGlobalDomain.NSAutomaticWindowAnimationsEnabled`, `NSGlobalDomain.NSWindowResizeTime`. https://raw.githubusercontent.com/nix-darwin/nix-darwin/master/modules/system/defaults/dock.nix , …/NSGlobalDomain.nix
- `expose-animation-duration`: FastMissionControl viết "This no longer works on modern macOS" (không nêu phiên bản). Từ **Sierra** đã có báo cáo key này không tác dụng (mathiasbynens/dotfiles #711). https://tomeraviv.github.io/FastMissionControl , https://github.com/mathiasbynens/dotfiles/issues/711
- **27 (beta, 2026-06-11)**, Stephan Casas (cựu macOS @ OpenAI): ghi `AnimationSpeed` vào domain `com.apple.WindowManager` sẽ chỉnh được tốc độ animation Mission Control. Giá trị khoảng 5 là vừa, trên 15 là quá. Không rõ chiều tăng/giảm. https://x.com/stephancasas/status/2064910424156565663
- `NSAutomaticWindowAnimationsEnabled`, **26** (Gus Mueller, Mastodon 2025-11-05): Tahoe thêm animation mở/đóng document window; đặt key về NO thì "don't change anything". https://mastodon.social/@ccgus/115499330805867015
- Launchpad bị gỡ ở 26; từ beta 5, mã Launchpad đã bị xoá khỏi hệ thống, nên FeatureFlag `SpotlightUI.plist SpotlightPlus` không còn đưa nó trở lại được (LaunchOS blog). https://launchosapp.com/blog/en/how-to-get-launchpad-back ; https://appgridmac.com/launchpad-removed-macos-tahoe
- Liquid Glass: `defaults write -g com.apple.SwiftUI.DisableSolarium -bool YES` được báo là hoạt động trên **26.0** (Ask Different, Léo Natan trên mjtsai 2025-08-14). Kèm lỗi hiển thị như icon menu bar biến mất (TidBITS Talk, 2025-10). https://apple.stackexchange.com/questions/481534 , https://talk.tidbits.com/t/how-to-turn-liquid-glass-into-a-solid-interface/32091
- 26.1 thêm lựa chọn Clear/Tinted trong System Settings > Appearance (Apple support 122868; TechCrunch). https://support.apple.com/en-gu/122868
- 27 thêm một slider Liquid Glass trong Appearance. Chạm vào slider sẽ **tắt Reduce Transparency** (Mike Brogan, 2026-11). Riêng menu bar thì chỉnh bằng System Settings > Menu Bar > "Show menu bar background". https://mikebroganconsulting.com/2026/11/tone-down-liquid-glass-with-macos-27s-new-appearance-slider
- Eclectic Light (2025-12-28): Reduce Transparency trên 26.1/26.2 "no longer reduces transparency in any useful way". https://eclecticlight.co/2025/12/28/last-year-on-my-mac-look-back-in-disbelief

**INFERENCE**
- `autohide-delay` và `autohide-time-modifier` vẫn được nhiều blog năm 2025 khuyên dùng, kể cả một blog tên "Making macOS Tahoe Usable". Có lẽ chúng vẫn hoạt động trên 26, nhưng chưa thấy ai xác nhận rõ ràng bằng thử nghiệm.
- `springboard-*` không còn tác dụng trên 26/27 vì Launchpad không còn tồn tại.
- `DisableSolarium` là cờ debug, không được hỗ trợ. Có rủi ro bị gỡ hoặc gây lỗi UI.

**UNKNOWN**
- Tên key/domain của **Clear/Tinted (26.1)** và của **slider (27)**: không tìm thấy nguồn công khai nào. Cách kiểm tra: `defaults read > a.txt`, đổi setting trong UI, `defaults read > b.txt`, `diff`. Có thể dùng thêm `log stream --predicate 'process == "cfprefsd"'`.
- `DisableSolarium` trên 26.1+ và 27: chưa có xác nhận còn hay mất.
- `mineffect`, `launchanim`, `NSWindowResizeTime`, `DSDontWriteUSBStores` trên 26/27: không tìm được báo cáo cụ thể nào.

**Ảnh hưởng tới code macopt**
- Gắn các tweak theo phiên bản: ẩn `springboard-*` trên ≥26. Không hứa `expose-animation-duration` có tác dụng. Với `NSAutomaticWindowAnimationsEnabled` thì ghi chú rằng nó không tắt được animation mới của Tahoe.
- Không tự động ghi `DisableSolarium` hay các key Liquid Glass chưa được xác minh. Thay vào đó, hướng người dùng tới System Settings (Appearance / Accessibility).
- Coi `AnimationSpeed` trong `com.apple.WindowManager` (27) là thử nghiệm và cần xác minh trên máy 27 trước khi dùng.
- Luôn có lệnh `defaults delete` để hoàn tác.
- **Catalina/Big Sur:** có Launchpad nên `springboard-show-duration/-hide-duration/-page-duration` vẫn áp dụng được (suy luận: cũ nhất có tài liệu từ OS X Lion, osxdaily 2012). Không có Liquid Glass. Các key Dock/NSGlobalDomain trên đều có tài liệu từ trước 10.15.

---

## 4. Spotlight trên 26/27: Apps thay Launchpad. `mdutil -i off` có làm hỏng việc mở app không?

**Kết luận ngắn:** Không tìm thấy báo cáo nào thử đúng tình huống "tắt indexing rồi dùng Apps". Tuy nhiên có nhiều bằng chứng gián tiếp: khi index hỏng hoặc bị tắt trên 26, Spotlight không còn tìm thấy app. Nên coi tắt indexing trên 26/27 là **rủi ro cao**.

**FACT**
- Eclectic Light, 2026-01-16, **Tahoe**: `sudo mdutil -a -i off` chuyển sang `kMDConfigSearchLevelFSSearchOnly` và vẫn tìm được file trên Data volume, tức "isn't as thorough or reliable". `sudo mdutil -a -d` chuyển sang `kMDConfigSearchLevelOff`: "all attempts to search will fail to return any hits". `mds`, `Spotlight`, `spotlightknowledged` vẫn chạy. Muốn bật lại thì dùng `sudo mdutil -a -i on`. https://eclecticlight.co/2026/01/16/can-you-disable-spotlight-and-siri-in-macos-tahoe
- Reddit r/MacOSBeta, Tahoe Public Beta 1: khi `mdutil -sa` báo "Indexing and searching disabled", Spotlight "wouldn't show any local apps or files - just web results". https://www.reddit.com/r/MacOSBeta/comments/1mob0co/
- MPU Talk, Tahoe: sau một "indexing problem", Cmd-Space chỉ còn gợi ý app iPhone Mirroring; trong Apps view thấy app trong danh sách nhưng gõ tên thì app biến mất. Reindex thì hết. https://talk.macpowerusers.com/t/anyone-else-have-tahoe-break-the-ability-to-find-apps/42957
- Apple Support: loại trừ thư mục khỏi Spotlight có thể khiến không được thông báo cập nhật app. Loại trừ cả ổ đĩa thì "you won't be notified about any updates". https://support.apple.com/guide/mac-help/prevent-spotlight-searches-specific-folders-mchl1bb43b84/mac

**INFERENCE**
- Chức năng tìm app trong Spotlight và Apps trên 26/27 phụ thuộc vào index. `mdutil -a -d` gần như chắc chắn làm hỏng việc gõ tên để mở app. `-i off` có thể hỏng một phần.
- Danh sách duyệt trong Apps có thể dùng LaunchServices thay vì index. Chưa có bằng chứng.

**UNKNOWN**
- Hành vi chính xác của Apps view trên 26/27 khi chạy `mdutil -i off /` hoặc `-a -d`. Cách kiểm tra (trên VM): chạy `sudo mdutil -a -i off` → mở Apps (Cmd-Space, Cmd-1), gõ "Safari" → ghi kết quả. Lặp lại với `-a -d`. Hoàn tác bằng `sudo mdutil -a -i on`.

**Ảnh hưởng tới code macopt**
- Trên ≥26, **không** đưa "tắt Spotlight" vào preset. Nếu vẫn cung cấp thì cảnh báo rằng việc tìm và mở app qua Cmd-Space/Apps có thể hỏng và thông báo cập nhật có thể mất. Luôn kèm lệnh hoàn tác `sudo mdutil -a -i on`.
- Ưu tiên `mdutil -E` (rebuild index) như một thao tác sửa lỗi, không phải tối ưu.
- **Catalina/Big Sur:** có Launchpad, nên vẫn mở app được dù tắt indexing. Trên 10.15+, Data volume là `/System/Volumes/Data`, nên dùng `-a` hoặc nêu cả hai đường dẫn.

---

## 5. `powermetrics` samplers; nhiệt độ/quạt không cần sudo

**Kết luận ngắn:** Trên Apple Silicon **không có sampler `smc`**, nên không có °C hay RPM quạt từ công cụ có sẵn. Không cần sudo, chỉ đọc được: (a) `pmset -g therm` cho cảnh báo nhiệt, (b) nhiệt độ **pin** qua `ioreg`. Trên 27, cấu trúc ioreg của pin đã thay đổi.

**FACT**
- Plumby, chạy trên **M2 Max, macOS 26.2** (2026-10-22): `powermetrics --help` (không cần sudo) liệt kê `tasks, battery, network, disk, interrupts, cpu_power, thermal, sfi, gpu_power, ane_power`. Không có `smc`; `--samplers smc` → "unrecognized sampler: smc". https://plumby.app/guides/monitor-cpu-temperature-mac
- Máy cục bộ **13.2 (M2 Pro)**: `powermetrics -h` in đúng danh sách 10 sampler trên, nhóm `default` = tất cả trừ `thermal` và `sfi`.
- Ask Different 476056 (Mac Studio M2 Max): `powermetrics: unrecognized sampler: smc`. https://apple.stackexchange.com/questions/476056
- Mole blog và arstech (2026): trên Apple Silicon phải dùng app bên thứ ba để có °C/RPM. `pmset -g therm` không cần admin nhưng không cho ra độ. README của macmon (theo arstech 2026-10-31) cho biết trên **macOS 27** nhiệt độ có thể trả về rỗng. https://mole.fit/blog/how-to-check-mac-temperature , https://arstech.net/check-mac-temperature-fan-speed-apple-silicon
- Amberion (11/2026): "On macOS 27, FccComp1 and the rest of the detailed data moved one level down, to **AppleSmartBatteryPack**". Bản 1.2.0 của app này đọc sai thành "100% health và 0 °C" trên 27. https://amberion.watch/battery-accuracy
- Máy cục bộ **13.2**: `ioreg -rn AppleSmartBattery` cho `"Temperature" = 3039` và `"VirtualTemperature" = 3069` (đơn vị 0,01 °C, tức ~30,4 °C). Không cần sudo. `pmset -g therm` in ra 3 dòng "Note: No … has been recorded".

**INFERENCE**
- Sampler list trên 27 có lẽ giống 26. `smc` chắc chắn vẫn không có trên Apple Silicon.
- Trên 27, key `Temperature` có thể vẫn nằm trên `AppleSmartBattery`, cũng có thể đã chuyển xuống `AppleSmartBatteryPack`. Lỗi "0 °C" của Amberion là dấu hiệu nghiêng về khả năng đã chuyển.
- CPU die temp và RPM quạt trên Apple Silicon chỉ lấy được qua API IOHIDEventSystem (private) hoặc SMC. Với script bash thuần thì không làm được nếu không có binary trợ giúp. `swift` cần Xcode hoặc CLT.

**UNKNOWN**
- Danh sách sampler và key nhiệt độ pin trên 27. Cách kiểm tra: `powermetrics -h`; `ioreg -rn AppleSmartBattery | grep -i temp`; `ioreg -r -c AppleSmartBatteryPack | grep -i temp`.
- Có nguồn RPM quạt nào không cần sudo trên Apple Silicon không: không tìm thấy.

**Ảnh hưởng tới code macopt**
- Phát hiện sampler từ output `powermetrics -h` (không sudo) thay vì hardcode. Trên Apple Silicon không gọi `smc`. Trên Intel thì `smc` vẫn có (Plumby/Mole).
- Ô nhiệt độ của dashboard: hiện "Battery temp" từ ioreg, thử cả `AppleSmartBattery` lẫn `AppleSmartBatteryPack`, đổi đơn vị /100. Hiện "Thermal warning" từ `pmset -g therm`. CPU temp và quạt để "N/A (cần app bên thứ ba)", tuyệt đối không hiện số giả.
- **Catalina/Big Sur:** Intel có `powermetrics --samplers smc` (cần sudo) để lấy CPU die temp và quạt (man page: "On supported platforms"). Máy M1 chạy Big Sur không có `smc`. `pmset -g therm` trên Intel in ra `CPU_Speed_Limit`, `CPU_Scheduler_Limit`, `CPU_Available_CPUs` (plugin xbar). https://xbarapp.com/docs/plugins/System/cpu-thermal-throttle.30s.sh.html

---

## 6. Độ ổn định định dạng output: `vm_stat`, `netstat -ibn`, `top -l`, `pmset -g batt`, `system_profiler SPPowerDataType`

**Kết luận ngắn:** Đọc trực tiếp mã nguồn thì thấy nhãn của `vm_stat` không đổi từ 10.15 tới 26.x. Bản mới (06/2026) **thêm các dòng MTE ở cuối**, chỉ trên phần cứng có MTE. Không tìm thấy báo cáo parser bị hỏng cho `netstat`, `top`, `pmset -g batt`. Thay đổi đáng chú ý nhất là **ioreg pin trên 27**.

**FACT**
- `vm_stat.c` trong system_cmds-854.100.3 (10.15) và system_cmds-1039 (commit 2025-10-16): cùng bộ nhãn `Pages free:`, `Pages active:`, `Pages inactive:`, `Pages speculative:`, `Pages throttled:`, `Pages wired down:`, `Pages purgeable:`, `"Translation faults":`, `Pages copy-on-write:`, `Pages zero filled:`, `Pages reactivated:`, `Pages purged:`, `File-backed pages:`, `Anonymous pages:`, `Pages stored in compressor:`, `Pages occupied by compressor:`, `Decompressions:`, `Compressions:`, `Pageins:`, `Pageouts:`, `Swapins:`, `Swapouts:`. `Pages free` = free_count − speculative_count ở cả hai bản. Header là `Mach Virtual Memory Statistics: (page size of %llu bytes)`. https://github.com/apple-oss-distributions/system_cmds
- system_cmds-1042.120.1 (commit 2026-06-15): giữ nguyên các dòng trên, thêm vào cuối `if (has_mte)` gồm `Pages tagged:`, `Pages tagged resident:`, `Pages tagged compressed:`, `Pages tag-storage…`, `Bytes of compressed tags:`, `Tagged compressions:`, `Tagged decompressions:`. Thư mục nguồn đổi từ `vm_stat.tproj/` sang `vm_stat/`.
- Page size là 16384 trên Apple Silicon và 4096 trên Intel (gotofritz 2025 và các nguồn khác). Máy cục bộ 13.2 không in lại ở đây.
- `system_profiler SPPowerDataType` trên bản 2026 vẫn có `Cycle Count:`, `Condition:`, `Maximum Capacity:`, `State of Charge (%):` (purplelink guide 2026; không ghi phiên bản). https://purplelink.llc/guides/check-mac-battery-health-voltage-and-cycle-count
- Jamf EA: trên Apple Silicon lấy `Maximum Capacity` từ `system_profiler`, còn Intel dùng `ioreg … MaxCapacity`. https://community.jamf.com/general-discussions-2/macbook-battery-health-information-22241
- 27: dữ liệu chi tiết của pin trong ioreg chuyển sang `AppleSmartBatteryPack` (Amberion, xem mục 5).
- `pmset -g batt`, dạng output vẫn được trích trong tài liệu: `Now drawing from 'Battery Power'` và `-InternalBattery-0 68%; discharging; 12:39 remaining present: true` (Hexnode, không rõ phiên bản).

**INFERENCE**
- Phiên bản system_cmds-1039 tương ứng 26.0 và 1042.120.1 tương ứng khoảng 26.5/26.6 là suy từ ngày commit. Bản cho 27 chưa thấy được công bố trong danh sách tag.
- MTE là tính năng phần cứng của các chip mới (M5?), chưa xác minh. Trên máy cũ, output `vm_stat` không đổi.

**UNKNOWN**
- `netstat -ibn`, `top -l 1`, `pmset -g batt` trên 26/27: không tìm thấy issue nào của Stats/Mole/fastfetch/btop báo hỏng parser. Đây là "không có bằng chứng", không phải bằng chứng "không đổi". Cách kiểm tra: chạy trên VM 26/27 rồi diff với 15.
- `system_profiler SPPowerDataType` có `Maximum Capacity` trên 10.15/11 không.

**Ảnh hưởng tới code macopt**
- `vm_stat`: parse **theo nhãn**, không theo số dòng. Đọc page size từ header. Bỏ qua các nhãn lạ, vì có thể có dòng MTE.
- Battery: ưu tiên `system_profiler SPPowerDataType` và dùng nhãn tiếng Anh, chạy với `LANG=C` hoặc `-xml`. Dùng ioreg thì phải thử cả `AppleSmartBatteryPack` trên 27.
- `pmset -g batt`: dùng regex lấy `[0-9]+%` và từ khoá `charging|discharging|charged|AC attached`, không cắt theo cột cố định.
- **Catalina/Big Sur:** bộ nhãn `vm_stat` giống hệt (FACT từ system_cmds-854). Riêng `Maximum Capacity` trong `system_profiler` có thể không có (UNKNOWN), nên cần fallback sang ioreg `MaxCapacity/DesignCapacity`.

---

## 7. `/etc/sysctl.conf` và `launchctl limit maxfiles`

**Kết luận ngắn:** Man page (ít nhất tới 15.7) vẫn nói file được đọc khi vào multi-user, nhưng thực tế không đáng tin: nhiều báo cáo từ 10.15/11 cho thấy giá trị không giữ được sau reboot. Với 26/27 thì không có nguồn. Cách thực dụng là LaunchDaemon chạy `sysctl -w` / `launchctl limit maxfiles`. Trên 26, LaunchDaemon có thể bị **BTM** chặn cho tới khi người dùng cho phép.

**FACT**
- `man sysctl.conf` trên **macOS 15.7** (Level1Techs): "The /etc/sysctl.conf file is read in when the system goes into multi-user mode…". https://forum.level1techs.com/t/set-custom-sysctl-settings-in-mac-sequoia-15-0/238942
- facebook/watchman #880, **Big Sur 11.0.1 M1**: đặt `kern.maxfiles`/`kern.maxfilesperproc` trong `/etc/sysctl.conf`, reboot xong thì giá trị bị reset. https://github.com/facebook/watchman/issues/880
- Gist pythoninthegrass: "As of at least macOS Catalina 10.15.3, /etc/sysctl.conf values are no longer respected" (xác nhận lại trên 12.4). Gist dùng LaunchDaemon `sysctl` thay thế. https://gist.github.com/pythoninthegrass/8073e5e3b24f385c9d9b712f6f243982
- Ask Different 168495 (10.10): `kern.maxfilesperproc` giữ được, nhưng `kern.maxfiles` thì không. https://apple.stackexchange.com/questions/168495
- LaunchDaemon `limit.maxfiles.plist` chạy `launchctl limit maxfiles <soft> <hard>` với RunAtLoad: Hiltmon 2023-01-01 và Ask Different 462489 (**Ventura 13.5**) báo là chạy được. https://hiltmon.com/blog/2023/01/01/increasing-file-descriptor-ulimit-on-macos , https://apple.stackexchange.com/questions/462489
- Tahoe: một blog cho biết Background Task Management (BTM) chặn LaunchDaemons cho tới khi người dùng bật "Allow in background" trong System Settings → General → Login Items & Extensions. https://mgaebler.me/en/blog/nix-macos-tahoe-btm-blocks-launchdaemons (chỉ thấy đoạn trích trong kết quả search, chưa đọc toàn văn).
- Máy cục bộ **13.2**: mặc định không có `/etc/sysctl.conf`.

**INFERENCE**
- Có thể launchd vẫn đọc file, nhưng một số key bị kernel hoặc launchd ghi đè về sau (ví dụ maxfiles phụ thuộc giới hạn của launchd). Vì vậy "đọc" không có nghĩa là "giữ được".
- LaunchDaemon vẫn là cách được cộng đồng dùng nhiều nhất trên 13–15. Chưa có nguồn nào cho 26/27 nói nó vẫn chạy.

**UNKNOWN**
- Trên 26/27, launchd còn đọc `/etc/sysctl.conf` không, và LaunchDaemon `limit.maxfiles` có chạy lúc boot không, có bị BTM chặn không. Cách kiểm tra trên VM: tạo `/etc/sysctl.conf` với `kern.maxfilesperproc=20000`, reboot, chạy `sysctl kern.maxfilesperproc`. Sau đó cài plist, reboot, chạy `launchctl limit maxfiles` và `sfltool dumpbtm | grep limit`.
- Không tìm thấy hướng dẫn nào của Apple, kể cả trên Apple dev forums.

**Ảnh hưởng tới code macopt**
- Đừng dựa vào `/etc/sysctl.conf` để giữ giá trị sau reboot. Nếu cần giữ thì dùng LaunchDaemon (root:wheel, 0644). Sau reboot, kiểm tra lại giá trị thật và báo cho người dùng biết.
- Trên ≥26, nhắc người dùng kiểm tra "Allow in background" (BTM).
- Mặc định của maxfiles đã khá cao. Chỉ cung cấp tuỳ chọn này cho người dùng dev và luôn có lệnh gỡ.
- **Catalina/Big Sur:** chính các báo cáo "không giữ được" nằm ở hai phiên bản này. Hành xử như trên.

---

## 8. Wi-Fi SSID từ CLI khi không có quyền Location

**Kết luận ngắn:** Từ **15.0**, `networksetup -getairportnetwork` hỏng và `wdutil info` bị redact. Từ **15.6**, `ipconfig getsummary` bị redact. Từ 15.7 và trên 26, `system_profiler SPAirPortDataType` cũng bị redact. Còn lại vài hack (`ipconfig setverbose 1` cần sudo; mục đầu tiên của `-listpreferredwirelessnetworks`), nhưng chúng không đáng tin.

**FACT**
- Snelson (cập nhật tới 09/2025): `networksetup -getairportnetwork` hỏng từ 15 beta 1. `wdutil info` bị `<redacted>` từ **15.0 RC**. `system_profiler SPAirPortDataType` vẫn lấy được SSID trên 15.0 (chậm khoảng 3,8 s). EA bản 08/2025 ghi "SSID for macOS 15.6.1 and earlier", và cho 15.7+ thì chỉ "đoán" từ danh sách SSID doanh nghiệp. Bản 09/2025 dùng `ipconfig setverbose 1` rồi `ipconfig getsummary`, sau đó `setverbose 0` (cần root). https://snelson.us/2024/09/determining-a-macs-ssid-like-an-animal
- fastfetch #1874: trên **15.6**, `ipconfig getsummary en0` in `SSID : <redacted>` và cả `BSSID`/`NetworkID` cũng redacted. Trên **Tahoe public beta**, cả `sudo wdutil info` lẫn `system_profiler SPAirPortDataType` đều `<redacted>`. Cách vòng: `ipconfig getsummary` kiểm tra Active, rồi lấy dòng 2 của `networksetup -listpreferredwirelessnetworks`. Maintainer cảnh báo "Don't expect it to work for long". https://github.com/fastfetch-cli/fastfetch/issues/1874
- cwi-dis/iotsa #270, **macOS 26.6** (2026-09-30): `ipconfig getsummary` → `SSID : <redacted>`; `networksetup -setairportnetwork` bị từ chối với các binary không phải của hệ thống. https://github.com/cwi-dis/iotsa/issues/270
- Stack Overflow 78994709: từ 15.6, `ipconfig getsummary` cũng bị redact; CoreWLAN cần binary được ký kèm entitlement Location. https://stackoverflow.com/questions/78994709
- Zenn (Nhật): `system_profiler … Current Network` và `ipconfig getsummary` đều redacted; các thông tin khác như channel, security, RSSI vẫn hiện. https://zenn.dev/luoxi/articles/macos-auto-dns-by-ssid
- `airport` bị vô hiệu hoá từ **14.4** (Intuitibits). https://www.intuitibits.com/2024/03/14/goodbye-airport

**INFERENCE**
- 27: gần như chắc vẫn redacted hoặc chặt hơn, vì xu hướng xuyên suốt từ 14.4 tới 26.6 là thắt dần.
- Thứ tự trong `-listpreferredwirelessnetworks` là danh sách mạng ưu tiên, **không phải** mạng đang kết nối. Mục đầu chỉ là một phỏng đoán.

**UNKNOWN**
- Trên 26/27, `sudo ipconfig setverbose 1` còn bỏ redact không: Snelson nói được trên 15.7; tác giả iotsa (26.6) "haven't verified". Cũng chưa rõ cách vòng bằng `scutil` CachedScanRecord (Jamf community) có chạy trên 27 không.
- 27: chưa có nguồn nào kiểm tra trực tiếp.

**Ảnh hưởng tới code macopt**
- Dashboard: hiện SSID nếu lấy được. Nếu output là `<redacted>` thì hiện "Ẩn bởi macOS (cần Location)" thay vì coi là lỗi. Vẫn hiện RSSI, channel, security từ `system_profiler`, nhưng lệnh này chậm khoảng 3–4 s nên cần cache hoặc timeout.
- Không tự bật `ipconfig setverbose 1` vì cần sudo, thay đổi trạng thái hệ thống, và phải nhớ tắt lại.
- **Catalina/Big Sur:** `airport -I` và `networksetup -getairportnetwork en0` lấy được SSID mà không cần sudo hay Location. Snelson xác nhận cả hai trên 13.6.9 "and most likely earlier"; Location chỉ bị yêu cầu từ 14.4/15. `wdutil` có từ 10.9.

---

## 9. (Bổ sung) Lệnh/flag của status dashboard thiếu trên Catalina/Big Sur

**Kết luận ngắn:** Trên 10.15 và 11 thiếu chắc chắn: `plutil … raw` (có từ 12), `networkQuality` (có từ 12) và `hw.nperflevels/hw.perflevel*` (có từ 12, chỉ có ý nghĩa trên Apple Silicon). Có sẵn trên 10.15/11: `kern.memorystatus_vm_pressure_level`, đủ các trường `vm_stat` được hỏi, `caffeinate` (10.8), `log erase` (10.12), `wdutil` (10.9), `pmset -g therm` ("Not available on all platforms"). `SMARTStatus` thì phụ thuộc thiết bị.

| Lệnh/flag | Có từ | 10.15 | 11 | Nguồn (FACT) |
|---|---|---|---|---|
| `plutil -extract <key> raw` | **macOS 12** | ❌ | ❌ | man plutil HISTORY: "The raw format type, -type command, -expect option, and -append option first appeared in macOS 12." https://keith.github.io/xcode-man-pages/plutil.1.html ; brunerd: "macOS 12+ only - uses plutil raw output". Máy 13.2 có `raw` trong `plutil -help`. |
| `networkQuality` | **macOS 12** | ❌ | ❌ | Eclectic Light 2023-12-09; TidBITS 2024-08-07 ("introduced with Monterey"). Máy 13.2 có `/usr/bin/networkQuality`. |
| `sysctl hw.nperflevels`, `hw.perflevel*` | **macOS 12** (xnu-8019) | ❌ | ❌ (theo source) | Đã grep `bsd/kern/kern_mib.c`: **không có** trong xnu-6153.141.1 và xnu-7195.141.2, **có** trong xnu-8019.41.5. Apple doc "Determining system capabilities". Máy 13.2 M2 Pro: `hw.nperflevels: 2`, perflevel0=Performance, perflevel1=Efficiency. |
| `kern.memorystatus_vm_pressure_level` | ≤10.15 | ✅ | ✅ | `SYSCTL_PROC(_kern, OID_AUTO, memorystatus_vm_pressure_level, CTLTYPE_INT\|CTLFLAG_RD…)` có ở cả xnu-6153.141.1 lẫn xnu-12377.121.6. Máy 13.2 trả `2`. Giá trị 1/2/4 = normal/warn/critical theo kVMPressure* là kiến thức chung, chưa xác minh trong phiên này. |
| `vm_stat`: `Pages occupied by compressor`, `Anonymous pages`, `Pages purgeable` | ≤10.15 | ✅ | ✅ | Có cả 3 trong system_cmds-854.100.3 (10.15). Nhãn giữ nguyên tới 1042.120.1 (mục 6). |
| `diskutil info -plist` → `SMARTStatus` | lâu đời | ⚠️ | ⚠️ | Cindori: `SMART Status: Verified` trên 27.0 prerelease (2026-08-17). Máy 13.2 trả `Verified`. MacRumors 2020: MacBook Pro 2016 (NVMe) báo "Not Supported". Ổ ngoài thường cũng "Not Supported". https://cindori.com/how-to/how-to-check-ssd-health-mac , https://forums.macrumors.com/threads/disk-utility-shows-smart-status-as-not-supported.2241801 |
| `pmset -g therm` | lâu đời | ✅* | ✅* | man pmset (Mojave): "-g therm shows thermal conditions that affect CPU speed. Not available on all platforms." Intel in ra `CPU_Speed_Limit`… (xbar). Apple Silicon 13.2 chỉ in các dòng "Note: No … has been recorded". |
| `wdutil` | **10.9** | ✅ | ✅ | man wdutil HISTORY: "first appeared in Mac OS X Version 10.9". Ghi chú: trước 14.4, `wdutil info` không cần sudo và hiện SSID (Snelson, 13.6.9). |
| `caffeinate` | **10.8** | ✅ | ✅ | CNET (Mountain Lion); Ask Different 258163. |
| `log erase` | **10.12** | ✅ | ✅ (sudo) | Eclectic Light 2016-10-01 (`log erase` có trong Sierra); Mandiant/Google (Unified Log từ 10.12). |

**INFERENCE**
- Trên Intel, kể cả macOS 12+, `hw.nperflevels` có thể tồn tại và trả 1, hoặc không tồn tại. Chưa xác minh. Mã nguồn chỉ có trong `kern_mib.c` chung, không rõ bị điều kiện hoá theo kiến trúc hay không.
- `SMARTStatus` trên Mac có NVMe của Apple chạy 10.15/11 có thể là "Verified" hoặc "Not Supported" tuỳ model. Nên coi mọi giá trị khác "Verified"/"Failing" là "không rõ".

**UNKNOWN**
- `hw.perflevel*` trên M1 chạy Big Sur: source công khai xnu-7195 không có. Không loại trừ được khả năng bản Apple Silicon có code không công bố. Cách kiểm tra: chạy `sysctl hw.nperflevels` trên M1 với 11.x.
- Output chính xác của `pmset -g therm` trên 10.15 khi chạy trên Apple Silicon: không áp dụng được, vì Apple Silicon bắt đầu từ 11.

**Ảnh hưởng tới code macopt**
- Không dùng `plutil … raw` khi `major < 12`. Fallback thay thế:
  - `/usr/libexec/PlistBuddy -c 'Print :SMARTStatus' /dev/stdin <<< "$(diskutil info -plist /)"`, hoặc
  - `plutil -extract SMARTStatus xml1 -o - -` rồi lấy `<string>` bằng `sed`. Cách này có trên mọi phiên bản.
- `networkQuality`: ẩn khi `major < 12`.
- Số nhân P/E: dùng `hw.perflevel*` nếu sysctl trả về thành công. Nếu không thì fallback `hw.physicalcpu` và không phân loại P/E.
- Memory pressure: dùng `kern.memorystatus_vm_pressure_level` trên mọi phiên bản. `vm_stat` parse theo nhãn.
- SMART: hiện "Verified" hoặc "Failing", các trường hợp khác hiện "Không hỗ trợ/không rõ" (không phải "khoẻ").
- Thermal: parse `pmset -g therm` theo cả hai dạng (Intel `CPU_Speed_Limit=`, Apple Silicon "No … recorded").

---

## Tóm tắt các test cần chạy để đóng UNKNOWN (trên VM, không làm trên máy chính)
1. 15.x: `ls /usr/sbin/periodic`.
2. 26/27: `diskutil 2>&1 | grep -i resetUserPermissions`; `command -v trimforce atsutil purge tmutil networkQuality`.
3. 26.1/27: chụp `defaults read` trước và sau khi đổi Clear/Tinted hoặc slider rồi `diff`. Thử `com.apple.WindowManager AnimationSpeed` trên 27.
4. 26/27: `sudo mdutil -a -i off` / `-a -d` → thử mở app bằng Cmd-Space và trong Apps view. Hoàn tác bằng `sudo mdutil -a -i on`.
5. 27: `powermetrics -h`; `ioreg -rn AppleSmartBattery | grep -i temp`; `ioreg -r -c AppleSmartBatteryPack | grep -i temp`.
6. 26/27 so với 15: diff output của `netstat -ibn`, `top -l 1 -n 0`, `pmset -g batt`, `system_profiler SPPowerDataType`.
7. 26/27: `/etc/sysctl.conf` với `kern.maxfilesperproc` → reboot → kiểm tra lại. Kiểm tra LaunchDaemon `limit.maxfiles` và BTM (`sfltool dumpbtm`).
8. 27: `ipconfig getsummary en0 | grep SSID`, có và không có `sudo ipconfig setverbose 1`.
9. M1 + 11.x: `sysctl hw.nperflevels`; Intel 12+: `sysctl hw.nperflevels`.
