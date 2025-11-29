module ksa (
    input logic clk,
    input logic rst_n,
    input logic en,
    output logic rdy,
    input logic [23:0] key,
    output logic [7:0] addr,
    input logic [7:0] rddata,
    output logic [7:0] wrdata,
    output logic wren
);

  typedef enum logic [2:0] {
    IDLE = 3'd0,
    READ_SI = 3'd1, // Cycle 1: Set addr = i
    READ_SJ = 3'd2, // Cycle 2: s[i] ready. Calc j. Set addr = j. Latch s[i].
    WRITE_SJ = 3'd3, // Cycle 3: s[j] ready. Write s[i] to j. Latch s[j].
    WRITE_SI = 3'd4, // Cycle 4: Write s[j] to i. Inc i.
    DONE = 3'd5 // Finished 256 iterations
  } state_t;

  state_t p_state, n_state;

  logic [7:0] i_reg, j_reg, s_i_reg, s_j_reg;
  logic [1:0] key_index_reg;  // i % 3
  logic [7:0] key_byte;  // key[i % 3]

  //comb logic for key byte selection (big-endian)
  always_comb begin
    case (key_index_reg)
      2'd0: key_byte = key[23:16];  // key[0]
      2'd1: key_byte = key[15:8];  // key[1]
      2'd2: key_byte = key[7:0];  // key[2]
      default: key_byte = 8'h00;
    endcase
  end

  //state logic
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      p_state <= IDLE;
    end else begin
      p_state <= n_state;
    end
  end

  //register logic
  always_ff @(posedge clk) begin
    if (!rst_n || p_state == IDLE) begin
      i_reg <= 8'd0;
      j_reg <= 8'd0;
      key_index_reg <= 2'd0;
      s_i_reg <= 8'd0;
      s_j_reg <= 8'd0;
    end else begin
      case (p_state)
        READ_SJ: begin
            //rddata holds s[i]. Calc j immediately.
            j_reg   <= j_reg + rddata + key_byte; 
            s_i_reg <= rddata; //Latch s[i] for the swap later
        end

        WRITE_SJ: begin
            //rddata holds s[j].
            s_j_reg <= rddata; //Latch s[j]
        end

        WRITE_SI: begin
             //update i and key index for next loop
             i_reg <= i_reg + 1'b1;
             if (key_index_reg == 2'd2) key_index_reg <= 2'd0;
             else key_index_reg <= key_index_reg + 1'b1;
        end
        default: ;
      endcase
    end
  end

  //next state and output logic
  always_comb begin
    n_state = p_state;
    rdy = 1'b0;
    addr = 8'h00;
    wren = 1'b0;
    wrdata = 8'h00;

    unique case (p_state)
      IDLE: begin
        rdy = 1'b1;
        if (en) begin
          n_state = READ_SI;
        end
      end

      READ_SI: begin
        addr = i_reg;
        n_state = READ_SJ;
      end

      READ_SJ: begin
        //use s[i] (rddata) to calc j and set addr immediately
        addr = j_reg + rddata + key_byte; 
        n_state = WRITE_SJ;
      end

      WRITE_SJ: begin
        //write s[i] to s[j]
        addr = j_reg; 
        wren = 1'b1;
        wrdata = s_i_reg;
        n_state = WRITE_SI;
      end

      WRITE_SI: begin
        //write s[j] to s[i]
        addr = i_reg;
        wren = 1'b1;
        wrdata = s_j_reg;
        
        if (i_reg == 8'd255) begin
          n_state = DONE;
        end else begin
          n_state = READ_SI;
        end
      end

      DONE: begin
        rdy = 1'b1;
        n_state = IDLE;
      end

      default: n_state = IDLE;
    endcase
  end

endmodule : ksa
