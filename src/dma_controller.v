`timescale 1ns/1ps

// Top-level DMA Controller kết nối dma_fsm (TV1), dma_reg (TV2 - feat/tv2-dma-reg)
// và dma_datapath_master (TV3 - Duc-3).
module dma_controller (
    // Tín hiệu Hệ thống
    input  wire        clk,         // Xung nhịp hệ thống
    input  wire        rst_n,       // Reset tích cực mức thấp (Active low)

    // Giao tiếp với CPU (Slave Interface - dma_reg)
    input  wire [3:0]  cpu_addr,    // Địa chỉ thanh ghi DMA cần cấu hình
    input  wire        cpu_wr_en,   // CPU ra lệnh ghi
    input  wire        cpu_rd_en,   // CPU ra lệnh đọc
    input  wire [31:0] cpu_wr_data, // Dữ liệu CPU ghi vào cấu hình DMA
    output wire [31:0] cpu_rd_data, // Dữ liệu DMA trả về cho CPU
    output wire        intr,        // Ngắt báo hoàn thành (intr_pending & irq_en ở dma_reg)

    // Giao tiếp với Bộ nhớ/RAM (Master Interface - dma_datapath_master)
    output wire        bus_req,     // Xin quyền điều khiển Bus từ CPU
    input  wire        bus_grant,   // CPU đồng ý nhường Bus
    output wire [31:0] mem_addr,    // Địa chỉ RAM muốn đọc/ghi
    output wire        mem_wr_en,   // Lệnh ghi RAM
    output wire        mem_rd_en,   // Lệnh đọc RAM
    output wire [31:0] mem_wr_data, // Dữ liệu ghi vào RAM
    input  wire [31:0] mem_rd_data, // Dữ liệu đọc từ RAM
    input  wire        mem_ready,   // Trạng thái RAM sẵn sàng

    // Giao tiếp với Ngoại vi (dma_fsm giám sát)
    input  wire        dreq,        // Yêu cầu truyền DMA từ ngoại vi
    output wire        dack         // Xác nhận hoàn tất phục vụ (ở trạng thái DONE)
);

    wire        w_dma_en;         // dma_reg -> dma_fsm: cho phép DMA hoạt động
    wire        w_dma_done;       // dma_fsm -> dma_reg: xung báo trạng thái DONE
    wire        w_dma_busy;       // dma_fsm -> dma_reg: báo trạng thái bận
    wire        w_start_transfer; // dma_fsm -> datapath: kích hoạt truyền
    wire        w_transfer_done;  // datapath -> dma_fsm: báo truyền hết word

    wire [31:0] w_src_addr;       // dma_reg -> datapath: địa chỉ nguồn
    wire [31:0] w_dst_addr;       // dma_reg -> datapath: địa chỉ đích
    wire [31:0] w_transfer_len;   // dma_reg -> datapath: số word cần truyền
    wire [3:0]  w_ctrl_mode;      // dma_reg -> datapath: [0]=giữ src, [1]=giữ dst

    // Mạch phối ghép giữa dma_fsm/dma_reg và dma_datapath_master (TV3):
    // - Phát cfg_start_pulse 1 chu kỳ ngay khi vào REQ_BUS để nạp SRC/DST/LEN trước TRANSFER.
    // - Luân phiên pha đọc/ghi và chỉ kích dp_do_read/dp_do_write khi bus RAM rảnh
    //   (!mem_rd_en && !mem_wr_en) để tránh phát lặp lệnh tại chu kỳ mem_ready=1.
    reg         r_dma_busy_d;
    reg         r_dp_loaded;
    reg         r_dp_wr_phase;

    wire        w_cfg_start_pulse = w_dma_busy && !r_dma_busy_d;
    wire        w_dp_xfer_done;
    wire        w_dp_fifo_empty;
    wire        w_dp_fifo_full;
    wire        w_dp_bus_req_unused;
    wire        w_dp_bus_ready_unused;
    wire        w_dp_read_done;
    wire        w_dp_write_done;
    wire        w_dp_burst_reach_unused;
    wire [31:0] w_dp_rem_xfer_cnt_unused;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r_dma_busy_d  <= 1'b0;
            r_dp_loaded   <= 1'b0;
            r_dp_wr_phase <= 1'b0;
        end else begin
            r_dma_busy_d <= w_dma_busy;

            if (w_dma_done || !w_dma_busy) begin
                r_dp_loaded   <= 1'b0;
                r_dp_wr_phase <= 1'b0;
            end else begin
                if (w_cfg_start_pulse)
                    r_dp_loaded <= 1'b1;

                if (w_dp_read_done)
                    r_dp_wr_phase <= 1'b1;
                else if (w_dp_write_done)
                    r_dp_wr_phase <= 1'b0;
            end
        end
    end

    wire w_dp_do_read  = w_start_transfer && r_dp_loaded && !r_dp_wr_phase && !mem_rd_en && !mem_wr_en;
    wire w_dp_do_write = w_start_transfer && r_dp_loaded &&  r_dp_wr_phase && !mem_rd_en && !mem_wr_en;

    // Chỉ báo transfer_done sau khi datapath đã nạp xong cấu hình và đang ở TRANSFER
    assign w_transfer_done = w_start_transfer && r_dp_loaded && w_dp_xfer_done;

    dma_fsm u_dma_fsm (
        .clk            (clk),
        .rst_n          (rst_n),
        .dma_en         (w_dma_en),
        .dma_done       (w_dma_done),
        .dma_busy       (w_dma_busy),
        .dreq           (dreq),
        .bus_grant      (bus_grant),
        .bus_req        (bus_req),
        .dack           (dack),
        .transfer_done  (w_transfer_done),
        .start_transfer (w_start_transfer)
    );

    // Khối Thanh ghi cấu hình (TV2 - nhánh feat/tv2-dma-reg)
    dma_reg u_dma_reg (
        .clk              (clk),
        .rst_n            (rst_n),
        .cpu_addr         (cpu_addr),
        .cpu_wr_en        (cpu_wr_en),
        .cpu_rd_en        (cpu_rd_en),
        .cpu_wr_data      (cpu_wr_data),
        .cpu_rd_data      (cpu_rd_data),
        .intr             (intr),
        .TV2_dma_en       (w_dma_en),
        .TV2_dma_done     (w_dma_done),
        .TV2_dma_busy     (w_dma_busy),
        .TV2_src_addr     (w_src_addr),
        .TV2_dst_addr     (w_dst_addr),
        .TV2_transfer_len (w_transfer_len),
        .TV2_ctrl_mode    (w_ctrl_mode)
    );

    // Khối Datapath Master có FIFO (TV3 - nhánh Duc-3); bus_req top-level do dma_fsm điều khiển
    dma_datapath_master u_dma_datapath (
        .clk             (clk),
        .rst_n           (rst_n),
        .cfg_start_pulse (w_cfg_start_pulse),
        .cfg_abort       (1'b0),
        .cfg_src_addr    (w_src_addr),
        .cfg_dst_addr    (w_dst_addr),
        .cfg_xfer_cnt    (w_transfer_len),
        .cfg_src_inc     (~w_ctrl_mode[0]),
        .cfg_dst_inc     (~w_ctrl_mode[1]),
        .cfg_burst_len   (8'd0),
        .rem_xfer_cnt    (w_dp_rem_xfer_cnt_unused),
        .xfer_done       (w_dp_xfer_done),
        .fifo_empty      (w_dp_fifo_empty),
        .fifo_full       (w_dp_fifo_full),
        .dp_req_bus      (bus_req),
        .dp_do_read      (w_dp_do_read),
        .dp_do_write     (w_dp_do_write),
        .dp_release_bus  (w_dma_done),
        .dp_bus_ready    (w_dp_bus_ready_unused),
        .dp_read_done    (w_dp_read_done),
        .dp_write_done   (w_dp_write_done),
        .dp_burst_reach  (w_dp_burst_reach_unused),
        .bus_req         (w_dp_bus_req_unused),
        .bus_grant       (bus_grant),
        .mem_addr        (mem_addr),
        .mem_wr_en       (mem_wr_en),
        .mem_rd_en       (mem_rd_en),
        .mem_wr_data     (mem_wr_data),
        .mem_rd_data     (mem_rd_data),
        .mem_ready       (mem_ready)
    );

endmodule
