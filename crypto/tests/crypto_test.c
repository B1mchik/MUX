#include "mux_crypto.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CHECK(cond)                                                            \
    do {                                                                       \
        if (!(cond)) {                                                         \
            fprintf(stderr, "FAIL at %s:%d: %s\n", __FILE__, __LINE__, #cond); \
            exit(1);                                                           \
        }                                                                      \
    } while (0)

int main(void)
{
    uint8_t a_priv[MUX_X448_KEY_LEN], a_pub[MUX_X448_KEY_LEN];
    uint8_t b_priv[MUX_X448_KEY_LEN], b_pub[MUX_X448_KEY_LEN];
    uint8_t c_priv[MUX_X448_KEY_LEN], c_pub[MUX_X448_KEY_LEN];
    uint8_t s_ab[MUX_X448_KEY_LEN], s_ba[MUX_X448_KEY_LEN], s_zero[MUX_X448_KEY_LEN];
    uint8_t zero_pub[MUX_X448_KEY_LEN] = {0};

    /* 1. Генерация ключей и симметрия X448 */
    CHECK(mux_x448_keygen(a_priv, a_pub) == MUX_ERR_OK);
    CHECK(mux_x448_keygen(b_priv, b_pub) == MUX_ERR_OK);
    CHECK(mux_x448_keygen(c_priv, c_pub) == MUX_ERR_OK);
    CHECK(memcmp(a_pub, b_pub, MUX_X448_KEY_LEN) != 0);

    CHECK(mux_x448_derive_shared(a_priv, b_pub, s_ab) == MUX_ERR_OK);
    CHECK(mux_x448_derive_shared(b_priv, a_pub, s_ba) == MUX_ERR_OK);
    CHECK(memcmp(s_ab, s_ba, MUX_X448_KEY_LEN) == 0);
    printf("[OK] 1. X448 keygen & symmetry\n");

    /* 2. Отказ от нулевой / слабой точки (RFC 7748 §6.2) */
    CHECK(mux_x448_derive_shared(a_priv, zero_pub, s_zero) != MUX_ERR_OK);
    printf("[OK] 2. Low-order zero point rejected\n");

    /* 3. Шифрование/расшифровка + уникальность конверта (разные salt/IV) */
    const uint8_t aad[] = "v1|alice|bob";
    const uint8_t msg[] = "\x01привет, это секретное сообщение";
    size_t msg_len = sizeof(msg) - 1u;
    uint8_t env1[256], env2[256], dec[256];
    size_t env1_len = 0, env2_len = 0, dec_len = 0;

    CHECK(mux_encrypt(a_priv, b_pub, aad, sizeof(aad) - 1u,
                      msg, msg_len, env1, sizeof(env1), &env1_len) == MUX_ERR_OK);
    CHECK(env1_len == MUX_ENVELOPE_OVERHEAD + msg_len);
    CHECK(mux_encrypt(a_priv, b_pub, aad, sizeof(aad) - 1u,
                      msg, msg_len, env2, sizeof(env2), &env2_len) == MUX_ERR_OK);
    CHECK(memcmp(env1, env2, env1_len) != 0);

    CHECK(mux_decrypt(b_priv, a_pub, aad, sizeof(aad) - 1u,
                      env1, env1_len, dec, sizeof(dec), &dec_len) == MUX_ERR_OK);
    CHECK(dec_len == msg_len && memcmp(dec, msg, msg_len) == 0);
    printf("[OK] 3. Round-trip & per-message randomness\n");

    /* 4. Переворот 1 бита в КАЖДОМ байте конверта (ver/salt/iv/ct/mac) */
    for (size_t i = 0; i < env1_len; ++i) {
        uint8_t tampered[256];
        memcpy(tampered, env1, env1_len);
        tampered[i] ^= 0x01u;
        CHECK(mux_decrypt(b_priv, a_pub, aad, sizeof(aad) - 1u,
                          tampered, env1_len, dec, sizeof(dec), &dec_len) == MUX_ERR_AUTH);
    }
    printf("[OK] 4. Bit-flip rejected on ALL %zu envelope bytes\n", env1_len);

    /* 5. Чужой получатель (Чарли) обязан получить отказ */
    CHECK(mux_decrypt(c_priv, a_pub, aad, sizeof(aad) - 1u,
                      env1, env1_len, dec, sizeof(dec), &dec_len) == MUX_ERR_AUTH);
    printf("[OK] 5. Wrong key rejected\n");

    /* 6. Подмена from/to или перенос в другой чат (AAD) */
    const uint8_t wrong_aad[] = "v1|alice|charlie";
    CHECK(mux_decrypt(b_priv, a_pub, wrong_aad, sizeof(wrong_aad) - 1u,
                      env1, env1_len, dec, sizeof(dec), &dec_len) == MUX_ERR_AUTH);
    printf("[OK] 6. AAD replay / sender spoofing rejected\n");

    /* 7. Пустое сообщение (0 байт) + слишком короткий буфер */
    uint8_t empty_env[MUX_ENVELOPE_OVERHEAD];
    size_t empty_env_len = 0;
    CHECK(mux_encrypt(a_priv, b_pub, NULL, 0, NULL, 0,
                      empty_env, sizeof(empty_env), &empty_env_len) == MUX_ERR_OK);
    CHECK(empty_env_len == MUX_ENVELOPE_OVERHEAD);
    CHECK(mux_decrypt(b_priv, a_pub, NULL, 0,
                      empty_env, empty_env_len, NULL, 0, &dec_len) == MUX_ERR_OK);
    CHECK(dec_len == 0);
    CHECK(mux_encrypt(a_priv, b_pub, NULL, 0, msg, msg_len,
                      env1, MUX_ENVELOPE_OVERHEAD, &env1_len) == MUX_ERR_MEM);
    printf("[OK] 7. Empty payload & short-buffer checks\n");

    /* 8. Большой бинарный пакет (2 МиБ — имитация фото / голосового) */
    const size_t big_len = 2u * 1024u * 1024u;
    uint8_t *big_in = malloc(big_len);
    uint8_t *big_env = malloc(big_len + MUX_ENVELOPE_OVERHEAD);
    uint8_t *big_out = malloc(big_len);
    CHECK(big_in && big_env && big_out);
    for (size_t i = 0; i < big_len; ++i) {
        big_in[i] = (uint8_t)((i * 131u) & 0xFFu);
    }
    big_in[0] = 0x02u; /* kind = image */

    size_t big_env_len = 0, big_out_len = 0;
    CHECK(mux_encrypt(a_priv, b_pub, aad, sizeof(aad) - 1u,
                      big_in, big_len, big_env, big_len + MUX_ENVELOPE_OVERHEAD,
                      &big_env_len) == MUX_ERR_OK);
    CHECK(mux_decrypt(b_priv, a_pub, aad, sizeof(aad) - 1u,
                      big_env, big_env_len, big_out, big_len,
                      &big_out_len) == MUX_ERR_OK);
    CHECK(big_out_len == big_len && memcmp(big_in, big_out, big_len) == 0);
    free(big_in);
    free(big_env);
    free(big_out);
    printf("[OK] 8. Large binary payload (2 MiB multi-chunk)\n");

    /* 9. Симметричный SHA-512 fingerprint */
    uint8_t fp_ab[MUX_FINGERPRINT_LEN], fp_ba[MUX_FINGERPRINT_LEN], fp_ac[MUX_FINGERPRINT_LEN];
    CHECK(mux_fingerprint_sha512(a_pub, b_pub, fp_ab) == MUX_ERR_OK);
    CHECK(mux_fingerprint_sha512(b_pub, a_pub, fp_ba) == MUX_ERR_OK);
    CHECK(mux_fingerprint_sha512(a_pub, c_pub, fp_ac) == MUX_ERR_OK);
    CHECK(memcmp(fp_ab, fp_ba, MUX_FINGERPRINT_LEN) == 0);
    CHECK(memcmp(fp_ab, fp_ac, MUX_FINGERPRINT_LEN) != 0);
    printf("[OK] 9. SHA-512 fingerprint symmetry\n");

    mux_secure_zero(a_priv, sizeof(a_priv));
    mux_secure_zero(b_priv, sizeof(b_priv));
    mux_secure_zero(c_priv, sizeof(c_priv));
    mux_secure_zero(s_ab, sizeof(s_ab));
    mux_secure_zero(s_ba, sizeof(s_ba));

    printf("\nALL 9 CRYPTO SECURITY TESTS PASSED!\n");
    return 0;
}
