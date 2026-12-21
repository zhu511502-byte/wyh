#ifndef MAY_SM2_H
#define MAY_SM2_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// SM2 加密（C1C3C2，与 sm-crypto 的 sm2.doEncrypt(msg, pub, 1) 输出一致）。
//
// pub: 65 字节未压缩公钥 0x04 || X || Y
// 密文格式：C1 的 X(32) || Y(32)（不带 04 前缀）|| C3(32) || C2(msg_len)
// out_cap 至少为 96 + msg_len。
// 返回 0 成功；负数失败。
int may_sm2_encrypt(const uint8_t *pub, size_t pub_len,
                    const uint8_t *msg, size_t msg_len,
                    uint8_t *out, size_t out_cap, size_t *out_len);

// 固定随机数 k（32 字节大端，1 <= k < n）的测试接口。
// 返回 -2 表示 KDF 输出全零（调用方应更换 k 重试）。
int may_sm2_encrypt_with_k(const uint8_t *pub, size_t pub_len,
                           const uint8_t *msg, size_t msg_len,
                           const uint8_t k[32],
                           uint8_t *out, size_t out_cap, size_t *out_len);

#ifdef __cplusplus
}
#endif

#endif
