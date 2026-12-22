# Xoá snapshot cục bộ của Time Machine: một lựa chọn, có cảnh báo, không hoàn tác

Ngày nghiên cứu: 10/12/2026. Phạm vi: macOS 10.15 đến 27, Intel và Apple Silicon. Ràng buộc: bash 3.2, chỉ dùng công cụ có sẵn của macOS; root chỉ khi lệnh thật sự cần.

Quy ước: **FACT** là đã kiểm bằng nguồn (có URL) hoặc bằng lệnh chỉ đọc trên máy tác giả (ghi **LOCAL**: MacBook Pro M2 Pro, macOS 13.2, có pin, không sudo). **INFERENCE** là suy luận. **UNKNOWN** là chưa đủ bằng chứng.

Màn hình: Dọn dẹp › Snapshot, sao lưu iPhone › lựa chọn 1 "Xóa mọi snapshot cục bộ" (`screen_snap`, `snp_purg`, `snp_tm_delete`, `snp_gone`, `snp_free` trong `src/screens/clean_info.sh`).

---

## 0. Tóm tắt

| Câu hỏi | Kết luận | Mức chắc chắn |
|---|---|---|
| Xoá bằng lệnh nào? | `tmutil deletelocalsnapshots /` (dạng điểm gắn): mọi snapshot Time Machine cục bộ của ổ khởi động, đúng phạm vi màn hình đang liệt kê. | FACT (man 13.2) |
| Có dùng dạng ngày không? | **Không.** Dạng ngày xoá snapshot của ngày đó trên **mọi ổ đã gắn**, rộng hơn những gì màn hình cho xem. | FACT (man 13.2) |
| Có dùng `thinlocalsnapshots` không? | **Không.** Mức urgency và mã thoát không rõ nghĩa, không đo được kết quả. | Quyết định |
| Có cần root không? | **UNKNOWN.** Man page không ghi root cho động từ này. Thử với quyền người dùng trước; chỉ khi đọc lại vẫn còn snapshot thì mới `auth_sudo` rồi `sudo -n`. | UNKNOWN |
| Hoàn tác được không? | **Không.** Cảnh báo đỏ và câu hỏi y/n trước; không vào Tối ưu nhanh, không vào Đặt lại tất cả; không lưu gì nên `uninstall.sh` không có gì để liệt kê. | Quyết định |
| Nhãn Purgeable? | Có, chỉ là nhãn "(macOS có thể tự giải phóng)" khi plist của `diskutil` ghi `Purgeable` `true`; giá trị thật của snapshot Time Machine chưa thấy (xem mục 3). | UNKNOWN |
| Giải phóng bao nhiêu? | **Không hứa.** Chỉ in chỗ trống theo `df -k` trước và sau, và nói có thể còn tăng trong vài phút. | Quyết định |

---

## 1. Bằng chứng về lệnh

**FACT (LOCAL, `man tmutil`, 13.2)**:
- `deletelocalsnapshots {mount_point | date}`: "If a date is specified, delete all local Time Machine snapshots on all mounted disks for the specified date (formatted YYYY-MM-DD-HHMMSS). If a disk is specified, delete all local Time Machine snapshots on the specified disk".
- `listlocalsnapshots mount_point`: "List local Time Machine snapshots of the specified volume."
- "Several, but not all, verbs require root and Full Disk Access privileges." Những động từ cần root đều ghi rõ ("Requires root…", ví dụ `enable`, `disable`, `setdestination`); `deletelocalsnapshots` không có câu đó.
- EXIT STATUS: "In most situations, tmutil exits 0 on success, >0 otherwise." Vì "in most situations", macopt không tin mã thoát mà **đọc lại** danh sách.
- Dòng usage của `tmutil` (chạy không tham số) có `deletelocalsnapshots [<mount_point> | <snapshot_date>]` và `thinlocalsnapshots <mount_point> [purgeamount] [urgency]`.

**FACT** ([ss64](https://ss64.com/mac/tmutil.html), tải 10/12/2026): cùng nội dung; không ghi phiên bản nào thêm dạng điểm gắn.

**FACT (LOCAL)**: `tmutil listlocalsnapshots /` in "Snapshots for disk /:" rồi mỗi snapshot một dòng (ở đây không có cái nào), mã 0, không cần sudo. `tmutil status` có dòng `Running = 0;`. `df -k /System/Volumes/Data` in một dòng tiêu đề (`Filesystem 1024-blocks Used Available Capacity iused ifree %iused Mounted on`) và một dòng số: cột 4 là "Available" (KB), như `spa_disk_rows` đã đọc.

**FACT (repo)**: `tests/cases/snap.sh` (write, chỉ chạy trên CI) trước đây dọn snapshot mình tạo bằng `sudo -n tmutil deletelocalsnapshots <ngày>`: nghiêng về việc cần root, nhưng chưa ai thử không sudo.

**UNKNOWN**:
- `deletelocalsnapshots` có cần root trên 10.15–27 không. Nay `snap.sh` xoá qua chính màn hình và in ra "worked as the user" hoặc "needed sudo": lần chạy CI đầu tiên trả lời câu này cho macOS 15 và 26 của runner.
- Dạng điểm gắn có trên 10.15–12 không. Nếu không, lệnh thất bại, việc đọc lại thấy snapshot vẫn còn, và màn hình báo ✗ cùng số còn lại; không có gì bị xoá nhầm. Cần một Mac 10.15–12.
- Time Machine có đặt `Purgeable` cho snapshot của nó không, và `SnapshotName` trong plist có trùng tên `tmutil` in ra không. Nếu không thì chỉ là không có nhãn. Cần một Mac có snapshot Time Machine.
- Bao lâu sau `df` mới thấy chỗ trống. Màn hình không hứa con số.

---

## 2. Apple và Eclectic Light nói gì

- **FACT** ([Apple 102154](https://support.apple.com/en-us/102154), tải 10/12/2026): "Time Machine saves one snapshot of your startup disk approximately every hour, and keeps it for 24 hours." "Time Machine automatically deletes snapshots as they age or as space is needed for other things". "Your Mac counts the space used by snapshots as available storage." Muốn xoá tay thì tạm tắt sao lưu tự động: "Wait a few minutes to allow local snapshots to be deleted."
- **FACT** ([Eclectic Light, 24/08/2026](https://eclecticlight.co/2026/08/24/arent-snapshots-purgeable/), tải 10/12/2026): macOS 26.6.2; bài khuyên thử "…on an external disk formatted in APFS, containing no other data…" với một container APFS nhỏ (100 GB), và đặt tên hai volume thử là TestVolume1, TestVolume2 (không phải ổ khởi động); câu về purgeability nói về "…the huge snapshot on TestVolume1…" (trích đoạn, có lược bớt); "Time Machine snapshots are purgeable, although they may not always be purged reliably"; có lúc "macOS apparently failed to recognise the purgeability of the huge snapshot". Bài **không** dùng `tmutil deletelocalsnapshots` hay `thinlocalsnapshots`, và không nói gì về root.
- **INFERENCE**: container thử nằm trên ổ ngoài (bài khuyên vậy nhưng không nói rõ ổ đã dùng). Vì vậy câu cho người dùng chỉ nói "trên một ổ thử nghiệm", không nói ổ khởi động.
- **INFERENCE**: bằng chứng đủ cho "xoá tất cả, có xác nhận" khi người dùng cần chỗ ngay (cài bản cập nhật), không đủ cho việc tự động hay "thinning". Vì vậy `K_snp_tm_note` được làm mềm ("thường tự xoá… dù trên macOS 26 từng thấy một bản bị bỏ lại trên ổ thử nghiệm").

---

## 3. Luồng trên màn hình và lý do

1. Mở màn hình chỉ đọc (`tmutil listlocalsnapshots /`, `diskutil apfs listSnapshots`, thư mục sao lưu thiết bị), không hỏi mật khẩu, không xoá gì. Lựa chọn 1 bị làm xám kèm lý do khi: không có `tmutil` ("thiếu tmutil"), danh sách không đọc được ("không đọc được"), hoặc không có snapshot Time Machine ("không có cái nào"). Không có token `item_req` cho dòng menu: phần sao lưu iPhone và snapshot APFS khác vẫn dùng được ở mọi Mac.
2. Chọn 1: đọc `tmutil status`; chỉ đi tiếp khi thấy `Running = 0`. Đang sao lưu (`Running = 1`) thì dừng, không đổi gì; lệnh lỗi hoặc không thấy dòng `Running` thì cũng dừng và nói không đọc được trạng thái (không coi "không biết" là "không chạy"; **UNKNOWN**: dạng `Running = 0;` trên 10.15–12 và 14–27, chỉ thấy trên LOCAL 13.2; nếu khác thì lựa chọn này chỉ dừng, không xoá nhầm) (**INFERENCE**: một bản sao lưu đang chạy dùng snapshot của chính nó, xoá giữa chừng có thể làm hỏng lần sao lưu đó. Cách xoá tay của Apple 102154 là tạm tắt sao lưu tự động rồi chờ macOS tự xoá; macopt không đổi cài đặt sao lưu, chỉ chờ người dùng thử lại khi không có lần sao lưu nào chạy).
3. Đọc lại danh sách ngay lúc đó, in ngày (12 cái đầu, rồi "… và N cái nữa"), chỗ trống theo `df -k` ("?" khi `df` không đọc được, không bao giờ 0), rồi cảnh báo đỏ: không hoàn tác được, điểm khôi phục cục bộ 24 giờ qua mất hẳn, bản sao lưu trên ổ đích giữ nguyên, macOS vốn coi chỗ này là còn trống, không biết trước sẽ trống thêm bao nhiêu, và snapshot nào Time Machine tạo sau khi lập danh sách cũng bị xoá (`deletelocalsnapshots /` xoá mọi snapshot trên ổ, theo `man tmutil`, chứ không chỉ những cái đã hiện; người review chỉ ra khoảng hở này, và câu cảnh báo che được cả lúc câu hỏi đang mở lẫn lúc nhập mật khẩu, việc đọc lại danh sách thì chỉ che được một lúc). Sau đó mới hỏi y/n.
4. Ngay sau khi người dùng trả lời "y", đọc lại `tmutil status` như ở bước 2 (`snp_tm_idle`): một lần sao lưu có thể đã bắt đầu trong lúc câu hỏi còn mở. Không thấy `Running = 0` thì dừng, không xoá gì, không có dòng History. Rồi `task_run tmutil deletelocalsnapshots /` với quyền người dùng, rồi đọc lại (`snp_gone`): thành công khi **không còn cái tên nào trong danh sách đã hiện**. Một snapshot mới Time Machine tạo trong lúc đó không bị tính là thất bại.
5. Nếu còn mà người dùng đã bấm Ctrl-C: không hỏi mật khẩu, không thử lại, thẻ ghi "Đã dừng (Ctrl-C), chưa thử quyền quản trị." Nếu còn và không có Ctrl-C: `auth_sudo` (một lần hỏi mật khẩu), rồi đọc lại `tmutil status`: một lần sao lưu có thể đã bắt đầu trong lần thử đầu hay lúc nhập mật khẩu. Không thấy `Running = 0` thì không thử với quyền quản trị, ghi "Trong lúc đó Time Machine bắt đầu sao lưu, hoặc không đọc được trạng thái…" và kết quả là thất bại (đã có một lần xoá chạy nên History vẫn có dòng). Thấy `Running = 0` thì xoá `TASK_ERR` để thẻ kết quả hiện lỗi của lần có quyền quản trị, `task_run sudo -n tmutil deletelocalsnapshots /`, đọc lại lần nữa. Bị từ chối mật khẩu thì ghi rõ "chỉ mới thử với quyền của bạn" và kết quả là thất bại (vì một lần xoá đã chạy, History vẫn có dòng).
6. Hai dòng "Trống trước đó" và "Trống bây giờ" theo `df -k` (đặt thành dòng riêng chứ không trong câu: câu tiếng Trung tự xuống dòng ở dấu cách và tách "1.0" khỏi "GB"), rồi `act_result … K_act_run`: số đã xoá và câu "chỗ trống có thể còn tăng trong vài phút"; thất bại thì thẻ hiện lỗi của bước xoá (nếu có) và dòng đọc lại "Vẫn còn N snapshot cục bộ.": `task_run` chỉ giữ đầu ra của bước lỗi đầu tiên, nên `snp_tm_delete` nối thêm kết quả đọc lại cuối cùng vào `TASK_ERR`.

Cờ Purgeable chỉ là một nhãn. Khi danh sách Time Machine có phần tử, `snp_purg` đọc `diskutil apfs listSnapshots -plist` trên `/System/Volumes/Data` rồi `/` (như vòng lặp dạng chữ có sẵn, theo sửa đổi bắt buộc số 4 của người review) bằng PlistBuddy, và chỉ gắn "(macOS có thể tự giải phóng)" cho ngày nào có `SnapshotName` trùng đúng tên `tmutil` liệt kê **và** `Purgeable` in ra đúng `true`. Lệnh lỗi, plist rỗng hay vô nghĩa, giá trị khác `true`: không nhãn, không báo lỗi. Nhãn nói "có thể" chứ không nói "sẽ", vì (a) LOCAL không có snapshot Time Machine nào nên chưa thấy giá trị thật (**UNKNOWN**: Time Machine có đặt cờ này cho snapshot của nó không, và `SnapshotName` trong plist có trùng tên `tmutil` in ra không; nếu không trùng thì chỉ là không có nhãn); (b) Eclectic Light cho thấy chính macOS có lúc không nhận ra một snapshot purgeable. Lựa chọn xoá không phụ thuộc vào nhãn. **FACT (LOCAL 13.2)**: plist có mảng `Snapshots`, mỗi phần tử có `SnapshotName`, `Purgeable`, `LimitingContainerShrink`…; PlistBuddy in boolean là `true`/`false`; trên `/System/Volumes/Data` mảng rỗng (`Print :Snapshots:0` thoát 1). Bản sửa trước ghi "không làm" vì ba lý do trên cộng với việc quyết định của người dẫn dắt chỉ nêu ngày, `df` và cảnh báo; người review coi đó là thiếu so với spec, nên nhãn được thêm vào. Nếu chủ dự án chấp nhận lý do cũ thì có thể bỏ `snp_purg` cùng nhãn `K_snp_purg`: việc xoá không phụ thuộc vào nhãn.

---

## 4. Đã kiểm ở đâu

- LOCAL (13.2, Apple Silicon), chỉ đọc: `diskutil apfs listSnapshots -plist /` qua PlistBuddy (dạng mảng `Snapshots` và cách in boolean), `man tmutil`, usage của `tmutil`, `tmutil listlocalsnapshots /`, `tmutil listlocalsnapshotdates /`, `tmutil status`, `diskutil apfs listSnapshots -plist /System/Volumes/Data` (rỗng: snapshot `com.apple.os.update-…` nằm trên volume System, không phải Data), `df -k`. **Không** chạy lệnh xoá nào: máy không có snapshot Time Machine và không được thay đổi.
- `tests/cases/snapdel.sh` (read, chạy được ở mọi máy): `tmutil`, `df` và `diskutil` giả. Kiểm: mở màn hình không gọi xoá, không gọi sudo, không ghi History; trả lời "n" không xoá gì; cảnh báo, ngày và chỗ trống hiện trước câu hỏi; lệnh duy nhất là `tmutil deletelocalsnapshots /`; không gọi sudo khi xoá được với quyền người dùng; cần root thì thử người dùng rồi `sudo -n`; một lần sao lưu bắt đầu trong lúc câu hỏi còn mở thì không xoá gì, không có dòng History; một lần sao lưu bắt đầu trong lần thử với quyền người dùng thì không có `sudo -n tmutil`, thất bại và nói rõ; 14 snapshot thì hiện đúng 12 ngày đầu và "… và 2 cái nữa"; snapshot mới tạo trong lúc xoá không tính là lỗi; `tmutil` thoát 0 mà không xoá thì thất bại và hiện số còn lại; chỉ xoá được một phần thì thất bại và hiện đúng số còn lại; cần root mà mật khẩu bị từ chối thì thẻ có cả lỗi của `tmutil` và số còn lại; `tmutil` từ chối dạng điểm gắn cả khi có sudo (như một `tmutil` chỉ nhận ngày) thì thất bại, không xoá gì, thẻ hiện lỗi của lần có quyền quản trị; mật khẩu bị từ chối thì thất bại và nói rõ; đang sao lưu thì dừng; `tmutil status` lỗi hoặc không có dòng `Running` thì dừng; `df` không đọc được thì "?"; ba trường hợp làm xám; nhãn Purgeable chỉ trên ngày có `Purgeable` `true` trong plist (giả) của volume Data, cả trên màn hình lẫn trước câu hỏi, không nhãn khi plist rỗng, vô nghĩa hoặc `diskutil` lỗi, nhãn nguyên vẹn ở 50 và 78 cột; tên snapshot có dấu cách, dấu nháy, tiếng Việt, tiếng Trung trên cùng màn hình; vừa 50 và 78 cột ở cả ba ngôn ngữ.
- `tests/cases/snap.sh` (write, chỉ CI): khi runner không có snapshot trước đó, xoá snapshot do test tạo bằng chính lựa chọn 1 và in ra có cần sudo hay không. **Chưa từng chạy.**
- **Chưa kiểm** (cần CI hoặc máy khác): một lần xoá thật ở bất kỳ phiên bản nào; có cần root không; 10.15–12 (dạng điểm gắn); 14–27; Intel.

## Nguồn

- `man tmutil` và usage của `tmutil` trên LOCAL, 10/12/2026.
- https://support.apple.com/en-us/102154 (10/12/2026)
- https://eclecticlight.co/2026/08/24/arent-snapshots-purgeable/ (10/12/2026)
- https://ss64.com/mac/tmutil.html (10/12/2026)
