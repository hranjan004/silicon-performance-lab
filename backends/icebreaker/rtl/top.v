module top(input clk,input rst_n,input usb_rx,output usb_tx,
 output led_r_n,output led_g_n,
 output dvi_clk,output dvi_hs,output dvi_vs,output dvi_de,
 output [3:0] dvi_r,output [3:0] dvi_g,output [3:0] dvi_b);
 wire clock,locked;
 SB_PLL40_PAD #(.FEEDBACK_PATH("SIMPLE"),.DIVR(4'd0),.DIVF(7'd66),.DIVQ(3'd5),.FILTER_RANGE(3'd1)) pll
 (.PACKAGEPIN(clk),.PLLOUTGLOBAL(clock),.LOCK(locked),.RESETB(1'b1),.BYPASS(1'b0));
 reg [2:0] ready=0;
 always @(posedge clock or negedge rst_n) if(!rst_n) ready<=0;else ready<={ready[1:0],locked};
 wire reset=!ready[2],valid,send,tx_busy,busy;wire [7:0] received,outgoing;
 reg booted;always @(posedge clock) if(reset)booted<=0;else booted<=1;
 wire [8:0] frame_addr;wire [7:0] frame_data;wire frame_valid;
 // Render once on boot; startup reply is drained by the host before commands.
 uart #(.DIV(218)) serial(clock,reset,usb_rx,usb_tx,received,valid,outgoing,send,tx_busy);
 controller control(clock,reset,booted?received:8'h52,booted?valid:1'b1,
 outgoing,send,tx_busy,busy,frame_addr,frame_data,frame_valid);
 video scanout(clock,reset,frame_valid,frame_addr,frame_data,dvi_hs,dvi_vs,dvi_de,dvi_r,dvi_g,dvi_b);
 // Forward an inverted pixel clock: registered data is stable at rising DVI clock.
 SB_IO #(.PIN_TYPE(6'b010000)) clock_out(.PACKAGE_PIN(dvi_clk),.OUTPUT_CLK(clock),.D_OUT_0(1'b0),.D_OUT_1(1'b1));
 assign led_r_n=!busy;assign led_g_n=!ready[2];
endmodule
