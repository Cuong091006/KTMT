# BÁO CÁO KIỂM THỬ — THÀNH VIÊN 4 (VERIFICATION LEAD)
## DỰ ÁN: THIẾT KẾ & MÔ PHỎNG BỘ ĐIỀU KHIỂN DMA TRÊN VERILOG

**Phiên bản:** 2.1 (30/11/2026)
**Thay đổi so với v1.0:** cập nhật đường dẫn thực tế (`tb/testbench/`, `tb/dummy models/`), chạy lại toàn bộ trên **RTL bàn giao của TV1/TV2**, mở rộng lên **13 testcase tích hợp**, bổ sung đối chiếu bàn giao 4 thành viên, ghi log Icarus thật.
**Thay đổi so với v2.0:** siết lại TC-TOP-11…13 sau khi review — thêm **bus monitor** (kiểm địa chỉ thật trên bus), **lính canh** quanh vùng đích và **đếm giao dịch**; kiểm chứng ngược bằng **3 đột biến RTL** để chắc test bắt được lỗi (xem Test Plan §5.2.1).

---

## 1. Sản phẩm của TV4 và trạng thái

| STT | File | Thư mục | Chức năng | Trạng thái |
|:---:|:---|:---|:---|:---:|
| 1 | `tb_dma_fsm.v` | `tb/testbench/` | Unit testbench FSM của TV1 (16 bước self-checking) | Hoàn thành |
| 2 | `tb_dma_top.v` | `tb/testbench/` | Testbench tích hợp hệ thống, **13 testcase** self-checking | Hoàn thành |
| 3 | `dummy_ram.v` | `tb/dummy models/` | RAM 4KB, tham số `READ_LATENCY`/`WRITE_LATENCY`, task `load_pattern`/`verify_transfer`/`dump_memory` + `poke_word`/`peek_word` (ghi/đọc 1 word cho lính canh) | Hoàn thành |
| 4 | `dummy_cpu.v` | `tb/dummy models/` | CPU giả lập (ghi/đọc thanh ghi, chờ `intr`) | Hoàn thành |
| 5 | `dummy_arbiter.v` | `tb/dummy models/` | Arbiter cấp bus có `GRANT_DELAY` | Hoàn thành |
| 6 | `dummy_peripheral.v` | `tb/dummy models/` | Ngoại vi phát `dreq`, nhận `dack` | Hoàn thành |
| 7 | `dma_datapath.v` | `src/` | Khối datapath 14 cổng **của TV4** dùng chính thức trong hệ thống — tự đảm bảo, không buộc TV1/TV2/TV3 sửa file | Hoàn thành |
| 8 | `dma_reg.v` | `src/` | **Nguyên bản bàn giao của TV2** (15 cổng) — TV4 không sửa | Hoàn thành |
| 9 | `verify_syntax.py` | `sim/` | 6 mục kiểm tra nối ghép + `[7]` đối chiếu chữ ký cổng với bản bàn giao + `[8]` báo khoảng cách giao diện TV3 | Hoàn thành |
| 10 | `simulate_fsm_python.py` | `sim/` | Mô hình FSM chu kỳ độc lập bằng Python (17 bước) | Hoàn thành |
| 11 | `run_fsm_sim.bat`, `run_top_sim.bat` | `sim/` | Chạy 1-click bằng Icarus hoặc ModelSim | Hoàn thành |
| 12 | `test_plan_tv4.md` (v1.6), `test_report_tv4.md` (v2.1) | `docs/` | Kế hoạch kiểm thử + báo cáo | Hoàn thành |

> `src/dma_fsm.v` giữ nguyên bản của TV1 (đối chiếu 3 file bàn giao: giống hệt nhau).

---

## 2. Kết quả tổng hợp (Icarus Verilog 12.0, tất cả exit code = 0)

| Hạng mục | Lệnh | Kết quả |
|:---|:---|:---:|
| Integration top-level | `iverilog -g2005-sv ... tb_dma_top.v` + `vvp` | **13/13 PASS, 0 FAIL** |
| Unit test FSM | `iverilog -g2005-sv ... tb_dma_fsm.v` + `vvp` | **16/16 bước PASS** |
| Mô hình FSM Python | `python sim/simulate_fsm_python.py` | **17/17 bước PASS** |
| Kiểm tra nối ghép | `python sim/verify_syntax.py` | 6/6 module `[OK]`, `[7]` trùng khớp 100%, không có dòng `[!]` |

---

## 3. Kết quả testcase tích hợp (`tb_dma_top.v`)

| ID | Kịch bản | Kỳ vọng | Kết quả |
|:---|:---|:---|:---:|
| TC-TOP-01 | Ghi/đọc SRC, DST, LEN | Đọc lại khớp (`SRC=0x10000000`) | PASS |
| TC-TOP-02 | Truyền 1 word (`0x10`→`0x80`) | Dữ liệu khớp + `intr` | PASS |
| TC-TOP-03 | Burst 8 word (`0x100`→`0x200`) | 8/8 word khớp + `intr` | PASS |
| TC-TOP-04 | `LEN=0` | 0 word được copy, `dma_en` tự xóa, `intr_pending=1`, `intr=1` (xem ghi chú dưới) | PASS |
| TC-TOP-05 | RAM trễ `READ_LATENCY=3` | 4 word khớp, handshake `mem_ready` đúng | PASS |
| TC-TOP-06 | Tắt ngắt rồi bật lại | `pending=1` nhưng `intr=0`; bật `irq_en` → `intr=1` | PASS |
| TC-TOP-07 | Back-to-back 2 lần | Cả 2 lần đều xong, không treo | PASS |
| TC-TOP-08 | CPU ghi SRC/LEN/CTRL khi `busy=1` | Ghi bị bỏ qua; burst đủ 4 word; `SRC=0xC00`, `LEN=4` giữ nguyên | PASS |
| TC-TOP-09 | Bật EN khi `LEN=0` rồi ghi `LEN=4` | Truyền đủ 4 word + `intr` | PASS |
| TC-TOP-10 | Reset giữa phiên | SRC/DST/LEN/CTRL = 0, `intr=0`, `bus_req=0`, `dack=0` | PASS |
| TC-TOP-11 | SRC lệch 4 byte (0x102) | Bus nhận đúng 0x102/0x106 (không tự làm tròn), đúng 2 đọc/2 ghi, lính canh quanh đích nguyên vẹn, SRC giữ 0x102 | PASS |
| TC-TOP-12 | DST lệch 4 byte (0x203) | Bus nhận đúng 0x203/0x207, word đích 0x200/0x204 đúng, **không ghi lan** ra 0x1F8/0x1FC/0x208/0x20C, DST giữ 0x203 | PASS |
| TC-TOP-13 | LEN=6 (không bội 4) | Đúng 6 đọc (0x500…0x514) / 6 ghi (0x600…0x614), **không** word thứ 7 (sentinel 0x518 không xuất hiện ở 0x618), LEN đọc lại = 6 ⇒ LEN là **số word** | PASS |

**Ghi chú `LEN=0` (đối chiếu đặc tả gốc, 30/11/2026):** `KTMT (2).txt` chỉ giao việc “Control/Status Register (Bit Start, Enable, Interrupt)”, `Vỏ-DMA (2).docx` chỉ ghi `intr` = “Ngắt báo cho CPU khi truyền xong hoặc có lỗi”, 5 PDF còn lại là tài liệu MIPS/CPI — **không tài liệu nào quy định ngắt khi `LEN=0`**. Vì vậy không khôi phục quy tắc “không ngắt”; TC-TOP-04 giữ kỳ vọng theo đặc tả của khối thanh ghi TV2 (không copy dữ liệu + báo hoàn tất). Phân tích đầy đủ và bản vá 1 dòng nếu nhóm chốt ngược lại: `docs/test_plan_tv4.md` §6.6.

Log rút gọn:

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
   Tong so Testcases : 13
   So Test PASS      : 13
   So Test FAIL      : 0
```

**Siết lại 3 testcase căn lề (30/11/2026):** bản đầu tiên chỉ so dữ liệu trong `dummy_ram` — vốn bỏ 2 bit thấp — nên PASS kể cả khi DUT tự làm tròn địa chỉ hoặc ghi thừa 1 word. Nay `tb_dma_top.v` có **bus monitor** (bắt `mem_addr` tại chu kỳ `mem_ready=1`), **lính canh** 2 word trước/sau vùng đích và **đếm giao dịch**; 3 đột biến RTL (làm tròn SRC / ghi lệch −4 / truyền thừa 1 word) đều bị bắt trong khi `du lieu khop` vẫn = 1 — chi tiết và log ở `docs/test_plan_tv4.md` §5.2.1.

---

## 4. Kết quả unit test FSM

Phủ đủ 10 kịch bản / 16 bước: reset, giữ `IDLE` khi thiếu `dreq`/`dma_en`, vào `REQ_BUS`, chờ `bus_grant`, vào `TRANSFER`, duy trì truyền, `DONE` (`dack=1`, `dma_done=1`, `bus_req=0`), tự về `IDLE`, truyền lần 2, reset giữa `TRANSFER`. **16/16 PASS, 0 FAIL.** Mô hình Python độc lập cho cùng kết luận (17/17).

---

## 5. Đối chiếu bàn giao và các thay đổi ngày 30/11/2026

### 5.1. Phát hiện từ `code khác/`

| Thành viên | Nhận được | Kết luận |
|:---|:---|:---|
| TV1 | `dma_fsm.v` (3 bản, giống nhau) | Trùng khớp bản đang dùng → không phải sửa |
| TV2 | `dma_reg.v` 15 cổng + 3 tài liệu đặc tả | `intr = intr_pending & irq_en` (wire), `irq_en` reset 0, chặn ghi khi `busy=1`, `intr_pending` bật ở mọi `dma_done`, W1C bit 3 |
| TV3 | module `dma_datapath_master` (30 cổng) | Khác giao diện và khác giao thức bộ nhớ. Đã thử nhúng qua lớp adapter 14 cổng: **4/10 PASS** — lỗi nằm bên trong module (xem §6.5 Test Plan) → không dùng, không yêu cầu TV3 sửa |
| TV5 | `4 Edge-case` (khung top-level 18 cổng, thân rỗng) | Chưa có testcase/logic nào; danh sách cổng top-level khớp |

### 5.2. Thay đổi trong phần của TV4

| File | Thay đổi | Lý do |
|:---|:---|:---|
| `src/dma_reg.v` | Thay bằng **nguyên bản bàn giao của TV2** | Bản tự viết của TV4 có 16 cổng (thêm `TV2_xfer_nonzero`) → top-level không biên dịch được với RTL thật |
| `src/dma_datapath.v` | Bỏ cổng `TV3_xfer_nonzero`, còn đúng 14 cổng; giữ nhánh `LEN=0` (BUG-01); chốt đây là khối datapath dùng chính thức | Không còn khối tiêu thụ cổng này; sau khi thử nhúng `dma_datapath_master` của TV3 chỉ được 4/10, giữ bản 14 cổng để không ai phải sửa file |
| `src/dma_controller.v` | Bỏ dây `w_xfer_nonzero` và 2 đấu nối; ghi chú bản tích hợp | Cùng lý do trên |
| `tb/testbench/tb_dma_top.v` | Viết lại kỳ vọng TC-TOP-04; mở rộng TC-TOP-06; đổi TC-TOP-08 thành test ghi-khi-busy; thêm TC-TOP-10 (reset) | Kỳ vọng cũ dựa trên bản vá không còn tồn tại; RTL thật có thêm hành vi cần phủ |
| `sim/verify_syntax.py` | Thêm `[7]` đối chiếu chữ ký cổng với bản bàn giao, `[8]` báo khoảng cách giao diện TV3; bỏ hard-code `D:\KTMT`; sửa parser module có tham số lồng `$clog2(...)` | Bắt lệch giao diện tự động thay vì kiểm tra bằng mắt |
| `docs/test_plan_tv4.md` | v1.4: bảng 10 testcase, BUG-01/BUG-02 viết lại theo kết luận mới, thêm §6.5 đối chiếu bàn giao; v1.6: thêm §5.2.1 (review + siết 3 testcase căn lề + mutation check) | Tài liệu phải khớp RTL và kết quả thật |
| `tb/testbench/tb_dma_top.v` + `tb/dummy models/dummy_ram.v` | Thêm bus monitor (`mem_addr` tại `mem_ready=1`), task lính canh `guard_set`/`guard_check`, `poke_word`/`peek_word`; siết TC-TOP-11…13 (địa chỉ bus + đếm giao dịch + không ghi lan + sentinel nguồn) | Bản cũ chỉ so dữ liệu trong `dummy_ram` nên PASS vô nghĩa: đã chứng minh bằng 3 đột biến RTL (xem Test Plan §5.2.1) |

**Về BUG-02:** với `dma_reg` của TV2 (chặn ghi khi `busy=1`), CPU không thể đổi `LEN` giữa burst nên lỗi "mất ngắt" không còn đường kích hoạt; bản vá `TV3_xfer_nonzero`/`TV2_xfer_nonzero` đã được rút. TC-TOP-08 chuyển sang kiểm chứng chính cơ chế busy-gate đó và PASS.

**Về BUG-01:** datapath vẫn không copy word nào khi `LEN=0`; nhưng theo đặc tả TV2, `intr_pending` vẫn bật (phép truyền đã kết thúc) nên kỳ vọng "không ngắt" của bản TB cũ đã được sửa.

---

## 6. Việc còn lại

1. **Không còn việc nào buộc TV1/TV2/TV3 phải sửa file của họ:** `dma_fsm.v` và `dma_reg.v` dùng nguyên bản bàn giao, `dma_datapath.v` là file của TV4, toàn bộ nối dây nằm trong `dma_controller.v` (file tích hợp của TV4). Build và 10/10 testcase chạy đúng ở đúng trạng thái này.
2. Nếu sau này nhóm muốn dùng datapath FIFO/burst của TV3, cần TV3 sửa 3 điểm trong `dma_datapath_master` (giao thức `mem_*`, đếm địa chỉ đích, `xfer_done` mức cao khi rảnh) và TV1 bổ sung 4 tín hiệu `dp_*` — bằng chứng mô phỏng ở `docs/test_plan_tv4.md` §6.5.
3. **TV5** chưa có testcase biên/tổng hợp nào trong `code khác/` → các testcase biên hiện do TV4 phụ trách.
4. Các thay đổi trên **chưa được commit**.

---

## 7. Cách chạy lại

```bash
# Tích hợp top-level
iverilog -g2005-sv -o sim_top.vvp src/dma_controller.v src/dma_fsm.v src/dma_reg.v src/dma_datapath.v \
    "tb/dummy models/dummy_ram.v" "tb/dummy models/dummy_arbiter.v" \
    "tb/dummy models/dummy_cpu.v" "tb/dummy models/dummy_peripheral.v" \
    tb/testbench/tb_dma_top.v && vvp sim_top.vvp

# Unit test FSM
iverilog -g2005-sv -o sim_fsm.vvp src/dma_fsm.v tb/testbench/tb_dma_fsm.v && vvp sim_fsm.vvp

# Kiểm tra nối ghép + đối chiếu bàn giao
python sim/verify_syntax.py
```

Hoặc 1-click: `sim/run_top_sim.bat`, `sim/run_fsm_sim.bat`.
