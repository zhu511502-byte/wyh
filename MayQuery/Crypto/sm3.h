#ifndef MAY_SM3_H
#define MAY_SM3_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    uint32_t state[8];
    uint64_t total_len;
    uint8_t buffer[64];
    size_t buffer_len;
} may_sm3_ctx;

void may_sm3_init(may_sm3_ctx *ctx);
void may_sm3_update(may_sm3_ctx *ctx, const uint8_t *data, size_t len);
void may_sm3_final(may_sm3_ctx *ctx, uint8_t out[32]);
void may_sm3_hash(const uint8_t *data, size_t len, uint8_t out[32]);

#ifdef __cplusplus
}
#endif

#endif
