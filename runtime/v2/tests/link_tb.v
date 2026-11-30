module link_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,rv=0,tbusy=0;reg [7:0] rx=0;
 wire [7:0] tx;wire send,fault,busy;
 framed_link #(.RX_TIMEOUT(100)) dut(clk,reset,rx,rv,tx,send,tbusy,fault,busy);
 reg [7:0] version=2;reg [15:0] length=24;
 reg [7:0] req[0:23];reg [7:0] out[0:32767];integer n=0,waiter=0;
 always @(posedge clk) begin
  if(send&&!tbusy) begin out[n]=tx;n=n+1;tbusy<=1;waiter<=3;end
  else if(waiter>0) waiter<=waiter-1;else tbusy<=0;
 end
 function [15:0] crc(input [15:0] c,input [7:0] b);
 reg [15:0] v;integer k;begin v=c^{b,8'd0};for(k=0;k<8;k=k+1)v=v[15]?(v<<1)^16'h1021:v<<1;crc=v;end endfunction
 task byte_in(input [7:0] b);begin @(negedge clk);rx=b;rv=1;@(negedge clk);rv=0;end endtask
 task request(input [7:0] op,input [31:0] epoch,id,a,b,input corrupt);
 integer i;reg [15:0] c;begin
 req[0]=165;req[1]=90;req[2]=version;req[3]=op;req[4]=length;req[5]=length>>8;
 for(i=0;i<4;i=i+1)begin req[6+i]=epoch>>(8*i);req[10+i]=id>>(8*i);req[14+i]=a>>(8*i);req[18+i]=b>>(8*i);end
 c=16'hffff;for(i=0;i<22;i=i+1)c=crc(c,req[i]);req[22]=c;req[23]=(c>>8)^corrupt;
 for(i=0;i<24;i=i+1)byte_in(req[i]);
 end endtask
 task reply(input integer offset,input [31:0] epoch,id,input [7:0] op,status,input [31:0] value);
 integer i;reg [15:0] c;reg [31:0] got;begin
 wait(n>=offset+32);@(negedge clk);
 c=16'hffff;for(i=0;i<30;i=i+1)c=crc(c,out[offset+i]);
 if({out[offset+31],out[offset+30]}!==c)$fatal(1,"CRC at %0d",offset);
 if(out[offset+2]!=2||out[offset+3]!=op||out[offset+14]!=status)$fatal(1,"header");
 got={out[offset+9],out[offset+8],out[offset+7],out[offset+6]};if(got!=epoch)$fatal(1,"epoch %d",got);
 got={out[offset+13],out[offset+12],out[offset+11],out[offset+10]};if(got!=id)$fatal(1,"id %d != %d offset %d",got,id,offset);
 got={out[offset+27],out[offset+26],out[offset+25],out[offset+24]};if(got!==value)$fatal(1,"value %h != %h",got,value);
 end endtask
 integer i,base;reg [31:0] expected;
 initial begin
 repeat(4)@(negedge clk);reset=0;
 request(0,1,0,0,0,0);reply(0,1,0,0,0,32'h324c5053);
 request("D",1,1,0,0,0);reply(32,1,1,"D",1,0);
 expected=0;
 for(i=0;i<256;i=i+1)begin
 request("W",1,i+2,i,{16'd3,i[15:0]},0);reply(64+i*32,1,i+2,"W",0,{16'd3,i[15:0]});expected=expected+i*3;
 end
 base=n;
 // 16 requests in flight; transmitter is deliberately slower than receiver.
 for(i=0;i<16;i=i+1) request("D",1,258+i,0,0,0);
 for(i=0;i<16;i=i+1) reply(base+i*32,1,258+i,"D",0,expected);
 base=n;request("R",1,274,0,0,0);reply(base,1,274,"R",1,0);
 base=n;version=3;request("D",1,275,0,0,0);version=2;
 length=25;request("D",1,275,0,0,0);length=24;
 repeat(200)@(negedge clk);if(n!=base)$fatal(1,"bad version/length executed");
 base=n;request("D",1,275,0,0,1);repeat(200)@(negedge clk);if(n!=base)$fatal(1,"corrupt executed");
 request("D",2,275,0,0,0);repeat(200)@(negedge clk);if(n!=base)$fatal(1,"stale epoch executed");
 byte_in(165);byte_in(90);byte_in(2);repeat(110)@(negedge clk);
 request("D",1,275,0,0,0);reply(base,1,275,"D",0,expected);
 request("D",1,275,0,0,0);repeat(10)@(negedge clk);if(!fault)$fatal(1,"duplicate not faulted");
 base=n;request(0,3,0,0,0,0);reply(base,3,0,0,0,32'h324c5053);
 request("D",3,1,0,0,0);reply(base+32,3,1,"D",1,0);
 // Consume all 16 tokens while TX is held; the 17th request faults the session.
 force tbusy=1;
 for(i=0;i<17;i=i+1)request("R",3,i+2,0,0,0);
 if(!fault)$fatal(1,"credit overflow did not fault");
 request(0,4,0,0,0,0);release tbusy;repeat(600)@(negedge clk);
 reply(n-32,4,0,0,0,32'h324c5053);
 // Reset in the middle of a serialized completion, then find the intact ACK.
 base=n;request("R",4,1,0,0,0);wait(n>base+3);
 request(0,5,0,0,0,0);repeat(600)@(negedge clk);
 reply(n-32,5,0,0,0,32'h324c5053);
 base=n;request("D",5,1,0,0,0);reply(base,5,1,"D",1,0);
 $display("PASS framing upload dot window CRC stale duplicate timeout reset raster-rejection");$finish;
 end
 initial begin #5000000;$fatal(1,"timeout n=%d",n);end
endmodule
