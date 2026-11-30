// Reuses v1 synchronous RAM FIFO rules. Ordered writes are ownership fences.
// descriptor: id32, opcode8, arg0[23:0], arg1[31:0].
// completion: id32, cycles32, result32, units16, status8, opcode8.
module vector_queue #(parameter LANES=8, parameter WATCHDOG=1024)(
 input clk,reset,input valid,input [95:0] descriptor,output ready,
 input pop,output [127:0] completion,output completion_valid,empty,
 output busy);
 wire full,cmd_empty,cmd_v,comp_full;
 wire [95:0] cmd;
 wire [4:0] nc,np;
 wire o1,u1,o2,u2;
 reg [2:0] state;
 reg [95:0] active;
 reg [127:0] reply;
 reg [8:0] loaded;
 reg [15:0] watchdog;
 localparam IDLE=0,FETCH=1,CHECK=2,START=3,RUN=4,COMMIT=5,ABORT=6;
 wire take=(state==IDLE)&&!cmd_empty&&!comp_full;
 assign ready=!full&&!reset;
 assign busy=(state!=IDLE)||!cmd_empty||!empty;
 ram_fifo #(.WIDTH(96),.ADDR_BITS(4)) commands(clk,reset,valid&&ready,descriptor,take,cmd,cmd_v,full,cmd_empty,nc,o1,u1);
 ram_fifo #(.WIDTH(128),.ADDR_BITS(4)) replies(clk,reset,state==COMMIT,reply,pop,completion,completion_valid,comp_full,empty,np,o2,u2);
 wire done,engine_busy;
 wire [31:0] cycles,result;
 wire valid_write=(active[63:56]=="W")&&(active[55:40]==0)&&
    ((active[39:32]==0)||(loaded=={1'b0,active[39:32]}));
 vector_engine #(.LANES(LANES)) engine(clk,reset||(state==ABORT),state==START,active[63:56],
  state==CHECK&&valid_write,active[39:32],active[31:0],engine_busy,done,result,cycles);
 always @(posedge clk) begin
  if(reset) begin state<=IDLE;loaded<=0;active<=0;reply<=0;watchdog<=0;end
  else case(state)
   IDLE:if(take) state<=FETCH;
   FETCH:if(cmd_v) begin active<=cmd;state<=CHECK;end
   CHECK:begin
    reply<={active[95:64],32'd0,32'd0,16'd0,8'd1,active[63:56]};
    if(active[63:56]=="W") begin
     if(valid_write) begin loaded<={1'b0,active[39:32]}+1'b1;reply<={active[95:64],32'd1,active[31:0],16'd1,8'd0,8'h57};end
     state<=COMMIT;
    end else if((active[63:56]=="D" || active[63:56]=="X") && active[55:0]==0 && loaded==256) state<=START;
    else state<=COMMIT;
   end
   START:begin state<=RUN;watchdog<=0;end
   RUN:if(done) begin reply<={active[95:64],cycles,result,16'd256,8'd0,active[63:56]};state<=COMMIT;end
    else if(watchdog==WATCHDOG-1) begin reply<={active[95:64],32'd0,32'd0,16'd0,8'd2,active[63:56]};state<=ABORT;loaded<=0;end
    else watchdog<=watchdog+1'b1;
   ABORT:state<=COMMIT;
   COMMIT:state<=IDLE;
   default:state<=IDLE;
  endcase
 end
endmodule
