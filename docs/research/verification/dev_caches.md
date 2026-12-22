# Cache công cụ lập trình: uv, bun, Hugging Face, build cache và image không tag của Docker

- Ngày kiểm tra: 2026-12-10. Phạm vi: Dọn dẹp › Cache công cụ lập trình (`src/screens/clean_cache.sh`, các hàm `dc_*`), thêm bốn dòng sau sáu dòng có sẵn.
- Phương pháp: đọc tài liệu chính chủ (URL bên dưới), chạy vài lệnh **chỉ đọc** trên máy kiểm tra (Apple silicon, **macOS 13.2**, có pin, không sudo), và một test `kind: read` chạy trên lệnh giả (`tests/cases/devtools.sh`). Không chạy lệnh prune thật nào.
- Quy ước: **FACT** = đã thấy trực tiếp (URL hoặc output trên máy kiểm tra). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.

---

## 1. uv

**FACT**
- Tài liệu cache của uv: "`uv cache prune` removes all _unused_ cache entries and all centralized project environments" và "`uv cache prune` is safe to run periodically, to keep the cache directory clean". https://docs.astral.sh/uv/concepts/cache/
- Cùng trang: các lệnh `uv cache` sửa cache chờ khoá tới 5 phút khi một tiến trình uv khác đang chạy ("By default, those `uv cache` commands have a 5 min timeout"); `--force` bỏ qua khoá. https://docs.astral.sh/uv/concepts/cache/
- "Unused" không phải là "không dự án nào dùng": `Cache::prune` xoá thư mục cấp một không thuộc bucket nào của bản uv đang chạy (bản cũ để lại), mọi môi trường và môi trường build tạm, rồi các archive và file không còn được trỏ tới từ trong cache. Không có dự án, venv hay lockfile nào được xét, nên gói ở định dạng hiện tại ở lại dù không dự án nào dùng. Đọc 2026-12-22. https://raw.githubusercontent.com/astral-sh/uv/main/crates/uv-cache/src/lib.rs
- CLI reference có `uv cache dir` để in thư mục cache. https://docs.astral.sh/uv/reference/cli/
- Nền tảng: macOS 13 trở lên được hỗ trợ chính thức. https://docs.astral.sh/uv/reference/policies/platforms/
- Máy kiểm tra: không có `uv` (`command -v uv` rỗng).

**INFERENCE**
- "Centralized project environments" là môi trường dự án uv giữ trong cache: lần `uv run` sau tạo lại và có thể tải về. Màn hình nói điều này trước câu hỏi.
- Không dùng `--force`: bỏ khoá khi uv khác đang chạy có thể làm hỏng cache của nó. Spinner của `task_run` cho thấy macopt đang chờ.

**UNKNOWN**
- Định dạng thật của `uv cache dir` (một dòng, đường dẫn tuyệt đối?) chưa thấy trên máy thật. macopt lấy dòng cuối và chỉ nhận đường dẫn bắt đầu bằng `/`; khác thế thì dòng bị làm mờ ("không tìm thấy thư mục kho").

## 2. bun

**FACT**
- Tài liệu hiện tại (`bun pm`): `bun pm cache` in đường dẫn cache; `bun pm cache rm` xoá **mọi thứ**, kể cả global store `<cache>/links/` (dự án `globalStore = true` phải `bun install` lại); `bun pm cache prune` "remove only the packages that are older than 30 days", tuổi tính từ lúc tải về nên gói vẫn dùng hằng ngày cũng bị coi là cũ; "The global store in `<cache>/links/`, cached git clones and package manifests stay". https://bun.com/docs/pm/cli/pm
- Cùng trang: `rm` và `prune` lấy thư mục cache từ `$BUN_INSTALL_CACHE_DIR`, `--cache-dir` hoặc `$BUN_INSTALL`, bỏ qua thư mục đặt trong `bunfig.toml`, `.npmrc`, `.env`.
- Tài liệu đi kèm bun-types 1.3.14 chỉ có `bun pm cache` và `bun pm cache rm`, **không có `prune`**. https://app.unpkg.com/bun-types@1.3.14/files/docs/pm/cli/pm.mdx
- `bun pm cache prune` có từ bun **1.4.4**: tài liệu ở tag `bun-v1.4.3` chưa có lệnh này, ở tag `bun-v1.4.4` đã có. Cũng từ 1.4.4, `bun pm cache` chạy được ngoài một dự án (`no_project_ok` trong `CommandLineArguments.rs`); trước đó nó dừng vì thiếu `package.json`. Đọc 2026-12-22. https://raw.githubusercontent.com/oven-sh/bun/bun-v1.4.4/docs/pm/cli/pm.mdx
- Trang `bun prune` ghi ví dụ "bun prune v1.4.0" và trỏ tới `bun pm cache prune` để dọn cache. https://bun.com/docs/pm/cli/prune.md
- bun cần macOS 13.0 trở lên. https://bun.com/docs/installation
- Máy kiểm tra: không có `bun`.

**Quyết định**
- Chạy `bun pm cache prune`, không bao giờ `rm` (theo kết luận reviewer: `rm` làm hỏng dự án dùng global store).
- Làm mờ khi `bun --version` < 1.4.4 ("phiên bản quá cũ"). Không gọi `bun pm cache prune --help` để dò: với một bản bun chưa biết `prune`, không có bằng chứng rằng `--help` được hiểu ở vị trí đó, mà mở màn hình thì không được chạy gì có thể xoá.
- Dung lượng hiển thị là cả thư mục; màn hình ghi rõ chỉ gói cũ hơn 30 ngày bị gỡ nên có thể giải phóng ít hơn. Kết quả là số đo lại sau khi chạy.

**UNKNOWN**
- Khi `bunfig.toml` toàn cục đặt thư mục cache khác, `bun pm cache` có thể in thư mục đó còn `prune` dọn thư mục mặc định: số trước/sau khi ấy không đổi (trung thực, nhưng không giải phóng gì). Chưa thử được.

## 3. Hugging Face (`hf`)

**FACT**
- Thư mục mặc định `~/.cache/huggingface/hub`, đổi được bằng `HF_HOME` hoặc `HF_HUB_CACHE`. https://huggingface.co/docs/huggingface_hub/guides/manage-cache
- Trang biến môi trường (bản tài liệu v2.6.0): `HF_HUB_CACHE` mặc định là `"$HF_HOME/hub"`; `HF_HOME` mặc định là `"~/.cache/huggingface"` "unless XDG_CACHE_HOME is set", khi ấy là `"$XDG_CACHE_HOME/huggingface"`; `HUGGINGFACE_HUB_CACHE` đã lỗi thời nhưng "remain functional", chỉ "no longer take precedence over their replacements". https://huggingface.co/docs/huggingface_hub/package_reference/environment_variables
- Cùng trang: "By default, the `hf` CLI checks PyPI for a newer release at startup (at most once every 24 hours)"; `HF_HUB_DISABLE_UPDATE_CHECK=1` tắt việc này.
- Cùng trang: `hf cache prune` xoá revision không còn branch/tag nào trỏ tới (cả revision "detached"), file `.incomplete` của lượt tải dở, và blob dùng chung không repo nào dùng; "Both commands support `--dry-run`, `--yes`, and `--cache-dir`".
- Máy kiểm tra: không có `hf` hay `huggingface-cli`.

**Quyết định**
- Thư mục được tính theo đúng thứ tự tài liệu: `HF_HUB_CACHE`, rồi `HUGGINGFACE_HUB_CACHE`, rồi `HF_HOME/hub`, rồi `XDG_CACHE_HOME/huggingface/hub`, rồi `~/.cache/huggingface/hub`. Lệnh chạy là `hf cache prune --yes --cache-dir <thư mục đó>`: thư mục được hiển thị, đo trước/sau và bị prune là **một**, kể cả khi hf tự tính khác macopt. Bản đầu của tính năng chỉ đọc `HF_HUB_CACHE`/`HF_HOME` và không truyền `--cache-dir`: reviewer cho thấy trên lệnh giả làm theo tài liệu rằng với `XDG_CACHE_HOME` hay `HUGGINGFACE_HUB_CACHE`, màn hình đo `~/.cache/huggingface/hub` còn hf prune thư mục khác ("Freed 0 B").
- Dòng chỉ được đề nghị khi `hf cache prune --help` có cả `--dry-run`, `--yes` và `--cache-dir`. Cả lệnh dò lẫn lệnh prune chạy với `HF_HUB_DISABLE_UPDATE_CHECK=1`, như npm (`npm_config_update_notifier=false`) và Homebrew (`HOMEBREW_NO_AUTO_UPDATE=1`), để mở màn hình (cả trong walk) không hỏi PyPI.

**INFERENCE**
- Đường dẫn trong biến bắt đầu bằng `~` (Python tự mở rộng) không bắt đầu bằng `/` nên dòng bị làm mờ ("không tìm thấy thư mục kho"): an toàn, không đoán.
- Revision mà code ghim bằng commit hash (không có ref) là "detached" nên bị xoá và sẽ tải lại: màn hình nói trước.
- Bản `huggingface_hub` cũ không có `cache prune` thì `hf cache prune --help` lỗi hoặc không có `--dry-run`: dòng bị làm mờ ("phiên bản quá cũ"). `--help` của CLI Python (typer/argparse) in trợ giúp rồi thoát trước khi chạy lệnh.

**UNKNOWN**
- Bản đầu tiên có `prune --dry-run`. Định dạng thật của `hf cache prune --help` (chỉ tìm chuỗi `--dry-run`, `--yes` và `--cache-dir`).
- `--help` có chạm tới việc kiểm tra cập nhật hay không (hf không có trên máy này); biến môi trường tắt nó trong mọi trường hợp.

## 4. Docker: build cache và image không tag

**Quyết định của lead (ràng buộc):** chỉ build cache và image dangling, chỉ bằng lệnh của Docker (`docker builder prune`, `docker image prune`), chỉ khi có lệnh `docker` và engine trả lời; không bao giờ volume, container, image có tag hay file ổ đĩa ảo. Ghi chú `K_dc_docker` được viết lại cho khớp.

**FACT (máy kiểm tra, chỉ đọc)**
- `docker` có, là CLI của một app engine cục bộ; `docker context show` in tên context; `docker context inspect --format '{{.Endpoints.docker.Host}}'` in `unix://…/docker.sock` (một socket trong thư mục home).
- `docker system df --format '{{.Type}}\t{{.Size}}\t{{.Reclaimable}}'` chạy không sudo, khoảng 0,16 s, in bốn dòng `Images`, `Containers`, `Local Volumes`, `Build Cache`; cột Size dạng `5.5GB`/`0B` (đơn vị 1000), cột Reclaimable của Images có thêm `(nn%)`.
- `docker images -q --filter dangling=true` in mỗi image không tag một dòng.
- `docker builder prune --help` là alias của `docker buildx prune`, có `--builder` (mặc định là builder của context), `--filter`, `-f`. `docker image prune --help`: "-a, --all  Remove all unused images, not just dangling ones".
- `docker buildx ls`: mỗi context có một builder driver `docker` mang tên context.
- macOS không có `timeout`/`gtimeout` (`command -v` rỗng).
- Tài liệu Docker về context: context đang dùng được áp dụng "trừ khi bị ghi đè bằng biến môi trường như `DOCKER_HOST` và `DOCKER_CONTEXT`"; `docker context use` đổi context hiện tại; cờ toàn cục `--context` ghi đè context cho một lệnh. https://docs.docker.com/engine/manage-resources/contexts/

**Quyết định**
- Cột Reclaimable của Images gồm cả image có tag không dùng, thứ `image prune` (không `-a`) giữ lại, nên **không** hiển thị như "sẽ thu hồi". Màn hình ghi số image không tag và build cache "tối đa", rồi đo lại `Images + Build Cache` bằng `docker system df` trước và sau khi chạy; con số trên thẻ kết quả là số đo được.
- Lệnh: `env BUILDX_BUILDER=<context> docker --context <context> builder prune -f --filter until=168h` (build cache không dùng từ 7 ngày) rồi `docker --context <context> image prune -f` (`--context` theo quy tắc ở dưới). Màn hình in đúng hai lệnh `docker` sẽ chạy, kể cả `--context` khi có. Builder mang tên context là builder của chính engine, cũng là cái `docker system df` đo.
- Chỉ engine nối qua `unix://` (trên máy này); `tcp://`, `ssh://` bị làm mờ ("engine không nằm trên máy này") và không được đo. `DOCKER_HOST` được xét trước context, như chính CLI `docker`. Mỗi lần hỏi engine giới hạn 10 s (`dc_in_limit`, chạy nền + `kill -0` như `task_run`); quá hạn thì làm mờ ("engine không chạy, không trả lời"); engine trả lời nhưng output không đọc được (ví dụ thiếu dòng `Build Cache`) thì làm mờ với lý do riêng ("không hiểu câu trả lời của Docker").
- Tên context chỉ được truyền làm `BUILDX_BUILDER` khi là một từ `[A-Za-z0123456789_.+-]`; khác thế thì `builder prune` chạy không có nó (builder mặc định của context).
- "Engine không nằm trên máy này" chỉ khi đọc được một host và host đó không phải `unix://` (`tcp://`, `ssh://`, `npipe://`). Khi `DOCKER_HOST` rỗng và `docker context inspect` lỗi hoặc không in gì (INFERENCE: CLI không có lệnh context, như bản trước 19.03, có thể cả lớp `docker` giả lập của Podman) thì dòng bị làm mờ với "không hiểu câu trả lời của Docker"; quá 10 s thì "engine không chạy, không trả lời". Cả hai trường hợp đều không đo, không prune (đã thử trên lệnh giả: `context inspect` thoát 125).
- Sau khi đọc được context, mọi lệnh tới engine (`system df`, `images -q`, hai lệnh prune) chạy với `docker --context <tên>`, khi tên là một từ như trên và `DOCKER_HOST` rỗng. Lúc người dùng trả lời "y", host và tên context được đọc lại như khi liệt kê; nếu host không còn là `unix://` hoặc tên context đã khác (ví dụ `docker context use` ở terminal khác giữa lúc liệt kê và lúc trả lời) thì bước Docker bị bỏ qua và màn hình nói vậy, không prune engine nào khác với engine đã hiện. Khi có `DOCKER_HOST` thì không thêm `--context`, để không đổi engine mà biến đó chọn.
- Ghi chú trước câu hỏi không dùng câu chung của App caches ("tổng X, sẽ bị xóa hẳn"): phần lớn các dòng ở đây chỉ xóa một phần kho, nên câu là "các kho này chứa tổng X; mỗi công cụ chỉ xóa hẳn phần đã nêu ở trên".
- Khi một bước không đo được trước hoặc sau (ví dụ `docker system df` lỗi sau khi prune), dòng đó hiện `→ ?`, không được tính vào "Đã giải phóng", và thẻ kết quả nói rõ là có phần không đo được.
- Mở màn hình chỉ đọc (`context inspect`, `context show`, `system df`, `images -q`). Quick optimize không hỏi Docker, uv, bun, hf, pnpm hay Go (`dc_read qo`).
- Không hoàn tác được: build cache và image không tag bị xoá hẳn, màn hình nói trước câu hỏi. Không lưu gì nên Put everything back và `uninstall.sh` không có gì để biết.
- Docker Desktop/Colima có thể trả dung lượng về macOS chậm hoặc chỉ khi khởi động lại VM: màn hình nói trước, để số dung lượng ổ đĩa không bị hiểu như placebo.

**UNKNOWN**
- Lệnh `docker` của các app engine cục bộ (Docker Desktop, Colima…) có tự khởi động engine khi nó đang tắt không (chưa thử: engine không được tắt để thử). Nếu có, mở màn hình có thể đánh thức engine; giới hạn 10 s chặn việc chờ lâu.
- Thứ tự ưu tiên giữa cờ `--context` và biến `DOCKER_HOST` không có trong tài liệu đã đọc; vì thế macopt không dùng `--context` khi `DOCKER_HOST` có giá trị.
- Docker Desktop Resource Saver: `docker system df` có đánh thức VM và mất bao lâu.
- Podman hoặc CLI không có buildx: `docker builder prune` khi ấy là lệnh cũ của CLI, bỏ qua `BUILDX_BUILDER`; chưa thử. Output `system df` của Podman chưa được đối chiếu với tài liệu; nếu thiếu dòng `Build Cache`, dòng Docker bị làm mờ với lý do "không hiểu câu trả lời của Docker" (đã thử trên lệnh giả).

## 5. Thử trên máy này và còn lại cho CI

- `tests/cases/devtools.sh` (`kind: read`): uv, bun, hf, docker đều là lệnh giả trong thư mục của test. Kiểm: mở màn hình không prune gì; mỗi dòng chạy đúng lệnh (uv không `--force`, bun không `rm`, hf `--yes --cache-dir <thư mục đã hiển thị>` và không kiểm tra cập nhật; thư mục hf theo `XDG_CACHE_HOME` và `HUGGINGFACE_HUB_CACHE`; Docker `until=168h` với builder của context, không `-a`, không volume/container/`system prune`); trả lời "n" không chạy gì và không ghi History; lỗi của uv lên History với mã thoát; bun 1.4.3 bị coi là quá cũ, 1.4.4 thì không; build cache tính theo cột Reclaimable, không theo cột Size; làm mờ khi bun 1.3, hf không có `--dry-run` hoặc `--help` lỗi, engine `tcp://` (trong context hoặc `DOCKER_HOST`), engine không trả lời trong 10 s, `docker context inspect` lỗi (không bị gọi là "không nằm trên máy này"), context hoặc host đổi giữa lúc liệt kê và lúc trả lời "y" (không prune gì), mọi lệnh tới engine mang `--context` của context đã đọc, tên context có khoảng trắng, `docker system df` lỗi sau khi prune (không tính là đã giải phóng), engine không trả lời, output `docker system df` lạ, không có gì để xoá, thiếu lệnh, thiếu thư mục; Quick optimize không gọi bốn lệnh đó, cũng không gọi pnpm và go; đổi đơn vị và giới hạn thời gian. Đường dẫn cache có khoảng trắng, dấu nháy, tiếng Việt và tiếng Trung.
- Chưa kiểm được ở đâu: uv, bun, hf thật (không có trên máy này); `docker builder prune`/`image prune` thật (không được chạy trên máy này); macOS khác 13.2 và Intel. Đây là công cụ người dùng tự cài, không phụ thuộc chip (INFERENCE).

## Nguồn

- https://docs.astral.sh/uv/concepts/cache/
- https://docs.astral.sh/uv/reference/cli/
- https://docs.astral.sh/uv/reference/policies/platforms/
- https://raw.githubusercontent.com/astral-sh/uv/main/crates/uv-cache/src/lib.rs
- https://bun.com/docs/pm/cli/pm
- https://bun.com/docs/pm/cli/prune.md
- https://bun.com/docs/installation
- https://app.unpkg.com/bun-types@1.3.14/files/docs/pm/cli/pm.mdx
- https://huggingface.co/docs/huggingface_hub/guides/manage-cache
- https://huggingface.co/docs/huggingface_hub/package_reference/environment_variables
- https://docs.docker.com/engine/manage-resources/contexts/
