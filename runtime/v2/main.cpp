#include "runtime.hpp"
#include <algorithm>
#include <iostream>
#include <random>
#include <stdexcept>
int main(int argc,char** argv) {
 try {
  if(argc<2)throw std::invalid_argument("usage: spl-v2 PORT [COUNT=1000] [DEPTH=16] [BAUD=1000000]");
  size_t count=argc>2?std::stoul(argv[2]):1000,depth=argc>3?std::stoul(argv[3]):16;
  if(count==0||count>1000000)throw std::invalid_argument("count 1..1000000");
  unsigned baud=argc>4?unsigned(std::stoul(argv[4])):1000000;
  spl::v2::Runtime device(argv[1],baud,depth);
  std::mt19937 random(12345);std::vector<int16_t>a(256),b(256);uint32_t xsum=0;
  for(size_t i=0;i<256;++i){a[i]=int16_t(random());b[i]=int16_t(random());xsum+=uint16_t(a[i])^uint16_t(b[i]);}
  uint32_t expected=spl::v2::dot_reference(a,b);
  using Clock=std::chrono::steady_clock;auto start=Clock::now();
  for(size_t base=0;base<256;base+=depth){std::vector<spl::v2::Ticket> pending;
   for(size_t i=base;i<std::min(base+depth,size_t(256));++i){auto t=device.try_submit({'W',uint32_t(i),uint32_t(uint16_t(a[i]))|(uint32_t(uint16_t(b[i]))<<16)});if(!t)throw std::runtime_error("unexpected backpressure");pending.push_back(std::move(*t));}
   for(auto& t:pending)t.completion.get();device.wait_idle();
  }
  auto uploaded=Clock::now();double service=0,queue=0,total=0;uint32_t cycles=0;
  for(size_t base=0;base<count;base+=depth){std::vector<spl::v2::Ticket> pending;
   for(size_t i=base;i<std::min(base+depth,count);++i){auto t=device.try_submit({uint8_t(i%2?'X':'D'),0,0});if(!t)throw std::runtime_error("unexpected backpressure");pending.push_back(std::move(*t));}
   for(size_t i=0;i<pending.size();++i){auto c=pending[i].completion.get();if(c.result!=((base+i)%2?xsum:expected))throw std::runtime_error("independent reference mismatch");service+=c.service_ms;queue+=c.queue_ms;total+=c.total_ms;cycles=c.cycles;}device.wait_idle();
  }
  auto end=Clock::now();auto ms=[](auto d){return std::chrono::duration<double,std::milli>(d).count();};
  std::cout<<"{\"backend\":\"serial_transport_requires_provenance\",\"jobs\":"<<count<<",\"depth\":"<<depth<<",\"baud\":"<<baud<<",\"upload_ms\":"<<ms(uploaded-start)<<",\"resident_jobs_per_s\":"<<count*1000/ms(end-uploaded)<<",\"application_ms\":"<<ms(end-start)<<",\"mean_queue_ms\":"<<queue/count<<",\"mean_service_ms\":"<<service/count<<",\"mean_total_ms\":"<<total/count<<",\"device_cycles\":"<<cycles<<",\"device_clock_hz\":"<<device.clock_hz()<<",\"validated\":true}\n";
 }catch(const std::exception& e){std::cerr<<e.what()<<'\n';return 1;}
}
