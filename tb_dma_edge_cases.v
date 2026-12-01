`timescale 1ns/1ps

//=============================================================================
// Module:      tb_dma_edge_cases
// Dự án:       Thiết kế & Mô phỏng Bộ điều khiển DMA (Verilog - KTMT)
// Phân công:   Thành viên 5 (Edge-case Test, Waveform & Tích hợp)
// Tương thích: Chạy trực tiếp với bộ RTL trên GitHub (dma_controller, dma_fsm,
//              dma_reg, dma_datapath_master / dma_datapath) và Dummy models
//              của TV4 (dummy_ram, dummy_arbiter).
//=============================================================================
module tb_dma_edge_cases;
    localparam CLK_PERIOD = 10; // 100 MHz
    localparam [31:0] GUARD_VAL = 32'hDEAD_BEEF;

    reg         clk         = 1'b0;
    reg         rst_n       = 1'b0;
    reg  [3:0]  cpu_addr    = 4'h0;
    reg         cpu_wr_en   = 1'b0;
    reg         cpu_rd_en   = 1'b0;
    reg  [31:0] cpu_wr_data = 32'h0;
    reg         dreq        = 1'b0;

    wire [31:0] cpu_rd_data;
    wire        intr;
    wire        bus_req;
    wire        bus_grant;
    wire [31:0] mem_addr;
    wire        mem_wr_en;
    wire        mem_rd_en;
    wire [31:0] mem_wr_data;
    wire [31:0] mem_rd_data;
    wire        mem_ready;
    wire        dack;

    integer test_count = 0;
    integer pass_count = 0;
    integer fail_count = 0;

    reg [31:0] rdata;
    reg        ok_wait;
    reg        ok_verify;
    integer    cyc;

    // 1. Khởi tạo DUT (Top-level DMA Controller của nhóm)
    dma_controller u_dma_top (
        .clk         (clk),
        .rst_n       (rst_n),
        .cpu_addr    (cpu_addr),
        .cpu_wr_en   (cpu_wr_en),
        .cpu_rd_en   (cpu_rd_en),
        .cpu_wr_data (cpu_wr_data),
        .cpu_rd_data (cpu_rd_data),
        .intr        (intr),
        .bus_req     (bus_req),
        .bus_grant   (bus_grant),
        .mem_addr    (mem_addr),
        .mem_wr_en   (mem_wr_en),
        .mem_rd_en   (mem_rd_en),
        .mem_wr_data (mem_wr_data),
        .mem_rd_data (mem_rd_data),
        .mem_ready   (mem_ready),
        .dreq        (dreq),
        .dack        (dack)
    );

    // 2. Khởi tạo RAM 4KB với độ trễ cao (READ=4, WRITE=3 chu kỳ chờ) để ép test Stall
    dummy_ram #(
        .ADDR_WIDTH    (32),
        .DATA_WIDTH    (32),
        .MEM_DEPTH     (1024),
        .READ_LATENCY  (4),
        .WRITE_LATENCY (3)
    ) u_dummy_ram (
        .clk         (clk),
        .rst_n       (rst_n),
        .mem_addr    (mem_addr),
        .mem_wr_en   (mem_wr_en),
        .mem_rd_en   (mem_rd_en),
        .mem_wr_data (mem_wr_data),
        .mem_rd_data (mem_rd_data),
        .mem_ready   (mem_ready)
    );

    // 3. Khởi tạo Bus Arbiter có độ trễ cấp quyền (GRANT_DELAY = 3 chu kỳ)
    dummy_arbiter #(
        .GRANT_DELAY (3)
    ) u_dummy_arbiter (
        .clk       (clk),
        .rst_n     (rst_n),
        .bus_req   (bus_req),
        .bus_grant (bus_grant)
    );

    always #(CLK_PERIOD / 2) clk = ~clk;

    // --- Các Task giao tiếp CPU chuẩn đồng bộ với tb_dma_top.v của TV4 ---
    task cpu_write(input [3:0] addr, input [31:0] data);
        begin
            @(posedge clk);
            cpu_addr    <= addr;
            cpu_wr_data <= data;
            cpu_wr_en   <= 1'b1;
            cpu_rd_en   <= 1'b0;
            @(posedge clk);
            cpu_wr_en   <= 1'b0;
        end
    endtask

    task cpu_read(input [3:0] addr, output [31:0] data);
        begin
            @(posedge clk);
            cpu_addr  <= addr;
            cpu_rd_en <= 1'b1;
            cpu_wr_en <= 1'b0;
            @(posedge clk);
            #1;
            data      = cpu_rd_data;
            cpu_rd_en <= 1'b0;
        end
    endtask

    task wait_intr(input integer max_cyc, output reg ok);
        integer i;
        begin
            ok = 1'b0;
            for (i = 0; i < max_cyc; i = i + 1) begin
                @(posedge clk);
                if (intr === 1'b1) begin
                    ok = 1'b1;
                    i  = max_cyc;
                end
            end
        end
    endtask

    task poll_done_masked(input integer max_cyc, output reg ok);
        integer i;
        reg [31:0] st;
        begin
            ok = 1'b0;
            for (i = 0; i < max_cyc; i = i + 1) begin
                cpu_read(4'hC, st);
                // bit[3] = intr_pending, bit[2] = busy
                if (st[3] === 1'b1 && st[2] === 1'b0) begin
                    ok = 1'b1;
                    i  = max_cyc;
                end
            end
        end
    endtask

    task report_result(input cond, input [64*8:1] tc_name);
        begin
            test_count = test_count + 1;
            if (cond) begin
                $display("[PASS] EDGE %0d: %0s", test_count, tc_name);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] EDGE %0d: %0s", test_count, tc_name);
                fail_count = fail_count + 1;
            end
        end
    endtask

    // --- Kịch bản kiểm thử 7 Corner Cases nâng cao (TV5) ---
    initial begin
        $dumpfile("dma_edge_cases_wave.vcd");
        $dumpvars(0, tb_dma_edge_cases);

        // Khởi tạo Reset hệ thống
        rst_n = 1'b0;
        #(CLK_PERIOD * 3);
        rst_n = 1'b1;
        #(CLK_PERIOD * 2);

        // =====================================================================
        // EDGE 1: Độ dài truyền bằng 0 (LEN = 0)
        // Kỳ vọng: Không ghi đè RAM đích, tự xóa dma_en về 0 và bật ngắt intr
        // =====================================================================
        u_dummy_ram.mem_array[32'h0080 >> 2] = GUARD_VAL;
        cpu_write(4'h0, 32'h0000_0010);
        cpu_write(4'h4, 32'h0000_0080);
        cpu_write(4'h8, 32'd0);         // LEN = 0 word
        cpu_write(4'hC, 32'h0000_0003); // dma_en=1, irq_en=1
        @(posedge clk); dreq <= 1'b1;

        wait_intr(100, ok_wait);
        @(posedge clk); dreq <= 1'b0;
        cpu_read(4'hC, rdata);

        report_result(
            ok_wait &&
            (u_dummy_ram.mem_array[32'h0080 >> 2] === GUARD_VAL) &&
            (rdata[0] === 1'b0) && (rdata[2] === 1'b0),
            "LEN = 0 khong ghi rac RAM, tu xoa dma_en va bao intr"
        );
        cpu_write(4'hC, 32'h0000_0008); // W1C xóa cờ ngắt

        // =====================================================================
        // EDGE 2: Burst 16 Words (> FIFO 8 từ) + Trễ RAM/Arbiter cao + Guard biên
        // Kỳ vọng: Con trỏ FIFO quay vòng an toàn, đúng 16 từ, không lẹm biên
        // =====================================================================
        u_dummy_ram.load_pattern(32'h0100, 16, 32'hA5A5_0000);
        u_dummy_ram.mem_array[(32'h0200 - 4)  >> 2] = GUARD_VAL; // Guard trước DST
        u_dummy_ram.mem_array[(32'h0200 + 64) >> 2] = GUARD_VAL; // Guard sau DST

        cpu_write(4'h0, 32'h0000_0100);
        cpu_write(4'h4, 32'h0000_0200);
        cpu_write(4'h8, 32'd16);        // 16 words = gấp đôi FIFO_DEPTH(8)
        cpu_write(4'hC, 32'h0000_0003);
        @(posedge clk); dreq <= 1'b1;

        wait_intr(600, ok_wait);
        @(posedge clk); dreq <= 1'b0;
        u_dummy_ram.verify_transfer(32'h0100, 32'h0200, 16, ok_verify);

        report_result(
            ok_wait && ok_verify &&
            (u_dummy_ram.mem_array[(32'h0200 - 4)  >> 2] === GUARD_VAL) &&
            (u_dummy_ram.mem_array[(32'h0200 + 64) >> 2] === GUARD_VAL),
            "Burst 16 words vuot FIFO 8 tu, chiu tre RAM=4/3 & bao toan bien"
        );
        cpu_write(4'hC, 32'h0000_0008);

        // =====================================================================
        // EDGE 3: CPU cố tình ghi đè SRC / DST / LEN khi DMA đang bận (busy = 1)
        // Kỳ vọng: Khóa bảo vệ chặn ghi đè; phiên truyền gốc hoàn tất nguyên vẹn
        // =====================================================================
        u_dummy_ram.load_pattern(32'h0180, 10, 32'h1234_5000);
        u_dummy_ram.mem_array[32'h0380 >> 2] = GUARD_VAL; // Đích giả mạo

        cpu_write(4'h0, 32'h0000_0180);
        cpu_write(4'h4, 32'h0000_0280);
        cpu_write(4'h8, 32'd10);
        cpu_write(4'hC, 32'h0000_0003);
        @(posedge clk); dreq <= 1'b1;

        // Chờ tới khi DMA thực sự chiếm bus (busy chắc chắn đang bằng 1)
        ok_wait = 1'b0;
        for (cyc = 0; cyc < 50; cyc = cyc + 1) begin
            @(posedge clk);
            if (bus_grant === 1'b1) begin ok_wait = 1'b1; cyc = 50; end
        end

        // Cố tình ghi đè cấu hình mới giữa lúc đang truyền
        cpu_write(4'h0, 32'h0000_0300);
        cpu_write(4'h4, 32'h0000_0380);
        cpu_write(4'h8, 32'd1);

        wait_intr(500, ok_wait);
        @(posedge clk); dreq <= 1'b0;
        u_dummy_ram.verify_transfer(32'h0180, 32'h0280, 10, ok_verify);
        cpu_read(4'h0, rdata);

        report_result(
            ok_wait && ok_verify &&
            (rdata === 32'h0000_0180) &&
            (u_dummy_ram.mem_array[32'h0380 >> 2] === GUARD_VAL),
            "Chan ghi de thanh ghi SRC/DST/LEN khi busy = 1"
        );
        cpu_write(4'hC, 32'h0000_0008);

        // =====================================================================
        // EDGE 4: Ngoại vi kẹt dreq = 1 liên tục sau khi truyền xong (DONE)
        // Kỳ vọng: dma_en đã tự xóa về 0 nên FSM không tự động kích hoạt lại
        // =====================================================================
        u_dummy_ram.load_pattern(32'h0020, 2, 32'hCAFE_1111);
        cpu_write(4'h0, 32'h0000_0020);
        cpu_write(4'h4, 32'h0000_00A0);
        cpu_write(4'h8, 32'd2);
        cpu_write(4'hC, 32'h0000_0003);
        @(posedge clk); dreq <= 1'b1; // Giữ nguyên dreq = 1 không hạ!

        wait_intr(200, ok_wait);
        cpu_write(4'hC, 32'h0000_0008); // Xóa ngắt trong lúc dreq vẫn = 1

        // Đổi dữ liệu nguồn và chờ 20 chu kỳ xem DMA có chạy trộm lại không
        u_dummy_ram.mem_array[32'h0020 >> 2] = 32'hFFFF_FFFF;
        ok_verify = 1'b1;
        for (cyc = 0; cyc < 20; cyc = cyc + 1) begin
            @(posedge clk);
            if (bus_req === 1'b1 || intr === 1'b1) ok_verify = 1'b0;
        end
        @(posedge clk); dreq <= 1'b0;

        report_result(
            ok_wait && ok_verify &&
            (u_dummy_ram.mem_array[32'h00A0 >> 2] === 32'hCAFE_1111),
            "Chong re-trigger khi dreq giu muc cao sau DONE"
        );

        // =====================================================================
        // EDGE 5: Che mặt nạ ngắt (irq_en = 0) & Polling cờ intr_pending + W1C
        // Kỳ vọng: Chân intr giữ 0, nhưng bit[3] vẫn lên 1 và xóa được bằng W1C
        // =====================================================================
        u_dummy_ram.load_pattern(32'h0040, 4, 32'h7777_0000);
        cpu_write(4'h0, 32'h0000_0040);
        cpu_write(4'h4, 32'h0000_00C0);
        cpu_write(4'h8, 32'd4);
        cpu_write(4'hC, 32'h0000_0001); // dma_en=1, irq_en=0 (che ngắt!)
        @(posedge clk); dreq <= 1'b1;

        poll_done_masked(300, ok_wait);
        @(posedge clk); dreq <= 1'b0;
        u_dummy_ram.verify_transfer(32'h0040, 32'h00C0, 4, ok_verify);

        // Kiểm tra chân intr phải bằng 0 trước khi xóa, và bit[3] về 0 sau W1C
        ok_verify = ok_verify && (intr === 1'b0);
        cpu_write(4'hC, 32'h0000_0008);
        cpu_read(4'hC, rdata);

        report_result(
            ok_wait && ok_verify && (rdata[3] === 1'b0),
            "Che ngat irq_en=0 (intr=0), polling intr_pending=1 & xoa W1C"
        );

        // =====================================================================
        // EDGE 6: Hủy khẩn cấp giữa phiên truyền bằng Async Reset (rst_n = 0)
        // Kỳ vọng: Nhả bus lập tức, phần đuôi vùng đích chưa truyền được bảo toàn
        // =====================================================================
        u_dummy_ram.load_pattern(32'h0100, 16, 32'h9999_0000);
        for (cyc = 0; cyc < 16; cyc = cyc + 1)
            u_dummy_ram.mem_array[(32'h0300 >> 2) + cyc] = GUARD_VAL;

        cpu_write(4'h0, 32'h0000_0100);
        cpu_write(4'h4, 32'h0000_0300);
        cpu_write(4'h8, 32'd16);
        cpu_write(4'hC, 32'h0000_0003);
        @(posedge clk); dreq <= 1'b1;

        // Chờ DMA bắt đầu đọc/ghi trên RAM rồi cắt ngang bằng rst_n = 0
        ok_wait = 1'b0;
        for (cyc = 0; cyc < 100; cyc = cyc + 1) begin
            @(posedge clk);
            if (mem_wr_en === 1'b1) begin ok_wait = 1'b1; cyc = 100; end
        end

        #2;
        rst_n = 1'b0; // Cắt ngang bất đồng bộ giữa chu kỳ ghi RAM!
        dreq  = 1'b0;
        #2;
        ok_verify = (bus_req === 1'b0) && (mem_wr_en === 1'b0) &&
                    (mem_rd_en === 1'b0) && (dack === 1'b0) && (intr === 1'b0);

        #(CLK_PERIOD * 2);
        rst_n = 1'b1;
        #(CLK_PERIOD * 2);

        report_result(
            ok_wait && ok_verify &&
            (u_dummy_ram.mem_array[(32'h0300 >> 2) + 15] === GUARD_VAL),
            "Async Reset giua phien truyen nha bus tuc thi & dung ghi RAM"
        );

        // =====================================================================
        // EDGE 7: Phục hồi truyền chuẩn ngay sau sự cố Reset giữa chừng
        // Kỳ vọng: Bộ đếm, FIFO và FSM sạch trạng thái cũ, truyền đúng 6 từ mới
        // =====================================================================
        u_dummy_ram.load_pattern(32'h0060, 6, 32'hBEEF_2026);
        cpu_write(4'h0, 32'h0000_0060);
        cpu_write(4'h4, 32'h0000_00E0);
        cpu_write(4'h8, 32'd6);
        cpu_write(4'hC, 32'h0000_0003);
        @(posedge clk); dreq <= 1'b1;

        wait_intr(350, ok_wait);
        @(posedge clk); dreq <= 1'b0;
        u_dummy_ram.verify_transfer(32'h0060, 32'h00E0, 6, ok_verify);
        cpu_write(4'hC, 32'h0000_0008);

        report_result(
            ok_wait && ok_verify,
            "Phuc hoi truyen 6 words thanh cong ngay sau khi Reset dot ngot"
        );

        // --- Tổng kết ---
        $display("\n=======================================================");
        $display(" KET QUA EDGE CASES (TV5): %0d/%0d PASS (FAIL: %0d)",
                 pass_count, test_count, fail_count);
        $display("=======================================================\n");

        #(CLK_PERIOD * 5);
        $finish;
    end

    // Global Watchdog chống treo mô phỏng vô hạn
    initial begin
        #(CLK_PERIOD * 10000);
        $display("[FATAL] TIMEOUT WATCHDOG: Testbench bi treo!");
        $finish;
    end

endmodule
