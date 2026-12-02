# BÁO CÁO KẾT QUẢ KIỂM THỬ — THÀNH VIÊN 4 (VERIFICATION LEAD)

**Dự án:** Thiết kế & Mô phỏng bộ điều khiển DMA (DMA Controller) trên Verilog  
**Công cụ xác minh:** Icarus Verilog (`iverilog -g2005-sv` & `vvp`)  
**Cấu trúc nộp:** Đồng bộ tại `tb/`, `docs/`, `src/`

---

## 1. Danh sách file hoàn thành của Thành viên 4

| STT | File | Thư mục | Số dòng | Chức năng |
|:---:|:---|:---|---:|:---|
| 1 | `tb_dma_fsm.v` | `tb/testbench/` | 74 | Unit Test kiểm thử toàn bộ trạng thái và đầu ra của `dma_fsm.v` (TV1) |
| 2 | `tb_dma_top.v` | `tb/testbench/` | 115 | Testbench hệ thống kết nối `dma_controller` + Dummy models (4 testcase cơ bản) |
| 3 | `dummy_ram.v` | `tb/dummy models/` | 87 | Mô hình RAM giả lập 4KB, hỗ trợ latency và tự so sánh dữ liệu nguồn/đích |
| 4 | `dummy_cpu.v` | `tb/dummy models/` | 57 | Mô hình CPU giả lập ghi/đọc thanh ghi và đợi ngắt `intr` |
| 5 | `dummy_peripheral.v` | `tb/dummy models/` | 66 | Mô hình ngoại vi phát `dreq` và nhận `dack` |
| 6 | `dummy_arbiter.v` | `tb/dummy models/` | 48 | Mô hình Bus Arbiter nhận `bus_req` và cấp `bus_grant` |
| 7 | `test_plan_tv4.md` | `docs/` | — | Kế hoạch kiểm thử chi tiết |
| 8 | `test_report_tv4.md` | `docs/` | — | Báo cáo kết quả kiểm thử (tài liệu này) |

---

## 2. Kết quả chạy mô phỏng thực tế

### 2.1. Kết quả Unit Test FSM (`tb_dma_fsm.v`)
```text
[PASS] Step 01: Reset -> IDLE
[PASS] Step 02: Nha reset -> IDLE
[PASS] Step 03: dreq=1, dma_en=0 -> Giu IDLE
[PASS] Step 04: dreq=0, dma_en=1 -> Giu IDLE
[PASS] Step 05: Du dieu kien -> REQ_BUS
[PASS] Step 06: Cho grant -> Giu REQ_BUS
[PASS] Step 07: bus_grant=1 -> TRANSFER
[PASS] Step 08: Dang truyen -> TRANSFER
[PASS] Step 09: transfer_done=1 -> DONE
[PASS] Step 10: Sau DONE -> Ve IDLE
[PASS] Step 11: Async Reset -> Ve IDLE

=== KET QUA FSM: 11/11 PASS (FAIL: 0) ===
```

### 2.2. Kết quả Integration Test Hệ Thống (`tb_dma_top.v`)
```text
[PASS] TEST 1: Doc/Ghi thanh ghi SRC
[RAM DOC] Addr=0x00000010 | Data=0xcafe0001 @ 235000
[RAM GHI] Addr=0x00000080 | Data=0xcafe0001 @ 255000
[PASS] TEST 2: Truyen DMA don 1 Word
[RAM DOC] Addr=0x00000100 | Data=0x55aa0000 @ 465000
...
[RAM GHI] Addr=0x0000021c | Data=0x55aa0007 @ 765000
[PASS] TEST 3: Truyen DMA Burst 8 Words
[PASS] TEST 4: Reset thanh ghi & intr ve 0

=== KET QUA: 4/4 PASS (FAIL: 0) ===
```

---

## 3. Tương thích với code của các thành viên khác

*   **TV1 (`dma_fsm.v`, `dma_controller.v`):** Khớp 100% (11/11 cổng FSM và 18/18 cổng Top-level).
*   **TV2 (`dma_reg.v`):** Khớp 100% Register Map (`4'h0` SRC, `4'h4` DST, `4'h8` LEN, `4'hC` CTRL_STATUS với W1C bit `[3]`).
*   **TV3 (`dma_datapath.v`):** Sử dụng bản tương thích 14 cổng để chạy mô phỏng hệ thống thông suốt.
*   **TV5 (Edge-case & Synthesis):** Sẵn sàng kế thừa `tb_dma_top.v` để bổ sung các corner-case nâng cao và tổng hợp mạch.
