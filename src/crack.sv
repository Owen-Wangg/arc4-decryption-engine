module crack (
    input logic clk,
    input logic rst_n,
    input logic en,
    output logic rdy,
    output logic [23:0] key,
    input logic [4:0] key_start_index,
    input logic [4:0] key_increase,
    output logic key_valid,
    output logic [7:0] ct_addr,
    input logic [7:0] ct_rddata,
    input logic [7:0] pt_addr,
    output logic [7:0] pt_rddata
/* any other ports you need to add */);

  // For Task 5, you may modify the crack port list above,
  // but ONLY by adding new ports. All predefined ports must be identical.

  // your code here

  // this memory must have the length-prefixed plaintext if key_valid
  //internal regs
  logic [23:0] current_key_reg, found_key_reg;
  logic valid_flag;

  //next key in this core's stride, one bit wider so running past 0xFFFFFF is detectable
  logic [24:0] next_key;
  assign next_key = {1'b0, current_key_reg} + {20'd0, key_increase};
  
  //wires connecting stuff
  logic a4_en, a4_rdy, a4_pt_wren, a4_success;
  logic [7:0]
      a4_pt_addr,  //addr arc4 wants to write to pt_mem
      a4_pt_wrdata;
  logic [7:0] pt_mem_addr;  //final addr going into pt_mem

  // this memory must have the length-prefixed plaintext if key_valid
  pt_mem pt (
      .address(pt_mem_addr),
      .clock(clk),
      .data(a4_pt_wrdata),
      .wren(a4_pt_wren),
      .q(pt_rddata)
  );

  arc4 a4 (
      .clk(clk),
      .rst_n(rst_n),
      .en(a4_en),
      .rdy(a4_rdy),
      .key(current_key_reg),
      .ct_addr(ct_addr),
      .ct_rddata(ct_rddata),
      .pt_addr(a4_pt_addr),
      .pt_rddata(8'h00), //no read needed for fail-fast
      .pt_wrdata(a4_pt_wrdata),
      .pt_wren(a4_pt_wren),
      .success(a4_success) //connected success
  );

  // your code here
  typedef enum logic [2:0] {
    IDLE = 3'd0,
    RUN_ARC4 = 3'd1,
    TRY_NEXT = 3'd2,
    DONE = 3'd3
  } state_t;

  state_t p_state, n_state;

  //state logic
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      p_state <= IDLE;
    end else begin
      p_state <= n_state;
    end
  end

  //regster logic
  always_ff @(posedge clk) begin
    if (!rst_n || p_state == IDLE) begin
      current_key_reg <= {19'd0, key_start_index};
      found_key_reg <= 24'd0;
      valid_flag <= 1'b0;
    end else begin
      case (p_state)
        IDLE: begin
          if (n_state == RUN_ARC4) begin
            current_key_reg <= {19'd0, key_start_index};
            valid_flag <= 1'b0;
          end
        end

        //check success immediately
        RUN_ARC4: begin
            if (a4_rdy) begin
                if (a4_success) begin
                    valid_flag <= 1'b1;
                    found_key_reg <= current_key_reg;
                end
            end
        end

        TRY_NEXT: begin
          if (n_state == RUN_ARC4) begin  //try next key
            current_key_reg <= current_key_reg + {19'd0, key_increase};
          end
        end

        default: ;
      endcase
    end
  end

  //next state and ouput logic
  always_comb begin
    n_state = p_state;
    rdy = 1'b0;
    a4_en = 1'b0;
    pt_mem_addr = a4_pt_addr;  //arc4 controls by default

    case (p_state)
      IDLE: begin
        rdy = 1'b1;
        pt_mem_addr = pt_addr; //external access in IDLE
        if (en) begin
          n_state = RUN_ARC4;
          a4_en   = 1'b1;
        end
      end

      RUN_ARC4: begin
        if (a4_rdy) begin
          if (a4_success) begin
              n_state = DONE; //success
          end else begin
              n_state = TRY_NEXT; //fail
          end
        end else n_state = RUN_ARC4;
      end


      TRY_NEXT: begin
        if (next_key[24]) begin  //next key would pass 0xFFFFFF: slice exhausted
          n_state = DONE;
        end else begin  //try next key
          a4_en   = 1'b1;
          n_state = RUN_ARC4;
        end
      end

      DONE: begin
        rdy = 1'b1;
        pt_mem_addr = pt_addr;
        n_state = IDLE;
      end

      default: begin
        n_state = IDLE;
      end
    endcase
  end

  assign key = found_key_reg;
  assign key_valid = (p_state == DONE) && valid_flag;

endmodule : crack
