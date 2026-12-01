#ifndef WINVM_FB_DISPLAY_H
#define WINVM_FB_DISPLAY_H

#include <pthread.h>
#include <stdint.h>

#include "fw_cfg.h"
#include "machine.h"
#include "pcie.h"

#define HV_DISPLAY_MAX_WIDTH 2752u
#define HV_DISPLAY_MAX_HEIGHT 2064u
#define HV_DISPLAY_CURSOR_SIZE 64u

/* Linear framebuffer display supporting QEMU `ramfb` (etc/ramfb in fw_cfg, used by
   EDK2 ArmVirtQemu GOP -> winload.efi -> Windows 11 BasicDisplay.sys + DWM)
   as well as optional VBE/bochs scanout. Zero MMIO exits per pixel write! */

typedef struct HvFbDisplay {
    HvMachine *m;
    pthread_mutex_t mu;

    /* Active scanout geometry (protected by mu) */
    uint64_t fb_pa;
    const uint8_t *fb_host;
    uint32_t width;
    uint32_t height;
    uint32_t stride;
    uint32_t fourcc; /* DRM fourcc, e.g. XR24 / AR24 (32-bit BGRX) */
    int active;
    uint8_t *scanout;
    uint32_t scanout_width, scanout_height;
    uint64_t scanout_generation;
    uint8_t cursor[HV_DISPLAY_CURSOR_SIZE * HV_DISPLAY_CURSOR_SIZE * 4];
    uint8_t cursor_background[HV_DISPLAY_CURSOR_SIZE * HV_DISPLAY_CURSOR_SIZE * 4];
    uint32_t cursor_x, cursor_y, cursor_hot_x, cursor_hot_y;
    int cursor_visible;

    /* Metal presenter handle (created lazily by fb_metal.m) */
    void *metal;
} HvFbDisplay;

HvFbDisplay *hv_fb_display_create(HvMachine *m, HvFwCfg *fw_cfg);
/* Release a successful frame lock with hv_fb_display_unlock_frame.
   Generation is zero for the firmware framebuffer, whose pixels are guest-owned. */
int hv_fb_display_lock_frame(HvFbDisplay *fb, const uint8_t **pixels, uint32_t *w, uint32_t *h,
                            uint32_t *stride, uint64_t *generation);
void hv_fb_display_unlock_frame(HvFbDisplay *fb);
int hv_fb_display_set_scanout(HvFbDisplay *fb, uint32_t w, uint32_t h, const uint8_t *pixels, uint32_t stride);
void hv_fb_display_update_scanout(HvFbDisplay *fb, uint32_t x, uint32_t y, uint32_t w, uint32_t h,
                                  const uint8_t *pixels, uint32_t stride);
void hv_fb_display_clear_scanout(HvFbDisplay *fb);
void hv_fb_display_set_cursor(HvFbDisplay *fb, uint32_t x, uint32_t y,
                               uint32_t hot_x, uint32_t hot_y, const uint8_t *pixels);
void hv_fb_display_move_cursor(HvFbDisplay *fb, uint32_t x, uint32_t y);

/* Metal layer presentation & PNG screenshot helpers (implemented in devices/fb_metal.m) */
void hv_fb_metal_set_layer(HvFbDisplay *fb, void *ca_metal_layer, unsigned frame_limit);
void hv_fb_metal_set_frame_limit(HvFbDisplay *fb, unsigned frame_limit);
uint64_t hv_fb_metal_frames(HvFbDisplay *fb);
int hv_fb_save_png(HvFbDisplay *fb, const char *path);

#endif
