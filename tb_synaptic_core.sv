`timescale 1ns / 1ps

module tb_synaptic_core_top();

    // ============================================================
    // 1. KHAI BÁO CÁC TÍN HIỆU GIAO TIẾP VỚI CHIP
    // ============================================================
    logic clk;
    logic rst_n;
    
    // Các tín hiệu trạng thái ngõ ra
    logic npu_busy;
    logic npu_done;
    logic npu_error;

    // ============================================================
    // 2. KHỞI TẠO CON CHIP (DUT - Device Under Test)
    // ============================================================
    // Gọi khối top_module (nay đã chứa cả CPU bên trong)
    synaptic_core_top dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .npu_busy   (npu_busy),
        .npu_done   (npu_done),
        .npu_error  (npu_error)
    );

    // ============================================================
    // 3. TẠO XUNG NHỊP (CLOCK)
    // ============================================================
    initial begin
        clk = 0;
        // Tạo xung nhịp chu kỳ 10ns (tương đương tần số 100MHz)
        forever #5 clk = ~clk; 
    end

    // ============================================================
    // 4. KỊCH BẢN MÔ PHỎNG (STIMULUS)
    // ============================================================
    initial begin
        $display("--- BAT DAU MO PHONG HE THONG SOC ---");
        
        // Bước A: Nhấn nút Reset (Mức thấp) để reset toàn hệ thống
        rst_n = 0;
        #20; 
        
        // Bước B: Nhả nút Reset (Kéo lên mức cao)
        rst_n = 1;
        $display("[%0t] He thong da khoi dong. CPU bat dau chay code...", $time);

        // Lúc này, CPU bên trong sẽ tự động đọc lệnh từ RAM và giao tiếp với NPU.
        // Testbench không cần can thiệp nữa, chỉ đứng ngoài quan sát cờ 'done'.

        // Bước C: Chờ đợi NPU báo hoàn thành
        // Dùng vòng lặp chờ đến khi chân npu_done bật lên 1
        // Bước C: Chờ đợi NPU hoàn thành 3 tác vụ (LOAD A, LOAD B, GEMM)
        
        // 1. Chờ hoàn thành nạp Ma trận A
        @(posedge npu_done);
        $display("[%0t] NPU DA HOAN THANH NAP MA TRAN A!", $time);
        
        // 2. Chờ hoàn thành nạp Ma trận B
        @(posedge npu_done);
        $display("[%0t] NPU DA HOAN THANH NAP MA TRAN B!", $time);
        
        // 3. Chờ hoàn thành tính toán GEMM
        @(posedge npu_done);
        $display("[%0t] NPU DA HOAN THANH TINH TOAN GEMM!", $time);

        // Chạy thêm một chút để hệ thống ổn định trước khi tắt
        #200;
        $display("--- KET THUC MO PHONG HOAN HAO ---");
        $finish;

       
    end

    // ============================================================
    // 5. (QUAN TRỌNG) NẠP CHƯƠNG TRÌNH PHẦN MỀM VÀO RAM BÊN TRONG
    // ============================================================
    // Để CPU có code mà chạy, ta dùng hàm $readmemh để nạp file 
    // mã máy (hex) do code C biên dịch ra vào thẳng bộ nhớ RAM của DUT.
        initial begin
    //     // Giả sử mảng RAM bên trong tên là ram_mem và nằm trong khối simple_bus hoặc mạch chính
            $readmemh("firmware.hex", dut.temp_mem);
            $display("Da nap Firmware thanh cong vao RAM!");
        end

endmodule