`timescale 1ps / 1ps
module tb_rtl_arc4 ();

  // Your testbench goes here.

  logic clk, rst_n, en, rdy;
  logic [23:0] key = 24'h1E4600;

  //tb mem models
  logic [7:0] pt_mem_model[256];
  logic [7:0] pt_addr, pt_rddata, pt_wrdata;
  logic pt_wren;
  logic [7:0] ct_mem_model[256];
  logic [7:0] ct_addr, ct_rddata;

  arc4 dut (
      .clk(clk),
      .rst_n(rst_n),
      .en(en),
      .rdy(rdy),
      .key(key),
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

  //mem simulator
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      //init ct
      $readmemh("../test1.memh", ct_mem_model);
      ct_rddata <= 8'h00;
      //init pt
      pt_mem_model <= '{default: 8'h00};
      pt_rddata <= 8'h00;

    end else begin
      if (pt_wren) begin
        pt_mem_model[pt_addr] <= pt_wrdata;
      end
      pt_rddata <= pt_mem_model[pt_addr];
      ct_rddata <= ct_mem_model[ct_addr];
    end
  end

  initial begin
    //reset
    rst_n = 0;
    en    = 0;
    #30;  //what is this @wangy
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
    $display("ARC4 started. Waiting for DUT to be busy (rdy=0)");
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

    $display("PT OUTPUT: ");
    for (int i = 0; i < 100; i++) begin
      $display("%c", pt_mem_model[i]);
    end

    $stop;
  end

endmodule : tb_rtl_arc4
