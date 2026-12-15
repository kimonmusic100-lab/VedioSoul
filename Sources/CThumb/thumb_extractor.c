#include "thumb_extractor.h"

#include <stdint.h>
#include <stdlib.h>

#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/imgutils.h>
#include <libswscale/swscale.h>

struct ThumbExtractor {
  AVFormatContext *format;
  AVCodecContext *decoder;
  struct SwsContext *scaler;
  AVPacket *packet;
  AVFrame *decoded_frame;
  uint8_t *rgba_planes[4];
  int rgba_linesize[4];
  int video_stream_index;
  int target_width;
  int target_height;
};

static int clamp_even_dimension(double raw_value) {
  int rounded = (int)(raw_value + 0.5);
  rounded &= ~1;
  return rounded < 2 ? 2 : rounded;
}

static int find_primary_video_stream(const AVFormatContext *fmt) {
  for (unsigned int idx = 0; idx < fmt->nb_streams; idx++) {
    const AVStream *stream = fmt->streams[idx];
    if (!stream || !stream->codecpar) continue;
    if (stream->codecpar->codec_type != AVMEDIA_TYPE_VIDEO) continue;
    if ((stream->disposition & AV_DISPOSITION_ATTACHED_PIC) != 0) continue;
    return (int)idx;
  }
  return -1;
}

ThumbExtractor *thumb_extractor_open(const char *path, int max_width) {
  if (!path || path[0] == '\0') {
    return NULL;
  }

  ThumbExtractor *ext = (ThumbExtractor *)calloc(1, sizeof(ThumbExtractor));
  if (!ext) {
    return NULL;
  }
  ext->video_stream_index = -1;

  if (avformat_open_input(&ext->format, path, NULL, NULL) < 0) {
    goto fail;
  }
  if (avformat_find_stream_info(ext->format, NULL) < 0) {
    goto fail;
  }

  ext->video_stream_index = find_primary_video_stream(ext->format);
  if (ext->video_stream_index < 0) {
    goto fail;
  }

  AVStream *stream = ext->format->streams[ext->video_stream_index];
  const AVCodec *codec = avcodec_find_decoder(stream->codecpar->codec_id);
  if (!codec) {
    goto fail;
  }

  ext->decoder = avcodec_alloc_context3(codec);
  if (!ext->decoder) {
    goto fail;
  }
  if (avcodec_parameters_to_context(ext->decoder, stream->codecpar) < 0) {
    goto fail;
  }

  // Only keyframes are needed for timeline scrubbing previews.
  ext->decoder->skip_frame = AVDISCARD_NONKEY;
  ext->decoder->thread_count = 1;

  if (avcodec_open2(ext->decoder, codec, NULL) < 0) {
    goto fail;
  }

  const int src_w = ext->decoder->width;
  const int src_h = ext->decoder->height;
  if (src_w <= 0 || src_h <= 0) {
    goto fail;
  }

  AVRational sar = av_guess_sample_aspect_ratio(ext->format, stream, NULL);
  double display_aspect = (double)src_w / (double)src_h;
  if (sar.num > 0 && sar.den > 0) {
    display_aspect *= (double)sar.num / (double)sar.den;
  }
  if (display_aspect <= 0.01) {
    display_aspect = 16.0 / 9.0;
  }

  const int width_limit = max_width > 0 ? max_width : 240;
  const int out_w = clamp_even_dimension((double)(src_w < width_limit ? src_w : width_limit));
  const int out_h = clamp_even_dimension((double)out_w / display_aspect);

  ext->target_width = out_w;
  ext->target_height = out_h;

  ext->packet = av_packet_alloc();
  ext->decoded_frame = av_frame_alloc();
  if (!ext->packet || !ext->decoded_frame) {
    goto fail;
  }

  if (av_image_alloc(ext->rgba_planes, ext->rgba_linesize, out_w, out_h, AV_PIX_FMT_RGBA, 1) < 0) {
    goto fail;
  }

  return ext;

fail:
  thumb_extractor_close(ext);
  return NULL;
}

static int decode_next_keyframe(ThumbExtractor *ext) {
  enum {
    kMaxVideoPackets = 96,
    kMaxTotalPackets = 1024,
    kMaxPostKeyPackets = 4
  };

  int seen_keyframe = 0;
  int video_packets = 0;
  int total_packets = 0;

  while (video_packets < kMaxVideoPackets && total_packets < kMaxTotalPackets) {
    if (av_read_frame(ext->format, ext->packet) < 0) {
      break;
    }

    total_packets++;
    if (ext->packet->stream_index != ext->video_stream_index) {
      av_packet_unref(ext->packet);
      continue;
    }

    video_packets++;
    if ((ext->packet->flags & AV_PKT_FLAG_KEY) != 0) {
      seen_keyframe = 1;
    }

    const int send_err = avcodec_send_packet(ext->decoder, ext->packet);
    av_packet_unref(ext->packet);
    if (send_err < 0 && send_err != AVERROR(EAGAIN)) {
      continue;
    }

    if (avcodec_receive_frame(ext->decoder, ext->decoded_frame) == 0) {
      return 1;
    }

    if (seen_keyframe && video_packets >= kMaxPostKeyPackets) {
      break;
    }
  }

  avcodec_send_packet(ext->decoder, NULL);
  return avcodec_receive_frame(ext->decoder, ext->decoded_frame) == 0 ? 1 : 0;
}

int thumb_extractor_frame_at(ThumbExtractor *ext,
                             double seconds,
                             const uint8_t **out_rgba,
                             int *out_width,
                             int *out_height,
                             int *out_stride) {
  if (!ext || !ext->format || !ext->decoder || !out_rgba ||
      !out_width || !out_height || !out_stride) {
    return -1;
  }

  if (seconds < 0.0) {
    seconds = 0.0;
  }

  AVStream *stream = ext->format->streams[ext->video_stream_index];
  const double time_base = av_q2d(stream->time_base);
  if (time_base <= 0.0) {
    return -1;
  }

  int64_t seek_ts = (int64_t)(seconds / time_base);
  if (stream->start_time != AV_NOPTS_VALUE) {
    seek_ts += stream->start_time;
  }

  if (av_seek_frame(ext->format, ext->video_stream_index, seek_ts, AVSEEK_FLAG_BACKWARD) < 0) {
    return -1;
  }
  avcodec_flush_buffers(ext->decoder);

  if (!decode_next_keyframe(ext)) {
    return -1;
  }

  if (ext->decoded_frame->format < 0 ||
      ext->decoded_frame->width <= 0 ||
      ext->decoded_frame->height <= 0) {
    av_frame_unref(ext->decoded_frame);
    return -1;
  }

  ext->scaler = sws_getCachedContext(
    ext->scaler,
    ext->decoded_frame->width,
    ext->decoded_frame->height,
    (enum AVPixelFormat)ext->decoded_frame->format,
    ext->target_width,
    ext->target_height,
    AV_PIX_FMT_RGBA,
    SWS_BILINEAR,
    NULL,
    NULL,
    NULL
  );

  if (!ext->scaler) {
    av_frame_unref(ext->decoded_frame);
    return -1;
  }

  sws_scale(
    ext->scaler,
    (const uint8_t *const *)ext->decoded_frame->data,
    ext->decoded_frame->linesize,
    0,
    ext->decoded_frame->height,
    ext->rgba_planes,
    ext->rgba_linesize
  );

  av_frame_unref(ext->decoded_frame);

  *out_rgba = ext->rgba_planes[0];
  *out_width = ext->target_width;
  *out_height = ext->target_height;
  *out_stride = ext->rgba_linesize[0];
  return 0;
}

void thumb_extractor_close(ThumbExtractor *ext) {
  if (!ext) {
    return;
  }
  if (ext->scaler) {
    sws_freeContext(ext->scaler);
  }
  if (ext->rgba_planes[0]) {
    av_freep(&ext->rgba_planes[0]);
  }
  if (ext->decoded_frame) {
    av_frame_free(&ext->decoded_frame);
  }
  if (ext->packet) {
    av_packet_free(&ext->packet);
  }
  if (ext->decoder) {
    avcodec_free_context(&ext->decoder);
  }
  if (ext->format) {
    avformat_close_input(&ext->format);
  }
  free(ext);
}
