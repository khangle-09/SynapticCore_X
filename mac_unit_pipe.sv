// mac_unit_pipe.sv
// 2-stage pipelined multiply-accumulate unit
module mac_unit_pipe #(
    parameter DATA_WIDTH = 16
)(
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic                     en,
    input  logic                     clear,
    input  logic [DATA_WIDTH-1:0]    a,
    input  logic [DATA_WIDTH-1:0]    b,
    output logic [2*DATA_WIDTH-1:0]  acc_out
);
    // Stage 1: multiply
    logic [2*DATA_WIDTH-1:0] mult_reg;
    logic [2*DATA_WIDTH-1:0] mult_result;
    assign mult_result = a * b;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) mult_reg <= 0;
        else if (en) mult_reg <= mult_result;
    end

    // Stage 2: accumulate
    logic [2*DATA_WIDTH-1:0] acc_reg;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) acc_reg <= 0;
        else if (clear) acc_reg <= 0;
        else if (en) acc_reg <= acc_reg + mult_reg;
    end

    assign acc_out = acc_reg;
endmodule
