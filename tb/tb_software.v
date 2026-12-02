
`timescale 1ns/1ps

module tb_software;

    reg HCLK, HRESETn;
    reg HSEL, HWRITE, HREADY;
    reg [31:0] HADDR, HWDATA;
    reg [1:0] HTRANS;

    wire [31:0] HRDATA;
    wire HREADYOUT, HRESP;

    reg [7:0] gpio_external;
    wire [7:0] gpio_in, gpio_out, gpio_oe;

    integer fd;
    integer scan_result;
    integer operation;
    integer address;
    integer data;
    integer transaction_count;
    integer write_count;
    integer read_count;
    integer timeout;

    reg [31:0] read_data;

    assign gpio_in = (gpio_out & gpio_oe) |
                     (gpio_external & ~gpio_oe);

    top DUT (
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

    // Clock
    initial begin
        HCLK = 0;
        forever #5 HCLK = ~HCLK;
    end

    // AHB WRITE
    task ahb_write;
        input [31:0] addr;
        input [31:0] wdata;
        begin
            @(negedge HCLK);
            HSEL = 1;
            HADDR = addr;
            HWRITE = 1;
            HTRANS = 2'b10;

            @(negedge HCLK);
            HSEL = 0;
            HTRANS = 2'b00;
            HWDATA = wdata;

            timeout = 0;

            while (!(DUT.PSEL && DUT.PENABLE &&
                     DUT.PREADY && HREADYOUT)) begin
                @(negedge HCLK);
                timeout = timeout + 1;

                if (timeout >= 100)
                    $fatal(1, "WRITE TIMEOUT at %h", addr);
            end

            if (HRESP)
                $fatal(1, "WRITE ERROR at %h", addr);

            @(posedge HCLK);
            #1;

            $display("EXECUTED WRITE: ADDR=%h DATA=%h",
                     addr, wdata);
        end
    endtask

    // AHB READ
    task ahb_read;
        input [31:0] addr;
        output [31:0] rdata;
        begin
            @(negedge HCLK);
            HSEL = 1;
            HADDR = addr;
            HWRITE = 0;
            HTRANS = 2'b10;

            @(negedge HCLK);
            HSEL = 0;
            HTRANS = 2'b00;

            timeout = 0;

            while (!(DUT.PSEL && DUT.PENABLE &&
                     DUT.PREADY && HREADYOUT)) begin
                @(negedge HCLK);
                timeout = timeout + 1;

                if (timeout >= 100)
                    $fatal(1, "READ TIMEOUT at %h", addr);
            end

            if (HRESP)
                $fatal(1, "READ ERROR at %h", addr);

            rdata = HRDATA;

            @(posedge HCLK);
            #1;

            $display("EXECUTED READ : ADDR=%h DATA=%h",
                     addr, rdata);
        end
    endtask

    // Main test
    initial begin

        HRESETn = 0;
        HSEL = 0;
        HWRITE = 0;
        HREADY = 1;
        HADDR = 0;
        HWDATA = 0;
        HTRANS = 0;

        gpio_external = 8'hA0;

        transaction_count = 0;
        write_count = 0;
        read_count = 0;

        repeat (3) @(negedge HCLK);
        HRESETn = 1;
        repeat (2) @(negedge HCLK);

        fd = $fopen("software/gpio_transactions.txt", "r");

        if (fd == 0)
            $fatal(1, "Cannot open software/gpio_transactions.txt");

        $display("\n==================================");
        $display("PYTHON TO RTL INTEGRATION TEST");
        $display("==================================");

        while (!$feof(fd)) begin

            scan_result = $fscanf(fd, "%d %h %h\n",
                                   operation, address, data);

            if (scan_result == 3) begin

                transaction_count = transaction_count + 1;

                if (address < 0 || address > 32'hFFFFFFFF ||
                    (address % 4) != 0)
                    $fatal(1, "Invalid or unaligned address");

                if (operation == 1) begin

                    ahb_write(address, data);
                    write_count = write_count + 1;

                end
                else if (operation == 0) begin

                    ahb_read(address, read_data);
                    read_count = read_count + 1;

                    if (address == 32'h08 &&
                        read_data !== 32'h000000A5)
                        $fatal(1,
                            "GPIO IN expected A5, received %h",
                            read_data);

                end
                else begin
                    $fatal(1, "Invalid transaction operation");
                end

            end
        end

        $fclose(fd);

        // Final GPIO verification
        if (gpio_oe !== 8'h0F)
            $fatal(1, "Incorrect GPIO direction");

        if (write_count == 4) begin
            if (gpio_out !== 8'h06)
                $fatal(1, "Expected final OUT = 06");
        end
        else if (write_count == 5) begin
            if (gpio_out !== 8'h05)
                $fatal(1, "Expected final OUT = 05 after toggle");
        end
        else begin
            $fatal(1, "Unexpected number of writes: %0d",
                   write_count);
        end

        $display("\n----------------------------------");
        $display("TOTAL TRANSACTIONS = %0d", transaction_count);
        $display("WRITE TRANSACTIONS = %0d", write_count);
        $display("READ TRANSACTIONS  = %0d", read_count);
        $display("FINAL GPIO OUT     = %h", gpio_out);
        $display("FINAL GPIO OE      = %h", gpio_oe);
        $display("----------------------------------");

        $display("PASS: PYTHON TO RTL INTEGRATION");
        $display("ALL SOFTWARE TESTS PASSED");

        #20;
        $finish;
    end

    // Watchdog
    initial begin
        #100000;
        $fatal(1, "GLOBAL TIMEOUT");
    end

endmodule
