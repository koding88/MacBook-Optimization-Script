# Xác minh: công tắc gõ văn bản (dấu nháy, gạch ngang, chính tả) và Cửa sổ & Mission Control (macOS 10.15 → 27)

- Ngày: 2026-12-10. Tính năng A5 của bản 2.1: phần **Gõ văn bản** thêm vào màn Interface › Finder, ảnh chụp, bàn phím; màn mới Interface › Cửa sổ, Mission Control.
- Phương pháp: đọc nguồn công khai (URL bên dưới; nguồn nào **đã đọc lại** trong phiên này thì ghi "đọc 2026-12-10", nguồn nào chỉ lấy từ bản review A5 thì ghi "theo bản review A5, chưa đọc lại") và chạy vài lệnh **chỉ đọc** trên máy cục bộ (M2 Pro, **macOS 13.2 22D49**, không sudo). Không ghi bất kỳ khoá nào lên máy này; mọi lần ghi đều chạy trên lệnh `defaults` giả (`tests/fake.sh`).
- Quy ước: **FACT** = đã thấy trực tiếp (ghi rõ phiên bản). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.

---

## 1. Thay thế văn bản (NSGlobalDomain)

**Kết luận ngắn:** năm khoá `NSAutomaticQuoteSubstitutionEnabled`, `NSAutomaticDashSubstitutionEnabled`, `NSAutomaticSpellingCorrectionEnabled`, `NSAutomaticCapitalizationEnabled`, `NSAutomaticPeriodSubstitutionEnabled` là kiểu bool trong miền toàn cục. Khoá vắng nghĩa là **bật** (mặc định của macOS). Đây là sở thích của người viết code hoặc tài liệu, không phải tối ưu, nên không nằm trong bộ gợi ý (`r`) và không nằm trong Quick optimize.

**FACT**
- Máy cục bộ **13.2**, `defaults read-type NSGlobalDomain <khoá>`: Quote, Dash, SpellingCorrection → "does not exist"; Capitalization, PeriodSubstitution → "Type is boolean", giá trị đọc ra là `1`. Tức là khoá có thể đã có giá trị dù người dùng chưa từng đụng tới (nhận định "cả năm khoá chưa đặt" trong đề xuất đầu là sai).
- Máy cục bộ 13.2: `defaults find NSAutomaticQuoteSubstitutionEnabled` → không có miền nào; `defaults find NSAutomaticCapitalizationEnabled` → đúng một miền (miền toàn cục), không có app nào đặt riêng.
- mathiasbynens/dotfiles `.macos` ghi cả năm khoá về `false` ("annoying when typing code"); cũng có công tắc riêng cho Safari (`com.apple.Safari WebAutomaticSpellingCorrectionEnabled`) và cho Messages (`SOInputLineSettings`, có `automaticQuoteSubstitutionEnabled`). Đọc 2026-12-10. https://raw.githubusercontent.com/mathiasbynens/dotfiles/main/.macos
- nix-darwin `NSGlobalDomain.nix` khai báo các khoá này kiểu bool (theo bản review A5, chưa đọc lại). https://raw.githubusercontent.com/nix-darwin/nix-darwin/master/modules/system/defaults/NSGlobalDomain.nix
- macos-defaults ghi `NSAutomaticPeriodSubstitutionEnabled` đã thử trên Sonoma (theo bản review A5, chưa đọc lại). https://raw.githubusercontent.com/yannbertrand/macos-defaults/main/docs/keyboard/applekeyboardaddperiodwithdoublespace.md
- Hướng dẫn Apple (Keyboard › Text Input, bản 26 và 27) có "Correct spelling automatically", "Capitalize words automatically", "Add period with double-space" và **một** công tắc "Use smart quotes and dashes" (theo bản review A5, chưa đọc lại). https://support.apple.com/guide/mac-help/mchl84525d76/mac , https://support.apple.com/en-vn/guide/mac-help/change-input-sources-settings-mchl84525d76/26/mac

**INFERENCE**
- App chỉ đọc khoá khi mở, nên app đang mở phải mở lại (cột `after` = `apps`, giống các khoá cửa sổ của màn Hiệu ứng).
- Vì System Settings gộp dấu nháy và gạch ngang làm một, macopt tách thành hai dòng thì Settings có thể hiện trạng thái lẫn lộn khi hai khoá khác nhau. Màn hình nói rõ điều này.

**UNKNOWN**
- System Settings 26/27 còn ghi đúng các khoá NSGlobalDomain này, và app trên 26/27 còn đọc chúng hay không. Cách kiểm tra: trên Mac 26 và 27, tắt bằng macopt, mở lại TextEdit, gõ `"` và `--`.

## 2. Xếp cửa sổ (com.apple.WindowManager)

**Kết luận ngắn:** bốn khoá bool có từ **macOS 15**; khoá vắng nghĩa là **bật**. Kéo lên thanh menu để phủ kín màn hình cần **15.1**. Không đổi Stage Manager (`GloballyEnabled`).

**FACT**
- Rectangle (`MacTilingDefaults.swift`): miền `com.apple.WindowManager`, khoá `EnableTilingByEdgeDrag`, `EnableTilingOptionAccelerator`, `EnableTiledWindowMargins`, `EnableTopTilingByEdgeDrag`; chú thích "added in macOS 15 Sequoia", "These are enabled by default" (khoá vắng → coi là bật); top-edge được chặn dưới 15.1; khi tắt chỉ ghi `false` và `synchronize()`, **không** khởi động lại tiến trình nào. Đọc 2026-12-10. https://raw.githubusercontent.com/rxhanson/Rectangle/main/Rectangle/Utilities/MacTilingDefaults.swift
- Raycast macos-tweaks `windows.ts`: `EnableTiledWindowMargins` minMacOS 15.0, mặc định true; không có ghi chú nào về khởi động lại tiến trình. Đọc 2026-12-10. https://raw.githubusercontent.com/raycast/extensions/main/extensions/macos-tweaks/src/tweaks/windows.ts
- nix-darwin `WindowManager.nix` khai báo các khoá (theo bản review A5, chưa đọc lại). https://raw.githubusercontent.com/nix-darwin/nix-darwin/master/modules/system/defaults/WindowManager.nix
- Hướng dẫn Apple mchlp1119, trang ghi là cho **macOS 27**: mục Windows có "Drag windows to left or right edge of screen to tile", "Hold ⌥ key while dragging windows to tile", "Tiled windows have margins", "Drag windows to menu bar to fill screen"; mục Mission Control có "Group windows by application", "Automatically rearrange Spaces based on most recent use". Đọc 2026-12-10. https://support.apple.com/guide/mac-help/mchlp1119/mac ; mchl118087b0 theo bản review A5, chưa đọc lại: https://support.apple.com/guide/mac-help/mchl118087b0/mac
- Máy cục bộ **13.2**: `defaults read-type com.apple.WindowManager` → `GloballyEnabled`, `AutoHide` là boolean; bốn khoá xếp cửa sổ → "does not exist" (13.2 chưa có tính năng này).

**INFERENCE**
- Tên khoá còn đúng trên 26/27 vì Rectangle và Raycast vẫn dùng; chưa có nguồn ghi đã thử trên 27.
- Tắt lề không chắc xoá hết khe hở: theo bản review A5, một thread Apple Community (256129660) có người báo vẫn còn lề. Ngày 2026-12-10 thread này chuyển hướng về support.apple.com, không mở được, nên màn hình chỉ nói "có thể vẫn còn khe hở nhỏ", không nói "có người báo".

**UNKNOWN**
- macOS có áp dụng khoá ngay khi ghi bằng `defaults write` không, hay phải đăng xuất. Không thử được ở đây (13.2 không có tính năng, và máy này không được ghi). Cách kiểm tra: trên Mac 15/26/27, tắt "Kéo vào cạnh" bằng macopt rồi kéo một cửa sổ vào cạnh màn hình ngay, không đăng xuất.
- Chuỗi `enableTiledWindowMargins` mà ipsw-diffs ghi là thêm ở 15.4: chưa rõ nghĩa.

## 3. Mission Control (com.apple.dock)

**FACT**
- macos-defaults: `expose-group-apps` kiểu bool, mặc định false, đã thử trên Big Sur, Ventura, Sonoma; `mru-spaces` kiểu bool, mặc định true, đã thử trên Mojave, Catalina, Big Sur, Monterey, Ventura, Sonoma, Sequoia; cả hai dùng `killall Dock`. Đọc 2026-12-10. https://raw.githubusercontent.com/yannbertrand/macos-defaults/main/docs/mission-control/expose-group-apps.md , https://raw.githubusercontent.com/yannbertrand/macos-defaults/main/docs/mission-control/mru-spaces.md
- `.macos` ghi `mru-spaces` false, và dùng tên khoá **cũ** `expose-group-by-app` (không phải `expose-group-apps`) cho việc gom cửa sổ. Đọc 2026-12-10.
- Máy cục bộ 13.2: `expose-group-apps`, `mru-spaces` → "does not exist".

**UNKNOWN**
- `expose-group-apps` trên 10.15: nguồn chỉ ghi từ Big Sur, và `.macos` dùng tên cũ `expose-group-by-app`, nên trên bản cũ có thể khoá mang tên khác. Cả hai khoá trên 26/27 chưa có nguồn ghi đã thử.

## 4. Quyết định

1. Mọi dòng có `rec` `-`: không dòng nào được chọn sẵn, Quick optimize không đụng tới. Màn Cửa sổ không có dòng `r` (trước đây `tw_screen` sẽ ghi "không có mục nào cho bản macOS này", sai với một màn chỉ toàn sở thích).
2. Cổng (`requires`): ba khoá xếp cửa sổ `min:1500`, kéo lên thanh menu `min:1501` (theo Rectangle), `expose-group-apps` `min:1100` (bản sớm nhất có nguồn ghi đã thử; 10.15 bị làm mờ thay vì đoán, vì ở đó khoá có thể mang tên cũ `expose-group-by-app`). Phần gõ văn bản và `mru-spaces` không có cổng. Không phụ thuộc chip.
3. Cột `after` của khoá WindowManager là `ua`: không khởi động lại gì (giống Rectangle), thẻ kết quả nói "nếu chưa thấy thay đổi, hãy đăng xuất rồi đăng nhập lại", và ghi chú trên màn hình nói rõ macopt chưa kiểm chứng khoá có hiệu lực ngay. Không đoán `logout`, không `killall WindowManager`. Khi đã thử được trên Mac 15+, đổi thành rỗng nếu khoá có hiệu lực ngay.
4. Có thêm `EnableTilingOptionAccelerator` để tắt xếp cửa sổ trọn vẹn. Không có `GloballyEnabled` (Stage Manager là tính năng bật/tắt từ Control Center, không phải tinh chỉnh).
5. Hoàn tác: giá trị gốc lưu ở `tw.<id>` như mọi công tắc Interface; Put everything back khôi phục phần `text` cùng mục Finder và phần `windows` ở mục mới; uninstall.sh gom vào dòng "Interface: …". Không có gì không hoàn tác được.
6. Ghi chú trên màn hình: dấu nháy và gạch ngang là một công tắc trong System Settings; app có công tắc riêng (Sửa › Thay thế, Safari, Tin nhắn) có thể bỏ qua; dấu ✓ chỉ chứng minh macOS lưu giá trị, không chứng minh mọi app làm theo; tắt lề có thể vẫn còn khe hở nhỏ (lời rào, vì nguồn chưa mở được).

## 5. Đã kiểm tra ở đâu

- Trên máy này (13.2, Apple silicon), **chỉ đọc**: các lệnh `defaults read-type`, `defaults read`, `defaults find` ở trên.
- Trên lệnh giả (`tests/cases/textwin.sh`, `putback.sh`, `itemreq.sh`): ghi và hoàn tác (mỗi khoá trong 11 khoá được so với tên khoá viết riêng trong bài kiểm thử, để một lỗi gõ tên khoá không lọt qua), khởi động lại Dock, không khởi động lại gì cho phần gõ văn bản và xếp cửa sổ, cổng 10.15/14/15.0/15.1/27 và Intel, giá trị lạ, lưu thất bại, ghi thất bại, Put everything back. Lệnh giả chỉ chứng minh logic của macopt, không chứng minh macOS phản ứng ra sao.
- Chưa chạy: `tests/cases/windows.sh` và phần thêm vào `tests/cases/finder.sh` (kind write, chỉ chạy trên CI: macOS 15 và 26, Intel và Apple silicon). Chưa có Mac 26/27 thật để thử hiệu lực.
