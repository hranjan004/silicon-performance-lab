module accelerator_top #(parameter LANES=8,parameter CLOCK_MHZ=24,parameter UART_DIV=CLOCK_MHZ)(input clk,rst_n,usb_rx,output usb_tx,led_r_n,led_g_n);
 localparam [2:0] PLL_DIVQ=CLOCK_MHZ>=34 ? 4 : 5;
 localparam [6:0] PLL_DIVF=CLOCK_MHZ>=34 ? CLOCK_MHZ*4/3-1 : CLOCK_MHZ*8/3-1;
 wire clock,locked;
 SB_PLL40_PAD #(.FEEDBACK_PATH("SIMPLE"),.DIVR(4'd0),.DIVF(PLL_DIVF),.DIVQ(PLL_DIVQ),.FILTER_RANGE(3'd1)) pll
 (.PACKAGEPIN(clk),.PLLOUTGLOBAL(clock),.LOCK(locked),.RESETB(1'b1),.BYPASS(1'b0));
 reg [2:0] ready=0;
 always @(posedge clock or negedge rst_n) if(!rst_n) ready<=0;else ready<={ready[1:0],locked};
 wire reset=!ready[2]; wire rv,send,tbusy,fault,busy;
 wire [7:0] rx,tx;
 uart #(.DIV(UART_DIV)) serial(clock,reset,usb_rx,usb_tx,rx,rv,tx,send,tbusy);
 framed_link #(.LANES(LANES),.CLOCK_HZ(CLOCK_MHZ*1000000),.RX_TIMEOUT(CLOCK_MHZ*10000)) link(clock,reset,rx,rv,tx,send,tbusy,fault,busy);
 assign led_r_n=!fault;assign led_g_n=!busy;
endmodule
