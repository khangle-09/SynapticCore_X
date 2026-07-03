// synaptic_core_top.sv
// synaptic_core_top.sv
`timescale 1ns / 1ps

module synaptic_core_top (
    input  logic        clk,
    input  logic        rst_n,
    
    // Bỏ hết các cổng cpu_* cũ, chỉ giữ lại các chân trạng thái để test hoặc nối ra LED
    output logic        npu_busy,
    output logic        npu_done,
    output logic        npu_error
);

    // ============================================================
    // CHỖ SỬA MỚI: CHUYỂN CÁC CHÂN CPU THÀNH ĐƯỜNG DÂY NỘI BỘ (WIRES)
    // ============================================================
    logic [31:0] cpu_addr;
    logic [31:0] cpu_wdata;
    logic        cpu_valid;
    logic [3:0]  cpu_wstrb;
    logic [31:0] cpu_rdata;
    logic        cpu_ready;

    // Các đường dây nội bộ khác của hệ thống giữ nguyên...
    logic [31:0] ram_addr, ram_wdata, ram_rdata;
    logic        ram_valid, ram_ready;
    logic [3:0]  ram_wstrb;

    logic [31:0] npu_addr, npu_wdata, npu_rdata;
    logic        npu_valid, npu_ready;
    logic [3:0]  npu_wstrb;

    logic        dma_req, dma_we;
    logic [31:0] dma_addr, dma_wdata, dma_rdata;
    logic        dma_ready;

    logic [3:0]  opcode;
    logic        start;
    logic [31:0] src_addr, dst_addr;
    logic [15:0] rows, cols, depth;

    // ============================================================
    // CHỖ SỬA MỚI: INSTANTIATE (KHỞI TẠO) CPU PICORV32 NGAY TẠI ĐÂY
    // ============================================================
    picorv32 #(
        .ENABLE_COUNTERS(1),
        .ENABLE_REGS_16_31(1)
    ) cpu_core_inst (
        .clk        (clk),
        .resetn     (rst_n),       // Nối chung chân reset với hệ thống
        .mem_valid  (cpu_valid),   // Nối vào đường dây nội bộ vừa khai báo ở trên
        .mem_ready  (cpu_ready),
        .mem_addr   (cpu_addr),
        .mem_wdata  (cpu_wdata),
        .mem_wstrb  (cpu_wstrb),
        .mem_rdata  (cpu_rdata),
        .irq        (32'b0)        // Không dùng ngắt thì nối đất
    );
    
  

    // ============================================================
    // 1. RAM – luôn sẵn sàng (cho mô phỏng)
    // ============================================================
    assign ram_ready = 1'b1;

    // ============================================================
    // 2. NPU – luôn sẵn sàng (cho mô phỏng)
    // ============================================================
    //assign npu_ready = 1'b1;

    // ============================================================
    // 3. Simple Bus Arbiter
    // ============================================================
    simple_bus bus_inst (
        .clk        (clk),
        .rst_n      (rst_n),
        .cpu_addr   (cpu_addr),
        .cpu_wdata  (cpu_wdata),
        .cpu_valid  (cpu_valid),
        .cpu_wstrb  (cpu_wstrb),
        .cpu_rdata  (cpu_rdata),
        .cpu_ready  (cpu_ready),
        .dma_addr   (dma_addr),
        .dma_wdata  (dma_wdata),
        .dma_valid  (dma_req),
        .dma_wstrb  ({4{dma_we}}),
        .dma_rdata  (dma_rdata),
        .dma_ready  (dma_ready),
        .ram_addr   (ram_addr),
        .ram_wdata  (ram_wdata),
        .ram_valid  (ram_valid),
        .ram_wstrb  (ram_wstrb),
        .ram_rdata  (ram_rdata),
        .ram_ready  (ram_ready),
        .npu_addr   (npu_addr),
        .npu_wdata  (npu_wdata),
        .npu_valid  (npu_valid),
        .npu_wstrb  (npu_wstrb),
        .npu_rdata  (npu_rdata),
        .npu_ready  (npu_ready)
    );

    // ============================================================
    // 4. NPU Registers
    // ============================================================
    npu_regs regs_inst (
        .clk        (clk),
        .rst_n      (rst_n),
        .npu_addr   (npu_addr),
        .npu_wdata  (npu_wdata),
        .npu_valid  (npu_valid),
        .npu_wstrb  (npu_wstrb),
        .npu_rdata  (npu_rdata),
        .npu_ready  (npu_ready),
        .opcode     (opcode),
        .start      (start),
        .src_addr   (src_addr),
        .dst_addr   (dst_addr),
        .rows       (rows),
        .cols       (cols),
        .depth      (depth),
        .busy       (busy),
        .done       (done),
        .error      (error)
    );

    // ============================================================
    // 5. Neural Engine Tile
    // ============================================================
    neural_engine_tile #(
        .N(4), .DATA_WIDTH(16), .ADDR_WIDTH(32), .SCRATCHPAD_SIZE(8192)
    ) tile_inst (
        .clk        (clk),
        .rst_n      (rst_n),
        .opcode     (opcode),
        .start      (start),
        .src_addr   (src_addr),
        .dst_addr   (dst_addr),
        .rows       (rows),
        .cols       (cols),
        .depth      (depth),
        .busy       (busy),
        .done       (done),
        .error      (error),
        .bus_req    (dma_req),
        .bus_we     (dma_we),
        .bus_addr   (dma_addr),
        .bus_wdata  (dma_wdata),
        .bus_rdata  (dma_rdata),
        .bus_ready  (ram_ready)
    );

    // ============================================================
    // 6. RAM 16KB (BRAM 32-bit Synthesizable + Smart Bus Adapter)
    // ============================================================
    // Ép Vivado dùng Block RAM
    (* ram_style = "block" *) logic [31:0] ram_mem [0:4095];
    logic [7:0] temp_mem [0:16383]; // Mảng tạm để hứng file hex

    initial begin
        // NHỚ ĐỔI LẠI ĐƯỜNG DẪN TUYỆT ĐỐI CỦA BẠN (Dùng gạch chéo xuôi / )
        $readmemh("C:/NPU_Project/rtl/SynapticCore_X/firmware.hex", temp_mem);
        
        for (int i = 0; i < 4096; i++) begin
            ram_mem[i] = {temp_mem[i*4+3], temp_mem[i*4+2], temp_mem[i*4+1], temp_mem[i*4]};
        end
        $display("----> [SYSTEM] NAP FIRMWARE THANH CONG (BRAM 32-BIT) <----");
    end

    wire [11:0] word_addr = ram_addr[13:2];

    // --- MẠCH ADAPTER: XỬ LÝ LỆCH KHOẢNG TRỐNG BYTE CHO DMA ---
    logic [3:0]  actual_wstrb;
    logic [31:0] actual_wdata;

    always_comb begin
        if (dma_req) begin
            if (ram_addr[1] == 1'b0) begin
                actual_wstrb = {2'b00, ram_wstrb[1:0]};
                actual_wdata = ram_wdata;
            end else begin
                actual_wstrb = {ram_wstrb[1:0], 2'b00};
                actual_wdata = {ram_wdata[15:0], 16'b0};
            end
        end else begin
            actual_wstrb = ram_wstrb;
            actual_wdata = ram_wdata;
        end
    end

    // =======================================================
    // KHỐI 1: BỘ NHỚ THUẦN TÚY (KHÔNG CÓ RESET)
    // =======================================================
    logic [31:0] ram_rdata_raw;

    always_ff @(posedge clk) begin
        if (ram_valid && !ram_ready_reg) begin
            // Ghi dữ liệu hỗ trợ Byte-Enable chuẩn BRAM
            if (actual_wstrb[0]) ram_mem[word_addr][7:0]   <= actual_wdata[7:0];
            if (actual_wstrb[1]) ram_mem[word_addr][15:8]  <= actual_wdata[15:8];
            if (actual_wstrb[2]) ram_mem[word_addr][23:16] <= actual_wdata[23:16];
            if (actual_wstrb[3]) ram_mem[word_addr][31:24] <= actual_wdata[31:24];
            
            // Đọc dữ liệu ra
            ram_rdata_raw <= ram_mem[word_addr];
        end
    end

    // =======================================================
    // KHỐI 2: ĐIỀU KHIỂN CỜ GIAO TIẾP (CÓ RESET)
    // =======================================================
    logic ram_ready_reg;
    logic addr_bit1_reg;

    assign ram_ready = ram_ready_reg;
    assign ram_rdata = addr_bit1_reg ? {16'b0, ram_rdata_raw[31:16]} : ram_rdata_raw;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ram_ready_reg <= 1'b0;
            addr_bit1_reg <= 1'b0;
        end else begin
            if (ram_valid && !ram_ready_reg) begin
                ram_ready_reg <= 1'b1;
                addr_bit1_reg <= ram_addr[1];
            end else begin
                ram_ready_reg <= 1'b0;
            end
        end
    end

    // ============================================================
    // 7. Output status
    // ============================================================
    assign npu_busy  = busy;
    assign npu_done  = done;
    assign npu_error = error;

endmodule
