// neural_engine_tile.sv
// NPU Tile - Kiến trúc 1-Block FSM (Đã sửa lỗi Treo máy & Căn chỉnh bộ nhớ)

module neural_engine_tile #(
    parameter N = 4,
    parameter DATA_WIDTH = 16,
    parameter ADDR_WIDTH = 32,
    parameter SCRATCHPAD_SIZE = 8192
)(
    input  logic                     clk,
    input  logic                     rst_n,
    
    // Control from npu_regs
    input  logic [3:0]               opcode,
    input  logic                     start,
    input  logic [ADDR_WIDTH-1:0]    src_addr,
    input  logic [ADDR_WIDTH-1:0]    dst_addr,
    input  logic [15:0]              rows,
    input  logic [15:0]              cols,
    input  logic [15:0]              depth,
    
    // Status outputs
    output logic                     busy,
    output logic                     done,
    output logic                     error,
    
    // Bus master for DMA
    output logic                     bus_req,
    output logic                     bus_we,
    output logic [ADDR_WIDTH-1:0]    bus_addr,
    output logic [31:0]              bus_wdata,
    input  logic [31:0]              bus_rdata,
    input  logic                     bus_ready
);

    // Internal signals
    logic                     spad_we_a, spad_we_b;
    logic [ADDR_WIDTH-1:0]    spad_addr_a, spad_addr_b;
    logic [DATA_WIDTH-1:0]    spad_din_a, spad_din_b;
    logic [DATA_WIDTH-1:0]    spad_dout_a, spad_dout_b;
    
    logic                     dma_start, dma_read_not_write, dma_done, dma_busy;
    logic [ADDR_WIDTH-1:0]    dma_ddr_addr, dma_spad_addr;
    logic [31:0]              dma_transfer_bytes;

    logic [DATA_WIDTH-1:0]    row_ifmap_in [0:N-1];
    logic [DATA_WIDTH-1:0]    col_weight_in [0:N-1];
    logic [31:0]              tile_psum_out [0:N-1][0:N-1];
    logic                     tile_en, tile_clear, tile_done;

    logic [15:0]              gemm_i, gemm_j, gemm_k;
    logic [3:0]               gemm_load_cnt;
    logic [DATA_WIDTH-1:0]    a_buffer [0:N-1];
    logic [DATA_WIDTH-1:0]    b_buffer [0:N-1];

    // ============================================================
    // 1. Scratchpad Memory
    // ============================================================
    scratchpad #(
        .SIZE_BYTES(SCRATCHPAD_SIZE),
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) spad (
        .clk(clk),
        .we_a(spad_we_a), .addr_a(spad_addr_a), .din_a(spad_din_a), .dout_a(spad_dout_a),
        .we_b(spad_we_b), .addr_b(spad_addr_b), .din_b(spad_din_b), .dout_b(spad_dout_b)
    );

    // ============================================================
    // 2. DMA Controller
    // ============================================================
    dma_controller #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dma (
        .clk(clk), .rst_n(rst_n),
        .start(dma_start), .read_not_write(dma_read_not_write),
        .ddr_addr(dma_ddr_addr), .scratchpad_addr(dma_spad_addr),
        .transfer_bytes(dma_transfer_bytes),
        .busy(dma_busy), .done(dma_done),
        .bus_req(bus_req), .bus_we(bus_we), .bus_addr(bus_addr),
        .bus_wdata(bus_wdata), .bus_rdata(bus_rdata), .bus_ready(bus_ready),
        .spad_we(spad_we_b), .spad_addr(spad_addr_b),
        .spad_wdata(spad_din_b), .spad_rdata(spad_dout_b)
    );

    // ============================================================
    // 3. Systolic Array (Mảng PE)
    // ============================================================
    logic [DATA_WIDTH-1:0] ifmap_connect [0:N-1][0:N];
    logic [DATA_WIDTH-1:0] weight_connect [0:N][0:N-1];
    genvar i, j;
    generate
        for (i = 0; i < N; i++) begin : gen_connect_inputs
            assign ifmap_connect[i][0] = row_ifmap_in[i];
            assign weight_connect[0][i] = col_weight_in[i];
        end
        for (i = 0; i < N; i++) begin : gen_pe_row
            for (j = 0; j < N; j++) begin : gen_pe_col
                processing_element pe (
                    .clk(clk), .rst_n(rst_n),
                    .en(tile_en), .clear_acc(tile_clear),
                    .ifmap_in(ifmap_connect[i][j]),
                    .weight_in(weight_connect[i][j]),
                    .ifmap_out(ifmap_connect[i][j+1]),
                    .weight_out(weight_connect[i+1][j]),
                    .psum_out(tile_psum_out[i][j])
                );
            end
        end
    endgenerate

    // ============================================================
    // 4. Pulse Generator: Tín hiệu báo xong 1 Tile
    // ============================================================
    logic [4:0] cycle_counter;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_counter <= 0;
            tile_done <= 0;
        end else if (tile_clear) begin
            cycle_counter <= 0;
            tile_done <= 0;
        end else if (tile_en) begin
            if (cycle_counter < 2*N) begin
                cycle_counter <= cycle_counter + 1;
                if (cycle_counter == 2*N - 1) tile_done <= 1;
                else tile_done <= 0;
            end else begin
                tile_done <= 0;
            end
        end else begin
            // CHÌA KHÓA SỬA LỖI TREO MÁY NẰM Ở ĐÂY:
            // Cần phải xóa bộ đếm về 0 khi nhả Enable, để chu kỳ tính K tiếp theo
            // cycle_counter được đếm lại từ đầu!
            cycle_counter <= 0;
            tile_done <= 0;
        end
    end

    // ============================================================
    // 5. Single-Block FSM (Loại bỏ hoàn toàn Multiple Drivers)
    // ============================================================
    typedef enum logic [3:0] {
        IDLE, DECODE,
        LOAD_WAIT_DMA, STORE_WAIT_DMA,
        LOAD_W_REQ, LOAD_W_WAIT, LOAD_W_SAVE,
        LOAD_I_REQ, LOAD_I_WAIT, LOAD_I_SAVE,
        COMPUTE_GEMM, GEMM_STORE, GEMM_NEXT, ERROR_STATE
    } state_t;
    
    state_t state;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            busy <= 0; done <= 0; error <= 0;
            gemm_i <= 0; gemm_j <= 0; gemm_k <= 0;
            gemm_load_cnt <= 0;
            dma_start <= 0; tile_en <= 0; tile_clear <= 0; spad_we_a <= 0;
            for (int x=0; x<N; x++) begin
                a_buffer[x] <= 0; b_buffer[x] <= 0;
            end
        end else begin
            // Xóa xung Pulse (Tránh kích hoạt liên tục)
            dma_start <= 0; tile_clear <= 0; spad_we_a <= 0;

            case (state)
                IDLE: begin
                    done <= 0; error <= 0;
                    if (start) begin
                        busy <= 1;
                        state <= DECODE;
                    end else begin
                        busy <= 0;
                    end
                end

                DECODE: begin
                    case (opcode)
                        4'h5: begin // LOAD
                            dma_start <= 1;
                            state <= LOAD_WAIT_DMA;
                        end
                        4'h6: begin // STORE
                            dma_start <= 1;
                            state <= STORE_WAIT_DMA;
                        end
                        4'h1: begin // GEMM
                            gemm_i <= 0; gemm_j <= 0; gemm_k <= 0;
                            gemm_load_cnt <= 0;
                            tile_clear <= 1; // Xóa sạch tàn dư lần nhân trước
                            state <= LOAD_W_REQ;
                        end
                        default: state <= ERROR_STATE;
                    endcase
                end

                LOAD_WAIT_DMA, STORE_WAIT_DMA: begin
                    if (dma_done) begin
                        done <= 1; busy <= 0; state <= IDLE;
                    end
                end

                // --- NẠP TRỌNG SỐ (WEIGHTS) VÀO BUFFER B ---
                LOAD_W_REQ:  state <= LOAD_W_WAIT; // Đưa địa chỉ ra SPAD
                LOAD_W_WAIT: state <= LOAD_W_SAVE; // Chờ SPAD trả dữ liệu
                LOAD_W_SAVE: begin
                    b_buffer[gemm_load_cnt] <= spad_dout_a;
                    if (gemm_load_cnt == N - 1) begin
                        gemm_load_cnt <= 0;
                        state <= LOAD_I_REQ;
                    end else begin
                        gemm_load_cnt <= gemm_load_cnt + 1;
                        state <= LOAD_W_REQ;
                    end
                end

                // --- NẠP DỮ LIỆU (INPUTS) VÀO BUFFER A ---
                LOAD_I_REQ:  state <= LOAD_I_WAIT;
                LOAD_I_WAIT: state <= LOAD_I_SAVE;
                LOAD_I_SAVE: begin
                    a_buffer[gemm_load_cnt] <= spad_dout_a;
                    if (gemm_load_cnt == N - 1) begin
                        gemm_load_cnt <= 0;
                        state <= COMPUTE_GEMM;
                    end else begin
                        gemm_load_cnt <= gemm_load_cnt + 1;
                        state <= LOAD_I_REQ;
                    end
                end

                // --- TÍNH TOÁN (SYSTOLIC ARRAY) ---
                COMPUTE_GEMM: begin
                    tile_en <= 1;
                    if (tile_done) begin
                        tile_en <= 0;
                        // SỬA BƯỚC NHẢY: Kiểm tra k đã đạt max chưa (bước nhảy là N)
                        if (gemm_k >= depth - N) begin
                            spad_we_a <= 1; // Kích hoạt lưu kết quả
                            state <= GEMM_STORE;
                        end else begin
                            gemm_k <= gemm_k + N; // Tăng k lên N đơn vị
                            state <= LOAD_W_REQ; 
                        end
                    end
                end

                // --- LƯU KẾT QUẢ ---
                GEMM_STORE: begin
                    state <= GEMM_NEXT;
                end

                // --- ĐIỀU KIỆN VÒNG LẶP ---
                GEMM_NEXT: begin
                    // SỬA BƯỚC NHẢY: Tăng j và i lên N đơn vị
                    if (gemm_j < cols - N) begin
                        gemm_j <= gemm_j + N;
                        gemm_k <= 0;
                        tile_clear <= 1;
                        state <= LOAD_W_REQ;
                    end else if (gemm_i < rows - N) begin
                        gemm_i <= gemm_i + N;
                        gemm_j <= 0;
                        gemm_k <= 0;
                        tile_clear <= 1;
                        state <= LOAD_W_REQ;
                    end else begin
                        done <= 1;
                        busy <= 0;
                        state <= IDLE;
                    end
                end

                ERROR_STATE: begin
                    error <= 1; busy <= 0; done <= 1; state <= IDLE;
                end
            endcase
        end
    end

    // ============================================================
    // 6. Căn chỉnh dữ liệu & Địa chỉ (Mạch tổ hợp)
    // ============================================================
    always_comb begin
        // Tránh latch
        dma_read_not_write = 0; dma_ddr_addr = 0; dma_spad_addr = 0; dma_transfer_bytes = 0;
        spad_addr_a = 0; spad_din_a = 0;
        
        // Cấp dữ liệu liên tục cho PE
        for (int k = 0; k < N; k++) begin
            row_ifmap_in[k] = a_buffer[k];
            col_weight_in[k] = b_buffer[k];
        end

        // Điều khiển DMA
        if (state == DECODE || state == LOAD_WAIT_DMA) begin
            dma_read_not_write = 1;
            dma_ddr_addr = src_addr;
            dma_spad_addr = dst_addr;
            dma_transfer_bytes = rows * depth * (DATA_WIDTH/8);
        end else if (state == STORE_WAIT_DMA) begin
            dma_read_not_write = 0;
            dma_ddr_addr = dst_addr;
            dma_spad_addr = src_addr;
            dma_transfer_bytes = rows * cols * (DATA_WIDTH/8);
        end

        // Điều phối địa chỉ RAM Scratchpad (Bao gồm nhân *2 do SRAM đọc theo byte)
        if (state == LOAD_W_REQ || state == LOAD_W_WAIT || state == LOAD_W_SAVE) begin
            spad_addr_a = dst_addr + ((gemm_k * cols + gemm_j) * (DATA_WIDTH/8)) + (gemm_load_cnt * (DATA_WIDTH/8));
        end 
        else if (state == LOAD_I_REQ || state == LOAD_I_WAIT || state == LOAD_I_SAVE) begin
            spad_addr_a = src_addr + ((gemm_i * depth + gemm_k) * (DATA_WIDTH/8)) + (gemm_load_cnt * (DATA_WIDTH/8));
        end 
        else if (state == GEMM_STORE) begin
            // Đẩy địa chỉ ghi kết quả ra xa (cộng thêm 2048 byte) để không đè lên Weight
            spad_addr_a = dst_addr + 16'd2048 + ((gemm_i * cols + gemm_j) * (DATA_WIDTH/8));
            spad_din_a  = tile_psum_out[0][0][DATA_WIDTH-1:0];
        end
    end

endmodule