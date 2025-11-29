`timescale 1ps / 1ps
module tb_rtl_ksa();

// Your testbench goes here.
    logic clk, rst_n, en, rdy, wren;
    logic [23:0] key;
    logic [7:0]  addr, rddata, wrdata;

    //tb-internal memory model for 'S'
    logic [7:0] s_mem_model [256];
    
    //reference model to check against
    logic [7:0] s_mem_ref [256];

    int total_reads  = 0;
    int total_writes = 0;
    int state_errors = 0;
    int mem_errors   = 0;

    ksa dut (
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .rdy(rdy),
        .key(key),
        .addr(addr),
        .rddata(rddata),
        .wrdata(wrdata),
        .wren(wren)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end
    
    logic [7:0] rddata_reg;
    
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            for (int i = 0; i < 256; i++) begin
                s_mem_model[i] <= i;
            end
            rddata_reg <= 8'h00;
        end else begin
            if (wren) begin
                s_mem_model[addr] <= wrdata;
            end
            rddata_reg <= s_mem_model[addr];
        end
    end
    
    assign rddata = rddata_reg;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            total_reads  <= 0;
            total_writes <= 0;
        end else if (en & rdy) begin
            total_reads  <= 0;
            total_writes <= 0;
        end else if (dut.p_state != dut.IDLE && dut.p_state != dut.DONE) begin
            if (dut.p_state == dut.READ_SI || dut.p_state == dut.READ_SJ) begin
                total_reads <= total_reads + 1;
            end
            
            if (wren) begin
                total_writes <= total_writes + 1;
            end
        end
    end

    initial begin
        logic [23:0] key_ref = 24'h00033C;
        logic [7:0]  j_ref = 0;
        logic [7:0]  key_byte_ref;
        logic [7:0]  temp;
        
        //init reference mem
        for (int i = 0; i < 256; i++) s_mem_ref[i] = i;

        //run ref KSA
        for (int i = 0; i < 256; i++) begin
            case (i % 3)
                0: key_byte_ref = key_ref[23:16]; // key[0]
                1: key_byte_ref = key_ref[15:8];  // key[1]
                2: key_byte_ref = key_ref[7:0];   // key[2]
            endcase
            
            j_ref = j_ref + s_mem_ref[i] + key_byte_ref;
            
            //swap
            temp = s_mem_ref[i];
            s_mem_ref[i] = s_mem_ref[j_ref];
            s_mem_ref[j_ref] = temp;
        end
        $display("Reference model calculated.");

        //reset
        rst_n = 0;
        en    = 0;
        key   = key_ref;
        #30;
        rst_n = 1;
        $display("Reset released");

        //check initial state
        assert (dut.p_state == dut.IDLE) else begin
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
        assert (dut.p_state == dut.READ_SI) else begin
            $error("Expected READ_SI, got %s", dut.p_state.name());
            state_errors++;
        end
        
        //wait for completion
        $display("KSA started. Waiting for DUT to be busy (rdy=0)");
        wait (dut.rdy == 1'b0);
        $display("DUT is BUSY. Waiting for it to finish (rdy=1)");
        wait (dut.rdy == 1'b1);

        $display("DUT is DONE (rdy=1)");
        
        assert (dut.p_state == dut.DONE) else begin
            $error("Expected DONE, got %s", dut.p_state.name());
            state_errors++;
        end
        
        @(posedge clk);
        #1
        assert (dut.p_state == dut.IDLE) else begin
            $error("Expected IDLE after DONE, got %s", dut.p_state.name());
            state_errors++;
        end

        //verifying contents
        $display("KSA finished. Verifying memory and counters");

        assert (total_writes == 512) else $error("Expected 512 writes, got %0d", total_writes);
        assert (total_reads  == 512) else $error("Expected 512 reads, got %0d", total_reads);

        for (int i = 0; i < 256; i++) begin
            if (s_mem_model[i] !== s_mem_ref[i]) begin
                $error("MEM FAIL: s_mem_model[%h] = %h, expected %h", i, s_mem_model[i], s_mem_ref[i]);
                mem_errors++;
            end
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

endmodule: tb_rtl_ksa
