`timescale 1ns / 1ps
`include "codec_defs.vh"

module byte_decode_d(
    input wire clk,
    input wire rst_n,

    input wire [`MLKEM_D_WIDTH-1:0] d,

    input wire input_valid,
    input wire [7:0] input_byte,
    output wire input_ready,

    input wire output_ready,
    output wire output_valid,
    output wire [`MLKEM_COEFF_WIDTH-1:0] output_value,

    input wire start,
    output wire done,
    output wire error
);

    `include "codec_funcs.vh"

    localparam [3:0] ST_IDLE  = 4'b0001;
    localparam [3:0] ST_RUN   = 4'b0010;
    localparam [3:0] ST_DONE  = 4'b0100;
    localparam [3:0] ST_ERROR = 4'b1000;

    reg [3:0] curr_state, next_state;
    reg [`MLKEM_D_WIDTH-1:0] d_r;
    reg [`MLKEM_BIT_BUFFER_WIDTH-1:0] bit_buffer, bit_buffer_next;
    reg [5:0] bit_count, bit_count_next;
    reg [8:0] input_count, input_count_next;
    reg [8:0] output_count, output_count_next;
    reg [8:0] total_bytes_r;

    wire [`MLKEM_COEFF_WIDTH-1:0] value_masked;
    wire take_input;
    wire take_output;

    assign input_ready = (curr_state == ST_RUN) &&
                         (input_count < total_bytes_r) &&
                         (bit_count <= 6'd16);
    assign output_valid = (curr_state == ST_RUN) &&
                          (output_count < `MLKEM_POLY_COEFFS) &&
                          (bit_count >= d_r);
    assign value_masked = bit_buffer[`MLKEM_COEFF_WIDTH-1:0] &
                          codec_value_mask(d_r);
    assign output_value = (d_r == 4'd12) ?
                          codec_reduce_q(value_masked) : value_masked;
    assign take_input = input_valid && input_ready;
    assign take_output = output_valid && output_ready;
    assign done = (curr_state == ST_DONE) || (curr_state == ST_ERROR);
    assign error = (curr_state == ST_ERROR);

    always @(*) begin
        next_state = curr_state;
        bit_buffer_next = bit_buffer;
        bit_count_next = bit_count;
        input_count_next = input_count;
        output_count_next = output_count;

        case (curr_state)
            ST_IDLE: begin
                if (start) begin
                    if (codec_d_supported(d))
                        next_state = ST_RUN;
                    else
                        next_state = ST_ERROR;
                end
            end
            ST_RUN: begin
                if (take_output) begin
                    bit_buffer_next = bit_buffer_next >> d_r;
                    bit_count_next = bit_count_next - d_r;
                    output_count_next = output_count_next + 1'b1;
                end

                if (take_input) begin
                    bit_buffer_next = bit_buffer_next |
                        ({16'd0, input_byte} << bit_count_next);
                    bit_count_next = bit_count_next + 6'd8;
                    input_count_next = input_count_next + 1'b1;
                end

                if ((input_count_next == total_bytes_r) &&
                    (output_count_next == `MLKEM_POLY_COEFFS) &&
                    (bit_count_next == 0))
                    next_state = ST_DONE;
            end
            ST_DONE: next_state = ST_IDLE;
            ST_ERROR: next_state = ST_IDLE;
            default: next_state = ST_IDLE;
        endcase
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            curr_state <= ST_IDLE;
            d_r <= 0;
            bit_buffer <= 0;
            bit_count <= 0;
            input_count <= 0;
            output_count <= 0;
            total_bytes_r <= 0;
        end else begin
            curr_state <= next_state;
            bit_buffer <= bit_buffer_next;
            bit_count <= bit_count_next;
            input_count <= input_count_next;
            output_count <= output_count_next;

            if ((curr_state == ST_IDLE) && start) begin
                d_r <= d;
                bit_buffer <= 0;
                bit_count <= 0;
                input_count <= 0;
                output_count <= 0;
                total_bytes_r <= codec_encoded_bytes(d);
            end
        end
    end

endmodule
