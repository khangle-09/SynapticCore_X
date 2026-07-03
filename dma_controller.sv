// dma_controller.sv
module dma_controller #(
    parameter DATA_WIDTH = 16,
    parameter ADDR_WIDTH = 32
)(
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic                     start,
    input  logic                     read_not_write,
    input  logic [ADDR_WIDTH-1:0]    ddr_addr,
    input  logic [ADDR_WIDTH-1:0]    scratchpad_addr,
    input  logic [31:0]              transfer_bytes,
    output logic                     busy,
    output logic                     done,
    output logic                     bus_req,
    output logic                     bus_we,
    output logic [ADDR_WIDTH-1:0]    bus_addr,
    output logic [31:0]              bus_wdata,
    input  logic [31:0]              bus_rdata,
    input  logic                     bus_ready,
    output logic                     spad_we,
    output logic [ADDR_WIDTH-1:0]    spad_addr,
    output logic [DATA_WIDTH-1:0]    spad_wdata,
    input  logic [DATA_WIDTH-1:0]    spad_rdata
);
    typedef enum { IDLE, READ_BUS, WRITE_SPAD, READ_SPAD, WRITE_BUS, WAIT_DONE } state_t;
    state_t state;
    logic [31:0] bytes_remaining;
    logic [ADDR_WIDTH-1:0] cur_ddr_addr, cur_spad_addr;
    
    logic [31:0] bus_rdata_reg; 
    logic is_read; // FIX LỖI 2: Dùng biến này để chốt (latch) lệnh đọc/ghi
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            busy <= 0; done <= 0; bus_req <= 0; spad_we <= 0; bytes_remaining <= 0;
            is_read <= 0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 0; // FIX LỖI 1: Xóa cờ done ngay lập tức để tránh báo cáo láo
                    
                    if (start) begin
                        busy <= 1;
                        bytes_remaining <= transfer_bytes;
                        cur_ddr_addr <= ddr_addr;
                        cur_spad_addr <= scratchpad_addr;
                        is_read <= read_not_write; // Chốt lệnh vào đầu chu kỳ
                        
                        $display("[DMA] Bắt đầu truyền %d bytes...", transfer_bytes);
                        if (read_not_write) state <= READ_BUS;
                        else state <= READ_SPAD;
                    end
                end
                READ_BUS: begin
                    bus_req <= 1; bus_we <= 0; bus_addr <= cur_ddr_addr;
                    if (bus_ready) begin
                        bus_rdata_reg <= bus_rdata; // Fix lỗi tàng hình RAM lần trước
                        bus_req <= 0;
                        state <= WRITE_SPAD;
                    end
                end
                WRITE_SPAD: begin
                    spad_we <= 1; spad_addr <= cur_spad_addr;
                    spad_wdata <= bus_rdata_reg[DATA_WIDTH-1:0];
                    state <= WAIT_DONE;
                end
                READ_SPAD: begin
                    spad_we <= 0; spad_addr <= cur_spad_addr;
                    state <= WRITE_BUS;
                end
                WRITE_BUS: begin
                    bus_req <= 1; bus_we <= 1; bus_addr <= cur_ddr_addr;
                    bus_wdata <= {16'b0, spad_rdata};
                    if (bus_ready) begin
                        bus_req <= 0;
                        state <= WAIT_DONE;
                    end
                end
                WAIT_DONE: begin
                    spad_we <= 0; bus_req <= 0;
                    cur_ddr_addr <= cur_ddr_addr + (DATA_WIDTH/8);
                    cur_spad_addr <= cur_spad_addr + (DATA_WIDTH/8);
                    bytes_remaining <= bytes_remaining - (DATA_WIDTH/8);
                    
                    if (bytes_remaining == (DATA_WIDTH/8)) begin
                        busy <= 0; done <= 1; 
                        $display("[DMA] HOÀN TẤT TRUYỀN DỮ LIỆU!");
                        state <= IDLE;
                    end else begin
                        // Sử dụng biến chốt is_read thay vì read_not_write
                        if (is_read) state <= READ_BUS;
                        else state <= READ_SPAD;
                    end
                end
            endcase
        end
    end
endmodule