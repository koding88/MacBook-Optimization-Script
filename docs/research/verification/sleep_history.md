# Xác minh: lịch sử ngủ, các lần thức và hao pin (Power › Lịch sử ngủ)

Ngày xác minh: 2026-12-10. Mục: `2|K_it_sleeplog||K_it_sleeplog_d|screen_sleeplog` (src/menu.sh), mã ở `src/screens/power.sh` (`slg_*`, `screen_sleeplog`) và `wake_explain` ở `src/core/power.sh`.

Cách đọc:
- **FACT**: đã chạy lệnh chỉ đọc trên máy local hoặc đọc trực tiếp nguồn.
- **INFERENCE**: suy luận từ FACT, chưa kiểm chứng trực tiếp.
- **UNKNOWN**: chưa đủ bằng chứng; có ghi phép thử cần làm.

Máy local duy nhất: MacBook Pro Apple silicon M2 Pro, có pin, macOS 13.2. Chỉ chạy lệnh chỉ đọc, không sudo. Mọi tên, giờ và giá trị trong test và trong ghi chú này là bịa theo đúng dạng dòng thật; dữ liệu thật của máy (tên báo thức, giờ giấc) không rời máy.

---

## 1. Nguồn dữ liệu

### FACT (máy local, 13.2)
- `pmset -g log` chạy không sudo, mã thoát **0**, trong khoảng 0,01 giây, in đúng một dòng `Error - no messages found in PM ASL data store at: /var/log/powermanagement`. Các tệp `/private/var/log/powermanagement/*.asl` đều 80 byte. Vì mã thoát là 0, macopt không dựa vào mã thoát mà dựa vào việc có dòng ngủ/thức hay không.
- `log show --last 7d --style compact --predicate '<truy vấn ở mục 2>'` chạy không sudo, mã thoát 0, **khoảng 13–15 giây** (đo: 13,0 s cho `--last 48h`, 14,6 s cho `--last 7d`). Thời gian gần như không đổi theo khoảng `--last`, nên macopt đọc 7 ngày: lấy được hết những gì log còn giữ mà không chậm hơn.
- Lần đo này, dòng cũ nhất còn lại của powerd (cả `sleepWake` lẫn `battery`) cách đó khoảng 2 ngày, và mốc cũ nhất trôi dần theo giờ (đo lại vài giờ sau thì mốc đã lùi lên). Spec ghi lịch sử pin ngắn hơn lịch sử ngủ một ngày; lần đo này hai mốc trùng nhau. Màn hình vì vậy luôn in **hai mốc riêng** ("Dữ liệu ngủ từ", "Dữ liệu pin từ"), tính từ chính dữ liệu đọc được, và không hứa "tuần trước".
- `pmset -g sched` chạy không sudo, in `Scheduled power events:` rồi từng dòng ` [n]  wake at <ngày giờ> by '<chủ>'`. Màn hình in tên sự kiện (`wake`, `wakepoweron`, `shutdown`…) và phần sau `at` **như pmset in**, kể cả chữ `by` tiếng Anh, ở cả ba ngôn ngữ: đó là đầu ra của lệnh, không phải chữ của macopt. Riêng ngày thì đổi thứ tự: pmset in tháng/ngày/năm (`pmset.c`/`pmset.m` của Apple: năm hai chữ số đến macOS 12, bốn chữ số từ macOS 13), macopt in ngày/tháng/năm như mọi màn hình khác. Tên chủ hẹn dài hơn cột thì xuống dòng riêng, ngắt theo ký tự, không bị cắt bớt. Tên chủ hẹn trải hai dòng chỉ hiện dòng đầu.
- `pmset -g custom` có `powernap`, `womp`, `tcpkeepalive` trong cả mục `Battery Power:` lẫn `AC Power:`; màn hình đọc chúng qua `pm_read`/`pm_val`/`pm_secs_rows` có sẵn, hiện khóa nào có mặt **ở bất kỳ mục nào** (không dùng `pm_has`, vì hàm này chỉ đọc mục đầu tiên). INFERENCE: có máy chỉ ghi `womp` dưới `AC Power:`; khi đó dòng ghi "Khi dùng pin: Không rõ · Khi cắm sạc: …", vì pmset không cho biết giá trị khi dùng pin.

### FACT (nguồn ngoài)
- Diễn đàn Apple, thread 787549 (MacBook Air M4, 2025; trang **không ghi phiên bản macOS**): `pmset -g log` có dòng
  `2025-06-10 17:10:35 -0700 DarkWake            	DarkWake from Deep Idle [CDNP] : due to smc.70070000 wifibt SMC.OutboxNotEmpty/ Using BATT (Charge:94%) 5 secs`
  và `... Sleep               	Entering Sleep state due to 'Maintenance Sleep':TCPKeepAlive=active Using Batt (Charge:90%) 14 secs`. Cột loại (`Sleep`, `DarkWake`, `Wake Requests`, `WakeDetails`…) được đệm khoảng trắng rồi một tab. Có cả `BATT` lẫn `Batt`. Nguồn: https://developer.apple.com/forums/thread/787549
- DTS Apple: unified log giữ theo dung lượng và TTL, không theo số ngày cố định. Nguồn: https://developer.apple.com/forums/thread/813266. Vì vậy câu "macOS chỉ giữ các dòng này vài ngày" (`K_slg_keep`) chỉ hiện khi nguồn là unified log; kho của `pmset -g log` giữ bao lâu thì UNKNOWN, nên với nguồn đó màn hình không nói gì về thời gian giữ.

### UNKNOWN
- Dạng dòng `Wake from … [CDNVA]` trong `pmset -g log`: thread 787549 không có dòng thức đầy đủ. macopt dùng cùng luật với unified log; nếu không ghép được kỳ ngủ nào từ `pmset -g log` thì đọc tiếp unified log. **Đường `pmset -g log` chỉ được thử trên dòng bịa theo dạng của thread, chưa trên Mac thật.**
- Vì sao `pmset -g log` rỗng trên máy này, và điều đó phổ biến đến đâu.
- `log show` với user không phải admin (man log chỉ ghi chung "Some commands require root privileges"). Nếu lệnh lỗi, màn hình hiện thẻ "Thất bại" kèm các dòng lỗi.
- Thời gian `log show` trên Mac Intel hoặc máy cũ; thời gian giữ dòng của powerd trên máy khác.
- Subsystem/category của powerd và câu chữ trên 10.15–12, 14, 15, 26, 27 và trên Intel. Nếu khác, màn hình nói "không thấy dòng nào macopt hiểu được", không đoán.

## 2. Truy vấn unified log

```
subsystem == "com.apple.powerd" AND (category == "sleepWake" OR category == "battery")
AND (eventMessage BEGINSWITH "Entering " OR eventMessage CONTAINS "Wake from " OR eventMessage CONTAINS " Capacity:")
```

FACT (máy local): chỉ lọc theo subsystem và category thì 48 giờ ra hàng chục nghìn dòng (gần hết là `Request user active from kernel driver`); thêm điều kiện trên `eventMessage` còn vài trăm dòng, cùng thời gian chạy. Truy vấn có điều kiện `eventMessage` nhưng không lọc category thì kéo theo cả dòng `pmSettings` nhiều dòng (một từ điển cài đặt): vì vậy có lọc category, và bộ phân tích chỉ nhận dòng bắt đầu bằng ngày giờ.

Các dạng câu thấy trong 48 giờ (số đã thay bằng N, lý do chỉ ghi loại):

| Dòng | Ý nghĩa trong macopt |
|---|---|
| `Entering Sleep state due to '<lý do>'` (Maintenance, Idle, Clamshell, Software Sleep pid=N, Notification Wake Back to Sleep) | bắt đầu ngủ nếu đang thức; trong lúc ngủ thì bỏ qua |
| `Entering DarkWake state due to '<lý do>'` (Clamshell Sleep, Notification Wake Back to Sleep) | từ thức sang DarkWake (ví dụ gập nắp khi đang cắm sạc): bắt đầu ngủ nếu đang thức; ngay sau một lần thức thật thì biến lần thức đó thành thức ngắn |
| `DarkWake from Deep Idle [CDN] : due to <nguồn>` | thức ngắn trong lúc ngủ, đếm theo lý do |
| `Wake from Deep Idle [CDNVA] : due to <nguồn>` | thức thật |
| `DarkWake to FullWake from Deep Idle [CDNVA] : due to Notification` / `UserActivity Assertion` | thức thật (màn sáng) |
| `Battery capacity change posted(0x…). Capacity:N Source:Batt|AC` | mức pin, kèm nguồn điện |

**Sửa spec:** spec (sửa chữa 2) ghi không thấy `DarkWake to FullWake` trong dữ liệu; lần đo này thấy vài dòng như vậy trong 48 giờ, và có kỳ gập nắp kết thúc bằng dòng này. Spec cũng không nhắc `Entering DarkWake state`.

## 3. Luật ghép kỳ ngủ (quyết định)

- Kỳ ngủ bắt đầu ở dòng `Entering … state` đầu tiên khi đang thức; kết thúc ở dòng thức thật (`[CDNVA]`) **không** có `Entering … state` theo sau trong vòng 60 giây. Thức thật mà ngủ lại trong 60 giây (thông báo làm sáng màn rồi tắt) được đếm là một lần thức ngắn với lý do của nó.
- Log bắt đầu giữa một kỳ ngủ (dòng ngủ/thức đầu tiên là DarkWake, là `Entering … 'Maintenance Sleep'` / `'… Back to Sleep'`, hoặc là một lần thức thật mà máy ngủ lại trong 60 giây; hai loại đầu chỉ xảy ra khi máy đã ngủ): kỳ đó không có giờ bắt đầu thật, nên bị bỏ đến lần thức thật của nó, và màn hình nói ra. Lý do: dòng cũ trôi khỏi log theo giờ, nên mốc cắt thường rơi vào giữa đêm; nếu coi `Maintenance Sleep` đầu log là giờ ngủ thì kỳ đó sẽ có giờ bắt đầu, thời lượng và % đầu sai.
- Dòng thức thật khi không có kỳ ngủ mở (log bắt đầu lúc máy đang thức) bị bỏ qua.
- Kỳ ngủ dưới 5 phút không liệt kê, chỉ đếm (dữ liệu thật có các cặp Idle Sleep/Wake cách nhau vài giây đến khoảng một phút rưỡi).
- Máy khởi động lại giữa kỳ ngủ (khởi động lại, sập, mất điện): kỳ đó không có dòng thức, nên không liệt kê, chỉ đếm; dòng ngủ sau đó bắt đầu một kỳ mới. FACT (mã nguồn PowerManagement của Apple, `PMConnection.m`): powerd chỉ ghi dòng thức cho kỳ ngủ mà chính tiến trình đó đã ghi lúc bắt đầu. Dấu của một lần khởi động: trong `pmset -g log` là dòng loại `Start` (`powerd process is started`), powerd ghi mỗi lần chạy, cùng dạng từ 10.15 đến 26; trong unified log là số tiến trình của powerd đổi (có thể trùng lại), và riêng lần cuối là `kern.boottime`. Không thêm `eventType == timesyncEvent` vào truy vấn để lấy dấu khởi động của chính log: FACT (máy local) tìm kèm dấu đó mất 112 giây thay vì 11–15 giây. Chưa thấy một lần khởi động lại thật nào trong log thật.
- Kỳ ngủ cuối không có dòng thức: không liệt kê, màn nói rõ.
- Liệt kê tối đa 12 kỳ, mới nhất trước; số kỳ cũ hơn bị bỏ được nói ra.
- Thời lượng tính bằng `date -j` trên giờ địa phương của dòng đầu và cuối (đúng cả khi đổi giờ mùa hè); so khoảng 60 giây và 10 phút dùng phép tính lịch không fork (sai tối đa 1 giờ đúng đêm đổi giờ, chỉ ảnh hưởng luật ghép).

Đối chiếu trên dữ liệu thật 48 giờ của máy local (chỉ xem trên máy, không chép ra ngoài): mọi kỳ bộ phân tích liệt kê khớp với dòng log khi đọc tay, gồm hai đêm gập nắp; các cặp ngủ/thức vài giây bị gộp vào số "dưới 5 phút". Có đêm hàng trăm dòng `DarkWake from … wifibt bluetooth-pcie/` mà pin chỉ giảm vài %: macopt chỉ đếm, không dán nhãn "bất thường". Chạy cả màn hình (lựa chọn 1) trên log thật của máy: ra bảng như trên, không dòng nào quá 50 cột.

## 4. Phần trăm pin (quyết định)

- powerd đăng mức pin (số nguyên) khi nó đổi và khi đổi nguồn điện (FACT: có dòng `Source:AC` cùng giây với DarkWake do `USB-C_plug`). Đầu kỳ = dòng pin cuối trước khi ngủ. Cuối kỳ = dòng đầu tiên trong 10 phút sau khi thức nếu nó là `Source:Batt`, hoặc cùng giây với dòng thức và là dòng AC đầu tiên (sạc được cắm đúng lúc mở nắp); nếu không, dòng cuối cùng được đăng trong lúc ngủ (trong một DarkWake, hoặc lúc cắm sạc).
- Dòng đầu kỳ là AC, hoặc có dòng AC giữa hai dòng: hiện "có cắm sạc", không hiện %. Dòng cuối kỳ là AC (sạc được cắm trong lúc ngủ, ví dụ cắm sạc làm máy thức): hiện "90% → 85%, rồi cắm sạc", vì con số dừng ở lúc cắm, không phải lúc thức. Thiếu một trong hai dòng: hiện "?".
- Không hiện %/giờ (một bước 1% trên 15 giờ không phải tốc độ chính xác). Bảng %/giờ theo ngày (candidates[4]) hoãn theo spec.
- Mac không có pin (PLAT_BATT=0): không có cột % và không có dòng "Dữ liệu pin từ".

## 5. Lý do thức

`wake_explain` thêm, **sau** các mẫu có sẵn (để "lid/UserActivity" vẫn là mở nắp, "rtc spu_queue_overflow/Maintenance" vẫn là hẹn giờ):
- `AOP.` hoặc `spu_queue_overflow` → "Cảm biến luôn bật (chưa rõ, thường không chỉnh được)": Apple không có tài liệu.
- `Notification` → "Một thông báo"; `UserActivity` → "Bạn dùng máy".
- Lý do không khớp mẫu nào trong bảng lịch sử → "Khác (không có tài liệu)". `WakeDetails: <private>` không được truy vấn.

Sửa sau review: `UserActivity` ban đầu ghi "Bạn dùng máy". INFERENCE: một tiến trình có thể tự khai báo hoạt động người dùng (`IOPMAssertionDeclareUserActivity`), ví dụ để sáng màn cho một thông báo, nên dòng `UserActivity Assertion` không chứng minh người dùng đã chạm máy. Chữ hiện nay chỉ nói điều đã biết: "Hoạt động được báo là của người dùng" / "Activity reported as the user's" / "系统报告的用户活动".

## 6. Quyết định khác

- Không có gì để hoàn tác: chỉ đọc, không lưu, không gửi. Không đụng restore.sh, Quick optimize, uninstall.sh.
- Mở màn hình chỉ đọc `pmset -g custom` và `pmset -g sched` (tức thì). Đọc lịch sử nằm sau lựa chọn `1` ghi "khoảng 15 giây", qua `task_run` (có spinner), rồi phân tích `$TASK_LOG` trong shell chính (task_run chạy bước ở tiến trình con nền).
- Gọi `log` theo tên như các lệnh khác của macopt (pmset, sysctl…), để fake của test chặn được. INFERENCE: nếu PATH của user có một `log` khác đứng trước `/usr/bin`, đầu ra sẽ không khớp và màn nói không thấy dòng nào.
- Mỗi chuỗi lý do chỉ được `wake_explain` giải thích một lần (bộ nhớ đệm), và cả log được đọc trong một lượt awk, nên phân tích không fork theo dòng.
- FACT (máy local, trên dữ liệu bịa): một `pmset -g log` bịa 16.912 dòng (56 đêm, mỗi đêm 150 DarkWake, theo dạng thread 787549): `slg_parse` 0,3 s. Bản trước đọc bằng mảng của bash, mất hơn 5 s, và thời gian tăng nhanh hơn số dòng (bash 3.2 đi từ đầu mảng đến phần tử cần đọc). Một `pmset -g log` thật dài cỡ đó trên máy nào: UNKNOWN.
- Bộ lọc dòng dùng `grep -a`: FACT (man grep, macOS 13.2) BSD grep gặp byte nhị phân thì chỉ in "Binary file ... matches"; trước khi sửa, một byte NUL bất kỳ trong log làm màn hình nói không thấy dòng nào. Test có một dòng chứa NUL.
- Đọc thành công không ghi History (giống Network quality khi thành công); lỗi `log show` ghi History với mã lỗi qua `act_result`.
- Không token cho mục: mọi Mac đều có hai log này; nơi không có dòng nào hiểu được, màn hình nói thẳng.

## 7. Đã kiểm ở đâu

- Máy local (13.2, M2 Pro, có pin): các lệnh ở mục 1 và 2 chạy thật (chỉ đọc); bộ phân tích chạy trên bản chụp 48 giờ thật (mục 3).
- Test `tests/cases/sleeplog.sh` (kind: read): chạy trên fake `pmset` và fake `log` với dòng bịa, cả hai nguồn, không pin, log rỗng, log có byte NUL, log bắt đầu bằng DarkWake / `Maintenance Sleep` / `Notification Wake Back to Sleep`, `womp` chỉ có dưới `AC Power:`, câu về thời gian giữ chỉ với unified log, `pmset -g log` lỗi rồi `log` lỗi (thẻ "Thất bại" chỉ mang lỗi của `log`).
- Chưa kiểm: Mac Intel (10.15 hoặc 12), Mac 14/15, Mac 26 và 27 Apple silicon, user không phải admin, một Mac có `pmset -g log` không rỗng.

## Nguồn

- https://developer.apple.com/forums/thread/787549
- https://developer.apple.com/forums/thread/813266
- man pmset, man log (macOS 13.2)
