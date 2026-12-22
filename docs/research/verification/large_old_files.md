# Xác minh: file lớn và Downloads cũ, chuyển vào Thùng rác (macOS 10.15 → 27)

- Ngày nghiên cứu: 2026-12-10. Tính năng: Dọn dẹp › Thùng rác, file lớn, file cũ › **4 File lớn** và **5 Downloads cũ** (`jk_large`, `jk_old` trong `src/screens/clean_files.sh`).
- Phương pháp: đọc man page trên máy cục bộ (M2 Pro, **macOS 13.2 22D49**, có pin, không sudo), chạy các lệnh **chỉ đọc** (`find`, `stat`, `lsof`, `mdls`) trên file thử tự tạo trong thư mục làm việc, và một lần quét thật thư mục home chỉ để đếm và đo thời gian (không ghi tên file nào ra ngoài máy). Kết quả cục bộ chỉ chứng minh cho 13.2.
- Quy ước: **FACT** = đã thấy trực tiếp (ghi rõ ở đâu). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.

---

## 1. Tìm file: `find` thay cho Spotlight

**FACT**
- `man find` (13.2): có `-x` ("Prevent find from descending into directories that have a device number different than that of the file from which the descent began"), `-Btime n[smhdw]` (thời điểm tạo inode), `-size n[ckMGTP]`, `-prune`, `-print0`. `-x` là tuỳ chọn, đứng trước đường dẫn; `-xdev` là dạng cũ tương đương.
- `-size` so với **độ dài logic** (st_size): một file thưa 200 MiB chỉ chiếm 8 khối 512 byte vẫn khớp `-size +100000000c` (thử trên 13.2 với file tạo bằng `dd … seek=`).
- `mdfind` trả 0 dòng khi `mdutil -s /` báo Indexing disabled (ghi nhận của người review spec trên máy này). Vì vậy macopt không dùng Spotlight.
- Quét thật thư mục home trên máy này, ngưỡng 500 MB: lệnh của bản đề xuất đầu (chỉ prune Library, .Trash, node_modules, .git, *.photoslibrary, *.app) chạy **95 giây** và tìm được 1 file, **nằm trong một thư mục ẩn hoặc là file ẩn** (macopt không còn liệt kê loại này). Với danh sách prune của macopt (thêm mọi thư mục ẩn và các bundle bên dưới): **7 giây**, 0 file.
- Downloads trên máy này: `-Btime +90d`, sâu 2 cấp, bỏ đuôi bộ cài và file ẩn → 323 file, quét 4 giây.

**INFERENCE**
- Bỏ qua thư mục ẩn (`~/.ollama`, `~/.docker`, `~/.colima`, `~/.cache`…) vừa nhanh hơn nhiều vừa an toàn hơn: đó là dữ liệu của công cụ, xoá một blob trong đó làm hỏng công cụ; phần dọn công cụ đã có ở Developer caches.
- Bỏ qua bundle (thư viện Photos/Music/TV/iMovie, Final Cut, Logic, GarageBand, sparsebundle, máy ảo Parallels/VMware/UTM): lấy một file ra khỏi bundle làm hỏng cả khối.
- Tài liệu lưu dạng gói (một thư mục mà Finder hiện như một file) cũng vậy: Keynote, Pages, Numbers (dạng gói), RTFD, thư viện Lightroom (`.lrlibrary`), catalog Capture One (`.cocatalog`), thư viện Aperture, cơ sở dữ liệu DEVONthink (`.dtBase2`), bản lưu trữ Xcode (`.xcarchive`), và `.bundle`, `.framework`, `.plugin`, `.kext`. Lấy video ra khỏi một bài Keynote hay ảnh gốc ra khỏi một catalog thì tài liệu hỏng khi Thùng rác được dọn. Người review đã thấy (FACT, qua case thử trên home giả) bản trước liệt kê đủ 10 file 2 MB đặt trong các gói như vậy.

**FACT** (thêm, sau review)
- Case `bigfiles` có một file 2 MB trong mỗi loại gói ở trên (thư mục `One item.<đuôi>/Contents/`, `Deck.key/Data/`, `Photos CC.lrlibrary/originals/`) và một `Flat.key` là file thường 2,5 MiB: chỉ `Flat.key` được liệt kê (case `bigfiles` đạt khi chạy qua `tests/run.sh` trên máy này, 13.2, với `find` thật).

**Quyết định**
- Các loại tài liệu dạng gói ở trên chỉ bị bỏ qua khi là thư mục (`-type d`, như `.pkg`): Keynote, Pages và Numbers còn lưu được thành một file thường, và file đó vẫn được liệt kê. Không dò `Contents/Info.plist` trong từng thư mục: phải gọi `-exec` cho mỗi thư mục, chậm hơn nhiều trên một thư mục home lớn. Màn hình nêu các loại này trong danh sách "Không tìm trong".
- `~/Library` được bỏ qua bằng mẫu `-path`; các ký tự `[ ] * ? \` trong đường dẫn home được thoát trước (`sed`), nếu không mẫu sẽ không khớp và `find` đi vào `~/Library` (người review thấy với home tên `ho[m]e`; test `bigfiles` có một home như vậy).
- `find -P` không đi theo liên kết. Nếu `~/Desktop`, `~/Documents` hay `~/Downloads` là một liên kết (symlink), màn hình nói rõ thư mục đó là liên kết nên không được tìm, và khi danh sách rỗng thì nói "không thấy trong các thư mục macopt đã tìm", không bao giờ nói "không có" (người review thấy Downloads cũ báo "không có file nào" khi Downloads là liên kết). Không đi theo liên kết, giống mục File cài cũ: liên kết có thể dẫn ra ổ khác hoặc ra ngoài home.

**UNKNOWN**
- `find -P` có bỏ qua lặng lẽ `~/Desktop`, `~/Documents` khi bật iCloud Desktop & Documents không. Cách kiểm tra: một Mac bật tính năng này, có file chỉ nằm trên mây.
- `-Btime` trên 10.15–12 và 14–27 (có trong man 13.2; chưa thấy trên máy khác).
- Thời gian quét trên Mac có rất nhiều file (ở đây 7 giây).

## 2. Dung lượng trên ổ, không phải độ dài

**FACT**
- `stat -f '%z %b %m %B %Xf %l'` (13.2) in: độ dài, số khối 512 byte đã cấp phát, mtime, thời điểm tạo, cờ dạng hex không có `0x` (`chflags hidden` → `8000`), số tên (hard link) của file: một file có thêm một hard link → `2`.
- `SF_DATALESS 0x40000000` ở `sys/stat.h:359` (SDK của Command Line Tools trên máy này): file "dataless" là file chỉ còn trên iCloud.
- File thưa 200 MiB: `%z` = 209715200, `%b` = 8.

**Quyết định**
- Cột dung lượng là `%b × 512` (KB = `%b / 2`), sắp lớn nhất trước. File có cờ dataless ghi "chỉ trên iCloud"; file có hơn một tên (`%l` > 1) ghi "liên kết cứng"; file có độ dài lớn hơn chỗ chiếm quá 1 MB ghi độ dài của nó ("full size <độ dài>" / "cỡ <độ dài>" / "完整大小 <độ dài>"): bản tiếng Anh và tiếng Trung không dùng lại chữ "Size"/"大小" của ghi chú (chỗ chiếm trên ổ) cho một con số khác; tiếng Việt giữ "cỡ" vì ghi chú dùng "Dung lượng", và "kích thước đầy đủ" bị cắt ở 50 cột. Khi chọn một file có dấu, màn xác nhận nói rõ: file chỉ trên iCloud hay file thưa chỉ giải phóng đúng dung lượng hiển thị; liên kết cứng không giải phóng gì cho đến khi các tên khác cũng bị xoá.

**INFERENCE**
- Bản clone APFS: `%b` vẫn đếm đủ khối dù khối đó dùng chung, nên số trên thẻ kết quả có thể cao hơn chỗ thật sự được trả. macOS không có lệnh chỉ đọc nào cho biết khối nào dùng chung. Đây là giới hạn đã biết, giống mục File cài cũ. Hard link thì thấy được (`%l`) nên được đánh dấu; hai tên của cùng một file vẫn hiện thành hai dòng và tổng khi chọn cả hai vẫn đếm đôi (dấu và lời cảnh báo nói điều đó).

**UNKNOWN**
- Cờ dataless và `%Xf` trên 10.15 (iCloud dataless có từ 10.15, chưa thử).

## 3. Tuổi của file

**FACT**
- Trên một file thử (13.2, Spotlight tắt): `mdls` trả `kMDItemLastUsedDate` đúng bằng `kMDItemFSCreationDate`, `kMDItemDateAdded = (null)` (ghi nhận của người review spec).
- `touch -t <thời điểm cũ hơn ngày tạo>` kéo luôn ngày tạo (`%B`) lùi về đó (13.2, APFS): test dùng cách này để tạo "file cũ".
- Sau đó `touch -m` đưa mtime về hiện tại nhưng ngày tạo vẫn cũ, và `find -Btime +90d` vẫn thấy file còn `-mtime +90` thì không (13.2, file thử trong thư mục làm việc). Test `bigfiles` dùng đúng kiểu file này, nên nếu tuổi hay bộ lọc chuyển sang mtime thì test hỏng.

**Quyết định**
- Tuổi = số ngày kể từ ngày tạo (`%B`), hiển thị "N ngày trước"; ghi chú trên danh sách nói rõ đó là ngày tạo và macOS không ghi lại đáng tin lần cuối file được mở. Không gọi file là "rác" hay "không dùng". Không dùng atime (QuickLook, sao lưu đọc file cũng đổi atime).

## 4. Kiểm tra lại ngay trước Thùng rác

**FACT**
- `lsof -t -- <file>` (13.2, lsof 4.91): file không mở → không in gì, rc 1; file đang mở → in PID, rc 0; lỗi (file không có…) → in thông báo, rc 1. Một lần gọi mất khoảng 0,17 giây. Với `-w` cả ba trường hợp cho đúng kết quả như vậy (13.2, file thử).
- `man lsof` (13.2): "using the -b option causes lsof to issue warning messages … You can suppress these messages by specifying the -w option". macopt gọi `lsof -w -t`, để một cảnh báo về hệ thống file khác (ví dụ ổ mạng bị treo) không làm mọi file bị coi là "đang mở".

**Quyết định**
- Với mỗi file đã chọn: độ dài và mtime phải như lúc quét; `lsof` phải chạy được, không in gì và trả 1 (thiếu lsof, lỗi, hay có PID đều bị coi là đang mở và dừng lại); không phải ảnh đĩa đang gắn (`hdiutil info`); nếu không đọc được `hdiutil info` thì file `.dmg` bị từ chối. Rồi `cf_trash_run` kiểm tra liên kết và thư mục cha như các mục khác, Finder chuyển vào Thùng rác (Đặt lại dùng được).

**INFERENCE**
- `lsof` chạy dưới quyền người dùng chỉ thấy tiến trình của người dùng đó. File trong home hầu như chỉ do tiến trình của chính người dùng mở, nhưng một dịch vụ chạy bằng root đang giữ file sẽ không bị phát hiện.

**UNKNOWN**
- Với một ổ SMB hay macFUSE bị treo, `lsof -w` có thật sự im lặng không: chưa thấy trên máy này (không có ổ như vậy). Lỗi thật (status error) vẫn được in khi có `-w` (thấy trên 13.2), nên vẫn bị coi là "đang mở".

## 5. Những gì phải nói trước câu hỏi

- File trong thư mục đồng bộ (iCloud Drive, Desktop và Documents trên iCloud, Dropbox…) biến mất trên mọi thiết bị đồng bộ; dọn sạch Thùng rác về sau thì không hoàn tác được; chỗ trống chỉ có lại khi dọn sạch Thùng rác. Không có gì được chọn sẵn.
- Không lưu gì trong `saved.tsv`: Đặt lại trong Finder là cách hoàn tác, nên Put everything back và `uninstall.sh` không cần dòng mới.

## 6. Đã thử ở đâu

- 13.2 Apple silicon, trên **lệnh giả** (`tests/cases/bigfiles.sh`, kind read): Finder, lsof, hdiutil và một phần stat là giả; find và stat thật chạy trên thư mục home giả (từ phần Downloads cũ trở đi, find chạy không có điều kiện `-ctime +7d`, vì không đặt lùi được ctime của file thử). Chưa chạy Finder thật cho hai mục này, chưa thử Intel, 10.15–12, 14–27.
- `tests/cases/junk.sh` (kind write, chỉ chạy trên CI) có thêm bước 2b: một file 120 MB trong `~/Movies`, tìm bằng File lớn ở ngưỡng 100 MB, chọn và chuyển vào Thùng rác qua Finder thật. Bước này in thời gian tìm, và khi file thử không nằm trong 30 file lớn nhất thì ghi một cảnh báo (`::warning::`) thay vì im lặng bỏ qua. Bước này **chưa từng chạy** (máy này không chạy case write), nên thời gian và kết quả trên máy CI là UNKNOWN.
- Cần thử thêm: Mac bật iCloud Desktop & Documents có file chỉ trên mây; 10.15 Intel; một bản 26/27.

## Nguồn

- Apple, Find and delete files on your Mac (macOS 27): https://support.apple.com/guide/mac-help/find-and-delete-files-on-your-mac-syspf5a64aa6/27/mac/27
- Apple, Free up storage space on your Mac: https://support.apple.com/en-us/102624
- `man find`, `man stat`, `man lsof` (13.2); `$(xcrun --show-sdk-path)/usr/include/sys/stat.h:359`.
