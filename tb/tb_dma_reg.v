`timescale 1ns/1ps

// Self-checking unit testbench cho dma_reg — Phần A (Register R/W) & Phần B (Control/Status + Fake FSM)
// Cập nhật theo Register Map thống nhất với TV4 (4'h0, 4'h4, 4'h8, 4'hC)
module tb_dma_reg;

    localparam [3:0] ADDR_SRC         = 4'h0;
    localparam [3:0] ADDR_DST         = 4'h4;
    localparam [3:0] ADDR_LEN         = 4'h8;
    localparam [3:0] ADDR_CTRL_STATUS = 4'hC;

    localparam [1:0] FAKE_IDLE     = 2'b00;
    localparam [1:0] FAKE_REQ_BUS  = 2'b01;
    localparam [1:0] FAKE_TRANSFER = 2'b10;
    localparam [1:0] FAKE_DONE     = 2'b11;

    reg         clk;
    reg         rst_n;
    reg  [3:0]  cpu_addr;
    reg         cpu_wr_en;
    reg         cpu_rd_en;
    reg  [31:0] cpu_wr_data;
    wire [31:0] cpu_rd_data;
    wire        intr;

    wire        TV2_dma_en;
    wire        TV2_dma_done;
    wire        TV2_dma_busy;
    wire [31:0] TV2_src_addr;
    wire [31:0] TV2_dst_addr;
    wire [31:0] TV2_transfer_len;
    wire [3:0]  TV2_ctrl_mode;

    // Điều khiển chế độ manual hoặc model FSM giả
    reg         fake_fsm_en;
    reg         fake_dreq;
    reg  [1:0]  fake_state;
    reg  [2:0]  fake_cnt;
    reg         manual_dma_done;
    reg         manual_dma_busy;

    assign TV2_dma_done = fake_fsm_en ? (fake_state == FAKE_DONE) : manual_dma_done;
    assign TV2_dma_busy = fake_fsm_en ? (fake_state != FAKE_IDLE) : manual_dma_busy;

    integer pass_cnt;
    integer fail_cnt;
    integer wait_cnt;
    reg [31:0] rd_val;

    dma_reg dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .cpu_addr         (cpu_addr),
        .cpu_wr_en        (cpu_wr_en),
        .cpu_rd_en        (cpu_rd_en),
        .cpu_wr_data      (cpu_wr_data),
        .cpu_rd_data      (cpu_rd_data),
        .intr             (intr),
        .TV2_dma_en       (TV2_dma_en),
        .TV2_dma_done     (TV2_dma_done),
        .TV2_dma_busy     (TV2_dma_busy),
        .TV2_src_addr     (TV2_src_addr),
        .TV2_dst_addr     (TV2_dst_addr),
        .TV2_transfer_len (TV2_transfer_len),
        .TV2_ctrl_mode    (TV2_ctrl_mode)
    );

    // Tạo xung nhịp 10ns (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Model FSM giả mô phỏng đúng dma_fsm.v (IDLE -> REQ_BUS -> TRANSFER -> DONE -> IDLE)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || !fake_fsm_en) begin
            fake_state <= FAKE_IDLE;
            fake_cnt   <= 3'd0;
        end else begin
            case (fake_state)
                FAKE_IDLE: begin
                    if (fake_dreq && TV2_dma_en) begin
                        fake_state <= FAKE_REQ_BUS;
                    end
                end
                FAKE_REQ_BUS: begin
                    fake_state <= FAKE_TRANSFER;
                    fake_cnt   <= 3'd6;
                end
                FAKE_TRANSFER: begin
                    if (fake_cnt == 3'd0) begin
                        fake_state <= FAKE_DONE;
                    end else begin
                        fake_cnt <= fake_cnt - 3'd1;
                    end
                end
                FAKE_DONE: begin
                    fake_state <= FAKE_IDLE;
                end
                default: fake_state <= FAKE_IDLE;
            endcase
        end
    end

    task check;
        input [8*64-1:0] name;
        input [31:0]     actual;
        input [31:0]     expected;
        begin
            if (actual === expected) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %0s | actual=0x%08h", name, actual);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s | actual=0x%08h expected=0x%08h", name, actual, expected);
            end
        end
    endtask

    task apply_reset;
        begin
            rst_n           = 1'b0;
            cpu_addr        = 4'h0;
            cpu_wr_en       = 1'b0;
            cpu_rd_en       = 1'b0;
            cpu_wr_data     = 32'h0000_0000;
            fake_fsm_en     = 1'b0;
            fake_dreq       = 1'b0;
            manual_dma_done = 1'b0;
            manual_dma_busy = 1'b0;
            @(posedge clk);
            #1;
            rst_n = 1'b1;
            @(posedge clk);
            #1;
        end
    endtask

    task cpu_write;
        input [3:0]  addr;
        input [31:0] data;
        begin
            @(negedge clk);
            cpu_addr    = addr;
            cpu_wr_data = data;
            cpu_wr_en   = 1'b1;
            cpu_rd_en   = 1'b0;
            @(posedge clk);
            #1;
            cpu_wr_en   = 1'b0;
        end
    endtask

    task cpu_read;
        input  [3:0]  addr;
        output [31:0] data;
        begin
            @(negedge clk);
            cpu_addr  = addr;
            cpu_wr_en = 1'b0;
            cpu_rd_en = 1'b1;
            #1;
            data      = cpu_rd_data;
            @(posedge clk);
            #1;
            cpu_rd_en = 1'b0;
        end
    endtask

    initial begin
        `ifdef DUMP_VCD
            `ifdef PART_B_ONLY
                $dumpfile("sim/tb_b.vcd");
            `elsif PART_A_ONLY
                $dumpfile("sim/tb_a.vcd");
            `else
                $dumpfile("sim/tb_ab.vcd");
            `endif
            $dumpvars(0, tb_dma_reg);
        `endif

        pass_cnt = 0;
        fail_cnt = 0;

`ifndef PART_B_ONLY
        // ============================================================
        // PHẦN A: Register Read/Write
        // ============================================================
        $display("--- [PART A: Register Read/Write] ---");

        // Test 1: Reset values
        apply_reset();
        check("RST_OUT_SRC",  TV2_src_addr,             32'h0000_0000);
        check("RST_OUT_DST",  TV2_dst_addr,             32'h0000_0000);
        check("RST_OUT_LEN",  TV2_transfer_len,         32'h0000_0000);
        check("RST_OUT_MODE", {28'h0, TV2_ctrl_mode},   32'h0000_0000);
        check("RST_OUT_EN",   {31'h0, TV2_dma_en},      32'h0000_0000);
        check("RST_OUT_INTR", {31'h0, intr},            32'h0000_0000);

        cpu_read(ADDR_SRC,         rd_val); check("RST_RD_SRC",  rd_val, 32'h0000_0000);
        cpu_read(ADDR_DST,         rd_val); check("RST_RD_DST",  rd_val, 32'h0000_0000);
        cpu_read(ADDR_LEN,         rd_val); check("RST_RD_LEN",  rd_val, 32'h0000_0000);
        cpu_read(ADDR_CTRL_STATUS, rd_val); check("RST_RD_CTRL", rd_val, 32'h0000_0000);

        // Test 2: Write/Read từng thanh ghi (SRC, DST, LEN, CTRL_STATUS)
        cpu_write(ADDR_SRC, 32'h1000_2004);
        cpu_read(ADDR_SRC, rd_val);
        check("WR_RD_SRC",  rd_val,       32'h1000_2004);
        check("WR_OUT_SRC", TV2_src_addr, 32'h1000_2004);

        cpu_write(ADDR_DST, 32'hABCD_EF01);
        cpu_read(ADDR_DST, rd_val);
        check("WR_RD_DST",  rd_val,       32'hABCD_EF01);
        check("WR_OUT_DST", TV2_dst_addr, 32'hABCD_EF01);

        cpu_write(ADDR_LEN, 32'h0000_0400);
        cpu_read(ADDR_LEN, rd_val);
        check("WR_RD_LEN",  rd_val,           32'h0000_0400);
        check("WR_OUT_LEN", TV2_transfer_len, 32'h0000_0400);

        // CTRL_STATUS: ctrl_mode[7:4]=4'hA, irq_en[1]=1, dma_en[0]=1 -> 0xA3
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_00A3);
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("WR_RD_CTRL",    rd_val,                 32'h0000_00A3);
        check("WR_OUT_MODE",   {28'h0, TV2_ctrl_mode}, 32'h0000_000A);
        check("WR_OUT_DMA_EN", {31'h0, TV2_dma_en},    32'h0000_0001);

        // Test 3: Ghi các bit RO (busy[2] và Reserved[31:8]) không làm thay đổi giá trị
        manual_dma_busy = 1'b0;
        cpu_write(ADDR_CTRL_STATUS, 32'hFFFF_FF47); // [31:8]=1, [7:4]=4, [3]=0, [2]=1(RO), [1:0]=2'b11
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("RO_CTRL_RSVD_AND_BUSY0", rd_val, 32'h0000_0043);

        manual_dma_busy = 1'b1;
        #1;
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("RO_CTRL_BUSY1", rd_val, 32'h0000_0047);
        manual_dma_busy = 1'b0;
        #1;

        // Test 4: Địa chỉ lạ (ví dụ 4'h1, 4'h2, 4'h5, 4'hF) & cpu_rd_en = 0
        cpu_write(4'h1, 32'hDEAD_BEEF);
        cpu_write(4'h5, 32'h5555_AAAA);
        cpu_write(4'hF, 32'hFFFF_FFFF);

        cpu_read(4'h1, rd_val); check("UNMAP_RD_1", rd_val, 32'h0000_0000);
        cpu_read(4'h5, rd_val); check("UNMAP_RD_5", rd_val, 32'h0000_0000);
        cpu_read(4'hF, rd_val); check("UNMAP_RD_F", rd_val, 32'h0000_0000);

        cpu_read(ADDR_SRC, rd_val); check("UNMAP_KEEP_SRC", rd_val, 32'h1000_2004);
        cpu_read(ADDR_DST, rd_val); check("UNMAP_KEEP_DST", rd_val, 32'hABCD_EF01);

        @(negedge clk);
        cpu_addr  = ADDR_SRC;
        cpu_rd_en = 1'b0;
        #1;
        check("RD_EN_LOW_ZERO", cpu_rd_data, 32'h0000_0000);

        // Test 5: Ghi liên tiếp nhiều thanh ghi không nghỉ (back-to-back)
        @(negedge clk);
        cpu_wr_en   = 1'b1;
        cpu_addr    = ADDR_SRC;
        cpu_wr_data = 32'h2222_1111;
        @(posedge clk);

        @(negedge clk);
        cpu_addr    = ADDR_DST;
        cpu_wr_data = 32'h4444_3333;
        @(posedge clk);

        @(negedge clk);
        cpu_addr    = ADDR_LEN;
        cpu_wr_data = 32'h0000_0080;
        @(posedge clk);

        @(negedge clk);
        cpu_wr_en   = 1'b0;

        cpu_read(ADDR_SRC, rd_val); check("B2B_SRC", rd_val, 32'h2222_1111);
        cpu_read(ADDR_DST, rd_val); check("B2B_DST", rd_val, 32'h4444_3333);
        cpu_read(ADDR_LEN, rd_val); check("B2B_LEN", rd_val, 32'h0000_0080);

        // Test 6: cpu_wr_en và cpu_rd_en cùng lúc
        @(negedge clk);
        cpu_addr    = ADDR_SRC;
        cpu_wr_data = 32'hCAFE_BABE;
        cpu_wr_en   = 1'b1;
        cpu_rd_en   = 1'b1;
        #1;
        check("SIMUL_WR_RD_PRE_EDGE", cpu_rd_data, 32'h2222_1111);
        @(posedge clk);
        #1;
        cpu_wr_en   = 1'b0;
        check("SIMUL_WR_RD_POST_EDGE", cpu_rd_data,  32'hCAFE_BABE);
        check("SIMUL_WR_RD_OUT_SRC",   TV2_src_addr, 32'hCAFE_BABE);
        cpu_rd_en   = 1'b0;

        @(negedge clk);
        cpu_addr    = ADDR_DST;
        cpu_wr_data = 32'h8765_4321;
        cpu_wr_en   = 1'b1;
        cpu_rd_en   = 1'b1;
        #1;
        check("SIMUL_WR_RD_DST_PRE",  cpu_rd_data, 32'h4444_3333);
        @(posedge clk);
        #1;
        cpu_wr_en   = 1'b0;
        check("SIMUL_WR_RD_DST_POST", cpu_rd_data, 32'h8765_4321);
        cpu_rd_en   = 1'b0;
`endif

`ifndef PART_A_ONLY
        // ============================================================
        // PHẦN B: Control & Status với model FSM giả
        // ============================================================
        $display("--- [PART B: Control/Status & Fake FSM] ---");
        apply_reset();
        fake_fsm_en = 1'b1;
        fake_dreq   = 1'b1; // Giữ dreq=1 suốt để kiểm tra chống re-trigger khi xong

        // B1: Cấu hình và start -> dma_en=1, irq_en=1, ctrl_mode=4'h3 (0x33)
        cpu_write(ADDR_SRC, 32'h0000_1000);
        cpu_write(ADDR_DST, 32'h0000_2000);
        cpu_write(ADDR_LEN, 32'h0000_0040);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0033);
        check("B1_START_DMA_EN", {31'h0, TV2_dma_en}, 32'h0000_0001);

        // Chờ 1 chu kỳ để fake FSM vào REQ_BUS (busy=1)
        @(posedge clk);
        #1;
        check("B2_BUSY_HIGH", {31'h0, TV2_dma_busy}, 32'h0000_0001);
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("B2_CTRL_BUSY1", rd_val, 32'h0000_0037); // mode=3, busy=1, irq_en=1, dma_en=1

        // B2: Ghi cấu hình khi busy=1 phải bị bỏ qua (SRC, DST, LEN, CTRL_STATUS[7:4,1:0])
        cpu_write(ADDR_SRC,         32'hDEAD_0001);
        cpu_write(ADDR_DST,         32'hDEAD_0002);
        cpu_write(ADDR_LEN,         32'hDEAD_0003);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_00F0);
        check("B2_BLOCK_SRC",  TV2_src_addr,           32'h0000_1000);
        check("B2_BLOCK_DST",  TV2_dst_addr,           32'h0000_2000);
        check("B2_BLOCK_LEN",  TV2_transfer_len,       32'h0000_0040);
        check("B2_BLOCK_MODE", {28'h0, TV2_ctrl_mode}, 32'h0000_0003);
        check("B2_BLOCK_EN",   {31'h0, TV2_dma_en},    32'h0000_0001);

        // Chờ fake FSM tới trạng thái FAKE_DONE
        wait_cnt = 0;
        while (fake_state !== FAKE_DONE && wait_cnt < 50) begin
            @(posedge clk);
            #1;
            wait_cnt = wait_cnt + 1;
        end
        check("B3_AT_DONE_PULSE", {31'h0, TV2_dma_done}, 32'h0000_0001);
        check("B3_AT_DONE_INTR0", {31'h0, intr},         32'h0000_0000);

        // B3: Cạnh lên clk tại DONE -> intr=1 và dma_en=0 CÙNG chu kỳ
        @(posedge clk);
        #1;
        check("B3_POST_DONE_INTR1",  {31'h0, intr},          32'h0000_0001);
        check("B3_POST_DONE_EN0",    {31'h0, TV2_dma_en},    32'h0000_0000);
        check("B3_POST_DONE_BUSY0",  {31'h0, TV2_dma_busy},  32'h0000_0000);
        check("B3_KEEP_CTRL_MODE",   {28'h0, TV2_ctrl_mode}, 32'h0000_0003);
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("B3_CTRL_STATUS_INTR1", rd_val, 32'h0000_003A); // mode=3, pending=1, busy=0, irq_en=1, en=0

        // Kiểm tra không tự re-trigger dù fake_dreq vẫn bằng 1
        @(posedge clk); #1;
        @(posedge clk); #1;
        check("B3_NO_RETRIGGER", {31'h0, TV2_dma_busy}, 32'h0000_0000);

        // B4: Xóa intr (ghi bit[3]=0 giữ nguyên, ghi bit[3]=1 W1C xóa)
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0032); // bit[3]=0, giu mode=3, irq_en=1
        check("B4_W0_KEEP_INTR", {31'h0, intr}, 32'h0000_0001);

        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0008); // bit[3]=1 (W1C giống TV4)
        check("B4_W1C_CLR_INTR", {31'h0, intr}, 32'h0000_0000);
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("B4_CTRL_STATUS_CLR", rd_val, 32'h0000_0000);

        // B5: Start lại sau done (giao dịch thứ 2 qua fake FSM, test thêm irq_en=0 mask)
        cpu_write(ADDR_LEN, 32'h0000_0080);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0051); // mode=4'h5, irq_en=0, dma_en=1
        check("B5_RESTART_EN1", {31'h0, TV2_dma_en}, 32'h0000_0001);

        wait_cnt = 0;
        while (fake_state !== FAKE_DONE && wait_cnt < 50) begin
            @(posedge clk);
            #1;
            wait_cnt = wait_cnt + 1;
        end
        @(posedge clk);
        #1;
        check("B5_MASKED_INTR0", {31'h0, intr},       32'h0000_0000); // irq_en=0 nen intr=0
        check("B5_DONE2_EN0",    {31'h0, TV2_dma_en}, 32'h0000_0000);
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("B5_PENDING_BIT3", rd_val,              32'h0000_0058); // pending[3]=1 van ghi nhan
        // Bat irq_en=1 -> intr lap tuc len 1, roi xoa W1C
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0052);
        check("B5_UNMASK_INTR1", {31'h0, intr}, 32'h0000_0001);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0008);
        check("B5_DONE2_CLR",    {31'h0, intr}, 32'h0000_0000);

        // B6: dma_done trùng cpu_wr_en vào CTRL_STATUS
        // B6a: Khi fake FSM đang ở FAKE_DONE (busy=1, done=1)
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0023); // mode=4'h2, irq_en=1, dma_en=1
        wait_cnt = 0;
        while (fake_state !== FAKE_DONE && wait_cnt < 50) begin
            @(posedge clk);
            #1;
            wait_cnt = wait_cnt + 1;
        end
        @(negedge clk);
        cpu_addr    = ADDR_CTRL_STATUS;
        cpu_wr_data = 32'h0000_0023;
        cpu_wr_en   = 1'b1;
        @(posedge clk);
        #1;
        cpu_wr_en   = 1'b0;
        check("B6A_DONE_VS_CTRL_EN0",  {31'h0, TV2_dma_en}, 32'h0000_0000);
        check("B6A_DONE_VS_CTRL_INTR", {31'h0, intr},       32'h0000_0001);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0008);

        // B6b: Trường hợp góc manual busy=0, done=1 trùng cpu_wr_en ghi CTRL_STATUS[0]=1
        fake_fsm_en = 1'b0;
        @(negedge clk);
        manual_dma_busy = 1'b0;
        manual_dma_done = 1'b1;
        cpu_addr        = ADDR_CTRL_STATUS;
        cpu_wr_data     = 32'h0000_0003; // irq_en=1, dma_en=1
        cpu_wr_en       = 1'b1;
        @(posedge clk);
        #1;
        manual_dma_done = 1'b0;
        cpu_wr_en       = 1'b0;
        check("B6B_DONE_WINS_CTRL_EN0", {31'h0, TV2_dma_en}, 32'h0000_0000);
        check("B6B_DONE_WINS_INTR1",    {31'h0, intr},       32'h0000_0001);

        // B7: dma_done trùng cpu_wr_en W1C (bit[3]=1) vào CTRL_STATUS -> phần cứng thắng, intr=1
        @(negedge clk);
        manual_dma_busy = 1'b1;
        manual_dma_done = 1'b1;
        cpu_addr        = ADDR_CTRL_STATUS;
        cpu_wr_data     = 32'h0000_000A; // W1C bit[3]=1 + irq_en[1]=1
        cpu_wr_en       = 1'b1;
        @(posedge clk);
        #1;
        manual_dma_done = 1'b0;
        manual_dma_busy = 1'b0;
        cpu_wr_en       = 1'b0;
        check("B7_DONE_WINS_W1C_INTR1", {31'h0, intr}, 32'h0000_0001);

        // W1C vẫn xóa được intr khi busy=1 và done=0
        @(negedge clk);
        manual_dma_busy = 1'b1;
        manual_dma_done = 1'b0;
        cpu_addr        = ADDR_CTRL_STATUS;
        cpu_wr_data     = 32'h0000_0008;
        cpu_wr_en       = 1'b1;
        @(posedge clk);
        #1;
        manual_dma_busy = 1'b0;
        cpu_wr_en       = 1'b0;
        check("B7_W1C_ALLOWED_WHEN_BUSY", {31'h0, intr}, 32'h0000_0000);
`endif

        // ------------------------------------------------------------
        // Tổng kết
        // ------------------------------------------------------------
        $display("============================================================");
        $display("SUMMARY: PASS=%0d, FAIL=%0d", pass_cnt, fail_cnt);
        if (fail_cnt == 0) begin
            $display("ALL PASS");
        end else begin
            $display("TEST FAILED");
        end
        $display("============================================================");
        $finish;
    end

endmodule
