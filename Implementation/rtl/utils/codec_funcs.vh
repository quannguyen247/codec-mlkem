function codec_d_supported;
    input [`MLKEM_D_WIDTH-1:0] d;
    begin
        case (d)
            4'd1,
            4'd4,
            4'd5,
            4'd10,
            4'd11,
            4'd12: codec_d_supported = 1'b1;
            default: codec_d_supported = 1'b0;
        endcase
    end
endfunction

function [`MLKEM_COEFF_WIDTH-1:0] codec_value_mask;
    input [`MLKEM_D_WIDTH-1:0] d;
    begin
        case (d)
            4'd1: codec_value_mask = 12'h001;
            4'd4: codec_value_mask = 12'h00f;
            4'd5: codec_value_mask = 12'h01f;
            4'd10: codec_value_mask = 12'h3ff;
            4'd11: codec_value_mask = 12'h7ff;
            4'd12: codec_value_mask = 12'hfff;
            default: codec_value_mask = 12'h000;
        endcase
    end
endfunction

function [8:0] codec_encoded_bytes;
    input [`MLKEM_D_WIDTH-1:0] d;
    begin
        case (d)
            4'd1: codec_encoded_bytes = 9'd32;
            4'd4: codec_encoded_bytes = 9'd128;
            4'd5: codec_encoded_bytes = 9'd160;
            4'd10: codec_encoded_bytes = 9'd320;
            4'd11: codec_encoded_bytes = 9'd352;
            4'd12: codec_encoded_bytes = 9'd384;
            default: codec_encoded_bytes = 9'd0;
        endcase
    end
endfunction

function [`MLKEM_COEFF_WIDTH-1:0] codec_reduce_q;
    input [`MLKEM_COEFF_WIDTH-1:0] value;
    begin
        if (value >= `MLKEM_Q)
            codec_reduce_q = value - `MLKEM_Q;
        else
            codec_reduce_q = value;
    end
endfunction
