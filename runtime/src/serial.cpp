#include "runtime.hpp"
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <poll.h>
#include <stdexcept>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>

namespace spl {
class Serial final : public Transport {
    int fd_=-1;
    termios old_{};
    bool configured_=false, exclusive_=false;
    void cleanup() noexcept {
        if(fd_<0) return;
        if(configured_) tcsetattr(fd_,TCSANOW,&old_);
        if(exclusive_) ioctl(fd_,TIOCNXCL);
        close(fd_); fd_=-1;
    }
    void ready(short events,Clock::time_point deadline) {
        for(;;) {
            auto left=std::chrono::duration_cast<std::chrono::milliseconds>(deadline-Clock::now()).count();
            if(left<=0) throw std::runtime_error("UART transaction timeout; reset device before reconnecting");
            pollfd p{fd_,events,0};int rc=poll(&p,1,int(left>1000?1000:left));
            if(rc<0) {if(errno==EINTR) continue;throw std::runtime_error("UART poll failed");}
            if(p.revents&(POLLERR|POLLHUP|POLLNVAL)) throw std::runtime_error("UART disconnected");
            if(p.revents&events) return;
        }
    }
public:
    explicit Serial(const std::string& path) {
        try {
            fd_=open(path.c_str(),O_RDWR|O_NOCTTY|O_NONBLOCK);
            if(fd_<0) throw std::runtime_error(std::string("cannot open UART: ")+strerror(errno));
            if(ioctl(fd_,TIOCEXCL)<0) throw std::runtime_error("cannot claim exclusive UART access");
            exclusive_=true;
            if(tcgetattr(fd_,&old_)<0) throw std::runtime_error("not a serial terminal");
            auto settings=old_;cfmakeraw(&settings);
            settings.c_cflag=CS8|CREAD|CLOCAL;
            cfsetispeed(&settings,B115200);cfsetospeed(&settings,B115200);
            settings.c_cc[VMIN]=0;settings.c_cc[VTIME]=0;
            if(tcsetattr(fd_,TCSANOW,&settings)<0) throw std::runtime_error("UART configuration failed");
            configured_=true;
            // Drain boot raster response and require 150 ms of silence, bounded at 3 s.
            // This is startup synchronization, NOT safe recovery after a timeout.
            auto deadline=Clock::now()+std::chrono::seconds(3);
            auto quiet=Clock::now();
            while(Clock::now()-quiet<std::chrono::milliseconds(150)) {
                if(Clock::now()>=deadline) throw std::runtime_error("UART never became idle");
                pollfd p{fd_,POLLIN,0};int rc=poll(&p,1,10);
                if(rc<0 && errno!=EINTR) throw std::runtime_error("UART startup poll failed");
                if(p.revents&(POLLERR|POLLHUP|POLLNVAL)) throw std::runtime_error("UART disconnected during startup");
                if(p.revents&POLLIN) {
                    uint8_t data[1024];auto n=read(fd_,data,sizeof data);
                    if(n>0) quiet=Clock::now();
                    else if(n<0 && errno!=EAGAIN && errno!=EINTR) throw std::runtime_error("UART startup read failed");
                }
            }
        } catch(...) {cleanup();throw;}
    }
    ~Serial() override {cleanup();}
    Result execute(Kernel k,Clock::time_point deadline) override {
        uint8_t command=uint8_t(k);
        for(;;) {
            ready(POLLOUT,deadline);
            auto n=write(fd_,&command,1);
            if(n==1) break;
            if(n<0 && errno!=EAGAIN && errno!=EINTR) throw std::runtime_error("UART write failed");
        }
        std::vector<uint8_t> packet(k==Kernel::raster?538:26);
        size_t offset=0;
        while(offset<packet.size()) {
            ready(POLLIN,deadline);
            auto n=read(fd_,packet.data()+offset,packet.size()-offset);
            if(n>0) offset+=size_t(n);
            else if(n<0 && errno!=EAGAIN && errno!=EINTR) throw std::runtime_error("UART read failed");
        }
        return decode(packet,k);
    }
};
std::unique_ptr<Transport> serial(const std::string& path) {return std::make_unique<Serial>(path);}
}
