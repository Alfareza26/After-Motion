set(FFAMP "${AM_ROOT}/third_party/FFamp" CACHE PATH "FFamp source")
set(FFAMP_BUILD "${FFAMP}/build_clang" CACHE PATH "FFamp build directory")
if(FFAMP_DEPS)
    list(APPEND CMAKE_PREFIX_PATH "${FFAMP_DEPS}")
endif()

# Use prebuilt FFamp from clang-cl build
set(FFAMP_LIB "${FFAMP_BUILD}/libffamp.lib")
set(FFAMP_INCLUDE_DIR "${FFAMP}/include")

if(EXISTS "${FFAMP_LIB}" AND EXISTS "${FFAMP_INCLUDE_DIR}")
    message(STATUS "Using prebuilt FFamp from ${FFAMP_LIB}")
else()
    message(FATAL_ERROR "Prebuilt FFamp not found.\nExpected:\n  Library: ${FFAMP_LIB}\n  Headers: ${FFAMP_INCLUDE_DIR}\nRun pc/build/configure_and_build.bat first.")
endif()

add_library(ffamp_lib STATIC IMPORTED)
set_target_properties(ffamp_lib PROPERTIES
    IMPORTED_LOCATION "${FFAMP_LIB}"
    INTERFACE_INCLUDE_DIRECTORIES "${FFAMP_INCLUDE_DIR}"
)

# Codec optionals mirror absent_optional() in FFamp's CMakeLists: same NAMES,
# same FFAMP_DEPS prefix, so the ABSENT_* defines and codec libraries that were
# compiled into libffamp.lib are propagated to amdesktop as well.
set(FFAMP_LINK_DEPS "")
set(FFAMP_DEFINES "")
set(FFAMP_INCLUDES "")
function(am_ffamp_optional name define header)
    find_library(${name}_LIBRARY NAMES ${ARGN})
    find_path(${name}_INCLUDE ${header})
    if(${name}_LIBRARY AND ${name}_INCLUDE)
        list(APPEND FFAMP_LINK_DEPS "${${name}_LIBRARY}")
        list(APPEND FFAMP_DEFINES "${define}")
        list(APPEND FFAMP_INCLUDES "${${name}_INCLUDE}")
        set(FFAMP_LINK_DEPS "${FFAMP_LINK_DEPS}" PARENT_SCOPE)
        set(FFAMP_DEFINES "${FFAMP_DEFINES}" PARENT_SCOPE)
        set(FFAMP_INCLUDES "${FFAMP_INCLUDES}" PARENT_SCOPE)
        message(STATUS "FFamp: ${name} found")
    else()
        message(STATUS "FFamp: ${name} not found, skipped")
    endif()
endfunction()

am_ffamp_optional(OPUS ABSENT_OPUS opus/opus.h libopus.a opus)
am_ffamp_optional(LAME ABSENT_LAME lame/lame.h libmp3lame.a mp3lame)
if(LAME_LIBRARY AND LAME_INCLUDE)
    find_library(MPG123_LIBRARY NAMES libmpg123.a mpg123 libmpg123)
    if(MPG123_LIBRARY)
        list(APPEND FFAMP_LINK_DEPS "${MPG123_LIBRARY}")
    endif()
endif()
am_ffamp_optional(VORBIS ABSENT_VORBIS vorbis/codec.h libvorbis.a vorbis)
if(VORBIS_LIBRARY AND VORBIS_INCLUDE)
    find_library(OGG_LIBRARY NAMES libogg.a ogg)
    if(OGG_LIBRARY)
        list(APPEND FFAMP_LINK_DEPS "${OGG_LIBRARY}")
    endif()
endif()
am_ffamp_optional(OAPV ABSENT_OAPV oapv/oapv.h liboapv.a oapv oapv_static liboapv)
am_ffamp_optional(DAV1D ABSENT_DAV1D dav1d/dav1d.h dav1d libdav1d)
am_ffamp_optional(VPX ABSENT_VPX vpx/vpx_decoder.h libvpx.a vpx)
am_ffamp_optional(SVTAV1 ABSENT_SVTAV1 svt-av1/EbSvtAv1Enc.h SvtAv1Enc)
am_ffamp_optional(XVID ABSENT_XVID xvid.h libxvidcore.a xvidcore)
am_ffamp_optional(MPG123DEC ABSENT_MPG123 mpg123.h libmpg123.a mpg123 libmpg123)
am_ffamp_optional(DE265 ABSENT_DE265 libde265/de265.h libde265.a de265 libde265)
am_ffamp_optional(AMR ABSENT_AMR opencore-amrnb/interf_dec.h libopencore-amrnb.a opencore-amrnb)
if(AMR_LIBRARY AND AMR_INCLUDE)
    find_library(AMRWB_LIBRARY NAMES libopencore-amrwb.a opencore-amrwb)
    if(AMRWB_LIBRARY)
        list(APPEND FFAMP_LINK_DEPS "${AMRWB_LIBRARY}")
    endif()
endif()
am_ffamp_optional(VOAAC ABSENT_VOAAC vo-aacenc/voAAC.h libvo-aacenc.a vo-aacenc)
am_ffamp_optional(X264 ABSENT_X264 x264.h libx264.a x264 libx264)
am_ffamp_optional(X265 ABSENT_X265 x265.h libx265.a x265 x265-static)
am_ffamp_optional(MPEG2 ABSENT_MPEG2 mpeg2dec/mpeg2.h libmpeg2.a mpeg2)

# libffamp.lib was built with clang-cl: pull in the compiler-rt builtins
# (__udivti3, __divti3, ...) it references.
if(DEFINED ENV{VCINSTALLDIR})
    set(AM_LLVM_DIR "$ENV{VCINSTALLDIR}Tools/Llvm/x64")
else()
    set(AM_LLVM_DIR "C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/VC/Tools/Llvm/x64")
endif()
file(GLOB AM_CLANG_BUILTINS "${AM_LLVM_DIR}/lib/clang/*/lib/windows/clang_rt.builtins-x86_64.lib")
if(AM_CLANG_BUILTINS)
    list(GET AM_CLANG_BUILTINS 0 AM_CLANG_BUILTINS)
    list(APPEND FFAMP_LINK_DEPS "${AM_CLANG_BUILTINS}")
else()
    message(FATAL_ERROR "clang_rt.builtins-x86_64.lib not found under ${AM_LLVM_DIR}")
endif()

set(FFAMP_IFACE_INCLUDES "${FFAMP_INCLUDE_DIR}")
if(FFAMP_INCLUDES)
    list(APPEND FFAMP_IFACE_INCLUDES ${FFAMP_INCLUDES})
endif()
set_target_properties(ffamp_lib PROPERTIES
    INTERFACE_COMPILE_DEFINITIONS "${FFAMP_DEFINES}"
    INTERFACE_INCLUDE_DIRECTORIES "${FFAMP_IFACE_INCLUDES}"
    INTERFACE_LINK_LIBRARIES "${FFAMP_LINK_DEPS}"
)

target_sources(amdesktop PRIVATE "${AM_ROOT}/pc/native/video_ffamp.cpp" "${AM_ROOT}/pc/native/media_ffamp.cpp")
target_link_libraries(amdesktop PRIVATE ffamp_lib)
