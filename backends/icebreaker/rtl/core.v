// Fixed workloads: integer recurrence, BRAM transfer, monochrome triangle.
module core(input clk, input reset, input start, input [7:0] command,
 output reg busy, output reg done, output reg [31:0] cycles,
 output reg [31:0] units, output reg [31:0] result,
 input [8:0] frame_addr, output reg [7:0] frame_data,
 input [8:0] video_addr,output reg [7:0] video_data,output reg frame_valid);
 reg [7:0] mode; reg [12:0] index;
 reg [15:0] a,b,c,d;
 wire [15:0] na=a*16'd109+16'd89, nb=b*16'd109+16'd89;
 wire [15:0] nc=c*16'd109+16'd89, nd=d*16'd109+16'd89;
 reg [31:0] mem[0:1023]; reg [31:0] rd;
 reg [7:0] frame[0:511]; reg [7:0] pack;
 reg signed [15:0] e0,e1,e2,base0,base1,base2;
 wire inside_pixel=(e0<=0)&&(e1<=0)&&(e2<=0);
 always @(posedge clk) begin
  rd<=mem[index[9:0]];
  frame_data<=frame[frame_addr];
  video_data<=frame[video_addr];
  if (busy && mode=="M" && index<1024) mem[index[9:0]] <= {19'b0,index} ^ 32'hA5A55A5A;
  if (busy && mode=="R" && index[2:0]==7) frame[index[11:3]] <= {inside_pixel,pack[7:1]};
  if(reset) begin frame_valid<=0;busy<=0;done<=0;cycles<=0;units<=0;result<=0;index<=0;mode<=0; end
  else begin
   done<=0;
   if(start&&!busy) begin
    if(command=="R") frame_valid<=0;
    busy<=1;cycles<=0;result<=0;index<=0;mode<=command;
    a<=1;b<=2;c<=3;d<=4;pack<=0;
    e0<=320;e1<=-2752;e2<=256;base0<=320;base1<=-2752;base2<=256;
    units<= command=="C" ? 16384 : command=="M" ? 8192 : 4096;
   end else if(busy) begin
    cycles<=cycles+1;index<=index+1;
    case(mode)
    "C": begin
      a<=na;b<=nb;c<=nc;d<=nd;
      if(index==4095) begin result<={16'b0,na}^{16'b0,nb}^{16'b0,nc}^{16'b0,nd};busy<=0;done<=1;end
    end
    "M": begin
      // 1024 writes, one read pipeline fill, 1024 reads.
      if(index>=1025) result<=result+rd;
      if(index==2048) begin busy<=0;done<=1;end
    end
    "R": begin
      pack<={inside_pixel,pack[7:1]};result<=result+inside_pixel;
      if(index[5:0]==63) begin
       base0<=base0-48;base1<=base1+32;base2<=base2+16;
       e0<=base0-48;e1<=base1+32;e2<=base2+16;
      end else begin e0<=e0+8;e1<=e1+40;e2<=e2-48;end
      if(index==4095) begin busy<=0;done<=1;frame_valid<=1;end
    end
    default: begin busy<=0;done<=1;units<=0;end
    endcase
   end
  end
 end
endmodule
