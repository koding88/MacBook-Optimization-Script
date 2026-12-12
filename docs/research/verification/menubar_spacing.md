# Xác minh: khoảng cách icon trên thanh menu (NSStatusItemSpacing, NSStatusItemSelectionPadding)

- Ngày: 2026-12-10. Tính năng D2 của bản 2.1: phần **Thanh menu** thêm vào cuối màn Interface › Cửa sổ, Mission Control (dòng 7 và 8).
- Phương pháp: đọc nguồn công khai (URL bên dưới, đều **đọc 2026-12-10**) và chạy vài lệnh **chỉ đọc** trên máy cục bộ (M2 Pro, **macOS 13.2**, không sudo). Không ghi khoá nào lên máy này; mọi lần ghi đều chạy trên lệnh `defaults` giả (`tests/fake.sh`, `tests/cases/menubar.sh`).
- Quy ước: **FACT** = đã thấy trực tiếp (ghi rõ phiên bản). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.
- Quyết định ràng buộc của trưởng nhóm: chỉ mở trên bản macOS có nguồn đáng tin cho thấy **hai khoá này** có tác dụng; nơi khác làm mờ kèm lý do thật (26 nếu không có nguồn, 27 luôn luôn); lưu theo máy (`defaults -currentHost`); không bao giờ đưa vào hồ sơ cài đặt xuất ra.

---

## 1. Hai khoá và cách ghi

**FACT**
- Mọi nguồn dưới đây dùng cùng một dạng: `defaults -currentHost write -globalDomain NSStatusItemSpacing -int N` và `... NSStatusItemSelectionPadding -int N`; hoàn tác bằng `defaults -currentHost delete -globalDomain <khoá>`. Không có tài liệu nào của Apple.
- Một người trong thread v2ex (14.5) cho biết lệnh ghi vào `~/Library/Preferences/ByHost/.GlobalPreferences.<id>.plist`, tức tệp gắn với máy (ByHost). https://v2ex.com/t/1047186
- Máy cục bộ **13.2**: `defaults -currentHost read-type -globalDomain NSStatusItemSpacing` và `defaults -currentHost read NSGlobalDomain NSStatusItemSpacing` / `NSStatusItemSelectionPadding` → "The domain/default pair of (kCFPreferencesAnyApplication, …) does not exist", mã thoát 1. `defaults -currentHost read NSGlobalDomain` (cả miền) → mã 0, in dạng `{` rồi mỗi khoá thụt 4 dấu cách, giống miền không có `-currentHost`. Tức là dạng tên miền `NSGlobalDomain` dùng được cùng `-currentHost`, và thông báo "does not exist" giống hệt khoá thường (`tw_get` nhận ra khoá vắng).
- nix-darwin PR #872 (17/02/2024, đóng không merge): "Both of these options are unset by default." https://www.github.com/LnL7/nix-darwin/pull/872

**INFERENCE**
- Giá trị mặc định khi khoá vắng: các nguồn mâu thuẫn (9to5mac và trymainspring nói 16; một người trên v2ex nói "hình như là 6"). macopt không ghi con số mặc định nào, chỉ hiện "Mặc định" khi khoá vắng, và hoàn tác bằng cách xoá khoá.

## 2. Bản macOS nào có nguồn cho thấy có tác dụng

**FACT**
- **macOS 14**: josherrickson (đường dẫn ghi 2023/12/16): "I've tested this only on macOS 14, Sonoma", dùng `-int 12` / `-int 8`, "Log out and back in to see the results". https://josherrickson-public.pgs.sh/blog/mac-menu-bar-spacing.html
- **macOS 14.5**: thread v2ex (2024): một người "试了下，的确紧凑的多" (thử rồi, gọn hơn hẳn); người mở thread nói phải đăng xuất rồi đăng nhập lại; một người khác trên 14.5 nói ghi xong "好像不起作用" và được trả lời "要重启". https://v2ex.com/t/1047186
- MacStories (không ghi ngày; ảnh trong trang gợi ý 06/2024, khi 14 là bản phát hành; INFERENCE về phiên bản): tác giả tự thử 7, 10 và mặc định, có ảnh so sánh; "Log out of your account or reboot your Mac for the changes to take effect." https://www.macstories.net/?p=75883
- **macOS 15**: không tìm thấy nguồn nào **nêu tên hai khoá** và nói đã thử trên 15. Ứng dụng Menu Bar Spacing có bản 1.1.0 "for macOS 15 or later" nhưng chỉ nói đổi "hidden system settings", không nêu khoá. trymainspring ghi "These keys work on macOS 13 Ventura, 14 Sonoma, and 15 Sequoia" nhưng không có tác giả, không nói đã thử, và nêu một khoá thứ ba (`NSStatusItemMinimumSpacing`) không nguồn nào khác nhắc: không đủ tin cậy. https://sindresorhus.com/menu-bar-spacing , https://trymainspring.com/blog/tighten-menu-bar-spacing-mac
- **macOS 26**: ứng dụng Menu Bar Spacing "Requires macOS 26 or later" (không nêu khoá); "Because of a macOS 26 bug, third-party menu bar apps must be relaunched". 9to5mac 22/05/2026 dùng `-int 8` cho cả hai khoá, "The default spacing between items is 16", "log out and log in again", nhưng **không nêu phiên bản macOS**. https://9to5mac.com/2026/05/22/how-to-stop-menu-bar-items-being-hidden-behind-the-macbook-pro-notch/
- **macOS 27**: trang Menu Bar Spacing: "no longer works on macOS 27 as Apple rewrote the menu bar" và "did not include the required hidden settings to adjust spacing". Ngược lại, một người trên TidBITS Talk (25/09/2026) nói các lệnh Terminal trên chạy được trên 27 sau khi đăng xuất hoặc khởi động lại. https://talk.tidbits.com/t/menu-bar-icons-can-finally-cross-the-notch-in-macos-27/34217
- **macOS 27**, nguồn thứ hai: nhà phát triển BetterTouchTool (Andreas Hegenberg, 14/09/2026), trả lời câu hỏi "Does the menubar spacing still works on MacOS 27?": "as far as I currently know this is no longer possibe on macOS 27." (đọc ngày 10/12/2026). https://community.folivora.ai/t/42523
- **Dưới 14**: Bartender 4 (2020–2021) đổi được khoảng cách trên Big Sur (MacRumors, không nêu khoá). Không có nguồn nêu tên khoá đã thử trên 10.15–13. https://forums.macrumors.com/threads/menu-bar-spacing.2242794/

**INFERENCE**
- Hai khoá rất có thể cũng có tác dụng trên 15 và 26 (ứng dụng của Sorhus chạy trên đó, và 9to5mac viết khi 26 là bản hiện hành), nhưng đó là suy luận, không phải nguồn nêu khoá.

**UNKNOWN**
- Tác dụng trên 15, 26 và dưới 14. Cách kiểm tra: trên Mac có notch chạy bản đó, ghi `-int 8` cho cả hai khoá, đăng xuất, đăng nhập, so ảnh thanh menu.
- Trên 27: các nguồn mâu thuẫn (Sorhus và nhà phát triển BetterTouchTool nói không còn; một người dùng diễn đàn nói còn), chưa ai thử ở đây. Vì vậy ghi chú trên màn hình chỉ nói "các ứng dụng từng dùng hai khoá này nói chúng không còn tác dụng", không khẳng định như một sự thật. Theo quyết định của trưởng nhóm, 27 luôn bị làm mờ.
- Có miền khác (một số hướng dẫn nhắc `com.apple.controlcenter`) hay không: chưa kiểm.

## 3. Quyết định

1. Hai dòng trong `TW_ROWS` (part `menubar`, id `host.NSStatusItemSpacing` và `host.NSStatusItemSelectionPadding`), miền `host:NSGlobalDomain`, kiểu `int`, khoảng cho phép `0 16`, giá trị muốn `8` (theo 9to5mac), `after` = `logout`, `rec` = `-` (không chọn sẵn, Quick optimize không đụng tới).
2. Cổng `min:1400 upto:14`: chỉ macOS 14, bản duy nhất có nguồn nêu khoá và nói đã thử. Không phụ thuộc chip (Intel và Apple silicon như nhau). Trên 13 trở xuống và trên 15, 26, 27, dòng mờ với cùng một lý do "Chỉ macOS 14" (`K_why_os_only`: `item_req` nói vậy khi `min:N00` và `upto:N` cùng một bản). Bản đầu nói "Cần macOS 14 trở lên" trên 13 và "Chỉ macOS 14 trở xuống" trên 15, nên mỗi câu gợi ý một khoảng sai (bản review sau khi gộp tìm ra); dòng Electron (`min:2600 upto:26`) cũng đổi thành "Chỉ macOS 26". Ghi chú trên màn hình nói rõ đây là bản duy nhất có nguồn, và trên 27 Apple đã viết lại thanh menu, các ứng dụng từng dùng hai khoá nói chúng không còn tác dụng (lời các nguồn, không phải điều macopt đã thử). Không thêm token "notch": `item_req` không có, và người không có notch vẫn có thể muốn thanh menu gọn hơn.
3. Tiền tố `host:` trong cột domain: một hàm nhỏ `tw_defaults` trong `src/core/tweak.sh` thêm `-currentHost` và bỏ tiền tố khi gọi `defaults`; `tw_get`, `tw_snap`, `tw_write` gọi qua nó. `tw_cur` và `tw_restore` không cần sửa (bản review nói cần sửa, nhưng mã hiện tại chỉ đọc/ghi qua ba hàm kia). Vì `TW_DOM` giữ nguyên tiền tố, ảnh chụp của `tw_snap` tách riêng `host:NSGlobalDomain` khỏi `NSGlobalDomain`: một khoá cùng tên ở miền chung không bao giờ bị đọc nhầm.
4. Dấu ✓ chỉ chứng minh macOS đã lưu giá trị; có hiệu lực sau khi đăng xuất (thẻ kết quả nói vậy qua `K_tw_n_logout`). Không khởi động lại tiến trình nào.
5. Số nguyên được xử lý như các dòng số khác (`tw_good`): giá trị ≤ 8 coi như đã đạt (nhỏ hơn là gọn hơn). Giá trị ngoài 0–16 (ví dụ 20) vẫn hiện ra nhưng macopt không lưu được để hoàn tác nên không đổi gì; giá trị không phải số (âm, chữ) hiện "Không rõ" và cũng không đổi gì.
6. Hoàn tác: giá trị gốc ở `tw.host.<khoá>` như mọi công tắc Interface; `u` trên màn và Put everything back (mục Cửa sổ, Mission Control) khôi phục cả khi máy đã lên bản bị làm mờ; uninstall.sh gom vào dòng "Interface: …, menu bar …". Không có gì không hoàn tác được.
7. Không xuất vào hồ sơ cài đặt: giá trị ByHost gắn với UUID phần cứng của máy. Dòng nào có miền bắt đầu bằng `host:` là giá trị theo máy; tính năng xuất hồ sơ (A6) phải bỏ qua chúng.

## 4. Đã kiểm tra ở đâu

- Trên máy này (13.2, Apple silicon), **chỉ đọc**: các lệnh `defaults -currentHost read`/`read-type` ở mục 1.
- Trên lệnh giả: `tests/cases/menubar.sh` (ghi, đọc lại và xoá bằng `-currentHost`, không đụng miền chung; lệnh `defaults` giả, như lệnh thật, báo miền `host:…` không tồn tại khi thiếu `-currentHost`; cột `rec` là `-`; giữ bản gốc và trả lại, thẻ nói đăng xuất, không khởi động lại gì, cổng 10.15/13/14/15/26/27 và Intel, `u` và Put everything back trên 27, giá trị 20, -4, abc, lưu thất bại, `defaults` từ chối), `tests/cases/putback.sh`, `tests/cases/itemreq.sh`. Một bộ thử riêng (không đưa vào kho) chạy 38 dòng có sẵn qua `tw_get`, `tw_snap`+`tw_cur`, `tw_set`, `tw_set absent`, `tw_restore` với `tweak.sh` trước và sau thay đổi: lời gọi `defaults`, kết quả và trạng thái giống hệt từng byte. Lệnh giả chỉ chứng minh logic của macopt, không chứng minh macOS phản ứng ra sao.
- Chưa thử trên Mac 14 thật (đường bật của tính năng chỉ chạy trên lệnh giả), chưa có Mac 15/26/27.
