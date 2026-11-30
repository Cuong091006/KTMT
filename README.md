# DMA CONTROLLER — GÓI KIỂM THỬ (THÀNH VIÊN 4)

> **Nhánh Git:** `feat-tv4-verification`  
> **Người thực hiện:** Thành viên 4 — Trưởng nhóm kiểm thử (Verification Lead)  
> **Dự án:** Thiết kế và mô phỏng bộ điều khiển DMA trên Verilog (KTMT)

---

## 1. Cấu Trúc Thư Mục

Cấu trúc thư mục được tổ chức chuẩn, tương thích hoàn toàn với các nhánh của các thành viên khác trên GitHub:

```text
├── docs/                       # Tài liệu kiểm thử chi tiết
│   ├── test_plan_tv4.md        # Kế hoạch kiểm thử (Test Plan v1.6)
│   └── test_report_tv4.md      # Báo cáo kết quả kiểm thử chi tiết
├── tb/                         # Thư viện mô phỏng kiểm thử
│   ├── dummy models/           # Các mô hình giả lập phần cứng
│   │   ├── dummy_ram.v         # RAM giả lập (4KB, có latency 1 và 3, hỗ trợ lính canh)
│   │   ├── dummy_cpu.v         # CPU Master giả lập (ghi/đọc thanh ghi, đợi ngắt)
│   │   ├── dummy_arbiter.v     # Bus Arbiter giả lập (xử lý bus_req / bus_grant)
│   │   └── dummy_peripheral.v  # Ngoại vi I/O giả lập (xử lý dreq / dack)
│   └── testbench/              # Các file Testbench chính
│       ├── tb_dma_fsm.v        # Unit Test kiểm thử FSM của TV1 (10 testcases)
│       └── tb_dma_top.v        # Testbench hệ thống tích hợp (13 testcases toàn diện)
├── src/                        # Mã nguồn RTL tham chiếu
│   ├── dma_controller.v        # Top-level kết nối
│   ├── dma_fsm.v               # Core FSM (TV1)
│   ├── dma_reg.v               # Thanh ghi cấu hình (TV2)
│   └── dma_datapath.v          # Đường dữ liệu (TV3 / TV4 reference)
└── README.md                   # Hướng dẫn dự án
```

---

## 2. Kết Quả Kiểm Thử Đã Đạt Được

### A. Unit Test FSM (`tb_dma_fsm.v`) — Đạt 100% PASS
Kiểm tra 10 kịch bản chuyển trạng thái và tín hiệu Moore của module `dma_fsm.v`:
1. Reset bất đồng bộ mức thấp (`rst_n=0`) $\rightarrow$ Về `IDLE`.
2. Kiểm tra giữ `IDLE` khi chỉ có `dreq=1` hoặc chỉ có `dma_en=1`.
3. Kích hoạt đủ điều kiện $\rightarrow$ Chuyển sang `REQ_BUS`, kéo `bus_req=1`, `dma_busy=1`.
4. Chờ Bus Grant trong `REQ_BUS` $\rightarrow$ Giữ nguyên trạng thái và tín hiệu.
5. Nhận `bus_grant=1` $\rightarrow$ Chuyển sang `TRANSFER`, kích hoạt `start_transfer=1`.
6. Duy trì trạng thái trong suốt quá trình truyền dữ liệu.
7. Nhận `transfer_done=1` $\rightarrow$ Chuyển sang `DONE`, nhả `bus_req=0`, bật `dack=1` và xung `dma_done=1`.
8. Tự động quay về `IDLE` sau đúng 1 chu kỳ clock.
9. Kiểm tra truyền liên tiếp lần 2 (Back-to-back Transfer).
10. Reset ngắt đột ngột giữa lúc đang truyền $\rightarrow$ Phục hồi an toàn về `IDLE`.

### B. Integration Test Hệ Thống (`tb_dma_top.v`) — Đạt 100% PASS
Kiểm tra 13 kịch bản tích hợp toàn diện:
* **TC01:** Đọc / Ghi tập thanh ghi cấu hình CPU (Register R/W).
* **TC02:** Truyền DMA đơn lẻ 1 Word 32-bit (`SRC=0x10 -> DST=0x80`).
* **TC03:** Truyền Burst khối 8 Words (`SRC=0x100 -> DST=0x200`).
* **TC04:** Edge case `LEN = 0` (Bảo đảm không ghi rác bộ nhớ, tự xóa `dma_en`, bật ngắt).
* **TC05:** Kiểm thử bộ nhớ RAM trễ cao (`READ_LATENCY = 3`, kiểm tra cơ chế bắt tay `mem_ready`).
* **TC06:** Tắt ngắt (`irq_en = 0`) nhưng vẫn đọc được cờ `Done` qua thanh ghi và bật lại ngắt sau đó.
* **TC07:** Truyền khối Back-to-back 2 phiên liên tiếp.
* **TC08:** CPU cố tình ghi đè cấu hình khi DMA đang bận (`busy = 1`) $\rightarrow$ Khối thanh ghi chặn thành công.
* **TC09:** Bật `dma_en` trước rồi mới nạp `LEN` $\rightarrow$ Vẫn truyền đủ và phát ngắt đúng.
* **TC10:** Reset hệ thống $\rightarrow$ Toàn bộ thanh ghi và tín hiệu ngắt lập tức về 0.
* **TC11 & TC12:** Địa chỉ nguồn/đích lệch 4 byte (lẻ byte) kèm Bus Monitor và lính canh (Guard band) chứng minh không ghi đè lan vùng nhớ lân cận.
* **TC13:** Truyền độ dài lẻ `LEN = 6` Words (không phải bội số của 4).

---

## 3. Lệnh Chạy Mô Phỏng Với Icarus Verilog

```bash
# 1. Chạy Unit test FSM
iverilog -g2005-sv -o sim_fsm.vvp src/dma_fsm.v tb/testbench/tb_dma_fsm.v
vvp sim_fsm.vvp

# 2. Chạy Integration test Top-level
iverilog -g2005-sv -o sim_top.vvp \
    src/dma_controller.v src/dma_fsm.v src/dma_reg.v src/dma_datapath.v \
    "tb/dummy models/dummy_ram.v" "tb/dummy models/dummy_arbiter.v" \
    "tb/dummy models/dummy_cpu.v" "tb/dummy models/dummy_peripheral.v" \
    tb/testbench/tb_dma_top.v
vvp sim_top.vvp
```

---

## 4. Bàn Giao Cho Thành Viên 5 (Edge Cases & Synthesis)

Thành viên 5 (Chính) có thể kế thừa trực tiếp file `tb/testbench/tb_dma_top.v` để bổ sung thêm các testcase nâng cao và chạy tổng hợp (synthesis).
