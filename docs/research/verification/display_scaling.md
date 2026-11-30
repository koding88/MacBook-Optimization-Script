# Display scaling / HiDPI / flexible scaling — khả thi với công cụ stock?

Ngày kiểm tra: 2026-11-28. Phạm vi: macopt (bash 3.2, chỉ dùng công cụ có sẵn của macOS; `osascript` và JXA `osascript -l JavaScript` kèm ObjC bridge được phép; không dùng `swift`, Homebrew hay binary bên thứ ba). OS hỗ trợ: 10.15 (Intel) đến 27 (chỉ Apple Silicon).

Quy ước: **FACT** = đã kiểm chứng (có URL hoặc output LOCAL). **INFERENCE** = suy luận từ các FACT. **UNKNOWN** = chưa đủ bằng chứng.

Máy LOCAL: MacBook Pro 16" M2 Pro, macOS 13.2 (22D49), BetterDisplay 4.3.7 đang chạy (PID 514). Mọi lệnh LOCAL dưới đây đều chỉ đọc: không đổi mode, không tạo virtual display, không sudo, không sửa file hệ thống.

---

## TL;DR

| Tính năng | Kết luận ngắn |
|---|---|
| (a) Liệt kê/chọn độ phân giải, kể cả mode ẩn | **Làm được bằng stock tools.** Liệt kê qua JXA + CoreGraphics đã chạy thật trên máy LOCAL. Đổi mode qua `CGConfigureDisplayWithDisplayMode`: các symbol đều có, nhưng **chưa chạy thử** vì không được phép đổi màn hình. Có thể làm lưới an toàn bằng `kCGConfigureForAppOnly`, vì Apple ghi rằng mode tự trả về khi process kết thúc. |
| (b) HiDPI cho màn ngoài khi macOS không cung cấp | **Làm được nhưng có rủi ro**, bằng display override plist trong `/Library/Displays/Contents/Resources/Overrides` (cần sudo, reboot hoặc cắm lại cáp). Trên Apple Silicon M1–M3 có bằng chứng là cách này hoạt động. Trên M4/M5, firmware DCP chặn 4K HiDPI ở 3360x1890 và override plist không vượt qua được. Virtual display + mirror (cách của BetterDummy/BetterDisplay/force-hidpi) cần một process chạy thường trực và dùng API riêng (private): **không nên làm bằng JXA**. |
| (c) Flexible scaling (thanh trượt) | Về bản chất, BetterDisplay chỉ **sinh ra rất nhiều mục `scale-resolutions` trong override plist** (FACT từ tài liệu của họ). macopt làm được một danh sách preset theo cùng cơ chế với cùng mức rủi ro như (b). Không làm được thanh trượt kéo liên tục. |
| HiDPI trên 2 màn LG 1080p ở máy LOCAL | Gần như chắc chắn **không** đến từ override plist hay virtual screen. Nhiều khả năng đây là **HiDPI gốc của macOS trên Apple Silicon** ("looks like" bằng độ phân giải gốc, render 2x rồi thu nhỏ). File `DisplayVendorID-dc4/DisplayProductID-60d2` **không** khớp với các màn LG. Chi tiết ở §6. |

---

## 1. BetterDisplay làm từng tính năng như thế nào

### 1.1 Cơ chế "System Configuration and Flexible Scaling" = display override
- FACT ([guide: System Configuration and Flexible Scaling](https://betterdisplay.pro/guide/interface-reference/settings/displays/display/system-configuration/)):
  - Những thiết lập này "prepare system overrides that must be applied and activated". Chúng áp dụng cho **mọi màn có cùng vendor ID và model ID**.
  - "Enable flexible scaling generates a fine-grained set of scaled resolutions that follow the panel's native aspect ratio". "Custom scaled resolutions" yêu cầu cả biến thể LoDPI lẫn HiDPI.
  - Apply ghi file override thông qua privileged helper hoặc quyền admin. Sau đó cần "activation or a reboot".
  - Mục "Platform compatibility": "Model overrides are available for natively connected displays on both Apple silicon and Intel Macs." DisplayLink và Sidecar thì không dùng được.
  - Pro: **flexible scaling** (kể cả tùy chỉnh dải) và **EDID override trên Intel**. Custom scaled resolutions, native/default resolution, tên, display role và HDR luminance **không cần Pro**.
- FACT ([guide: Settings](https://betterdisplay.pro/guide/interface-reference/settings/)): "On Apple silicon, Activate appears when an affected, connected external display supports activation… Activation makes displays go blank… estimates 2–4 seconds, explains that the built-in display still requires reboot, and warns that some Macs may enter sleep."
- FACT ([guide: Management and Quick Toggles](https://betterdisplay.pro/guide/interface-reference/app-menu/device-menu/management-and-toggles)): "Reinitialize Display is another way to refresh a supported Apple-silicon external display through its EDID path." Như vậy "Activate" trên Apple Silicon là việc nạp lại EDID của màn hình. **INFERENCE:** đây là tính năng riêng của BetterDisplay (dùng API riêng hoặc framebuffer service), không có lệnh CLI stock tương đương. Với macopt, thay thế stock là reboot hoặc rút cắm lại cáp.
- FACT ([guide: reset app settings](https://betterdisplay.pro/guide/faq/general/reset-app-settings/)): "To undo custom resolutions, EDID changes or other installed display overrides, move the relevant override files out of `/Library/Displays/Contents/Resources/Overrides`… Restart the Mac". Nghĩa là BetterDisplay ghi file vào **đúng thư mục override hệ thống trong `/Library`**.

### 1.2 EDID override
- FACT ([GitHub README](https://github.com/waydabber/betterdisplay)): "EDID overrides are supported on both Apple Silicon and Intel Macs. EDID overrides require Pro."
- FACT ([discussion #1491](https://github.com/waydabber/BetterDisplay/discussions/1491), trích từ kết quả tìm kiếm): "on Apple Silicon the modified EDID will not be applied during boot… so the app needs to actively apply it when it is launched". Trên Apple Silicon, EDID override là **thao tác lúc chạy**, cần app đang chạy. Trên Intel, EDID nằm trong override plist (khóa `IODisplayEDID`) và có hiệu lực sau khi cắm lại hoặc khởi động lại (guide System Configuration).

### 1.3 Virtual screen (BetterDummy → BetterDisplay)
- FACT ([Macworld 11/2021](https://www.macworld.com/article/549493/how-to-m1-mac-1440p-display-hidpi-retina-scaling.html)): trên M1 lúc đó, "Apple reserves Retina or HiDPI display scaling options for monitors with at least 4K resolution… Programs that used to fix the problem on Intel-based Macs no longer work on M1". BetterDummy được dùng làm cách thay thế (dummy display + mirror).
- FACT ([guide: fully scalable HiDPI desktop](https://betterdisplay.pro/guide/tutorials/fully-scalable-hidpi-desktop/)): ngày nay BetterDisplay khuyên dùng **flexible scaling (override) trước**. Virtual screen chỉ dùng khi native override không được, ví dụ Sidecar hoặc DisplayLink. Matching/association, custom geometry, streaming và mirroring setup cần Pro. Tạo virtual screen theo preset thì miễn phí.
- FACT ([go-macos/virtualdisplay](https://pkg.go.dev/github.com/go-macos/virtualdisplay)): "There is no public macOS API that creates a virtual display… drives four undocumented Objective-C classes… CGVirtualDisplayDescriptor, CGVirtualDisplay, CGVirtualDisplaySettings and CGVirtualDisplayMode". Ngoài ra: "A virtual display lives exactly as long as the CGVirtualDisplay object that owns it."
- FACT ([smcleod.net, 03/2026](https://smcleod.net/2026/03/new-apple-silicon-m4-m5-hidpi-limitation-on-4k-external-displays)): app `force-hidpi` dùng `CGVirtualDisplay` ở 7680x4320 rồi hardware-mirror sang màn 4K, nhờ đó có 3840x2160 HiDPI trên M5 Max. "The app must stay running (quitting it tears down the virtual display and reverts to 1.0x)."

### 1.4 Phiên bản BetterDisplay theo macOS
- FACT ([README](https://github.com/waydabber/betterdisplay)): v1.4.15 cho Catalina/Big Sur/Mojave; v2.3.9 cho Monterey 12.4+; v3.5.6 và v4 cho Ventura 13.2+; v5 cho macOS 26.3+ và 27.

### 1.5 Khác biệt Intel và Apple Silicon (tổng hợp)
- Intel: override plist (scale-resolutions và `IODisplayEDID`) được đọc lúc kết nối hoặc boot. EDID override bằng file cần Pro trong BetterDisplay. Có thêm tùy chọn "Aim for a HiDPI default resolution".
- Apple Silicon: override plist vẫn được đọc (xem §2). EDID override phải được app áp dụng lúc chạy. BetterDisplay có "Activate" để khỏi reboot màn ngoài. Màn trong máy vẫn phải reboot.

---

## 2. Display override plist (`scale-resolutions`)

### 2.1 Định dạng
- FACT ([zhihu](https://www.zhihu.com/en/answer/67048377), [one-key-hidpi](https://github.com/xzhih/one-key-hidpi)): đường dẫn là `…/Overrides/DisplayVendorID-<vendor hex>/DisplayProductID-<product hex>`. Trong file có `DisplayVendorID`, `DisplayProductID` (dạng integer) và mảng `scale-resolutions` gồm các `<data>`:
  - 8 byte: `width(uint32 BE) height(uint32 BE)`, là mode thường.
  - 16 byte: `width height 0x00000001 0x00200000`, là mục HiDPI. Ví dụ 1600x900 HiDPI thì phải thêm 3200x1800 với flag này.
- FACT ([bbhardin guide](https://github.com/bbhardin/A-Guide-to-MacOS-Scaled-Resolutions)): để có 1920x1080 HiDPI trên màn 1440p, phải thêm cả mục 1920x1080 HiDPI và mục 3840x2160 HiDPI. Trên Intel còn dùng `sudo defaults write /Library/Preferences/com.apple.windowserver.plist DisplayResolutionEnabled -bool true` rồi reboot.
- FACT ([smcleod.net](https://smcleod.net/2026/03/new-apple-silicon-m4-m5-hidpi-limitation-on-4k-external-displays)): plist hoạt động trên M2 Max (macOS 26.4) nằm ở `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-1e6d/DisplayProductID-7750`, với `DisplayVendorID 7789`, `DisplayProductID 30544`, `default-resolution` và `scale-resolutions` (7680x4320 HiDPI cùng 7680x4320 và 3840x2160). **Các ID này chính là vendor/product lấy từ EDID** (0x1e6d = GSM/LG). Kết luận: **trên Apple Silicon, override vẫn được khóa theo vendor/product EDID, giống Intel.**
- LOCAL FACT: trên máy này, file `DisplayVendorID-dc4/DisplayProductID-60d2` có cả mục 16 byte với flag `0x00000009 0x00200000`, không phải `0x1`. **UNKNOWN:** ý nghĩa của bit 0x8. Có thể là định dạng BetterDisplay sinh ra; chưa tìm thấy tài liệu.

### 2.2 SIP và đường dẫn
- FACT ([SE 481047](https://apple.stackexchange.com/questions/481047/how-to-force-edid-override-on-intel-mac-running-sequoia)): `/System/Library/Displays/Contents/Resources/Overrides` không còn sửa được ("/System is now read only", kể cả khi tắt SIP). Cách thay thế là `/Library/Displays/Contents/Resources/Overrides`.
- FACT ([ejdyksen gist](https://gist.github.com/ejdyksen/8302862)): bản dùng `/Library/...` "appears to work in Catalina and Big Sur", không cần tắt SIP, chỉ cần cắm lại màn hình.
- INFERENCE: **SIP không ảnh hưởng** khi dùng `/Library`. Chỉ cần `sudo` vì thư mục thuộc `root:wheel` (LOCAL FACT: `drwxr-xr-x root wheel /Library/Displays/Contents/Resources/Overrides`).

### 2.3 Có hoạt động theo từng nền tảng và phiên bản?
| Nền tảng/phiên bản | Bằng chứng | Kết luận |
|---|---|---|
| Intel 10.15–11 | gist ejdyksen ("Catalina and Big Sur"), one-key-hidpi | FACT: hoạt động |
| Intel 12–14 | Chưa thấy nguồn riêng | UNKNOWN. INFERENCE: có thể vẫn hoạt động, vì BetterDisplay vẫn quảng cáo model override trên Intel |
| Intel 15 Sequoia / 26 Tahoe | SE 481047 (người hỏi, không có trả lời): "overrides in this location are no longer read" trên Intel 15.6. Guide BetterDisplay (2026): "Model overrides are available… on both Apple silicon and Intel" | **Mâu thuẫn, UNKNOWN.** Phải thử trên máy Intel thật |
| Apple Silicon 11 (đến khoảng 2021) | Macworld 11/2021: công cụ Intel cũ "no longer work on M1" | INFERENCE: lúc đó override không cho ra HiDPI. Không rõ phiên bản nào bắt đầu được |
| Apple Silicon 12–13 | LOCAL: có file override tồn tại, nhưng không khớp màn đang cắm (§6). Không chứng minh được gì | UNKNOWN cho 12. Với 13, hiện chỉ có bằng chứng gián tiếp (BetterDisplay 4 hỗ trợ flexible scaling từ 13.2+) |
| Apple Silicon 14–26 (M1–M3) | smcleod: M2 Max, 26.4, override cho 3840x2160 HiDPI. SE comment (M2): "EDID Override plist files ARE read… from /Library/…" | FACT: hoạt động |
| Apple Silicon M4/M5 | smcleod: cùng plist "No effect on M5 Max". Ngân sách sub-pipe 0 = 6720 px được hardcode trong firmware DCP, nên 4K HiDPI tối đa là 3360x1890. waydabber cũng nói 3840x2160 HiDPI "not available with any M4 generation Mac on non-8K displays" | FACT: override **không** vượt qua được giới hạn phần cứng/firmware. Các size nhỏ hơn ngân sách vẫn có thể thêm được (UNKNOWN, chưa có nguồn riêng) |
| macOS 27 | MacRumors (06/2026): M2 Air nay có sẵn 5120x1440 trên màn ultrawide 49" mà trước đây phải dùng BetterDisplay | FACT (báo cáo của người dùng): macOS 27 mở rộng mode gốc cho ultrawide. Chưa có nguồn nói override plist bị bỏ trên 27 → UNKNOWN |

### 2.4 Kích hoạt, rủi ro và gỡ bỏ
- Kích hoạt: cần reboot, hoặc rút cắm lại màn hình (FACT: gist ejdyksen, bbhardin "Reboot"). Trên Apple Silicon, BetterDisplay có "Activate" riêng (§1.1).
- Rủi ro (FACT, [one-key-hidpi](https://github.com/xzhih/one-key-hidpi)): "Some device have wake-up issue… If you cant boot into system, or get any another issues, you can boot into macOS Recovery mode". Cách gỡ: `rm -rf /Volumes/"<System Disk>"/Library/Displays/Contents/Resources/Overrides`. Nếu xóa cả thư mục thì mọi override khác cũng mất (BetterDisplay dặn chỉ xóa file liên quan).
- INFERENCE: trên 10.15+ dữ liệu nằm trên volume "… - Data", nên trong Recovery đường dẫn thường là `/Volumes/Macintosh HD - Data/Library/Displays/...`. Nếu có FileVault thì phải mở khóa volume bằng Disk Utility trước. Chưa xác minh trong phiên này.
- FACT ([guide reset](https://betterdisplay.pro/guide/faq/general/reset-app-settings/)): nếu vẫn lỗi, xóa `com.apple.windowserver.displays.plist` trong `/Library/Preferences` và `~/Library/Preferences/ByHost/com.apple.windowserver*.plist` rồi restart.
- Lưu ý xung đột: BetterDisplay quản lý **cùng các file đó** (theo vendor/model). macopt không được ghi đè file đã tồn tại.

---

## 3. Stock tools có đặt được display mode không?

### 3.1 Liệt kê mode bằng JXA: FACT LOCAL, đã chạy
Script (chỉ đọc) `list_modes.js`:
```js
ObjC.import('AppKit');
ObjC.import('CoreGraphics');
ObjC.bindFunction('CGDisplayCopyAllDisplayModes', ['id', ['unsigned int', 'id']]);
ObjC.bindFunction('CGDisplayCopyDisplayMode', ['id', ['unsigned int']]);
ObjC.bindFunction('CGDisplayModeGetWidth', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetHeight', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetPixelWidth', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetPixelHeight', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetRefreshRate', ['double', ['id']]);
ObjC.bindFunction('CGDisplayModeGetIOFlags', ['unsigned int', ['id']]);
ObjC.bindFunction('CGDisplayModeIsUsableForDesktopGUI', ['bool', ['id']]);
ObjC.bindFunction('CGDisplayModeGetIODisplayModeID', ['int', ['id']]);
ObjC.bindFunction('CGDisplayVendorNumber', ['unsigned int', ['unsigned int']]);
ObjC.bindFunction('CGDisplayModelNumber', ['unsigned int', ['unsigned int']]);
ObjC.bindFunction('CGDisplayIsBuiltin', ['bool', ['unsigned int']]);
function run(argv) {
  var showHidden = argv.length > 0 && argv[0] === 'all';
  // value of kCGDisplayShowDuplicateLowResolutionModes, see 3.2
  var opts = showHidden ? $.NSDictionary.dictionaryWithObjectForKey($.NSNumber.numberWithBool(true), $('kCGDisplayResolution')) : $();
  var out = [], screens = $.NSScreen.screens;
  for (var i = 0; i < screens.count; i++) {
    var s = screens.objectAtIndex(i);
    var id = ObjC.unwrap(s.deviceDescription.objectForKey('NSScreenNumber'));
    var cur = $.CGDisplayCopyDisplayMode(id);
    out.push('Display ' + id + ' "' + ObjC.unwrap(s.localizedName) + '" vendor=0x' + $.CGDisplayVendorNumber(id).toString(16) + ' product=0x' + $.CGDisplayModelNumber(id).toString(16) + ' builtin=' + $.CGDisplayIsBuiltin(id) + ' current=' + $.CGDisplayModeGetWidth(cur) + 'x' + $.CGDisplayModeGetHeight(cur) + ' px=' + $.CGDisplayModeGetPixelWidth(cur) + 'x' + $.CGDisplayModeGetPixelHeight(cur) + ' @' + $.CGDisplayModeGetRefreshRate(cur) + ' modeID=' + $.CGDisplayModeGetIODisplayModeID(cur));
    var modes = $.CGDisplayCopyAllDisplayModes(id, opts);
    out.push('  modes=' + modes.count);
    for (var j = 0; j < modes.count; j++) {
      var m = modes.objectAtIndex(j);
      var w = $.CGDisplayModeGetWidth(m), h = $.CGDisplayModeGetHeight(m), pw = $.CGDisplayModeGetPixelWidth(m), ph = $.CGDisplayModeGetPixelHeight(m);
      out.push('  ' + w + 'x' + h + ' px=' + pw + 'x' + ph + (pw > w ? ' HiDPI' : '') + ' @' + $.CGDisplayModeGetRefreshRate(m) + ' id=' + $.CGDisplayModeGetIODisplayModeID(m) + ' flags=0x' + $.CGDisplayModeGetIOFlags(m).toString(16) + ' gui=' + $.CGDisplayModeIsUsableForDesktopGUI(m));
    }
  }
  return out.join('\n');
}
```
Output (rút gọn; hai màn giống hệt nhau):
```
$ osascript -l JavaScript list_modes.js
Display 2 "LG FHD (2)" vendor=0x1e6d product=0x5c66 builtin=false current=1920x1080 px=3840x2160 @100 modeID=97
  modes=64            <- 0 HiDPI modes; 1920x1080@100 (id=59, flags=0x2000007) is the native 1x mode
Display 3 "LG FHD (1)" vendor=0x1e6d product=0x5c66 ... current=1920x1080 px=3840x2160 @100 modeID=97
  modes=64
$ osascript -l JavaScript list_modes.js all
  modes=119 (per display), HiDPI ones:
  1024x576 px=2048x1152 HiDPI @100/75/60/50  id=17,19,21,23 gui=true
  1920x1080 px=3840x2160 HiDPI @100          id=97 flags=0x200003 gui=true   <- current mode
  400x300 px=800x600 HiDPI (6 modes)         gui=false
```
- FACT: mode HiDPI đang dùng (id=97) **chỉ xuất hiện khi có option "duplicate low resolution modes"**. Trong danh sách mặc định không có nó.
- FACT: **không có mode 3840x2160 HiDPI** (backing 7680x4320) cho các màn LG này, ở cả API public lẫn private. HiDPI lớn nhất là 1920x1080 (backing 3840x2160). Điều này hợp lý vì panel gốc chỉ là 1920x1080.

### 3.2 Phát hiện: giá trị chuỗi của `kCGDisplayShowDuplicateLowResolutionModes`
- LOCAL FACT: lấy hằng số qua `dlopen`/`dlsym` rồi đọc bằng `CFArrayCreate`, kết quả là **`"kCGDisplayResolution"`**, không phải tên hằng. Lần đầu tôi truyền chuỗi `"kCGDisplayShowDuplicateLowResolutionModes"` thì nhận 64 mode và **không có HiDPI nào**.
```
$ osascript -l JavaScript -e 'ObjC.import("Foundation"); ObjC.bindFunction("dlopen", ["void *", ["char *", "int"]]); ObjC.bindFunction("dlsym", ["void *", ["void *", "char *"]]); ObjC.bindFunction("CFArrayCreate", ["id", ["void *", "void *", "long", "void *"]]); var h=$.dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", 1); var p=$.dlsym(h, "kCGDisplayShowDuplicateLowResolutionModes"); var a=$.CFArrayCreate($(), p, 1, $()); "["+ObjC.unwrap(a.objectAtIndex(0))+"]"'
[kCGDisplayResolution]
```
- Khuyến nghị: macopt nên **đọc hằng số lúc chạy** theo cách trên thay vì hardcode chuỗi. UNKNOWN: chuỗi này có giữ nguyên từ 10.15 đến 27 hay không.
- Cảnh báo: `dlsym($(), ...)` (handle NULL) làm osascript **crash SIGSEGV** (LOCAL FACT, exit 139). Phải dùng handle trả về từ `dlopen`.

### 3.3 API private CGS (giống displayplacer/RDM) qua JXA: FACT LOCAL
Script `cgs_list.js` (chỉ đọc, layout struct 212 byte theo displayplacer):
```js
ObjC.import('Foundation'); ObjC.import('CoreGraphics');
ObjC.bindFunction('CGSGetNumberOfDisplayModes', ['int', ['unsigned int', 'int *']]);
ObjC.bindFunction('CGSGetCurrentDisplayMode', ['int', ['unsigned int', 'int *']]);
ObjC.bindFunction('CGSGetDisplayModeDescriptionOfLength', ['int', ['unsigned int', 'int', 'void *', 'int']]);
function b64(s){var A='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/',o=[],b=0,n=0;for(var i=0;i<s.length;i++){var v=A.indexOf(s[i]);if(v<0)continue;b=(b<<6)|v;n+=6;if(n>=8){n-=8;o.push((b>>n)&255);}}return o;}
function u32(b,o){return (b[o]|(b[o+1]<<8)|(b[o+2]<<16)|(b[o+3]<<24))>>>0;}
function u16(b,o){return b[o]|(b[o+1]<<8);}
function f32(b,o){var dv=new DataView(new ArrayBuffer(4));for(var i=0;i<4;i++)dv.setUint8(i,b[o+i]);return dv.getFloat32(0,true);}
function run(argv){
  var id=parseInt(argv[0]); var n=Ref('int'); $.CGSGetNumberOfDisplayModes(id,n);
  var c=Ref('int'); $.CGSGetCurrentDisplayMode(id,c); var out=['display '+id+' count='+n[0]+' current='+c[0]];
  for(var i=0;i<n[0];i++){ var d=$.NSMutableData.dataWithLength(212);
    $.CGSGetDisplayModeDescriptionOfLength(id,i,d.mutableBytes,212);
    var b=b64(ObjC.unwrap(d.base64EncodedStringWithOptions(0)));
    out.push((u32(b,0)===c[0]?'* ':'  ')+'mode='+u32(b,0)+' '+u32(b,8)+'x'+u32(b,12)+' scale='+f32(b,208)+' hz='+u16(b,190)); }
  return out.join('\n'); }
```
Output: `display 2 count=160 current=97` (display 3 giống hệt). Có 92 mode `scale=2`, gồm các size `400x300 … 1440x900 1600x900 1600x1200 1680x1050 1920x1080`. Mode hiện tại: `* mode=97 1920x1080 scale=2 hz=100`.
- FACT: API private trả về **160 mode, trong đó 92 HiDPI**. API public có option chỉ trả về 119 mode, trong đó 11 HiDPI. Ví dụ 1600x900 HiDPI chỉ có trong danh sách CGS. **UNKNOWN:** các mode chỉ có trong CGS có đặt được bằng API public hay không. INFERENCE: không, vì `CGConfigureDisplayWithDisplayMode` cần một `CGDisplayModeRef` lấy từ danh sách public. Muốn dùng chúng phải gọi `CGSConfigureDisplayMode` (private). Symbol này có (LOCAL FACT, dlsym tìm thấy), nhưng rủi ro cao hơn.
- FACT ([smcleod](https://smcleod.net/2026/03/new-apple-silicon-m4-m5-hidpi-limitation-on-4k-external-displays)): cũng `SLConfigureDisplayWithDisplayMode` "Returns error code 1000 when the mode is not in the display's own mode list". Tức là API private **không** cho đặt mode nằm ngoài danh sách. Cũng theo bài này, gọi CGS để liệt kê "requires Screen Recording permission". UNKNOWN: Terminal trên máy LOCAL có quyền đó hay không. Lệnh vẫn chạy bình thường.

### 3.4 Đặt mode (CHƯA chạy, vì không được phép thay đổi màn hình)
- LOCAL FACT: các symbol sau tồn tại trong CoreGraphics trên 13.2 (kiểm bằng `dlsym`): `CGBeginDisplayConfiguration`, `CGConfigureDisplayWithDisplayMode`, `CGCompleteDisplayConfiguration`, `CGCancelDisplayConfiguration`, `CGRestorePermanentDisplayConfiguration`, `CGDisplaySetDisplayMode`, `CGSConfigureDisplayMode`, `SLSConfigureDisplayModeWithDisplayMode`.
- FACT (Apple, [CGConfigureOption](https://developer.apple.com/documentation/coregraphics/cgconfigureoption)):
  - `kCGConfigureForAppOnly`: "Changes persist for the lifetime of the current application. After the application terminates, the display configuration settings revert to the current login session."
  - `kCGConfigureForSession`: giữ đến khi logout.
  - `kCGConfigurePermanently`: lưu cố định.
- FACT (Apple, [CGRestorePermanentDisplayConfiguration](https://developer.apple.com/documentation/coregraphics/cgrestorepermanentdisplayconfiguration())): khôi phục cấu hình permanent, dùng để "undo the changes".
- FACT (Apple, CGCompleteDisplayConfiguration): "A configuration change can fail if you request an unsupported display mode or if another application is running in full-screen mode."
- FACT (JXA): out-param kiểu pointer dùng được qua `Ref()` (LOCAL: `Ref('int')` chạy với CGS). Xem thêm [JXA-Cookbook #27](https://github.com/JXA-Cookbook/JXA-Cookbook/issues/27).
- UNKNOWN: chưa tìm thấy script JXA nào có sẵn dùng `CGConfigureDisplayWithDisplayMode`. Các công cụ phổ biến (displayplacer, screenresolution, RDM) đều là binary biên dịch sẵn. Cũng UNKNOWN là `Ref()` truyền `CGDisplayConfigRef*` (void**) có đúng không. Cần thử trên máy có thể đổi mode.
- AppleScript UI scripting System Settings: INFERENCE là rất dễ gãy, vì giao diện đổi qua từng bản (System Preferences ở 10.15–12, System Settings từ 13) và cần quyền Accessibility. Không nên dùng.
- `defaults` cho "Larger Text / More Space": không có khóa `defaults` nào được tài liệu hóa. Mode được lưu trong `/Library/Preferences/com.apple.windowserver.displays.plist` và `~/Library/Preferences/ByHost/com.apple.windowserver.displays.<UUID>.plist` (LOCAL FACT: hai file đều có). FACT (discussion #1491): sửa file windowserver thì "will be reverted from time to time". Không nên dùng.

### 3.5 CGVirtualDisplay qua JXA
- LOCAL FACT: các class `CGVirtualDisplay`, `CGVirtualDisplayDescriptor`, `CGVirtualDisplaySettings`, `CGVirtualDisplayMode` có trên 13.2 (`NSClassFromString`). Tôi không tạo instance nào.
- FACT: virtual display chỉ sống cùng object/process (go-macos, smcleod). FACT ([bru6.de](https://bru6.de/jxa/marrying-jxa-with-objc)): truyền block JS vào tham số block của ObjC "is erratic", mà descriptor cần `terminationHandler`/queue.
- UNKNOWN: chưa tìm thấy prior art nào tạo CGVirtualDisplay bằng JXA/osascript.
- INFERENCE: nếu làm thì cần một `osascript` chạy nền với NSRunLoop giữ object sống, cộng thêm `CGConfigureDisplayMirrorOfDisplay` (public) để mirror. Nếu process chết thì virtual display biến mất và mirror tự gãy. Đây là API không có tài liệu, có thể gãy theo từng bản macOS. **Không khả thi một cách an toàn trong macopt.** Nên khuyên người dùng dùng BetterDisplay hoặc force-hidpi.

---

## 4. macOS có sẵn những gì

- FACT ([Apple: Change your Mac display's resolution](https://support.apple.com/guide/mac-help/change-your-displays-resolution-mchl86d72b76/mac)):
  - Với màn ngoài: "You may be able to turn on 'Show all resolutions' to see additional resolutions". Control-click vào thumbnail rồi chọn "Show List".
  - Có lưới an toàn gốc: "Wait 15 seconds to see if your Mac resets the display resolution on its own. If it doesn't, press Esc… restart your Mac in safe mode and choose another resolution."
- Option-click vào "Scaled" trên 10.15–12: thông tin quen thuộc, nhưng **chưa xác minh trong phiên này** (UNKNOWN).
- FACT ([Apple 122212](https://support.apple.com/en-us/122212)): "Available scaled resolutions for external displays in Displays settings might vary by available system resources and type of connected displays."
- Quy tắc HiDPI trên Apple Silicon:
  - FACT (Macworld 2021): ban đầu M1 chỉ cho HiDPI với màn ≥4K.
  - FACT (báo cáo người dùng, [SE 481047 comment](https://apple.stackexchange.com/questions/481047/how-to-force-edid-override-on-intel-mac-running-sequoia)): "With Apple Silicon Macs you now get HiDPI options… on the same QHD displays, resolutions with HiDPI options are available by default" (M2 Air, M2 Pro mini).
  - FACT ([Medium, 3440x1440 trên M1/M3 Max](https://xhinker.medium.com/this-amazing-solution-enables-macos-hidpi-with-any-resolutions-4ae8a333dc94)): chỉ có hai mode HiDPI là 3440x1440 và 1720x720.
  - FACT ([BetterDisplay #5450](https://github.com/waydabber/BetterDisplay/discussions/5450)): MacBook Neo với màn 2560x1440 "Only 1280x720 HiDPI is available".
  - INFERENCE: hiện nay Apple Silicon thường tự cấp HiDPI ở **độ phân giải gốc (supersampling)** và ở **1/2 độ phân giải gốc**, nhưng không cấp các mức trung gian như 1920x1080 HiDPI trên 1440p. Khoảng trống này là thứ override plist hoặc BetterDisplay lấp vào. LOCAL khớp với điều này: 1920x1080 HiDPI và 960x540 trên panel 1080p (xem §6).
- Giới hạn theo chip:
  - FACT (smcleod): M2/M3 có HiDPI tới 2.0x native (4K → 3840x2160 HiDPI). M4/M5 bị chặn ở 3360x1890 HiDPI trên 4K, do hằng số 6720 trong firmware DCP.
  - LOCAL FACT (M2 Pro): `IOMFBMaxSrcPixels` của controller ngoài là `"MaxSrcRectWidth"=7680, "MaxSrcRectTotal"=33177600`, của màn trong là `5120`. Kiểm bằng `ioreg -l -w0 | grep IOMFBMaxSrcPixels`. Đây là kiểu ngân sách "flat" của M2, đúng như bài viết mô tả.
  - Số màn và độ phân giải tối đa: FACT ([OWC](https://eshop.macsales.com/manuals/apple-silicon-chip-display-support-support-article), [Plugable](https://kb.plugable.com/docking-stations-and-video/understanding-external-display-support-on-apple-m1-m2-m3-and-m4-chips)): M1/M2 base có 1 màn ngoài tới 6K60; M1/M2 Pro có 2 màn (6K60 qua TB, hoặc TB + HDMI 4K); M3 Max có tới 4 màn. Danh sách đầy đủ: [Apple 101571](https://support.apple.com/en-us/101571).
- macOS 27: FACT ([MacRumors](https://forums.macrumors.com/threads/macos-27-golden-gate-gains-native-ultrawide-display-support.2483625/page-2), báo cáo người dùng): có mode ultrawide gốc (5120x1440 trên M2 Air).

---

## 5. An toàn và cách khôi phục

| Tình huống | Hậu quả | Cách khôi phục |
|---|---|---|
| Đổi mode trong System Settings | màn đen tạm thời | FACT (Apple): tự trả về sau 15 giây, hoặc nhấn Esc, hoặc vào safe mode |
| Đổi mode bằng CG API với `kCGConfigurePermanently` | INFERENCE: **không** có cơ chế tự trả về 15 giây như System Settings (Apple chỉ mô tả cơ chế đó cho UI). Có thể bị màn đen kéo dài | `CGRestorePermanentDisplayConfiguration` không cứu được nếu cấu hình permanent đã là cấu hình lỗi. Phải vào safe mode, hoặc SSH vào chạy script đặt lại mode, hoặc xóa `com.apple.windowserver.displays*.plist` |
| Đổi mode bằng CG API với `kCGConfigureForAppOnly` | FACT (Apple): tự trả về khi process thoát | kill process, hoặc chờ timeout |
| Override plist sai | màn đen, lỗi khi wake, mode lạ | FACT (one-key-hidpi): vào Recovery, xóa thư mục `DisplayVendorID-*` tương ứng. Hoặc safe boot rồi `sudo rm` |
| Virtual display + mirror | mất màn khi process chết, rối mirroring | FACT: thoát app thì virtual display bị gỡ |

### Thiết kế lưới an toàn cho "đặt mode" (bash + JXA, chưa test)
1. JXA nhận `displayID` và `ioModeID`, lấy `CGDisplayModeRef` từ `CGDisplayCopyAllDisplayModes`.
2. `CGBeginDisplayConfiguration`, rồi `CGConfigureDisplayWithDisplayMode`, rồi `CGCompleteDisplayConfiguration(cfg, kCGConfigureForAppOnly)`. Đây là bước thử tạm.
3. Trong **cùng process**, hiện hộp thoại `app.displayDialog("Giữ độ phân giải này?", {buttons:["Hoàn tác","Giữ"], givingUpAfter:15})` (cần `includeStandardAdditions`). Song song đó, phía bash cũng có `read -t 15` trong TUI phòng trường hợp hộp thoại nằm trên màn bị đen.
4. Nếu bấm "Giữ" thì áp lại cùng mode với `kCGConfigurePermanently` rồi thoát. Nếu hết giờ, lỗi hay bị kill thì process thoát, macOS tự trả về mode cũ (theo tài liệu Apple).
5. Trước khi đổi, ghi mode hiện tại (`ioModeID`) vào file trạng thái của macopt để có lệnh "khôi phục mode trước".
- UNKNOWN cần test trên máy thật: (i) `osascript` có được tính là "application" theo nghĩa của `kCGConfigureForAppOnly` không (INFERENCE: có, vì process mở kết nối WindowServer khi import AppKit/CG); (ii) đi từ AppOnly sang Permanently có làm màn nháy hai lần không; (iii) hành vi khi đang có app full-screen.

### Thiết kế an toàn cho override plist (nếu làm)
- Chỉ làm cho màn **ngoài**, không bao giờ cho màn trong máy. Vendor/product lấy từ `CGDisplayVendorNumber`/`CGDisplayModelNumber` (LOCAL: khớp với EDID UUID `1E6D665C…` trong ioreg).
- Từ chối khi file đích đã tồn tại, hoặc khi BetterDisplay đang chạy hay đã cài, vì nó quản lý cùng file.
- Backup file trước khi ghi. Sinh XML bằng heredoc, phần `<data>` sinh bằng `printf` kèm `base64` (stock). Kiểm lại bằng `plutil -lint`.
- Ghi bằng `sudo install -d` rồi `sudo cp`. In sẵn lệnh gỡ và hướng dẫn Recovery **trước khi** ghi.
- Kích hoạt: hướng dẫn rút cắm lại màn hình hoặc reboot. Không tự reboot.
- Gắn nhãn "thử nghiệm". Chặn hoặc cảnh báo trên M4/M5 khi người dùng yêu cầu backing lớn hơn 6720 px.

---

## 6. Máy LOCAL: BetterDisplay làm HiDPI cho 2 màn LG 1080p bằng cách nào?

### FACT (LOCAL, chỉ đọc)
- `system_profiler`: hai màn "LG FHD", mỗi màn có "Resolution: 3840 x 2160", "UI Looks like: 1920 x 1080 @ 100.00Hz", "Mirror: Off".
- ioreg: `LegacyManufacturerID=7789 (0x1e6d)`, `ProductID=23654 (0x5c66)`, `"EDID UUID" = "1E6D665C-0000-0000-2222-010380351E78"`. Kích thước vật lý khoảng 53x30 cm (24"), panel gốc 1920x1080.
- JXA: `CGDisplayVendorNumber=0x1e6d`, `CGDisplayModelNumber=0x5c66`. Mode hiện tại là 1920x1080 HiDPI (px 3840x2160, id 97).
- `/Library/Displays/Contents/Resources/Overrides` gồm:
  - `DisplayVendorID-dc4/DisplayProductID-60d2`: owner `koding88:staff`, tạo 2026-09-28 13:03, không có xattr. Nội dung: `DisplayPixelDimensions`=1920x1080, `DisplayVendorID 3524`, `DisplayProductID 24786`, 124 mục `scale-resolutions` (định dạng 8 và 16 byte, flag `0x9 0x00200000`). Các size là bước mịn 16:9, ví dụ 3072x1728, 3328x1872, 3712x2088, 3808x2142.
  - `DisplayVendorID-410c/`: rỗng, ngày 2026-10-19.
  - **Không có** `DisplayVendorID-1e6d`. `/System/Library/.../DisplayVendorID-1e6d` cũng không có `DisplayProductID-5c66`.
- Số 3524 và 24786 **không xuất hiện** trong `ioreg -l` lẫn trong prefs BetterDisplay.
- Prefs BetterDisplay (chỉ đọc key, bỏ serial):
  - `systemVirtual`, `thirdPartyVirtual` và `virtualScreenLinked` đều bằng 0 cho cả ba màn.
  - `hasHiDPI@Display:3/4=1`, `defaultIsHiDPI@Display:3=0`, `nativeWidth/Height=1920x1080`.
  - Không có key nào về flexible scaling hay custom resolution.
  - `firstAdded@Display:2/3/4` đều là **2026-11-14 10:05**. Nghĩa là BetterDisplay ghi nhận các màn này sau ngày tạo file dc4 (28/09).
  - `Display:2` là "Color LCD" (màn trong máy). Cách đánh số của BetterDisplay khác với CG display ID.
- Danh sách mode HiDPI (§3.1, §3.3) chỉ gồm các size chuẩn từ 1920x1080 trở xuống, **không có** các bước mịn kiểu flexible scaling.

### INFERENCE
1. **File dc4/60d2 không thuộc về các màn LG này.** Lý do: ID khác hẳn (0x0dc4/0x60d2 so với 0x1e6d/0x5c66). Trên Apple Silicon, override được khóa theo vendor/product EDID (smcleod dùng `DisplayVendorID-1e6d/DisplayProductID-7750` cho LG 32UN880 và nó hoạt động). Danh sách mode hiện tại cũng không chứa bất kỳ size mịn nào có trong file dc4.
   - Giải mã PNP: 0x0dc4 → "CND", 0x410c → "PHL" (Philips). Đây là phép tính bit chuẩn của EDID.
   - Nhiều khả năng đây là các màn khác từng cắm vào máy. Windowserver plist có thêm 4 UUID màn không thuộc màn hiện tại.
   - Nội dung file trông giống output của flexible scaling (bước mịn, flag 0x9). **UNKNOWN:** tác giả thật là ai. Owner `koding88:staff` cho thấy file được tạo dưới quyền user rồi đặt vào thư mục root.
2. **HiDPI 1920x1080 trên các màn LG nhiều khả năng là HiDPI gốc của macOS trên Apple Silicon**, tức supersampling ở độ phân giải gốc. Nó không đến từ override, virtual screen hay flexible scaling. Bằng chứng:
   - không có override khớp ID;
   - không có virtual screen (prefs);
   - không có key flexible hay custom;
   - tập mode HiDPI chỉ gồm size chuẩn ≤ native;
   - các báo cáo bên ngoài về HiDPI ở độ phân giải gốc trên Apple Silicon (§4);
   - ngân sách 7680 px của M2 Pro dư sức cho backing 3840x2160.
3. Vì vậy **cấu hình LOCAL không chứng minh override plist hoạt động trên Apple Silicon**, cũng không chứng minh điều ngược lại. Bằng chứng cho "override hoạt động trên Apple Silicon M1–M3" đến từ smcleod (M2 Max, 26.4), SE comment và tài liệu BetterDisplay. Như vậy giả định "trên Apple Silicon bắt buộc phải có virtual display" là **sai với M1–M3 trên macOS hiện đại**. Nó chỉ đúng với Big Sur thời kỳ đầu (Macworld 2021), và với M4/M5 khi cần vượt ngân sách DCP.

### UNKNOWN và cách xác minh (người dùng tự làm, có thể làm thay đổi trạng thái)
- BetterDisplay có tiêm EDID lúc chạy cho các màn LG không? `storedIdentifiers` chỉ lưu EDID gốc và EDID UUID khớp LG, nên khó xảy ra, nhưng chưa loại trừ hẳn. Cách kiểm: thoát BetterDisplay (hoặc mở ở Safe Mode bằng cách giữ ⇧ Shift khi khởi động app), rồi chạy lại `osascript -l JavaScript list_modes.js all` và `cgs_list.js 2`. Nếu vẫn thấy `1920x1080 px=3840x2160 HiDPI` thì đó là HiDPI gốc.
- Muốn kiểm override trên Apple Silicon ngay trên máy này: tạo override cho `DisplayVendorID-1e6d/DisplayProductID-5c66` có thêm, ví dụ, 1600x900 HiDPI (3200x1800 kèm flag), rút cắm lại màn, rồi liệt kê lại. Việc này **ghi vào hệ thống**, chỉ làm khi người dùng đồng ý và tắt BetterDisplay trước.

---

## 7. Feasibility matrix

Chú thích: ✅ = làm được bằng stock tools; ⚠️ = làm được nhưng có rủi ro hoặc chưa kiểm chứng; ❌ = không làm được nếu không có helper biên dịch sẵn / không nên làm; — = không áp dụng.

| Tính năng | Cách làm | Intel 10.15–26 | Apple Silicon 11–27 |
|---|---|---|---|
| Xem thông tin màn hình | `system_profiler`, `ioreg`, JXA CG | ✅ | ✅ (LOCAL FACT trên 13.2) |
| Liệt kê mọi mode, kể cả HiDPI ẩn | JXA `CGDisplayCopyAllDisplayModes` cùng hằng số lấy lúc chạy | ✅ (INFERENCE: API có từ 10.8) | ✅ (LOCAL FACT) |
| Liệt kê mode qua API private | JXA CGS | ⚠️ private, có thể cần quyền Screen Recording | ⚠️ (LOCAL chạy được) |
| (a) Chọn mode có sẵn | Native System Settings (Show all resolutions) | ✅ | ✅ |
| (a) Chọn mode có sẵn | JXA `CGConfigureDisplayWithDisplayMode` + AppOnly → tự trả về | ⚠️ chưa test | ⚠️ chưa test |
| (a) Mode "không có trong danh sách" | Bất kỳ API nào (public hay private) | ❌ (bị kiểm theo mode list, FACT smcleod) | ❌ |
| (a) Mode "không có trong danh sách" | Override plist (thêm vào danh sách) | ⚠️ sudo + replug/reboot; 15/26 còn mâu thuẫn | ⚠️ M1–M3; giới hạn DCP trên M4/M5 |
| (b) HiDPI trên màn ngoài | Native | chỉ khi macOS tự cấp (thường là ≥4K) | native/½ native thường có sẵn; mức trung gian không có |
| (b) HiDPI trên màn ngoài | Override plist (+ `DisplayResolutionEnabled` trên Intel) | ⚠️ (FACT 10.15–11; 15/26 UNKNOWN) | ⚠️ M1–M3 (FACT 26.4/M2 Max); ❌ vượt 6720 px trên M4/M5 |
| (b) HiDPI trên màn ngoài | Virtual display + mirror bằng JXA | ❌ API riêng, cần process thường trực, block không ổn định | ❌ (khuyên dùng BetterDisplay hoặc force-hidpi) |
| (c) Flexible scaling | Override plist với nhiều mục | ⚠️ (giống b) | ⚠️ (giống b) |
| (c) Thanh trượt kéo liên tục | — | ❌ (đây là UI của BetterDisplay; macopt chỉ làm được danh sách preset) | ❌ |
| EDID override | Plist `IODisplayEDID` | ⚠️ rủi ro cao | ❌ (Apple Silicon cần app áp dụng lúc chạy) |

---

## 8. Đề xuất thiết kế macopt (tối thiểu và an toàn)

1. **Pha 1 (an toàn, nên làm):** "Display info", chỉ đọc.
   - `system_profiler SPDisplaysDataType`, cộng JXA liệt kê theo từng màn: vendor/product, mode hiện tại (points và pixel, HiDPI hay không, Hz), danh sách mode gồm cả mode HiDPI ẩn (hằng số đọc lúc chạy như §3.2).
   - Trên Apple Silicon, thêm `ioreg -l -w0 | grep IOMFBMaxSrcPixels` để hiện ngân sách backing. Nếu là M4/M5 thì giải thích giới hạn 3360x1890.
   - Báo các override đang có trong `/Library/Displays/Contents/Resources/Overrides`, khớp với màn nào (theo vendor/product), và cho biết BetterDisplay có đang chạy không.
2. **Pha 2 (vừa phải):** "Set mode" chỉ cho các mode có trong danh sách public, dùng lưới an toàn AppOnly → xác nhận trong 15 giây → Permanently (§5). Kèm lệnh "khôi phục mode trước". Phải test trên Intel 10.15 và Apple Silicon (13, 14, 26, 27) trước khi phát hành.
3. **Pha 3 (tùy chọn, gắn nhãn thử nghiệm và tắt mặc định):** "Thêm HiDPI cho màn ngoài" bằng override plist.
   - Sinh preset (ví dụ 1920x1080, 1600x900, 2560x1440 HiDPI, mỗi mục kèm bản 2x) hoặc một dải "flexible" theo bước.
   - Cần sudo. Từ chối khi file đã tồn tại hoặc khi có BetterDisplay. Backup và in sẵn hướng dẫn gỡ, kể cả qua Recovery. Kích hoạt bằng replug hoặc reboot.
   - Trên Intel 15/26 ghi rõ "có thể không hoạt động". Trên M4/M5 cảnh báo giới hạn DCP.
4. **Không làm:** virtual display, EDID override, mode private CGS, UI scripting System Settings, sửa windowserver plist. Khi cần (Sidecar, DisplayLink, M4/M5 4K full HiDPI, thanh trượt kéo liên tục), macopt chỉ giải thích và gợi ý **BetterDisplay** (bản miễn phí đã có custom scaled resolutions; flexible scaling cần Pro) hoặc **force-hidpi**.
