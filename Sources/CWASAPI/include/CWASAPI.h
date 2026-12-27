// Adaptiert aus Savage Mod Player (Daniel Müller, WTFPL).
#ifndef VICIOUS_CWASAPI_H
#define VICIOUS_CWASAPI_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct ViciousWASAPI ViciousWASAPI;

typedef uint32_t (*ViciousWASAPIRender)(void *context, float *samples, uint32_t frames);
typedef void (*ViciousWASAPIRelease)(void *context);

typedef enum ViciousWASAPIFinish {
    ViciousWASAPINotFinished = 0,
    ViciousWASAPISourceFinished = 1,
    ViciousWASAPIStopped = 2,
    ViciousWASAPIFailed = 3
} ViciousWASAPIFinish;

// Bei erfolgreicher Erstellung übernimmt der Worker den Kontext bis zum
// letzten Renderaufruf. Bei NULL verbleibt der Kontext beim Aufrufer.
ViciousWASAPI *vicious_wasapi_create(uint32_t rate, uint16_t channels, int32_t pauseOnChange,
                                 ViciousWASAPIRender render, void *context,
                                 ViciousWASAPIRelease release, int32_t *error);
int32_t vicious_wasapi_wait_start(ViciousWASAPI *sink);
int32_t vicious_wasapi_is_running(const ViciousWASAPI *sink);
int32_t vicious_wasapi_is_paused(const ViciousWASAPI *sink);
uint32_t vicious_wasapi_empty_buffers(const ViciousWASAPI *sink);
void vicious_wasapi_set_paused(ViciousWASAPI *sink, int32_t paused);
void vicious_wasapi_stop(ViciousWASAPI *sink);
ViciousWASAPIFinish vicious_wasapi_wait(ViciousWASAPI *sink, int32_t *error);
void vicious_wasapi_destroy(ViciousWASAPI *sink);

uint32_t vicious_wasapi_mix_rate(void);
int32_t vicious_wasapi_is_unsupported_format(int32_t error);

#ifdef __cplusplus
}
#endif

#endif
