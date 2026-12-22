# Sẵn sàng cho ngày Rosetta ngừng hỗ trợ (Tổng quan › App chỉ chạy trên Intel)

Ngày kiểm tra: 2026-12-10. Phạm vi: mở rộng màn hình “App chỉ chạy trên Intel” (chỉ Apple silicon) thành một màn hình “sẵn sàng cho Rosetta”: thêm plug-in, chương trình trong `/usr/local/bin`, câu nói của Apple theo từng bản macOS, và một lựa chọn cài Rosetta. Không thêm mục menu mới.

Quy ước: **FACT** = đã kiểm chứng (URL hoặc output LOCAL). **INFERENCE** = suy luận từ các FACT. **UNKNOWN** = chưa đủ bằng chứng.

Máy LOCAL: MacBook Pro Apple silicon (M2 Pro), macOS 13.2, có pin. Mọi lệnh LOCAL đều chỉ đọc, không sudo. Tên app, plug-in và chương trình thật trên máy không được ghi lại ở đây; ví dụ trong ghi chú và trong test là tên bịa.

---

## TL;DR

| Kết luận | Bằng chứng |
|---|---|
| macOS 27 là bản cuối Rosetta chạy được mọi app; từ macOS 28 chỉ còn cho một số game cũ. | FACT, §1 |
| Từ macOS 26.4, máy có thể hiện thông báo khi mở app cần Rosetta. | FACT, §1 |
| Nâng cấp lên macOS 27 **trước 27.2** có thể đã gỡ Rosetta; 27.2 thôi gỡ. macopt ghi “trước 27.2”, không ghi “27.0/27.1”. | FACT, §1 |
| Apple không đưa cách gỡ Rosetta. Cài Rosetta là việc **không hoàn tác được**; màn hình nói vậy trước câu hỏi. | FACT (không có trong trang Apple), §1, §4 |
| `file` của macOS mặc định đã theo symlink; macopt vẫn ghi rõ `file -bL`. Không bỏ symlink: Homebrew bản Intel đặt symlink trong `/usr/local/bin` trỏ vào `../Cellar`. | FACT LOCAL, §2 |
| Khoá `Architectures for arm64` của LaunchServices **không** được hiển thị. | Quyết định, §3 |

---

## 1. Apple nói gì

- **FACT** ([Apple Developer News w5ngl9k2](https://developer.apple.com/news/?id=w5ngl9k2)): “macOS 26.4 or later: Users may receive a system notification when launching apps that rely on Rosetta”; “macOS 27: Final release to support Rosetta”; “Rosetta functionality for older, unmaintained gaming titles that rely on Intel-based frameworks will continue to be supported.”
- **FACT** ([Apple 102527](https://support.apple.com/en-us/102527)): “Rosetta is available for any Mac with Apple silicon using macOS 27 or earlier”; từ macOS 28 “Rosetta functionality will be available only for certain older, unmaintained games”. Trên macOS 27 có danh sách System Settings › General › About › Intel-based Apps, gồm “apps that you recently used or that are installed in common locations”. Trang nói một số app “might include or use components, such as extensions or updaters”, và “Open using Rosetta” cho phép app “use Intel-only plug-ins, extensions, and other add-ons”. Lệnh Apple đưa là `softwareupdate --install-rosetta` (không sudo, làm theo hướng dẫn trên màn hình). Trang **không** nói cách gỡ Rosetta.
- **FACT** ([Apple 148830](https://support.apple.com/en-us/148830)), ghi chú phát hành macOS 27: “If Rosetta was previously installed, it will not be automatically restored upon upgrading to macOS 27”; 27.2: “Rosetta is no longer removed when upgrading to macOS 27.”
- Ghi chú về nguồn: các câu trích ở trên được đọc qua một công cụ tải trang có tóm tắt (WebFetch), ngày 2026-12-10; chưa mở trang bằng trình duyệt để đối chiếu từng chữ.
- **INFERENCE:** dòng câu nói theo bản macOS chia theo `PLAT_OS` (major×100+minor): < 2604, 2604–2699, 2700–2799, ≥ 2800. Câu cho 27 gồm cả “nâng cấp trước 27.2 có thể đã gỡ Rosetta” và chỉ tới danh sách Intel-based Apps của System Settings.
- **UNKNOWN:** danh sách Intel-based Apps của macOS 27 có gồm plug-in và chương trình dòng lệnh không (trang chỉ nói “apps”).

## 2. Đọc kiến trúc trên máy này (LOCAL, chỉ đọc)

- **FACT LOCAL:** `softwareupdate -h` có `--install-rosetta` (“Install Rosetta 2”) và `--agree-to-license` (“Agree to the software license agreement without user interaction”). `man softwareupdate`: “Install Rosetta. Only applies to Apple silicon Macs. Pass --agree-to-license to agree to the software license agreement without any user interaction.”
- **FACT LOCAL:** `/Library/Apple/usr/libexec/oah/libRosettaRuntime` có, chủ `root wheel`, quyền `-rwxr-xr-x`. macopt coi tệp này là “đã cài Rosetta” (`rosetta_installed`, có từ trước).
- **FACT LOCAL:** `file -b` trên một chương trình Universal hệ thống cho dòng đầu `Mach-O universal binary with 2 architectures: [x86_64:Mach-O 64-bit executable x86_64] [arm64e:Mach-O 64-bit executable arm64e]`, các dòng sau là từng kiến trúc (`<path> (for architecture …)`), nên macopt chỉ đọc dòng đầu. Mẫu `*arm64*` khớp cả `arm64e`.
- **FACT LOCAL:** `man file` (13.2): `-L, --dereference … This is the default behavior`; `-h` để không theo. Thử: một symlink tới tệp x86_64 cho `Mach-O 64-bit executable x86_64` với `file -b` và `file -bL`, và `symbolic link to …` với `file -bh`. Như vậy nhận xét của người duyệt (“dùng `file -bL`”) đúng về kết quả; `-L` chỉ làm rõ ý, không đổi hành vi trên máy này.
- **FACT LOCAL:** `/usr/local/bin` trên máy có 7 mục: 6 symlink tới một app, `file -bL` cho `Mach-O 64-bit executable arm64`; 1 shell script. Không có mục chỉ Intel.
- **FACT LOCAL:** các thư mục plug-in âm thanh (Components, VST, VST3 ở `/Library` và `~/Library`), Quick Look, PreferencePanes: hoặc không có, hoặc rỗng. `/Library/Spotlight` có 1 importer, Universal.
- **FACT LOCAL:** tạo được tệp Mach-O giả chỉ vài chục byte bằng `printf` (magic `cffaedfe` + cputype `07000001` cho x86_64, `0c000001` cho arm64; `cafebabe` + 2 kiến trúc cho Universal; `cefaedfe` + `07000000` cho i386), và `file -b` thật nhận đúng: `Mach-O 64-bit executable x86_64`, `… arm64`, `Mach-O universal binary with 2 architectures: [x86_64] [arm64]`, `Mach-O executable i386`. Test dùng cách này nên không cần giả lệnh `file`, không cần `lipo` (shim của xcrun, có thể hỏi cài Command Line Tools).

## 3. Quyết định

1. **Phạm vi quét** (`ia_collect`, `plugins_scan`, `tools_scan` trong `src/core/checks.sh`): app (`apps_find`: `/Applications`, `~/Applications`, độ sâu 4, tức xuống ba cấp thư mục con; theo symlink; app gặp hai lần chỉ tính một); bundle trong Components, VST, VST3 (`/Library` và `~/Library`), QuickLook, Spotlight, PreferencePanes, kể cả bundle nằm trong một thư mục con một cấp (thư mục của hãng, như `VST3/<hãng>/x.vst3`), theo symlink (thư mục plug-in dời sang ổ khác, bundle là symlink; `find -L`, không đi vào `Contents` của bundle) (cả `/Library` và `~/Library`; đề xuất chỉ nêu bản `/Library` của Spotlight và PreferencePanes, thêm bản `~/Library` vì đó cũng là chỗ cài thường gặp); tệp và symlink nằm ngay trong `/usr/local/bin` (`find -H`: chính thư mục là symlink cũng được theo), chỉ đếm Mach-O có quyền chạy. Không quét `/Library/Printers` (LOCAL: 0 tệp chạy được; driver máy in không phải bundle cấp 1).
2. **Giới hạn**: tối đa hai cấp trong mỗi thư mục plug-in (bundle, hoặc thư mục của hãng rồi bundle; sâu hơn thì không thấy), một cấp trong `/usr/local/bin`; đề xuất ban đầu chỉ nói cấp 1, nhưng người duyệt dựng được ba plug-in chỉ Intel (thư mục VST3 là symlink, bundle là symlink, `VST3/<hãng>/`) mà bản cấp 1 với `find -P` báo 0 kèm câu “ổn”; tối đa 2000 mục mỗi thư mục (`SCAN_MAX`). Quá giới hạn thì màn hình nói con số có thể thấp hơn thực tế.
3. **Không báo “ổn” khi chưa đọc hết**: thư mục có mà không đọc được (quyền, quyền riêng tư), hoặc không biết có hay không vì một thư mục cha không cho đi vào (`scan_dir_ok` tìm thư mục cha gần nhất còn thấy được), được nêu tên; app (`/Applications`, `~/Applications`), các thư mục con của chúng và phần bên trong bundle (`bundle_ok`) cũng qua bước này. Symlink hỏng trỏ tới ổ đĩa không cắm (đích dưới `/Volumes`) cũng được nêu tên; symlink hỏng khác không có gì phía sau nên bị bỏ qua. Khi không mở được chương trình hoặc `file` không in ra gì (lệnh hỏng), số chương trình như vậy được nêu (`SCAN_NOREAD`). Quét app Electron (`el_scan`) dùng cùng các bước này. Khi có một trong các điều trên, hoặc khi quá `SCAN_MAX`, không hiện câu “không thấy mục nào cần Rosetta” và số 0 không tô xanh.
4. **Plug-in**: macopt chỉ nói kiến trúc của tệp, không nói plug-in có chạy hay không, và không nói nó được nạp ra sao. Màn hình chỉ nói plug-in chỉ có mã Intel cần Rosetta mới nạp được. **UNKNOWN** (chưa đọc trang Apple nào về việc này): app chủ chạy native có nạp plug-in Intel ở một tiến trình riêng qua Rosetta được không (người duyệt nêu Logic Pro và GarageBand); vì vậy câu cũ “chỉ nạp được trong app chạy qua Rosetta” đã được bỏ.
5. **Bỏ khoá LaunchServices `Architectures for arm64`**: LOCAL chỉ có một mục, là launcher của chính macopt (bản cũ là shell script), nên không thể nói đó là “người dùng bật Open using Rosetta”. Không hiển thị gì từ khoá này.
6. **Cài Rosetta**: chỉ hiện khi Rosetta chưa cài. Chọn được khi `item_req "as upto:27 cmd:softwareupdate"` qua và có ít nhất một mục cần Rosetta; ngược lại là dòng xám kèm lý do (trên 28: “chỉ macOS 27 trở xuống”; không có mục nào: “không thấy mục nào cần nó”). Lý do xám 28: Apple nói từ 28 Rosetta chỉ còn cho game cũ, và chưa ai thử `--install-rosetta` trên 28 (UNKNOWN).
7. **Thứ tự khi cài**: `act_open` (Rosetta là gì, tải từ Apple) → danh sách mục cần Rosetta → đúng câu lệnh `sudo softwareupdate --install-rosetta --agree-to-license` → cảnh báo vàng: không hoàn tác được, và `--agree-to-license` thay người dùng chấp nhận giấy phép của Apple → `ui_confirm` (mặc định là không) → `auth_sudo` → `task_run … sudo -n softwareupdate …` → đọc lại bằng `rosetta_installed` (`task_run K_ds_s_verify`) → `act_result … K_act_install`. Lệnh thoát 0 mà không có tệp Rosetta thì tính là thất bại.
8. **Luôn qua `auth_sudo` + `sudo -n`**: tệp Rosetta thuộc `root:wheel` dưới `/Library/Apple`; `task_run` đóng stdin, nên một lệnh hỏi mật khẩu hay hỏi đồng ý giấy phép sẽ không nhận được câu trả lời. Có cần root thật không: **UNKNOWN** (chỉ có báo cáo diễn đàn).
9. **Không có undo, không vào Put everything back, Quick optimize hay uninstall.sh**: không có giá trị nào được lưu (`saved_set` không được gọi). History có dòng “Cài đặt”/“Install” qua `act_result`.
10. **Báo cáo chẩn đoán**: `report_body` gọi `ia_collect` rồi `ia_draw`, nên báo cáo có thêm plug-in và chương trình chỉ Intel; dòng cài Rosetta không vào báo cáo (nó nằm trong `ia_offer`, chỉ màn hình gọi). Đường dẫn trong nhà người dùng hiện dạng `~`.

## 4. Đã kiểm tra những gì, ở đâu

- **Trên máy này, thật (chỉ đọc)**: các lệnh ở §2; màn hình mở bằng walk (tiếng Anh, 50 cột) quét thư mục thật của máy và không hỏi gì (Rosetta đã cài nên không có dòng cài).
- **Trên lệnh giả** (`tests/cases/rosetta.sh`, kind read): số app/plug-in/chương trình đếm từ các Mach-O tí hon; symlink vào `../Cellar` được tính; tên có dấu cách, dấu nháy đơn, tiếng Việt và tiếng Trung; script, symlink hỏng, tệp không có quyền chạy, bundle không có chương trình đều bị bỏ qua; câu theo macOS 26.3/26.4/27/28; dòng xám trên 28 và khi không có gì cần Rosetta, gõ 1 khi đó không chạy gì; đã cài thì không có dòng cài; trả lời “n” thì không chạy gì, không có dòng History; trả lời “y” thì chạy đúng `softwareupdate --install-rosetta --agree-to-license` qua `sudo -n`, History rc 0; lệnh thoát 0 mà không có Rosetta thì rc 1; lệnh lỗi thì rc 1 và thông báo của nó lên thẻ kết quả; không có quyền admin thì không chạy gì; thư mục không đọc được, thư mục cha không cho đi vào, quá `SCAN_MAX` (không có mục Intel nào) và `file` không in ra gì: đều được nêu và không có câu “ổn”; thư mục VST3 là symlink, bundle là symlink và `VST3/<hãng>/x.vst3` đều được tìm thấy; trả lời “y” thì dòng `sudo -n softwareupdate …` có trong nhật ký của `sudo` giả và `softwareupdate` không chạy lần nào ngoài `sudo -n`; trả lời “n” thì phần xem trước liệt kê đủ các mục cần Rosetta; `report_body` (các phần đọc cài đặt khác của máy được thay bằng hàm rỗng) có danh sách plug-in và chương trình, không có dòng cài. `tests/cases/itemreq.sh` kiểm token của dòng menu và của dòng cài (11, 27 bật; 28 tắt; Intel tắt).
- **Chưa kiểm**: cài Rosetta thật (cần sudo, tải từ Apple, không gỡ được); một Mac có plug-in AU/VST chỉ Intel thật; macOS 11/12 và 14–28; TCC có chặn đọc `~/Library/Audio` hay `/Library/QuickLook` trên 14+ không.

## 5. UNKNOWN còn lại

- `softwareupdate --install-rosetta` có cần root khi chạy từ terminal trên 11–27 không.
- Trên 28, `softwareupdate --install-rosetta` còn chạy không, và Rosetta cho game có cần cài riêng không.
- Danh sách Intel-based Apps của 27 có gồm plug-in và chương trình dòng lệnh không.
- TCC trên 14+ với các thư mục plug-in.
- Định dạng và ý nghĩa của khoá `Architectures for arm64` trên 14–27 (đã bỏ, xem §3.5).

## Nguồn

- https://developer.apple.com/news/?id=w5ngl9k2
- https://support.apple.com/en-us/102527
- https://support.apple.com/en-us/148830
- `man softwareupdate`, `man file` (macOS 13.2)
- `docs/research/verification/new_features_pain_points.md` §4 (đề xuất ban đầu của màn hình)
