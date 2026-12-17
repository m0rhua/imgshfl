// Copyright (c) 2026 m0rhua. MIT license.
#include "ImageWriter.h"
#include "src/webp/encode.h"
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include <zlib.h>

static unsigned char *compressPNG(unsigned char *bytes, int count, int *outLength, int level) {
    uLongf capacity = compressBound(count);
    unsigned char *output = malloc(capacity);
    if (!output || compress2(output, &capacity, bytes, count, level) != Z_OK || capacity > INT_MAX) {
        free(output);
        return NULL;
    }
    *outLength = (int)capacity;
    return output;
}

#define STBI_WRITE_NO_STDIO
#define STBIW_ZLIB_COMPRESS compressPNG
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

typedef struct {
    uint8_t *data;
    size_t length, capacity;
    int failed;
} Buffer;

// Bound callback allocations even if an encoder unexpectedly produces too much data.
static void append(void *context, void *bytes, int size) {
    Buffer *out = context;
    if (out->failed || size == 0) return;
    if (!bytes || size < 0 || (size_t)size > 512u * 1024u * 1024u - out->length) {
        out->failed = 1;
        return;
    }
    size_t needed = out->length + size;
    if (needed > out->capacity) {
        size_t next = out->capacity ? 2 * out->capacity : 16384;
        if (next < needed) next = needed;
        uint8_t *grown = realloc(out->data, next);
        if (!grown) { out->failed = 1; return; }
        out->capacity = next;
        out->data = grown;
    }
    memcpy(out->data + out->length, bytes, size);
    out->length = needed;
}

uint8_t *ImageWriterEncode(ImageWriterFormat format, uint8_t *pixels, int width, int height,
                   int quality, int lossless, size_t *length) {
    if (!pixels || !length || width < 1 || height < 1 || width > 32767 || height > 32767 ||
        (size_t)width * height > 64000000 || quality < 1 || quality > 100) return NULL;
    *length = 0;
    // Core Graphics composites JPEG over white before this call. The other
    // encoders consume straight alpha, never premultiplied color channels.
    for (size_t i = 0; i < (size_t)width * height * 4; i += 4) {
        unsigned a = pixels[i + 3];
        if (a == 255 || !a) continue;
        for (int c = 0; c < 3; c++) {
            unsigned sample = (pixels[i+c] * 255u + a/2) / a;
            pixels[i+c] = sample > 255 ? 255 : (uint8_t)sample;
        }
    }
    if (format == IMAGE_WRITER_WEBP) {
        uint8_t *encoded = NULL;
        *length = lossless
            ? WebPEncodeLosslessRGBA(pixels, width, height, width * 4, &encoded)
            : WebPEncodeRGBA(pixels, width, height, width * 4, (float)quality, &encoded);
        if (!*length) { WebPFree(encoded); return NULL; }
        return encoded;
    }
    Buffer out = {0};
    int ok = 0;
    switch (format) {
        case IMAGE_WRITER_JPEG: ok = stbi_write_jpg_to_func(append, &out, width, height, 4, pixels, quality); break;
        case IMAGE_WRITER_PNG: ok = stbi_write_png_to_func(append, &out, width, height, 4, pixels, width * 4); break;
        case IMAGE_WRITER_BMP: ok = stbi_write_bmp_to_func(append, &out, width, height, 4, pixels); break;
        case IMAGE_WRITER_TGA: ok = stbi_write_tga_to_func(append, &out, width, height, 4, pixels); break;
        default: break;
    }
    if (!ok || out.failed || !out.length) { free(out.data); return NULL; }
    *length = out.length;
    return out.data;
}

void ImageWriterRelease(ImageWriterFormat format, uint8_t *bytes) {
    if (format == IMAGE_WRITER_WEBP) WebPFree(bytes);
    else free(bytes);
}
