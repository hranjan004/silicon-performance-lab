`timescale 1ns/1ps
module video_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;
 wire busy,done,frame_valid;wire [31:0] cycles,units,result;
 wire [8:0] addr;wire [7:0] data,uart_data;
 wire hs,vs,de;wire [3:0] r,g,b;
 core engine(clk,reset,start,8'h52,busy,done,cycles,units,result,9'd0,uart_data,addr,data,frame_valid);
 video dut(clk,reset,frame_valid,addr,data,hs,vs,de,r,g,b);
 integer i,x,y,lx,ly,covered,active_count,hs_count,vs_count;
 reg [11:0] expected;reg covered_pixel;
 initial begin
 repeat(3) @(negedge clk);reset=0;start=1;
 @(negedge clk);start=0;
 // First output pixel is emitted on the second edge after reset.
 // Skip first complete frame and the one pipeline-fill cycle.
 repeat(420000) @(posedge clk);
 for(i=0;i<420000;i=i+1) begin
  @(posedge clk);#1;
  x=i%800;y=i/800;
  if(de!==(x<640&&y<480))$fatal(1,"DE mismatch at %d,%d",x,y);
  if(hs!==(!(x>=656&&x<752)))$fatal(1,"HS mismatch");
  if(vs!==(!(y>=490&&y<492)))$fatal(1,"VS mismatch");
  expected=0;
  if(x<640&&y<480) begin
   if(x>=192&&x<448&&y>=112&&y<368) begin
    lx=(x-192)/4;ly=(y-112)/4;
    covered_pixel=((lx-8)*8-(ly-8)*48<=0)&&((lx-56)*40+(ly-16)*32<=0)&&(-(lx-24)*48+(ly-56)*16<=0);
    expected=covered_pixel?12'h4f8:12'h111;
   end else expected={(x>=512?4'h5:4'h0),((x/256)%2?4'h5:4'h0),((x/128)%2?4'h5:4'h0)};
  end
  if({r,g,b}!==expected)$fatal(1,"RGB mismatch %d,%d actual=%h expected=%h",x,y,{r,g,b},expected);
 end
 $display("PASS full 800x525 video frame: every RGB pixel, DE, HS, VS");$finish;
 end
 initial begin #10000000;$fatal(1,"Video timeout");end
endmodule
