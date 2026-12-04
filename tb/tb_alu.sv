// ALU Unit Test Bench
// Tests all ALU operations: base, M extension, and AI extension

import riscv_pkg::*;

module tb_alu ();

  logic [31:0] a, b, acc, result;
  alu_op_t alu_op;
  int fails = 0, checks = 0;

  // Instantiate ALU
  alu alu_inst (
    .a(a),
    .b(b),
    .acc(acc),
    .alu_op(alu_op),
    .result(result)
  );

  initial begin
    $display("=== ALU Unit Tests ===\n");

    // ======== Base ALU Operations ========
    $display("--- Base ALU Operations ---");

    // ADD: 5 + 3 = 8
    a = 32'h5;
    b = 32'h3;
    alu_op = ALU_ADD;
    #10;
    checks++;
    if (result == 32'h8) $display("PASS: ADD 5 + 3 = %d", result);
    else begin fails++; $display("FAIL: ADD expected 8, got %d", result); end

    // SUB: 10 - 3 = 7
    a = 32'hA;
    b = 32'h3;
    alu_op = ALU_SUB;
    #10;
    checks++;
    if (result == 32'h7) $display("PASS: SUB 10 - 3 = %d", result);
    else begin fails++; $display("FAIL: SUB expected 7, got %d", result); end

    // AND: 0xF0 & 0x0F = 0x00
    a = 32'hF0;
    b = 32'h0F;
    alu_op = ALU_AND;
    #10;
    checks++;
    if (result == 32'h0) $display("PASS: AND 0xF0 & 0x0F = 0x%X", result);
    else begin fails++; $display("FAIL: AND expected 0, got 0x%X", result); end

    // OR: 0xF0 | 0x0F = 0xFF
    a = 32'hF0;
    b = 32'h0F;
    alu_op = ALU_OR;
    #10;
    checks++;
    if (result == 32'hFF) $display("PASS: OR 0xF0 | 0x0F = 0x%X", result);
    else begin fails++; $display("FAIL: OR expected 0xFF, got 0x%X", result); end

    // XOR: 0xAA ^ 0x55 = 0xFF
    a = 32'hAA;
    b = 32'h55;
    alu_op = ALU_XOR;
    #10;
    checks++;
    if (result == 32'hFF) $display("PASS: XOR 0xAA ^ 0x55 = 0x%X", result);
    else begin fails++; $display("FAIL: XOR expected 0xFF, got 0x%X", result); end

    // SLL: 1 << 3 = 8
    a = 32'h1;
    b = 32'h3;
    alu_op = ALU_SLL;
    #10;
    checks++;
    if (result == 32'h8) $display("PASS: SLL 1 << 3 = %d", result);
    else begin fails++; $display("FAIL: SLL expected 8, got %d", result); end

    // SRL: 0x80 >> 2 = 0x20
    a = 32'h80;
    b = 32'h2;
    alu_op = ALU_SRL;
    #10;
    checks++;
    if (result == 32'h20) $display("PASS: SRL 0x80 >> 2 = 0x%X", result);
    else begin fails++; $display("FAIL: SRL expected 0x20, got 0x%X", result); end

    // SRA: -8 >>> 1 = -4
    a = 32'hFFFFFFF8;  // -8
    b = 32'h1;
    alu_op = ALU_SRA;
    #10;
    checks++;
    if (result == 32'hFFFFFFFC) $display("PASS: SRA -8 >>> 1 = %d", $signed(result));
    else begin fails++; $display("FAIL: SRA expected -4, got %d", $signed(result)); end

    // SLT: 5 < 10 → 1
    a = 32'h5;
    b = 32'hA;
    alu_op = ALU_SLT;
    #10;
    checks++;
    if (result == 32'h1) $display("PASS: SLT 5 < 10 = %d", result);
    else begin fails++; $display("FAIL: SLT expected 1, got %d", result); end

    // SLT: 5 < -1 → 0 (signed)
    a = 32'h5;
    b = 32'hFFFFFFFF;  // -1
    alu_op = ALU_SLT;
    #10;
    checks++;
    if (result == 32'h0) $display("PASS: SLT 5 < -1 = %d", result);
    else begin fails++; $display("FAIL: SLT expected 0, got %d", result); end

    // SLTU: 5 < 10 → 1
    a = 32'h5;
    b = 32'hA;
    alu_op = ALU_SLTU;
    #10;
    checks++;
    if (result == 32'h1) $display("PASS: SLTU 5 < 10 = %d", result);
    else begin fails++; $display("FAIL: SLTU expected 1, got %d", result); end

    // ======== M Extension: Multiply ========
    $display("\n--- M Extension: Multiply ---");

    // MUL: 3 * 4 = 12
    a = 32'h3;
    b = 32'h4;
    alu_op = ALU_MUL;
    #10;
    checks++;
    if (result == 32'hC) $display("PASS: MUL 3 * 4 = %d", result);
    else begin fails++; $display("FAIL: MUL expected 12, got %d", result); end

    // MUL: -3 * 4 = -12
    a = 32'hFFFFFFFD;  // -3
    b = 32'h4;
    alu_op = ALU_MUL;
    #10;
    checks++;
    if (result == 32'hFFFFFFF4) $display("PASS: MUL -3 * 4 = %d", $signed(result));
    else begin fails++; $display("FAIL: MUL expected -12, got %d", $signed(result)); end

    // MULH: (0x80000000 * 2) >> 32 (high word of signed multiply)
    a = 32'h80000000;
    b = 32'h2;
    alu_op = ALU_MULH;
    #10;
    $display("INFO: MULH 0x80000000 * 2 high word = 0x%X", result);

    // DIV: 20 / 4 = 5
    a = 32'h14;  // 20
    b = 32'h4;
    alu_op = ALU_DIV;
    #10;
    checks++;
    if (result == 32'h5) $display("PASS: DIV 20 / 4 = %d", result);
    else begin fails++; $display("FAIL: DIV expected 5, got %d", result); end

    // DIV: -20 / 4 = -5
    a = 32'hFFFFFFEC;  // -20
    b = 32'h4;
    alu_op = ALU_DIV;
    #10;
    checks++;
    if (result == 32'hFFFFFFFB) $display("PASS: DIV -20 / 4 = %d", $signed(result));
    else begin fails++; $display("FAIL: DIV expected -5, got %d", $signed(result)); end

    // DIV: 20 / 0 → -1 (RISC-V spec)
    a = 32'h14;
    b = 32'h0;
    alu_op = ALU_DIV;
    #10;
    checks++;
    if (result == 32'hFFFFFFFF) $display("PASS: DIV 20 / 0 = -1");
    else begin fails++; $display("FAIL: DIV by zero expected -1, got %d", $signed(result)); end

    // REM: 20 % 3 = 2
    a = 32'h14;  // 20
    b = 32'h3;
    alu_op = ALU_REM;
    #10;
    checks++;
    if (result == 32'h2) $display("PASS: REM 20 %% 3 = %d", result);
    else begin fails++; $display("FAIL: REM expected 2, got %d", result); end

    // ======== AI Extension ========
    $display("\n--- AI Extension ---");

    // AI.MAC: 5 + (2 * 3) = 11
    a = 32'h2;
    b = 32'h3;
    acc = 32'h5;
    alu_op = ALU_AI_MAC;
    #10;
    checks++;
    if (result == 32'hB) $display("PASS: AI.MAC 5 + 2*3 = %d", result);
    else begin fails++; $display("FAIL: AI.MAC expected 11, got %d", result); end

    // AI.RELU: -5 → 0
    a = 32'hFFFFFFFB;  // -5
    alu_op = ALU_AI_RELU;
    #10;
    checks++;
    if (result == 32'h0) $display("PASS: AI.RELU -5 = %d", result);
    else begin fails++; $display("FAIL: AI.RELU expected 0, got %d", result); end

    // AI.RELU: 10 → 10
    a = 32'hA;
    alu_op = ALU_AI_RELU;
    #10;
    checks++;
    if (result == 32'hA) $display("PASS: AI.RELU 10 = %d", result);
    else begin fails++; $display("FAIL: AI.RELU expected 10, got %d", result); end

    // AI.SMAX: max(-5, 3) = 3
    a = 32'hFFFFFFFB;  // -5
    b = 32'h3;
    alu_op = ALU_AI_SMAX;
    #10;
    checks++;
    if (result == 32'h3) $display("PASS: AI.SMAX max(-5, 3) = %d", result);
    else begin fails++; $display("FAIL: AI.SMAX expected 3, got %d", result); end

    // AI.SMIN: min(-5, 3) = -5
    a = 32'hFFFFFFFB;  // -5
    b = 32'h3;
    alu_op = ALU_AI_SMIN;
    #10;
    checks++;
    if (result == 32'hFFFFFFFB) $display("PASS: AI.SMIN min(-5, 3) = %d", $signed(result));
    else begin fails++; $display("FAIL: AI.SMIN expected -5, got %d", $signed(result)); end

    // AI.CLIP8: 200 → 127
    a = 32'hC8;  // 200
    alu_op = ALU_AI_CLIP8;
    #10;
    checks++;
    if (result == 32'h7F) $display("PASS: AI.CLIP8 200 → 127");
    else begin fails++; $display("FAIL: AI.CLIP8 expected 127, got %d", $signed(result)); end

    // AI.CLIP8: -200 → -128
    a = 32'hFFFFFF38;  // -200
    alu_op = ALU_AI_CLIP8;
    #10;
    checks++;
    if (result == 32'hFFFFFF80) $display("PASS: AI.CLIP8 -200 → -128");
    else begin fails++; $display("FAIL: AI.CLIP8 expected -128, got %d", $signed(result)); end

    // AI.CLIP8: 50 → 50
    a = 32'h32;  // 50
    alu_op = ALU_AI_CLIP8;
    #10;
    checks++;
    if (result == 32'h32) $display("PASS: AI.CLIP8 50 → 50");
    else begin fails++; $display("FAIL: AI.CLIP8 expected 50, got %d", result); end

    // AI.VDOT4: [1,2,3,4] · [5,6,7,8] = 5+12+21+32 = 70
    a = 32'h04030201;  // [1,2,3,4]
    b = 32'h08070605;  // [5,6,7,8]
    alu_op = ALU_AI_VDOT4;
    #10;
    checks++;
    if (result == 32'h46) $display("PASS: AI.VDOT4 [1,2,3,4]·[5,6,7,8] = %d", result);
    else begin fails++; $display("FAIL: AI.VDOT4 expected 70, got %d", result); end

    $display("\n=== ALU Tests Complete: %0d checks, %0d failures ===", checks, fails);
    if (fails != 0) $fatal(1, "ALU unit test failed");
    $finish;
  end

endmodule : tb_alu
