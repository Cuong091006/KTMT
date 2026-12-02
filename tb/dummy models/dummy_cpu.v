`timescale 1ns/1ps

// Mo hinh CPU gia lap (TV4)
module dummy_cpu (
    input  wire        clk,
    input  wire        rst_n,
    output reg  [3:0]  cpu_addr,
    output reg         cpu_wr_en,
    output reg         cpu_rd_en,
    output reg  [31:0] cpu_wr_data,
    input  wire [31:0] cpu_rd_data,
    input  wire        intr
);

    initial begin
        cpu_addr = 0; cpu_wr_en = 0; cpu_rd_en = 0; cpu_wr_data = 0;
    end

    task write_reg(input [3:0] reg_offset, input [31:0] wdata);
        begin
            @(posedge clk);
            cpu_addr <= reg_offset; cpu_wr_data <= wdata; cpu_wr_en <= 1; cpu_rd_en <= 0;
            @(posedge clk);
            cpu_wr_en <= 0;
        end
    endtask

    task read_reg(input [3:0] reg_offset, output [31:0] rdata);
        begin
            @(posedge clk);
            cpu_addr <= reg_offset; cpu_rd_en <= 1; cpu_wr_en <= 0;
            @(posedge clk);
            #1; rdata = cpu_rd_data; cpu_rd_en <= 0;
        end
    endtask

    task config_channel(input [31:0] src, dst, len, ctrl);
        begin
            write_reg(4'h0, src);
            write_reg(4'h4, dst);
            write_reg(4'h8, len);
            write_reg(4'hC, ctrl);
        end
    endtask

    task wait_for_intr(input integer timeout_cycles, output reg timed_out);
        integer count;
        begin
            timed_out = 0; count = 0;
            while (!intr && count < timeout_cycles) begin
                @(posedge clk); count = count + 1;
            end
            if (!intr) timed_out = 1;
        end
    endtask

endmodule
