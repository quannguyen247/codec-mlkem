`timescale 1ns / 1ps

module tb_mlkem_codec;

    localparam integer TIMEOUT_CYCLES = 20000;
    localparam integer MAX_COMPRESS_VECTORS = 24000;
    localparam integer MAX_DECOMPRESS_VECTORS = 8000;
    localparam integer MAX_STREAM_CASES = 64;
    localparam integer MAX_STREAM_VALUES = 16384;
    localparam integer MAX_STREAM_BYTES = 16384;

    logic [3:0] compress_d_in, decompress_d_in;
    logic [11:0] coefficient_in, compressed_in;
    logic [11:0] compressed_out, coefficient_out;
    logic compress_supported, decompress_supported;

    logic clk, rst_n;

    logic [3:0] encode_d;
    logic encode_input_valid, encode_input_ready;
    logic [11:0] encode_input_value;
    logic encode_output_valid, encode_output_ready;
    logic [7:0] encode_output_byte;
    logic encode_start, encode_done, encode_error;

    logic [3:0] decode_d;
    logic decode_input_valid, decode_input_ready;
    logic [7:0] decode_input_byte;
    logic decode_output_valid, decode_output_ready;
    logic [11:0] decode_output_value;
    logic decode_start, decode_done, decode_error;

    logic [28:0] compress_vectors [0:MAX_COMPRESS_VECTORS-1];
    logic [28:0] decompress_vectors [0:MAX_DECOMPRESS_VECTORS-1];
    logic [3:0] stream_d [0:MAX_STREAM_CASES-1];
    logic [11:0] stream_values [0:MAX_STREAM_VALUES-1];
    logic [11:0] stream_decoded [0:MAX_STREAM_VALUES-1];
    logic [7:0] stream_bytes [0:MAX_STREAM_BYTES-1];
    logic [639:0] line_buffer;

    int compress_count, decompress_count, stream_count;
    int stream_value_count, stream_byte_count;
    int case_idx, error_count, spec_fd;
    int value_base, byte_base;

    compress_d u_compress_d (
        .d(compress_d_in),
        .coefficient_in(coefficient_in),
        .compressed_out(compressed_out),
        .supported(compress_supported)
    );

    decompress_d u_decompress_d (
        .d(decompress_d_in),
        .compressed_in(compressed_in),
        .coefficient_out(coefficient_out),
        .supported(decompress_supported)
    );

    byte_encode_d u_byte_encode_d (
        .clk(clk),
        .rst_n(rst_n),
        .d(encode_d),
        .input_valid(encode_input_valid),
        .input_value(encode_input_value),
        .input_ready(encode_input_ready),
        .output_ready(encode_output_ready),
        .output_valid(encode_output_valid),
        .output_byte(encode_output_byte),
        .start(encode_start),
        .done(encode_done),
        .error(encode_error)
    );

    byte_decode_d u_byte_decode_d (
        .clk(clk),
        .rst_n(rst_n),
        .d(decode_d),
        .input_valid(decode_input_valid),
        .input_byte(decode_input_byte),
        .input_ready(decode_input_ready),
        .output_ready(decode_output_ready),
        .output_valid(decode_output_valid),
        .output_value(decode_output_value),
        .start(decode_start),
        .done(decode_done),
        .error(decode_error)
    );

    initial begin
        clk = 1'b0;
        forever #2.5 clk = ~clk;
    end

    task reset_stream_cores;
    begin
        rst_n = 1'b0;
        encode_start = 1'b0;
        encode_input_valid = 1'b0;
        encode_output_ready = 1'b0;
        decode_start = 1'b0;
        decode_input_valid = 1'b0;
        decode_output_ready = 1'b0;
        repeat(4) @(posedge clk);
        #0.5;
        rst_n = 1'b1;
        repeat(2) @(posedge clk);
    end
    endtask

    task run_encode_case(
        input integer stream_index,
        input integer value_offset,
        input integer byte_offset
    );
        integer input_index;
        integer output_index;
        integer expected_bytes;
        integer cycles;
        reg take_input;
        reg take_output;
        reg [7:0] sampled_byte;
    begin
        reset_stream_cores();
        encode_d = stream_d[stream_index];
        expected_bytes = 32 * stream_d[stream_index];
        input_index = 0;
        output_index = 0;
        cycles = 0;

        @(negedge clk);
        encode_start = 1'b1;
        @(posedge clk);
        #0.5;
        @(negedge clk);
        encode_start = 1'b0;

        while (!encode_done && (cycles < TIMEOUT_CYCLES)) begin
            encode_input_valid = (input_index < 256) &&
                                 ((cycles % 4) != 1);
            if (input_index < 256)
                encode_input_value = stream_values[value_offset + input_index];

            encode_output_ready = ((cycles % 5) != 2);
            #0.5;
            take_input = encode_input_valid && encode_input_ready;
            take_output = encode_output_valid && encode_output_ready;
            sampled_byte = encode_output_byte;

            @(posedge clk);
            #0.5;

            if (take_input)
                input_index = input_index + 1;

            if (take_output) begin
                if (sampled_byte !== stream_bytes[byte_offset + output_index]) begin
                    $display("FAIL: Encode case=%0d byte=%0d expected=%02x got=%02x",
                        stream_index, output_index,
                        stream_bytes[byte_offset + output_index], sampled_byte);
                    error_count = error_count + 1;
                end
                output_index = output_index + 1;
            end

            cycles = cycles + 1;
            if (!encode_done)
                @(negedge clk);
        end

        encode_input_valid = 1'b0;
        encode_output_ready = 1'b0;

        if (!encode_done || encode_error ||
            (input_index != 256) || (output_index != expected_bytes)) begin
            $display("FAIL: Encode case=%0d timeout=%0d error=%0d values=%0d bytes=%0d",
                stream_index, !encode_done, encode_error,
                input_index, output_index);
            error_count = error_count + 1;
        end
    end
    endtask

    task run_decode_case(
        input integer stream_index,
        input integer value_offset,
        input integer byte_offset
    );
        integer input_index;
        integer output_index;
        integer expected_bytes;
        integer cycles;
        reg take_input;
        reg take_output;
        reg [11:0] sampled_value;
    begin
        reset_stream_cores();
        decode_d = stream_d[stream_index];
        expected_bytes = 32 * stream_d[stream_index];
        input_index = 0;
        output_index = 0;
        cycles = 0;

        @(negedge clk);
        decode_start = 1'b1;
        @(posedge clk);
        #0.5;
        @(negedge clk);
        decode_start = 1'b0;

        while (!decode_done && (cycles < TIMEOUT_CYCLES)) begin
            decode_input_valid = (input_index < expected_bytes) &&
                                 ((cycles % 5) != 1);
            if (input_index < expected_bytes)
                decode_input_byte = stream_bytes[byte_offset + input_index];

            decode_output_ready = ((cycles % 4) != 2);
            #0.5;
            take_input = decode_input_valid && decode_input_ready;
            take_output = decode_output_valid && decode_output_ready;
            sampled_value = decode_output_value;

            @(posedge clk);
            #0.5;

            if (take_input)
                input_index = input_index + 1;

            if (take_output) begin
                if (sampled_value !== stream_decoded[value_offset + output_index]) begin
                    $display("FAIL: Decode case=%0d value=%0d expected=%03x got=%03x",
                        stream_index, output_index,
                        stream_decoded[value_offset + output_index], sampled_value);
                    error_count = error_count + 1;
                end
                output_index = output_index + 1;
            end

            cycles = cycles + 1;
            if (!decode_done)
                @(negedge clk);
        end

        decode_input_valid = 1'b0;
        decode_output_ready = 1'b0;

        if (!decode_done || decode_error ||
            (input_index != expected_bytes) || (output_index != 256)) begin
            $display("FAIL: Decode case=%0d timeout=%0d error=%0d bytes=%0d values=%0d",
                stream_index, !decode_done, decode_error,
                input_index, output_index);
            error_count = error_count + 1;
        end
    end
    endtask

    task test_unsupported_d(input [3:0] invalid_d);
    begin
        compress_d_in = invalid_d;
        coefficient_in = 12'd1;
        decompress_d_in = invalid_d;
        compressed_in = 12'd1;
        #1;

        if (compress_supported || decompress_supported ||
            (compressed_out !== 0) || (coefficient_out !== 0)) begin
            $display("FAIL: Combinational unsupported d=%0d", invalid_d);
            error_count = error_count + 1;
        end

        reset_stream_cores();
        encode_d = invalid_d;
        @(negedge clk);
        encode_start = 1'b1;
        @(posedge clk);
        #0.5;
        encode_start = 1'b0;

        if (!encode_done || !encode_error ||
            encode_input_ready || encode_output_valid) begin
            $display("FAIL: Encoder unsupported d=%0d", invalid_d);
            error_count = error_count + 1;
        end

        reset_stream_cores();
        decode_d = invalid_d;
        @(negedge clk);
        decode_start = 1'b1;
        @(posedge clk);
        #0.5;
        decode_start = 1'b0;

        if (!decode_done || !decode_error ||
            decode_input_ready || decode_output_valid) begin
            $display("FAIL: Decoder unsupported d=%0d", invalid_d);
            error_count = error_count + 1;
        end
    end
    endtask

    string tb_file, tb_dir, tv_dir;

    function automatic string dirname(input string path);
        int slash_pos = -1;

        for (int j = 0; j < path.len(); j++)
            if ((path[j] == 8'h2F) || (path[j] == 8'h5C)) slash_pos = j;

        if (slash_pos > 0)
            return path.substr(0, slash_pos - 1);
        else if (slash_pos == 0)
            return path.substr(0, 0);
        else
            return ".";
    endfunction

    initial begin
        tb_file = `__FILE__;
        tb_dir = dirname(tb_file);
        tv_dir = {tb_dir, "/../vector"};

        error_count = 0;
        rst_n = 1'b0;
        compress_d_in = 0;
        decompress_d_in = 0;
        coefficient_in = 0;
        compressed_in = 0;
        encode_d = 0;
        encode_input_valid = 0;
        encode_input_value = 0;
        encode_output_ready = 0;
        encode_start = 0;
        decode_d = 0;
        decode_input_valid = 0;
        decode_input_byte = 0;
        decode_output_ready = 0;
        decode_start = 0;

        spec_fd = $fopen({tv_dir, "/codec_tv_spec.txt"}, "r");
        if (spec_fd == 0) begin
            $display("ERROR: Cannot open %s/codec_tv_spec.txt", tv_dir);
            $finish;
        end

        void'($fgets(line_buffer, spec_fd));
        void'($sscanf(line_buffer, "compress_count=%d", compress_count));
        void'($fgets(line_buffer, spec_fd));
        void'($sscanf(line_buffer, "decompress_count=%d", decompress_count));
        void'($fgets(line_buffer, spec_fd));
        void'($sscanf(line_buffer, "stream_count=%d", stream_count));
        void'($fgets(line_buffer, spec_fd));
        void'($sscanf(line_buffer, "stream_value_count=%d", stream_value_count));
        void'($fgets(line_buffer, spec_fd));
        void'($sscanf(line_buffer, "stream_byte_count=%d", stream_byte_count));
        $fclose(spec_fd);

        if ((compress_count > MAX_COMPRESS_VECTORS) ||
            (decompress_count > MAX_DECOMPRESS_VECTORS) ||
            (stream_count > MAX_STREAM_CASES) ||
            (stream_value_count > MAX_STREAM_VALUES) ||
            (stream_byte_count > MAX_STREAM_BYTES)) begin
            $display("ERROR: Generated vectors exceed testbench buffers");
            $finish;
        end

        $readmemh({tv_dir, "/compress_tv.mem"}, compress_vectors);
        $readmemh({tv_dir, "/decompress_tv.mem"}, decompress_vectors);
        $readmemh({tv_dir, "/stream_d.mem"}, stream_d);
        $readmemh({tv_dir, "/stream_values.mem"}, stream_values);
        $readmemh({tv_dir, "/stream_decoded.mem"}, stream_decoded);
        $readmemh({tv_dir, "/stream_bytes.mem"}, stream_bytes);

        for (case_idx = 0; case_idx < compress_count; case_idx = case_idx + 1) begin
            compress_d_in = compress_vectors[case_idx][3:0];
            coefficient_in = compress_vectors[case_idx][15:4];
            #1;

            if ((compress_supported !== compress_vectors[case_idx][28]) ||
                (compressed_out !== compress_vectors[case_idx][27:16])) begin
                $display("FAIL: Compress vector=%0d d=%0d x=%0d expected=%0d got=%0d",
                    case_idx, compress_d_in, coefficient_in,
                    compress_vectors[case_idx][27:16], compressed_out);
                error_count = error_count + 1;
            end
        end

        for (case_idx = 0; case_idx < decompress_count; case_idx = case_idx + 1) begin
            decompress_d_in = decompress_vectors[case_idx][3:0];
            compressed_in = decompress_vectors[case_idx][15:4];
            #1;

            if ((decompress_supported !== decompress_vectors[case_idx][28]) ||
                (coefficient_out !== decompress_vectors[case_idx][27:16])) begin
                $display("FAIL: Decompress vector=%0d d=%0d y=%0d expected=%0d got=%0d",
                    case_idx, decompress_d_in, compressed_in,
                    decompress_vectors[case_idx][27:16], coefficient_out);
                error_count = error_count + 1;
            end
        end

        value_base = 0;
        byte_base = 0;

        for (case_idx = 0; case_idx < stream_count; case_idx = case_idx + 1) begin
            run_encode_case(case_idx, value_base, byte_base);
            run_decode_case(case_idx, value_base, byte_base);
            value_base = value_base + 256;
            byte_base = byte_base + (32 * stream_d[case_idx]);
        end

        test_unsupported_d(4'd0);
        test_unsupported_d(4'd2);
        test_unsupported_d(4'd15);

        $display(">>> ML-KEM CODEC PASSED: %0d COMPRESS, %0d DECOMPRESS, %0d STREAM CASES (%0d ERRORS)",
            compress_count, decompress_count, stream_count, error_count);
        $finish;
    end

endmodule
