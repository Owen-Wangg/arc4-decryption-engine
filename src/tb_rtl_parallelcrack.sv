`timescale 1ps / 1ps
module tb_rtl_parallelcrack ();

  // Your testbench goes here.
  logic clk, rst_n, en, rdy;
  logic [23:0] key;
  //tb mem models
  logic [ 7:0] ct_mem_model[256];
  logic [7:0] ct_addr, ct_rddata;

  localparam N_CORES = 24;

  parallelcrack # (
    .N_CORES(N_CORES)
  ) dut (
      .clk(clk),
      .rst_n(rst_n),
      .en(en),
      .rdy(rdy),
      .key(key),
      .key_valid(key_valid),
      .ct_addr(ct_addr),
      .ct_rddata(ct_rddata)
  );

  initial begin
    clk = 0;
    forever #10 clk = ~clk;
  end

  //mem simulator
  always_ff @(posedge clk) begin
    ct_rddata <= ct_mem_model[ct_addr];
  end

  initial begin
    // Print the configuration at the very start
    $display("========================================");
    $display("Starting Sim with %0d Cores", N_CORES);
    $display("========================================");

    //reset
    rst_n = 0;
    en    = 0;
    $readmemh("../test2.memh", ct_mem_model);
    @(posedge clk);
    rst_n = 1;
    $display("Reset released");

    //check initial state
    assert (dut.p_state == dut.IDLE)
    else begin
      $error("Expected IDLE got %s", dut.p_state.name());
    end

    //start handhake
    $display("Waiting for DUT to be ready");
    wait (dut.rdy == 1'b1);
    $display("DUT is READY. Sending 'en' pulse");
    en = 1;
    #1;
    @(posedge clk);
    en = 0;
    @(posedge clk);
    //check started state

    //wait for completion
    $display("started. Waiting for DUT to be busy (rdy=0)");
    wait (dut.rdy == 1'b0);
    $display("DUT is BUSY. Waiting for it to finish (rdy=1)");
    wait (dut.rdy == 1'b1);

    $display("DUT is DONE (rdy=1)");

    assert (dut.p_state == dut.DONE)
    else begin
      $error("Expected DONE, got %s", dut.p_state.name());
    end

    @(posedge clk);
    #1
    assert (dut.p_state == dut.IDLE)
    else begin
      $error("Expected IDLE after DONE, got %s", dut.p_state.name());
    end

    $display("KEY OUTPUT: ");
    $display("%h", key);

    // rst_n = 0;
    // en    = 0;
    // $readmemh("../test1.memh", ct_mem_model);
    // @(posedge clk);
    // rst_n = 1;
    // $display("Reset released");
    //
    // //check initial state
    // assert (dut.p_state == dut.IDLE)
    // else begin
    //   $error("Expected IDLE got %s", dut.p_state.name());
    // end
    //
    // $display("Waiting for DUT to be ready");
    // wait (dut.rdy == 1'b1);
    // $display("DUT is READY. Sending 'en' pulse");
    // en = 1;
    // #1;
    // @(posedge clk);
    // en = 0;
    // @(posedge clk);
    // //check started state
    //
    // //wait for completion
    // $display("started. Waiting for DUT to be busy (rdy=0)");
    // wait (dut.rdy == 1'b0);
    // $display("DUT is BUSY. Waiting for it to finish (rdy=1)");
    // wait (dut.rdy == 1'b1);
    //
    // $display("DUT is DONE (rdy=1)");
    //
    // assert (dut.p_state == dut.DONE)
    // else begin
    //   $error("Expected DONE, got %s", dut.p_state.name());
    // end
    //
    // @(posedge clk);
    // #1
    // assert (dut.p_state == dut.IDLE)
    // else begin
    //   $error("Expected IDLE after DONE, got %s", dut.p_state.name());
    // end
    //
    // $display("KEY OUTPUT: ");
    // $display("%h", key);

    $stop;
  end
endmodule : tb_rtl_parallelcrack
