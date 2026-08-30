`timescale 1ns/1ps

`include "ddr2_device_model.v"
`include "ddr2_controller.sv"


module ddr2_tb;

    // =====================================================
    // PARAMETERS
    // =====================================================

    localparam ROW_BITS  = 13;
    localparam COL_BITS  = 10;
    localparam BANK_BITS = 3;
    localparam DQ_WIDTH  = 16;
    localparam BURST_LEN = 4;
    localparam CL        = 4;


    // =====================================================
    // CLOCK / RESET
    // =====================================================

    reg clk;
    reg rst_n;

    initial clk = 0;

    always #5 clk = ~clk;


    // =====================================================
    // USER COMMAND INTERFACE
    // =====================================================

    reg  cmd_valid;
    wire cmd_ready;
    reg  cmd_we;

    reg [ROW_BITS+BANK_BITS+COL_BITS-1:0] cmd_addr;

    reg [DQ_WIDTH-1:0] cmd_wdata [0:BURST_LEN-1];


    // =====================================================
    // READ DATA
    // =====================================================

    wire [DQ_WIDTH-1:0] rdata [0:BURST_LEN-1];
    wire rdata_valid;
    wire init_done;


    // =====================================================
    // DDR2 SIGNALS
    // =====================================================

    wire ddr_cke;
    wire ddr_cs_n;
    wire ddr_ras_n;
    wire ddr_cas_n;
    wire ddr_we_n;
    wire ddr_odt;

    wire [BANK_BITS-1:0] ddr_ba;
    wire [ROW_BITS-1:0]  ddr_addr;

    wire [DQ_WIDTH-1:0] ddr_dq;
    wire ddr_dqs;
    wire ddr_dqs_n;


    integer i;
    integer errors;


    // =====================================================
    // CONTROLLER INSTANCE
    // =====================================================

    ddr2_controller #(
        .ROW_BITS(ROW_BITS),
        .COL_BITS(COL_BITS),
        .BANK_BITS(BANK_BITS),
        .DQ_WIDTH(DQ_WIDTH),
        .BURST_LEN(BURST_LEN),
        .CL(CL),
        .T_INIT(10),
        .T_RCD(2),
        .T_RP(2),
        .T_WR(2)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),

        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_we(cmd_we),
        .cmd_addr(cmd_addr),
        .cmd_wdata(cmd_wdata),

        .rdata(rdata),
        .rdata_valid(rdata_valid),

        .init_done(init_done),

        .ddr_cke(ddr_cke),
        .ddr_cs_n(ddr_cs_n),
        .ddr_ras_n(ddr_ras_n),
        .ddr_cas_n(ddr_cas_n),
        .ddr_we_n(ddr_we_n),

        .ddr_ba(ddr_ba),
        .ddr_addr(ddr_addr),

        .ddr_odt(ddr_odt),

        .ddr_dq(ddr_dq),
        .ddr_dqs(ddr_dqs),
        .ddr_dqs_n(ddr_dqs_n)
    );


    // =====================================================
    // DDR2 DEVICE MODEL INSTANCE
    // =====================================================

    ddr2_device_model #(
        .ROW_BITS(ROW_BITS),
        .COL_BITS(COL_BITS),
        .BANK_BITS(BANK_BITS),
        .DQ_WIDTH(DQ_WIDTH),
        .BURST_LEN(BURST_LEN),
        .CL(CL)
    ) dram (
        .clk(clk),
        .rst_n(rst_n),

        .cke(ddr_cke),

        .cs_n(ddr_cs_n),
        .ras_n(ddr_ras_n),
        .cas_n(ddr_cas_n),
        .we_n(ddr_we_n),

        .ba(ddr_ba),
        .addr(ddr_addr),

        .dq(ddr_dq),
        .dqs(ddr_dqs),
        .dqs_n(ddr_dqs_n)
    );


    // =====================================================
    // WRITE TASK
    // =====================================================

    task do_write;

        input [ROW_BITS+BANK_BITS+COL_BITS-1:0] address;

        begin

            wait(cmd_ready);

            @(negedge clk);

            cmd_valid = 1'b1;
            cmd_we    = 1'b1;
            cmd_addr  = address;


            for (i = 0; i < BURST_LEN; i = i + 1) begin

                cmd_wdata[i] =
                    16'hA000 + address[COL_BITS-1:0] + i;

            end


            $display("");
            $display("======================================");
            $display("WRITE REQUEST");
            $display("Address = %h", address);

            $display(
                "Row = %0d  Bank = %0d  Column = %0d",
                address[25:13],
                address[12:10],
                address[9:0]
            );


            for (i = 0; i < BURST_LEN; i = i + 1) begin

                $display(
                    "WRITE DATA[%0d] = %h",
                    i,
                    cmd_wdata[i]
                );

            end


            $display("======================================");


            @(posedge clk);

            @(negedge clk);

            cmd_valid = 1'b0;
            cmd_we    = 1'b0;

        end

    endtask


    // =====================================================
    // READ TASK
    // =====================================================

    task do_read;

        input [ROW_BITS+BANK_BITS+COL_BITS-1:0] address;

        begin

            wait(cmd_ready);

            @(negedge clk);

            cmd_valid = 1'b1;
            cmd_we    = 1'b0;
            cmd_addr  = address;


            $display("");
            $display("======================================");
            $display("READ REQUEST");
            $display("Address = %h", address);

            $display(
                "Row = %0d  Bank = %0d  Column = %0d",
                address[25:13],
                address[12:10],
                address[9:0]
            );

            $display("======================================");


            @(posedge clk);

            @(negedge clk);

            cmd_valid = 1'b0;


            wait(rdata_valid);


            $display("");
            $display("READ RESPONSE");


            for (i = 0; i < BURST_LEN; i = i + 1) begin

                $display(
                    "READ DATA[%0d] = %h",
                    i,
                    rdata[i]
                );


                if (
                    rdata[i] !==
                    (16'hA000 + address[COL_BITS-1:0] + i)
                ) begin

                    $display(
                        "ERROR: index=%0d got=%h expected=%h",
                        i,
                        rdata[i],
                        16'hA000 +
                        address[COL_BITS-1:0] + i
                    );

                    errors = errors + 1;

                end

                else begin

                    $display(
                        "PASS : index=%0d data=%h",
                        i,
                        rdata[i]
                    );

                end

            end

        end

    endtask


    // =====================================================
    // MAIN TEST
    // =====================================================

    initial begin

        errors = 0;

        cmd_valid = 0;
        cmd_we    = 0;
        cmd_addr  = 0;

        rst_n = 0;


        for (i = 0; i < BURST_LEN; i = i + 1) begin

            cmd_wdata[i] = 0;

        end


        // =================================================
        // RESET
        // =================================================

        repeat (3)
            @(posedge clk);

        rst_n = 1;


        $display("");
        $display("======================================");
        $display(" DDR2 SIMPLE BEHAVIORAL SIMULATION");
        $display("======================================");


        // =================================================
        // WAIT FOR INITIALIZATION
        // =================================================

        wait(init_done);

        $display("");

        $display(
            "[%0t] DDR2 INITIALIZATION DONE",
            $time
        );


        // =================================================
        // TEST 1
        // Row  = 0
        // Bank = 0
        // Col  = 33
        // =================================================

        do_write(26'h000021);

        repeat (3)
            @(posedge clk);

        do_read(26'h000021);


        // =================================================
        // TEST 2
        // Row  = 0
        // Bank = 1
        // Col  = 5
        // =================================================

        do_write(26'h000405);

        repeat (3)
            @(posedge clk);

        do_read(26'h000405);


        // =================================================
        // RESULT
        // =================================================

        repeat (5)
            @(posedge clk);


        $display("");
        $display("======================================");


        if (errors == 0) begin

            $display("*** TEST PASSED ***");

            $display(
                "All %0d burst words matched.",
                2 * BURST_LEN
            );

        end

        else begin

            $display(
                "*** TEST FAILED: %0d errors ***",
                errors
            );

        end


        $display("======================================");

        $finish;

    end


    // =====================================================
    // SAFETY TIMEOUT
    // =====================================================

    initial begin

        #10000;

        $display("");
        $display("ERROR: SIMULATION TIMEOUT");

        $finish;

    end


endmodule