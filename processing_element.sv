module processing_element #(
    parameter DATA_WIDTH = 16
)(
    input  logic                    clk,
    input  logic                    rst_n,
    input  logic                    en,
    input  logic                    clear_acc,
    input  logic [DATA_WIDTH-1:0]   ifmap_in,
    input  logic [DATA_WIDTH-1:0]   weight_in,
    output logic [DATA_WIDTH-1:0]   ifmap_out,
    output logic [DATA_WIDTH-1:0]   weight_out,
    output logic [31:0]             psum_out
);
    logic [DATA_WIDTH-1:0]  ifmap_reg;
    logic [DATA_WIDTH-1:0]  weight_reg;
    logic [31:0]            acc_reg;
    logic [31:0]            mult_result; 
    
    assign mult_result = ifmap_reg * weight_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ifmap_reg  <= 0;
            weight_reg <= 0;
            acc_reg    <= 0;
        end else if (clear_acc) begin   // [ĐÃ SỬA]: Đưa clear_acc ra ngoài, ngang hàng ưu tiên
            acc_reg    <= 0;
        end else if (en) begin
            ifmap_reg  <= ifmap_in;
            weight_reg <= weight_in;
            acc_reg    <= acc_reg + mult_result;
        end
    end

    always_comb begin
        if (en) begin
            ifmap_out = ifmap_reg;
            weight_out = weight_reg;
        end else begin
            ifmap_out = 0;
            weight_out = 0;
        end
        psum_out = acc_reg;
    end
endmodule