#ifndef THUMB_EXTRACTOR_H
#define THUMB_EXTRACTOR_H

#include <stdint.h>

typedef struct ThumbExtractor ThumbExtractor;

ThumbExtractor *thumb_extractor_open(const char *path, int max_width);
int thumb_extractor_frame_at(ThumbExtractor *ext,
                             double seconds,
                             const uint8_t **out_rgba,
                             int *out_width,
                             int *out_height,
                             int *out_stride);
void thumb_extractor_close(ThumbExtractor *ext);

#endif
