#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>
#import <CoreAudio/CATapDescription.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <Accelerate/Accelerate.h>
#import <IOKit/graphics/IOGraphicsLib.h>
#include <atomic>
#include <cmath>
#include <unistd.h>
#include "XYDSP.h"

// P916F calibration impulse responses, 48 kHz stereo. No allocation or IPC in render.
namespace {
constexpr int N=2048, B=4096;
struct Peak {
    float b0,b1,b2,a2,x1,x2,y1,y2;
    void set(float frequency,float q,float db){
        double w=2*M_PI*frequency/48000, a=pow(10.,db/40.), alpha=sin(w)/(2*q), d=1+alpha/a;
        b0=(1+alpha*a)/d; b1=-2*cos(w)/d; b2=(1-alpha*a)/d; a2=(1-alpha/a)/d;
    }
    float run(float x){
        float y=b0*x+b1*(x1-y1)+b2*x2-a2*y2;
        x2=x1; x1=x; y2=y1; y1=fabsf(y)<1e-25f?0:y; return y1;
    }
};
struct Engine {
    float fir[2][N], input[2][N+B], out[2][B], envelope;
    Peak eq[2][3]; int mode;
    bool load(const char *path,int m){
        if(!path || m<0 || m>3)return false;
        memset(this,0,sizeof(*this));mode=m;
        NSData *data=[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:path]];
        if(data.length!=sizeof(fir))return false;
        memcpy(fir,data.bytes,sizeof(fir));
        const float db[][3]={{6,4,4},{4,6,0},{4,6,3},{2,8,4}};
        for(int c=0;c<2;c++){
            for(float v:fir[c])if(!std::isfinite(v)||fabsf(v)>2)return false;
            eq[c][0].set(250,2,db[m][0]); eq[c][1].set(1414,.45,db[m][1]); eq[c][2].set(8000,.75,db[m][2]);
        }
        return true;
    }
    void process(const float *l,const float *r,int stride,float *a,float *b,int dst,int n){
        for(int c=0;c<2;c++){
            float *x=input[c];const float *src=c?r:l;
            for(int i=0;i<n;i++) x[N-1+i]=std::isfinite(src[i*stride])?src[i*stride]:0;
            vDSP_conv(x,1,fir[c]+N-1,-1,out[c],1,n,N);
            memmove(x,x+n,(N-1)*sizeof(float));
        }
        for(int i=0;i<n;i++){
            float p=out[0][i],q=out[1][i];
            for(auto &f:eq[0])p=f.run(p);
            for(auto &f:eq[1])q=f.run(q);
            float side=(mode==1||mode==2)?.09f*(p-q):0;
            p=(p+side)*.55f; q=(q-side)*.55f;
            envelope=fmaxf(fmaxf(fabsf(p),fabsf(q)),envelope*.9998f);
            float gain=.88f/fmaxf(.88f,envelope);
            if((mode==1||mode==3)&&envelope>.25f)gain=fminf(gain,sqrtf(.25f/envelope));
            a[i*dst]=p*gain;b[i*dst]=q*gain;
        }
    }
} engine;
AudioObjectID tap=0,device=0,output=0;
AudioDeviceIOProcID proc=nullptr;
std::atomic<uint64_t> count{0};
std::atomic<bool> bad{false};
template<class T> bool readProp(AudioObjectID obj,AudioObjectPropertySelector sel,T &v){
    AudioObjectPropertyAddress addr={sel,kAudioObjectPropertyScopeGlobal,0}; UInt32 size=sizeof(v);
    return !AudioObjectGetPropertyData(obj,&addr,0,nullptr,&size,&v);
}
NSString *textProp(AudioObjectID obj,AudioObjectPropertySelector sel){
    CFStringRef s=nullptr; if(!readProp(obj,sel,s))return nil;return CFBridgingRelease(s);
}
bool speaker(AudioObjectID d){
    return [textProp(d,kAudioObjectPropertyName) isEqualToString:@"Speaker (Analog)"] &&
        [textProp(d,kAudioObjectPropertyManufacturer) containsString:@"Voodoo"];
}
bool stereo(const AudioBufferList *list){
    if(!list||!list->mNumberBuffers||!list->mBuffers[0].mData)return false;
    return (list->mNumberBuffers==1&&list->mBuffers[0].mNumberChannels==2)||
        (list->mNumberBuffers==2&&list->mBuffers[0].mNumberChannels==1&&list->mBuffers[1].mNumberChannels==1&&
         list->mBuffers[1].mData&&list->mBuffers[1].mDataByteSize==list->mBuffers[0].mDataByteSize);
}
OSStatus render(AudioObjectID,const AudioTimeStamp*,const AudioBufferList *in,const AudioTimeStamp*,AudioBufferList *out,const AudioTimeStamp*,void*){
    if(!stereo(in)||!stereo(out)){bad=true;return 0;}
    int s=in->mBuffers[0].mNumberChannels,t=out->mBuffers[0].mNumberChannels;
    int n=in->mBuffers[0].mDataByteSize/(4*s);
    if(n>B||n!=int(out->mBuffers[0].mDataByteSize/(4*t))){bad=true;return 0;}
    auto x=(float*)in->mBuffers[0].mData,y=(float*)out->mBuffers[0].mData;
    engine.process(x,s==2?x+1:(float*)in->mBuffers[1].mData,s,y,t==2?y+1:(float*)out->mBuffers[1].mData,t,n);
    count+=n;return 0;
}
}
void XYStop(){
    if(proc){AudioDeviceStop(device,proc);AudioDeviceDestroyIOProcID(device,proc);proc=nullptr;}
    if(device){AudioHardwareDestroyAggregateDevice(device);device=0;}
    if(tap){AudioHardwareDestroyProcessTap(tap);tap=0;}
}
int XYValid(){AudioObjectID d=0;return proc&&!bad&&readProp(1,kAudioHardwarePropertyDefaultOutputDevice,d)&&d==output&&speaker(d);}
uint64_t XYFrames(){return count.load();}
int XYStart(const char *path,int mode){
    XYStop();count=0;bad=false;
    if(!engine.load(path,mode))return -1;
    if(!readProp(1,kAudioHardwarePropertyDefaultOutputDevice,output)||!speaker(output))return -2;
    NSString *uid=textProp(output,kAudioDevicePropertyDeviceUID);
    Float64 rate=0;
    if(!uid||!readProp(output,kAudioDevicePropertyNominalSampleRate,rate)||rate!=48000)return -3;
    pid_t pid=getpid();AudioObjectID process=0;UInt32 size=sizeof(process);
    AudioObjectPropertyAddress prop={kAudioHardwarePropertyTranslatePIDToProcessObject,kAudioObjectPropertyScopeGlobal,0};
    if(AudioObjectGetPropertyData(1,&prop,sizeof(pid),&pid,&size,&process)||!process)return -4;
    CATapDescription *desc=[[CATapDescription alloc] initExcludingProcesses:@[@(process)] andDeviceUID:uid withStream:0];
    desc.privateTap=YES;desc.muteBehavior=CATapMutedWhenTapped;desc.name=@"星耀内置扬声器";
    OSStatus e=AudioHardwareCreateProcessTap(desc,&tap);if(e)return e;
    AudioStreamBasicDescription fmt={};
    if(!readProp(tap,kAudioTapPropertyFormat,fmt)||fmt.mSampleRate!=48000||fmt.mChannelsPerFrame!=2||!(fmt.mFormatFlags&kAudioFormatFlagIsFloat)||fmt.mBitsPerChannel!=32){XYStop();return -5;}
    NSDictionary *cfg=@{@"name":@"Xingyao P916F",@"uid":NSUUID.UUID.UUIDString,@"private":@YES,@"master":uid,
        @"subdevices":@[@{@"uid":uid}],@"taps":@[@{@"uid":desc.UUID.UUIDString}],@"tapautostart":@YES};
    e=AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)cfg,&device);
    if(!e)e=AudioDeviceCreateIOProcID(device,render,nullptr,&proc);
    if(!e)e=AudioDeviceStart(device,proc);
    if(e)XYStop();return e;
}
int XYPanel(int level){
    if(level<1||level>1024)return -1;
    auto panel=IOServiceGetMatchingService(0,IOServiceMatching("AppleBacklightDisplay"));if(!panel)return -2;
    int err=IODisplaySetIntegerParameter(panel,0,CFSTR("brightness"),level);IOObjectRelease(panel);return err;
}
int XYTest(const char *path){
    if(proc)return -1;
    float x[1024]={},y[1024]={};x[0]=1;x[1]=-.5f;
    for(int m=0;m<4;m++){
        if(!engine.load(path,m))return -2;
        engine.process(x,x+1,2,y,y+1,2,512);
        if(fabsf(y[0])<.01f||y[1]>=0)return -3;
        for(float v:y)if(!std::isfinite(v)||fabsf(v)>.881f)return -4;
    }
    return 0;
}
