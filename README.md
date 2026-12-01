# DMA CONTROLLER — GÓI KIỂM THỬ (THÀNH VIÊN 4)

> **Nhánh Git:** `feat-tv4-verification`  
> **Người thực hiện:** Thành viên 4 — Trưởng nhóm kiểm thử (Verification Lead)  
> **Dự án:** Thiết kế và mô phỏng bộ điều khiển DMA trên Verilog (KTMT)

---

## 1. Cấu Trúc Thư Mục

Cấu trúc thư mục được tổ chức chuẩn theo phân công nhóm, tương thích hoàn toàn với code của các thành viên khác trên GitHub:

```text
├── docs/                       # Tài liệu kiểm thử
│   ├── test_plan_tv4.md        # Kế hoạch kiểm thử (Test Plan)
│   └── test_report_tv4.md      # Báo cáo kết quả kiểm thử
├── tb/                         # Thư viện mô phỏng kiểm thử
│   ├── dummy models/           # Các mô hình giả lập phần cứng
│   │   ├── dummy_ram.v         # RAM giả lập (4KB, có latency, tự nạp & so sánh dữ liệu)
│   │   ├── dummy_cpu.v         # CPU Master giả lập (ghi/đọc thanh ghi, đợi ngắt)
│   │   ├── dummy_arbiter.v     # Bus Arbiter giả lập (xử lý bus_req / bus_grant)
│   │   └── dummy_peripheral.v  # Ngoại vi I/O giả lập (xử lý dreq / dack)
│   └── testbench/              # Các file Testbench chính
│       ├── tb_dma_fsm.v        # Unit Test kiểm thử FSM của TV1 (10 testcases)
│       └── tb_dma_top.v        # Testbench hệ thống cơ bản (4 testcases cốt lõi)
├── src/                        # Mã nguồn RTL tích hợp
│   ├── dma_controller.v        # Top-level kết nối (TV1)
│   ├── dma_fsm.v               # Core FSM (TV1)
│   ├── dma_reg.v               # Thanh ghi cấu hình (TV2)
│   └── dma_datapath.v          # Đường dữ liệu tương thích 14 cổng
└── README.md                   # Hướng dẫn dự án
```

---

## 2. Kết Quả Kiểm Thử Đã Đạt Được

### A. Unit Test FSM (`tb_dma_fsm.v`) — Đạt 16/16 Steps PASS
Kiểm tra 10 kịch bản chuyển trạng thái và tín hiệu Moore của module `dma_fsm.v` (TV1):
1. Reset bất đồng bộ mức thấp (`rst_n=0`) $\rightarrow$ Về `IDLE`.
2. Bảo vệ `IDLE` khi chỉ có `dreq=1` hoặc chỉ có `dma_en=1`.
3. Kích hoạt đủ điều kiện $\rightarrow$ `REQ_BUS` (`bus_req=1`, `dma_busy=1`).
4. Chờ Bus Grant trong `REQ_BUS` $\rightarrow$ Giữ nguyên trạng thái.
5. Nhận `bus_grant=1` $\rightarrow$ `TRANSFER` (`start_transfer=1`).
6. Duy trì truyền khi `transfer_done=0`.
7. Nhận `transfer_done=1` $\rightarrow$ `DONE` (`bus_req=0`, `dack=1`, `dma_done=1`).
8. Tự động quay về `IDLE` sau 1 chu kỳ clock.
9. Truyền liên tiếp lần 2 (Back-to-back).
10. Reset ngắt đột ngột giữa lúc đang truyền $\rightarrow$ Phục hồi về `IDLE`.

### B. Integration Test Hệ Thống Cơ Bản (`tb_dma_top.v`) — Đạt 4/4 PASS
Đúng phạm vi nhiệm vụ TV4 (**Cấu hình $\rightarrow$ Kích hoạt $\rightarrow$ Truyền dữ liệu $\rightarrow$ Kiểm tra**):
* **TEST 1:** Đọc / Ghi tập thanh ghi cấu hình CPU (`SRC`, `DST`, `LEN` khớp `dma_reg.v` của TV2).
* **TEST 2:** Truyền DMA đơn lẻ 1 Word 32-bit (`0x0010 -> 0x0080`), kiểm tra ngắt `intr`, `dack`, xóa cờ W1C và so sánh RAM.
* **TEST 3:** Truyền DMA Burst 8 Words (`0x0100 -> 0x0200`), dump vùng nhớ đích và kiểm tra toàn vẹn dữ liệu.
* **TEST 4:** Kiểm tra Reset hệ thống $\rightarrow$ Thanh ghi cấu hình và tín hiệu ngắt `intr` đều về `0`.

*(Các kịch bản corner-case nâng cao như `LEN=0`, địa chỉ lẻ, FIFO đầy/rỗng, abort... thuộc phạm vi của Thành viên 5 kế thừa trực tiếp trên khung `tb_dma_top.v` này).*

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
