`timescale 1ns / 1ps
`include "codec_defs.vh"

module decompress_d(
    input wire [`MLKEM_D_WIDTH-1:0] d,
    input wire [`MLKEM_COEFF_WIDTH-1:0] compressed_in,
    output reg [`MLKEM_COEFF_WIDTH-1:0] coefficient_out,
    output reg supported
);

    `include "codec_funcs.vh"

    reg [`MLKEM_COEFF_WIDTH-1:0] value_masked;
    reg [23:0] product;
    reg [23:0] rounding;

    always @(*) begin
        coefficient_out = {`MLKEM_COEFF_WIDTH{1'b0}};
        supported = codec_d_supported(d);
        value_masked = compressed_in & codec_value_mask(d);
        product = 24'd0;
        rounding = 24'd0;

        if (supported) begin
            if (d == 4'd12) begin
                coefficient_out = codec_reduce_q(value_masked);
            end else begin
                product = ({12'd0, value_masked} << 11) +
                          ({12'd0, value_masked} << 10) +
                          ({12'd0, value_masked} << 8) +
                          value_masked;
                rounding = 24'd1 << (d - 1'b1);
                coefficient_out = (product + rounding) >> d;
            end
        end
    end

endmodule
