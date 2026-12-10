# Mục thêm của Xcode: DeviceSupport cũ, Archives, runtime Simulator

- Ngày kiểm tra: 2026-12-10. Phạm vi: Dọn dẹp › Cache công cụ lập trình › phím `x` "Mục thêm của Xcode" (`src/screens/clean_cache.sh`, các hàm `dc_xe*`).
- Phương pháp: đọc mã hiện có (đường ống Thùng rác `cf_*` trong `src/screens/clean_files.sh`, `cl_trash` trong `src/core/clean.sh`), đọc các bài trên Apple Developer Forums và trợ giúp Xcode (URL bên dưới), chạy vài lệnh **chỉ đọc** trên máy kiểm tra (Apple silicon, **macOS 13.2**, có pin, không sudo), và một test `kind: read` chạy trên lệnh giả và một thư mục home giả (`tests/cases/xcextras.sh`). Không chuyển thư mục thật nào vào Thùng rác, không chạy `simctl` thật.
- Quy ước: **FACT** = đã thấy trực tiếp (URL, dòng mã hoặc output trên máy kiểm tra). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.

---

## 0. Máy kiểm tra

**FACT**
- `ls ~/Library/Developer` → "No such file or directory"; `xcode-select -p` → `/Library/Developer/CommandLineTools`; `xcrun --find simctl` → `xcrun: error: unable to find utility "simctl"`. Máy chỉ có Command Line Tools, không có Xcode.
- Vì vậy trên máy này phím `x` bị làm mờ ("không có gì") và không đo hay thử được gì với thư mục thật. Mọi hành vi bên dưới chỉ được thấy trên lệnh giả.

## 1. DeviceSupport cũ

**FACT**
- Mã trước tính năng này chỉ có DerivedData (`dc_rm_dd`) và `xcrun simctl delete unavailable`; không có DeviceSupport, Archives hay runtime (grep `src`).
- `cl_roots` (`src/core/clean.sh`) chỉ cho xoá hẳn trong Caches, Logs và DerivedData, nên các thư mục này phải đi đường Thùng rác (`cl_trash`, Finder, Đặt lại được).

**INFERENCE**
- Mỗi thư mục con của `~/Library/Developer/Xcode/<nền tảng> DeviceSupport` là ký hiệu Xcode chép từ một phiên bản hệ điều hành của thiết bị đã cắm. Xoá thì Xcode chép lại ở lần kết nối sau (chậm) và trước lúc đó nhật ký lỗi của phiên bản ấy không giải mã ký hiệu được. Màn hình nói điều này trước câu hỏi.

**Quyết định**
- "2 bản mới nhất mỗi nền tảng" được hiểu là **2 thư mục có thời điểm sửa (`stat -f %m`) gần nhất** trong mỗi thư mục `*DeviceSupport`, không đọc số phiên bản từ tên: tên thư mục khác nhau giữa các bản Xcode (có bản thêm mã máy như `iPhone15,2 18.2 (22C152)`) và dạng với iOS 17+ là UNKNOWN. Thiết bị cũ cắm lại gần đây thì thư mục của nó được đánh dấu: thiên về cảnh báo, không bao giờ chọn sẵn.
- Đánh dấu (CF_M, vàng) chỉ là cảnh báo; mặc định không chọn gì. Khi một thư mục được đánh dấu nằm trong các mục đã chọn, màn xác nhận thêm câu cảnh báo thiết bị.
- Liên kết (symlink) không được liệt kê và không được đi theo: thư mục `*DeviceSupport`, `Archives` hay thư mục ngày là liên kết thì bị bỏ qua (dòng bị làm mờ "là liên kết, không theo"). `cl_trash` vốn đã từ chối liên kết.
- Ngay trước khi chuyển, kiểm lại Xcode, Simulator, `xcodebuild`, `xctest` (`dc_xcode_busy`); không đọc được danh sách ứng dụng đang chạy thì coi như đang chạy và dừng.

**UNKNOWN**
- Cấu trúc thư mục DeviceSupport với thiết bị iOS 17+/CoreDevice trên Xcode 15–27. Cách kiểm tra: `ls ~/Library/Developer/Xcode/*DeviceSupport` trên Mac có Xcode 16/26/27 đã cắm iPhone.

## 2. Archives

**FACT**
- Chỉ quét `~/Library/Developer/Xcode/Archives/<ngày>/<tên>.xcarchive` (`find -P`, độ sâu 2, chỉ thư mục có đuôi `.xcarchive`; thư mục khác trong thư mục ngày bị bỏ qua, `tests/cases/xcextras.sh` kiểm tra điều này).
- Nhãn "có dSYM" chỉ hiện khi thư mục `dSYMs` trong archive là thư mục thật (không phải liên kết) và có ít nhất một mục; nếu không, nhãn là "không có dSYM". macopt không nói điều nó không đọc.

**INFERENCE**
- Mỗi archive chứa ứng dụng đã build và thường có dSYM (bản build với `DEBUG_INFORMATION_FORMAT=dwarf` có thể không có). Sau khi dọn sạch Thùng rác thì báo cáo lỗi của bản đó không giải mã ký hiệu được và không xuất/tải lên lại được. Vì vậy **mọi** archive được đánh dấu, và màn xác nhận in cảnh báo màu đỏ trước câu hỏi (`cf_confirm` nhận thêm tham số màu; khi có tham số thứ hai, kể cả rỗng như lúc tắt màu, cảnh báo vẫn là một dòng có chấm chứ không phải ghi chú; không truyền thì vẫn là ghi chú như trước).

**UNKNOWN**
- Khoá cài đặt của vị trí Archives tuỳ chỉnh (Xcode › Settings › Locations). macopt không đoán: chỉ quét thư mục mặc định và màn hình nói vậy.

## 3. Runtime Simulator

**FACT** (đã mở trang ngày 2026-12-10)
- Forum 837906: người hỏi (07/2026) viết "When I try to delete those through Xcode Settings -> Components under Other Installed Platforms, it looks like they are deleted, but after restarting my Mac, they simply return."; người trả lời (09/2026, Xcode 26 và 27) viết "Using `xcrun simctl runtime delete <SpecificSimRuntime>` will not work, as it will always be mounted back after reboot." và chỉ ra runtime nằm trong `/System/Library/AssetsV2/com_apple_MobileAsset_iOSSimulatorRuntime/`, được SIP bảo vệ. https://developer.apple.com/forums/thread/837906
- Trợ giúp Xcode "Download and install simulator runtimes": runtime nằm ở ngăn Simulators của Components trong cài đặt Xcode (trang này nói về tải, cài, cập nhật; không có bước xoá). https://help.apple.com/xcode/mac/current/en.lproj/deva7379ae35.html
- Tên ngăn đổi theo phiên bản Xcode. Ghi chú phát hành Xcode 15.4 viết "check Xcode Settings → Platforms to ensure that the simulator runtime you would like to use is still installed" (https://developer.apple.com/documentation/xcode-release-notes/xcode-15_4-release-notes); ghi chú Xcode 16.2 viết "download … the iOS 18.3 Simulator Runtime from Xcode > Settings > Components" (https://developer.apple.com/documentation/xcode-release-notes/xcode-16_2-release-notes). Vì vậy câu chữ ghi "Components (Platforms ở Xcode cũ hơn)".

**Theo bản review của spec hoặc tóm tắt tìm kiếm, chưa mở lại trang** (không tính là FACT ở đây)
- Forum 817922 (03/2026): kỹ sư Apple khuyên không dùng sudo với simctl ("Using sudo operates on root's sims, not yours"). https://developer.apple.com/forums/thread/817922
- Forum 812992: runtime mồ côi trong `/System/Library/AssetsV2` bị SIP chặn. https://developer.apple.com/forums/thread/812992
- Dạng output của `xcrun simctl runtime list` (`== Disk Images ==`, `-- iOS --`, một dòng mỗi runtime, dòng `Total Disk Images: …`) chỉ thấy qua bài đăng của lập trình viên, không có tài liệu chính thức. https://developer.apple.com/forums/thread/739175
- Nút trừ trong Settings › Components để gỡ runtime: theo tóm tắt tìm kiếm tài liệu Apple; trang trợ giúp ở trên không có bước này.

**INFERENCE**
- Theo forum 837906, runtime gỡ trong Settings › Components cũng có thể quay lại sau khi khởi động lại, không chỉ runtime xoá bằng simctl. Câu chữ vì vậy không nói Components là cách chắc chắn: nó chỉ chỗ gỡ, rồi nhắc xem lại danh sách sau khi khởi động lại.

**UNKNOWN**
- Phiên bản Xcode đầu tiên đổi tên Platforms thành Components (ở giữa 15.4 và 16.2 theo hai ghi chú trên).

**Quyết định** (theo phần sửa bắt buộc của reviewer)
- Không có nút xoá runtime: một lệnh xoá "thành công" rồi runtime quay lại sau khi khởi động lại sẽ là placebo. Mục 3 chỉ **liệt kê** đúng như `xcrun simctl runtime list` in ra (bỏ ký tự điều khiển, đổi tab thành dấu cách, gói dòng theo bề rộng), không phân tích, rồi chỉ đường Xcode › Settings › Components (Platforms ở Xcode cũ hơn), nói rằng runtime gỡ ở đó hay bằng simctl đều có thể quay lại, và nhắc xem lại sau khi khởi động lại.
- Chỉ chạy khi `xcode-select -p` là một thư mục và `xcrun --find simctl` tìm thấy simctl (như dòng "Simulator không còn dùng được" có sẵn); không có thì mục bị làm mờ "cần Xcode". Lệnh chạy dưới quyền người dùng, ngoài mọi dự án, không stdin, giới hạn 30 giây (`dc_in_limit`), và chỉ khi người dùng chọn mục 3 — mở màn hình không gọi simctl.
- Không cần JXA mới.

**UNKNOWN**
- `simctl runtime list` trên Xcode 13 trở xuống (không có lệnh con `runtime`): khi đó lệnh lỗi và màn hình nói "simctl không liệt kê được runtime". Cách kiểm tra: chạy trên Mac có Xcode 13.

## 4. Hoàn tác, Đặt lại mọi thứ, gỡ cài đặt

- Không lưu gì vào `saved.tsv`: hoàn tác là Đặt lại trong Finder cho đến khi dọn sạch Thùng rác (câu `K_jk_conf_note` và `K_jk_ok` nói điều này). Vì vậy `src/screens/restore.sh` và `uninstall.sh` không cần biết thêm gì.
- Kết quả đi qua `cf_trash_run` → `act_result K_act_run`, nên Lịch sử có một dòng dưới mục Cache công cụ lập trình.
- Không thêm vào Tối ưu nhanh (Thùng rác, mặc định không chọn gì).

## 5. Đã kiểm tra ở đâu

- Máy kiểm tra (macOS 13.2, Apple silicon): `tests/cases/xcextras.sh` trên lệnh giả `osascript` (thay Finder, chuyển vào `.Trash` của home giả), `lsappinfo`, `pgrep`, `xcode-select`, `xcrun`; tên có dấu cách, dấu nháy đơn, tiếng Việt và tiếng Trung; liên kết; thư mục không đọc được; Finder từ chối (-1743); một thư mục còn sót; Xcode đang chạy; trả lời "n"; ba ngôn ngữ ở 50 và 78 cột.
- Giới hạn 30 giây của `simctl runtime list` không được thử trong case này; chỉ `dc_in_limit` được thử (trong `tests/cases/devtools.sh`).
- Chưa kiểm tra: Finder thật, Xcode thật (16/26/27), Intel, macOS khác 13.2, output thật của `simctl runtime list`.
