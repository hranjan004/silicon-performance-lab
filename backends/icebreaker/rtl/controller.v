module controller #(parameter HZ=25125000)(input clk,input reset,
 input [7:0] rx_data,input rx_valid,output reg [7:0] tx_data,output reg tx_start,input tx_busy,
 output busy,input [8:0] video_addr,output [7:0] video_data,output frame_valid);
 reg [2:0] state;reg start;reg [7:0] command,status;
 wire done;wire [31:0] cycles,units,result;
 reg [9:0] offset,total;reg [15:0] sum;
 wire [8:0] frame_addr=offset-24;wire [7:0] frame_data;
 core engine(clk,reset,start,command,busy,done,cycles,units,result,frame_addr,frame_data,video_addr,video_data,frame_valid);
 reg [7:0] value;
 always @* begin
  value=0;
  case(offset)
  0:value="I";1:value="B";2:value="1";3:value="1";
  4:value=command;5:value=status;6:value=1;7:value=0;
  8,9,10,11:value=HZ >> ((offset-8)*8);
  12,13,14,15:value=status==0 ? cycles >> ((offset-12)*8):0;
  16,17,18,19:value=status==0 ? units >> ((offset-16)*8):0;
  20,21,22,23:value=status==0 ? result >> ((offset-20)*8):0;
  default:value=frame_data;
  endcase
  if(offset==total) value=sum[7:0];
  if(offset==total+1) value=sum[15:8];
 end
 always @(posedge clk) begin
  start<=0;tx_start<=0;
  if(reset) begin state<=0;command<=0;status<=0;offset<=0;total<=24;sum<=0;end
  else case(state)
  0:if(rx_valid) begin
    command<=rx_data;status<=0;offset<=0;sum<=0;total<=rx_data=="R"?536:24;
    if(rx_data=="C"||rx_data=="M"||rx_data=="R") begin start<=1;state<=1;end
    else begin status<=1;state<=2;end
   end
  1:if(done) state<=2;
  2:begin tx_data<=value;tx_start<=1;if(offset<total) sum<=sum+value;state<=3;end
  3:if(tx_busy) state<=4;
  4:if(!tx_busy) begin if(offset==total+1) state<=0;else begin offset<=offset+1;state<=5;end end
  5:state<=2; // synchronous framebuffer read prefetch
  endcase
 end
endmodule
