# Xác minh: mức áp lực nhiệt (thermal pressure) không cần root, cho Nhiệt độ, Kiểm tra nhanh và Mac chậm hoặc nóng

- Ngày: 2026-12-10. Tính năng B3: hiện mức áp lực nhiệt mà macOS báo cho các app, thay cho dòng "macOS không báo mức nhiệt" trên Apple silicon.
- Máy thử: Mac Apple silicon M2 Pro, **macOS 13.2**, có pin, không sudo. Chỉ chạy lệnh **đọc**; mọi kiểm tra hành vi của macopt chạy trên lệnh giả (tests/fake.sh). Kết quả cục bộ chỉ chứng minh cho 13.2 trên Apple silicon.
- Quy ước: **FACT** = đã chạy hoặc đã đọc tận dòng. **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.
- Code dùng ghi chú này: `therm_read`, `therm_press_read` (src/core/metrics.sh), `therm_lvl`, `therm_rows`, `mon_therm_draw` (src/screens/monitor.sh), `qc_draw` (src/screens/overview.sh). Test: tests/cases/therm.sh.

---

## 1. Nguồn mức áp lực nhiệt: `notifyutil -g com.apple.system.thermalpressurelevel`

**FACT**
- SDK `libkern/OSThermalNotification.h` (MacOSX13.3.sdk) khai báo `kOSThermalNotificationPressureLevelName`, `__OSX_AVAILABLE_STARTING(__MAC_10_10, …)`, và trên macOS các mức `kOSThermalPressureLevelNominal = 0`, `Moderate` (1), `Heavy` (2), `Trapping` (3), `Sleeping` (4). Trên iOS thang khác (0, 10, 20, 30, 40, 50).
- In giá trị hằng đó bằng một chương trình C nhỏ biên dịch với SDK (đã xoá ngay sau khi chạy): `com.apple.system.thermalpressurelevel`.
- `/usr/bin/notifyutil` có trên 13.2. `man notifyutil` (13.2): `-g key  Get state value for key`; "a notification key and its associated state variable only exist when there are one or more current registrations for that key"; `notifyutil -s foo.bar 123 -g foo.bar` "will print foo.bar 0 unless foo.bar is registered by some other process". `man 3 notify` (13.2, `notify_get_state`): "The default value of a state variable is zero."
- Trên máy thử: `notifyutil -g com.apple.system.thermalpressurelevel` → `com.apple.system.thermalpressurelevel 0` (exit 0). Một khoá bịa `com.example.never.posted.zz9` → cũng `0`. Đối chứng dương: `notifyutil -g com.apple.system.powermanagement.SystemLoadAdvisory` → `2`, khớp `combined level = OK` của `pmset -g sysload` (IOPMLib.h: Bad = 1, OK = 2, Great = 3). Vậy notifyutil đọc được trạng thái khác 0 do tiến trình khác post.
- SDK `Foundation/NSProcessInfo.h`: `thermalState` "On systems where thermal state is unknown or unsupported … always NSProcessInfoThermalStateNominal".
- Theo bản review B3 (chưa mở lại trang trong phiên này): MacThrottle (https://github.com/angristan/MacThrottle, macOS 15+) đọc cùng khoá bằng `notify_get_state`, không root, và coi Heavy là "Active throttling".

**INFERENCE**
- Mức 0 không phân biệt được "Nominal thật" với "không ai post khoá này": cả notifyutil, `notify_get_state` lẫn NSProcessInfo đều trả 0 trong hai trường hợp (bản review B3 đã thử helper C: kết quả giống hệt khoá bịa). Không tìm thấy nguồn không root nào phân biệt được.
- "Heavy trở lên = macOS đang hạ hiệu năng vì nhiệt" suy ra từ tên mức và cách MacThrottle dùng; chưa thấy tài liệu Apple nói thẳng như vậy.

**UNKNOWN**
- Khoá có thật sự lên 1-4 khi Apple silicon bị giới hạn: cần chạy tải nặng trên một MacBook Air M1/M2 (không quạt) và so với `sudo powermetrics --samplers thermal` ("Current pressure level"). Trên máy thử chưa thấy giá trị khác 0.
- Intel (có hoặc không T2) có post khoá này không. Cách kiểm tra: `notifyutil -g com.apple.system.thermalpressurelevel` khi đang tải nặng trên Intel 10.15 và 26.
- Có còn `notifyutil` và khoá này trên 10.15-12, 14, 15, 26, 27 không (header có từ 10.10; MacThrottle chạy 15+). Code chỉ gọi khi `command -v notifyutil` thấy lệnh.

## 2. Dòng chứng thực: phần nhiệt của System Load Advisory (`pmset -g sysload`)

**FACT**
- SDK `IOKit/pwr_mgt/IOPMLib.h`: `kIOSystemLoadAdvisoryThermalLevelKey` ("ThermalLevel"); giá trị `kIOSystemLoadAdvisoryLevelGreat`/`OK`/`Bad`; mức tổng là mức thấp nhất của user, battery và thermal; ý nghĩa là thời điểm tốt hay không để chạy việc không gấp.
- Trên máy thử `pmset -g sysload` in `combined level = OK`, `- user level = OK`, `- battery level = Great`, `- thermal level = Great`.

**INFERENCE**
- Đây là lời khuyên về việc chạy nền, thô (ba mức) và không nói CPU có bị giới hạn hay không, nên chỉ làm dòng phụ: chỉ hiện khi khác Great (OK hoặc Bad, màu vàng); Great không chứng minh gì nên không hiện, đỡ một dòng; không bao giờ dùng để báo "không bị giới hạn".

## 3. `pmset -g therm` trên Apple silicon

**FACT**
- Trên máy thử chỉ in ba dòng `Note: No thermal warning level has been recorded`, `… performance warning level …`, `… CPU power status …`, không có `CPU_Speed_Limit`. Code từ bản sửa f3ef12d coi đó là "không rõ" (THERM_OK=2), không xanh.

**UNKNOWN**
- Trên Apple silicon `pmset -g therm` có bao giờ in mức cảnh báo khác không.

## 4. Quyết định trong code

1. `therm_press_read` gọi `notifyutil` theo tên (không phải `/usr/bin/notifyutil`), chỉ khi `command -v notifyutil` thấy; nhận dòng có cột 1 đúng tên khoá và cột 2 chỉ gồm chữ số (tối đa 3, xem quyết định 2); dòng của khoá khác in trước đó bị bỏ qua. Không có lệnh, lệnh lỗi, bị từ chối, in dạng khác hoặc không phải số → không có mức (màn hình giữ dòng "macOS không báo mức nhiệt").
2. Chỉ nhận tối đa 3 chữ số (dòng "mức N, macopt chưa biết" vừa 50 cột). Mức 0-4 hiện như lời của macOS: "macOS báo Nominal" (en "macOS reports Nominal", zh "macOS 报告 Nominal"), tên mức giữ nguyên chữ của macOS (Nominal, Moderate, Heavy, Trapping, Sleeping, giống chữ powermetrics in), không dịch, để khớp với màn chi tiết powermetrics. Cách ghi này có ở cả Nhiệt độ lẫn Kiểm tra nhanh, nên Kiểm tra nhanh (không có ghi chú) cũng không trình bày mức 0 như một sự thật về máy. Đo bằng tools/width.py: vừa 50 cột ở cả ba ngôn ngữ. Số khác (ví dụ 7, hay 30 theo thang iOS) hiện "mức N, macopt chưa biết", màu trung tính, không kết luận gì.
3. Màu: Nominal trung tính (không bao giờ xanh), Moderate và Heavy vàng, Trapping và Sleeping đỏ.
4. THERM_OK = 0 (bị chậm vì nhiệt: Kiểm tra nhanh có lời khuyên, Mac chậm hoặc nóng có dòng "CPU đang bị giảm tốc do nóng") chỉ khi mức ≥ 2, trên mọi chip. Moderate chỉ hiện vàng, không tính là giảm tốc. Nominal không bao giờ biến "không rõ" thành "bình thường".
5. Intel: `CPU_Speed_Limit` vẫn là nguồn chính; dòng áp lực nhiệt chỉ thêm khi mức khác Nominal.
6. Mức cao nhất trong phiên (`THERM_PEAK`) cập nhật trong bộ thu (chạy ở shell chính), vì phần vẽ của `mon_live` chạy trong subshell. Dòng "Đỉnh phiên này" (en "Peak this session", zh "本次运行峰值") chỉ hiện ở màn Nhiệt độ, khi đã thấy mức ≥ 1 kể từ lúc mở macopt và mức đó cao hơn mức hiện tại (bằng nhau thì dòng này chỉ lặp lại dòng trên).
7. Một ghi chú ngắn dưới các dòng ở màn Nhiệt độ: Heavy trở lên là macOS hạ hiệu năng, và Nominal không chứng minh máy chạy hết tốc độ; chỉ hiện khi có dòng mức. Giữ ngắn, và dòng khuyến nghị lẫn dòng đỉnh chỉ hiện khi nói thêm được điều gì, vì `mon_live` thôi tự làm mới khi khung cao hơn cửa sổ; phần giải thích dòng khuyến nghị nhiệt và dòng đỉnh nằm ở ghi chú nghiên cứu này thay vì trên màn hình.
8. Dòng xanh "Không bị giới hạn do nhiệt" chỉ hiện khi THERM_OK cuối cùng là 1: Intel 100 % (hoặc mức cảnh báo 0) mà áp lực là Heavy thì chỉ hiện dòng áp lực, không hiện xanh bên cạnh lời khuyên "CPU đang bị giảm tốc".
9. Không cần sudo, không thay đổi gì, không lưu gì: không có xem trước, hoàn tác hay mục trong "Đưa mọi thứ về như cũ"; không cần token `item_req`. `sudo -n powermetrics` tuỳ chọn giữ nguyên.

## 5. Đã kiểm tra ở đâu

- Trên máy thử (13.2, Apple silicon), chỉ đọc: các lệnh ở mục 1-3.
- Trên lệnh giả (tests/cases/therm.sh và một harness riêng): mức 0-4, 7, 30, chữ, số quá dài, không có lệnh, bị từ chối, dạng in khác, pmset lỗi, Intel 100 % và 70 %, sysload Great/OK/Bad/chữ lạ, dòng của khoá khác in trước, mức cao nhất qua subshell, Kiểm tra nhanh vẽ bằng `qc_draw` thật, bề rộng 50 cột ở en/vi/zh. Không chạy trên Intel, trên macOS khác 13.2, hay khi máy thật sự nóng.
