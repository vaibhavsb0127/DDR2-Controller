`timescale 1ns/1ps

module ddr2_controller #(
    parameter ROW_BITS  = 13, //2^3=8192 possible row address
    parameter COL_BITS  = 10,  //2^10=1024 possible column address
    parameter BANK_BITS = 3,   // 2^3=8 banks
    parameter DQ_WIDTH  = 16,  //dq means databus = 16 bits
    parameter BURST_LEN = 4,   // one command transfer 4 data words
    parameter CL        = 4,   //cl= cas latency

    // simulation timing values
  
    parameter T_INIT = 10, // initialization waiting period
    parameter T_RCD  = 2,  // row to column delay 
    parameter T_RP   = 2,  //precharge period
    parameter T_WR   = 2    // write recovery delay
)(
    input  wire clk,
    input  wire rst_n, // avtive low reset

    // User command interface
    input  wire cmd_valid, //  comes from tb
    output wire cmd_ready,  // ready to accept command
    input  wire cmd_we, //write operation 1= write  0=read

  input  wire [ROW_BITS+BANK_BITS+COL_BITS-1:0] cmd_addr, // user complete memory address

  input  wire [DQ_WIDTH-1:0] cmd_wdata [0:BURST_LEN-1], // write data

    // Read data
    output reg [DQ_WIDTH-1:0] rdata [0:BURST_LEN-1],
    output reg rdata_valid,

    // Initialization
    output reg init_done,

    // DDR2 interface commands/control signals
    output reg ddr_cke, // clock enable
    output reg ddr_cs_n, // active low cheap select
    output reg ddr_ras_n, // row address strobe 
    output reg ddr_cas_n, // column address strobe  both are used for command encoding
    output reg ddr_we_n,  // active low write enable

  output reg [BANK_BITS-1:0] ddr_ba, // selects bank
    output reg [ROW_BITS-1:0]  ddr_addr,

    output reg ddr_odt, // on die termination

  inout wire [DQ_WIDTH-1:0] ddr_dq, // actual data bus and bidirectional
    inout wire ddr_dqs,
    inout wire ddr_dqs_n
);

    // =====================================================
    // STATES
    // =====================================================

    localparam S_INIT         = 4'd0; // initialize ddr2
    localparam S_IDLE         = 4'd1; // wait for user command

    localparam S_ACT          = 4'd2; // active row
    localparam S_ACT_WAIT     = 4'd3;  //wait trcd

    localparam S_WRITE        = 4'd4;  // write command+first data
    localparam S_WRITE_BURST  = 4'd5;  //remaining write data
    localparam S_WRITE_WAIT   = 4'd6;  // wait recovery

    localparam S_READ         = 4'd7; //read command
    localparam S_READ_WAIT    = 4'd8;  //wait cas latency
    localparam S_READ_CAPTURE = 4'd9;  // capture read data

    localparam S_PRE          = 4'd10;
    localparam S_PRE_WAIT     = 4'd11;


    // =====================================================
    // REGISTERS
    // =====================================================

    reg [3:0] state;

    reg [15:0] timer;

    reg [ROW_BITS-1:0]  lat_row;
    reg [BANK_BITS-1:0] lat_bank;
    reg [COL_BITS-1:0]  lat_col;
  
    reg lat_we;

    integer burst_idx;


    // =====================================================
    // DQ DRIVER
    // =====================================================

    reg dq_oe;
    reg [DQ_WIDTH-1:0] dq_out;

    assign ddr_dq = dq_oe ? dq_out : {DQ_WIDTH{1'bz}};

    assign ddr_dqs   = 1'bz;
    assign ddr_dqs_n = 1'bz;

    // =====================================================
    // COMMAND READY
    // =====================================================

    assign cmd_ready =(state == S_IDLE) && init_done;

    // =====================================================
    // DDR OUTPUT LOGIC
    // =====================================================

    always @(*) begin

        // Default NOP
        ddr_cke  = 1'b1;

        ddr_cs_n  = 1'b1;
        ddr_ras_n = 1'b1;
        ddr_cas_n = 1'b1;
        ddr_we_n  = 1'b1;

        ddr_ba   = lat_bank;
        ddr_addr = {ROW_BITS{1'b0}};

        ddr_odt = 1'b0;

        dq_oe  = 1'b0;
        dq_out = {DQ_WIDTH{1'b0}};


        case (state)

            // =================================================
            // INITIALIZATION
            // =================================================

            S_INIT: begin

                // PRECHARGE ALL
                ddr_cs_n  = 1'b0;
                ddr_ras_n = 1'b0;
                ddr_cas_n = 1'b1;
                ddr_we_n  = 1'b0;  //0010=precharge command

              ddr_addr[10] = 1'b1;  // addr[10]=1 precharge all

            end

            // =================================================
            // ACTIVATE = it opens the row inside selected bank
            // =================================================

            S_ACT: begin  

                ddr_cs_n  = 1'b0;
                ddr_ras_n = 1'b0;
                ddr_cas_n = 1'b1;
                ddr_we_n  = 1'b1;  // 0011= activate 

                ddr_ba   = lat_bank;
                ddr_addr = lat_row; 
              //"DDR2, I am selecting you. Execute an ACTIVATE command. Go to the bank stored in lat_bank and open the row stored in lat_row."

            end

            // =================================================
            // WRITE COMMAND + FIRST DATA
            // =================================================

            S_WRITE: begin

                ddr_cs_n  = 1'b0;
                ddr_ras_n = 1'b1;
                ddr_cas_n = 1'b0;
                ddr_we_n  = 1'b0;   //0100 tells ddr2 to write 

                ddr_ba   = lat_bank;
                ddr_addr = lat_col;

                // First burst word
                dq_oe  = 1'b1;
              dq_out = cmd_wdata[0];  //Put the first data word on the DQ bus

            end


            // =================================================
          // WRITE BURST  send s the next words
            // =================================================

            S_WRITE_BURST: begin

                dq_oe  = 1'b1;
                dq_out = cmd_wdata[burst_idx];

            end


            // =================================================
            // READ COMMAND
            // =================================================

            S_READ: begin

                ddr_cs_n  = 1'b0;
                ddr_ras_n = 1'b1;
                ddr_cas_n = 1'b0;
                ddr_we_n  = 1'b1;  //0101 tells ddr2 to perform read

                ddr_ba   = lat_bank;
                ddr_addr = lat_col;

            end


            // =================================================
            // PRECHARGE
            // =================================================

            S_PRE: begin

                ddr_cs_n  = 1'b0;
                ddr_ras_n = 1'b0;
                ddr_cas_n = 1'b1;
                ddr_we_n  = 1'b0;

                ddr_ba = lat_bank;

            end


            default: begin
            end

        endcase

    end


    // =====================================================
    // MAIN FSM
    // =====================================================

    always @(posedge clk or negedge rst_n) begin

      if (!rst_n) begin   //after reset start the initialization state

            state       <= S_INIT;

            timer       <= T_INIT;  //timer is used to count clock cycles

            init_done   <= 1'b0;   //o=initialization not complete 1=initialization is complete
            rdata_valid <= 1'b0;

            lat_row     <= 0;
            lat_bank    <= 0;
            lat_col     <= 0;
            lat_we      <= 0;

            burst_idx   <= 0;

          for (integer k = 0; k < BURST_LEN; k = k + 1) begin
            
                rdata[k] <= 0;

            end

        end

        else begin

            // Default
            rdata_valid <= 1'b0;

            // Timer countdown
            if (timer > 0)
                timer <= timer - 1;

            case (state)

                // =================================================
                // INITIALIZATION
                // =================================================

                S_INIT: begin

                    if (timer == 0) begin

                        init_done <= 1'b1;

                        state <= S_IDLE;

                    end
                  
                end


                // =================================================
                // IDLE
                // =================================================

                S_IDLE: begin

                    if (cmd_valid && cmd_ready) begin

                        // Address format:
                        //
                        // [25:13] = ROW
                        // [12:10] = BANK
                        // [9:0]   = COLUMN

                      lat_row <= cmd_addr[ ROW_BITS+BANK_BITS+COL_BITS-1 -: ROW_BITS ];

                        lat_bank <= cmd_addr[ COL_BITS+BANK_BITS-1 -: BANK_BITS ];

                        lat_col <=  cmd_addr[ COL_BITS-1:0 ];

                        lat_we <= cmd_we;

                        burst_idx <= 0;

                        timer <= T_RCD;

                        state <= S_ACT;

                    end

                end


                // =================================================
                // ACTIVATE
                // =================================================

                S_ACT: begin

                    state <= S_ACT_WAIT;

                end


                // =================================================
                // WAIT tRCD
                // =================================================

                S_ACT_WAIT: begin

                    if (timer == 0) begin

                        burst_idx <= 0;

                        if (lat_we) begin

                            state <= S_WRITE;

                        end

                        else begin

                            state <= S_READ;

                            timer <= CL;

                        end

                    end

                end


                // =================================================
                // WRITE
                // =================================================

                S_WRITE: begin

                    // First data word is already on DQ

                    burst_idx <= 1;

                    timer <= T_WR;

                    state <= S_WRITE_BURST;

                end


                // =================================================
                // WRITE BURST
                // =================================================

                S_WRITE_BURST: begin

                    if (burst_idx == BURST_LEN-1) begin

                        state <= S_WRITE_WAIT;

                    end

                    else begin

                        burst_idx <= burst_idx + 1;

                    end

                end


                // =================================================
                // WRITE RECOVERY
                // =================================================

                S_WRITE_WAIT: begin

                    if (timer == 0) begin

                        timer <= T_RP;

                        state <= S_PRE;

                    end

                end


                // =================================================
                // READ COMMAND
                // =================================================

                S_READ: begin

                    state <= S_READ_WAIT;

                end


                // =================================================
                // CAS LATENCY
                // =================================================

                S_READ_WAIT: begin

                    if (timer == 0) begin

                        burst_idx <= 0;

                        state <= S_READ_CAPTURE;

                    end

                end


                // =================================================
                // READ DATA CAPTURE
                // =================================================

                S_READ_CAPTURE: begin

                    rdata[burst_idx] <= ddr_dq;

                    if (burst_idx == BURST_LEN-1) begin

                        rdata_valid <= 1'b1;

                        timer <= T_RP;

                        state <= S_PRE;

                    end

                    else begin

                        burst_idx <= burst_idx + 1;

                    end

                end


                // =================================================
                // PRECHARGE
                // =================================================

                S_PRE: begin

                    state <= S_PRE_WAIT;

                end


                // =================================================
                // PRECHARGE WAIT
                // =================================================

                S_PRE_WAIT: begin

                    if (timer == 0) begin

                        state <= S_IDLE;

                    end

                end

                default: begin

                    state <= S_INIT;

                end

            endcase

        end

    end

endmodule



