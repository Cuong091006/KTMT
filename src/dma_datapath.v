`timescale 1ns/1ps

//=============================================================================
// Module:      dma_datapath
// Dự án:       Thiết kế & Mô phỏng DMA Controller (Verilog)
// Phân công:   Thành viên 3 (Khối Data Path, FIFO & Giao tiếp Bộ nhớ)
// Ghi chú:     Bản cài đặt chuẩn (Functional Reference / Stub Model) do TV4
//              xây dựng để phục vụ mô phỏng kiểm thử độc lập cho cả nhóm.
//              TV3 có thể tái sử dụng hoặc mở rộng thêm tính năng từ file này.
//
//              Bản 30/11/2026 — TV4 chốt dùng bản này làm khối datapath của
//              hệ thống, với đúng 14 cổng đã thỏa thuận. Lý do: module
//              `dma_datapath_master` do TV3 bàn giao khác cả giao diện lẫn
//              giao thức bộ nhớ (xem docs/test_plan_tv4.md §6.5), nếu nhúng
//              vào thì buộc TV1/TV2/TV3 phải sửa file của họ. Giữ bản này
//              giúp KHÔNG thành viên nào phải sửa gì: TV1 `dma_fsm.v` và TV2
//              `dma_reg.v` dùng nguyên bản bàn giao, TV4 chỉ nối dây ở
//              `dma_controller.v`.
//=============================================================================

module dma_datapath (
    input  wire        clk,
    input  wire        rst_n,

    // Giao tiếp với dma_fsm
    input  wire        start_transfer,
    output reg         transfer_done,

    // Giao tiếp Bus Bộ nhớ (Master Interface)
    output reg  [31:0] mem_addr,
    output reg         mem_wr_en,
    output reg         mem_rd_en,
    output reg  [31:0] mem_wr_data,
    input  wire [31:0] mem_rd_data,
    input  wire        mem_ready,

    // Giao tiếp cấu hình từ dma_reg
    input  wire [31:0] TV3_src_addr,
    input  wire [31:0] TV3_dst_addr,
    input  wire [31:0] TV3_transfer_len, // Số từ 32-bit cần truyền
    input  wire [3:0]  TV3_ctrl_mode
);

    // Máy trạng thái nội bộ của Datapath: Đọc nguồn -> Ghi đích
    localparam [1:0] DP_IDLE       = 2'b00;
    localparam [1:0] DP_READ_SRC   = 2'b01;
    localparam [1:0] DP_WRITE_DST  = 2'b10;
    localparam [1:0] DP_DONE       = 2'b11;

    reg [1:0]  dp_state;
    reg [31:0] cur_src_addr;
    reg [31:0] cur_dst_addr;
    reg [31:0] words_remaining;
    reg [31:0] data_buffer;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dp_state        <= DP_IDLE;
            transfer_done   <= 1'b0;
            mem_addr        <= 32'h0;
            mem_wr_en       <= 1'b0;
            mem_rd_en       <= 1'b0;
            mem_wr_data     <= 32'h0;
            data_buffer     <= 32'h0;
            cur_src_addr    <= 32'h0;
            cur_dst_addr    <= 32'h0;
            words_remaining <= 32'h0;
        end else begin
            case (dp_state)
                DP_IDLE: begin
                    transfer_done <= 1'b0;
                    mem_wr_en     <= 1'b0;
                    mem_rd_en     <= 1'b0;

                    if (start_transfer) begin
                        cur_src_addr    <= TV3_src_addr;
                        cur_dst_addr    <= TV3_dst_addr;
                        words_remaining <= TV3_transfer_len;

                        // BUG-01 FIX: LEN = 0 => khong truyen tu nao, bao xong ngay.
                        // mem_rd_en / mem_wr_en da duoc xoa = 0 o dau nhanh DP_IDLE
                        if (TV3_transfer_len == 32'h0) begin
                            transfer_done <= 1'b1;
                            dp_state      <= DP_DONE;
                        end else begin
                            // Bắt đầu chu kỳ đọc từ ô nhớ nguồn đầu tiên
                            mem_addr        <= TV3_src_addr;
                            mem_rd_en       <= 1'b1;
                            dp_state        <= DP_READ_SRC;
                        end
                    end
                end

                DP_READ_SRC: begin
                    // Giữ lệnh đọc cho tới khi bộ nhớ phản hồi mem_ready == 1
                    if (mem_ready) begin
                        data_buffer <= mem_rd_data;
                        mem_rd_en   <= 1'b0;

                        // Chuyển ngay sang chu kỳ ghi ô nhớ đích
                        mem_addr    <= cur_dst_addr;
                        mem_wr_data <= mem_rd_data;
                        mem_wr_en   <= 1'b1;
                        dp_state    <= DP_WRITE_DST;
                    end
                end

                DP_WRITE_DST: begin
                    // Giữ lệnh ghi cho tới khi bộ nhớ phản hồi mem_ready == 1
                    if (mem_ready) begin
                        mem_wr_en <= 1'b0;

                        // Cập nhật con trỏ địa chỉ (tăng 4 byte = 1 từ 32-bit)
                        cur_src_addr <= cur_src_addr + 4;
                        cur_dst_addr <= cur_dst_addr + 4;

                        if (words_remaining > 1) begin
                            words_remaining <= words_remaining - 1;
                            // Tiếp tục đọc từ tiếp theo
                            mem_addr        <= cur_src_addr + 4;
                            mem_rd_en       <= 1'b1;
                            dp_state        <= DP_READ_SRC;
                        end else begin
                            words_remaining <= 0;
                            transfer_done   <= 1'b1; // Báo hoàn thành cho FSM
                            dp_state        <= DP_DONE;
                        end
                    end
                end

                DP_DONE: begin
                    // Đợi FSM kết thúc và hạ tín hiệu start_transfer
                    if (!start_transfer) begin
                        transfer_done <= 1'b0;
                        dp_state      <= DP_IDLE;
                    end
                end

                default: dp_state <= DP_IDLE;
            endcase
        end
    end

endmodule
