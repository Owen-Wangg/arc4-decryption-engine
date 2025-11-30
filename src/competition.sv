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

  //state encoding
  typedef enum logic [3:0] {
    IDLE = 4'd0,
    START_CRACK = 4'd7, 
    RUN  = 4'd1,
    REPORT_FLAG = 4'd2,
    REPORT_KEY1 = 4'd3,
    REPORT_KEY2 = 4'd4,
    REPORT_KEY3 = 4'd5,
    DONE = 4'd6
  } state_t;

  state_t p_state, n_state;

  logic clk, rst_n, en;
  logic [7:0] ct_addr, ct_rddata;
  
  //pt signals
  logic [7:0] pt_addr, pt_wrdata;
  logic pt_wren;
  
  logic crack_en, crack_rdy, crack_key_valid;
  logic [23:0] crack_key;

  assign clk = CLOCK_50;
  assign rst_n = KEY[3];
  assign en = KEY[0]; 
  
  //led for debugging
  assign LEDR[3:0] = p_state;
  assign LEDR[9:4] = 6'b0;

  //MBOX signals
  logic [7:0] mbox_addr, mbox_rddata, mbox_wrdata;
  logic mbox_wren;

  //instance ID: MBOX
  mbox_mem MBOX (
      .address(mbox_addr),
      .clock(CLOCK_50),
      .data(mbox_wrdata),
      .wren(mbox_wren),
      .q(mbox_rddata)
  );

  //instance ID: CT
  ct_mem ct (
      .address(ct_addr),
      .clock(CLOCK_50),
      .data(),
      .wren(1'b0),
      .q(ct_rddata)
  );

  //instance ID: PT (result mem)
  pt_mem PT (
      .address(pt_addr),
      .clock(CLOCK_50),
      .data(pt_wrdata),
      .wren(pt_wren),
      .q()
  );

  //reset Logic
  logic pc_rst_n;
  assign pc_rst_n = rst_n & (p_state != IDLE || mbox_rddata == 8'hFF);

  parallelcrack pc (
      .clk(CLOCK_50),
      .rst_n(pc_rst_n), 
      .en(crack_en),
      .rdy(crack_rdy),
      .key(crack_key),
      .key_valid(crack_key_valid),
      .ct_addr(ct_addr),
      .ct_rddata(ct_rddata),
      .pt_addr(pt_addr),
      .pt_wrdata(pt_wrdata),
      .pt_wren(pt_wren)
  );

  logic [23:0] latched_key;
  logic latched_key_valid;

  //state reg
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      p_state <= IDLE;
      latched_key <= 24'h0;
      latched_key_valid <= 1'b0;
    end else begin
      p_state <= n_state;

      //latch key logic
      if (crack_key_valid) begin
        latched_key <= crack_key;
        latched_key_valid <= 1'b1;
      end else if (n_state == START_CRACK && p_state == IDLE) begin
        //clear valid flag specifically when starting a NEW run
        latched_key_valid <= 1'b0; 
      end
    end
  end

  //next state and output logic
  always_comb begin
    n_state  = p_state;
    crack_en = 1'b0;

    //MBOX defaults
    mbox_addr = 8'd0;
    mbox_wren = 1'b0;
    mbox_wrdata = 8'd0;

    case (p_state)
      IDLE: begin
        //poll MBOX[0] for start signal (0xFF)
        mbox_addr = 8'd0;
        if (mbox_rddata == 8'hFF) begin
          n_state  = START_CRACK;
        end
      end

      START_CRACK: begin
        crack_en = 1'b1;
        //wait for acknowledgment
        if (crack_rdy == 1'b0) begin
            n_state = RUN;
        end
      end

      RUN: begin
        //wait for parallelcrack to finish
        if (crack_rdy) begin
            if (latched_key_valid || crack_key_valid) begin
                n_state = REPORT_FLAG;
            end else begin
                n_state = IDLE; 
            end
        end
      end

      REPORT_FLAG: begin
        mbox_addr = 8'd1;
        mbox_wrdata = 8'hFF;
        mbox_wren = 1'b1;
        n_state = REPORT_KEY1;
      end

      REPORT_KEY1: begin
        mbox_addr = 8'd2;
        mbox_wrdata = latched_key[23:16];
        mbox_wren = 1'b1;
        n_state = REPORT_KEY2;
      end

      REPORT_KEY2: begin
        mbox_addr = 8'd3;
        mbox_wrdata = latched_key[15:8];
        mbox_wren = 1'b1;
        n_state = REPORT_KEY3;
      end

      REPORT_KEY3: begin
        mbox_addr = 8'd4;
        mbox_wrdata = latched_key[7:0];
        mbox_wren = 1'b1;
        n_state = DONE;
      end

      DONE: begin
        mbox_addr = 8'd0;
        if (mbox_rddata == 8'd0) begin
           n_state = IDLE;
        end
      end
    endcase
  end

  //HEX display logic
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

  localparam DASH = 7'b0111111;
  localparam BLANK = 7'b1111111;

  always_comb begin
    //prioritize showing the key if valid
    if (latched_key_valid) begin
      //show KEY immediately
      HEX0 = seven_seg(latched_key[3:0]);
      HEX1 = seven_seg(latched_key[7:4]);
      HEX2 = seven_seg(latched_key[11:8]);
      HEX3 = seven_seg(latched_key[15:12]);
      HEX4 = seven_seg(latched_key[19:16]);
      HEX5 = seven_seg(latched_key[23:20]);
    end else if (p_state == RUN || p_state == START_CRACK) begin
      //blank while runnig
      HEX0 = BLANK;
      HEX1 = BLANK;
      HEX2 = BLANK;
      HEX3 = BLANK;
      HEX4 = BLANK;
      HEX5 = BLANK;
    end else begin
      //idle or done (failed) -> show dashes
      HEX0 = DASH;
      HEX1 = DASH;
      HEX2 = DASH;
      HEX3 = DASH;
      HEX4 = DASH;
      HEX5 = DASH;
    end
  end

endmodule : competition
