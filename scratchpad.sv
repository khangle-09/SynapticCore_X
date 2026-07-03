// scratchpad.sv
// Dual-port SRAM 8KB (16-bit data width)
module scratchpad #(
    parameter SIZE_BYTES = 8192,
    parameter DATA_WIDTH = 16,
    parameter ADDR_WIDTH = 32
)(
    input  logic                     clk,
    // Cổng A – MAC/Neural engine
    input  logic                     we_a,
    input  logic [ADDR_WIDTH-1:0]    addr_a,
    input  logic [DATA_WIDTH-1:0]    din_a,
    output logic [DATA_WIDTH-1:0]    dout_a,
    // Cổng B – DMA
    input  logic                     we_b,
    input  logic [ADDR_WIDTH-1:0]    addr_b,
    input  logic [DATA_WIDTH-1:0]    din_b,
    output logic [DATA_WIDTH-1:0]    dout_b
);
    localparam NUM_WORDS = SIZE_BYTES / (DATA_WIDTH/8);
    logic [DATA_WIDTH-1:0] mem [0:NUM_WORDS-1];
    
    always_ff @(posedge clk) begin
        if (we_a) mem[addr_a[ADDR_WIDTH-1:1]] <= din_a;
        dout_a <= mem[addr_a[ADDR_WIDTH-1:1]];
    end
    always_ff @(posedge clk) begin
        if (we_b) mem[addr_b[ADDR_WIDTH-1:1]] <= din_b;
        dout_b <= mem[addr_b[ADDR_WIDTH-1:1]];
    end
endmodule
