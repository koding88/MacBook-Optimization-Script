# Xác minh: loại thư mục build khỏi Time Machine, có hoàn tác (macOS 10.15 → 27)

- Ngày nghiên cứu: 2026-12-10. Tính năng: Dọn dẹp › Thùng rác, file lớn, file cũ › **3 Thư mục build** › **3–5 Time Machine** (`jk_tx_run`, `jk_tx_apply`, `jk_tx_undo` trong `src/screens/clean_files.sh`; Trả lại mọi thứ gọi `jk_tx_undo` từ `ra_plan` trong `src/screens/restore.sh`).
- Phương pháp: đọc `man tmutil` trên máy cục bộ (M2 Pro, **macOS 13.2 22D49**, có pin, không sudo); chạy `tmutil isexcluded` (chỉ đọc) trên thư mục thử và trên `/Applications`, `/Users/Shared`; chạy `tmutil addexclusion`/`removeexclusion` **chỉ trên thư mục thử tự tạo trong thư mục làm việc** (một thuộc tính trên thư mục của chính mình, không phải cài đặt hệ thống) rồi gỡ ngay trong cùng lần chạy. Không đụng tới thư mục nào khác của máy. Kết quả cục bộ chỉ chứng minh cho 13.2.
- Quy ước: **FACT** = đã thấy trực tiếp (ghi rõ ở đâu). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.

---

## 1. Lệnh và quyền

**FACT**
- `tmutil` không đối số (13.2) in `Usage: tmutil addexclusion [-p|-v] item ...`, `removeexclusion [-p|-v] item ...`, `isexcluded item ...`.
- `man tmutil` (13.2), mục `addexclusion`: kiểu mặc định là loại trừ "sticky": "a location-independent ("sticky") exclusion that follows a file or directory. When the file or directory is moved, the exclusion goes with the item to the new location. Additionally, when the item is copied, the copy retains the exclusion." Và: "The -p option configures fixed-path exclusions. The -v option configures volume exclusions. Both require root and Full Disk Access privileges." `removeexclusion` "follows the same usage, exclusion style, and privilege semantics as addexclusion".
- Thử trên thư mục `node_modules` tự tạo trong thư mục làm việc, tên có dấu cách, dấu nháy đơn, chữ Việt và chữ Hán, **không sudo**: `tmutil addexclusion` → rc 0; `xattr <thư mục>` liệt kê `com.apple.metadata:com_apple_backup_excludeItem`, giá trị là một bplist có chuỗi `com.apple.backupd`; chạy `addexclusion` lần nữa → rc 0; `tmutil removeexclusion` → rc 0 và thuộc tính biến mất; chạy `removeexclusion` lần nữa trên thư mục không còn dấu → **vẫn rc 0**.
- `xattr <đường dẫn>` (dạng liệt kê) trên thư mục không có thuộc tính nào → rc 0, không in gì; `xattr -p <tên> <thư mục>` khi thiếu thuộc tính → rc 1, "No such xattr". `/usr/bin/xattr` trên 13.2 là chương trình Mach-O universal (x86_64, arm64e).
- Chạy lại cả vòng qua chính các hàm của macopt (`jk_tx_add_one`, `jk_tx_rm_one`) với `tmutil` và `xattr` thật, trên một thư mục `node_modules` tên có chữ Việt, chữ Hán và dấu nháy trong một thư mục home giả nằm trong thư mục làm việc: thêm → rc 0, có thuộc tính, trạng thái "của macopt", dòng ghi được tạo; gỡ → rc 0, mất thuộc tính, tệp danh sách bị xoá.

**INFERENCE**
- Mã thoát của `addexclusion`/`removeexclusion` không chứng minh gì (rc 0 cả khi không có gì để làm), nên macopt đọc lại thuộc tính sau mỗi lần ghi.
- Loại trừ sticky là một thuộc tính trên tệp nên không phụ thuộc chip (Intel, T2, Apple silicon).

**Quyết định**
- Chỉ dùng dạng sticky, không bao giờ `-p` hay `-v`: không cần root, không cần Full Disk Access, không đụng danh sách loại trừ của Time Machine trong cài đặt. Không có `sudo` nào trong tính năng này.
- Đọc lại bằng `xattr <thư mục>` (dạng liệt kê) và tìm đúng tên thuộc tính: rc 0 có tên → có dấu; rc 0 không có tên → không có; rc khác 0 → **không rõ** (không bao giờ coi là "không có").
- Điều kiện hiện mục: `cmd:tmutil cmd:xattr` qua `item_req`; thiếu một trong hai thì mục Time Machine thu lại thành một dòng bị làm mờ kèm lý do.

## 2. `tmutil isexcluded`: chỉ đọc nhãn, không so đường dẫn

**FACT**
- `tmutil isexcluded /Applications /Users/Shared` (13.2) → `[Included]    /System/Volumes/Data/Applications` và `[Included]    /System/Volumes/Data/Users/Shared`, rc 0.
- Mọi thứ dưới `/private/tmp` → `[Excluded]` (loại trừ của hệ thống, kế thừa), kể cả khi thư mục không có thuộc tính nào; sau `removeexclusion` vẫn `[Excluded]`. Người review spec cũng thấy `~/Library/Caches` → `[Excluded]`.
- Đường dẫn không tồn tại → in lỗi ra stderr (`No such file or directory (error 2)`), rc 2.
- Đường dẫn in ra có tiền tố `/System/Volumes/Data` **và được chuẩn hoá về dạng tách dấu (NFD, thứ tự dấu chuẩn)**: với tên có "ệ" dựng sẵn (NFC), "ệ" tách dấu theo thứ tự khác, và một tên có chữ Hán đi cùng chữ Việt, cả ba lần so sánh `"/System/Volumes/Data$p"` với dòng in ra đều **khác nhau** từng byte.

**Quyết định (khác với spec)**
- Spec yêu cầu "chuẩn hoá tiền tố /System/Volumes/Data khi parse". Như trên, bỏ tiền tố vẫn không khớp với tên có dấu. macopt hỏi **một thư mục mỗi lần gọi** và chỉ đọc nhãn đầu dòng: `[Included]` → đang được sao lưu; `[Excluded]` mà thư mục không có thuộc tính → "đã loại (do cài đặt hoặc thư mục cha)": macopt không phân biệt được thư mục cha bị loại, một đường dẫn cố định trong danh sách loại trừ của Time Machine, hay loại trừ của macOS; lỗi, rc khác 0, hay bất kỳ dòng nào khác → "không rõ trạng thái". Mỗi lần gọi mất khoảng 0,05 giây trên máy này.
- Không bao giờ hiện "macopt đã loại" chỉ dựa vào `isexcluded`: nhãn đó chỉ có khi thuộc tính nằm trên thư mục **và** macopt có dòng ghi cho đúng thư mục đó (xem mục 3).

## 3. Thư mục nào là "của macopt"

**FACT**
- `man tmutil`: loại trừ sticky đi theo thư mục khi di chuyển và khi sao chép. Một thư mục bị xoá rồi tạo lại là một thư mục mới, không mang thuộc tính (thấy trong test với thư mục giả; với thuộc tính thật thì thư mục mới tạo bằng `mkdir` không có thuộc tính nào, 13.2).
- Phần `<device>` mà `stat -f %d` trả về là số của nút đĩa BSD, không phải UUID của ổ: trên máy này `stat -f %d` của thư mục home bằng `stat -f %r` của nút `/dev/diskNsM` mà `df` nêu cho thư mục đó (13.2, chỉ đọc).

**INFERENCE**
- Số nút đĩa (`diskNsM`) được cấp khi đĩa được gắn vào, nên có thể khác sau một lần khởi động có đĩa khác cắm sẵn, sau cài lại hay chuyển máy. Nếu so cả `<device>`, Hoàn tác sẽ coi mọi thư mục là "đã đi chỗ khác", bỏ hết dòng ghi và để lại mọi dấu. Đường dẫn đã xác định ổ, và thư mục tạo lại có inode mới, nên chỉ cần so inode tại đúng đường dẫn đã ghi.

**UNKNOWN**
- Số đó của ổ dữ liệu khởi động đổi thường xuyên tới đâu: `man 2 stat` và `man diskutil` không nói. Cách kiểm tra: so `stat -f %d ~` trước và sau khi khởi động lại với một ổ ngoài cắm sẵn.

**Quyết định**
- Trước khi gắn dấu, macopt ghi một dòng `<device>:<inode> TAB <đường dẫn>` (`<device>` chỉ để tham khảo, không dùng khi so) vào `tm-excluded.txt` trong thư mục trạng thái (`file_write`, quyền 600, dưới `state_lock` để hai cửa sổ macopt không làm mất dòng của nhau). Ghi **trước** khi gọi `tmutil` (Ctrl-C giữa chừng vẫn để lại dòng cho Hoàn tác); không ghi được thì không gắn dấu. Gắn xong mà đọc lại không thấy dấu thì xoá dòng vừa ghi và báo lỗi.
- Chỉ đánh số những thư mục `[Included]` không có thuộc tính. Thư mục đã có dấu mà không có dòng ghi khớp (công cụ khác hoặc người dùng đặt), thư mục nằm trong thư mục bị loại, thư mục không đọc được trạng thái: hiện với dấu gạch, không chọn được.
- Hoàn tác và Trả lại mọi thứ chỉ gỡ dấu khi: dòng ghi hợp lệ (đường dẫn tuyệt đối trong thư mục home thật, không `..`, `.`, `//`, không ký tự điều khiển, tên cuối là `node_modules`, `target` hoặc `.build`), thư mục còn đó, không phải liên kết, và inode hiện tại **bằng** inode đã ghi (không so `<device>`, xem trên). Thư mục đã đi chỗ khác, bị xoá, hay được tạo lại (kể cả khi một công cụ khác gắn dấu lên thư mục mới) thì chỉ bỏ dòng ghi, không gọi `tmutil`, và màn hình nói rõ. Dòng không hiểu được cũng bị bỏ và được nêu số lượng; không bao giờ gọi `tmutil` cho chúng.
- Gỡ không thành công (dấu còn sau `removeexclusion`) thì giữ dòng ghi, kết quả là thất bại, và `R` vẫn liệt kê mục này.
- `R` liệt kê bước này dưới tên mục "Dọn dẹp › Thùng rác, file lớn, file cũ" kèm một dòng riêng bên dưới "Thư mục build loại khỏi Time Machine" (`ra_add K_it_junk:K_jk_tx_ra`, `ra_sub`): chỉ tên mục thì đọc như thể các file đã chuyển vào Thùng rác cũng được trả lại, mà `R` không làm việc đó. Dòng riêng chứ không nối sau tên mục, vì nối lại thì dài khoảng 77 cột và bị cắt cả ở 78 cột. Lịch sử ghi `jk_tx_apply`/`jk_tx_undo` dưới khoá `K_jk_tx_ra` (cả khi chạy từ màn hình lẫn từ `R`), nên Áp dụng, Hoàn tác và Trả lại của Time Machine không lẫn với một lần chuyển vào Thùng rác. Cũng vì vậy màn hình Áp dụng và Hoàn tác của Time Machine có dòng đường dẫn "Dọn dẹp › Thư mục build loại khỏi Time Machine"; tên tiếng Việt được rút gọn để dòng này vừa 50 cột (bản trước "Thư mục build đã loại khỏi Time Machine" dài 51 cột, thấy qua một case thử).
- `uninstall.sh` (`inventory`) liệt kê "Cleanup › Trash, large and old files › Build folders left out of Time Machine" khi `tm-excluded.txt` còn nội dung; `R` trước khi gỡ cài đặt sẽ gỡ các dấu đó. Với `--purge`, danh sách bị xóa cùng thư mục trạng thái nhưng dấu vẫn nằm trên từng thư mục, nên trước câu hỏi xóa (sau bước `R` nếu có), `uninstall.sh` in cho mỗi thư mục vẫn đúng là thư mục đã ghi (cùng inode, không phải symlink) một dòng `tmutil removeexclusion '<đường dẫn>'` để chép chạy; thư mục không còn ở đó hoặc đã được tạo lại thì chỉ nêu đường dẫn.

## 4. Những gì phải nói thật với người dùng

**FACT** (từ `man tmutil`) / **INFERENCE** (phần còn lại)
- Loại trừ chỉ có hiệu lực từ lần sao lưu kế tiếp. Bản sao lưu đã có không nhỏ đi; snapshot cục bộ APFS chụp cả ổ nên vẫn giữ thư mục (INFERENCE). Chỉ có ích khi Mac sao lưu bằng Time Machine.
- Thư mục bị di chuyển hay sao chép vẫn mang dấu (FACT, man). Thư mục bị một công cụ xoá rồi tạo lại thì được sao lưu lại (INFERENCE: thư mục mới không có thuộc tính); vì vậy không dùng chữ "một lần cho xong".
- Màn hình xác nhận nói ba điều này **trước** câu hỏi y/N; thông báo khi thư mục đã di chuyển hướng dẫn chạy `tmutil removeexclusion <đường dẫn>` nếu muốn sao lưu lại nó.

## 5. Kiểm thử

- `tests/cases/tmexclude.sh` (kind: read) trên `tmutil` và `xattr` giả (`tests/fake.sh`: dấu là một tệp `.fake-tm-excluded` trong thư mục, nên xoá rồi tạo lại thì mất dấu như thật; `isexcluded` in tiền tố `/System/Volumes/Data` và tên dạng NFD như thật). Kiểm: chỉ thư mục đang được sao lưu mới có số; dấu của công cụ khác, thư mục trong thư mục bị loại, trạng thái không đọc được hay đầu ra lạ đều không có số; trả lời "không"; không ghi được dòng thì không gọi `tmutil`; `tmutil` lỗi hoặc rc 0 mà không gắn dấu; thư mục thay đổi giữa lúc quét và lúc chạy; Hoàn tác chỉ gỡ dấu của macopt, giữ dấu của công cụ khác và của thư mục tạo lại; dòng ghi lạ bị bỏ, không gọi `tmutil`; gỡ bị từ chối, hoặc `removeexclusion` rc 0 mà dấu vẫn còn, thì giữ dòng; dòng ghi có số device khác nhưng cùng inode vẫn được nhận là của macopt và được gỡ; mười cửa sổ ghi cùng lúc giữ đủ mười dòng; tên có ký tự tab không được đánh số, gắn dấu hay ghi; thiếu `tmutil` thì làm mờ kèm lý do, và điều kiện thật là `cmd:tmutil cmd:xattr`; `ra_plan` và `uninstall.sh` thấy dòng ghi. Các bản sửa hỏng cố ý đều làm case này thất bại: coi `[Excluded]` là đang sao lưu; gắn dấu trước khi ghi; bỏ so inode khi hoàn tác; bỏ bước đọc lại khi gắn; so cả `<device>` khi hoàn tác; tin mã thoát của `removeexclusion` thay vì đọc lại; bỏ `state_lock` khi ghi dòng; bỏ kiểm ký tự điều khiển; nhận "của macopt" chỉ theo đường dẫn.
- `tests/cases/putback.sh` (kind: read): thêm một thư mục macopt đã loại; `R` gỡ dấu và xoá tệp danh sách.
- `tests/cases/junk.sh` (kind: write, chỉ chạy trên CI, **chưa từng chạy**): thêm bước loại một thư mục build thật khỏi Time Machine qua giao diện, đọc thuộc tính, rồi Hoàn tác. Nếu thư mục thử không phải `[Included]` trên runner thì bước này bị bỏ qua và được báo là phần bị bỏ qua (dòng `skip`, cảnh báo `::warning::` trên CI), để không bị tưởng là đã kiểm.

## UNKNOWN

- Loại trừ sticky không cần root trên 10.15–12 và 14–27: mới thấy trên 13.2. Cách kiểm tra: chạy case `junk.sh` trên CI (các runner macOS khác phiên bản), hoặc thử `tmutil addexclusion` trên một thư mục tạm ở các bản đó.
- `/usr/bin/xattr` trên 10.15–12.2 là script Python 2 đi kèm hệ thống (INFERENCE, chưa thấy trên máy đó); nếu không chạy được thì trạng thái là "không rõ" và không có gì được đánh số.
- `npm install`, pnpm, yarn, `cargo build`, `swift build` có xoá rồi tạo lại thư mục trong thao tác thường ngày không: chưa kiểm. Hai lệnh dùng làm ví dụ trên màn hình thì có tài liệu (FACT): `npm ci` — "If a `node_modules` is already present, it will be automatically removed before `npm ci` begins its install." (docs.npmjs.com, npm-ci); `cargo clean` — "With no options, `cargo clean` will delete the entire target directory." (doc.rust-lang.org, cargo-clean).
- Dung lượng và thời gian sao lưu tiết kiệm được trên ổ đích thật: cần một Mac đang sao lưu bằng Time Machine.

## Nguồn

- `man tmutil` (macOS 13.2), các mục `addexclusion`, `removeexclusion`, `isexcluded`.
- `tmutil` usage (13.2), chạy không đối số.
- https://docs.npmjs.com/cli/v10/commands/npm-ci
- https://doc.rust-lang.org/cargo/commands/cargo-clean.html
- Thử nghiệm trên máy cục bộ như mô tả ở trên (thư mục thử trong thư mục làm việc, đã gỡ dấu và xoá sau khi thử).
