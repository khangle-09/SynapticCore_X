# program.s - SoC Firmware cho SynapticCore-X
.globl _start

_start:
    li      x4, 0x10000000      # x4 = Base NPU

    # ===== BƯỚC ĐỆM: Nạp dữ liệu mồi vào RAM =====
    li      x5, 0x1000
    li      x6, 0x2000
    li      x7, 128
    li      x28, 1
    li      x29, 2

init_data_loop:
    sw      x28, 0(x5)
    sw      x29, 0(x6)
    addi    x5, x5, 4
    addi    x6, x6, 4
    addi    x7, x7, -1
    bne     x7, x0, init_data_loop

    # ===== TEST 2: Cấu hình GEMM 16x16 =====
    li      x2, 16
    sw      x2, 16(x4)
    sw      x2, 20(x4)
    sw      x2, 24(x4)

    # ===== TEST 3A: LOAD Ma trận A (Input) =====
    sw      x0, 4(x4)
    li      x2, 0x1000
    sw      x2, 8(x4)
    sw      x2, 12(x4)
    
    li      x2, 0x15
    sw      x2, 0(x4)
    li      x2, 0x05
    sw      x2, 0(x4)
    jal     ra, wait_done

    # ===== TEST 3B: LOAD Ma trận B (Weight) =====
    sw      x0, 4(x4)
    li      x2, 0x2000
    sw      x2, 8(x4)
    
    # Mẹo tạo địa chỉ 0x1800 (4096 + 2047 + 1 = 6144)
    li      x2, 0x1000
    addi    x2, x2, 2047
    addi    x2, x2, 1
    sw      x2, 12(x4)
    
    li      x2, 0x15
    sw      x2, 0(x4)
    li      x2, 0x05
    sw      x2, 0(x4)
    jal     ra, wait_done

    # ===== TEST 4: GEMM (Tính toán) =====
    sw      x0, 4(x4)
    li      x2, 0x1000
    sw      x2, 8(x4)
    
    # Tạo lại địa chỉ 0x1800
    li      x2, 0x1000
    addi    x2, x2, 2047
    addi    x2, x2, 1
    sw      x2, 12(x4)
    
    li      x2, 0x11
    sw      x2, 0(x4)
    li      x2, 0x01
    sw      x2, 0(x4)
    jal     ra, wait_done

end_loop:
    j       end_loop

# ===== Hàm con: Polling STATUS_REG =====
wait_done:
    lw      x3, 4(x4)
    andi    x3, x3, 0x2
    beq     x3, x0, wait_done
    ret

    