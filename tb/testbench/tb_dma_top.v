`timescale 1ns/1ps

// Testbench he thong cho DMA Controller (TV4)
module tb_dma_top;
    localparam CLK_PERIOD = 10;

    reg clk = 0, rst_n = 0, cpu_wr_en = 0, cpu_rd_en = 0, dreq = 0;
    reg [3:0] cpu_addr = 0;
    reg [31:0] cpu_wr_data = 0, rdata_tmp;
    wire [31:0] cpu_rd_data, mem_addr, mem_wr_data, mem_rd_data;
    wire intr, bus_req, bus_grant, mem_wr_en, mem_rd_en, mem_ready, dack;
    integer test_count = 0, pass_count = 0, fail_count = 0;
    reg verify_ok, intr_ok;

    dma_controller u_dma_top (
        .clk(clk), .rst_n(rst_n),
        .cpu_addr(cpu_addr), .cpu_wr_en(cpu_wr_en), .cpu_rd_en(cpu_rd_en),
        .cpu_wr_data(cpu_wr_data), .cpu_rd_data(cpu_rd_data), .intr(intr),
        .bus_req(bus_req), .bus_grant(bus_grant),
        .mem_addr(mem_addr), .mem_wr_en(mem_wr_en), .mem_rd_en(mem_rd_en),
        .mem_wr_data(mem_wr_data), .mem_rd_data(mem_rd_data), .mem_ready(mem_ready),
        .dreq(dreq), .dack(dack)
    );

    dummy_ram u_dummy_ram (
        .clk(clk), .rst_n(rst_n),
        .mem_addr(mem_addr), .mem_wr_en(mem_wr_en), .mem_rd_en(mem_rd_en),
        .mem_wr_data(mem_wr_data), .mem_rd_data(mem_rd_data), .mem_ready(mem_ready)
    );

    dummy_arbiter u_dummy_arbiter (
        .clk(clk), .rst_n(rst_n), .bus_req(bus_req), .bus_grant(bus_grant)
    );

    always #(CLK_PERIOD / 2) clk = ~clk;

    task cpu_write(input [3:0] addr, input [31:0] data);
        begin
            @(posedge clk); cpu_addr <= addr; cpu_wr_data <= data; cpu_wr_en <= 1;
            @(posedge clk); cpu_wr_en <= 0;
        end
    endtask

    task cpu_read(input [3:0] addr, output [31:0] data);
        begin
            @(posedge clk); cpu_addr <= addr; cpu_rd_en <= 1;
            @(posedge clk); #1; data = cpu_rd_data; cpu_rd_en <= 0;
        end
    endtask

    task wait_intr(input integer max_cyc, output reg ok);
        integer i;
        begin
            ok = 0;
            for (i = 0; i < max_cyc; i = i + 1) begin
                @(posedge clk);
                if (intr) begin ok = 1; disable wait_intr; end
            end
        end
    endtask

    task run_xfer(input [31:0] src, dst, pat, input integer len, input [32*8:1] name);
        begin
            test_count = test_count + 1;
            u_dummy_ram.load_pattern(src, len, pat);
            cpu_write(4'h0, src); cpu_write(4'h4, dst);
            cpu_write(4'h8, len); cpu_write(4'hC, 32'h3); // dma_en=1, irq_en=1
            @(posedge clk); dreq <= 1;
            wait_intr(500, intr_ok);
            if (dack) @(posedge clk) dreq <= 0;
            u_dummy_ram.verify_transfer(src, dst, len, verify_ok);
            if (intr_ok && verify_ok) begin
                $display("[PASS] TEST %0d: %s", test_count, name);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] TEST %0d: %s (intr=%b, verify=%b)", test_count, name, intr_ok, verify_ok);
                fail_count = fail_count + 1;
            end
            cpu_write(4'hC, 32'h8); // W1C xoa co ngat
            #20;
        end
    endtask

    initial begin
        $dumpfile("dma_top_wave.vcd"); $dumpvars(0, tb_dma_top);
        #(CLK_PERIOD * 3); rst_n = 1; #(CLK_PERIOD * 2);

        // TEST 1: Doc/Ghi thanh ghi cau hinh (TV2)
        test_count = test_count + 1;
        cpu_write(4'h0, 32'h0000_0100);
        cpu_read(4'h0, rdata_tmp);
        if (rdata_tmp === 32'h0000_0100) begin
            $display("[PASS] TEST 1: Doc/Ghi thanh ghi SRC"); pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST 1: SRC=0x%08h", rdata_tmp); fail_count = fail_count + 1;
        end

        // TEST 2 & 3: Truyen don 1 Word va Burst 8 Words
        run_xfer(32'h0010, 32'h0080, 32'hCAFE_0001, 1, "Truyen DMA don 1 Word");
        run_xfer(32'h0100, 32'h0200, 32'h55AA_0000, 8, "Truyen DMA Burst 8 Words");

        // TEST 4: Reset he thong
        test_count = test_count + 1;
        rst_n = 0; #(CLK_PERIOD * 2); rst_n = 1; #(CLK_PERIOD);
        cpu_read(4'h0, rdata_tmp);
        if (rdata_tmp === 0 && intr === 0) begin
            $display("[PASS] TEST 4: Reset thanh ghi & intr ve 0"); pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] TEST 4: SRC=0x%08h, intr=%b", rdata_tmp, intr); fail_count = fail_count + 1;
        end

        $display("\n=== KET QUA: %0d/%0d PASS (FAIL: %0d) ===", pass_count, test_count, fail_count);
        #(CLK_PERIOD * 5); $finish;
    end
endmodule
