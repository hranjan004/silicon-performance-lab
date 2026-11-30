#include "runtime.hpp"
#include <algorithm>
#include <cmath>
#include <deque>
#include <iomanip>
#include <iostream>
#include <stdexcept>

int main(int argc,char** argv) {
    try {
        bool simulate=false;std::string port;
        size_t count=100,depth=16;int timeout=3000;
        auto number=[](const std::string& s) {
            size_t used=0;int n=std::stoi(s,&used);
            if(used!=s.size() || n<=0 || n>1000000) throw std::invalid_argument("numeric arguments must be 1..1000000");
            return n;
        };
        for(int i=1;i<argc;++i) {
            std::string a=argv[i];
            if(a=="--simulate") simulate=true;
            else if(a=="--help") {
                std::cout<<"spl-runtime (--simulate | --port PATH) [--count N] [--depth N] [--timeout-ms N]\n";return 0;
            } else if((a=="--port"||a=="--count"||a=="--depth"||a=="--timeout-ms") && i+1<argc) {
                std::string value=argv[++i];
                if(a=="--port") port=value;
                else if(a=="--count") count=number(value);
                else if(a=="--depth") depth=number(value);
                else timeout=number(value);
            } else throw std::invalid_argument("unknown/incomplete argument: "+a);
        }
        if(simulate==!port.empty()) throw std::invalid_argument("select exactly one of --simulate or --port PATH");
        spl::Runtime runtime(simulate?spl::simulator():spl::serial(port),depth,std::chrono::milliseconds(timeout));
        struct Sample {uint64_t id;char kernel;double queue,service,total;uint32_t cycles;};
        std::vector<Sample> samples;
        std::deque<spl::Ticket> pending;
        const spl::Kernel kernels[]={spl::Kernel::compute,spl::Kernel::memory,spl::Kernel::raster};
        auto begin=spl::Clock::now();size_t submitted=0;
        while(submitted<count || !pending.empty()) {
            while(submitted<count && pending.size()<depth) {
                auto ticket=runtime.try_submit(kernels[submitted%3]);
                if(!ticket) break;
                pending.push_back(std::move(*ticket));++submitted;
            }
            if(pending.empty()) {std::this_thread::yield();continue;}
            auto c=pending.front().completion.get();
            if(c.id!=pending.front().id) throw std::runtime_error("completion ID mismatch");
            samples.push_back({c.id,char(c.kernel),c.queue_ms,c.service_ms,c.total_ms,c.result.cycles});
            pending.pop_front();
        }
        runtime.wait_idle();
        double elapsed=std::chrono::duration<double>(spl::Clock::now()-begin).count();
        std::vector<double> totals;for(auto& s:samples) totals.push_back(s.total);
        std::sort(totals.begin(),totals.end());
        auto pct=[&](double p){return totals[size_t(std::ceil(p*totals.size()))-1];};
        std::cout<<std::setprecision(10)<<"{\n  \"provenance\": \""<<(simulate?"host_simulation":"hardware_uart")
            <<"\",\n  \"commands\": "<<count<<",\n  \"queue_depth\": "<<depth
            <<",\n  \"commands_per_second\": "<<count/elapsed
            <<",\n  \"total_latency_ms\": {\"p50\": "<<pct(.5)<<", \"p95\": "<<pct(.95)<<", \"p99\": "<<pct(.99)
            <<"},\n  \"samples\": [\n";
        for(size_t i=0;i<samples.size();++i) {
            auto& s=samples[i];
            std::cout<<"    {\"id\": "<<s.id<<", \"kernel\": \""<<s.kernel<<"\", \"queue_ms\": "<<s.queue
                <<", \"service_ms\": "<<s.service<<", \"total_ms\": "<<s.total;
            if(!simulate) std::cout<<", \"device_cycles\": "<<s.cycles;
            std::cout<<"}"<<(i+1<samples.size()?",":"")<<"\n";
        }
        std::cout<<"  ]\n}\n";
    } catch(const std::exception& e) {std::cerr<<"spl-runtime: "<<e.what()<<"\n";return 1;}
}
