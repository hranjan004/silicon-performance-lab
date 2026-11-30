#define _POSIX_C_SOURCE 200809L
#include <dlfcn.h>
#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
/* Minimal stable NVML C ABI subset; no toolkit required for this loader. */
typedef struct nvmlDevice_st *Device;
typedef int (*Query)(Device, unsigned int *);
static volatile sig_atomic_t stopped;
static void stop(int sig) { (void)sig; stopped = 1; }
static uint64_t now_ns(void) {
    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint64_t)t.tv_sec * 1000000000ULL + (uint64_t)t.tv_nsec;
}
static long number(const char *s, long max) {
    char *end; errno = 0; long n = strtol(s, &end, 10);
    if (errno || !*s || *end || n < 1 || n > max) return -1;
    return n;
}
static void field(Query q, Device d) {
    unsigned int value; int rc = q ? q(d, &value) : 3;
    if (!rc) printf(",%u", value); else printf(",");
    printf(",%d", rc);
}
int main(int argc, char **argv) {
    if (argc != 4) {
        fprintf(stderr, "Usage: %s PCI_BUS_ID INTERVAL_MS SAMPLES (exit 77: unavailable)\n", argv[0]); return 2;
    }
    long interval = number(argv[2], 60000), samples = number(argv[3], 10000000);
    if (interval < 0 || samples < 0) return 2;
    const char *override = getenv("GPUCHAR_NVML_LIBRARY");
    void *lib = dlopen(override ? override : "libnvidia-ml.so.1", RTLD_NOW | RTLD_LOCAL);
    if (!lib) { fprintf(stderr, "NVML unavailable: %s\n", dlerror()); return 77; }
    int (*init)(void) = (int (*)(void))dlsym(lib, "nvmlInit_v2");
    int (*shutdown_nvml)(void) = (int (*)(void))dlsym(lib, "nvmlShutdown");
    int (*handle)(const char *, Device *) = (int (*)(const char *, Device *))dlsym(lib, "nvmlDeviceGetHandleByPciBusId_v2");
    if (!init || !shutdown_nvml || !handle) { dlclose(lib); return 1; }
    int rc = init();
    if (rc) { fprintf(stderr, "nvmlInit_v2 failed: %d\n", rc); dlclose(lib); return (rc == 9 || rc == 4) ? 77 : 1; }
    Device d; rc = handle(argv[1], &d);
    if (rc) { fprintf(stderr, "GPU lookup failed: %d\n", rc); shutdown_nvml(); dlclose(lib); return 1; }
    Query power = (Query)dlsym(lib, "nvmlDeviceGetPowerUsage");
    Query pstate = (Query)dlsym(lib, "nvmlDeviceGetPerformanceState");
    Query limit = (Query)dlsym(lib, "nvmlDeviceGetPowerManagementLimit");
    int (*temp)(Device, int, unsigned int *) = (int (*)(Device,int,unsigned int *))dlsym(lib,"nvmlDeviceGetTemperature");
    int (*clock_info)(Device, int, unsigned int *) = (int (*)(Device,int,unsigned int *))dlsym(lib,"nvmlDeviceGetClockInfo");
    int (*energy)(Device, unsigned long long *) = (int (*)(Device,unsigned long long *))dlsym(lib,"nvmlDeviceGetTotalEnergyConsumption");
    signal(SIGINT, stop); signal(SIGTERM, stop);
    puts("monotonic_ns,power_mw,power_status,pstate,pstate_status,power_limit_mw,limit_status,temperature_c,temp_status,sm_clock_mhz,clock_status,energy_mj,energy_status,sample_end_ns");
    for (long i = 0; i < samples && !stopped; ++i) {
        printf("%llu", (unsigned long long)now_ns());
        field(power,d); field(pstate,d); field(limit,d);
        unsigned int value;
        rc = temp ? temp(d,0,&value) : 3;
        if (!rc) printf(",%u",value); else printf(","); printf(",%d",rc);
        rc = clock_info ? clock_info(d,1,&value) : 3;
        if (!rc) printf(",%u",value); else printf(","); printf(",%d",rc);
        unsigned long long mj;
        rc = energy ? energy(d,&mj) : 3;
        if (!rc) printf(",%llu",mj); else printf(",");
        printf(",%d,%llu\n",rc,(unsigned long long)now_ns());
        if (fflush(stdout) || ferror(stdout)) { stopped = 1; rc = 1; break; }
        struct timespec delay = {interval / 1000, (interval % 1000) * 1000000};
        while (!stopped && nanosleep(&delay, &delay) && errno == EINTR) {}
        rc = 0;
    }
    int shutdown_rc = shutdown_nvml(); dlclose(lib);
    return rc || shutdown_rc ? 1 : 0;
}
