`timescale 1ns/1ps

// Stub module dma_datapath phục vụ kiểm tra tích hợp dma_controller + dma_fsm + dma_reg.
// Port khớp 100% với u_dma_datapath trong dma_controller.v.
// Khi XFER_CYCLES > 0, tự bật transfer_done sau XFER_CYCLES chu kỳ ở trạng thái TRANSFER.
module dma_datapath #(
    parameter integer XFER_CYCLES = 4
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start_transfer,
    output wire        transfer_done,
    output wire [31:0] mem_addr,
    output wire        mem_wr_en,
    output wire        mem_rd_en,
    output wire [31:0] mem_wr_data,
    input  wire [31:0] mem_rd_data,
    input  wire        mem_ready,
    input  wire [31:0] TV3_src_addr,
    input  wire [31:0] TV3_dst_addr,
    input  wire [31:0] TV3_transfer_len,
    input  wire [3:0]  TV3_ctrl_mode
);

    reg [31:0] xfer_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            xfer_cnt <= 32'd0;
        end else if (!start_transfer) begin
            xfer_cnt <= 32'd0;
        end else if (XFER_CYCLES > 0) begin
            if (xfer_cnt < XFER_CYCLES - 1) begin
                xfer_cnt <= xfer_cnt + 32'd1;
            end
        end
    end

    assign transfer_done = (XFER_CYCLES > 0) && start_transfer && (xfer_cnt == XFER_CYCLES - 1);
    assign mem_addr      = 32'h0000_0000;
    assign mem_wr_en     = 1'b0;
    assign mem_rd_en     = 1'b0;
    assign mem_wr_data   = 32'h0000_0000;

endmodule
