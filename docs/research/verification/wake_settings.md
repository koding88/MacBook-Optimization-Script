# Xác minh: cài đặt đánh thức theo nguồn điện (Power › Cài đặt đánh thức)

Ngày xác minh: 2026-12-10. Mục: `2|K_it_wakeset||K_it_wakeset_d|screen_wakeset` (src/menu.sh), mã ở `src/screens/power_set.sh` (`WS_KEYS`, `ws_*`, `screen_wakeset`), danh sách giá trị được ghi lại ở `pm_ok` (`src/core/power.sh`).

Cách đọc:
- **FACT**: đã chạy lệnh chỉ đọc trên máy local hoặc đọc trực tiếp nguồn.
- **INFERENCE**: suy luận từ FACT, chưa kiểm chứng trực tiếp.
- **UNKNOWN**: chưa đủ bằng chứng; có ghi phép thử cần làm.

Máy local duy nhất: MacBook Pro Apple silicon M2 Pro, có pin, macOS 13.2. Chỉ chạy lệnh chỉ đọc, không sudo, **không ghi bất kỳ giá trị pmset nào**. Mọi phép ghi trong test chạy trên `pmset` giả (tests/fake.sh).

---

## 1. Năm khóa và nơi pmset liệt kê chúng

### FACT (máy local, 13.2, đang cắm sạc)
- `pmset -g custom` có hai mục `Battery Power:` và `AC Power:`. Pin: `womp 0`, `powernap 0`, `tcpkeepalive 1`, `ttyskeepawake 1`; adapter: `womp 1`, `powernap 0`, `tcpkeepalive 1`, `ttyskeepawake 1`; `networkoversleep 0` ở cả hai. Không có `proximitywake`. Như vậy `womp` **khác nhau theo nguồn** ngay ở giá trị Apple đặt.
- `pmset -g cap` chỉ in `Capabilities for AC Power:` (nguồn đang dùng): `womp`, `standby`, `powernap`, `ttyskeepawake`, `hibernatemode`, `tcpkeepalive`, `lowpowermode`… không có `proximitywake`. Vì lệnh này chỉ nói về nguồn đang dùng, macopt **không** dùng nó để quyết định; nó dùng `pmset -g custom`, khóa nào có trong mục nào thì mới cho đổi ở mục đó.
- `man pmset` (13.2): cờ `-a`, `-b`, `-c`, `-u` (tất cả, pin, adapter, UPS); "pmset must be run as root in order to modify any settings". `womp` "wake on ethernet magic packet … Same as "Wake for network access" in System Settings"; `powernap` "enable/disable Power Nap on supported machines"; `proximitywake` "On supported systems … wake from sleep based on proximity of devices using same iCloud id"; `ttyskeepawake` "prevent idle system sleep when any tty (e.g. remote login session) is 'active'"; `networkoversleep` "changing its value is unsupported".
- `tcpkeepalive` **không có** mục nào trong `man pmset` 13.2 (grep), nhưng có trong `-g custom`, `-g cap`, và `strings /usr/bin/pmset` có câu: "Warning: This option disables TCP Keep Alive mechanism when sytem is sleeping. This will result in some critical features like 'Find My Mac' not to function properly." Câu cảnh báo của macopt (`K_ws_warn_tcp`) nói đúng ý này và nói rõ là pmset cảnh báo.

### FACT (nguồn ngoài)
- Apple, "Share your Mac resources when it's in sleep": với "Wake for network access", Mac thức khi người khác truy cập tài nguyên chia sẻ, và thức định kỳ để báo cho máy khác trong mạng. https://support.apple.com/guide/mac-help/share-your-mac-resources-when-its-in-sleep-mh27905/mac
- Apple, "Turn Power Nap on or off on Mac" và "What is Power Nap on Mac?": khi dùng pin Power Nap chỉ làm việc nhẹ (Mail, Lịch, iCloud); khi cắm sạc còn tải bản cập nhật và sao lưu Time Machine; trên máy hỗ trợ, Power Nap mặc định bật khi cắm sạc. https://support.apple.com/en-euro/guide/mac-help/mh40774/mac , https://support.apple.com/en-ca/guide/mac-help/mh40773/14.0/mac/14.0

### UNKNOWN
- Danh sách khóa trong `pmset -g custom` trên Intel (T2 và không T2), trên 10.15–12, 14, 15, 26, 27, và trên máy để bàn. Màn hình không đoán: khóa không có ở đâu thì dòng đó xám với lý do "không có".
- Dạng thật của dòng `proximitywake` (máy này không có). Test giả định dạng giống các khóa khác.
- Ghi `pmset -b|-c` các khóa này có còn tác dụng trên 26.1+ và 27 không (có một thread diễn đàn "pmset no longer works with Tahoe 26.1" nhưng không đọc được). Nếu macOS nhận lệnh mà không đổi giá trị, bước "Đọc lại để xác nhận" báo Thất bại và macopt bỏ bản lưu vừa tạo.
- `pmset -b tcpkeepalive 0` thật chỉ in câu cảnh báo ở trên hay còn làm gì khác; tác động thật lên Find My/iCloud.
- Tắt từng khóa giảm được bao nhiêu lần DarkWake trên Apple silicon (lời kể trái chiều; một người vẫn khoảng 45 lần thức mỗi đêm sau khi giảm tcpkeepalive, thread https://developer.apple.com/forums/thread/787549). Màn hình vì vậy **không hứa** đỡ hao pin, nói rằng số lần thức có thể không giảm, và mời đo trước/sau ở Lịch sử ngủ.
- macOS có tự đặt lại các giá trị này không. FACT duy nhất: Cài đặt hệ thống đổi `womp` (man pmset) và Power Nap (trang Apple ở trên); màn hình nói điều đó, và nói thêm rằng macOS có thể tự đặt lại (chưa chắc chắn), không hứa hơn.

## 2. Quyết định

- **Từng khóa, từng nguồn, không bao giờ `-a`**: `sudo -n pmset -b|-c <khóa> <0|1>` qua `task_run`, sau `auth_sudo`. Lý do: Apple đặt `womp` khác nhau cho pin và adapter (FACT ở trên); `-a` sẽ xóa sự khác biệt đó. Energy mode ghi cả pin và adapter trong một lệnh (`-b … -c …`) cho riêng `powermode`/`lowpowermode`, hai màn không đụng khóa của nhau.
- **Chỉ năm khóa**: `womp`, `powernap`, `tcpkeepalive`, `ttyskeepawake`, `proximitywake`. Không `networkoversleep` (man: đổi là không được hỗ trợ). Không đưa vào Quick optimize: không có bằng chứng là có ích cho mọi máy.
- **Không có token cho mục menu**: mục luôn mở được; từng khóa xám ("không có") khi không mục nguồn nào liệt kê nó, từng nguồn xám khi mục nguồn đó không có khóa (máy để bàn: "Khi dùng pin" xám), và giá trị không phải 0/1 thì xám kèm giá trị ("giá trị lạ: 2"), không cho đổi. Khi `pmset -g custom` không in gì, màn hình nói thẳng là không đổi được gì.
- **Xem trước**: mỗi lựa chọn ghi sẵn "Khi dùng pin: Tắt → Bật"; màn thực hiện in lại dòng đó trước khi chạy. Trước khi **tắt** `womp`, `tcpkeepalive`, `ttyskeepawake` có cảnh báo và câu hỏi y/n; trả lời khác y thì không chạy gì, không hỏi mật khẩu, không ghi History.
- **Hoàn tác**: lưu `pm.<b|c>.<khóa>` ở lần đổi đầu, **chỉ cho nguồn được đổi** (`ws_save` gọi `pm_save` với `PM_SECS` chỉ gồm nguồn đó). Spec cho phép lưu cả hai nguồn; chọn lưu một vì nếu sau đó người dùng tự đổi nguồn kia trong Cài đặt hệ thống thì Undo không được ghi đè thay đổi không phải của macopt. Lưu trước khi ghi (Ctrl-C giữa chừng vẫn còn bản gốc); lưu lỗi thì không ghi; ghi lỗi hoặc đọc lại không thấy giá trị mới thì `pm_forget` bỏ bản lưu vừa tạo (bản lưu từ trước vẫn giữ). Undo (mục 6) và Put everything back dùng `pm_undo_run` → `pm_restore`, ghi lại theo từng nguồn, kiểm `pm_ok` (chỉ 0/1 cho năm khóa), đọc lại rồi mới xóa bản lưu. Khi `pmset -g custom` không đọc được gì, `pm_restore` trả lỗi thay vì xóa bản lưu mà không ghi lại (trước đây nó xóa; sửa ở chỗ dùng chung nên Energy mode và Sleep mode cũng được). Energy mode › Reset (`pmset restoredefaults`) xóa luôn bản lưu của năm khóa, như các khóa pmset khác. uninstall.sh liệt kê chúng là "Power & battery › Wake settings".

## 3. Đã kiểm tra ở đâu

- Trên máy này (13.2, Apple silicon, có pin), chỉ đọc: các FACT ở mục 1.
- Trên `pmset` và `sudo` giả (tests/cases/wakeset.sh, kind read): mở màn không ghi gì; `-b` không đụng mục adapter; cảnh báo và "không" không chạy gì; lưu lỗi, ghi lỗi, ghi mà không đổi; giá trị lạ (ở pmset và trong bản lưu); máy để bàn; Intel 10.15 có `proximitywake`; pmset không in gì; thư mục trạng thái có dấu cách, dấu nháy, tiếng Việt và tiếng Trung; Reset; nhãn trong uninstall.sh; không được quyền admin; pmset không đọc được (Undo báo lỗi và giữ bản lưu). tests/cases/putback.sh: R đưa `womp` về đúng giá trị khác nhau theo nguồn.
- **Chưa** ghi thật trên bất kỳ Mac nào; chưa thử Intel, máy để bàn, 10.15–12, 14, 15, 26, 27.
