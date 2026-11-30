#include "runtime.hpp"
#include <atomic>
#include <cassert>
#include <iostream>
#include <set>
#include <stdexcept>

using namespace spl;
struct Gate {std::promise<void> entered,release;bool fail=false;std::atomic<int> calls{0};};
class Controlled final:public Transport {
    std::shared_ptr<Gate> gate_;
public:
    explicit Controlled(std::shared_ptr<Gate> g):gate_(g){}
    Result execute(Kernel k,Clock::time_point deadline) override {
        ++gate_->calls;gate_->entered.set_value();
        if(gate_->release.get_future().wait_until(deadline)!=std::future_status::ready)
            throw std::runtime_error("injected timeout");
        if(gate_->fail) throw std::runtime_error("injected corruption");
        return reference(k);
    }
};
template<class F> void throws(F f) {bool yes=false;try{f();}catch(const std::exception&){yes=true;}assert(yes);}
int main() {
    { // Capacity counts running + queued; FIFO and owned framebuffer.
        auto gate=std::make_shared<Gate>();Runtime r(std::make_unique<Controlled>(gate),1);
        auto a=r.try_submit(Kernel::raster);assert(a);gate->entered.get_future().wait();
        assert(!r.try_submit(Kernel::compute));gate->release.set_value();
        auto c=a->completion.get();assert(c.id==a->id && c.result.framebuffer.size()==512);
        r.wait_idle();assert(gate->calls==1);
    }
    { // A bad transaction cancels queued work, blocks submits, and permits explicit recovery.
        auto gate=std::make_shared<Gate>();gate->fail=true;
        Runtime r(std::make_unique<Controlled>(gate),3);
        auto a=r.try_submit(Kernel::compute);gate->entered.get_future().wait();
        auto b=r.try_submit(Kernel::memory);auto c=r.try_submit(Kernel::raster);
        throws([&]{r.recover(simulator());});gate->release.set_value();
        throws([&]{a->completion.get();});throws([&]{b->completion.get();});throws([&]{c->completion.get();});
        r.wait_idle();assert(gate->calls==1);throws([&]{r.try_submit(Kernel::compute);});
        r.recover(simulator());auto d=r.try_submit(Kernel::raster);
        assert(d->id>c->id && d->completion.get().result.framebuffer==reference(Kernel::raster).framebuffer);
    }
    { // An absent completion is bounded and never retried.
        auto gate=std::make_shared<Gate>();
        Runtime r(std::make_unique<Controlled>(gate),1,std::chrono::milliseconds(30));
        auto a=r.try_submit(Kernel::compute);throws([&]{a->completion.get();});r.wait_idle();
        assert(gate->calls==1);r.recover(simulator());assert(r.try_submit(Kernel::memory)->completion.get().result.work_units==8192);
    }
    { // Ring wraps many times with eight concurrent producers; unique IDs and stable results.
        Runtime r(simulator(),7);std::mutex lock;std::set<uint64_t> ids;std::vector<std::thread> producers;
        for(int t=0;t<8;++t) producers.emplace_back([&]{
            for(int i=0;i<100;++i) {
                std::optional<Ticket> ticket;
                while(!(ticket=r.try_submit(Kernel::raster))) std::this_thread::yield();
                auto c=ticket->completion.get();assert(c.id==ticket->id);
                assert(c.result.framebuffer==reference(Kernel::raster).framebuffer);
                assert(c.queue_ms>=0 && c.service_ms>=0 && c.total_ms>=c.service_ms);
                std::lock_guard<std::mutex> guard(lock);assert(ids.insert(c.id).second);
            }
        });
        for(auto& p:producers)p.join();r.wait_idle();assert(ids.size()==800 && *ids.begin()==1 && *ids.rbegin()==800);
        throws([&]{r.try_submit(static_cast<Kernel>('X'));});
    }
    { // Destruction drains accepted jobs; futures remain valid after runtime destruction.
        std::vector<Ticket> jobs;
        {Runtime r(simulator(),12);for(int i=0;i<12;++i) jobs.push_back(std::move(*r.try_submit(Kernel::memory)));}
        for(auto& j:jobs) assert(j.completion.get().id==j.id);
    }
    throws([]{Runtime r(simulator(),0);});
    std::cout<<"PASS: capacity, fault cancellation, recovery, timeout, 800 concurrent submissions, shutdown\n";
}
