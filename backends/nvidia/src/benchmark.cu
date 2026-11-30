#include <cuda_runtime.h>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cerrno>
#include <ctime>
#include <vector>
#define CUDA(call) do { cudaError_t e = (call); if (e != cudaSuccess) { fprintf(stderr,"%s: %s\n", #call, cudaGetErrorString(e)); return 1; } } while(0)
static unsigned long long ns() { timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return (unsigned long long)t.tv_sec*1000000000ULL+t.tv_nsec; }
static long number(const char *s, long lo, long hi) { char *e; errno=0; long n=strtol(s,&e,10); return errno || !*s || *e || n<lo || n>hi ? -1 : n; }
__global__ void compute(float *out, size_t n) {
    size_t i=blockIdx.x*blockDim.x+threadIdx.x;
    if(i<n) { float a=0.1f,b=0.2f,c=0.3f,d=0.4f;
        #pragma unroll 1
        for(int k=0;k<1024;++k) { a=fmaf(a,0.999f,0.001f); b=fmaf(b,0.999f,0.001f); c=fmaf(c,0.999f,0.001f); d=fmaf(d,0.999f,0.001f); }
        out[i]=a+b+c+d;
    }
}
__global__ void memory(const float *a,const float *b,float *out,size_t n) {
    size_t i=blockIdx.x*blockDim.x+threadIdx.x; if(i<n) out[i]=a[i]+2.0f*b[i];
}
int main(int argc,char **argv) {
    bool probe=argc==3 && !strcmp(argv[1],"--probe");
    if(!probe && argc!=6) { fprintf(stderr,"Usage: gpu_benchmark --probe DEVICE | compute|memory DEVICE ELEMENTS SECONDS BLOCK\n"); return 2; }
    long dev=number(argv[2],0,1024);
    bool mem=!strcmp(argv[1],"memory");
    long n=probe?1:number(argv[3],1,268435456), seconds=probe?1:number(argv[4],1,3600), block=probe?256:number(argv[5],32,1024);
    if(dev<0 || n<0 || seconds<0 || block<0 || (!probe && !mem && strcmp(argv[1],"compute"))) return 2;
    int count=0; cudaError_t status=cudaGetDeviceCount(&count);
    if(status==cudaErrorNoDevice || status==cudaErrorInsufficientDriver || (!count && status==cudaSuccess)) { fprintf(stderr,"CUDA device unavailable\n"); return 77; }
    CUDA(status); if(dev>=count) return 2; CUDA(cudaSetDevice((int)dev));
    char bus[32]; CUDA(cudaDeviceGetPCIBusId(bus,sizeof(bus),(int)dev));
    if(probe) { printf("{\"pci_bus_id\":\"%s\",\"device\":%ld}\n",bus,dev); return 0; }
    cudaDeviceProp prop; CUDA(cudaGetDeviceProperties(&prop,(int)dev)); if(block>prop.maxThreadsPerBlock) return 2;
    size_t bytes=(size_t)n*sizeof(float); float *a=nullptr,*b=nullptr,*out=nullptr;
    CUDA(cudaMalloc(&out,bytes));
    std::vector<float> host(n,1.0f);
    if(mem) { CUDA(cudaMalloc(&a,bytes)); CUDA(cudaMalloc(&b,bytes)); CUDA(cudaMemcpy(a,host.data(),bytes,cudaMemcpyHostToDevice)); CUDA(cudaMemcpy(b,host.data(),bytes,cudaMemcpyHostToDevice)); }
    unsigned grid=(unsigned)((n+block-1)/block);
    if(mem) memory<<<grid,block>>>(a,b,out,n); else compute<<<grid,block>>>(out,n);
    CUDA(cudaGetLastError()); CUDA(cudaDeviceSynchronize()); // warmup excluded
    cudaEvent_t begin,end; CUDA(cudaEventCreate(&begin)); CUDA(cudaEventCreate(&end));
    auto start=ns(); CUDA(cudaEventRecord(begin)); unsigned long long iterations=0;
    do { if(mem) memory<<<grid,block>>>(a,b,out,n); else compute<<<grid,block>>>(out,n);
        CUDA(cudaGetLastError()); CUDA(cudaDeviceSynchronize()); ++iterations;
    } while(ns()-start<(unsigned long long)seconds*1000000000ULL);
    CUDA(cudaEventRecord(end)); CUDA(cudaEventSynchronize(end)); auto finish=ns();
    float elapsed; CUDA(cudaEventElapsedTime(&elapsed,begin,end));
    CUDA(cudaMemcpy(host.data(),out,bytes,cudaMemcpyDeviceToHost));
    float expected=3.0f;
    if(!mem) { float x[4]={0.1f,0.2f,0.3f,0.4f}; for(int k=0;k<1024;++k) for(int j=0;j<4;++j) x[j]=std::fma(x[j],0.999f,0.001f); expected=x[0]+x[1]+x[2]+x[3]; }
    for(float x:host) if(!std::isfinite(x) || std::fabs(x-expected)>1e-4f) { fprintf(stderr,"Validation failed\n"); return 1; }
    printf("{\"workload\":\"%s\",\"pci_bus_id\":\"%s\",\"start_ns\":%llu,\"end_ns\":%llu,\"event_ms\":%.6f,\"iterations\":%llu,\"elements\":%ld,\"block\":%ld,\"work_units\":%.0f,\"unit\":\"%s\",\"validated\":true}\n",argv[1],bus,start,finish,elapsed,iterations,n,block,(double)n*iterations*(mem?12.0:8192.0),mem?"bytes":"flop");
    CUDA(cudaEventDestroy(begin)); CUDA(cudaEventDestroy(end)); CUDA(cudaFree(out)); if(mem) { CUDA(cudaFree(a)); CUDA(cudaFree(b)); } return 0;
}
