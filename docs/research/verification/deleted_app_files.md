# Xác minh: file của một app đã xóa rồi (Gỡ app › App đã xóa rồi)

- Ngày nghiên cứu: 2026-12-10. Tính năng: Dọn dẹp › Gỡ app kèm file thừa › **d App đã xóa rồi** (`un_gone`, `un_gone_scan`, `un_gone_filter`, `un_gone_id`, `un_g_recheck` trong `src/screens/clean_files.sh`).
- Quyết định gốc: báo cáo review tính năng D1 kết luận DEFER; chủ dự án vẫn muốn làm, nên chỉ làm đúng hình dạng mà review cho phép: một lựa chọn phụ trong Gỡ app, **không** phải mục quét tự động đề xuất xóa. Người dùng chọn một bundle ID; macopt chỉ nói "không tìm thấy app đã cài cho ID này", không bao giờ khẳng định đó là "phần sót lại".
- Phương pháp: đọc mã hiện tại, đọc tài liệu Apple, chạy các lệnh **chỉ đọc** trên máy cục bộ (M2 Pro, **macOS 13.2**, có pin, không sudo): `ls`, `find`, `osascript -l JavaScript src/jxa/appids.js`, `lsappinfo list`, `launchctl list`, `PlistBuddy`. Chỉ ghi lại số đếm và hình dạng tên (chữ thay bằng `w`, số bằng `9`), không ghi tên app nào ra ngoài máy. Kết quả cục bộ chỉ chứng minh cho 13.2.
- Quy ước: **FACT** = đã thấy trực tiếp (ghi rõ ở đâu). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.

---

## 1. Tên nào được coi là bundle ID

**FACT**
- Tài liệu Apple về `CFBundleIdentifier`: "The bundle ID string must contain only alphanumeric characters (A–Z, a–z, and 0–9), hyphens (-), and periods (.). Typically, you use a reverse-DNS format for bundle ID strings. Bundle IDs are case-insensitive."
- Trên máy này, nếu chỉ lọc bằng `un_id_ok` + "có dấu chấm" thì danh sách có cả tên file như `<số>.<đuôi>`, `<a_b_c>.<đuôi>` (dạng `9.w`, `w_w_w.w`), không phải bundle ID.
- Trong bash 3.2 với locale UTF-8, `[A-Za-z]` khớp cả `ó`, `ô` và `[0-9]` khớp `½` (thử bằng `/bin/bash` trên 13.2).
- `~/Library/HTTPStorages` có cả thư mục `<id>` lẫn file `<id>.binarycookies`; `~/Library/Cookies` báo "Operation not permitted" với terminal này (TCC).

**Quyết định**
- Một tên chỉ là ứng viên khi có dạng `chữ[chữ số -]*` rồi ít nhất **hai** phần `.xxx` nữa (ba phần trở lên, chữ ASCII viết ra từng ký tự trong `un_g_idlike`). Bundle ID hai phần (`com.vendor`) sẽ không được liệt kê: bỏ sót là hướng an toàn.
- Chỉ đọc các thư mục mà `un_collect` sẽ dọn theo ID: Application Support, Caches, Preferences (`.plist`), Saved Application State (`.savedState`), HTTPStorages, WebKit, Cookies (`.binarycookies`). Tên `<id>.binarycookies` trong HTTPStorages là file, không phải ID, nên bị bỏ qua; `un_collect` cũng không dọn file đó (để lại, xem mục 3). **Không bao giờ** đọc Containers hay Group Containers (macOS 14+ hỏi quyền "dữ liệu của app khác"; theo ghi nhận của người review spec, Mole ghi "NEVER add Containers/Group Containers").
- Loại hẳn (so chữ thường): `com.apple.*`, `group.*`, `systemgroup.*`, `local.*`, `org.cups.*` (theo ghi nhận của người review spec, Mole #731/#736: mất máy in đã lưu khi dọn `org.cups`; người viết note này không tự mở các issue đó).
- Chỉ mục thật mới tính là ID: một liên kết (symlink) mang tên ID trong các thư mục trên bị bỏ qua (`find ! -type l`), vì `un_try` không bao giờ đi qua liên kết, nên ID đó chỉ dẫn tới màn "không còn file nào".
- Thư mục macOS không cho đọc được nêu tên trên màn hình ("macOS không cho terminal đọc ~/Library/Cookies…"), không bao giờ coi là rỗng.

## 2. Thế nào là "không tìm thấy app"

**FACT**
- `appids.js` (LaunchServices, `URLForApplicationWithBundleIdentifier`) trả `com.apple.finder` và cả `COM.APPLE.FINDER` trên 13.2, mất khoảng 0,05 giây; một ID không có app thì không in gì.
- `lsappinfo list` in `bundleID="<id>"` cho từng app đang chạy.
- `launchctl list` (miền người dùng) in `PID\tStatus\tLabel`; app đang chạy xuất hiện dạng `application.<bundle id>.<số>.<số>` (11 dòng như vậy trên máy này).
- Tìm `.app` sâu 3 cấp trong `/Applications` và `~/Applications` rồi đọc `CFBundleIdentifier` bằng PlistBuddy: dưới 0,1 giây trên máy này.
- `ls /Library/LaunchDaemons /Library/PrivilegedHelperTools` đọc được không cần sudo (13.2).
- Quét thật trên máy này (chỉ đọc, chỉ đếm): **9** ID được liệt kê, 3 trong số đó cùng hai phần đầu với một app đang cài; `~/Library/Cookies` không đọc được. Thời gian khoảng 1 giây. Lần quét này làm trước khi thêm luật file job trong `~/Library/LaunchAgents` và luật bỏ qua liên kết (sau review); hai luật đó chỉ có thể làm số này giảm, chưa quét lại. Người review spec đếm 52 / 28 / 24 / 16 với luật khác (mọi tên có dấu chấm, chỉ LaunchServices và `.app`, chưa loại group./local.); luật ở đây chặt hơn (ba phần, chỉ chữ ASCII, thêm app đang chạy, job launchd và job hệ thống), nên ít hơn.

**Quyết định**
- Một ID bị loại khỏi danh sách khi trong tập {app LaunchServices biết, `.app` sâu 3 cấp, app đang chạy, nhãn launchd đang nạp của người dùng (bỏ `application.` và `.số.số`), tên file trong `~/Library/LaunchAgents`, `/Library/LaunchDaemons`, `/Library/LaunchAgents`, `/Library/PrivilegedHelperTools` (bỏ `.plist`)} có một ID **bằng** nó, **nằm dưới** nó (`<id>.helper`) hoặc **chứa** nó (`com.vendor.app` khi ứng viên là `com.vendor.app.helper`). So sánh không phân biệt hoa thường (Apple: bundle ID không phân biệt hoa thường).
- Job hệ thống và helper đặc quyền: `launchctl list` chạy bằng người dùng không thấy job của miền system, nên một file mang ID đó trong `/Library` được coi là "còn dùng" và ID không được liệt kê. Vì vậy với mục này phần "Xóa tay, cần quyền admin" của Gỡ app không bao giờ hiện: macopt không khuyên xóa tay thứ nó không kiểm được.
- File job của người dùng trong `~/Library/LaunchAgents`: `launchctl list` chỉ thấy job **đang nạp**. Một agent đã bị tắt hoặc chưa nạp không có trong danh sách đó, nhưng file plist của nó vẫn trỏ tới một chương trình (CLI, trình cập nhật ngoài `/Applications`) có thể vẫn còn. Vì vậy chỉ cần có file mang ID đó là ID bị coi là "còn dùng", giống job trong `/Library`; macopt không bao giờ chuyển file agent của người dùng vào Thùng rác trong luồng này (Mole cũng ghi "NEVER add … LaunchAgents", theo người review spec).
- Không đọc được một trong các nguồn đó thì **không liệt kê gì** và nói rõ. LaunchServices phải trả lại `com.apple.finder` (luôn có): nếu `osascript` chạy mà không trả gì thì coi như không đọc được, vì nếu không mọi ID sẽ trông như "không có app".
- ID cùng hai phần đầu (`com.vendor.`) với một app đang cài được đánh dấu "cùng tiền tố với app đã cài" trên danh sách, trên màn chọn và màn xác nhận (theo người review spec, Mole #1388 nêu "multi-product vendors"). Không viết "cùng nhà phát triển": `com.github.*`, `io.github.*` là của nhiều người khác nhau.

**INFERENCE**
- Agent bị tắt trong Cài đặt › Mục đăng nhập (13+) có lẽ không xuất hiện trong `launchctl list` (chưa thử: phải đổi thiết lập trên máy này). Quyết định ở mục 2 không phụ thuộc điều đó: file có mặt là đủ.
- `lsappinfo` chỉ thấy tiến trình LaunchServices biết; `launchctl list` chỉ thấy job của người dùng này. Một CLI thuần, một daemon của hệ thống, một helper đặc quyền, app trên ổ ngoài chưa gắn, app đổi bundle ID đều có thể lọt. Vì vậy câu chữ chỉ nói "không tìm thấy", và người dùng là người khẳng định đã xóa app.

**UNKNOWN**
- LaunchServices có còn trả một app đang nằm trong Thùng rác hay trên ổ ngoài chưa gắn không (nếu có, ID đó bị loại: hướng an toàn). Cách kiểm tra: một Mac thử có app trong Thùng rác.
- App iOS chạy trên Apple silicon: `.app` của chúng không có `Contents/Info.plist`, nên chỉ LaunchServices biết chúng. Dữ liệu của chúng nằm trong Containers, phần macopt không đụng.
- `appids.js` trên 10.15 và 26/27 (chưa có máy).

## 3. Dọn gì và hoàn tác

**Quyết định**
- Tái dùng `un_collect` với đường dẫn app và tên rỗng: không có dòng `.app`, không có dòng theo **tên** app (không biết tên; một tên rỗng sẽ biến thành chính thư mục `Application Support`, `Caches`, `Logs`), không Containers, không Group Containers. Còn lại đúng các mục theo ID: Application Support, Caches, Preferences, ByHost `<id>.<UUID>.plist`, Saved Application State, HTTPStorages, WebKit, Cookies. Dòng `~/Library/LaunchAgents/<id>.plist` của `un_collect` không bao giờ còn ở đây: file đó có mặt thì ID đã bị coi là "còn dùng" (mục 2), và nếu nó xuất hiện sau khi quét thì bước kiểm tra lại dừng việc chuyển. Phần "Xóa tay, cần quyền admin" (mục trong `/Library`) cũng không bao giờ hiện ở luồng này, vì ID có job hay helper trong `/Library` không được liệt kê (mục 2).
- `HTTPStorages/<id>.binarycookies` không được dọn (cả ở Gỡ app thường): thêm vào `un_collect` sẽ đổi luồng gỡ app đã cài, nằm ngoài tính năng này.
- Không có gì được chọn sẵn; trước câu hỏi y, màn hình nói: macopt không chứng minh được không còn gì dùng các file này, chương trình còn dùng sẽ mất thiết lập hoặc tạo lại chúng; các mục vào Thùng rác, Đặt lại dùng được cho tới khi dọn sạch Thùng rác.
- Ngay trước khi Finder chuyển: kiểm tra lại toàn bộ mục 2 cho đúng ID đó (app được cài hoặc chạy trong lúc đó, hay không đọc được gì, đều dừng lại, không chuyển gì), rồi `cf_trash_run` kiểm tra liên kết và thư mục cha như các mục khác.
- Không lưu gì trong `saved.tsv`: Đặt lại trong Finder là cách hoàn tác, nên Put everything back và `uninstall.sh` không cần dòng mới. Kết quả qua `act_result` nên có trong Lịch sử.

**INFERENCE**
- Một plist trong Preferences mà `cfprefsd` còn giữ có thể bị ghi lại ngay sau khi chuyển vào Thùng rác (chưa thử).

## 4. Đã thử ở đâu

- 13.2 Apple silicon, trên **lệnh giả**: `tests/cases/ungone.sh` (kind read) với LaunchServices, lsappinfo, launchctl và Finder giả, thư mục home tên có dấu cách, dấu nháy, tiếng Việt và tiếng Trung. Tám bản cố ý làm hỏng (bỏ loại `group.`, bỏ qua lỗi LaunchServices, thêm Containers, bỏ kiểm tra lại, dùng `[A-Za-z]`, bỏ điều kiện tên rỗng, bỏ job hệ thống, bỏ loại `.binarycookies`) đều làm case thất bại. Sau review: thêm `~/Library/Logs/Other` và `/Library/Application Support/Other` vào dữ liệu giả, nên bỏ điều kiện tên rỗng ở dòng Logs hoặc ở dòng `/Library/Application Support` cũng làm case thất bại; bỏ `! -type l` hoặc bỏ `~/Library/LaunchAgents` khỏi `un_gone_sys` cũng vậy.
- Quét thật (chỉ đọc) trên máy này: số liệu ở mục 2. Chưa chạy Finder thật cho mục này, chưa thử Intel, 10.15–12, 14–27; case write `uninstall.sh` không đổi.

## Nguồn

Các nguồn Mole dưới đây do người review spec đọc; note này chỉ chép lại ghi nhận của họ.

- Apple, CFBundleIdentifier: https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleidentifier
- Apple, NSWorkspace URLForApplication(withBundleIdentifier:): https://developer.apple.com/documentation/appkit/nsworkspace/urlforapplication(withbundleidentifier:)
- Mole, `lib/clean/apps.sh` (chỉ Caches/Logs/Saved State, "NEVER add Containers/Group Containers/LaunchAgents"): https://raw.githubusercontent.com/tw93/Mole/main/lib/clean/apps.sh
- Mole #1388 (từ chối mở rộng: team-id containers, app đổi tên, nhà phát triển nhiều sản phẩm): https://github.com/tw93/Mole/issues/1388
- Mole #1590 (dữ liệu đang dùng trong Application Support bị coi là orphan): https://github.com/tw93/Mole/issues/1590
- Mole #731, #736 (mất máy in, bảo vệ `org.cups`): https://github.com/tw93/Mole/issues/731, https://github.com/tw93/Mole/issues/736
