# KẾ HOẠCH KIỂM THỬ (TEST PLAN) — THÀNH VIÊN 4 (VERIFICATION LEAD)

**Dự án:** Thiết kế & Mô phỏng bộ điều khiển DMA (DMA Controller) trên Verilog  
**Người lập:** Thành viên 4 — Trưởng nhóm kiểm thử (Verification Framework)  
**Phiên bản:** 2.0 (Đồng bộ với bộ testbench rút gọn đúng phạm vi TV4)

---

## 1. Mục tiêu & Phạm vi kiểm thử

Theo bảng phân công dự án (`KTMT (2).txt`), Thành viên 4 phụ trách xây dựng môi trường mô phỏng, các mô hình giả lập (Dummy models) và các **testcase cơ bản** theo luồng: **Cấu hình $\rightarrow$ Kích hoạt $\rightarrow$ Truyền dữ liệu $\rightarrow$ Kiểm tra**.

| Trong phạm vi (TV4) | Ngoài phạm vi (Chuyển giao) |
|:---|:---|
| Unit test FSM (`tb_dma_fsm.v`) — 11 bước kiểm tra | Các testcase edge-case nâng cao (TV5) |
| Integration test hệ thống cơ bản (`tb_dma_top.v`) — 4 testcase | Tổng hợp mạch, đo area/timing (TV5) |
| Dummy models: `dummy_ram.v`, `dummy_cpu.v`, `dummy_arbiter.v`, `dummy_peripheral.v` | Chỉnh sửa logic RTL của TV1, TV2, TV3 |

---

## 2. Môi trường kiểm thử

| Thành phần | Giá trị |
|:---|:---|
| Trình mô phỏng | Icarus Verilog (`iverilog -g2005-sv`, `vvp`) / ModelSim |
| Xem dạng sóng | GTKWave (`dma_fsm_wave.vcd`, `dma_top_wave.vcd`) |
| Clock hệ thống | `CLK_PERIOD = 10 ns` (100 MHz), Reset tích cực mức thấp (`rst_n`) |
| RTL tích hợp | `dma_controller.v`, `dma_fsm.v` (TV1), `dma_reg.v` (TV2), `dma_datapath.v` |

---

## 3. Danh sách Testcase

### 3.1. Unit Test FSM (`tb/testbench/tb_dma_fsm.v` — 11 Steps)

| Step | Kịch bản | Điều kiện đầu vào | Kỳ vọng đầu ra & trạng thái | Kết quả |
|:---:|:---|:---|:---|:---:|
| 01 | Reset tích cực thấp | `rst_n = 0` | `state = IDLE`, các output = `0` | PASS |
| 02 | Nhả Reset | `rst_n = 1` | Duy trì `IDLE` | PASS |
| 03 | Bảo vệ IDLE (thiếu `dma_en`) | `dreq = 1, dma_en = 0` | Giữ `IDLE` | PASS |
| 04 | Bảo vệ IDLE (thiếu `dreq`) | `dreq = 0, dma_en = 1` | Giữ `IDLE` | PASS |
| 05 | Kích hoạt DMA | `dreq = 1, dma_en = 1` | Chuyển `REQ_BUS`, `bus_req = 1, dma_busy = 1` | PASS |
| 06 | Chờ Bus Grant | `bus_grant = 0` (3 chu kỳ) | Giữ `REQ_BUS`, `bus_req = 1` | PASS |
| 07 | Được cấp Bus | `bus_grant = 1` | Chuyển `TRANSFER`, `start_transfer = 1` | PASS |
| 08 | Duy trì truyền | `transfer_done = 0` (4 chu kỳ) | Giữ `TRANSFER`, `bus_req = 1, start_transfer = 1` | PASS |
| 09 | Hoàn tất truyền | `transfer_done = 1` | Chuyển `DONE`, `dack = 1, dma_done = 1, bus_req = 0` | PASS |
| 10 | Tự động hồi phục | Chu kỳ kế tiếp sau `DONE` | Tự về `IDLE`, các output = `0` | PASS |
| 11 | Reset bất ngờ giữa truyền | `rst_n = 0` giữa `TRANSFER` | Lập tức về `IDLE` | PASS |

### 3.2. Integration Test Hệ Thống (`tb/testbench/tb_dma_top.v` — 4 Testcases)

| ID | Tên Testcase | Kịch bản thực hiện | Kỳ vọng | Kết quả |
|:---:|:---|:---|:---|:---:|
| **TEST 1** | Đọc/Ghi thanh ghi cấu hình | CPU ghi `0x0000_0100` vào thanh ghi `SRC` (`4'h0`) rồi đọc lại | Giá trị đọc lại đúng `0x0000_0100` | PASS |
| **TEST 2** | Truyền DMA đơn 1 Word | Nạp `0xCAFE_0001` tại `0x0010`, cấu hình `SRC=0x10, DST=0x80, LEN=1`, bật `dreq` | Nhận ngắt `intr`, `RAM[0x80] == RAM[0x10]`, xóa W1C | PASS |
| **TEST 3** | Truyền DMA Burst 8 Words | Nạp 8 word từ `0x0100`, cấu hình `SRC=0x100, DST=0x200, LEN=8`, bật `dreq` | Nhận ngắt `intr`, 8/8 word vùng đích khớp vùng nguồn | PASS |
| **TEST 4** | Reset hệ thống | Kéo `rst_n = 0` trong 2 chu kỳ rồi nhả, đọc lại `SRC` và kiểm tra `intr` | `SRC == 0x0` và `intr == 0` | PASS |

---

## 4. Bàn giao cho Thành viên 5 (Edge-case & Synthesis)

Các kịch bản nâng cao (như `LEN = 0`, RAM trễ nhiều chu kỳ, ghi đè thanh ghi khi `busy = 1`, địa chỉ/độ dài lẻ, FIFO đầy/rỗng, abort giữa chừng) thuộc nhiệm vụ của **TV5**, kế thừa trực tiếp khung testbench `tb_dma_top.v` và các mô hình giả lập trong `tb/dummy models/`.
