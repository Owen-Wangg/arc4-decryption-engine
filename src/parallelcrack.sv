module parallelcrack (
    input logic clk,
    input logic rst_n,
    input logic en,
    output logic rdy,
    output logic [23:0] key,
    output logic key_valid,
    output logic [7:0] ct_addr,
    input logic [7:0] ct_rddata
);
  // your code here
  logic [7:0] ct1_addr, ct2_addr;
  logic [7:0] ct_addr_reg, pt_addr_reg;
  logic [7:0] ct1_rddata, ct2_rddata, ct_data;
  logic ct_wren, pt_wren;
  logic init_rdy, pt_rdy, c1_rdy, c2_rdy;
  logic [23:0] key1, key2;
  logic key1_valid, key2_valid;
  logic [7:0] pt1_addr, pt2_addr;
  logic [7:0] pt1_rddata, pt2_rddata;
  logic c_en;
  logic [7:0] pt_data, pt_rddata;
  logic [7:0] c1_ct_addr, c2_ct_addr;

  // this memory must have the length-prefixed plaintext if key_valid
  pt_mem pt (
      .address(pt_addr_reg),
      .clock(clk),
      .data(pt_data),
      .wren(pt_wren),
      .q(pt_rddata)
  );

  //local ct mems
  ct_mem ct1 (
      .address(ct1_addr),
      .clock(clk),
      .data(ct_data),
      .wren(ct_wren),
      .q(ct1_rddata)
  );

  ct_mem ct2 (
      .address(ct2_addr),
      .clock(clk),
      .data(ct_data),
      .wren(ct_wren),
      .q(ct2_rddata)
  );

  // for this task only, you may ADD ports to crack
  crack c1 (
      .clk(clk),
      .rst_n(rst_n),
      .en(c_en),
      .rdy(c1_rdy),
      .key(key1),
      .key_start_index(5'd0),
      .key_increase(5'd2),
      .key_valid(key1_valid),
      .ct_addr(c1_ct_addr),
      .ct_rddata(ct1_rddata),
      .pt_addr(pt_addr_reg),
      .pt_rddata(pt1_rddata)
  );
  crack c2 (
      .clk(clk),
      .rst_n(rst_n),
      .en(c_en),
      .rdy(c2_rdy),
      .key(key2),
      .key_start_index(5'd1),
      .key_increase(5'd2),
      .key_valid(key2_valid),
      .ct_addr(c2_ct_addr),
      .ct_rddata(ct2_rddata),
      .pt_addr(pt_addr_reg),
      .pt_rddata(pt2_rddata)
  );
  // your code here

  typedef enum logic [3:0] {
    IDLE = 4'd0,
    INIT_READ = 4'd1,
    INIT_WRITE = 4'd5,
    CRACK = 4'd2,
    PT_READ = 4'd4,
    PT_WRITE = 4'd6,
    DONE = 4'd3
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

  always_comb begin : N_STATE
    unique case (p_state)
      IDLE: n_state = en ? INIT_READ : IDLE;
      INIT_READ: n_state = INIT_WRITE;
      INIT_WRITE: n_state = init_rdy ? CRACK : INIT_READ;
      CRACK: n_state = ((c1_rdy && c2_rdy) || key1_valid || key2_valid) ? PT_READ : CRACK;
      PT_READ: n_state = PT_WRITE;
      PT_WRITE: n_state = pt_rdy ? DONE : PT_READ;
      DONE: n_state = IDLE;
      default: ;
    endcase
  end

  always_ff @(posedge clk) begin : REGISTERS
    if (!rst_n) begin
      ct_addr_reg <= 0;
      pt_addr_reg <= 0;
      init_rdy <= 0;
      pt_rdy <= 0;
      key <= 0;
      key_valid <= 0;
    end else begin
      unique case (p_state)
        IDLE: begin
          ct_addr_reg <= 0;
          pt_addr_reg <= 0;
        end

        INIT_WRITE: begin
          ct_addr_reg <= ct_addr_reg + 1'b1;
          if (ct_addr_reg == 255) begin
            ct_addr_reg <= 0;  //reset ct for pt cpy
            init_rdy <= 1;  //need +1 cycle to get last data written
          end
        end

        CRACK: begin
          if (key1_valid) begin
            key <= key1;
            key_valid <= 1;
          end else if (key2_valid) begin
            key <= key2;
            key_valid <= 1;
          end
        end

        PT_WRITE: begin
          pt_addr_reg <= pt_addr_reg + 1'b1;
          if (pt_addr_reg == 255) pt_rdy <= 1;  //need +1 cycle to get last data written
        end

        default: ;
      endcase
    end
  end

  always_comb begin : OUTPUTS

    c_en = 0;
    rdy = 0;
    ct_addr = ct_addr_reg;
    ct_wren = 0;
    ct_data = 0;
    pt_wren = 0;
    pt_data = 0;
    ct1_addr = 0;
    ct2_addr = 0;
    unique case (p_state)
      IDLE: begin
        rdy = 1;
      end

      INIT_WRITE: begin
        ct_data  = ct_rddata;
        ct1_addr = ct_addr_reg;
        ct2_addr = ct_addr_reg;
        ct_wren  = 1;
        if (init_rdy) c_en = 1;
      end

      CRACK: begin
        ct1_addr = c1_ct_addr;
        ct2_addr = c2_ct_addr;
      end

      PT_WRITE: begin
        if (c1_rdy) begin
          pt_data = pt1_rddata;
        end else if (c2_rdy) begin
          pt_data = pt2_rddata;
        end
        pt_wren = 1;
      end

      default: ;
    endcase
  end

endmodule : parallelcrack
