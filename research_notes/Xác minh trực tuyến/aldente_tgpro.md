# AlDente và TG Pro — tính năng nào macopt làm được?

Ngày kiểm tra: 2026-11-28. Phạm vi: macopt (bash 3.2, chỉ dùng công cụ có sẵn; JXA `osascript -l JavaScript` kèm ObjC bridge được phép; ngoại lệ native duy nhất là helper C nhỏ, cùng mô hình phân phối với helper SMART). Hệ điều hành hỗ trợ: 10.15 đến 27. Chip: Intel không T2, Intel T2, Apple Silicon.

Quy ước: **FACT** = đã kiểm chứng (có URL hoặc output LOCAL). **INFERENCE** = suy luận từ các FACT. **UNKNOWN** = chưa đủ bằng chứng.

Mức khả thi: **A** = bash + công cụ có sẵn (kể cả JXA). **B** = cần helper C nói chuyện với AppleSMC qua IOKit, chạy root. **C** = cần tiến trình chạy nền hoặc app menu bar (macopt là TUI chạy rồi thoát). **D** = không khả thi hoặc không nên làm.

Máy LOCAL: MacBook Pro 16" M2 Pro (`Mac14,10`), macOS 13.2 (22D49), đang cắm sạc 45 W. Mọi lệnh LOCAL đều chỉ đọc: không sudo, không ghi SMC, không đổi cài đặt.

Không nghiên cứu lại những gì đã có trong `reports/Đánh giá chức năng macopt theo chip.md`: Charge Limit 26.4+ (Apple 102338), bclm hỏng trên Apple Silicon từ 15, cách tính % chai pin, `pmset -g therm`, `caffeinate`/`disablesleep`, Low Power Mode, các mục trong “Menu đã chốt”. Ghi chú này chỉ tham chiếu tới chúng.

---

## TL;DR

| Kết luận | Bằng chứng chính |
|---|---|
| **Đọc SMC không cần sudo bằng JXA chạy được trên M2 Pro 13.2**: nhiệt độ từng nhân CPU, số quạt, RPM hiện tại, RPM min/max, công suất hệ thống/DC-in/pin, trạng thái các khóa sạc và đèn MagSafe. Không có hộp thoại quyền nào. | FACT (LOCAL), §1 |
| Điều này **mâu thuẫn với kết luận Giám sát** trong báo cáo chính (“không có nguồn nhiệt độ CPU hay quạt bằng bash không sudo”, dòng 13 bảng câu hỏi mở). Đó là đọc, không phải ghi, nên **không** đụng tới quyết định “không ghi SMC”. | §1, §6 |
| Quyết định “không ghi SMC” **được bằng chứng mới củng cố**. Từ firmware đi kèm macOS 27, 26.7 và 15.8, các khóa ngắt sạc `CHTE`/`CH0B`/`CH0C` biến mất. Khóa thay thế `bfD0/bfE0/bfF0` bị chặn bằng entitlement riêng, kể cả với root. Chỉ còn `CHIE`, mà khóa này cắt hẳn nguồn adapter: đã có ca máy chạy pin dù vẫn cắm sạc cho tới khi reboot. | §2.2 |
| Trên 26.4+, AlDente 1.39+ và các công cụ mã nguồn mở chuyển sang **Charge Limit gốc của macOS**. Đường gọi được là JXA → `PowerUISmartChargeClient` (framework riêng), **không cần sudo**. Đây là API riêng (private), có báo cáo lỗi trên 27, và chỉ nhận mức ≥ 80 %. | §2.3 |
| Điều khiển quạt (TG Pro) cần ghi SMC bằng root. Trên M3/M4 còn phải bật khóa `Ftst`, tức tắt quản lý nhiệt của macOS. Một TUI chạy rồi thoát không bảo đảm trả quyền lại cho hệ thống khi bị kill. → **D** cho macopt. | §3 |
| Danh sách nên cân nhắc: nhiệt độ và quạt chỉ đọc (JXA), sơ đồ dòng điện chụp nhanh, % pin phần cứng, app tốn điện (`top -o power`), trạng thái Charge Limit. Tất cả là **A**, không sudo. | §7 |

---

## 1. Kiểm tra LOCAL: đọc AppleSMC bằng JXA, không sudo

### 1.1 Script (chỉ đọc)
Dùng `IOServiceOpen` cùng `IOConnectCallStructMethod` (selector 2, struct `SMCKeyData_t` 80 byte, giống smc-command, SMCKit, Stats). Bước 1 gửi lệnh 9 (`GetKeyInfo`) để lấy kích thước và kiểu. Bước 2 gửi lệnh 5 (`ReadKey`). Không có lệnh ghi (6) nào.

```js
ObjC.import('Foundation'); ObjC.import('IOKit');
ObjC.bindFunction('IOServiceMatching', ['id', ['char *']]);
ObjC.bindFunction('IOServiceGetMatchingService', ['unsigned int', ['unsigned int', 'id']]);
ObjC.bindFunction('IOServiceOpen', ['int', ['unsigned int', 'unsigned int', 'unsigned int', 'unsigned int *']]);
ObjC.bindFunction('IOServiceClose', ['int', ['unsigned int']]);
ObjC.bindFunction('IOConnectCallStructMethod', ['int', ['unsigned int', 'unsigned int', 'void *', 'unsigned long', 'void *', 'unsigned long *']]);
ObjC.bindFunction('task_self_trap', ['unsigned int', []]);
var A='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
function b64d(s){var o=[],b=0,n=0;for(var i=0;i<s.length;i++){var v=A.indexOf(s[i]);if(v<0)continue;b=(b<<6)|v;n+=6;if(n>=8){n-=8;o.push((b>>n)&255);}}return o;}
function b64e(a){var s='',i;for(i=0;i<a.length;i+=3){var x=(a[i]<<16)|((a[i+1]||0)<<8)|(a[i+2]||0);s+=A[(x>>18)&63]+A[(x>>12)&63]+(i+1<a.length?A[(x>>6)&63]:'=')+(i+2<a.length?A[x&63]:'=');}return s;}
function call(conn,buf){var inD=$.NSData.alloc.initWithBase64EncodedStringOptions($(b64e(buf)),0);var outD=$.NSMutableData.dataWithLength(80);var sz=Ref('unsigned long');sz[0]=80;var kr=$.IOConnectCallStructMethod(conn,2,inD.bytes,80,outD.mutableBytes,sz);return {kr:kr,b:b64d(ObjC.unwrap(outD.base64EncodedStringWithOptions(0)))};}
function u32(b,o){return (b[o]|(b[o+1]<<8)|(b[o+2]<<16)|(b[o+3]<<24))>>>0;}
function fourcc(v){return String.fromCharCode((v>>>24)&255,(v>>>16)&255,(v>>>8)&255,v&255);}
function run(argv){
  var svc=$.IOServiceGetMatchingService(0,$.IOServiceMatching('AppleSMC')); var c=Ref('unsigned int');
  var kr=$.IOServiceOpen(svc,$.task_self_trap(),0,c); var out=['open kr='+kr]; if(kr!==0) return out.join('\n');
  for(var i=0;i<argv.length;i++){ var k=argv[i], buf=[]; for(var j=0;j<80;j++) buf.push(0);
    buf[0]=k.charCodeAt(3);buf[1]=k.charCodeAt(2);buf[2]=k.charCodeAt(1);buf[3]=k.charCodeAt(0);
    buf[42]=9; var r=call(c[0],buf);                       // kSMCGetKeyInfo
    if(r.kr!==0||r.b[40]!==0){out.push(k+': result='+r.b[40]);continue;}
    var size=u32(r.b,28); for(j=28;j<40;j++) buf[j]=r.b[j];
    buf[42]=5; var r2=call(c[0],buf);                      // kSMCReadKey
    out.push(k+': type='+fourcc(u32(r.b,32))+' size='+size+' attr=0x'+r.b[36].toString(16)+' bytes=['+r2.b.slice(48,48+size).map(function(x){return ('0'+x.toString(16)).slice(-2);}).join(' ')+']'); }
  $.IOServiceClose(c[0]); return out.join('\n'); }
```
Offset trong struct 80 byte: `key` 0, `keyInfo.dataSize` 28, `dataType` 32, `dataAttributes` 36, `result` 40, `data8` (lệnh) 42, `bytes[32]` 48.

### 1.2 Kết quả: FACT (LOCAL), `osascript -l JavaScript smc_read.js <khóa…>`
```
open kr=0  (không sudo, không có hộp thoại TCC)
#KEY: ui32 = 0x0000080a      → 2058 khóa
FNum: ui8  = 2               → 2 quạt
F0Ac: flt  = 0.0 rpm (attr 0x85)      F0Mn: flt = 1350 rpm (0x84)    F0Mx: flt = 5349 rpm (0x85)
F0Tg: flt  = 0   (attr 0xd4)          F0Md: ui8 = 00 (attr 0xd0)
F0md, Ftst, BCLM, TC0P, TG0P, bfD0, bfE0, bfF0, FS! : result=132 (0x84 = không tồn tại)
Tp01=54.05 °C  Tp05≈51.6 °C  Tp09≈53.9 °C  Te05=51.20 °C   (flt, little-endian)
TB0T=31.60 °C (pin)  SBAS=97 (%)  BUIC=0x62 (98)  BRSC=0x61 (97)
PSTR=6.84 W   PDTR=17.15 W   PPBR=0.49 W   PHPC=3.96   PMVC=4.21
CH0B=00 CH0C=00 (hex_, attr 0xd4)  CHTE=00000000 (ui32, 0xd4)  CH0I=00 CHIE=00 CH0J=00 CH0K=00 (0xd4)
CHWA=00 (flag, 0xc4)  ACLC=04 (ui8, 0xd4)  MSLD=00 (0xd0)  AC-W=01  CHBI=0x3cc  CHCC=01
```
- Ý nghĩa bit attr (FACT, [VirtualSMC AppleSmc.h L325–332](https://github.com/acidanthera/VirtualSMC/blob/master/VirtualSMCSDK/AppleSmc.h)): 0x80 READ, 0x40 WRITE, 0x10 FUNCTION, 0x04 ATOMIC, 0x01 PRIVATE_WRITE. Như vậy `CH0B/CHTE/CHIE/ACLC/F0Md/F0Tg` có cờ WRITE, còn `F0Mx`/`F0Ac` là chỉ đọc kèm PRIVATE_WRITE. Mã `0x84` nghĩa là khóa không tồn tại (FACT, [Stats smc.swift L659](https://github.com/exelban/stats/blob/master/SMC/smc.swift)).
- Tên khóa (FACT, [Stats values.swift](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift)): L451–453 `Tp01/Tp05/Tp09` = “CPU performance core 1–3” cho `m2Gen`. L661–664 `PPBR` = Battery, `PDTR` = DC In, `PSTR` = System Total. Mỗi thế hệ chip dùng bảng khóa khác (M3/M4 có `Te05`…, M6 có bảng riêng) → phải giữ bảng theo chip.
- `ACLC=04` khi đang sạc khớp với giá trị “orange” trong [battery.sh L260–275](https://github.com/actuallymentor/battery/blob/main/battery.sh) (`03` green, `04` orange). FACT (LOCAL + nguồn).
- Trên máy này (13.2) `CH0B/CH0C` và `CHTE` **cùng tồn tại**, trong khi battery CLI gọi `CHTE` là khóa “Tahoe”. INFERENCE: khóa nào có mặt là do firmware quyết định. Vì vậy phải dò khóa, không suy từ số phiên bản macOS. battery v2 cũng làm như vậy ([release v2.0.0-beta.1](https://github.com/actuallymentor/battery/releases)).
- Không có `Ftst` trên M2 Pro 13.2. Stats ghi `Ftst` dành cho “M1–M4”. UNKNOWN: khóa này có xuất hiện sau khi cập nhật firmware lên 14/15/26 hay không.
- **UNKNOWN:** cùng script trên Intel (non-T2/T2) và trên AS chạy 14/15/26/27. INFERENCE: đọc SMC không cần root là cách smcFanControl, iSMC và Stats vẫn làm (chúng chỉ xin root để **ghi**: smcFanControl đặt setuid cho binary `smc`, [FanControl.m L899–926](https://github.com/hholtmann/smcFanControl/blob/master/Classes/FanControl.m)). Có một báo cáo đơn lẻ nói class `AppleSMC` “bị gỡ” trên 15.7.7 ([BatFi #144](https://github.com/rurza/BatFi/issues/144)). Báo cáo này trái với việc battery v2 và AlDente vẫn mở được SMC trên 15/26, nên xếp vào UNKNOWN. LOCAL: `AppleSMC` nằm dưới `RTBuddyEndpointService` (`ioreg -l -w0 | grep '"IOClass" = "AppleSMC"'`).

### 1.3 IORegistry pin: FACT (LOCAL), `ioreg -rn AppleSmartBattery -w0`
Không cần sudo. Có các trường AlDente hiển thị:
- `CurrentCapacity` (%, 98), `AppleRawCurrentCapacity` 6688 / `AppleRawMaxCapacity` 6855 mAh, `BatteryData.StateOfCharge` 97. Đây là “Hardware Battery Percentage”: hệ thống hiện 98 %, phần cứng báo 97 %.
- `Temperature` 3048 (30,5 °C), `VirtualTemperature`, `Voltage` 12648 mV, `Amperage` 975 mA, `IsCharging`, `ExternalConnected`, `FullyCharged`.
- `AdapterDetails` {Watts 45, AdapterVoltage 20000, Current 2250}, `ChargerData` {ChargingCurrent, ChargingVoltage, **NotChargingReason**, TimeChargingThermallyLimited}.
- `PowerTelemetryData` {SystemPowerIn 35847, SystemLoad 29658, AdapterEfficiencyLoss, SystemInputVoltage/Current…}, đủ để vẽ “Power Flow” mức cơ bản.
- `ChargingOverride`, `InflowOverride`, `KioskMode`, `CarrierMode`, `BatteryData.DailyMinSoc/DailyMaxSoc` (70/95), `LifetimeData.MaximumTemperature` 43.
- Khác: `pmset -g accps` cho Wattage/Current/Voltage/AdapterID (LOCAL). `pmset -g battlimit` **không có** trên 13.2 (“unhandled argument”, LOCAL). Theo [battery #480](https://github.com/actuallymentor/battery/pull/480), lệnh này có trên 27.
- `top -l 2 -s 1 -o power -stats pid,command,power -n 5` cho danh sách app tốn điện, không sudo (LOCAL).

---

## 2. AlDente

### 2.1 Gói và mức phổ biến
- FACT ([pricing](https://apphousekitchen.com/aldente-overview/pricing), [features](https://apphousekitchen.com/aldente-overview/features/)): **Free** gồm Charge Limiter, Discharge, Fast User Switching. **Pro** gồm mọi thứ còn lại: Automatic Discharge, Calibration, MagSafe LED, Disable Sleep until Charge Limit, Hardware Battery %, Heat Protection, Live Status Icons, Low Power Mode, tùy biến menu bar/popover, Power Flow, Sailing, Schedule, Shortcuts, Sleep Control, Stop Charging when App Closed/Sleeping, Top Up, Apps Using Significant Energy. Ngoài ra còn “Intel Mode” ([trang Intel](https://apphousekitchen.com/aldentes-behavior-on-intel-macbooks/)).
- FACT: Homebrew cask, 365 ngày: `aldente` 19.654 lượt cài, `battery` 7.316, `macs-fan-control` 13.185, `tg-pro` 1.637, `stats` 159.331 ([API cask](https://formulae.brew.sh/api/cask/aldente.json)). Sao GitHub (28/11): AlDente 9.261, battery 7.200, Stats 43.715, smcFanControl 2.520, bclm 2.195.
- Proxy mức quan tâm theo tính năng: số issue/PR có cụm từ trong repo AlDente (GitHub search API, 28/11). Con số này phản ánh cả mức quan tâm lẫn lỗi, **không phải** số người dùng: “charge limit” 526, “discharge” 338, “sleep” 247, “magsafe” 225, “calibration” 183, “sailing” 179, “heat protection” 94, “top up” 83, “schedule” 66, “hardware battery” 55, “low power” 39, “power flow” 27.
- Hỗ trợ: macOS 12–27 từ AlDente 1.38; macOS 11 tới 1.37.3 (FACT, [FAQ](https://apphousekitchen.com/faq)). Intel MacBook từ 2013 (cả non-T2 lẫn T2) và mọi AS (FACT, trang Intel).

### 2.2 Cơ chế sạc trên Apple Silicon theo firmware (cốt lõi của mọi tính năng sạc)
| Giai đoạn | Cơ chế | Bằng chứng |
|---|---|---|
| macOS 11 – 15.x, 26.0 – 26.6 | Helper root (SMJobBless) ghi `CH0B`=02 (dừng sạc) / 00 (sạc). battery CLI ghi cả `CH0B`+`CH0C`, hoặc `CHTE`=01000000/00000000 khi có. SIP bật vẫn chạy. | FACT: [AlDente Helper.swift (bản mã nguồn mở cũ) L92–103, L179 `SMJobBless`, L216 `BCLM`](https://github.com/davidwernhart/AlDente/blob/0abfeafbd2232d16116c0fe5a6fbd0acb6f9826b/AlDente/Helper.swift); [battery.sh L148–149, L345–367](https://github.com/actuallymentor/battery/blob/main/battery.sh); battery v1.3.1 “Support Tahoe SMC keys” |
| Discharge khi đang cắm | Cắt adapter: `CHIE`=08, hoặc `CH0J`=01, hoặc `CH0I`=01. Hoàn tác bằng 00. | FACT: [battery.sh L150–151, L278–301](https://github.com/actuallymentor/battery/blob/main/battery.sh) |
| bclm trên AS | Ghi `CHWA` (chỉ 80/100). Hỏng từ 15.0 do kernel thực thi entitlement. | FACT: [bclm README](https://github.com/zackelia/bclm). Báo cáo chính đã ghi |
| macOS 26.4+ | Có Charge Limit gốc 80–100 %. AlDente 1.39+ “uses the charge limit built into macOS… sets the macOS charge limit for you”. Dưới 80 % phải bật “Allow Charge Limits Below 80%”. | FACT: [FAQ](https://apphousekitchen.com/faq); [release 1.39](https://github.com/AppHouseKitchen/AlDente-Battery_Care_and_Monitoring/releases) |
| Firmware của 27, 26.7, 15.8 | `CHTE/CH0B/CH0C` báo “no data”. `bfD0/bfE0/bfF0` (và `CH0J` trên M4) trả `kIOReturnNotPrivileged` **kể cả root**. Theo một người đóng góp, chúng bị chặn bởi `com.apple.private.iokit.soc-limit`. Chỉ còn `CHIE`. | FACT (báo cáo của người đóng góp, có log): [battery #480](https://github.com/actuallymentor/battery/pull/480) (M1 Pro 27.0; M4 27.2; M2 Air 15.8); [Sapphire #203](https://github.com/cshariq/Sapphire/issues/203) (M5 27.0.1); [batterycharging](https://anarchy89.github.io/batterycharging) |
| 15.8 trên AS | SMC đã khóa, **và** `isMCLSupported=false` (không có Charge Limit gốc). | FACT (một báo cáo): comment trong #480 |
| `CHTE` trên firmware của 13.2 (LOCAL, M2 Pro, 30/11) | Dịch vụ của macopt ghi `CHTE`=01000000, còn `CH0B/CH0C/CHIE` giữ 00. Kết quả: sạc dừng ("Battery Is Not Charging"). Bộ sạc vẫn cấp điện: PDTR 7–26 W, `InstantAmperage` 0, dung lượng thật đứng yên 6370 mAh trong 66 giây. Như vậy `CHTE` chỉ chặn sạc, không cắt bộ sạc. Một ảnh chụp lúc khác cho thấy "nhận 0,0 W, pin −6,9 W". Số đó đến từ `PowerTelemetryData`/`Amperage`, là ảnh chụp cập nhật từng đợt và giá trị trung bình, nên đã đổi sang PDTR/PSTR và `InstantAmperage`. UNKNOWN: ảnh đó là số cũ hay là một lần xả ngắn thật. Gỡ dịch vụ: khóa về 0, `launchctl print` trả 113. Khoảng một phút sau `IsCharging` = Yes, dòng sạc +1,6 A, `NotChargingReason` từ 36028797018963968 (bit 55) về 0. INFERENCE: bit 55 là lý do "sạc bị chặn qua SMC". | FACT (LOCAL) |
| Rủi ro `CHIE` | Máy chạy pin dù đang cắm. Khi helper chết mà không trả `CHIE`=00 thì “only a reboot restored charging”. Cộng thêm Sailing, chu kỳ sạc tăng. | FACT: [Sapphire #203](https://github.com/cshariq/Sapphire/issues/203) |

### 2.3 Charge Limit gốc gọi từ bên ngoài (26.4+)
- FACT ([battery #480](https://github.com/actuallymentor/battery/pull/480)): JXA gọi `PowerUISmartChargeClient` → `setMCLLimit:` qua PowerUIAgent, “Works without sudo”. Firmware giữ giới hạn cả khi ngủ và qua reboot. Nếu đặt dưới mức pin hiện tại thì máy tự xả về mức đó, kể cả khi đang cắm (−1,5 tới −1,9 A). Giới hạn **dưới 80 % làm `setMCLLimit:` segfault**. Kiểm bằng `pmset -g battlimit` (`chargeSocLimitSoc`, `chargeSocLimitDrain`).
- FACT (comment của peter-nu, M4 27.2): đặt giới hạn **bằng** mức hiện tại thì pin đứng yên ở 0 mA (`PausedForMCL`), tức có thể “dừng sạc” mà không xả.
- FACT: dưới 80 % làm được bằng cách ghi `MCLFeatureState`/`mclLimitValue` vào domain `com.apple.smartcharging.topoffprotection` của root, rồi post `com.apple.smartcharging.defaultschanged`. Cách này cần root và không có tài liệu (Ampere, nêu trong #480 và Sapphire #203). batterycharging dùng cách này và cho rằng dải 1–100 đều được nhận.
- FACT (báo cáo trái chiều): trên M1 Max 27.x, giới hạn 80 % không giữ được, dù đặt bằng GUI hay JXA. Lỗi này ảnh hưởng cả AlDente; xóa `/private/var/root/Library/Preferences/com.apple.powerd.batterygauging.plist` sửa được cho một số người (#480, comment jankais3r).
- FACT ([AlDente blog](https://apphousekitchen.com/macbook-charges-to-100-despite-charge-limit)): từ 26.6 và 27, macOS chủ động sạc lên 100 % để hiệu chuẩn. AlDente không chặn được việc này.
- FACT (LOCAL 13.2): class `PowerUISmartChargeClient` có, nhưng không có các selector `isMCLSupported`/`setMCLLimit:`/`setMCLLimitError:`. Đúng như dự kiến vì tính năng chỉ có từ 26.4.
- INFERENCE: đây là cách duy nhất còn sạch để đặt giới hạn trên AS 26.4+/27 mà không ghi SMC. Nhưng đó là API riêng, có thể đổi ở bất kỳ bản cập nhật nào.

### 2.4 Từng tính năng AlDente
| Tính năng | Làm gì (FACT, trang features) | macOS / chip | Cơ chế | macopt |
|---|---|---|---|---|
| Charge Limiter (Free) | Dừng sạc ở mức đặt, chạy bằng adapter | AS 12–27; Intel 2013+ | AS: `CH0B/CHTE` (≤ 26.6) hoặc MCL gốc (26.4+). Intel: `BCLM`, lưu trong phần cứng nên giữ cả khi ngủ hoặc tắt máy ([trang Intel](https://apphousekitchen.com/aldentes-behavior-on-intel-macbooks/)) | AS 26.4+: **A** (mở Settings, đã chốt) hoặc A* qua JXA PowerUI (API riêng, ≥ 80). AS < 26.4 / 15.8: **B+C** (cần vòng lặp giữ trạng thái vì AS không nhớ khi app thoát). Intel: **B** (ghi `BCLM` một lần là đủ, phần cứng giữ). Xung đột trực tiếp với Charge Limit / Optimized Charging gốc |
| Discharge (Free) / Automatic Discharge | Giả lập rút sạc để xả về mức đặt | AS, Intel | `CHIE`/`CH0J`/`CH0I`. Trên 26.4+ MCL gốc tự xả | **D** cho `CHIE` (§2.2). Trên 26.4+ thì MCL gốc tự xả, không cần thêm |
| Sailing Mode | Dải trễ (ví dụ 75–80) chống sạc nhỏ giọt | như trên | logic trong app + khóa sạc | **C** + B. Trên firmware mới, MCL gốc tự quyết hysteresis (#480: “ranges are held at their upper bound”) |
| Heat Protection | Dừng sạc khi pin > ngưỡng (mặc định gợi ý 35 °C), trễ 5 phút | như trên | đọc `Temperature` + khóa sạc | **C** + B. Đọc nhiệt độ pin là A |
| Calibration Mode | 100 % → xả 10 % khi đang cắm → 100 % → về giới hạn | như trên; tùy chọn “After macOS Calibration” chỉ có trên AS 26.4+ | sạc/xả theo trình tự | **C** + B/D. macopt chỉ nên in hướng dẫn thủ công (**A**) |
| Top Up | Sạc 100 % một lần rồi tự trả giới hạn khi rút | như trên | đổi giới hạn | 26.4+: tương đương “Charge to Full Now” gốc (theo [Mole](https://mole.fit/blog/aldente-vs-macos-charge-limit)), macopt chỉ đường (**A**) |
| Stop Charging when Sleeping / when App Closed | Dừng sạc ngay trước khi ngủ; giữ giới hạn khi app thoát (chỉ AS) | AS | cần tiến trình nghe sự kiện ngủ | **C**. Trên 26.4+ firmware giữ MCL cả khi ngủ (#480) |
| Disable Sleep until Charge Limit / Sleep Control | Giữ máy thức tới khi đạt giới hạn, hoặc theo thời gian; tự cho ngủ lại khi pin còn X % | AS (Intel không cần) | assertion chống ngủ | Phần “giữ thức N phút” đã có (`caffeinate`, menu nhóm 2). Phần “tới khi đạt X %” là **C** |
| Discharge ở clamshell | AlDente tắt ngủ để Discharge chạy | AS | như trên | **D** (gắn với CHIE) |
| Control MagSafe LED | Xanh khi đạt giới hạn, cam khi sạc/xả, tắt khi ngủ | MagSafe 3 (MBP 14/16 2021+, Air M2+) và MagSafe 2 Intel 2013–2017 | `ACLC` (00 tự động?, 01 tắt, 03 xanh, 04 cam). battery: “Value 00 is a guess” | Đọc trạng thái: **A** (JXA, LOCAL). Ghi: **B**. Chưa ai thử ghi `ACLC` trên 27 (#480) |
| Hardware Battery % | Hiện % của BMS cạnh % macOS | mọi MacBook AlDente hỗ trợ | `AppleRawCurrentCapacity/AppleRawMaxCapacity` hoặc `BatteryData.StateOfCharge` (INFERENCE về nguồn chính xác) | **A** (LOCAL) |
| Power Flow | Sơ đồ adapter → máy / pin. Trên 26+ có thêm SoC/Display/USB | 12–27; phần chi tiết chỉ 26+ | INFERENCE: `PowerTelemetryData`, `AdapterDetails`, `Amperage×Voltage`, khóa `P*`. Nguồn số SoC/Display/USB trên 26: UNKNOWN | Chụp nhanh: **A** (LOCAL). Cập nhật liên tục trong TUI: A khi TUI đang mở |
| Apps Using Significant Energy | Danh sách app tốn điện, có nút Quit | 12–27 | UNKNOWN (INFERENCE: dữ liệu “energy impact”) | **A** qua `top -o power` (LOCAL) |
| Low Power Mode theo nguồn điện | Luôn/khi chạy pin/khi cắm sạc; Energy Mode cho máy có High Power | 12+ | INFERENCE: `pmset -b/-c lowpowermode` | Đã có trong menu (Chế độ năng lượng). `pmset` giữ riêng theo nguồn nên không cần app chạy nền (INFERENCE) |
| Schedule | 7 hành động theo lịch; không chạy khi máy ngủ | Pro | trong app | **C** (launchd agent `StartCalendarInterval`). Phụ thuộc các hành động ghi SMC → D |
| Shortcuts | Get/Set limit, Get Temperature, Set MagSafe LED… | Pro | App Intents | Không áp dụng. macopt có thể gọi `shortcuts run` (đã ghi ở báo cáo chính) |
| Menu bar / popover / Live Status Icons / Fast User Switching | giao diện | — | app menu bar | **D** (ngoài phạm vi TUI) |
| MagSafe 3 cable firmware, “Last Full Charge” (1.40) | thông tin | AS | UNKNOWN | UNKNOWN (chưa dò khóa ioreg) |

Xung đột với Optimized Charging / Charge Limit gốc: FACT. AlDente trước đây khuyên tắt Optimized Battery Charging và đặt Charge Limit gốc về 100 % ([review MBM](https://macbookbatterymonitor.com/blog/aldente-review)). Từ 1.39, AlDente tự đặt giới hạn gốc ([FAQ](https://apphousekitchen.com/faq)). INFERENCE: mọi cách ghi SMC song song với MCL gốc đều dẫn tới hai bộ điều khiển giành nhau. #480 cũng ghi lại rằng `CHIE` bị firmware bỏ qua khi MCL đang hoạt động.

---

## 3. TG Pro

### 3.1 Tổng quan
- FACT ([User Guide](https://www.tunabellysoftware.com/support/tgpro_tutorial)): “supports macOS 10.14 Mojave through macOS 27… M1 through M6”, bản 2.105 (08/11/2026). Mọi tính năng có trong bản dùng thử, trừ hardware diagnostics. Trang [FAQ](https://www.tunabellysoftware.com/support/faq) vẫn ghi “10.13 … 26 Tahoe”, tức hai trang không thống nhất. Hỗ trợ M4 (2.97), M5 (2.100–2.103), M6 và PROLED (2.105) theo [blog](https://www.tunabellysoftware.com/blog).
- Helper: FACT (FAQ) là `/Library/PrivilegedHelperTools/com.tunabellysoftware.TGFanHelper` + `/Library/LaunchDaemons/com.tunabellysoftware.TGFanHelper.plist`, notarized, nói chuyện qua XPC. Không cài helper thì chỉ giám sát được. Khi thoát hoặc gỡ app, “all fan settings are immediately reset to their macOS default values”.
- Mức phổ biến: không có số liệu công khai theo tính năng. Guide viết “Highest CPU… probably the most commonly used option”, và việc override trên MBP 16" Intel là “popular”. Các bài so sánh ([Mole](https://mole.fit/blog/mac-fan-control-apps)) xếp TG Pro là app đọc được nhiều cảm biến nhất. Lượt cài qua Homebrew thấp (1.637/năm) vì app bán qua website. INFERENCE: phần lớn người dùng mua TG Pro vì nhiệt độ + quạt + Auto Boost.

### 3.2 Cơ chế quạt theo chip
| Chip | Cơ chế | Bằng chứng |
|---|---|---|
| Intel non-T2 | Mặc định chỉ **nâng** quạt: ghi `F%dMn` (min speed), hệ thống vẫn tự tăng được. Có tùy chọn override: `F%dMd`=01 + `F%dTg`. Cần root (smcFanControl đặt setuid binary `smc`). | FACT: [smcFanControl FanControl.m L559–580](https://github.com/hholtmann/smcFanControl/blob/master/Classes/FanControl.m); TG Pro Guide (“Classic Macs: System, Manual, Auto Boost”) |
| Intel T2 và AS | Chế độ mặc định là “Max” / “Auto Max” vì muốn điều khiển là phải **chiếm hoàn toàn**, hệ thống không tự tăng được nữa. “Use Manual instead of Max” và “Use Auto Boost instead of Auto Max” mở khóa thanh trượt 0–100 %. | FACT: TG Pro Guide “Changes for T2 / Apple Silicon Macs” |
| AS M1/M2 | Root ghi `F0Md`=1 rồi `F0Tg` (float RPM) | FACT: [MacFanControl](https://github.com/raminsharifi/MacFanControl) (“On M1 Macs, writing F0Md = 1 as root just works”) |
| AS M3/M4 | `thermalmonitord` giữ quạt ở mode 3. Firmware trả `0x82`. Phải ghi `Ftst`=1, chờ khoảng 3 giây, rồi thử lại `F0Md`. Bật `Ftst` nghĩa là tắt quản lý nhiệt của Mac. | FACT: [Stats smc.swift L559–600](https://github.com/exelban/stats/blob/master/SMC/smc.swift); [Stats #2928](https://github.com/exelban/stats/issues/2928); [macos-smc-fan](https://github.com/agoodkind/macos-smc-fan); [GlassFan](https://github.com/s1mptom/GlassFan) (“raised it is the Mac's own thermal management switched off”) |
| AS M5+ | Không có `Ftst`. Ghi thẳng `F0Md`/`F0md` (một số máy dùng tên chữ thường) | FACT: Stats smc.swift L368–376, L560–616 |
| Quạt tắt bởi phần cứng | M3: “fan control may not always be available”. M4: không điều khiển được khi phần cứng tắt quạt; TG Pro 2.97 nói đã khắc phục | FACT: TG Pro FAQ; [release notes](https://www.tunabellysoftware.com/tgpro/releasenotes) |

### 3.3 Từng tính năng TG Pro
| Tính năng | Làm gì (FACT, Guide) | Chip | Cơ chế | macopt |
|---|---|---|---|---|
| Nhiệt độ và cảm biến | CPU (từng nhân trên AS), GPU, pin, logic board, ổ (S.M.A.R.T.), vỏ, Wi-Fi, TB… Lưu nhiệt độ tối đa | mọi chip | SMC `T*` (+ HID trên AS theo [iSMC](https://github.com/dkorunic/iSMC)) | **A** qua JXA (LOCAL M2 Pro). Phải giữ bảng khóa theo thế hệ chip (Stats values.swift). Nhiệt độ ổ: đã có SMART helper |
| Tốc độ quạt (đọc) | RPM, min, max, màu theo % | mọi máy có quạt | `FNum`, `F%dAc/Mn/Mx` | **A** (LOCAL) |
| Fan mode System / Max / Manual | Đặt RPM tay | mọi chip có quạt | §3.2 | **B** (root). Trên T2/AS là chiếm hoàn toàn quạt, trên M3/M4 phải bật `Ftst` → **D** cho TUI chạy rồi thoát (không có ai trả quyền khi bị kill) |
| Auto Boost rules | Quy tắc “All Fans → X % khi Highest CPU / Average CPU / Any Sensor / sensor cụ thể > Y °C”, hoặc “Always”. Tách bộ quy tắc Power Adapter và Battery. Nhiều quy tắc thì lấy mức cao nhất. Công thức `MIN + (MAX−MIN)×%` | như trên | vòng lặp trong helper/app | **C** + B → **D** |
| Auto Boost gradual time | Số giây để chuyển dần giữa các mức | như trên | vòng lặp | **C** |
| Disable fan control when Mac is sleeping | Trả quạt cho hệ thống khi ngủ. Guide: “may only work on older Macs since the newer ones always turn off the fans shortly after sleeping” | chủ yếu Intel cũ | nghe sự kiện ngủ | **C**. Vô nghĩa nếu không có điều khiển quạt |
| Completely Override System (Manual instead of Max, Auto Boost instead of Auto Max) | Cho phép **hạ** quạt dưới đường cong của hệ thống, theo từng quạt. Guide: “can cause the Mac to overheat… use at your own risk” | mọi chip | `F%dMd`=1 + `F%dTg` (+ `Ftst`) | **D** (vô hiệu hóa an toàn nhiệt) |
| CPU Throttle Fix (Intel only) | Khi đang override, nếu CPU speed limit < ngưỡng (70–90 %) thì tự tăng quạt để tránh `kernel_task` chiếm CPU. Beta | Intel (non-T2 và T2) | đọc thermal level/CPU speed limit + ghi quạt | Phần đọc `CPU_Speed_Limit` đã có (`pmset -g therm`, báo cáo chính). Phần sửa: **D** |
| Fan helper app | Daemon root qua launchd/XPC | mọi chip | SMJobBless/SMAppService | **D** cho macopt (sudo theo phiên, không có helper thường trực) |
| Menu bar | nhiệt độ/quạt trên thanh menu | — | app | **D** |
| Notifications / Email | Báo khi Any Sensor / Highest CPU > ngưỡng, khi Auto Boost bật tắt, khi lần tắt máy trước không bình thường, khi pin cần bảo dưỡng. Có email SMTP | — | app chạy nền | Một lần (khi đang chạy TUI): **A** (`osascript display notification`). Liên tục: **C** (launchd agent). Email: **D** (phải lưu mật khẩu SMTP) |
| Logging CSV | Ghi một dòng mỗi lần cập nhật, chọn cột, xoay file theo ngày | — | app | Khi TUI mở: **A**. Nền: **C** (launchd `StartInterval` gọi script đọc) |
| Battery health | Condition, lỗi, cycle count | laptop | IORegistry / `system_profiler` | **A**, đã có trong báo cáo chính |
| Diagnostics | Last shutdown cause; quạt và cảm biến bị phần cứng đánh dấu hỏng (“special sensor”); pin | mọi chip | UNKNOWN cho khóa quạt hỏng (`FS! ` không có trên M2 Pro, LOCAL) | Shutdown cause: **A** nhưng chậm. `/usr/bin/log show --predicate 'eventMessage CONTAINS "Previous shutdown cause"' --last 7d` chạy 91 giây và không ra kết quả trên M2 Pro (LOCAL; trong 7 ngày không có lần khởi động nào). Trên AS: UNKNOWN. Quạt hỏng: UNKNOWN |

---

## 4. Rủi ro an toàn

- Ghi khóa sạc trên firmware mới: chỉ còn `CHIE` (cắt adapter). Đã có ca adapter bị cắt cho tới khi reboot và chu kỳ pin tăng (Sapphire #203). Một TUI chạy rồi thoát không thể bảo đảm tự hoàn tác khi bị SIGKILL hoặc mất điện, giống điểm yếu `disablesleep` mà báo cáo chính đã ghi. → **cao**.
- Ghi `Ftst`/`F0Md`: tắt vòng điều khiển nhiệt của macOS. TG Pro tự ghi “use at your own risk”. ThermalForge nói rõ override “removes macOS thermal safety entirely” ([ThermalForge](https://github.com/ProducerGuy/ThermalForge)). → **cao**.
- Đọc SMC qua JXA: dùng IOKit công khai, không ghi gì. Hai rủi ro: (1) đọc sai khóa thì hiện sai số; (2) tốn CPU nếu đọc quá dày. → **thấp**.
- JXA `PowerUISmartChargeClient`: API riêng, segfault khi < 80 (#480), có báo cáo không giữ được giới hạn trên 27. Lệnh “stop” sẽ xóa cả giới hạn người dùng tự đặt (#480). → **trung bình**. Không động tới phần cứng ở mức thấp, firmware vẫn kiểm soát.

---

## 5. Có thể thay daemon bằng launchd agent chạy bash hoặc C không?

- FACT: battery CLI v1 chính là mô hình này. Script bash chạy `maintain_synchronous` trong vòng lặp, được khởi động bằng `~/Library/LaunchAgents/battery.plist` ([battery.sh L27, L881, L1103](https://github.com/actuallymentor/battery/blob/main/battery.sh)). Lệnh ghi SMC được cho phép không cần mật khẩu qua `/etc/sudoers.d/battery` với `Cmnd_Alias` từng giá trị (L139–162). Binary `smc` cài dựng sẵn vào `/usr/local/bin` với owner root.
- INFERENCE: về kỹ thuật, macopt làm được (C helper + LaunchAgent + sudoers hẹp). Nhưng cách này đi ngược ba nguyên tắc: không có tiến trình thường trực, sudo một lần mỗi phiên, không ghi SMC. Nó cũng mất tác dụng trên chính firmware mới (§2.2). Chính battery cũng đã bỏ mô hình này ở v2 (SMAppService + helper notarized).

---

## 6. Đối chiếu với các quyết định đã có

1. **“Không ghi SMC trên bất kỳ chip nào”** (báo cáo chính, mục Sức khỏe pin): bằng chứng mới **ủng hộ**. Cần sửa lý do cho chính xác hơn:
   - bclm trên AS ghi `CHWA`, không phải `BCLM`. Khóa `BCLM` không tồn tại trên M2 Pro (LOCAL).
   - Các khóa `CH0B`/`CHTE` vẫn ghi được bằng root, SIP bật, cho tới 15.7 và 26.6 (AlDente, battery). Chúng mới mất trên firmware 26.7, 15.8 và 27.
   - Trên Intel, `BCLM` vẫn là cách AlDente dùng. Đây là chỗ duy nhất còn có lý do để cân nhắc ghi SMC, vì phần cứng tự giữ giới hạn, không cần daemon. Ghi một lần, sudo, có hoàn tác `BCLM=100`. Tác giả cần quyết định có mở ngoại lệ cho Intel hay không.
2. **Giám sát / câu hỏi mở 13** (“không có nguồn nhiệt độ CPU hay quạt bằng bash không sudo”): **mâu thuẫn** với FACT (LOCAL) ở §1. JXA đọc được `Tp01…`, `F0Ac`, `F0Mn/Mx` không cần sudo trên M2 Pro 13.2. Đây là đọc, nên không vi phạm “không ghi SMC”. Nếu tác giả chấp nhận, mục Nhiệt trong nhóm 7 có thể bỏ yêu cầu `sudo powermetrics` cho nhiệt độ CPU và quạt.
3. **Charge Limit 26.4+ chỉ mở Settings/Shortcuts**: có thêm lựa chọn JXA `PowerUISmartChargeClient`. Không cần sudo, không ghi SMC, nhưng là API riêng. Tác giả quyết định có thêm dạng “thử nghiệm” hay không.

---

## 7. Đề xuất cho macopt (để tác giả chọn)

| Ưu tiên | Mục | Khả thi | Ghi chú |
|---|---|---|---|
| 1 | Nhiệt độ CPU (theo nhân) + tốc độ quạt, chỉ đọc | A (JXA SMC) | Cần bảng khóa theo chip. Phải kiểm trên Intel và AS 14/15/26/27 trước khi dùng. Máy không quạt (Air) chỉ hiện nhiệt độ |
| 2 | “Dòng điện” chụp nhanh: adapter W, tải hệ thống, pin đang nạp/xả bao nhiêu W, `NotChargingReason` | A (ioreg + JXA `PSTR/PDTR/PPBR`) | Có ích khi “cắm sạc mà pin vẫn tụt” (sạc yếu, màn hình qua USB-C) |
| 3 | % pin phần cứng, nhiệt độ pin, Daily Min/Max SoC, trạng thái MagSafe LED | A | Ghép vào màn hình pin đã chốt |
| 4 | Trạng thái Charge Limit (26.4+: `pmset -g battlimit`), Optimized Charging | A | Chỉ đọc. Mở Settings như đã chốt |
| 5 | App tốn điện | A (`top -o power`) | Có thể ghép vào N1 “Vì sao máy hao pin” |
| 6 | Hướng dẫn hiệu chuẩn pin thủ công | A (in hướng dẫn) | Nhắc rằng 26.6+/27 tự hiệu chuẩn |
| tùy | Đặt Charge Limit qua JXA PowerUI (26.4+, ≥ 80) | A* | API riêng, gắn nhãn thử nghiệm |
| tùy | Ghi `BCLM` trên Intel | B | Ngoại lệ cho quyết định “không ghi SMC” |
| không | Điều khiển quạt, Auto Boost, override, CPU Throttle Fix, Discharge `CHIE`, Sailing/Heat Protection/Calibration tự động, Schedule, menu bar, email | B/C/D | Lý do ở §2.4, §3.3, §4 |

---

## 8. UNKNOWN cần kiểm trên máy thật
- Script JXA đọc SMC trên Intel non-T2 và T2 (10.15–26) và AS 14/15/26/27. Có khóa nào cần root khi **đọc** trên bản mới không (#480 cho thấy `bfD0…` bị chặn kể cả root, nhưng đó là khóa sạc)?
- Khóa nhiệt độ cho từng thế hệ M1–M6 và Intel (lấy theo Stats/iSMC). Có cần thêm đường HID (iSMC dùng HID cho nhiệt độ trên AS) không?
- `pmset -g battlimit` có từ 26.4 hay chỉ từ 27? Định dạng output?
- Nguồn số liệu Power Flow SoC/Display/USB trên 26. Nguồn “Last Full Charge” và firmware cáp MagSafe 3.
- `ACLC`=00 có thật là “tự động” không (battery ghi “a guess”)?
- Lý do tắt máy lần trước trên AS (chuỗi log và tốc độ `log show`). Khóa “quạt hỏng” mà TG Pro đọc.
- AlDente làm gì trên AS 15.8, khi SMC đã khóa mà không có MCL gốc?
