module init (
    input logic clk,
    input logic rst_n,
    input logic en,
    output logic rdy,
    output logic [7:0] addr,
    output logic [7:0] wrdata,
    output logic wren
);
  // your code here
  logic [7:0] count = 0;

  typedef enum logic [2:0] {
    IDLE  = 3'd0,
    WRITE = 3'd1,
    RDY   = 3'd2
  } state_t;
  state_t p_state, n_state;

  always_ff @(posedge clk) begin : STATE
    if (!rst_n) begin
      p_state <= IDLE;
    end else begin
      p_state <= n_state;
    end
  end

  always_ff @(posedge clk) begin : INIT
    if (!rst_n) begin
      count  <= 0;
      addr   <= 0;
      wren   <= 0;
      wrdata <= 0;
    end
    else if (p_state == WRITE) begin
      addr   <= count;
      wrdata <= count;
      wren   <= 1;
      count  <= count + 1'b1;
    end else begin
      count  <= 0;
      addr   <= 0;
      wren   <= 0;
      wrdata <= 0;
    end
  end

  always_comb begin : N_STATE
    unique case (p_state)
      IDLE:  n_state = RDY;
      WRITE: n_state = count == 255 ? RDY : WRITE;
      RDY:   n_state = en == 1 ? WRITE : RDY;
      default: n_state = IDLE;
    endcase
  end

  always_comb begin : OUTPUT
    rdy = p_state == RDY ? 1 : 0;
  end

endmodule : init
