module framed_uart_tb;
 parameter DEPTH=16;
 parameter CLOCK_MHZ=24;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,rxpin=1;wire txpin;
 wire [7:0] rx,tx,host_rx;wire rv,send,tbusy,fault,busy,host_valid,unused_pin,unused_busy;
 uart #(.DIV(CLOCK_MHZ)) device(clk,reset,rxpin,txpin,rx,rv,tx,send,tbusy);
 framed_link #(.CLOCK_HZ(CLOCK_MHZ*1000000),.RX_TIMEOUT(CLOCK_MHZ*10000)) link(clk,reset,rx,rv,tx,send,tbusy,fault,busy);
 uart #(.DIV(CLOCK_MHZ)) host(clk,reset,txpin,unused_pin,host_rx,host_valid,8'd0,1'b0,unused_busy);
 reg [7:0] req[0:23];reg [7:0] out[0:32767];integer n=0,ticks=0;
 always @(posedge clk)begin ticks=ticks+1;if(host_valid)begin out[n]=host_rx;n=n+1;end end
 function [15:0] crc(input [15:0] c,input [7:0] b);
 reg [15:0] v;integer k;begin v=c^{b,8'd0};for(k=0;k<8;k=k+1)v=v[15]?(v<<1)^16'h1021:v<<1;crc=v;end endfunction
 task byte_in(input [7:0] b);integer k;begin
 @(negedge clk);rxpin=0;repeat(CLOCK_MHZ)@(negedge clk);
 for(k=0;k<8;k=k+1)begin rxpin=b[k];repeat(CLOCK_MHZ)@(negedge clk);end
 rxpin=1;repeat(CLOCK_MHZ)@(negedge clk);
 end endtask
 task request(input [7:0] op,input [31:0] id,a,b);
 integer i;reg [15:0] c;begin
 req[0]=165;req[1]=90;req[2]=2;req[3]=op;req[4]=24;req[5]=0;
 for(i=0;i<4;i=i+1)begin req[6+i]=32'd1>>(8*i);req[10+i]=id>>(8*i);req[14+i]=a>>(8*i);req[18+i]=b>>(8*i);end
 c=16'hffff;for(i=0;i<22;i=i+1)c=crc(c,req[i]);req[22]=c;req[23]=c>>8;
 for(i=0;i<24;i=i+1)byte_in(req[i]);
 end endtask
 integer i,j,start_tick,upload_tick,end_tick,base;reg [15:0] c;reg [31:0] value;
 initial begin
 repeat(4)@(negedge clk);reset=0;request(0,0,0,0);wait(n==32);
 start_tick=ticks;
 for(i=0;i<256;i=i+1)begin request("W",i+1,i,{16'd3,i[15:0]});if((i+1)%DEPTH==0||i==255)wait(n>=(i+2)*32);end
 upload_tick=ticks; base=n;
 for(i=0;i<128;i=i+1)begin request("D",257+i,0,0);if((i+1)%DEPTH==0)wait(n>=base+(i+1)*32);end
 end_tick=ticks;
 for(i=0;i<n;i=i+32)begin
 c=16'hffff;for(j=0;j<30;j=j+1)c=crc(c,out[i+j]);if({out[i+31],out[i+30]}!==c)$fatal(1,"UART CRC");
 if(out[i+14]!=0)$fatal(1,"UART status");
 if(i>=base)begin value={out[i+27],out[i+26],out[i+25],out[i+24]};if(value!=97920)$fatal(1,"UART reference");end
 end
 if(fault)$fatal(1,"link fault");
 $display("UART_METRIC depth=%0d upload_cycles=%0d resident_cycles=%0d jobs=128 clock_hz=%0d baud=1000000",DEPTH,upload_tick-start_tick,end_tick-upload_tick,CLOCK_MHZ*1000000);
 $display("PASS UART pin-level framing upload reference credits");$finish;
 end
 initial begin #150000000;$fatal(1,"timeout");end
endmodule
