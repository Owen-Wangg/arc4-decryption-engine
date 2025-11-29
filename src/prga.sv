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
    output logic pt_wren,
    output logic success //new output
);

  typedef enum logic [3:0] {
    IDLE = 4'd0,
    READ_LEN = 4'd1,
    WRITE_LEN = 4'd2,
    
    //core loop states
    OP_J = 4'd3, //calc j, read s[j], latch s[i]
    WRITE_SJ = 4'd4, //write s[i] -> j, latch s[j]
    WRITE_SI = 4'd5, //write s[j] -> i
    READ_K = 4'd6, //read s[s[i]+s[j]]
    WRITE_K = 4'd7, //write PT, prefetch s[i+1]
    
    DONE      = 4'd8
  } state_t;

  state_t p_state, n_state;
  logic [7:0] i_reg, j_reg, k_reg, s_i_reg, s_j_reg, len;

  //signal to check validity before writing
  logic [7:0] pt_byte;
  assign pt_byte = s_rddata ^ ct_rddata;

  //success reg
  logic success_reg;
  assign success = success_reg;

  //state logic
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      p_state <= IDLE;
      success_reg <= 1'b0;
    end else begin
      p_state <= n_state;
      
      //only clear success when STARTING a new op (IDLE + en)
      // Do not clear it just because we are waiting in IDLE.
      if (p_state == IDLE && en) begin
        success_reg <= 1'b0;
      end else if (p_state == WRITE_LEN && ct_rddata == 0) begin
        success_reg <= 1'b1; //empty message is valid
      end else if (p_state == WRITE_K) begin
        if (pt_byte < 8'h20 || pt_byte > 8'h7E) begin
             success_reg <= 1'b0; //fail: invalid char
        end else if (k_reg >= len) begin
             success_reg <= 1'b1; //success: reached end of len
        end
      end
    end
  end

  //register logic
  always_ff @(posedge clk) begin
    if (!rst_n || p_state == IDLE) begin
      i_reg <= 8'd1; //i starts at 1 in PRGA
      j_reg <= 8'd0;
      k_reg <= 8'd1;
      s_i_reg <= 8'd0;
      s_j_reg <= 8'd0;
    end else begin
      case (p_state)
        WRITE_LEN: len <= ct_rddata;

        OP_J: begin
          //s_rddata is s[i]. calc j_new immediately
          s_i_reg <= s_rddata;
          j_reg   <= j_reg + s_rddata;
        end

        WRITE_SJ: s_j_reg <= s_rddata; //latch s[j]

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
        pt_addr = 0;
        pt_wren = 1;
        
        if (ct_rddata == 0) begin
           n_state = DONE; //handle empty string case
        end else begin
           //prefetch s[1] (i=1 initially)
           s_addr = 8'd1; 
           n_state = OP_J;
        end
      end

      OP_J: begin
        //cycle 1: s[i] is here. calc j, read s[j]
        s_addr = j_reg + s_rddata;
        n_state = WRITE_SJ;
      end

      WRITE_SJ: begin
        //cycle 2: s[j] is here. write s[i] to j
        s_addr = j_reg;
        s_wren = 1'b1;
        s_wrdata = s_i_reg;
        n_state = WRITE_SI;
      end

      WRITE_SI: begin
        //cycle 3: write s[j] to i
        s_addr = i_reg;
        s_wren = 1'b1;
        s_wrdata = s_j_reg;
        n_state = READ_K;
      end

      READ_K: begin
        //cycle 4: read pad k. setup CT read
        s_addr = s_i_reg + s_j_reg;
        ct_addr = k_reg;
        n_state = WRITE_K;
      end

      WRITE_K: begin
        //cycle 5: decrypt and write PT
        pt_addr = k_reg;
        pt_wrdata = pt_byte;
        pt_wren = 1'b1;

        //if decrypted char is not printable ASCII (0x20 to 0x7E), then skip
        if (pt_byte < 8'h20 || pt_byte > 8'h7E) begin
             n_state = DONE; //fail immediately
        end else if (k_reg >= len) begin
             n_state = DONE; //success
        end else begin
             //prefetch s[i+1] for next loop
             s_addr  = i_reg + 1'b1; 
             n_state = OP_J;
        end
      end

      DONE: begin
        rdy = 1'b1;
        n_state = IDLE;
      end

      default: n_state = IDLE;
    endcase
  end
endmodule : prga
