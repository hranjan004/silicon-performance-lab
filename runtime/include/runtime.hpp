#pragma once
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <future>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <vector>

namespace spl {
using Clock = std::chrono::steady_clock;
enum class Kernel : uint8_t { compute = 'C', memory = 'M', raster = 'R' };
struct Result {
    uint32_t cycles = 0, work_units = 0, checksum = 0;
    std::vector<uint8_t> framebuffer;
};
// Validates identity, clock, packet integrity and kernel output independently.
Result decode(const std::vector<uint8_t>& packet, Kernel kernel);
Result reference(Kernel kernel);
class Transport {
public:
    virtual ~Transport() = default;
    virtual Result execute(Kernel kernel, Clock::time_point deadline) = 0;
};
std::unique_ptr<Transport> simulator();
std::unique_ptr<Transport> serial(const std::string& path);
struct Completion {
    uint64_t id;
    Kernel kernel;
    Result result;
    double queue_ms, service_ms, total_ms;
};
struct Ticket { uint64_t id; std::future<Completion> completion; };

// Single device worker; bounded outstanding count includes the active command.
// Futures own completed output, so slow consumers cannot block the worker.
class Runtime {
public:
    Runtime(std::unique_ptr<Transport> transport, size_t capacity = 16,
            std::chrono::milliseconds service_timeout = std::chrono::seconds(3));
    ~Runtime();
    Runtime(const Runtime&) = delete;
    Runtime& operator=(const Runtime&) = delete;
    std::optional<Ticket> try_submit(Kernel kernel);
    void wait_idle();
    // Recovery requires a fresh, synchronized transport. Never retries old work.
    void recover(std::unique_ptr<Transport> replacement);
private:
    struct Job {
        uint64_t id; Kernel kernel; Clock::time_point submitted;
        std::promise<Completion> promise;
    };
    void work();
    std::mutex mutex_;
    std::condition_variable changed_;
    std::unique_ptr<Transport> transport_;
    std::vector<std::optional<Job>> ring_;
    size_t head_ = 0, tail_ = 0, queued_ = 0, outstanding_ = 0;
    uint64_t next_id_ = 1;
    bool stopping_ = false, faulted_ = false;
    std::chrono::milliseconds timeout_;
    std::thread worker_;
};
}
