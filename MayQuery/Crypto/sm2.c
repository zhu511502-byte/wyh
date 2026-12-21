#include "sm2.h"
#include "sm3.h"

#include <stdlib.h>
#include <string.h>

// ---------------------------------------------------------------------------
// 256-bit unsigned integer (4 x uint64, little-endian limbs)
// ---------------------------------------------------------------------------

typedef struct {
    uint64_t w[4];
} u256;

static const char *SM2_P_HEX = "FFFFFFFEFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF00000000FFFFFFFFFFFFFFFF";
static const char *SM2_A_HEX = "FFFFFFFEFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF00000000FFFFFFFFFFFFFFFC";
static const char *SM2_B_HEX = "28E9FA9E9D9F5E344D5A9E4BCF6509A7F39789F515AB8F92DDBCBD414D940E93";
static const char *SM2_N_HEX = "FFFFFFFEFFFFFFFFFFFFFFFFFFFFFFFF7203DF6B21C6052B53BBF40939D54123";
static const char *SM2_GX_HEX = "32C4AE2C1F1981195F9904466A39C9948FE30BBFF2660BE1715A4589334C74C7";
static const char *SM2_GY_HEX = "BC3736A2F4F6779C59BDCEE36B692153D0A9877CC62A474002DF32E52139F0A0";

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int u256_from_hex(const char *hex, u256 *out) {
    if (hex == NULL || strlen(hex) != 64) return -1;
    for (int i = 0; i < 4; i++) out->w[i] = 0;
    for (int i = 0; i < 32; i++) {
        int hi = hex_val(hex[2 * i]);
        int lo = hex_val(hex[2 * i + 1]);
        if (hi < 0 || lo < 0) return -1;
        uint64_t byte = (uint64_t)((hi << 4) | lo);
        int idx = 31 - i;
        out->w[idx / 8] |= byte << ((idx % 8) * 8);
    }
    return 0;
}

static void u256_from_bytes_be(const uint8_t b[32], u256 *out) {
    for (int i = 0; i < 4; i++) out->w[i] = 0;
    for (int i = 0; i < 32; i++) {
        int idx = 31 - i;
        out->w[idx / 8] |= ((uint64_t)b[i]) << ((idx % 8) * 8);
    }
}

static void u256_to_bytes_be(const u256 *a, uint8_t out[32]) {
    for (int i = 0; i < 32; i++) {
        int idx = 31 - i;
        out[i] = (uint8_t)(a->w[idx / 8] >> ((idx % 8) * 8));
    }
}

static int u256_is_zero(const u256 *a) {
    return (a->w[0] | a->w[1] | a->w[2] | a->w[3]) == 0;
}

static int u256_cmp(const u256 *a, const u256 *b) {
    for (int i = 3; i >= 0; i--) {
        if (a->w[i] < b->w[i]) return -1;
        if (a->w[i] > b->w[i]) return 1;
    }
    return 0;
}

static int u256_add(u256 *r, const u256 *a, const u256 *b) {
    unsigned __int128 carry = 0;
    for (int i = 0; i < 4; i++) {
        unsigned __int128 sum = (unsigned __int128)a->w[i] + b->w[i] + carry;
        r->w[i] = (uint64_t)sum;
        carry = sum >> 64;
    }
    return (int)carry;
}

static void u256_sub(u256 *r, const u256 *a, const u256 *b) {
    uint64_t borrow = 0;
    for (int i = 0; i < 4; i++) {
        uint64_t ai = a->w[i];
        uint64_t bi = b->w[i];
        uint64_t t = ai - bi;
        uint64_t b1 = ai < bi;
        uint64_t ri = t - borrow;
        uint64_t b2 = t < borrow;
        r->w[i] = ri;
        borrow = b1 | b2;
    }
}

static void mod_add(u256 *r, const u256 *a, const u256 *b, const u256 *m) {
    u256 s;
    int carry = u256_add(&s, a, b);
    if (carry || u256_cmp(&s, m) >= 0) {
        u256_sub(&s, &s, m);
    }
    *r = s;
}

static void mod_sub(u256 *r, const u256 *a, const u256 *b, const u256 *m) {
    u256 d;
    if (u256_cmp(a, b) >= 0) {
        u256_sub(&d, a, b);
    } else {
        u256 t;
        u256_sub(&t, b, a);
        u256_sub(&d, m, &t);
    }
    *r = d;
}

static void u512_mul(const u256 *a, const u256 *b, uint64_t out[8]) {
    for (int i = 0; i < 8; i++) out[i] = 0;
    for (int i = 0; i < 4; i++) {
        unsigned __int128 carry = 0;
        for (int j = 0; j < 4; j++) {
            unsigned __int128 cur = (unsigned __int128)a->w[i] * b->w[j] + out[i + j] + carry;
            out[i + j] = (uint64_t)cur;
            carry = cur >> 64;
        }
        out[i + 4] = (uint64_t)carry;
    }
}

static void mod_mul(u256 *r, const u256 *a, const u256 *b, const u256 *m) {
    uint64_t prod[8];
    u512_mul(a, b, prod);

    u256 rem;
    rem.w[0] = rem.w[1] = rem.w[2] = rem.w[3] = 0;
    for (int bit = 511; bit >= 0; bit--) {
        uint64_t carry = (prod[bit / 64] >> (bit % 64)) & 1u;
        for (int i = 0; i < 4; i++) {
            uint64_t next = rem.w[i] >> 63;
            rem.w[i] = (rem.w[i] << 1) | carry;
            carry = next;
        }
        if (carry || u256_cmp(&rem, m) >= 0) {
            u256_sub(&rem, &rem, m);
        }
    }
    *r = rem;
}

static void mod_inv(u256 *r, const u256 *a, const u256 *p) {
    // Fermat: a^(p-2) mod p (p 为素数)
    u256 exp = *p;
    u256 two;
    two.w[0] = 2;
    two.w[1] = two.w[2] = two.w[3] = 0;
    u256_sub(&exp, &exp, &two);

    u256 res;
    res.w[0] = 1;
    res.w[1] = res.w[2] = res.w[3] = 0;
    u256 base = *a;
    for (int bit = 255; bit >= 0; bit--) {
        mod_mul(&res, &res, &res, p);
        if ((exp.w[bit / 64] >> (bit % 64)) & 1u) {
            mod_mul(&res, &res, &base, p);
        }
    }
    *r = res;
}

// ---------------------------------------------------------------------------
// SM2 curve and Jacobian point operations
// ---------------------------------------------------------------------------

typedef struct {
    u256 p, a, b, n, gx, gy;
} sm2_curve;

typedef struct {
    u256 x, y, z; // z == 0 表示无穷远点
} jac_point;

static int curve_init(sm2_curve *c) {
    return u256_from_hex(SM2_P_HEX, &c->p)
        || u256_from_hex(SM2_A_HEX, &c->a)
        || u256_from_hex(SM2_B_HEX, &c->b)
        || u256_from_hex(SM2_N_HEX, &c->n)
        || u256_from_hex(SM2_GX_HEX, &c->gx)
        || u256_from_hex(SM2_GY_HEX, &c->gy);
}

static void point_set_infinity(jac_point *p) {
    p->x.w[0] = p->x.w[1] = p->x.w[2] = p->x.w[3] = 0;
    p->y = p->x;
    p->z = p->x;
}

static void point_double(jac_point *r, const jac_point *p, const sm2_curve *c) {
    if (u256_is_zero(&p->z) || u256_is_zero(&p->y)) {
        point_set_infinity(r);
        return;
    }
    u256 y2, x2, z2, z4, s, t, m, x3, y3, z3, y4;
    mod_mul(&y2, &p->y, &p->y, &c->p);
    mod_mul(&x2, &p->x, &p->x, &c->p);
    mod_mul(&z2, &p->z, &p->z, &c->p);
    mod_mul(&z4, &z2, &z2, &c->p);

    // S = 4 * X * Y^2
    mod_mul(&s, &p->x, &y2, &c->p);
    mod_add(&s, &s, &s, &c->p);
    mod_add(&s, &s, &s, &c->p);

    // M = 3 * X^2 + a * Z^4
    mod_mul(&t, &c->a, &z4, &c->p);
    mod_add(&m, &x2, &x2, &c->p);
    mod_add(&m, &m, &x2, &c->p);
    mod_add(&m, &m, &t, &c->p);

    // X3 = M^2 - 2S
    mod_mul(&x3, &m, &m, &c->p);
    mod_sub(&x3, &x3, &s, &c->p);
    mod_sub(&x3, &x3, &s, &c->p);

    // Y3 = M * (S - X3) - 8 * Y^4
    mod_sub(&t, &s, &x3, &c->p);
    mod_mul(&y3, &m, &t, &c->p);
    mod_mul(&y4, &y2, &y2, &c->p);
    mod_add(&y4, &y4, &y4, &c->p);
    mod_add(&y4, &y4, &y4, &c->p);
    mod_add(&y4, &y4, &y4, &c->p);
    mod_sub(&y3, &y3, &y4, &c->p);

    // Z3 = 2 * Y * Z
    mod_mul(&z3, &p->y, &p->z, &c->p);
    mod_add(&z3, &z3, &z3, &c->p);

    r->x = x3;
    r->y = y3;
    r->z = z3;
}

static void point_add(jac_point *r, const jac_point *p, const jac_point *q, const sm2_curve *c) {
    if (u256_is_zero(&p->z)) {
        *r = *q;
        return;
    }
    if (u256_is_zero(&q->z)) {
        *r = *p;
        return;
    }

    u256 z1z1, z2z2, u1, u2, s1, s2, h, rr, hh, hhh, v, x3, y3, z3, tmp;
    mod_mul(&z1z1, &p->z, &p->z, &c->p);
    mod_mul(&z2z2, &q->z, &q->z, &c->p);
    mod_mul(&u1, &p->x, &z2z2, &c->p);
    mod_mul(&u2, &q->x, &z1z1, &c->p);

    mod_mul(&tmp, &q->z, &z2z2, &c->p);
    mod_mul(&s1, &p->y, &tmp, &c->p);
    mod_mul(&tmp, &p->z, &z1z1, &c->p);
    mod_mul(&s2, &q->y, &tmp, &c->p);

    mod_sub(&h, &u2, &u1, &c->p);
    mod_sub(&rr, &s2, &s1, &c->p);

    if (u256_is_zero(&h)) {
        if (u256_is_zero(&rr)) {
            point_double(r, p, c);
        } else {
            point_set_infinity(r);
        }
        return;
    }

    mod_mul(&hh, &h, &h, &c->p);
    mod_mul(&hhh, &h, &hh, &c->p);
    mod_mul(&v, &u1, &hh, &c->p);

    // X3 = R^2 - HHH - 2V
    mod_mul(&x3, &rr, &rr, &c->p);
    mod_sub(&x3, &x3, &hhh, &c->p);
    mod_sub(&x3, &x3, &v, &c->p);
    mod_sub(&x3, &x3, &v, &c->p);

    // Y3 = R * (V - X3) - S1 * HHH
    mod_sub(&tmp, &v, &x3, &c->p);
    mod_mul(&y3, &rr, &tmp, &c->p);
    mod_mul(&tmp, &s1, &hhh, &c->p);
    mod_sub(&y3, &y3, &tmp, &c->p);

    // Z3 = H * Z1 * Z2
    mod_mul(&tmp, &p->z, &q->z, &c->p);
    mod_mul(&z3, &h, &tmp, &c->p);

    r->x = x3;
    r->y = y3;
    r->z = z3;
}

static void scalar_mul(jac_point *r, const u256 *k, const u256 *px, const u256 *py, const sm2_curve *c) {
    jac_point base, res;
    base.x = *px;
    base.y = *py;
    base.z.w[0] = 1;
    base.z.w[1] = base.z.w[2] = base.z.w[3] = 0;
    point_set_infinity(&res);

    for (int bit = 255; bit >= 0; bit--) {
        point_double(&res, &res, c);
        if ((k->w[bit / 64] >> (bit % 64)) & 1u) {
            point_add(&res, &res, &base, c);
        }
    }
    *r = res;
}

static int jac_to_affine(u256 *x, u256 *y, const jac_point *p, const sm2_curve *c) {
    if (u256_is_zero(&p->z)) return -1;
    u256 zinv, zinv2, zinv3;
    mod_inv(&zinv, &p->z, &c->p);
    mod_mul(&zinv2, &zinv, &zinv, &c->p);
    mod_mul(&zinv3, &zinv2, &zinv, &c->p);
    mod_mul(x, &p->x, &zinv2, &c->p);
    mod_mul(y, &p->y, &zinv3, &c->p);
    return 0;
}

static int parse_public_key(const uint8_t *pub, size_t len, u256 *x, u256 *y, const sm2_curve *c) {
    if (pub == NULL || len != 65 || pub[0] != 0x04) return -1;
    u256_from_bytes_be(pub + 1, x);
    u256_from_bytes_be(pub + 33, y);
    if (u256_cmp(x, &c->p) >= 0 || u256_cmp(y, &c->p) >= 0) return -1;

    // y^2 == x^3 + a*x + b (mod p)
    u256 lhs, x2, x3, ax, rhs;
    mod_mul(&lhs, y, y, &c->p);
    mod_mul(&x2, x, x, &c->p);
    mod_mul(&x3, &x2, x, &c->p);
    mod_mul(&ax, &c->a, x, &c->p);
    mod_add(&rhs, &x3, &ax, &c->p);
    mod_add(&rhs, &rhs, &c->b, &c->p);
    return u256_cmp(&lhs, &rhs) == 0 ? 0 : -1;
}

// ---------------------------------------------------------------------------
// KDF and encryption
// ---------------------------------------------------------------------------

static void sm2_kdf(const uint8_t z[64], uint8_t *out, size_t klen) {
    uint32_t ct = 1;
    size_t offset = 0;
    while (offset < klen) {
        uint8_t input[68];
        uint8_t hash[32];
        memcpy(input, z, 64);
        input[64] = (uint8_t)(ct >> 24);
        input[65] = (uint8_t)(ct >> 16);
        input[66] = (uint8_t)(ct >> 8);
        input[67] = (uint8_t)(ct);
        may_sm3_hash(input, 68, hash);
        size_t take = (klen - offset) < 32 ? (klen - offset) : 32;
        memcpy(out + offset, hash, take);
        offset += take;
        ct++;
    }
}

static int is_all_zero(const uint8_t *p, size_t n) {
    uint8_t acc = 0;
    for (size_t i = 0; i < n; i++) acc |= p[i];
    return acc == 0;
}

int may_sm2_encrypt_with_k(const uint8_t *pub, size_t pub_len,
                           const uint8_t *msg, size_t msg_len,
                           const uint8_t k[32],
                           uint8_t *out, size_t out_cap, size_t *out_len) {
    if (out_len == NULL) return -1;
    *out_len = 0;
    if (pub == NULL || out == NULL || k == NULL) return -1;
    if (msg_len > 0 && msg == NULL) return -1;
    if (out_cap < 96 || out_cap - 96 < msg_len) return -1;

    sm2_curve c;
    if (curve_init(&c) != 0) return -1;

    u256 px, py;
    if (parse_public_key(pub, pub_len, &px, &py, &c) != 0) return -1;

    u256 kk;
    u256_from_bytes_be(k, &kk);
    if (u256_is_zero(&kk) || u256_cmp(&kk, &c.n) >= 0) return -1;

    // C1 = [k]G
    jac_point c1j;
    scalar_mul(&c1j, &kk, &c.gx, &c.gy, &c);
    u256 c1x, c1y;
    if (jac_to_affine(&c1x, &c1y, &c1j, &c) != 0) return -1;

    // [k]PB = (x2, y2)
    jac_point sj;
    scalar_mul(&sj, &kk, &px, &py, &c);
    u256 x2, y2;
    if (jac_to_affine(&x2, &y2, &sj, &c) != 0) return -1;

    uint8_t x2b[32], y2b[32];
    u256_to_bytes_be(&x2, x2b);
    u256_to_bytes_be(&y2, y2b);

    uint8_t *t = NULL;
    if (msg_len > 0) {
        t = (uint8_t *)malloc(msg_len);
        if (t == NULL) return -1;
        uint8_t z[64];
        memcpy(z, x2b, 32);
        memcpy(z + 32, y2b, 32);
        sm2_kdf(z, t, msg_len);
        if (is_all_zero(t, msg_len)) {
            free(t);
            return -2;
        }
    }

    // C3 = SM3(x2 || M || y2)
    uint8_t c3[32];
    may_sm3_ctx ctx;
    may_sm3_init(&ctx);
    may_sm3_update(&ctx, x2b, 32);
    if (msg_len > 0) may_sm3_update(&ctx, msg, msg_len);
    may_sm3_update(&ctx, y2b, 32);
    may_sm3_final(&ctx, c3);

    uint8_t c1xb[32], c1yb[32];
    u256_to_bytes_be(&c1x, c1xb);
    u256_to_bytes_be(&c1y, c1yb);
    memcpy(out, c1xb, 32);
    memcpy(out + 32, c1yb, 32);
    memcpy(out + 64, c3, 32);
    for (size_t i = 0; i < msg_len; i++) {
        out[96 + i] = (uint8_t)(msg[i] ^ t[i]);
    }
    *out_len = 96 + msg_len;
    free(t);
    return 0;
}

int may_sm2_encrypt(const uint8_t *pub, size_t pub_len,
                    const uint8_t *msg, size_t msg_len,
                    uint8_t *out, size_t out_cap, size_t *out_len) {
    if (out_len == NULL) return -1;
    *out_len = 0;
    if (pub == NULL || out == NULL) return -1;
    if (msg_len > 0 && msg == NULL) return -1;
    if (out_cap < 96 || out_cap - 96 < msg_len) return -1;

    sm2_curve c;
    if (curve_init(&c) != 0) return -1;
    u256 px, py;
    if (parse_public_key(pub, pub_len, &px, &py, &c) != 0) return -1;

    for (int attempt = 0; attempt < 128; attempt++) {
        uint8_t kb[32];
        arc4random_buf(kb, sizeof(kb));
        u256 kk;
        u256_from_bytes_be(kb, &kk);
        if (u256_is_zero(&kk) || u256_cmp(&kk, &c.n) >= 0) continue;
        int rc = may_sm2_encrypt_with_k(pub, pub_len, msg, msg_len, kb, out, out_cap, out_len);
        if (rc == -2) continue;
        return rc;
    }
    return -1;
}
