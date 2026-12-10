# Xác minh: hồ sơ cài đặt (xuất và nhập các công tắc Giao diện)

- Ngày: 2026-12-10. Tính năng A6 của bản 2.1: mục **Hồ sơ cài đặt**, dòng cuối của nhóm 6 Giao diện (sau Cửa sổ, Mission Control).
- Phương pháp: đọc mã hiện tại (`src/core/tweak.sh`, `src/screens/ui.sh`, `src/screens/restore.sh`, `uninstall.sh`) và chạy vài lệnh **chỉ đọc** trên máy cục bộ (M2 Pro, **macOS 13.2**, không sudo). Không ghi khoá nào lên máy này; mọi lần ghi đều chạy trên lệnh `defaults` giả (`tests/fake.sh`, `tests/cases/profile.sh`).
- Quy ước: **FACT** = đã thấy trực tiếp (ghi rõ phiên bản). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.
- Quyết định ràng buộc của trưởng nhóm: hồ sơ gồm các dòng có sẵn sau A5 và D2, bỏ giá trị theo máy (D2) và mọi thứ cần sudo. Nhập là một loạt lần ghi: mỗi lần đều được xem trước, lưu để hoàn tác như khi đổi bằng tay, và đọc lại. File từ Mac khác là dữ liệu không tin cậy: kiểm từng dòng theo các dòng đã biết và giá trị cho phép, không bao giờ `eval`.

---

## 1. Công cụ có sẵn

**FACT**
- `defaults help` trên 13.2 có `export <domain> <path to plist>` và `import <domain> <path to plist>`: chép **cả miền** dưới dạng plist, không chọn được từng khoá.
- Các miền mà hồ sơ dùng (`com.apple.dock`, `com.apple.finder`, `com.apple.screencapture`, `com.apple.universalaccess`, `com.apple.WindowManager`, `NSGlobalDomain`) đều đọc được bằng `defaults read <miền>` (mã thoát 0) trên máy này; khoá vắng trả mã 1 như các ghi chú trước đã nêu. `~/Desktop` ghi được, `~/Downloads` đọc được.
- Mã sẵn có (đọc ngày 2026-12-10): `tw_get`/`tw_snap`/`tw_cur` đọc giá trị, `tw_valid` kiểm giá trị theo dòng, `tw_set <id> <giá trị>` lưu bản gốc `tw.<id>` một lần rồi ghi và đọc lại, `tw_restore` trả lại; `ra_plan` (Trả lại) hoàn tác `tw.*` theo từng phần; `uninstall.sh` gom mọi `tw.*` vào một dòng.
- `tw_steps set` luôn ghi giá trị macopt muốn (`TW_WANT`), nên không chép được giá trị từ file (đúng như bản review sửa).

**INFERENCE**
- `defaults import` ghi đè cả miền (kể cả khoá macopt không biết) và không có xem trước hay hoàn tác theo khoá, nên không dùng. Hồ sơ dùng định dạng văn bản riêng, mỗi dòng một công tắc.
- Migration Assistant đã chuyển cả tài khoản khi lên Mac mới; trường hợp còn lại là hai Mac dùng song song hoặc cài sạch.

## 2. Định dạng file

```
macopt-profile 1
meta os 1302
tw dock.autohide 1
tw dock.mineffect absent
```

- Dòng đầu phải đúng `macopt-profile 1`; nếu không, cả file bị từ chối. `meta os` là bản macOS nơi file được tạo (chỉ để hiện). `absent` nghĩa là khoá không được đặt (mặc định của macOS); khi nhập, nó xoá khoá.
- Giá trị ghi đúng dạng `tw_get` in ra (1/0, số, từ trong danh sách cho phép).
- Không có tên người dùng, tên máy, số serial hay khoá ByHost. **INFERENCE**: id và giá trị đều thuộc danh sách cho phép nên không thể chứa bí mật.

## 3. Quyết định

1. **Phạm vi**: mọi dòng `TW_ROWS` trừ các dòng có miền `host:` (khoảng cách thanh menu, D2: gắn với UUID phần cứng). Tính từ `TW_ROWS` lúc chạy (`pf_ids`), nên dòng mới thêm sau này tự vào hồ sơ. Không có tường lửa, nguồn điện hay .DS_Store (cần sudo, khác theo chip hoặc không có cách ghi 0/absent; xem bản review).
2. **Xuất**: dòng mà bản macOS này không dùng được (`tw_ok`) hoặc có giá trị macopt không hiểu (`?`, hay giá trị `tw_valid` từ chối) bị bỏ và được đếm trên thẻ kết quả. Ghi bằng `file_write` (mode 600, nguyên tử) vào Desktop, rồi đọc lại so với nội dung định ghi; nếu Desktop bị từ chối thì ghi vào thư mục của macopt (như báo cáo chẩn đoán). Không đọc được dòng nào thì không ghi file. `uninstall.sh --purge` nêu tên các file hồ sơ nằm trong thư mục của macopt trước khi xoá.
3. **Tìm file**: chỉ sau khi chọn Nhập (mở màn hình không đọc Desktop, nên không gây hộp thoại quyền riêng tư và lượt duyệt màn hình không đọc gì): `macopt-profile*.txt` trên Desktop, trong Downloads và thư mục của macopt; bỏ symlink và tên có xuống dòng. Thư mục macOS không cho liệt kê được báo bằng một dòng vàng.
4. **Đọc file (không tin cậy)**: `while IFS= read -r`, không `source`/`eval`; tối đa 64 KB; chấp nhận CRLF và dòng cuối không có xuống dòng. Một dòng chỉ được nhận khi khớp `^tw <id> <giá trị>$` với id và giá trị chỉ gồm chữ cái ASCII, số, `_ . -` (liệt kê từng ký tự: trong locale UTF-8 `[0-9]` khớp cả ½ và ², mà `10#` không đọc được). Dòng không khớp, id lạ hoặc id lặp lại được đếm là "không hiểu" và không bao giờ in ra màn hình (tránh mã điều khiển). Id biết nhưng bị bỏ thì hiện tên công tắc kèm lý do: chỉ thuộc về một máy (`host:`), giá trị không được phép (`tw_valid`), cần bản macOS khác (`REQ_WHY`), giá trị hiện tại trên máy này không hiểu. Chỉ các giá trị đã phân tích được dùng để ghi, không đọc lại file. Số nguyên phải viết đúng như `tw_norm` in ra (không có số 0 ở đầu): `defaults write -int 0005` lưu 5 (**INFERENCE**, không thử ghi trên máy này), nên giá trị đọc lại khác chuỗi đã ghi và màn hình sẽ báo "Không thành công" dù máy đã đổi. Vì vậy `tw_valid` từ chối dạng đó và dòng bị bỏ với lý do "giá trị không được phép" (lỗi do bản review tìm ra; **FACT** trên lệnh giả: trước khi sửa, `0005` hiện "2 → 0005" rồi thẻ "Không thành công", sau khi sửa thì bị bỏ và không ghi gì).
5. **Xem trước và chọn**: chỉ các dòng khác nhau được đánh số ("hiện tại → trong file"); số dòng đã giống được nêu. Không dòng nào được chọn sẵn; người dùng gõ số (như Cleanup, `cl_pick`). Enter hoặc 0 thì không làm gì. Khi không có gì để đổi, câu chốt theo số đếm thật: có công tắc bị bỏ thì nói không có gì để đổi trong các công tắc máy này dùng được và chỉ lên danh sách lý do; không có công tắc nào bị bỏ nhưng có công tắc đã giống thì nói máy đã khớp (dòng không hiểu đã được đếm riêng ở trên); không đọc được công tắc nào thì nói đúng như vậy.
6. **Ghi**: `tw_steps to <id>=<giá trị>…` (chế độ mới) gọi `tw_set` cho từng dòng: lưu bản gốc trước khi ghi, đọc lại, quên bản ghi nếu không đổi được; mỗi tiến trình (Dock, Finder, SystemUIServer) khởi động lại một lần; thẻ kết quả và dòng Lịch sử (`K_act_apply`) như mọi màn Giao diện. Giá trị rỗng không bao giờ thành giá trị macopt muốn.
7. **Liquid Glass**: nếu dòng DisableSolarium được chọn với giá trị 1, hiện cảnh báo và hỏi `y` như trên màn Liquid Glass, không bao giờ bỏ qua.
8. **Hoàn tác**: không có khoá lưu mới. Màn hồ sơ **không** có `u`: bản đầu có, nhưng nó trả lại cả những thay đổi làm trên màn khác mà không liệt kê trước (bản review), nên bỏ. Mỗi thay đổi được hoàn tác bằng `u` trên màn của từng công tắc (nơi các dòng được hiện ra) hoặc Trả lại (R), như đặc tả dựa vào. Không có gì không hoàn tác được; file hồ sơ là của người dùng và ở lại.
9. **Trung thực**: màn hình nói chỉ chép các công tắc macopt biết (kèm số lượng), không phải mọi cài đặt; "Mặc định" là xoá khoá; dấu ✓ sau khi nhập chỉ chứng minh giá trị đã được lưu, không chứng minh bản macOS này còn dùng khoá đó.
10. **Khoảng giá trị một hồ sơ được mang** (`tw_valid_from`, lỗi do bản review sau khi gộp tìm ra). Trước đó, khoảng `0 300` của hai dòng phím và phép kiểm số thực không giới hạn chỉ dùng để kiểm *bản gốc* macopt sẽ ghi lại khi hoàn tác; nhập hồ sơ biến chúng thành danh sách cho phép cho một file có thể đến từ bất kỳ đâu. **FACT** trên lệnh giả (bản review): một file trong Downloads với `tw dock.autohide-delay 9999999999999.9`, `tw dock.autohide-time-modifier 86400`, `tw g.InitialKeyRepeat 0`, `tw g.KeyRepeat 0` được đưa ra xem trước và ghi với mã 0. Quyết định:
   - Giá trị **từ hồ sơ** phải nằm trong khoảng thứ hai của cột `allow`: các dòng số thực (thời lượng hiệu ứng, độ trễ và thời gian hiện/ẩn Dock) từ 0 đến 5 giây; `KeyRepeat` từ 2 đến 120, `InitialKeyRepeat` từ 15 đến 120. Giá trị macopt muốn (0, 0.001, 0.1, 0.15, 2, 15) và `absent` đều nằm trong khoảng. Ngoài khoảng thì dòng bị bỏ với lý do "giá trị không được phép", như `0005`. Kiểm ở `pf_read` (xem trước) và lại ở `tw_steps to` (đường ghi), nên một giá trị lọt qua xem trước vẫn không được ghi.
   - **Bản gốc** vẫn chỉ cần `tw_valid` như trước: một Dock bị giấu bằng độ trễ dài (ví dụ 1000) hay tốc độ lặp phím 1 đặt bằng tay vẫn được lưu và trả lại khi hoàn tác. Thu hẹp `tw_valid` sẽ làm macopt từ chối đổi những máy đó và làm hỏng hoàn tác một bản gốc đã lưu (`K_saved_bad`), nên không làm vậy.
   - **Xuất** cũng dùng `tw_valid_from`: macopt không bao giờ ghi ra một file mà chính nó sẽ từ chối khi nhập; dòng đó được đếm vào số "bỏ qua" trên thẻ kết quả (chữ trên thẻ nói thêm "hay không chép").
   - Nguồn: **FACT** (đọc 2026-12-10) một ghi chú cộng đồng nói mức nhỏ nhất bình thường của thanh trượt là `KeyRepeat` 2 (30 ms) và `InitialKeyRepeat` 15 (225 ms) ([gist rizo](https://gist.github.com/rizo/5c217896e1ee556b6fac94a5aaf2ac93)); trang trợ giúp của Apple chỉ mô tả hai thanh trượt, không nêu số ([Apple](https://support.apple.com/guide/mac-help/mchl0311bdb4/mac)). **UNKNOWN**: mức lớn nhất của thanh trượt; 120 là **quyết định** (khoảng 1,8 giây mỗi lần lặp, đủ chậm cho mọi người dùng), không phải giá trị đã kiểm. Giới hạn 5 giây cho số thực cũng là quyết định: mặc định đã biết của macOS (0,2 và 0,5 giây) nằm xa bên trong. **UNKNOWN** (không tìm thấy nguồn): `InitialKeyRepeat 0` sau khi đăng xuất có làm việc gõ phím khó khăn không; khoảng mới tránh câu hỏi đó.
   - Kiểm trên lệnh giả (`profile.sh`, phần "range"): bốn giá trị trên bị bỏ với lý do, giá trị trong khoảng (`expose-animation-duration 0.5`) vẫn nhập được, `tw_run to` với giá trị ngoài khoảng không ghi gì, bản gốc 1000 và 1 được lưu rồi trả lại, và Xuất bỏ chúng.

## 4. Đã kiểm tra ở đâu

- Trên máy này (13.2, Apple silicon), **chỉ đọc**: `defaults help`, `defaults read` sáu miền ở mục 1, quyền đọc/ghi `~/Desktop` và `~/Downloads`.
- Trên lệnh giả: `tests/cases/profile.sh` (xuất trên Mac A: giá trị, không có dòng `host.`, bỏ giá trị không hiểu, mode 600, Desktop bị từ chối thì ghi vào thư mục macopt, `defaults` từ chối hết thì không ghi file, file đọc lại khác nội dung định ghi thì không báo xong; nhập trên Mac B với đường dẫn có dấu cách, dấu nháy đơn, tiếng Việt và tiếng Trung: chỉ dòng khác, Enter không ghi gì, chọn 1 dòng hay `a`, bản gốc được giữ, đọc lại, Dock và Finder khởi động lại một lần, Trả lại tìm thấy, `u` trên màn hồ sơ không làm gì (kể cả với bản ghi khoảng cách thanh menu), `u` trên màn Dock và Finder trả lại hết; file xấu: CRLF, dòng cuối không xuống dòng, id lặp, `²`, `$(…)` và dấu backtick không chạy, giá trị ngoài danh sách, số nguyên có số 0 ở đầu (`0005`), id lạ, dòng `host.` không ghi `-currentHost`, dòng cần macOS 15 trên 14, giá trị hiện tại không hiểu, mã ESC không lên màn hình; không phải hồ sơ, phiên bản 2, quá 64 KB, không đọc được; không có file; lưu bản gốc thất bại thì không ghi; Liquid Glass trên 13.2 và 26 với `n` và `y`; chọn số ngoài danh sách; `defaults` từ chối mọi lần đọc thì mọi dòng bị bỏ và màn hình không nói "đã khớp"; macOS từ chối ghi `com.apple.universalaccess` giữa loạt thì dòng đó thất bại, không giữ bản ghi, còn dòng Dock vẫn xong và được giữ; Downloads không liệt kê được thì được nêu tên; tên file có mã ESC được liệt kê không có mã đó; file chỉ có dòng đầu nói file không có công tắc nào, file có một dòng đã giống và một dòng không hiểu nói máy đã khớp; Intel trên 15). Năm lần cố tình làm hỏng (bỏ lọc `host:` khi nhập, bỏ lọc khi xuất, bỏ `tw_valid`, Enter chọn hết, luôn nói "đã khớp") đều làm ca thử thất bại. Bản review tìm ra ba lần làm hỏng còn sống (bỏ phép so khi đọc lại file xuất, liệt kê tên file không qua `cf_show`, `u` trên màn hồ sơ trả lại cả dòng theo máy); ca thử đã thêm kiểm tra cho cả ba (với lần thứ ba: màn hồ sơ không còn `u`, và `u` ở đó không ghi gì). **FACT**, qua `t.sh` sau khi sửa: năm lần làm hỏng (bỏ phép so khi đọc lại, bỏ `cf_show` khi liệt kê, đưa `u` cũ trở lại màn hồ sơ, bỏ kiểm tra số nguyên viết đúng dạng trong `tw_valid`, trả câu chốt "không có gì để đổi" về điều kiện cũ) đều làm `profile` thất bại, còn bản không làm hỏng thì qua. Một lần chạy với `UI_COLOR=1` (bước chạy nền như trong app thật) cho cùng kết quả.
- `tests/cases/profilemac.sh` (loại **write**, chỉ chạy trên CI, **chưa từng chạy**): xuất, đổi tay "Recent apps in the Dock", nhập (`a`), đọc lại, Trả lại đưa về giá trị đổi tay, rồi ca thử tự trả giá trị ban đầu.
- Lệnh giả chỉ chứng minh logic của macopt, không chứng minh macOS phản ứng ra sao.

## 5. UNKNOWN

- Hiệu lực thật của từng khoá sau khi nhập trên 26 và 27 (một số khoá đã được ghi là mất tác dụng trên 26). Cách kiểm tra: xuất trên một Mac, nhập trên Mac 26/27, xem từng thay đổi.
- Mac có MDM ép preference: `defaults write` vào miền người dùng có thể đọc lại đúng mà không có hiệu lực. Cần thử trên Mac được quản lý.
- Hộp thoại quyền riêng tư khi terminal đọc Desktop/Downloads lần đầu trên 10.15 trở lên: không thử được ở đây (terminal trên máy này đã có quyền).
