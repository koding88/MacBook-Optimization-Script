# Xác minh trực tuyến: power / battery / boot / Intel (cho macopt)

Ngày xác minh: 2026-11-28. Phạm vi macOS: 10.15 Catalina (chỉ Intel) → 27 (chỉ Apple Silicon).

Cách đọc:
- **FACT**: đã kiểm chứng trực tiếp, có nguồn (URL, mã nguồn Apple OSS, hoặc lệnh chỉ đọc trên máy local).
- **INFERENCE**: suy luận từ FACT, chưa được kiểm chứng trực tiếp.
- **UNKNOWN**: chưa đủ bằng chứng. Có ghi kèm phép thử để giải quyết.

Máy local duy nhất: MacBook Pro 16" M2 Pro (`Mac14,10`), 32 GB, macOS 13.2 (22D49). Chỉ chạy lệnh chỉ đọc.

Mã nguồn Apple OSS đã đọc (clone shallow vào thư mục tạm):
- `apple-oss-distributions/PowerManagement`: tag `PowerManagement-1846.0.25.0.1` (commit 2025-10-16, tức thế hệ macOS 26.0) và `PowerManagement-1846.120.8.0.1` (2026-06-15). Thêm `956.140.3` (xuất bản 2020-07-29, tức Catalina 10.15.6), `1132.x` (Big Sur), `1303.x` (Monterey), `1740.x`, `1754.x`.
- `apple-oss-distributions/IOKitUser`: `IOKitUser-100231.100.18.0.1` (2026-04-17) và `IOKitUser-1726.140.1` (2020-07-29, Catalina 10.15.6).
- `apple-oss-distributions/xnu`: `xnu-12377.1.9` (2025-10-16), `xnu-6153.141.1` (Catalina), `xnu-7195.141.2` (Big Sur), `xnu-8019.80.24` (Monterey), `xnu-8792`, `xnu-10002`, `xnu-11215`.

Lưu ý: bản OSS của `pmset.m` **đã bị Apple cắt bỏ** nhánh parse đối số `lowpowermode`/`powermode`, chỉ còn code hiển thị và hàm kiểm tra giá trị. Vì vậy phần "ghi" được kiểm chứng bằng cách disassemble `/usr/bin/pmset` trên máy local 13.2.

---

## 1. `powermode` và `lowpowermode`

### Kết luận ngắn
- `pmset -g` / `pmset -g custom` hiện **`powermode`** (3 trạng thái 0/1/2) khi Mac hỗ trợ **High Power Mode trên nguồn điện đang cấp**. Nếu không, nó hiện **`lowpowermode`** (0/1).
- Nghĩa giá trị: `0` = Automatic, `1` = Low Power, `2` = High Power.
- Trên 13.2, `lowpowermode` và `powermode` là alias khi ghi: cùng một hàm xử lý. Trên 26/27 thì UNKNOWN.

### FACT
- Code hiển thị trong `pmset/pmset.m` (PowerManagement-1846.x, cũng giống hệt ở 1740/1754):
  ```c
  } else if (strcmp(ps, kIOPMHighPowerModeKey) == 0) {
      // While displaying settings we either show a tri-state "powermode [0,1,2]" where 0 is OFF,
      // 1 is LPM, 2 is HPM. OR if HPM isn't supported, we show "lowpowermode [0,1]"
      continue;
  } else if (strcmp(ps, kIOPMLowPowerModeKey) == 0) {
      if (IOPMFeatureIsAvailable(CFSTR(kIOPMHighPowerModeKey), activeps))
          printf(" %-20s ", ARG_CUSTOMPOWERMODE);   // "powermode"
      else
          printf(" %-20s ", ARG_LOWPOWERMODE);      // "lowpowermode"
  ```
  Biến `activeps` lấy từ `IOPSGetProvidingPowerSourceType()`, tức **nguồn đang cấp điện lúc chạy lệnh**, không phải theo section Battery/AC đang in. Nguồn: https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.m
- Hàm ghi `checkAndSetPowerModeIntValue()` (cùng file):
  - Chỉ nhận 0..2, sai thì in `Unsupported mode %ld`.
  - Giá trị 1 cần feature `LowPowerMode`, giá trị 2 cần `HighPowerMode` trên nguồn tương ứng. Nếu thiếu, in `"%s not supported on %s"`, ví dụ `HighPowerMode not supported on AC Power`.
  - Với `-a`, hàm kiểm tra cả hai nguồn trước rồi mới ghi.
- Disassembly `/usr/bin/pmset` trên máy local (macOS 13.2, arm64e) bằng `otool -tV`:
  - So khớp `"lowpowermode"` xong thì nhảy thẳng tới cùng địa chỉ mà `"powermode"` rơi xuống (`0x10000b3b8`).
  - Tại đó code gọi `strtol`, kiểm tra `< 3`, rồi `IOPMFeatureIsAvailable`.
  - Nghĩa là trên 13.2, **hai từ khoá dùng chung một handler và đều nhận 0/1/2**.
- `pmset -g custom` trên máy local (M2 Pro, không có HPM, 13.2) in `lowpowermode 0` ở cả Battery và AC. `pmset -g cap` liệt kê `lowpowermode`.
- `pmset -g cap` in `all_features[].displayAs` cho mỗi feature có sẵn trên nguồn đang cấp. Bảng có cả `{kIOPMHighPowerModeKey, "highpowermode"}`, nên Mac có HPM sẽ in thêm dòng `highpowermode` (theo mã nguồn 1846.x, hàm `show_supported_pm_features`).
- Output thật:
  - MacBook Pro M4 Pro, macOS 26.7.1 (25G241): Battery `powermode 0`, AC `powermode 2`. Nguồn: https://github.com/krishhgg/Insomnia/issues/69
  - Mac có HPM (model và bản macOS không ghi), Ask Different, 02/2025: `pmset -g` → `powermode 2`. Nguồn: https://apple.stackexchange.com/questions/478428 (đọc qua API `api.stackexchange.com`)
- Gist `mac_sustain_boost.sh` (MacBook Pro Mac17,7, M5 Max, macOS 26.6.2) dùng `sudo pmset -a powermode 2/0` và ghi chú "0 = Automatic, 1 = Low Power, 2 = High Power". Nguồn: https://gist.github.com/jmozgawa/7acfe630799d1ac4f967f0031a73ca04
- App PowerMode (sakesalverda) mã hoá cùng ngữ nghĩa:
  - Nhánh `lowpowermode`: 0 = automatic, 1 = low, không có high.
  - Nhánh `powermode`: 0 = automatic, 1 = low, 2 = high.
  - Helper chỉ whitelist `["powermode","lowpowermode"]` và `["0","1","2"]`.
  - Nguồn: https://github.com/sakesalverda/PowerMode/blob/main/Shared/State/Types%2Bterminal.swift và `Helper/Helper+Tool.swift`
- Repo `danielalanbates/battery-saver` (nay redirect sang `lowpowerautomator`) đổi từ `powermode` sang `lowpowermode` vì máy của họ hiện `lowpowermode`. Model không ghi. Đây là ví dụ ngược chiều với Insomnia #69: mỗi tool chỉ đúng trên một loại máy. Nguồn: https://github.com/danielalanbates/battery-saver/blob/main/FIXES_APPLIED.md
- Galvani (menu bar app) chỉ dùng `pmset -a|-b|-c lowpowermode 0/1` và parse `lowpowermode` từ `pmset -g`. Nguồn: https://github.com/TheDen/galvani/blob/main/main.go
- Danh sách máy có High Power Mode theo Apple (trang xuất bản 2026-11-05): Mac Studio 2026, Mac mini 2024+ chip Pro, MacBook Pro 2024+ chip Pro/Max, MacBook Pro 2021–2023 chip Max. Low Power Mode trên desktop cần macOS 15.1+ (một số model cần 15.3). Nguồn: https://support.apple.com/en-us/101613
- Máy Mac với Apple Silicon mà không có HPM (ví dụ M2 Pro local) chỉ có `lowpowermode`.

### INFERENCE
- Vì nhãn phụ thuộc nguồn đang cấp, nếu một Mac chỉ có HPM trên AC (chưa thấy bằng chứng cụ thể) thì có thể nhãn đổi giữa `powermode` và `lowpowermode` khi rút hoặc cắm sạc. Parser nên chấp nhận cả hai ở mọi section.
- Nguồn codersera.com ghi `sudo pmset -a powermode 1  # High performance mode`. Điều này **sai**, mâu thuẫn với mã nguồn Apple ở trên.

### UNKNOWN
- Trên macOS 26/27, `pmset -b lowpowermode 1` có còn được nhận trên máy hiện `powermode` không. Hàm parse bị cắt khỏi OSS, và Insomnia #69 cũng ghi rõ chưa thử ghi.
  - Phép thử: trên Mac có HPM chạy 26/27, chạy `strings /usr/bin/pmset | grep powermode` rồi `otool -tV /usr/bin/pmset | grep -n 'literal pool for: "lowpowermode"'` và xem nhánh nhảy (chỉ đọc). Hoặc chạy `sudo pmset -b lowpowermode 1; pmset -g custom` rồi khôi phục.
- Exit code của `pmset` khi in `... not supported on ...` (code parse bị cắt).

### Catalina 10.15
- FACT: `pmset.c` của Catalina (PowerManagement-956.140.3) **không có chuỗi `lowpowermode`** (0 match). Bảng default của IOKitUser-1726.140.1 cũng không có `kIOPMLowPowerModeKey`.
- FACT: Low Power Mode trên Mac được Apple giới thiệu từ macOS Monterey 12 (Apple 101613 mô tả đường dẫn "macOS Monterey or earlier", OS X Daily 03/2022 có lệnh `pmset -a lowpowermode`).
- FACT: Big Sur (IOKitUser-1845.120.6) cũng không có key LowPowerMode trong bảng default.
- Kết luận: trên 10.15 và 11, không có Low Power Mode.

### Ảnh hưởng tới code macopt
- **Đọc**: tìm dòng có key `powermode` **hoặc** `lowpowermode` trong mỗi section `Battery Power:` / `AC Power:` của `pmset -g custom`.
  ```bash
  pmset -g custom | awk '/^Battery Power:/{s="b"} /^AC Power:/{s="c"} $1=="powermode"||$1=="lowpowermode"{print s, $1, $2}'
  ```
  Map: `lowpowermode` 0 → Auto, 1 → Low. `powermode` 0 → Auto, 1 → Low, 2 → High. Giá trị khác coi là unknown.
- **Ghi**: dùng đúng tên key mà máy đang hiển thị (an toàn nhất trên 26/27). Ví dụ `sudo pmset -b powermode 1` nếu thấy `powermode`, còn không thì `sudo pmset -b lowpowermode 1`. Ghi xong phải đọc lại `pmset -g custom` để xác nhận, vì exit code chưa rõ.
- **Chỉ mở lựa chọn High Power** khi `pmset -g cap` có dòng `highpowermode`, hoặc khi `pmset -g custom` hiện `powermode`.
- Gate tính năng: không có `lowpowermode`/`powermode` trong `pmset -g cap` thì ẩn tính năng. Cách này đúng cho cả 10.15 và 11.

---

## 2. `pmset restoredefaults`

### Kết luận ngắn
`restoredefaults` xoá **toàn bộ** tuỳ chỉnh pmset về mặc định, bao gồm `LowPowerMode` và `HighPowerMode` (powermode về 0). Có hiệu lực ngay, không cần reboot.

### FACT
- `pmset restoredefaults` gọi `IOPMRevertPMPreferences(NULL)`. Kết quả in `Restored Default settings.`, hoặc `You're not privileged.` nếu không phải root. Nguồn: `pmset/pmset.m` (1846.x).
- `IOPMRevertPMPreferences(NULL)`: nếu đang dùng default thì trả success. Nếu không, gọi `IOPMSetPMPreferences(NULL)`, tức revert tất cả key. Nguồn: `IOKitUser/pwr_mgt.subproj/IOPMEnergyPrefs.c` (IOKitUser-100231.100.18.0.1).
- Bảng `defaultSettings[]` (cùng file) có `{kIOPMLowPowerModeKey, 0,0,0}` và `{kIOPMHighPowerModeKey, 0,0,0}` (HPM nằm dưới `#if !RC_HIDE_J316`).
- Output thật (Ask Different, 02/2025, Mac có HPM): trước `powermode 2`, `displaysleep 0`. Sau `pmset restoredefaults` thì ngay lập tức `powermode 0`, `displaysleep 10`, `womp 1`. Riêng dòng `SleepDisabled 0` (system-wide) vẫn còn. Nguồn: https://apple.stackexchange.com/questions/478428

### INFERENCE
- Không cần reboot: output thay đổi ngay ở lần `pmset -g` kế tiếp. Không có code nào trong đường gọi yêu cầu khởi động lại.
- `restoredefaults` không xoá cài đặt system-wide `disablesleep` (`SleepDisabled`). Điều này đúng theo output trên.
- Mặc định `hibernatemode` thực tế (3 cho laptop) đến từ platform override (`SystemPowerProfileOverrideDict`), không phải từ con số 0 trong bảng. Output Ask Different sau restore vẫn `hibernatemode 3`.

### UNKNOWN
- Hành vi trên 27 chưa có output thật. Code IOKitUser 2026 vẫn giữ logic này.

### Catalina 10.15
- FACT: IOKitUser-1726.140.1 có cùng cơ chế bảng `defaultSettings[]`, nhưng không có key LowPowerMode hoặc HighPowerMode. `restoredefaults` trên 10.15 reset các key như `sms`, `gpuswitch`, `halfdim`, `lessbright`, `proximitywake`, ...

### Ảnh hưởng tới code macopt
- "Reset power settings" thì dùng `sudo pmset restoredefaults` rồi đọc lại `pmset -g custom`. Không yêu cầu reboot.
- Cảnh báo người dùng rằng lệnh reset **mọi** thứ (sleep timers, Energy Mode, hibernatemode, ...), không chỉ thứ macopt đã đổi. Nếu muốn hoàn tác có chọn lọc, lưu snapshot `pmset -g custom` trước khi đổi rồi ghi lại từng key.
- Nếu macopt từng dùng `disablesleep`, phải tự chạy `sudo pmset disablesleep 0`.

---

## 3. Intel laptop (non-T2 2016–2017, T2 2018–2020), macOS 10.15–26: các key pmset

### Kết luận ngắn
Laptop Intel điển hình có `standby`, `standbydelayhigh`, `standbydelaylow`, `highstandbythreshold`, `autopoweroff` (một số model), `proximitywake`, `gpuswitch`, `halfdim`, `lessbright` (Battery), `lidwake`, `acwake`. Từ macOS 12+ có thêm `lowpowermode`.
`gpuswitch`: `0` = iGPU, `1` = dGPU, `2` = tự động (mặc định).
Apple Silicon không có các key standbydelay và `gpuswitch`.

### FACT
- Bảng tên key trong `pmset.m` có đủ `gpuswitch`, `halfdim`, `lessbright`, `standbydelayhigh/low`, `highstandbythreshold`, `autopoweroff(delay)`, `proximitywake`, `sms`, `lowpowermode`, `highpowermode`. Nguồn: PowerManagement-1846.x và 956.140.3 (Catalina).
- Giá trị mặc định (IOKitUser, cả 1726.140.1 Catalina lẫn 2026), theo thứ tự AC / Battery / UPS:

  | Key | AC | Battery | UPS |
  |---|---|---|---|
  | `GPUSwitch` | 2 | 2 | 2 |
  | `DisplaySleepUsesDim` (`halfdim`) | 1 | 1 | 1 |
  | `ReduceBrightness` (`lessbright`) | 0 | 1 | 1 |
  | `ProximityDarkWake` (`proximitywake`) | 1 | 0 | 0 |
  | `MobileMotionModule` (`sms`) | 1 | 1 | 1 |
  | `AutoPowerOffDelay` | 259200 | 0 | 0 |

- Ngữ nghĩa `gpuswitch` 0/1/2 không có trong man page. Nhiều nguồn độc lập cho cùng một ngữ nghĩa (0 tích hợp, 1 rời, 2 tự động):
  - gist của ccqpein (MacBook 2018, macOS 10.14): https://gist.github.com/ccqpein/6ed960f2bee1c83d1d4b00205c229403
  - MacRumors (MBP có Radeon Pro 560X): https://forums.macrumors.com/threads/set-gpu-behaviour-base-on-power-source.2136367
  - https://nathansnelgrove.com/2020/03/how-to-force-your-macbook-pro-to-use-its-discrete-graphics-card-when-its-plugged-in
- Output thật:
  - **MBP13, gist 2020-12-03** (bản macOS không ghi, Intel): `lidwake 1, autopoweroff 1, standbydelayhigh 86400, autopoweroffdelay 28800, proximitywake 1, standby 1, standbydelaylow 10800, hibernatemode 3, powernap 1, gpuswitch 2, highstandbythreshold 50, halfdim 1, acwake 0`, không có `lowpowermode`. Nguồn: https://gist.github.com/rluisr/b2e9f50706d83fa6e7a49f5e9eb73b2c
  - **MacBook Pro 13" 2017 Function Keys** (A1708, bản macOS không ghi): có `autopoweroff 1`, `standbydelayhigh`, `proximitywake 1`, `gpuswitch 2`, `halfdim 1`. Nguồn: https://www.ifixit.com/Answers/View/694183
  - **"MBP cũ" Intel, macOS Sonoma 14.1**, `pmset -g custom`:
    - Battery: `lowpowermode 1`, `standbydelayhigh 86400`, `proximitywake 0`, `standbydelaylow 1800`, `gpuswitch 2`, `highstandbythreshold 95`, `halfdim 1`, `lessbright 1`.
    - AC: `lowpowermode 0`, `proximitywake 1`.
    - Nguồn: https://www.v2ex.com/t/987771
  - **Mac Intel 2018, Mojave** (blog 12/2018): `standbydelaylow 10800, standby 1, halfdim 1, proximitywake 1, powernap 1, gpuswitch 2, standbydelayhigh 86400, highstandbythreshold 50, lidwake 1`, không có `autopoweroff`. Nguồn: https://blog.jiayu.co/2018/12/get-notified-when-a-process-is-preventing-sleep-on-macos
  - **MacBook Pro 13" Mid 2012, OS X 10.9.2**: `standbydelay 4200`, `sms 1`, `autopoweroff 1`, `autopoweroffdelay 14400`, `halfdim 1`. Nguồn: https://apple.stackexchange.com/questions/126669
- Apple Silicon (local M2 Pro, 13.2): `pmset -g cap` chỉ có `displaysleep disksleep sleep womp standby powernap ttyskeepawake hibernatemode hibernatefile tcpkeepalive lowpowermode`. Không có `halfdim`, `gpuswitch`, `standbydelay*`, `autopoweroff`, `proximitywake`. Tuy vậy `pmset -g custom` vẫn in `lessbright 1` ở section Battery.

### INFERENCE
- `gpuswitch` dường như vẫn xuất hiện trong `pmset -g` trên MBP13 không có dGPU (gist rluisr). Vì vậy sự có mặt của key **không chứng minh** máy có 2 GPU.
- `autopoweroff` vắng trên một số máy 2018+ (ví dụ output Mojave 2018 ở trên), nhưng có trên các máy cũ hơn.

### UNKNOWN
- Chưa tìm thấy output `pmset -g cap` **đầy đủ** dán công khai của một máy T2 (2018–2020) trên macOS 12–26.
  - Phép thử: trên máy T2 chạy `pmset -g cap; pmset -g custom; sw_vers; sysctl hw.model`.
- Chưa có output Intel trên macOS 15/26 cụ thể.

### Catalina 10.15
- FACT: `pmset.c` Catalina (956.140.3) có `sms`/`ams` (`ARG_MOTIONSENSOR`/`ARG_MOTIONSENSOR2`) map tới `kIOPMMobileMotionModuleKey`. Mặc định là `1/1/1` (IOKitUser-1726.140.1).
- FACT: MacBook Pro Mid 2012 có HDD (`sms 1` trong output 10.9.2 ở trên).
- FACT: man page Catalina (956/1132) mô tả: "`sms` - use Sudden Motion Sensor to park disk heads on sudden changes in G force (value = 0/1)". Nghĩa là `pmset -a sms 0` tắt chức năng park đầu đọc HDD. Đây là thứ các dotfiles cũ hay làm, ví dụ "Disable the sudden motion sensor as it's not useful for SSDs": https://superuser.com/questions/753864
- FACT: không có `lowpowermode` trên 10.15.
- INFERENCE: trên máy Catalina có HDD + SMS, `sms` hiện trong `pmset -g cap`. Máy SSD-only có thể không liệt kê.
- UNKNOWN: output thật `pmset -g` của Mid 2012 chạy **10.15** cụ thể.
  - Phép thử: trên MacBookPro9,1/9,2 chạy 10.15 thì chạy `pmset -g cap | grep sms`.

### Ảnh hưởng tới code macopt
- Mọi tweak pmset đều gate theo `pmset -g cap` (danh sách key của nguồn đang cấp), không gate theo chip.
- `gpuswitch`: chỉ cho chỉnh khi máy thật sự có 2 GPU, ví dụ `system_profiler SPDisplaysDataType | grep -c 'Chipset Model'` ≥ 2. Nhãn 0 = "Integrated only", 1 = "Discrete only", 2 = "Automatic (default)". Không bao giờ hiện trên `arm64`.
- `sms`: chỉ hiện khi `pmset -g cap` có `sms`. **Không nên** mặc định tắt (`sms 0`) trên máy HDD. Nếu có tuỳ chọn, ghi rõ rằng tắt nó là bỏ cơ chế bảo vệ HDD. Khôi phục bằng `sudo pmset -a sms 1`.
- Standby trên Intel: dùng `standbydelayhigh` / `standbydelaylow` / `highstandbythreshold` khi có trong cap. Không áp dụng cho Apple Silicon.

---

## 4. `AutoBoot` (Intel) và `BootPreference` (Apple Silicon)

### Kết luận ngắn
- `nvram AutoBoot=%00` chỉ có ý nghĩa trên laptop Intel có tính năng auto-boot: MacBook Pro 2016+ và MacBook 12" 2017+. Máy Intel trước 2016 không có tính năng này.
- Apple Silicon dùng `BootPreference` (`%00`/`%01`/`%02`, xoá bằng `nvram -d`), cần macOS 15+.
- Cả hai được firmware đọc ở lần bật máy kế tiếp. Không cần restart để "áp dụng".

### FACT
- Apple 120622 (xuất bản 2026-02-04), toàn văn yêu cầu: "Mac laptop with Apple silicon, macOS Sequoia 15 or later":
  - `sudo nvram BootPreference=%00`: chặn cả khi mở nắp lẫn khi cắm sạc.
  - `%01`: chỉ chặn khi mở nắp.
  - `%02`: chỉ chặn khi cắm sạc.
  - Hoàn tác: `sudo nvram -d BootPreference`.
  - Trang không nói gì về restart.
  - Nguồn: https://support.apple.com/en-us/120622
- iFixit: "Auto Boot can be found on 2016 (and newer) MacBook Pros and 2017 (and newer) 12" Retina MacBooks". Tắt bằng `sudo nvram AutoBoot=%00`, bật lại bằng `sudo nvram AutoBoot=%03`. Nguồn: https://www.ifixit.com/Guide/How+to+Disable+Auto+Boot/110034
- Eclectic Light (02/2025):
  - Intel 2016+ dùng `AutoBoot`. Reset NVRAM sẽ khôi phục AutoBoot.
  - Lệnh Intel không chạy trên Apple Silicon.
  - **Không được** dùng biến `auto-boot` trên Apple Silicon vì có thể gây lỗi boot và phải restore DFU.
  - Khi nắp đang mở, nhấn phím hoặc trackpad vẫn bật máy.
  - Nguồn: https://eclecticlight.co/2025/02/03/how-to-change-lid-behaviour-on-macbook-air-and-pro
- User report: `BootPreference=%00` hoạt động trên MacBook Air M1 chạy 15.3 và MacBook Air M3 chạy 15.2 (bình luận trong bài Eclectic Light trên). TidBITS: M1 MacBook Air với `%01` hoạt động, nhưng nhấn phím bất kỳ vẫn bật máy: https://talk.tidbits.com/t/disable-auto-start-when-lid-is-opened-on-a-m3-mbp/25885
- MacRumors 01/2026: MBP 2016 Intel chạy Sequoia qua OCLP. Cả `AutoBoot=%00` lẫn `BootPreference` đều không hiệu quả. Người trả lời nghi do OCLP. Nguồn: https://forums.macrumors.com/threads/how-to-disable-auto-boot-in-macbook-pro-2016-terminal-command-not-working.2476396

### INFERENCE
- Không cần restart: biến NVRAM được firmware đọc khi máy ở trạng thái tắt rồi gặp sự kiện mở nắp hoặc cắm sạc. Phép thử thực tế là tắt máy rồi mở nắp. Không thấy nguồn nào yêu cầu reboot.
- Đặt `AutoBoot` trên Intel trước 2016 không có tác dụng gì, vì phần cứng không có hành vi auto-boot để tắt.
- `BootPreference` trên Intel không có tác dụng (Apple chỉ ghi Apple Silicon).

### UNKNOWN
- Chưa có user report cụ thể cho `BootPreference` trên macOS 26 hoặc 27. Apple 120622 ghi "15 or later" và được cập nhật 02/2026.
  - Phép thử: trên Apple Silicon laptop 26/27 chạy `sudo nvram BootPreference=%01`, tắt máy, mở nắp, rồi `sudo nvram -d BootPreference`.

### Catalina 10.15
- INFERENCE: các model có AutoBoot (MBP 2016–2019, MacBook 12" 2017) đều chạy được 10.15, nên `AutoBoot=%00`/`%03` áp dụng được. Trên T2 thì NVRAM do T2 quản lý, nhưng lệnh vẫn là `nvram`.
- Cảnh báo: reset NVRAM (Option-Cmd-P-R) đưa AutoBoot về mặc định.
- UNKNOWN: report riêng cho 10.15.

### Ảnh hưởng tới code macopt
- Phát hiện theo nhánh:
  - `arm64` + laptop + macOS ≥ 15: `BootPreference`. Đọc bằng `nvram BootPreference 2>/dev/null`. Đặt bằng `sudo nvram BootPreference=%0N`. Hoàn tác bằng `sudo nvram -d BootPreference`.
  - `x86_64` + laptop có auto-boot (MacBookPro13,x trở lên, MacBook10,1): `AutoBoot`. Đặt bằng `sudo nvram AutoBoot=%00`. Hoàn tác bằng `sudo nvram AutoBoot=%03`. **Không** dùng `-d`, giá trị mặc định là `%03`.
  - Intel trước 2016, desktop: ẩn tính năng.
- **Tuyệt đối không ghi `auto-boot`** trên Apple Silicon.
- Thông báo cho người dùng: không cần restart, và nhấn phím bất kỳ vẫn bật máy.

---

## 5. Charge Limit (macOS 26.4+)

### Kết luận ngắn
- Apple không có CLI, `defaults`, MDM hay pmset công khai cho Charge Limit.
- Chỉ có System Settings → Battery → (i) cạnh Charging, và action Shortcuts **"Set Battery Charge Limit"**.
- Cần macOS 26.4+ và Mac Apple Silicon.
- Pane Battery: `x-apple.systempreferences:com.apple.Battery-Settings.extension`.

### FACT
- Apple 102338 (xuất bản 2026-04-06): "Requires macOS Tahoe 26.4 or later and a Mac with Apple silicon". Mức chọn 80–100%. Mac sẽ sạc tiếp nếu tụt hơn 5%. Thỉnh thoảng Mac vẫn sạc đến 100% để hiệu chỉnh. Nguồn: https://support.apple.com/en-us/102338
- 9to5Mac (2026-04-03): Shortcuts trên macOS 26.4 có action mới **"Set Battery Charge Limit"**. Nguồn: https://9to5mac.com/2026/04/03/macos-26-4-adds-three-new-battery-features-on-mac-heres-how-to-use-them
- Jamf Nation (03/2026, 26.4 beta): "pmset does not have a direct way to change this setting via terminal", và không có configuration profile. Nguồn: https://community.jamf.com/general-discussions-2/new-battery-charger-limit-57887
- `batt` (charlie0129, commit 2026-11-27):
  - Chế độ "native" trên macOS 27 đi qua private framework `PowerUI.framework` (`PowerUISmartChargeClient` → `PowerUIAgent`, XPC `com.apple.powerui.smartChargeManager`).
  - Đọc và ghi preference **riêng tư** `com.apple.smartcharging.topoffprotection` với key `MCLFeatureState` (0/1) và `mclLimitValue`, trong domain của root, rồi `notify_post("com.apple.smartcharging.defaultschanged")`.
  - Có guard chỉ chạy khi `majorVersion == 27`. Comment gốc: "Use only on the OS generation whose preference schema has been checked".
  - Nguồn: https://github.com/charlie0129/batt/blob/master/pkg/powerui/powerui.m
- ID pane Battery:
  - Máy local 13.2: `/System/Library/ExtensionKit/Extensions/PowerPreferences.appex` có `CFBundleIdentifier = com.apple.Battery-Settings.extension`, `legacyBundleIdentifier = [com.apple.preference.battery, com.apple.preferences.EnergySaverPrefPane]`.
  - Tài liệu Apple DeviceManagement `SystemPreferences` liệt kê `com.apple.Battery-Settings.extension` là giá trị hợp lệ: https://developer.apple.com/documentation/devicemanagement/systempreferences
- Bài so sánh của chargie.org nói "Sequoia 15.4 introduced it". Điều này **mâu thuẫn** với Apple 102338 (26.4), nên coi là không tin cậy.

### INFERENCE
- "Mac with Apple silicon" bao gồm cả M1, vì Apple không loại trừ model nào.
- `defaults read` domain `com.apple.smartcharging.topoffprotection` (của root, cần sudo) **có thể** đọc được trạng thái trên 27. Đây là khoá riêng tư, chưa được Apple công bố, và schema có thể đổi giữa các bản.

### UNKNOWN
- Có M1 user report cụ thể hay không (không tìm thấy).
- Schema preference trên 26.4–26.x.
- Phép thử chỉ đọc trên 26.4+/27: `sudo defaults read /var/root/Library/Preferences/ByHost/com.apple.smartcharging.topoffprotection 2>/dev/null; sudo defaults -currentHost read com.apple.smartcharging.topoffprotection 2>/dev/null`.

### Catalina 10.15
- Không có Charge Limit (Intel, < 26.4).
- Pane năng lượng trên 10.15 là Energy Saver: `open /System/Library/PreferencePanes/EnergySaver.prefPane`. Bundle `com.apple.preferences.EnergySaverPrefPane` xuất hiện trong `legacyBundleIdentifier` ở trên, và đường dẫn pane có trong gist https://gist.github.com/rmcdongit/f66ff91e0dad78d4d6346a75ded4b751.
- 10.15.5+ có "Battery Health Management" trong Energy Saver. Đây là kiến thức nền, UNKNOWN chưa kiểm chứng lại trong phiên này.

### Ảnh hưởng tới code macopt
- **Không ghi** Charge Limit bằng key riêng tư. macopt chỉ nên:
  1. Phát hiện hỗ trợ: `arm64` + `sw_vers -productVersion` ≥ 26.4 + có pin (`pmset -g batt | grep -q InternalBattery`).
  2. Mở pane: `open "x-apple.systempreferences:com.apple.Battery-Settings.extension"`. Fallback `open -b com.apple.systempreferences`. Trên 10.15 dùng `open /System/Library/PreferencePanes/EnergySaver.prefPane`.
  3. Gợi ý Shortcuts "Set Battery Charge Limit" (có thể gọi bằng `shortcuts run "<tên>"` nếu người dùng tự tạo shortcut).
- Nếu muốn hiển thị trạng thái thì ghi rõ là "best-effort, private key". Đọc bằng sudo, không ghi.

---

## 6. Hibernation trên Apple Silicon

### Kết luận ngắn
- `pmset` trên Apple Silicon chấp nhận `hibernatemode` 0/3/25. Mode 25 được user báo là chạy được trên M1, với cái giá mất fast-sleep vì luôn hibernate.
- `/var/vm/sleepimage` **không** cố định bằng RAM. Kernel ước lượng kích thước theo số trang đang dùng nhân tỉ lệ nén.
- File được tạo lại (`kIOPolledFileCreate`) mỗi lần ngủ khi hibernation còn bật (mode 3/25).

### FACT
- `pmset.m` (1846.x): `checkSupportedHibernateMode` chỉ nhận `"0"`, `"3"`, `"25"`. Man page local 13.2 viết "hibernatemode supports values of 0, 3, or 25", và mode 25 "is only settable via pmset".
- XNU `iokit/Kernel/IOHibernateIO.cpp` (xnu-12377.1.9), trong `IOHibernateSystemSleep()`:
  - Gọi `IOPolledFileOpen(gIOHibernateFilename, (kIOPolledFileCreate | kIOPolledFileHibernate), setFileSizeMin, setFileSizeMax, kIOHibernateDiskFreeSpace, ...)`.
  - `setFileSizeMin` bằng số trang preflight × 1.06 × tỉ lệ nén cộng preview màn hình.
  - Tỉ lệ nén: `HIB_COMPR_RATIO_ARM64 = 0xa5` (~65%), `HIB_COMPR_RATIO_INTEL = 0x80` (50%).
  - Trên `__arm64__`, `setFileSizeMax` bằng toàn bộ RAM nếu đĩa còn trống. Trên Intel, `setFileSizeMax = setFileSizeMin`.
- Máy local M2 Pro 32 GB, `hibernatemode 3`: `/var/vm/sleepimage` = 1 073 741 824 byte (1 GiB).
- Mole: Mac Apple Silicon 48 GB, mode 3, sleepimage 2.0 GB. Xoá file thì macOS ghi lại ở lần ngủ sau khi hibernation còn bật. Muốn file mất hẳn thì đặt `hibernatemode`, `standby`, `autopoweroff` về 0. Nguồn: https://mole.fit/blog/what-is-sleepimage-mac
- MacRumors (M1): "Hibernatemode 25 ... will work on M1, but it will not sleep ... because it will hibernate every time". Thêm: `standbydelay*` / `highstandbythreshold` không có trên M1. Nguồn: https://forums.macrumors.com/threads/m1-macbook-batterydrain-in-sleep.2346759
- `pmset -g cap` local (M2 Pro) không có `standbydelay*`, `autopoweroff`. Điều này khớp với report trên.

### INFERENCE
- Kích thước sleepimage thay đổi theo lượng RAM đang dùng lúc ngủ, không theo dung lượng RAM vật lý.
- Xoá sleepimage khi còn mode 3 là vô ích: kernel tạo lại ở lần ngủ kế tiếp.

### UNKNOWN
- Apple không có tài liệu chính thức riêng cho Apple Silicon về mode 25.
- Hành vi mode 25 trên 26/27 chưa có report.
- Phép thử: `sudo pmset -a hibernatemode 25`, ngủ, đánh thức (sẽ thấy thanh tiến trình), rồi khôi phục bằng `sudo pmset -a hibernatemode 3`.

### Catalina 10.15
- FACT: pmset Catalina (956.140.3) có `ARG_SUPPORTED_HIBERNATE_MODE3 "25"`, tức cùng tập 0/3/25. Bảng default IOKitUser-1726 ghi `hibernatemode 0` (platform override đặt laptop = 3, theo man page).
- FACT (XNU chung): Intel dùng tỉ lệ nén 50% và `setFileSizeMax = setFileSizeMin`. Bản xnu-6153 cụ thể là UNKNOWN, chưa đọc file này ở tag 6153.
- Laptop Intel còn có `standby`/`autopoweroff` nên vẫn có thể ghi image dù `hibernatemode 0`. Man page: "To disable hibernation images completely, ensure hibernatemode standby and autopoweroff are all set to 0".

### Ảnh hưởng tới code macopt
- Tính năng "free disk space by removing sleepimage" chỉ có ý nghĩa khi đặt `hibernatemode 0` và `standby 0` (cùng `autopoweroff 0` nếu key có trong cap). Nếu không, đừng xoá file. Phải cảnh báo mất dữ liệu khi mất điện lúc ngủ.
- Cho phép `hibernatemode 25` trên cả Intel và Apple Silicon (có sẵn trong pmset), kèm cảnh báo ngủ và thức chậm.
- Hiển thị kích thước thật bằng `stat -f %z /var/vm/sleepimage`. Không ước lượng bằng RAM.
- Không có key standbydelay trên `arm64`.

---

## 7. `kern.maxfiles` / `kern.maxfilesperproc` / `kern.maxproc` mặc định

### Kết luận ngắn
Công thức trong XNU (máy không bật `serverperfmode`):

`scale` = 0 nếu RAM < 3 GB, bằng 2 nếu 3 ≤ RAM < 8 GB, và bằng `min(16, RAM/4GB)` nếu RAM ≥ 8 GB. Sau đó:
- `maxproc = NPROC × scale` (bỏ qua nếu scale = 0).
- `maxprocperuid = maxproc × 2/3`.
- **Chỉ khi scale > 2**: `maxfiles × scale`, và `maxfilesperproc = maxfiles/2`.

| Bản macOS | `maxfiles` gốc | `maxfilesperproc` gốc | `NPROC` |
|---|---|---|---|
| 10.15 và 11 | 12288 (`OPEN_MAX + 2048`) | 10240 | Intel 1044, arm64 1000 |
| 12+ (LP64) | 30720 (`3 × OPEN_MAX`) | 10240 | Intel 1044, arm64 1000 |

### FACT
- xnu-12377.1.9:
  - `bsd/conf/param.c`: `maxfiles = 3 * OPEN_MAX` (`__LP64__`). `NPROC` = 1000 (`!__x86_64__`) hoặc `20 + 32*32 = 1044` (x86_64).
  - `bsd/sys/syslimits.h`: `OPEN_MAX = 10240`.
  - `bsd/kern/kern_resource.c`: `maxfilesperproc = OPEN_MAX`.
  - `osfmk/kern/startup.c` `scale_setup()`: dùng `max_mem_actual`.
  - `bsd/dev/unix_startup.c` `bsd_scale_setup()`.
- xnu-6153.141.1 (Catalina) và xnu-7195.141.2 (Big Sur): `#define MAXFILES (OPEN_MAX + 2048)`, tức 12288. Cùng `bsd_scale_setup`.
  - Catalina tính scale theo **`sane_size`**, không phải `max_mem_actual`.
- `3 * OPEN_MAX` xuất hiện từ xnu-8019 (Monterey) trở đi (đã kiểm 8019, 8792, 10002, 11215, 12377).
- Bảng tính từ công thức (không có override):

  | RAM | scale | maxfiles (10.15/11) | maxfiles (12+) | maxfilesperproc | maxproc arm64 | maxproc Intel |
  |---|---|---|---|---|---|---|
  | 4 GB | 2 | 12288 | 30720 | 10240 | 2000 | 2088 |
  | 8 GB | 2 | 12288 | 30720 | 10240 | 2000 | 2088 |
  | 16 GB | 4 | 49152 | 122880 | 24576 / 61440 | 4000 | 4176 |
  | 32 GB | 8 | 98304 | **245760** | 49152 / 122880 | 8000 | 8352 |
  | 64 GB+ | 16 | 196608 | 491520 | 98304 / 245760 | 16000 | 16704 |

- Máy local M2 Pro 32 GB, 13.2:
  - `kern.maxproc = 8000`, đúng công thức. `launchctl limit maxproc` soft là 5333 = 8000×2/3, cũng đúng.
  - **Nhưng** `kern.maxfiles = 200000` và `kern.maxfilesperproc = 65536`. Lý do: có `/Library/LaunchDaemons/limit.maxfiles.plist` chạy `launchctl limit maxfiles 65536 200000`. Đây là override của người dùng, không phải mặc định.
  - Giá trị 245760 "không override" khớp công thức. Không thể kiểm chứng trực tiếp trên máy này vì override đang hoạt động.
- Output thật cũ: `kern.maxfiles = 12288`, `kern.maxfilesperproc = 10240` (OS X 2012). Nguồn: http://b.oldhu.com/2012/07/19/increase-tcp-max-connections-on-mac-os-x. Ask Different 168495 cũng có `kern.maxfiles: 12288`: https://apple.stackexchange.com/questions/168495

### INFERENCE
- Catalina 16 GB Intel: nếu `sane_size` < 16 GiB (do vùng nhớ bị firmware giữ lại) thì scale = 3, cho `maxfiles` 36864 và `maxfilesperproc` 18432. Nếu ≥ 16 GiB thì scale = 4 và 49152/24576.
- Bản 4–8 GB thì chắc chắn 12288/10240 trên 10.15, vì scale = 2 không nhân maxfiles.

### UNKNOWN
- Output thật của Catalina 16 GB.
  - Phép thử: `sysctl kern.maxfiles kern.maxfilesperproc kern.maxproc hw.memsize` trên máy không có `limit.maxfiles.plist` và không có `/etc/sysctl.conf`.

### Catalina 10.15
- Mặc định 4–8 GB Intel: `kern.maxfiles 12288`, `kern.maxfilesperproc 10240`, `kern.maxproc 2088`. maxprocperuid = 1392 (tính từ công thức).

### Ảnh hưởng tới code macopt
- Không hardcode "mặc định". Khi "revert", hãy:
  - Xoá các plist override mà macopt tạo (ví dụ `/Library/LaunchDaemons/limit.maxfiles.plist`) rồi khuyên reboot. Giá trị kernel tự tính lại khi boot.
  - Hoặc tính lại theo công thức trên với `hw.memsize` và `sw_vers`.
- Trước khi thêm override, kiểm tra plist hoặc `/etc/sysctl.conf` sẵn có. Máy local đã có `limit.maxfiles.plist` không do macopt (hiện tại) quản lý, đừng ghi đè.
- Override nên ≥ mặc định. Ví dụ đặt 65536/200000 trên máy 32 GB, 12+ thực chất **giảm** `maxfiles` (245760 → 200000).

---

## 8. Phát hiện T2

### Kết luận ngắn
`system_profiler SPiBridgeDataType` dùng được, nhưng chuỗi giá trị **thay đổi theo bản macOS và ngôn ngữ**:
- "Apple T2 chip" (2018)
- "Apple T2 Security Chip" (2019–2022)
- T1: "Apple T1 chip", "T1", "Apple T1 puce"

Nên grep `T2` trong dòng `Model Name` và chỉ làm vậy khi arch là `x86_64`. Apple Silicon trả về section `Controller` với `Model Identifier: Mac…` và không có `Model Name`.

### FACT
- Apple: System Information gọi chip là "Apple T2 chip", nằm ở mục Controller hoặc iBridge tuỳ bản macOS. Nguồn: https://support.apple.com/en-us/103265. Danh sách máy T2:
  - MacBook Pro 2018–2020 (trừ M1)
  - MacBook Air 2018–2020 (trừ M1)
  - iMac 27" 2020
  - iMac Pro
  - Mac mini 2018
  - Mac Pro 2019
- Output thật (mOSL issue #4, 2018):
  - MBP 2018 T2: `Controller Information: Model Name: Apple T2 chip`.
  - MacBookPro13,3 (T1): `Model Name: Apple T1 chip`.
  - MacBookPro13,2 (T1): `iBridge Information: Model Name: T1, Model Identifier: iBridge1,1`.
  - MacBookPro14,3 tiếng Pháp: `Model Name: Apple T1 puce`.
  - Ghi chú trong issue: lệnh trả về thành công ngay cả trên máy không có T2. Phải grep, không dựa vào exit code.
  - Nguồn: https://github.com/0xmachos/mOSL/issues/4
- Jamf (02/2022): MacBook Pro 15" 2019 trả về `Model Name: Apple T2 Security Chip`. iMac 2017 không có T2. Apple Silicon cho kết quả khác. Script dùng `awk -F': ' '/Model Name:/{print $NF}'`. Nguồn: https://community.jamf.com/general-discussions-2/extension-attribute-to-track-macs-with-t2-chips-26605
- Máy local (M2 Pro, 13.2): `Controller: Model Identifier: Mac14,10, Firmware Version: iBoot-…, Boot Policy: …`. Không có `Model Name`.

### INFERENCE
- Nhãn trường ("Model Name") vẫn giữ tiếng Anh, giá trị bị dịch (ví dụ "puce"). Grep `T2` hoặc `T1` an toàn hơn so khớp cả chuỗi.
- `machdep.cpu.brand_string` chỉ phân biệt Intel/Apple, **không** phát hiện được T2.
- `ioreg -l | grep T2` không có bằng chứng đáng tin, không dùng.

### UNKNOWN
- Output trên Intel không T1/T2 ở 10.15 (rỗng hay có section rỗng).
- Thời gian chạy của `system_profiler SPiBridgeDataType` trên Intel (người dùng Jamf phàn nàn là chậm).

### Catalina 10.15
- INFERENCE: trên 10.15, mục này có thể vẫn tên "iBridge" hoặc "Controller" (Apple 103265 nói "depending on the version of macOS"). Cách grep `T2` ở dòng Model Name vẫn đúng.

### Ảnh hưởng tới code macopt
```bash
chip_class() {
  if [ "$(uname -m)" = arm64 ] || [ "$(sysctl -in hw.optional.arm64)" = 1 ]; then echo apple_silicon; return; fi
  local m; m=$(/usr/sbin/system_profiler SPiBridgeDataType 2>/dev/null | awk -F': ' '/Model Name:/{print $2; exit}')
  case "$m" in *T2*) echo intel_t2 ;; *T1*) echo intel_t1 ;; *) echo intel ;; esac
}
```
- Nên cache kết quả trong session, vì `system_profiler` chậm.
- Fallback: so `sysctl -n hw.model` với danh sách model T2 của Apple 103265.
- Lưu ý `hw.optional.arm64` = 1 cả khi chạy dưới Rosetta. Muốn biết phần cứng thì dùng `sysctl -in hw.optional.arm64`, không chỉ `uname -m`.

---

## 9. Giám sát trên Intel

### Kết luận ngắn
- `hw.perflevel0.*` **có tồn tại trên Intel từ macOS 12+**. Trái với giả định "không": `hw.nperflevels = 1`, `perflevel0.name = "Standard"`, còn `perflevel1` trả ENOENT. Không tồn tại trên 10.15 và 11.
- GPU utilization: đọc `"Device Utilization %"`, fallback `"GPU Activity(%)"` trong `IOAccelerator → PerformanceStatistics`.
- `MaxCapacity` trên Intel là mAh, trên Apple Silicon là %.
- `"Maximum Capacity"` trong `system_profiler SPPowerDataType` chắc chắn có trên Apple Silicon. Trên Intel thì dùng `Full Charge Capacity (mAh)`.

### FACT
- XNU `bsd/kern/kern_mib.c`:
  - Từ xnu-8019 (Monterey), `SYSCTL_NODE(_hw, OID_AUTO, perflevel0 …)`, `perflevel1` và `nperflevels` được khai báo **không** nằm trong `#if __arm64__`. Ở xnu-6153 (Catalina) và xnu-7195 (Big Sur) không có chuỗi `perflevel0`.
  - Truy vấn perflevel ≥ `popcount(ml_get_cpu_types())` trả `ENOENT`.
  - `osfmk/i386/machine_routines.c`: `ml_get_cpu_types()` trả `1 << CLUSTER_TYPE_SMP` (tức 1 level), còn `ml_get_cluster_type_name()` trả `"Standard"` (xnu-12377).
  - Eclectic Light liệt kê `perflevel0.name: Standard`: https://eclecticlight.co/sysctl-information
- GPU:
  - Stats (exelban) đọc `stats["Device Utilization %"] ?? stats["GPU Activity(%)"]`, cùng `"Renderer Utilization %"`, `"Tiler Utilization %"`, `"In use system memory"`. Phân loại theo IOClass (`nvidia`, `amd`, `intel`, `agx`). Nguồn: https://github.com/exelban/stats/blob/master/Modules/GPU/reader.swift
  - Stack Overflow: "`GPU Core Utilization` has also been renamed to `Device Utilization %` or `GPU Activity(%)`". VRAM của Intel nằm trong `IOAccelerator`, của AMD nằm trong `IOPCIDevice`. Nguồn: https://stackoverflow.com/questions/10110658
  - Local M2 Pro (AGX): `"Device Utilization %"`, `"Renderer Utilization %"`, `"Tiler Utilization %"`, `"In use system memory"`.
- Pin:
  - Local M2 Pro 13.2: `ioreg -rn AppleSmartBattery` cho `MaxCapacity = 100`, `CurrentCapacity = 80` (là %), `AppleRawMaxCapacity = 6855` và `NominalChargeCapacity = 7099`, `DesignCapacity = 8694` (mAh). `system_profiler` in `Maximum Capacity: 82%`.
  - Jamf (03/2022): trên Intel, `ioreg -r -c AppleSmartBattery | grep -w MaxCapacity` cho `4549` (mAh). Script cũ cho Intel dùng `Full Charge Capacity (mAh)` từ `system_profiler`. Grep `Maximum Capacity:` thì "Only works on M1 Macs" (Big Sur/Monterey). Nguồn: https://community.jamf.com/general-discussions-2/macbook-battery-health-information-22241
  - Từ Catalina, trường `Condition` chỉ còn "Normal" hoặc "Service Recommended" (cùng thread Jamf, trích macOS User Guide).
- `pmset -g therm`:
  - Local M2 Pro 13.2 in 3 dòng: "Note: No thermal warning level has been recorded", "No performance warning level…", "No CPU power status has been recorded".
  - Intel (Stats issue #540, 07/2021, máy 12 CPU): hai dòng Note, rồi `CPU Power notify`, `CPU_Scheduler_Limit = 100`, `CPU_Available_CPUs = 12`, `CPU_Speed_Limit = 100`. Nguồn: https://github.com/exelban/stats/issues/540
  - Stat Space mô tả cùng sự khác biệt: https://statspace.app/guides/mac-thermal-throttling

### INFERENCE
- Trên Intel macOS 12+, `sysctl hw.perflevel0.physicalcpu` bằng `hw.physicalcpu`, vì chỉ có một cluster SMP.
- Hai key GPU khác nhau theo driver (Intel, AMD hoặc NVIDIA). Map key theo vendor là UNKNOWN, nên đọc cả hai như Stats.
- Trên Intel 10.15, `system_profiler SPPowerDataType` có các trường "Charge Remaining (mAh)", "Full Charge Capacity (mAh)", "Cycle Count", "Condition", và không có "Maximum Capacity". Thread Jamf hỗ trợ suy luận này nhưng không dán output 10.15.

### UNKNOWN
- Intel trên macOS 13–26: `system_profiler SPPowerDataType` có thêm "Maximum Capacity" không. Apple Mac Help nói Battery Health có "Maximum Capacity … (depending on your Mac model)".
- Key nào xuất hiện trên AMD và key nào trên Intel iGPU.
- Phép thử (Intel):
  ```bash
  sw_vers
  system_profiler SPPowerDataType | sed -n '/Health Information/,/^$/p'
  ioreg -rn AppleSmartBattery | grep -E '"(MaxCapacity|DesignCapacity|AppleRawMaxCapacity)"'
  ioreg -r -d1 -c IOAccelerator | grep -o '"PerformanceStatistics" = {[^}]*}'
  sysctl hw.nperflevels hw.perflevel0.name
  ```

### Catalina 10.15
- FACT: không có `hw.perflevel*` / `hw.nperflevels` (xnu-6153).
- INFERENCE: pin lấy từ `Full Charge Capacity (mAh)` / `DesignCapacity` (mAh). Sức khoẻ tính bằng `MaxCapacity / DesignCapacity × 100` (cả hai đều mAh trên Intel).
- `pmset -g therm` theo kiểu Intel (`CPU_Speed_Limit`).

### Ảnh hưởng tới code macopt
- Số core P/E: chỉ coi là "hybrid" khi `sysctl -n hw.nperflevels 2>/dev/null` ≥ 2. Nếu = 1 (Intel 12+) hoặc lỗi (10.15/11) thì dùng `hw.physicalcpu`. Không suy "Intel ⇒ không có perflevel0".
- GPU: parse `PerformanceStatistics`, ưu tiên `Device Utilization %` rồi đến `GPU Activity(%)`. Clamp về 0–100. Duyệt mọi `IOAccelerator` (Intel có thể có 2 GPU).
- Sức khoẻ pin:
  - `arm64`: lấy `Maximum Capacity` (%) từ `system_profiler`, hoặc `AppleRawMaxCapacity / DesignCapacity`.
  - `x86_64`: tính `MaxCapacity / DesignCapacity × 100` từ `ioreg` (mAh). Nếu `system_profiler` có `Maximum Capacity` thì dùng trực tiếp.
  - **Không** coi `MaxCapacity` là % trên Intel.
- Thermal: Intel parse `CPU_Speed_Limit`. Apple Silicon chỉ báo "không có cảnh báo nhiệt", hoặc dùng `sudo powermetrics --samplers thermal -n 1` nếu cần mức pressure.
- Mọi grep trên `system_profiler` nên chạy với `LANG=C` hoặc dùng `-json`, vì giá trị có thể bị dịch.

---

## Ghi chú ngoài phạm vi (không sửa)
- Máy local có `/Library/LaunchDaemons/limit.maxfiles.plist` (65536/200000). Nó làm `kern.maxfiles` thấp hơn mặc định của máy 32 GB (245760). Không rõ ai cài. Nên hỏi người dùng trước khi macopt đụng tới.
