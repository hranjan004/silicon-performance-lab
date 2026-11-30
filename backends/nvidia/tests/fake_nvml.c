/* Deterministic synthetic ABI fixture; never used by production by default. */
#include <stdlib.h>
#include <string.h>
typedef struct nvmlDevice_st *Device;
int nvmlInit_v2(void) { const char *s=getenv("FAKE_INIT"); return s?atoi(s):0; }
int nvmlShutdown(void) { return 0; }
int nvmlDeviceGetHandleByPciBusId_v2(const char *bus,Device *d) { if(strcmp(bus,"0000:01:00.0")) return 6; *d=(Device)1; return 0; }
int nvmlDeviceGetPowerUsage(Device d,unsigned *v) { (void)d; if(getenv("FAKE_UNSUPPORTED")) return 3; *v=100000; return 0; }
int nvmlDeviceGetPerformanceState(Device d,unsigned *v) { (void)d; *v=2; return 0; }
int nvmlDeviceGetPowerManagementLimit(Device d,unsigned *v) { (void)d; *v=250000; return 0; }
int nvmlDeviceGetTemperature(Device d,int sensor,unsigned *v) { (void)d;(void)sensor; *v=60; return 0; }
int nvmlDeviceGetClockInfo(Device d,int clock,unsigned *v) { (void)d;(void)clock; *v=1200; return 0; }
int nvmlDeviceGetTotalEnergyConsumption(Device d,unsigned long long *v) { (void)d; *v=123456; return 0; }
