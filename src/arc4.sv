module arc4 (
    input logic clk,
    input logic rst_n,
    input logic en,
    output logic rdy,
    input logic [23:0] key,
    output logic [7:0] ct_addr,
    input logic [7:0] ct_rddata,
    output logic [7:0] pt_addr,
    input logic [7:0] pt_rddata,
    output logic [7:0] pt_wrdata,
    output logic pt_wren,
    output logic success //new success port
);

  // your code here
  //states for mem arbitration
  typedef enum logic [2:0] {
    IDLE = 3'd0,
    INIT = 3'd1,
    KSA  = 3'd2,
    PRGA = 3'd3,
    DONE = 3'd4
  } state_t;

  state_t p_state, n_state;

  //logics for init
  logic [7:0] address_init, data_init;
  logic rdy_init, wren_init;

  //logics for ksa
  logic [7:0] address_ksa, wrdata_ksa, rddata_ksa;
  logic rdy_ksa, wren_ksa;

  //logics for prga
  logic [7:0] address_prga, wrdata_prga, rddata_prga;
  logic rdy_prga, wren_prga;

  //s_mem io
  logic [7:0] s_address, s_wrdata, s_rddata;
  logic s_wren;

  //S_MEM ARBITER
  always_comb begin : S_MEM_ARBITER
    unique case (p_state)
      INIT: begin
        s_address = address_init;
        s_wrdata = data_init;
        s_wren = wren_init;
      end
      KSA: begin
        s_address = address_ksa;
        s_wrdata = wrdata_ksa;
        s_wren = wren_ksa;
      end
      PRGA: begin
        s_address = address_prga;
        s_wrdata = wrdata_prga;
        s_wren = wren_prga;
      end
      default: begin
        s_address = 0;
        s_wrdata = 0;
        s_wren = 0;
      end
    endcase
  end

  always_ff @(posedge clk) begin : STATE_TRANSITION
    if (!rst_n) p_state <= IDLE;
    else p_state <= n_state;
  end

  always_comb begin : N_STATE
    case (p_state)
      IDLE: n_state = en ? INIT : IDLE;
      INIT: n_state = rdy_init ? KSA : INIT;
      KSA: n_state = rdy_ksa ? PRGA : KSA;
      PRGA: n_state = rdy_prga ? DONE : PRGA;
      DONE: n_state = IDLE;
      default: n_state = IDLE;
    endcase
  end

  //rdy out
  assign rdy = p_state == IDLE ? 1 : 0;

  s_mem s (
      .address(s_address),
      .clock(clk),
      .data(s_wrdata),
      .wren(s_wren),
      .q(s_rddata)
  );

  init i (
      .clk(clk),
      .rst_n(rst_n),
      .en(en),
      .rdy(rdy_init),
      .addr(address_init),
      .wrdata(data_init),
      .wren(wren_init)
  );

  ksa k (
      .clk(clk),
      .rst_n(rst_n),
      .en(n_state == KSA),
      .rdy(rdy_ksa),
      .key(key),
      .addr(address_ksa),
      .rddata(s_rddata),
      .wrdata(wrdata_ksa),
      .wren(wren_ksa)
  );

  prga p (
      .clk(clk),
      .rst_n(rst_n),
      .en(n_state == PRGA),
      .rdy(rdy_prga),
      .key(key),
      .s_addr(address_prga),
      .s_rddata(s_rddata),
      .s_wrdata(wrdata_prga),
      .s_wren(wren_prga),
      .ct_addr(ct_addr),
      .ct_rddata(ct_rddata),
      .pt_addr(pt_addr),
      .pt_rddata(pt_rddata),
      .pt_wrdata(pt_wrdata),
      .pt_wren(pt_wren),
      .success(success) //connected success output
  );

endmodule : arc4
