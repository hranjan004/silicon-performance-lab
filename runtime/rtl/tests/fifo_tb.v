`timescale 1ns/1ps
module fifo_tb;
 parameter ADDR_BITS=4;
 localparam DEPTH=1<<ADDR_BITS;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,push=0,pop=0;reg [31:0] wdata=0;
 wire [31:0] rdata;wire rvalid,full,empty,overflow,underflow;
 wire [ADDR_BITS:0] count;
`ifdef MAPPED
 ram_fifo dut(clk,reset,push,wdata,pop,rdata,rvalid,full,empty,count,overflow,underflow);
`else
 ram_fifo #(.WIDTH(32),.ADDR_BITS(ADDR_BITS)) dut(clk,reset,push,wdata,pop,rdata,rvalid,full,empty,count,overflow,underflow);
`endif
 reg [31:0] model[0:DEPTH-1];integer n=0,r=0,w=0,i;
 integer accepted_reads=0,accepted_writes=0,overflows=0,underflows=0,both=0;
 reg er,ew;reg [31:0] expected;reg [31:0] rng=32'hf00d1234;
 task step(input wr,input rd,input rst,input [31:0] data);
 begin
  @(negedge clk);push=wr;pop=rd;reset=rst;wdata=data;
  er=rd&&(n>0)&&!rst;ew=wr&&(n<DEPTH)&&!rst;
  if(er) expected=model[r];
  @(posedge clk);#1;
  if(rvalid!==er) $fatal(1,"rvalid mismatch");
  if(!rst && overflow!==(wr&&(n==DEPTH))) $fatal(1,"overflow mismatch");
  if(!rst && underflow!==(rd&&(n==0))) $fatal(1,"underflow mismatch");
  if(er && rdata!==expected) $fatal(1,"FIFO ordering/data mismatch got %h expected %h",rdata,expected);
  if(overflow) overflows=overflows+1;if(underflow) underflows=underflows+1;
  if(er&&ew) both=both+1;
  if(rst) begin n=0;r=0;w=0;if(overflow||underflow) $fatal(1,"reset flags");end
  else begin
   if(er) begin r=(r+1)%DEPTH;n=n-1;accepted_reads=accepted_reads+1;end
   if(ew) begin model[w]=data;w=(w+1)%DEPTH;n=n+1;accepted_writes=accepted_writes+1;end
  end
  if(count!==n || full!==(n==DEPTH) || empty!==(n==0)) $fatal(1,"occupancy/flag mismatch");
 end
 endtask
 initial begin
  step(0,0,1,0);
  step(0,1,0,0); // empty read rejected
  step(1,1,0,32'habcdef); // empty: accept write, reject pop (no bypass)
  step(0,1,0,0);
  for(i=0;i<DEPTH;i=i+1) step(1,0,0,i);
  step(1,0,0,32'hdeadbeef); // full write rejected
  step(1,1,0,32'hdeadbeef); // full: pop only; no same-address collision
  for(i=0;i<DEPTH;i=i+1) step(0,1,0,0);
  for(i=0;i<20000;i=i+1) begin
   rng=rng^(rng<<13);rng=rng^(rng>>17);rng=rng^(rng<<5);
   step(rng[0],rng[1],i%997==0,rng);
  end
  for(i=0;i<DEPTH;i=i+1) step(0,1,0,0);
  step(1,1,1,32'hffffffff); // reset wins over both requests
  step(0,1,0,0);
  if(!accepted_reads || !accepted_writes || !both || !overflows || !underflows) $fatal(1,"coverage missing");
  $display("PASS FIFO depth=%0d 20000 random cycles reads=%0d writes=%0d simultaneous=%0d overflow=%0d underflow=%0d",DEPTH,accepted_reads,accepted_writes,both,overflows,underflows);
  $finish;
 end
 initial begin #20000000;$fatal(1,"FIFO test timeout");end
endmodule
