
`timescale 1ns/1ps

//module tb_top;
module tb_top #(parameter integer WAIT_CYCLES = 0);

    reg HCLK;
    reg HRESETn;

    reg HSEL;
    reg [31:0] HADDR;
    reg HWRITE;
    reg [1:0] HTRANS;
    reg [31:0] HWDATA;
    reg HREADY;

    wire [31:0] HRDATA;
    wire HREADYOUT;
    wire HRESP;

    reg [7:0] gpio_external;
    wire [7:0] gpio_in;
    wire [7:0] gpio_out;
    wire [7:0] gpio_oe;

    reg [31:0] read_data;
    integer apb_write_count;

    // GPIO pin feedback model
    assign gpio_in = (gpio_out & gpio_oe) |
                     (gpio_external & ~gpio_oe);

    // DUT
    top #(
        //.WAIT_CYCLES(0)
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

    // 10 ns clock
    initial begin
        HCLK = 0;
        forever #5 HCLK = ~HCLK;
    end

    // AHB WRITE TASK
    task ahb_write;
        input [31:0] address;
        input [31:0] data;
        integer timeout;
        begin
            timeout = 0;

            // AHB address phase
            @(negedge HCLK);
            HSEL   = 1;
            HADDR  = address;
            HWRITE = 1;
            HTRANS = 2'b10;

            // AHB write data phase
            @(negedge HCLK);
            HSEL   = 0;
            HTRANS = 2'b00;
            HWDATA = data;

            // Wait for APB completion
            while (!(DUT.PSEL && DUT.PENABLE &&
                     DUT.PREADY && HREADYOUT)) begin

                @(negedge HCLK);
                timeout = timeout + 1;

                if (timeout >= 50)
                    $fatal(1, "TIMEOUT: AHB WRITE address=%h",
                           address);
            end

            if (HRESP)
                $fatal(1, "ERROR: AHB WRITE address=%h",
                       address);

            @(posedge HCLK);
            #1;

            $display("AHB WRITE: ADDR=%h DATA=%h",
                     address, data);
        end
    endtask

    // AHB READ TASK
    task ahb_read;
        input [31:0] address;
        output [31:0] data;
        integer timeout;
        begin
            timeout = 0;

            // AHB address phase
            @(negedge HCLK);
            HSEL   = 1;
            HADDR  = address;
            HWRITE = 0;
            HTRANS = 2'b10;

            @(negedge HCLK);
            HSEL   = 0;
            HTRANS = 2'b00;

            // Wait for APB read completion
            while (!(DUT.PSEL && DUT.PENABLE &&
                     DUT.PREADY && HREADYOUT)) begin

                @(negedge HCLK);
                timeout = timeout + 1;

                if (timeout >= 50)
                    $fatal(1,
                        "TIMEOUT: AHB READ address=%h state=%0d",
                        address, DUT.BRIDGE.state);
            end

            if (HRESP)
                $fatal(1, "ERROR: AHB READ address=%h",
                       address);

            data = HRDATA;

            @(posedge HCLK);
            #1;

            $display("AHB READ : ADDR=%h DATA=%h",
                     address, data);
        end
    endtask

    // INVALID ADDRESS / AHB ERROR TEST
    task ahb_invalid_access;
        input [31:0] address;
        integer timeout;
        begin
            timeout = 0;

            // Address phase
            @(negedge HCLK);
            HSEL   = 1;
            HADDR  = address;
            HWRITE = 1;
            HTRANS = 2'b10;

            // Write data phase
            @(negedge HCLK);
            HSEL   = 0;
            HTRANS = 2'b00;
            HWDATA = 32'h12345678;

            // Wait for APB error
            while (!(DUT.PSEL && DUT.PENABLE &&
                     DUT.PREADY && DUT.PSLVERR)) begin

                @(negedge HCLK);
                timeout = timeout + 1;

                if (timeout >= 50)
                    $fatal(1,
                        "TIMEOUT: Invalid address error not generated");
            end

            // First AHB error cycle
            @(negedge HCLK);
            if (HREADYOUT !== 1'b0 || HRESP !== 1'b1)
                $fatal(1,
                    "ERROR: Incorrect first AHB error cycle");

            // Second AHB error cycle
            @(negedge HCLK);
            if (HREADYOUT !== 1'b1 || HRESP !== 1'b1)
                $fatal(1,
                    "ERROR: Incorrect second AHB error cycle");

            $display("PASS: AHB TWO-CYCLE ERROR RESPONSE");
        end
    endtask


// Count successful APB write completions
always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn)
        apb_write_count <= 0;
    else if (DUT.PSEL && DUT.PENABLE &&
             DUT.PREADY && DUT.PWRITE && !DUT.PSLVERR)
        apb_write_count <= apb_write_count + 1;
end
    // MAIN TEST
    initial begin

        HRESETn = 0;
        HSEL    = 0;
        HADDR   = 0;
        HWRITE  = 0;
        HTRANS  = 2'b00;
        HWDATA  = 0;
        HREADY  = 1;

        gpio_external = 8'hA0;
        read_data = 0;

        $display("\n====================================");
        $display("STARTING AHB-APB GPIO TOP TESTS");
        $display("====================================");

        // Reset
        repeat (3) @(negedge HCLK);
        HRESETn = 1;
        repeat (2) @(negedge HCLK);

        // 1. Configure lower four pins as outputs
        ahb_write(32'h00000000, 32'h0000000F);

        // 2. Drive output pattern 0101
        ahb_write(32'h00000004, 32'h00000005);

        if (gpio_out !== 8'h05 || gpio_oe !== 8'h0F)
            $fatal(1, "FAIL: GPIO output configuration");

        $display("PASS: GPIO OUTPUT=%h OE=%h",
                 gpio_out, gpio_oe);

        // 3. Read GPIO input register
        // Lower inputs = driven outputs (05)
        // Upper inputs = external inputs (A0)
        ahb_read(32'h00000008, read_data);

        if (read_data !== 32'h000000A5)
            $fatal(1, "FAIL: GPIO IN expected A5, got %h",
                   read_data);

        $display("PASS: GPIO INPUT READBACK");

        // 4. SET bit 1: OUT becomes 07
        ahb_write(32'h0000000C, 32'h00000002);

        if (DUT.GPIO.out_reg !== 8'h07)
            $fatal(1, "FAIL: GPIO SET operation");

        // 5. CLEAR bit 0: OUT becomes 06
        ahb_write(32'h00000010, 32'h00000001);

        if (DUT.GPIO.out_reg !== 8'h06)
            $fatal(1, "FAIL: GPIO CLEAR operation");

        // 6. TOGGLE bits 0 and 1: OUT becomes 05
        ahb_write(32'h00000014, 32'h00000003);

        if (DUT.GPIO.out_reg !== 8'h05)
            $fatal(1, "FAIL: GPIO TOGGLE operation");
            if (apb_write_count !== 5)
    $fatal(1, "FAIL: Expected 5 successful APB writes, observed %0d",
           apb_write_count);

$display("PASS: EACH VALID WRITE COMPLETED ONCE");

        $display("PASS: GPIO SET, CLEAR AND TOGGLE");

        // 7. SET register must read zero
        ahb_read(32'h0000000C, read_data);

        if (read_data !== 32'h00000000)
            $fatal(1, "FAIL: SET register should read zero");

        // 8. CLEAR register must read zero
        ahb_read(32'h00000010, read_data);

        if (read_data !== 32'h00000000)
            $fatal(1, "FAIL: CLEAR register should read zero");

        $display("PASS: SET/CLEAR READ AS ZERO");

        // 9. Verify OUT register readback
        ahb_read(32'h00000004, read_data);

        if (read_data !== 32'h00000005)
            $fatal(1, "FAIL: GPIO OUT readback");

        // 10. Verify upper read bits are zero
        if (read_data[31:8] !== 24'h000000)
            $fatal(1, "FAIL: Upper read data bits are not zero");

        $display("PASS: UPPER READ BITS ARE ZERO");

        // 11. Invalid address must generate AHB error
        ahb_invalid_access(32'h00000018);

        $display("\n====================================");
        $display("ALL TOP-LEVEL GPIO TESTS PASSED");
        $display("====================================");

        #20;
        $finish;
    end

    // Global watchdog
    initial begin
        #100000;
        $fatal(1, "GLOBAL SIMULATION TIMEOUT");
    end

endmodule

