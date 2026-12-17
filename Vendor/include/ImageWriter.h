#pragma once
#include <stddef.h>
#include <stdint.h>

typedef enum {
    IMAGE_WRITER_WEBP, IMAGE_WRITER_JPEG, IMAGE_WRITER_PNG, IMAGE_WRITER_BMP, IMAGE_WRITER_TGA
} ImageWriterFormat;

// Consumes a writable, tightly packed premultiplied RGBA buffer. No file access.
uint8_t *ImageWriterEncode(ImageWriterFormat format, uint8_t *pixels, int width, int height,
                   int quality, int lossless, size_t *length);
void ImageWriterRelease(ImageWriterFormat format, uint8_t *bytes);
