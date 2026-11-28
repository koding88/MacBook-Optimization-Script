# Lệnh dọn dung lượng và bảo trì macOS cổ điển (code cũ: legacy/modules/storage_optimizations.sh, maintenance.sh): Intel và Apple Silicon, các bản macOS tới tháng 11/2026

Quy ước: **FACT** là thông tin đã kiểm chứng (có URL, hoặc "LOCAL" = đã chạy lệnh chỉ đọc trên máy tác giả: M2 Pro, macOS 13.2 build 22D49, arm64, SIP bật). **INFERENCE** là suy luận. **UNKNOWN** là chưa có bằng chứng. Mọi verdict hay thiết kế đề xuất đều là INFERENCE.

Code cũ được đánh giá (đã đọc, không sửa):
- `clear_system_caches`: `sudo rm -rf ~/Library/Caches/*` và `sudo rm -rf /Library/Caches/*`
- `remove_unused_languages`: `sudo rm -rf /System/Library/CoreServices/Language\ Chooser.app`
- `clear_font_caches`: `sudo atsutil databases -remove; sudo atsutil server -shutdown; sudo atsutil server -ping`
- `remove_ds_store_files`: `find . -name '.DS_Store' -depth -exec rm {} \;`. Hàm chạy từ thư mục hiện tại (cwd), nên phạm vi xoá tuỳ thuộc vào chỗ người dùng đang đứng khi chạy script.
- `verify_disk_permissions`: `sudo diskutil verifyPermissions /`
- `run_maintenance_scripts`: `sudo periodic daily weekly monthly`
- `clear_system_logs`: `sudo rm -rf /var/log/*`
- (ngoài phạm vi) `reset_smc`: chỉ in hướng dẫn Shift+Control+Option+Power. Hướng dẫn này chưa được kiểm chứng ở đây cho Apple Silicon.

---

## 0. Bối cảnh: các bản macOS và chip tính tới 11/2026

### Takeaway
Bản hiện hành là macOS 27 "Golden Gate", chỉ chạy trên Apple Silicon. Intel Mac dừng ở macOS 26 Tahoe. Vì vậy, ma trận hỗ trợ của macopt thực tế là: Intel = macOS ≤ 26, Apple Silicon = macOS 11 tới 27. Hầu hết các lệnh dưới đây **không phụ thuộc chip**. Thứ quyết định là phiên bản macOS (SSV từ 11, periodic bị gỡ ở 15).

### Cited Findings
- OnyX 5.1.2 dành cho "macOS Golden Gate 27", yêu cầu "Mac with Apple silicon", phát hành 02/11/2026. OnyX 5.0.6 cho Tahoe 26 yêu cầu "Intel-based Mac or Mac with Apple silicon". OnyX phát hành một bản riêng cho mỗi major macOS và cảnh báo không dùng bản cho OS cũ hơn. [Titanium Software – OnyX](https://www.titanium-software.fr/en/onyx.html)
- macOS 27 Golden Gate phát hành 14/09/2026, chỉ cho Apple Silicon (kèm MacBook Neo dùng A18 Pro). Intel ở lại Tahoe. Đây là nguồn tổng hợp, không phải trang Apple. [Vucense](https://vucense.com/tech-reviews/compute-chips/macos-27-support-drop-mac-models-discontinued); [fone.tips](https://fone.tips/macos-27-compatible-macs)
- Monolingual hiện "requires a Mac with Apple silicon and at least macOS 27". Các bản cũ chỉ còn liệt kê tới 1.8.2 cho 10.13–10.15. [Monolingual](https://ingmarstein.github.io/Monolingual)
- Mole CLI "requires macOS 12 or newer and supports both Intel and Apple Silicon Macs". [Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md)
- SSV trên Apple Silicon: bootloader kiểm tra seal trước khi chuyển quyền cho kernel. Trên Intel có chip T2: bootloader chuyển measurement cho kernel, kernel kiểm tra seal trước khi mount root. [Apple Platform Security – Signed system volume](https://support.apple.com/guide/security/signed-system-volume-security-secd698747c9/web)
- LOCAL (M2 Pro, 13.2): `uname -m` = arm64. `csrutil status` = enabled. `csrutil authenticated-root status` = enabled.

### Inferences
- macopt nên phát hiện `sw_vers -productVersion` và `uname -m` (hoặc `sysctl -n machdep.cpu.brand_string`), rồi ẩn hoặc vô hiệu các mục không áp dụng (ví dụ periodic trên ≥15). Không nên rẽ nhánh theo chip cho các lệnh dọn dẹp, vì chúng gần như không khác giữa hai loại chip.
- Có xung đột nguồn về Rosetta trên macOS 27: AppleInsider nói macOS 27 gỡ Rosetta khi cài, các nguồn khác nói vẫn hỗ trợ đầy đủ ([AppleInsider](https://appleinsider.com/articles/26/06/12/how-and-when-macos-will-finally-stop-support-for-intel-apps)). Điều này ngoài phạm vi, chỉ ghi nhận.

### Gaps
- Chưa đọc trang tương thích chính thức của Apple cho macOS 27. Ngày phát hành và danh sách máy đang dựa vào nguồn tổng hợp, kèm OnyX và Monolingual làm bằng chứng gián tiếp.
- Chưa có máy Intel, macOS 15, 26 hay 27 để kiểm chứng LOCAL. Mọi kết luận LOCAL chỉ đúng cho macOS 13.2 arm64.

---

## 1. Xoá cache: `sudo rm -rf ~/Library/Caches/*` và `/Library/Caches/*`

### Takeaway
Xoá cache vẫn "chạy được" trên mọi chip và mọi phiên bản. Nhưng xoá toàn bộ là nguy hiểm: làm hỏng app đang chạy, mất model hoặc dữ liệu mà app để nhầm trong Caches, làm hỏng Spotlight, font và iCloud sync. Lợi ích chỉ tạm thời vì cache sẽ tái tạo. **Verdict: REWORK** thành dọn có chọn lọc, có preview, có whitelist bắt buộc, và bỏ qua app đang chạy (mô hình của Mole).

### Cited Findings
- Mole đặt các mẫu sau vào "hard safety" whitelist, gộp vô điều kiện kể cả khi người dùng có whitelist riêng: `~/Library/Caches/com.apple.FontRegistry*`, `com.apple.spotlight*` / `com.apple.Spotlight*`, `CloudKit*`, `kitty`, `pypoetry/virtualenvs*`, `org.R-project.R/R/renv/*`, `pnpm/dlx*`, `llama.cpp`, `Buzz`. Lý do trong code: "Removing them breaks macOS search, font rendering and iCloud sync rather than costing a rebuild". pnpm dlx bị mất module khi đang chạy. llama.cpp chứa model GGUF nhiều GB do người dùng chọn. [Mole lib/core/base.sh L195–233](https://raw.githubusercontent.com/tw93/Mole/main/lib/core/base.sh)
- Mole từ chối xoá mọi thư mục reverse-DNS dưới `~/Library/Caches` khi app sở hữu đang chạy. Phép thăm dò là tri-state: "running" và "could not tell" đều bị từ chối. Với cache SQLite, file `-wal` và `-shm` được kiểm bằng `lsof`. Lý do: xoá SQLite đang mở có thể khiến helper ghi vào file đã unlink "until the volume fills" (Autodesk Fusion, issue #1390). Phép kiểm chạy lại ở bước xoá cuối cùng. [Mole SECURITY_AUDIT.md](https://raw.githubusercontent.com/tw93/Mole/main/SECURITY_AUDIT.md)
- Mole bảo vệ các nhóm sau: keychain và password manager, VPN/proxy (Tailscale, WireGuard…), AI tools (Cursor, Claude, ChatGPT, Ollama), browser history và cookies, Apple group containers (`group.com.apple.notes`), `~/Library/Messages/Attachments`, iCloud `Mobile Documents`, dữ liệu OrbStack/Docker. Đường dẫn bị chặn kể cả khi có sudo: `/`, `/System`, `/bin`, `/sbin`, `/usr`, `/etc`, `/var`, `/private`, `/Library/Extensions`. Ngoại lệ được phép: `/private/tmp`, `/private/var/tmp`, `/private/var/log`, `/private/var/folders`, `/private/var/db/diagnostics`, `/private/var/db/DiagnosticPipeline`… [Mole SECURITY_AUDIT.md](https://raw.githubusercontent.com/tw93/Mole/main/SECURITY_AUDIT.md)
- Mole chỉ dọn cache sandbox (`~/Library/Containers/<id>/Data/Library/Caches/*`) theo danh sách app cụ thể: App Store, Stocks, mediaanalysisd, Memoji, Music artwork, CoreDevice, Word, Excel, UTM… Phần quét sandbox chung có giới hạn thời gian. Code có ghi chú "Skip containers we cannot read (avoids repeated TCC/privacy prompts on macOS)". [Mole lib/clean/user.sh](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/user.sh)
- Safari cache được dọn qua `safe_clean ~/Library/Caches/com.apple.Safari/*`. Cache root của Chrome chờ Chrome thoát. [Mole lib/clean/user.sh L2204–2212](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/user.sh)
- Lần chạy đầu, Mole chủ động kích hoạt hộp thoại TCC cho `~/Library/Caches`, `Logs`, `Application Support`, `Containers`, `~/.cache`. Không có Full Disk Access thì Trash bị bỏ qua, kèm thông báo "grant Full Disk Access to your terminal". [Mole lib/clean/caches.sh L34–72](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/caches.sh); [user.sh L48–52](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/user.sh)
- Cache app thường (`clean`, `purge`, `installer`) bị Mole **xoá vĩnh viễn**, không qua Trash. Chỉ `analyze`, `uninstall`, `slim` đi qua Trash. Mole có `--dry-run`, `--whitelist` và log thao tác `~/Library/Logs/mole/operations.log`. Nếu không đọc được file whitelist thì Mole dừng hẳn. [Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md)
- Apple: khi làm trống Trash hoặc khởi động lại, "Your Mac then clears certain system caches, which are automatically created again as needed". Tức là macOS tự quản lý một phần cache hệ thống. [Apple – Free up storage space on Mac](https://support.apple.com/en-us/102624)
- LOCAL: `~/Library/Caches` ≈ 13 GB. Các mục lớn nhất: `ru.keepcoder.Telegram` 5.3G, `Google` 2.1G, `com.raycast.macos` 1.7G, `pnpm` 1.0G, `com.anthropic.claudefordesktop.ShipIt` 663M, `ms-playwright` 534M, `pip` 436M, `com.apple.python` 286M, `go-build` 158M. Chạy `du` trên `~/.Trash` và `~/Library/Application Support/MobileSync/Backup` trả "Operation not permitted" vì Terminal chưa có Full Disk Access. Có 354 thư mục trong `~/Library/Containers`.

### Inferences
- `sudo` là thừa với `~/Library/Caches`, vì người dùng đã sở hữu thư mục này. Chạy bằng root làm tăng thiệt hại khi glob hay biến sai. `/Library/Caches` là cache cấp hệ thống/admin. Chưa kiểm chứng Mole có dọn chung `/Library/Caches/*` hay không (xem Gaps).
- Ở máy tác giả, phần lớn dung lượng thuộc về vài app (Telegram, Chrome, Raycast). Preview theo từng app, có số dung lượng, rồi cho chọn từng mục sẽ có ích hơn xoá toàn bộ. Xoá cache Telegram hay Chrome chỉ làm app tải lại media, còn `pnpm`, `ms-playwright`, `pip` chỉ tốn công tải lại.
- Chip không ảnh hưởng. Riêng hộp thoại TCC/"access data from other apps" khi đụng vào Containers phụ thuộc phiên bản macOS (mạnh hơn ở bản mới). Đây là suy luận từ comment trong code Mole, mốc phiên bản chính xác là UNKNOWN.
- **Thiết kế an toàn đề xuất:**
  - (a) Chỉ quét `~/Library/Caches/*` và một allowlist container cache. Không bao giờ quét `/Library/Caches` hay `/System` nếu người dùng chưa opt-in rõ ràng.
  - (b) Bước "scan" hiển thị bảng tên, dung lượng và trạng thái (đang chạy/không) cho từng mục.
  - (c) Whitelist cứng copy từ Mole: FontRegistry, Spotlight, CloudKit, pnpm/dlx, llama.cpp, model caches. Thêm file whitelist do người dùng sửa được, đọc lỗi thì dừng.
  - (d) Bỏ qua bundle-id đang chạy (`pgrep`/`lsof`). Nếu không xác định được thì cũng bỏ qua.
  - (e) Mặc định chuyển vào Trash, hoặc vào thư mục tạm trong `~/.Trash`. Xoá vĩnh viễn chỉ khi có `--permanent`.
  - (f) Không dùng `sudo`. Chặn symlink. Kiểm tra đường dẫn tuyệt đối, không chứa `..`.
  - (g) Ghi log thao tác.
- **Options cho menu:** `Quét cache (chỉ xem)` / `Dọn cache app đã chọn` / `Dọn cache dev (npm, pnpm store, pip, go-build, playwright) bằng lệnh của chính tool đó` / `Quản lý whitelist` / tuỳ chọn `--dry-run`, `--to-trash` (mặc định) hoặc `--permanent`, `--min-size`.
- **Revert:** xoá thẳng bằng `rm` thì không có revert. Thiết kế qua Trash cho phép khôi phục cho tới khi người dùng làm trống Trash.

### Gaps
- Chưa đọc docs cụ thể của OnyX hay CleanMyMac về cách chúng chọn cache an toàn. Trang OnyX chỉ mô tả chung là "delete caches". UNKNOWN.
- Chưa xác minh Mole có dọn `/Library/Caches/*` cấp hệ thống hay không, cũng như danh sách cụ thể.
- Chưa có tài liệu Apple chính thức về phiên bản nào bắt đầu yêu cầu quyền khi truy cập `~/Library/Containers` của app khác.

---

## 2. Gỡ ngôn ngữ: xoá `Language Chooser.app` và `.lproj` trong /Applications

### Takeaway
Lệnh cũ sai mục tiêu và không còn chạy được. `Language Chooser.app` không phải gói ngôn ngữ (chỉ 1.9 MB) và nằm trên SSV read-only từ Big Sur 11, nên `rm` sẽ thất bại trên cả hai chip. Xoá `.lproj` trong app bundle làm vỡ seal chữ ký mã: Gatekeeper có thể báo "damaged", app có thể crash, và app update lại sẽ trả các file về. **Verdict: DROP** (cả Language Chooser lẫn `.lproj`). Nếu người dùng muốn, chỉ nên giới thiệu Monolingual (Apple Silicon + macOS 27).

### Cited Findings
- SSV: mỗi block dữ liệu hệ thống được băm SHA-256 theo cây Merkle, gốc là "seal". "In case of mismatch, the system assumes the data has been tampered with and won't return it". "Any modifications made to the file system while it's at rest are detected." [Apple Platform Security – SSV](https://support.apple.com/guide/security/signed-system-volume-security-secd698747c9/web)
- LOCAL: `diskutil info /` cho "Volume Read-Only: Yes (read-only mount flag set)" và "This disk is an APFS Volume Snapshot" (`com.apple.os.update-…`). `diskutil apfs list` cho System volume "Sealed: Broken" nhưng "Snapshot Sealed: Yes". `csrutil authenticated-root status` = enabled.
- Trạng thái "Sealed: Broken" của System volume, đi kèm "Snapshot Sealed: Yes", là bình thường: Mac boot từ snapshot đã seal, và lệnh nên dùng để kiểm tra là `csrutil authenticated-root status`. [Eclectic Light – Is Big Sur's system volume sealed?](https://eclecticlight.co/2020/11/30/is-big-surs-system-volume-sealed); [SPIRIT/21](https://spirit21.com/en/newsroom/blog/the-signed-system-volume-under-macos-big-sur)
- LOCAL: `/System/Library/CoreServices/Language Chooser.app` = 1.9M (Resources 1.7M, 39 `.lproj`). Chỉ có một binary `Language Chooser`.
- Chữ ký mã: resource envelope phiên bản 2 (từ 10.9) ghi lại các file trong bundle. Sửa nội dung bundle sau khi ký cho kết quả "code or signature modified". [Apple TN2206](https://developer.apple.com/library/archive/technotes/tn2206/_index.html). LOCAL: `codesign -dv /Applications/Safari.app` cho "Sealed Resources version=2 rules=13 files=1664".
- Monolingual issue #19: xoá symlink tới `.lproj` khiến Gatekeeper (10.9.5/10.10.2) báo app "is damaged and can't be opened". #43: Office 2016 không ổn định hoặc crash sau khi gỡ ngôn ngữ. #50: "Broken signing in /Library/Filesystems" (Tuxera NTFS ngừng chạy). #318 (2022, Mac Studio): hệ thống mới "extremely locked down". [GitHub issues IngmarStein/Monolingual](https://github.com/IngmarStein/Monolingual/issues?q=signature)
- Monolingual khuyên loại trừ app Adobe khỏi việc xử lý. Mặc định nó gỡ các ngôn ngữ không có trong Language & Region. [Monolingual FAQ](https://ingmarstein.github.io/Monolingual/faq.html)
- Monolingual 2.x dùng một privileged helper qua `SMAppService`, admin phải cho phép trong Login Items & Extensions, và yêu cầu Apple Silicon + macOS 27. [Monolingual GitHub](https://github.com/IngmarStein/Monolingual); [Monolingual site](https://ingmarstein.github.io/Monolingual)
- Mẫu an toàn tham khảo, Mole `slim`: chỉ sửa bản sao của app được ký Developer ID; loại trừ App Store, Apple, unsigned, ad-hoc, app đang chạy; verify `codesign` deep strict, Team ID và Gatekeeper trên bản sao trước khi thay; bản gốc vào Trash; "an app update brings the Intel code back". [Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md); [SECURITY_AUDIT.md](https://raw.githubusercontent.com/tw93/Mole/main/SECURITY_AUDIT.md)
- LOCAL: có 487 thư mục `.lproj` ở cấp `Contents/Resources` của các app trong /Applications. Chưa đo dung lượng.

### Inferences
- Trên macOS 11+ (cả Intel lẫn AS), `sudo rm -rf` vào `/System/...` sẽ thất bại do read-only mount và SIP. Lỗi cụ thể ("Read-only file system" hay "Operation not permitted") chưa chạy thử (không được phép xoá). Trên ≤10.15 với SIP bật thì `/System` cũng được SIP bảo vệ. Script cũ báo "success" sai nếu `check_status` không bắt mã lỗi.
- Kể cả khi xoá được, Language Chooser là UI chọn ngôn ngữ lúc cài/khởi động, nên không giải phóng gì đáng kể (1.9 MB) và không gỡ ngôn ngữ hệ thống.
- Gỡ `.lproj` trong app bên thứ ba: lợi ích nhỏ (chưa đo), rủi ro thật (Gatekeeper, crash, auto-update hay vá delta thất bại), và không bền vì update trả lại file. App Store và Apple apps thì càng không nên đụng. Chip không quyết định rủi ro này. Trên AS, mọi binary arm64 bắt buộc có chữ ký. Việc này không ngăn app chạy khi chỉ resources bị đổi, nhưng `codesign --verify` sẽ fail. Đây là suy luận.
- **Revert:** cài lại app. Với SSV thì không có gì để revert vì lệnh không thể thành công.
- **Options cho menu (nếu giữ dạng thông tin):** `Báo cáo dung lượng .lproj theo app (chỉ xem)` kèm gợi ý dùng Monolingual. Không cung cấp chức năng xoá.

### Gaps
- Chưa đo tổng dung lượng `.lproj` có thể thu hồi trên máy tác giả.
- Monolingual 2.x xử lý chữ ký thế nào (re-sign? chỉ app không ký? loại trừ App Store?) là UNKNOWN, vì FAQ đã đọc không nói rõ.
- Chưa có tài liệu Apple xác nhận "App Management" (chặn app sửa app khác) áp dụng từ phiên bản nào và có chặn Terminal hay không.

---

## 3. Xoá `.DS_Store`

### Takeaway
Lệnh chạy giống nhau trên mọi chip và phiên bản, nhưng gần như không có lợi ích: file vài KB, Finder sẽ tạo lại, và người dùng mất tuỳ chỉnh view của thư mục. Lệnh cũ còn xoá theo cwd. **Verdict: REWORK** thành tuỳ chọn "ngăn tạo .DS_Store trên ổ mạng/USB" (`defaults write`, đảo ngược được). Việc xoá thì chỉ giữ dạng opt-in, giới hạn phạm vi, có preview.

### Cited Findings
- Apple: `defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool TRUE`, sau đó log out/in. Đảo ngược bằng `-bool FALSE`. Mục đích là tăng tốc duyệt SMB. [Apple – Adjust SMB browsing behavior](https://support.apple.com/en-us/102064)
- Mole `optimize` có mục "Prevent Finder .DS_Store", đặt `DSDontWriteNetworkStores` và `DSDontWriteUSBStores`, "Reversible with: defaults delete com.apple.desktopservices DSDontWrite{Network,USB}Stores". [Mole lib/optimize/tasks.sh ~L1096–1137](https://raw.githubusercontent.com/tw93/Mole/main/lib/optimize/tasks.sh); [catalog.sh L46–48](https://raw.githubusercontent.com/tw93/Mole/main/lib/optimize/catalog.sh)
- Mole chỉ xoá `.DS_Store` khi người dùng bỏ bảo vệ `FINDER_METADATA`. Sentinel này nằm trong cả `DEFAULT_WHITELIST_PATTERNS` lẫn `SAFETY_WHITELIST_PATTERNS`. Khi quét HOME, Mole dùng `-maxdepth 5`, prune `MobileSync`, `Library/Developer`, `.Trash`, `node_modules`, `.git`, `Library/Caches`, không theo symlink (`find -P`), có timeout, và giới hạn `MOLE_MAX_DS_STORE_FILES=500` mỗi lần quét. [Mole lib/core/base.sh L164–200](https://raw.githubusercontent.com/tw93/Mole/main/lib/core/base.sh); [lib/clean/apps.sh L11–75](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/apps.sh); [user.sh L1144–1150](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/user.sh)
- LOCAL: `defaults read com.apple.desktopservices` báo "Domain … does not exist", tức máy tác giả chưa đặt khoá nào.

### Inferences
- Từ việc Mole đặt FINDER_METADATA vào cả hai whitelist, có thể suy ra Mole mặc định **không** xoá `.DS_Store`. Code cụ thể ở L505 chưa đọc hết.
- Apple chỉ ghi DSDontWriteNetworkStores. Khoá `DSDontWriteUSBStores` không có trong tài liệu Apple đã đọc, chỉ có trong Mole và cộng đồng. Hiệu lực của nó trên macOS 26/27 là UNKNOWN.
- Chip không ảnh hưởng.
- **Options cho menu:**
  - `Ngăn tạo .DS_Store trên ổ mạng` (Apple-documented)
  - `… và USB` (ghi chú: không được Apple tài liệu hoá)
  - `Khôi phục mặc định` (`defaults delete …`)
  - `Xoá .DS_Store trong thư mục chỉ định / ổ ngoài` (dry-run liệt kê trước, bỏ qua `.git`, `node_modules`, `Library`)
- **Revert:** việc xoá thì Finder tự tạo lại (nhưng tuỳ chỉnh view cũ mất hẳn). Khoá `defaults` thì `defaults delete` rồi log out/in.

### Gaps
- Chưa có tài liệu Apple xác nhận `DSDontWriteUSBStores` còn hiệu lực trên 15/26/27.

---

## 4. Font cache: `atsutil databases -remove`, `atsutil server -shutdown/-ping`

### Takeaway
`atsutil` vẫn tồn tại (LOCAL 13.2, có cả `server -ping/-shutdown`), nhưng xoá font database có thể làm mất trạng thái đăng ký font (font kích hoạt ngoài thư mục chuẩn, face bị tắt, font library). Mole đã **gỡ** tính năng này vì "could corrupt font rendering with no reliable benefit". Apple khuyến nghị Safe Mode, vốn tự xoá font cache. **Verdict: DROP** chức năng tự động. Có thể thay bằng hướng dẫn Safe Mode.

### Cited Findings
- LOCAL (13.2): `atsutil` liệt kê các verb `autoactivation`, `fonts`, `server`, `databases`, `help`. `atsutil server [-ping | -shutdown]` ("shutdown and kill ATSServer"). `atsutil databases [-remove | -removeUser]`: "-remove removes databases for the system and current user. Must be run as root". Có man page `/usr/share/man/man8/atsutil.8`.
- "Removing databases may cause the loss of font registration state: fonts activated outside the standard font directories, font faces disabled, and font libraries. New databases will be regenerated … after the user logs out, restarts, or the fontd server is restarted." [ss64 – atsutil](https://ss64.com/mac/atsutil.html)
- Mole: "Font Cache Rebuild (`atsutil databases -remove`) was removed because clearing the font cache could corrupt font rendering with no reliable benefit." Mole còn bảo vệ cứng `~/Library/Caches/com.apple.FontRegistry*`. [Mole SECURITY_AUDIT.md](https://raw.githubusercontent.com/tw93/Mole/main/SECURITY_AUDIT.md); [base.sh L214](https://raw.githubusercontent.com/tw93/Mole/main/lib/core/base.sh)
- Apple: Safe Mode "Clears some system caches, including font caches and the kernel cache, which are automatically created again as needed", đồng thời chặn font không do macOS cài. [Apple – Start up your Mac in safe mode](https://support.apple.com/en-us/116946)

### Inferences
- Chip không ảnh hưởng tới `atsutil`. Cách vào Safe Mode thì khác nhau giữa Intel (giữ Shift khi khởi động) và AS (giữ nút nguồn → Options → giữ Shift). Theo trang Apple đã nêu, chi tiết thao tác chưa trích ở đây.
- Chỉ nên dùng khi có triệu chứng font hỏng. Không có lợi ích về hiệu năng hay dung lượng.
- **Options cho menu:** `Hướng dẫn xử lý lỗi font` (Safe Mode theo chip, Font Book → Validate/Restore Standard Fonts nếu có). Nếu vẫn muốn giữ lệnh: `atsutil databases -removeUser` (chỉ user, không cần root), có cảnh báo và yêu cầu log out.

### Gaps
- `atsutil` có còn trên macOS 15/26/27 không là UNKNOWN (chưa có máy kiểm chứng). Chưa thấy nguồn nói đã bị gỡ.
- Chưa kiểm chứng `server -shutdown` còn thực sự làm gì trên các bản mới, vì fontd được launchd quản lý.

---

## 5. Sửa quyền: `diskutil verifyPermissions` / `resetUserPermissions` / First Aid

### Takeaway
`verifyPermissions` và `repairPermissions` đã bị gỡ từ El Capitan 10.11, vì quyền file hệ thống đã được SIP bảo vệ (sau đó là SSV). LOCAL 13.2 xác nhận `diskutil` không còn verb này, nên lệnh cũ luôn lỗi. `diskutil resetUserPermissions / $(id -u)` vẫn tồn tại nhưng **không được tài liệu hoá**, và Apple đã xoá support note về nó. **Verdict: DROP** `verifyPermissions`. `resetUserPermissions` chỉ nên là công cụ khắc phục sự cố thủ công, không tự động, có cảnh báo. `verifyVolume` chỉ đọc thì có thể giữ, nhưng opt-in.

### Cited Findings
- "Beginning with macOS El Capitan, system file permissions are automatically protected. It's no longer necessary to verify or repair permissions with Disk Utility." `resetUserPermissions` là "undocumented option". Support note HT203538 đã bị xoá hoàn toàn. [ss64 – diskutil](https://ss64.com/mac/diskutil.html)
- LOCAL (13.2): `diskutil` chỉ còn `verifyVolume`, `repairVolume`, `verifyDisk`, `repairDisk` liên quan tới verify/repair, không có verb permissions. `diskutil resetUserPermissions` (không tham số) in "Usage: diskutil resetUserPermissions MountPoint|DiskIdentifier|DeviceNode UID — Reset the permissions of a user home directory. Ownership of the affected disk is required."
- Eclectic Light (11/2022): lệnh "has never been mentioned in its man page". Đầu 2020 Apple đổi support note sang khuyên cài lại macOS. Tháng 3/2020 đổi sang `repairHomePermissions` trong Recovery. Tới tháng 6/2020 note bị xoá. Tác giả nghi lỗi gốc nằm ở `cfprefsd` và đã được sửa. Có bình luận cho biết lệnh đã đổi group của thư mục home từ AD "Domain Users" sang "staff" và thêm ACL "group:everyone deny delete". [Eclectic Light – Repairing Home folder permissions: a mystery](https://eclecticlight.co/2022/11/18/repairing-home-folder-permissions-a-mystery)
- Theo Eclectic Light, các triệu chứng hỏng quyền home trước đây gồm: tuỳ chỉnh không "dính", bị hỏi mật khẩu khi di chuyển file trong home, báo file locked, app sandbox crash. Cách Apple từng khuyên đầu tiên là Finder → Get Info → áp dụng quyền cho các mục bên trong. [Eclectic Light](https://eclecticlight.co/2022/11/18/repairing-home-folder-permissions-a-mystery)
- Mole vẫn có "Permission Repair": chạy `sudo diskutil resetUserPermissions / "$user_id"` **chỉ khi** `needs_permissions_repair` phát hiện vấn đề, tự đánh giá rủi ro "MEDIUM". [Mole lib/optimize/tasks.sh L825–870](https://raw.githubusercontent.com/tw93/Mole/main/lib/optimize/tasks.sh)
- Mole tắt mặc định `diskutil verifyVolume /`, với lý do ghi trong code: "triggers kernel-level I/O that cannot be interrupted by SIGKILL when the volume has APFS inconsistencies, causing the system to freeze". Người dùng bật lại bằng `MOLE_ENABLE_DISK_VERIFY=1`, có timeout 30s. [Mole tasks.sh L1525–1560](https://raw.githubusercontent.com/tw93/Mole/main/lib/optimize/tasks.sh)

### Inferences
- Chip không ảnh hưởng. Phiên bản là yếu tố quyết định: `verifyPermissions` lỗi trên ≥10.11, tức mọi máy AS và mọi Intel còn được hỗ trợ.
- `resetUserPermissions` có thể đổi group hoặc ACL, gây rủi ro với tài khoản AD/MDM, và không có bản ghi "trước khi sửa" để revert. Nên chỉ chạy khi có triệu chứng, và sau khi đã có backup.
- **Options cho menu:**
  - `Kiểm tra ổ đĩa (chỉ đọc)`: `diskutil verifyVolume /`, opt-in, cảnh báo có thể treo máy, khuyên dùng Disk Utility → First Aid
  - `Sửa quyền thư mục home (nâng cao)`: xác nhận 2 bước, hiển thị `ls -le ~` trước và sau, khuyên backup
  - Hướng dẫn `repairHomePermissions` trong Recovery và Finder Get Info
- **Revert:** không có revert tự động. Lưu `ls -leR ~ | head`, hoặc `stat` của các thư mục cấp 1, trước khi chạy để đối chiếu.

### Gaps
- `resetUserPermissions` còn trên macOS 15/26/27 không là UNKNOWN. Mole vẫn gọi nó tới 11/2026, nhưng đó không phải bằng chứng là lệnh còn chạy được.
- Chưa đọc trang Apple "Repair a storage device in Disk Utility" để trích hướng dẫn First Aid chính thức.

---

## 6. Logs: `sudo rm -rf /var/log/*`, unified log, `~/Library/Logs`, DiagnosticReports

### Takeaway
Xoá toàn bộ `/var/log/*` gỡ cả các thư mục mà daemon cần (asl, DiagnosticMessages, powermanagement, com.apple.xpc.launchd, thư mục của app bên thứ ba), làm mất lịch sử cài đặt và log dùng để xử lý sự cố, trong khi chỉ thu hồi khoảng chục MB. Unified log (`/var/db/diagnostics`) được `logd` tự giới hạn theo dung lượng. **Verdict: REWORK** thành xoá theo tuổi (≥7 ngày), chỉ file `*.log`, `*.gz`, `*.asl`, `*.bz2`, giữ nguyên thư mục. `log erase` chỉ là opt-in nâng cao.

### Cited Findings
- LOCAL (13.2): `/var/log` có các thư mục `asl`, `DiagnosticMessages` (root:admin), `powermanagement`, `com.apple.xpc.launchd`, `CoreDuet`, `cups`, `uucp`, `karabiner` (app bên thứ ba)… File lớn nhất là `daily.out` 28.5 MB (do chính periodic ghi), `install.log` 1.8 MB, `fsck_apfs.log`, `system.log*`, `wifi.log*` đã được xoay vòng thành `.gz`/`.bz2`. Tổng khoảng 51 MB. Có `/etc/newsyslog.d/` (files.conf, wifi.conf…) và `/etc/asl/`, tức là cơ chế xoay vòng log đang hoạt động.
- Mole chỉ xoá `/private/var/log` theo mẫu `*.log`, `*.gz`, `*.asl`, tuổi > `MOLE_LOG_AGE_DAYS=7`, độ sâu 3. `/Library/Logs/DiagnosticReports` theo `MOLE_CRASH_REPORT_AGE_DAYS=7`. `/private/var/db/diagnostics` và `/private/var/db/DiagnosticPipeline` là file > 7 ngày, độ sâu 5. Tất cả có ngân sách thời gian. [Mole lib/clean/system.sh L325–370, L804–850](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/system.sh); [base.sh L154–162](https://raw.githubusercontent.com/tw93/Mole/main/lib/core/base.sh)
- Với `~/Library/Logs` và `~/Library/DiagnosticReports`, Mole từ chối root hoặc thư mục cha là symlink, giữ lại thư mục DiagnosticReports, và kiểm tra lại identity ở bước xoá. Mole tự bảo vệ log của chính nó (`~/Library/Logs/mole`). [Mole SECURITY_AUDIT.md](https://raw.githubusercontent.com/tw93/Mole/main/SECURITY_AUDIT.md); [app_protection.sh L555](https://raw.githubusercontent.com/tw93/Mole/main/lib/core/app_protection.sh)
- `log erase --all` xoá log datastore chính, inflight, dữ liệu TTL, fault và error. `log erase --ttl` chỉ xoá nội dung TTL. Có `log config --status` để xem cấu hình. [ss64 – log](https://ss64.com/mac/log.html)
- Heise (dẫn Howard Oakley): khi các tác vụ periodic được chuyển đi, "logd now bases its clean-up work on the total amount of memory [dung lượng] and no longer on the age of the log files". [heise – macOS 15 removes periodic](https://www.heise.de/en/news/Cleanup-scripts-macOS-15-removes-periodic-but-no-longer-needs-it-10007870.html)
- Eclectic Light: từ Sierra, `system.log` gần như không còn hữu ích, log thật nằm trong Unified log. [Eclectic Light (comment của tác giả)](https://eclecticlight.co/2022/11/18/repairing-home-folder-permissions-a-mystery)
- Thông số đã có sẵn: `/var/db/diagnostics` = 831 MB, `~/Library/Logs` = 38M, `~/Library/Logs/DiagnosticReports` = 88K (LOCAL).

### Inferences
- `rm -rf /var/log/*` không bị SIP chặn, vì `/var` là symlink tới `/private/var` trên Data volume. Tức là lệnh **thực sự xoá được**, nên nguy hiểm hơn các lệnh hệ thống khác. Dịch vụ nào lỗi khi mất thư mục con là UNKNOWN, nhưng ít nhất log của karabiner/app khác và `install.log` (lịch sử cài đặt) sẽ mất.
- Chip không ảnh hưởng.
- Lợi ích thực tế rất nhỏ: khoảng 51 MB, trong đó `daily.out` 28 MB. Với unified log khoảng 831 MB, việc logd tự quản lý cho thấy xoá bằng tay chỉ có lợi tạm thời.
- **Options cho menu:**
  - `Xem dung lượng log` (chỉ đọc: `/var/log`, `~/Library/Logs`, DiagnosticReports, `/var/db/diagnostics` cần sudo)
  - `Dọn log cũ > N ngày` (mặc định 7, chỉ file, không xoá thư mục, không theo symlink)
  - `Dọn crash reports cũ`
  - `Xoá unified log (log erase --all)`: nâng cao, cảnh báo mất dữ liệu chẩn đoán, xác nhận 2 bước
- **Revert:** không có. Có thể nén hoặc copy log vào Trash trước khi xoá nếu cần.

### Gaps
- Chưa xác minh `log erase` hoạt động ra sao (cần sudo? SIP?) trên 15/26/27.
- Chưa đọc trực tiếp bài Eclectic Light về logd purge theo dung lượng, mới chỉ có qua heise.

---

## 7. `periodic daily weekly monthly`

### Takeaway
Trên macOS ≤14 (bao gồm LOCAL 13.2 trên AS), `periodic` vẫn có và launchd vẫn lên lịch. Apple đã **gỡ `periodic` và `/etc/periodic` từ macOS 15 Sequoia**, vì các tác vụ của nó đã được dịch vụ khác đảm nhận từ lâu. Phần việc còn lại (xoá `/tmp` > 3 ngày, accounting, status disk/network) gần như vô ích. **Verdict: DROP**, hoặc chỉ hiện trên ≤14 với nhãn "legacy, ít tác dụng".

### Cited Findings
- "Apple has removed a terminal-based schedule manager called periodic … with macOS 15 alias Sequoia … Maintenance apps such as the popular OnyX also used this." "Apple had long since handed over the work performed by periodic to other programs." Khuyên dùng launchd cho tác vụ riêng. [heise](https://www.heise.de/en/news/Cleanup-scripts-macOS-15-removes-periodic-but-no-longer-needs-it-10007870.html)
- Ask Different: trên 15.0, `periodic daily weekly monthly` không chạy, "Even the /etc/periodic/ folder disappeared". Trả lời: "Sequoia has removed periodic". [Ask Different #475455](https://apple.stackexchange.com/questions/475455/what-happened-to-the-periodic-scripts-on-macos-sequoia) (đọc qua snippet tìm kiếm, trang trả 403 khi fetch)
- TidBITS Talk dẫn Eclectic Light (06/11/2024): "periodic has been removed from Sequoia". [TidBITS Talk](https://talk.tidbits.com/t/features-lost-across-versions-of-macos/27037?page=4)
- Mole issue #777: "sudo: periodic: command not found" trên macOS mới. Code Mole kiểm tra `command -v periodic` và ghi comment "(removed in macOS 26+)". Comment này **mâu thuẫn** với heise và Ask Different (15). Mole chỉ chạy periodic nếu `/var/log/daily.out` cũ hơn 7 ngày. [Mole issue #777](https://github.com/tw93/Mole/issues/777); [tasks.sh L1312–1360](https://raw.githubusercontent.com/tw93/Mole/main/lib/optimize/tasks.sh)
- LOCAL (13.2): `/etc/periodic/daily` có `110.clean-tmps`, `130.clean-msgs`, `140.clean-rwho`, `199.clean-fax`, `310.accounting`, `400.status-disks`, `420.status-network`, `430.status-rwho`, `999.local`. Weekly chỉ có `999.local`. Monthly có `199.rotate-fax`, `200.accounting`, `999.local`. `periodic.conf` gồm `daily_clean_tmps_dirs="/tmp"`, `daily_clean_tmps_days="3"`. `launchctl print system/com.apple.periodic-daily` tồn tại (LaunchDaemon, "not running"). `daily.out` cập nhật 28/11, `weekly.out` 25/11, `monthly.out` 31/10, tức launchd vẫn tự chạy trên 13.2. Có man page `periodic.8`.

### Inferences
- Trên ≤14, macOS đã tự chạy periodic theo lịch, nên chạy tay hầu như không có lợi (trừ khi máy luôn ngủ đúng giờ chạy). Trên ≥15 lệnh không tồn tại. Chip không ảnh hưởng.
- Đáng chú ý: `daily.out` (28 MB) là file lớn nhất trong `/var/log` LOCAL, nghĩa là chạy periodic còn **sinh thêm** log.
- **Options cho menu (nếu giữ):** chỉ hiện khi `command -v periodic` thành công, hiển thị ngày chạy gần nhất từ `daily.out`, dạng `Chạy periodic (legacy, macOS ≤14)`.

### Gaps
- Xung đột phiên bản bị gỡ (15 theo heise/Ask Different và 26 theo comment Mole) chưa kiểm chứng được trên máy thật. Bằng chứng nghiêng về 15.
- Dịch vụ nào thay thế việc dọn `/tmp` và xoay log trên 15+ là UNKNOWN chi tiết. heise nhắc tới logd, ngoài ra có newsyslog/aslmanager (LOCAL thấy cấu hình trên 13.2).

---

## 8. Tính năng thu hồi dung lượng khác nên cân nhắc thêm (và cách Mole làm)

### Takeaway
Các nguồn dung lượng lớn và thật thường là: cache dev (Xcode DerivedData, simulators, Homebrew, npm/pnpm/pip), `node_modules`/`target`/`build`, file cài đặt (.dmg/.pkg) trong Downloads, Trash, backup iOS, và APFS snapshot của app bên thứ ba. Mole xử lý chúng theo hướng: dùng lệnh của chính tool sở hữu (`brew cleanup`), kiểm tra tiến trình đang chạy, kiểm tra độ mới (7 ngày), và chỉ báo cáo snapshot. Không cái nào phụ thuộc chip.

### Cited Findings
- **Time Machine local snapshots:** Apple chụp khoảng mỗi giờ và giữ 24 giờ, cộng thêm một snapshot của lần backup thành công gần nhất. Hệ thống tính snapshot là "available storage" và tự xoá khi cần chỗ. Muốn xoá tay thì tạm tắt backup tự động. [Apple – About Time Machine local snapshots](https://support.apple.com/en-us/102154)
- `tmutil thinlocalsnapshots mount_point [purge_amount] [urgency]` cố thu hồi `purge_amount` byte với urgency 1–4. `deletelocalsnapshots {mount_point | date}`. [ss64 – tmutil](https://ss64.com/mac/tmutil.html). LOCAL 13.2 có đủ các verb `localsnapshot`, `listlocalsnapshots`, `listlocalsnapshotdates`, `deletelocalsnapshots`, `thinlocalsnapshots`. `tmutil listlocalsnapshots /` trả về rỗng (không có snapshot).
- Mole chỉ **báo cáo** snapshot ("read-only: count and name, never size or delete"). Mole tách TM snapshots ("macOS removes them when space runs low") khỏi snapshot của app khác như Synology hay Carbon Copy Cloner ("deleted files keep using space until removed"), bỏ qua `com.apple.*` khác (snapshot chuẩn bị update), và không chạy tmutil khi có ổ mạng mount (tránh hộp thoại TCC). [Mole lib/clean/snapshots.sh](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/snapshots.sh)
- **Apple built-in:** System Settings → General → Storage (Ventura 13+) có các mục Store in iCloud, Optimize, Empty Trash Automatically, Reduce clutter. Dung lượng Trash chỉ được giải phóng khi làm trống Trash. [Apple – Free up storage space](https://support.apple.com/en-us/102624)
- **Homebrew:** Mole chạy `brew cleanup --prune=30`, preview bằng `brew cleanup --prune=30 --dry-run`, bỏ qua nếu đã chạy trong 7 ngày, có timeout. Mole còn dọn `<brew prefix>/var/log/*.log` cũ hơn 7 ngày khi chủ sở hữu không chạy. [Mole lib/clean/brew.sh](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/brew.sh)
- **Xcode:** Mole dọn `~/Library/Developer/Xcode/DerivedData` theo từng project, có đo dung lượng, bỏ qua khi Xcode, Simulator, xcodebuild, xctest hay simctl đang chạy ("process state unknown" cũng bỏ qua). Mole dùng `simctl` nhưng không đổi `xcode-select`, và không gọi simctl khi Xcode chưa xong first-launch. [Mole lib/clean/app_caches.sh L213–391](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/app_caches.sh); [lib/clean/dev.sh ~L1988–2871](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/dev.sh). LOCAL: máy tác giả không có DerivedData hay CoreSimulator, nhưng có `/usr/bin/xcrun`. `brew` và `mo` không được cài.
- **`mo purge`:** tìm `node_modules`, `target`, `.build`, `build`, `dist`… Artifact có hoạt động trong 7 ngày (hoặc không xác minh được) mặc định không được chọn. Bảo vệ thư mục có deployment keypair, nested git repo, hoặc file được git track. Cần `--yes` khi chạy không tương tác. Thư mục quét mặc định gồm `~/Projects`, `~/GitHub`, `~/dev`… Purge xoá **vĩnh viễn**. [Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md); [SECURITY_AUDIT.md](https://raw.githubusercontent.com/tw93/Mole/main/SECURITY_AUDIT.md)
- **`mo installer`:** tìm DMG, PKG, MPKG, ISO, XIP và installer ZIP trong Downloads, Desktop, Homebrew cache, iCloud, Mail, Telegram…, hiển thị dung lượng và nguồn. Nếu quét timeout thì huỷ toàn bộ danh sách. Không theo symlink. Kiểm tra lại identity file ngay tại bước xoá. Installer macOS (app "Install macOS…") chỉ bị xoá khi cũ hơn 14 ngày và không đang chạy. [Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md); [system.sh L454–550](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/system.sh). LOCAL: có 13 file `.dmg`/`.pkg` ở cấp đầu của `~/Downloads`.
- **Trash:** `mo clean` làm trống `~/.Trash` theo mặc định (có thể whitelist), không đụng `/Volumes/*/.Trashes`, và cần Full Disk Access. [Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md). LOCAL: `du ~/.Trash` → "Operation not permitted".
- **iOS backups:** Mole loại `~/Library/Application Support/MobileSync` khỏi các đợt quét `.DS_Store`. [Mole apps.sh L29](https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/apps.sh). LOCAL: thư mục Backup không đọc được nếu không có FDA.
- **`mo slim`** (chỉ Apple Silicon): gỡ phần Intel khỏi app universal được ký Developer ID, kèm các bước verify đã nêu ở mục 2. [Mole README](https://raw.githubusercontent.com/tw93/Mole/main/README.md)

### Inferences
- **Verdict theo tính năng (đề xuất):**
  - `Phân tích dung lượng` (chỉ đọc, top thư mục, có thể ủy quyền `du -sh`): **ADD**, ưu tiên cao nhất và rủi ro thấp nhất.
  - `Snapshots`: **ADD dạng báo cáo**. Liệt kê `tmutil listlocalsnapshots /`, giải thích rằng TM tự dọn. Xoá chỉ dành cho snapshot của app bên thứ ba và chỉ khi có xác nhận (`tmutil deletelocalsnapshots <date>` chỉ áp dụng cho TM, còn snapshot app khác cần `diskutil apfs deleteSnapshot`, việc này UNKNOWN trên máy tác giả). Tuỳ chọn `tmutil thinlocalsnapshots / <bytes> 4` khi người dùng cần chỗ ngay.
  - `Homebrew`: **ADD** qua `brew cleanup --dry-run` → `brew cleanup --prune=N`, chỉ khi `brew` có mặt.
  - `Xcode`: **ADD**. DerivedData (bỏ qua nếu Xcode đang chạy), `xcrun simctl delete unavailable` (cú pháp này chưa được kiểm chứng trong phiên này), Archives, iOS DeviceSupport cũ, đều có preview.
  - `node_modules`/build artifacts: **ADD dạng `purge`**. Quét trong thư mục người dùng cấu hình, bỏ project sửa trong 7 ngày, bỏ file được git track, mặc định không chọn gì.
  - `Installers`: **ADD**. Liệt kê .dmg/.pkg/.iso/.xip trong Downloads/Desktop kèm tuổi và dung lượng, chuyển vào Trash.
  - `Trash`: **ADD** (yêu cầu FDA, hiển thị dung lượng trước, xác nhận).
  - `iOS backups`: **chỉ báo cáo** dung lượng và chỉ đường tới Finder → thiết bị → Manage Backups. Không tự xoá, vì đây là dữ liệu người dùng không tái tạo được.
- Tất cả đều không phụ thuộc chip, trừ `slim` (chỉ có ý nghĩa trên AS và chỉ với app universal).
- Nguyên tắc chung rút từ Mole: dùng lệnh của chủ sở hữu khi có (`brew cleanup`, `npm cache clean`, `pnpm store prune`, `simctl`), không tự `rm` vào kho của tool. Kiểm tra tiến trình đang chạy. Recency window. Dry-run dùng cùng tham số với lần chạy thật. Huỷ toàn bộ nếu quét không hoàn chỉnh.

### Gaps
- Chưa xác minh cú pháp và hành vi `xcrun simctl delete unavailable` trên Xcode hiện hành, vì máy tác giả không có Xcode đầy đủ.
- Chưa rõ Mole có xoá iOS backups hay không (CLI). UNKNOWN.
- Purgeable space: chưa tìm được tài liệu Apple riêng (ngoài trang TM snapshots) giải thích "purgeable" và cách hiển thị bằng lệnh (`diskutil info /` → "Container Free Space"…). UNKNOWN.
- Chưa so sánh với CleanMyMac. Tài liệu OnyX chi tiết (các mục Cleaning cụ thể) cũng chưa đọc.
