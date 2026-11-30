`timescale 1ns/1ps
module queue_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,cmd_valid=0,completion_pop=0;reg [63:0] cmd_data=0;
 wire cmd_ready,completion_valid,completion_empty,command_stalled,completion_underflow,busy,frame_valid;
 wire [159:0] completion_data;wire [2:0] command_count,completion_count;wire [7:0] video_data;
 queued_accelerator #(.ADDR_BITS(2)) dut(clk,reset,cmd_valid,cmd_data,cmd_ready,
  completion_pop,completion_data,completion_valid,completion_empty,command_count,completion_count,
  command_stalled,completion_underflow,9'd0,video_data,frame_valid,busy);
 reg [7:0] rom_opcode=0;wire [31:0] rom_policy;
 kernel_rom rom(clk,rom_opcode,rom_policy);
 integer i;reg [31:0] golden_c,golden_m,golden_r;integer x,y,j;reg [15:0] a,b,c,d;
 task submit(input [31:0] id,input [31:0] op);
 begin
  @(negedge clk);cmd_data={id,op};cmd_valid=1;
  while(!cmd_ready) @(negedge clk);
  @(posedge clk);@(negedge clk);cmd_valid=0;
 end
 endtask
 task receive(input [31:0] id,input [31:0] status,input [7:0] op);
 reg [31:0] ec,eu,er;
 begin
  while(completion_empty) @(negedge clk);
  @(negedge clk);completion_pop=1;
  @(posedge clk);#1;
  if(!completion_valid || completion_data[159:128]!==id || completion_data[127:96]!==status)
   $fatal(1,"completion ID/status got %h expected %0d/%0d",completion_data,id,status);
  if(status==0) begin
   ec=op=="M"?2049:4096;eu=op=="C"?16384:op=="M"?8192:4096;
   er=op=="C"?golden_c:op=="M"?golden_m:golden_r;
   if(completion_data[95:0]!=={ec,eu,er}) $fatal(1,"kernel result mismatch");
  end else if(completion_data[95:0]!==0) $fatal(1,"error leaked stale result");
  @(negedge clk);completion_pop=0;
 end
 endtask
 initial begin
  a=1;b=2;c=3;d=4;
  for(j=0;j<4096;j=j+1) begin a=a*109+89;b=b*109+89;c=c*109+89;d=d*109+89;end
  golden_c=a^b^c^d;golden_m=0;golden_r=0;
  for(j=0;j<1024;j=j+1) golden_m=golden_m+(j^32'ha5a55a5a);
  for(y=0;y<64;y=y+1) for(x=0;x<64;x=x+1)
   if((x-8)*8-(y-8)*48<=0 && (x-56)*40+(y-16)*32<=0 && (x-24)*(-48)+(y-56)*16<=0) golden_r=golden_r+1;
  repeat(3) @(negedge clk);reset=0;
  // Check all 256 ROM entries, including registered one-edge lookup.
  for(i=0;i<256;i=i+1) begin
   @(negedge clk);rom_opcode=i;@(posedge clk);#1;
   if(rom_policy!==(i==67?32'h10004000:i==77?32'h08012000:i==82?32'h10001000:32'd0)) $fatal(1,"ROM policy mismatch");
  end
  submit(1,"C");submit(2,"M");submit(3,"R");submit(4,"C");
  wait(completion_count==4);
  submit(5,"X");submit(6,32'h00000143);submit(7,"M");submit(8,"R");
  wait(command_count==4);
  // Completions stopped: dispatcher must leave queued descriptors untouched.
  fork
   submit(14,"C"); // hold stable descriptor until ready; accept exactly once
   begin
    repeat(100) begin @(negedge clk);#1;if(!command_stalled || cmd_ready || command_count!=4 || completion_count!=4 || busy) $fatal(1,"backpressure lost");end
    receive(1,0,"C");receive(2,0,"M");receive(3,0,"R");receive(4,0,"C");
    receive(5,1,"X");receive(6,1,"C");receive(7,0,"M");receive(8,0,"R");receive(14,0,"C");
   end
  join
  // Engine completion fault injection: watchdog resets engine then reports failure.
  submit(9,"C");force dut.done=0;submit(10,"M");
  wait(!completion_empty);release dut.done;receive(9,2,"C");
  receive(10,0,"M");
  // Global reset cancels active, queued and completed work; old RAM is invalidated.
  submit(11,"R");submit(12,"X");wait(dut.state==5);
  @(negedge clk);reset=1;@(negedge clk);reset=0;
  repeat(5100) begin @(negedge clk);if(!completion_empty || command_count!=0 || busy) $fatal(1,"stale work after reset");end
  submit(13,"C");receive(13,0,"C");
  if(command_stalled || completion_underflow) $fatal(1,"unexpected external protocol error");
  $display("PASS queued accelerator: ROM 256 entries, C/M/R golden outputs, full queues, invalid descriptors, watchdog recovery, reset cancellation");
  $finish;
 end
 initial begin #3000000;$fatal(1,"queue test timeout");end
endmodule
