#include "runtime.hpp"
#include <stdexcept>

namespace spl {
static void check_kernel(Kernel k) {
    if (k != Kernel::compute && k != Kernel::memory && k != Kernel::raster)
        throw std::invalid_argument("unsupported kernel");
}
Result reference(Kernel k) {
    check_kernel(k);
    Result r;
    if (k == Kernel::compute) {
        uint32_t a[4] = {1,2,3,4};
        for (int i=0;i<4096;++i) for (auto& v:a) v=(v*109+89)&65535;
        r={4096,16384,a[0]^a[1]^a[2]^a[3],{}};
    } else if (k == Kernel::memory) {
        r.cycles=2049; r.work_units=8192;
        for (uint32_t i=0;i<1024;++i) r.checksum += i ^ 0xA5A55A5Au;
    } else {
        r.cycles=4096; r.work_units=4096; r.framebuffer.resize(512);
        for (int y=0;y<64;++y) for (int x=0;x<64;++x)
            if ((x-8)*8-(y-8)*48<=0 && (x-56)*40+(y-16)*32<=0 &&
                (x-24)*(-48)+(y-56)*16<=0) {
                r.framebuffer[(y*64+x)/8] |= uint8_t(1u<<(x%8)); ++r.checksum;
            }
    }
    return r;
}
Result decode(const std::vector<uint8_t>& p, Kernel k) {
    check_kernel(k);
    const size_t size=k==Kernel::raster?538:26;
    if(p.size()!=size || p[0]!='I'||p[1]!='B'||p[2]!='1'||p[3]!='1' ||
       p[4]!=uint8_t(k)||p[5]!=0||p[6]!=1||p[7]!=0)
        throw std::runtime_error("invalid IB11 identity/header/length");
    uint16_t sum=0;
    for(size_t i=0;i<size-2;++i) sum=uint16_t(sum+p[i]);
    if(sum!=uint16_t(p[size-2]|uint16_t(p[size-1])<<8))
        throw std::runtime_error("packet checksum mismatch");
    auto u32=[&](size_t i) {return uint32_t(p[i])|uint32_t(p[i+1])<<8|
        uint32_t(p[i+2])<<16|uint32_t(p[i+3])<<24;};
    Result r{u32(12),u32(16),u32(20),{p.begin()+24,p.end()-2}};
    auto expected=reference(k);
    if(u32(8)!=25125000 || r.cycles!=expected.cycles || r.work_units!=expected.work_units ||
       r.checksum!=expected.checksum || r.framebuffer!=expected.framebuffer)
        throw std::runtime_error("kernel output/clock validation failed");
    return r;
}
class Simulator final : public Transport {
    Result execute(Kernel k, Clock::time_point deadline) override {
        auto r=reference(k);
        if(Clock::now()>=deadline) throw std::runtime_error("simulation timeout");
        return r;
    }
};
std::unique_ptr<Transport> simulator() {return std::make_unique<Simulator>();}

Runtime::Runtime(std::unique_ptr<Transport> t,size_t capacity,std::chrono::milliseconds timeout)
    :transport_(std::move(t)),ring_(capacity),timeout_(timeout) {
    if(!transport_ || !capacity || timeout.count()<=0) throw std::invalid_argument("invalid runtime configuration");
    worker_=std::thread(&Runtime::work,this);
}
Runtime::~Runtime() {
    {std::lock_guard<std::mutex> lock(mutex_); stopping_=true;}
    changed_.notify_all(); worker_.join();
}
std::optional<Ticket> Runtime::try_submit(Kernel k) {
    check_kernel(k);
    std::lock_guard<std::mutex> lock(mutex_);
    if(stopping_ || faulted_) throw std::runtime_error("runtime faulted or closing; recovery required");
    if(outstanding_==ring_.size()) return std::nullopt;
    Job j{next_id_++,k,Clock::now(),{}};
    Ticket ticket{j.id,j.promise.get_future()};
    ring_[tail_]=std::move(j);tail_=(tail_+1)%ring_.size();++queued_;++outstanding_;
    changed_.notify_all();return ticket;
}
void Runtime::wait_idle() {
    std::unique_lock<std::mutex> lock(mutex_);
    changed_.wait(lock,[&]{return outstanding_==0;});
}
void Runtime::recover(std::unique_ptr<Transport> replacement) {
    std::lock_guard<std::mutex> lock(mutex_);
    if(!replacement || outstanding_ || !faulted_ || stopping_)
        throw std::logic_error("recovery requires idle faulted runtime and fresh transport");
    transport_=std::move(replacement);faulted_=false;
}
void Runtime::work() {
    for(;;) {
        std::unique_lock<std::mutex> lock(mutex_);
        changed_.wait(lock,[&]{return stopping_ || queued_;});
        if(!queued_ && stopping_) return;
        Job job=std::move(*ring_[head_]);ring_[head_].reset();
        head_=(head_+1)%ring_.size();--queued_;
        lock.unlock();
        auto start=Clock::now();
        try {
            auto result=transport_->execute(job.kernel,start+timeout_);
            auto end=Clock::now();
            if(end>start+timeout_) throw std::runtime_error("service deadline exceeded");
            auto ms=[](auto d){return std::chrono::duration<double,std::milli>(d).count();};
            job.promise.set_value({job.id,job.kernel,std::move(result),ms(start-job.submitted),
                ms(end-start),ms(end-job.submitted)});
            lock.lock();--outstanding_;
        } catch(...) {
            auto error=std::current_exception();
            lock.lock();faulted_=true;
            job.promise.set_exception(error);--outstanding_;
            while(queued_) {
                ring_[head_]->promise.set_exception(std::make_exception_ptr(
                    std::runtime_error("cancelled: earlier device transaction failed")));
                ring_[head_].reset();head_=(head_+1)%ring_.size();--queued_;--outstanding_;
            }
        }
        changed_.notify_all();
    }
}
}
