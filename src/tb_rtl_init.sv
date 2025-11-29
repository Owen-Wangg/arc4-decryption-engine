`timescale 1ps / 1ps

module tb_rtl_init();

// Your testbench goes here.
    logic clk;
    logic rst_n;
    logic en;
    logic rdy;
    logic [7:0] addr;
    logic [7:0] wrdata;
    logic wren;

    int total_writes = 0;
    int pass_writes  = 0;
    int fail_writes  = 0;
    int state_errors = 0;

    init dut(
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .rdy(rdy),
        .addr(addr),
        .wrdata(wrdata),
        .wren(wren)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        rst_n = 0;
        en = 0;

        #10;
        rst_n = 1;  //deassert ready
        #10;

        assert (dut.p_state == dut.IDLE) else $display("Expected IDLE got: %b", dut.p_state);

        #20
        assert (dut.p_state == dut.RDY) else $display("Expected RDY got: %b", dut.p_state);

        en = 1;
        #20;
        assert (dut.p_state == dut.WRITE) else begin
            $display("Expected WRITE got: %b", dut.p_state);
            state_errors++;
        end

        $display("DUT is in WRITE state. Waiting for 256 cycles");
        en = 0;

        // write state is 256 cycles
        #(257 * 20);

        $display("DUT finished.");
        
        assert (dut.p_state == dut.RDY)
        else begin
            $display("Expected RDY, got %b", dut.p_state);
            state_errors++;
        end

        assert (total_writes == 256)
        else begin
            $error("Expected 256 total writes got %d", total_writes);
        end

        // 8. Report Summary
        $display("\n======================");
        $display("     TEST SUMMARY     ");
        $display("======================");
        $display("Total Writes Checked: %0d", total_writes);
        $display("Passes:               %0d", pass_writes);
        $display("Fails:                %0d", fail_writes);
        $display("State Fails:          %0d", state_errors);
        $display("======================\n");

        if (fail_writes == 0 && state_errors == 0 && total_writes == 256) begin
            $display("PASS");
        end else begin
            $display("FAIL");
        end
        $stop;

    end

    always @(posedge clk) begin
        if (wren) begin
            total_writes++;

            //check written data is correct
            assert (wrdata == addr) begin
                pass_writes++;
                $display("Write: addr=%h, data=%h", addr, wrdata);
            end else begin
                $error("Write Fail at addr=%h, expected %h, got %h", addr, addr, wrdata);
                fail_writes++;
            end
        end
    end

endmodule: tb_rtl_init
