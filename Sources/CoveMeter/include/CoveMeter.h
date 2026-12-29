#pragma once
#include <CoreAudio/CoreAudio.h>

typedef struct CoveMeter CoveMeter;
enum { CoveBandCount = 12 };
CoveMeter * _Nullable CoveMeterCreate(double sampleRate);
void CoveMeterFree(CoveMeter * _Nonnull meter);
void CoveMeterProcess(CoveMeter * _Nonnull meter, const float * _Nonnull samples, unsigned frames,
                      unsigned stride, unsigned channel);
float CoveMeterTakePeak(CoveMeter * _Nonnull meter, unsigned band);
OSStatus CoveMeterIO(AudioDeviceID device, const AudioTimeStamp * _Nonnull now,
                     const AudioBufferList * _Nonnull input, const AudioTimeStamp * _Nonnull inputTime,
                     AudioBufferList * _Nonnull output, const AudioTimeStamp * _Nonnull outputTime,
                     void * _Nullable context);
