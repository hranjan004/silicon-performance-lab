// Experimental internal device interface; not connected to the legacy IB11 UART.
// cmd_data={request_id[31:0], reserved[23:0]=0, opcode[7:0]}.
// completion={request_id,status,active_cycles,work_units,result}, all 32-bit fields.
module queued_accelerator #(parameter ADDR_BITS=4, parameter WATCHDOG_CYCLES=5000)(
 input clk,reset,
 input cmd_valid,input [63:0] cmd_data,output cmd_ready,
 input completion_pop,output [159:0] completion_data,output completion_valid,
 output completion_empty,output [ADDR_BITS:0] command_count,completion_count,
 output command_stalled,completion_underflow,
 input [8:0] video_addr,output [7:0] video_data,output frame_valid,
 output busy);
 localparam IDLE=0,FETCH=1,ROM_WAIT=2,CHECK=3,START=4,RUN=5,ABORT=6,COMMIT=7;
 reg [2:0] state;
 wire cmd_full,cmd_empty,cmd_read_valid,comp_full;
 wire [63:0] descriptor;
 reg [63:0] active;
 reg [159:0] completion;
 reg [31:0] watchdog;
 wire take_cmd=(state==IDLE)&&!cmd_empty&&!comp_full&&!reset;
 wire unused_cmd_underflow,unused_cmd_overflow,unused_comp_overflow;
 assign cmd_ready=!cmd_full&&!reset;
 assign command_stalled=cmd_valid&&!cmd_ready&&!reset;
 // valid/ready input: holding valid during backpressure is legal, not overflow.
 ram_fifo #(.WIDTH(64),.ADDR_BITS(ADDR_BITS)) commands(
  clk,reset,cmd_valid&&cmd_ready,cmd_data,take_cmd,descriptor,cmd_read_valid,
  cmd_full,cmd_empty,command_count,unused_cmd_overflow,unused_cmd_underflow);
 ram_fifo #(.WIDTH(160),.ADDR_BITS(ADDR_BITS)) completions(
  clk,reset,state==COMMIT,completion,completion_pop,completion_data,completion_valid,
  comp_full,completion_empty,completion_count,unused_comp_overflow,completion_underflow);
 wire [31:0] policy;
 kernel_rom policies(clk,active[7:0],policy);
 wire done,core_busy;wire [31:0] cycles,units,result;
 wire [7:0] unused_frame_data;
 core engine(clk,reset||(state==ABORT),state==START,active[7:0],core_busy,done,
  cycles,units,result,9'd0,unused_frame_data,video_addr,video_data,frame_valid);
 assign busy=(state!=IDLE);
 always @(posedge clk) begin
  if(reset) begin state<=IDLE;active<=0;completion<=0;watchdog<=0;end
  else case(state)
   IDLE:if(take_cmd) state<=FETCH;
   FETCH:if(cmd_read_valid) begin active<=descriptor;state<=ROM_WAIT;end
   ROM_WAIT:state<=CHECK;
   CHECK:begin
    if(policy==0 || active[31:8]!=0) begin
     completion<={active[63:32],32'd1,96'd0};state<=COMMIT;
    end else state<=START;
   end
   START:begin watchdog<=0;state<=RUN;end
   RUN:begin
    if(done) begin
     completion<={active[63:32],
       ((cycles!={16'd0,policy[31:16]})||(units!={16'd0,policy[15:0]}))?32'd3:32'd0,
       cycles,units,result};state<=COMMIT;
    end else if(watchdog==WATCHDOG_CYCLES-1) begin
     completion<={active[63:32],32'd2,96'd0};state<=ABORT;
    end else watchdog<=watchdog+1'b1;
   end
   ABORT:state<=COMMIT; // reset the engine before allowing subsequent work
   COMMIT:state<=IDLE; // completion capacity reserved by admission in IDLE
   default:state<=IDLE;
  endcase
 end
 // synthesis translate_off
 always @(posedge clk) if(!reset) begin
  if(state==COMMIT && comp_full) $fatal(1,"reserved completion slot lost");
  if(unused_cmd_underflow || unused_cmd_overflow || unused_comp_overflow) $fatal(1,"internal queue protocol violation");
 end
 initial if(ADDR_BITS<1 || WATCHDOG_CYCLES<2) $fatal(1,"invalid queue parameters");
 // synthesis translate_on
endmodule
