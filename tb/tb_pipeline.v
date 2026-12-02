
`timescale 1ns/1ps

module tb_pipeline #(parameter integer WAIT_CYCLES = 0);

    reg HCLK, HRESETn;
    reg HSEL, HWRITE, HREADY;
    reg [31:0] HADDR, HWDATA;
    reg [1:0] HTRANS;

    wire [31:0] HRDATA;
    wire HREADYOUT, HRESP;

    reg [7:0] gpio_external;
    wire [7:0] gpio_in, gpio_out, gpio_oe;

    integer timeout;
    reg [31:0] captured_read_data;

    assign gpio_in = (gpio_out & gpio_oe) |
                     (gpio_external & ~gpio_oe);

    top #(
        .WAIT_CYCLES(WAIT_CYCLES)
    ) DUT (
        .HCLK(HCLK),
        .HRESETn(HRESETn),
        .HSEL(HSEL),
        .HADDR(HADDR),
        .HWRITE(HWRITE),
        .HTRANS(HTRANS),
        .HWDATA(HWDATA),
        .HREADY(HREADY),
        .HRDATA(HRDATA),
        .HREADYOUT(HREADYOUT),
        .HRESP(HRESP),
        .gpio_in(gpio_in),
        .gpio_out(gpio_out),
        .gpio_oe(gpio_oe)
    );

    // Clock: 10 ns
    initial begin
        HCLK = 0;
        forever #5 HCLK = ~HCLK;
    end

    // Wait for successful APB completion
    task wait_apb_complete;
        begin
            timeout = 0;

            while (!(DUT.PSEL && DUT.PENABLE &&
                     DUT.PREADY && HREADYOUT)) begin
                @(negedge HCLK);
                timeout = timeout + 1;

                if (timeout >= 50)
                    $fatal(1, "TIMEOUT waiting for APB completion");
            end

            if (HRESP)
                $fatal(1, "Unexpected AHB error");
        end
    endtask

    initial begin
        $dumpfile("sim/pipeline_wave.vcd");
        $dumpvars(0, tb_pipeline);

        HRESETn = 0;
        HSEL = 0;
        HWRITE = 0;
        HREADY = 1;
        HADDR = 0;
        HWDATA = 0;
        HTRANS = 0;
        gpio_external = 8'hA0;

        repeat (3) @(negedge HCLK);
        HRESETn = 1;

        // --------------------------------
        // TRANSFER 1: DIR = 0x0F
        // TRANSFER 2: OUT = 0x05
        // --------------------------------

        // First AHB address: DIR write
        @(negedge HCLK);
        HSEL = 1;
        HTRANS = 2'b10;
        HWRITE = 1;
        HADDR = 32'h00;

        @(posedge HCLK);
        #1;

        // DIR write data phase.
        // Present the next address (OUT) simultaneously.
        @(negedge HCLK);
        HWDATA = 32'h0F;
        HSEL = 1;
        HTRANS = 2'b10;
        HWRITE = 1;
        HADDR = 32'h04;

        wait_apb_complete();

        // Current DIR transfer completes.
        // Bridge should accept the waiting OUT address here.
        @(posedge HCLK);
        #1;

        if (DUT.BRIDGE.state !== 3'b001)
            $fatal(1, "FAIL: Next OUT write address not accepted");

        // --------------------------------
        // TRANSFER 2: OUT = 0x05
        // TRANSFER 3: IN READ
        // --------------------------------

        // OUT write data phase.
        // Present the next address (IN read).
        @(negedge HCLK);
        HWDATA = 32'h05;
        HSEL = 1;
        HTRANS = 2'b10;
        HWRITE = 0;
        HADDR = 32'h08;

        wait_apb_complete();

        // Current OUT transfer completes.
        // Bridge should accept the waiting IN read address.
        @(posedge HCLK);
        #1;

        if (DUT.BRIDGE.state !== 3'b010)
            $fatal(1, "FAIL: Next IN read address not accepted");

        // No more pending AHB transfers
        @(negedge HCLK);
        HSEL = 0;
        HTRANS = 2'b00;

        // Wait for final IN read completion
        wait_apb_complete();

        captured_read_data = HRDATA;

         if (captured_read_data !== 32'h000000A5)
         $fatal(1, "FAIL: Pipelined IN read expected A5, got %h",
           captured_read_data);

         @(posedge HCLK);
         #1;

        // Final GPIO checks
        if (gpio_oe !== 8'h0F)
            $fatal(1, "FAIL: DIR register incorrect");

        if (gpio_out !== 8'h05)
            $fatal(1, "FAIL: OUT register incorrect");

        if (DUT.GPIO.dir_reg !== 8'h0F ||
            DUT.GPIO.out_reg !== 8'h05)
            $fatal(1, "FAIL: Incorrect GPIO register contents");

        $display("PASS: BACK-TO-BACK AHB WRITE/WRITE/READ");
        $display("PASS: WRITE DATA ASSOCIATION");
        $display("PASS: PIPELINED GPIO INPUT READ = %h",
         captured_read_data);
        $display("ALL PIPELINING TESTS PASSED");

        #20;
        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "GLOBAL TIMEOUT");
    end

endmodule
