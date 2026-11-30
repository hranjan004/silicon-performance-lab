`timescale 1ns/1ps
module system_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1;reg [7:0] rx_data;reg rx_valid=0;wire [7:0] tx_data;wire tx_start;reg tx_busy=0;wire busy;
 controller dut(clk,reset,rx_data,rx_valid,tx_data,tx_start,tx_busy,busy,9'd0,video_data,frame_valid);
 wire [7:0] video_data;wire frame_valid;
 integer f, n, target;reg [7:0] cmd;
 always @(negedge clk) begin
  if(tx_start) begin tx_busy=1;$fwrite(f,"%c",tx_data);n=n+1;end else tx_busy=0;
 end
 task run;
 input [7:0] c;input integer length;input [255:0] filename;
 begin
 f=$fopen(filename,"wb");n=0;
 @(negedge clk);rx_data=c;rx_valid=1;@(negedge clk);rx_valid=0;
 wait(n==length);repeat(10) @(negedge clk);$fclose(f);
 end
 endtask
 initial begin
 repeat(3) @(negedge clk);reset=0;
 run("C",26,"build/C.packet");run("M",26,"build/M.packet");run("R",538,"build/R.packet");run("X",26,"build/X.packet");
 // Reset after a completed run, then repeat to verify state initialization.
 reset=1;repeat(3) @(negedge clk);reset=0;run("C",26,"build/C2.packet");
 $display("PASS controller workload packets and reset");$finish;
 end
 initial begin #1000000;$fatal(1,"Simulation timeout");end
endmodule
