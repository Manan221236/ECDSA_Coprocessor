`timescale 1ns / 1ps

/*
Modular adder/subtractor using 2's complement:
- If subtract == 0: out = (in_a + in_b) mod in_m
- If subtract == 1: out = (in_a - in_b) mod in_m

TIP! You can assume that in_a and in_b are smaller than in_m
-> in_a mod in_m = in_a
-> in_b mod in_m = in_b
*/


module modadder(
    input  wire [376:0] in_a,
    input  wire [376:0] in_b,
    input  wire [376:0] in_m,
    input  wire         subtract,
    input  wire         start,
    input  wire         clk,
    input  wire         resetn,
    output reg [376:0] result,
    output reg         done
); 
    wire [127:0] b_low_mux = subtract ? ~in_b[127:0] : in_b[127:0];
    wire [128:0] sum1_low = in_a[127:0] + b_low_mux + subtract;
    
    reg [127:0] sum1_low_buf1;
    reg c1_low_buf1;
    reg [127:0] a_mid_buf1, b_mid_buf1;
    reg [120:0] a_top_buf1, b_top_buf1;
    reg [127:0] m_low_buf1, m_mid_buf1;
    reg [120:0] m_top_buf1;
    reg sub_buf1;
    
    always@(posedge clk)begin
        if(~resetn)begin
            sum1_low_buf1 <= 128'd0;
            c1_low_buf1 <= 1'd0;
            a_mid_buf1 <= 128'd0;
            b_mid_buf1 <= 128'd0;
            a_top_buf1 <= 121'd0;
            b_top_buf1 <= 121'd0;
            m_low_buf1 <= 128'd0;
            m_mid_buf1 <= 128'd0;
            m_top_buf1 <= 121'd0;
            sub_buf1 <= 1'd0;
        end
        else begin
            sum1_low_buf1 <= sum1_low[127:0];
            c1_low_buf1 <= sum1_low[128];
            a_mid_buf1 <= in_a[255:128];
            b_mid_buf1 <= in_b[255:128];
            a_top_buf1 <= in_a[376:256];
            b_top_buf1 <= in_b[376:256];
            m_low_buf1 <= in_m[127:0];
            m_mid_buf1 <= in_m[255:128];
            m_top_buf1 <= in_m[376:256];
            sub_buf1 <= subtract;
        end
    end
    
    
    wire [127:0] b_mid_mux = sub_buf1 ? ~b_mid_buf1 : b_mid_buf1;
    wire [128:0] sum1_mid = a_mid_buf1 + b_mid_mux + c1_low_buf1;
    
    wire [127:0] m_low_mux = sub_buf1 ? m_low_buf1 : ~m_low_buf1;
    wire cin2 = ~sub_buf1;
    wire [128:0] sum2_low = sum1_low_buf1 + m_low_mux + cin2;
    
    reg [127:0] sum1_low_buf2, sum1_mid_buf2;
    reg c1_mid_buf2;
    reg [127:0] sum2_low_buf2;
    reg c2_low_buf2;
    reg [120:0] a_top_buf2, b_top_buf2, m_top_buf2;
    reg [127:0] m_mid_buf2;
    reg sub_buf2;
    
    always@(posedge clk)begin
        if(~resetn) begin
            sum1_low_buf2 <= 128'd0;
            sum1_mid_buf2 <= 128'd0;
            c1_mid_buf2 <= 1'd0;
            sum2_low_buf2 <= 128'd0;
            c2_low_buf2 <= 1'd0;
            a_top_buf2 <= 121'd0;
            b_top_buf2 <= 121'd0;
            m_top_buf2 <= 121'd0;
            m_mid_buf2 <= 128'd0;
            sub_buf2 <= 1'd0;
        end
        else begin
            sum1_low_buf2 <= sum1_low_buf1;
            sum1_mid_buf2 <= sum1_mid[127:0];
            c1_mid_buf2 <= sum1_mid[128];
            sum2_low_buf2 <= sum2_low[127:0];
            c2_low_buf2 <= sum2_low[128];
            a_top_buf2 <= a_top_buf1;
            b_top_buf2 <= b_top_buf1;
            m_top_buf2 <= m_top_buf1;
            m_mid_buf2 <= m_mid_buf1;
            sub_buf2 <= sub_buf1;
        end
       
    end
    
    wire [120:0] b_top_mux = sub_buf2 ? ~b_top_buf2 : b_top_buf2;
    wire [121:0] sum1_top = a_top_buf2 + b_top_mux + c1_mid_buf2;
    
    wire [127:0] m_mid_mux = sub_buf2 ? m_mid_buf2 : ~m_mid_buf2;
    wire [128:0] sum2_mid = sum1_mid_buf2 + m_mid_mux + c2_low_buf2;
    
    reg [127:0] sum1_low_buf3, sum1_mid_buf3;
    reg [120:0] sum1_top_buf3;
    reg c1_buf3;
    reg [127:0] sum2_low_buf3, sum2_mid_buf3;
    reg c2_mid_buf3;
    reg [120:0] m_top_buf3;
    reg sub_buf3;
    
    always@(posedge clk)begin
        if(~resetn)begin
            sum1_low_buf3 <= 128'd0;
            sum1_mid_buf3 <= 128'd0;
            sum1_top_buf3 <= 121'd0;
            c1_buf3 <= 1'd0;
            sum2_low_buf3 <= 128'd0;
            sum2_mid_buf3 <= 128'd0;
            c2_mid_buf3 <= 1'd0;
            m_top_buf3 <= 121'd0;
            sub_buf3 <= 1'd0;
        end
        else begin
            sum1_low_buf3 <= sum1_low_buf2;
            sum1_mid_buf3 <= sum1_mid_buf2;
            sum1_top_buf3 <= sum1_top[120:0];
            c1_buf3 <= sum1_top[121];
            sum2_low_buf3 <= sum2_low_buf2;
            sum2_mid_buf3 <= sum2_mid[127:0];
            c2_mid_buf3 <= sum2_mid[128];
            m_top_buf3 <= m_top_buf2;
            sub_buf3 <= sub_buf2;
        end
    end
    
    wire [120:0] m_top_mux = sub_buf3 ? m_top_buf3 : ~m_top_buf3;
    wire [121:0] sum2_top = sum1_top_buf3 + m_top_mux + c2_mid_buf3;
    
    reg [127:0] sum1_low_buf4, sum1_mid_buf4, sum2_low_buf4, sum2_mid_buf4;
    reg [120:0] sum1_top_buf4, sum2_top_buf4;
    reg c1_buf4, c2_buf4, sub_buf4;
    
    always@(posedge clk)begin
        if(~resetn)begin
            sum1_low_buf4 <= 128'd0;
            sum1_mid_buf4 <= 128'd0;
            sum2_low_buf4 <= 128'd0;
            sum2_mid_buf4 <= 128'd0;
            sum1_top_buf4 <= 121'd0;
            sum2_top_buf4 <= 121'd0;
            c1_buf4 <= 1'd0;
            c2_buf4 <= 1'd0;
            sub_buf4 <= 1'd0;
        end
        else begin
            sum1_low_buf4 <= sum1_low_buf3;
            sum1_mid_buf4 <= sum1_mid_buf3;
            sum2_low_buf4 <= sum2_low_buf3;
            sum2_mid_buf4 <= sum2_mid_buf3;
            sum1_top_buf4 <= sum1_top_buf3;
            sum2_top_buf4 <= sum2_top[120:0];
            c2_buf4 <= sum2_top[121];
            c1_buf4 <= c1_buf3;
            sub_buf4 <= sub_buf3;
        end
    end
    
    wire sel = sub_buf4 ? ~c1_buf4 : (c1_buf4 | c2_buf4);
    
    always @(posedge clk) begin
        if(~resetn)begin
            result <= 377'd0;
        end
        else begin
            result <= sel ? {sum2_top_buf4, sum2_mid_buf4, sum2_low_buf4} : {sum1_top_buf4, sum1_mid_buf4, sum1_low_buf4};
        end
    end
    
    reg done_buf1, done_buf2, done_buf3, done_buf4;
    always@(posedge clk)begin
        if(~resetn)begin
            done_buf1 <= 1'd0;
            done_buf2 <= 1'd0;
            done_buf3 <= 1'd0;
            done_buf4 <= 1'd0;
            done <= 1'd0;
        end
        else begin
            done_buf1 <= start;
            done_buf2 <= done_buf1;
            done_buf3 <= done_buf2;
            done_buf4 <= done_buf3;
            done <= done_buf4;
        end
    end
    

endmodule

