module vector_tb;
 parameter LANES=8;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0,we=0;reg [7:0] op=0,addr=0;reg [31:0] data=0;
 wire busy,done;wire [31:0] result,cycles;
 vector_engine #(.LANES(LANES)) dut(clk,reset,start,op,we,addr,data,busy,done,result,cycles);
 integer i,j,seed=8729;reg signed [15:0] a,b;reg [31:0] dot,xsum;reg signed [31:0] product;
 task run(input [7:0] command,input [31:0] expected);
 begin
 @(negedge clk);op=command;start=1;@(negedge clk);start=0;
 wait(done);#1;if(result!==expected) $fatal(1,"lanes=%0d op=%s got=%h expected=%h",LANES,command,result,expected);
 if(cycles!==256/LANES+3) $fatal(1,"cycles");
 end endtask
 initial begin
 repeat(3) @(negedge clk);reset=0;
 for(j=0;j<30;j=j+1) begin
  dot=0;xsum=0;
  for(i=0;i<256;i=i+1) begin
   a=$random(seed);b=$random(seed);if(j==0) begin a=-32768;b=-32768;end
   product=a*b;dot=dot+product;xsum=xsum+{16'd0,(a^b)};
   @(negedge clk);we=1;addr=i;data={b,a};
  end
  @(negedge clk);we=0;
  run("D",dot);run("X",xsum);
 end
 $display("PASS vector lanes=%0d trials=30 cycles=%0d",LANES,cycles);$finish;
 end
 initial begin #1000000;$fatal(1,"timeout");end
endmodule
