`timescale 1ns/1ps
module uart_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;reg [7:0] data=0;wire tx,busy,valid;wire [7:0] received;
 uart #(.DIV(8)) dut(clk,reset,tx,tx,received,valid,data,start,busy);
 integer count=0;
 always @(posedge clk) if(valid) begin if(received!==data)$fatal(1,"UART mismatch");count=count+1;end
 task send;input [7:0] b;begin
 @(negedge clk);data=b;start=1;@(negedge clk);start=0;
 wait(busy);wait(!busy);repeat(12) @(negedge clk);
 end endtask
 initial begin
 repeat(4) @(negedge clk);reset=0;send(8'h00);send(8'hff);send(8'ha5);send(8'h43);
 if(count!=4)$fatal(1,"UART receive count");$display("PASS UART loopback");$finish;
 end
 initial begin #100000;$fatal(1,"Timeout");end
endmodule
