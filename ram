`timescale 1ns / 1ps

module dma_datapath_master #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 32,
    parameter CNT_WIDTH  = 32,
    parameter FIFO_DEPTH = 8,
    parameter FIFO_PTR_W = $clog2(FIFO_DEPTH)
)(
    input  wire                  clk,
    input  wire                  rst_n,

    // --------------------------------------------------------
    // Kết nối với Khối Thanh ghi 
    // --------------------------------------------------------
    input  wire                  cfg_start_pulse, // Xung bắt đầu phiên truyền mới
    input  wire                  cfg_abort,       // Yêu cầu dừng/hủy khẩn cấp
    input  wire [ADDR_WIDTH-1:0] cfg_src_addr,    // Địa chỉ nguồn ban đầu
    input  wire [ADDR_WIDTH-1:0] cfg_dst_addr,    // Địa chỉ đích ban đầu
    input  wire [CNT_WIDTH-1:0]  cfg_xfer_cnt,    // Số lượng word (4-byte) cần truyền
    input  wire                  cfg_src_inc,     // 1: tự tăng địa chỉ nguồn, 0: cố định
    input  wire                  cfg_dst_inc,     // 1: tự tăng địa chỉ đích, 0: cố định
    input  wire [7:0]            cfg_burst_len,   // Độ dài burst tối đa mỗi lần giữ bus

    // Trạng thái trả về cho Thanh ghi / FSM
    output reg  [CNT_WIDTH-1:0]  rem_xfer_cnt,    // Số từ dữ liệu còn lại chưa truyền xong
    output wire                  xfer_done,       // Báo đã hoàn tất toàn bộ khối dữ liệu
    output wire                  fifo_empty,
    output wire                  fifo_full,

    // --------------------------------------------------------
    // Kết nối điều khiển với Core FSM 
    // --------------------------------------------------------
    input  wire                  dp_req_bus,      // FSM yêu cầu Data Path xin bus
    input  wire                  dp_do_read,      // FSM cho phép thực hiện chu kỳ đọc RAM/nguồn
    input  wire                  dp_do_write,     // FSM cho phép thực hiện chu kỳ ghi RAM/đích
    input  wire                  dp_release_bus,  // FSM yêu cầu nhả bus
    output wire                  dp_bus_ready,    // Báo bus_req && bus_grant đã sẵn sàng
    output wire                  dp_read_done,    // Báo 1 word đã đọc xong và đẩy vào FIFO
    output wire                  dp_write_done,   // Báo 1 word đã ghi xong ra đích từ FIFO
    output wire                  dp_burst_reach,  // Báo đã đạt số lượng burst trong lượt giữ bus

    // --------------------------------------------------------
    // Giao tiếp Bộ nhớ/RAM - Master Interface (Vỏ-DMA.docx)
    // --------------------------------------------------------
    output reg                   bus_req,
    input  wire                  bus_grant,
    output reg  [ADDR_WIDTH-1:0] mem_addr,
    output reg                   mem_wr_en,
    output reg                   mem_rd_en,
    output reg  [DATA_WIDTH-1:0] mem_wr_data,
    input  wire [DATA_WIDTH-1:0] mem_rd_data,
    input  wire                  mem_ready
);

    // ========================================================
    // 1. BỘ ĐỆM FIFO ĐỒNG BỘ (SYNCHRONOUS FIFO)
    // ========================================================
    reg [DATA_WIDTH-1:0] fifo_mem [0:FIFO_DEPTH-1];
    reg [FIFO_PTR_W-1:0] wr_ptr;
    reg [FIFO_PTR_W-1:0] rd_ptr;
    reg [FIFO_PTR_W:0]   fifo_count;

    wire fifo_push;
    wire fifo_pop;

    // Đẩy vào FIFO khi đọc thành công từ RAM và FIFO chưa đầy
    assign fifo_push  = mem_rd_en && mem_ready && !fifo_full;
    // Lấy ra khỏi FIFO khi ghi thành công ra RAM và FIFO chưa rỗng
    assign fifo_pop   = mem_wr_en && mem_ready && !fifo_empty;

    assign fifo_empty = (fifo_count == 0);
    assign fifo_full  = (fifo_count == FIFO_DEPTH);

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr     <= {FIFO_PTR_W{1'b0}};
            rd_ptr     <= {FIFO_PTR_W{1'b0}};
            fifo_count <= {(FIFO_PTR_W+1){1'b0}};
            for (i = 0; i < FIFO_DEPTH; i = i + 1) begin
                fifo_mem[i] <= {DATA_WIDTH{1'b0}};
            end
        end else if (cfg_abort) begin
            wr_ptr     <= {FIFO_PTR_W{1'b0}};
            rd_ptr     <= {FIFO_PTR_W{1'b0}};
            fifo_count <= {(FIFO_PTR_W+1){1'b0}};
        end else begin
            if (fifo_push) begin
                fifo_mem[wr_ptr] <= mem_rd_data;
                wr_ptr           <= wr_ptr + 1'b1;
            end

            if (fifo_pop) begin
                rd_ptr <= rd_ptr + 1'b1;
            end

            case ({fifo_push, fifo_pop})
                2'b10:   fifo_count <= fifo_count + 1'b1; // Chỉ ghi vào FIFO
                2'b01:   fifo_count <= fifo_count - 1'b1; // Chỉ đọc ra khỏi FIFO
                default: fifo_count <= fifo_count;        // Không đổi hoặc vừa đọc vừa ghi
            endcase
        end
    end

    // ========================================================
    // 2. QUẢN LÝ ĐỊA CHỈ NGUỒN / ĐÍCH, BỘ ĐẾM & BURST
    // ========================================================
    reg [ADDR_WIDTH-1:0] src_addr_reg;
    reg [ADDR_WIDTH-1:0] dst_addr_reg;
    reg [7:0]            burst_cnt;

    // Đã hoàn tất khi bộ đếm còn lại = 0 và FIFO đã đẩy hết dữ liệu ra đích
    assign xfer_done      = (rem_xfer_cnt == {CNT_WIDTH{1'b0}}) && fifo_empty && !mem_wr_en;
    assign dp_bus_ready   = bus_req && bus_grant;
    assign dp_read_done   = fifo_push;
    assign dp_write_done  = fifo_pop;
    assign dp_burst_reach = (cfg_burst_len != 8'd0) && (burst_cnt >= cfg_burst_len);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            src_addr_reg <= {ADDR_WIDTH{1'b0}};
            dst_addr_reg <= {ADDR_WIDTH{1'b0}};
            rem_xfer_cnt <= {CNT_WIDTH{1'b0}};
            burst_cnt    <= 8'd0;
        end else if (cfg_start_pulse) begin
            src_addr_reg <= cfg_src_addr;
            dst_addr_reg <= cfg_dst_addr;
            rem_xfer_cnt <= cfg_xfer_cnt;
            burst_cnt    <= 8'd0;
        end else if (cfg_abort) begin
            rem_xfer_cnt <= {CNT_WIDTH{1'b0}};
            burst_cnt    <= 8'd0;
        end else begin
            // Cập nhật địa chỉ nguồn và số lượng từ còn lại khi đọc xong 1 word
            if (fifo_push) begin
                if (cfg_src_inc)
                    src_addr_reg <= src_addr_reg + 32'd4; // Căn lề word 32-bit (4 bytes)
                if (rem_xfer_cnt > 0)
                    rem_xfer_cnt <= rem_xfer_cnt - 1'b1;
                burst_cnt <= burst_cnt + 1'b1;
            end

            // Cập nhật địa chỉ đích khi ghi xong 1 word
            if (fifo_pop) begin
                if (cfg_dst_inc)
                    dst_addr_reg <= dst_addr_reg + 32'd4;
                burst_cnt <= burst_cnt + 1'b1;
            end

            // Reset bộ đếm burst khi nhả bus hoặc bắt đầu lượt mới
            if (dp_release_bus || (!dp_do_read && !dp_do_write)) begin
                burst_cnt <= 8'd0;
            end
        end
    end

    // ========================================================
    // 3. ĐIỀU KHIỂN BUS MASTER & TÍN HIỆU ĐỌC/GHI RAM
    // ========================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bus_req     <= 1'b0;
            mem_addr    <= {ADDR_WIDTH{1'b0}};
            mem_wr_en   <= 1'b0;
            mem_rd_en   <= 1'b0;
            mem_wr_data <= {DATA_WIDTH{1'b0}};
        end else if (cfg_abort || dp_release_bus) begin
            bus_req     <= 1'b0;
            mem_rd_en   <= 1'b0;
            mem_wr_en   <= 1'b0;
        end else begin
            // Xin quyền điều khiển Bus khi FSM yêu cầu
            if (dp_req_bus)
                bus_req <= 1'b1;

            // Mặc định hạ xung lệnh khi đã hoàn thành 1 nhịp mem_ready
            if (mem_rd_en && mem_ready)
                mem_rd_en <= 1'b0;

            if (mem_wr_en && mem_ready)
                mem_wr_en <= 1'b0;

            // Chỉ thao tác RAM khi đã được cấp bus (bus_grant == 1)
            if (bus_grant) begin
                // Chu kỳ ĐỌC từ địa chỉ nguồn (chỉ đọc khi FIFO chưa đầy và còn dữ liệu cần đọc)
                if (dp_do_read && !fifo_full && (rem_xfer_cnt > 0) && !(mem_rd_en && !mem_ready)) begin
                    mem_addr  <= src_addr_reg;
                    mem_rd_en <= 1'b1;
                    mem_wr_en <= 1'b0;
                end
                // Chu kỳ GHI ra địa chỉ đích (chỉ ghi khi FIFO có dữ liệu)
                else if (dp_do_write && !fifo_empty && !(mem_wr_en && !mem_ready)) begin
                    mem_addr    <= dst_addr_reg;
                    mem_wr_data <= fifo_mem[rd_ptr];
                    mem_wr_en   <= 1'b1;
                    mem_rd_en   <= 1'b0;
                end
            end
        end
    end

endmodule
