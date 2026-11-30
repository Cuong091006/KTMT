# Tài liệu Bàn giao `dma_reg` (TV2 Handoff)

> **Module:** `dma_reg` (`src/dma_reg.v`)  
> **Top-level liên kết:** `src/dma_controller.v`  
> **Đặc tả & Memory Map:** [docs/dma_reg_spec.md](dma_reg_spec.md), [docs/memory_map.md](memory_map.md)

---

## (a) Bảng Port Cuối Cùng của `dma_reg`

Khớp 100% với thực thể `u_dma_reg` trong `src/dma_controller.v`:

| Port | Hướng | Độ rộng | Kiểu trong `dma_reg.v` | Đấu nối tại `dma_controller.v` | Ghi chú |
|---|---|---:|---|---|---|
| `clk` | `input` | 1 bit | `input wire` | `clk` | Xung nhịp hệ thống (cạnh lên) |
| `rst_n` | `input` | 1 bit | `input wire` | `rst_n` | Reset bất đồng bộ, tích cực mức thấp |
| `cpu_addr` | `input` | 4 bit | `input wire [3:0]` | `cpu_addr` | Offset thanh ghi (`4'h0`, `4'h4`, `4'h8`, `4'hC`) |
| `cpu_wr_en` | `input` | 1 bit | `input wire` | `cpu_wr_en` | Ghi đồng bộ tại `posedge clk` |
| `cpu_rd_en` | `input` | 1 bit | `input wire` | `cpu_rd_en` | Đọc tổ hợp ngay trong chu kỳ `cpu_rd_en=1` |
| `cpu_wr_data` | `input` | 32 bit | `input wire [31:0]` | `cpu_wr_data` | Dữ liệu ghi từ CPU |
| `cpu_rd_data` | `output` | 32 bit | `output reg [31:0]` | `cpu_rd_data` | Đọc tổ hợp; bằng `0` khi `cpu_rd_en=0` hoặc addr lạ |
| `intr` | `output` | 1 bit | `output wire` | `intr` | `intr_pending & irq_en` (xóa pending bằng W1C `4'hC[3]=1`) |
| `TV2_dma_en` | `output` | 1 bit | `output reg` | `w_dma_en` → `u_dma_fsm.dma_en` | Cho phép `dma_fsm` chạy; tự xóa về `0` khi `TV2_dma_done=1` |
| `TV2_dma_done` | `input` | 1 bit | `input wire` | `w_dma_done` ← `u_dma_fsm.dma_done` | Xung 1 chu kỳ ở trạng thái `DONE` |
| `TV2_dma_busy` | `input` | 1 bit | `input wire` | `w_dma_busy` ← `u_dma_fsm.dma_busy` | `1` khi `dma_fsm` khác `IDLE`; chặn ghi cấu hình |
| `TV2_src_addr` | `output` | 32 bit | `output reg [31:0]` | `w_src_addr` → `u_dma_datapath.TV3_src_addr` | Địa chỉ nguồn (`4'h0`) |
| `TV2_dst_addr` | `output` | 32 bit | `output reg [31:0]` | `w_dst_addr` → `u_dma_datapath.TV3_dst_addr` | Địa chỉ đích (`4'h4`) |
| `TV2_transfer_len` | `output` | 32 bit | `output reg [31:0]` | `w_transfer_len` → `u_dma_datapath.TV3_transfer_len` | Độ dài truyền (`4'h8`) |
| `TV2_ctrl_mode` | `output` | 4 bit | `output reg [3:0]` | `w_ctrl_mode` → `u_dma_datapath.TV3_ctrl_mode` | Trường `CTRL_STATUS[7:4]` (`4'hC`) |

---

## (b) Giao tiếp `ctrl_mode` dành cho TV3 (`dma_datapath`)

- Trong `dma_reg`, thanh ghi `CTRL_STATUS` (offset `4'hC`) lưu trường `CTRL_STATUS[7:4]` (4 bit) và xuất nguyên trạng ra cổng `TV2_ctrl_mode[3:0]`, nối qua dây `w_ctrl_mode[3:0]` tới `u_dma_datapath.TV3_ctrl_mode[3:0]`.
- `dma_reg` **không giải mã nội bộ** các bit con của `TV2_ctrl_mode[3:0]`: reset về `4'h0`, cho phép ghi khi `TV2_dma_busy == 0`, giữ nguyên giá trị suốt phiên truyền và sau khi `TV2_dma_done` tự xóa `CTRL_STATUS[0]` (`dma_en`).
- **Lưu ý cho TV3:** `dma_datapath` cần chốt quy ước giải mã `TV3_ctrl_mode[3:0]` (tăng/giữ địa chỉ nguồn/đích, burst hay single...) và giữ giao tiếp 14 port khớp `u_dma_datapath` trong `src/dma_controller.v`.

---

## (c) Chuỗi lệnh CPU chuẩn dành cho TV4 (Khớp `dummy_cpu.v` & `tb_dma_top.v`)

1. **(Tùy chọn) Kiểm tra rảnh:** Đọc `CTRL_STATUS` (`cpu_addr = 4'hC`) và chờ `cpu_rd_data[2] == 1'b0` (`busy == 0`).
2. **Nạp địa chỉ nguồn (`SRC`):** Ghi `cpu_addr = 4'h0`, `cpu_wr_data = <SRC_ADDR>`.
3. **Nạp địa chỉ đích (`DST`):** Ghi `cpu_addr = 4'h4`, `cpu_wr_data = <DST_ADDR>`.
4. **Nạp độ dài truyền (`LEN`):** Ghi `cpu_addr = 4'h8`, `cpu_wr_data = <TRANSFER_LEN>`.
5. **Bật DMA & IRQ (`CTRL_STATUS`):** Ghi `cpu_addr = 4'hC`, `cpu_wr_data = {24'h0, <CTRL_MODE[3:0]>, 2'b00, 1'b1, 1'b1}` (ví dụ `32'h0000_0003` cho `mode=0, irq_en=1, dma_en=1`).
6. **Chờ hoàn tất (`intr`):** Chờ `intr == 1'b1` (hoặc polling `4'hC` chờ `bit[3] == 1 && bit[2] == 0`).
7. **Xóa ngắt (`W1C`):** Ghi `cpu_addr = 4'hC`, `cpu_wr_data = 32'h0000_0008` (bit `[3] = 1`) để xóa `intr_pending` về `0`.

---

## (d) Danh sách Edge Case TV5 nên test

| STT | Kịch bản Edge Case | Hành vi kỳ vọng cần kiểm tra |
|---:|---|---|
| 1 | **`len = 0` (`4'h8 = 0`)** | `dma_datapath` không treo `TRANSFER` / không ghi rác RAM; `dma_reg` tự xóa `dma_en` và bật `intr_pending` đúng khi `dma_done` về. |
| 2 | **`len` lẻ / không chia hết cho 4** | Kiểm tra `TV2_transfer_len` truyền đúng tới `TV3_transfer_len`, không ghi tràn vùng nhớ lân cận. |
| 3 | **CPU ghi cấu hình khi `busy = 1`** | Ghi vào `SRC` (`4'h0`), `DST` (`4'h4`), `LEN` (`4'h8`), `CTRL_STATUS[7:4,1:0]` khi `4'hC[2]==1` bị bỏ qua; W1C `4'hC[3]=1` vẫn xóa được `intr_pending` (khi `dma_done==0`). |
| 4 | **Abort / Reset (`rst_n = 0`) giữa chừng khi `busy = 1`** | `dma_fsm` về `IDLE`, `bus_req=0`, `dack=0`; toàn bộ `SRC`, `DST`, `LEN`, `CTRL_STATUS`, `dma_en`, `irq_en`, `intr_pending`, `intr` reset về `0`. |
| 5 | **`dreq` giữ mức cao liên tục sau `DONE`** | Sau cạnh lên `DONE`, `TV2_dma_en` đã tự xóa về `0` nên `dma_fsm` đứng yên ở `IDLE`, không tự re-trigger. |
| 6 | **`dma_done` trùng cạnh `cpu_wr_en`** | Nếu `TV2_dma_done == 1` cùng cạnh CPU ghi `4'hC[0]=1` hoặc W1C `4'hC[3]=1`: phần cứng luôn thắng (`dma_en <= 0`, `intr_pending <= 1`). |
| 7 | **`irq_en = 0` khi `dma_done` xảy ra** | `intr_pending` (`4'hC[3]`) vẫn lên `1` để polling đọc được, nhưng chân `intr` giữ `0` cho tới khi bật `irq_en = 1`. |
