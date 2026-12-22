# Mô hình AI và dữ liệu agent: báo dung lượng, xóa bằng lệnh của chính công cụ

- Ngày kiểm tra: 2026-12-10. Phạm vi: Dọn dẹp › Mô hình AI (`src/screens/clean_ai.sh`, các hàm `ai_*`), mục mới ở cuối nhóm 5.
- Phương pháp: đọc tài liệu và mã nguồn chính chủ (URL bên dưới), chạy vài lệnh **chỉ đọc** trên máy kiểm tra (Apple silicon, **macOS 13.2**, có pin, không sudo), và một test `kind: read` chạy trên lệnh giả (`tests/cases/aimodels.sh`). Không chạy lệnh xóa thật nào.
- Quy ước: **FACT** = đã thấy trực tiếp (URL, mã nguồn hoặc output trên máy kiểm tra). **INFERENCE** = suy luận. **UNKNOWN** = chưa đủ bằng chứng, kèm cách kiểm tra.
- **Quyết định của lead (ràng buộc):** xóa mô hình không hoàn tác được: màn hình nói điều đó trước, mặc định không chọn gì, và chỉ dùng lệnh xóa của chính công cụ khi bản review nêu có lệnh đó.

---

## 1. Ollama

**FACT**
- Lệnh xóa: `ollama rm <model>`; liệt kê: `ollama ls`. https://docs.ollama.com/cli
- Mã nguồn `cmd/cmd.go` (nhánh main): lệnh `rm` là `Use: "rm MODEL [MODEL...]"`, có `PreRunE: checkServerHeartbeat`; `list` (alias `ls`) cũng có `PreRunE: checkServerHeartbeat`. `checkServerHeartbeat` gọi `client.Heartbeat`; khi lỗi chứa `" refused"` hoặc `"could not connect"` thì gọi `startApp`. `DeleteHandler` xóa lần lượt từng tên và **dừng ở lỗi đầu tiên** (các mô hình xóa trước đó vẫn bị xóa), in `deleted '<tên>'`. `ListHandler` in bảng cột `NAME`, `ID` (12 ký tự đầu của digest), `SIZE` (`format.HumanBytes`, hoặc `-` cho mô hình đám mây), `MODIFIED`. https://raw.githubusercontent.com/ollama/ollama/main/cmd/cmd.go (reviewer đọc 2026-12-09; đọc lại qua bản tóm tắt tự động 2026-12-10).
- Theo reviewer (FACT của reviewer, `cmd/start_darwin.go`): `startApp` trên macOS chạy `/usr/bin/open -j -a <Ollama.app> --args --fast-startup` khi lệnh `ollama` là liên kết vào Ollama.app. Nghĩa là chỉ việc **dò** bằng `ollama ls` cũng có thể mở app Ollama.
- `api/client.go`: `Version` là `GET /api/version`, trả JSON có trường `"version"`; `Heartbeat` là `HEAD /`. https://raw.githubusercontent.com/ollama/ollama/main/api/client.go
- `envconfig/config.go` (qua bản tóm tắt tự động): `Host()` mặc định `http`, `127.0.0.1`, cổng `11434`; không có `://` thì là `http`; `http://` đổi cổng mặc định thành 80, `https://` thành 443; phần sau `/` đầu tiên là đường dẫn, và `api/client.go` ghép mọi lời gọi vào sau nó (`c.base.JoinPath`); `ollama.com` thành `https://ollama.com:443`. `Models()` trả `OLLAMA_MODELS` nếu có, không thì `~/.ollama/models`. https://raw.githubusercontent.com/ollama/ollama/main/envconfig/config.go
- Tài liệu FAQ: app Ollama trên macOS đọc biến môi trường đặt bằng `launchctl setenv`. https://docs.ollama.com/faq
- Máy kiểm tra: không có `ollama`; `curl -s -m 1 http://127.0.0.1:11434/api/version` trả mã 7 (bị từ chối) trong vài mili giây; `launchctl getenv OLLAMA_MODELS` với biến chưa đặt in rỗng và trả 0.

**Quyết định**
- Mở màn hình **không bao giờ** chạy lệnh `ollama`: chỉ hỏi server bằng `curl --noproxy '*' -s -m 2 <địa chỉ>/api/version` và cần thấy `"version"` trong câu trả lời. `--noproxy` để biến proxy không đưa yêu cầu localhost đi nơi khác.
- Server không trả lời: dòng bị làm mờ ("Ollama chưa chạy"), kèm câu "hãy mở Ollama rồi quay lại: macopt không tự khởi động nó". Dung lượng thư mục vẫn được đo bằng `du`.
- `OLLAMA_HOST` được đọc theo đúng các dạng trên, nhưng chỉ chấp nhận máy này: không có host, `127.0.0.1`, `localhost`, `[::1]` hoặc `0.0.0.0` (đổi thành `127.0.0.1`). Mọi host khác, có đường dẫn sau host (thứ trả lời ở đó có thể chuyển tiếp sang máy khác), hoặc dạng macopt không nhận ra (scheme khác, cổng ngoài 1–65535, ký tự lạ), làm mờ dòng ("OLLAMA_HOST không rõ là máy này") và không hỏi gì: không được xóa mô hình trên máy khác trong khi đo một thư mục ở máy này.
- `ollama ls` và `ollama rm` nhận đúng địa chỉ vừa trả lời, qua `OLLAMA_HOST`: client dùng `http.DefaultClient` của Go, không bao giờ đưa `localhost` và địa chỉ loopback qua `HTTP_PROXY`, nhưng có đưa `0.0.0.0` (`useProxy`, https://raw.githubusercontent.com/golang/net/master/http/httpproxy/proxy.go).
- Thư mục: `OLLAMA_MODELS` của shell, rồi `launchctl getenv OLLAMA_MODELS`, rồi `~/.ollama/models`; chỉ nhận đường dẫn bắt đầu bằng `/`.
- Chỉ sau khi người dùng chọn dòng Ollama mới chạy `ollama ls` (giới hạn 60 s). Dòng đầu phải là `NAME ID SIZE…`, mỗi tên phải khớp `^[A-Za-z0-9][A-Za-z0-9._:/-]*$`; khác thế thì macopt nói không hiểu và không xóa gì. Cột SIZE `-` hiện là "mô hình đám mây, không có tệp trên máy".
- Mỗi mô hình một lệnh `ollama rm <tên>` (vì `rm` dừng ở lỗi đầu tiên). **Trước mỗi lệnh** hỏi lại `/api/version`; server đã tắt thì dừng, không chạy thêm lệnh `ollama` nào (nó sẽ mở app), báo lỗi. Sau mỗi `rm` thành công, đọc lại `ollama ls` (cũng chỉ khi server còn trả lời): tên còn trong danh sách là thất bại.
- Kết quả là `du` của thư mục trước/sau, không cộng cột SIZE: các mô hình dùng chung lớp (INFERENCE từ cách Ollama lưu blob theo digest), nên thư mục có thể giảm ít hơn. Thư mục là liên kết hoặc không có thì không đo, thẻ kết quả nói rõ. `du` chỉ đọc được một phần thư mục thì số trước/sau có dấu `≥` và thẻ kết quả nói phần đã giải phóng chỉ là ước tính.

**UNKNOWN**
- Hành vi thật của `ollama ls`/`ollama rm` trên Mac có Ollama (máy này không có): bản cài bằng Homebrew (không phải liên kết vào Ollama.app) có mở app hay trả lỗi. macopt tránh câu hỏi này bằng cách không chạy `ollama` khi server không trả lời.
- Vẫn còn một khe nhỏ: server tắt **giữa** lần hỏi HTTP và lệnh `ollama` ngay sau đó. Khi ấy `ollama` có thể mở app (không xóa gì thêm). Cách kiểm tra: Mac có Ollama, tắt server trong lúc xóa.
- Khi `OLLAMA_MODELS` của shell khác với biến launchd, server đang chạy dùng cái nào phụ thuộc vào cách nó được khởi động; macopt ưu tiên biến của shell (INFERENCE: server chạy bằng `ollama serve` từ shell này thừa hưởng nó).

## 2. Hugging Face (`hf cache rm`)

**FACT** (https://huggingface.co/docs/huggingface_hub/guides/manage-cache, bản v2.6.0)
- "Use `hf cache rm` to permanently delete repositories or revisions from your cache"; nhận một hay nhiều ID dạng `model/bert-base-uncased`, `dataset/glue` hoặc hash revision; `--dry-run` để xem trước ("Dry run: no files were deleted."), `--yes` để bỏ câu hỏi, `--cache-dir PATH` cho thư mục khác mặc định.
- "If a revision is not found in the cache, it will be silently ignored."
- `hf cache ls` in bảng `ID SIZE LAST_ACCESSED LAST_MODIFIED REFS`, một dòng gạch ngang, các dòng repo, rồi dòng `Found N repo(s)…`; có `--cache-dir`, `--sort`, `--format json`, `-q`.
- Mã nguồn `huggingface_hub` (đọc 2026-12-22 ở nhiều thẻ từ v1.0.0 đến v2.8.0, không phải mọi thẻ; `cli/cache.py`, `cli/_output.py`, `cli/_cli_utils.py`, `utils/_terminal.py`, `utils/_detect_agent.py`): `cache rm` có `--dry-run`, `--yes`, `--cache-dir` ngay từ 1.0.0. Dòng `Found…` được in đậm bằng mã màu **cả khi ghi vào pipe**, trừ khi có `NO_COLOR`; từ 1.11 dòng kết quả của `cache rm` cũng có màu và bắt đầu bằng `✓ `. Từ 1.11 có `--format auto|human|agent|json|quiet`; `auto` thành `agent` khi một biến môi trường cho biết hf được một agent AI chạy (bản mới lấy danh sách biến từ `huggingface.co/api/agent-harnesses`). `agent` in `id<TAB>size<TAB>last_accessed<TAB>…`, không có dòng gạch ngang, không cắt ID; `human` cắt mỗi ô ở 35 ký tự (1.11 đến 1.16), từ 1.18 cắt theo chiều rộng màn hình. Trước 1.11 `--format` không có `agent` hay `human`, và bảng không cắt ID; giá trị không có bị từ chối với mã 2 (`UsageError` của click). Thư mục rỗng: "No results found." từ 1.11, "No cached repositories found." trước đó.
- Thư mục repo là `models--<org>--<name>`, `datasets--…`, `spaces--…`; với blob Xet dùng chung, blob thật nằm ở `<CACHE_DIR>/blobs/…` và repo chỉ giữ liên kết. "Per-repo sizes stay logical, so a shared file is counted for every repo that uses it."
- Thứ tự thư mục và biến `HF_HUB_DISABLE_UPDATE_CHECK=1`: xem `dev_caches.md` §3 (cùng hàm `dc_hf_dir` của Cache công cụ lập trình).
- Máy kiểm tra: không có `hf` hay `huggingface-cli`.

**Quyết định**
- Dòng chỉ được đề nghị khi `hf cache rm --help` có cả `--dry-run`, `--yes` và `--cache-dir` (`task_run` nối stdin vào `/dev/null` nên bắt buộc `--yes`); khác thế là "phiên bản quá cũ".
- Thư mục giống hệt Cache công cụ lập trình (`dc_hf_dir`, tách ra từ `dc_read`), và được truyền bằng `--cache-dir` cho cả `ls`, `rm --dry-run` và `rm --yes`: thư mục hiển thị, đo và bị xóa là một.
- Danh sách lấy từ `hf cache ls` (giới hạn 120 s), không tự dò thư mục: với blob dùng chung, `du` từng thư mục repo chỉ đo liên kết. Hỏi bằng `--format agent`; mã 2 (hf trước 1.11) thì hỏi lại không có tùy chọn đó, với `NO_COLOR=1`. Cần thấy dòng tiêu đề `id<TAB>size`, hoặc `ID SIZE` và dòng gạch ngang, rồi mỗi ID khớp `^[a-z]+/[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)?$`; khác thế thì không xóa gì. Cột SIZE hiện như hf in.
- Trước câu hỏi: in kết quả `hf cache rm <ID…> --dry-run --cache-dir <thư mục>` (tối đa 20 dòng, ký tự điều khiển bị bỏ, ngắt dòng theo chiều rộng; còn dòng nào bị bỏ thì nói còn bao nhiêu dòng). Dry run lỗi thì dừng, không hỏi.
- Sau `--yes`: đọc lại `hf cache ls`; ID còn đó là thất bại (vì hf bỏ qua ID không tìm thấy mà vẫn trả 0). Kết quả là `du` cả thư mục trước/sau, không cộng cột SIZE. Dòng của chính hf "Deleted … freed …" (tài liệu in: "Deleted 1 repo(s) and 1 revision(s); freed 1.9G."; từ 1.11 có `✓ ` ở trước) được hiện cạnh số `du`, không cộng vào nhau.

**UNKNOWN**
- `hf` thật chưa được chạy: các điều trên lấy từ mã nguồn, không phải từ output. Bản sau 2.8.0 có đổi danh sách `agent` hay không; không có tiêu đề hoặc ID lạ thì macopt nói "không hiểu" và không xóa gì.

## 3. Chỉ báo dung lượng: PyTorch Hub, Whisper, LM Studio, Hugging Face Xet

**FACT**
- PyTorch Hub: thư mục `$TORCH_HOME/hub`, mặc định `$XDG_CACHE_HOME/torch/hub` hoặc `~/.cache/torch/hub`; không có lệnh xóa. https://docs.pytorch.org/docs/2.15/hub.html
- Whisper: `download_root` mặc định `os.path.join(os.getenv("XDG_CACHE_HOME", default), "whisper")` với default `~/.cache`. https://raw.githubusercontent.com/openai/whisper/main/whisper/__init__.py
- LM Studio CLI (`lms`) không có lệnh xóa (chat/get/import/load/unload/ls/ps…). https://lmstudio.ai/docs/cli. Trang tải mô hình chỉ nói đổi thư mục ở "My Models", không nêu đường dẫn. https://lmstudio.ai/docs/app/basics/download-model
- Hugging Face Xet: thư mục `xet` (mặc định `~/.cache/huggingface/xet`, đổi bằng `HF_XET_CACHE`) chứa shard và dữ liệu tải lên; tài liệu viết có thể "simply remove the `xet` cache entirely". https://huggingface.co/docs/huggingface_hub/guides/manage-cache

**Quyết định**
- Các mục này chỉ được đo (`du -skP`, liên kết không đi theo) và kèm cách xóa; macopt không xóa.
- LM Studio: `~/.lmstudio/models` rồi `~/.cache/lm-studio/models` (chỉ nguồn thứ ba): hiện thư mục đầu tiên tồn tại, cả hai khi không có cái nào, và ghi "thư mục mặc định; nếu đã chuyển, LM Studio cho biết ở My Models".
- Xet: `HF_XET_CACHE`, không thì `HF_HOME/xet`, không thì `XDG_CACHE_HOME/huggingface/xet` hoặc `~/.cache/huggingface/xet`. Việc theo `HF_HOME` là INFERENCE (tài liệu chỉ nêu mặc định và `HF_XET_CACHE`).
- Chữ trên màn hình không gọi các thư mục này là "cache" (ngoài tên lệnh `hf cache …`): mô hình và dữ liệu agent không phải thứ tự sinh lại không tốn gì.

## 4. Claude Code và Codex

**FACT** (https://code.claude.com/docs/en/claude-directory)
- `~/.claude/projects/` chứa bản ghi hội thoại và auto memory; bản ghi `projects/<project>/<session>.jsonl` và `file-history/<session>/` bị Claude Code tự xóa khi cũ hơn `cleanupPeriodDays` (mặc định 30 ngày); auto memory (`projects/<project>/memory/`) không bị đợt dọn này xóa.
- `claude purge` xóa của một dự án: bản ghi và auto memory, `tasks/`, `debug/`, `file-history/` theo phiên, các dòng lời nhắc khớp trong `history.jsonl`, mục của dự án trong `~/.claude.json`; "Before v2.1.288, the command was `claude project purge`"; `--dry-run` chỉ in kế hoạch; khi xóa thật nó hỏi "… This can't be undone. [y/N]". Bỏ đường dẫn thì nó cho chọn dự án trong danh sách tương tác.
- `CLAUDE_CONFIG_DIR` đổi thư mục `~/.claude`.
- Máy kiểm tra: `claude` có; `claude purge --help` chạy được (khoảng 0,1 s), in mô tả và các cờ `--all`, `--dry-run`, `-i`, `-y`.
- Codex: trang cấu hình nêu `history.jsonl` và các tùy chọn `history.max_bytes`/`persistence`. https://learn.chatgpt.com/docs/config-file/config-advanced.md
- Codex có lệnh xóa phiên: `codex delete <SESSION>` ("Permanently delete a saved interactive session by session ID or session name") và `/delete` ("Permanently delete the current session"), từ bản 0.140.0 (2026-06-15). Đọc 2026-12-22. https://learn.chatgpt.com/docs/developer-commands.md?surface=cli, https://github.com/openai/codex/releases/tag/rust-v0.140.0

**Quyết định**
- Claude Code: chỉ in tổng dung lượng `projects` và `file-history` (tên thư mục con mã hóa đường dẫn dự án nên không in), nói rõ đó không phải rác, và chỉ khi `claude purge --help` là trợ giúp của `claude purge` và có `--dry-run` (giới hạn 10 s) mới in `$ claude purge <thư mục dự án> --dry-run` cùng danh sách những gì lệnh thật xóa và rằng không hoàn tác được. Không có lệnh `claude` thì chỉ nói thiếu lệnh (thư mục có thể còn từ bản cài cũ); có `claude` mà trợ giúp không như trên thì nói bản này chưa có `claude purge`. macopt không chạy `claude purge`.
- Codex: đo `${CODEX_HOME:-~/.codex}/sessions` và `archived_sessions` (bố cục chỉ nguồn cộng đồng, UNKNOWN), nêu `codex delete <phiên>` và `/delete` cùng bản đầu tiên có chúng, nói không hoàn tác được; macopt không chạy.

## 5. Không hoàn tác, không lưu gì

- `ollama rm` và `hf cache rm` xóa hẳn; mô hình phải tải lại. Màn hình nói điều đó trên màn hình chính, trên danh sách chọn và ngay trước câu hỏi `y`. Không có gì được chọn sẵn.
- Không lưu giá trị nào (`saved.tsv` không bị chạm), nên Put everything back và `uninstall.sh` không có gì để biết. Quick optimize không có mục này. Mỗi lần xóa có một dòng History (`K_act_run`); trả lời khác `y` không ghi History.
- Không sudo: mọi lệnh chạy dưới người dùng, ngoài mọi dự án, stdin `/dev/null` (`dc_in`).

## 6. Thử trên máy này và còn lại cho CI hoặc Mac khác

- `tests/cases/aimodels.sh` (`kind: read`), mọi lệnh có thể thay đổi thứ gì đều là lệnh giả (`curl`, `ollama`, `hf`, `claude`, `launchctl`). Kiểm: mở màn hình không chạy `ollama`, chỉ `curl --noproxy` tới `127.0.0.1:11434`, `hf cache rm --help`, `claude purge --help`; xóa hai mô hình bằng hai lệnh `ollama rm`, đọc lại sau mỗi lệnh, mô hình không chọn còn nguyên; cảnh báo hiện ít nhất ba lần trước `y`; "n", câu trả lời sai, Enter trống trên danh sách và Quay lại không xóa gì, không ghi History; thư mục có phần không đọc được thì dung lượng hiện là tối thiểu (`≥`); `rm` trả 0 mà mô hình vẫn còn → thất bại; `rm` lỗi → mã thoát của nó, mô hình chọn sau vẫn được thử; server tắt sau khi liệt kê → không chạy `ollama` nữa; danh sách sai tiêu đề, tên bắt đầu bằng `-`, lệnh liệt kê lỗi, danh sách rỗng; Ollama chưa chạy, `OLLAMA_HOST` là máy khác, thiếu lệnh `ollama`/`hf`; 12 dạng `OLLAMA_HOST`; `ollama` nhận đúng địa chỉ đã trả lời khi `OLLAMA_HOST=0.0.0.0`; thư mục có khoảng trắng, dấu nháy, tiếng Việt, tiếng Trung; biến launchd; đường dẫn tương đối; thư mục là liên kết; Hugging Face trong `HF_HOME` có ký tự lạ (dry run rồi `--yes` cùng `--cache-dir`, không kiểm tra cập nhật, không sót mã màu), hf trước 1.11 (hỏi lại không có `--format`, câu riêng khi thư mục rỗng), dry run lỗi, ID bị bỏ qua, danh sách không có tiêu đề, `rm` thiếu `--yes`; Claude Code không có `purge`, hoặc in một trang trợ giúp không phải của `purge`; không có lệnh `claude` (nói thiếu lệnh, không nói phiên bản cũ); server tắt ngay sau khi mở màn hình (không chạy `ollama` nào) hoặc ngay sau một `rm` (không đọc lại bằng `ollama ls`); cảnh báo nằm giữa danh sách sẽ xóa (hoặc dry run của hf) và câu hỏi `y`; dry run lỗi rồi gõ `y` vẫn không hỏi, không `--yes`; dòng hf có ID không phải `loại/tên`; 12 mô hình tên dài ở 50 cột không dòng nào tràn, tên thứ 12 còn nguyên; dry run dài: 20 dòng rồi số dòng còn lại; dòng "freed" của hf hiện trên kết quả; thư mục có phần không đọc được thì số trước/sau có `≥`; thư mục lấy từ `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `TORCH_HOME`, `HF_XET_CACHE`, `XDG_CACHE_HOME`; không chữ nào của màn hình gọi là cache.
- Đã làm hỏng tính năng năm cách (dò server bằng `ollama ls`; bỏ bước đọc lại; bỏ `--cache-dir` khỏi `hf cache rm --yes`; bỏ lần hỏi server trước mỗi `rm`; Enter trống chọn tất cả): mỗi lần test đều thất bại. Bản review độc lập làm thêm bảy cách hỏng qua `t.sh`; sáu cách lúc đầu lọt test (dry run lỗi vẫn hỏi, bỏ hỏi server trước `ollama ls` và khi đọc lại, bỏ kiểm ID của hf, bỏ cảnh báo ngay trước `y`, bỏ qua các biến thư mục); test đã được bổ sung và sáu cách đó, cùng hai cách mới (nói "chưa có `claude purge`" khi không có lệnh `claude`; ngắt tên ở `W - 7` cho mọi số), chạy lại qua `t.sh`: cách nào cũng làm test thất bại. Năm cách đầu ở trên chạy bằng bộ chạy riêng của người làm, không qua `t.sh`.
- Màn hình tiếng Anh, Việt, Trung ở 50 và 78 cột (mọi trạng thái trên, đo bằng `tools/width.py`): không dòng nào tràn.
- Chưa kiểm được: Ollama, `hf`, LM Studio, PyTorch, Whisper, Codex thật (không có trên máy này); một lần xóa thật; macOS khác 13.2; Intel. Phần đo không phụ thuộc chip hay bản macOS (INFERENCE: chỉ `du`, `curl`, `launchctl getenv`).

## Nguồn

- https://docs.ollama.com/cli
- https://docs.ollama.com/faq
- https://raw.githubusercontent.com/ollama/ollama/main/cmd/cmd.go
- https://raw.githubusercontent.com/ollama/ollama/main/cmd/start_darwin.go (qua reviewer B5)
- https://raw.githubusercontent.com/ollama/ollama/main/api/client.go
- https://raw.githubusercontent.com/ollama/ollama/main/envconfig/config.go
- https://raw.githubusercontent.com/golang/net/master/http/httpproxy/proxy.go
- https://huggingface.co/docs/huggingface_hub/guides/manage-cache
- https://github.com/huggingface/huggingface_hub/tree/v2.8.0/src/huggingface_hub/cli
- https://docs.pytorch.org/docs/2.15/hub.html
- https://raw.githubusercontent.com/openai/whisper/main/whisper/__init__.py
- https://lmstudio.ai/docs/cli
- https://lmstudio.ai/docs/app/basics/download-model
- https://code.claude.com/docs/en/claude-directory
- https://learn.chatgpt.com/docs/config-file/config-advanced.md
- https://learn.chatgpt.com/docs/developer-commands.md?surface=cli
