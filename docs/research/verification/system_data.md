# "Ngoài thư mục của bạn": những gì thường nằm trong System Data, đo được gì mà không cần sudo

Ngày nghiên cứu: 09–10/12/2026. Phạm vi: macOS 10.15 đến 27, Intel và Apple Silicon. Ràng buộc: bash 3.2, chỉ dùng công cụ có sẵn của macOS, không sudo, chỉ đọc.

Quy ước: **FACT** là đã kiểm bằng nguồn (có URL) hoặc bằng lệnh chỉ đọc trên máy tác giả (ghi **LOCAL**: MacBook Pro M2 Pro, macOS 13.2, có pin, không sudo). **INFERENCE** là suy luận. **UNKNOWN** là chưa đủ bằng chứng. Dung lượng đo trên LOCAL chỉ ghi theo bậc độ lớn ("vài GB", "dưới 1 GB"), không ghi số thật; tên thư mục riêng của người dùng cũng không được ghi.

Màn hình: Dọn dẹp › Phân tích dung lượng › lựa chọn 4 "Ngoài thư mục của bạn" (`sd_collect`/`sd_draw` trong `src/screens/clean_info.sh`, đo bằng `cl_kb_vol` trong `src/core/clean.sh`).

---

## 0. Tóm tắt

| Câu hỏi | Kết luận | Mức chắc chắn |
|---|---|---|
| Có dựng lại được con số System Data của cài đặt Dung lượng không? | **Không.** Apple xếp vào đó những gì không thuộc mục nào khác ("anything else it can't account for elsewhere"). Màn hình vì vậy không in tổng, và câu đầu nói rõ điều đó. | FACT (eclecticlight) |
| Lấy các volume của macOS bằng gì? | `diskutil apfs list -plist <container>`, đọc bằng PlistBuddy. Dạng văn bản của `diskutil apfs list` trên 13.2 **bỏ sót** volume Update. | FACT (LOCAL) |
| Data có phải "phần của macOS" không? | Không: Data chứa cả file, ứng dụng và snapshot của người dùng. Chỉ hiện để tham khảo, màu nhạt, không cộng vào đâu. | FACT (LOCAL: Data là volume chứa `/Users`) |
| Đo thư mục hệ thống không cần sudo được không? | Được phần lớn. Chỗ không đọc được thì hiện "≥" (một phần) hoặc "?" (không phần nào), không bao giờ hiện 0. | FACT (LOCAL) |
| Có xoá gì không? | Không. Mỗi dòng chỉ giải thích và trỏ sang màn có sẵn (Chế độ ngủ, Spotlight, Snapshot). | Quyết định |

---

## 1. Volume của container chứa `/`

**FACT (LOCAL)**:
- `diskutil info -plist /` có khoá `APFSContainerReference` (ở đây là container chính). `/` trên 13.2 là snapshot của volume System, nhưng khoá này vẫn chỉ đúng container.
- `diskutil apfs list -plist <container>` trả đúng một container, với `Containers:0:ContainerReference` bằng tên đã hỏi. Mỗi volume có `Roles` (mảng) và `CapacityInUse` (byte).
- Container chính trên LOCAL có các vai trò: System (vài GB), Preboot (vài GB), Recovery (dưới 1 GB), Update (vài MB), Data (phần lớn ổ), VM (thay đổi theo swap, lúc đo vài GB).
- Văn bản của `diskutil apfs list` (không `-plist`) chỉ in System, Preboot, Recovery, Data, VM: **thiếu Update**. Vì vậy macopt dùng plist.
- Apple Silicon còn container riêng: một container có Preboot/xART/Hardware/Recovery (iSCPreboot), một container có Recovery/Update. macopt chỉ lấy container chứa `/`. **INFERENCE**: cài đặt Dung lượng không tính các container này vào System Data.
- Volume VM chứa swap (`/System/Volumes/VM/swapfile*`); `sysctl -n vm.swapusage` báo cùng tổng. Ảnh bộ nhớ `/private/var/vm/sleepimage` lại nằm trên volume **Data** (`df` của `/private/var/vm` là Data). Nên dòng "Ảnh bộ nhớ" và dòng VM không đếm trùng trên 13.2.

Cách đọc: PlistBuddy trên tệp tạm, theo chỉ số (`Print :Containers:0:Volumes:<j>:Roles:0`, `…:CapacityInUse`). Lý do không dùng `plutil -extract … raw`: `man plutil` ghi `raw` chỉ có từ macOS 12. PlistBuddy có từ lâu trước 10.15 (macopt đã dùng nó ở `snp_collect`, `tcc.sh`). Volume không có vai trò, hoặc vai trò ngoài System/Preboot/Recovery/VM/Update/Data, bị bỏ qua. Dung lượng không phải số thì hiện "?".

Hai bản macOS trong cùng một container (ví dụ cài thêm bản beta vào một volume khác) thì có hai System và hai Data. **FACT (LOCAL)**: các volume trong `apfs list -plist` **không** có khoá nhóm volume (`APFSVolumeGroupID` của `diskutil info -plist /` không khớp `APFSVolumeUUID` nào), nên không lọc theo nhóm được. Thay vào đó, **FACT (LOCAL)**: `DeviceIdentifier` của `/` có dạng `diskNsNsN` (snapshot), bỏ phần `sN` cuối thì đúng là `DeviceIdentifier` của volume System; `DeviceIdentifier` của `diskutil info -plist /System/Volumes/Data` đúng là của volume Data. Quyết định: chỉ khi một vai trò System hoặc Data xuất hiện hơn một lần, macopt giữ volume của hệ thống đang chạy và bỏ volume cùng vai trò kia; không khớp được thì giữ tất cả như cũ. Một container chỉ có một bản macOS (trường hợp thường gặp) đi đúng đường cũ, không gọi thêm lệnh nào. **INFERENCE**: trên 10.15 `/` là chính volume System (chưa có snapshot ký số), biểu thức trên vẫn khớp. **UNKNOWN**: chưa thấy một Mac thật có hai bản macOS; chỉ plist giả trong test.

**UNKNOWN**:
- 10.15/11 trên Intel: vai trò Update có không, VM có gắn ở `/private/var/vm` không. macopt xử lý cả hai: dòng nào không có thì vắng; nếu `/private/var/vm` là điểm gắn của volume khác (khác `stat -f %d` với thư mục cha) thì dòng ảnh bộ nhớ ghi "nằm trong VM".
- `diskutil … -plist` có ghi tệp tạm được trên 10.15 mà không hỏi gì không: chưa chạy trên 10.15.

---

## 2. Thư mục hệ thống

Đo bằng `du -skPx` (không theo liên kết, không sang volume khác gắn bên trong, ví dụ App Translocation dưới `/private/var/folders`), **mỗi đường dẫn một lần `du`**: tên thư mục có ký tự xuống dòng (ví dụ `a⏎999 DeviceSupport`) làm một lần `du` cho nhiều đường dẫn in ra một dòng trông như một con số khác (người review thấy thư mục 8 KB hiện 1,0 GB); với một đường dẫn, chỉ lấy số ở đầu kết quả. `du` trả mã khác 0 khi có phần không đọc được: macopt hiện "≥" trước con số. Không có con số nào thì "?". Đọc được một phần mà con số là 0 (thư mục liệt kê được nhưng mọi thứ bên trong đều không đọc được) cũng hiện "?", không bao giờ "≥ 0 B". Thư mục có mà đọc được hết và rỗng thì không hiện dòng.

| Dòng | Đường dẫn | LOCAL (không sudo) | Trỏ sang |
|---|---|---|---|
| Ảnh bộ nhớ | `/private/var/vm/sleepimage` | cỡ GB, đọc được (thư mục `r-x` cho mọi người) | Nguồn & pin › Chế độ ngủ |
| Log hệ thống | `/private/var/db/diagnostics` + `/private/var/db/uuidtext` | dưới 1 GB mỗi thư mục, 0 lỗi. `diagnostics` là `root:admin 750`: đọc được vì tài khoản LOCAL là admin. Tài khoản thường sẽ thấy "≥" hoặc "?" (INFERENCE, đã giả lập trong test) | Không: macOS tự giới hạn (giống `K_lg_unified` của Old logs) |
| macOS tải về | `/System/Volumes/Data/System/Library/AssetsV2` (nếu không có thì `/System/Library/AssetsV2`) | dưới 1 GB, 0 lỗi. Hai đường dẫn cùng thiết bị và cùng inode (firmlink), nên chỉ đo một. Bên trong: phông chữ, từ điển, giọng đọc, mô hình, tài liệu và file cập nhật phần mềm | Không: macOS tự quản lý |
| Apple Intelligence | `AssetsV2/com_apple_MobileAsset_UAF_FM_*` | **Không có** trên LOCAL (13.2 không có Apple Intelligence): dòng này chỉ được test thấy | Không; câu giải thích nói Dọn dẹp › Mô hình AI không xử lý chúng (mục đó chỉ lo Ollama, Hugging Face…; tên dòng là "Apple Intelligence" để không lẫn với mục đó). Trên 27 thêm câu "không có công tắc nào gỡ chúng đi" |
| File tạm | `/private/var/folders` | vài GB, **khoảng 100 dòng lỗi quyền** (thư mục của root và của người dùng khác) → luôn "≥" | Không. KHÔNG cộng thêm `DARWIN_USER_CACHE_DIR`/`TEMP_DIR` vì chúng nằm bên trong (đếm trùng) |
| Chỉ mục Spotlight | `/System/Volumes/Data/.Spotlight-V100` | không đo được (1 dòng lỗi, không có số) → "?" | Dọn dẹp › Spotlight (xem trạng thái, dựng lại khi tìm kiếm trục trặc; không gợi ý theo dung lượng vì dung lượng là "?") |
| Bản cập nhật iOS | `~/Library/iTunes/* Software Updates` | có thư mục, rỗng → không hiện | Không; cài đặt Dung lượng tính vào "Tệp iOS" |
| Hỗ trợ thiết bị | `~/Library/Developer/Xcode/* DeviceSupport` | không có trên LOCAL | Dọn dẹp › Cache công cụ lập trình › Mục thêm của Xcode (chuyển bản cũ vào Thùng rác; xem `xcode_extras.md`) |

Đo cả bảng trên LOCAL (cache ấm): khoảng 1–2 giây. **UNKNOWN**: thời gian lần đầu (cache lạnh) với `/private/var/folders` rất lớn. Màn hình nằm sau một lựa chọn, nên mở Phân tích dung lượng không đo gì (test kiểm điều này).

Về File tạm, **FACT (LOCAL)**: `/System/Library/LaunchDaemons/com.apple.bsd.dirhelper.plist` chạy `/usr/libexec/dirhelper` khi nạp (`RunAtLoad`) và mỗi ngày lúc 3:35, với `CLEAN_FILES_OLDER_THAN_DAYS=3`; `strings` của dirhelper có "Cleanup At Startup", `-machineBoot`, `-cleanTemporaryItems`. **INFERENCE**: macOS tự xoá file tạm cũ khi khởi động và mỗi ngày một lần; câu trên màn hình nói đúng chừng đó.

Không đưa vào: Tin nhắn và Mail (cài đặt Dung lượng có mục riêng cho chúng: INFERENCE, chưa kiểm trên 26/27). Snapshot cục bộ và bản sao lưu iPhone đã có màn "Snapshot, sao lưu iPhone": màn này chỉ trỏ sang.

---

## 3. Apple Intelligence và "Tệp iOS"

- **FACT** ([eclecticlight, 20/12/2025](https://eclecticlight.co/2025/12/20/explainer-storage-settings/), tải 09/12/2026): System Data "can include temporary files like caches, snapshots, and anything else it can't account for elsewhere"; cài đặt Dung lượng có mục riêng "iOS files" (bản sao lưu và firmware thiết bị) và tính các thành phần hỗ trợ AI vào mục macOS.
- **FACT** ([MacRumors, 23/09/2026](https://macrumors.com/2026/09/23/apple-intelligence-30gb-some-macs-macos-27), tải 09/12/2026): Apple nêu tới 14 GB cho Apple Intelligence; đo thực 20–30 GB; trên macOS 27 không còn công tắc tắt Apple Intelligence để gỡ mô hình. Vì vậy macopt không bao giờ gợi ý "tắt trong Cài đặt hệ thống", và trên 27 nói rõ là không có công tắc.
- **Nguồn cộng đồng** ([tejyash/delete-apple-intelligence-macos](https://github.com/tejyash/delete-apple-intelligence-macos), tải 09/12/2026): tên thư mục `com_apple_MobileAsset_UAF_FM_*` dưới `/System/Volumes/Data/System/Library/AssetsV2` (macOS 26.0.1). Màn hình ghi rõ tên thư mục lấy từ nguồn cộng đồng.
- **UNKNOWN**: trên 26 và 27, các thư mục này có đọc được không cần sudo không; tên có đổi không. Cần chạy trên một Mac 26 và một Mac 27 có Apple Intelligence bật.

---

## 4. Những điều có thể làm người dùng hiểu sai, và cách màn hình tránh

1. Tổng không khớp Storage → không in tổng; câu đầu nói không dựng lại được System Data.
2. Data gồm file của người dùng → dòng nhạt, chú thích "gồm cả file của bạn", không cộng. Hai bản macOS trong một container → chỉ hiện System và Data của bản đang chạy (mục 1).
3. `/private/var/folders` là cận dưới → "≥" và chú thích "≥/?" nói phần đó thuộc macOS hoặc người dùng khác, macopt không hỏi mật khẩu ở đây.
4. Bản sao APFS (clone) được `du` đếm ở mỗi bản → câu cuối nói con số có thể lớn hơn chỗ thật sự chiếm (INFERENCE: `du` cộng `st_blocks` của từng tệp, không biết khối dùng chung).
5. Không gợi ý xoá AssetsV2, log hệ thống, chỉ mục Spotlight. Dòng Spotlight chỉ nói màn Spotlight cho xem trạng thái và dựng lại được khi tìm kiếm trục trặc, không nói "nếu thấy quá lớn" (người dùng không có quyền root chỉ thấy "?"). Apple Intelligence, bản cập nhật iOS và bản sao lưu iPhone ghi đúng mục Storage thật (macOS, Tệp iOS; eclecticlight ở mục 3 nói "iOS files" gồm bản sao lưu và firmware).

---

## 5. Đã kiểm ở đâu

- LOCAL (13.2, Apple Silicon): chạy `sd_collect`/`sd_draw` thật trên máy, chỉ đọc. Có đủ 6 dòng volume, các dòng thư mục ở mục 2, "≥" ở File tạm, "?" ở Spotlight; khoảng 2 giây.
- `tests/cases/sysdata.sh` (read, chạy được ở mọi máy): `diskutil` giả, cây thư mục tự tạo dưới thư mục của test (`SD_ROOT`). Kiểm thứ tự và nội dung dòng volume, volume không vai trò hoặc vai trò lạ bị bỏ, không có dòng tổng, "≥"/"?", tên thư mục có dấu cách, dấu nháy, tiếng Việt, tiếng Trung và ký tự xuống dòng, thư mục đọc được một phần mà bằng 0, hai bản macOS trong một container, không có thư mục nào hoặc thư mục rỗng thì không có lời giải thích nào cho dòng vắng, chỉ có `/System/Library/AssetsV2`, câu macOS 27 chỉ hiện trên 27, ảnh bộ nhớ nằm trong VM, `diskutil` hỏng/thiếu/nói về container khác, bố cục 10.15 Intel giả, mở Phân tích dung lượng không đo gì, không gọi sudo, và mọi dòng vừa 50 và 78 cột ở cả ba ngôn ngữ.
- **Chưa kiểm** (cần CI hoặc máy khác): Intel, 10.15–12, 14–27 thật; tài khoản không phải admin; Mac có Apple Intelligence.

## Nguồn

- Lệnh chỉ đọc trên LOCAL, 09–10/12/2026: `diskutil info -plist /`, `diskutil apfs list`, `diskutil apfs list -plist`, `du -skPx`, `df -k`, `ls -ld`, `stat -f '%d %i'`, `sysctl -n vm.swapusage`, `mount`, `plutil -p` (dirhelper), `strings /usr/libexec/dirhelper`, `man plutil`, `man du`.
- https://eclecticlight.co/2025/12/20/explainer-storage-settings/ (09/12/2026)
- https://macrumors.com/2026/09/23/apple-intelligence-30gb-some-macs-macos-27 (09/12/2026)
- https://github.com/tejyash/delete-apple-intelligence-macos (09/12/2026)
