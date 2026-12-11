// SPDX-License-Identifier: MIT
// -----------------------------------------------------------------------------
// filter_pipeline
//   A chain of NSTAGES streaming 3x3 filters, chosen at elaboration time.
//
//   STAGES holds one 2-bit code per stage, stage 0 in the low bits:
//       2'd0 = pass-through (wire)   2'd1 = median3x3
//       2'd2 = gaussian3x3           2'd3 = sobel3x3
//   Default {sobel, gaussian, median} = 6'b11_10_01: the denoise -> smooth ->
//   edge chain of the 2023 thesis. Any order and any repeats are allowed
//   because every stage takes and returns the same pixel stream.
//
//   Latency adds up per stage (IMG_W + 2 + core latency). Throughput: one
//   pixel per clock. Between frames leave at least IMG_W+1 idle input cycles.
//
//   Author : Omar Elsayed. First version 2023 (BEng FYP, UTM); revised 2026.
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps
`default_nettype none

module filter_pipeline #(
    parameter integer              DW      = 8,
    parameter integer              IMG_W   = 256,
    parameter integer              IMG_H   = 256,
    parameter integer              PAD     = 1,
    parameter integer              NSTAGES = 3,
    parameter [2*NSTAGES-1:0]      STAGES  = 6'b11_10_01,
    parameter integer              THRESH  = 0       // Sobel stages: 0 = magnitude
) (
    input  wire          clk,
    input  wire          rst_n,
    input  wire          s_valid,
    input  wire          s_sof,
    input  wire [DW-1:0] s_data,
    output wire          m_valid,
    output wire          m_sof,
    output wire          m_eof,
    output wire [DW-1:0] m_data
);
    wire [NSTAGES:0]  v, sf, ef;
    wire [DW-1:0]     d [0:NSTAGES];

    assign v[0]  = s_valid;
    assign sf[0] = s_sof;
    assign ef[0] = 1'b0;
    assign d[0]  = s_data;

    genvar i;
    generate
        for (i = 0; i < NSTAGES; i = i + 1) begin : g_stage
            localparam [1:0] KIND = STAGES[2*i +: 2];
            if (KIND == 2'd1) begin : g_median
                median3x3 #(.DW(DW), .IMG_W(IMG_W), .IMG_H(IMG_H), .PAD(PAD)) u (
                    .clk(clk), .rst_n(rst_n), .s_valid(v[i]), .s_sof(sf[i]), .s_data(d[i]),
                    .m_valid(v[i+1]), .m_sof(sf[i+1]), .m_eof(ef[i+1]), .m_data(d[i+1]));
            end else if (KIND == 2'd2) begin : g_gauss
                gaussian3x3 #(.DW(DW), .IMG_W(IMG_W), .IMG_H(IMG_H), .PAD(PAD)) u (
                    .clk(clk), .rst_n(rst_n), .s_valid(v[i]), .s_sof(sf[i]), .s_data(d[i]),
                    .m_valid(v[i+1]), .m_sof(sf[i+1]), .m_eof(ef[i+1]), .m_data(d[i+1]));
            end else if (KIND == 2'd3) begin : g_sobel
                sobel3x3 #(.DW(DW), .IMG_W(IMG_W), .IMG_H(IMG_H), .PAD(PAD), .THRESH(THRESH)) u (
                    .clk(clk), .rst_n(rst_n), .s_valid(v[i]), .s_sof(sf[i]), .s_data(d[i]),
                    .m_valid(v[i+1]), .m_sof(sf[i+1]), .m_eof(ef[i+1]), .m_data(d[i+1]));
            end else begin : g_bypass
                assign v[i+1]  = v[i];
                assign sf[i+1] = sf[i];
                assign ef[i+1] = ef[i];
                assign d[i+1]  = d[i];
            end
        end
    endgenerate

    assign m_valid = v[NSTAGES];
    assign m_sof   = sf[NSTAGES];
    assign m_eof   = ef[NSTAGES];
    assign m_data  = d[NSTAGES];
endmodule

`default_nettype wire
