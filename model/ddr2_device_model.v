`timescale 1ns/1ps

module ddr2_device_model #(
    parameter ROW_BITS  = 13,
    parameter COL_BITS  = 10,
    parameter BANK_BITS = 3,
    parameter DQ_WIDTH  = 16,
    parameter BURST_LEN = 4,
    parameter CL        = 4
)(
    input wire clk,
    input wire rst_n,

    input wire cke,

    input wire cs_n,
    input wire ras_n,  // these four signls tells the ddr2 device what command the controller is sending
    input wire cas_n,
    input wire we_n,

    input wire [BANK_BITS-1:0] ba,
    input wire [ROW_BITS-1:0]  addr,

    inout wire [DQ_WIDTH-1:0] dq,

    inout wire dqs,
    inout wire dqs_n
);


    // =====================================================
    // MEMORY
    //
    // Small simulation memory:
    //
    // 8 banks
    // 16 rows
    // 64 columns
    //
    // This is intentionally smaller than a real DDR2.
    // =====================================================

    reg [DQ_WIDTH-1:0] mem [0:(1<<BANK_BITS)-1] [0:15][0:63];

    // Open row for every bank

    reg [ROW_BITS-1:0] open_row [0:(1<<BANK_BITS)-1];

    reg row_open[0:(1<<BANK_BITS)-1];


    integer b;
    integer r;
    integer c;


    // =====================================================
    // DQ DRIVER
    // =====================================================

    reg dq_oe;

    reg [DQ_WIDTH-1:0] dq_out;


    assign dq = dq_oe ?  dq_out : {DQ_WIDTH{1'bz}};

    assign dqs   = 1'bz;
    assign dqs_n = 1'bz;


    // =====================================================
    // WRITE CONTROL
    // =====================================================

    reg write_active;

    reg [BANK_BITS-1:0] write_bank;

    reg [ROW_BITS-1:0] write_row;

    reg [COL_BITS-1:0] write_col;

    integer write_count;

    // =====================================================
    // READ CONTROL
    // =====================================================

    reg read_active;

    reg [BANK_BITS-1:0] read_bank;

    reg [ROW_BITS-1:0] read_row;

    reg [COL_BITS-1:0] read_col;

    integer read_count;

    integer read_delay;

    // =====================================================
    // MEMORY INITIALIZATION
    // =====================================================

    initial begin

        for (b = 0; b < (1 << BANK_BITS); b = b + 1) begin
          
            row_open[b] = 1'b0;

            open_row[b] = 0;

            for (r = 0; r < 16; r = r + 1) begin

              for (c = 0; c < 64; c = c + 1) begin

                    mem[b][r][c] = 0;

                end

            end

        end

    end


    // =====================================================
    // READ DATA DRIVER
    // =====================================================

    always @(*) begin

        dq_oe  = 1'b0;

        dq_out = 0;

      if (read_active && (read_delay == 0)) begin

            dq_oe = 1'b1;

            dq_out =  mem[ read_bank ][ read_row[3:0]][(read_col + read_count) % 64];
        end
    end

    // =====================================================
    // DDR2 BEHAVIOR
    // =====================================================

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            write_active <= 1'b0;

            read_active <= 1'b0;

            write_count <= 0;

            read_count <= 0;

            read_delay <= 0;


          for (b = 0; b < (1 << BANK_BITS); b = b + 1) begin

                row_open[b] <= 1'b0;

                open_row[b] <= 0;

            end

        end

        else if (cke) begin

            // =================================================
            // COMMAND DECODE
            // =================================================

            if (!cs_n) begin

                case ({ras_n, cas_n, we_n})

                    // =================================================
                    // ACTIVATE
                    // =================================================

                    3'b011: begin

                        row_open[ba] <= 1'b1;

                        open_row[ba] <= addr;


                        $display("[%0t] DDR2 ACTIVATE bank=%0d row=%0d", $time,ba,addr);
                    end

                    // =================================================
                    // WRITE
                    // =================================================

                    3'b100: begin

                        if (row_open[ba]) begin

                            // First burst word

                            mem[ ba ][open_row[ba][3:0]][ addr[COL_BITS-1:0] % 64] <= dq;

                            write_active <= 1'b1;

                            write_bank <= ba;

                            write_row <= open_row[ba];

                            write_col <= addr[COL_BITS-1:0];

                            write_count <= 1;

                            $display( "[%0t] DDR2 WRITE bank=%0d col=%0d",$time,ba,addr[COL_BITS-1:0] );

                            $display( "[%0t] DDR2 WRITE DATA[%0d] = %h", $time,0, dq );

                        end

                    end

                    // =================================================
                    // READ
                    // =================================================

                    3'b101: begin

                        if (row_open[ba]) begin

                            read_active <= 1'b1;

                            read_bank <= ba;

                            read_row <= open_row[ba];

                            read_col <= addr[COL_BITS-1:0];

                            read_count <= 0;

                            read_delay <= CL;

                            $display("[%0t] DDR2 READ bank=%0d col=%0d", $time,  ba, addr[COL_BITS-1:0]);
                        end
                    end

                    // =================================================
                    // PRECHARGE
                    // =================================================

                    3'b110: begin

                        row_open[ba] <= 1'b0;

                        $display( "[%0t] DDR2 PRECHARGE bank=%0d", $time, ba );

                    end
                  
                    default: begin
                    end

                endcase

            end

            // =================================================
            // REMAINING WRITE BURST
            // =================================================

            if (write_active) begin

                mem[ write_bank ][ write_row[3:0] ][ (write_col + write_count) % 64] <= dq;

                $display( "[%0t] DDR2 WRITE DATA[%0d] = %h", $time, write_count, dq);

                if (write_count == BURST_LEN-1) begin

                    write_active <= 1'b0;
                end
                else begin
                  
                    write_count <= write_count + 1;
                end
            end
          
            // =================================================
            // READ LATENCY / BURST
            // =================================================

            if (read_active) begin

                if (read_delay > 0) begin

                    read_delay <= read_delay - 1;
                end

                else if (read_count == BURST_LEN-1) begin

                    read_active <= 1'b0;

                end

                else begin

                    read_count <= read_count + 1;

                end

            end

        end

    end

endmodule