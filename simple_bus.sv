// simple_bus.sv
module simple_bus (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [31:0] cpu_addr,
    input  logic [31:0] cpu_wdata,
    input  logic        cpu_valid,
    input  logic [3:0]  cpu_wstrb,
    output logic [31:0] cpu_rdata,
    output logic        cpu_ready,
    input  logic [31:0] dma_addr,
    input  logic [31:0] dma_wdata,
    input  logic        dma_valid,
    input  logic [3:0]  dma_wstrb,
    output logic [31:0] dma_rdata,
    output logic        dma_ready,
    output logic [31:0] ram_addr,
    output logic [31:0] ram_wdata,
    output logic        ram_valid,
    output logic [3:0]  ram_wstrb,
    input  logic [31:0] ram_rdata,
    input  logic        ram_ready,
    output logic [31:0] npu_addr,
    output logic [31:0] npu_wdata,
    output logic        npu_valid,
    output logic [3:0]  npu_wstrb,
    input  logic [31:0] npu_rdata,
    input  logic        npu_ready
);

    logic cpu_is_ram, cpu_is_npu;
    logic dma_is_ram, dma_is_npu;

    // Phân luồng độc lập
    assign cpu_is_ram = (cpu_addr < 32'h00004000);
    assign cpu_is_npu = ((cpu_addr >= 32'h10000000) && (cpu_addr < 32'h10001000));

    assign dma_is_ram = (dma_addr < 32'h00004000);
    assign dma_is_npu = ((dma_addr >= 32'h10000000) && (dma_addr < 32'h10001000));

    logic master_sel;
    assign master_sel = dma_valid;

    always_comb begin
        ram_valid = 1'b0; npu_valid = 1'b0;
        ram_addr  = 32'h0; ram_wdata = 32'h0; ram_wstrb = 4'b0000;
        npu_addr  = 32'h0; npu_wdata = 32'h0; npu_wstrb = 4'b0000;
        cpu_rdata = 32'h0; cpu_ready = 1'b0;
        dma_rdata = 32'h0; dma_ready = 1'b0;

        if (master_sel == 0) begin
            if (cpu_valid) begin
                if (cpu_is_ram) begin
                    ram_valid = cpu_valid;
                    ram_addr  = cpu_addr;
                    ram_wdata = cpu_wdata;
                    ram_wstrb = cpu_wstrb;
                    cpu_rdata = ram_rdata;
                    cpu_ready = ram_ready;
                end else if (cpu_is_npu) begin
                    npu_valid = cpu_valid;
                    npu_addr  = cpu_addr;
                    npu_wdata = cpu_wdata;
                    npu_wstrb = cpu_wstrb;
                    cpu_rdata = npu_rdata;
                    cpu_ready = npu_ready;
                end
            end
        end else begin
            if (dma_valid) begin
                if (dma_is_ram) begin
                    ram_valid = dma_valid;
                    ram_addr  = dma_addr;
                    ram_wdata = dma_wdata;
                    ram_wstrb = dma_wstrb;
                    dma_rdata = ram_rdata;
                    dma_ready = ram_ready;
                end else if (dma_is_npu) begin
                    npu_valid = dma_valid;
                    npu_addr  = dma_addr;
                    npu_wdata = dma_wdata;
                    npu_wstrb = dma_wstrb;
                    dma_rdata = npu_rdata;
                    dma_ready = npu_ready;
                end
            end
        end
    end
endmodule