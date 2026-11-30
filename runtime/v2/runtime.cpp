#include "runtime.hpp"
#include <algorithm>
#include <array>
#include <cerrno>
#include <fcntl.h>
#include <limits>
#include <poll.h>
#include <random>
#include <stdexcept>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>
#ifdef __APPLE__
#include <IOKit/serial/ioss.h>
#endif
namespace spl::v2 {
namespace {
using Clock=std::chrono::steady_clock;
uint16_t crc(const uint8_t* p,size_t n) {
 uint16_t c=0xffff;while(n--) {c^=uint16_t(*p++)<<8;for(int j=0;j<8;++j)c=c&0x8000?uint16_t((c<<1)^0x1021):uint16_t(c<<1);}return c;
}
void put(uint8_t* p,uint32_t v,size_t n) {for(size_t i=0;i<n;++i)p[i]=uint8_t(v>>(8*i));}
uint32_t get(const uint8_t* p,size_t n) {uint32_t v=0;for(size_t i=0;i<n;++i)v|=uint32_t(p[i])<<(8*i);return v;}
std::array<uint8_t,24> encode(Command c,uint32_t epoch,uint32_t id) {
 std::array<uint8_t,24> p{};p[0]=165;p[1]=90;p[2]=2;p[3]=c.opcode;p[4]=24;
 put(&p[6],epoch,4);put(&p[10],id,4);put(&p[14],c.arg0,4);put(&p[18],c.arg1,4);put(&p[22],crc(p.data(),22),2);return p;
}
double ms(Clock::duration d) {return std::chrono::duration<double,std::milli>(d).count();}
}
struct Runtime::Port {
 int fd=-1;termios old{};bool configured=false,exclusive=false;uint32_t epoch=0,clock_hz=0;
 std::deque<uint8_t> received;
 ~Port(){close_port();}
 void close_port() noexcept {if(fd>=0){if(configured)tcsetattr(fd,TCSANOW,&old);if(exclusive)ioctl(fd,TIOCNXCL);close(fd);fd=-1;}}
 Port(const std::string& path,unsigned baud) {
  try {
   fd=open(path.c_str(),O_RDWR|O_NOCTTY|O_NONBLOCK);if(fd<0)throw std::runtime_error("cannot open UART");
   if(ioctl(fd,TIOCEXCL)<0)throw std::runtime_error("cannot claim UART");
   exclusive=true;
   if(tcgetattr(fd,&old)<0)throw std::runtime_error("not a terminal");
   auto t=old;cfmakeraw(&t);t.c_cflag=CS8|CREAD|CLOCAL;t.c_cc[VMIN]=0;t.c_cc[VTIME]=0;
   speed_t speed=B115200;
#ifndef __APPLE__
   if(baud==1000000)speed=B1000000;
#endif
   if(baud!=115200 && baud!=1000000)throw std::invalid_argument("baud must be 115200 or 1000000");
   cfsetispeed(&t,speed);cfsetospeed(&t,speed);
   if(tcsetattr(fd,TCSANOW,&t)<0)throw std::runtime_error("cannot configure UART");
   configured=true;
#ifdef __APPLE__
   if(baud==1000000){speed_t custom=baud;if(ioctl(fd,IOSSIOSPEED,&custom)<0)throw std::runtime_error("UART does not support custom baud (use 115200 with matching image)");}
#endif
  }catch(...){close_port();throw;}
 }
 void ready(short events,Clock::time_point deadline) {
  for(;;){auto left=std::chrono::duration_cast<std::chrono::milliseconds>(deadline-Clock::now()).count();
   if(left<=0)throw std::runtime_error("SPL2 timeout; recover with a new epoch");
   pollfd p{fd,events,0};int rc=poll(&p,1,int(left>100?100:left));
   if(rc<0){if(errno==EINTR)continue;throw std::runtime_error("UART poll failed");}
   if(p.revents&(POLLERR|POLLHUP|POLLNVAL))throw std::runtime_error("UART disconnected");
   if(p.revents&events)return;
  }
 }
 void write_all(const uint8_t* p,size_t size,Clock::time_point deadline) {
  while(size){ready(POLLOUT,deadline);auto n=write(fd,p,size);if(n>0){p+=n;size-=size_t(n);}else if(n<0&&errno!=EINTR&&errno!=EAGAIN)throw std::runtime_error("UART write failed");}
 }
 std::array<uint8_t,32> read_frame(Clock::time_point deadline,bool synchronizing=false) {
  for(;;){
   if(Clock::now()>=deadline)throw std::runtime_error("SPL2 response deadline");
   while(received.size()>=32){
    std::array<uint8_t,32> p{};std::copy_n(received.begin(),32,p.begin());
    if(p[0]!=165||p[1]!=90||p[2]!=2||get(&p[4],2)!=32||crc(p.data(),30)!=get(&p[30],2)) {
     if(!synchronizing)throw std::runtime_error("SPL2 framing or CRC error");
     received.pop_front();continue;
    }
    for(int i=0;i<32;++i)received.pop_front();
    if(get(&p[6],4)!=epoch){if(synchronizing)continue;throw std::runtime_error("SPL2 wrong epoch");}
    return p;
   }
   ready(POLLIN,deadline);uint8_t data[512];auto n=read(fd,data,sizeof(data));
   if(n>0)received.insert(received.end(),data,data+n);
   else if(n<0&&errno!=EINTR&&errno!=EAGAIN)throw std::runtime_error("UART read failed");
  }
 }
 void reset(std::chrono::milliseconds timeout) {
  // Let a partial device frame expire (10ms), then send a distinct random epoch.
  // Quiet wait also drains cancelled host writes; no reset is inferred from flush.
  if(tcflush(fd,TCOFLUSH)<0)throw std::runtime_error("UART flush failed");
  std::this_thread::sleep_for(std::chrono::milliseconds(20));
  uint32_t old_epoch=epoch;std::random_device random;
  do{epoch=random();}while(epoch==0||epoch==old_epoch);
  auto deadline=Clock::now()+timeout;auto p=encode({0,0,0},epoch,0);write_all(p.data(),p.size(),deadline);
  auto r=read_frame(deadline,true);
  if(r[3]!=0||get(&r[10],4)!=0||get(&r[14],2)!=0||(get(&r[16],4)!=24000000&&get(&r[16],4)!=30000000&&get(&r[16],4)!=36000000)||get(&r[20],4)!=256||get(&r[24],4)!=0x324c5053||get(&r[28],2)!=16)throw std::runtime_error("incompatible SPL2 handshake");
  if(clock_hz && clock_hz!=get(&r[16],4))throw std::runtime_error("device clock changed; recreate runtime");
  if(!clock_hz)clock_hz=get(&r[16],4);
 }
};
Runtime::Runtime(const std::string& path,unsigned baud,size_t capacity,std::chrono::milliseconds timeout):capacity_(capacity),timeout_(timeout) {
 if(capacity==0||capacity>16||timeout.count()<=0)throw std::invalid_argument("capacity 1..16 and positive timeout required");
 port_=std::make_unique<Port>(path,baud);port_->reset(timeout_);worker_=std::thread(&Runtime::work,this);
}
Runtime::~Runtime(){ {std::lock_guard<std::mutex> l(mutex_);stopping_=true;}changed_.notify_all();if(worker_.joinable())worker_.join();}
std::optional<Ticket> Runtime::try_submit(Command command) {
 if(command.opcode!='W'&&command.opcode!='D'&&command.opcode!='X')throw std::invalid_argument("unsupported opcode (raster requires IB11)");
 if(command.opcode=='W'?command.arg0>255:(command.arg0!=0||command.arg1!=0))throw std::invalid_argument("invalid arguments");
 std::lock_guard<std::mutex> l(mutex_);
 if(stopping_||faulted_)throw std::runtime_error("runtime unavailable; recover first");
 if(outstanding_==capacity_)return std::nullopt;
 if(next_id_==std::numeric_limits<uint32_t>::max())throw std::runtime_error("ID space exhausted; recreate runtime");
 Job j{next_id_++,command,Clock::now(),{}};Ticket t{j.id,j.promise.get_future()};jobs_.push_back(std::move(j));++outstanding_;changed_.notify_all();return t;
}
uint32_t Runtime::clock_hz() const {return port_->clock_hz;}
void Runtime::wait_idle(){std::unique_lock<std::mutex> l(mutex_);changed_.wait(l,[&]{return outstanding_==0;});}
void Runtime::recover(){std::lock_guard<std::mutex> l(mutex_);if(!faulted_||outstanding_)throw std::logic_error("recovery requires idle faulted runtime");port_->reset(timeout_);next_id_=1;faulted_=false;}
void Runtime::work() {
 for(;;){std::deque<Job> batch;
  {std::unique_lock<std::mutex> l(mutex_);changed_.wait(l,[&]{return stopping_||!jobs_.empty();});if(jobs_.empty()&&stopping_)return;batch.swap(jobs_);}
  auto begin=Clock::now();auto deadline=begin+timeout_;size_t completed=0;
  try {
   std::vector<uint8_t> wire;wire.reserve(batch.size()*24);
   for(auto& j:batch){auto p=encode(j.command,port_->epoch,j.id);wire.insert(wire.end(),p.begin(),p.end());}
   port_->write_all(wire.data(),wire.size(),deadline);
   for(auto& j:batch){auto r=port_->read_frame(deadline);auto end=Clock::now();
    if(get(&r[10],4)!=j.id||r[3]!=j.command.opcode||get(&r[28],2)!=1)throw std::runtime_error("SPL2 ID/opcode/credit violation");
    uint16_t status=uint16_t(get(&r[14],2));uint32_t cycles=get(&r[16],4),units=get(&r[20],4),result=get(&r[24],4);
    if(status!=0)throw std::runtime_error("device rejected command or watchdog expired, status="+std::to_string(status));
    if(j.command.opcode=='W'?(cycles!=1||units!=1||result!=j.command.arg1):(units!=256||(cycles!=35&&cycles!=67&&cycles!=131&&cycles!=259)))throw std::runtime_error("invalid completion fields");
    j.promise.set_value({j.id,cycles,units,result,status,ms(begin-j.submitted),ms(end-begin),ms(end-j.submitted)});++completed;
   }
   {std::lock_guard<std::mutex> l(mutex_);outstanding_-=batch.size();}
  }catch(...){auto error=std::current_exception();std::lock_guard<std::mutex> l(mutex_);faulted_=true;
   for(size_t i=completed;i<batch.size();++i)batch[i].promise.set_exception(error);
   for(auto& j:jobs_)j.promise.set_exception(std::make_exception_ptr(std::runtime_error("cancelled after session fault; no retry")));
   jobs_.clear();outstanding_=0;
  }
  changed_.notify_all();
 }
}
uint32_t dot_reference(const std::vector<int16_t>& a,const std::vector<int16_t>& b) {
 if(a.size()!=256||b.size()!=256)throw std::invalid_argument("dot needs 256 elements");
 uint32_t sum=0;for(size_t i=0;i<256;++i)sum+=uint32_t(int32_t(a[i])*int32_t(b[i]));return sum;
}
}
