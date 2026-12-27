/* libsecret_shim: Linux Secret Service access for VaelShell (linux/libsecret).
 *
 * Zero CLI subprocesses and zero hard link dependency on libsecret: this
 * file includes NO libsecret headers and links only against libdl. At
 * runtime on Linux it dlopen()s "libsecret-1.so.0" (plus libglib for
 * g_error_free/g_free fallbacks) and resolves the public, NULL-terminated
 * varargs entry points with dlsym():
 *
 *   secret_password_lookup_sync(schema, cancellable, error,
 *                               "service", svc, "account", acct, NULL)
 *   secret_password_store_sync(schema, collection, label, password,
 *                               cancellable, error,
 *                               "service", svc, "account", acct, NULL)
 *   secret_password_clear_sync(schema, cancellable, error,
 *                               "service", svc, "account", acct, NULL)
 *   secret_password_free(password)
 *
 * so the shim compiles on machines without libsecret headers while
 * still talking to the real Secret Service (GNOME Keyring / KWallet)
 * whenever the library and a session daemon are present.
 *
 * The schema is the ABI-compatible static SecretSchema layout:
 *   { name, flags, attributes[32], reserved, reserved1..7 }
 * with name "org.vaelworks.vaelshell.Generic" and STRING attributes
 * "service" and "account" (type 0), terminated by a NULL name.
 *
 * Return codes (all three entry points):
 *    0  success (get: found; set: stored; delete: deleted)
 *    1  not found (get/delete)
 *   -1  generic error (daemon/operation failure)
 *   -2  libsecret unavailable (library missing or no session bus)
 *   -3  output buffer too small (get only; *out_len set to needed)
 *
 * Secret hygiene: temporary NUL-terminated copies of service, account,
 * label and password are zeroed (volatile memset) before being freed,
 * the looked-up password is copied into the caller's buffer and then
 * released with secret_password_free (falling back to g_free), and no
 * secret byte is ever copied into a diagnostic. When
 * DBUS_SESSION_BUS_ADDRESS is unset the shim returns -2 immediately
 * instead of letting libsecret autolaunch (and potentially block).
 *
 * On non-Linux targets every entry point returns -2.
 */
#define _GNU_SOURCE
#include <dlfcn.h>

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#if defined(__linux__)

/* ------------------------------------------------------------------ */
/* ABI-compatible schema types (no libsecret headers needed)           */
/* ------------------------------------------------------------------ */
typedef struct {
    const char *name;
    int32_t type; /* SECRET_SCHEMA_ATTRIBUTE_STRING = 0 */
} VshSecretAttribute;

typedef struct {
    const char *name;
    int32_t flags; /* SECRET_SCHEMA_NONE = 0 */
    VshSecretAttribute attributes[32];
    int32_t reserved;
    void *reserved1;
    void *reserved2;
    void *reserved3;
    void *reserved4;
    void *reserved5;
    void *reserved6;
    void *reserved7;
} VshSecretSchema;

typedef struct {
    uint32_t domain; /* GQuark */
    int32_t code;
    char *message;
} VshGError;

typedef void (*fn_g_free)(void *);
typedef void (*fn_g_error_free)(VshGError *);

/* The public *_sync password entry points are NULL-terminated varargs
 * functions taking (attribute_name, attribute_value) pairs. */
typedef int (*fn_password_store_sync)(const VshSecretSchema *,
                                      const char *, const char *,
                                      const char *, void *, VshGError **,
                                      ...);
typedef char *(*fn_password_lookup_sync)(const VshSecretSchema *, void *,
                                         VshGError **, ...);
typedef int (*fn_password_clear_sync)(const VshSecretSchema *, void *,
                                      VshGError **, ...);
typedef void (*fn_password_free)(char *);

static fn_g_free p_g_free;
static fn_g_error_free p_g_error_free;
static fn_password_store_sync p_password_store_sync;
static fn_password_lookup_sync p_password_lookup_sync;
static fn_password_clear_sync p_password_clear_sync;
static fn_password_free p_password_free;

static int g_loaded;

/* Transfers a dlsym result into a function-pointer slot with memcpy
 * (ISO C forbids converting directly between function pointers and
 * void * on strict compilers). */
#define VSH_RESOLVE(target, handle, name)                                \
    do {                                                                 \
        void *sym_ = (handle) != NULL ? dlsym((handle), (name)) : NULL; \
        if (sym_ == NULL) {                                              \
            sym_ = dlsym(RTLD_DEFAULT, (name));                         \
        }                                                                \
        memcpy(&(target), &sym_, sizeof(target));                        \
    } while (0)

/* Loads libsecret-1.so.0 and libglib-2.0.so.0 once per process and
 * resolves every entry point. The handles are intentionally never
 * dlclose()d: libsecret services are process-wide singletons.
 * Concurrent first calls are benign (dlopen is idempotent and every
 * racing writer stores the same pointers). Returns 1 when usable. */
static int ensure_loaded(void) {
    void *h_secret;
    void *h_glib;
    if (g_loaded) {
        return 1;
    }
    h_secret = dlopen("libsecret-1.so.0", RTLD_LAZY | RTLD_LOCAL);
    if (h_secret == NULL) {
        return 0;
    }
    h_glib = dlopen("libglib-2.0.so.0", RTLD_LAZY | RTLD_LOCAL);

    VSH_RESOLVE(p_password_store_sync, h_secret,
                "secret_password_store_sync");
    VSH_RESOLVE(p_password_lookup_sync, h_secret,
                "secret_password_lookup_sync");
    VSH_RESOLVE(p_password_clear_sync, h_secret,
                "secret_password_clear_sync");
    VSH_RESOLVE(p_password_free, h_secret, "secret_password_free");
    VSH_RESOLVE(p_g_free, h_glib, "g_free");
    VSH_RESOLVE(p_g_error_free, h_glib, "g_error_free");

    if (p_password_store_sync == NULL || p_password_lookup_sync == NULL ||
        p_password_clear_sync == NULL) {
        return 0;
    }
    g_loaded = 1;
    return 1;
}

static int session_bus_present(void) {
    const char *env = getenv("DBUS_SESSION_BUS_ADDRESS");
    return env != NULL && env[0] != '\0';
}

/* Zeroes `len` bytes at `ptr` (volatile stores, so the compiler may
 * not elide the wipe as a dead store) and frees it with free(). */
static void zero_free(void *ptr, size_t len) {
    if (ptr != NULL) {
        volatile unsigned char *vp = (volatile unsigned char *)ptr;
        size_t i;
        for (i = 0; i < len; i++) {
            vp[i] = 0;
        }
        free(ptr);
    }
}

static void zero_bytes(void *ptr, size_t len) {
    volatile unsigned char *vp = (volatile unsigned char *)ptr;
    size_t i;
    for (i = 0; i < len; i++) {
        vp[i] = 0;
    }
}

/* Copies a (ptr,len) Blood slice into a fresh NUL-terminated string.
 * Returns NULL on allocation failure or embedded NUL (the libsecret
 * varargs API is text-based, so NUL bytes cannot be represented). */
static char *dup_slice(const uint8_t *data, size_t len) {
    char *copy;
    size_t i;
    if (data == NULL && len > 0) {
        return NULL;
    }
    for (i = 0; i < len; i++) {
        if (data[i] == 0) {
            return NULL;
        }
    }
    copy = (char *)malloc(len + 1u);
    if (copy == NULL) {
        return NULL;
    }
    if (len > 0) {
        memcpy(copy, data, len);
    }
    copy[len] = '\0';
    return copy;
}

static void free_error(VshGError *err) {
    if (err != NULL && p_g_error_free != NULL) {
        p_g_error_free(err);
    }
}

static void free_password(char *password) {
    if (password == NULL) {
        return;
    }
    if (p_password_free != NULL) {
        p_password_free(password);
    } else if (p_g_free != NULL) {
        p_g_free(password);
    } else {
        free(password);
    }
}

static const VshSecretSchema k_schema = {
    "org.vaelworks.vaelshell.Generic",
    0, /* SECRET_SCHEMA_NONE */
    {{"service", 0}, {"account", 0}, {NULL, 0}},
    0,
    NULL, NULL, NULL, NULL, NULL, NULL, NULL,
};

int32_t vsh_libsecret_get(const uint8_t *svc, size_t svc_len,
                          const uint8_t *acct, size_t acct_len,
                          uint8_t *out, size_t out_cap,
                          uint64_t *out_len) {
    char *service;
    char *account;
    VshGError *error = NULL;
    char *password;
    size_t needed;

    if (out_len != NULL) {
        *out_len = 0;
    }
    if (!ensure_loaded() || !session_bus_present()) {
        return -2;
    }
    service = dup_slice(svc, svc_len);
    account = dup_slice(acct, acct_len);
    if (service == NULL || account == NULL) {
        zero_free(service, svc_len + 1u);
        zero_free(account, acct_len + 1u);
        return -1;
    }
    password = p_password_lookup_sync(&k_schema, NULL, &error,
                                      "service", service,
                                      "account", account, NULL);
    zero_free(service, svc_len + 1u);
    zero_free(account, acct_len + 1u);
    if (password == NULL) {
        /* No match (with or without an error set by libsecret). */
        free_error(error);
        return 1;
    }
    free_error(error);
    needed = strlen(password);
    if (out == NULL || needed > out_cap) {
        zero_bytes(password, needed);
        free_password(password);
        if (out_len != NULL) {
            *out_len = (uint64_t)needed;
        }
        return needed == 0 ? 0 : -3;
    }
    if (needed > 0) {
        memcpy(out, password, needed);
    }
    zero_bytes(password, needed);
    free_password(password);
    if (out_len != NULL) {
        *out_len = (uint64_t)needed;
    }
    return 0;
}

int32_t vsh_libsecret_set(const uint8_t *svc, size_t svc_len,
                          const uint8_t *acct, size_t acct_len,
                          const uint8_t *label, size_t label_len,
                          const uint8_t *pw, size_t pw_len) {
    char *service;
    char *account;
    char *lbl;
    char *password;
    VshGError *error = NULL;
    int ok;

    if (!ensure_loaded() || !session_bus_present()) {
        return -2;
    }
    service = dup_slice(svc, svc_len);
    account = dup_slice(acct, acct_len);
    lbl = dup_slice(label, label_len);
    password = dup_slice(pw, pw_len);
    if (service == NULL || account == NULL || lbl == NULL ||
        password == NULL) {
        zero_free(service, svc_len + 1u);
        zero_free(account, acct_len + 1u);
        zero_free(lbl, label_len + 1u);
        zero_free(password, pw_len + 1u);
        return -1;
    }
    /* collection NULL = Secret Service default collection. */
    ok = p_password_store_sync(&k_schema, NULL, lbl, password,
                               NULL, &error,
                               "service", service,
                               "account", account, NULL);
    zero_free(service, svc_len + 1u);
    zero_free(account, acct_len + 1u);
    zero_free(lbl, label_len + 1u);
    zero_free(password, pw_len + 1u);
    if (error != NULL) {
        free_error(error);
        return -1;
    }
    return ok != 0 ? 0 : -1;
}

int32_t vsh_libsecret_delete(const uint8_t *svc, size_t svc_len,
                             const uint8_t *acct, size_t acct_len) {
    char *service;
    char *account;
    VshGError *error = NULL;
    int cleared;

    if (!ensure_loaded() || !session_bus_present()) {
        return -2;
    }
    service = dup_slice(svc, svc_len);
    account = dup_slice(acct, acct_len);
    if (service == NULL || account == NULL) {
        zero_free(service, svc_len + 1u);
        zero_free(account, acct_len + 1u);
        return -1;
    }
    cleared = p_password_clear_sync(&k_schema, NULL, &error,
                                    "service", service,
                                    "account", account, NULL);
    zero_free(service, svc_len + 1u);
    zero_free(account, acct_len + 1u);
    if (error != NULL) {
        free_error(error);
        return cleared != 0 ? 0 : -1;
    }
    return cleared != 0 ? 0 : 1;
}

#else /* !__linux__ */

int32_t vsh_libsecret_get(const uint8_t *svc, size_t svc_len,
                          const uint8_t *acct, size_t acct_len,
                          uint8_t *out, size_t out_cap,
                          uint64_t *out_len) {
    (void)svc;
    (void)svc_len;
    (void)acct;
    (void)acct_len;
    (void)out;
    (void)out_cap;
    if (out_len != NULL) {
        *out_len = 0;
    }
    return -2;
}

int32_t vsh_libsecret_set(const uint8_t *svc, size_t svc_len,
                          const uint8_t *acct, size_t acct_len,
                          const uint8_t *label, size_t label_len,
                          const uint8_t *pw, size_t pw_len) {
    (void)svc;
    (void)svc_len;
    (void)acct;
    (void)acct_len;
    (void)label;
    (void)label_len;
    (void)pw;
    (void)pw_len;
    return -2;
}

int32_t vsh_libsecret_delete(const uint8_t *svc, size_t svc_len,
                             const uint8_t *acct, size_t acct_len) {
    (void)svc;
    (void)svc_len;
    (void)acct;
    (void)acct_len;
    return -2;
}

#endif /* __linux__ */
