// Tarayıcı ile Swift arasındaki sınır. Yazılar UTF-8'dir; dönen yazıların başında 4 baytlık uzunluk durur.
#pragma once
#include <stdint.h>

#define HOST(name) __attribute__((import_module("host"), import_name(#name)))

// Kalıcı depo
HOST(read) uint8_t *_Nullable host_read(const uint8_t *_Nullable key, int32_t length);
/// `size` negatifse siler. Yazılamazsa 0.
HOST(write) int32_t host_write(const uint8_t *_Nullable key, int32_t length, const uint8_t *_Nullable value, int32_t size);
/// Satır satır anahtarlar
HOST(names) uint8_t *_Nullable host_names(void);

/// Verilen andaki saat dilimi farkı (saniye)
HOST(offset) int32_t host_offset(double seconds);

// Zamanlama: `wake` bir sonraki turda ct_run'ı, `timer` süre dolunca ct_fire'ı çağırtır.
HOST(wake) void host_wake(void);
HOST(timer) void host_timer(const void *_Nonnull job, double milliseconds);

/// Aramayı işçiye verir; cevap ct_answer ile döner.
HOST(ask) void host_ask(int32_t id, int32_t opponent, const uint8_t *_Nullable text, int32_t length);
HOST(cancel) void host_cancel(int32_t id);

/// Bir tahtada olay oldu (ses, kutlama).
HOST(event) void host_event(const uint8_t *_Nullable name, int32_t length);

// Röle. Şifreleme tarayıcıda yapılır; odanın adı ve anahtarı `secret` ile `salt`tan türetilir.
HOST(room_open) void host_room_open(int32_t id, const uint8_t *_Nullable secret, int32_t length, const uint8_t *_Nullable salt, int32_t size);
HOST(room_put) void host_room_put(int32_t id, int32_t base, const uint8_t *_Nullable data, int32_t length);
HOST(room_close) void host_room_close(int32_t id);
/// `is_new` 0 ise önceki ziyaretin kimliğiyle
HOST(lobby_open) void host_lobby_open(int32_t id, int32_t is_new);
HOST(lobby_close) void host_lobby_close(int32_t id);
