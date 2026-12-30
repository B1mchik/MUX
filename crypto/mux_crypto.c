#include "mux_crypto.h"

#include <limits.h>
#include <openssl/core_names.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/kdf.h>
#include <openssl/params.h>
#include <openssl/rand.h>
#include <string.h>

#define MUX_CHUNK_SIZE (1u << 20) /* 1 MiB chunk limit for EVP int lengths */

static void write_be64(uint8_t out[8], uint64_t v)
{
    for (int i = 7; i >= 0; --i) {
        out[i] = (uint8_t)(v & 0xFFu);
        v >>= 8;
    }
}

void mux_secure_zero(void *ptr, size_t len)
{
    if (ptr != NULL && len > 0) {
        OPENSSL_cleanse(ptr, len);
    }
}

int mux_x448_keygen(
    uint8_t priv_out[MUX_X448_KEY_LEN],
    uint8_t pub_out[MUX_X448_KEY_LEN])
{
    if (priv_out == NULL || pub_out == NULL) {
        return MUX_ERR_PARAM;
    }

    int ret = MUX_ERR_CRYPTO;
    EVP_PKEY_CTX *ctx = NULL;
    EVP_PKEY *pkey = NULL;
    size_t priv_len = MUX_X448_KEY_LEN;
    size_t pub_len = MUX_X448_KEY_LEN;

    ctx = EVP_PKEY_CTX_new_id(EVP_PKEY_X448, NULL);
    if (ctx == NULL) {
        goto cleanup;
    }

    if (EVP_PKEY_keygen_init(ctx) != 1 || EVP_PKEY_keygen(ctx, &pkey) != 1) {
        goto cleanup;
    }

    if (EVP_PKEY_get_raw_private_key(pkey, priv_out, &priv_len) != 1 ||
        priv_len != MUX_X448_KEY_LEN) {
        goto cleanup;
    }

    if (EVP_PKEY_get_raw_public_key(pkey, pub_out, &pub_len) != 1 ||
        pub_len != MUX_X448_KEY_LEN) {
        goto cleanup;
    }

    ret = MUX_ERR_OK;

cleanup:
    if (ret != MUX_ERR_OK) {
        OPENSSL_cleanse(priv_out, MUX_X448_KEY_LEN);
        OPENSSL_cleanse(pub_out, MUX_X448_KEY_LEN);
    }
    EVP_PKEY_free(pkey);
    EVP_PKEY_CTX_free(ctx);
    return ret;
}

int mux_x448_derive_shared(
    const uint8_t priv[MUX_X448_KEY_LEN],
    const uint8_t peer_pub[MUX_X448_KEY_LEN],
    uint8_t shared_out[MUX_X448_KEY_LEN])
{
    if (priv == NULL || peer_pub == NULL || shared_out == NULL) {
        return MUX_ERR_PARAM;
    }

    int ret = MUX_ERR_CRYPTO;
    EVP_PKEY *my_key = NULL;
    EVP_PKEY *remote_key = NULL;
    EVP_PKEY_CTX *ctx = NULL;
    size_t secret_len = MUX_X448_KEY_LEN;
    uint8_t acc = 0;

    my_key = EVP_PKEY_new_raw_private_key(
        EVP_PKEY_X448, NULL, priv, MUX_X448_KEY_LEN);
    remote_key = EVP_PKEY_new_raw_public_key(
        EVP_PKEY_X448, NULL, peer_pub, MUX_X448_KEY_LEN);
    if (my_key == NULL || remote_key == NULL) {
        goto cleanup;
    }

    ctx = EVP_PKEY_CTX_new(my_key, NULL);
    if (ctx == NULL) {
        goto cleanup;
    }

    if (EVP_PKEY_derive_init(ctx) != 1 ||
        EVP_PKEY_derive_set_peer(ctx, remote_key) != 1 ||
        EVP_PKEY_derive(ctx, shared_out, &secret_len) != 1 ||
        secret_len != MUX_X448_KEY_LEN) {
        goto cleanup;
    }

    /* RFC 7748 section 6.2: reject all-zero shared secret (constant-time). */
    for (size_t i = 0; i < MUX_X448_KEY_LEN; ++i) {
        acc |= shared_out[i];
    }
    if (acc == 0) {
        goto cleanup;
    }

    ret = MUX_ERR_OK;

cleanup:
    if (ret != MUX_ERR_OK) {
        OPENSSL_cleanse(shared_out, MUX_X448_KEY_LEN);
    }
    EVP_PKEY_CTX_free(ctx);
    EVP_PKEY_free(remote_key);
    EVP_PKEY_free(my_key);
    return ret;
}

/* Derive per-message enc_key (32B) and mac_key (64B) via HKDF-SHA512. */
static int derive_msg_keys(
    const uint8_t shared[MUX_X448_KEY_LEN],
    const uint8_t salt[MUX_SALT_LEN],
    uint8_t enc_key[MUX_ENC_KEY_LEN],
    uint8_t mac_key[MUX_MAC_LEN])
{
    int ret = MUX_ERR_CRYPTO;
    EVP_KDF *kdf = NULL;
    EVP_KDF_CTX *kctx = NULL;
    uint8_t shared_copy[MUX_X448_KEY_LEN];
    uint8_t salt_copy[MUX_SALT_LEN];
    uint8_t info[] = "mux-e2ee-v2-keys";
    char digest[] = "SHA512";
    uint8_t okm[MUX_ENC_KEY_LEN + MUX_MAC_LEN];

    memcpy(shared_copy, shared, sizeof(shared_copy));
    memcpy(salt_copy, salt, sizeof(salt_copy));

    kdf = EVP_KDF_fetch(NULL, "HKDF", NULL);
    if (kdf == NULL) {
        goto cleanup;
    }
    kctx = EVP_KDF_CTX_new(kdf);
    if (kctx == NULL) {
        goto cleanup;
    }

    OSSL_PARAM params[5];
    params[0] = OSSL_PARAM_construct_utf8_string(
        OSSL_KDF_PARAM_DIGEST, digest, 0);
    params[1] = OSSL_PARAM_construct_octet_string(
        OSSL_KDF_PARAM_KEY, shared_copy, sizeof(shared_copy));
    params[2] = OSSL_PARAM_construct_octet_string(
        OSSL_KDF_PARAM_SALT, salt_copy, sizeof(salt_copy));
    params[3] = OSSL_PARAM_construct_octet_string(
        OSSL_KDF_PARAM_INFO, info, sizeof(info) - 1u);
    params[4] = OSSL_PARAM_construct_end();

    if (EVP_KDF_derive(kctx, okm, sizeof(okm), params) != 1) {
        goto cleanup;
    }

    memcpy(enc_key, okm, MUX_ENC_KEY_LEN);
    memcpy(mac_key, okm + MUX_ENC_KEY_LEN, MUX_MAC_LEN);
    ret = MUX_ERR_OK;

cleanup:
    OPENSSL_cleanse(okm, sizeof(okm));
    OPENSSL_cleanse(shared_copy, sizeof(shared_copy));
    OPENSSL_cleanse(salt_copy, sizeof(salt_copy));
    EVP_KDF_CTX_free(kctx);
    EVP_KDF_free(kdf);
    return ret;
}

/* Length-prefixed HMAC-SHA512 over header + AAD + ciphertext. */
static int compute_mac(
    const uint8_t mac_key[MUX_MAC_LEN],
    uint8_t version,
    const uint8_t salt[MUX_SALT_LEN],
    const uint8_t iv[MUX_IV_LEN],
    const uint8_t *aad,
    size_t aad_len,
    const uint8_t *ct,
    size_t ct_len,
    uint8_t mac_out[MUX_MAC_LEN])
{
    int ret = MUX_ERR_CRYPTO;
    EVP_MAC *mac = NULL;
    EVP_MAC_CTX *mctx = NULL;
    char digest[] = "SHA512";
    static const uint8_t domain[] = "mux-mac-v1";
    uint8_t len_be[8];
    size_t out_len = 0;

    mac = EVP_MAC_fetch(NULL, "HMAC", NULL);
    if (mac == NULL) {
        goto cleanup;
    }
    mctx = EVP_MAC_CTX_new(mac);
    if (mctx == NULL) {
        goto cleanup;
    }

    OSSL_PARAM params[2];
    params[0] = OSSL_PARAM_construct_utf8_string(
        OSSL_MAC_PARAM_DIGEST, digest, 0);
    params[1] = OSSL_PARAM_construct_end();

    if (EVP_MAC_init(mctx, mac_key, MUX_MAC_LEN, params) != 1) {
        goto cleanup;
    }
    if (EVP_MAC_update(mctx, domain, sizeof(domain) - 1u) != 1 ||
        EVP_MAC_update(mctx, &version, 1u) != 1 ||
        EVP_MAC_update(mctx, salt, MUX_SALT_LEN) != 1 ||
        EVP_MAC_update(mctx, iv, MUX_IV_LEN) != 1) {
        goto cleanup;
    }

    write_be64(len_be, (uint64_t)aad_len);
    if (EVP_MAC_update(mctx, len_be, sizeof(len_be)) != 1) {
        goto cleanup;
    }
    if (aad_len > 0 && EVP_MAC_update(mctx, aad, aad_len) != 1) {
        goto cleanup;
    }

    write_be64(len_be, (uint64_t)ct_len);
    if (EVP_MAC_update(mctx, len_be, sizeof(len_be)) != 1) {
        goto cleanup;
    }
    if (ct_len > 0 && EVP_MAC_update(mctx, ct, ct_len) != 1) {
        goto cleanup;
    }

    if (EVP_MAC_final(mctx, mac_out, &out_len, MUX_MAC_LEN) != 1 ||
        out_len != MUX_MAC_LEN) {
        goto cleanup;
    }

    ret = MUX_ERR_OK;

cleanup:
    EVP_MAC_CTX_free(mctx);
    EVP_MAC_free(mac);
    return ret;
}

static int aes256_ctr_crypt(
    int encrypt,
    const uint8_t key[MUX_ENC_KEY_LEN],
    const uint8_t iv[MUX_IV_LEN],
    const uint8_t *in,
    size_t len,
    uint8_t *out)
{
    if (len == 0) {
        return MUX_ERR_OK;
    }

    int ret = MUX_ERR_CRYPTO;
    EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
    size_t offset = 0;
    size_t produced = 0;
    int chunk_out = 0;

    if (ctx == NULL) {
        goto cleanup;
    }

    if (EVP_CipherInit_ex(ctx, EVP_aes_256_ctr(), NULL, key, iv, encrypt) != 1) {
        goto cleanup;
    }

    while (offset < len) {
        size_t rem = len - offset;
        size_t chunk = rem > MUX_CHUNK_SIZE ? MUX_CHUNK_SIZE : rem;
        chunk_out = 0;
        if (EVP_CipherUpdate(ctx, out + produced, &chunk_out,
                             in + offset, (int)chunk) != 1 ||
            chunk_out < 0) {
            goto cleanup;
        }
        offset += chunk;
        produced += (size_t)chunk_out;
    }

    chunk_out = 0;
    if (EVP_CipherFinal_ex(ctx, out + produced, &chunk_out) != 1 ||
        chunk_out < 0) {
        goto cleanup;
    }
    produced += (size_t)chunk_out;

    if (produced != len) {
        goto cleanup;
    }

    ret = MUX_ERR_OK;

cleanup:
    EVP_CIPHER_CTX_free(ctx);
    return ret;
}

int mux_encrypt(
    const uint8_t my_priv[MUX_X448_KEY_LEN],
    const uint8_t peer_pub[MUX_X448_KEY_LEN],
    const uint8_t *aad,
    size_t aad_len,
    const uint8_t *plaintext,
    size_t plaintext_len,
    uint8_t *out,
    size_t out_cap,
    size_t *out_len)
{
    if (my_priv == NULL || peer_pub == NULL || out == NULL || out_len == NULL) {
        return MUX_ERR_PARAM;
    }
    if ((plaintext_len > 0 && plaintext == NULL) ||
        (aad_len > 0 && aad == NULL)) {
        return MUX_ERR_PARAM;
    }
    if (plaintext_len > SIZE_MAX - MUX_ENVELOPE_OVERHEAD) {
        return MUX_ERR_PARAM;
    }

    size_t needed = MUX_ENVELOPE_OVERHEAD + plaintext_len;
    if (out_cap < needed) {
        return MUX_ERR_MEM;
    }

    int ret = MUX_ERR_CRYPTO;
    uint8_t shared[MUX_X448_KEY_LEN];
    uint8_t enc_key[MUX_ENC_KEY_LEN];
    uint8_t mac_key[MUX_MAC_LEN];
    uint8_t *salt = out + 1u;
    uint8_t *iv = out + 1u + MUX_SALT_LEN;
    uint8_t *ct = out + 1u + MUX_SALT_LEN + MUX_IV_LEN;
    uint8_t *mac = ct + plaintext_len;

    if (mux_x448_derive_shared(my_priv, peer_pub, shared) != MUX_ERR_OK) {
        goto cleanup;
    }

    if (RAND_bytes(salt, (int)MUX_SALT_LEN) != 1 ||
        RAND_bytes(iv, (int)MUX_IV_LEN) != 1) {
        goto cleanup;
    }

    if (derive_msg_keys(shared, salt, enc_key, mac_key) != MUX_ERR_OK) {
        goto cleanup;
    }

    out[0] = (uint8_t)MUX_VERSION;

    if (aes256_ctr_crypt(1, enc_key, iv, plaintext, plaintext_len, ct) != MUX_ERR_OK) {
        goto cleanup;
    }

    if (compute_mac(mac_key, (uint8_t)MUX_VERSION, salt, iv,
                    aad, aad_len, ct, plaintext_len, mac) != MUX_ERR_OK) {
        goto cleanup;
    }

    *out_len = needed;
    ret = MUX_ERR_OK;

cleanup:
    if (ret != MUX_ERR_OK) {
        OPENSSL_cleanse(out, needed);
        *out_len = 0;
    }
    OPENSSL_cleanse(shared, sizeof(shared));
    OPENSSL_cleanse(enc_key, sizeof(enc_key));
    OPENSSL_cleanse(mac_key, sizeof(mac_key));
    return ret;
}

int mux_decrypt(
    const uint8_t my_priv[MUX_X448_KEY_LEN],
    const uint8_t peer_pub[MUX_X448_KEY_LEN],
    const uint8_t *aad,
    size_t aad_len,
    const uint8_t *envelope,
    size_t envelope_len,
    uint8_t *out,
    size_t out_cap,
    size_t *out_len)
{
    if (my_priv == NULL || peer_pub == NULL || envelope == NULL || out_len == NULL) {
        return MUX_ERR_PARAM;
    }
    if (aad_len > 0 && aad == NULL) {
        return MUX_ERR_PARAM;
    }
    if (envelope_len < MUX_ENVELOPE_OVERHEAD || envelope[0] != (uint8_t)MUX_VERSION) {
        return MUX_ERR_AUTH;
    }

    size_t ct_len = envelope_len - MUX_ENVELOPE_OVERHEAD;
    if (ct_len > 0 && out == NULL) {
        return MUX_ERR_PARAM;
    }
    if (out_cap < ct_len) {
        return MUX_ERR_MEM;
    }

    int ret = MUX_ERR_CRYPTO;
    uint8_t shared[MUX_X448_KEY_LEN];
    uint8_t enc_key[MUX_ENC_KEY_LEN];
    uint8_t mac_key[MUX_MAC_LEN];
    uint8_t expected_mac[MUX_MAC_LEN];
    const uint8_t *salt = envelope + 1u;
    const uint8_t *iv = envelope + 1u + MUX_SALT_LEN;
    const uint8_t *ct = envelope + 1u + MUX_SALT_LEN + MUX_IV_LEN;
    const uint8_t *got_mac = ct + ct_len;

    if (mux_x448_derive_shared(my_priv, peer_pub, shared) != MUX_ERR_OK) {
        goto cleanup;
    }

    if (derive_msg_keys(shared, salt, enc_key, mac_key) != MUX_ERR_OK) {
        goto cleanup;
    }

    if (compute_mac(mac_key, envelope[0], salt, iv,
                    aad, aad_len, ct, ct_len, expected_mac) != MUX_ERR_OK) {
        goto cleanup;
    }

    /* Constant-time MAC check BEFORE decrypting a single byte. */
    if (CRYPTO_memcmp(expected_mac, got_mac, MUX_MAC_LEN) != 0) {
        ret = MUX_ERR_AUTH;
        goto cleanup;
    }

    if (aes256_ctr_crypt(0, enc_key, iv, ct, ct_len, out) != MUX_ERR_OK) {
        goto cleanup;
    }

    *out_len = ct_len;
    ret = MUX_ERR_OK;

cleanup:
    if (ret != MUX_ERR_OK) {
        if (out != NULL && ct_len > 0) {
            OPENSSL_cleanse(out, ct_len);
        }
        *out_len = 0;
    }
    OPENSSL_cleanse(expected_mac, sizeof(expected_mac));
    OPENSSL_cleanse(shared, sizeof(shared));
    OPENSSL_cleanse(enc_key, sizeof(enc_key));
    OPENSSL_cleanse(mac_key, sizeof(mac_key));
    return ret;
}

int mux_fingerprint_sha512(
    const uint8_t pub_a[MUX_X448_KEY_LEN],
    const uint8_t pub_b[MUX_X448_KEY_LEN],
    uint8_t fp_out[MUX_FINGERPRINT_LEN])
{
    if (pub_a == NULL || pub_b == NULL || fp_out == NULL) {
        return MUX_ERR_PARAM;
    }

    uint8_t combined[MUX_X448_KEY_LEN * 2u];
    if (memcmp(pub_a, pub_b, MUX_X448_KEY_LEN) <= 0) {
        memcpy(combined, pub_a, MUX_X448_KEY_LEN);
        memcpy(combined + MUX_X448_KEY_LEN, pub_b, MUX_X448_KEY_LEN);
    } else {
        memcpy(combined, pub_b, MUX_X448_KEY_LEN);
        memcpy(combined + MUX_X448_KEY_LEN, pub_a, MUX_X448_KEY_LEN);
    }

    unsigned int md_len = 0;
    if (EVP_Digest(combined, sizeof(combined), fp_out, &md_len,
                   EVP_sha512(), NULL) != 1 ||
        md_len != MUX_FINGERPRINT_LEN) {
        return MUX_ERR_CRYPTO;
    }

    return MUX_ERR_OK;
}
