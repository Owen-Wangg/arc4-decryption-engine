`timescale 1ps / 1ps
module tb_rtl_competition ();

  // Your testbench goes here.
  // tb signals
  logic CLOCK_50;
  logic [3:0] KEY;
  logic [9:0] SW;
  logic [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
  logic [9:0] LEDR;

  competition dut (
      .CLOCK_50(CLOCK_50),
      .KEY(KEY),
      .SW(SW),
      .HEX0(HEX0),
      .HEX1(HEX1),
      .HEX2(HEX2),
      .HEX3(HEX3),
      .HEX4(HEX4),
      .HEX5(HEX5),
      .LEDR(LEDR)
  );

  initial begin
    CLOCK_50 = 0;
    forever #10 CLOCK_50 = ~CLOCK_50;
  end

  //mem initalization
  initial begin
    //wait for sim to initialize
    #10;
    // load ct mem with test2.memh
    // test2.memh is encrypted with key 0x000018
    $readmemh("../test2.memh", dut.ct.altsyncram_component.m_default.altsyncram_inst.mem_data);
  end

  initial begin
    KEY = 4'b1111;  //keys are active low
    SW  = 10'b0;

    $display("Applying Reset");
    KEY[3] = 0;
    #50;
    KEY[3] = 1;
    $display("Reset Released.");

    //ready from crack
    wait (dut.pc.rdy == 1);
    $display("System Ready.");

    $display("Starting Crack (Pressing KEY[0])");
    KEY[0] = 0;
    #40;
    KEY[0] = 1;

    wait (dut.p_state == dut.RUN);
    $display("State: RUN. Cracking in progress");

    wait (dut.p_state == dut.DONE);
    $display("State: DONE. Key found.");

    #50;  //wait few cycles for key to latch/display

    $display("Verifying Output on HEX Displays");

    //expected key 0x000018 for test2.memh      
    check_hex(HEX5, 7'b1000000, "HEX5 (0)");
    check_hex(HEX4, 7'b1000000, "HEX4 (0)");
    check_hex(HEX3, 7'b1000000, "HEX3 (0)");
    check_hex(HEX2, 7'b1000000, "HEX2 (0)");
    check_hex(HEX1, 7'b1111001, "HEX1 (1)");
    check_hex(HEX0, 7'b0000000, "HEX0 (8)");

    if (HEX0 === 7'b0000000 && HEX1 === 7'b1111001 && HEX2 === 7'b1000000) begin
      $display("SUCCESS: Key 000018 correctly displayed.");
    end else begin
      $display("FAILURE: Incorrect key displayed.");
    end

    $stop;
  end

  //helper task to check hex output
  task check_hex(input [6:0] actual, input [6:0] expected, input string msg);
    if (actual !== expected) $error("FAIL %s: Expected %b, Got %b", msg, expected, actual);
    else $display("PASS %s: %b", msg, actual);
  endtask
endmodule : tb_rtl_competition
