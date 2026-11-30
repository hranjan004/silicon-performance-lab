// SPL2 fixed framing, CRC16-CCITT-FALSE; little endian fields. See PROTOCOL.md.
module framed_link #(parameter LANES=8,parameter RX_TIMEOUT=240000,parameter CLOCK_HZ=24000000)(
 input clk,reset,input [7:0] rx_data,input rx_valid,
 output reg [7:0] tx_data,output reg tx_start,input tx_busy,
 output reg fault,output busy);
 function [15:0] crc_byte;
 input [15:0] crc;input [7:0] b;reg [15:0] v;integer i;
 begin v=crc^{b,8'd0};for(i=0;i<8;i=i+1) v=v[15]?(v<<1)^16'h1021:v<<1;crc_byte=v;end
 endfunction
 reg [191:0] packet;
 reg [5:0] rx_pos;
 reg [15:0] rx_crc;
 reg [31:0] age,epoch,last_id;
 reg session,queue_reset,cmd_valid;
 reg [95:0] descriptor;
 wire ready,empty,cv;
 wire [127:0] completion;
 reg pop,fetching;
 reg [255:0] outgoing;
 reg [5:0] tx_pos;
 reg sending,ack,returns_credit;
 reg [4:0] credits;
 reg [31:0] ack_id;
 reg [15:0] tx_crc;
 vector_queue #(.LANES(LANES)) queue(clk,reset||queue_reset,cmd_valid,descriptor,ready,pop,completion,cv,empty,busy);
 wire [31:0] req_epoch=packet[79:48],req_id=packet[111:80];
 wire [7:0] op=packet[31:24];
 // The last CRC byte is arriving now; all preceding fields already registered.
 // Fields settle before the final CRC byte. Predecode them to shorten admission.
 reg header_ok,reset_request,identity_ok;
 always @(posedge clk) begin
  header_ok<=packet[23:16]==2 && packet[47:32]==24;
  reset_request<=op==0 && req_epoch!=0 && req_epoch!=epoch && packet[175:112]==0;
  identity_ok<=req_id>last_id && req_id!=0 && packet[143:136]==0;
 end
 wire checked=rx_pos==23 && {rx_data,packet[183:176]}==rx_crc && header_ok;
 always @(posedge clk) begin
  tx_start<=0;cmd_valid<=0;queue_reset<=0;pop<=0;
  if(reset) begin
   packet<=0;rx_pos<=0;rx_crc<=16'hffff;age<=0;epoch<=0;last_id<=0;session<=0;
   credits<=16;returns_credit<=0;fault<=0;sending<=0;fetching<=0;ack<=0;ack_id<=0;tx_pos<=0;tx_crc<=16'hffff;tx_data<=0;outgoing<=0;descriptor<=0;
  end else begin
   if(rx_pos!=0) begin
    age<=age+1;
    if(age==RX_TIMEOUT-1) begin rx_pos<=0;age<=0;end
   end
   if(rx_valid) begin
    age<=0;
    if(rx_pos==0) begin
     if(rx_data==8'ha5) begin packet[7:0]<=rx_data;rx_pos<=1;rx_crc<=crc_byte(16'hffff,rx_data);end
    end else if(rx_pos==1 && rx_data!=8'h5a) begin
     rx_pos<=rx_data==8'ha5 ? 1 : 0;rx_crc<=crc_byte(16'hffff,rx_data);
    end else begin
     packet[rx_pos*8+:8]<=rx_data;rx_pos<=rx_pos+1'b1;
     if(rx_pos<22) rx_crc<=crc_byte(rx_crc,rx_data);
     if(rx_pos==23) begin
      rx_pos<=0;
      if(checked) begin
       if(reset_request) begin
        epoch<=req_epoch;last_id<=0;session<=1;fault<=0;queue_reset<=1;ack<=1;ack_id<=req_id;
        sending<=0;fetching<=0;tx_start<=0;
       end else if(session && req_epoch==epoch && !fault && !ack) begin
        if(identity_ok && ready && credits!=0) begin
         last_id<=req_id;descriptor<={req_id,op,packet[135:112],packet[175:144]};cmd_valid<=1;
        end else fault<=1;
       end
      end
     end
    end
   end
   // A start pulse is consumed by UART at the following edge; do not send twice.
   if(!sending && !fetching && !queue_reset) begin
    if(ack && !tx_busy) begin
     outgoing<={16'd0,16'd16,32'h324c5053,32'd256,CLOCK_HZ,16'd0,ack_id,epoch,16'd32,8'd0,8'd2,16'h5aa5};
     sending<=1;returns_credit<=0;ack<=0;tx_pos<=0;tx_crc<=16'hffff;
    end else if(!empty && !ack) begin pop<=1;fetching<=1;end
   end
   if(cv && fetching) begin
    outgoing<={16'd0,16'd1,completion[63:32],16'd0,completion[31:16],completion[95:64],8'd0,completion[15:8],completion[127:96],epoch,16'd32,completion[7:0],8'd2,16'h5aa5};
    fetching<=0;sending<=1;returns_credit<=1;tx_pos<=0;tx_crc<=16'hffff;
   end
   if(sending && !tx_busy && !tx_start) begin
    tx_data<=tx_pos==30?tx_crc[7:0]:tx_pos==31?tx_crc[15:8]:outgoing[7:0];tx_start<=1;
    if(tx_pos<30) tx_crc<=crc_byte(tx_crc,outgoing[7:0]);
    outgoing<=outgoing>>8;tx_pos<=tx_pos+1'b1;
    if(tx_pos==31) sending<=0;
   end
   // Credits are tokens, never a stale free-space snapshot. One returned per reply.
   case({cmd_valid,
         sending && !tx_busy && !tx_start && tx_pos==31 && returns_credit})
    2'b10:credits<=credits-1'b1;
    2'b01:credits<=credits+1'b1;
    default:credits<=credits;
   endcase
   // Reset wins over any serializer/queue activity on the same edge.
   if(rx_valid && checked && reset_request) begin
    credits<=16;sending<=0;fetching<=0;tx_start<=0;pop<=0;cmd_valid<=0;
   end
  end
 end
endmodule
