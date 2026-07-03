// npu_regs.sv
module npu_regs (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [31:0] npu_addr,
    input  logic [31:0] npu_wdata,
    input  logic        npu_valid,
    input  logic [3:0]  npu_wstrb,
    output logic [31:0] npu_rdata,
    output logic        npu_ready,
    output logic [3:0]  opcode,
    output logic        start,
    output logic [31:0] src_addr,
    output logic [31:0] dst_addr,
    output logic [15:0] rows,
    output logic [15:0] cols,
    output logic [15:0] depth,
    input  logic        busy,
    input  logic        done,
    input  logic        error
);

    localparam CTRL_REG_ADDR   = 32'h10000000;
    localparam STATUS_REG_ADDR = 32'h10000004;
    localparam SRC_ADDR_REG    = 32'h10000008;
    localparam DST_ADDR_REG    = 32'h1000000C;
    localparam ROWS_REG        = 32'h10000010;
    localparam COLS_REG        = 32'h10000014;
    localparam DEPTH_REG       = 32'h10000018;

    logic [31:0] ctrl_reg, src_reg, dst_reg, rows_reg, cols_reg, depth_reg;
    logic [31:0] status_reg;

    assign npu_ready = npu_valid;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ctrl_reg   <= 32'h0;
            src_reg    <= 32'h0;
            dst_reg    <= 32'h0;
            rows_reg   <= 32'd16;
            cols_reg   <= 32'd16;
            depth_reg  <= 32'd16;
            status_reg <= 32'h0;
        end else begin
            // 1. Nhận lệnh mới từ CPU
            if (npu_valid && (npu_wstrb != 4'b0000)) begin
                case (npu_addr)
                    CTRL_REG_ADDR: begin
                        ctrl_reg <= npu_wdata;
                        status_reg[1] <= 1'b0; // QUAN TRỌNG: Tự động XÓA cờ DONE cũ khi CPU ra lệnh mới
                        $display("[NPU] Ghi CTRL_REG = 0x%08h", npu_wdata);
                    end
                    SRC_ADDR_REG:    src_reg   <= npu_wdata;
                    DST_ADDR_REG:    dst_reg   <= npu_wdata;
                    ROWS_REG:        rows_reg  <= npu_wdata;
                    COLS_REG:        cols_reg  <= npu_wdata;
                    DEPTH_REG:       depth_reg <= npu_wdata;
                endcase
            end
            
            // 2. Chốt cờ hoàn thành (Sticky Bit) khi phần cứng chớp xong
            else if (done) begin
                ctrl_reg <= 32'h00000000;
                status_reg[1] <= 1'b1; // QUAN TRỌNG: Giữ cứng cờ DONE ở mức 1 để Testbench đọc được
            end

            // 3. Cập nhật các trạng thái khác liên tục theo thời gian thực
            status_reg[0] <= busy;
            status_reg[2] <= error;
        end
    end

    always_comb begin
        case (npu_addr)
            CTRL_REG_ADDR:   npu_rdata = ctrl_reg;
            STATUS_REG_ADDR: npu_rdata = status_reg;
            SRC_ADDR_REG:    npu_rdata = src_reg;
            DST_ADDR_REG:    npu_rdata = dst_reg;
            ROWS_REG:        npu_rdata = rows_reg;
            COLS_REG:        npu_rdata = cols_reg;
            DEPTH_REG:       npu_rdata = depth_reg;
            default:         npu_rdata = 32'h0;
        endcase
    end

    assign opcode   = ctrl_reg[3:0];
    assign start    = ctrl_reg[4];
    assign src_addr = src_reg;
    assign dst_addr = dst_reg;
    assign rows     = rows_reg[15:0];
    assign cols     = cols_reg[15:0];
    assign depth    = depth_reg[15:0];

endmodule