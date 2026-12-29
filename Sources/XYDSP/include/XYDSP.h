#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int XYStart(const char *path, int mode);
void XYStop(void);
int XYValid(void);
uint64_t XYFrames(void);
int XYPanel(int level);
int XYTest(const char *path);
#ifdef __cplusplus
}
#endif
