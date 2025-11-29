`timescale 1ps / 1ps
module tb_rtl_prga ();
  // Your testbench goes here.
  logic clk, rst_n, en, rdy;
  logic [23:0] key;
  logic [7:0] j_ref = 0;
  logic [7:0] key_byte_ref;
  logic [7:0] temp;
  static logic [23:0] key_ref = 24'h1E4600;

  //tb-internal memory models
  logic [7:0] s_mem_model[256], s_mem_ref[256];
  logic [7:0] s_addr, s_rddata, s_wrdata;
  logic s_wren;
  logic [7:0] pt_mem_model[256];
  logic [7:0] pt_addr, pt_rddata, pt_wrdata;
  logic pt_wren;
  logic [7:0] ct_mem_model[256];
  logic [7:0] ct_addr, ct_rddata;

  int total_reads = 0;
  int total_writes = 0;
  int state_errors = 0;
  int mem_errors = 0;

  prga dut (
      .clk(clk),
      .rst_n(rst_n),
      .en(en),
      .rdy(rdy),
      .key(key),
      .s_addr(s_addr),
      .s_rddata(s_rddata),
      .s_wrdata(s_wrdata),
      .s_wren(s_wren),
      .ct_addr(ct_addr),
      .ct_rddata(ct_rddata),
      .pt_addr(pt_addr),
      .pt_rddata(pt_rddata),
      .pt_wrdata(pt_wrdata),
      .pt_wren(pt_wren)
  );

  initial begin
    clk = 0;
    forever #10 clk = ~clk;
  end

  //scoreboard
  always_ff @(posedge clk) begin
    if (dut.p_state == dut.READ_SI || dut.p_state == dut.READ_SJ) begin
      total_reads <= total_reads + 1;
    end

    if (s_wren || pt_wren) begin
      total_writes <= total_writes + 1;
    end
  end

  //mem simulator
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      //init s
      s_mem_model <= s_mem_ref;
      //init ct
      $readmemh("../test1.memh", ct_mem_model);
      //init pt
      pt_mem_model <= '{default: 8'h00};


      s_rddata <= 8'h00;
      ct_rddata <= 8'h00;
      pt_rddata <= 8'h00;

    end else begin
      if (s_wren) begin
        s_mem_model[s_addr] <= s_wrdata;
      end
      if (pt_wren) begin
        pt_mem_model[pt_addr] <= pt_wrdata;
      end
      s_rddata  <= s_mem_model[s_addr];
      pt_rddata <= pt_mem_model[pt_addr];
      ct_rddata <= ct_mem_model[ct_addr];
    end
  end

  initial begin
    for (int i = 0; i < 256; i++) begin
      s_mem_ref[i] = i;
    end

    for (int i = 0; i < 256; i++) begin
      case (i % 3)
        0: key_byte_ref = key_ref[23:16];  // key[0]
        1: key_byte_ref = key_ref[15:8];  // key[1]
        2: key_byte_ref = key_ref[7:0];  // key[2]
      endcase

      j_ref = j_ref + s_mem_ref[i] + key_byte_ref;

      //swap
      temp = s_mem_ref[i];
      s_mem_ref[i] = s_mem_ref[j_ref];
      s_mem_ref[j_ref] = temp;
    end
    //reset
    rst_n = 0;
    en    = 0;
    key   = key_ref;
    #30;
    rst_n = 1;
    $display("Reset released");

    //check initial state
    assert (dut.p_state == dut.IDLE)
    else begin
      $error("Expected IDLE got %s", dut.p_state.name());
      state_errors++;
    end

    //start handhake
    $display("Waiting for DUT to be ready");
    wait (dut.rdy == 1'b1);
    $display("DUT is READY. Sending 'en' pulse");

    @(posedge clk);
    en = 1;
    @(posedge clk);
    en = 0;

    //check started state
    #1
    assert (dut.p_state == dut.READ_SI)
    else begin
      $error("Expected READ_SI, got %s", dut.p_state.name());
      state_errors++;
    end

    //wait for completion
    $display("KSA started. Waiting for DUT to be busy (rdy=0)");
    wait (dut.rdy == 1'b0);
    $display("DUT is BUSY. Waiting for it to finish (rdy=1)");
    wait (dut.rdy == 1'b1);

    $display("DUT is DONE (rdy=1)");

    assert (dut.p_state == dut.DONE)
    else begin
      $error("Expected DONE, got %s", dut.p_state.name());
      state_errors++;
    end

    @(posedge clk);
    #1
    assert (dut.p_state == dut.IDLE)
    else begin
      $error("Expected IDLE after DONE, got %s", dut.p_state.name());
      state_errors++;
    end

    $display("PT OUTPUT: ");
    for (int i = 0; i < 256; i++) begin
      $display("%c", pt_mem_model[i]);
    end

    $display("\n======================");
    $display("     TEST SUMMARY     ");
    $display("======================");
    $display("Total Reads:          %0d (Expected 512)", total_reads);
    $display("Total Writes:         %0d (Expected 512)", total_writes);
    $display("Memory Errors:        %0d", mem_errors);
    $display("State Errors:         %0d", state_errors);
    $display("======================\n");

    if (mem_errors == 0 && state_errors == 0 && total_writes == 512 && total_reads == 512) begin
      $display("PASS");
    end else begin
      $display("FAIL");
    end

    $stop;
  end

endmodule : tb_rtl_prga
