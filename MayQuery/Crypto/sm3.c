#include "sm3.h"
#include <string.h>

static uint32_t rotl32(uint32_t x, uint32_t n) {
    n &= 31u;
    return n == 0u ? x : ((x << n) | (x >> (32u - n)));
}

static uint32_t load_be32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

static void store_be32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)v;
}

static void sm3_compress(may_sm3_ctx *ctx, const uint8_t block[64]) {
    uint32_t w[68];
    uint32_t wp[64];
    for (int i = 0; i < 16; i++) {
        w[i] = load_be32(block + 4 * i);
    }
    for (int j = 16; j < 68; j++) {
        uint32_t x = w[j - 16] ^ w[j - 9] ^ rotl32(w[j - 3], 15);
        uint32_t p1 = x ^ rotl32(x, 15) ^ rotl32(x, 23);
        w[j] = p1 ^ rotl32(w[j - 13], 7) ^ w[j - 6];
    }
    for (int j = 0; j < 64; j++) {
        wp[j] = w[j] ^ w[j + 4];
    }

    uint32_t a = ctx->state[0];
    uint32_t b = ctx->state[1];
    uint32_t c = ctx->state[2];
    uint32_t d = ctx->state[3];
    uint32_t e = ctx->state[4];
    uint32_t f = ctx->state[5];
    uint32_t g = ctx->state[6];
    uint32_t h = ctx->state[7];

    for (int j = 0; j < 64; j++) {
        uint32_t tj = j < 16 ? 0x79cc4519u : 0x7a879d8au;
        uint32_t ss1 = rotl32(rotl32(a, 12) + e + rotl32(tj, (uint32_t)j), 7);
        uint32_t ss2 = ss1 ^ rotl32(a, 12);
        uint32_t ff = j < 16 ? (a ^ b ^ c) : ((a & b) | (a & c) | (b & c));
        uint32_t gg = j < 16 ? (e ^ f ^ g) : ((e & f) | ((~e) & g));
        uint32_t tt1 = ff + d + ss2 + wp[j];
        uint32_t tt2 = gg + h + ss1 + w[j];
        d = c;
        c = rotl32(b, 9);
        b = a;
        a = tt1;
        h = g;
        g = rotl32(f, 19);
        f = e;
        e = tt2 ^ rotl32(tt2, 9) ^ rotl32(tt2, 17);
    }

    ctx->state[0] ^= a;
    ctx->state[1] ^= b;
    ctx->state[2] ^= c;
    ctx->state[3] ^= d;
    ctx->state[4] ^= e;
    ctx->state[5] ^= f;
    ctx->state[6] ^= g;
    ctx->state[7] ^= h;
}

void may_sm3_init(may_sm3_ctx *ctx) {
    ctx->state[0] = 0x7380166fu;
    ctx->state[1] = 0x4914b2b9u;
    ctx->state[2] = 0x172442d7u;
    ctx->state[3] = 0xda8a0600u;
    ctx->state[4] = 0xa96f30bcu;
    ctx->state[5] = 0x163138aau;
    ctx->state[6] = 0xe38dee4du;
    ctx->state[7] = 0xb0fb0e4eu;
    ctx->total_len = 0;
    ctx->buffer_len = 0;
}

void may_sm3_update(may_sm3_ctx *ctx, const uint8_t *data, size_t len) {
    if (len == 0 || data == NULL) {
        return;
    }
    ctx->total_len += (uint64_t)len;
    while (len > 0) {
        size_t space = 64 - ctx->buffer_len;
        size_t take = len < space ? len : space;
        memcpy(ctx->buffer + ctx->buffer_len, data, take);
        ctx->buffer_len += take;
        data += take;
        len -= take;
        if (ctx->buffer_len == 64) {
            sm3_compress(ctx, ctx->buffer);
            ctx->buffer_len = 0;
        }
    }
}

void may_sm3_final(may_sm3_ctx *ctx, uint8_t out[32]) {
    uint64_t bit_len = ctx->total_len * 8u;
    uint8_t pad = 0x80u;
    uint8_t zero = 0x00u;
    uint8_t len_buf[8];

    may_sm3_update(ctx, &pad, 1);
    while (ctx->buffer_len != 56) {
        may_sm3_update(ctx, &zero, 1);
    }
    for (int i = 0; i < 8; i++) {
        len_buf[i] = (uint8_t)(bit_len >> (56 - 8 * i));
    }
    may_sm3_update(ctx, len_buf, 8);

    for (int i = 0; i < 8; i++) {
        store_be32(out + 4 * i, ctx->state[i]);
    }
}

void may_sm3_hash(const uint8_t *data, size_t len, uint8_t out[32]) {
    may_sm3_ctx ctx;
    may_sm3_init(&ctx);
    may_sm3_update(&ctx, data, len);
    may_sm3_final(&ctx, out);
}
