#include "CRealtimeAudio.h"
#include <stdatomic.h>
#include <stdlib.h>

_Static_assert(ATOMIC_INT_LOCK_FREE == 2 && sizeof(uint32_t) == sizeof(unsigned int),
               "Audio slot exchange must be lock-free");

struct SIDAtomicSlot {
    atomic_uint index;
};

SIDAtomicSlot *sid_atomic_slot_create(uint32_t value) {
    SIDAtomicSlot *slot = malloc(sizeof(*slot));
    if (slot != NULL) {
        atomic_init(&slot->index, value);
    }
    return slot;
}

void sid_atomic_slot_destroy(SIDAtomicSlot *slot) {
    free(slot);
}

uint32_t sid_atomic_slot_load(const SIDAtomicSlot *slot) {
    return atomic_load_explicit(&slot->index, memory_order_acquire);
}

uint32_t sid_atomic_slot_exchange(SIDAtomicSlot *slot, uint32_t value) {
    return atomic_exchange_explicit(&slot->index, value, memory_order_acq_rel);
}
