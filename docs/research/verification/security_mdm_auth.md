# Xác minh trực tuyến: Security / MDM / Auth cho macopt

Ngày kiểm tra: 2026-11-28. Phạm vi macOS: **10.15 Catalina → 27 Golden Gate** (mức tối thiểu mới là 10.15 theo coordinator).
Máy kiểm tra cục bộ: M2 Pro (Mac14,10), macOS 13.2 (22D49). Chỉ chạy lệnh **đọc**, không sudo, không ghi.

Quy ước:
- **FACT**: đã kiểm chứng trực tiếp (có URL, hoặc ghi "local 13.2" nếu chạy trên máy này).
- **INFERENCE**: suy luận từ bằng chứng, chưa kiểm chứng trực tiếp.
- **UNKNOWN**: chưa đủ bằng chứng, kèm cách kiểm tra.

---

## 1. `socketfilterfw` (Application Firewall)

### Kết luận ngắn
- Cú pháp: `--setglobalstate on|off`, `--setblockall on|off`, `--setallowsigned on|off`, `--setallowsignedapp on|off`, `--setstealthmode on|off`, `--setloggingmode on|off`, `--setloggingopt throttled|brief|detail`. Man page không ghi `on|off` cho `--setallowsigned`/`--setallowsignedapp`, nhưng `-h` có ghi, nên **phải truyền `on|off`**.
- Các lệnh `--get*` **không cần sudo** (đã chạy trên 13.2). Các lệnh `--set*` cần root.
- Từ macOS 15: `/Library/Preferences/com.apple.alf.plist` **không còn dùng**. Chỉ được dùng `socketfilterfw`. Trên Mac có MDM quản lý firewall, CLI có thể từ chối thay đổi.

### FACT
- Local 13.2: `socketfilterfw -h` in ra `--setallowsigned on | off` và `--setallowsignedapp on | off`. `man socketfilterfw` (ngày 10/11/2016) có synopsis `[--setallowsigned] [--setallowsignedapp]`, không có `on|off`.
- Local 13.2, không sudo, exit 0: `--getglobalstate` → `Firewall is enabled. (State = 1)`; `--getallowsigned` → 2 dòng `Automatically allow signed built-in software ENABLED` / `Automatically allow downloaded signed software ENABLED`; `--getstealthmode` → `Stealth mode disabled`; `--getblockall` → `Block all DISABLED!`; `--getloggingmode` → `Log mode is on`; `--getloggingopt` → `Log Option is throttled`.
- Ghi chú enterprise của Apple cho macOS 15.0 (https://support.apple.com/en-us/121011):
  - "Application Firewall settings are no longer contained in a property list… modifying /Library/Preferences/com.apple.alf.plist… use the `socketfilterfw` command line tool instead."
  - "The EnableLogging and LoggingOption keys in the Firewall payload are deprecated… Application Firewall logging is increased by default."
  - 15.2 / 15.3 sửa lỗi firewall đi cùng content filter.
- Thông báo lỗi trên Mac có MDM quản lý (một người dùng báo trên Jamf Nation, macOS 15): "Firewall settings cannot be modified from the command line on managed Mac computers." (https://community.jamf.com/general-discussions-2/turning-of-firewall-on-sequoia-34862)
- Cách đọc thay thế không cần root: `system_profiler SPFirewallDataType` → `Mode: Limit incoming connections to specific services and applications` (local 13.2; MacAdmins dùng trên 15: https://macvfx.blog/2024/09/25/firewall-ch-ch-chanhes-in-macos-15-sequoia).
- Bản 15.0 có lỗi firewall (Michael Tsai: https://mjtsai.com/blog/2024/09/18/macos-firewall-regressions-in-sequoia).
- Trong ghi chú enterprise của macOS 26 (https://support.apple.com/en-us/124963) và macOS 27 (https://support.apple.com/en-us/148830) không có mục nào nhắc `socketfilterfw` hay Application Firewall (đã grep toàn văn).

### INFERENCE
- Cú pháp không đổi trên 26/27, vì Apple không ghi thay đổi nào và các bài của MacAdmins năm 2026 vẫn dùng đúng các cờ này (ví dụ https://www.ssmacadmin.com/posts/2026-04-29-macos-firewall).
- Thông báo "cannot be modified… on managed Mac" có lẽ chỉ hiện khi một profile MDM quản lý payload Firewall. Mac có MDM nhưng không quản lý firewall thì có lẽ vẫn đổi được.

### UNKNOWN
- Mã thoát (exit code) và lỗi in ra stdout hay stderr khi `--set*` bị MDM chặn. Cách kiểm tra: chạy trên một VM 15/26/27 có MDM với Firewall payload: `sudo socketfilterfw --setstealthmode on; echo $?`.
- Lệnh `--get*` có cần root trên 26/27 không. Cách kiểm tra: chạy không sudo trên 26/27.

### Catalina 10.15
- **FACT**: các cờ giống nhau. Man page ngày 2016 được dùng cho cả 10.12 → 13 (http://www.manpagez.com/man/8/socketfilterfw). Kịch bản trên 10.14 dùng `--setblockall on` / `--setstealthmode on` (https://www.mac-forums.com/threads/firewall-os-10-14-script-to-switch-on-off-the-firewall-and-adjust-settings.352952).
- **FACT**: trước 15, cài đặt firewall nằm trong `/Library/Preferences/com.apple.alf.plist`, nên đọc `defaults read /Library/Preferences/com.apple.alf globalstate` vẫn chạy (suy ra từ ghi chú 15.0 của Apple).
- **INFERENCE**: `--get*` không cần root trên 10.15. Đã kiểm tra trên 13.2; chưa kiểm tra trên 10.15.

### Ảnh hưởng tới code macopt
- Luôn truyền `on|off` cho `--setallowsigned` / `--setallowsignedapp`.
- Đọc trạng thái bằng `--get*` không cần sudo. **Không** đọc hoặc ghi `com.apple.alf.plist` trên 15+.
- Sau mỗi `--set*`, đọc lại bằng `--get*` để kiểm tra kết quả. Nếu output chứa "managed" hoặc trạng thái không đổi thì báo "bị MDM quản lý" thay vì báo thành công.
- `legacy/modules/network_optimizations.sh:26` đang dùng `--setglobalstate on`. Cú pháp này đúng.

---

## 2. MDM / `profiles`

### Kết luận ngắn
- `profiles status -type enrollment`: đọc trạng thái cục bộ. Chạy được **không cần root** (local 13.2; Der Flounder chạy không sudo trên 10.13.4).
- `profiles show -type enrollment`: man page ghi là lệnh này lấy **"current server DEP configuration"** và bị giới hạn 10 lần / 23 giờ. Như vậy nó **liên lạc với Apple**. Man page **không** nói nó bật thông báo enrollment. `-cached` chỉ đọc cache cục bộ.
- `profiles renew -type enrollment`: đây là lệnh **"re-enable the user notification"**, tức là lệnh gây prompt. Phải tránh. Từ 15.0, lệnh này **không còn cần quyền admin** khi máy chưa enroll.
- `profiles list` không root: chỉ liệt kê profile của user hiện tại, nên ít giá trị.

### FACT
- Local 13.2, `man profiles` (ngày 24/3/2022):
  - `show`: "If the type is set to enrollment, this will instead show the current server DEP configuration. Obtaining the enrollment information may be rate limited to 10 times every 23 hours… If the -cached option is set, the enrollment information will only be obtained from the local cache."
  - `renew`: "For Device Enrollment Program (DEP) enrollments, retry to obtain the device enrollment configuration, and re-enable the user notification if enrollment wasn't completed."
  - Ví dụ: "`profiles renew -type enrollment` Re-enables the DEP user notification enrollment messages."
  - `validate -type enrollment`: "re-validate the installed DEP server information… rate limited".
  - Bản online giống hệt: https://keith.github.io/xcode-man-pages/profiles.1.html , https://ss64.com/mac/profiles.html
- Local 13.2, không sudo, exit 0: `profiles status -type enrollment` → `Enrolled via DEP: No` / `MDM enrollment: No`. `profiles list` → `There are no configuration profiles installed for user 'koding88'`.
- Định dạng output (Der Flounder, 10.13.4+, chạy không sudo): `Enrolled via DEP: Yes|No`, `MDM enrollment: No|Yes|Yes (User Approved)` (https://derflounder.wordpress.com/2018/03/30/detecting-user-approved-mdm-using-the-profiles-command-line-tool-on-macos-10-13-4).
- ss64: máy không có trong ABM sẽ in "Error fetching Device Enrollment configuration: Client is not DEP enabled" và dùng `sudo profiles show -type enrollment` (https://ss64.com/mac/profiles.html).
- Apple, macOS 15.0: "`profiles renew -type enrollment` no longer requires admin credentials if you are not already enrolled in MDM." (https://support.apple.com/en-us/121011)
- Apple, macOS 27: có status item mới (DDM) cho "enrollment type, lockdown mode status" (https://support.apple.com/en-us/148830). Mục này dành cho MDM, không phải CLI.
- Các file marker (`/var/db/ConfigurationProfiles/Settings/`). Nguồn: tài liệu mdmclient của mosen, mục `mdmclient dep nag` (https://mosen.github.io/profiledocs/troubleshooting/mdmclient.html), và repo cộng đồng (https://github.com/mateussiqueira/unleash):
  - `.cloudConfigProfileInstalled`: đã lưu kết quả cloud config (activation record). `dep nag` xoá file này trước khi lấy bản mới.
  - `.cloudConfigRecordFound`: lấy cloud config thành công; serial có bản ghi DEP/ADE.
  - `.cloudConfigRecordNotFound`: lấy thất bại / "No DEP record for this device".
  - `.cloudConfigHasActivationRecord`: serial có activation record (repo unleash ghi: "this serial has DEP").
  - Lưu ý: tài liệu mosen ghi đường dẫn cũ `/var/db/ConfigurationProfiles/` (không có `Settings/`).
- Local 13.2: thư mục chứa `.cloudConfigProfileInstalled` và `.cloudConfigRecordNotFound` (cả hai tạo lúc 26/9 15:53), nghĩa là máy này không được gán DEP.

### INFERENCE
- Vì `show -type enrollment` lấy cấu hình từ server, trên máy đã gán trong ABM nhưng chưa enroll, lệnh này **có thể** cập nhật các file marker. Theo man page, việc bật lại thông báo là việc của `renew`, không phải `show`.
- Để không bao giờ chạm tới server, dùng `profiles status -type enrollment` (cục bộ) cộng với việc kiểm tra các file marker (`.cloudConfigRecordFound` / `.cloudConfigHasActivationRecord`). Không cần root.
- Từ 15.0, một user thường cũng có thể kích hoạt `renew`. macopt tuyệt đối không được gọi lệnh này.

### UNKNOWN
- `show -type enrollment` có từng **hiện thông báo** trên máy gán DEP mà chưa enroll không: không tìm thấy báo cáo xác nhận hay bác bỏ. Cách kiểm tra: một VM/máy test đã gán ABM nhưng chưa enroll, chạy `sudo profiles show -type enrollment`, rồi theo dõi Notification Center và `log stream --predicate 'process=="mdmclient"'`.
- `profiles status -type enrollment` có cần root trên 14/15/26/27 không: chỉ có bằng chứng trên 10.13.4 và 13.2 (không cần). Cách kiểm tra: chạy không sudo trên từng bản.
- Ý nghĩa của `com.apple.mdm.depnag.plist`: không tìm được nguồn đáng tin. Cách kiểm tra: `plutil -p` file này trên máy đã gán DEP, so sánh trước và sau `renew`.
- Trên 26/27, file marker có còn đúng tên hoặc vị trí không: chưa thấy tài liệu.

### Catalina 10.15
- **FACT**: `profiles status -type enrollment` có từ 10.13.4, chạy không sudo (Der Flounder ở trên). `-cached` có trong man page từ bản 2022. Trên 10.15 chưa rõ (bản man 10.12 không có `-cached`: http://www.manpagez.com/man/1/profiles/osx-10.12.6.php).
- **UNKNOWN**: cờ `-cached` có trên 10.15 không. Cách kiểm tra: `man profiles | grep cached` trên 10.15.

### Ảnh hưởng tới code macopt
- Thay `sudo profiles show -type enrollment` (`legacy/modules/power_management.sh:64`) bằng `profiles status -type enrollment` (không sudo), parse 2 dòng `Enrolled via DEP:` / `MDM enrollment:`. Có thể đọc thêm marker `.cloudConfigRecordFound` để biết máy "được gán nhưng chưa enroll".
- **Cấm** gọi `profiles renew|validate -type enrollment` và `mdmclient dep nag`.
- Không cần `profiles list`.

---

## 3. Full Disk Access / TCC

### Kết luận ngắn
- `~/.Trash` là thư mục được TCC bảo vệ. Terminal không có FDA sẽ bị `Operation not permitted` khi **liệt kê** (đã thấy trên 13.2). `mv` file **vào** `~/.Trash` có bị chặn không thì **chưa kiểm chứng** được.
- Cách an toàn: `osascript -e 'tell application "Finder" to delete POSIX file "…"'`. Cách này cần quyền Automation (Terminal → Finder) và sẽ hiện prompt lần đầu.
- "Thay đổi FDA macOS 27 ngày 2026-10-02" có thật. Đó là thông báo của Apple Developer, triển khai từ **27.3 beta 2 (16/11/2026)**: chọn quyền theo thư mục, có dialog cảnh báo, có chỉ báo trên menu bar. **Các quyền đã cấp vẫn giữ nguyên.** 27.3 chưa phát hành chính thức.
- `defaults write com.apple.universalaccess …` có thể **exit 1** nếu terminal không có FDA (báo cáo trên 26.6).

### FACT
- Local 13.2: `ls ~/.Trash` → `ls: /Users/koding88/.Trash: Operation not permitted`, rc=1.
- Nhiều nguồn: liệt kê `~/.Trash` cần FDA cho Terminal (https://www.igorkromin.net/index.php/2020/11/18/how-to-fix-operation-not-permitted-error-in-macos-terminal-and-trash , https://apple.stackexchange.com/questions/376916).
- Apple Developer News, 2/10/2026, "Updates to Full Disk Access in macOS": Apple sẽ thêm kiểm soát để FDA chỉ được cấp "with very explicit user action". Không nêu phiên bản (https://developer.apple.com/news/?id=p6zjojqw).
- Apple Developer News, 16/11/2026: "In macOS 27.3 beta 2… A single method for granting permissions by selecting the requesting app from a list; Guidance to… grant access to just… folders (for Full Disk Access)… The option… to ask every time… All app permissions previously granted by users will remain in effect… known apps aren't affected" (https://developer.apple.com/news/).
- Ghi chú enterprise macOS 27: "Apps can no longer access the local TCC database directly." Có lệnh mới `tccutil list` (chỉ trên thiết bị có quản lý) (https://support.apple.com/en-us/148830).
- macOS 27: cơ chế `com.apple.macl` bảo vệ thêm một số thư mục `~/Library/Application Support/<app>` khi truy cập từ Terminal không có FDA (https://wojciechregula.blog/post/golden-gate-appdata-protection).
- nix-darwin #1049 (https://github.com/nix-darwin/nix-darwin/issues/1049): ghi `com.apple.universalaccess` cần FDA cho terminal. Một comment trên macOS 26.6 cho thấy `defaults write com.apple.universalaccess probe -int 42` → exit **1**. Một comment khác trên Tahoe: phải gỡ terminal khỏi danh sách FDA rồi thêm lại.
- Local 13.2: `defaults read com.apple.universalaccess reduceMotion` (không FDA) → "does not exist", rc=1. Đọc không bị chặn, chỉ là key chưa tồn tại.

### INFERENCE
- `mv` vào `~/.Trash` **có thể** bị chặn: TCC chặn việc mở thư mục, nhưng `rename(2)` vào thư mục có thể chạy theo đường khác. Không được dựa vào một trong hai giả định này.
- Với Terminal đã được cấp FDA từ trước, 27.3 không làm mất quyền (Apple: "remain in effect"). Người dùng mới trên 27.3+ sẽ phải qua dialog mới, có thể chỉ cấp theo thư mục.

### UNKNOWN
- `mv file ~/.Trash/` không có FDA trên 13–27. Cách kiểm tra (trên máy test, không phải máy này): `touch /tmp/x && mv /tmp/x ~/.Trash/; echo $?` từ Terminal chưa có FDA.
- `defaults write com.apple.universalaccess` có exit 1 trên 14/15/27 không: chỉ có báo cáo trên 26.6. Cách kiểm tra: chạy ghi thử một key probe trên từng bản.
- Hành vi chính xác của 27.3 bản phát hành (dự kiến tháng 12/2026).

### Catalina 10.15
- **FACT**: các lỗi "Operation not permitted" với `~/.Trash` đã có từ Mojave/Catalina (https://apple.stackexchange.com/questions/376916 , tiêu đề "Cannot ls ~/.Trash in the Terminal in Catalina").
- **UNKNOWN**: `com.apple.universalaccess` có cần FDA trên 10.15 không.

### Ảnh hưởng tới code macopt
- Xoá vào Thùng rác: ưu tiên Finder qua `osascript`. Bắt lỗi -1743 (chưa cấp Automation) và hướng dẫn người dùng. Không giả định `mv` vào `~/.Trash` luôn chạy được; nếu dùng `mv` thì phải kiểm tra exit code.
- Mọi `defaults write com.apple.universalaccess …` phải được bọc kiểm tra lỗi (không để `set -e` dừng cả script). Khi lỗi, báo "cần cấp Full Disk Access cho terminal".
- Không đọc hoặc ghi `TCC.db` trực tiếp (bị chặn trên 27).

---

## 4. Touch ID cho sudo

### Kết luận ngắn
- 14+: tạo `/etc/pam.d/sudo_local` từ `sudo_local.template` với dòng `auth sufficient pam_tid.so`. File này **tồn tại qua các bản cập nhật**. Đã xác nhận còn hoạt động trên 26.1 (Der Flounder) và 26.x (người dùng Ghostty).
- 10.15–13: không có `sudo_local`. Phải sửa `/etc/pam.d/sudo`, và file này **bị ghi đè sau mỗi bản cập nhật**.
- `osascript … with administrator privileges`: **không hiện Touch ID từ Sonoma (14)**, chỉ còn hỏi mật khẩu. Trước 14 thì có Touch ID.
- tmux/screen: cần `pam_reattach` (Homebrew), là tuỳ chọn. Apple Watch: chưa có module chính thức của Apple cho sudo; có `pam_watchid` bên thứ ba (tuỳ chọn).

### FACT
- Apple, Sonoma: "Touch ID can be allowed for `sudo` with a configuration that persists across software updates using `/etc/pam.d/sudo_local`. See `/etc/pam.d/sudo_local.template`" (https://support.apple.com/en-us/109030).
- Nội dung template (26.1): `# sudo_local: local config file which survives system update and is included for sudo` / `# uncomment following line to enable Touch ID for sudo` / `#auth       sufficient     pam_tid.so` (https://derflounder.wordpress.com/2025/11/14/enabling-touch-id-authentication-for-sudo-using-blueprints-in-jamf-pro).
- `/etc/pam.d/sudo` trên 14+ có dòng `auth include sudo_local` (https://apple.stackexchange.com/questions/259093).
- Local 13.2: `/etc/pam.d/sudo` không có `sudo_local`; không có `sudo_local*`; file có quyền `-r--r--r-- root wheel`; module `/usr/lib/pam/pam_tid.so.2` có sẵn; không có pam_watchid/pam_reattach.
- Ghi chú enterprise 15/26/27 không nhắc `sudo_local` hay `pam_tid` (đã grep 26 và 27). macOS 15: sudo không còn ghi log mặc định (`Defaults !log_allowed`) (https://support.apple.com/en-us/121011).
- `osascript … with administrator privileges`: "Prior to Sonoma, this used to show a Touch ID prompt… now it always shows a password prompt" (https://apple.stackexchange.com/questions/478368). podman-desktop #17393 (5/2026): "Apple removed Touch ID from this dialog starting with macOS Sonoma". raycast #13104: cách vòng là `do shell script "sudo …"` (không dùng `with administrator privileges`), nhờ đó PAM sudo được dùng và Touch ID hiện ra.
- pam_reattach README: `auth optional pam_reattach.so` (hoặc đường dẫn đầy đủ `/opt/homebrew/lib/pam/pam_reattach.so` trên Apple Silicon) phải đứng **trước** `auth sufficient pam_tid.so`; tuỳ chọn `ignore_ssh`; cài bằng `brew install pam-reattach` (https://github.com/fabianishere/pam_reattach).
- pam_watchid (bên thứ ba): bản rioriost cài vào `/Library/Security/pam_watchid/` và thêm `auth sufficient /Library/Security/pam_watchid/pam_watchid.so` vào `sudo_local` (https://github.com/rioriost/pam_watchid). Có báo cáo bị khoá sudo khi file module không tồn tại (https://linkarzu.com/posts/macos/auth-apple-watch).
- **Mole** (`bin/touchid.sh` + `lib/core/sudo.sh`, commit mới nhất 2026-10-31, https://github.com/tw93/Mole):
  - Từ chối chạy khi `EUID=0`. Dòng ghi vào: `auth       sufficient     pam_tid.so`.
  - Phát hiện "đã bật" bằng `grep -q '^[^#]*pam_tid\.so'`, tức là dòng có comment thì không tính.
  - Nếu `/etc/pam.d/sudo` có chứa `sudo_local` (14+): tạo `sudo_local` (dòng comment + dòng pam_tid) bằng `sudo tee`, sau đó `chmod 444` và `chown root:wheel`. Nếu file đã có thì copy ra temp, thêm dòng, rồi `sudo install -m 444 -o root -g wheel`. Nếu `/etc/pam.d/sudo` còn dòng pam_tid cũ thì xoá đi (migrate).
  - Legacy (≤13): backup một lần thành `/etc/pam.d/sudo.mole-backup`, chèn dòng pam_tid trước dòng không phải comment đầu tiên (dùng awk), kiểm tra file có thay đổi (`cmp`), rồi `install -m 444`.
  - Undo: `grep -v "pam_tid.so"` trên `sudo_local` (và cả `sudo` nếu còn), ghi lại bằng `install -m 444`. **Không xoá file `sudo_local`**. Có `--dry-run`.
  - Kiểm tra hỗ trợ: `bioutil -r | grep "Touch ID"`, nếu không được thì dựa vào arm64 hoặc năm model ≥2018 (ước lượng).

### INFERENCE
- `sudo_local` vẫn tồn tại qua cập nhật trên 15/26/27: có các báo cáo dùng được trên 26.x và không có ghi chú nào của Apple về thay đổi. Chưa có xác nhận trực tiếp cho 27.
- Vì Mole không xoá `sudo_local` khi undo, file chỉ còn comment sẽ ở lại. Đây là hành vi vô hại.

### UNKNOWN
- `sudo_local` trên 27.x: chưa có nguồn nói rõ là sống sót qua bản cập nhật 27.x. Cách kiểm tra: bật trên 27.1, cập nhật lên 27.2, rồi `grep pam_tid /etc/pam.d/sudo_local`.
- Trên 27, Touch ID trong dialog `with administrator privileges` có quay lại không: chưa thấy.

### Catalina 10.15 (và 11–13)
- **FACT**: không có `sudo_local`. Cách duy nhất là thêm `auth sufficient pam_tid.so` lên đầu `/etc/pam.d/sudo` (Der Flounder, High Sierra: https://derflounder.wordpress.com/2017/11/17/enabling-touch-id-authorization-for-sudo-on-macos-high-sierra). File này "overwritten on every macOS update. Major, minor or patch" (https://0xmachos.com/2023-10-01-Touch-ID-sudo, đây là quan sát của tác giả).
- **FACT**: `pam_tid.so` có từ khoảng 10.13 (0xmachos: "as best I can tell"). Trên Catalina, Touch ID chỉ có trên Mac Intel có Touch ID (MacBook Pro Touch Bar, MacBook Air 2018+); Apple Silicon cần ≥ 11.
- **FACT**: trước Sonoma, dialog `with administrator privileges` có hiện Touch ID (Apple SE 478368, "Prior to Sonoma").
- **UNKNOWN**: Catalina cụ thể có hiện Touch ID trong dialog này không. Nguồn chỉ nói chung là "prior to Sonoma". Cách kiểm tra: chạy `osascript -e 'do shell script "true" with administrator privileges'` trên Mac Touch ID chạy 10.15.

### Ảnh hưởng tới code macopt
- 14+: ghi vào `sudo_local` (không ghi vào `sudo`), dùng `install -m 444 -o root -g wheel`. Kiểm tra trạng thái bằng regex `^[^#]*pam_tid\.so`. Undo bằng cách xoá đúng dòng.
- 10.15–13: hoặc không hỗ trợ, hoặc sửa `/etc/pam.d/sudo` có backup và **cảnh báo rõ là bị reset sau mỗi bản cập nhật**.
- pam_reattach / pam_watchid: chỉ gợi ý (cần Homebrew hoặc bên thứ ba). Nếu thêm thì dòng `pam_reattach` phải là `optional` và trỏ đúng đường dẫn, và phải kiểm tra file module tồn tại trước khi ghi để tránh khoá sudo.
- Không dựa vào `with administrator privileges` để có Touch ID trên 14+. Nên dùng `sudo` trong terminal.

---

## 5. Đọc trạng thái bảo mật

### Kết luận ngắn
- Apple Silicon, **không sudo**: `system_profiler SPiBridgeDataType` → `Secure Boot: Full Security`, SIP, SSV, … `bputil -d` **cần root**.
- Intel: `firmwarepasswd -check` **cần root**. Trên T2, có thể đọc Secure Boot qua `nvram 94b73556-2197-4702-82a8-3e1337dafbfb:AppleSecureBootPolicy` (%02 = Full, %01 = Medium, %00 = None).
- Lockdown Mode: `defaults read ~/Library/Preferences/.GlobalPreferences.plist LDMGlobalEnabled` (theo từng user; thiếu key nghĩa là đang tắt).
- `spctl --master-disable` / `--global-disable` **không còn tắt được Gatekeeper trực tiếp từ 15**. Lệnh chỉ in yêu cầu xác nhận trong System Settings. `spctl --status` vẫn đọc được.
- Các key trong `com.apple.SoftwareUpdate` (CriticalUpdateInstall, ConfigDataInstall, AutomaticallyInstallMacOSUpdates…) là **deprecated trên 26 dưới dạng payload MDM, và bị bỏ hẳn trên 27 (legacy SU management)**. File plist cục bộ vẫn có thể đọc được, nhưng không còn là nguồn chính xác.
- Background Security Improvements (BSI, 26.1+): **không tìm được tên key**.

### FACT
- Local 13.2, không sudo: `system_profiler SPiBridgeDataType` → `Secure Boot: Full Security`, `System Integrity Protection: Enabled`, `Signed System Volume: Enabled`, `Kernel CTRR: Enabled`, `Boot Arguments Filtering: Enabled`, `Allow All Kernel Extensions: No`, `User Approved Privileged MDM Operations: No`, `DEP Approved Privileged MDM Operations: No`.
- Local 13.2: `bputil -d` không sudo → `The tool requires running as root`. `csrutil status` → `System Integrity Protection status: enabled.` `spctl --status` → `assessments enabled`. `fdesetup status` → `FileVault is Off.` (rc 0). `fdesetup isactive` → `false` (rc 1). Tất cả chạy không sudo.
- Local 13.2: `man firmwarepasswd`: "The firmwarepasswd command requires root privileges"; `-check  Displays whether or not a firmware password is set.` Trên Apple Silicon không có firmware password (https://www.alansiu.net/2021/01/20/firmware-passwords-of-all-kinds-disabled-for-silicon-chip-macs).
- Chuỗi output `Password Enabled: Yes|No` của `firmwarepasswd -check`: chưa tìm được nguồn trích nguyên văn, xem mục UNKNOWN.
- `AppleSecureBootPolicy` (Intel T2): %02/%01/%00, và trên máy không có T2 thì biến này không tồn tại (https://github.com/perez987/Apple-Secure-Boot-and-Vault-with-OpenCore ; EA trên Jamf Nation: https://community.jamf.com/general-discussions-2/secure-boot-ea-15963).
- Lockdown Mode: `LDMGlobalEnabled` trong `.GlobalPreferences` của từng user (https://www.brunerd.com/blog/2022/11/03/detecting-and-affecting-lockdown-mode-in-macos-ventura ; hướng dẫn ERNW cho Tahoe 26: https://github.com/ernw/hardening/blob/master/operating_system/osx/26/Hardening_Guide-macOS_26_Tahoe_1.0.md). Lockdown Mode có từ macOS 13 (https://support.apple.com/en-us/105120). Local 13.2: key không tồn tại (rc 1), nghĩa là chưa bật.
- Gatekeeper 15: "`spctl` can no longer be used to disable Gatekeeper." (https://support.apple.com/en-us/121011). Output: "Globally disabling the assessment system needs to be confirmed in System Settings." và với `--master-enable`: "This operation is no longer supported…" (https://derflounder.wordpress.com/2024/09/23/spctl-command-line-tool-no-longer-able-to-manage-gatekeeper-on-macos-sequoia).
- SoftwareUpdate:
  - Apple Device Policy Explorer ghi các key `AutomaticallyInstallMacOSUpdates`, `CriticalUpdateInstall`, `ConfigDataInstall`… là "macOS 10.15 – 26.0, Deprecated (macOS 26.0)" (https://appledevicepolicy.tools/policy-explorer/detail?type=com.apple.SoftwareUpdate&branch=release).
  - Apple, 26: "com.apple.SoftwareUpdate payload… deprecated and will be removed next year" (https://support.apple.com/en-us/124963).
  - Apple, 27: "Legacy software update management no longer functions in all 27.0 operating systems… including… Background Security Improvements" (https://support.apple.com/en-us/148830).
- Local 13.2: `defaults read /Library/Preferences/com.apple.SoftwareUpdate` (không sudo) → `AutomaticCheckEnabled=0`, `AutomaticDownload=0`, `AutomaticallyInstallMacOSUpdates=0`, `ConfigDataInstall=0`, `CriticalUpdateInstall=0`, `LastRecommendedUpdatesAvailable`, `RecommendedUpdates` (có liệt kê macOS 27.2.1 và 13.7.8).
- BSI: có từ 26.1; bật tắt trong System Settings › Privacy & Security › Background Security Improvements › "Automatically Install"; do `softwareupdated` quản lý (tên nội bộ "Splat") (https://support.apple.com/en-us/102657 ; https://support.apple.com/en-us/101591 ; https://eclecticlight.co/2026/03/19/what-is-a-background-security-improvement-and-how-does-it-work).

### INFERENCE
- Trên 26/27, đọc `com.apple.SoftwareUpdate` cục bộ có lẽ vẫn phản ánh các nút gạt trong System Settings. Tuy vậy Apple đã chuyển sang DDM, nên trên máy có quản lý giá trị này có thể không đúng.
- `softwareupdate --list` (cần mạng, không cần root) vẫn là cách đọc danh sách cập nhật. Hành vi trên 26/27 không có ghi chú thay đổi nào. Nó có thể chậm hoặc treo khi không có mạng.

### UNKNOWN
- Tên key của BSI (ví dụ trong `com.apple.SoftwareUpdate` hay một domain khác). Cách kiểm tra trên 26.1+: `defaults read /Library/Preferences/com.apple.SoftwareUpdate > a`, gạt nút BSI, đọc lại vào `b`, rồi `diff a b`. Nếu không thấy, dùng `sudo fs_usage -w -f filesys | grep -i plist` trong lúc gạt.
- Các key `AutomaticCheckEnabled` / `AutomaticDownload` trên 27: có còn được System Settings ghi vào không. Cách kiểm tra: thử gạt nút rồi diff như trên.
- Output chính xác của `firmwarepasswd -check`. Cách kiểm tra: `sudo firmwarepasswd -check` trên một Mac Intel.
- `SPiBridgeDataType` trên Mac Intel T2 có hiện dòng `Secure Boot` không.

### Catalina 10.15
- FileVault: `fdesetup status` (không root, có từ 10.8).
- Gatekeeper: `spctl --status`. Trên 10.15, `sudo spctl --master-disable` vẫn **trực tiếp** bật "Anywhere" (hạn chế chỉ có từ 15, theo Apple 121011).
- SIP: `csrutil status` (không root).
- Firmware password (Intel): `sudo firmwarepasswd -check`.
- T2 Secure Boot: `nvram …:AppleSecureBootPolicy`.
- SoftwareUpdate keys: có trên 10.15 (Policy Explorer ghi "10.15 – 26.0").
- **FACT**: Lockdown Mode **không có** trên 10.15 (chỉ có từ 13). `bputil` và `SPiBridgeDataType` với Boot Policy chỉ áp dụng cho Apple Silicon (≥11).
- **INFERENCE**: `fdesetup status`, `spctl --status`, `csrutil status` không cần root trên 10.15. Đã kiểm tra trên 13.2; tài liệu cũ dùng các lệnh này không có sudo.

### Ảnh hưởng tới code macopt
- Phân nhánh theo `uname -m`:
  - arm64: dùng `system_profiler SPiBridgeDataType` (không sudo).
  - x86_64: dùng `nvram …AppleSecureBootPolicy` (T2), `sudo firmwarepasswd -check` (chỉ khi người dùng đồng ý sudo).
- Lockdown Mode: chỉ kiểm tra trên 13+, và chỉ cho user hiện tại.
- Gatekeeper: chỉ đọc. Không cung cấp tính năng "tắt Gatekeeper" trên 15+. Nếu có thì in hướng dẫn mở System Settings.
- SoftwareUpdate: trên 27, ghi rõ là "giá trị tham khảo". Không ghi các key này trên 26+. BSI: báo UNKNOWN hoặc hướng dẫn mở System Settings, không ghi key.

---

## 6. Xoá DNS cache (DNS flush)

### Kết luận ngắn
`sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder` vẫn là lệnh chuẩn cho 10.15 → 26. Trên 27 không có dấu hiệu thay đổi, nhưng chưa có nguồn nào nói rõ.

### FACT
- Chưa tìm được tài liệu chính thức của Apple (support.apple.com) có lệnh này.
- osxhub, đã thử trên 26.5.2 (25F84): `sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder`. Lệnh này giữ nguyên từ 10.10.4 đến Tahoe. `killall` không có sudo sẽ không gửi được tín hiệu tới mDNSResponder (vì tiến trình chạy bằng root) (https://osxhub.com/macos-clear-dns-cache-guide).
- Bảng tương tự cho Tahoe/Sequoia/Sonoma/Ventura… (https://www.togglehosts.com/en/blog/flush-dns-mac).
- macOS 26/27 vẫn có `mDNSResponder` (bài về lỗi DNS trên 26 và 27 nhắc tới việc kill mDNSResponder: https://wadetregaskis.com/dns-resolution-failures-in-macos-26-27). Ghi chú enterprise của 27 không nhắc gì đến thay đổi DNS cache phía client.

### INFERENCE
- Lệnh vẫn đúng trên 27, vì tiến trình còn tồn tại và Apple không ghi thay đổi nào.

### UNKNOWN
- Chưa có nguồn chính thức cho 27. Cách kiểm tra: trên 27, `sudo killall -HUP mDNSResponder; echo $?` (0 là thành công), rồi `log show --last 1m --predicate 'process=="mDNSResponder"'`.

### Catalina 10.15
- **FACT**: dùng cùng lệnh `sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder` (bảng osxhub ghi lệnh này "back through Catalina and Yosemite 10.10.4").

### Ảnh hưởng tới code macopt
- Giữ nguyên lệnh. Phải chạy cả hai lệnh bằng sudo. `legacy/modules/network_optimizations.sh:20-21` đã chạy đúng hai lệnh này. Không cần phân nhánh theo phiên bản trong khoảng 10.15–27.

---

## 6. Dữ kiện cho Giai đoạn 5 (30/11/2026)

### FACT (LOCAL, M2 Pro 13.2, chỉ đọc)
- `socketfilterfw` trên 13.2 có hai mục ghi cho app có chữ ký: `--setallowsigned on|off` (app có sẵn của Apple) và `--setallowsignedapp on|off` (app tải về).
- Output của `--getallowsigned`: `Automatically allow signed built-in software ENABLED`, hoặc `Automatically allow built-in signed software DISABLED`. Dòng thứ hai là `Automatically allow downloaded signed software ENABLED` hoặc `Automatically allow downloaded software DISABLED`.
- Output của `--getblockall`: `Block all DISABLED!`, hoặc `Firewall is set to block all non-essential incoming connections`.
- Trong binary có sẵn câu `Firewall settings cannot be modified from command line on managed Mac computers.`
- `bioutil -c` không cần sudo, in ra `User 501: 1 fingerprint(s)`. `bioutil -r -s` in ra `Touch ID functionality: 1`.
- `scutil --help` không liệt kê `--renew`, nhưng `strings /usr/sbin/scutil` có `do_renew`.

### FACT (nguồn)
- Output trên 26 (ERNW Hardening Guide macOS 26; Ask Different 484180):
  - `Firewall has block all state set to disabled.`
  - `Firewall stealth mode is off`
  - `Automatically allow built-in signed software ENABLED.` (có dấu chấm ở cuối)
- configd `scutil.tproj/tests.c`, hàm `do_renew`, gọi `SCNetworkInterfaceForceConfigurationRefresh`. Hàm này có trong tag configd-963.50.8 và configd-1061.40.2 (10.15), cũng như ở bản main. Lỗi thì in ra `No interface` và thoát với mã 1.
- bootp `ipconfig.tproj/client.c` có `getsummary` từ bootp-441, chưa có ở bootp-413.40.2 trở về trước.

### UNKNOWN
- Mã thoát của `socketfilterfw --set*` khi máy có MDM.
- Output của `bioutil` trên Mac không có Touch ID. macopt không làm mờ mục này; khi không thấy vân tay thì cảnh báo rằng sudo vẫn hỏi mật khẩu.
