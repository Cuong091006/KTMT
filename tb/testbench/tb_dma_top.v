`timescale 1ns/1ps

//=============================================================================
// Module:      tb_dma_top
// Dự án:       Thiết kế & Mô phỏng DMA Controller (Verilog)
// Vai trò:     Thành viên 4 (Kiểm thử - Testbench & Verification)
// Đối tượng:   Môi trường kiểm thử tích hợp toàn diện mức Hệ Thống (System-level TB)
// Mô tả:       Kết nối đồng bộ:
//              - dma_controller (Top-level RTL)
//              - dummy_ram      (Mô hình RAM giả lập)
//              - dummy_arbiter  (Mô hình Arbiter cấp bus)
//              - Kịch bản CPU   (Giả lập CPU ghi thanh ghi và lắng nghe ngắt)
//              - Kịch bản ngoại vi (Giả lập dreq và dack)
// Ghi chú:     Bản 30/11/2026 — kỳ vọng kiểm thử được viết lại cho khớp RTL
//              bàn giao: dma_reg của TV2 (15 cổng, `intr = intr_pending & irq_en`,
//              chặn ghi khi busy=1, intr_pending bật ở mọi lần `dma_done`) và
//              dma_datapath tham chiếu 14 cổng của TV4.
//=============================================================================

module tb_dma_top;

    localparam CLK_PERIOD = 10; // 100MHz

    //-------------------------------------------------------------------------
    // 1. Tín hiệu Hệ Thống
    //-------------------------------------------------------------------------
    reg         clk;
    reg         rst_n;

    // CPU Slave Bus
    reg  [3:0]  cpu_addr;
    reg         cpu_wr_en;
    reg         cpu_rd_en;
    reg  [31:0] cpu_wr_data;
    wire [31:0] cpu_rd_data;
    wire        intr;

    // RAM Master Bus
    wire        bus_req;
    wire        bus_grant;
    wire [31:0] mem_addr;
    wire        mem_wr_en;
    wire        mem_rd_en;
    wire [31:0] mem_wr_data;

    // Hai mo hinh RAM: nhanh (latency 1) va cham (latency 3) de test handshake
    wire [31:0] ram_rd_data_fast;
    wire        ram_ready_fast;
    wire [31:0] ram_rd_data_slow;
    wire        ram_ready_slow;
    reg         use_slow_ram;   // 1 = chon RAM cham (READ_LATENCY = 3)

    wire [31:0] mem_rd_data = use_slow_ram ? ram_rd_data_slow : ram_rd_data_fast;
    wire        mem_ready   = use_slow_ram ? ram_ready_slow   : ram_ready_fast;

    // Ngoại vi DMA
    reg         dreq;
    wire        dack;

    // Biến quản lý kiểm thử
    integer     test_count;
    integer     pass_count;
    integer     fail_count;
    integer     poll_i;
    reg         verify_ok;
    reg         status_ok;

    //-------------------------------------------------------------------------
    // 2. Khởi tạo DUT Top-level (dma_controller)
    //-------------------------------------------------------------------------
    dma_controller u_dma_top (
        .clk         (clk),
        .rst_n       (rst_n),
        // CPU Slave Interface
        .cpu_addr    (cpu_addr),
        .cpu_wr_en   (cpu_wr_en),
        .cpu_rd_en   (cpu_rd_en),
        .cpu_wr_data (cpu_wr_data),
        .cpu_rd_data (cpu_rd_data),
        .intr        (intr),
        // Memory Master Interface
        .bus_req     (bus_req),
        .bus_grant   (bus_grant),
        .mem_addr    (mem_addr),
        .mem_wr_en   (mem_wr_en),
        .mem_rd_en   (mem_rd_en),
        .mem_wr_data (mem_wr_data),
        .mem_rd_data (mem_rd_data),
        .mem_ready   (mem_ready),
        // Peripheral Handshake
        .dreq        (dreq),
        .dack        (dack)
    );

    //-------------------------------------------------------------------------
    // 3. Khởi tạo Mô hình RAM Giả lập (dummy_ram)
    //-------------------------------------------------------------------------
    dummy_ram #(
        .ADDR_WIDTH    (32),
        .DATA_WIDTH    (32),
        .MEM_DEPTH     (1024),
        .READ_LATENCY  (1),
        .WRITE_LATENCY (1)
    ) u_dummy_ram (
        .clk         (clk),
        .rst_n       (rst_n),
        .mem_addr    (mem_addr),
        .mem_wr_en   (mem_wr_en),
        .mem_rd_en   (mem_rd_en),
        .mem_wr_data (mem_wr_data),
        .mem_rd_data (ram_rd_data_fast),
        .mem_ready   (ram_ready_fast)
    );

    //-------------------------------------------------------------------------
    // 3b. Mô hình RAM Chậm (READ_LATENCY = 3) để kiểm thử handshake mem_ready
    //-------------------------------------------------------------------------
    dummy_ram #(
        .ADDR_WIDTH    (32),
        .DATA_WIDTH    (32),
        .MEM_DEPTH     (1024),
        .READ_LATENCY  (3),
        .WRITE_LATENCY (2)
    ) u_dummy_ram_slow (
        .clk         (clk),
        .rst_n       (rst_n),
        .mem_addr    (mem_addr),
        .mem_wr_en   (mem_wr_en),
        .mem_rd_en   (mem_rd_en),
        .mem_wr_data (mem_wr_data),
        .mem_rd_data (ram_rd_data_slow),
        .mem_ready   (ram_ready_slow)
    );

    //-------------------------------------------------------------------------
    // 4. Khởi tạo Mô hình Arbiter Giả lập (dummy_arbiter)
    //-------------------------------------------------------------------------
    dummy_arbiter #(
        .GRANT_DELAY (1) // Cấp bus sau 1 chu kỳ
    ) u_dummy_arbiter (
        .clk       (clk),
        .rst_n     (rst_n),
        .bus_req   (bus_req),
        .bus_grant (bus_grant)
    );

    //-------------------------------------------------------------------------
    // 4b. Bus Monitor — ghi lại ĐÚNG địa chỉ mà RAM thực sự phục vụ
    //     Lý do: dummy_ram đánh địa chỉ theo word (bỏ 2 bit thấp), nên
    //     "DUT phát 0x102 lên bus" và "DUT tự làm tròn về 0x100" cho ra CÙNG
    //     một kết quả trong mảng nhớ. Chỉ khi bắt được mem_addr tại chu kỳ
    //     mem_ready=1 mới chứng minh được hành vi thật của RTL.
    //-------------------------------------------------------------------------
    localparam [31:0] GUARD_SENT = 32'h600D_5EED; // mẫu lính canh (không trùng mẫu dữ liệu nào)

    reg [31:0] mon_rd_addr [0:31];
    reg [31:0] mon_wr_addr [0:31];
    integer    mon_rd_n;
    integer    mon_wr_n;
    reg        mon_ok;
    reg        guard_ok;
    reg [31:0] peek_val;

    always @(posedge clk) begin
        if (rst_n) begin
            if (mem_ready && mem_rd_en) begin
                if (mon_rd_n < 32) mon_rd_addr[mon_rd_n] = mem_addr;
                mon_rd_n = mon_rd_n + 1;
            end
            if (mem_ready && mem_wr_en) begin
                if (mon_wr_n < 32) mon_wr_addr[mon_wr_n] = mem_addr;
                mon_wr_n = mon_wr_n + 1;
            end
        end
    end

    task mon_start;
        begin
            @(negedge clk); // tránh tranh chấp với khối monitor ở cùng cạnh lên
            mon_rd_n = 0;
            mon_wr_n = 0;
            mon_ok   = 1'b1;
        end
    endtask

    task mon_check_rd;
        input integer idx;
        input [31:0]  exp;
        begin
            if (mon_rd_addr[idx] !== exp) begin
                $display("   [SAI] Lan doc #%0d tren bus = 0x%08h (mong doi 0x%08h)",
                         idx, mon_rd_addr[idx], exp);
                mon_ok = 1'b0;
            end
        end
    endtask

    task mon_check_wr;
        input integer idx;
        input [31:0]  exp;
        begin
            if (mon_wr_addr[idx] !== exp) begin
                $display("   [SAI] Lan ghi #%0d tren bus = 0x%08h (mong doi 0x%08h)",
                         idx, mon_wr_addr[idx], exp);
                mon_ok = 1'b0;
            end
        end
    endtask

    task mon_check_count;
        input integer exp_rd;
        input integer exp_wr;
        begin
            if (mon_rd_n !== exp_rd) begin
                $display("   [SAI] So lan doc tren bus = %0d (mong doi %0d)", mon_rd_n, exp_rd);
                mon_ok = 1'b0;
            end
            if (mon_wr_n !== exp_wr) begin
                $display("   [SAI] So lan ghi tren bus = %0d (mong doi %0d)", mon_wr_n, exp_wr);
                mon_ok = 1'b0;
            end
        end
    endtask

    //-------------------------------------------------------------------------
    // 4c. Lính canh (Guard band): 2 word TRƯỚC và 2 word SAU vùng đích
    //     Địa chỉ lệch bị cắt 2 bit thấp => một lỗi "ghi lan sang word bên"
    //     sẽ không lộ ra nếu chỉ so vùng đích. Lính canh bắt đúng lỗi đó.
    //-------------------------------------------------------------------------
    task guard_set;
        input [31:0]  dst_base;
        input integer words;
        integer k;
        begin
            for (k = 1; k <= 2; k = k + 1) begin
                u_dummy_ram.poke_word(dst_base - k * 4, GUARD_SENT);
                u_dummy_ram.poke_word(dst_base + words * 4 - 4 + k * 4, GUARD_SENT);
            end
        end
    endtask

    task guard_check;
        input [31:0]  dst_base;
        input integer words;
        integer k;
        reg [31:0] a;
        begin
            guard_ok = 1'b1;
            for (k = 1; k <= 2; k = k + 1) begin
                a = dst_base - k * 4;
                u_dummy_ram.peek_word(a, peek_val);
                if (peek_val !== GUARD_SENT) begin
                    $display("   [GHI LAN] RAM[0x%08h] TRUOC vung dich bi ghi de = 0x%08h", a, peek_val);
                    guard_ok = 1'b0;
                end
                a = dst_base + words * 4 - 4 + k * 4;
                u_dummy_ram.peek_word(a, peek_val);
                if (peek_val !== GUARD_SENT) begin
                    $display("   [GHI LAN] RAM[0x%08h] SAU vung dich bi ghi de = 0x%08h", a, peek_val);
                    guard_ok = 1'b0;
                end
            end
        end
    endtask

    //-------------------------------------------------------------------------
    // 5. Tạo Xung Nhịp Clock
    //-------------------------------------------------------------------------
    initial clk = 0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    //-------------------------------------------------------------------------
    // 6. Các Task Điều Khiển CPU (CPU Driver Tasks)
    //-------------------------------------------------------------------------
    task cpu_write;
        input [3:0]  addr;
        input [31:0] data;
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

    task cpu_read;
        input  [3:0]  addr;
        output [31:0] data;
        begin
            @(posedge clk);
            cpu_addr    <= addr;
            cpu_rd_en   <= 1'b1;
            cpu_wr_en   <= 1'b0;
            @(posedge clk);
            #1;
            data        = cpu_rd_data;
            cpu_rd_en   <= 1'b0;
        end
    endtask

    task wait_for_interrupt;
        input integer max_cycles;
        output reg    ok;
        integer i;
        begin
            ok = 1'b0;
            for (i = 0; i < max_cycles; i = i + 1) begin
                @(posedge clk);
                if (intr) begin
                    ok = 1'b1;
                    $display("[TESTBENCH] Nhan duoc tin hieu ngat INTR sau %0d chu ky!", i);
                    disable wait_for_interrupt;
                end
            end
            $display("[TESTBENCH] LOI TIMEOUT: Khong nhan duoc INTR sau %0d chu ky!", max_cycles);
        end
    endtask

    //-------------------------------------------------------------------------
    // 7. Quy Trình Kiểm Thử Hệ Thống (System Verification Sequence)
    //-------------------------------------------------------------------------
    reg [31:0] rdata_tmp;
    reg        intr_ok;

    initial begin
        $dumpfile("dma_top_wave.vcd");
        $dumpvars(0, tb_dma_top);

        test_count = 0;
        pass_count = 0;
        fail_count = 0;

        rst_n       = 1'b0;
        cpu_addr    = 4'h0;
        cpu_wr_en   = 1'b0;
        cpu_rd_en   = 1'b0;
        cpu_wr_data = 32'h0;
        dreq        = 1'b0;
        use_slow_ram = 1'b0;

        $display("\n===============================================================================");
        $display("   TESTBENCH HE THONG: DMA CONTROLLER INTEGRATION VERIFICATION");
        $display("   Thanh vien: 4 (Verification Lead)");
        $display("===============================================================================\n");

        // 1. Reset hệ thống
        #(CLK_PERIOD * 3);
        rst_n = 1'b1;
        #(CLK_PERIOD * 2);

        //---------------------------------------------------------------------
        // TEST 1: Kiem tra Doc / Ghi thanh ghi cau hinh CPU
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: Kiem tra tap thanh ghi cau hinh (Register R/W) ---", test_count);
        cpu_write(4'h0, 32'h1000_0000); // Ghi SRC
        cpu_write(4'h4, 32'h2000_0000); // Ghi DST
        cpu_write(4'h8, 32'h0000_0004); // Ghi LEN = 4

        cpu_read(4'h0, rdata_tmp);
        if (rdata_tmp === 32'h1000_0000) begin
            $display("[PASS] Doc thanh ghi SRC khop: 0x%08h", rdata_tmp);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] Doc thanh ghi SRC sai! Mong doi: 0x10000000, Thuc te: 0x%08h", rdata_tmp);
            fail_count = fail_count + 1;
        end

        //---------------------------------------------------------------------
        // TEST 2: Truyen DMA don gian (Single Transfer - 1 Word 32-bit)
        // Nguon: 0x0000_0010 (Word 4) -> Dich: 0x0000_0080 (Word 32)
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: Truyen DMA 1 Word (Single Word Transfer) ---", test_count);

        // Nạp dữ liệu mẫu vào RAM nguồn
        u_dummy_ram.load_pattern(32'h0000_0010, 1, 32'hCAFE_0001);

        // CPU cấu hình DMA
        cpu_write(4'h0, 32'h0000_0010); // SRC = 0x10
        cpu_write(4'h4, 32'h0000_0080); // DST = 0x80
        cpu_write(4'h8, 32'h0000_0001); // LEN = 1 Word
        cpu_write(4'hC, 32'h0000_0003); // Enable DMA (bit 0=1) & Enable IRQ (bit 1=1)

        // Ngoại vi kích hoạt dreq
        @(posedge clk);
        dreq <= 1'b1;

        // Đợi ngắt từ DMA
        wait_for_interrupt(200, intr_ok);

        // Ngoại vi nhận dack thì hạ dreq
        if (dack) @(posedge clk) dreq <= 1'b0;

        // So sánh kiểm tra kết quả trong RAM
        u_dummy_ram.verify_transfer(32'h0000_0010, 32'h0000_0080, 1, verify_ok);

        if (intr_ok && verify_ok) begin
            $display("[PASS] TEST %0d THANH CONG: Truyen 1 word chinh xac & nhan ngat intr!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI!", test_count);
            fail_count = fail_count + 1;
        end

        // CPU xóa cờ ngắt bằng cách ghi bit 3 vào Control reg (W1C)
        cpu_write(4'hC, 32'h0000_0008);
        #20;

        //---------------------------------------------------------------------
        // TEST 3: Truyen Burst DMA (Burst Transfer - 8 Words)
        // Nguon: 0x0000_0100 -> Dich: 0x0000_0200
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: Truyen Burst DMA 8 Words (Block Transfer) ---", test_count);

        // Nạp 8 từ dữ liệu mẫu liên tiếp
        u_dummy_ram.load_pattern(32'h0000_0100, 8, 32'h55AA_0000);

        // CPU cấu hình DMA
        cpu_write(4'h0, 32'h0000_0100); // SRC
        cpu_write(4'h4, 32'h0000_0200); // DST
        cpu_write(4'h8, 32'h0000_0008); // LEN = 8 Words
        cpu_write(4'hC, 32'h0000_0003); // Enable DMA & IRQ

        // Kích hoạt dreq
        @(posedge clk);
        dreq <= 1'b1;

        // Chờ ngắt
        wait_for_interrupt(500, intr_ok);

        if (dack) @(posedge clk) dreq <= 1'b0;

        // Hiển thị nội dung bộ nhớ vùng đích để kiểm tra trực quan
        u_dummy_ram.dump_memory(32'h0000_0200, 8, "Vung Dich Sau Khi Truyen Burst");

        // So sánh tự động
        u_dummy_ram.verify_transfer(32'h0000_0100, 32'h0000_0200, 8, verify_ok);

        if (intr_ok && verify_ok) begin
            $display("[PASS] TEST %0d THANH CONG: Truyen burst 8 words toan ven!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI!", test_count);
            fail_count = fail_count + 1;
        end

        // Xóa cờ ngắt
        cpu_write(4'hC, 32'h0000_0008);

        //---------------------------------------------------------------------
        // TEST 4 (EDGE CASE): Transfer Length = 0 -> KHONG duoc truyen du lieu
        // Kỳ vọng theo đặc tả TV2 (docs/handoff.md, edge case #1): không copy word nào,
        // TV2_dma_en tự xóa, intr_pending (bit 3) bật, intr bật vì irq_en = 1.
        // (Khác bản TB cũ kỳ vọng "không ngắt": bản giao TV2 không có cơ chế đó.)
        //---------------------------------------------------------------------
        use_slow_ram = 1'b0;
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - LEN = 0 (Ky vong: khong truyen du lieu) ---", test_count);

        u_dummy_ram.load_pattern(32'h0000_0040, 1, 32'hCAFE_1111); // Nguon
        u_dummy_ram.load_pattern(32'h0000_0300, 1, 32'hDEAD_0000); // Dich (sentinel)

        cpu_write(4'h0, 32'h0000_0040); // SRC
        cpu_write(4'h4, 32'h0000_0300); // DST
        cpu_write(4'h8, 32'h0000_0000); // LEN = 0
        cpu_write(4'hC, 32'h0000_0003); // Enable + IRQ

        @(posedge clk);
        dreq <= 1'b1;

        // Cho co dinh 120 chu ky thay vi wait_for_interrupt (tranh bao TIMEOUT gay nhieu)
        repeat (120) @(posedge clk);
        intr_ok = intr;
        dreq    <= 1'b0;
        @(posedge clk);

        // verify_ok = 1 nghia la du lieu DA bi copy (sai voi ky vong LEN = 0)
        u_dummy_ram.verify_transfer(32'h0000_0040, 32'h0000_0300, 1, verify_ok);

        // Doc lai CTRL_STATUS: [0]=dma_en phai tu xoa ve 0, [3]=intr_pending phai bat
        cpu_read(4'hC, rdata_tmp);
        status_ok = (!rdata_tmp[0]) && rdata_tmp[3];

        if (!verify_ok && status_ok && intr_ok) begin
            $display("[PASS] TEST %0d THANH CONG: LEN=0 khong copy du lieu, dma_en tu xoa, intr_pending=1 & intr=1!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: du lieu bi copy=%0b, en-tu-xoa&pending=%0b, intr=%0b",
                     test_count, verify_ok, status_ok, intr_ok);
            fail_count = fail_count + 1;
        end

        // Don dep trang thai sau test
        cpu_write(4'hC, 32'h0000_0008); // W1C xoa co ngat/done
        cpu_write(4'hC, 32'h0000_0000); // Tat DMA
        #20;

        //---------------------------------------------------------------------
        // TEST 5 (EDGE CASE): RAM cham READ_LATENCY = 3 (kiem tra handshake mem_ready)
        //---------------------------------------------------------------------
        use_slow_ram = 1'b1;
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - RAM tre READ_LATENCY=3 (truyen 4 words) ---", test_count);

        u_dummy_ram_slow.load_pattern(32'h0000_0400, 4, 32'hBEEF_0000);

        cpu_write(4'h0, 32'h0000_0400); // SRC
        cpu_write(4'h4, 32'h0000_0500); // DST
        cpu_write(4'h8, 32'h0000_0004); // LEN = 4 words
        cpu_write(4'hC, 32'h0000_0003); // Enable + IRQ

        @(posedge clk);
        dreq <= 1'b1;

        wait_for_interrupt(600, intr_ok);
        dreq <= 1'b0;
        @(posedge clk);

        u_dummy_ram_slow.verify_transfer(32'h0000_0400, 32'h0000_0500, 4, verify_ok);

        if (intr_ok && verify_ok) begin
            $display("[PASS] TEST %0d THANH CONG: Truyen dung qua RAM tre latency=3!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: intr=%0b, du lieu khop=%0b (nghi van de handshake mem_ready)",
                     test_count, intr_ok, verify_ok);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008); // W1C
        use_slow_ram = 1'b0;

        //---------------------------------------------------------------------
        // TEST 6 (EDGE CASE): Ngat bi tat (IRQ Enable = 0)
        // Kỳ vọng: truyen dung du lieu, co co Done nhung intr KHONG bat
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - Tat ngat (ctrl[1]=0, van phai truyen xong) ---", test_count);

        u_dummy_ram.load_pattern(32'h0000_0600, 2, 32'h1234_0000);

        cpu_write(4'h0, 32'h0000_0600); // SRC
        cpu_write(4'h4, 32'h0000_0700); // DST
        cpu_write(4'h8, 32'h0000_0002); // LEN = 2 words
        cpu_write(4'hC, 32'h0000_0001); // Enable=1, IRQ Enable=0

        @(posedge clk);
        dreq <= 1'b1;

        // Poll co Done (bit 3 cua thanh ghi Control/Status)
        status_ok = 1'b0;
        poll_i    = 0;
        while (poll_i < 300 && !status_ok) begin
            cpu_read(4'hC, rdata_tmp);
            if (rdata_tmp[3]) status_ok = 1'b1;
            poll_i = poll_i + 1;
        end
        dreq <= 1'b0;

        u_dummy_ram.verify_transfer(32'h0000_0600, 32'h0000_0700, 2, verify_ok);

        // Edge case #7 cua TV2: pending van = 1 de CPU poll duoc; bat irq_en sau do
        // thi chan intr phai len muc 1 ngay (intr = intr_pending & irq_en).
        status_ok = status_ok && !intr;
        cpu_write(4'hC, 32'h0000_0002); // irq_en = 1, dma_en = 0
        @(posedge clk);
        status_ok = status_ok && intr;

        if (status_ok && verify_ok) begin
            $display("[PASS] TEST %0d THANH CONG: Co Done bat, du lieu dung, intr=0 khi tat IRQ va bat lai duoc!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: kiem tra Done/intr khi tat-bat IRQ that bai (du lieu khop=%0b)",
                     test_count, verify_ok);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008); // W1C
        #20;

        //---------------------------------------------------------------------
        // TEST 7 (EDGE CASE): Truyen Back-to-back 2 lan lien tiep
        // Kỳ vọng: lan 2 van bat dau va hoan tat binh thuong (khong bi treo)
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - Back-to-back 2 lan truyen lien tiep ---", test_count);

        // Lan 1: 0x800 -> 0x900
        u_dummy_ram.load_pattern(32'h0000_0800, 2, 32'h7777_0000);
        cpu_write(4'h0, 32'h0000_0800);
        cpu_write(4'h4, 32'h0000_0900);
        cpu_write(4'h8, 32'h0000_0002);
        cpu_write(4'hC, 32'h0000_0003);
        @(posedge clk);
        dreq <= 1'b1;
        wait_for_interrupt(300, intr_ok);
        dreq <= 1'b0;
        u_dummy_ram.verify_transfer(32'h0000_0800, 32'h0000_0900, 2, verify_ok);
        status_ok = intr_ok && verify_ok;
        cpu_write(4'hC, 32'h0000_0008);

        // Lan 2: 0xA00 -> 0xB00 (kich hoat lai ngay sau lan 1)
        u_dummy_ram.load_pattern(32'h0000_0A00, 2, 32'h8888_0000);
        cpu_write(4'h0, 32'h0000_0A00);
        cpu_write(4'h4, 32'h0000_0B00);
        cpu_write(4'h8, 32'h0000_0002);
        cpu_write(4'hC, 32'h0000_0003);
        @(posedge clk);
        dreq <= 1'b1;
        wait_for_interrupt(300, intr_ok);
        dreq <= 1'b0;
        u_dummy_ram.verify_transfer(32'h0000_0A00, 32'h0000_0B00, 2, verify_ok);
        status_ok = status_ok && intr_ok && verify_ok;

        if (status_ok) begin
            $display("[PASS] TEST %0d THANH CONG: Ca 2 lan truyen lien tiep deu dung!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: kiem tra ca 2 lan truyen (lan 2 intr=%0b, du lieu khop=%0b)",
                     test_count, intr_ok, verify_ok);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008);

        //---------------------------------------------------------------------
        // TEST 8 (EDGE CASE): CPU ghi cấu hình KHI busy = 1 (edge case #3 của TV2)
        // Kỳ vọng: mọi ghi SRC/DST/LEN/CTRL bị bỏ qua, burst vẫn truyền đủ 4 words,
        //          vẫn phát ngắt, và đọc lại thanh ghi thấy giá trị cũ (không bị ghi đè).
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - CPU ghi SRC/LEN/CTRL khi busy=1 (phai bi bo qua) ---", test_count);

        u_dummy_ram.load_pattern(32'h0000_0C00, 4, 32'h5A5A_0000);

        cpu_write(4'h0, 32'h0000_0C00); // SRC
        cpu_write(4'h4, 32'h0000_0D00); // DST
        cpu_write(4'h8, 32'h0000_0004); // LEN = 4 words
        cpu_write(4'hC, 32'h0000_0003); // Enable + IRQ

        @(posedge clk);
        dreq <= 1'b1;

        // Đang giữa burst (4 words ~ 16 chu ky) thi CPU ghi đè LEN, SRC và CTRL
        repeat (6) @(posedge clk);
        cpu_write(4'h8, 32'h0000_0000);       // LEN = 0  -> phai bi bo qua
        cpu_write(4'h0, 32'hFFFF_0000);       // SRC     -> phai bi bo qua
        cpu_write(4'hC, 32'h0000_0000);       // CTRL    -> phai bi bo qua (khong duoc tat DMA)

        wait_for_interrupt(400, intr_ok);
        dreq <= 1'b0;
        @(posedge clk);

        u_dummy_ram.verify_transfer(32'h0000_0C00, 32'h0000_0D00, 4, verify_ok);

        // Doc lai SRC va LEN: phai van la gia tri cau hinh truoc khi busy
        cpu_read(4'h0, rdata_tmp);
        status_ok = (rdata_tmp === 32'h0000_0C00);
        cpu_read(4'h8, rdata_tmp);
        status_ok = status_ok && (rdata_tmp === 32'h0000_0004);

        if (intr_ok && verify_ok && status_ok) begin
            $display("[PASS] TEST %0d THANH CONG: burst 4 words tron ven, ghi khi busy bi bo qua!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: intr=%0b, du lieu khop=%0b, thanh ghi khong bi ghi de=%0b",
                     test_count, intr_ok, verify_ok, status_ok);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008); // W1C
        cpu_write(4'hC, 32'h0000_0000); // Tat DMA
        #20;

        //---------------------------------------------------------------------
        // TEST 9 (EDGE CASE): Bat EN khi LEN = 0, sau do moi ghi LEN != 0
        // Ky vong: truyen dung 4 words VA van phat ngat
        //          (lenh ghi LEN luc FSM con IDLE nen busy=0 -> duoc phep;
        //           datapath chot LEN tai start_transfer, dung gia tri moi)
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - Bat EN khi LEN=0 roi moi ghi LEN=4 (phai co ngat) ---", test_count);

        u_dummy_ram.load_pattern(32'h0000_0E00, 4, 32'h3C3C_0000);

        cpu_write(4'h0, 32'h0000_0E00); // SRC
        cpu_write(4'h4, 32'h0000_0F00); // DST
        cpu_write(4'h8, 32'h0000_0000); // LEN = 0 truoc
        cpu_write(4'hC, 32'h0000_0003); // Bat EN + IRQ khi LEN van = 0

        // De vai chu ky cho FSM thay dma_en; dreq van = 0 nen chua truyen gi
        repeat (3) @(posedge clk);

        cpu_write(4'h8, 32'h0000_0004); // Gio moi ghi LEN = 4 words

        @(posedge clk);
        dreq <= 1'b1;

        wait_for_interrupt(400, intr_ok);
        dreq <= 1'b0;
        @(posedge clk);

        u_dummy_ram.verify_transfer(32'h0000_0E00, 32'h0000_0F00, 4, verify_ok);

        if (intr_ok && verify_ok) begin
            $display("[PASS] TEST %0d THANH CONG: LEN ghi sau khi bat EN van truyen du & co ngat!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: intr=%0b (mat ngat), du lieu khop=%0b",
                     test_count, intr_ok, verify_ok);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008); // W1C
        cpu_write(4'hC, 32'h0000_0000); // Tat DMA
        #20;

        //---------------------------------------------------------------------
        // TEST 10 (EDGE CASE): Reset bat dong bo giua phien (edge case #4 cua TV2)
        // Ky vong: moi thanh ghi ve 0, intr ve 0, khong con yeu cau bus
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - Reset he thong (moi thanh ghi & intr ve 0) ---", test_count);

        rst_n = 1'b0;
        #(CLK_PERIOD * 3);
        rst_n = 1'b1;
        #(CLK_PERIOD * 2);

        status_ok = 1'b1;
        cpu_read(4'h0, rdata_tmp); status_ok = status_ok && (rdata_tmp === 32'h0);
        cpu_read(4'h4, rdata_tmp); status_ok = status_ok && (rdata_tmp === 32'h0);
        cpu_read(4'h8, rdata_tmp); status_ok = status_ok && (rdata_tmp === 32'h0);
        cpu_read(4'hC, rdata_tmp); status_ok = status_ok && (rdata_tmp === 32'h0);
        status_ok = status_ok && !intr && !bus_req && !dack;

        if (status_ok) begin
            $display("[PASS] TEST %0d THANH CONG: Reset xoa sach SRC/DST/LEN/CTRL va intr!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: thanh ghi/tin hieu khong ve 0 sau reset!", test_count);
            fail_count = fail_count + 1;
        end

        //---------------------------------------------------------------------
        // TEST 11 (EDGE CASE): SRC KHÔNG CĂN LỀ 4 BYTE (0x102)
        //
        // Siết lại (bản cũ yếu): bản cũ chỉ so dữ liệu trong dummy_ram, mà
        // dummy_ram bỏ 2 bit thấp nên "DUT phát 0x102" và "DUT tự làm tròn về
        // 0x100" cho ra CÙNG kết quả => test PASS vô nghĩa. Bản này kiểm 4 lớp:
        //   (1) địa chỉ DUT thực sự phát lên bus: 0x102, 0x106 (bus monitor);
        //   (2) đúng 2 lần đọc / 2 lần ghi (không lặp, không thiếu);
        //   (3) 4 word bao quanh vùng đích vẫn là lính canh (không ghi lan);
        //   (4) dữ liệu 2 word khớp và thanh ghi SRC giữ nguyên 0x102.
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - SRC le 4 byte (SRC=0x102) ---", test_count);

        u_dummy_ram.load_pattern(32'h0000_0100, 2, 32'hA1A1_0000);
        u_dummy_ram.poke_word(32'h0000_0108, 32'hBAD0_0118); // canh báo nếu đọc quá 2 word
        u_dummy_ram.load_pattern(32'h0000_0200, 2, 32'hDEAD_DEAD);
        guard_set(32'h0000_0200, 2);

        mon_start();
        cpu_write(4'h0, 32'h0000_0102); // SRC lệch 2 byte
        cpu_write(4'h4, 32'h0000_0200); // DST căn lề
        cpu_write(4'h8, 32'h0000_0002); // 2 word
        cpu_write(4'hC, 32'h0000_0003); // Enable + IRQ

        @(posedge clk);
        dreq <= 1'b1;
        wait_for_interrupt(300, intr_ok);
        dreq <= 1'b0;
        @(posedge clk);

        u_dummy_ram.verify_transfer(32'h0000_0100, 32'h0000_0200, 2, verify_ok);

        $display("   [BUS] Doc: 0x%08h, 0x%08h | Ghi: 0x%08h, 0x%08h (%0d doc / %0d ghi)",
                 mon_rd_addr[0], mon_rd_addr[1], mon_wr_addr[0], mon_wr_addr[1],
                 mon_rd_n, mon_wr_n);
        mon_check_rd(0, 32'h0000_0102);
        mon_check_rd(1, 32'h0000_0106);
        mon_check_wr(0, 32'h0000_0200);
        mon_check_wr(1, 32'h0000_0204);
        mon_check_count(2, 2);
        guard_check(32'h0000_0200, 2);

        cpu_read(4'h0, rdata_tmp);
        status_ok = (rdata_tmp === 32'h0000_0102);

        if (intr_ok && verify_ok && mon_ok && guard_ok && status_ok) begin
            $display("[PASS] TEST %0d: DUT phat dia chi le 0x102/0x106 len bus, ghi 0x200/0x204, khong ghi lan, SRC giu 0x102!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: intr=%0b, du lieu khop=%0b, dia chi bus=%0b, guard=%0b, SRC giu nguyen=%0b",
                     test_count, intr_ok, verify_ok, mon_ok, guard_ok, status_ok);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008); // W1C
        cpu_write(4'hC, 32'h0000_0000);
        #20;

        //---------------------------------------------------------------------
        // TEST 12 (EDGE CASE): DST KHÔNG CĂN LỀ 4 BYTE (0x203)
        //
        // Siết lại: kiểm địa chỉ GHI thật trên bus (0x203, 0x207), đúng 2 lần
        // ghi, và 4 word quanh vùng đích vẫn nguyên lính canh — đây là chỗ bắt
        // lỗi "ghi lan sang word lân cận" mà bản cũ (chỉ so 2 word đích) bỏ sót.
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - DST le 4 byte (DST=0x203) ---", test_count);

        u_dummy_ram.load_pattern(32'h0000_0300, 2, 32'hB2B2_0000);
        u_dummy_ram.poke_word(32'h0000_0308, 32'hBAD0_0318);
        u_dummy_ram.load_pattern(32'h0000_0200, 2, 32'hDEAD_DEAD);
        guard_set(32'h0000_0200, 2);

        mon_start();
        cpu_write(4'h0, 32'h0000_0300); // SRC căn lề
        cpu_write(4'h4, 32'h0000_0203); // DST lệch 3 byte
        cpu_write(4'h8, 32'h0000_0002);
        cpu_write(4'hC, 32'h0000_0003);

        @(posedge clk);
        dreq <= 1'b1;
        wait_for_interrupt(300, intr_ok);
        dreq <= 1'b0;
        @(posedge clk);

        u_dummy_ram.verify_transfer(32'h0000_0300, 32'h0000_0200, 2, verify_ok);

        $display("   [BUS] Doc: 0x%08h, 0x%08h | Ghi: 0x%08h, 0x%08h (%0d doc / %0d ghi)",
                 mon_rd_addr[0], mon_rd_addr[1], mon_wr_addr[0], mon_wr_addr[1],
                 mon_rd_n, mon_wr_n);
        mon_check_rd(0, 32'h0000_0300);
        mon_check_rd(1, 32'h0000_0304);
        mon_check_wr(0, 32'h0000_0203);
        mon_check_wr(1, 32'h0000_0207);
        mon_check_count(2, 2);
        guard_check(32'h0000_0200, 2);

        cpu_read(4'h4, rdata_tmp);
        status_ok = (rdata_tmp === 32'h0000_0203);

        if (intr_ok && verify_ok && mon_ok && guard_ok && status_ok) begin
            $display("[PASS] TEST %0d: DUT ghi dia chi le 0x203/0x207, word dich 0x200/0x204 dung, khong ghi lan, DST giu 0x203!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: intr=%0b, du lieu khop=%0b, dia chi bus=%0b, guard=%0b, DST giu nguyen=%0b",
                     test_count, intr_ok, verify_ok, mon_ok, guard_ok, status_ok);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008);
        cpu_write(4'hC, 32'h0000_0000);
        #20;

        //---------------------------------------------------------------------
        // TEST 13 (EDGE CASE): LEN KHÔNG LÀ BỘI SỐ CỦA 4 (LEN=6)
        //
        // Siết lại: ngoài việc so 6 word, phải chứng minh KHÔNG có word thứ 7.
        // Bản cũ bỏ sót vì word nguồn thứ 7 (0x518) là X nên nếu datapath ghi
        // thêm 1 word thì có thể chỉ đẩy X vào 0x618 mà không ai thấy. Nay:
        //   (1) nạp 0x518 = 0xBAD0_0518 (sentinel) và đặt lính canh ở 0x618,
        //       0x61C, 0x5F8, 0x5FC => ghi lan hay ghi dư đều FAIL;
        //   (2) đúng 6 lần đọc và 6 lần ghi trên bus, đúng chuỗi địa chỉ.
        // Kỳ vọng của RTL hiện tại: LEN là SỐ WORD (nếu là byte thì 6 byte = 1.5 word).
        //---------------------------------------------------------------------
        test_count = test_count + 1;
        $display("\n--- TEST %0d: EDGE CASE - LEN=6 khong phai boi so cua 4 ---", test_count);

        u_dummy_ram.load_pattern(32'h0000_0500, 6, 32'hC3C3_0000);
        u_dummy_ram.poke_word(32'h0000_0518, 32'hBAD0_0518); // sentinel: lộ ngay nếu truyền 7 word
        guard_set(32'h0000_0600, 6);

        mon_start();
        cpu_write(4'h0, 32'h0000_0500);
        cpu_write(4'h4, 32'h0000_0600);
        cpu_write(4'h8, 32'h0000_0006); // 6 word, khong phai boi so 4 neu hieu la byte
        cpu_write(4'hC, 32'h0000_0003);

        @(posedge clk);
        dreq <= 1'b1;
        wait_for_interrupt(400, intr_ok);
        dreq <= 1'b0;
        @(posedge clk);

        u_dummy_ram.verify_transfer(32'h0000_0500, 32'h0000_0600, 6, verify_ok);

        $display("   [BUS] Doc %0d lan: 0x%08h..0x%08h | Ghi %0d lan: 0x%08h..0x%08h",
                 mon_rd_n, mon_rd_addr[0], mon_rd_addr[5], mon_wr_n, mon_wr_addr[0], mon_wr_addr[5]);
        mon_check_rd(0, 32'h0000_0500);
        mon_check_rd(1, 32'h0000_0504);
        mon_check_rd(2, 32'h0000_0508);
        mon_check_rd(3, 32'h0000_050C);
        mon_check_rd(4, 32'h0000_0510);
        mon_check_rd(5, 32'h0000_0514);
        mon_check_wr(0, 32'h0000_0600);
        mon_check_wr(1, 32'h0000_0604);
        mon_check_wr(2, 32'h0000_0608);
        mon_check_wr(3, 32'h0000_060C);
        mon_check_wr(4, 32'h0000_0610);
        mon_check_wr(5, 32'h0000_0614);
        mon_check_count(6, 6);
        guard_check(32'h0000_0600, 6);

        cpu_read(4'h8, rdata_tmp);
        status_ok = (rdata_tmp === 32'h0000_0006);

        if (intr_ok && verify_ok && mon_ok && guard_ok && status_ok) begin
            $display("[PASS] TEST %0d: LEN=6 = 6 word (doc 0x500..0x514, ghi 0x600..0x614), khong ghi lan sang 0x618!", test_count);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST %0d THAT BAI: intr=%0b, du lieu khop=%0b, dia chi bus=%0b, guard=%0b, LEN doc lai=%0h",
                     test_count, intr_ok, verify_ok, mon_ok, guard_ok, rdata_tmp);
            fail_count = fail_count + 1;
        end

        cpu_write(4'hC, 32'h0000_0008);
        cpu_write(4'hC, 32'h0000_0000);
        #20;

        //---------------------------------------------------------------------
        // TỔNG KẾT TOÀN DIỆN MÔ PHỎNG
        //---------------------------------------------------------------------
        $display("\n===============================================================================");
        $display("   KET QUA KIEM THU HE THONG DMA CONTROLLER (tb_dma_top)");
        $display("===============================================================================");
        $display("   Tong so Testcases : %0d", test_count);
        $display("   So Test PASS      : %0d", pass_count);
        $display("   So Test FAIL      : %0d", fail_count);
        $display("===============================================================================");

        if (fail_count == 0) begin
            $display(">>> TUYET VOI! HE THONG DMA DAT 100%% CAC TIEU CHUAN KIEM THU! <<<");
        end else begin
            $display(">>> CANH BAO: CO %0d TESTCASE CHUA DAT! <<<", fail_count);
        end
        $display("===============================================================================\n");

        #(CLK_PERIOD * 10);
        $finish;
    end

endmodule
