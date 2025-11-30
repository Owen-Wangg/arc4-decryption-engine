module parallelcrack #(
    parameter N_CORES = 24
)(
    input logic clk,
    input logic rst_n,
    input logic en,
    output logic rdy,
    output logic [23:0] key,
    output logic key_valid,
    //ct ports (read-only for crack)
    output logic [7:0] ct_addr,
    input logic [7:0] ct_rddata,
    //pt ports (write-only for result)
    output logic [7:0] pt_addr,
    output logic [7:0] pt_wrdata,
    output logic pt_wren
);

  //FSM Signals
  logic [7:0] ct_addr_reg, pt_addr_reg;
  logic [7:0] ct_data; //data being written to all CT mems
  logic ct_wren;       //write enable for all CT mems
  logic init_rdy, pt_rdy, c_en;
  logic [7:0] pt_data; //data being written to global PT mem
  logic pt_wren_int;   //internal write enable signal

  //signals connecting to cores
  //arrays to handle N connections
  logic [23:0] core_keys [N_CORES];
  logic core_valid [N_CORES];
  logic core_rdy [N_CORES];
  logic [7:0] core_ct_addr [N_CORES];   //address requested by each core
  logic [7:0] core_ct_rddata [N_CORES]; //data read by each core
  logic [7:0] core_pt_rddata [N_CORES]; //plaintext from each core

  //track which core found the key to read its plaintext later
  integer winner_index;
  logic winner_found;

  //global pt mem is now external (in competition.sv)
  //drive the ports with our internal logic
  assign pt_addr = pt_addr_reg;
  assign pt_wrdata = pt_data;
  assign pt_wren = pt_wren_int;

  //create N cores and N mems
  genvar i;
  generate
    for (i = 0; i < N_CORES; i++) begin : gen_cores
      
      //cocal CT mem for this core
      //mux logic
      //during INIT_WRITE: FSM controls address/data (write copy)
      //during CRACK: core controls address (read)
      logic [7:0] local_mem_addr;
      logic local_mem_wren;
      
      assign local_mem_addr = (ct_wren) ? ct_addr_reg : core_ct_addr[i];
      assign local_mem_wren = ct_wren; //FSM drives write enable

      ct_mem ct_inst (
          .address(local_mem_addr),
          .clock(clk),
          .data(ct_data), //broadcast data from FSM
          .wren(local_mem_wren),
          .q(core_ct_rddata[i])
      );

      //crack core
      crack c_inst (
          .clk(clk),
          .rst_n(rst_n),
          .en(c_en),
          .rdy(core_rdy[i]),
          .key(core_keys[i]),
          //distribute keys
          .key_start_index(5'(i)), 
          .key_increase(5'(N_CORES)),
          .key_valid(core_valid[i]),
          .ct_addr(core_ct_addr[i]),
          .ct_rddata(core_ct_rddata[i]),
          .pt_addr(pt_addr_reg), //FSM controls read address for PT copy
          .pt_rddata(core_pt_rddata[i])
      );
    end
  endgenerate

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

  //next state logic
  always_comb begin : N_STATE
    //logic to check if all cores are done
    logic all_cores_done;
    all_cores_done = 1'b1;
    for (int k = 0; k < N_CORES; k++) begin
       if (!core_rdy[k]) all_cores_done = 1'b0;
    end

    unique case (p_state)
      IDLE: n_state = en ? INIT_READ : IDLE;
      INIT_READ: n_state = INIT_WRITE;
      INIT_WRITE: n_state = init_rdy ? CRACK : INIT_READ;
      CRACK: begin 
          if (winner_found) n_state = PT_READ; //found key
          else if (all_cores_done) n_state = IDLE; //failed (all finished, none found)
          else n_state = CRACK;
      end
      PT_READ: n_state = PT_WRITE;
      PT_WRITE: n_state = pt_rdy ? DONE : PT_READ;
      DONE: n_state = IDLE;
      default: ;
    endcase
  end

  //registers and data path
  always_ff @(posedge clk) begin : REGISTERS
    if (!rst_n) begin
      ct_addr_reg <= 0;
      pt_addr_reg <= 0;
      init_rdy <= 0;
      pt_rdy <= 0;
      key <= 0;
      key_valid <= 0;
      winner_index <= 0;
      winner_found <= 0;
    end else begin
      unique case (p_state)
        IDLE: begin
          ct_addr_reg <= 0;
          pt_addr_reg <= 0;
          winner_found <= 0;
          key_valid <= 0;
        end

        INIT_WRITE: begin
          ct_addr_reg <= ct_addr_reg + 1'b1;
          if (ct_addr_reg == 255) begin
            ct_addr_reg <= 0;  //reset ct for pt cpy
            init_rdy <= 1;  //need +1 cycle to get last data written
          end
        end

        CRACK: begin
          //check all cores to see if anyone found the key
          for (int k = 0; k < N_CORES; k++) begin
             if (core_valid[k]) begin
                 key <= core_keys[k];
                 key_valid <= 1;
                 winner_index <= k; //remembering winner
                 winner_found <= 1;
             end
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

  //output logic
  always_comb begin : OUTPUTS
    c_en = 0;
    rdy = 0;
    ct_addr = ct_addr_reg; //address to read global CT (input port)
    ct_wren = 0;           //controls internal CT mems
    ct_data = 0;
    pt_wren_int = 0;
    pt_data = 0;

    unique case (p_state)
      IDLE: begin
        rdy = 1;
      end

      INIT_WRITE: begin
        //read from input, write to ALL internal CT mems
        ct_data  = ct_rddata; 
        ct_wren  = 1;
        if (init_rdy) c_en = 1; //start cores on last cycle
      end

      CRACK: begin
        //cores are running
      end

      PT_WRITE: begin
        //read from the WINNER's PT mem
        pt_data = core_pt_rddata[winner_index];
        pt_wren_int = 1;
      end

      default: ;
    endcase
  end

endmodule : parallelcrack
