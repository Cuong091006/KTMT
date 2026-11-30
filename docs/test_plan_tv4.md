# KẾ HOẠCH KIỂM THỬ (TEST PLAN) — THÀNH VIÊN 4 (VERIFICATION LEAD)

**Dự án:** Thiết kế & Mô phỏng bộ điều khiển DMA (DMA Controller) trên Verilog
**Người lập:** Thành viên 4 — Trưởng nhóm kiểm thử
**Phiên bản:** 1.6 (30/11/2026 — siết TC-TOP-11…13: bus monitor + lính canh + đếm giao dịch, kiểm chứng ngược bằng 3 đột biến RTL)
**Ngày lập:** 24/11/2026 · **Cập nhật:** 30/11/2026

---

## 1. Mục tiêu kiểm thử

1. Xác nhận `dma_fsm` (TV1) tuân thủ đúng sơ đồ chuyển trạng thái và Moore outputs.
2. Xác nhận khối thanh ghi (TV2) đọc/ghi đúng memory map và xử lý cờ ngắt/`done` đúng đặc tả.
3. Xác nhận khối datapath (TV3) truyền dữ liệu chính xác, cập nhật địa chỉ đúng, handshake `mem_ready` đúng.
4. Xác nhận tích hợp top-level `dma_controller` hoạt động đúng khi ghép với CPU, RAM, Arbiter, Ngoại vi giả lập.
5. Phát hiện sớm lỗi biên (corner case) trước khi TV5 tổng hợp (synthesis).

## 2. Phạm vi

| Trong phạm vi | Ngoài phạm vi |
|:---|:---|
| Unit test FSM (`tb_dma_fsm.v`) | Tổng hợp, đo area/timing (TV5) |
| Integration test top (`tb_dma_top.v`) | Kiểm thử trên FPGA thật |
| Dummy models: RAM, CPU, Arbiter, Ngoại vi | Giao thức bus chuẩn (AXI/APB) đầy đủ |
| Kiểm tra khớp port RTL ↔ Testbench | Đo công suất, kiểm thử DFT/scan |

## 3. Môi trường kiểm thử

| Thành phần | Giá trị |
|:---|:---|
| Trình mô phỏng chính | Icarus Verilog 12.0 (`iverilog -g2005-sv`) |
| Trình mô phỏng thay thế | ModelSim (`vlog` / `vsim -c`) |
| Xem dạng sóng | GTKWave (file `.vcd`) |
| Ngôn ngữ | Verilog-2001 + một phần SystemVerilog (`$clog2`) |
| Clock | `CLK_PERIOD = 10 ns` (100 MHz) |
| Thư mục nguồn | `src/`, `tb/testbench/`, `tb/dummy models/`, `sim/` |

**Lệnh chạy:**

```bash
# Unit test FSM
iverilog -g2005-sv -o sim_fsm.vvp src/dma_fsm.v tb/testbench/tb_dma_fsm.v
vvp sim_fsm.vvp

# Integration test top-level
iverilog -g2005-sv -o sim_top.vvp \
    src/dma_controller.v src/dma_fsm.v src/dma_reg.v src/dma_datapath.v \
    "tb/dummy models/dummy_ram.v" "tb/dummy models/dummy_arbiter.v" \
    "tb/dummy models/dummy_cpu.v" "tb/dummy models/dummy_peripheral.v" \
    tb/testbench/tb_dma_top.v
vvp sim_top.vvp
```

Hoặc bấm 1-click: `sim/run_fsm_sim.bat`, `sim/run_top_sim.bat`.

## 4. Chiến lược kiểm thử

- **Self-checking testbench:** mọi testcase so sánh giá trị thực tế với giá trị kỳ vọng và tự đếm PASS/FAIL, không cần đọc log bằng mắt.
- **White-box cho FSM:** testbench tham chiếu trực tiếp `uut.state` để kiểm tra trạng thái (ràng buộc: TV1 không được đổi tên biến `state`).
- **Black-box cho top-level:** chỉ dùng giao diện CPU (ghi/đọc thanh ghi) và chân `dreq`/`dack`/`intr` — không can thiệp tín hiệu nội bộ.
- **Kiểm tra chéo bằng 2 công cụ:** Icarus Verilog (mô phỏng event-driven chuẩn) và script Python (`sim/simulate_fsm_python.py`, mô phỏng cycle-accurate độc lập) để phát hiện lỗi do công cụ hoặc do hiểu sai đặc tả.
- **Kiểm tra khớp port tự động:** `sim/verify_syntax.py` đối chiếu toàn bộ cổng khi instantiate, chống lỗi tích hợp giữa 3 người làm RTL.
- **Bus monitor + lính canh:** `tb_dma_top.v` có khối giám sát bắt `mem_addr` tại đúng chu kỳ `mem_ready=1` (địa chỉ RAM **thực sự** phục vụ) và task `guard_set`/`guard_check` đặt 2 word lính canh trước/sau vùng đích; `dummy_ram` thêm `poke_word`/`peek_word` để ghi/đọc 1 word theo địa chỉ byte. Nhờ đó testcase căn lề kiểm được **hành vi**, không chỉ so dữ liệu.
- **Kiểm chứng ngược testcase (mutation check):** 3 testcase căn lề còn được chạy trên bản copy `dma_datapath.v` đã cố tình làm sai (làm tròn SRC, ghi lệch −4, truyền thừa 1 word) để chắc chúng **bắt được lỗi**, không chỉ PASS trên RTL đúng — xem §5.2.1.

## 5. Danh sách testcase

### 5.1. Unit test FSM — `tb/testbench/tb_dma_fsm.v`

| ID | Mục đích | Kích thích | Kỳ vọng | Kết quả |
|:---|:---|:---|:---|:---:|
| TC-FSM-01 | Reset bất đồng bộ | `rst_n=0` | State = IDLE, mọi output = 0 | PASS |
| TC-FSM-02 | Giữ IDLE khi thiếu điều kiện | `dreq=1, dma_en=0` và ngược lại | State = IDLE | PASS |
| TC-FSM-03 | Kích hoạt DMA | `dreq=1, dma_en=1` | → REQ_BUS, `bus_req=1`, `dma_busy=1` | PASS |
| TC-FSM-04 | Chờ cấp bus | `bus_grant=0` trong 4 chu kỳ | Giữ REQ_BUS, `bus_req=1` | PASS |
| TC-FSM-05 | Nhận bus grant | `bus_grant=1` | → TRANSFER, `start_transfer=1` | PASS |
| TC-FSM-06 | Duy trì truyền | `transfer_done=0` trong 6 chu kỳ | Giữ TRANSFER, `start_transfer=1` | PASS |
| TC-FSM-07 | Hoàn tất truyền | `transfer_done=1` | → DONE, `dack=1`, `dma_done=1`, `bus_req=0` | PASS |
| TC-FSM-08 | Tự hồi phục | Sau 1 chu kỳ ở DONE | → IDLE, mọi output = 0 | PASS |
| TC-FSM-09 | Truyền liên tiếp lần 2 | Kích hoạt lại ngay | Đi đủ REQ_BUS → TRANSFER → DONE → IDLE | PASS |
| TC-FSM-10 | Reset giữa lúc truyền | `rst_n=0` khi đang TRANSFER | Về IDLE ngay, phục hồi ổn định | PASS |

**Tổng: 16/16 bước kiểm tra PASS (0 FAIL) — Icarus Verilog 12.0.**

### 5.2. Integration test top-level — `tb/testbench/tb_dma_top.v`

| ID | Mục đích | Kích thích | Kỳ vọng | Kết quả |
|:---|:---|:---|:---|:---:|
| TC-TOP-01 | Đọc/ghi thanh ghi cấu hình | Ghi/đọc SRC, DST, LEN | Giá trị đọc lại khớp | PASS |
| TC-TOP-02 | Truyền 1 word | SRC=0x10 → DST=0x80, LEN=1 | Dữ liệu khớp, có `intr` | PASS |
| TC-TOP-03 | Truyền burst 8 words | SRC=0x100 → DST=0x200, LEN=8 | 8/8 word khớp, có `intr` | PASS |
| TC-TOP-04 | **Biên: LEN = 0** | LEN=0, Enable+IRQ, `dreq=1` | Không copy word nào (DST giữ sentinel); `dma_en` tự xóa; `intr_pending` (bit 3) = 1; `intr` = 1 theo đặc tả khối thanh ghi TV2 (§6.6: đặc tả gốc không quy định) | PASS |
| TC-TOP-05 | **Biên: RAM trễ READ_LATENCY=3** | Truyền 4 words qua RAM chậm | Dữ liệu khớp, `intr` đúng, handshake `mem_ready` đúng | PASS |
| TC-TOP-06 | **Biên: tắt/bật ngắt** | `ctrl[1]=0`, LEN=2; sau khi xong ghi `ctrl[1]=1` | Dữ liệu đúng, cờ Done (bit 3) bật, `intr`=0; bật `irq_en` thì `intr` lên 1 ngay | PASS |
| TC-TOP-07 | **Biên: back-to-back** | 2 lần truyền liên tiếp | Cả 2 lần đều hoàn tất, không treo | PASS |
| TC-TOP-08 | **Biên: ghi khi `busy=1`** | Giữa burst 4 word, CPU ghi LEN=0, SRC=0xFFFF0000, CTRL=0 | Mọi lệnh ghi bị bỏ qua; burst vẫn đủ 4 word + `intr`; đọc lại SRC=0xC00, LEN=4 | PASS |
| TC-TOP-09 | **Biên: EN trước, LEN sau** | Bật EN khi LEN=0, 3 chu kỳ sau mới ghi LEN=4, rồi mới `dreq=1` | Truyền đủ 4 words và vẫn phát `intr` (ghi LEN được vì FSM còn IDLE) | PASS |
| TC-TOP-10 | **Biên: reset giữa phiên** | `rst_n=0` trong 3 chu kỳ rồi thả | SRC/DST/LEN/CTRL = 0, `intr`=0, `bus_req`=0, `dack`=0 | PASS |
| TC-TOP-11 | **Biên: SRC lệch 4 byte** | SRC=0x102, DST=0x200, LEN=2, sentinel 0x108 | (1) bus nhận đúng **0x102, 0x106** — DUT **không** tự làm tròn; (2) đúng 2 lần đọc / 2 lần ghi; (3) 4 word quanh vùng đích vẫn là lính canh; (4) 2 word dữ liệu khớp, SRC đọc lại = 0x102 | PASS |
| TC-TOP-12 | **Biên: DST lệch 4 byte** | SRC=0x300, DST=0x203, LEN=2, sentinel 0x308 | (1) đúng 2 lần ghi lên bus tại **0x203, 0x207**; (2) word đích 0x200/0x204 khớp dữ liệu; (3) 4 word quanh vùng đích **không bị ghi lan**; (4) DST đọc lại = 0x203 | PASS |
| TC-TOP-13 | **Biên: LEN không là bội số của 4** | LEN=6, SRC=0x500, DST=0x600, sentinel 0x518 | Đúng **6** lần đọc (0x500…0x514) và **6** lần ghi (0x600…0x614) — **không** có word thứ 7; 0x5F8/0x5FC/0x618/0x61C vẫn là lính canh; LEN đọc lại = 6 ⇒ LEN là **số word** | PASS |

**Tổng: 13/13 PASS, 0 FAIL — Icarus Verilog 12.0 (chạy trên `dma_reg` bàn giao của TV2).**

Log xác nhận:

```
--- TEST 4: EDGE CASE - LEN = 0 (Ky vong: khong truyen du lieu) ---
[PASS] TEST 4 THANH CONG: LEN=0 khong copy du lieu, dma_en tu xoa, intr_pending=1 & intr=1!
--- TEST 6: EDGE CASE - Tat ngat (ctrl[1]=0, van phai truyen xong) ---
[PASS] TEST 6 THANH CONG: Co Done bat, du lieu dung, intr=0 khi tat IRQ va bat lai duoc!
--- TEST 8: EDGE CASE - CPU ghi SRC/LEN/CTRL khi busy=1 (phai bi bo qua) ---
[PASS] TEST 8 THANH CONG: burst 4 words tron ven, ghi khi busy bi bo qua!
--- TEST 9: EDGE CASE - Bat EN khi LEN=0 roi moi ghi LEN=4 (phai co ngat) ---
[PASS] TEST 9 THANH CONG: LEN ghi sau khi bat EN van truyen du & co ngat!
--- TEST 10: EDGE CASE - Reset he thong (moi thanh ghi & intr ve 0) ---
[PASS] TEST 10 THANH CONG: Reset xoa sach SRC/DST/LEN/CTRL va intr!
--- TEST 11: EDGE CASE - SRC le 4 byte (SRC=0x102) ---
   [BUS] Doc: 0x00000102, 0x00000106 | Ghi: 0x00000200, 0x00000204 (2 doc / 2 ghi)
[PASS] TEST 11: DUT phat dia chi le 0x102/0x106 len bus, ghi 0x200/0x204, khong ghi lan, SRC giu 0x102!
--- TEST 12: EDGE CASE - DST le 4 byte (DST=0x203) ---
   [BUS] Doc: 0x00000300, 0x00000304 | Ghi: 0x00000203, 0x00000207 (2 doc / 2 ghi)
[PASS] TEST 12: DUT ghi dia chi le 0x203/0x207, word dich 0x200/0x204 dung, khong ghi lan, DST giu 0x203!
--- TEST 13: EDGE CASE - LEN=6 khong phai boi so cua 4 ---
   [BUS] Doc 6 lan: 0x00000500..0x00000514 | Ghi 6 lan: 0x00000600..0x00000614
[PASS] TEST 13: LEN=6 = 6 word (doc 0x500..0x514, ghi 0x600..0x614), khong ghi lan sang 0x618!
...
   Tong so Testcases : 13
   So Test PASS      : 13
   So Test FAIL      : 0
```

### 5.2.1. Review & siết lại 3 testcase căn lề (TC-TOP-11…13) — 30/11/2026

**Vấn đề của bản đầu tiên (đã sửa):** cả 3 testcase chỉ so dữ liệu giữa vùng nguồn và vùng đích **bên trong `dummy_ram`**, mà `dummy_ram` đánh địa chỉ theo word (`mem_addr[11:2]`) nên tự bỏ 2 bit thấp. Hệ quả: “DUT phát địa chỉ lệch 0x102 lên bus” và “DUT tự làm tròn về 0x100” cho ra **cùng một kết quả**, nên testcase PASS kể cả khi RTL làm sai; tương tự, một lỗi ghi **thừa/lan** 1 word cũng không lộ ra. Bản cũ vì thế chỉ ghi nhận lại một giả định, chưa đo được hành vi thật.

**Đã siết bằng 3 cơ chế mới trong `tb_dma_top.v`:**

| Cơ chế | Cài đặt | Bắt được lỗi gì |
|:---|:---|:---|
| Bus monitor | Khối `always @(posedge clk)` ghi `mem_addr` tại đúng chu kỳ `mem_ready=1` (địa chỉ RAM **thực sự** phục vụ) vào `mon_rd_addr[]`/`mon_wr_addr[]`; task `mon_start`/`mon_check_rd`/`mon_check_wr`/`mon_check_count` | DUT tự làm tròn địa chỉ; đọc/ghi lặp hoặc thiếu; địa chỉ nhảy sai (mất word) |
| Lính canh (guard band) | `guard_set`/`guard_check`: 2 word **trước** và 2 word **sau** vùng đích gán mẫu `0x600D_5EED` (không trùng mẫu dữ liệu nào) | Ghi lan sang word lân cận, ghi lệch −4, ghi thừa 1 word |
| Sentinel nguồn + `poke_word`/`peek_word` | `dummy_ram` có thêm 2 task ghi/đọc 1 word theo địa chỉ byte; nguồn đặt sentinel ngay sau vùng cần đọc (`0x108`, `0x308`, `0x518`) | Đọc thừa word (dữ liệu rác sẽ chảy sang đích) |

**Kết quả trên RTL hiện tại: 13/13 PASS**, log bus đo được:

```
--- TEST 11: EDGE CASE - SRC le 4 byte (SRC=0x102) ---
   [BUS] Doc: 0x00000102, 0x00000106 | Ghi: 0x00000200, 0x00000204 (2 doc / 2 ghi)
--- TEST 12: EDGE CASE - DST le 4 byte (DST=0x203) ---
   [BUS] Doc: 0x00000300, 0x00000304 | Ghi: 0x00000203, 0x00000207 (2 doc / 2 ghi)
--- TEST 13: EDGE CASE - LEN=6 khong phai boi so cua 4 ---
   [BUS] Doc 6 lan: 0x00000500..0x00000514 | Ghi 6 lan: 0x00000600..0x00000614
```

⇒ Kết luận đo được (không còn là suy đoán): DUT **phát nguyên địa chỉ lệch** lên bus (0x102/0x106, 0x203/0x207), **không** tự làm tròn và **không** báo lỗi; chỉ `dummy_ram` cắt 2 bit thấp nên dữ liệu rơi đúng word.

**Kiểm chứng ngược (mutation check) — chứng minh test không còn PASS vô nghĩa:** chạy lại TB trên 3 bản **copy** của `dma_datapath.v` trong thư mục tạm (không sửa `src/`):

| Đột biến | Kỳ vọng | Kết quả thật |
|:---|:---:|:---|
| 1. `cur_src_addr <= {TV3_src_addr[31:2], 2'b00}` (tự làm tròn SRC) | TC-TOP-11 FAIL | **FAIL đúng chỗ:** `[SAI] Lan doc #1 tren bus = 0x00000104 (mong doi 0x00000106)`; riêng `du lieu khop=1` ⇒ **chỉ bus monitor bắt được**, bản TB cũ sẽ PASS sai |
| 2. `cur_dst_addr <= TV3_dst_addr - 4` (ghi lệch sang word trước) | TC-TOP-11/12/13 FAIL | **FAIL:** `[GHI LAN] RAM[0x000001FC] TRUOC vung dich bi ghi de = 0xa1a10000` |
| 3. `words_remaining > 1` → `> 0` (truyền thừa 1 word) | TC-TOP-11/12/13 FAIL | **FAIL:** `[SAI] So lan ghi tren bus = 7 (mong doi 6)` + `[GHI LAN] RAM[0x00000618] SAU vung dich bi ghi de = 0xbad00518`; `du lieu khop=1` ⇒ nếu chỉ so dữ liệu thì lỗi **vô hình** |

Sau khi kiểm chứng, cả 3 bản copy đã bị xoá; RTL trong `src/` **không bị sửa** và vẫn đạt 13/13.

**Rủi ro còn lại (cần chốt với nhóm):**

- Phần cứng **không** phát hiện và **không** báo lỗi địa chỉ lệch — cần quy ước phần mềm: **SRC/DST phải căn lề 4 byte** trước khi bật EN. Muốn chặn bằng phần cứng thì `dma_reg` (TV2) phải kiểm tra `cpu_wr_data[1:0] != 0` khi ghi `SRC`/`DST` (ví dụ bật cờ lỗi ở `CTRL_STATUS`) — thuộc phần của TV2, TV4 không tự sửa.
- PASS trên `dummy_ram` **không** chứng minh đúng trên RAM thật: một số RAM trả lỗi bus khi địa chỉ lệch, một số ghi sai word. Đây chính là lý do testcase phải kiểm **địa chỉ trên bus**, không chỉ so dữ liệu.
- `LEN` đang được hiểu là **số word**; nếu đặc tả chốt LEN là số **byte** thì datapath phải chia 4 (hoặc đếm byte) — hiện chưa có cơ chế đó, TC-TOP-13 ghi nhận đúng hành vi hiện tại.

### 5.3. Kiểm tra khớp port — `sim/verify_syntax.py`

| Module | Số cổng | Kết quả |
|:---|:---:|:---:|
| `dma_fsm` | 11 | OK |
| `dma_controller` | 18 | OK |
| `dummy_ram` | 8 | OK |
| `dummy_arbiter` | 4 | OK |
| `dma_reg` | 15 | OK |
| `dma_datapath` | 14 | OK |

Kiểm tra bổ sung:

- **Mục `[7]` — đối chiếu chữ ký cổng với bản bàn giao:** so sánh danh sách cổng (tên + thứ tự) của `src/dma_fsm.v` với bản TV1 và `src/dma_reg.v` với bản TV2 trong `code khác/`. Kết quả: **trùng khớp 100%** (11 cổng / 15 cổng).
- **Mục `[8]` — khoảng cách giao diện datapath:** in ra cổng top-level cần nhưng module `dma_datapath_master` của TV3 không có, và các cổng `dp_*`/FIFO mà TV3 cần thêm. Đây là thông tin `[INFO]` phục vụ §6.5, không phải lỗi của bản mô phỏng.
- Đường dẫn gốc của script được suy ra từ vị trí file (không hard-code `D:\KTMT`), nên chạy được ở máy khác.

## 6. Nhật ký lỗi & đối chiếu bàn giao

### BUG-01 — `LEN = 0` vẫn truyền 1 word

| Trường | Nội dung |
|:---|:---|
| Phát hiện bởi | TC-TOP-04 (`tb/testbench/tb_dma_top.v`) |
| Mức độ | Trung bình (Medium) |
| Module liên quan | `src/dma_datapath.v` (TV3) |
| Mô tả | Khi `TV3_transfer_len = 0`, datapath vẫn thực hiện 1 chu kỳ đọc nguồn + ghi đích rồi mới báo `transfer_done`, khiến 1 word bị copy sang vùng đích (dữ liệu rác). |
| Nguyên nhân | Trong `DP_WRITE_DST`, điều kiện `if (words_remaining > 1)` không xử lý trường hợp ban đầu bằng 0: khối `else` (hoàn tất) chỉ chạy sau khi đã đọc/ghi 1 word. |
| Bằng chứng log | `[FAIL] TEST 4 THAT BAI: LEN=0 nhung intr=1, du lieu bi copy=1` |
| Cách sửa | `src/dma_datapath.v` — trong `DP_IDLE`, tách nhánh `if (TV3_transfer_len == 32'h0)`: không phát `mem_rd_en`/`mem_wr_en`, bật `transfer_done` và sang `DP_DONE` ngay. |
| Kết quả kiểm chứng | Sau khi sửa: TC-TOP-04 PASS (DST giữ sentinel `0xDEAD0000`, 0 word được copy); TC-TOP-02/03/05/06/07 vẫn PASS. |
| Trạng thái | **Đã đóng phần datapath (Fixed)** |

**Phạm vi sửa (cập nhật 30/11/2026):** bản TB cũ còn kỳ vọng "`LEN=0` thì **không** phát ngắt", dựa trên một bản vá tạm trong `dma_reg` của TV4. `dma_reg` mà TV2 bàn giao (`docs/handoff.md`, edge case #1) đặt `intr_pending = 1` ở **mọi** lần `dma_done`, kể cả khi `LEN = 0` (phép truyền đã "kết thúc"). TV4 chấp nhận đặc tả của khối sở hữu (TV2) và viết lại kỳ vọng: `LEN=0` → **không copy dữ liệu**, `dma_en` tự xóa, `intr_pending`=1, `intr`=1 nếu `irq_en`=1. Đây là hành vi đang được kiểm chứng, không còn là lỗi mở.

### BUG-02 — Mất ngắt khi CPU ghi lại LEN trong lúc DMA đang truyền

| Trường | Nội dung |
|:---|:---|
| Phát hiện bởi | Review RTL của TV4 + testbench tạm (sau đó thành TC-TOP-08) |
| Mức độ | Cao (High) — firmware có thể treo vòng poll ngắt |
| Module liên quan | `dma_reg`, `dma_datapath`, `dma_controller` |
| Mô tả (bối cảnh) | Với bản `dma_reg` tự viết của TV4, điều kiện phát ngắt đọc **giá trị sống** của `LEN` tại chu kỳ `dma_done`, trong khi datapath dùng bản đã chốt lúc bắt đầu → ghi `LEN=0` giữa burst làm mất ngắt; bật EN khi `LEN=0` rồi ghi `LEN≠0` sinh ngắt giả. |
| Kết luận sau khi đối chiếu (30/11/2026) | **Không còn khả năng xảy ra với `dma_reg` bàn giao của TV2**, vì khối này **chặn mọi lệnh ghi SRC/DST/LEN/CTRL khi `busy=1`** (đặc tả TV2 §3.4). Giữa burst CPU không thể đổi `LEN`, nên giá trị datapath chốt lúc `start_transfer` luôn trùng giá trị thanh ghi lúc `dma_done`. |
| Xử lý của TV4 | Rút bản vá `TV3_xfer_nonzero` / `TV2_xfer_nonzero` (không khớp chữ ký 15 cổng của TV2, làm top-level không biên dịch được); chuyển TC-TOP-08 thành test **ghi khi `busy=1` bị bỏ qua** — chính là cơ chế loại bỏ lỗi này; giữ TC-TOP-09 (bật EN trước, ghi LEN sau) vì đây là thao tác hợp lệ và phải chạy đúng. |
| Kết quả kiểm chứng | TC-TOP-08 và TC-TOP-09 PASS trên `dma_reg` của TV2; toàn bộ **10/10 PASS**. |
| Trạng thái | **Đã đóng (Closed by design)** — không còn đường kích hoạt lỗi |

### 6.5. Đối chiếu bàn giao TV1 / TV2 / TV3 / TV5

| Thành viên | File nhận được (`code khác/`) | Kết luận đối chiếu | Việc TV4 đã làm |
|:---|:---|:---|:---|
| TV1 | `src/dma_fsm.v` (3 bản: `KTMT-main`, `KTMT-Chinh-TV5`, `KTMT-Duc-3`) | Giống hệt nhau và giống bản TV4 đang dùng: 11 cổng, Moore 4 trạng thái, giữ `bus_req=1` suốt TRANSFER | Dùng nguyên, không sửa; unit test 16/16 PASS |
| TV2 | `src/dma_reg.v` + `docs/{dma_reg_spec,memory_map,handoff}.md` | 15 cổng (không có `TV2_xfer_nonzero`); `intr = intr_pending & irq_en` (wire); `irq_en` reset **0**; chặn ghi khi `busy=1`; `intr_pending` bật ở mọi `dma_done`; W1C bit 3; `ctrl_mode[7:4]` | Lấy nguyên file vào `src/dma_reg.v`, gỡ cổng thừa ở top-level/datapath, viết lại kỳ vọng TB (LEN=0, busy-gate, tắt/bật IRQ, reset) |
| TV3 | `ram` (module `dma_datapath_master`) | **Khác giao diện hoàn toàn**: 30 cổng, FIFO 8 word + burst + `cfg_*` + handshake `dp_req_bus/dp_do_read/dp_do_write/dp_release_bus/dp_read_done/dp_write_done/dp_burst_reach`, tự giữ `bus_req` | Đã thử nhúng qua lớp adapter (xem dưới): chỉ 4/10 PASS → chốt giữ mô hình 14 cổng của TV4, **không yêu cầu TV3 sửa file** |
| TV5 | `4 Edge-case` (khung top-level 18 cổng, thân module rỗng) | Chỉ là template khung, chưa có logic hay testcase biên nào; danh sách cổng top-level khớp bản TV4 dùng | Không có gì để đối chiếu; TV4 tiếp tục phụ trách phủ biên (TC-TOP-04…10) |

**Khoảng cách giao diện TV3:**

- Top-level cần 6 cổng mà `dma_datapath_master` không có: `start_transfer`, `transfer_done`, `TV3_src_addr`, `TV3_dst_addr`, `TV3_transfer_len`, `TV3_ctrl_mode`.
- Ngược lại datapath của TV3 cần 4 tín hiệu FSM (`dp_req_bus`, `dp_do_read`, `dp_do_write`, `dp_release_bus`) và trả về 3 tín hiệu (`dp_read_done`, `dp_write_done`, `dp_burst_reach`) mà `dma_fsm` của TV1 không sinh.

**Đã thử nhúng thật bằng lớp adapter (30/11/2026) — không khả thi nếu không sửa code của TV3:**

TV4 đã copy nguyên bản `dma_datapath_master` và viết adapter 14 cổng ánh xạ `start_transfer → cfg_start_pulse/dp_do_read/dp_do_write`, `bus_grant = start_transfer`, `cfg_src_inc/cfg_dst_inc = 1`, `cfg_burst_len = 0`. Kết quả mô phỏng: **4/10 PASS**. Nguyên nhân, kèm bằng chứng từ trace:

1. **Xung bắt đầu bị lệch 1 chu kỳ:** nếu `cfg_start_pulse` phát cùng chu kỳ chốt `cfg_xfer_cnt` thì TV3 nạp `LEN = 0` (trace: `rem_xfer_cnt` giữ 0, không phát `mem_rd_en`). Phải pipeline xung thêm 1 chu kỳ mới chạy được.
2. **Khác giao thức bộ nhớ:** TV3 phát `mem_wr_en` một chu kỳ rồi phát lại ngay tại chu kỳ `mem_ready`; `dummy_ram` (giữ lệnh tới khi `mem_ready`, như bản tham chiếu) chỉ hoàn tất được word cuối → vùng đích gần như trống (`RAM[0x200..0x218] = x`, chỉ `0x21C` có dữ liệu).
3. **Địa chỉ đích bị nhảy:** trace cho thấy ghi `0x80` rồi `0x88` — mất `0x84` (FIFO pop/địa chỉ tăng 2 lần cho 1 word).
4. **Word cuối bị ghi 2 lần** (`0x9C` ở chu kỳ 51 và 53) và **`xfer_done` ở mức cao cả khi rảnh** (`rem_xfer_cnt = 0` sau reset) nên adapter không thể dùng `xfer_done` làm `transfer_done`.

Kết luận: muốn dùng module này phải sửa bên trong `dma_datapath_master` (giao thức nhớ + đếm địa chỉ + `xfer_done`) — nghĩa là bắt TV3 sửa file của họ. Để **không thành viên nào phải sửa gì**, TV4 chốt dùng `src/dma_datapath.v` (mô hình 14 cổng, 10/10 PASS); TV1 `dma_fsm.v` và TV2 `dma_reg.v` dùng nguyên bản bàn giao, chỉ `dma_controller.v` (file tích hợp của TV4) thay đổi.

### 6.6. Đối chiếu đặc tả gốc: ngắt khi `LEN = 0`

Rà toàn bộ tài liệu gốc có trong dự án (30/11/2026):

| Nguồn | Nội dung liên quan đến ngắt | Có quy định `LEN=0`? |
|:---|:---|:---:|
| `KTMT (2).txt` (bảng phân công) | TV2 làm “Control/Status Register (Bit Start, Enable, Interrupt)”; không có bảng bit, không có quy tắc độ dài | **Không** |
| `Vỏ-DMA (2).docx` (khung module) | `output wire intr, // Ngắt (Interrupt) báo cho CPU khi truyền xong hoặc có lỗi` — không có memory map, không có trường hợp biên | **Không** |
| `bảng.pdf`, `bảng2.pdf`, `bảng-tra (1).pdf` | Bảng thanh ghi/opcode MIPS | **Không** |
| `tính-xung-nhịp.pdf`, `đánh-địa-chỉ.pdf` | CPI/MIPS và định địa chỉ; file đánh-địa-chỉ gần như rỗng | **Không** |

**Kết luận:** đặc tả gốc chỉ nói ngắt phát khi “truyền **xong** hoặc có lỗi”, **không nói** `LEN=0` thì không được phát ngắt (cũng không nói ngược lại). Vì vậy quy tắc “`LEN=0` → không ngắt” mà bản TB cũ dùng là **giả định của TV4**, không có cơ sở trong đặc tả; TV4 giữ hành vi hiện tại: không copy word nào, `dma_en` tự xóa, `intr_pending`=1 → `intr`=1 nếu `irq_en`=1 (khớp `docs/handoff.md` của TV2, edge case #1). TC-TOP-04 đang kiểm chứng đúng hành vi này.

Nếu giảng viên chốt “`LEN=0` **không** phát ngắt”, chỉ cần đổi 1 dòng trong `src/dma_reg.v`:

```verilog
// trong nhánh if (TV2_dma_done), thay:
intr_pending <= 1'b1;
// bằng (an toàn nhờ busy-gate: LEN không đổi được giữa burst):
intr_pending <= (TV2_transfer_len != 32'h0);
```

kèm sửa kỳ vọng TC-TOP-04 (mẫu đã có ở mục BUG-01), rồi chạy lại `iverilog` + `verify_syntax.py`.

## 7. Tiêu chí đánh giá (Entry / Exit criteria)

**Entry criteria**
- RTL biên dịch được bằng `iverilog -g2005-sv` (không lỗi cú pháp).
- Port của RTL khớp với testbench (`verify_syntax.py` báo OK 100%).
- Dummy models sẵn sàng.

**Exit criteria**
- 100% testcase unit FSM PASS.
- 100% testcase integration PASS (đã đạt: 13/13 chạy trên `dma_reg` bàn giao của TV2 và `dma_fsm` của TV1).
- `verify_syntax.py` không còn dòng `[!]`.
- Không có testcase nào treo quá timeout quy định.

## 8. Rủi ro & biện pháp

| Rủi ro | Ảnh hưởng | Biện pháp |
|:---|:---|:---|
| TV1 đổi tên biến `state` | `tb_dma_fsm.v` không biên dịch | Thỏa thuận giữ tên `state`, hoặc thêm output debug `state_dbg` |
| TV2/TV3 đổi tên cổng `TV2_*` / `TV3_*` | `dma_controller.v` và testbench lỗi kết nối | Chốt tên cổng trước khi code; chạy `verify_syntax.py` sau mỗi lần đổi |
| CPU ghi thanh ghi cấu hình khi DMA đang bận | `dma_reg` (TV2) chặn ghi khi `busy=1`; nếu phần mềm bỏ qua cờ Busy thì lệnh ghi **mất im lặng**, không báo lỗi | Đã kiểm chứng bằng TC-TOP-08 (PASS); quy ước phần mềm: cấu hình trước khi bật EN, kiểm tra cờ Busy (bit 2) trước khi ghi |
| Datapath của TV3 (`dma_datapath_master`) khác giao diện top-level | Không thể ghép vào top-level hiện tại; mô phỏng hệ thống phải dùng mô hình tham chiếu của TV4 | Đã ghi nhận ở §6.5; cần TV1 bổ sung 4 tín hiệu `dp_*` và TV2 bổ sung thanh ghi `cfg_src_inc/cfg_dst_inc/cfg_burst_len` trước khi ghép thật |
| Hai instance dummy RAM cùng nhận lệnh ghi | Dễ nhầm dữ liệu của RAM nào | Chỉ một RAM được chọn qua `use_slow_ram` để trả `mem_rd_data`/`mem_ready`; test luôn verify trên đúng instance đang chọn |
| `mem_ready` chỉ tích cực 1 chu kỳ | Datapath bỏ lỡ handshake nếu thiết kế sai | Đã phủ bởi TC-TOP-05 với latency 3 |
| **SRC/DST không căn lề 4 byte** | Datapath cộng cứng `+4`, phát nguyên địa chỉ lệch lên bus; trên RAM thật có thể ghi sai word hoặc lỗi bus, mà **không có báo lỗi nào** | TC-TOP-11/12 nay kiểm **địa chỉ thật trên bus** (bus monitor) + **lính canh** quanh vùng đích + đếm giao dịch; 3 đột biến RTL đều bị bắt (§5.2.1). Quy ước phần mềm: căn lề SRC/DST trước khi bật EN; muốn chặn bằng phần cứng thì TV2 thêm kiểm tra `cpu_wr_data[1:0]` khi ghi SRC/DST |
| **LEN không phải bội số của 4** | Nếu hiểu LEN là số byte thì LEN=6 là 1.5 word — hiện RTL hiểu là 6 **word** (truyền nhiều gấp 4 lần dự kiến) | TC-TOP-13 đếm đúng 6 lần đọc / 6 lần ghi + sentinel `0x518` + lính canh `0x618` (ghi thừa 1 word là FAIL); cần chốt lại đơn vị của LEN trong đặc tả trước khi nghiệm thu |
| FSM ở DONE chỉ 1 chu kỳ | `dack` rất ngắn, ngoại vi chậm có thể bỏ lỡ | Đề xuất TV1 xem xét kéo dài DONE hoặc thêm ready-handshake |

## 9. Phân công & tiến độ

| Hạng mục | Người thực hiện | Trạng thái |
|:---|:---|:---:|
| Dummy models (RAM/CPU/Arbiter/Ngoại vi) | TV4 | Hoàn thành |
| Unit test FSM (10 testcase) | TV4 | Hoàn thành |
| Integration test top (3 testcase gốc) | TV4 | Hoàn thành |
| Testcase biên (4 testcase: LEN=0, latency, tắt ngắt, back-to-back) | TV4 | Hoàn thành |
| Testcase biên căn lề (3 testcase: SRC lệch, DST lệch, LEN lệch) — TC-TOP-11…13 | TV4 | Hoàn thành |
| Siết 3 testcase căn lề (bus monitor, lính canh, đếm giao dịch) + kiểm chứng ngược bằng 3 đột biến RTL | TV4 | Hoàn thành (§5.2.1) |
| Test Plan (tài liệu này) | TV4 | Hoàn thành |
| Sửa BUG-01 (nhánh `LEN=0` trong `dma_datapath.v`) | TV3 (TV4 vá tạm) | Đã đóng |
| Tích hợp `dma_reg.v` bàn giao của TV2 vào top-level + viết lại kỳ vọng TB (LEN=0, busy-gate, tắt/bật IRQ, reset) | TV4 | Đã đóng |
| Rà BUG-02: rút bản vá `TV3_xfer_nonzero`, chứng minh lỗi không còn đường kích hoạt nhờ busy-gate của TV2 | TV4 (báo TV2/TV3) | Đã đóng |
| Đối chiếu bàn giao 4 thành viên, ghi khoảng cách giao diện TV3 | TV4 | Đã đóng (§6.5) |
| Testcase corner nâng cao (FIFO full/empty, abort, byte lẻ) | TV5 | Chưa |
| Tổng hợp & báo cáo area/timing | TV5 | Chưa |
