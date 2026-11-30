`timescale 1ns/1ps

// Integration testbench (Test C): dma_controller + dma_fsm + dma_reg + stub_dma_datapath
// Cập nhật theo Register Map thống nhất với TV4 (4'h0, 4'h4, 4'h8, 4'hC)
module tb_dma_top;

    localparam [3:0] ADDR_SRC         = 4'h0;
    localparam [3:0] ADDR_DST         = 4'h4;
    localparam [3:0] ADDR_LEN         = 4'h8;
    localparam [3:0] ADDR_CTRL_STATUS = 4'hC;

    localparam [1:0] FSM_IDLE     = 2'b00;
    localparam [1:0] FSM_REQ_BUS  = 2'b01;
    localparam [1:0] FSM_TRANSFER = 2'b10;
    localparam [1:0] FSM_DONE     = 2'b11;

    reg         clk;
    reg         rst_n;

    // CPU interface
    reg  [3:0]  cpu_addr;
    reg         cpu_wr_en;
    reg         cpu_rd_en;
    reg  [31:0] cpu_wr_data;
    wire [31:0] cpu_rd_data;
    wire        intr;

    // Memory interface (stub)
    wire        bus_req;
    reg         bus_grant;
    wire [31:0] mem_addr;
    wire        mem_wr_en;
    wire        mem_rd_en;
    wire [31:0] mem_wr_data;
    reg  [31:0] mem_rd_data;
    reg         mem_ready;

    // Peripheral interface
    reg         dreq;
    wire        dack;

    integer pass_cnt;
    integer fail_cnt;
    integer wait_cnt;
    reg [31:0] rd_val;

    // Chỉnh số chu kỳ TRANSFER của stub_dma_datapath qua parameter
    defparam dut.u_dma_datapath.XFER_CYCLES = 4;

    dma_controller dut (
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

    // Tạo xung nhịp 10ns (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Model arbiter giả: cấp bus_grant trễ 1 chu kỳ theo bus_req
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bus_grant <= 1'b0;
        end else begin
            bus_grant <= bus_req;
        end
    end

    task check;
        input [8*64-1:0] name;
        input [31:0]     actual;
        input [31:0]     expected;
        begin
            if (actual === expected) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] t=%0t ns | %0s | actual=0x%08h", $time, name, actual);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] t=%0t ns | %0s | actual=0x%08h expected=0x%08h", $time, name, actual, expected);
            end
        end
    endtask

    task apply_reset;
        begin
            rst_n       = 1'b0;
            cpu_addr    = 4'h0;
            cpu_wr_en   = 1'b0;
            cpu_rd_en   = 1'b0;
            cpu_wr_data = 32'h0000_0000;
            mem_rd_data = 32'h0000_0000;
            mem_ready   = 1'b1;
            dreq        = 1'b0;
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
        $timeformat(-9, 0, "", 1);
        $dumpfile("sim/dma_top.vcd");
        $dumpvars(0, tb_dma_top);

        pass_cnt = 0;
        fail_cnt = 0;

        apply_reset();

        // ============================================================
        // Test C1: Cấu hình -> start -> dreq -> REQ_BUS -> TRANSFER -> DONE
        // -> intr=1, dack xung đúng; dreq giữ cao KHÔNG retrigger
        // ============================================================
        $display("--- [Test C1: Full DMA flow + no retrigger] ---");
        cpu_write(ADDR_SRC,         32'h2000_0000);
        cpu_write(ADDR_DST,         32'h3000_0000);
        cpu_write(ADDR_LEN,         32'h0000_0010);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0013); // mode=4'h1, irq_en=1, dma_en=1
        check("C1_DMA_EN_HIGH", {31'h0, dut.w_dma_en}, 32'h0000_0001);

        // Bật dreq và giữ mức cao suốt quá trình để test chống retrigger
        @(negedge clk);
        dreq = 1'b1;

        // REQ_BUS
        @(posedge clk);
        #1;
        check("C1_STATE_REQ_BUS", {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_REQ_BUS});
        check("C1_BUS_REQ_HIGH",  {31'h0, bus_req},             32'h0000_0001);

        // Chờ bus_grant và vào TRANSFER
        wait_cnt = 0;
        while (dut.u_dma_fsm.state !== FSM_TRANSFER && wait_cnt < 20) begin
            @(posedge clk);
            #1;
            wait_cnt = wait_cnt + 1;
        end
        check("C1_STATE_TRANSFER", {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_TRANSFER});
        check("C1_START_XFER",     {31'h0, dut.w_start_transfer},32'h0000_0001);
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("C1_CTRL_BUSY1",     rd_val,                       32'h0000_0017); // mode=1, busy=1, irq_en=1, en=1

        // Chờ tới trạng thái DONE -> kiểm tra xung dack & dma_done
        wait_cnt = 0;
        while (dut.u_dma_fsm.state !== FSM_DONE && wait_cnt < 20) begin
            @(posedge clk);
            #1;
            wait_cnt = wait_cnt + 1;
        end
        check("C1_STATE_DONE",  {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_DONE});
        check("C1_DACK_PULSE",  {31'h0, dack},                32'h0000_0001);
        check("C1_DONE_PULSE",  {31'h0, dut.w_dma_done},      32'h0000_0001);
        check("C1_BUS_REQ_LOW", {31'h0, bus_req},             32'h0000_0000);

        // Ngay sau cạnh lên tiếp theo: FSM về IDLE, intr=1, dma_en=0, dack=0
        @(posedge clk);
        #1;
        check("C1_POST_DONE_IDLE",   {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_IDLE});
        check("C1_POST_DONE_INTR1",  {31'h0, intr},                32'h0000_0001);
        check("C1_POST_DONE_EN0",    {31'h0, dut.w_dma_en},        32'h0000_0000);
        check("C1_POST_DONE_DACK0",  {31'h0, dack},                32'h0000_0000);
        cpu_read(ADDR_CTRL_STATUS, rd_val);
        check("C1_CTRL_INTR1",       rd_val,                       32'h0000_001A); // mode=1, pending=1, irq_en=1

        // Giữ dreq=1 thêm 4 chu kỳ -> tuyệt đối không retrigger
        repeat (4) begin
            @(posedge clk);
            #1;
        end
        check("C1_NO_RETRIG_IDLE", {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_IDLE});
        check("C1_NO_RETRIG_EN0",  {31'h0, dut.w_dma_en},        32'h0000_0000);
        check("C1_NO_RETRIG_BREQ", {31'h0, bus_req},             32'h0000_0000);

        // Xóa intr bằng W1C (bit[3]=1 giống TV4)
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0008);
        check("C1_CLR_INTR", {31'h0, intr}, 32'h0000_0000);
        @(negedge clk);
        dreq = 1'b0;

        // ============================================================
        // Test C2: Start lần 2 chạy bình thường (kiểu ghi 32'h0000_0003 của TV4)
        // ============================================================
        $display("--- [Test C2: Second DMA start] ---");
        cpu_write(ADDR_SRC,         32'h4000_0000);
        cpu_write(ADDR_DST,         32'h5000_0000);
        cpu_write(ADDR_LEN,         32'h0000_0020);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0003); // Enable DMA + IRQ (mode=0)
        @(negedge clk);
        dreq = 1'b1;

        wait_cnt = 0;
        while (dut.u_dma_fsm.state !== FSM_DONE && wait_cnt < 30) begin
            @(posedge clk);
            #1;
            wait_cnt = wait_cnt + 1;
        end
        check("C2_DONE_DACK1", {31'h0, dack}, 32'h0000_0001);
        @(posedge clk);
        #1;
        check("C2_INTR1",      {31'h0, intr},         32'h0000_0001);
        check("C2_EN0",        {31'h0, dut.w_dma_en}, 32'h0000_0000);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0008);
        check("C2_CLR_INTR",   {31'h0, intr},         32'h0000_0000);
        @(negedge clk);
        dreq = 1'b0;

        // ============================================================
        // Test C3: dreq tới trước khi start (dma_en=0) -> FSM đứng IDLE
        // ============================================================
        $display("--- [Test C3: dreq asserted while dma_en=0] ---");
        @(negedge clk);
        dreq = 1'b1;
        repeat (5) begin
            @(posedge clk);
            #1;
        end
        check("C3_STAY_IDLE",  {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_IDLE});
        check("C3_BUS_REQ0",   {31'h0, bus_req},             32'h0000_0000);
        check("C3_DACK0",      {31'h0, dack},                32'h0000_0000);
        check("C3_INTR0",      {31'h0, intr},                32'h0000_0000);
        @(negedge clk);
        dreq = 1'b0;

        // ============================================================
        // Test C4: Reset giữa chừng khi busy=1
        // ============================================================
        $display("--- [Test C4: Reset mid-transfer when busy=1] ---");
        cpu_write(ADDR_SRC,         32'hAAAA_0000);
        cpu_write(ADDR_DST,         32'hBBBB_0000);
        cpu_write(ADDR_LEN,         32'h0000_0100);
        cpu_write(ADDR_CTRL_STATUS, 32'h0000_0073); // mode=4'h7, irq_en=1, dma_en=1
        @(negedge clk);
        dreq = 1'b1;

        wait_cnt = 0;
        while (dut.u_dma_fsm.state !== FSM_TRANSFER && wait_cnt < 20) begin
            @(posedge clk);
            #1;
            wait_cnt = wait_cnt + 1;
        end
        check("C4_IN_TRANSFER",     {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_TRANSFER});
        check("C4_BUSY_BEFORE_RST", {31'h0, dut.w_dma_busy},      32'h0000_0001);

        // Kích hoạt reset giữa lúc đang TRANSFER
        @(negedge clk);
        rst_n = 1'b0;
        dreq  = 1'b0;
        #1;
        check("C4_RST_IDLE",  {30'h0, dut.u_dma_fsm.state}, {30'h0, FSM_IDLE});
        check("C4_RST_BREQ0", {31'h0, bus_req},             32'h0000_0000);
        check("C4_RST_EN0",   {31'h0, dut.w_dma_en},        32'h0000_0000);
        check("C4_RST_INTR0", {31'h0, intr},                32'h0000_0000);
        check("C4_RST_SRC0",  dut.w_src_addr,               32'h0000_0000);
        check("C4_RST_DST0",  dut.w_dst_addr,               32'h0000_0000);
        check("C4_RST_LEN0",  dut.w_transfer_len,           32'h0000_0000);
        check("C4_RST_MODE0", {28'h0, dut.w_ctrl_mode},     32'h0000_0000);

        @(posedge clk);
        #1;
        rst_n = 1'b1;
        cpu_read(ADDR_CTRL_STATUS, rd_val); check("C4_POST_RST_CTRL", rd_val, 32'h0000_0000);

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
