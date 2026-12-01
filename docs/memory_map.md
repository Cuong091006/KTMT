# DMA Register Memory Map (`dma_reg`)

> **Nguồn đối chiếu RTL:** `src/dma_reg.v`, [docs/dma_reg_spec.md](dma_reg_spec.md)  
> **Quy ước địa chỉ:** `cpu_addr[3:0]` đánh theo byte-offset bước 4 (`4'h0`, `4'h4`, `4'h8`, `4'hC`), đồng bộ với `TV4-Đạt`. Khi `cpu_rd_en == 0` hoặc địa chỉ ngoài bảng, `cpu_rd_data` trả về `32'h0000_0000`.

---

## 1. Bảng Memory Map

| offset | tên | bit | tên bit | access | reset | mô tả |
|---|---|---|---|---|---|---|
| `4'h0` | `SRC` | `[31:0]` | `src_addr` | `RW` (chặn ghi khi `busy=1`) | `32'h0000_0000` | Địa chỉ nguồn truyền DMA, nối ra `TV2_src_addr[31:0]` |
| `4'h4` | `DST` | `[31:0]` | `dst_addr` | `RW` (chặn ghi khi `busy=1`) | `32'h0000_0000` | Địa chỉ đích truyền DMA, nối ra `TV2_dst_addr[31:0]` |
| `4'h8` | `LEN` | `[31:0]` | `transfer_len` | `RW` (chặn ghi khi `busy=1`) | `32'h0000_0000` | Số byte/word cần truyền, nối ra `TV2_transfer_len[31:0]` |
| `4'hC` | `CTRL_STATUS` | `[0]` | `dma_en` | `RW` (chặn ghi khi `busy=1`, HW auto-clear khi `dma_done=1`) | `1'b0` | Cho phép DMA chạy (`TV2_dma_en`); tự xóa về `0` tại cạnh lên `clk` khi `TV2_dma_done == 1` |
| `4'hC` | `CTRL_STATUS` | `[1]` | `irq_en` | `RW` (chặn ghi khi `busy=1`) | `1'b0` | Cho phép xuất ngắt (`intr = intr_pending & irq_en`) |
| `4'hC` | `CTRL_STATUS` | `[2]` | `busy` | `RO` | `1'b0` | Phản ánh trực tiếp `TV2_dma_busy` từ `dma_fsm` (`1` khi FSM khác `IDLE`) |
| `4'hC` | `CTRL_STATUS` | `[3]` | `intr_pending` | `W1C` | `1'b0` | Cờ ngắt hoàn thành; HW set `1` khi `TV2_dma_done == 1` (ưu tiên cao hơn W1C), CPU ghi `1` để xóa về `0` |
| `4'hC` | `CTRL_STATUS` | `[7:4]` | `ctrl_mode` | `RW` (chặn ghi khi `busy=1`) | `4'h0` | 4-bit chế độ truyền gửi sang `dma_datapath` qua `TV2_ctrl_mode[3:0]` |
| `4'hC` | `CTRL_STATUS` | `[31:8]` | `reserved` | `RO` | `24'h0` | Luôn đọc về `0`, bỏ qua mọi thao tác ghi |
| Khác | `UNMAPPED` | `[31:0]` | `—` | `RO` | `32'h0000_0000` | Địa chỉ chưa dùng: đọc trả `32'h0000_0000`, ghi bị bỏ qua |

---

## 2. Sơ đồ quan hệ `dma_en` / `busy` / `done` / `intr`

```text
CPU ghi CTRL_STATUS (4'hC) = 32'h0000_0003 (dma_en=1, irq_en=1, khi busy=0)
        │
        ▼
  [dma_en = 1] ──(dreq == 1)──▶ dma_fsm: IDLE ──▶ REQ_BUS ──▶ TRANSFER ──▶ DONE
                                  busy=0           busy=1      busy=1       busy=1
                                  done=0           done=0      done=0       done=1
                                                                              │
        ┌─────────────────────────────────────────────────────────────────────┘
        │ Tại cạnh lên clk tiếp theo (TV2_dma_done == 1):
        ▼
  dma_reg:  TV2_dma_en   <= 0  (chặn re-trigger dù dreq vẫn = 1)
            intr_pending <= 1  (intr = intr_pending & irq_en -> lên 1 nếu irq_en=1)
  dma_fsm:  DONE ──▶ IDLE (busy=0, done=0)
        │
        ▼
CPU ghi CTRL_STATUS (4'hC) = 32'h0000_0008 (bit[3]=1, W1C khi done=0)
        └──▶ intr_pending <= 0  ──▶ intr = 0
```
