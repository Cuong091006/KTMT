# Đặc tả Module `dma_reg` (DMA Register File & CPU Slave Interface)

> **Trạng thái:** Đã đồng bộ Register Map với TV4 (`origin/TV4-Đạt`) và chuẩn bị cấu trúc `src/` khớp `origin/main`.  
> **Tham chiếu nguồn:** `src/dma_controller.v`, `src/dma_fsm.v`, `src/dma_reg.v`.

---

## 1. Bảng Port Giao Tiếp (`dma_reg`)

Danh sách toàn bộ 15 cổng của module `dma_reg` khớp 100% với đấu nối `u_dma_reg` trong `dma_controller.v`:

| STT | Tên Port | Hướng (so với `dma_reg`) | Độ rộng | Khai báo Verilog | Tín hiệu nối trong `dma_controller.v` | Mô tả chức năng |
|---:|---|---|---:|---|---|---|
| 1 | `clk` | `input` | 1 bit | `input wire` | `clk` | Xung nhịp hệ thống |
| 2 | `rst_n` | `input` | 1 bit | `input wire` | `rst_n` | Reset tích cực mức thấp (Active-low) |
| 3 | `cpu_addr` | `input` | 4 bit | `input wire [3:0]` | `cpu_addr` | Địa chỉ thanh ghi DMA (`4'h0`, `4'h4`, `4'h8`, `4'hC`) |
| 4 | `cpu_wr_en` | `input` | 1 bit | `input wire` | `cpu_wr_en` | Cho phép CPU ghi thanh ghi (tích cực mức cao) |
| 5 | `cpu_rd_en` | `input` | 1 bit | `input wire` | `cpu_rd_en` | Cho phép CPU đọc thanh ghi (tích cực mức cao) |
| 6 | `cpu_wr_data` | `input` | 32 bit | `input wire [31:0]` | `cpu_wr_data` | Dữ liệu CPU ghi vào thanh ghi |
| 7 | `cpu_rd_data` | `output` | 32 bit | `output reg [31:0]` | `cpu_rd_data` | Dữ liệu thanh ghi trả về cho CPU |
| 8 | `intr` | `output` | 1 bit | `output wire` | `intr` | Ngắt báo hoàn thành DMA (`intr_pending & irq_en`) |
| 9 | `TV2_dma_en` | `output` | 1 bit | `output reg` | `w_dma_en` → `u_dma_fsm.dma_en` | Cho phép FSM bắt đầu DMA khi có `dreq` |
| 10 | `TV2_dma_done` | `input` | 1 bit | `input wire` | `w_dma_done` ← `u_dma_fsm.dma_done` | Xung 1 chu kỳ ở trạng thái `DONE` từ FSM |
| 11 | `TV2_dma_busy` | `input` | 1 bit | `input wire` | `w_dma_busy` ← `u_dma_fsm.dma_busy` | Báo DMA đang bận (`state != IDLE` trong FSM) |
| 12 | `TV2_src_addr` | `output` | 32 bit | `output reg [31:0]` | `w_src_addr` → `u_dma_datapath.TV3_src_addr` | Địa chỉ nguồn truyền DMA |
| 13 | `TV2_dst_addr` | `output` | 32 bit | `output reg [31:0]` | `w_dst_addr` → `u_dma_datapath.TV3_dst_addr` | Địa chỉ đích truyền DMA |
| 14 | `TV2_transfer_len` | `output` | 32 bit | `output reg [31:0]` | `w_transfer_len` → `u_dma_datapath.TV3_transfer_len` | Số lượng byte/word cần truyền |
| 15 | `TV2_ctrl_mode` | `output` | 4 bit | `output reg [3:0]` | `w_ctrl_mode` → `u_dma_datapath.TV3_ctrl_mode` | Chế độ điều khiển truyền gửi cho Datapath |

---

## 2. Bản đồ Thanh ghi (Register Map — Đồng bộ TV4)

`cpu_addr[3:0]` đánh theo byte-offset bước 4 (`4'h0`, `4'h4`, `4'h8`, `4'hC`), khớp với `dummy_cpu.v` và `tb_dma_top.v` của TV4:

| Offset (`cpu_addr[3:0]`) | Tên Thanh ghi | Bit-field | Tên Trường | Access | Reset Value (`rst_n == 0`) | Mô tả |
|---|---|---|---|---|---|---|
| `4'h0` | `SRC` | `[31:0]` | `src_addr` | `RW` | `32'h0000_0000` | Địa chỉ nguồn (`TV2_src_addr`) |
| `4'h4` | `DST` | `[31:0]` | `dst_addr` | `RW` | `32'h0000_0000` | Địa chỉ đích (`TV2_dst_addr`) |
| `4'h8` | `LEN` | `[31:0]` | `transfer_len` | `RW` | `32'h0000_0000` | Độ dài truyền (`TV2_transfer_len`) |
| `4'hC` | `CTRL_STATUS` | `[0]` | `dma_en` | `RW` (HW auto-clear) | `1'b0` | Cho phép/Start DMA (`TV2_dma_en`); tự xóa về `0` khi `TV2_dma_done == 1` |
| `4'hC` | `CTRL_STATUS` | `[1]` | `irq_en` | `RW` | `1'b0` | Cho phép xuất ngắt ra cổng `intr` (`intr = intr_pending & irq_en`) |
| `4'hC` | `CTRL_STATUS` | `[2]` | `busy` | `RO` | `1'b0` | Phản ánh trực tiếp tín hiệu `TV2_dma_busy` |
| `4'hC` | `CTRL_STATUS` | `[3]` | `intr_pending` | `W1C` | `1'b0` | Cờ ngắt hoàn thành; HW set `1` khi `TV2_dma_done == 1`, CPU ghi `1` để xóa về `0` |
| `4'hC` | `CTRL_STATUS` | `[7:4]` | `ctrl_mode` | `RW` | `4'h0` | Chế độ điều khiển (`TV2_ctrl_mode[3:0]`) |
| `4'hC` | `CTRL_STATUS` | `[31:8]` | `reserved` | `RO` | `24'h0` | Đọc luôn về `0`, ghi bị bỏ qua |
| Khác (`4'h1`..`4'h3`, `4'h5`..`4'h7`, `4'h9`..`4'hB`, `4'hD`..`4'hF`) | `UNMAPPED` | `[31:0]` | — | `RO` | `32'h0000_0000` | Địa chỉ chưa dùng: đọc về `0`, ghi bị bỏ qua |

---

## 3. Quy tắc Hành vi (Behavioral Rules)

### 3.1. Reset (`rst_n`)
- Dùng reset bất đồng bộ tích cực mức thấp (`always @(posedge clk or negedge rst_n)`) đồng nhất với `dma_fsm.v`.
- Khi `rst_n == 0`: `TV2_src_addr`, `TV2_dst_addr`, `TV2_transfer_len`, `TV2_ctrl_mode`, `TV2_dma_en`, `irq_en`, `intr_pending` đều về `0`.

### 3.2. Bật `dma_en` và tự xóa `dma_en` khi nhận `dma_done`
- Khi `cpu_wr_en == 1`, `cpu_addr == 4'hC`, `TV2_dma_busy == 0`: `TV2_dma_en <= cpu_wr_data[0]`, `irq_en <= cpu_wr_data[1]`, `TV2_ctrl_mode <= cpu_wr_data[7:4]`.
- Khi `TV2_dma_done == 1` tại cạnh lên `clk`, `dma_reg` tự động xóa `TV2_dma_en <= 1'b0` để tránh re-trigger DMA nếu `dreq` vẫn giữ mức cao.

### 3.3. Chốt, mask và xóa `intr` (W1C)
- **Chốt:** Khi `TV2_dma_done == 1` tại cạnh lên `clk`, `intr_pending <= 1'b1`.
- **Xuất ngắt:** `intr = intr_pending & irq_en`.
- **Xóa W1C:** CPU ghi vào `4'hC` (`CTRL_STATUS`) với `cpu_wr_data[3] == 1'b1` (ví dụ `32'h0000_0008` như trong `tb_dma_top.v` của TV4) để xóa `intr_pending <= 1'b0`. Ghi `cpu_wr_data[3] == 1'b0` giữ nguyên `intr_pending`.

### 3.4. Ghi cấu hình khi `busy = 1`
- Khi `TV2_dma_busy == 1`, mọi thao tác ghi vào `SRC` (`4'h0`), `DST` (`4'h4`), `LEN` (`4'h8`) và các bit cấu hình `CTRL_STATUS[7:4, 1:0]` đều bị bỏ qua.
- Riêng thao tác W1C xóa `intr_pending` ở `CTRL_STATUS[3]` vẫn được phép khi `TV2_dma_busy == 1`.

### 3.5. Kiểu đọc & địa chỉ lạ
- **Đọc tổ hợp (Combinational Read):** Khi `cpu_rd_en == 1`, `cpu_rd_data` xuất ngay giá trị thanh ghi tương ứng (`4'h0`, `4'h4`, `4'h8`, `4'hC`) — tương thích cả đọc 0 chu kỳ lẫn task `cpu_read` lấy mẫu sau 1 chu kỳ của TV4.
- Khi `cpu_rd_en == 0` hoặc đọc địa chỉ lạ: trả về `32'h0000_0000`.

### 3.6. Độ ưu tiên khi `TV2_dma_done == 1` trùng `cpu_wr_en == 1`
- Phần cứng (`TV2_dma_done`) luôn thắng CPU write: `TV2_dma_en <= 1'b0` và `intr_pending <= 1'b1` (kể cả khi CPU đồng thời ghi `CTRL_STATUS[0]=1` hoặc W1C `CTRL_STATUS[3]=1`).
