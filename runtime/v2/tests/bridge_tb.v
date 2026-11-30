// Interactive byte-level RTL bridge. -1 clocks 20000 cycles; 0..255 receives byte.
module bridge_tb;
 parameter CLOCK_HZ=30000000;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,rv=0,tbusy=0;reg [7:0] rx=0;
 wire [7:0] tx;wire send,fault,busy;integer delay=0;
 framed_link #(.CLOCK_HZ(CLOCK_HZ)) dut(clk,reset,rx,rv,tx,send,tbusy,fault,busy);
 always @(posedge clk) begin
  if(send&&!tbusy)begin $display("%02x",tx);tbusy<=1;delay<=3;end
  else if(delay>0)delay<=delay-1;else tbusy<=0;
 end
 integer value,rc;
 initial begin
 repeat(4)@(negedge clk);reset=0;
 forever begin
 rc=$fscanf(32'h80000000,"%d",value);
 if(rc!=1)$finish;
 if(value<0)repeat(20000)@(negedge clk);
 else begin @(negedge clk);rx=value;rv=1;@(negedge clk);rv=0;end
 $display(".");$fflush();
 end
 end
endmodule
