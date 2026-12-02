module ahb_apb_bridge (
    input wire HCLK,
    input wire HRESETn,
    input wire HSEL,
    input wire [31:0] HADDR,
    input wire HWRITE,
    input wire [1:0] HTRANS,
    input wire [31:0] HWDATA,
    input wire HREADY,

    output reg [31:0] HRDATA,
    output reg HREADYOUT,
    output reg HRESP,

    output reg [31:0] PADDR,
    output reg PSEL,
    output reg PENABLE,
    output reg PWRITE,
    output reg [31:0] PWDATA,

    input wire [31:0] PRDATA,
    input wire PREADY,
    input wire PSLVERR
);

    localparam IDLE       = 3'b000;
    localparam WRITE_DATA = 3'b001;
    localparam SETUP      = 3'b010;
    localparam ACCESS     = 3'b011;
    localparam ERROR_1    = 3'b100;
    localparam ERROR_2    = 3'b101;

    reg [2:0] state;

    // AHB-to-APB state machine
    always @(posedge HCLK or negedge HRESETn) begin
        if (!HRESETn) begin
            state  <= IDLE;
            PADDR  <= 32'b0;
            PWRITE <= 1'b0;
            PWDATA <= 32'b0;
        end
        else begin
            case (state)

                IDLE: begin
                    if (HSEL && HTRANS[1] && HREADY) begin
                        PADDR  <= HADDR;
                        PWRITE <= HWRITE;

                        if (HWRITE)
                            state <= WRITE_DATA;
                        else
                            state <= SETUP;
                    end
                end

                WRITE_DATA: begin
                    PWDATA <= HWDATA;
                    state  <= SETUP;
                end

                SETUP: begin
                    state <= ACCESS;
                end

                ACCESS: begin
    if (PREADY) begin
        if (PSLVERR) begin
            state <= ERROR_1;
        end
        else if (HSEL && HTRANS[1] && HREADY) begin
            // Accept the next AHB address while
            // completing the current APB transfer
            PADDR  <= HADDR;
            PWRITE <= HWRITE;

            if (HWRITE)
                state <= WRITE_DATA;
            else
                state <= SETUP;
        end
        else begin
            state <= IDLE;
        end
    end
end

                ERROR_1: state <= ERROR_2;

                ERROR_2: state <= IDLE;

                default: state <= IDLE;
            endcase
        end
    end

    // APB control signals: independent of PREADY
    always @(*) begin
        PSEL    = 1'b0;
        PENABLE = 1'b0;

        case (state)
            SETUP: begin
                PSEL    = 1'b1;
                PENABLE = 1'b0;
            end

            ACCESS: begin
                PSEL    = 1'b1;
                PENABLE = 1'b1;
            end

            default: begin
                PSEL    = 1'b0;
                PENABLE = 1'b0;
            end
        endcase
    end

    // AHB response signals: do not drive APB controls here
    always @(*) begin
        HRDATA    = 32'b0;
        HREADYOUT = 1'b0;
        HRESP     = 1'b0;

        case (state)

            IDLE: begin
                HREADYOUT = 1'b1;
            end

            WRITE_DATA: begin
                HREADYOUT = 1'b0;
            end

            SETUP: begin
                HREADYOUT = 1'b0;
            end

            ACCESS: begin
                if (PREADY) begin
                    if (PSLVERR) begin
                        HREADYOUT = 1'b0;
                    end
                    else begin
                        HREADYOUT = 1'b1;

                        if (!PWRITE)
                            HRDATA = PRDATA;
                    end
                end
            end

            ERROR_1: begin
                HRESP     = 1'b1;
                HREADYOUT = 1'b0;
            end

            ERROR_2: begin
                HRESP     = 1'b1;
                HREADYOUT = 1'b1;
            end

            default: begin
                HREADYOUT = 1'b1;
            end

        endcase
    end

endmodule
