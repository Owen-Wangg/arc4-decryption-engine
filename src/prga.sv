module prga (
    input logic clk,
    input logic rst_n,
    input logic en,
    output logic rdy,
    input logic [23:0] key,
    output logic [7:0] s_addr,
    input logic [7:0] s_rddata,
    output logic [7:0] s_wrdata,
    output logic s_wren,
    output logic [7:0] ct_addr,
    input logic [7:0] ct_rddata,
    output logic [7:0] pt_addr,
    input logic [7:0] pt_rddata,
    output logic [7:0] pt_wrdata,
    output logic pt_wren
);

  // your code here
  typedef enum logic [3:0] {
    IDLE = 4'd0,
    READ_LEN = 4'd7,  // Read the length of str
    WRITE_LEN = 4'd10,  // Set the msg length of plaintext, could prob concact states
    READ_SI = 4'd1,  // Cycle 1: Set addr = i
    CALC_J = 4'd2,  // Cycle 2: Latch s[i], Calc j_new, Latch j_new
    READ_SJ = 4'd3,  // Cycle 3: Set addr = j_new
    WRITE_SJ = 4'd4,  // Cycle 4: Latch s[j_new], Set addr = j_new, Write s[i]
    WRITE_SI = 4'd5,  // Cycle 5: Set addr = i, Write s[j_new]
    READ_SK = 4'd8,  // Cycle 6: Read s[(s[i]+s[j]) mod 256]
    WRITE_K = 4'd9,  // Cycle 7: pad[k] = s[(s[i]+s[j]) mod 256]
    DONE = 4'd6  // Finished 256 iterations
  } state_t;

  state_t p_state, n_state;
  logic [7:0] i_reg, j_reg, k_reg, s_i_reg, s_j_reg, len;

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
      i_reg   <= 8'd1;
      j_reg   <= 8'd0;
      k_reg   <= 8'd1;
      s_i_reg <= 8'd0;
      s_j_reg <= 8'd0;
    end else begin
      case (p_state)
        IDLE: begin
          if (n_state == READ_SI) begin  //on start
            i_reg <= 8'd0;
            j_reg <= 8'd0;
          end
        end

        WRITE_LEN: begin
          // latch length & initialize counters
          len <= ct_rddata;
        end

        CALC_J: begin
          //rddata has s[i] (from READ_SI)
          s_i_reg <= s_rddata;
          j_reg   <= j_reg + s_rddata;  //calc and store j_new
        end

        WRITE_SJ: begin
          //rddata has s[j_new] (from READ_SJ)
          s_j_reg <= s_rddata;
        end

        WRITE_K: begin
          i_reg <= i_reg + 1'b1;
          k_reg <= k_reg + 1'b1;
        end

        default: ;
      endcase
    end
  end

  //next state and output logic
  always_comb begin
    n_state = p_state;
    rdy = 1'b0;
    s_addr = 8'h00;
    s_wren = 1'b0;
    s_wrdata = 8'h00;
    pt_addr = 8'h00;
    pt_wren = 1'b0;
    pt_wrdata = 8'h00;
    ct_addr = 8'h00;

    unique case (p_state)
      IDLE: begin
        rdy = 1'b1;
        if (en) begin
          n_state = READ_LEN;
        end
      end

      READ_LEN: begin
        ct_addr = 0;
        n_state = WRITE_LEN;
      end

      WRITE_LEN: begin
        pt_wrdata = ct_rddata;
        pt_addr   = 0;
        pt_wren   = 1;
        n_state   = READ_SI;
      end

      READ_SI: begin  //cycle 1: set addr = i_reg
        s_addr  = i_reg;
        n_state = CALC_J;
      end

      CALC_J: begin  //cycle 2: s[i] is on rddata, latch it. calc j_new, latch it.
        //regs are updated in always_ff
        n_state = READ_SJ;
      end

      READ_SJ: begin  //cycle 3: set addr = j_new
        s_addr  = j_reg;  //j_reg now holds j_new
        n_state = WRITE_SJ;
      end

      WRITE_SJ: begin  //cycle 4: s[j_new] is on rddata, latch it. write s[i] to s[j_new]
        s_addr   = j_reg;  // j_reg still holds j_new
        s_wren   = 1'b1;
        s_wrdata = s_i_reg;  // s_i_reg holds s[i]
        n_state  = WRITE_SI;
      end

      WRITE_SI: begin  //cycle 5: write s[j_new] to s[i]
        s_addr   = i_reg;
        s_wren   = 1'b1;
        s_wrdata = s_j_reg;  // s_j_reg holds s[j_new]
        n_state  = READ_SK;
      end

      READ_SK: begin
        s_addr  = s_j_reg + s_i_reg;  //read from s
        ct_addr = k_reg;  //read from ct
        n_state = WRITE_K;
      end

      WRITE_K: begin
        pt_addr   = k_reg;
        pt_wrdata = s_rddata ^ ct_rddata;  //s_rddata is pad
        pt_wren   = 1'b1;
        n_state   = k_reg >= len ? DONE : READ_SI;
      end

      DONE: begin
        rdy = 1'b1;
        n_state = IDLE;
      end

      default: n_state = IDLE;
    endcase
  end
endmodule : prga
