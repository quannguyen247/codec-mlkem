`timescale 1ns / 1ps
`include "codec_defs.vh"

module compress_d(
    input wire [`MLKEM_D_WIDTH-1:0] d,
    input wire [`MLKEM_COEFF_WIDTH-1:0] coefficient_in,
    output reg [`MLKEM_COEFF_WIDTH-1:0] compressed_out,
    output reg supported
);

    `include "codec_funcs.vh"

    reg [`MLKEM_COEFF_WIDTH-1:0] coefficient_q;
    reg [23:0] numerator;
    reg [11:0] quotient;

    always @(*) begin
        compressed_out = {`MLKEM_COEFF_WIDTH{1'b0}};
        supported = codec_d_supported(d);
        coefficient_q = codec_reduce_q(coefficient_in);
        numerator = 24'd0;
        quotient = 12'd0;

        if (supported) begin
            if (d == 4'd12) begin
                compressed_out = coefficient_q;
            end else begin
                numerator = ({12'd0, coefficient_q} << d) +
                            `MLKEM_Q_HALF;
                quotient = numerator / `MLKEM_Q;
                compressed_out = quotient & codec_value_mask(d);
            end
        end
    end

endmodule
