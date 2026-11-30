#pragma once
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <future>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <vector>
namespace spl::v2 {
struct Command { uint8_t opcode; uint32_t arg0=0,arg1=0; };
struct Completion {
 uint32_t id,cycles,units,result;
 uint16_t status;
 double queue_ms,service_ms,total_ms;
};
struct Ticket {uint32_t id;std::future<Completion> completion;};
// One exclusive UART owner; max 16 accepted jobs, with owned scalar completions.
class Runtime {
public:
 explicit Runtime(const std::string& path,unsigned baud=1000000,size_t capacity=16,
                  std::chrono::milliseconds timeout=std::chrono::seconds(3));
 ~Runtime();
 Runtime(const Runtime&)=delete;Runtime& operator=(const Runtime&)=delete;
 std::optional<Ticket> try_submit(Command command);
 void wait_idle();
 uint32_t clock_hz() const;
 // Cancels nothing silently: only permitted after all failed futures are delivered.
 // Uses a new epoch and invalidates resident device data; caller must re-upload.
 void recover();
private:
 using Clock=std::chrono::steady_clock;
 struct Job {uint32_t id;Command command;Clock::time_point submitted;std::promise<Completion> promise;};
 struct Port;
 std::unique_ptr<Port> port_;
 std::mutex mutex_;std::condition_variable changed_;std::deque<Job> jobs_;
 size_t capacity_,outstanding_=0;uint32_t next_id_=1;
 bool stopping_=false,faulted_=false;
 std::chrono::milliseconds timeout_;std::thread worker_;
 void work();
};
uint32_t dot_reference(const std::vector<int16_t>& a,const std::vector<int16_t>& b);
}
