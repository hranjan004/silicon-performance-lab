// Destructive to the current SPL2 session only; requires the SPL2 board image.
#include "../runtime.hpp"
#include <iostream>
#include <stdexcept>
int main(int argc,char**argv) {
 try {
  if(argc!=2)throw std::invalid_argument("usage: hardware-smoke VERIFIED_UART");
  spl::v2::Runtime device(argv[1],1000000,16);
  unsigned recoveries=0;
  for(int trial=0;trial<3;++trial) {
   // No upload after hello/reset: device must reject D and runtime must fault.
   auto bad=device.try_submit({'D'});bool failed=false;
   try{bad->completion.get();}catch(const std::runtime_error&){failed=true;}
   if(!failed)throw std::runtime_error("uninitialized vector was accepted");
   device.wait_idle();device.recover();++recoveries;
   if(trial!=2)continue;
   std::vector<int16_t>a(256),b(256);
   for(unsigned base=0;base<256;base+=16) {
    std::vector<spl::v2::Ticket> tickets;
    for(unsigned i=base;i<base+16;++i) {
     a[i]=int16_t(i-128);b[i]=int16_t(32767-i);
     auto t=device.try_submit({'W',i,uint32_t(uint16_t(a[i]))|(uint32_t(uint16_t(b[i]))<<16)});
     if(!t)throw std::runtime_error("unexpected backpressure");tickets.push_back(std::move(*t));
    }
    for(auto& t:tickets)t.completion.get();device.wait_idle();
   }
   auto t=device.try_submit({'D'});auto c=t->completion.get();
   if(c.result!=spl::v2::dot_reference(a,b))throw std::runtime_error("reference mismatch after recovery");
  }
  std::cout<<"{\"provenance\":\"physical_icebreaker\",\"rejected_uninitialized_commands\":3,\"successful_epoch_recoveries\":"<<recoveries<<",\"independent_result_validated\":true,\"clock_hz\":"<<device.clock_hz()<<"}\n";
 }catch(const std::exception& e){std::cerr<<e.what()<<'\n';return 1;}
}
