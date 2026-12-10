# Xác minh: tiến trình hàng đầu — năng lượng theo app, mạng theo tiến trình, bộ nhớ theo app

- Ngày: 2026-12-10. Tính năng A4: sau con số tổng, cho biết app nào đang tốn điện (Vì sao máy không ngủ), giữ RAM (Bộ nhớ) và dùng mạng (Mạng).
- Máy thử: Mac Apple silicon M2 Pro, **macOS 13.2**, có pin, không sudo. Chỉ chạy lệnh **đọc** (`top`, `nettop`, `ps`, `man`); mọi kiểm tra hành vi của macopt chạy trên lệnh giả (tests/fake.sh). Kết quả cục bộ chỉ chứng minh cho 13.2 trên Apple silicon.
- Quy ước: **FACT** = đã chạy hoặc đã đọc tận dòng. **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.
- Code dùng ghi chú này: `top_read`, `top_apps`, `net_top_read` (src/core/metrics.sh), `top_app_row`, `mon_mem_top_draw`, `mon_net_top_draw`, `screen_mon_mem`, `screen_mon_net` (src/screens/monitor.sh), `aw_draw` (src/screens/power.sh). Test: tests/cases/procs.sh.
- Tên tiến trình, app và số liệu thật của máy thử không được chép vào đây hay vào test: fixture dùng tên bịa.

---

## 1. Năng lượng và wakeups: `top -l 2 -s 2 -c d -o power -stats pid,power,idlew,command`

**FACT**
- `man top` (13.2), `-c mode`: "a Accumulative mode … d Delta mode. Count events relative to the previous sample." Danh sách khoá của `-o`/`-stats` trong man 13.2 không có `power` hay `idlew`, nhưng cả hai chạy được trên máy thử.
- Một khoá `-stats` lạ làm top không in gì ngoài `invalid stat: …` và cách dùng (đã thử `pid,foo,command`).
- Tài liệu Firefox (https://source.firefox.dev/docs/performance/activity_monitor_and_top.html, đọc lại trong phiên này): "The POWER column's value is computed by the same formula as the one used for "Energy Impact" by Activity Monitor in Mac OS 10.9"; công thức đó "only factors in CPU usage and wakeup frequency"; "The IDLEW column is the number of "package idle exit" wakeups"; từ 10.10 cột idle wake-ups của Activity Monitor đổi nghĩa.
- Theo bản review A4 (eclecticlight.co, 2026-06-29, đo trên Mac mini M4 Pro, 26.5.1; chưa mở lại trong phiên này): điểm này "is the CPU core power", "doesn't include GPU power", "a relative measure".
- Trên máy thử, `-c d`: mẫu 1 toàn 0.0/0, mẫu 2 là số trong 2 giây. Một lần chạy `-stats pid,power,cpu` ở mẫu 2: POWER bằng đúng %CPU ở cả 6 dòng. Thời gian chạy `-l 2 -s 2 -c d`: 2,8 s với `-n 8`, `-n 40` và không giới hạn (mọi tiến trình).
- Chế độ mặc định (`-c n`) và `-c e`: IDLEW là tổng tích luỹ từ lúc tiến trình chạy (cùng một số qua nhiều lần chạy cách nhau vài giây); ở mẫu thứ hai có khi kèm hậu tố `+` (thấy trong lần đo 60 giây).
- **Khác với bản review:** bản review ghi `-c d` cho một tiến trình IDLEW 21 trong 2 giây. Hôm nay trong cửa sổ 2, 3 và 10 giây **mọi** tiến trình có IDLEW delta 0 (cả `-c e`: không bộ đếm nào nhích trong 3 và 10 giây). Trong cửa sổ 60 giây, `-c d` cho 45 tiến trình khác 0 và `-c e` cho 28 bộ đếm nhích. Lần chạy thật của macopt (2 giây) cho vài app 0,5/s, còn lại 0,0/s.

**INFERENCE**
- Bộ đếm IDLEW trên máy thử tăng theo từng đợt chứ không đều; con số mỗi giây trong 2 giây phần lớn là 0. Đó vẫn là số top đếm được trong lần đo, nên được hiện nguyên, kèm ghi chú "đo trong 2 giây, không phải trung bình lâu dài".
- Cột POWER và IDLEW có từ 10.9 (Firefox dùng chúng) nên có trên 10.15-12.

**UNKNOWN**
- `-o power` và `-stats idlew` trên 10.15-12, 14, 15, 26, 27 (không có trong man). Nếu top từ chối khoá, nó không in mẫu nào: macopt khi đó bỏ hẳn mục năng lượng (không hiện số 0). Cách kiểm tra: chạy lệnh trên trên từng bản.
- Trên Intel, hệ số của `/usr/share/pmenergy` có áp vào cột POWER của top không (máy thử: `kcpu_wakeups 0.0002`, theo bản review).

## 2. Bộ nhớ: `top -l 1 -o mem -stats pid,mem,command`

**FACT**
- Trên máy thử: 0,7 s cho mọi tiến trình (523 dòng); cột MEM dạng `1251M`, `2048K` (chỉ thấy hậu tố K và M). Không thấy `+`/`-` ở `-l 1`.
- `ps -axo pid=,comm=` cho đường dẫn đầy đủ của tệp chạy, có `/<Tên>.app/…` với app; helper nằm trong `…/<App>.app/Contents/Frameworks/<Helper>.app/…`.

- `man top` (13.2): "mem     Physical memory footprint of the process."

**INFERENCE**
- Activity Monitor có thể hiện số khác (bản review nói vậy; chưa so trực tiếp), nên màn hình nói rõ đây là cột MEM của top.

**UNKNOWN**
- Định dạng cột MEM trên 26/27. Hậu tố macopt không biết (khác B, K, M, G, T, có thể kèm `+`/`-`) → dòng đó bị bỏ, không tính là 0; không dòng nào đọc được → không có danh sách.

## 3. Mạng: `nettop -P -L 2 -d -s 1 -n -x -J bytes_in,bytes_out`

**FACT**
- `man nettop` (13.2) có `-n` (không phân giải tên), `-d` ("Delta mode"), `-x` (số đầy đủ, không hậu tố), `-P` (chỉ tóm tắt theo tiến trình), `-s <delay>`, `-L <samples>`, `-J <column name list>`. Theo bản review, các cờ này có cả trong man Mojave 10.14 (https://www.unix.com/man-page/mojave/1/nettop; chưa mở lại trong phiên này).
- Trên máy thử: 1,04 s; 100 dòng; tiêu đề `,bytes_in,bytes_out,` ở dòng 1 và 51; mỗi dòng `<tên>.<pid>,<vào>,<ra>,` (98/98 dòng khớp). Khối 1 là tổng từ lúc tiến trình chạy (vài MB), khối 2 là số trong giây đo (vài KB).
- Không có cột địa chỉ (chỉ hỏi `bytes_in,bytes_out`).

**INFERENCE**
- Tên có thể có dấu chấm và dấu phẩy, nên tách từ bên phải: hai trường số cuối, pid sau dấu chấm cuối.

**UNKNOWN**
- `-J`, `-d`, `-x` trên 14-27 và chi phí CPU trên máy có rất nhiều kết nối.

## 4. Quyết định trong code

1. Một điểm vào chung: `top_read cpu` giữ nguyên lệnh và bộ đọc cũ (TOP_PCT/TOP_CMD, 5 tiến trình, bỏ chính top) cho CPU và Mac chậm hoặc nóng; `top_read power|mem` gọi `top_apps` (bộ đọc awk mới). **Lệch khỏi đính chính 3 của spec** ("tổng quát top_read một lần"): bên trong có **hai** bộ đọc top, không phải một. Lý do: đường cpu cần các dòng đầu (Load Avg, CPU usage) và danh sách theo tiến trình, không theo app, và nơi gọi nó làm phép tính trên TOP_PCT; viết lại nó có nguy cơ làm hỏng CPU và Mac chậm hoặc nóng mà không thêm gì cho người dùng. Đã khai báo; **chờ trưởng nhóm quyết định** chấp nhận hay yêu cầu gộp (đường cpu dùng lại awk ở chế độ theo tiến trình).
2. `top_apps` cộng theo app: một tiến trình thuộc về `<tên>.app` **đầu tiên** trong đường dẫn của nó (`ps -axo pid=,comm=`), nên helper trong bundle cộng vào app; tiến trình ngoài bundle (kể cả XPC hệ thống) không cộng vào app đã khởi chạy nó mà được **cộng theo tên tệp chạy** (một chương trình trùng tên hệt với một app thì chung dòng với app đó): ba tiến trình `node` ở ba đường dẫn khác nhau thành một dòng "node (3)" (số trong ngoặc cho biết đó là tổng; hai ghi chú trên màn hình nói rõ tiến trình ngoài app được cộng theo tên). Lý do giữ theo tên thay vì theo đường dẫn hay pid: tiến trình mà ps không còn thấy chỉ có tên (bị cắt) của top, nên tên là khoá duy nhất dùng được cho mọi dòng; và năm dòng không bị một chương trình chạy nhiều bản (ví dụ `mdworker_shared`) chiếm hết. Tiến trình mà ps không còn thấy giữ tên của top. (Bản đầu ghi "đứng riêng": sai so với code, đã sửa sau review.) Cộng trên **mọi** tiến trình top liệt kê (không cắt ở 10 hay 40: app có nhiều helper sẽ bị tính thiếu). Hiện 5 app cao nhất, số tiến trình đã cộng trong ngoặc khi lớn hơn 1. Bỏ chính top.
3. Năng lượng: chỉ lấy mẫu thứ hai của chế độ delta; phải có đủ hai khối tiêu đề `PID`, thiếu thì không có danh sách (không bao giờ hiện số 0 hay số tích luỹ). Wakeups/giây = tổng IDLEW của app ÷ 2 (khoảng `-s 2`), một chữ số thập phân, hậu tố `+`/`-` được bỏ. Giá trị không đọc được → dòng bị bỏ. Có đủ mẫu mà không dòng nào đọc được (`TOP_OK=2`, ví dụ định dạng cột lạ trên một bản macOS khác) → mục năng lượng và màn danh sách bộ nhớ nói "macOS có trả về số liệu nhưng macopt không đọc được", khác với "lần này macOS không trả về số liệu" (không có mẫu, `TOP_OK=0`); đọc được dòng nhưng mọi điểm bằng 0 → "Không có".
4. Ghi chú của bản sửa lỗi cho cột power (điểm năng lượng của top, không phải watt, có thể khác "Energy Impact") giữ nguyên chữ; thêm một ghi chú ngắn: mỗi dòng cộng các tiến trình của app, điểm chỉ tính CPU, không tính GPU, `/s` là số lần đánh thức CPU khỏi trạng thái nghỉ mỗi giây trong mẫu 2 giây, không phải trung bình lâu dài.
4b. Nếu top không nhận cột `idlew` (khoá lạ: top không in mẫu nào), mục năng lượng biến mất hẳn, trong khi bản 2.0.0 vẫn có danh sách 5 tiến trình theo POWER. Chưa thêm đường lùi (gọi lại không có `idlew`) vì không có bằng chứng bản macOS nào thiếu cột này (INFERENCE: có từ 10.9); nếu CI hay máy khác cho thấy thiếu, đó là chỗ sửa.
5. Bộ nhớ và mạng nằm ở **màn riêng** mở bằng phím 1 từ màn Bộ nhớ / Mạng (tiêu đề nằm ở breadcrumb, ví dụ "Giám sát › App dùng nhiều bộ nhớ nhất"), không chèn vào khung sống. `mon_live` thôi tự làm mới khi số dòng của khung ≥ số dòng cửa sổ. Đếm bằng đúng cách của `mon_live` (harness, 5 dòng mỗi danh sách, đầu trang 7 dòng): khi chèn thẳng (bản thử đầu, đếm phần vẽ ở en 78), phần vẽ Bộ nhớ từ 11 lên 20 dòng và Mạng từ 5 lên 16 dòng, tức khung khoảng 34 và 32 dòng; với cách làm này, Mạng 23 dòng (en 78, vi/zh 50: vẫn tự làm mới trong cửa sổ 24 dòng), Bộ nhớ 27 (en 78) / 28 (vi 50) — đã 25-26 trước khi có tính năng, tức vốn không tự làm mới trong cửa sổ 24 dòng; màn danh sách bộ nhớ 21-22, mạng 23. Mở màn Bộ nhớ hay Mạng không chạy top hay nettop; chỉ khi chọn 1. Màn riêng cũng tự làm mới (bộ nhớ 3 s, mạng 1 s cộng ~1 s của nettop); nettop chạy ngoài cửa sổ 1 giây của tốc độ Tải xuống/Tải lên nên con số đó không bị lệch.
6. Mạng: chỉ khối thứ hai; thiếu khối thứ hai, nettop lỗi hay bị từ chối, hoặc không có lệnh (`command -v nettop`) → "lần này macOS không trả về số liệu", không có danh sách. Khối thứ hai đọc được nhưng không tiến trình nào có byte → nói rõ là không tiến trình nào gửi hay nhận. Dòng có số không phải chữ số bị bỏ. Khối thứ hai có nhưng không dòng nào đọc được (`NTOP_OK=2`) → "macOS có trả về số liệu nhưng macopt không đọc được", không nói "không tiến trình nào gửi hay nhận". Không hiện địa chỉ đích.
7. Báo cáo (Tổng quan › Báo cáo) dùng lại `mon_mem_draw`, phần này không có danh sách app: báo cáo không mang tên app.
8. Tên in ra qua `trunc_text` (cắt bằng "…" cho vừa bề rộng, số tiến trình trong ngoặc giữ sau dấu "…"); ký tự điều khiển (kể cả ESC và tab) đổi thành `?`, nên tên tiến trình không thể ghi chuỗi điều khiển ra terminal. Lệnh được gọi theo tên (`top`, `nettop`, `ps`), không theo đường dẫn tuyệt đối, để test thay được.
9. Chỉ đọc, không sudo, không lưu gì: không có xem trước, hoàn tác hay mục trong "Đưa mọi thứ về như cũ"; không cần token `item_req` (mục cũ vẫn chạy được; phần mới tự ẩn khi lệnh thiếu hoặc không ra mẫu). Không dừng hay thoát tiến trình nào.

## 5. Đã kiểm tra ở đâu

- Trên máy thử (13.2, Apple silicon), chỉ đọc: các lệnh ở mục 1-3, và ba bộ đọc của macopt chạy với top/nettop/ps thật trong một harness (cho 5 app năng lượng, 5 app bộ nhớ, 5 tiến trình mạng; không chép tên ra đây).
- Trên lệnh giả (tests/cases/procs.sh): cộng helper theo app, hai chương trình cùng tên ngoài bundle cộng theo tên, mỗi danh sách 5 dòng cao nhất trong 7-8 nhóm, hậu tố K riêng lẻ đọc theo 1024, tên có ESC và tab hiện thành `?` và không còn byte ESC, tên dài (Latin và tiếng Trung) bị cắt bằng "…" vừa 50 và 78 cột, mẫu không dòng nào đọc được (top và nettop) nói rõ là không đọc được, đường dẫn có khoảng trắng, dấu nháy đơn, tiếng Việt và tiếng Trung, tiến trình ngoài bundle, tiến trình ps không còn thấy, thứ tự, bỏ top, giá trị lạ, chỉ một mẫu, top lỗi, lệnh CPU không đổi, hậu tố K/M/G/+/-, hậu tố lạ, nettop: khối hai, tách pid ở dấu chấm cuối, tên có dấu phẩy, không có byte, một khối, bị từ chối, không có lệnh; màn Bộ nhớ và Mạng không chạy top/nettop khi mở, phím 1 rồi Enter quay lại; báo cáo không có tên app; en/vi/zh vừa 50 cột không bị cắt. Đã cố ý làm hỏng (đọc mẫu 1, bỏ gộp .app, tách pid ở dấu chấm đầu, đọc khối tích luỹ của nettop, bỏ `-c d` và phép chia 2; sau review thêm: bỏ đổi ký tự điều khiển, bỏ giới hạn 5 dòng của nettop và của top_apps, K = 1000, bề rộng cắt tên W + 20): test thất bại ở mỗi lần.
- Chưa chạy trên Intel, trên macOS khác 13.2, hay trên máy có rất nhiều kết nối.
