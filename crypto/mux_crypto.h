
#ifndef MUX_CRYPTO_H
#define MUX_CRYPTO_H

#include <stddef.h>
#include <stdint.h>


#ifdef _WIN32
  #define MUX_API __declspec(dllexport)
#else 
  #define MUX_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
  extern "C" {
#endif 

#define MUX_X448_KEY_LEN       56u
#define MUX_SALT_LEN           32u
#define MUX_IV_LEN             16u
#define MUX_ENC_KEY_LEN        32u
#define MUX_MAC_LEN            64u
#define MUX_VERSION            0x01u
#define MUX_ENVELOPE_OVERHEAD  (1u + MUX_SALT_LEN + MUX_IV_LEN + MUX_MAC_LEN) /* 113 bytes */
#define MUX_FINGERPRINT_LEN    64u

#define MUX_ERR_OK             0
#define MUX_ERR_PARAM          (-1)
#define MUX_ERR_CRYPTO         (-2)
#define MUX_ERR_AUTH           (-3)
#define MUX_ERR_MEM            (-4)


// просит OpenSSL сгенерировать случайную пару ключей на кривой X448
// (224 бита классической стойкости, RFC 7748)    
MUX_API int mux_x448_keygen
(
  uint8_t priv_out[MUX_X448_KEY_LEN],
  uint8_t pub_out[MUX_X448_KEY_LEN]
);

// выполняет обмен Диффи-Хеллмана X448 
// (умножает наш приватный ключ на публичный ключ собеседника на кривой X448 и получает общий сырой секрет (56 байт))
MUX_API int mux_x448_derive_shared
(
  const uint8_t priv[MUX_X448_KEY_LEN],
  const uint8_t peer_pub[MUX_X448_KEY_LEN],
  uint8_t shared_out[MUX_X448_KEY_LEN]
);


// шифрует любые сырые байты (текст, JPEG, голосовое!) в бинарный конверт:
// [1B version=0x01][32B salt][16B iv][cipherText][64B HMAC-SHA512]
MUX_API int mux_encrypt
(
   const uint8_t my_priv[MUX_X448_KEY_LEN],
   const uint8_t peer_pub[MUX_X448_KEY_LEN],
   const uint8_t *aad,
   size_t aad_len, // not secret metadatas
   const uint8_t *plaintext, 
   size_t plaintext_len, 
   uint8_t *out, // output email 
   size_t out_cap, // for security of buffer overflow
   size_t *out_len
);


// проверяет подлинность конверта и расшифровывает его обратно в сырые байты
MUX_API int mux_decrypt
(
    const uint8_t my_priv[MUX_X448_KEY_LEN],
    const uint8_t peer_pub[MUX_X448_KEY_LEN],
    const uint8_t *aad,
    size_t aad_len,
    const uint8_t *envelope, // full arrived envelope (конверт)
    size_t envelope_len,
    uint8_t *out,
    size_t out_cap,
    size_t *out_len
);

// вычисляет общий «отпечаток безопасности» диалога
// (полный 512-битный SHA-512, 64 байта — 256 бит стойкости к коллизиям
MUX_API int mux_fingerprint_sha512
(
    const uint8_t pub_a[MUX_X448_KEY_LEN],
    const uint8_t pub_b[MUX_X448_KEY_LEN],
    uint8_t fp_out[MUX_FINGERPRINT_LEN] // 64byte - hash
);

// перезаписывает кусок памяти на 0 начиная с ptr
MUX_API void mux_secure_zero
(
   void *ptr,
   size_t len
);

#ifdef __cplusplus 
}
#endif 
#endif // !MUX_CRYPTO_H

