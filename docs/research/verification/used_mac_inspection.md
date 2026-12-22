# Tính năng "Kiểm tra máy cũ" cho macopt: đọc được gì bằng công cụ có sẵn của macOS

Ngày nghiên cứu: 28/11/2026. Phạm vi: macOS 10.15 Catalina (Intel) đến macOS 27 (chỉ Apple Silicon; Intel dừng ở 26). Ràng buộc: bash 3.2, chỉ dùng công cụ có sẵn (`osascript`, kể cả JXA, được tính là có sẵn), không Homebrew, không smartctl, không helper đã biên dịch.

Quy ước: **FACT** là đã kiểm bằng nguồn (có URL) hoặc bằng lệnh chỉ đọc trên máy tác giả (ghi **LOCAL**: MacBook Pro 16 inch M2 Pro, `Mac14,10`, macOS 13.2 22D49, uid 501, không sudo). **INFERENCE** là suy luận. **UNKNOWN** là chưa đủ bằng chứng. Các lệnh LOCAL đều chỉ đọc. Các bản thử JXA/C chỉ được ghi vào thư mục tạm của phiên, không ghi vào hệ thống.

Một lưu ý về chính máy LOCAL, vì nó là ví dụ thật cho đúng bài toán này: máy đã được **cài lại macOS ngày 26/09/2026** (xem mục 3), nhưng SSD và pin vẫn giữ "tuổi" thật từ năm 2023. Tức là các mốc thời gian phía phần mềm bị xoá sạch, còn bộ đếm phần cứng thì vẫn còn.

---

## 0. Tóm tắt

| Câu hỏi | Kết luận | Mức chắc chắn |
|---|---|---|
| Đọc SMART NVMe (TB đã ghi/đọc, giờ hoạt động, số lần bật, % hao mòn, số lần tắt đột ngột) mà không cần smartctl? | **Được**, bằng JXA (`osascript -l JavaScript`), không cần sudo. Đã chạy thành công trên LOCAL, cả bản arm64 lẫn bản x86_64 chạy qua Rosetta. **Nhưng** cách này dựa vào ký hiệu C++ riêng (private) của `NVMeSMARTLib.plugin`, nên có thể hỏng ở bản macOS sau. | FACT (LOCAL 13.2); các bản macOS khác: UNKNOWN |
| Có cách nào chính thống hơn? | Một chương trình C khoảng 45 dòng, chỉ dùng header công khai `NVMeSMARTLibExternal.h` trong SDK. Đã build universal và chạy trên LOCAL. Nhưng như vậy là phá ràng buộc "không có helper đã biên dịch". | FACT (LOCAL) |
| Bộ đếm "Statistics" của `IOBlockStorageDriver` và APFS có phải số liệu trọn đời không? | **Không phải.** Chúng nhỏ hơn nhiều so với SMART (1,52 TB và 1,03 TB so với 48,3 TB). Khả năng cao là chỉ tính từ lần khởi động hoặc lần mount gần nhất. | FACT: không phải trọn đời. INFERENCE: tính từ lúc boot/mount |
| Phát hiện pin đã thay hoặc bị chỉnh? | Có vài tín hiệu đọc được không cần sudo: `LifetimeData.TotalOperatingTime` (giờ hoạt động của bộ đo pin, quy ngược ra "ngày pin bắt đầu chạy"), ngày ẩn trong serial pin, `CycleCount` so với `CycleCountLastQmax`, độ chai so với số chu kỳ. Đây chỉ là **tín hiệu**, không phải bằng chứng. | FACT: các trường có mặt trên LOCAL. INFERENCE: cách diễn giải |
| Ngày kích hoạt / mua máy? | Không có bản ghi nào trên máy sống sót qua việc xoá máy. Trang checkcoverage.apple.com (ngày mua ước tính) có CAPTCHA bắt buộc, nên không tự động hoá được. Serial 10 ký tự (từ 2021) không mã hoá ngày sản xuất. | FACT |
| Mac có ghi lại lịch sử sửa chữa không? | macOS Tahoe 26+ trên Apple Silicon có mục Parts & Service, nhưng chỉ theo dõi bo mạch chủ, Touch ID, cảm biến góc nắp và màn hình. **Không theo dõi pin.** | FACT |

---

## 1. SSD: số liệu trọn đời

### 1.1 Các công cụ có sẵn cho thấy gì

| Lệnh | Sudo | Kết quả trên LOCAL | Trọn đời? |
|---|---|---|---|
| `diskutil info disk0` | không | `SMART Status: Verified`, `Protocol: Apple Fabric` | Chỉ có trạng thái đạt/không đạt |
| `system_profiler SPNVMeDataType` | không | `S.M.A.R.T. status: Verified`, model `APPLE SSD AP0512Z`, firmware `873.40.4` | Chỉ có trạng thái |
| `ioreg -r -c IONVMeController -l` | không | Lớp `AppleANS3NVMeController`, có `Model Number`, `Firmware Revision`, `Controller Characteristics` (gồm `vendor-name`="Toshiba", `nand-marketing-name`, `package_blocks_at_EOL`=25120, `cell-type`=3) | Không có bộ đếm trọn đời nào |
| `ioreg -l` trên `IOEmbeddedNVMeBlockDevice` | không | `"NVMe SMART Capable" = Yes`, `IOCFPlugInTypes = {"AA0FA6F9-C2D6-457F-B10B-59A13253292F"="NVMeSMARTLib.plugin"}` | Đây là "cửa" để đọc SMART (xem 1.2) |
| `ioreg -rc IOBlockStorageDriver` → `Statistics` | không | `"Bytes (Write)"=1521105141760` (1,52 TB), `"Bytes (Read)"=884256342016` | **Không.** Uptime khoảng 14 ngày (`kern.boottime` = 14/11/2026 13:22). SMART báo 48,3 TB đã ghi trọn đời |
| `ioreg -rc AppleAPFSContainer` → `"Bytes written to block device"` | không | Container chính `1026255671296` (1,03 TB); container ISC `180224`; Recovery `0` | **Không** (xem dưới) |
| `ioreg -rc AppleAPFSVolume` → `"Bytes written by user"` | không | disk3s5 (Data) `901902237765` (0,9 TB), disk3s2 `901416775`, disk3s1 (System) `0`, disk3s6 (VM) `0` | **Không** (xem dưới) |

Về các thuộc tính APFS mà điều phối viên hỏi (LOCAL):
- **FACT**: `"Bytes written to block device"` nằm trong dict `Statistics` của từng đối tượng `AppleAPFSContainer`. `"Bytes written by user"` nằm trong `Statistics` của từng `AppleAPFSVolume`. Đường dẫn: `AppleAPFSMediaBSDClient` → `AppleAPFSContainer` → `Macintosh HD@1 <AppleAPFSVolume>`…
- **FACT**: các giá trị này nhỏ hơn rất nhiều so với SMART Data Units Written (48,3 TB), nên **không phải bộ đếm trọn đời của SSD**.
- **FACT**: container chính (1,03 TB) nhỏ hơn con số tính từ boot của `IOBlockStorageDriver` (1,52 TB). Volume VM báo `0` dù máy có dùng swap, nên APFS không đếm hết mọi lần ghi (INFERENCE: swap/IO trực tiếp không đi qua bộ đếm này).
- **INFERENCE**: đây là bộ đếm trong bộ nhớ, tính từ lúc container/volume được mount (tức là từ lần boot với ổ trong). Mình không tìm được cấu trúc nào trên đĩa lưu các thống kê này. **UNKNOWN** chính xác. Cách kiểm: ghi lại giá trị, khởi động lại, đọc lại. Nếu số giảm thì là "từ lúc mount".
- **FACT (suy ra từ logic)**: xoá máy hoặc cài lại sẽ tạo container mới, nên mọi bộ đếm APFS gắn với container cũ đều mất.
- Các lớp `AppleNVMeSMARTUserClient`, `AppleNVMeTranslationSMARTUserClient`, `AppleSATLSMARTUserClient` mà điều phối viên thấy chỉ xuất hiện trong bảng đếm lớp `IOKitDiagnostics` (LOCAL: grep ra đúng dòng 11). Lúc đó không có instance nào đang chạy. User client chỉ được tạo ra khi có chương trình mở plugin SMART.

Kết luận mục 1.1: không có công cụ CLI có sẵn nào **in ra** số liệu SMART trọn đời. Phải gọi qua IOKit.

### 1.2 Tự đọc SMART không cần smartctl

#### (a) smartmontools làm thế nào trên macOS

**FACT** ([os_darwin.cpp](https://raw.githubusercontent.com/smartmontools/smartmontools/master/smartmontools/os_darwin.cpp), [os_darwin.h](https://raw.githubusercontent.com/smartmontools/smartmontools/master/smartmontools/os_darwin.h)):
1. `IOBSDNameMatching(…, "disk0")` → `IOServiceGetMatchingService`. Sau đó đi ngược lên cha trong `kIOServicePlane` cho tới khi gặp node có thuộc tính `"NVMe SMART Capable"` (với ATA thì là `"SMART Capable"`).
2. `IOCreatePlugInInterfaceForService(disk, kIONVMeSMARTUserClientTypeID, kIOCFPlugInInterfaceID, &plugin, &score)`.
3. `(*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(kIONVMeSMARTInterfaceID), &smartIfNVMe)`.
4. Chỉ hỗ trợ hai lệnh admin: `GetIdentifyData` (Identify) và `GetLogPage` (log page, gồm page 0x02 SMART/Health). Lệnh nào khác thì báo "not supported". Interface còn có `SMARTReadData`, trả trực tiếp struct log SMART.
5. Ổ SATA/AHCI cũ đi đường `kIOATASMARTUserClientTypeID` / `IOATASMARTInterface` (`SMARTReadData`, `SMARTReadDataThresholds`, `SMARTReadLogAtAddress`…).

**FACT**: header `os_darwin.h` ghi "NVMe definitions based on Xcode SDK, see NVMeSMARTLibExternal.h". LOCAL: header này có thật trong SDK công khai, tại `/Library/Developer/CommandLineTools/SDKs/MacOSX13.3.sdk/System/Library/Frameworks/IOKit.framework/Versions/A/Headers/storage/nvme/NVMeSMARTLibExternal.h`. Nó định nghĩa `kIONVMeSMARTUserClientTypeID`, `kIONVMeSMARTInterfaceID`, `NVMeSMARTData`, `IONVMeSMARTInterface` (với `SMARTReadData`, `GetIdentifyData`, `GetLogPage`). Vậy đây là **API công khai**.

**Bundle cung cấp CFPlugIn** (LOCAL, macOS 13.2 Apple Silicon):
- `/System/Library/Extensions/NVMeSMARTLib.plugin` (bundle id `com.apple.NVMeSMARTLib`). Binary universal x86_64 + arm64e. `CFPlugInTypes` `AA0FA6F9-…` → factory `68413F59-268A-4787-BC48-7F9960235647` = `SMARTLibFactory`. Thư mục `IONVMeFamily.kext/Contents/PlugIns` không tồn tại.
- Có thêm `/System/Library/Extensions/SMARTLib.plugin` (ATA SMART, type `24514B7A-2804-11D6-8A02-003065704866`).
- Đường dẫn trong `IOCFPlugInTypes` là tương đối (`"NVMeSMARTLib.plugin"`), IOKit tự tìm. Trên Catalina hay Intel, plugin nằm ở đâu: **UNKNOWN**. Cách làm an toàn là không hardcode đường dẫn mà hỏi `NSBundle.bundleWithIdentifier('com.apple.NVMeSMARTLib')` sau khi tạo plugin (xem script).

**Có cần root không?** **FACT (LOCAL)**: không. `IOCreatePlugInInterfaceForService` trả `kr=0` với uid 501, và đọc SMART thành công. Một bài trên MacRumors chạy `smartctl -a disk0` không sudo ([link](https://forums.macrumors.com/threads/ssd-swap-high-usage-of-terabytes-written.2284893)). Một số hướng dẫn khác vẫn dùng `sudo` ([OWC](https://eshop.macsales.com/blog/80464-how-to-check-your-mac-ssd-health)), nhưng việc đó không bắt buộc với ổ trong trên LOCAL.

#### (b) Cách tự viết tối thiểu: chương trình C nhỏ

**FACT (LOCAL)**: đã viết và chạy một chương trình C **45 dòng** (không dùng code bên thứ ba) theo đúng luồng trên: `IOBSDNameMatching` → đi lên cha tìm `NVMe SMART Capable` → `IOCreatePlugInInterfaceForService` → `QueryInterface` → `SMARTReadData` → `Release`/`IODestroyPlugInInterface`. Chỉ include header của SDK.
- Build: `clang -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 -framework IOKit -framework CoreFoundation nvme_smart.c -o nvme_smart`. Cần **Xcode Command Line Tools** (`xcode-select --install`). Máy người mua thường không có sẵn.
- Ký: `codesign -dv` báo `flags=0x20002(adhoc,linker-signed)`, tức là linker tự ký ad-hoc. Trên arm64, code bắt buộc phải có chữ ký mới chạy được (ad-hoc là đủ khi file không bị quarantine). File universal 133 KB. Phần x86_64 chạy được qua `arch -x86_64` (Rosetta) trên LOCAL.
- Kết quả giống hệt bản JXA (xem 1.3).

Nếu commit sẵn binary vào repo thì có chạy được trên máy người mua không cần CLT không?
- **`git clone` (CLI)**: theo Apple DTS, các công cụ mạng kiểu Unix (`curl`, `scp`) không gắn quarantine, và `tar`/`unzip` không lan truyền quarantine ([Apple Developer Forums, Gatekeeper](https://developer.apple.com/forums/tags/gatekeeper?page=2)). `git` cũng không phải app có bật quarantine (INFERENCE, cùng nhóm với curl; chưa kiểm bằng `xattr` trên một bản clone mới, nên **UNKNOWN** cho tới khi kiểm). Không có quarantine thì Gatekeeper không đánh giá. Binary ad-hoc vẫn chạy, giống trường hợp binary Go ad-hoc mô tả ở [k8shark #316](https://github.com/phenixblue/k8shark/issues/316). README của macopt hướng dẫn cài bằng `git clone` (`README.md:105`).
- **Tải ZIP bằng trình duyệt rồi giải nén bằng Finder (Archive Utility)**: file nhận `com.apple.quarantine`, và Gatekeeper sẽ chặn binary chưa notarize ("cannot be verified"). Từ Catalina, cả command-line tool bị quarantine cũng bị chặn khi chạy từ Terminal ([Eclectic Light 2019](https://eclecticlight.co/2019/10/22/catalina-crashes-non-notarized-command-tools-with-a-quarantine-flag)). Người dùng phải vào Privacy & Security bấm "Open Anyway" hoặc chạy `xattr -d`. Muốn hết hẳn thì cần Developer ID + notarize (tài khoản Apple Developer trả phí).
- Ngoài ra, binary trong repo là một khối không đọc được, khó review. Nó cũng mâu thuẫn với nguyên tắc "chỉ công cụ có sẵn" của macopt.

#### (c) JXA có gọi được vtable của CFPlugIn không?

JXA **không** gọi được con trỏ hàm tuỳ ý. `ObjC.bindFunction` chỉ bind được theo **tên ký hiệu** (dlsym). Vì vậy không gọi được `(*plugin)->QueryInterface` hay `(*smart)->SMARTReadData` theo kiểu C. Mình không tìm thấy ai đã làm SMART hay CFPlugIn từ JXA trước đây. Các ví dụ `bindFunction` công khai chỉ là hàm C thường ([JXA-Cookbook #27](https://github.com/JXA-Cookbook/JXA-Cookbook/issues/27), [Late Night Software forum](https://forum.latenightsw.com/t/classlist-of-objc-javascript/3224)).

**Nhưng có một lối vòng, và nó chạy được (FACT, LOCAL):**
1. `nm -gU` trên `NVMeSMARTLib` cho thấy các hàm "static thunk" C++ được **export**, ví dụ `__ZN15NVMeSMARTClient14sSMARTReadDataEPvP13NVMeSMARTData`, `…16sGetIdentifyDataEPvP28NVMeIdentifyControllerStructj`, `…11sGetLogPageEPvS0_jj`. Có ở cả x86_64 lẫn arm64e. `SMARTLib.plugin` (ATA) cũng export tương tự (`ATASMARTClient::sSMARTReadData`…).
2. Disassembly (`otool -tV`) của `sSMARTReadData`: arm64e là `ldr x0, [x0, #0x8]; b SMARTReadData`, x86_64 là `movq 0x8(%rdi), %rdi`. Tức là tham số `self` là "interface map" `{vtable*, object*}` và hàm chỉ lấy object ở offset 8. Con trỏ `IOCFPlugInInterface**` do `IOCreatePlugInInterfaceForService` trả về cũng là một interface map của cùng object đó. Nên có thể truyền thẳng nó vào thunk, **bỏ qua QueryInterface** (vì QueryInterface nhận `CFUUIDBytes` theo giá trị, JXA khó truyền).
3. Plugin được CFBundle nạp với RTLD_LOCAL, nên lần đầu `bindFunction` báo "function not found" (LOCAL). Gọi `dlopen(executablePath, RTLD_NOW|RTLD_GLOBAL)` (bind `dlopen` bằng `ObjC.bindFunction`) thì ký hiệu tìm được.
4. Kết quả (LOCAL, uid 501, không sudo, không có prompt TCC): `SMARTReadData` trả `0` và 512 byte log. `sGetIdentifyData` trả VID `0x106b`, serial/model `APPLE SSD AP0512Z`, firmware `873.40.4`, khớp với `ioreg`. Chạy `arch -x86_64 osascript …` (Rosetta) cũng ra kết quả tương tự.

Script đã thử (để tham khảo khi triển khai; nằm ở thư mục tạm, không có trong repo):

```javascript
// osascript -l JavaScript nvme_smart.js disk0
ObjC.import('IOKit'); ObjC.import('Foundation');
function run(argv) {
  var svc = $.IOServiceGetMatchingService(0, $.IOBSDNameMatching(0, 0, argv[0] || 'disk0'));
  if (!svc) return 'ERR no-device';
  while (svc) {                                   // giống smartmontools: đi lên cha
    var p = $.IORegistryEntryCreateCFProperty(svc, $('NVMe SMART Capable'), null, 0);
    if (p && !p.isNil()) break;
    var parent = Ref();
    if ($.IORegistryEntryGetParentEntry(svc, 'IOService', parent) !== 0) return 'ERR not-nvme-smart';
    svc = parent[0];
  }
  var plug = Ref(), score = Ref();
  var kr = $.IOCreatePlugInInterfaceForService(svc,
    $.CFUUIDCreateFromString(null, $('AA0FA6F9-C2D6-457F-B10B-59A13253292F')),  // kIONVMeSMARTUserClientTypeID
    $.CFUUIDCreateFromString(null, $('C244E858-109C-11D4-91D4-0050E4C6426F')),  // kIOCFPlugInInterfaceID
    plug, score);
  if (kr !== 0) return 'ERR plugin ' + kr;
  var bundle = $.NSBundle.bundleWithIdentifier('com.apple.NVMeSMARTLib');
  ObjC.bindFunction('dlopen', ['void *', ['char *', 'int']]);
  $.dlopen(bundle.executablePath.js, 10);          // RTLD_NOW|RTLD_GLOBAL
  var fn = '_ZN15NVMeSMARTClient14sSMARTReadDataEPvP13NVMeSMARTData';
  try { ObjC.bindFunction(fn, ['int', ['void *', 'void *']]); } catch (e) { return 'ERR symbol'; }
  var buf = $.NSMutableData.dataWithLength(512);
  kr = $[fn](plug[0], buf.mutableBytes);
  $.IODestroyPlugInInterface(plug[0]);
  if (kr !== 0) return 'ERR read ' + kr;
  // giải base64 → mảng byte d[], rồi đọc little-endian: [5]=% used, [32..47]=DUR, [48..63]=DUW,
  // [112]=power cycles, [128]=POH, [144]=unsafe shutdowns, [160]=media errors
}
```

Rủi ro của lối vòng JXA (INFERENCE trừ khi ghi FACT):
- Tên ký hiệu C++, việc chúng được export, và layout "offset 8" đều là **chi tiết cài đặt riêng của Apple**. Apple có thể đổi bất cứ lúc nào. Trên 10.15, 14, 15, 26, 27: **UNKNOWN**. Trên Intel/T2 thật: **UNKNOWN** (mới thử qua Rosetta, tức là cùng code x86_64 nhưng phần cứng/kext là của Apple Silicon).
- Truyền sai con trỏ thì **chỉ `osascript` crash** (tiến trình riêng). Thao tác chỉ là đọc. Ổ đĩa không bị ảnh hưởng (INFERENCE: thunk chỉ đọc con trỏ rồi gọi lệnh đọc log).
- Cách giảm rủi ro: kiểm `ObjC.bindFunction` trong `try`, bắt mọi lỗi, dùng timeout ở phía bash. Nếu thất bại thì chỉ hiện "SMART: Verified" (từ `diskutil`) và ghi "không đọc được bộ đếm trọn đời trên bản macOS này".

#### Bảng trade-off

| Phương án | Chỉ dùng công cụ có sẵn? | Sudo | Độ bền qua các bản macOS | Chi phí cho người dùng | Đã kiểm |
|---|---|---|---|---|---|
| **A. JXA + thunk private** (khuyến nghị nếu muốn giữ ràng buộc) | Có (`osascript`) | Không | **Thấp/không rõ**: dựa vào ký hiệu C++ riêng | Không có | LOCAL 13.2 arm64 + x86_64/Rosetta |
| B. Chương trình C dùng header công khai, người dùng tự build | Không (cần CLT ~ vài trăm MB đến GB) | Không | **Cao**: API công khai, smartmontools dùng từ lâu | Phải cài CLT | LOCAL |
| C. Binary C build sẵn, commit vào repo | Không (vi phạm "không helper biên dịch") | Không | Cao (API), nhưng phải build lại khi cần | Không có nếu `git clone`. Bị Gatekeeper chặn nếu tải ZIP qua trình duyệt, trừ khi notarize (cần tài khoản Developer trả phí) | LOCAL (build + ad-hoc) |
| D. Gợi ý người dùng tự cài smartmontools (Homebrew) | Không | Không | Cao | Cài Homebrew | Không kiểm |
| E. Chỉ hiện `SMART Status` | Có | Không | Cao | Không | LOCAL |

Gợi ý triển khai: dùng **A**, và nếu A lỗi thì lùi về **E**, kèm một dòng hướng dẫn D/B cho ai muốn số liệu đầy đủ. B/C chỉ nên cân nhắc nếu tác giả chấp nhận nới ràng buộc.

### 1.3 Ý nghĩa các trường, và Apple SSD báo gì

LOCAL (M2 Pro, `APPLE SSD AP0512Z`), log page 0x02 qua JXA, trùng với bản C:

| Trường (offset) | Giá trị LOCAL | Ghi chú |
|---|---|---|
| Critical Warning (0) | 0 | khác 0 là cảnh báo thật |
| Temperature (1–2, Kelvin) | 302 K = 29 °C | |
| Available Spare / Threshold (3/4) | 100% / 99% | Apple đặt ngưỡng 99%, khớp với smartctl ở [HN](https://news.ycombinator.com/item?id=33024863) |
| Percentage Used (5) | 1% | ước tính hao mòn của nhà sản xuất |
| Data Units Read (32) | 101.351.806 → **51,9 TB** | 1 unit = 1000 × 512 byte ([Eclectic Light](https://eclecticlight.co/2022/12/13/estimating-the-remaining-life-of-a-macs-internal-ssd)) |
| Data Units Written (48) | 94.349.044 → **48,3 TB** | không tính metadata và ghi nội bộ (wear-leveling) |
| Power Cycles (112) | 286 | |
| Power On Hours (128) | **1590** | xem lưu ý bên dưới |
| Unsafe Shutdowns (144) | 52 | |
| Media Errors (160) / Error log (176) | 0 / 0 | |
| Controller Busy Time (96) | 0 | Apple không báo |

Lưu ý về độ chính xác:
- **Power On Hours của Apple SSD thấp hơn nhiều so với thời gian máy thực sự bật.** LOCAL: 1590 giờ (khoảng 66 ngày), trong khi pin của chính máy này đã chạy khoảng 30.484 giờ (khoảng 3,5 năm, xem mục 2) và SSD đã ghi 48 TB. MacRumors: 5,07 TB ghi trong 52 POH ([link](https://forums.macrumors.com/threads/smartmontool-reporting-abnormally-high-ssd-write-activities.2273896)). **INFERENCE**: controller chỉ đếm giờ khi SSD ở trạng thái hoạt động, không tính lúc ngủ hoặc power-gate. Vì vậy **POH không dùng làm "tuổi máy" được**. Data Units Written/Read và Power Cycles đáng tin hơn để ước "mức đã dùng".
- Đầu năm 2021, người dùng M1 báo SSD bị ghi rất nhiều (ví dụ "11,2 TB trong 116 POH", [Reddit](https://www.reddit.com/r/apple/comments/lql10p/m1_mac_users_report_excessive_ssd_wear)). Bài HN cho rằng Apple xử lý ở macOS 11.4, nhưng đó là lời người dùng, chưa thấy tài liệu Apple xác nhận (**UNKNOWN**). Thời đó cũng có nghi vấn smartctl đọc sai số trên M1. Mình không tìm được nguồn đáng tin xác nhận số liệu bị sai (**UNKNOWN**). Bản đọc LOCAL thì nhất quán giữa JXA, C và Identify.
- Lượng ghi phụ thuộc mạnh vào RAM và swap. Máy RAM nhỏ có thể ghi rất nhiều dù ít dùng. Vì vậy ngưỡng "nhiều" phải tính theo số lần ghi đầy ổ (DUW / dung lượng), không dùng TB tuyệt đối, và vẫn chỉ là tín hiệu yếu.

Theo chip:
- Apple Silicon: FACT LOCAL (M2 Pro). Các chip M khác: INFERENCE là giống (cùng IONVMeFamily). smartctl có báo cáo trên M1 ở các link trên.
- Intel có T2 (2018–2020): controller ANS2. smartctl đọc được log NVMe trên Darwin x86_64 với `APPLE SSD AP0256Q` ([MacRumors](https://forums.macrumors.com/threads/ssd-swap-high-usage-of-terabytes-written.2284893)). Lối vòng JXA trên T2 thật: UNKNOWN.
- Intel NVMe không có T2 (khoảng 2015–2017): INFERENCE là đi cùng đường NVMe. UNKNOWN.
- Intel SATA/AHCI cũ (khoảng 2010–2015): đi đường ATA SMART (`SMARTLib.plugin`, có thunk export `ATASMARTClient::sSMARTReadData` trên LOCAL). Thuộc tính (POH = attr 9, LBAs written…) tuỳ hãng. UNKNOWN, chưa thử.

### 1.4 Làm giả / reset

- Xoá máy, cài lại macOS, restore DFU: **không reset** bộ đếm SMART. FACT LOCAL: máy cài lại ngày 26/09/2026 vẫn báo 48 TB / 286 power cycles. Riêng với DFU restore thì là INFERENCE.
- Muốn đổi bộ đếm thì phải can thiệp firmware controller của Apple. Mình không thấy công cụ công khai nào làm việc này (UNKNOWN, không phải bằng chứng là không thể).
- **Thay bo mạch chủ** (laptop Apple Silicon: SSD hàn trên bo) hoặc **thay module NAND** (một số Mac để bàn có khe NAND) thì bộ đếm sẽ "mới" (INFERENCE). Trên 26+, Parts & Service có báo "Logic board" (mục 2.4).
- Độ tin cậy: **cao** cho TB đã ghi/đọc, Power Cycles, Unsafe Shutdowns, các cảnh báo sức khỏe. **Thấp** cho POH dùng làm tuổi máy.

---

## 2. Pin: tín hiệu thay pin hoặc chỉnh sửa

### 2.1 Các trường có trên LOCAL (`ioreg -rn AppleSmartBattery`, không sudo)

| Trường | LOCAL | Dùng làm gì |
|---|---|---|
| `CycleCount` | 271 | |
| `DesignCycleCount9C` | 1000 | số chu kỳ theo thiết kế |
| `DesignCapacity` | 8694 mAh | |
| `NominalChargeCapacity` | 7099 | **7099/8694 = 81,7% ≈ "Maximum Capacity: 82%"** trong `system_profiler SPPowerDataType` (LOCAL). Vậy % mà macOS hiện ra là Nominal/Design |
| `AppleRawMaxCapacity` | 6855 (78,8%) | số thô, thấp hơn con số hiển thị |
| `MaxCapacity` / `CurrentCapacity` | 100 / 80 | trên Apple Silicon đây là **phần trăm**, không phải mAh |
| `Serial` | `F5D3206•••••••••` (17 ký tự) | ký tự 4–7 có thể chứa ngày (xem 2.2) |
| `DeviceName` | `bq40z651` | chip đo pin TI. `system_profiler` hiện "Device Name: bq40z651" |
| `ManufacturerData` / `BatteryData.MfgData` | `…0431393136 03303032 03434f53…` (ASCII "1916", "002", "COS") | ý nghĩa: UNKNOWN |
| `BatteryData.ManufactureDate` | `57390245359923` (= các byte ASCII "425013") | **cách giải mã: UNKNOWN** (xem 2.2) |
| `BatteryData.LifetimeData.TotalOperatingTime` | **30484** | INFERENCE: tính bằng giờ (xem 2.2) |
| `BatteryData.LifetimeData.UpdateTime` | 1795841671 = 28/11/2026 11:54 (+07) | epoch giây |
| `BatteryData.LifetimeData.CycleCountLastQmax` | 268 | cycle count tại lần cập nhật Qmax gần nhất. Bình thường phải ≤ `CycleCount` |
| `BatteryData.DataFlashWriteCount` | 15106 | số lần bộ đo pin ghi data flash, tăng theo thời gian dùng. Ngưỡng tham chiếu: UNKNOWN |
| `BatteryData.Qmax` | (8030, 8042, 8043) | dung lượng hoá học từng cell |
| `PermanentFailureStatus` | 0 | khác 0 là pin hỏng |
| `BatteryCellDisconnectCount` | 0 | |
| `LifetimeData` Min/Max Temperature, Max Charge/Discharge Current, Min/Max Pack Voltage | 9/43 °C… | tham khảo |

`system_profiler SPPowerDataType` (LOCAL 13.2) hiện: Device Name, Pack Lot Code 0, PCB Lot Code 0, Firmware Version 0b00, Hardware Revision 100, Cell Revision 4014, Cycle Count 271, **Condition: Normal**, Maximum Capacity 82%. ~~Bản này không in serial pin.~~ **Sửa (28/11, review):** `system_profiler SPPowerDataType` trên 13.2 **có** in “Serial Number” của pin; macopt không hiển thị và không đưa văn bản này qua here-string. Trên Intel nó có in "Manufacturer"/"Serial Number" hay không: UNKNOWN.

Sự khác nhau giữa các bản:
- Theo [osquery #8266](https://github.com/osquery/osquery/issues/8266) (bình luận 07/11/2026): trên M4 MacBook Pro, `BatteryData` **không còn** `ManufactureDate`, và cũng chỉ còn một ít khoá capacity. Vậy `LifetimeData`/`Serial` có thể cũng thiếu trên máy mới. **UNKNOWN**, phải kiểm trên 15/26/27. Mã phải xử lý được trường hợp thiếu khoá.
- Catalina (Intel): `ManufactureDate` nằm ở cấp trên và là số 5 chữ số theo kiểu SMBus: `day + month*32 + (year-1980)*512` ([yimingliu 2021](https://blog.yimingliu.com/2021/04/23/macos-battery-manufacturedate)). Từ Big Sur: số rất lớn, không rõ định dạng ([Ask Different](https://apple.stackexchange.com/questions/440688)).

### 2.2 Giải mã ngày của pin

- **`ManufactureDate` trên Big Sur+ / Apple Silicon: UNKNOWN.** LOCAL `57390245359923` = byte `00 00 34 32 35 30 31 33` ("425013"). Hai ví dụ Intel trong osquery và Jamf ra "111162" và "013082". Không khớp kiểu YYMMDD nào với các ngày khác của cùng pin. Giả thuyết trong osquery ("mili-giây từ 2001", chia 100000) không có cơ sở nhất quán. **Không nên dùng.**
- **Serial pin, ký tự 4–7 = Y WW D** (năm 1 chữ số, tuần, thứ). Đây là "hearsay" ghi ở [osquery #8266](https://github.com/osquery/osquery/issues/8266) và [yimingliu](https://blog.yimingliu.com/2021/04/23/macos-battery-manufacturedate). LOCAL `F5D 3 20 6…` → 2023, tuần 20 (giữa tháng 5/2023). Năm chỉ có 1 chữ số nên phải chọn thập kỷ gần nhất, không vượt quá hiện tại.
- **`TotalOperatingTime` (giờ) cho ra "ngày bộ đo pin bắt đầu chạy"** = `UpdateTime − TotalOperatingTime × 3600`. Kiểm chéo (FACT là số liệu, INFERENCE là đơn vị):
  - LOCAL: 1795841671 − 30484 h → **07/06/2023**. Serial cho 2023-W20 (giữa tháng 5/2023). Khớp trong khoảng 3 tuần. Mac14,10 ra mắt tháng 1/2023 (cần đối chiếu bảng model khi làm).
  - Intel (osquery): `UpdateTime` 1736545539, `TotalOperatingTime` 54052 → **11/11/2018**. Serial `D86 8 46 1` → 2018-W46. Khớp.
  - Intel (Jamf, [link](https://community.jamf.com/general-discussions-2/awk-and-grep-battery-designcapacity-for-intel-macbooks-28465)): 1664774348 − 14205 h → 18/02/2021. Serial `F5D 0 11 3` → 2020-W11. **Lệch khoảng 11 tháng.** INFERENCE: pin có thể nằm kho ở chế độ "carrier/ship mode" không đếm giờ, hoặc quy tắc serial không đúng với mọi nhà cung cấp.
  - Kết luận: "ngày bắt đầu" tính từ TotalOperatingTime là tín hiệu khá tốt về **tuổi pin**. Lệch vài tháng so với serial là bình thường.

### 2.3 Có làm giả được không

- Bộ đo pin TI bq40z có data flash, công cụ sửa pin/BMS có thể ghi lại cycle count (đây là lời tác giả, khớp với hiểu biết chung về bq40z). Mình **không tìm được nguồn kỹ thuật trực tiếp** cho "reset cycle count trên pin Mac" trong lần nghiên cứu này, nên **UNKNOWN** về mức độ phổ biến và những trường nào bị ghi lại. INFERENCE: kẻ sửa thường chỉ đổi `CycleCount`. Các trường khó sửa đồng bộ là `TotalOperatingTime`, `CycleCountLastQmax`, `DataFlashWriteCount`, `Qmax`/độ chai thực tế, và serial. Đó là các điểm để kiểm chéo.
- Pin thay thế không chính hãng: Apple khuyên thay ở AASP/Apple Store/IRP dùng linh kiện chính hãng ([Apple 108376](https://support.apple.com/en-us/108376)). **Mình không tìm thấy tài liệu Apple nói Mac sẽ hiện cảnh báo "pin không xác định"** như iPhone. Parts & Service trên Mac **không liệt kê pin** (2.4). → **UNKNOWN** là macOS có phát hiện pin không chính hãng hay không. Pin aftermarket có thể báo `DeviceName`/serial/lot code khác. Không có bảng tham chiếu, nên chỉ **hiển thị** các giá trị đó, không tự kết luận.
- Thay pin chính hãng thì cycle count về 0 và "Service Recommended" mất ([getjuicy, bên thứ ba](https://getjuicy.app/blog/mac-battery-service-recommended)). Đây là chuyện **hợp lệ**, không phải gian lận.

### 2.4 Parts & Service của Apple (FACT, [Apple 123123](https://support.apple.com/en-us/123123), cập nhật 05/11/2026)

- Yêu cầu: **Mac Apple Silicon + macOS Tahoe 26 trở lên**. Đường dẫn: System Settings › General › About › **Parts & Service**. Mục này **chỉ hiện khi máy phát hiện đã có sửa chữa**.
- Nhãn: Genuine, Unknown (không chính hãng, không hoạt động đúng, chưa liên kết, hoặc bị sửa), Unverified (bo mạch chủ), Used (linh kiện lấy từ Mac khác), Finish Repair.
- Linh kiện được theo dõi: Logic board (mọi Mac), Touch ID board (MacBook Neo/Pro/Air), Lid angle sensor (MacBook Pro M5/M6, Air M5), Display (MacBook Neo). **Không có pin, không có SSD riêng, không có bàn phím.**
- Nếu SIP bị tắt thì Parts & Service bị vô hiệu hoá.
- Đọc mục này từ dòng lệnh: **UNKNOWN** (không thấy trên 13.2). macopt chỉ nên hướng dẫn mở bằng `open "x-apple.systempreferences:com.apple.SystemProfiler.AboutExtension"`. URL scheme này trên 26/27: UNKNOWN, cần kiểm.

---

## 3. Ngày kích hoạt, dùng lần đầu, sản xuất

| Bằng chứng | Lệnh | Sudo | LOCAL | Bị reset bởi |
|---|---|---|---|---|
| Setup Assistant xong | `stat -f '%SB' /var/db/.AppleSetupDone` | không | birth 26/09/2026 15:47 | Xoá máy / cài lại. Người bán xoá máy trước khi bán là chuyện bình thường |
| Thư mục người dùng | `stat -f '%SB' /Users/<user>` | không | 26/09/2026 15:47 | Xoá máy, tạo user mới |
| Lịch sử cài đặt | `system_profiler SPInstallHistoryDataType`, `/Library/Receipts/InstallHistory.plist` | không | mục đầu tiên "macOS 13.2" 26/09/2026 | Xoá máy |
| `/private/var/db/receipts`, `/private/var/db/ConfigurationProfiles` (birth) | `stat` | không | 14/01/2023 | **Không dùng được**: đây là ngày build của bản OS (13.2, 01/2023), không phải ngày dùng |
| `sysctl kern.boottime` | | không | 14/11/2026 | Chỉ là lần boot gần nhất |
| Serial máy | `ioreg -rd1 -c IOPlatformExpertDevice` → `IOPlatformSerialNumber` | không | **10 ký tự** (randomized) | không đổi được, nhưng không mã hoá gì |
| `Model Number` | `system_profiler SPHardwareDataType` | không | `Z174000EBLL/A` (CTO) | không mã hoá ngày. Có từ bản macOS nào: **UNKNOWN** |
| Ngày sản xuất màn hình | `ioreg -l` → `DisplayAttributes.ProductAttributes.YearOfManufacture/WeekOfManufacture` | không | chỉ thấy ở 2 màn LG ngoài (2024 tuần 34). Màn trong đang gập nên không thấy → **UNKNOWN** với màn tích hợp | |
| Bản ghi kích hoạt trong NVRAM/ioreg | `ioreg -l | grep -i manufact`, `nvram -p` (chỉ tên khoá) | không | không có khoá ngày nào (chỉ có tên hãng, `fmm-computer-name`…) | |

- Serial: định dạng 12 ký tự cũ (khoảng 2010 đến đầu 2021) có ký tự 4 = năm/nửa năm, ký tự 5 = tuần ([Beetstech](https://beetstech.com/blog/decode-meaning-behind-apple-serial-number), [Kolide](https://www.kolide.com/blog/how-to-find-a-mac-s-manufacture-date-using-osquery)). Từ "early 2021", sản phẩm mới dùng serial ngẫu nhiên 8–14 ký tự (ban đầu là 10), **không mã hoá** nơi/ngày sản xuất ([MacRumors 09/03/2021](https://www.macrumors.com/2021/03/09/apple-randomized-serial-numbers-early-2021)). Sản phẩm ra mắt trước đó vẫn giữ định dạng cũ.
- **checkcoverage.apple.com**: cần chọn quốc gia, nhập serial, và **CAPTCHA bắt buộc** ([AppleInsider](https://forums.appleinsider.com/discussion/205230); trang có `input#captcha-input`). Không có API công khai. → **Không tự động hoá**. Trang hiện tình trạng bảo hành/AppleCare và có thể có "purchase date" ước tính. macopt chỉ nên in serial (sau khi hỏi) và mở trang. Trên máy, System Settings › General › **AppleCare & Warranty** hiện coverage ([Apple 102607](https://support.apple.com/en-us/102607)). Đọc được từ CLI hay không: UNKNOWN.
- Kết luận: **trên máy không có bản ghi ngày kích hoạt nào sống sót qua việc xoá máy.** Thứ gần với "tuổi thật" nhất là tuổi pin (TotalOperatingTime, serial pin), lượng dùng SSD, và Model Identifier (cho biết sớm nhất máy có thể ra đời khi nào).

---

## 4. Các kiểm tra khác nên có

| Kiểm tra | Lệnh | Sudo | Chip/macOS | Làm giả/reset | Tin cậy |
|---|---|---|---|---|---|
| Activation Lock | `system_profiler SPHardwareDataType` → `Activation Lock Status` | không | T2 / Apple Silicon, 10.15+ ([Apple 102541](https://support.apple.com/en-us/102541), [Jamf](https://community.jamf.com/general-discussions-2/mac-activation-lock-status-script-ea-4809)). LOCAL: `Disabled` | Chỉ tắt được bằng Apple ID của chủ máy | **Cao**. `Enabled` = không mua |
| MDM / DEP | `profiles status -type enrollment` | không | 10.13.4+ (đã có ở `security_mdm_auth.md`). LOCAL: `No/No` | Xoá máy không gỡ được DEP; máy sẽ tự enroll lại khi kích hoạt | Cao |
| Firmware password (Intel) | `firmwarepasswd -check` | **có** | Chỉ Intel. Apple Silicon không có (xem `security_mdm_auth.md`) | | Cao |
| Find My | Activation Lock là kết quả của Find My. `nvram -p` có `fmm-computer-name` ngay cả khi Activation Lock Disabled (LOCAL) → **không dùng `fmm-computer-name` làm dấu hiệu** | không | | | Dùng Activation Lock thay thế |
| Tình trạng pin | `system_profiler SPPowerDataType` → `Condition`; ioreg `PermanentFailureStatus` | không | laptop | | Cao |
| SIP | `csrutil status` | không | mọi bản | SIP tắt làm Parts & Service bị vô hiệu hoá ([Apple 123123](https://support.apple.com/en-us/123123)) | Cao (nên cảnh báo nếu tắt) |
| Parts & Service | hướng dẫn mở System Settings | | Apple Silicon + 26+ | | Cao cho bo mạch/Touch ID/màn hình. Không bao gồm pin |
| Apple Diagnostics | hướng dẫn: Apple Silicon giữ nút nguồn tới "Options" rồi ⌘-D; Intel giữ D (hoặc ⌥-D) lúc khởi động ([Apple 102550](https://support.apple.com/en-us/102550)). Trên 26+ được chọn bài test màn hình, bàn phím, trackpad | | mọi máy | | Trung bình (do Apple chạy) |
| Màn hình, bàn phím, loa, cổng, camera | không tự động; đưa ra checklist thủ công | | | | |

---

## 5. Bảng tổng hợp tín hiệu

| Tín hiệu | Nguồn | Sudo | Có trên | Reset/giả bởi | Tin cậy |
|---|---|---|---|---|---|
| SSD Data Units Written/Read | JXA thunk (1.2) | không | LOCAL AS; khác: UNKNOWN | Thay bo mạch hoặc NAND | Cao |
| SSD Power Cycles, Unsafe Shutdowns | như trên | không | như trên | như trên | Cao |
| SSD Power On Hours | như trên | không | như trên | như trên | **Thấp** làm tuổi máy (Apple đếm ít) |
| SSD % Used, Spare, Critical Warning, Media Errors | như trên | không | như trên | | Cao (sức khoẻ) |
| Tuổi pin theo `TotalOperatingTime` | ioreg | không | LOCAL AS 13.2, Intel 14.7 (osquery); M4 macOS mới có thể thiếu | Thay pin (hợp lệ); BMS ghi lại (UNKNOWN) | Trung bình đến cao |
| Ngày theo serial pin (Y WW D) | ioreg `Serial` | không | LOCAL, Intel (osquery) | Thay pin | Trung bình (quy tắc không chính thức) |
| CycleCount | ioreg/system_profiler | không | mọi laptop | Thay pin; BMS ghi lại | **Thấp nếu đứng một mình** |
| CycleCount ≥ CycleCountLastQmax | ioreg LifetimeData | không | LOCAL | Sửa không đồng bộ sẽ lộ | Thấp đến trung bình (INFERENCE) |
| Độ chai (Nominal/Design) so với chu kỳ | ioreg | không | mọi laptop | khó giả nếu Qmax thật | Trung bình |
| Ngày setup / cài đặt | stat, InstallHistory | không | mọi máy | Xoá máy (thường gặp) | Thấp (chỉ cho biết máy đã xoá) |
| Model Identifier → năm ra mắt | sysctl `hw.model` + bảng | không | mọi máy | không đổi | Cao (cận dưới của tuổi máy) |
| Serial 12 ký tự → năm/tuần | ioreg | không | máy trước 2021 | không | Cao (khi có) |
| Activation Lock / MDM | system_profiler / profiles | không | xem mục 4 | | Cao |

---

## 6. Đề xuất màn hình "Kiểm tra máy cũ"

Mọi thứ chỉ đọc, không sudo (trừ dòng firmware password trên Intel, hỏi trước khi chạy). Dùng ký hiệu ASCII cho bash 3.2: `[OK]`, `[i]`, `[!]`, `[X]`.

```
KIEM TRA MAY CU  (chi doc, khong thay doi gi tren may)
Luu y: day la TIN HIEU de hoi lai nguoi ban, KHONG phai bang chung gian lan.

1. May
   Model: MacBook Pro (Mac14,10) - ra mat 01/2023   Chip: Apple M2 Pro
   Model Number: Z174000EBLL/A   Serial: 10 ky tu (dang ngau nhien, khong chua ngay san xuat)
   macOS 13.2 (22D49)   SIP: enabled

2. Khoa & quan ly                                   [OK]/[X]
   Activation Lock: Disabled   MDM: No   DEP: No   (Intel) Firmware password: ...

3. SSD (APPLE SSD AP0512Z, 500 GB)
   Suc khoe: Critical warning 0, Spare 100%, Da hao mon 1%, Loi media 0
   Da ghi: 48.3 TB (~97 lan ghi day o)   Da doc: 51.9 TB
   So lan bat: 286   Tat dot ngot: 52
   Gio hoat dong (SSD tu dem): 1590 h  <- Apple SSD dem it, khong dung lam tuoi may
   (Neu khong doc duoc: "SMART: Verified - ban macOS nay khong cho doc bo dem tron doi")

4. Pin
   Tinh trang: Normal   Dung luong toi da: 82% (7099/8694 mAh)   Chu ky: 271 / 1000
   Pin bat dau hoat dong khoang: 06/2023 (tu bo dem gio cua pin)
   Ngay theo serial pin: 2023 tuan 20
   Chip do pin: bq40z651   (chi hien thi, khong ket luan)

5. Moc thoi gian
   Model ra mat ........ 01/2023
   Pin san xuat ........ 05/2023 (serial) / bat dau chay 06/2023
   macOS cai/setup ..... 26/09/2026  -> may da duoc xoa/cai lai (binh thuong khi ban lai)

6. Danh gia nhat quan
   [i] May da duoc xoa/cai lai sau lan dung dau: ngay setup khong phai ngay mua.
   [OK] Tuoi pin khop voi doi may.
   [OK] Chu ky sac, do chai va bo dem gio cua pin khop nhau.

7. Viec nen tu lam
   - Apple Diagnostics: (huong dan theo chip)
   - (Apple Silicon + 26+) System Settings > General > About > Parts & Service
   - Kiem tra bao hanh: checkcoverage.apple.com (can nhap CAPTCHA)
   - Thu ban phim, trackpad, loa, mic, camera, cac cong, man hinh (diem chet)
```

### Logic đánh giá (đề xuất; ngưỡng là INFERENCE, nên để thành hằng số dễ chỉnh)

Các giá trị suy ra:
- `model_release`: tra bảng theo Model Identifier (cần một bảng `hw.model → tháng/năm ra mắt`, lấy từ các trang "Identify your Mac model" của Apple).
- `batt_start` = `UpdateTime − TotalOperatingTime×3600` (nếu có).
- `batt_serial_date` = serial ký tự 4–7 (Y WW D), chọn thập kỷ gần `batt_start` nhất.
- `fdw` = Data Units Written × 512000 / dung lượng ổ (số lần ghi đầy ổ).
- `health` = NominalChargeCapacity / DesignCapacity.
- `setup_date` = birth time của `/var/db/.AppleSetupDone`.

Cờ (mỗi cờ có mức độ và câu chữ cố định):

| Cờ | Điều kiện | Mức | Câu hiển thị |
|---|---|---|---|
| F1 Pin có thể đã được thay | `batt_start` (hoặc `batt_serial_date`) > `model_release` + 24 tháng | `[i]` | "Pin trẻ hơn đời máy khá nhiều: đã được thay, hoặc máy được sản xuất/bán ra rất lâu sau khi đời máy ra mắt. Cả hai đều bình thường; hỏi người bán là trường hợp nào, hoá đơn/nơi thay." |
| F2 Pin có vẻ không khớp với máy hoặc với chính nó | `batt_start` < `model_release` − 6 tháng; **hoặc** \|`batt_start` − `batt_serial_date`\| > 12 tháng; **hoặc** `CycleCount` < `CycleCountLastQmax` | `[!]` | "Thông số pin không khớp nhau (ngày/bộ đếm). Có thể là pin từ máy khác hoặc dữ liệu pin đã bị chỉnh. Nên kiểm tra tại trung tâm." |
| F3 Chu kỳ sạc thấp so với độ chai | `CycleCount` < 100 **và** `health` < 85%, **hoặc** `CycleCount` rất thấp (< 30) trong khi `batt_start` cách đây > 2 năm | `[!]` | "Pin chai nhiều nhưng số chu kỳ sạc rất thấp. Số chu kỳ có thể đã bị đặt lại, hoặc máy cắm sạc liên tục." |
| F4 SSD làm việc nhiều so với số chu kỳ pin | `fdw` ≥ 50 **và** `CycleCount` < 50 | `[i]`/`[!]` | "SSD đã ghi khối lượng lớn so với số chu kỳ sạc của pin. Hoặc pin mới được thay, hoặc máy chủ yếu cắm điện, hoặc số chu kỳ đã bị chỉnh." |
| F5 SSD hoặc bo mạch có thể đã thay | `batt_start` cách đây > 2 năm **và** DUW < 1 TB **và** Power Cycles < 50 | `[i]` | "Pin đã dùng lâu nhưng SSD gần như mới. Bo mạch/SSD có thể đã được thay (trên macOS 26+ xem Parts & Service)." |
| F6 Máy đã xoá/cài lại | `setup_date` > max(`batt_start`, `model_release`) + 3 tháng | `[i]` | "Máy đã được xoá/cài lại; ngày cài đặt không phải ngày mua." |
| F7 Sức khoẻ SSD | Critical Warning ≠ 0, hoặc Spare < Threshold, hoặc % Used ≥ 80, hoặc Media Errors > 0; hoặc `SMART Status: Failing` ở bất kỳ ổ trong nào (`diskutil list internal physical`: Fusion Drive có hai ổ) | `[X]` / `[!]` | "SSD báo cảnh báo sức khoẻ (theo chính SSD)." |
| F8 Pin hỏng | `Condition` ≠ Normal, hoặc `PermanentFailureStatus` ≠ 0; hoặc MacBook (theo tên hay Model Identifier) mà `pmset -g batt` không thấy pin | `[!]` | "macOS báo pin cần bảo dưỡng." |
| F9 Khoá / quản lý | Activation Lock Enabled; MDM/DEP Yes; SIP tắt, hoặc tắt một phần (câu riêng) | `[X]` | "Máy đang bị khoá/quản lý bởi tổ chức khác. Không nên mua cho tới khi người bán gỡ." |
| F0 Thiếu dữ liệu | thiếu trường nào thì bỏ cờ liên quan | `[i]` | "Không đọc được X trên bản macOS/chip này, nên bỏ qua kiểm tra Y." |

Nguyên tắc chữ: không dùng "gian lận", "giả", "lừa". Dùng "không khớp", "có thể", "nên hỏi lại". Luôn in dòng: "Các cờ là tín hiệu suy ra từ bộ đếm phần cứng; mỗi cờ đều có lý do hợp lệ khác (thay pin chính hãng, cắm điện liên tục, thay bo mạch bảo hành)."

Áp dụng cho LOCAL: F6 (cài lại 26/09/2026). F1–F5 không bật (pin 06/2023 so với model 01/2023, CycleCount 271 ≥ 268, health 82% so với 271 chu kỳ, fdw khoảng 97 nhưng chu kỳ 271).

Riêng tư: khi xuất báo cáo, che bớt serial máy, serial pin và serial SSD (in vài ký tự đầu).

---

## 7. UNKNOWN và cách kiểm

| UNKNOWN | Cách kiểm |
|---|---|
| Lối vòng JXA (tên thunk, layout offset 8) trên 10.15, 14, 15, 26, 27 và Intel/T2 thật | Chạy script ở 1.2 trên từng bản. Thêm `nm -gU …/NVMeSMARTLib | grep sSMARTReadData` nếu có CLT |
| Vị trí `NVMeSMARTLib.plugin` trên Catalina/Intel | `find /System/Library/Extensions -name 'NVMeSMARTLib*'`. Script đã tránh hardcode bằng `NSBundle.bundleWithIdentifier` |
| Ổ SATA/AHCI cũ qua `SMARTLib.plugin` từ JXA | Thử `ATASMARTClient::sSMARTReadData` trên một Mac 2012–2015 |
| Bộ đếm APFS `Bytes written…` tính từ mount hay lâu dài | Ghi lại, reboot, so sánh |
| `git clone` có gắn quarantine không | `xattr -l` trên file trong bản clone mới |
| `LifetimeData`/`Serial` pin trên M3/M4 và macOS 15/26/27 | `ioreg -rn AppleSmartBattery | grep -E 'TotalOperatingTime|"Serial"|CycleCountLastQmax'` |
| Định dạng `ManufactureDate` từ Big Sur trở đi | Thu thêm mẫu cùng serial pin. Hiện không dùng |
| macOS có cảnh báo pin không chính hãng trên Mac không | Tìm tài liệu Apple. Chưa thấy |
| Đọc Parts & Service / AppleCare & Warranty từ CLI | Thử `system_profiler -listDataTypes` trên 26/27 |
| Năm/tuần sản xuất của màn hình tích hợp | `ioreg -l | grep -A2 DisplayAttributes` khi nắp mở, không cắm màn ngoài |
| `Model Number` có trong SPHardwareDataType từ bản nào | Chạy trên 10.15/11/12 |
| Có công cụ nào reset được bộ đếm SMART của Apple SSD | Chưa có bằng chứng |

## Nguồn

- smartmontools: https://raw.githubusercontent.com/smartmontools/smartmontools/master/smartmontools/os_darwin.cpp, https://raw.githubusercontent.com/smartmontools/smartmontools/master/smartmontools/os_darwin.h
- Ý nghĩa Data Units Written: https://eclecticlight.co/2022/12/13/estimating-the-remaining-life-of-a-macs-internal-ssd
- Báo cáo SSD M1: https://www.reddit.com/r/apple/comments/lql10p/m1_mac_users_report_excessive_ssd_wear, https://news.ycombinator.com/item?id=33024863, https://forums.macrumors.com/threads/smartmontool-reporting-abnormally-high-ssd-write-activities.2273896, https://forums.macrumors.com/threads/ssd-swap-high-usage-of-terabytes-written.2284893
- Pin: https://github.com/osquery/osquery/issues/8266, https://blog.yimingliu.com/2021/04/23/macos-battery-manufacturedate, https://apple.stackexchange.com/questions/440688, https://community.jamf.com/general-discussions-2/awk-and-grep-battery-designcapacity-for-intel-macbooks-28465, https://support.apple.com/en-us/108376
- Parts & Service: https://support.apple.com/en-us/123123
- Serial: https://www.macrumors.com/2021/03/09/apple-randomized-serial-numbers-early-2021, https://beetstech.com/blog/decode-meaning-behind-apple-serial-number, https://www.kolide.com/blog/how-to-find-a-mac-s-manufacture-date-using-osquery
- Bảo hành: https://forums.appleinsider.com/discussion/205230, https://support.apple.com/en-us/102607
- Activation Lock: https://support.apple.com/en-us/102541, https://community.jamf.com/general-discussions-2/mac-activation-lock-status-script-ea-4809
- Apple Diagnostics: https://support.apple.com/en-us/102550
- Gatekeeper/quarantine: https://developer.apple.com/forums/tags/gatekeeper?page=2, https://eclecticlight.co/2019/10/22/catalina-crashes-non-notarized-command-tools-with-a-quarantine-flag, https://github.com/phenixblue/k8shark/issues/316
- JXA: https://github.com/JXA-Cookbook/JXA-Cookbook/issues/27, https://forum.latenightsw.com/t/classlist-of-objc-javascript/3224
