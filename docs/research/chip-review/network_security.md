# Các lệnh "tối ưu" mạng và bảo mật trên macOS: Intel và Apple Silicon (đến macOS 26 Tahoe, 11/2026)

Phạm vi: các lệnh trong `legacy/modules/network_optimizations.sh` (`optimize_network_settings`, `flush_dns_cache`, `enable_firewall`), `legacy/modules/system_optimizations.sh` (`optimize_security`, dòng 53-62) và `legacy/modules/power_management.sh` (`check_mdm_status`, dòng 44+).

Quy ước: **FACT** có nguồn (URL, hoặc "Local" = chạy read-only trên máy tác giả: MacBook Pro Mac14,10, Apple M2 Pro, macOS 13.2 22D49, arm64). **INFERENCE** là suy luận. **UNKNOWN** là chưa kiểm chứng được.

Ghi chú về ánh xạ phiên bản XNU sang macOS (INFERENCE, theo quy ước đánh số công khai của Apple, không xác minh riêng từng tag): xnu-1504 ≈ 10.6, xnu-2050 ≈ 10.8, xnu-4570 ≈ 10.13, xnu-6153 ≈ 10.15, xnu-7195 ≈ 11, xnu-8019/8020 ≈ 12, xnu-8792 ≈ 13, xnu-10002 ≈ 14, xnu-11215 ≈ 15, xnu-12377 ≈ 26. Tag mới nhất trên GitHub là `xnu-12377.121.6` ([GitHub tags API](https://api.github.com/repos/apple-oss-distributions/xnu/tags)).

---

## 1. Các sysctl TCP/ICMP (`delayed_ack`, `mssdflt`, `blackhole`, `icmplim`, `path_mtu_discovery`, `tcp_keepalive`)

### Takeaway
Nên **bỏ** gói "tối ưu mạng" hiện tại. Hai OID (`icmplim`, `tcp_keepalive`) không còn tồn tại trên macOS 13 trở lên. `path_mtu_discovery=1` đã là mặc định. `delayed_ack=0`, `mssdflt=1440` và `blackhole=2` không có bằng chứng giúp người dùng phổ thông, lại có rủi ro. Code mạng này là code BSD chung trong XNU nên loại chip không ảnh hưởng. Nếu muốn giữ, chỉ nên có màn hình xem giá trị hiện tại so với mặc định, và một tùy chọn nâng cao `delayed_ack` cho người dùng SMB/NAS, kèm cảnh báo và nút trả về mặc định.

### Cited Findings
**Giá trị mặc định và OID hiện có (FACT)**
- Local (M2 Pro, 13.2): `delayed_ack: 3`, `mssdflt: 512`, `tcp.blackhole: 0`, `udp.blackhole: 0`, `path_mtu_discovery: 1`, `always_keepalive: 0`, `keepidle: 7200000`, `keepintvl: 75000`, `keepinit: 75000`. `sysctl net.inet.icmp.icmplim` và `net.inet.tcp.tcp_keepalive` đều báo `unknown oid`. — Local: `sysctl ...`
- Local: trong `sysctl -a`, nhánh `net.inet.icmp.*` chỉ còn `maskrepl, timestamp, suppress_icmp_port_unreach, bmcastecho, log_redirect, drop_redirect` (cùng `icmp6.errppslimit` cho IPv6). Không có OID nào kiểu `icmplim`. — Local: `sysctl -a | grep icmp`

**`delayed_ack`**
- XNU hiện tại khai báo `SYSCTL_SKMEM_TCP_INT(OID_AUTO, delayed_ack, ..., tcp_delack_enabled, 3, "Delay ACK to try and piggyback it onto a data packet")`, tức mặc định là 3. — [xnu main tcp_input.c (dòng ~162)](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/tcp_input.c)
- Mặc định 3 đã có từ xnu-1504 (`int tcp_delack_enabled = 3;`), giữ nguyên ở xnu-2050 và xnu-4570. — [xnu-1504.15.3 tcp_input.c](https://github.com/apple-oss-distributions/xnu/blob/xnu-1504.15.3/bsd/netinet/tcp_input.c), [xnu-2050.48.11](https://github.com/apple-oss-distributions/xnu/blob/xnu-2050.48.11/bsd/netinet/tcp_input.c), [xnu-4570.71.2](https://github.com/apple-oss-distributions/xnu/blob/xnu-4570.71.2/bsd/netinet/tcp_input.c)
- Ý nghĩa từng giá trị trong `tcp_cc_delay_ack()`:
  - `0`: không bao giờ hoãn ACK.
  - `1` và `2` dùng chung một nhánh: hoãn ACK khi chưa gửi zero-window, gói không có cờ PUSH và mới có 1 segment chưa ACK.
  - `3` là chế độ thích ứng: hoãn ACK khi buffer nhận vượt low-water mark, cửa sổ nhận không tăng và lượng dữ liệu chưa ACK dưới ½ BDP và dưới 256 MSS. Trong giai đoạn ramp-up, nó ACK mỗi 2 MSS, tức "stretch ACK" có giới hạn.
  
  — [xnu main tcp_cc.c, `tcp_cc_delay_ack`](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/tcp_cc.c)
- Bài blog Rolande mô tả 3 là "Auto-Detect" và cho rằng giá trị này tránh deadlock ACK với runt packet. Cũng theo blog này, một người bình luận thấy vấn đề hiệu năng trên giao diện 10GbE, nên "nếu bị treo kết nối" thì có thể đặt 0. — [Rolande's Ramblings 2020](https://rolande.wordpress.com/2020/04/16/performance-tuning-the-network-stack-on-macos-high-sierra-10-13-and-mojave-10-14)
- Có hướng dẫn đặt `delayed_ack=0` cho SMB/NAS nhằm tăng hiệu năng: WQ6E 2025 nói SMB là giao thức "chatty"; Symply khuyến nghị cho host Ethernet tốc độ cao; Dell PowerScale có tài liệu riêng cho client macOS. Các nguồn này nhắm vào workload chuyên biệt, không phải duyệt web hay chơi game. — [WQ6E: SMB on Mac](https://wq6e.com/posts/2025-02-22_smb-macos-performance), [Symply](https://support.gosymply.com/support/solutions/articles/80001140934-suggested-ethernet-settings-for-macos-windows-and-linux-hosts), [Dell PowerScale macOS tuning](https://infohub.delltechnologies.com/l/powerscale-onefs-macos-client-performance-and-user-experience-optimization/tcp-delayed-ack-5)
- WQ6E xác nhận `sudo sysctl net.inet.tcp.delayed_ack=0` mất tác dụng sau khi khởi động lại; muốn giữ phải tự tạo LaunchDaemon chạy `sysctl` khi boot. — [WQ6E](https://wq6e.com/posts/2025-02-22_smb-macos-performance)

**`mssdflt`**
- `SYSCTL_SKMEM_TCP_INT(TCPCTL_MSSDFLT, mssdflt, ..., tcp_mssdflt, TCP_MSS, "Default TCP Maximum Segment Size")`. Có OID riêng `v6mssdflt` cho IPv6. — [xnu main tcp_subr.c (dòng ~163)](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/tcp_subr.c)
- Giá trị mặc định đo được là 512. — Local

**`blackhole`**
- `static int blackhole = 0;` với mô tả "Do not send RST when dropping refused connections". `blackhole=1` chỉ thả SYN tới cổng đóng; `blackhole=2` thả mọi gói tới cổng đóng (log "blackhole 2 closed port"). — [xnu main tcp_input.c (dòng 157-159, 3094-3107)](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/tcp_input.c)
- Có thêm `net.inet.udp.blackhole` (mặc định 0). — Local

**`icmplim`**
- Có mặt ở xnu-6153, 7195, 8019 và 8020: `SYSCTL_INT(_net_inet_icmp, ICMPCTL_ICMPLIM, icmplim, CTLFLAG_RW ...)`, giá trị mặc định `CONFIG_ICMP_BANDLIM`. Từ xnu-7195 có thêm `icmplim_random_incr`. — [xnu-8020.140.41 ip_icmp.c](https://github.com/apple-oss-distributions/xnu/blob/xnu-8020.140.41/bsd/netinet/ip_icmp.c), [xnu-7195.141.2](https://github.com/apple-oss-distributions/xnu/blob/xnu-7195.141.2/bsd/netinet/ip_icmp.c)
- Từ xnu-8792 trở đi không còn `icmplim`; xnu-10002, 11215 và main cũng không có. Code mới ghi chú: "use packet suppression without using any other sort of rate limiting with static bounds" (dùng `icmp_error_packet_gencount`). — [xnu-8792.81.2 ip_icmp.c](https://github.com/apple-oss-distributions/xnu/blob/xnu-8792.81.2/bsd/netinet/ip_icmp.c), [xnu main ip_icmp.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/ip_icmp.c)

**`path_mtu_discovery`**
- `SYSCTL_SKMEM_TCP_INT(OID_AUTO, path_mtu_discovery, ..., 1, "Enable Path MTU Discovery")`, mặc định là 1. Ngoài ra còn `pmtud_blackhole_detection` (mặc định 1) và `pmtud_blackhole_mss` (1200). — [xnu main tcp_output.c (dòng ~133)](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/tcp_output.c), [xnu main tcp_timer.c (dòng ~309-313)](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/tcp_timer.c)

**`tcp_keepalive`**
- Tên OID thật là `always_keepalive` ("Assume SO_KEEPALIVE on all TCP connections", mặc định 0), cùng `keepidle` và `keepintvl`. `tcp_keepalive` không có trong tcp_timer.c bản main. — [xnu main tcp_timer.c (dòng ~274)](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/netinet/tcp_timer.c)

**Persistence**
- `/etc/sysctl.conf` vẫn được tài liệu hóa ("read in when the system goes into multi-user mode"). Máy này không có file đó. — Local: `man sysctl.conf`, `ls /etc/sysctl.conf`

### Inferences
- **Loại chip không ảnh hưởng.** Tất cả OID trên nằm trong `bsd/netinet` dùng chung cho x86_64 và arm64; trong các đoạn đã đọc không có `#if` theo kiến trúc. Thứ quyết định là phiên bản macOS.
- **Phạm vi hoạt động theo phiên bản:**
  - `icmplim` ghi được tới macOS 12, trả "unknown oid" từ macOS 13. Đã xác minh trên 13.2.
  - `tcp_keepalive` là tên sai. Chưa kiểm tra mọi tag lịch sử, nhưng nhiều khả năng chưa từng tồn tại trên macOS.
  - Với script cũ, mỗi lệnh `sysctl -w` chạy riêng, nên 2 OID sai chỉ làm lệnh của chính chúng lỗi. Còn việc `check_status` báo thành công hay thất bại thì phụ thuộc exit code của lệnh cuối (`tcp_keepalive`, vốn sai).
- **`delayed_ack=0`:**
  - Lợi ích: có thể giúp workload "chatty" hoặc request-response trên LAN nhanh như SMB/NAS, 10GbE (bằng chứng từ blog và tài liệu vendor, không phải benchmark của Apple).
  - Rủi ro: số ACK tăng lên, tốn CPU và băng thông uplink, đặc biệt trên Wi-Fi. Mặc định 3 đã là chế độ thích ứng. Huyền thoại "0 làm Internet nhanh hơn" có từ thời 10.5-10.6 (ví dụ [sixohthree 2007](https://sixohthree.com/blog/2007/improving-network-performance-on-mac-os-x)) và không có bằng chứng đo đạc hiện đại cho người dùng phổ thông.
- **`mssdflt=1440`:** theo ngữ nghĩa BSD, mssdflt chỉ dùng khi peer không quảng bá MSS hoặc không có route MTU. Vì TCP hiện đại luôn trao đổi MSS trong SYN, tác dụng thực gần như bằng 0. Rủi ro là phân mảnh hoặc blackhole nếu chọn 1440 trên đường có MTU nhỏ (PPPoE, VPN). Lợi ích: không có.
- **`blackhole=2`:** làm máy "im lặng" với port scan, tương tự một phần stealth mode. Rủi ro: ứng dụng cục bộ hoặc LAN kết nối tới cổng đóng phải chờ timeout thay vì bị từ chối ngay, gây khó debug. Stealth mode của Application Firewall là cách được Apple hỗ trợ, có UI, nên tốt hơn.
- **Persistence:** `sysctl -w` mất sau reboot. Đây là ưu điểm, vì revert chỉ cần khởi động lại hoặc `sysctl -w <oid>=<mặc định>`.
- **Gợi ý cho bản mới:**
  - Bỏ `optimize_network_settings`.
  - Nếu giữ, chỉ có màn hình **"Xem tham số TCP (read-only)"** liệt kê giá trị so với mặc định.
  - Tùy chọn nâng cao `delayed_ack`: (a) Mặc định 3 (Recommended), (b) 0 cho SMB/NAS, chỉ tạm thời đến khi reboot. Không ghi `/etc/sysctl.conf` và không cài LaunchDaemon trừ khi người dùng chủ động chọn "giữ sau reboot".

### Gaps
- UNKNOWN: launchd trên macOS 13 đến 26 còn đọc `/etc/sysctl.conf` lúc boot hay không. Man page vẫn còn, nhưng không thử được vì việc này cần ghi file và reboot. WQ6E dùng LaunchDaemon thay thế, điều này gợi ý có thể không còn đáng tin.
- UNKNOWN: chưa có benchmark độc lập, đáng tin cậy cho `delayed_ack=0` và 3 trên Apple Silicon so với Intel ở macOS 14+.
- Chưa grep `tcp_keepalive` qua mọi tag XNU lịch sử.
- Không chạy được trên Intel Mac để so sánh trực tiếp.

---

## 2. Xóa DNS cache (`dscacheutil -flushcache; killall -HUP mDNSResponder`)

### Takeaway
Nên **giữ**, vì đây là thao tác khắc phục sự cố, không phải "tối ưu". Lệnh không phụ thuộc chip và vẫn được cộng đồng dùng trên macOS hiện đại kể cả Tahoe. Hiệu ứng chỉ là tạm thời, không cần revert.

### Cited Findings
- Hướng dẫn cộng đồng cho "macOS Tahoe & Earlier" vẫn dùng `sudo dscacheutil -flushcache; sudo killall mDNSResponder`. — [YouTube: Reset Network Settings (Tahoe)](https://www.youtube.com/watch?v=kyp2MAceuls)
- Trên Ask Different có ý kiến cho rằng `dscacheutil -flushcache` một mình không xóa DNS, phải dùng `killall mDNSResponder`. — [Ask Different 319627](https://apple.stackexchange.com/questions/319627/macos-high-sierra-not-trying-other-dns-servers)
- Cache DNS được ưu tiên hơn `/etc/hosts`, nên sau khi sửa hosts cần flush. — [jbream.me](https://jbream.me/editing-hosts-macos)

### Inferences
- Tổ hợp `dscacheutil -flushcache` + `killall -HUP mDNSResponder` là dạng an toàn và đầy đủ cho macOS 10.11 trở lên. `-HUP` khiến mDNSResponder xóa cache mà không cần kill hẳn. Không có khác biệt Intel/AS.
- Lợi ích: sửa lỗi phân giải tên sau khi đổi DNS, VPN hoặc hosts. Không cải thiện tốc độ chung.
- Rủi ro: gần như không có, chỉ vài truy vấn đầu sau flush chậm hơn.
- Persistence: không áp dụng.
- Gợi ý menu:
  - "Xóa DNS cache".
  - "Xem DNS đang dùng" qua `scutil --dns` (read-only).

### Gaps
- UNKNOWN: không lấy được trang Apple Support hiện hành về lệnh flush DNS. Trang HT202516 cũ dường như đã bị gỡ hoặc lưu trữ, và URL mac-help thử nghiệm bị chuyển hướng về trang chào. Hiện không có trích dẫn chính thức của Apple cho từng phiên bản 13 đến 26.

---

## 3. Application Firewall (`socketfilterfw` và `defaults write com.apple.alf`)

### Takeaway
Nên **làm lại**: dùng duy nhất `socketfilterfw` cho cả đọc lẫn ghi và **bỏ hoàn toàn** `defaults write /Library/Preferences/com.apple.alf`, vì từ macOS 15 cách này không còn tác dụng. Firewall không phụ thuộc chip. Trên Mac có MDM quản lý firewall, CLI bị chặn ghi, nên công cụ phải phát hiện và chỉ hiển thị trạng thái.

### Cited Findings
- Apple: "Application Firewall settings are no longer contained in a property list... use the `socketfilterfw` command line tool instead" (macOS 15). Cũng trong tài liệu này: khóa `EnableLogging` và `LoggingOption` trong payload Firewall bị deprecated, logging tăng mặc định; macOS 15 có lệnh `xprotect` mới. — [Apple: What's new for enterprise in macOS Sequoia](https://support.apple.com/en-us/121011)
- Trên Jamf Community: `defaults write /Library/Preferences/com.apple.alf globalstate -int 0` chạy được trên Sonoma nhưng không có tác dụng trên Sequoia. Trên Mac có quản lý, `socketfilterfw` báo "Firewall settings cannot be modified from the command line on managed Mac computers." — [Jamf Community: Turning off firewall on Sequoia](https://community.jamf.com/general-discussions-2/turning-of-firewall-on-sequoia-34862)
- Trên macOS 15, `/Library/Preferences/com.apple.alf.plist` không còn. Có thể đọc trạng thái qua `system_profiler SPFirewallDataType -detailLevel basic` (dòng "Mode:" và "Stealth Mode:"). Tác giả cũng ghi nhận việc dùng socketfilterfw để thay đổi "doesn't work when Macs are managed". — [macvfx blog 2024](https://macvfx.blog/2024/09/25/firewall-ch-ch-chanhes-in-macos-15-sequoia); [osquery issue #8395](https://github.com/osquery/osquery/issues/8395)
- Block-all bật thì danh sách app được phép bị bỏ qua hoàn toàn với kết nối đến. Khi nhiều profile cùng cấu hình, giá trị hạn chế nhất của `BlockAllIncoming` thắng. Lệnh kiểm tra "ground truth" là `socketfilterfw --getglobalstate --getblockall --getallowsigned --getstealthmode` cùng `--listapps`. — [SS Mac Admin 2026](https://www.ssmacadmin.com/posts/2026-04-29-macos-firewall)
- Có báo cáo lỗi firewall ở Sequoia: UI sửa rule không ổn định, có app bị chặn ngoài ý muốn. — [Michael Tsai: macOS Firewall Regressions in Sequoia](https://mjtsai.com/blog/2024/09/18/macos-firewall-regressions-in-sequoia)
- Man page `socketfilterfw(8)` liệt kê các tùy chọn: `--getglobalstate`, `--setglobalstate on|off`, `--getblockall`, `--setblockall on|off`, `--listapps`, `--getappblocked`, `--blockapp`, `--unblockapp`, `--add`, `--remove`, `--getallowsigned`, `--setallowsigned`, `--setallowsignedapp`, `--getstealthmode`, `--setstealthmode on|off`, `--getloggingmode`, `--setloggingmode`, `--getloggingopt`, `--setloggingopt throttled|brief|detail`. — Local: `man socketfilterfw`
- Các lệnh `--get*` chạy được **không cần sudo**. Kết quả trên 13.2: "Firewall is enabled. (State = 1)", "Stealth mode disabled", "Block all DISABLED!", hai mục allow-signed đều ENABLED. Trên 13.2 plist `com.apple.alf.plist` vẫn còn và `globalstate=1` khớp với socketfilterfw. — Local

### Inferences
- **Chip:** không liên quan. ALF là dịch vụ userland cộng socket filter, giống nhau trên Intel và AS.
- **Theo phiên bản:**
  - `defaults write com.apple.alf` chỉ có thể có tác dụng đến macOS 14, theo báo cáo Jamf. Ngay cả trên phiên bản cũ, nhiều khả năng cần reload dịch vụ mới áp dụng, mức độ chưa rõ.
  - Từ macOS 15, `defaults write` không còn tác dụng.
  - `socketfilterfw` chạy từ 10.x đến 26.
- **Lợi ích:** firewall chặn kết nối đến không mong muốn cho app hoặc dịch vụ đang lắng nghe. Stealth mode khiến máy không trả lời ping và probe tới cổng đóng. Cách này hữu ích trên Wi-Fi công cộng.
- **Rủi ro:**
  - Block-all phá AirDrop, AirPlay receiver, chia sẻ màn hình hoặc file và dev server được truy cập từ LAN.
  - `--setallowsigned off` sẽ hiện nhiều hộp thoại xin phép.
- **Persistence:** cài đặt qua socketfilterfw được giữ sau reboot (INFERENCE: cùng nơi lưu với System Settings).
- **Revert:** `--setglobalstate off`, `--setstealthmode off`, `--setblockall off`, `--setallowsigned on`.
- **Mac có MDM:** trước khi ghi, phải kiểm tra payload `com.apple.security.firewall` (`profiles` cần root). Nếu ghi thất bại với thông báo "managed", chỉ hiển thị trạng thái và hướng dẫn liên hệ IT.
- **Gợi ý menu Firewall:**
  1. Xem trạng thái (read-only): state, stealth, block-all, allow-signed, `--listapps`. (Recommended mặc định)
  2. Bật firewall.
  3. Tắt firewall (cảnh báo).
  4. Stealth mode bật/tắt.
  5. Block-all bật/tắt (cảnh báo về AirDrop/AirPlay/sharing).
  6. Tự cho phép app có chữ ký: built-in và downloaded, bật/tắt.
  7. Trả về mặc định Apple: firewall theo lựa chọn người dùng, stealth off, block-all off, allow-signed on.
  
  Mọi thao tác ghi đều cần sudo; sau khi ghi thì đọc lại bằng `--get*` để xác nhận.

### Gaps
- UNKNOWN: cú pháp chính xác của `--setallowsigned` và `--setallowsignedapp`. Synopsis của man page không ghi đối số on|off cho hai cờ này, còn cộng đồng dùng `--setallowsigned on`. Không thử được vì đây là lệnh ghi.
- UNKNOWN: thay đổi riêng của firewall trên macOS 26 Tahoe. Không tìm thấy ghi chú về firewall trong [What's new for enterprise in macOS Tahoe 26](https://support.apple.com/en-us/124963), nhưng mới chỉ đọc qua snippet.
- Chưa tìm được tài liệu Apple mô tả chính xác stealth mode trên macOS 15/26.

---

## 4. Kiểm tra trạng thái bảo mật (read-only)

### Takeaway
Đây là phần nên **thêm** vào bản mới dưới dạng "Security status" chỉ đọc. Phần lớn lệnh chạy không cần sudo, nhưng nhiều mục **phụ thuộc chip**: firmware password chỉ có trên Intel; Startup Security Policy (Full/Reduced/Permissive) chỉ có trên AS; Activation Lock cần AS hoặc Intel có T2.

### Cited Findings
- **FileVault:** `fdesetup status` → "FileVault is Off." (không cần sudo). — Local
- **Gatekeeper:** `spctl --status` → "assessments enabled". — Local
- **SIP:** `csrutil status` → "System Integrity Protection status: enabled." — Local
- **XProtect:** version đọc từ `/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist` (`CFBundleShortVersionString`) = 2163 trên 13.2. Lệnh `xprotect` không có trên 13.2. — Local. macOS 15 thêm lệnh `xprotect` cho admin/người dùng gọi XProtect thủ công. — [Apple 121011](https://support.apple.com/en-us/121011)
- **Cập nhật tự động:**
  - Đọc từ `defaults read /Library/Preferences/com.apple.SoftwareUpdate`. Trên máy này `AutomaticCheckEnabled=0`, `AutomaticDownload=0`, `AutomaticallyInstallMacOSUpdates=0`, `ConfigDataInstall=0`, `CriticalUpdateInstall=0`, tức tác giả đang tắt cả cập nhật dữ liệu bảo mật (XProtect, nằm trong ConfigData) và Critical Update. — Local
  - Trên macOS 26 có "Background Security Improvements" (Settings > Privacy & Security), cần restart nếu bản vá chạm tới OS. MDM điều khiển qua `InstallSecurityUpdate`. Mức pin tối thiểu khi áp dụng: **Apple silicon 10%, Intel 20%**. — [Apple Platform Deployment: Background Security Improvements](https://support.apple.com/guide/deployment/background-security-improvements-dep93ff7ea78/web)
- **Lockdown Mode:** có trên macOS Ventura trở lên, bổ sung bảo vệ từ Sonoma, bật riêng trên từng thiết bị. Mac laptop Apple silicon phải mở khóa và cho phép mới kết nối được phụ kiện. — [Apple: About Lockdown Mode](https://support.apple.com/en-us/105120)
- **Activation Lock** có hai trường hợp:
  - Mac Apple silicon: macOS 10.15+ (sic, theo Apple), Security policy = **Full Security**, có 2FA.
  - Mac có **T2**: Secure Boot và "Disallow booting from external media", có 2FA.
  
  Bật bằng cách bật Find My. — [Apple: Activation Lock for Mac](https://support.apple.com/en-us/102541). Đọc được qua `system_profiler SPHardwareDataType` → "Activation Lock Status: Disabled". — Local
- **Firmware password:** "This feature requires a Mac with an Intel processor. For the equivalent level of security on a Mac with Apple silicon, simply turn on FileVault." — [Apple: Set a firmware password](https://support.apple.com/en-us/102384). Lưu ý: binary `/usr/sbin/firmwarepasswd` vẫn có mặt trên Mac AS (Local), nhưng chức năng không áp dụng.
- **Startup security policy (AS):** Full Security là mặc định. Full và Reduced đặt qua Startup Security Utility trong recoveryOS; Permissive chỉ đặt được bằng dòng lệnh. Reduced cần cho kext bên thứ ba. — [Apple Platform Security: Startup Disk security policy control (Apple silicon)](https://support.apple.com/guide/security/startup-disk-security-policy-control-sec7d92dc49f/web). Trên máy AS có `/usr/bin/bputil`. — Local

### Inferences
- **Lệnh nên dùng trong bản mới (read-only):**
  - `fdesetup status`
  - `spctl --status`
  - `csrutil status`
  - XProtect version (plist; `xprotect version` nếu là macOS 15+)
  - Khóa SoftwareUpdate (cảnh báo nếu `CriticalUpdateInstall` hoặc `ConfigDataInstall` = 0)
  - Activation Lock (`system_profiler SPHardwareDataType`)
  - Firewall (`socketfilterfw --get*`)
- **Rẽ nhánh theo chip** (`uname -m` hoặc `sysctl -n hw.optional.arm64`):
  - Intel: hiện firmware password (`firmwarepasswd -check` cần sudo) và có/không có T2 (`system_profiler SPiBridgeDataType`).
  - AS: hiện "Startup security policy" (`bputil -d` cần sudo, hoặc hướng dẫn mở Startup Security Utility) và ghi rõ "Firmware password: không áp dụng, dùng FileVault".
- **Persistence/revert:** không áp dụng vì chỉ đọc.
- **Gợi ý thêm:** từ màn hình trạng thái có thể dẫn tới System Settings bằng URL `x-apple.systempreferences:` thay vì tự ghi cài đặt. Cần xác minh các URL này trên từng phiên bản.

### Gaps
- UNKNOWN: cách đọc trạng thái Lockdown Mode bằng CLI đáng tin cậy. Khóa `LDMGlobalEnabled` trong `.GlobalPreferences` không tồn tại trên máy này (Lockdown chưa từng bật), chưa xác định được khóa chuẩn.
- UNKNOWN: `bputil -d` và `firmwarepasswd -check` cần sudo nên chưa chạy; định dạng output chưa xác minh.
- Không lấy được nội dung các trang Apple Platform Security về Activation Lock và firmware password (trang tải bằng JS); đã dùng trang Apple Support thay thế.
- Chưa kiểm chứng tên khóa SoftwareUpdate trên macOS 26: Tahoe có "Background Security Improvements" và không rõ còn dùng `CriticalUpdateInstall` hay không.

---

## 5. Phát hiện MDM (`/etc/hosts`, `profiles`)

### Takeaway
Nên **làm lại**: dùng `profiles status -type enrollment` (không cần sudo; cho biết "Enrolled via DEP" và "MDM enrollment"). Việc grep `/etc/hosts` không phát hiện được MDM; nó chỉ phát hiện **dấu vết của việc bypass MDM**, nên nếu giữ phải đổi nhãn cho đúng. Công cụ **không được** cung cấp chức năng bypass. Không phụ thuộc chip.

### Cited Findings
- `profiles status -type enrollment` (không sudo) trên 13.2 trả "Enrolled via DEP: No / MDM enrollment: No". `profiles show -type enrollment` không có sudo trả "Must be running as root". — Local
- Các công cụ bypass MDM dùng `/etc/hosts` để chặn `deviceenrollment.apple.com`, `mdmenrollment.apple.com`, `iprofiles.apple.com`... Chính README của công cụ đó thừa nhận hosts có thể bị vượt qua bằng DoH hoặc cache DNS, và "`profiles status` may show enrollment". — [GitHub mateussiqueira/unleash](https://github.com/mateussiqueira/unleash); [gist henrik242: Disable DEP notification](https://gist.github.com/henrik242/65d26a7deca30bdb9828e183809690bd)
- Trên Sequoia, người dùng mua Mac đã đăng ký MDM của tổ chức khác thử sửa hosts, tắt SIP... mà vẫn bị màn hình MDM vì hệ thống khôi phục snapshot sau mỗi lần reboot. — [Ask Different 476273](https://apple.stackexchange.com/questions/476273/bypass-mdm-or-dep-on-macos-sequoia-15-0-1)
- Từ macOS 15, Profiles chuyển sang System Settings > General > Device Management (Sonoma: Privacy & Security > Profiles). — [JumpCloud docs](https://jumpcloud.com/support/add-company-owned-apple-devices-to-mdm-with-device-enrollment)
- macOS 26: Apple Business/School Manager hỗ trợ chuyển thiết bị sang dịch vụ MDM mới và áp hạn chót enrollment. — [Apple: What's new for enterprise in macOS Tahoe 26](https://support.apple.com/en-us/124963)

### Inferences
- **Phạm vi của `/etc/hosts`:** grep chỉ cho biết ai đó (hoặc một script bypass) đã chặn domain enrollment của Apple. Nó không cho biết máy có đang bị quản lý hay không. Kết luận cũ "No entries → free from MDM" là sai logic, vì máy có thể đã enroll mà không có dòng nào trong hosts. Nếu giữ thì đổi nhãn thành "Phát hiện chặn domain Apple enrollment trong /etc/hosts (có thể làm hỏng enrollment/cập nhật hợp lệ)".
- **Đánh giá gợi ý:**
  - Nguồn chính: `profiles status -type enrollment`.
  - Bổ sung: `profiles list` hoặc `profiles show` (cần sudo) để liệt kê profile cấu hình. Có profile cấu hình không có nghĩa là có MDM; cần phân biệt "có MDM" với "có profile thủ công".
- **Đạo đức/pháp lý:** máy ADE/DEP thuộc sở hữu của tổ chức trong Apple Business Manager. Vượt MDM trên máy không thuộc quyền mình có thể vi phạm hợp đồng hoặc luật về truy cập trái phép, tùy quốc gia. Cách đúng là liên hệ tổ chức để release thiết bị khỏi ABM. Công cụ nên chỉ đọc và hiển thị khuyến nghị đó. (INFERENCE pháp lý, không phải tư vấn luật.)
- **Gợi ý menu:**
  - "Trạng thái quản lý thiết bị (MDM/DEP)", chỉ đọc.
  - Nếu enrolled: hiển thị tổ chức (nếu đọc được) và cho biết chính sách MDM có thể khóa firewall, cập nhật...

### Gaps
- UNKNOWN: định dạng output của `profiles status -type enrollment` trên macOS 15/26, ví dụ có thêm dòng "User Approved" hay không. Mới chỉ có output 13.2.
- Không tìm được văn bản chính thức của Apple về điều khoản sở hữu và release thiết bị ABM trong phiên nghiên cứu này.

---

## 6. Tiện ích mạng hiện đại (DHCP renew, chẩn đoán Wi-Fi, networkQuality, Private Relay)

### Takeaway
Nên **thêm** `networkQuality` (macOS 12+, không cần sudo), DHCP renew, xem DNS và `wdutil info/diagnose` (cần sudo). **Không** dùng `airport`, vì đã ngừng hoạt động từ macOS 14.4. Tất cả không phụ thuộc chip.

### Cited Findings
- **networkQuality:** chạy được trên "macOS Monterey or later", đo Responsiveness theo RPM và phân loại Low/Medium/High. — [Apple: Test Wi-Fi networks with Apple Network Responsiveness](https://support.apple.com/en-us/101942). Man page có `-I interface`, `-C config`, `-r host` và chạy không cần sudo. — Local: `man networkQuality`
- **Thay đổi của `airport`:** từ macOS 14.4, lệnh chỉ in cảnh báo "deprecated... use the Wireless Diagnostics app or wdutil" và không còn xuất dữ liệu. `wdutil` cần sudo cho mọi tùy chọn và không thay thế 1:1 (MCS, NSS...). — [Intuitibits: Goodbye, airport!](https://www.intuitibits.com/2024/03/14/goodbye-airport); [applech2](https://applech2.com/archives/20240322-apple-airport-command-in-macos-14-4-sonoma.html)
- Trên 13.2, `airport -I` vẫn chạy được (RSSI -62, noise -77). `wdutil info` không có sudo chỉ in usage. — Local
- **wdutil:** các lệnh `diagnose [-q] [-f dir]`, `info`, `log ±{dhcp|od|dns|eapol|wifi}`, `dump`, `clean` (theo Intuitibits). — Local: `man wdutil`; [Intuitibits](https://www.intuitibits.com/2024/03/14/goodbye-airport)
- **Interface Wi-Fi:** trên máy này có nhiều cổng `en*` (Ethernet en4, en5...); dùng `networksetup -listallhardwareports` để tìm thiết bị Wi-Fi thay vì giả định en0. — Local
- **iCloud Private Relay:** thuộc iCloud+, chỉ áp dụng cho Safari (và một phần lưu lượng hệ thống), không có ở mọi quốc gia. Apple lưu ý speed test có thể thấp hơn khi bật. — [Apple: About iCloud Private Relay](https://support.apple.com/en-us/102602)

### Inferences
- **DHCP renew:** `sudo ipconfig set <wifi-dev> DHCP` (hoặc `networksetup -setdhcp "Wi-Fi"`) là lệnh có từ lâu, không phụ thuộc chip. Chưa chạy vì là lệnh ghi. Rủi ro: mất kết nối vài giây; không cần revert.
- **Private Relay:** chưa tìm được CLI chính thức đọc trạng thái. Có thể hiển thị gợi ý: "Nếu speed test thấp, thử tắt Private Relay tạm thời".
- **Gợi ý menu "Mạng":**
  1. Kiểm tra chất lượng mạng (`networkQuality`, hoặc `networkQuality -s` để chạy tuần tự). (Recommended)
  2. Xóa DNS cache.
  3. Xem DNS và interface (`scutil --dns`, `networksetup -listallhardwareports`, `ipconfig getsummary <dev>` (cần xác minh)).
  4. Gia hạn DHCP cho Wi-Fi (sudo).
  5. Thông tin Wi-Fi (`sudo wdutil info`).
  6. Tạo báo cáo chẩn đoán Wi-Fi (`sudo wdutil diagnose`, có thể vài phút, ghi vào /var/tmp).
  
  Phát hiện macOS < 12 thì ẩn mục 1. Không gọi `airport` trên 14.4+.

### Gaps
- UNKNOWN: binary `airport` có bị xóa hẳn khỏi đĩa ở macOS 15/26 hay chỉ còn in cảnh báo. Nguồn tìm được chỉ nói "will be removed in a future release"; một bình luận HN (11/2024) cho biết vẫn còn cảnh báo trên 15.2 ([HN](https://news.ycombinator.com/item?id=42058307)).
- UNKNOWN: cách đọc trạng thái Private Relay bằng CLI.
- Chưa xác minh `ipconfig getsummary` trên các phiên bản.
- Chưa tìm hiểu dự án Mole (github.com/tw93/Mole) vì đã hết ngân sách tool call; chưa biết Mole xử lý các mục này thế nào.
