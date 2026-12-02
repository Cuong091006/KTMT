`timescale 1ns/1ps

// Unit Test cho dma_fsm.v cua TV1 (TV4)
module tb_dma_fsm;
    localparam CLK_PERIOD = 10;
    localparam [1:0] IDLE = 2'b00, REQ_BUS = 2'b01, TRANSFER = 2'b10, DONE = 2'b11;

    reg clk = 0, rst_n = 0, dma_en = 0, dreq = 0, bus_grant = 0, transfer_done = 0;
    wire dma_done, dma_busy, bus_req, dack, start_transfer;
    integer pass_count = 0, fail_count = 0, step = 0;

    dma_fsm uut (
        .clk(clk), .rst_n(rst_n), .dma_en(dma_en), .dma_done(dma_done), .dma_busy(dma_busy),
        .dreq(dreq), .bus_grant(bus_grant), .bus_req(bus_req), .dack(dack),
        .transfer_done(transfer_done), .start_transfer(start_transfer)
    );

    always #(CLK_PERIOD / 2) clk = ~clk;

    task check_fsm(input [1:0] st, input br, start, dk, dn, bs, input [32*8:1] msg);
        begin
            step = step + 1;
            if ({uut.state, bus_req, start_transfer, dack, dma_done, dma_busy} === {st, br, start, dk, dn, bs}) begin
                $display("[PASS] Step %02d: %s", step, msg);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Step %02d: %s (state=%b)", step, msg, uut.state);
                fail_count = fail_count + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("dma_fsm_wave.vcd"); $dumpvars(0, tb_dma_fsm);

        #(CLK_PERIOD * 2);
        check_fsm(IDLE, 0, 0, 0, 0, 0, "Reset -> IDLE");
        @(negedge clk) rst_n = 1; #(CLK_PERIOD);
        check_fsm(IDLE, 0, 0, 0, 0, 0, "Nha reset -> IDLE");

        @(negedge clk) begin dreq = 1; dma_en = 0; end @(posedge clk) #1;
        check_fsm(IDLE, 0, 0, 0, 0, 0, "dreq=1, dma_en=0 -> Giu IDLE");

        @(negedge clk) begin dreq = 0; dma_en = 1; end @(posedge clk) #1;
        check_fsm(IDLE, 0, 0, 0, 0, 0, "dreq=0, dma_en=1 -> Giu IDLE");

        @(negedge clk) begin dreq = 1; dma_en = 1; end @(posedge clk) #1;
        check_fsm(REQ_BUS, 1, 0, 0, 0, 1, "Du dieu kien -> REQ_BUS");

        repeat (3) @(posedge clk); #1;
        check_fsm(REQ_BUS, 1, 0, 0, 0, 1, "Cho grant -> Giu REQ_BUS");

        @(negedge clk) bus_grant = 1; @(posedge clk) #1;
        check_fsm(TRANSFER, 1, 1, 0, 0, 1, "bus_grant=1 -> TRANSFER");

        repeat (4) @(posedge clk); #1;
        check_fsm(TRANSFER, 1, 1, 0, 0, 1, "Dang truyen -> TRANSFER");

        @(negedge clk) transfer_done = 1; @(posedge clk) #1;
        check_fsm(DONE, 0, 0, 1, 1, 1, "transfer_done=1 -> DONE");

        @(negedge clk) begin dreq = 0; dma_en = 0; bus_grant = 0; transfer_done = 0; end
        @(posedge clk) #1;
        check_fsm(IDLE, 0, 0, 0, 0, 0, "Sau DONE -> Ve IDLE");

        @(negedge clk) begin dreq = 1; dma_en = 1; bus_grant = 1; end
        repeat (2) @(posedge clk);
        #3; rst_n = 0; #1;
        check_fsm(IDLE, 0, 0, 0, 0, 0, "Async Reset -> Ve IDLE");

        $display("\n=== KET QUA FSM: %0d/%0d PASS (FAIL: %0d) ===", pass_count, step, fail_count);
        #(CLK_PERIOD * 2); $finish;
    end
endmodule
