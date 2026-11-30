#include "../runtime.hpp"
#include <atomic>
#include <cassert>
#include <iostream>
#include <set>
using namespace spl::v2;
void upload(Runtime& r) {
 for(uint32_t i=0;i<256;++i){auto t=r.try_submit({'W',i,(uint32_t(3)<<16)|i});assert(t);auto c=t->completion.get();assert(c.result==((uint32_t(3)<<16)|i));r.wait_idle();}
}
int main(int argc,char**argv){
 assert(argc==2);std::vector<std::future<Completion>> retained;
 {
 Runtime r(argv[1],115200,16,std::chrono::milliseconds(500));upload(r);
 std::vector<Ticket> failed;
 for(int i=0;i<16;++i){try{auto t=r.try_submit({'D'});if(t)failed.push_back(std::move(*t));}catch(const std::runtime_error&){break;}}
 size_t errors=0;for(auto& t:failed){try{t.completion.get();}catch(const std::runtime_error&){++errors;}}assert(errors>0);r.wait_idle();
 bool rejected=false;try{r.try_submit({'D'});}catch(const std::runtime_error&){rejected=true;}assert(rejected);
 r.recover();upload(r);
 std::mutex lock;std::set<uint32_t> ids;std::atomic<int> done{0};std::vector<std::thread> threads;
 for(int n=0;n<8;++n)threads.emplace_back([&]{for(int i=0;i<100;++i){std::optional<Ticket> t;while(!(t=r.try_submit({'D'})))std::this_thread::yield();auto c=t->completion.get();assert(c.result==97920);{std::lock_guard<std::mutex> guard(lock);assert(ids.insert(c.id).second);}++done;}});
 for(auto& t:threads)t.join();r.wait_idle();assert(done==800);
 for(int i=0;i<16;++i){auto t=r.try_submit({'D'});assert(t);retained.push_back(std::move(t->completion));}
 }
 for(auto& f:retained)assert(f.get().result==97920);
 std::cout<<"PASS fault cancellation recovery 800 concurrent submissions ownership shutdown\n";
}
