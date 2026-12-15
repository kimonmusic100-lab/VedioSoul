#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_ROOT="${ROOT_DIR}/.build/deps-build"
SRC_DIR="${BUILD_ROOT}/src"
TOOLS_DIR="${ROOT_DIR}/.build/deps-tools"
STAGE_DIR="${ROOT_DIR}/.build/deps-stage"
LIB_DIR="${ROOT_DIR}/deps/lib"
MPV_HEADER_DIR="${ROOT_DIR}/Sources/CMPV/mpv"
FFMPEG_HEADER_DIR="${ROOT_DIR}/Sources/CThumb/ffmpeg_include"
NCPU="$(sysctl -n hw.ncpu)"

export MACOSX_DEPLOYMENT_TARGET="14.0"
SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export SDKROOT

# Auto-detect macOS system HTTP/HTTPS proxy for curl & pip when not already exported.
if [[ -z "${https_proxy:-}" && -z "${HTTPS_PROXY:-}" ]]; then
  PROXY_URL="$(scutil --proxy | python3 -c '
import sys, re
txt = sys.stdin.read()
for en, hp, port in [("HTTPSEnable", "HTTPSProxy", "HTTPSPort"), ("HTTPEnable", "HTTPProxy", "HTTPPort")]:
    if re.search(rf"{en}\s*:\s*1", txt):
        m1 = re.search(rf"{hp}\s*:\s*(\S+)", txt)
        m2 = re.search(rf"{port}\s*:\s*(\d+)", txt)
        if m1 and m2:
            print(f"http://{m1.group(1)}:{m2.group(1)}")
            break
' || true)"
  if [[ -n "${PROXY_URL}" ]]; then
    export http_proxy="${PROXY_URL}"
    export https_proxy="${PROXY_URL}"
  fi
fi

mkdir -p "${SRC_DIR}" "${TOOLS_DIR}/bin" "${STAGE_DIR}/lib/pkgconfig" "${STAGE_DIR}/include" "${LIB_DIR}"

export PATH="${TOOLS_DIR}/bin:${TOOLS_DIR}/venv/bin:${PATH}"
export PKG_CONFIG_PATH="${STAGE_DIR}/lib/pkgconfig"
export PKG_CONFIG_LIBDIR="${STAGE_DIR}/lib/pkgconfig"
export CFLAGS="-arch arm64 -mmacosx-version-min=14.0 -Os -fno-common -fPIC -I${STAGE_DIR}/include"
export CXXFLAGS="-arch arm64 -mmacosx-version-min=14.0 -Os -fno-common -fPIC -I${STAGE_DIR}/include"
export LDFLAGS="-arch arm64 -mmacosx-version-min=14.0 -Wl,-headerpad_max_install_names -L${STAGE_DIR}/lib"

download_and_extract() {
  local name="$1"
  local url="$2"
  local tarball="${SRC_DIR}/$(basename "${url}")"
  local stamp="${SRC_DIR}/.${name}.extracted"
  if [[ ! -f "${tarball}" ]]; then
    echo "==> Downloading ${name}..."
    rm -f "${tarball}.tmp"
    curl -fsSL --connect-timeout 15 --speed-limit 10240 --speed-time 20 --retry 3 "${url}" -o "${tarball}.tmp"
    mv "${tarball}.tmp" "${tarball}"
  fi
  if [[ ! -f "${stamp}" ]]; then
    rm -rf "${SRC_DIR:?}/${name}"
    mkdir -p "${SRC_DIR}/${name}"
    tar -xf "${tarball}" -C "${SRC_DIR}/${name}" --strip-components=1
    touch "${stamp}"
  fi
}

mark_done() {
  touch "${STAGE_DIR}/.$1.done"
}

is_done() {
  [[ -f "${STAGE_DIR}/.$1.done" ]]
}

# 1. Python venv tools (meson, ninja, jinja2, mako, glad2, pillow)
if ! "${TOOLS_DIR}/venv/bin/python3" -c "import mesonbuild, glad, jinja2, mako" >/dev/null 2>&1; then
  echo "==> Setting up isolated Python build tools..."
  if [[ ! -d "${TOOLS_DIR}/venv" ]]; then
    python3 -m venv "${TOOLS_DIR}/venv"
    "${TOOLS_DIR}/venv/bin/pip" install --quiet --upgrade pip
  fi
  "${TOOLS_DIR}/venv/bin/pip" install --quiet meson ninja jinja2 mako glad2 pillow
fi

# 2. pkgconf -> pkg-config
if [[ ! -x "${TOOLS_DIR}/bin/pkg-config" ]]; then
  download_and_extract "pkgconf" "https://distfiles.ariadne.space/pkgconf/pkgconf-2.3.0.tar.xz"
  pushd "${SRC_DIR}/pkgconf" >/dev/null
  ./configure --prefix="${TOOLS_DIR}" --disable-shared --enable-static >/dev/null
  make -j"${NCPU}" >/dev/null
  make install >/dev/null
  ln -sf pkgconf "${TOOLS_DIR}/bin/pkg-config"
  popd >/dev/null
fi
export PKG_CONFIG="${TOOLS_DIR}/bin/pkg-config"

# 3. FreeType (static, core only)
if ! is_done "freetype"; then
  echo "==> Building FreeType (static)..."
  download_and_extract "freetype" "https://downloads.sourceforge.net/project/freetype/freetype2/2.13.3/freetype-2.13.3.tar.xz"
  rm -rf "${BUILD_ROOT}/freetype"
  mkdir -p "${BUILD_ROOT}/freetype"
  pushd "${BUILD_ROOT}/freetype" >/dev/null
  "${SRC_DIR}/freetype/configure" \
    --prefix="${STAGE_DIR}" \
    --enable-static --disable-shared \
    --with-zlib=yes --with-bzip2=no --with-png=no --with-harfbuzz=no --with-brotli=no \
    >/dev/null
  make -j"${NCPU}" >/dev/null
  make install >/dev/null
  popd >/dev/null
  mark_done "freetype"
fi

# 4. FriBidi (static)
if ! is_done "fribidi"; then
  echo "==> Building FriBidi (static)..."
  download_and_extract "fribidi" "https://github.com/fribidi/fribidi/releases/download/v1.0.16/fribidi-1.0.16.tar.xz"
  rm -rf "${BUILD_ROOT}/fribidi"
  meson setup "${BUILD_ROOT}/fribidi" "${SRC_DIR}/fribidi" \
    --prefix="${STAGE_DIR}" --libdir=lib --default-library=static --buildtype=minsize \
    -Ddocs=false -Dtests=false -Dbin=false >/dev/null
  ninja -C "${BUILD_ROOT}/fribidi" >/dev/null
  ninja -C "${BUILD_ROOT}/fribidi" install >/dev/null
  mark_done "fribidi"
fi

# 5. HarfBuzz (static, CoreText + FreeType)
if ! is_done "harfbuzz"; then
  echo "==> Building HarfBuzz (static)..."
  download_and_extract "harfbuzz" "https://github.com/harfbuzz/harfbuzz/releases/download/10.1.0/harfbuzz-10.1.0.tar.xz"
  rm -rf "${BUILD_ROOT}/harfbuzz"
  meson setup "${BUILD_ROOT}/harfbuzz" "${SRC_DIR}/harfbuzz" \
    --prefix="${STAGE_DIR}" --libdir=lib --default-library=static --buildtype=minsize \
    -Dglib=disabled -Dgobject=disabled -Dcairo=disabled -Dicu=disabled -Dgraphite2=disabled \
    -Dfreetype=enabled -Dcoretext=enabled -Dtests=disabled -Ddocs=disabled -Dutilities=disabled \
    >/dev/null
  ninja -C "${BUILD_ROOT}/harfbuzz" >/dev/null
  ninja -C "${BUILD_ROOT}/harfbuzz" install >/dev/null
  mark_done "harfbuzz"
fi

# 6. libunibreak (static)
if ! is_done "libunibreak"; then
  echo "==> Building libunibreak (static)..."
  download_and_extract "libunibreak" "https://github.com/adah1972/libunibreak/releases/download/libunibreak_6_1/libunibreak-6.1.tar.gz"
  rm -rf "${BUILD_ROOT}/libunibreak"
  mkdir -p "${BUILD_ROOT}/libunibreak"
  pushd "${BUILD_ROOT}/libunibreak" >/dev/null
  "${SRC_DIR}/libunibreak/configure" \
    --prefix="${STAGE_DIR}" \
    --enable-static --disable-shared >/dev/null
  make -j"${NCPU}" >/dev/null
  make install >/dev/null
  popd >/dev/null
  mark_done "libunibreak"
fi

# 7. libass (static, macOS CoreText, zero fontconfig/expat)
if ! is_done "libass"; then
  echo "==> Building libass (static)..."
  download_and_extract "libass" "https://github.com/libass/libass/releases/download/0.17.3/libass-0.17.3.tar.xz"
  rm -rf "${BUILD_ROOT}/libass"
  mkdir -p "${BUILD_ROOT}/libass"
  pushd "${BUILD_ROOT}/libass" >/dev/null
  "${SRC_DIR}/libass/configure" \
    --prefix="${STAGE_DIR}" \
    --enable-static --disable-shared \
    --disable-fontconfig --enable-coretext --disable-asm \
    >/dev/null
  make -j"${NCPU}" >/dev/null
  make install >/dev/null
  popd >/dev/null
  mark_done "libass"
fi

# 8. dav1d (static AV1 decoder fallback)
if ! is_done "dav1d"; then
  echo "==> Building dav1d (static)..."
  download_and_extract "dav1d" "https://code.videolan.org/videolan/dav1d/-/archive/1.5.0/dav1d-1.5.0.tar.bz2"
  rm -rf "${BUILD_ROOT}/dav1d"
  meson setup "${BUILD_ROOT}/dav1d" "${SRC_DIR}/dav1d" \
    --prefix="${STAGE_DIR}" --libdir=lib --default-library=static --buildtype=minsize \
    -Denable_tools=false -Denable_tests=false -Denable_examples=false >/dev/null
  ninja -C "${BUILD_ROOT}/dav1d" >/dev/null
  ninja -C "${BUILD_ROOT}/dav1d" install >/dev/null
  mark_done "dav1d"
fi

# 9. libplacebo (static, OpenGL only, zero Vulkan/shaderc/lcms)
if ! is_done "libplacebo"; then
  echo "==> Building libplacebo (static)..."
  download_and_extract "libplacebo" "https://code.videolan.org/videolan/libplacebo/-/archive/v7.349.0/libplacebo-v7.349.0.tar.gz"
  download_and_extract "fast_float" "https://github.com/fastfloat/fast_float/archive/refs/tags/v6.1.6.tar.gz"
  download_and_extract "vulkan_headers" "https://github.com/KhronosGroup/Vulkan-Headers/archive/refs/tags/v1.3.290.tar.gz"
  rm -rf "${SRC_DIR}/libplacebo/3rdparty/fast_float" "${SRC_DIR}/libplacebo/3rdparty/Vulkan-Headers"
  cp -R "${SRC_DIR}/fast_float" "${SRC_DIR}/libplacebo/3rdparty/fast_float"
  cp -R "${SRC_DIR}/vulkan_headers" "${SRC_DIR}/libplacebo/3rdparty/Vulkan-Headers"
  rm -rf "${BUILD_ROOT}/libplacebo"
  meson setup "${BUILD_ROOT}/libplacebo" "${SRC_DIR}/libplacebo" \
    --prefix="${STAGE_DIR}" --libdir=lib --default-library=static --buildtype=minsize \
    -Dopengl=enabled -Dvulkan=disabled -Dd3d11=disabled -Dlcms=disabled \
    -Dshaderc=disabled -Dglslang=disabled -Ddemos=false -Dtests=false \
    -Dxxhash=disabled -Dunwind=disabled -Ddovi=disabled -Dlibdovi=disabled \
    >"${BUILD_ROOT}/libplacebo.log" 2>&1
  ninja -C "${BUILD_ROOT}/libplacebo" >>"${BUILD_ROOT}/libplacebo.log" 2>&1 || { tail -n 30 "${BUILD_ROOT}/libplacebo.log"; exit 1; }
  ninja -C "${BUILD_ROOT}/libplacebo" install >>"${BUILD_ROOT}/libplacebo.log" 2>&1 || { tail -n 30 "${BUILD_ROOT}/libplacebo.log"; exit 1; }
  mark_done "libplacebo"
fi

# 10. FFmpeg (ultra-lean shared playback libs)
if ! is_done "ffmpeg"; then
  echo "==> Building minimal FFmpeg (shared)..."
  download_and_extract "ffmpeg" "https://github.com/FFmpeg/FFmpeg/archive/refs/tags/n7.1.1.tar.gz"
  rm -rf "${BUILD_ROOT}/ffmpeg"
  mkdir -p "${BUILD_ROOT}/ffmpeg"
  pushd "${BUILD_ROOT}/ffmpeg" >/dev/null
  "${SRC_DIR}/ffmpeg/configure" \
    --prefix="${STAGE_DIR}" \
    --arch=arm64 \
    --enable-shared --disable-static \
    --enable-small --enable-pic --enable-gpl --enable-version3 \
    --disable-debug --disable-symver --disable-programs --disable-doc \
    --disable-avdevice --disable-postproc --disable-everything \
    --pkg-config="${PKG_CONFIG}" --pkg-config-flags="--static" \
    --enable-videotoolbox --enable-audiotoolbox --enable-securetransport \
    --enable-zlib --enable-bzlib --enable-iconv --enable-libdav1d \
    --enable-decoder=h264,hevc,vp8,vp9,av1,libdav1d,mpeg2video,mpeg4,mpeg1video,mjpeg,png,prores,wmv3,vc1,theora,flv,h263,h263i,h263p,msmpeg4v3,rv40,aac,aac_latm,mp3,mp3float,mp2,opus,vorbis,flac,alac,ac3,eac3,dca,truehd,mlp,wmav1,wmav2,wmapro,amrnb,amrwb,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_u8,pcm_alaw,pcm_mulaw,ass,ssa,srt,subrip,webvtt,movtext,hdmv_pgs_subtitle,dvdsub,dvbsub,text,xsub,microdvd,mpl2,realtext,sami,stl,subviewer,subviewer1,vplayer \
    --enable-hwaccel=h264_videotoolbox,hevc_videotoolbox,vp9_videotoolbox,av1_videotoolbox,mpeg2_videotoolbox,mpeg4_videotoolbox,prores_videotoolbox \
    --enable-demuxer=matroska,mov,flv,live_flv,mpegts,mpegps,avi,ogg,flac,mp3,wav,aiff,asf,rm,hls,srt,ass,webvtt,sup,vobsub,image2,mjpeg,png_pipe,concat,subviewer,microdvd \
    --enable-parser=h264,hevc,vp8,vp9,av1,aac,aac_latm,mpegaudio,opus,vorbis,flac,ac3,dca,mlp,mpeg4video,mpegvideo,vc1,rv40 \
    --enable-bsf=h264_mp4toannexb,hevc_mp4toannexb,aac_adtstoasc,extract_extradata,av1_frame_split,av1_metadata,vp9_superframe_split,null \
    --enable-protocol=file,pipe,fd,data,subfile,http,https,hls,tcp,tls,crypto \
    --enable-filter=scale,format,aformat,aresample,null,anull,buffer,buffersink,abuffer,abuffersink,crop,transpose,hflip,vflip,yadif,bwdif,atempo,fps,setpts,asetpts,volume \
    --extra-cflags="${CFLAGS}" \
    --extra-ldflags="${LDFLAGS}" \
    >"${BUILD_ROOT}/ffmpeg.log" 2>&1 || { tail -n 40 "${BUILD_ROOT}/ffmpeg.log"; exit 1; }
  make -j"${NCPU}" >>"${BUILD_ROOT}/ffmpeg.log" 2>&1 || { tail -n 40 "${BUILD_ROOT}/ffmpeg.log"; exit 1; }
  make install >>"${BUILD_ROOT}/ffmpeg.log" 2>&1 || { tail -n 40 "${BUILD_ROOT}/ffmpeg.log"; exit 1; }
  popd >/dev/null
  mark_done "ffmpeg"
fi

# 11. libmpv (ultra-lean shared library)
if ! is_done "mpv"; then
  echo "==> Building minimal libmpv..."
  download_and_extract "mpv" "https://github.com/mpv-player/mpv/archive/refs/tags/v0.39.0.tar.gz"
  python3 - "${SRC_DIR}/mpv/osdep/mac/app_bridge.m" "${SRC_DIR}/mpv/player/main.c" <<'PY'
import sys

bridge_path, main_path = sys.argv[1:3]
txt = open(bridge_path, "r").read()
anchor = "    return &vo_sub_opts;\n}"
if anchor in txt:
    head = txt[:txt.index(anchor) + len(anchor)]
    tail = """

#if HAVE_SWIFT
void cocoa_init_media_keys(void)
{
    [[AppHub shared] startRemote];
}

void cocoa_uninit_media_keys(void)
{
    [[AppHub shared] stopRemote];
}

void cocoa_set_input_context(struct input_ctx *input_context)
{
    [[AppHub shared] initInput:input_context];
}

void cocoa_set_mpv_handle(struct mpv_handle *ctx)
{
    [[AppHub shared] initMpv:ctx];
}

void cocoa_init_cocoa_cb(void)
{
    [[AppHub shared] initCocoaCb];
}

int cocoa_main(int argc, char *argv[])
{
    return [(Application *)[Application sharedApplication] main:argc :argv];
}
#else
void mpv_destroy(struct mpv_handle *ctx);
void cocoa_init_media_keys(void) {}
void cocoa_uninit_media_keys(void) {}
void cocoa_set_input_context(struct input_ctx *input_context) { (void)input_context; }
void cocoa_set_mpv_handle(struct mpv_handle *ctx) { if (ctx) mpv_destroy(ctx); }
void cocoa_init_cocoa_cb(void) {}
int cocoa_main(int argc, char *argv[]) { (void)argc; (void)argv; return 0; }
#endif
"""
    open(bridge_path, "w").write(head + tail)

main_txt = open(main_path, "r").read()
old_cocoa = """#if HAVE_COCOA
    mpv_handle *ctx = mp_new_client(mpctx->clients, "mac");
    cocoa_set_mpv_handle(ctx);
#endif"""
new_cocoa = """#if HAVE_COCOA && HAVE_SWIFT
    mpv_handle *ctx = mp_new_client(mpctx->clients, "mac");
    cocoa_set_mpv_handle(ctx);
#endif"""
if old_cocoa in main_txt:
    open(main_path, "w").write(main_txt.replace(old_cocoa, new_cocoa))
PY
  rm -rf "${BUILD_ROOT}/mpv"
  meson setup "${BUILD_ROOT}/mpv" "${SRC_DIR}/mpv" \
    --prefix="${STAGE_DIR}" --libdir=lib --buildtype=minsize \
    -Dlibmpv=true -Dcplayer=false \
    -Dlua=disabled -Djavascript=disabled \
    -Dlibarchive=disabled -Dlibbluray=disabled -Ddvdnav=disabled -Dcdda=disabled \
    -Drubberband=disabled -Dlcms2=disabled -Dzimg=disabled -Duchardet=disabled \
    -Djpeg=disabled -Dvapoursynth=disabled -Dvulkan=disabled \
    -Dmanpage-build=disabled -Dhtml-build=disabled -Dpdf-build=disabled \
    -Dswift-build=disabled -Dmacos-cocoa-cb=disabled -Dmacos-media-player=disabled -Dmacos-touchbar=disabled \
    -Dtests=false -Dgl=enabled -Dgl-cocoa=enabled -Dplain-gl=enabled -Dcoreaudio=enabled \
    -Dvideotoolbox-gl=enabled -Dvideotoolbox-pl=disabled \
    >"${BUILD_ROOT}/mpv.log" 2>&1 || { tail -n 40 "${BUILD_ROOT}/mpv.log"; exit 1; }
  ninja -C "${BUILD_ROOT}/mpv" >>"${BUILD_ROOT}/mpv.log" 2>&1 || { tail -n 40 "${BUILD_ROOT}/mpv.log"; exit 1; }
  ninja -C "${BUILD_ROOT}/mpv" install >>"${BUILD_ROOT}/mpv.log" 2>&1 || { tail -n 40 "${BUILD_ROOT}/mpv.log"; exit 1; }
  mark_done "mpv"
fi

echo "==> Installing minimal dylibs into deps/lib and syncing headers..."
rm -rf "${LIB_DIR}"
mkdir -p "${LIB_DIR}"

copy_dylib() {
  local libname="$1"
  local symlink_name="${libname}.dylib"
  local link_path="${STAGE_DIR}/lib/${symlink_name}"
  if [[ ! -e "${link_path}" ]]; then
    echo "ERROR: Missing staged dylib ${link_path}" >&2
    exit 1
  fi
  # Find major-versioned symlink or file (e.g., libavcodec.61.dylib or libmpv.2.dylib)
  local major_name=""
  for f in "${STAGE_DIR}/lib/${libname}".[0-9]*.dylib; do
    local candidate
    candidate="$(basename "${f}")"
    if [[ "${candidate}" =~ ^${libname}\.[0-9]+\.dylib$ ]]; then
      major_name="${candidate}"
      break
    fi
  done
  if [[ -z "${major_name}" ]]; then
    major_name="$(basename "$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${link_path}")")"
  fi
  local real_src
  real_src="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${link_path}")"
  cp "${real_src}" "${LIB_DIR}/${major_name}"
  chmod u+w "${LIB_DIR}/${major_name}"
  if [[ "${symlink_name}" != "${major_name}" ]]; then
    ln -sf "${major_name}" "${LIB_DIR}/${symlink_name}"
  fi
}

copy_dylib "libmpv"
copy_dylib "libavcodec"
copy_dylib "libavformat"
copy_dylib "libavutil"
copy_dylib "libavfilter"
copy_dylib "libswscale"
copy_dylib "libswresample"

# Rewrite ID and all staged @rpath/absolute dependencies to @rpath/<soname>
for dylib in "${LIB_DIR}"/*.dylib; do
  [[ -L "${dylib}" ]] && continue
  base="$(basename "${dylib}")"
  install_name_tool -id "@rpath/${base}" "${dylib}"
  while IFS= read -r dep; do
    [[ -z "${dep}" ]] && continue
    dep_base="$(basename "${dep}")"
    if [[ -e "${LIB_DIR}/${dep_base}" ]]; then
      install_name_tool -change "${dep}" "@rpath/${dep_base}" "${dylib}"
    elif [[ "${dep}" == "${STAGE_DIR}"* ]]; then
      install_name_tool -change "${dep}" "@rpath/${dep_base}" "${dylib}"
    fi
  done < <(otool -L "${dylib}" | awk 'NR>1{print $1}')
  strip -x "${dylib}" 2>/dev/null || true
done

# Sync minimal headers (keep only transitive FFmpeg headers needed by CThumb)
rm -rf "${MPV_HEADER_DIR}" "${FFMPEG_HEADER_DIR}"
mkdir -p "${MPV_HEADER_DIR}"
cp "${STAGE_DIR}/include/mpv/"{client.h,render.h,render_gl.h} "${MPV_HEADER_DIR}/"
for dir in libavcodec libavformat libavutil libswscale; do
  mkdir -p "${FFMPEG_HEADER_DIR}/${dir}"
  cp -R "${STAGE_DIR}/include/${dir}/"*.h "${FFMPEG_HEADER_DIR}/${dir}/"
done
python3 - "${ROOT_DIR}" <<'PY'
import os, subprocess, sys
root = sys.argv[1]
cthumb_c = os.path.join(root, "Sources/CThumb/thumb_extractor.c")
cthumb_inc = os.path.join(root, "Sources/CThumb/include")
ff_inc = os.path.join(root, "Sources/CThumb/ffmpeg_include")
out = subprocess.check_output(["clang", "-MM", cthumb_c, f"-I{cthumb_inc}", f"-I{ff_inc}"], text=True)
needed = {
    os.path.realpath(tok)
    for tok in out.replace("\\\n", " ").split()
    if tok.startswith(ff_inc)
}
for dirpath, _, filenames in os.walk(ff_inc):
    for fn in filenames:
        full = os.path.realpath(os.path.join(dirpath, fn))
        if full not in needed:
            os.remove(os.path.join(dirpath, fn))
PY

echo "==> Verifying otool -L across deps/lib..."
BAD_DEPS=0
for dylib in "${LIB_DIR}"/*.dylib; do
  [[ -L "${dylib}" ]] && continue
  while IFS= read -r dep; do
    if [[ "${dep}" == /* && "${dep}" != /System/* && "${dep}" != /usr/lib/* ]]; then
      echo "ERROR: Disallowed external path in $(basename "${dylib}"): ${dep}" >&2
      BAD_DEPS=1
    elif [[ "${dep}" == @rpath/* ]]; then
      target="${dep#@rpath/}"
      if [[ ! -e "${LIB_DIR}/${target}" ]]; then
        echo "ERROR: Missing @rpath target for $(basename "${dylib}"): ${target}" >&2
        BAD_DEPS=1
      fi
    fi
  done < <(otool -L "${dylib}" | awk 'NR>1{print $1}')
done
(( BAD_DEPS == 0 )) || exit 1

echo "==> Done! Installed minimal dylibs:"
ls -lh "${LIB_DIR}"
