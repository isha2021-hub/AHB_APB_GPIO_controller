

`timescale 1ns/1ps

module gpio_peripheral #(
    parameter integer WAIT_CYCLES = 0
)(
    // APB interface
    input  wire        PCLK,
    input  wire        PRESETn,
    input  wire [31:0] PADDR,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [31:0] PWDATA,
    output reg  [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR,

    // GPIO interface
    input  wire [7:0]  gpio_in,
    output wire [7:0]  gpio_out,
    output wire [7:0]  gpio_oe
);

    // ------------------------------------------
    // GPIO register addresses
    // ------------------------------------------
    localparam [31:0] DIR_ADDR    = 32'h00000000;
    localparam [31:0] OUT_ADDR    = 32'h00000004;
    localparam [31:0] IN_ADDR     = 32'h00000008;
    localparam [31:0] SET_ADDR    = 32'h0000000C;
    localparam [31:0] CLEAR_ADDR  = 32'h00000010;
    localparam [31:0] TOGGLE_ADDR = 32'h00000014;

    // ------------------------------------------
    // Internal GPIO registers
    // ------------------------------------------
    reg [7:0] dir_reg;
    reg [7:0] out_reg;

    // ------------------------------------------
    // APB access and address validation
    // ------------------------------------------
    wire apb_access;

    assign apb_access = PSEL && PENABLE;

    wire valid_address;

    assign valid_address =
        (PADDR == DIR_ADDR)    ||
        (PADDR == OUT_ADDR)    ||
        (PADDR == IN_ADDR)     ||
        (PADDR == SET_ADDR)    ||
        (PADDR == CLEAR_ADDR)  ||
        (PADDR == TOGGLE_ADDR);

    // ------------------------------------------
    // APB wait-state counter
    // ------------------------------------------
    reg [31:0] wait_count;

    assign PREADY = apb_access &&
                    (wait_count >= WAIT_CYCLES);

    assign PSLVERR = apb_access &&
                     PREADY &&
                     !valid_address;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn)
            wait_count <= 0;
        else if (!apb_access)
            wait_count <= 0;
        else if (!PREADY)
            wait_count <= wait_count + 1;
    end

    // ------------------------------------------
    // Prevent repeated writes during one APB access
    // ------------------------------------------
    reg apb_write_done;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            dir_reg        <= 8'h00;
            out_reg        <= 8'h00;
            apb_write_done <= 1'b0;
        end
        else begin
            if (!apb_access)
                apb_write_done <= 1'b0;

            else if (PREADY && !apb_write_done) begin
                apb_write_done <= 1'b1;

                if (PWRITE && !PSLVERR) begin
                    case (PADDR)

                        DIR_ADDR:
                            dir_reg <= PWDATA[7:0];

                        OUT_ADDR:
                            out_reg <= PWDATA[7:0];

                        SET_ADDR:
                            out_reg <= out_reg | PWDATA[7:0];

                        CLEAR_ADDR:
                            out_reg <= out_reg & ~PWDATA[7:0];

                        TOGGLE_ADDR:
                            out_reg <= out_reg ^ PWDATA[7:0];

                        default: begin
                            dir_reg <= dir_reg;
                            out_reg <= out_reg;
                        end

                    endcase
                end
            end
        end
    end

    // ------------------------------------------
    // APB read logic
    // ------------------------------------------
    always @(*) begin
        PRDATA = 32'h00000000;

        if (PSEL && !PWRITE) begin
            case (PADDR)

                DIR_ADDR:
                    PRDATA = {24'b0, dir_reg};

                OUT_ADDR:
                    PRDATA = {24'b0, out_reg};

                IN_ADDR:
                    PRDATA = {24'b0, gpio_in};

                default:
                    PRDATA = 32'h00000000;

            endcase
        end
    end

    // ------------------------------------------
    // GPIO physical outputs
    // ------------------------------------------
    assign gpio_out = out_reg & dir_reg;
    assign gpio_oe  = dir_reg;

endmodule

