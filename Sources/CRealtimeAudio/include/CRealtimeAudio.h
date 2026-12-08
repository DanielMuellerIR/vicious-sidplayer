#ifndef CRealtimeAudio_h
#define CRealtimeAudio_h

#include <stdint.h>

typedef struct SIDAtomicSlot SIDAtomicSlot;

SIDAtomicSlot *sid_atomic_slot_create(uint32_t value);
void sid_atomic_slot_destroy(SIDAtomicSlot *slot);
uint32_t sid_atomic_slot_load(const SIDAtomicSlot *slot);
uint32_t sid_atomic_slot_exchange(SIDAtomicSlot *slot, uint32_t value);

#endif
