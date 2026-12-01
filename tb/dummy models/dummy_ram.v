`timescale 1ns/1ps

//=============================================================================
// Module: dummy_ram (TV4 - Mo hinh RAM gia lap 4KB ho tro do tre)
//=============================================================================
module dummy_ram #(
    parameter ADDR_WIDTH    = 32,
    parameter DATA_WIDTH    = 32,
    parameter MEM_DEPTH     = 1024,
    parameter READ_LATENCY  = 1,
    parameter WRITE_LATENCY = 1
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire [ADDR_WIDTH-1:0] mem_addr,
    input  wire                  mem_wr_en,
    input  wire                  mem_rd_en,
    input  wire [DATA_WIDTH-1:0] mem_wr_data,
    output reg  [DATA_WIDTH-1:0] mem_rd_data,
    output reg                   mem_ready
);

    reg [DATA_WIDTH-1:0] mem_array [0:MEM_DEPTH-1];
    wire [$clog2(MEM_DEPTH)-1:0] word_addr = mem_addr[$clog2(MEM_DEPTH)+1:2];

    reg [3:0] latency_cnt;
    reg       busy;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_rd_data <= {DATA_WIDTH{1'b0}};
            mem_ready   <= 1'b0;
            latency_cnt <= 4'd0;
            busy        <= 1'b0;
        end else begin
            mem_ready <= 1'b0;

            if (mem_wr_en) begin
                if (WRITE_LATENCY == 0 || (busy && latency_cnt == 0)) begin
                    mem_array[word_addr] <= mem_wr_data;
                    mem_ready <= 1'b1; busy <= 1'b0;
                    $display("[RAM GHI] Addr=0x%08h | Data=0x%08h @ %0t", mem_addr, mem_wr_data, $time);
                end else if (!busy) begin
                    busy <= 1'b1; latency_cnt <= WRITE_LATENCY - 1;
                end else begin
                    latency_cnt <= latency_cnt - 1;
                end
            end else if (mem_rd_en) begin
                if (READ_LATENCY == 0 || (busy && latency_cnt == 0)) begin
                    mem_rd_data <= mem_array[word_addr];
                    mem_ready <= 1'b1; busy <= 1'b0;
                    $display("[RAM DOC] Addr=0x%08h | Data=0x%08h @ %0t", mem_addr, mem_array[word_addr], $time);
                end else if (!busy) begin
                    busy <= 1'b1; latency_cnt <= READ_LATENCY - 1;
                end else begin
                    latency_cnt <= latency_cnt - 1;
                end
            end else begin
                busy <= 1'b0; latency_cnt <= 4'd0;
            end
        end
    end

    task load_pattern(input [ADDR_WIDTH-1:0] start_addr, input integer count, input [DATA_WIDTH-1:0] base);
        integer i, idx;
        begin
            idx = start_addr[$clog2(MEM_DEPTH)+1:2];
            for (i = 0; i < count; i = i + 1) mem_array[idx + i] = base + i;
        end
    endtask

    task verify_transfer(input [ADDR_WIDTH-1:0] src, input [ADDR_WIDTH-1:0] dst, input integer count, output reg ok);
        integer i, s_idx, d_idx;
        begin
            ok = 1'b1;
            s_idx = src[$clog2(MEM_DEPTH)+1:2];
            d_idx = dst[$clog2(MEM_DEPTH)+1:2];
            for (i = 0; i < count; i = i + 1) begin
                if (mem_array[d_idx + i] !== mem_array[s_idx + i]) begin
                    $display("[SAI] Word %0d: SRC=0x%08h != DST=0x%08h", i, mem_array[s_idx + i], mem_array[d_idx + i]);
                    ok = 1'b0;
                end
            end
        end
    endtask

endmodule
