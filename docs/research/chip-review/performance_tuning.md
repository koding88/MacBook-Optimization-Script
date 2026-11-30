# Các lệnh "performance tuning" cổ điển của macOS: Intel (không T2 / có T2) và Apple Silicon, tới macOS 27 (11/2026)

Ghi chú quy ước:
- "Đã kiểm tra trên M2 Pro" = lệnh chỉ đọc chạy ngày 28/11/2026 trên máy của tác giả: `Mac14,10` (MacBook Pro 16" M2 Pro), 32 GB RAM, macOS 13.2 (22D49), kernel `xnu-8792.81.2~2/RELEASE_ARM64_T6020`. Không chạy lệnh nào làm thay đổi hệ thống.
- Mã nguồn XNU được trích từ nhánh `main` của apple-oss-distributions/xnu. Nhánh này ứng với bản macOS nào thì chưa rõ (UNKNOWN). Hành vi có thể đã khác trên 13.2 hoặc 27.x.
- Phần "Inferences" có verdict và các OPTIONS đề xuất cho menu. Đây là đánh giá, không phải sự thật đã kiểm chứng.

## 0. Bối cảnh: macOS hiện tại và các thay đổi nền tảng ảnh hưởng tới mọi mục

### Takeaway
Tháng 11/2026, bản macOS mới nhất là macOS 27 Golden Gate (27.2 phát hành ngày 26/10/2026). Bản này chỉ chạy trên Apple Silicon. Intel (có hoặc không T2) dừng ở macOS 26 Tahoe. Vì vậy công cụ phải xử lý hai nhánh: Intel ≤ 26 và Apple Silicon 11–27. Một phát hiện quan trọng: giá trị "mặc định" `kern.maxfiles 200000` trong brief KHÔNG phải mặc định, mà do một LaunchDaemon người dùng tự cài đặt.

### Cited Findings
- macOS Golden Gate (bản 27) được công bố ngày 8/6/2026 và phát hành ngày 14/9/2026. Đây là bản macOS đầu tiên chỉ chạy trên Apple Silicon, và là bản cuối có Rosetta 2 đầy đủ — [Wikipedia: macOS Golden Gate](https://en.wikipedia.org/wiki/MacOS_Golden_Gate)
- "macOS 26 (Tahoe) was the last release with full Intel Mac support. macOS 27 (Golden Gate) is Apple Silicon only." Intel còn nhận cập nhật bảo mật khoảng 3 năm, tới khoảng mùa thu 2028 — [Fleet: WWDC 2026 for IT admins](https://fleetdm.com/guides/wwdc-2026-what-it-admins-need-to-know)
- macOS 27.2 phát hành ngày 26/10/2026. Apple không phát hành macOS 27.1. Dòng thời gian của MacRumors có tin ngày 2/10/2026 "Apple Announces 'Full Disk Access' Changes on macOS Due to AI Agents" — [MacRumors roundup macOS 27](https://www.macrumors.com/roundup/macos-27); [Macworld macOS 27](https://www.macworld.com/article/3139330/macos-27-mac-features-siri-apple-intelligence-release-date-compatibility.html)
- macOS 27 có thanh trượt Liquid Glass "from ultraclear to fully tinted" trong System Settings > Appearance — [Apple: macOS 27](https://www.apple.com/os/macos)
- Đã kiểm tra trên M2 Pro: `/Library/LaunchDaemons/limit.maxfiles.plist` (tạo ngày 28/9) chạy `launchctl limit maxfiles 65536 200000` khi boot (RunAtLoad). Máy đã chạy 13 ngày kể từ lần boot ngày 14/11/2026, và `sysctl` vẫn báo `kern.maxfiles: 200000`, `kern.maxfilesperproc: 65536`, `launchctl limit maxfiles` = `65536 200000`. Vì vậy hai giá trị này đến từ daemon, không phải mặc định của kernel. Không có `/etc/sysctl.conf`, không có `boot-args`.
- Đã kiểm tra trong legacy code: `legacy/modules/system_optimizations.sh` và `performance_tweaks.sh` chạy các lệnh không kiểm tra lỗi từng lệnh. Theo brief, `check_status()` luôn báo thành công. Kết hợp với các lệnh chắc chắn lỗi bên dưới (`nmbclusters` chỉ đọc, `pmset sms` không được hỗ trợ, `rm sleepimage`…), người dùng sẽ nhận thông báo thành công sai.

### Inferences
- Thiết kế mới nên phát hiện `uname -m` (arm64/x86_64), sự có mặt của chip T2 (`system_profiler SPiBridgeDataType`) và `sw_vers -productVersion`. Mỗi tính năng có cờ "supported/not supported" và hiển thị lý do khi bỏ qua (giống Mole với SKIPPED + reason).
- Khi đọc "giá trị mặc định" để làm mốc revert, cần nhận diện các thay đổi có sẵn (LaunchDaemon `limit.*`, `/etc/sysctl.conf`). Không nên lưu giá trị hiện tại như thể đó là mặc định.

### Gaps
- Nội dung cụ thể của thay đổi Full Disk Access trong macOS 27 (2/10/2026) chưa được đọc. Thay đổi này có thể ảnh hưởng tới `defaults write com.apple.universalaccess` (mục 6). UNKNOWN.

## 1. sysctl: kern.ipc.somaxconn / nmbclusters / maxvnodes / maxproc / maxfiles / maxfilesperproc

### Takeaway
Bộ giá trị legacy không còn tác dụng như ý định. `kern.ipc.nmbclusters` chỉ đọc (CTLFLAG_RD), nên `sysctl -w` luôn thất bại. `maxproc=2048` HẠ giới hạn so với mặc định trên hầu hết máy (8000 trên M2 Pro 32 GB; 4176 trên Intel 16 GB). Trên Apple Silicon 8 GB, giá trị này còn vượt `hard_maxproc` (2000) nên bị EINVAL. `maxfiles=200000` thấp hơn mặc định tính theo công thức trên Apple Silicon ≥ 32 GB. Mọi `sysctl -w` mất hiệu lực khi reboot. Với máy desktop thông thường, không có bằng chứng về lợi ích đo được. Verdict: DROP khỏi gói "tối ưu"; nếu cần, chỉ giữ một tùy chọn dành cho developer "nâng giới hạn file đang mở" với giá trị tính theo máy.

### Cited Findings
- `kern.ipc.nmbclusters` được khai báo `SYSCTL_INT(_kern_ipc, KIPC_NMBCLUSTERS, nmbclusters, CTLFLAG_RD | CTLFLAG_LOCKED, ...)`, tức chỉ đọc. Giá trị chỉ đặt được lúc boot qua boot-arg `ncl` / `mbuf_pool` hoặc tự tính bằng `mbuf_default_ncl(mem_actual)`, giới hạn trên 2 GB pool trên 64-bit — [xnu bsd/kern/uipc_socket2.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/uipc_socket2.c); [xnu bsd/dev/unix_startup.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/dev/unix_startup.c)
- `kern.ipc.somaxconn` là `CTLFLAG_RW`, mặc định `SOMAXCONN`. Kernel chỉ dùng giá trị này để giới hạn backlog của `listen()` (`if (backlog <= 0 || backlog > somaxconn) backlog = somaxconn;`) — [xnu bsd/kern/uipc_socket.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/uipc_socket.c). Đã kiểm tra trên M2 Pro: `kern.ipc.somaxconn: 128`.
- `kern.maxfiles` (`SYSCTL_INT … CTLFLAG_RW`), `kern.maxvnodes` (`SYSCTL_PROC … CTLFLAG_RW`, khi đổi sẽ gọi `resize_namecache`) và `kern.maxproc` (`CTLFLAG_RW`) đều ghi được lúc chạy. `sysctl_maxproc` chỉ chấp nhận `0 < new_value <= hard_maxproc`, ngoài khoảng này trả về `EINVAL` — [xnu bsd/kern/kern_sysctl.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_sysctl.c)
- Giá trị gốc: trên arm64, `NPROC 1000`, `NPROC_PER_UID 950`, `hard_maxproc = NPROC` ("for ARM the number of processes is limited by the ASID space"). Trên x86_64, `NPROC (20 + 32*32)` = 1044, `hard_maxproc = HNPROC 2500`. Trên LP64, `maxfiles = 3 * OPEN_MAX` — [xnu bsd/conf/param.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/conf/param.c)
- Hệ số scale theo RAM: RAM 3–8 GB → `scale = 2`; RAM ≥ 8 GB → `scale = MIN(16, RAM/4GB)`; chế độ serverperfmode dùng công thức khác — [xnu osfmk/kern/startup.c](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/kern/startup.c). Sau đó `bsd_scale_setup`: `maxproc *= scale`, `maxprocperuid = maxproc*2/3`. Nếu `scale > 2` thì thêm `maxfiles *= scale`, `maxfilesperproc = maxfiles/2`. Nếu `maxproc > hard_maxproc` thì `hard_maxproc = maxproc` — [xnu bsd/dev/unix_startup.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/dev/unix_startup.c)
- `maxvnodes` mặc định = `RAM/64KB + 1024`, giới hạn ở `CONFIG_VNODES` = 263168 ("clipping the max based on 16G"). Có thể ghi đè qua device tree `kern.maxvnodes` — [xnu bsd/dev/unix_startup.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/dev/unix_startup.c). Đã kiểm tra trên M2 Pro 32 GB: `kern.maxvnodes: 263168`, `kern.num_vnodes: 263168`.
- Đã kiểm tra trên M2 Pro 32 GB: `kern.maxproc: 8000`, `kern.maxprocperuid: 5333`. Hai số này khớp đúng công thức 1000 × scale 8 và 8000×2/3.
- Mặc định đo được trên máy khác: `kern.maxfiles 122880`, `kern.maxfilesperproc 61440` sau khi reboot khôi phục mặc định. Issue này cũng ghi lại việc `launchctl limit maxfiles` đặt giá trị quá lớn đã làm hỏng hệ thống — [oven-sh/bun #37337](https://github.com/oven-sh/bun/issues/37337). 122880 = 30720 × 4, khớp công thức arm64 với 16 GB.
- Một máy Intel năm 2019 (16 GB theo suy luận từ số liệu) cho `kern.maxvnodes: 263168 kern.maxproc: 4176 kern.maxfiles: 49152 kern.maxfilesperproc: 24576 kern.maxprocperuid: 2784`. Với `serverperfmode=1`: `maxvnodes 300000, maxproc 5000, maxfiles 300000, maxfilesperproc 150000` — [Elisabeth Irgens notes](https://elisabethirgens.github.io/notes/2019/12/ulimit-and-limit)
- `sudo sysctl -w kern.maxfiles=…` sẽ về lại mặc định sau reboot. LaunchDaemon là "the preferred way" để giữ giá trị qua reboot; cách cũ dùng `/etc/sysctl.conf` — [University of Utah Marriott Library](https://apple.lib.utah.edu/open-file-limits-on-os-x-what-they-are-why-increase-them-and-how-to-increase-them). `/etc/sysctl.conf` từng không có tác dụng do lỗi định dạng (dấu cách thừa) — [Ask Different 168495](https://apple.stackexchange.com/questions/168495/why-wont-kern-maxfiles-setting-in-etc-sysctl-conf-stick)
- `/etc/launchd.conf` không còn được hỗ trợ — [Elisabeth Irgens notes](https://elisabethirgens.github.io/notes/2019/12/ulimit-and-limit)
- Mole (tw93), một công cụ được đánh giá cao, không có tác vụ sysctl nào trong `mo optimize`. Danh sách tác vụ chỉ gồm bảo trì như Spotlight, DNS, database. Mole còn ghi rõ "Removed: opt_swap_cleanup - Direct virtual memory operations pose system crash risk" — [Mole lib/optimize/tasks.sh](https://github.com/tw93/Mole/blob/main/lib/optimize/tasks.sh); [Mole catalog.sh](https://github.com/tw93/Mole/blob/main/lib/optimize/catalog.sh)

### Inferences
- Bảng mặc định suy ra từ công thức XNU. Các ô ghi (*) đã khớp với số đo thực tế:

  | Máy | maxproc | maxfiles | maxfilesperproc | maxvnodes | somaxconn |
  |---|---|---|---|---|---|
  | AS 8 GB (scale 2) | 2000 (= hard_maxproc) | 30720? | ? | 132096 | 128 |
  | AS 16 GB (scale 4) | 4000 | 122880 (*) | 61440 (*) | 263168 | 128 |
  | AS 32 GB (scale 8) | 8000 (*) | 245760 | 122880 | 263168 (*) | 128 (*) |
  | Intel 16 GB (scale 4) | 4176 (*) | 49152 (*) | 24576 (*) | 263168 (*) | 128 |

  Theo bảng này, giá trị maxfiles gốc trên Intel có vẻ là 12288 (49152/4), không phải 3×OPEN_MAX. Cơ chế cụ thể là UNKNOWN.
- So sánh với giá trị legacy:
  - `maxproc=2048`: hạ giới hạn trên AS ≥ 16 GB và Intel ≥ 8 GB. Trên AS 8 GB thì bị EINVAL vì vượt hard_maxproc 2000.
  - `maxfiles=200000`: hạ giới hạn trên AS ≥ 32 GB (245760 → 200000). Đúng là LaunchDaemon hiện có trên M2 Pro của tác giả đang HẠ giới hạn này.
  - `maxfilesperproc=100000`: hạ giới hạn trên AS 32 GB (122880).
  - `maxvnodes=750000`: tăng gần 3 lần, tốn thêm bộ nhớ kernel cho vnode và namecache.
  - `nmbclusters`: luôn lỗi vì chỉ đọc.
  - `somaxconn=2048`: chỉ có ích với server có hàng đợi kết nối dài.
- Lợi ích: không có bằng chứng về lợi ích đo được cho người dùng desktop. Các giới hạn này chỉ chạm tới khi chạy workload đặc thù như watcher của Node/bun, build lớn, hoặc server nhận nhiều kết nối. Rủi ro: hạ giới hạn có thể gây lỗi "too many open files" hoặc "fork: Resource temporarily unavailable". Đặt giới hạn quá cao qua launchctl từng gây sự cố (bun #37337).
- Persistence: `sysctl -w` mất khi reboot. Chỉ LaunchDaemon (hoặc `/etc/sysctl.conf`, tình trạng trên macOS hiện đại chưa rõ) mới giữ được. Revert: reboot (nếu chỉ dùng `sysctl -w`), hoặc gỡ LaunchDaemon rồi reboot.
- Verdict: DROP toàn bộ bộ "System performance / Memory management sysctl". Nếu giữ, chỉ giữ một tính năng REWORK riêng "Developer: raise open-file limits" với các OPTIONS:
  - (a) Xem giới hạn hiện tại và mặc định suy ra theo RAM/chip (chỉ đọc).
  - (b) Đặt tạm thời tới lần reboot: `maxfiles`/`maxfilesperproc` = max(mặc định hiện tại, giá trị người dùng chọn). Không bao giờ hạ thấp hơn mặc định.
  - (c) Đặt vĩnh viễn bằng LaunchDaemon có nhãn riêng của công cụ, kèm lệnh gỡ.
  - (d) Gỡ cấu hình vĩnh viễn và trở về mặc định kernel. Tùy chọn này nên phát hiện cả các `limit.maxfiles.plist` có sẵn từ trước.
- Không bao giờ ghi `nmbclusters`. Chỉ ghi `maxproc` khi giá trị cao hơn hiện tại và ≤ hard_maxproc (thực tế không thể nâng trên arm64 vì hard_maxproc = maxproc).

### Gaps
- Mặc định `maxfiles`/`maxfilesperproc` của AS 8 GB và Intel 8 GB chưa có số đo thực tế.
- `/etc/sysctl.conf` có còn được launchd đọc trên macOS 13–27 hay không: không tìm được nguồn chính thức. UNKNOWN.
- Nhánh `main` của XNU tương ứng với bản macOS nào: UNKNOWN. Công thức đã được xác nhận trên 13.2 qua số đo maxproc 8000.
- Không tìm được benchmark nào cho thấy nâng các sysctl này làm Mac desktop nhanh hơn.

## 2. sudo purge

### Takeaway
`purge` chỉ xả disk cache (file đã cache trong RAM). Lệnh không động tới bộ nhớ ẩn danh mà ứng dụng đã cấp phát, và cache sẽ đầy lại khi dùng máy. Trên cả Intel lẫn Apple Silicon, lệnh chỉ có ích để đo hiệu năng ở trạng thái "cold cache", không phải để tăng tốc. Verdict: DROP khỏi tối ưu. Nếu giữ thì chỉ là thao tác thủ công có giải thích, hoặc chạy có điều kiện khi memory pressure cao (giống Mole).

### Cited Findings
- Man page (đã kiểm tra trên M2 Pro): "purge – force disk cache to be purged (flushed and emptied)… can be used to approximate initial boot conditions with a cold disk buffer cache for performance analysis. It does not affect anonymous memory that has been allocated through malloc, vm_allocate, etc."
- Bài viết của một nhà bán công cụ dọn bộ nhớ (có xung đột lợi ích): lệnh hoạt động giống nhau trên Intel và Apple Silicon. Nó làm "Cached Files" trong Activity Monitor giảm, nhưng "the cache refills within minutes of normal use", và macOS vốn tự trả cache khi ứng dụng cần — [Shiny: Does sudo purge work on Apple Silicon](https://www.theodorehq.com/shiny/blog/does-sudo-purge-work-apple-silicon)
- Ứng dụng Mole Mac bỏ qua tác vụ "memory purge while memory pressure is healthy" và hiển thị lý do bỏ qua — [Mole docs](https://mole.fit/docs). Trong mã CLI `lib/optimize/tasks.sh` hiện tại không có lệnh `purge` nào — [Mole tasks.sh](https://github.com/tw93/Mole/blob/main/lib/optimize/tasks.sh)
- Parallels khuyến nghị: Cached Files cao là bình thường, chỉ cần lo khi memory pressure không còn xanh. macOS tự nén và swap — [Parallels blog](https://www.parallels.com/blogs/free-memory)

### Inferences
- Trên macOS hiện đại có memory compression, "giải phóng RAM" bằng purge khiến lần mở file tiếp theo phải đọc lại từ SSD, tức hơi chậm hơn. Không có lợi ích đo được. Legacy còn gọi `purge` hai lần cộng `sync`, vô ích lặp lại.
- Không cần persistence hay revert, vì cache tự đầy lại.
- Verdict: DROP khỏi "Optimize". Nếu muốn, REWORK thành mục "Advanced/Diagnostics → Drop file cache (for benchmarking)". OPTIONS:
  - (a) Chỉ hiển thị memory pressure (`memory_pressure`, `vm_stat`).
  - (b) Chạy purge với cảnh báo rằng lệnh không tăng tốc máy.
  - Hoặc chạy tự động chỉ khi pressure ở mức warn/critical (theo cách Mole).

### Gaps
- Không tìm được benchmark độc lập từ Apple hoặc Eclectic Light về purge trên Apple Silicon. Các trang tìm kiếm của eclecticlight.co không truy cập được qua fetch.

## 3. sudo pmset -a sms 0 (Sudden Motion Sensor)

### Takeaway
SMS là cơ chế đỗ đầu đọc của ổ HDD trên laptop Apple, có từ PowerBook 2005 tới máy HDD cuối cùng năm 2012. Mac Intel T2 (2018+) và Apple Silicon không có HDD và không có thiết lập này. Verdict: DROP. Trên phần cứng hiện đại, lệnh hoặc lỗi, hoặc không có tác dụng.

### Cited Findings
- SMS là "active hard-drive protection used in Apple's notebook computers". Xuất hiện từ PowerBook refresh 2005 và "retired" khi MacBook chuyển sang SSD. MacBook cuối cùng có HDD ra mắt năm 2012 (Wikipedia gắn nhãn citation needed cho ý này). SSD không cần SMS — [Wikipedia: Sudden Motion Sensor](https://en.wikipedia.org/wiki/Sudden_Motion_Sensor)
- Ví dụ một MacBook Pro 13" Mid 2012 chạy 10.9.2 có `sms 1` trong `pmset -g` — [Ask Different 126669](https://apple.stackexchange.com/questions/126669/how-to-add-hibernate-mode-to-macbook-pro)
- Đã kiểm tra trên M2 Pro: man page `pmset` vẫn liệt kê "sms - use Sudden Motion Sensor to park disk heads…", nhưng `pmset -g cap` và `pmset -g` không có `sms`.

### Inferences
- (a) Intel không T2: chỉ có ý nghĩa trên laptop còn HDD (≤ 2012), hoặc máy gắn HDD sau. Tắt SMS làm mất bảo vệ HDD khi rơi; chỉ hợp lý khi máy đã thay SSD. (b) Intel T2 và (c) Apple Silicon: không áp dụng. `pmset` có thể báo lỗi hoặc bỏ qua (UNKNOWN chính xác là gì vì không chạy lệnh ghi).
- Verdict: DROP. Nếu vẫn hỗ trợ máy cũ, chỉ hiển thị khi `pmset -g cap` có `sms`.

### Gaps
- Thông báo chính xác của `pmset -a sms 0` trên máy không hỗ trợ: chưa kiểm tra vì đây là lệnh ghi.

## 4. SSD: trimforce enable; pmset hibernatemode 0 + rm /var/vm/sleepimage

### Takeaway
`trimforce` chỉ dành cho SSD bên thứ ba gắn qua AHCI (SATA). SSD Apple, gồm SSD trong máy Intel T2 và Apple Silicon, đã có TRIM sẵn. Verdict cho legacy: DROP lệnh mặc định, chỉ giữ dạng có điều kiện cho Intel gắn SSD SATA bên thứ ba. `hibernatemode 0` + xóa sleepimage đánh đổi an toàn dữ liệu (mất trạng thái khi hết pin trong lúc ngủ) để lấy vài GB ổ đĩa. Trên M2 Pro 32 GB, sleepimage chỉ 1 GB. Verdict: REWORK thành lựa chọn chế độ ngủ có giải thích, không gắn nhãn "SSD optimization".

### Cited Findings
- Man page `trimforce` (đã kiểm tra trên M2 Pro): "enables sending TRIM commands to third-party drives attached to an AHCI controller. By default, TRIM commands are not sent to third-party drives. Use extreme caution… some drives may not correctly handle the commands." Cần reboot cho cả enable/disable. Xuất hiện từ OS X 10.10.4.
- Lịch sử: TRIM gốc chỉ cho SSD OEM của Apple từ 10.6.8. Yosemite yêu cầu ký kext, làm hỏng Trim Enabler. 10.10.4 thêm `trimforce` — [Ask Different 46659](https://apple.stackexchange.com/questions/46659/is-it-possible-to-enable-trim-for-an-external-ssd)
- Eclectic Light (2023): `trimforce` có thể áp dụng cho SSD ngoài, nhưng "in some situations this might actually impair performance" và "might not have any effect on SSDs which macOS considers don't support trim". Cách kiểm tra là xem log APFS `spaceman` trim — [Eclectic Light: How to check whether an SSD gets trimmed](https://eclecticlight.co/2023/04/06/how-to-check-whether-an-ssd-gets-trimmed)
- OWC cảnh báo trimforce khiến SSD bên thứ ba hiển thị như ổ "external" — [OWC Rocket Yard](https://eshop.macsales.com/blog/31619-how-to-execute-trimforce-command-with-your-owc-ssd)
- Đã kiểm tra trên M2 Pro: `system_profiler SPNVMeDataType` cho thấy SSD trong máy có "TRIM Support: Yes" mà không cần trimforce.
- Man page `pmset` (đã kiểm tra trên M2 Pro):
  - hibernatemode nhận 0, 3, 25.
  - "0 by default on desktops… the system will lose context on power loss".
  - "3 by default on portables… store a copy of memory to persistent storage… wake from memory, unless a power loss forces it to restore from hibernate image".
  - 25 = hibernate thật, chậm hơn nhưng tốn ít pin hơn.
  - "To disable hibernation images completely, ensure hibernatemode standby and autopoweroff are all set to 0."
  - Có `destroyfvkeyonstandby`.
- Đã kiểm tra trên M2 Pro (laptop Apple Silicon): `hibernatemode 3`, `standby 1`, `hibernatefile /var/vm/sleepimage`. `pmset -g cap` không có `autopoweroff`. `/var/vm/sleepimage` có kích thước 1,073,741,824 byte (1 GB) với 32 GB RAM, thời gian sửa đổi ngày 8/10.
- Bộ dotfiles phổ biến của mathiasbynens vẫn có `pmset -a hibernatemode 0`, `rm /private/var/vm/sleepimage`, rồi `touch` và `chflags uchg` sleepimage "to save disk space" (để macOS không tạo lại) — [mathiasbynens/dotfiles .macos](https://github.com/mathiasbynens/dotfiles/blob/main/.macos)
- Eclectic Light (2016–2017): `hibernatemode` 0 cho desktop, 3 cho laptop, 25 là hibernate đầy đủ. Khuyên không đổi `hibernatefile`. Hibernation kết hợp `DestroyFVKeyOnStandby` có thể bảo vệ FileVault — [Eclectic Light: Power Management in OS X](https://eclecticlight.co/2016/06/10/power-management-in-os-x); [Eclectic Light: Using hibernation to secure a Mac with FileVault](https://eclecticlight.co/2017/01/19/using-hibernation-to-secure-a-mac-with-filevault)

### Inferences
- trimforce:
  - (a) Intel không T2 có SSD SATA bên thứ ba (ví dụ MacBook Pro 2012 thay SSD): đây là trường hợp duy nhất có lợi ích thật.
  - (b) Intel T2: SSD trong máy là Apple. TRIM chỉ có ý nghĩa với SSD SATA ngoài.
  - (c) Apple Silicon: SSD trong máy đã TRIM. Không tìm được bằng chứng trimforce tác động tới ổ NVMe/Thunderbolt hay USB.
  - Persistence: giữ qua reboot. Revert: `sudo trimforce disable` rồi reboot.
  - Trong legacy, lệnh còn hỏi xác nhận tương tác (y/N) và tự reboot, nên không phù hợp chạy trong batch.
- hibernatemode 0:
  - Lợi ích: vào ngủ nhanh hơn một chút và tiết kiệm dung lượng sleepimage. Trên Intel cũ, sleepimage có thể lớn cỡ RAM (chưa kiểm chứng trong lần nghiên cứu này). Trên AS chỉ thấy 1 GB.
  - Rủi ro: laptop hết pin khi đang ngủ sẽ mất toàn bộ trạng thái chưa lưu.
  - Trên AS và các máy có `standby`, muốn tắt image hoàn toàn còn phải đặt `standby 0`.
  - Persistence: pmset giữ qua reboot. Revert: `sudo pmset -a hibernatemode 3` (laptop) hoặc 0 (desktop), `standby 1`.
  - `rm sleepimage` khi vẫn ở mode 3 gần như vô ích vì file sẽ được tạo lại (suy ra từ việc dotfiles phải dùng `chflags uchg`). Với mode 0 thì xóa được an toàn.
- Verdict: tách khỏi "SSD optimization".
  - "TRIM for third-party SSD": chỉ hiện trên Intel khi phát hiện ổ SATA/AHCI có "TRIM Support: No". OPTIONS: Check TRIM status (chỉ đọc); Enable (cảnh báo + reboot); Disable.
  - "Sleep mode" (REWORK, chỉ cho người dùng hiểu đánh đổi). OPTIONS:
    - (a) Xem cấu hình hiện tại (chỉ đọc).
    - (b) Mặc định Apple (laptop: 3 + standby 1; desktop: 0).
    - (c) Sleep only, không image (0 + standby 0, xóa sleepimage), kèm cảnh báo mất dữ liệu khi hết pin.
    - (d) Hibernate thật (25) để tiết kiệm pin hoặc tăng bảo mật FileVault, có thể kèm `destroyfvkeyonstandby 1`.
  - Không bao giờ dùng `chflags uchg`.

### Gaps
- Trên Apple Silicon, sleepimage có tăng theo RAM hay luôn ~1 GB không? macOS có tạo lại file sau khi xóa ở mode 3 không? Chưa tìm được tài liệu Apple hay Eclectic Light về cơ chế hibernate riêng của AS. UNKNOWN.
- Apple Silicon có thực sự tôn trọng `hibernatemode 25` hay không: không tìm được nguồn đáng tin.
- Kích thước sleepimage trên Intel: không fetch được nguồn sơ cấp.

## 5. Spotlight: sudo mdutil -a -i off

### Takeaway
Tắt index trên mọi volume làm hỏng Spotlight, tìm kiếm của Finder và Mail, và Apps launcher (từ macOS 26, Launchpad đã được thay bằng Apps nằm trong Spotlight). Đổi lại chỉ tiết kiệm CPU/IO trong thời gian ngắn sau khi index xong. Verdict: DROP lệnh tắt toàn bộ. REWORK thành các tùy chọn: xem trạng thái, loại trừ thư mục qua Search Privacy, rebuild index khi có lỗi, và chỉ tắt cho từng volume ngoài.

### Cited Findings
- Man page `mdutil` (đã kiểm tra trên M2 Pro):
  - `-i on|off` đặt trạng thái index cho volume.
  - `-d` tắt tìm kiếm Spotlight trên volume.
  - `-E` xóa store để rebuild.
  - `-s` xem trạng thái.
  - `-a` áp dụng cho mọi volume.
  - `-X` xóa thư mục index nhưng "does not disable indexing".
- Cách được Apple hỗ trợ: System Settings > Spotlight > Search Privacy để loại trừ thư mục hoặc ổ. Volume Time Machine bị loại trừ vẫn được index ở mức cần thiết — [Apple Support: Prevent Spotlight searches in specific folders or disks](https://support.apple.com/guide/mac-help/prevent-spotlight-searches-in-files-mchl1bb43b84/mac)
- Mole chỉ đọc `mdutil -s /`. Nếu thấy "Indexing disabled" thì bỏ qua. Mole chỉ rebuild `sudo mdutil -E /` khi kiểm tra thấy tìm kiếm chậm (ngưỡng mặc định 3 giây), máy đang cắm AC và có quyền admin, kèm cảnh báo "may take 1-2 hours". Mole cũng dọn các rule Spotlight mồ côi trong `com.apple.Spotlight` (đúng chữ hoa/thường) — [Mole tasks.sh](https://github.com/tw93/Mole/blob/main/lib/optimize/tasks.sh)
- mathiasbynens dùng `sudo mdutil -i on /` và `-E /`. Gợi ý `mdutil -i off "/Volumes/foo"` cho từng volume — [mathiasbynens/dotfiles .macos](https://github.com/mathiasbynens/dotfiles/blob/main/.macos)
- Từ macOS 26 Tahoe, Launchpad bị thay bằng "Apps, a view inside Spotlight". macOS 27 vẫn giữ Apps — [Launchie blog](https://www.launchie.app/blog/what-is-launchpad-on-mac); [OWC Rocket Yard](https://eshop.macsales.com/blog/97761-missing-launchpad-after-upgrading-to-macos-tahoe-heres-how-to-get-it-back)

### Inferences
- Lệnh hoạt động giống nhau trên Intel và AS. Không có khác biệt theo chip ngoài tốc độ index.
- Lợi ích của việc tắt chỉ có khi `mds`/`mdworker` index liên tục (thường do thư mục build hoặc `node_modules` lớn). Loại trừ đúng thư mục đó thường tốt hơn.
- Rủi ro khi tắt toàn bộ: mất tìm kiếm Spotlight và Finder, Mail search, và từ macOS 26 có khả năng cả Apps launcher. Tác động lên Apps là INFERENCE, chưa kiểm chứng.
- Persistence: giữ qua reboot. Revert: `sudo mdutil -a -i on`, có thể kèm `-E`.
- OPTIONS đề xuất:
  - (a) Status: `mdutil -s -a` (chỉ đọc).
  - (b) Hướng dẫn hoặc mở Search Privacy (`open "x-apple.systempreferences:com.apple.Spotlight-Settings.extension"`, URL scheme chưa kiểm chứng trên 26/27).
  - (c) Rebuild index cho `/` (chỉ khi cắm AC, có cảnh báo thời gian).
  - (d) Tắt hoặc bật index cho volume ngoài được chọn.
  - (e) "Tắt toàn bộ" chỉ để trong Advanced, kèm cảnh báo mạnh.

### Gaps
- Chưa có nguồn chính thức về việc tắt index ảnh hưởng thế nào tới Apps launcher (macOS 26/27) và Siri/Apple Intelligence search trên macOS 27.
- Thay đổi hành vi của `mdutil` trên 26/27 (ví dụ cần Full Disk Access): UNKNOWN.

## 6. Animation: NSAutomaticWindowAnimationsEnabled, NSWindowResizeTime, launchanim, Reduce Motion, Reduce Transparency, Liquid Glass

### Takeaway
Các khóa `defaults` vẫn ghi được, nhưng chỉ ảnh hưởng tới một số animation của app Cocoa và Dock. Lợi ích chủ yếu là "cảm giác nhanh hơn", không phải hiệu năng thật. Reduce Motion / Reduce Transparency là cách được Apple hỗ trợ, nhưng ghi bằng `defaults write com.apple.universalaccess` cần Terminal có Full Disk Access và có thể thất bại với exit 1. Trên macOS 26.1+ / 27 có thêm thiết lập Liquid Glass trong Appearance. Verdict: REWORK thành nhóm "Giao diện / giảm hiệu ứng" có từng option và revert bằng `defaults delete`.

### Cited Findings
- `NSWindowResizeTime -float 0.001` được mathiasbynens mô tả là "Increase window resize speed for Cocoa applications". `launchanim -bool false` là "Don't animate opening applications from the Dock". `reduceTransparency` là "Disable transparency in the menu bar and elsewhere" — [mathiasbynens/dotfiles .macos](https://github.com/mathiasbynens/dotfiles/blob/main/.macos)
- `defaults write com.apple.universalaccess reduceTransparency -bool true` tương đương Accessibility > Display > Reduce Transparency — [ss64 defaults](https://ss64.com/mac/syntax-defaults.html)
- "Could not write domain com.apple.universalaccess" xảy ra từ Catalina/Monterey. Cách khắc phục là cấp Full Disk Access cho ứng dụng terminal — [mathiasbynens/dotfiles #1027](https://github.com/mathiasbynens/dotfiles/issues/1027); [nix-darwin #1049](https://github.com/nix-darwin/nix-darwin/issues/1049)
- Trong nix-darwin #1049: năm 2026 có người báo FDA "doesn't work after macos tahoe", phải gỡ rồi thêm lại terminal vào FDA. Trên macOS 26.6, `defaults write com.apple.universalaccess …` "exits 1 on refusal" và làm hỏng script chạy với `set -e` — [nix-darwin #1049](https://github.com/nix-darwin/nix-darwin/issues/1049)
- Hexnode (MDM) đặt `reduceMotion 1` và `reduceTransparency 1` bằng `su -l user -c "defaults write …/com.apple.universalaccess.plist …"` — [Hexnode](https://www.hexnode.com/mobile-device-management/help/script-to-reduce-motion-and-transparency-on-macos-devices)
- Đã kiểm tra trên M2 Pro (13.2): `defaults read com.apple.universalaccess reduceMotion` và `reduceTransparency` báo "does not exist" (đọc được domain, key chưa đặt). Quyền ghi chưa được kiểm tra.
- macOS 26.1: System Settings > Appearance > Liquid Glass có hai lựa chọn Clear / Tinted — [Ask Different 481534](https://apple.stackexchange.com/questions/481534/is-there-any-way-to-disable-or-minimize-the-impact-of-the-liquid-glass-ui-feat); [PCMag](https://www.pcmag.com/how-to/not-fan-of-liquid-glass-youll-love-new-ios-27-slider-apple-event)
- macOS 27: thanh trượt Liquid Glass trong System Settings > Appearance, đi từ "ultraclear" tới "fully tinted" — [Apple: macOS 27](https://www.apple.com/os/macos); [OS X Daily 13/11/2026](https://osxdaily.com/2026/11/13/how-adjust-liquid-glass-mac)
- Một blog dịch vụ IT (nguồn đơn lẻ) cho biết: bật Reduce Transparency sẽ tắt hẳn Liquid Glass. Chạm vào thanh trượt Liquid Glass sẽ tắt Reduce Transparency. Tùy chọn "Show menu bar background" nằm trong System Settings > Menu Bar — [ITWorx](https://www.itworxonline.com/retail/tone-down-liquid-glass-with-macos-27s-new-appearance-slider). Trên 26.1, lựa chọn Liquid Glass bị làm xám nếu bật Reduce Transparency hoặc Increase Contrast — [YouTube how-to](https://www.youtube.com/watch?v=Doz99w5_L9A)

### Inferences
- Không có khác biệt theo chip. Cả Intel và AS đều dùng cùng khóa. Trên GPU yếu (Intel iGPU cũ), Reduce Transparency có thể giúp giao diện mượt hơn, nhưng chưa có benchmark.
- `NSAutomaticWindowAnimationsEnabled` chỉ ảnh hưởng tới animation mở cửa sổ của app AppKit. Phạm vi và hiệu lực trên 26/27 chưa được nguồn sơ cấp xác nhận.
- Persistence: các khóa `defaults` giữ qua reboot. App cần khởi động lại; Dock cần `killall Dock`. Revert bằng `defaults delete <domain> <key>`.
- Với `universalaccess`: phát hiện lỗi ghi (exit code ≠ 0) và hướng dẫn cấp FDA hoặc mở System Settings > Accessibility > Display. Không được báo thành công giả.
- OPTIONS:
  - (a) Reduce Motion (bật/tắt; ghi qua defaults nếu có FDA, nếu không thì mở pane).
  - (b) Reduce Transparency.
  - (c) Tắt animation mở cửa sổ (`NSAutomaticWindowAnimationsEnabled`).
  - (d) Tăng tốc resize/sheet (`NSWindowResizeTime 0.001`).
  - (e) Tắt animation mở app từ Dock (`launchanim`).
  - (f) macOS ≥ 26.1: mở Appearance để chỉnh Liquid Glass (chưa tìm được khóa `defaults` tương ứng).
  - (g) Khôi phục mặc định (delete các key).

### Gaps
- Khóa `defaults` của lựa chọn Liquid Glass (Clear/Tinted, thanh trượt 27): không tìm được. UNKNOWN.
- Thay đổi FDA trong macOS 27 (2/10/2026) có làm việc ghi `universalaccess` khó hơn không: UNKNOWN.
- Không có nguồn kiểm chứng việc `NSAutomaticWindowAnimationsEnabled` và `NSWindowResizeTime` còn được AppKit trên macOS 26/27 tôn trọng.

## 7. Dock: expose-animation-duration, springboard-*, autohide-delay, autohide-time-modifier, mineffect, killall Dock

### Takeaway
Các khóa autohide và mineffect còn được ghi nhận hoạt động tới Sequoia (15). `springboard-show-duration` và `springboard-hide-duration` là khóa của Launchpad, mà Launchpad đã bị gỡ từ macOS 26 Tahoe, nên các khóa này vô hiệu trên 26/27. Verdict: REWORK. Giữ autohide-delay, autohide-time-modifier, mineffect, expose-animation-duration và launchanim dưới dạng option riêng có revert. DROP springboard-* trên macOS ≥ 26.

### Cited Findings
- `autohide-delay` (float, mặc định 0.2; đặt 0 để Dock hiện ngay) yêu cầu bật `autohide`. Đã test trên Mojave → Sequoia. Revert: `defaults delete com.apple.dock "autohide-delay" && killall Dock` — [macos-defaults.com autohide-delay](https://macos-defaults.com/dock/autohide-delay.html)
- `autohide-time-modifier` (float, mặc định 0.5; đặt 0 để bỏ animation). Đã test Mojave → Sequoia — [macos-defaults.com autohide-time-modifier](https://macos-defaults.com/dock/autohide-time-modifier.html)
- `mineffect` nhận các giá trị `genie` (mặc định), `scale`, `suck` (ẩn). Đặt được trong UI "Minimize windows using". Đã test Mojave → Sequoia — [macos-defaults.com mineffect](https://macos-defaults.com/dock/mineffect.html)
- mathiasbynens dùng `expose-animation-duration -float 0.1` ("Speed up Mission Control animations"), `autohide-delay 0`, `autohide-time-modifier 0`. Bản `.macos` hiện tại không còn khóa `springboard-*` — [mathiasbynens/dotfiles .macos](https://github.com/mathiasbynens/dotfiles/blob/main/.macos)
- Launchpad bị gỡ ở macOS 26 Tahoe, thay bằng Apps trong Spotlight. Không có cách được hỗ trợ để khôi phục. Các mẹo FeatureFlags thời beta đã bị chặn — [AppGrid](https://appgridmac.com/launchpad-removed-macos-tahoe); [Launchie](https://www.launchie.app/blog/what-is-launchpad-on-mac); [OWC Rocket Yard](https://eshop.macsales.com/blog/97761-missing-launchpad-after-upgrading-to-macos-tahoe-heres-how-to-get-it-back)
- Trang `launchanim` và `expose-animation-duration` không tồn tại trên macos-defaults.com (HTTP 404 khi fetch) — [macos-defaults.com](https://macos-defaults.com)

### Inferences
- Không có khác biệt theo chip. Lợi ích là cảm nhận tốc độ khi thao tác, không phải hiệu năng hệ thống. Rủi ro thấp.
- `expose-animation-duration 0` có thể gây hình ảnh giật. Giá trị 0.1 an toàn hơn (theo kinh nghiệm cộng đồng, chưa kiểm chứng).
- Persistence: giữ qua reboot. Revert: `defaults delete com.apple.dock <key>; killall Dock`.
- Ghi chú: macos-defaults.com ghi mineffect "requires autohide", có lẽ là lỗi sao chép trên site (INFERENCE).
- OPTIONS:
  - (a) Dock hiện ngay khi autohide (delay 0).
  - (b) Bỏ hoặc rút ngắn animation ẩn/hiện (time-modifier 0 / 0.15).
  - (c) Minimize effect: scale/genie.
  - (d) Mission Control nhanh hơn (0.1).
  - (e) Tắt animation mở app.
  - (f) Chỉ trên macOS ≤ 15: Launchpad nhanh hơn (springboard-*).
  - (g) Khôi phục mặc định.
  - `killall Dock` chạy một lần ở cuối.

### Gaps
- Chưa có nguồn xác nhận autohide-*, mineffect và expose-animation-duration còn hoạt động trên macOS 26/27 (macos-defaults.com chỉ test tới Sequoia).

## 8. Dashboard (com.apple.dashboard mcx-disabled)

### Takeaway
Dashboard tắt mặc định từ OS X 10.10 Yosemite và bị gỡ hẳn ở macOS 10.15 Catalina. Trên mọi Mac chạy được macOS hiện đại (gồm Intel T2 và Apple Silicon), lệnh này không có tác dụng. Verdict: DROP.

### Cited Findings
- Dashboard chạy trên "Mac OS X 10.4 Tiger to macOS 10.14 Mojave". "From OS X 10.10 Yosemite onward, the Dashboard was disabled by default… Dashboard was removed in macOS 10.15 Catalina." Widget ngoài Notification Center quay lại ở macOS Sonoma — [Wikipedia: Dashboard (macOS)](https://en.wikipedia.org/wiki/Dashboard_(macOS))
- mathiasbynens vẫn giữ `defaults write com.apple.dashboard mcx-disabled -bool true` trong `.macos` (di sản) — [mathiasbynens/dotfiles .macos](https://github.com/mathiasbynens/dotfiles/blob/main/.macos)

### Inferences
- (a) Intel không T2 chạy ≤ 10.14: còn tác dụng. (b) Intel T2 và (c) Apple Silicon đều có macOS hỗ trợ tối thiểu 10.13/11 trở lên, nhưng nếu chạy ≥ 10.15 thì không có Dashboard. Apple Silicon luôn ≥ 11.
- Lệnh chỉ ghi một key vô hại và gọi `killall Dock` vô ích. Verdict: DROP. Có thể kèm tác vụ dọn key cũ (`defaults delete com.apple.dashboard`), không bắt buộc.

### Gaps
- Không có.
