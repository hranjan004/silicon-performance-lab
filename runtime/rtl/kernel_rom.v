// Configuration-time ROM: {expected active cycles[15:0], work units[15:0]}.
// Zero means unsupported. Small/sparse ROM may map to LUTs rather than EBR.
module kernel_rom(input clk, input [7:0] opcode, output reg [31:0] policy);
 reg [31:0] table_data [0:255];
 integer i;
 initial begin
  for(i=0;i<256;i=i+1) table_data[i]=0;
  table_data[8'h43]=32'h10004000; // C: 4096 cycles, 16384 updates
  table_data[8'h4d]=32'h08012000; // M: 2049 cycles, 8192 bytes
  table_data[8'h52]=32'h10001000; // R: 4096 cycles, 4096 pixel tests
 end
 always @(posedge clk) policy<=table_data[opcode];
endmodule
