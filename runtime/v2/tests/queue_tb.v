module vector_queue_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,valid=0,pop=0;reg [95:0] descriptor=0;
 wire ready,cv,empty,busy;wire [127:0] completion;
 vector_queue dut(clk,reset,valid,descriptor,ready,pop,completion,cv,empty,busy);
 reg [31:0] exp_id[0:4095],exp_result[0:4095];reg [7:0] exp_status[0:4095];
 integer sent=0,received=0,seed=8123,i,j,tick=0;reg drain=1;
 integer prev_commit=0,min_interval=999999;
 always @(posedge clk) if(!reset && dut.state==5 && dut.reply[31:16]==256)begin
  if(prev_commit!=0 && tick-prev_commit<min_interval)min_interval=tick-prev_commit;
  prev_commit=tick;
 end
 reg [31:0] dot,xsum,data;reg signed [15:0] a,b;reg signed [31:0] product;
 always @(negedge clk) begin tick=tick+1;pop=drain&&!empty&&(($random(seed)&3)!=0);end
 always @(posedge clk) begin
  #1;if(!reset&&cv)begin
   if(completion[127:96]!==exp_id[received]||completion[63:32]!==exp_result[received]||completion[15:8]!==exp_status[received])$fatal(1,"completion mismatch %d got=%h",received,completion);
   received=received+1;
  end
 end
 task submit(input [7:0] op,input [23:0] arg,input [31:0] value,input [31:0] expected,input [7:0] status);
 begin
 @(negedge clk);descriptor={32'(sent+1),op,arg,value};valid=1;
 exp_id[sent]=sent+1;exp_result[sent]=expected;exp_status[sent]=status;sent=sent+1;
 @(posedge clk);while(!ready)@(posedge clk);@(negedge clk);valid=0;
 end endtask
 initial begin
 repeat(4)@(negedge clk);reset=0;
 submit("D",0,0,0,1);submit("R",0,0,0,1);submit("W",9,0,0,1);
 for(j=0;j<8;j=j+1)begin
 dot=0;xsum=0;
 for(i=0;i<256;i=i+1)begin
 a=$random(seed);b=$random(seed);data={b,a};product=a*b;dot=dot+product;xsum=xsum+{16'd0,a^b};
 submit("W",i,data,data,0);
 end
 for(i=0;i<20;i=i+1)begin submit("D",0,0,dot,0);submit("X",0,0,xsum,0);end
 end
 wait(received==sent);@(negedge clk);
 // Watchdog expiry must invalidate resident memory, then reject later work.
 force dut.done=0;submit("D",0,0,0,2);wait(received==sent);release dut.done;
 submit("D",0,0,0,1);wait(received==sent);
 // Force both queues full: 32 jobs can be held including active.
 drain=0;
 for(i=0;i<32;i=i+1)submit("R",0,0,0,1);
 repeat(100)@(negedge clk);if(ready)$fatal(1,"missing queue backpressure");
 drain=1;wait(received==sent);
 // Global reset cancels an active job and queued completions.
 drain=0;submit("R",0,0,0,1);repeat(4)@(negedge clk);reset=1;valid=0;repeat(3)@(negedge clk);
 sent=0;received=0;reset=0;drain=1;
 submit("D",0,0,0,1);wait(received==sent);
 $display("QUEUE_METRIC min_kernel_interval=%0d kernel_cycles=35",min_interval);
 $display("PASS vector queue randomized inputs/backpressure ownership watchdog reset");$finish;
 end
 initial begin #20000000;$fatal(1,"timeout sent=%d received=%d",sent,received);end
endmodule
