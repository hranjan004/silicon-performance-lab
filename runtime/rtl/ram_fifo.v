// Single-clock, synchronous-read FIFO. See MEMORY-RULES.md for boundary semantics.
module ram_fifo #(parameter WIDTH=64, parameter ADDR_BITS=4)(
 input clk, reset,
 input push, input [WIDTH-1:0] wdata,
 input pop, output reg [WIDTH-1:0] rdata, output reg rvalid,
 output full, empty, output reg [ADDR_BITS:0] count,
 output reg overflow, underflow);
 localparam DEPTH=1<<ADDR_BITS;
 (* ram_style = "block" *) reg [WIDTH-1:0] mem [0:DEPTH-1];
 reg [ADDR_BITS-1:0] wr_ptr, rd_ptr;
 assign full=(count==DEPTH);
 assign empty=(count==0);
 wire write_ok=push && !full && !reset;
 wire read_ok=pop && !empty && !reset;
 // No full+pop replacement or empty bypass: accepted read/write addresses differ.
 // RAM and rdata are deliberately not reset. Consumers must qualify rdata with rvalid.
 always @(posedge clk) begin
  if(write_ok) mem[wr_ptr]<=wdata;
  if(read_ok) rdata<=mem[rd_ptr];
 end
 always @(posedge clk) begin
  if(reset) begin
   wr_ptr<=0;rd_ptr<=0;count<=0;rvalid<=0;overflow<=0;underflow<=0;
  end else begin
   rvalid<=read_ok;
   overflow<=push && full;underflow<=pop && empty;
   if(write_ok) wr_ptr<=wr_ptr+1'b1;
   if(read_ok) rd_ptr<=rd_ptr+1'b1;
   case({write_ok,read_ok})
    2'b10:count<=count+1'b1;
    2'b01:count<=count-1'b1;
    default:count<=count;
   endcase
  end
 end
endmodule
