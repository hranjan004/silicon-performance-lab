// 640x480 active; 800x525 total. 25.125 MHz -> 59.8214 Hz.
// Framebuffer is 64x64 mono, scaled 4x at (192,112). Separate read port.
module video(input clk,input reset,input frame_valid,
 output [8:0] frame_addr,input [7:0] frame_data,
 output reg hs,output reg vs,output reg de,
 output reg [3:0] red,output reg [3:0] green,output reg [3:0] blue);
 reg [9:0] x,y;
 wire active=x<640 && y<480;
 wire region=x>=192 && x<448 && y>=112 && y<368;
 wire [9:0] local_x=x-192,local_y=y-112;
 assign frame_addr={local_y[7:2],local_x[7:5]};
 reg [2:0] bit_index;
 reg region_q,hs_q,vs_q,de_q,visible;
 reg [2:0] bar_q;
 wire pixel=frame_data[bit_index];
 always @(posedge clk) begin
  if(reset) begin
   x<=0;y<=0;visible<=0;bit_index<=0;region_q<=0;de_q<=0;hs_q<=1;vs_q<=1;bar_q<=0;
   hs<=1;vs<=1;de<=0;red<=0;green<=0;blue<=0;
  end else begin
   if(x==799) begin x<=0;if(y==524)y<=0;else y<=y+1;end else x<=x+1;
   // Only reveal a completed framebuffer at the next frame boundary.
   if(!frame_valid) visible<=0;
   else if(x==799&&y==524) visible<=1;
   bit_index<=local_x[4:2];region_q<=region&&visible;bar_q<=x[9:7];
   hs_q<=!(x>=656&&x<752);vs_q<=!(y>=490&&y<492);de_q<=active;
   // Second stage matches the synchronous RAM's one-cycle read latency.
   hs<=hs_q;vs<=vs_q;de<=de_q;
   if(!de_q) begin red<=0;green<=0;blue<=0;end
   else if(region_q) begin red<=pixel?4'h4:4'h1;green<=pixel?4'hf:4'h1;blue<=pixel?4'h8:4'h1;end
   else begin red<=bar_q[2]?4'h5:4'h0;green<=bar_q[1]?4'h5:4'h0;blue<=bar_q[0]?4'h5:4'h0;end
  end
 end
endmodule
