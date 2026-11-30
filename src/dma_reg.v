`timescale 1ns/1ps

// Module dma_reg (TV2) — Đồng bộ Register Map với TV4 (4'h0, 4'h4, 4'h8, 4'hC):
// - 4'h0: SRC[31:0]
// - 4'h4: DST[31:0]
// - 4'h8: LEN[31:0]
// - 4'hC: CTRL_STATUS ([0]=dma_en, [1]=irq_en, [2]=busy RO, [3]=intr_pending W1C, [7:4]=ctrl_mode)
module dma_reg (
    input  wire        clk,
    input  wire        rst_n,

    // Giao tiếp với CPU (Slave Interface)
    input  wire [3:0]  cpu_addr,
    input  wire        cpu_wr_en,
    input  wire        cpu_rd_en,
    input  wire [31:0] cpu_wr_data,
    output reg  [31:0] cpu_rd_data,
    output wire        intr,

    // Giao tiếp với dma_fsm & dma_datapath
    output reg         TV2_dma_en,
    input  wire        TV2_dma_done,
    input  wire        TV2_dma_busy,
    output reg  [31:0] TV2_src_addr,
    output reg  [31:0] TV2_dst_addr,
    output reg  [31:0] TV2_transfer_len,
    output reg  [3:0]  TV2_ctrl_mode
);

    localparam [3:0] ADDR_SRC         = 4'h0;
    localparam [3:0] ADDR_DST         = 4'h4;
    localparam [3:0] ADDR_LEN         = 4'h8;
    localparam [3:0] ADDR_CTRL_STATUS = 4'hC;

    reg irq_en;
    reg intr_pending;

    // Ngắt đầu ra chỉ bật khi có cờ pending và được cho phép (irq_en)
    assign intr = intr_pending & irq_en;

    // Đọc tổ hợp (Combinational Read)
    always @(*) begin
        if (!cpu_rd_en) begin
            cpu_rd_data = 32'h0000_0000;
        end else begin
            case (cpu_addr)
                ADDR_SRC:         cpu_rd_data = TV2_src_addr;
                ADDR_DST:         cpu_rd_data = TV2_dst_addr;
                ADDR_LEN:         cpu_rd_data = TV2_transfer_len;
                ADDR_CTRL_STATUS: cpu_rd_data = {24'h0, TV2_ctrl_mode, intr_pending, TV2_dma_busy, irq_en, TV2_dma_en};
                default:          cpu_rd_data = 32'h0000_0000;
            endcase
        end
    end

    // Ghi đồng bộ theo cạnh lên clk, reset bất đồng bộ tích cực mức thấp
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            irq_en           <= 1'b0;
            intr_pending     <= 1'b0;
            TV2_dma_en       <= 1'b0;
            TV2_src_addr     <= 32'h0000_0000;
            TV2_dst_addr     <= 32'h0000_0000;
            TV2_transfer_len <= 32'h0000_0000;
            TV2_ctrl_mode    <= 4'h0;
        end else begin
            // 1. CPU write: chặn ghi SRC/DST/LEN và các bit cấu hình CTRL_STATUS khi busy=1;
            //    riêng bit [3] intr_pending (W1C) luôn cho phép CPU xóa khi done=0.
            if (cpu_wr_en) begin
                case (cpu_addr)
                    ADDR_SRC: begin
                        if (!TV2_dma_busy) begin
                            TV2_src_addr <= cpu_wr_data;
                        end
                    end
                    ADDR_DST: begin
                        if (!TV2_dma_busy) begin
                            TV2_dst_addr <= cpu_wr_data;
                        end
                    end
                    ADDR_LEN: begin
                        if (!TV2_dma_busy) begin
                            TV2_transfer_len <= cpu_wr_data;
                        end
                    end
                    ADDR_CTRL_STATUS: begin
                        if (!TV2_dma_busy) begin
                            TV2_dma_en    <= cpu_wr_data[0];
                            irq_en        <= cpu_wr_data[1];
                            TV2_ctrl_mode <= cpu_wr_data[7:4];
                        end
                        // Bit [2] là busy (RO), [31:8] là Reserved (RO): bỏ qua khi ghi
                        // Bit [3] là intr_pending (W1C): ghi 1 để xóa về 0
                        if (cpu_wr_data[3]) begin
                            intr_pending <= 1'b0;
                        end
                    end
                    default: ; // Địa chỉ lạ: bỏ qua khi ghi
                endcase
            end

            // 2. Sự kiện hoàn thành từ dma_fsm (ưu tiên cao hơn CPU write khi cùng cạnh clk)
            if (TV2_dma_done) begin
                TV2_dma_en   <= 1'b0;
                intr_pending <= 1'b1;
            end
        end
    end

endmodule
