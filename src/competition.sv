module competition (
    input logic CLOCK_50,
    input logic [3:0] KEY,
    input logic [9:0] SW,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3,
    output logic [6:0] HEX4,
    output logic [6:0] HEX5,
    output logic [9:0] LEDR
);

  // your code here
  typedef enum logic [2:0] {
    IDLE = 3'd0,
    RUN  = 3'd1,
    DONE = 3'd2
  } state_t;

  state_t p_state, n_state;

  logic clk, rst_n, en;

  logic [7:0] ct_addr, ct_rddata;
  logic crack_en, crack_rdy, crack_key_valid;
  logic [23:0] crack_key;

  assign clk = CLOCK_50;

  //keys are active low
  assign rst_n = KEY[3];
  assign en = KEY[0];
  assign LEDR[7:0] = ct_addr;
  assign LEDR[9] = ct_rddata;

  ct_mem ct (
      .address(ct_addr),
      .clock(CLOCK_50),
      .data(),
      .wren(1'b0),
      .q(ct_rddata)
  );

  parallelcrack pc (
      .clk(CLOCK_50),
      .rst_n(rst_n),
      .en(crack_en),
      .rdy(crack_rdy),
      .key(crack_key),
      .key_valid(crack_key_valid),
      .ct_addr(ct_addr),
      .ct_rddata(ct_rddata)
  );

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      p_state <= IDLE;
    end else begin
      p_state <= n_state;
    end
  end

  always_comb begin
    n_state  = p_state;
    crack_en = 1'b0;

    case (p_state)
      IDLE: begin
        if (crack_rdy && !en) begin
          crack_en = 1'b1;
          n_state  = RUN;
        end
      end

      RUN: begin
        if (crack_rdy) begin
          n_state = DONE;
        end
      end

      DONE: begin
        n_state = DONE;
      end
    endcase
  end

  logic [23:0] latched_key;
  logic latched_key_valid;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      latched_key <= 24'h0;
      latched_key_valid <= 1'b0;
    end else if (p_state == RUN && crack_rdy) begin
      //the one cycle where crack_rdy is high from DONE state
      latched_key <= crack_key;
      latched_key_valid <= crack_key_valid;
    end
  end

  function automatic logic [6:0] seven_seg(input logic [3:0] hex_digit);
    case (hex_digit)
      4'h0: return 7'b1000000;  //0
      4'h1: return 7'b1111001;  //1
      4'h2: return 7'b0100100;  //2
      4'h3: return 7'b0110000;  //3
      4'h4: return 7'b0011001;  //4
      4'h5: return 7'b0010010;  //5
      4'h6: return 7'b0000010;  //6
      4'h7: return 7'b1111000;  //7
      4'h8: return 7'b0000000;  //8
      4'h9: return 7'b0010000;  //9
      4'hA: return 7'b0001000;  //A
      4'hB: return 7'b0000011;  //b
      4'hC: return 7'b1000110;  //C
      4'hD: return 7'b0100001;  //d
      4'hE: return 7'b0000110;  //E
      4'hF: return 7'b0001110;  //F
      default: return 7'b1111111;
    endcase
  endfunction

  localparam DASH = 7'b0111111;  //g segment on
  localparam BLANK = 7'b1111111;

  always_comb begin
    if (p_state == RUN) begin
      //blank while runnig
      HEX0 = BLANK;
      HEX1 = BLANK;
      HEX2 = BLANK;
      HEX3 = BLANK;
      HEX4 = BLANK;
      HEX5 = BLANK;
    end else begin
      //in IDLE or DONE
      if (!latched_key_valid) begin
        //show "------" on failure
        HEX0 = DASH;
        HEX1 = DASH;
        HEX2 = DASH;
        HEX3 = DASH;
        HEX4 = DASH;
        HEX5 = DASH;
      end else begin
        //show 6-digit key on success
        HEX0 = seven_seg(latched_key[3:0]);
        HEX1 = seven_seg(latched_key[7:4]);
        HEX2 = seven_seg(latched_key[11:8]);
        HEX3 = seven_seg(latched_key[15:12]);
        HEX4 = seven_seg(latched_key[19:16]);
        HEX5 = seven_seg(latched_key[23:20]);
      end
    end
  end

endmodule : competition
