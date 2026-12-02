
module top #(
    parameter integer WAIT_CYCLES = 0
)(
    // AHB-Lite interface
    input  wire        HCLK,
    input  wire        HRESETn,
    input  wire        HSEL,
    input  wire [31:0] HADDR,
    input  wire        HWRITE,
    input  wire [1:0]  HTRANS,
    input  wire [31:0] HWDATA,
    input  wire        HREADY,

    output wire [31:0] HRDATA,
    output wire        HREADYOUT,
    output wire        HRESP,

    // External GPIO interface
    input  wire [7:0]  gpio_in,
    output wire [7:0]  gpio_out,
    output wire [7:0]  gpio_oe
);

    // Internal APB interconnection signals
    wire [31:0] PADDR;
    wire        PSEL;
    wire        PENABLE;
    wire        PWRITE;
    wire [31:0] PWDATA;

    wire [31:0] PRDATA;
    wire        PREADY;
    wire        PSLVERR;

    // AHB-to-APB bridge
    ahb_apb_bridge BRIDGE (
        .HCLK       (HCLK),
        .HRESETn    (HRESETn),
        .HSEL       (HSEL),
        .HADDR      (HADDR),
        .HWRITE     (HWRITE),
        .HTRANS     (HTRANS),
        .HWDATA     (HWDATA),
        .HREADY     (HREADY),

        .HRDATA     (HRDATA),
        .HREADYOUT  (HREADYOUT),
        .HRESP      (HRESP),

        .PADDR      (PADDR),
        .PSEL       (PSEL),
        .PENABLE    (PENABLE),
        .PWRITE     (PWRITE),
        .PWDATA     (PWDATA),

        .PRDATA     (PRDATA),
        .PREADY     (PREADY),
        .PSLVERR    (PSLVERR)
    );

    // GPIO peripheral
    gpio_peripheral #(
        .WAIT_CYCLES(WAIT_CYCLES)
    ) GPIO (
        .PCLK       (HCLK),
        .PRESETn    (HRESETn),

        .PADDR      (PADDR),
        .PSEL       (PSEL),
        .PENABLE    (PENABLE),
        .PWRITE     (PWRITE),
        .PWDATA     (PWDATA),

        .PRDATA     (PRDATA),
        .PREADY     (PREADY),
        .PSLVERR    (PSLVERR),

        .gpio_in    (gpio_in),
        .gpio_out   (gpio_out),
        .gpio_oe    (gpio_oe)
    );

endmodule
