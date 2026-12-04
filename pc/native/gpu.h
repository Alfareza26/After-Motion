#pragma once

#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include "include/core/SkRefCnt.h"

// Forward declarations for Skia
class GrDirectContext;

// Check for software render mode at compile time
static inline bool IsSoftwareRender() {
    const char* env = std::getenv("AM_SOFTWARE_RENDER");
    return env && (std::strcmp(env, "1") == 0 || std::strcmp(env, "true") == 0);
}

struct DesktopGpu {
    virtual ~DesktopGpu() = default;
    virtual GrDirectContext* context() = 0;
    std::string name;
};

// Factory function - creates D3D12 backend first, falls back to WGL
std::unique_ptr<DesktopGpu> CreateDesktopGpu();