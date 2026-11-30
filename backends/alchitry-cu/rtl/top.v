module top(input clk,input rst_n,input usb_rx,output usb_tx,output [7:0] led);
 wire clock,locked;
 SB_PLL40_CORE #(.FEEDBACK_PATH("SIMPLE"),.DIVR(4'd0),.DIVF(7'd7),.DIVQ(3'd5),.FILTER_RANGE(3'd5)) pll
 (.REFERENCECLK(clk),.PLLOUTCORE(clock),.LOCK(locked),.RESETB(rst_n),.BYPASS(1'b0));
 reg [2:0] ready=0;
 always @(posedge clock or negedge rst_n) if(!rst_n) ready<=0;else ready<={ready[1:0],locked};
 wire reset=!ready[2],valid,send,tx_busy,busy;wire [7:0] received,outgoing;
 uart serial(clock,reset,usb_rx,usb_tx,received,valid,outgoing,send,tx_busy);
 controller control(clock,reset,received,valid,outgoing,send,tx_busy,busy);
 assign led={6'b0,busy,ready[2]};
endmodule
